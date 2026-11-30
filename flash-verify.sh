#!/bin/bash
# 刷入含 FTTR 修复的完整固件并验证（保留设备配置）
# 用法: flash-verify.sh <sysupgrade.itb> [--yes]
set -euo pipefail
FW="${1:?固件路径}"
AUTO="${2:-}"
export SSHPASS='admin'
SSHOPT="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20"

echo "=== 1. 校验固件 sha256 ==="
sha256sum "$FW" | awk '{print "  "$1}'

echo "=== 2. 传输到设备 ==="
sshpass -e scp $SSHOPT "$FW" root@192.168.1.1:/tmp/fw.itb

echo "=== 3. 设备端校验 ==="
timeout 40 sshpass -e ssh $SSHOPT root@192.168.1.1 'sha256sum /tmp/fw.itb'

echo "=== 4. 刷入（sysupgrade 默认保留 /etc/config 配置）==="
echo "   提示: 刷机后设备重启，SSH 会断连约 2-3 分钟"
if [ "$AUTO" != "--yes" ]; then
  read -r -p "   确认刷入? [y/N] " ans
  if [ "$ans" != "y" ]; then echo "已取消"; exit 1; fi
fi
# sysupgrade 不带 -n = 保留系统配置（PPPoE/WiFi 等），只重置系统区
sshpass -e ssh $SSHOPT "sysupgrade --backup /tmp/backup.tgz /tmp/fw.itb || sysupgrade /tmp/fw.itb" 2>&1 | tail -3 || echo "  连接已断（正常，设备重启中）"

echo "=== 5. 等待重启完成（约 2-3 分钟）==="
UP=0
for i in $(seq 1 36); do
  sleep 5
  if sshpass -e ssh $SSHOPT -o ConnectTimeout=5 root@192.168.1.1 'echo up' 2>/dev/null | grep -q up; then
    echo "  ✅ 设备已上线（等待 ${i}x5s）"
    UP=1
    break
  fi
done
[ "$UP" = "1" ] || { echo "  ❌ 设备未在预期时间内上线，请检查"; exit 1; }

echo "=== 6. 验证 ==="
timeout 60 sshpass -e ssh $SSHOPT root@192.168.1.1 '
echo "--- 固件版本 ---"; cat /etc/openwrt_release 2>/dev/null | grep -E "DESCRIPTION|REVISION" | head -2
echo "--- fttrd 版本痕迹（含 mismatch 字符串属正常，看启动日志）---"
ls -la /usr/sbin/fttrd | awk "{print \"  大小: \"\$5}"
echo "--- 光口状态（关键：enabled + 无 fail_closed）---"
fttrctl optical status 2>&1 | grep -oE "\"actor_state\":\"[a-z]+\"|\"status\":\"[a-z]+\"|\"tx_enabled\":(true|false)" | sort -u
echo "--- readback mismatch 计数（0=修复在工作）---"
logread | grep -c "GPON control readback mismatch"
echo "--- 主网络 ---"
ip -4 addr show br-lan 2>/dev/null | grep inet | head -1
echo "--- PPPoE 配置是否保留 ---"
uci get network.wan.proto 2>/dev/null || echo "  （无 wan 段或已重置）"'