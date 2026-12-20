#!/bin/bash
export LC_ALL=C

CACHE_FILE="/tmp/debian-update-manager-check-cache.json"
CHECK_LOCK="/tmp/debian-update-manager-check.lock"

exec 9>"$CHECK_LOCK"
if ! flock -w 25 9; then
    echo '{"total": -1, "apt": -1, "flatpak": -1, "reboot": "false", "packages": [], "total_size": "0 MB", "apt_size": "0 MB"}'
    exit 0
fi

if [ -f "$CACHE_FILE" ] && [ $(( $(date +%s) - $(stat -c %Y "$CACHE_FILE") )) -le 4 ]; then
    cat "$CACHE_FILE"
    exit 0
fi

APT_UPDATE_OUT=$(timeout 15 sudo -n /usr/bin/apt-get update 2>&1)
if echo "$APT_UPDATE_OUT" | grep -qiE 'Could not get lock|Unable to acquire the dpkg frontend lock|is another process using it'; then
    RESULT='{"total": -1, "apt": -1, "flatpak": -1, "reboot": "false", "packages": [], "total_size": "0 MB", "apt_size": "0 MB"}'
    echo "$RESULT"
    echo "$RESULT" > "$CACHE_FILE"
    exit 0
fi

APT_SIM=$(apt-get -s dist-upgrade 2>/dev/null)
APT_SIM_RC=$?
if [ "$APT_SIM_RC" -ne 0 ]; then
    RESULT='{"total": -1, "apt": -1, "flatpak": -1, "reboot": "false", "packages": [], "total_size": "0 MB", "apt_size": "0 MB"}'
    echo "$RESULT"
    echo "$RESULT" > "$CACHE_FILE"
    exit 0
fi

APT_PKGS=$(echo "$APT_SIM" | grep '^Inst ' | awk '{print $2}')
TOTALE_APT=$(echo "$APT_PKGS" | grep -c .)

APT_SIZE_BYTES=$(apt-get --print-uris -y dist-upgrade 2>/dev/null | grep -oP "'\S+' \S+ \K\d+" | awk '{sum+=$1} END {print sum+0}')

FLATPAK_UPD=0
FLATPAK_SIZE_BYTES=0
if command -v flatpak &> /dev/null; then
    FLATPAK_UPD=$(timeout 5 flatpak remote-ls --updates 2>/dev/null | wc -l)
    if [ "$FLATPAK_UPD" -gt 0 ]; then
        FLATPAK_SIZE_BYTES=1048576
    fi
fi

TOTALE=$((TOTALE_APT + FLATPAK_UPD))
TOTAL_SIZE_BYTES=$((APT_SIZE_BYTES + FLATPAK_SIZE_BYTES))

if [ "$TOTAL_SIZE_BYTES" -eq 0 ]; then
    SIZE_STR="0 MB"
elif [ "$TOTAL_SIZE_BYTES" -ge 1073741824 ]; then
    SIZE_STR=$(awk "BEGIN {printf \"%.1f GB\", $TOTAL_SIZE_BYTES/1073741824}")
else
    SIZE_STR=$(awk "BEGIN {printf \"%.1f MB\", $TOTAL_SIZE_BYTES/1048576}")
fi

APT_SIZE_STR="0 MB"
if [ "$APT_SIZE_BYTES" -gt 0 ]; then
    APT_SIZE_STR=$(awk "BEGIN {printf \"%.1f MB\", $APT_SIZE_BYTES/1048576}")
fi

PKG_JSON=$(echo "$APT_PKGS" | python3 -c "import sys, json; print(json.dumps([line.strip() for line in sys.stdin if line.strip()]))")

RESULT="{\"total\": $TOTALE, \"apt\": $TOTALE_APT, \"flatpak\": $FLATPAK_UPD, \"reboot\": \"false\", \"packages\": $PKG_JSON, \"total_size\": \"$SIZE_STR\", \"apt_size\": \"$APT_SIZE_STR\"}"
echo "$RESULT"
echo "$RESULT" > "$CACHE_FILE"
