#!/bin/bash
# 验证 PON/PPE 硬件卸载 + FTTR VLAN 桥接 + WiFi 双向加速是否生效
# 用法: verify-offload.sh
export SSHPASS="${SSHPASS:-admin}"
SSHOPT="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

sshpass -e ssh $SSHOPT root@192.168.1.1 '
echo "==================== 1. 固件与源码 ===================="
grep -E "DISTRIB_REVISION|DISTRIB_TARGET" /etc/openwrt_release 2>/dev/null
uname -r

echo
echo "==================== 2. NPU / WED 驱动 ===================="
echo "--- 平台设备 ---"
ls /sys/bus/platform/devices/ 2>/dev/null | grep -iE "npu|wed" || echo "  ❌ 无"
echo "--- 固件文件 ---"
ls -la /lib/firmware/airoha/ 2>/dev/null | grep -iE "mt7916|npu" || echo "  ❌ 无"
echo "--- 内核符号 ---"
echo "  airoha_npu/wed 符号数: $(grep -icE "airoha_npu|airoha_wed" /proc/kallsyms 2>/dev/null)"

echo
echo "==================== 3. PPE 卸载（PON 侧）===================="
echo "--- debugfs 挂载 ---"
mount | grep -q debugfs || mount -t debugfs none /sys/kernel/debug 2>/dev/null
echo "--- PPE 目录 ---"
ls /sys/kernel/debug/airoha/ 2>/dev/null || echo "  (无 airoha debugfs)"
echo "--- PPE 条目数（>0 = 硬件转发在工作）---"
for f in /sys/kernel/debug/airoha/ppe/entries /sys/kernel/debug/airoha/ppe 2>/dev/null; do
  [ -e "$f" ] && echo "  $f:" && head -5 "$f" 2>/dev/null
done
echo "--- PPE bind rate ---"
cat /sys/kernel/debug/airoha/ppe/bind_rate 2>/dev/null || true
cat /sys/kernel/debug/airoha/ppe/stats 2>/dev/null | head -10 || true

echo
echo "==================== 4. nft flowtable 卸载状态 ===================="
nft list ruleset 2>/dev/null | grep -A4 "flowtable" | head -20
echo "--- conntrack 硬件卸载计数 ---"
conntrack -L 2>/dev/null | grep -c "OFFLOAD" || echo "  (conntrack 无 OFFLOAD 标记或不可用)"

echo
echo "==================== 5. FTTR 下行口（fttr1..16）===================="
echo "--- 接口 ---"
ip -d link show 2>/dev/null | grep -E "fttr[0-9]+" | head -8
echo "--- 桥接成员 ---"
bridge link show 2>/dev/null | grep -E "fttr" | head -10
echo "--- fttr 方向许可（936 补丁相关）---"
dmesg 2>/dev/null | grep -iE "fttr.*direction|8021ad|802.1ad" | tail -5

echo
echo "==================== 6. WiFi 网卡与 NPU RX ===================="
iw dev 2>/dev/null | grep -E "Interface|ssid" | head -10
echo "--- mt7915e 模块参数 ---"
cat /sys/module/mt7915e/parameters/wed_enable 2>/dev/null | sed "s/^/  wed_enable=/"
cat /sys/module/mt7915e/parameters/npu_enable 2>/dev/null | sed "s/^/  npu_enable=/"
echo "--- dmesg WiFi/NPU 相关 ---"
dmesg 2>/dev/null | grep -iE "mt7915|mt76.*wed|npu.*wlan|rx-only" | tail -10

echo
echo "==================== 7. 内存（RX-only 预留 pkt+ba）===================="
free -m | head -2

echo
echo "==================== 8. CPU 亲和（MT7916 加速相关）===================="
ls /etc/init.d/ 2>/dev/null | grep -iE "mt7916|affinity" || echo "  (无亲和服务)"
cat /proc/interrupts 2>/dev/null | grep -iE "qdma|mt7915|wed" | head -8
'
