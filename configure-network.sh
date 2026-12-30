#!/bin/sh
# Optional, separate stage. For the tested two-radio AX3000T layout only.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
[ "$(id -u)" = 0 ] || exit 1
[ -s /root/wifi.txt ] || { echo 'Create /root/wifi.txt first'; exit 1; }
[ "$(uci -q get wireless.radio0.band)" = 2g ]
[ "$(uci -q get wireless.radio1.band)" = 5g ]
uci -q get wireless.default_radio0 >/dev/null
uci -q get wireless.default_radio1 >/dev/null
KEY="$(sed "1s/^$(printf '\357\273\277')//;s/\r$//" /root/wifi.txt)"
LEN="$(printf '%s' "$KEY" | wc -c)"
[ "$LEN" -ge 8 ] && [ "$LEN" -le 63 ] || { echo 'Use a Wi-Fi password of 8-63 bytes'; exit 1; }
BACKUP="/root/router-network-before-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp /etc/config/network /etc/config/dhcp /etc/config/wireless "$BACKUP/"
cat > "$BACKUP/rollback.sh" <<EOF
#!/bin/sh
sleep 600
[ -e '$BACKUP/confirmed' ] && exit 0
cp '$BACKUP/network' /etc/config/network
cp '$BACKUP/dhcp' /etc/config/dhcp
cp '$BACKUP/wireless' /etc/config/wireless
/etc/init.d/network reload
/etc/init.d/dnsmasq restart
wifi reload
EOF
uci set network.lan.ipaddr=172.24.9.1/24
uci -q delete network.lan.netmask || true
uci set dhcp.lan.start=100
uci set dhcp.lan.limit=150
for N in 0 1; do
 uci set "wireless.radio$N.disabled=0"
 uci set "wireless.default_radio$N.disabled=0"
 uci set "wireless.default_radio$N.network=lan"
 uci set "wireless.default_radio$N.mode=ap"
 uci set "wireless.default_radio$N.encryption=sae-mixed"
 uci set "wireless.default_radio$N.ieee80211w=1"
 uci set "wireless.default_radio$N.key=$KEY"
done
uci set wireless.default_radio0.ssid=Orion
uci set wireless.default_radio1.ssid=Orion_5
uci commit network
uci commit dhcp
uci commit wireless
chmod 600 /etc/config/wireless /root/wifi.txt
cat > "$BACKUP/apply.sh" <<'EOF'
#!/bin/sh
sleep 5
/etc/init.d/network reload
sleep 3
/etc/init.d/dnsmasq restart
wifi reload
EOF
# No nohup on stock OpenWrt; detach while ignoring SIGHUP.
(trap '' HUP; exec sh "$BACKUP/rollback.sh") </dev/null >"$BACKUP/rollback.log" 2>&1 &
(trap '' HUP; exec sh "$BACKUP/apply.sh") </dev/null >"$BACKUP/apply.log" 2>&1 &
echo 'LAN will change to 172.24.9.1/24 in 5 seconds. Renew client DHCP.'
echo 'Reconnect by SSH to 172.24.9.1 and run this command within 10 minutes:'
echo "touch '$BACKUP/confirmed'"
echo 'Without confirmation, old LAN/DHCP/Wi-Fi will be restored. Do not reboot until confirmed.'
