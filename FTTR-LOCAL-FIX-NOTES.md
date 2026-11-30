# HM2004-DU FTTR 光口掉线修复（本机编译 + 替换）

## 问题根因

`fttrd`（openwrt-fttr）的 `set_gpon_downstream()` 对 FPGA 寄存器
`0x01000004` 做 RMW 后要求**回读完全相等**。但该寄存器的 bit0 由
FMCS FPGA 在下行 PON 引擎运行期间**自行驱动**（非本函数拥有），
因此回读间歇性出现：

```
GPON control readback mismatch: wanted 0x00000002, got 0x00000003
```

调用方（`h3c_hm2004_du/runtime.rs`）将其当作硬件故障触发
`fail_closed()`：光学 owner 锁定在 `OpticalState::Unknown`、激光关闭，
只有显式 reload 能恢复——表现为"用着用着断网"，且接没接光猫都会发生
（FPGA 时钟在跑就会自置 bit0）。

## 修复内容

`patches/fttr/0001-fmcs-only-compare-owned-gpon-control-bits.patch`：
- 写入判定与回读校验**只看本函数拥有的位**（GPON_TX=0x2, GPON_FEC=0x8）
- 硬件自有位既不参与比较，也不写回（避免 W1C 副作用）
- 真正属于 TX/FEC 的失配仍报错，安全性不变

上游基线：`LazuliKao/openwrt-fttr` @ `c6192f6`（2026-11-24）。
冻结 fork：`mayipashu/openwrt-fttr` 分支 `hm2004-stable`（含本修复）。

构建自动应用：`diy-part1.sh` 在克隆 FTTR 后 `patch -p1 -s` 应用到
`$FTTR_FEED_TMP`（找不到补丁只警告，不中断构建）。

## 本机交叉编译（仅重编 fttrd/fttrctl，无需 OpenWrt SDK）

前提：rustup + aarch64-unknown-linux-musl 目标 + musl.cc 交叉工具链。

```bash
export RUSTUP_HOME=/root/rust CARGO_HOME=/root/cargo
export PATH=/root/cargo/bin:/opt/muslcc/aarch64-linux-musl-cross/bin:$PATH
# 注意：项目 .cargo/config.toml 硬编码了 rust-lld + 动态 musl（OpenWrt 专用），
# 本机没有那套库，必须用 --config 覆盖 rustflags
cargo build --release --target aarch64-unknown-linux-musl --bin fttrd --bin fttrctl \
  --config 'target.aarch64-unknown-linux-musl.rustflags=["-C","linker=aarch64-linux-musl-gcc","-C","target-feature=-crt-static","-C","link-arg=-Wl,-Bdynamic"]'
```

关键：
- **必须动态链接**（`-crt-static`）。musl 静态程序不支持 dlopen，
  而 fttrd 靠 dlopen(`libuci.so`) 读配置，静态版会
  `Could not load startup configuration: UCI read failed` 循环重启。
- 产物依赖与设备原版一致：`libgcc_s.so.1` / `libc.so`（musl）。

## 设备替换步骤

```bash
export SSHPASS='admin'
SSHOPT="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=20"
# 备份
sshpass -e ssh $SSHOPT root@192.168.1.1 'mkdir -p /root/fttr-backup
  cp -a /usr/sbin/fttrd /root/fttr-backup/fttrd.orig
  cp -a /usr/sbin/fttrctl /root/fttr-backup/fttrctl.orig'
# 传输（sha256 校验一致后）
sshpass -e scp $SSHOPT <build>/target/aarch64-unknown-linux-musl/release/fttrd \
  <build>/target/aarch64-unknown-linux-musl/release/fttrctl root@192.168.1.1:/tmp/
# 替换 + 启动
sshpass -e ssh $SSHOPT root@192.168.1.1 '/etc/init.d/fttr stop; pkill -9 fttrd
  cp /tmp/fttrd /usr/sbin/fttrd; cp /tmp/fttrctl /usr/sbin/fttrctl
  chmod 755 /usr/sbin/fttrd /usr/sbin/fttrctl
  /etc/init.d/fttr start'
```

## 验证

```bash
fttrctl optical status | grep -oE '"actor_state":"[a-z]+"'   # 应 enabled
logread | grep -c "GPON control readback mismatch"            # 应保持不增长
ps | grep [f]ttrd                                             # PID 应保持稳定（旧版几秒重启一次）
```

实测（2026-11-26）：旧版每 30-60 秒一次 mismatch；替换后连续观察
0 次，PID 稳定存活，`actor_state=enabled`、`tx_enabled=true`。

## 回滚

```bash
cp /root/fttr-backup/fttrd.orig /usr/sbin/fttrd
cp /root/fttr-backup/fttrctl.orig /usr/sbin/fttrctl
/etc/init.d/fttr restart
```

或刷回上一版完整固件（`/root/工作/fw-archive/FTTR1124+NPU942-sysupgrade.itb`）。

## 完整固件构建与固化（2026-11-26 已完成）

Actions Run 45701797590（80 分钟，pbs05/ponwrt master + NPU 补丁 943/942/941 +
FTTR 补丁）构建成功，日志确认 `✅ FTTR GPON 控制位校验补丁已应用`。

产物已刷入设备并验证通过（sysupgrade 保留配置）：
- 固件 sha256 `e7ed31b781b97bfb3856544aefc9faba028fc34b006ee18f00de95a2a01c7e4b`
- 刷后 90 秒 + 10 分钟观察：readback mismatch 恒 0、光口 `actor_state=enabled`
- PLOAM 计数器持续增长、TX errors=0（PON 引擎正常）
- 配置保留：PPPoE、192.168.1.1 LAN 均在
- dmesg 出现 `NPU firmware did not answer the version query` = 942 补丁生效证据
  （NPU 数据面验证需后续 `mt7915_npu_enable=1` 活体测试）

新基线归档：
- `/root/工作/FTTR-FIXED-sysupgrade.itb`
- `/root/工作/FTTR-FIXED-initramfs.itb`
- 旧版固件移入 `/root/工作/fw-archive/`