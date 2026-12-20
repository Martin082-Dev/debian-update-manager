#!/bin/bash
set -e

PKG_NAME="debian-update-manager"
VERSION="1.8.6"
ARCH="all"
BUILD_DIR="build"
DIST_DIR="dist"
DEB_FILE="${DIST_DIR}/${PKG_NAME}_${VERSION}_${ARCH}.deb"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/DEBIAN"
mkdir -p "$BUILD_DIR/usr/bin"
mkdir -p "$BUILD_DIR/usr/share/applications"
mkdir -p "$BUILD_DIR/usr/share/polkit-1/actions"
mkdir -p "$BUILD_DIR/usr/share/icons/hicolor/scalable/apps"
mkdir -p "$BUILD_DIR/etc/xdg/autostart"

# 1. Installazione dei binari
install -m 755 src/update-manager "$BUILD_DIR/usr/bin/debian-update-gui"
install -m 755 src/update-helper.sh "$BUILD_DIR/usr/bin/debian-update-helper"
install -m 755 src/check-updates.sh "$BUILD_DIR/usr/bin/debian-check-updates"
install -m 755 src/update-tray "$BUILD_DIR/usr/bin/debian-update-tray"
install -m 755 src/debian-update-runner "$BUILD_DIR/usr/bin/debian-update-runner"

# 2. Installazione file di supporto
install -m 644 data/applications/io.github.martino.UpdateManager.desktop "$BUILD_DIR/usr/share/applications/"
install -m 644 data/update-tray-autostart.desktop "$BUILD_DIR/etc/xdg/autostart/"

# Copia l'icona se esiste (altrimenti ignora l'errore)
if [ -f data/icons/io.github.martino.UpdateManager.svg ]; then
    install -m 644 data/icons/io.github.martino.UpdateManager.svg "$BUILD_DIR/usr/share/icons/hicolor/scalable/apps/"
fi

# Copia la policy polkit se esiste
if [ -f data/io.github.martino.UpdateManager.policy ]; then
    install -m 644 data/io.github.martino.UpdateManager.policy "$BUILD_DIR/usr/share/polkit-1/actions/"
fi

# 3. File di controllo
cat > "$BUILD_DIR/DEBIAN/control" <<CONTROL
Package: $PKG_NAME
Version: $VERSION
Section: utils
Priority: optional
Architecture: $ARCH
Depends: python3, python3-gi, gir1.2-gtk-4.0, gir1.2-adw-1, gir1.2-ayatanaappindicator3-0.1, apt, libnotify-bin
Maintainer: Martino <martino@localhost>
Description: GUI per la gestione degli aggiornamenti di sistema
 Gestisce aggiornamenti APT e Flatpak con interfaccia grafica e tray.
CONTROL

# 4. Script post-installazione (CREA IL FILE SUDOERS)
cat > "$BUILD_DIR/DEBIAN/postinst" <<'POST'
#!/bin/bash
set -e

if [ -x /usr/bin/update-desktop-database ]; then
    update-desktop-database -q /usr/share/applications || true
fi
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    gtk-update-icon-cache -q /usr/share/icons/hicolor || true
fi

# Crea la regola sudoers per il gruppo sudo
SUDOERS_FILE="/etc/sudoers.d/debian-update-manager"
echo "%sudo ALL=(ALL) NOPASSWD: /usr/bin/apt-get update" > "$SUDOERS_FILE"
chmod 440 "$SUDOERS_FILE"
chown root:root "$SUDOERS_FILE"

# Controlla SOLO il nostro file (non tutto il sistema)
if ! visudo -c -f "$SUDOERS_FILE" > /dev/null 2>&1; then
    echo "Errore: sintassi sudoers non valida. Rimozione del file."
    rm -f "$SUDOERS_FILE"
    exit 1
fi

exit 0
POST
chmod 755 "$BUILD_DIR/DEBIAN/postinst"

# 5. Script post-rimozione (RIMUOVE IL FILE SUDOERS)
cat > "$BUILD_DIR/DEBIAN/postrm" <<'POSTRM'
#!/bin/bash
set -e

if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
    rm -f /etc/sudoers.d/debian-update-manager
fi

if [ -x /usr/bin/update-desktop-database ]; then
    update-desktop-database -q /usr/share/applications || true
fi
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    gtk-update-icon-cache -q /usr/share/icons/hicolor || true
fi

exit 0
POSTRM
chmod 755 "$BUILD_DIR/DEBIAN/postrm"

# 6. Compilazione finale
mkdir -p "$DIST_DIR"
dpkg-deb --build --root-owner-group "$BUILD_DIR" "$DEB_FILE"
rm -rf "$BUILD_DIR"

echo ""
echo "Pacchetto creato: $DEB_FILE"
echo "Per installarlo:"
echo "  sudo apt install ./$DEB_FILE"
