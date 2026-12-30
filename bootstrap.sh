#!/bin/sh
# Public entry point. Download to a file, then run; prompts use the SSH terminal.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
[ "$(id -u)" = 0 ] || { echo 'Run as root'; exit 1; }
WORK="$(mktemp -d /tmp/openwrt-vless.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
URL=https://codeload.github.com/Danelskold/openwrt_vless/tar.gz/refs/heads/main
echo 'Downloading OpenWrt VLESS installer...'
if command -v curl >/dev/null; then
 curl --connect-timeout 15 --max-time 120 -fsSL "$URL" -o "$WORK/source.tar.gz"
else
 wget -T 120 -O "$WORK/source.tar.gz" "$URL"
fi
tar -xzf "$WORK/source.tar.gz" -C "$WORK"
cd "$WORK/openwrt_vless-main"
sh setup.sh
