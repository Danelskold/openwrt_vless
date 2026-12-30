#!/bin/sh
# Interactive front end. Secrets are never command-line arguments or log output.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo 'Run as root'; exit 1; }
[ ! -e /etc/router-vpn/xray.json ] || { echo 'VPN already installed; use router-vpn-update'; exit 1; }
command -v apk >/dev/null || { echo 'Requires apk-based OpenWrt; tested on 25.12.2'; exit 1; }
command -v fw4 >/dev/null || { echo 'Requires firewall4'; exit 1; }
ip link show br-lan >/dev/null
sh configure-wifi.sh --check
exec 3<>/dev/tty
TTY_STATE="$(stty -g <&3)"
cleanup() { stty "$TTY_STATE" <&3 2>/dev/null || true; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
read_secret() {
 printf '%s' "$1" >&3
 stty -echo <&3
 IFS= read -r SECRET <&3 || { cleanup; exit 1; }
 stty "$TTY_STATE" <&3
 printf '\n' >&3
}
echo 'Setup: am2 -> am1 -> WAN, Russian networks direct, Orion / Orion_5 Wi-Fi.'
echo 'LAN address stays unchanged. Two hidden inputs follow.'
while :; do
 read_secret 'HTTPS subscription URL: '
 case "$SECRET" in
  https://?*) URL="$SECRET"; break ;;
  *) echo 'Enter an HTTPS subscription URL.' ;;
 esac
done
while :; do
 read_secret 'Wi-Fi password (8-63 bytes): '
 LEN="$(printf '%s' "$SECRET" | wc -c)"
 if [ "$LEN" -ge 8 ] && [ "$LEN" -le 63 ]; then KEY="$SECRET"; break; fi
 echo 'Password must be 8-63 bytes.'
done
unset SECRET
BACKUP="/root/router-inputs-before-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
for file in subscription.txt wifi.txt; do
 [ ! -e "/root/$file" ] || cp -p "/root/$file" "$BACKUP/"
done
# Replace via private temporary files: do not follow a pre-existing symlink.
TMP="$(mktemp /root/.subscription.XXXXXX)"
printf '%s\n' "$URL" > "$TMP"
mv -f "$TMP" /root/subscription.txt
TMP="$(mktemp /root/.wifi.XXXXXX)"
printf '%s\n' "$KEY" > "$TMP"
mv -f "$TMP" /root/wifi.txt
unset URL KEY
sh install.sh
echo 'VPN installed; configuring Wi-Fi without changing LAN...'
sh configure-wifi.sh
echo 'Done. Check: router-vpn-status (allow 20-30 seconds for the first check).'
echo 'SSID: Orion (2.4 GHz), Orion_5 (5 GHz); LAN IP was preserved.'
