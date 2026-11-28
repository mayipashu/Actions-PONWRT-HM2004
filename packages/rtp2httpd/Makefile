#
# rtp2httpd —— 用本人仓库（mayipashu/rtp2httpd）的源码编译
#
# 与 feeds/packages/net/rtp2httpd（官方 3.16.0）的区别只有「源码地址」：
#   - 源码：https://github.com/mayipashu/rtp2httpd @ 687c125c29ba（v3.17.2 + proxy-logo 默认开）
#     该 commit 已把定制播放器 Web UI 重新生成进 src/embedded_web_data.h，
#     因此编译阶段不需要 node / pnpm，直接 gcc 编即可。
#   - 本目录的 files/ 是固件实际安装的 init/config，已默认开启 --proxy-logo；
#     LuCI 应用同样在本仓库 packages/luci-app-rtp2httpd/，不再走 feeds/luci。
#
# diy-part1.sh 会先删掉 feeds 里同名的官方包，再把本目录拷进 package/custom，
# 避免同名 Package 被索引两次（否则实际编进去的是哪份取决于扫描顺序）。
#
include $(TOPDIR)/rules.mk

PKG_NAME:=rtp2httpd
PKG_VERSION:=3.17.2
PKG_RELEASE:=2

PKG_MAINTAINER:=Stackie Jia <jsq2627@gmail.com>
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=LICENSE

# 固定到带定制 Web UI 的 commit（tar.gz 的 sha256 已本地校验）
PKG_SOURCE_REF:=687c125c29ba1f9fb750c91399eea4cacdca764d
PKG_SOURCE:=rtp2httpd-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/mayipashu/rtp2httpd/tar.gz/$(PKG_SOURCE_REF)?
PKG_HASH:=f80196f4ea20a8ba17f7f881f70b68b52db9e32b4f361e6952f220a74e79976b

# codeload 归档的顶层目录名等于「请求里的 ref 字符串」：
#   - 传短 sha（687c125）时，缓存命中与否会分别给出 rtp2httpd-687c125 和
#     rtp2httpd-<完整sha> 两种顶层名，tarball 的 sha256 也随之不同 → 构建随机失败
#   - 传完整 40 位 sha 时，顶层名固定为 rtp2httpd-<完整sha>，字节级稳定
# 所以 PKG_SOURCE_REF 必须是完整 sha，PKG_BUILD_DIR 与解压目录才对得上。
PKG_BUILD_DIR:=$(BUILD_DIR)/rtp2httpd-$(PKG_SOURCE_REF)

include $(INCLUDE_DIR)/package.mk

define Package/rtp2httpd
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Multicast RTP/RTSP to Unicast HTTP stream converter
  URL:=https://rtp2httpd.com/en/
endef

define Package/rtp2httpd/description
  rtp2httpd converts RTP/UDP/RTSP media into http stream.
  It acts as a tiny HTTP server. When client connect,
  pre-configured multicast RTP service is choosen by URL.
  Program then join pre-configured multicast address and translate
  incoming RTP data to HTTP stream.
endef

# 源码清单对应上游 CMakeLists.txt 的 COMMON_SOURCES + Linux poller。
# 这里显式列出而不是 $(wildcard)：Makefile 解析发生在解压之前，wildcard 会
# 被固化成空列表，首次编译直接 "no input files"。
RTP2HTTPD_SOURCES := \
	src/rtp2httpd.c \
	src/supervisor.c \
	src/pid_file.c \
	src/configuration.c \
	src/access_log.c \
	src/http.c \
	src/http_headers.c \
	src/http_fetch.c \
	src/service.c \
	src/url_template.c \
	src/rtp.c \
	src/rtp_reorder.c \
	src/rtp_fec.c \
	src/rs_fec.c \
	src/multicast.c \
	src/fcc.c \
	src/fcc_telecom.c \
	src/fcc_huawei.c \
	src/stream.c \
	src/rtsp.c \
	src/http_chunked_decoder.c \
	src/http_proxy.c \
	src/http_proxy_rewrite.c \
	src/stun.c \
	src/snapshot.c \
	src/timezone.c \
	src/status.c \
	src/connection.c \
	src/worker.c \
	src/unix_socket.c \
	src/buffer_pool.c \
	src/send_queue.c \
	src/m3u.c \
	src/epg.c \
	src/embedded_web.c \
	src/utils.c \
	src/poller_epoll.c \
	src/vendor/hashmap/hashmap.c \
	src/vendor/md5/md5.c \
	src/vendor/picohttpparser/picohttpparser.c

# 两个可能的源码目录（codeload 解压行为在 buildroot 版本间有差异）
RTP2HTTPD_SRC1 := $(PKG_BUILD_DIR)
RTP2HTTPD_SRC2 := $(PKG_BUILD_DIR)/rtp2httpd-$(PKG_SOURCE_REF)

# 预展开源文件完整路径（避免 recipe 中 shell 变量被 make 错误展开）
RTP2HTTPD_SRC_FILES1 := $(addprefix $(RTP2HTTPD_SRC1)/,$(RTP2HTTPD_SOURCES))
RTP2HTTPD_SRC_FILES2 := $(addprefix $(RTP2HTTPD_SRC2)/,$(RTP2HTTPD_SOURCES))

define Build/Compile
	$(INSTALL_DIR) $(PKG_INSTALL_DIR)/usr/bin
	@if [ -f "$(RTP2HTTPD_SRC1)/src/rtp2httpd.c" ]; then \
		cd "$(RTP2HTTPD_SRC1)" && $(TARGET_CC) $(TARGET_CFLAGS) -std=c11 -D_GNU_SOURCE \
			-DSYSCONFDIR='"/etc"' -DPACKAGE='"rtp2httpd"' -DVERSION='"$(PKG_VERSION)"' \
			-O3 -fstack-protector-strong \
			-I src -o $(PKG_INSTALL_DIR)/usr/bin/rtp2httpd \
			$(RTP2HTTPD_SRC_FILES1) \
			-lpthread -lm; \
	elif [ -f "$(RTP2HTTPD_SRC2)/src/rtp2httpd.c" ]; then \
		cd "$(RTP2HTTPD_SRC2)" && $(TARGET_CC) $(TARGET_CFLAGS) -std=c11 -D_GNU_SOURCE \
			-DSYSCONFDIR='"/etc"' -DPACKAGE='"rtp2httpd"' -DVERSION='"$(PKG_VERSION)"' \
			-O3 -fstack-protector-strong \
			-I src -o $(PKG_INSTALL_DIR)/usr/bin/rtp2httpd \
			$(RTP2HTTPD_SRC_FILES2) \
			-lpthread -lm; \
	else \
		echo "ERROR: rtp2httpd 源码未解压到 $(RTP2HTTPD_SRC1) 或 $(RTP2HTTPD_SRC2)" >&2; \
		ls -la "$(RTP2HTTPD_SRC1)" >&2 2>/dev/null || true; \
		exit 1; \
	fi
endef

define Package/rtp2httpd/conffiles
/etc/config/rtp2httpd
endef

define Package/rtp2httpd/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/rtp2httpd $(1)/usr/bin/
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/rtp2httpd.config $(1)/etc/config/rtp2httpd
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/rtp2httpd.init $(1)/etc/init.d/rtp2httpd
endef

$(eval $(call BuildPackage,rtp2httpd))