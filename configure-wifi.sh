#!/bin/sh
# Select one ordinary AP per 2g/5g radio; keep LAN and unrelated guest APs intact.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
RADIOS="$(uci -q show wireless | sed -n 's/^wireless\.\([^=]*\)=wifi-device$/\1/p')"
TWO=''; FIVE=''
for radio in $RADIOS; do
 case "$(uci -q get "wireless.$radio.band" || true)" in
  2g) [ -n "$TWO" ] || TWO="$radio" ;;
  5g) [ -n "$FIVE" ] || FIVE="$radio" ;;
 esac
done
[ -n "$TWO" ] && [ -n "$FIVE" ] || {
 echo 'Requires configured 2g and 5g radios (wireless.<radio>.band). No changes made.'; exit 1;
}
# Only select APs attached exclusively to lan; do not overwrite a guest network.
select_ap() {
 for section in $(uci -q show wireless | sed -n 's/^wireless\.\([^=]*\)=wifi-iface$/\1/p'); do
  [ "$(uci -q get "wireless.$section.device" || true)" = "$1" ] || continue
  [ "$(uci -q get "wireless.$section.mode" || true)" = ap ] || continue
  [ "$(uci -q get "wireless.$section.network" || true)" = lan ] || continue
  printf '%s\n' "$section"; return 0
 done
 return 1
}
AP2="$(select_ap "$TWO")" || { echo 'No LAN AP on the 2g radio; configure the base Wi-Fi layout first'; exit 1; }
AP5="$(select_ap "$FIVE")" || { echo 'No LAN AP on the 5g radio; configure the base Wi-Fi layout first'; exit 1; }
[ "${1:-}" != --check ] || { echo 'Wi-Fi layout OK'; exit 0; }
[ "$(id -u)" = 0 ] || exit 1
[ -s /root/wifi.txt ] || { echo 'Missing /root/wifi.txt'; exit 1; }
KEY="$(sed "1s/^$(printf '\357\273\277')//;s/\r$//" /root/wifi.txt)"
LEN="$(printf '%s' "$KEY" | wc -c)"
[ "$LEN" -ge 8 ] && [ "$LEN" -le 63 ] || { echo 'Password must be 8-63 bytes'; exit 1; }
BACKUP="/root/router-wifi-before-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp /etc/config/wireless "$BACKUP/wireless"
for radio in "$TWO" "$FIVE"; do uci set "wireless.$radio.disabled=0"; done
for section in "$AP2" "$AP5"; do
 uci set "wireless.$section.disabled=0"
 uci set "wireless.$section.encryption=sae-mixed"
 uci set "wireless.$section.ieee80211w=1"
 uci set "wireless.$section.key=$KEY"
done
uci set "wireless.$AP2.ssid=Orion"
uci set "wireless.$AP5.ssid=Orion_5"
uci commit wireless
chmod 600 /etc/config/wireless /root/wifi.txt
# Give SSH over Wi-Fi time to display completion before an SSID change drops it.
cat > "$BACKUP/apply.sh" <<'EOF'
#!/bin/sh
sleep 5
wifi reload
EOF
(trap '' HUP; exec sh "$BACKUP/apply.sh") </dev/null >"$BACKUP/apply.log" 2>&1 &
echo "Wi-Fi configuration backed up: $BACKUP/wireless"
echo 'Wi-Fi will reload in 5 seconds. Use Ethernet during installation.'
