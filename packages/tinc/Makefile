#
# Copyright (C) 2007-2021 OpenWrt.org
# Copyright (C) 2026 tinc-one contributors
#
# This is free software, licensed under the GNU General Public License v2.
# See /LICENSE for more information.
#
# tinc fork build: source is pulled from mayipashu/tinc (branch 1.1) instead
# of the upstream tinc-vpn.org tarball.  The fork keeps the 1.1pre18 protocol
# and adds single-file config (tinc up --config), shared-secret authentication,
# auto route advertisement, TCP-only mode and a few more oneline features.
#

include $(TOPDIR)/rules.mk

PKG_NAME:=tinc
PKG_VERSION:=1.1_pre18
PKG_REALVERSION:=1.1pre18
PKG_RELEASE:=6

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://github.com/mayipashu/tinc.git
PKG_SOURCE_VERSION:=121465493777ca39f1484149b7f9fbef0fd26d1b
PKG_SOURCE_DATE:=2026-12-01
PKG_MIRROR_HASH:=skip
# 必须与 PKG_SOURCE_SUBDIR（默认 $(PKG_NAME)-$(PKG_VERSION) = tinc-1.1_pre18）
# 一致：OpenWrt 解包命令是 `tar -C $(PKG_BUILD_DIR)/..`，归档顶层目录名
# 必须正好等于 PKG_BUILD_DIR 的 basename，否则源码会解到多出来的一层
# （tinc-1.1pre18/tinc-1.1_pre18/），meson 就在上级找不到 meson.build。
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

PKG_MAINTAINER:=tinc-one contributors
PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=COPYING
PKG_CPE_ID:=cpe:/a:tinc-vpn:tinc

PKG_INSTALL:=1
PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/meson.mk

define Package/tinc
  SECTION:=net
  CATEGORY:=Network
  DEPENDS:=+kmod-tun +liblzo +libopenssl +librt +zlib
  TITLE:=VPN tunneling daemon
  URL:=https://github.com/mayipashu/tinc
  SUBMENU:=VPN
endef

define Package/tinc/description
  tinc is a Virtual Private Network (VPN) daemon that uses tunnelling and
  encryption to create a secure private network between hosts on the Internet.

  This build uses the mayipashu/tinc fork: single-file config.toml via
  `tinc up --config`, shared-secret authentication, automatic route
  advertisement and TCP-only mode.
endef

MESON_ARGS += \
	-Dcrypto=openssl \
	-Dcurses=disabled \
	-Dreadline=disabled \
	-Ddocs=disabled \
	-Dtests=disabled \
	-Dsystemd=disabled \
	-Dminiupnpc=disabled \
	-Dtunemu=disabled \
	-Dlzo=enabled \
	-Dlz4=disabled \
	-Dzlib=enabled

define Package/tinc/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/sbin/tinc $(1)/usr/sbin/
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/sbin/tincd $(1)/usr/sbin/
	$(INSTALL_DIR) $(1)/etc/init.d/
	$(INSTALL_BIN) files/$(PKG_NAME).init $(1)/etc/init.d/$(PKG_NAME)
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) files/$(PKG_NAME).config $(1)/etc/config/$(PKG_NAME)
	$(INSTALL_DIR) $(1)/etc/tinc
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) files/tinc.upgrade $(1)/lib/upgrade/keep.d/tinc
endef

define Package/tinc/conffiles
/etc/config/tinc
endef

$(eval $(call BuildPackage,tinc))
