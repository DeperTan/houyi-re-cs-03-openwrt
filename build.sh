#!/usr/bin/env bash
set -euo pipefail

recipe=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
tree=${1:?usage: ./build.sh /path/on/linux/filesystem/openwrt [prepare|build]}
phase=${2:-build}
source_sha=06b821c32e235d921ccea387c2032f7aea570591
vendor_sha=37753b786ba019e52815557971160b54b97e8f0b
patch_sha=ae34a43dec533c99292cc521b15da541c0b12b4d0b276da335c51458a065cedf
openclash_sha=e553e82e01c697aefbe1555261a503f425e00ccd
kucat_sha=9a6d6edda6a50355adc6d5f50450acb3c92c332e
kucat_config_sha=e51de5e4f9c98c234777c26948ff454a2ae3dc99

if [[ $(uname -s) != Linux || $EUID == 0 || ! $phase =~ ^(prepare|build)$ ]]; then
    printf 'Run as a regular Linux user with phase prepare or build.\n' >&2
    exit 1
fi
if [[ ! -e "$tree/.git/houyi-build" ]]; then
    if [[ -e "$tree" ]] && { [[ ! -d "$tree" ]] || [[ -n $(find "$tree" -mindepth 1 -maxdepth 1 -print -quit) ]]; }; then
        printf 'Choose an empty directory for the dedicated build tree.\n' >&2
        exit 1
    fi
    git init "$tree"
    git -C "$tree" remote add origin https://github.com/kuncy7/openwrt-nss-edma.git
    touch -- "$tree/.git/houyi-build"
fi
if ! git -C "$tree" rev-parse --verify HEAD >/dev/null 2>&1; then
    timeout 300 git -C "$tree" fetch --depth 1 origin "$source_sha"
    git -C "$tree" checkout --detach "$source_sha"
fi
cd -- "$tree"
if [[ $(git rev-parse HEAD) != "$source_sha" ]]; then
    printf 'Expected OpenWrt NSS commit %s in the isolated build tree.\n' "$source_sha" >&2
    exit 1
fi

mkdir -p -- dl
vendor_patch=dl/pmyy-re-cs-03-nss-$vendor_sha.patch
if [[ ! -f "$vendor_patch" ]]; then
    url=https://raw.githubusercontent.com/pmyy-wt/jdc_re-cs-03/$vendor_sha/patches/re-cs-03_nss-edma.patch
    timeout 90 wget --timeout=20 --tries=4 -O "$vendor_patch.tmp" "$url"
    mv -- "$vendor_patch.tmp" "$vendor_patch"
fi
printf '%s  %s\n' "$patch_sha" "$vendor_patch" | sha256sum -c -

apply_patch_once() {
    local patch=$1
    if ! git apply --reverse --check "$patch" 2>/dev/null; then
        git apply --check "$patch"
        git apply "$patch"
    fi
}

board_data=dl/houyi-board-data.patch
python3 "$recipe/scripts/extract-board-files.py" < "$vendor_patch" > "$board_data"
apply_patch_once "$board_data"
apply_patch_once "$recipe/patches/0001-re-cs-03-board.patch"

# Undo the upstream bench-only debug configuration introduced by b97854b2.
sed -i -e '/^CONFIG_MAGIC_SYSRQ_SERIAL=y$/d' \
    -e '/^CONFIG_MAGIC_SYSRQ_DEFAULT_ENABLE=0x1b6$/d' \
    -e '/^CONFIG_DEVMEM=y$/d' -e '/^# CONFIG_STRICT_DEVMEM is not set$/d' \
    target/linux/qualcommax/ipq50xx/config-default
install -D -m 0755 -- "$recipe/config/firstboot-nss.sh" \
    files/etc/uci-defaults/01-houyi-nss-host-first
install -D -m 0755 -- "$recipe/config/firstboot-network.sh" \
    files/etc/uci-defaults/99-zz-houyi-r1-network
install -m 0644 -- "$recipe/config/feeds.conf" feeds.conf
while read -r _ feed url; do
    feed_dir=feeds/$feed
    revision=${url##*^}
    if [[ ! -d "$feed_dir/.git" ]]; then
        mkdir -p -- "$feed_dir"
        git -C "$feed_dir" init
        git -C "$feed_dir" remote add origin "${url%^*}"
    fi
    if [[ $(git -C "$feed_dir" rev-parse --verify HEAD 2>/dev/null) != "$revision" ]]; then
        git -C "$feed_dir" remote set-url origin "${url%^*}"
        timeout 150 git -C "$feed_dir" fetch --depth 1 origin "$revision"
        git -C "$feed_dir" checkout --detach "$revision"
        ./scripts/feeds update -i "$feed"
    elif [[ ! -s "$feed_dir.index" ]]; then
        ./scripts/feeds update -i "$feed"
    fi
done < "$recipe/config/feeds.conf"

checkout_package() {
    local path=$1 url=$2 revision=$3
    if [[ ! -d "$path/.git" ]]; then
        git init "$path"
        git -C "$path" remote add origin "$url"
    fi
    if [[ $(git -C "$path" rev-parse --verify HEAD 2>/dev/null) != "$revision" ]]; then
        timeout 150 git -C "$path" fetch --depth 1 origin "$revision"
        git -C "$path" checkout --detach "$revision"
    fi
}

checkout_package package/third-party/openclash https://github.com/vernesong/OpenClash.git "$openclash_sha"
checkout_package package/third-party/kucat https://github.com/sirpdboy/luci-theme-kucat.git "$kucat_sha"
checkout_package package/third-party/kucat-config https://github.com/sirpdboy/luci-app-kucat-config.git "$kucat_config_sha"
kucat_menu=package/third-party/kucat/htdocs/luci-static/resources/menu-kucat.js
# Keep saved browser choices and show all installed routes on the first visit.
sed -i "s/^    currentCategory: 'basic',$/    currentCategory: 'allmenu',/" "$kucat_menu"
grep -qx "    currentCategory: 'allmenu'," "$kucat_menu"
kucat_defaults=package/third-party/kucat-config/root/etc
sed -i "s/option gossr 'passwall'/option gossr 'openclash'/" \
    "$kucat_defaults/config/kucat" "$kucat_defaults/uci-defaults/luci-kucat-config"
# OpenClash compiles translations in Build/Prepare using LuCI's host tool.
openclash_makefile=package/third-party/openclash/luci-app-openclash/Makefile
if ! grep -qx 'PKG_BUILD_DEPENDS:=luci-base/host' "$openclash_makefile"; then
    sed -i '/^PKG_BUILD_DIR:=/a PKG_BUILD_DEPENDS:=luci-base/host' "$openclash_makefile"
fi
install -D -m 0644 -- "$recipe/packages/mihomo/Makefile" package/houyi-openclash-core/Makefile

./scripts/feeds install -p nss nss-firmware kmod-qca-nss-drv kmod-qca-nss-ecm \
    kmod-qca-nss-drv-vlan-mgr kmod-qca-nss-drv-pppoe
./scripts/feeds install -p packages bash curl iperf3 mwan3 ruby ruby-yaml samba4-server tailscale unzip wget-ssl
./scripts/feeds install -p luci luci-light luci-compat luci-lua-runtime \
    luci-app-samba4 luci-app-tailscale-community luci-app-mwan3 luci-app-uhttpd luci-app-wol

install -m 0644 -- "$recipe/config/houyi-nss.config" .config
make defconfig
for option in TARGET_qualcommax_ipq50xx_DEVICE_jdcloud_re-cs-03 \
    PACKAGE_nss-tools-dwmac PACKAGE_nss-firmware NSS_FIRMWARE_VERSION_12_2 \
    PACKAGE_MAC80211_NSS_SUPPORT ATH11K_NSS_SUPPORT NSS_DRV_WIFIOFFLOAD_ENABLE \
    PACKAGE_kmod-tun PACKAGE_kmod-inet-diag PACKAGE_kmod-nft-tproxy \
    PACKAGE_dnsmasq-full PACKAGE_dnsmasq_full_nftset PACKAGE_wpad-basic-mbedtls PACKAGE_ucode-mod-math \
    LUCI_LANG_zh_Hans PACKAGE_luci-compat PACKAGE_luci-lua-runtime \
    PACKAGE_luci-theme-kucat PACKAGE_luci-app-kucat-config PACKAGE_luci-app-openclash PACKAGE_houyi-openclash-core \
    PACKAGE_tailscale PACKAGE_luci-app-tailscale-community PACKAGE_luci-app-samba4 \
    PACKAGE_bash PACKAGE_curl PACKAGE_unzip PACKAGE_wget-ssl \
    PACKAGE_luci-app-mwan3 PACKAGE_luci-app-uhttpd PACKAGE_luci-app-wol; do
    grep -qx "CONFIG_$option=y" .config || { printf 'Missing config: %s\n' "$option" >&2; exit 1; }
done
[[ $phase == build ]] || exit 0

secrets_root=${CODEX_SECRETS_DIR:?Set CODEX_SECRETS_DIR to a directory outside the repo and build tree}
mkdir -p -- "$secrets_root"
secrets_root=$(cd -- "$secrets_root" && pwd -P)
case "$secrets_root/" in
    "$recipe/"*|"$(pwd -P)/"*)
        printf 'Keep CODEX_SECRETS_DIR outside the repo and build tree.\n' >&2
        exit 1 ;;
esac
if [[ $secrets_root =~ [[:space:]#\$] ]]; then
    printf 'The signing directory cannot contain spaces, # or $.\n' >&2
    exit 1
fi
tree_id=$(printf '%s' "$(pwd -P)" | sha256sum | cut -d ' ' -f 1)
signing_dir=$secrets_root/houyi-signing/$tree_id
install -d -m 0700 -- "$signing_dir"
signing_makefile=$signing_dir/keys.mk
cat > "$signing_makefile" <<EOF
override BUILD_KEY := $signing_dir/key-build
override BUILD_KEY_APK_SEC := $signing_dir/private-key.pem
override BUILD_KEY_APK_PUB := $signing_dir/public-key.pem
override APK_KEYS := $signing_dir
EOF
export MAKEFILES="$signing_makefile"
make -j"${BUILD_JOBS:-$(nproc)}" V=s world

target=bin/targets/qualcommax/ipq50xx
shopt -s nullglob
images=("$target/"*-jdcloud_re-cs-03-squashfs-factory.bin)
manifests=("$target/"*-jdcloud_re-cs-03.manifest)
if ((${#images[@]} != 1 || ${#manifests[@]} != 1)); then
    printf 'Expected a single RE-CS-03 factory image and manifest.\n' >&2
    exit 1
fi
bash "$recipe/scripts/verify-factory.sh" "${images[0]}"
for package in kmod-qca-dwmac-nss kmod-qca-nss-drv kmod-qca-nss-ecm \
    nss-firmware kmod-ath11k kmod-ath11k-ahb kmod-tun kmod-inet-diag kmod-nft-tproxy \
    dnsmasq-full ucode-mod-math luci-compat luci-lua-runtime luci-theme-kucat \
    luci-app-kucat-config luci-i18n-kucat-config-zh-cn \
    luci-app-openclash houyi-openclash-core tailscale luci-app-tailscale-community \
    luci-i18n-base-zh-cn luci-i18n-tailscale-community-zh-cn \
    samba4-server luci-app-samba4 luci-i18n-samba4-zh-cn \
    mwan3 luci-app-mwan3 luci-i18n-mwan3-zh-cn luci-app-uhttpd luci-app-wol; do
    grep -q "^$package - " "${manifests[0]}" || { printf 'Missing package: %s\n' "$package" >&2; exit 1; }
done

rootfs_list=$(staging_dir/host/bin/unsquashfs4 -l -o $((6 * 1024 * 1024)) "${images[0]}")
staging_dir/host/bin/unsquashfs4 -cat -o $((6 * 1024 * 1024)) \
    "${images[0]}" etc/uci-defaults/99-zz-houyi-r1-network | cmp - "$recipe/config/firstboot-network.sh"
if grep -Eq '/(private-key\.pem|key-build|authorized_keys|dropbear_[^/]*_host_key|tailscaled\.state|02-houyi-wan-management|98-houyi-wan-bootstrap-v2)$' <<< "$rootfs_list"; then
    printf 'Factory image contains private or diagnostic access files.\n' >&2
    exit 1
fi
mihomo_version=$(sed -n 's/^PKG_VERSION:=//p' "$recipe/packages/mihomo/Makefile")
staging_dir/host/bin/unsquashfs4 -cat -o $((6 * 1024 * 1024)) \
    "${images[0]}" etc/openclash/core/clash_meta | cmp - \
    <(gzip -dc "dl/mihomo-linux-arm64-v${mihomo_version}.gz") || {
    printf 'Factory image Mihomo differs from the upstream executable.\n' >&2
    exit 1
}
staging_dir/host/bin/unsquashfs4 -cat -o $((6 * 1024 * 1024)) \
    "${images[0]}" etc/apk/keys/public-key.pem | cmp - "$signing_dir/public-key.pem"

out=${HOUYI_OUTPUT:-"$recipe/out"}
name=re-cs-03-nss-factory.bin
mkdir -p -- "$out"
cp -- "${images[0]}" "$out/$name"
cp -- "${manifests[0]}" "$out/$name.manifest"
for info in config feeds version; do
    cp -- "$target/$info.buildinfo" "$out/$name.$info.buildinfo"
done
(cd -- "$out" && sha256sum "$name" > "$name.sha256")
