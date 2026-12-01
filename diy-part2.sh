#!/bin/bash
# ================================================================
# diy-part2.sh —— 默认值定制（在 .config 加载之后运行，cwd = ponwrt 根）
#   1) 时区 Asia/Shanghai (CST-8)
#   2) 5G WiFi：CN / auto / HE160
#   3) 概览页 CPU 行：USR/SYS + 每核明细
#   4) 固件版本追加作者与构建时间
# ================================================================

set -euo pipefail

echo "=========================================="
echo "默认值定制：时区 + 5G WiFi (diy-part2.sh)"
echo "=========================================="

# =============================================================
# 可配置：5G 无线参数
# 如需改动，直接改这里即可（编译期常量，会写进 uci-defaults 脚本）
# =============================================================
WIFI_5G_COUNTRY="${WIFI_5G_COUNTRY:-CN}"       # 国家代码（CN = 中国）
WIFI_5G_CHANNEL="${WIFI_5G_CHANNEL:-auto}"     # 信道（auto = 自动选择）
WIFI_5G_HTMODE="${WIFI_5G_HTMODE:-HE160}"      # 160MHz（WiFi6）；回落 HE80
WIFI_5G_FALLBACK="${WIFI_5G_FALLBACK:-HE80}"   # 硬件不支持 160MHz 时的回落值

# 可由 workflow 的 fw_author 输入项覆盖（经 env 注入）；本地单独跑时默认 qwe
FW_AUTHOR="${FW_AUTHOR:-qwe}"
FW_BUILD_TIME="${FW_BUILD_TIME:-}"
FW_DESC_SUFFIX="${FW_DESC_SUFFIX:-}"

echo "配置：5G country=$WIFI_5G_COUNTRY channel=$WIFI_5G_CHANNEL htmode=$WIFI_5G_HTMODE fallback=$WIFI_5G_FALLBACK"
echo "配置：FW_AUTHOR=$FW_AUTHOR"

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
# ---------------------------------------------------------
CFG="package/base-files/files/bin/config_generate"

if [ -f "$CFG" ]; then
  # 兼容 @system[-1]（旧）与 @system[0]（OpenWrt 21+）
  sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
  sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过默认值修改"
fi

# ---------------------------------------------------------
# 2. uci-defaults：即使保留了旧配置也强制刷成中国时区
# ---------------------------------------------------------
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-timezone-cn <<'EOF'
#!/bin/sh
uci -q batch <<'UCI'
set system.@system[0].zonename='Asia/Shanghai'
set system.@system[0].timezone='CST-8'
commit system
UCI
exit 0
EOF
chmod +x files/etc/uci-defaults/99-timezone-cn
echo "✅ uci-defaults 时区脚本已写入"

# ---------------------------------------------------------
# 3. 补上亚洲时区数据库包（LuCI 显示与时区切换需要）
# ---------------------------------------------------------
if [ -f .config ]; then
  sed -i '/^CONFIG_PACKAGE_zoneinfo-asia=/d; /^# CONFIG_PACKAGE_zoneinfo-asia is not set/d' .config
  echo "CONFIG_PACKAGE_zoneinfo-asia=y    # 亚洲时区数据库（中国时区需要）" >> .config
  echo "✅ zoneinfo-asia 已加入 .config"

  # libffi：见 diy-part1.sh 的同名段落。源码树原本没有这个包，
  # python3(3.14) 的 _ctypes 却必须要它的 ffi.h / libffi.pc，
  # 缺了就 fatal error 拖垮 world。这里显式打开 target 版，
  # 让 Build/InstallDev 把头文件装进 staging_dir。
  sed -i '/^CONFIG_PACKAGE_libffi=/d; /^# CONFIG_PACKAGE_libffi is not set/d' .config
  echo "CONFIG_PACKAGE_libffi=y           # python3 _ctypes 需要 ffi.h / libffi.pc" >> .config
  echo "✅ libffi 已加入 .config"
fi

# ---------------------------------------------------------
# 4. 5G WiFi：CN / auto / HE160
#   分两层：编译期改 detect 脚本默认值（best effort，各版本路径不同）；
#   运行期用 uci-defaults 首启强制刷（主要手段，保留配置升级也生效，且自带
#   「wireless 尚未生成就先 wifi config」的逻辑）。
# ---------------------------------------------------------

# ---- 4a. 编译期：改 detect 脚本默认值（best effort） ----
DETECT_SCRIPT=""
for cand in \
  "package/kernel/mac80211/files/lib/wifi/mac80211.sh" \
  "package/kernel/mac80211/files/lib/wifi/mac80211.uc" \
  "package/network/services/hostapd/files/lib/wifi/mac80211.sh"; do
  [ -f "$cand" ] && { DETECT_SCRIPT="$cand"; break; }
done

if [ -n "$DETECT_SCRIPT" ]; then
  # 5G（11a / band 5g）的默认信道改成 auto
  sed -i "s/option channel '36'/option channel 'auto'/g" "$DETECT_SCRIPT"
  sed -i "s/option channel='36'/option channel='auto'/g" "$DETECT_SCRIPT"
  echo "✅ detect 脚本默认信道 -> auto ($DETECT_SCRIPT)"
else
  echo "::warning::未找到无线 detect 脚本，跳过编译期默认值修改（由 uci-defaults 兜底）"
fi

# ---- 4b. 运行期：uci-defaults 首启强制刷 ----
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/96-wifi-5g-cn <<UCEOF
#!/bin/sh
# 5G WiFi 默认值：国家码 CN、信道 auto、频宽 160MHz
# 由 diy-part2.sh 生成（编译期常量注入）

COUNTRY='$WIFI_5G_COUNTRY'
CHANNEL='$WIFI_5G_CHANNEL'
HTMODE='$WIFI_5G_HTMODE'
FALLBACK='$WIFI_5G_FALLBACK'

log() { logger -t wifi-5g "\$@"; }

# uci-defaults 可能在 wifi config 之前执行 —— 没生成就先生成
if [ ! -f /etc/config/wireless ]; then
	command -v wifi >/dev/null 2>&1 && wifi config >/dev/null 2>&1
fi
[ -f /etc/config/wireless ] || { log "未找到 /etc/config/wireless，跳过"; exit 0; }

# 检测该 phy 是否支持 160MHz（兼容 "160 MHz" 与 "80+80 MHz" 两种表述）
support_160() {
	local phy="\$1"
	[ -z "\$phy" ] && return 1
	command -v iw >/dev/null 2>&1 || return 1
	iw phy "\$phy" info 2>/dev/null | grep -qE '160 MHz|80\+80 MHz' || return 1
	return 0
}

changed=0
for dev in \$(uci -q show wireless | sed -n 's/^wireless\.\([A-Za-z0-9_-]*\)=wifi-device\$/\1/p'); do
	band="\$(uci -q get wireless.\$dev.band 2>/dev/null)"
	hwmode="\$(uci -q get wireless.\$dev.hwmode 2>/dev/null)"

	# 只处理 5G：新版用 band='5g'，旧版用 hwmode='11a'
	is5g=0
	[ "\$band" = "5g" ] && is5g=1
	[ -z "\$band" ] && [ "\$hwmode" = "11a" ] && is5g=1
	[ "\$is5g" = "0" ] && continue

	# 频宽：确认不支持 160MHz 才回落
	# 取不到 phy 名时不检测（保持 HTMODE）—— 避免无 phy 选项的 radio 被误判回落
	ht="\$HTMODE"
	phy="\$(uci -q get wireless.\$dev.phy 2>/dev/null)"
	if [ -n "\$phy" ] && ! support_160 "\$phy"; then
		ht="\$FALLBACK"
		log "\$dev：未检测到 160MHz 能力，回落为 \$ht"
	fi

	uci -q set wireless.\$dev.country="\$COUNTRY"
	uci -q set wireless.\$dev.country_ie='1'
	uci -q set wireless.\$dev.channel="\$CHANNEL"
	uci -q set wireless.\$dev.htmode="\$ht"

	log "\$dev：country=\$COUNTRY channel=\$CHANNEL htmode=\$ht"
	changed=1
done

if [ "\$changed" = "1" ]; then
	uci -q commit wireless
	# 重载而非重启：避免首启期间无线中断后不可恢复
	command -v wifi >/dev/null 2>&1 && wifi reload >/dev/null 2>&1 || true
	log "已提交 wireless 配置"
else
	log "未找到 5G radio，未做任何修改"
fi

exit 0
UCEOF
chmod +x files/etc/uci-defaults/96-wifi-5g-cn
echo "✅ uci-defaults 5G WiFi 脚本已写入（country=$WIFI_5G_COUNTRY channel=$WIFI_5G_CHANNEL htmode=$WIFI_5G_HTMODE）"

# ---- 4c. 确保 hostapd 支持 160MHz / 11ax ----
# wpad-openssl = 完整版 hostapd，支持 HE160；
# 若用的是 wpad-basic / hostapd-basic（精简版），160MHz 可能不生效。
if [ -f .config ]; then
  if grep -qE "^CONFIG_PACKAGE_(wpad-basic|hostapd-basic)=y" .config; then
    echo "::warning::检测到精简版 wpad/hostapd-basic，160MHz 可能不支持"
  fi
  # 无线工具：uci-defaults 里的能力检测需要 iw
  if ! grep -q "^CONFIG_PACKAGE_iw=y" .config; then
    sed -i '/^CONFIG_PACKAGE_iw=/d; /^# CONFIG_PACKAGE_iw is not set/d' .config
    echo "CONFIG_PACKAGE_iw=y                       # 无线命令行工具（160MHz 能力检测需要）" >> .config
    echo "✅ iw 已加入 .config"
  fi
fi

# ---------------------------------------------------------
# 5. 概览页「CPU 使用率（%）」行：USR/SYS + 每核明细
#   luci 原本是 popen("top -n1 | awk ...") 的单值。这里只把它改指到
#   files/sbin/cpuusage，前端 10_system.js 与 ACL 都不动。
#   纯显示层：找不到目标只 warning，不让它把几小时的构建搞挂。
# ---------------------------------------------------------
PATCH_CPUUSAGE="$(dirname "$0")/scripts/patch-luci-cpuusage.sh"
if [ -f "$PATCH_CPUUSAGE" ]; then
  PONWRT_DIR=. bash "$PATCH_CPUUSAGE" || true
else
  echo "::warning::未找到 $PATCH_CPUUSAGE，跳过概览页 CPU 使用率行定制"
fi

[ -z "$FW_BUILD_TIME" ] && FW_BUILD_TIME="$(TZ="${TZ:-Asia/Shanghai}" date '+%Y-%m-%d %H:%M')"

VER_CODE="$(sed -n 's/^CONFIG_VERSION_CODE="\(.*\)"$/\1/p' .config 2>/dev/null || true)"
if [ -n "$VER_CODE" ]; then
  DESC_BODY='%D %V %C'
else
  DESC_BODY='%D %V'
fi
[ -z "$FW_DESC_SUFFIX" ] && FW_DESC_SUFFIX="· ${FW_AUTHOR} · ${FW_BUILD_TIME}"

RELEASE_TPL="package/base-files/files/etc/openwrt_release"
OSREL_TPL="package/base-files/files/usr/lib/os-release"

# 用 perl + 环境变量传替换文本：作者名/后缀里带 / | # & 都不会搞坏语法
# （直接 sed "s|...|${FW_DESC_SUFFIX}|" 遇到这些字符会炸）
FW_DESC_LINE="DISTRIB_DESCRIPTION='${DESC_BODY} ${FW_DESC_SUFFIX}'"
OSREL_LINE="OPENWRT_RELEASE=\"${DESC_BODY} ${FW_DESC_SUFFIX}\""
export FW_DESC_LINE OSREL_LINE

if [ -f "$RELEASE_TPL" ]; then
  # 只替换 DISTRIB_DESCRIPTION 行，不动 DISTRIB_ID / DISTRIB_RELEASE 等其它行
  perl -i -pe 's/^DISTRIB_DESCRIPTION=.*/$ENV{FW_DESC_LINE}/' "$RELEASE_TPL"
  echo "✅ 固件版本模板 -> $FW_DESC_LINE"
else
  echo "::warning::未找到 $RELEASE_TPL，固件版本不会带构建信息"
fi

# os-release 同步（部分工具/LuCI 版本读它；%B 只是 SOURCE_DATE_EPOCH 时间戳，不好看）
if [ -f "$OSREL_TPL" ]; then
  perl -i -pe 's/^OPENWRT_RELEASE=.*/$ENV{OSREL_LINE}/' "$OSREL_TPL"
  echo "✅ os-release 同步 -> $OSREL_LINE"
fi

# 用 -f 不要用 -x：git checkout / Windows 打包会丢可执行位，-x 判失败会静默整段跳过。
# 末尾 || true：本文件开头是 set -euo pipefail，被 source 的子脚本里任何一步
# 返回非 0 都会让这里当场退出，后面的步骤全不执行且整轮构建中断。
# 加密是可选增强，不该有能力搞挂构建。
[ -f scripts/diy-part2-crypto.sh ] && . ./scripts/diy-part2-crypto.sh || true

echo "🎉 diy-part2.sh 执行完毕 (author=$FW_AUTHOR)"

# =========================================================
# =========================================================
# 9. WiFi→PON 硬件转发（WED/NPU）—— HM2004-DU
#
#    源码基座要求：czghzh/ponwrt（或已含等价 WED/NPU/mt76 补丁的 fork）。
#    该基座已自带：
#      · 内核补丁 990-01/990-02/992/993/994/995（WED v1 + MT7916 RX-only NPU）
#      · an7581.dtsi 的 wed0/wed1 节点 + eth{airoha,wed}
#      · mt76 补丁 133/134（NPU RX 启动时序 + 98K 适配）
#      · airoha-en7581-mt7916-npu-firmware 固件包
#      · CONFIG_NET_AIROHA_SOC_WED / CONFIG_NET_AIROHA_NPU 内核符号
#      · MT7916 CPU 亲和脚本
#
#    本脚本只补 h3c_hm2004-du 专属的 DTS RX-only 叠加层（npu_pkt/npu_ba
#    保留内存 + firmware-name + airoha,npu-mt7916-rx）。不再注入任何内核
#    /mt76 补丁——旧 wed-cpu-ppe 方案与新源的双向方案会冲突。
#
#    开关：ADD_NPU_OFFLOAD=true 才注入。
# =========================================================
if [ "${ADD_NPU_OFFLOAD:-false}" = "true" ]; then
  DTS="target/linux/airoha/dts/an7581-h3c-hm2004-du.dts"
  DTSI_NAME="an7581-h3c-hm2004-du-npu.dtsi"
  DTSI_SRC="$GITHUB_WORKSPACE/npu-local-hold/$DTSI_NAME"

  if [ ! -f "$DTS" ]; then
    echo "::warning::未找到 $DTS，跳过 NPU RX-only 注入"
  elif grep -qE "npu-mt7916-wlan|npu-mt7916" "$DTS" 2>/dev/null; then
    # qwe-qaq/ponwrt 等新 fork 的 h3c DTS 已直接 include
    # an7581-npu-mt7916-wlan.dtsi（官方 RX-only 叠加层），再注入会重复
    # 声明 npu_pkt/npu_ba 节点导致 dtc 报错。
    echo "✅ 源码已内置 MT7916 NPU WLAN 叠加层（an7581-npu-mt7916-wlan.dtsi），跳过手写注入"
    grep -n "npu-mt7916-wlan" "$DTS" | head -2
  elif [ ! -f "$DTSI_SRC" ]; then
    echo "::warning::未找到叠加层 $DTSI_SRC，跳过 NPU RX-only 注入"
  elif grep -q "$DTSI_NAME" "$DTS"; then
    echo "ℹ NPU RX-only 叠加层已存在，跳过"
  else
    # 在 an7581.dtsi 的 include 之后插入叠加层 include
    perl -i -pe "s|(#include \"an7581\.dtsi\")|\$1\n#include \"$DTSI_NAME\"| unless \$done; \$done=1 if /#include \"an7581\\.dtsi\"/" "$DTS"
    cp "$DTSI_SRC" "target/linux/airoha/dts/$DTSI_NAME"
    echo "✅ NPU RX-only 叠加层已注入：$DTSI_NAME"
    grep -n "an7581.*dtsi" "$DTS" | head -3
  fi
else
  echo "ℹ ADD_NPU_OFFLOAD != true，保持默认（无 WiFi 硬件转发）"
fi

# ---------------------------------------------------------
# A 方案脚本执行位兜底：git checkout 可能丢 exec bit，
# workflow 只 chmod 了 files/sbin 与 uci-defaults，
# 我们的 hotplug 脚本与 pin 脚本在这里补齐。
# ---------------------------------------------------------
# cwd = OpenWrt 根，files/ 是 workflow 步骤 6 已拷贝的 overlay
[ -d "files/etc/hotplug.d/net" ] && \
  chmod +x files/etc/hotplug.d/net/* 2>/dev/null || true
[ -f "files/usr/sbin/pin-wifi-cpus.sh" ] && \
  chmod +x files/usr/sbin/pin-wifi-cpus.sh 2>/dev/null || true

# =========================================================
# 10. PPE 硬件转发稳定性修复（C 方案）—— 独立于 NPU 实验
#    来源：wuziwei/ponwrt-ZN504-HG5585F（恩山帖 8497992）
#
#    该作者在同款 AN7581+MT7916 的 HG5585F 上深度调试 PPE 后
#    产出的 8 个补丁，修复上游 airoha_ppe 的真实 bug：
#      931  PON-WAN IPv6 PPPoE 流卸载死锁（L3 误跌 L2 子流 +
#           PPPoE Session ID 被清零 → NPU 端口 6 黑洞）
#      932  网桥 FDB 端口卸载
#      941  NPU 固件信息缓存 + IPv6 SMAC 元数据解码
#      947  LAN/WAN SRAM 拥塞初始化
#      951  网桥 fastpath TTL 保留
#
#    这些修复对「PON-有线」方向的 PPE 硬件转发直接受益，
#    与 NPU 实验无关、默认启用，可用 ADD_PPE_FIXES=false 关闭。
#
#    A 方案（四核亲和脚本 + RPS）不需要构建期处理：
#    files/ overlay 会随固件自动打包。
# =========================================================
if [ "${ADD_PPE_FIXES:-true}" = "true" ]; then
  KVER_P="$(sed -n 's/^KERNEL_PATCHVER:=//p' target/linux/airoha/Makefile 2>/dev/null || echo 6.18)"
  KPATCH_DIR_P="target/linux/airoha/patches-${KVER_P}"
  PPE_FIX_SRC="$GITHUB_WORKSPACE/patches/airoha/ppe-fixes"

  # 现代 fork（czghzh/ponwrt、qwe-qaq/ponwrt 等）已把 PPE/NPU 修复内置进
  # patches-6.18，且编号与我们的旧补丁不同（例如 qwe-qaq 的 932 是
  # "trace PPE rule removal"，不是我们的 "bridge fdb port"）。用它们独有的
  # 标志补丁做探针：命中即说明源码已自带完整 PPE 修复，跳过注入。
  if [ -f "$KPATCH_DIR_P/936-net-airoha-ppe-support-8021ad-and-fttr-vlan-bridge.patch" ] \
     || [ -f "$KPATCH_DIR_P/991-net-airoha-ppe-direct-cpu-programming-for-AN7581.patch" ] \
     || [ -f "$KPATCH_DIR_P/932-net-airoha-ppe-support-bridge-fdb-port-offload.patch" ]; then
    echo "ℹ 源码已内置 PPE 修复补丁（检测到 936/991/932 标志补丁），跳过注入"
  elif [ -d "$KPATCH_DIR_P" ] && [ -d "$PPE_FIX_SRC" ]; then
    n=0
    for pf in "$PPE_FIX_SRC"/*.patch; do
      [ -f "$pf" ] || continue
      # 941-01 与 401 / 404 改的是同一段版本查询代码：
      #   · 401 把无条件 if 改成 条件 if + version_check 标签；
      #   · 404 把该 if 包进「等 MIB31 签名 + 重试」循环。
      # 无论走哪条路，941-01 期望的旧上下文都已不存在 → quilt 必然失败
      # （2026-11-26 本地 quilt 全链实测确认）。它只额外提供 fw_version
      # sysfs（读不到时 ENODATA），与 WiFi→PON 转发无关，故一律跳过。
      bname="$(basename "$pf")"
      if [ "$bname" = "941-01-net-airoha-npu-expose-cached-firmware-info.patch" ]; then
        echo "ℹ 跳过 $bname（与 401/404 的版本查询块互斥）"
        continue
      fi
      cp "$pf" "$KPATCH_DIR_P/"
      n=$((n+1))
    done
    echo "✅ PPE 修复补丁已注入：$n 个（931/932/941/947/951 系列）"
    # 注：与 400 的 hunk 不重叠（400 在 wlan_init_memory:539，
    #     941-01 在 regmap_config:722 与 probe:833），可共存
  else
    echo "::warning::PPE 修复补丁未注入（目录缺失：$KPATCH_DIR_P 或 $PPE_FIX_SRC）"
  fi
else
  echo "ℹ ADD_PPE_FIXES != true，跳过 PPE 修复补丁"
fi
