#
# Copyright (C) 2026 tinc-one contributors
# This is free software, licensed under the GNU General Public License v2.
#
# 仓库内固化源码（不依赖第三方仓库）：
#   - Lua controller / CBI / view 提供「状态总览 + 表单配置」两个页面
#   - root/etc/init.d/luci_tinc 生成 config.toml 并启动 tincd
#     （故意不叫 tinc，避免和官方 tinc 包自带 /etc/init.d/tinc 抢文件）
#   - menu.d JSON + rpcd ACL 是 ucode 版 LuCI 显示菜单的硬前提
#   - 依赖 tinc 本体：本构建树里 tinc 是 mayipashu/tinc fork 包
#     （packages/tinc），+tinc 让 defconfig 自动把它一起编进来
#

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-tinc
PKG_VERSION:=1.0
PKG_RELEASE:=2

PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=tinc-one contributors

# Pure Lua/JSON payload: must be installable on every target.
PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-tinc
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=LuCI support for tinc VPN
  URL:=https://github.com/mayipashu/tinc
  # luci-compat pulls in the Lua runtime (luci-lua-runtime/ucode-mod-lua) that
  # LuCI's ucode dispatcher needs to load legacy Lua controllers and CBI models.
  # tinc is the mayipashu/tinc fork daemon built alongside this package.
  DEPENDS:=+tinc +luci-base +luci-compat
  PKGARCH:=all
endef

define Package/luci-app-tinc/description
  LuCI web interface to control the tinc mesh VPN daemon:
  node/subnet status, start/stop and single-file config editing.
endef

define Package/luci-app-tinc/conffiles
/etc/config/luci_tinc
endef

define Build/Compile
endef

define Package/luci-app-tinc/install
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./root/etc/init.d/luci_tinc $(1)/etc/init.d/luci_tinc

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DATA) ./root/etc/config/luci_tinc $(1)/etc/config/luci_tinc

	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DATA) ./luasrc/controller/tinc.lua $(1)/usr/lib/lua/luci/controller/tinc.lua

	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/model/cbi
	$(INSTALL_DATA) ./luasrc/model/cbi/tinc.lua $(1)/usr/lib/lua/luci/model/cbi/tinc.lua

	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/view/tinc
	$(INSTALL_DATA) ./luasrc/view/tinc/*.htm $(1)/usr/lib/lua/luci/view/tinc/

	# LuCI's ucode dispatcher builds its menu tree from menu.d JSON, and rpcd
	# refuses the page without a matching ACL grant.  Both were missing, which
	# is why the app installed cleanly but never appeared under Services.
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./root/usr/share/luci/menu.d/luci-app-tinc.json $(1)/usr/share/luci/menu.d/luci-app-tinc.json

	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./root/usr/share/rpcd/acl.d/luci-app-tinc.json $(1)/usr/share/rpcd/acl.d/luci-app-tinc.json
endef

define Package/luci-app-tinc/postinst
#!/bin/sh
rm -f /tmp/luci-indexcache* 2>/dev/null
[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
exit 0
endef

$(eval $(call BuildPackage,luci-app-tinc))
