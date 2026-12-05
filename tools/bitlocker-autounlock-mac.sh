#!/usr/bin/env bash
# macOS client: configure BitLocker auto-unlock on an OpenWrt router.
# The router password is typed at the ssh/scp prompts; BitLocker passwords
# are typed on the router side and never stored on this computer.
set -euo pipefail

HOST="${1:-}"
if [ -z "$HOST" ]; then
  DEF="$(route -n get default 2>/dev/null | awk '/gateway:/{print $2; exit}' || true)"
  printf 'OpenWrt 地址 [%s]: ' "${DEF:-192.168.2.1}"
  read -r HOST < /dev/tty
  HOST="${HOST:-${DEF:-192.168.2.1}}"
fi

URL="https://raw.githubusercontent.com/starclctr20-beep/n30pro-openwrt/main/tools/bitlocker-remote-install.sh"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

echo "下载安装脚本…"
curl -fsSL "$URL" -o "$TMP"

echo "上传到路由器（先输一次路由器密码）…"
scp -O -q "$TMP" "root@${HOST}:/tmp/bitlk-install.sh"

echo "开始配置（再输一次路由器密码，然后按提示输入 BitLocker 密码）…"
ssh -t "root@${HOST}" 'sh /tmp/bitlk-install.sh; rm -f /tmp/bitlk-install.sh' < /dev/tty
