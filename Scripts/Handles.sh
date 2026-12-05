#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

FEEDS_PATH="./feeds"
PACKAGE_PATH="./package"

#修补命令统一入口：FIX <名称> <守卫目录> <命令...>
#守卫目录不存在时直接跳过，保证在 bash -e 下不中断
FIX() {
	local NAME=$1
	local GUARD=$2
	shift 2

	[ -d "$GUARD" ] || [ -f "$GUARD" ] || return 0

	echo " "
	if "$@"; then
		echo "$NAME has been fixed!"
	else
		echo "$NAME fix failed; continuing!"
	fi
}

#关闭GnuTLS的TPM2自动探测，避免引入未声明的TSS2依赖
GNUTLS_FILE="$FEEDS_PATH/packages/libs/gnutls/Makefile"
FIX "gnutls" "$GNUTLS_FILE" sed -i '/package.mk/a CONFIGURE_ARGS += --without-tpm2' "$GNUTLS_FILE"

#修改argon主题字体和颜色
ARGON_FILE="$PACKAGE_PATH/luci-theme-argon/luci-app-argon-config/root/etc/config/argon"
FIX "theme-argon" "$ARGON_FILE" sed -i "s/primary '.*'/primary '#31a1a1'/g; s/'0.2'/'0.5'/g; s/'none'/'bing'/g; s/'600'/'normal'/g" "$ARGON_FILE"

#修改aurora菜单式样
AURORA_PATH="$PACKAGE_PATH/luci-app-aurora-config/root/usr/share/aurora"
FIX "theme-aurora" "$AURORA_PATH" find "$AURORA_PATH" -type f -name '*.template' -exec sed -i \
	"s/nav_type '.*'/nav_type 'dropdown'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" {} +

#修改natmapt菜单位置
NATMAPT_FILE="$PACKAGE_PATH/luci-app-natmapt/root/usr/share/luci/menu.d/luci-app-natmap.json"
FIX "natmapt" "$NATMAPT_FILE" sed -i "s/network/services/g" "$NATMAPT_FILE"

# ==========================================
# 1. 修复框架权限
# ==========================================
chmod +x /home/runner/work/*/*/.github/scripts/collect-build-reports.sh 2>/dev/null || true

# ==========================================
# 2. 硬改适配：2G 内存 + 506.5M UBI
# ==========================================
DTS_FILE="target/linux/mediatek/dts/mt7986a-netcore-n60-pro.dts"
if [ -f "$DTS_FILE" ]; then
    echo "开始修改 N60 Pro 设备树..."
    sed -i 's/reg = <0 0x40000000 0 0x20000000>;/reg = <0 0x40000000 0 0x80000000>;/' "$DTS_FILE"
    sed -i '/label = "ubi"/ { n; s/reg = <[^>]*>;/reg = <0x580000 0x1FA80000>;/ }' "$DTS_FILE"
    echo "✅ N60 Pro DTS 修改完成"
fi

# ==========================================
# 3. 强制写入内核 BTF 参数 (防覆盖)
# ==========================================
echo "CONFIG_KERNEL_DEBUG_INFO=y" >> .config
echo "CONFIG_KERNEL_DEBUG_INFO_BTF=y" >> .config
echo "CONFIG_KERNEL_DEBUG_INFO_REDUCED=n" >> .config
echo "CONFIG_DWARVES=y" >> .config

# ==========================================
# 4. 物理删除杂项源码
# ==========================================
echo "正在物理清除不需要的插件..."
find . -type d -name "*homeproxy*" -exec rm -rf {} + 2>/dev/null
find . -type d -name "*samba4*" -exec rm -rf {} + 2>/dev/null
find . -type d -name "*ksmbd*" -exec rm -rf {} + 2>/dev/null
find . -type d -name "*gecoosac*" -exec rm -rf {} + 2>/dev/null
find . -type d -name "*natmapt*" -exec rm -rf {} + 2>/dev/null

# ==========================================
# 5. 拉取第三方插件源码
# ==========================================
# Nikki
echo "正在添加 Nikki feeds 源..."
grep -q "OpenWrt-nikki" feeds.conf.default || echo "src-git nikki https://github.com/nikkinikki-org/OpenWrt-nikki.git;main" >> feeds.conf.default

# 皎月连 (官方仓库)
echo "正在拉取 NatPierce 源码..."
rm -rf package/luci-app-natpierce
git clone --depth=1 https://github.com/natpierce/luci-app-natpierce.git package/luci-app-natpierce

# 【终极修复】修改 Makefile，让 cp 忽略空目录报错
NATPIERCE_MAKEFILE="package/luci-app-natpierce/luci-app-natpierce/Makefile"
if [ -f "$NATPIERCE_MAKEFILE" ]; then
    sed -i 's|cp -fpR ./htdocs/\*|cp -fpR ./htdocs/* 2>/dev/null \|\| true|' "$NATPIERCE_MAKEFILE"
    echo "✅ 已修复 NatPierce 的 htdocs 复制逻辑"
fi
# 创建占位文件双保险
mkdir -p package/luci-app-natpierce/luci-app-natpierce/htdocs
touch package/luci-app-natpierce/luci-app-natpierce/htdocs/.gitkeep

# Honk
echo "正在拉取 honk 源码..."
rm -rf package/openwrt-honk
git clone --depth=1 https://github.com/kenzok8/openwrt-honk.git package/openwrt-honk

# ==========================================
# 6. 集成 Honk 官方 apk 源与公钥
# ==========================================
echo "正在集成 honk 官方软件源..."
mkdir -p package/base-files/files/etc/apk/keys
mkdir -p package/base-files/files/etc/apk/repositories.d
wget -O package/base-files/files/etc/apk/keys/daeuniverse.pem https://openwrt.daeuniverse.org/public-key.pem
cat > package/base-files/files/etc/apk/repositories.d/daeuniverse.list << 'EOF'
@daeuniverse https://openwrt.daeuniverse.org/snapshot/packages/aarch64_cortex-a53/packages.adb
EOF

# ==========================================
# 7. 预置 Mihomo 一键安装脚本
# ==========================================
echo "正在下载 mihomo 一键安装脚本..."
mkdir -p package/base-files/files/root
wget -O package/base-files/files/root/install-mihomo.sh "https://gh-proxy.org/https://github.com/liuran001/mihomo-frontends/releases/latest/download/install.sh"
chmod +x package/base-files/files/root/install-mihomo.sh
