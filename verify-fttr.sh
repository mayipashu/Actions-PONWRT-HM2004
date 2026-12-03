#!/bin/bash
# 验证 2004(OLT) ↔ 202(ONU) 的 FTTR 注册是否真正打通
# 用法: verify-fttr.sh
export SSHPASS="${SSHPASS:-admin}"
SSHOPT="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

echo "==================== OLT (2004) ===================="
sshpass -e ssh $SSHOPT root@192.168.1.1 '
echo "--- fttr1 状态 ---"
fttrctl status 2>/dev/null | sed -n "/Port   Interface/,+2p"
echo "--- Sub-Gateway ---"
fttrctl status 2>/dev/null | grep -A3 "Sub-Gateway #0" | head -4
echo "--- FPGA 计数器 T0 ---"
fttrctl fpga-diag 0 2>/dev/null | grep -oE "(total_bursts|upstream_no_sop|upstream_drift_timeout|omci_length|downstream_omci_length|upstream_xgem_length|ethernet_crc): [0-9]+" | tr "\n" " "; echo
sleep 15
echo "--- FPGA 计数器 T1(+15s，看 omci_length 是否增长) ---"
fttrctl fpga-diag 0 2>/dev/null | grep -oE "(total_bursts|upstream_no_sop|upstream_drift_timeout|omci_length|downstream_omci_length|upstream_xgem_length|ethernet_crc): [0-9]+" | tr "\n" " "; echo
echo "--- fttr1 载波 / 地址 ---"
cat /sys/class/net/fttr1/carrier 2>/dev/null; ip -4 addr show fttr1 2>/dev/null | grep inet || echo "  (fttr1 无 IPv4)"
echo "--- 桥成员 ---"
bridge link show 2>/dev/null | grep -c fttr
'

echo
echo "==================== ONU (202) ===================="
sshpass -e ssh $SSHOPT root@192.168.1.1 '
ONU="sshpass -p admin ssh -o StrictHostKeyChecking=no root@192.168.2.1"
$ONU "
echo \"--- 上行 FEC 是否启用（应为 0）---\"
dmesg | grep -c \"enabling GPON upstream FEC\"
echo \"--- OMCI ---\"
ubus call xpon.agent omci_status 2>/dev/null | grep -E \"\\\"(mib_sync|channel_up|agent_operational|rx_packets|tx_packets|duplicates|gem_port)\\\"\"
echo \"--- GEM links（非空=业务通路已建）---\"
ubus call xpon.agent links \"{\\\"netdev\\\":\\\"pon0\\\"}\" 2>/dev/null | head -20
echo \"--- pon0 载波 ---\"
cat /sys/class/net/pon0/carrier 2>/dev/null; cat /sys/class/net/pon0/operstate 2>/dev/null
" 2>&1 | grep -vE "Warning|Caution|unknown"
' 2>&1 | grep -v "Warning: Permanently"

echo
echo "==================== 判定 ===================="
echo "✅ 通了的表现：fttr1 carrier=1、OLT omci_length 增长、ONU mib_sync=1、ONU links 非空"
echo "❌ 仍不通：fttr1 carrier=0、omci_length 恒 0、ONU links 空"
