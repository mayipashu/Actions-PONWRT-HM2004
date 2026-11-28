#
# luci-app-rtp2httpd —— 仓库内固化源码
#
# 取自 mayipashu/rtp2httpd @ 687c125 的 openwrt-support/luci-app-rtp2httpd，
# 与上游的区别：高级页新增「代理频道台标（proxy_logo）」开关且默认开启。
# 上游原版 Makefile 从 git 描述推版本号，这里直接钉死，免得脱离 git 后退化成日期。
#
# diy-part1.sh 会先删掉 feeds/luci 里的同名应用，再拷本目录进 package/custom，
# 避免同名 Package 被索引两次。
#
include $(TOPDIR)/rules.mk

PKG_VERSION:=3.17.2
PKG_RELEASE:=2

LUCI_TITLE:=LuCI Support for rtp2httpd
LUCI_DEPENDS:=+rtp2httpd

PKG_MAINTAINER:=Stackie Jia <jsq2627@gmail.com>
PKG_LICENSE:=GPL-2.0-or-later

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
