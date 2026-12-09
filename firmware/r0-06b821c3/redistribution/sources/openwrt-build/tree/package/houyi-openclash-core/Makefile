include $(TOPDIR)/rules.mk

PKG_NAME:=houyi-openclash-core
PKG_VERSION:=1.19.34
PKG_RELEASE:=2
PKG_SOURCE:=mihomo-linux-arm64-v$(PKG_VERSION).gz
PKG_SOURCE_URL:=https://github.com/MetaCubeX/mihomo/releases/download/v$(PKG_VERSION)/
PKG_HASH:=daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f
PKG_LICENSE:=GPL-3.0-only

include $(INCLUDE_DIR)/package.mk

# Preserve the official executable byte for byte.
RSTRIP:=:

define Package/houyi-openclash-core
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Mihomo core for OpenClash
  URL:=https://github.com/MetaCubeX/mihomo
  DEPENDS:=@aarch64 +luci-app-openclash
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	gzip -dc $(DL_DIR)/$(PKG_SOURCE) > $(PKG_BUILD_DIR)/clash_meta
endef

define Build/Compile
endef

define Package/houyi-openclash-core/install
	$(INSTALL_DIR) $(1)/etc/openclash/core
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/clash_meta $(1)/etc/openclash/core/clash_meta
endef

$(eval $(call BuildPackage,houyi-openclash-core))
