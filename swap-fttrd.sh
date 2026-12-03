#!/bin/bash
# 用 openwrt-fttr 的 .apk 替换 2004 上的 fttrd，不刷机、只重启 fttr 服务
# 用法: swap-fttrd.sh <openwrt-fttr*.apk> [--no-restart]
set -euo pipefail
PKG="${1:?用法: swap-fttrd.sh <openwrt-fttr*.apk> [--no-restart]}"
NORESTART="${2:-}"
export SSHPASS="${SSHPASS:-admin}"
SSHOPT="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "=== 1. 解开 apk ==="
file "$PKG"
# .apk(v2/ipk 风格) = gzip 包着的 tar，内含 data.tar.gz
tar -xzf "$PKG" -C "$WORK" 2>/dev/null || cp "$PKG" "$WORK/pkg.tar.gz"
if [ -f "$WORK/data.tar.gz" ]; then
  mkdir -p "$WORK/data" && tar -xzf "$WORK/data.tar.gz" -C "$WORK/data"
elif [ -d "$WORK/data" ] || ls "$WORK"/usr >/dev/null 2>&1; then
  echo "  已是展开的 tar"
else
  echo "  尝试直接作为 tar 展开"
  mkdir -p "$WORK/data" && tar -xzf "$PKG" -C "$WORK/data" || true
fi
BIN=$(find "$WORK" -type f -name fttrd | head -1)
[ -n "$BIN" ] || { echo "❌ 包里没找到 fttrd"; find "$WORK" -maxdepth 3 | head -20; exit 1; }
echo "  找到: $BIN  ($(stat -c%s "$BIN") 字节)"
sha256sum "$BIN"

echo "=== 2. 传到 2004 ==="
timeout 180 sshpass -e scp $SSHOPT "$BIN" root@192.168.1.1:/tmp/fttrd.new
timeout 60 sshpass -e ssh $SSHOPT root@192.168.1.1 '
  echo "  设备端 sha256:"; sha256sum /tmp/fttrd.new
  echo "  当前版本:"; ls -la /usr/sbin/fttrd
  cp -a /usr/sbin/fttrd /usr/sbin/fttrd.bak.$(date +%H%M%S) 2>/dev/null || true
  echo "  备份:"; ls -1 /usr/sbin/fttrd.bak.* 2>/dev/null | tail -3
'

echo "=== 3. 安装并重启 fttr ==="
timeout 120 sshpass -e ssh $SSHOPT root@192.168.1.1 '
  set -e
  chmod +x /tmp/fttrd.new
  # 先停服务，避免替换正在运行的二进制
  /etc/init.d/fttr stop 2>/dev/null || true
  sleep 1
  mv /tmp/fttrd.new /usr/sbin/fttrd
  chmod 755 /usr/sbin/fttrd
  ls -la /usr/sbin/fttrd
  if [ "'"$NORESTART"'" = "--no-restart" ]; then
    echo "  (--no-restart，未启动服务)"
  else
    /etc/init.d/fttr start 2>/dev/null || true
    sleep 3
    echo "  进程:"; ps w | grep -c "[f]ttrd"
  fi
'
echo "=== 完成 ==="
