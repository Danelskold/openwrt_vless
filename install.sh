#!/bin/sh
# Run from a locally copied checkout, as root. Does not change LAN or Wi-Fi.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo 'Run as root'; exit 1; }
command -v fw4 >/dev/null || { echo 'Requires OpenWrt firewall4'; exit 1; }
command -v apk >/dev/null || { echo 'This installer targets apk-based OpenWrt (tested 25.12.2)'; exit 1; }
[ -s /root/subscription.txt ] || { echo 'Create /root/subscription.txt containing the HTTPS subscription URL'; exit 1; }
[ ! -e /etc/router-vpn/xray.json ] || { echo 'Existing router-vpn configuration found; installation stopped'; exit 1; }
ip link show br-lan >/dev/null
for service in pbr mwan3; do
 if [ -x "/etc/init.d/$service" ] && "/etc/init.d/$service" enabled; then
  echo "Disable conflicting routing service $service before installation"; exit 1
 fi
done
[ -z "$(uci -q get dhcp.@dnsmasq[0].confdir || true)" ] || {
 echo 'Existing dnsmasq confdir found; manual integration required'; exit 1;
}
if [ "$(uci -q get firewall.@defaults[0].flow_offloading || echo 0)" = 1 ] || \
   [ "$(uci -q get firewall.@defaults[0].flow_offloading_hw || echo 0)" = 1 ]; then
 echo 'Disable firewall flow offloading before installation'; exit 1
fi
BACKUP="/root/router-vpn-before-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp -a /etc/config "$BACKUP/"
cp -a /etc/crontabs "$BACKUP/" 2>/dev/null || true
cp -a /etc/sysupgrade.conf "$BACKUP/" 2>/dev/null || true
sysupgrade -b "$BACKUP/openwrt-config.private.tar.gz" >/dev/null 2>&1
echo "Backup: $BACKUP"
apk update
apk add xray-core ip-full kmod-nft-tproxy kmod-nft-socket curl jq ca-bundle
mkdir -p /etc/router-vpn/assets /tmp/router-vpn/dnsmasq.d
chmod 700 /etc/router-vpn
chmod 755 /tmp/router-vpn /tmp/router-vpn/dnsmasq.d
cp -R files/etc/. /etc/
cp -R files/usr/. /usr/
chmod 600 /root/subscription.txt /etc/router-vpn/base.json /etc/config/router_vpn
chmod 755 /etc/init.d/router-vpn /usr/sbin/router-vpn-* /usr/libexec/router-vpn-firewall
for name in ru private; do
 curl --connect-timeout 10 --max-time 120 --max-filesize 2097152 -fsS \
  "https://raw.githubusercontent.com/Loyalsoldier/geoip/release/dat/$name.dat" \
  -o "/etc/router-vpn/assets/$name.dat"
done
# Build and validate before changing DNS, routing, firewall or running services.
/usr/sbin/router-vpn-update --build-only
uci set xray.enabled.enabled=1
uci -q delete xray.config.confdir || true
uci -q delete xray.config.conffiles || true
uci add_list xray.config.conffiles=/etc/router-vpn/xray.json
uci set xray.config.datadir=/etc/router-vpn/assets
uci set dhcp.@dnsmasq[0].confdir=/tmp/router-vpn/dnsmasq.d
uci set firewall.router_vpn_reload=include
uci set firewall.router_vpn_reload.type=script
uci set firewall.router_vpn_reload.path=/usr/libexec/router-vpn-firewall
uci set firewall.router_vpn_reload.fw4_compatible=1
uci set firewall.router_vpn_dns=redirect
uci set firewall.router_vpn_dns.name=Router-VPN-DNS
uci set firewall.router_vpn_dns.src=lan
uci set firewall.router_vpn_dns.proto='tcp udp'
uci set firewall.router_vpn_dns.src_dport=53
uci set firewall.router_vpn_dns.dest_port=53
uci set firewall.router_vpn_dns.target=DNAT
uci set firewall.router_vpn_dns.family=ipv4
uci commit xray
uci commit dhcp
uci commit firewall
fw4 check
touch /etc/crontabs/root
grep -qF '/usr/sbin/router-vpn-update' /etc/crontabs/root || \
 echo '17 * * * * /usr/sbin/router-vpn-update >/dev/null 2>&1' >> /etc/crontabs/root
touch /etc/sysupgrade.conf
for path in /etc/router-vpn/ /etc/config/router_vpn /etc/init.d/router-vpn \
 /usr/libexec/router-vpn-firewall /usr/sbin/router-vpn-apply \
 /usr/sbin/router-vpn-check /usr/sbin/router-vpn-monitor \
 /usr/sbin/router-vpn-status /usr/sbin/router-vpn-update \
 /root/subscription.txt /root/wifi.txt; do
 grep -qxF "$path" /etc/sysupgrade.conf || echo "$path" >> /etc/sysupgrade.conf
done
/etc/init.d/firewall reload
/etc/init.d/dnsmasq restart
/etc/init.d/xray enable
/etc/init.d/xray restart
/etc/init.d/cron enable
/etc/init.d/cron restart
/etc/init.d/router-vpn enable
/etc/init.d/router-vpn restart
echo 'Installed. Run router-vpn-status in 20-30 seconds. LAN/Wi-Fi unchanged.'
