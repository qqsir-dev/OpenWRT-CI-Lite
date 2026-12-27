#!/bin/bash
# SPDX-License-Identifier: MIT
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
		echo "✅ $NAME has been fixed!"
	else
		echo "❌ $NAME fix failed; continuing!"
	fi
}

#关闭GnuTLS的TPM2自动探测，避免引入未声明的TSS2依赖
GNUTLS_FILE="$FEEDS_PATH/packages/libs/gnutls/Makefile"
FIX "gnutls" "$GNUTLS_FILE" sed -i '/package.mk/a CONFIGURE_ARGS += --without-tpm2' "$GNUTLS_FILE"

# 预置OpenClash smart内核和数据
ROOT_DIR="$PWD"
cd $PACKAGE_PATH
if [ -d "luci-app-openclash" ]; then
#   CORE_VER="https://raw.githubusercontent.com/vernesong/OpenClash/core/dev/core_version"
    CORE_TYPE=$(echo $WRT_CONFIG | grep -Eiq "x86|amd64|64bit" && echo "amd64" || echo "arm64")
#   CORE_TUN_VER=$(curl -sL $CORE_VER | sed -n "2{s/\r$//;p;q}")

    # 设置仓库信息
    OWNER="vernesong"
    REPO="mihomo"
    FILE_PATTERN="mihomo-linux-$CORE_TYPE-alpha-smart.*\\.gz"

    # 获取最新的预发布的Smart核心版本信息
    echo "Retrieving the latest pre-release version information for OpenClash Smart Core..."
    RELEASE_JSON=$(curl -s "https://api.github.com/repos/$OWNER/$REPO/releases?per_page=5")

    # 提取包含所需资源文件的最新预发布版本资源信息
    ASSET_URL=$(echo "$RELEASE_JSON" | jq -r --arg pattern "$FILE_PATTERN" \
        '.[] | select(.prerelease == true) | .assets[] | select(.name | test($pattern)) | .browser_download_url' | head -n1)

    if [ -n "$ASSET_URL" ] && [ "$ASSET_URL" != "null" ]; then
        echo "✅ Find the Smart Core file download link: $ASSET_URL"
        FILENAME=$(basename "$ASSET_URL")
        echo "File Name: $FILENAME"
    else
        echo "❌ No matching pre-release resource file found."
        echo "❌ Stop compiling to avoid incomplete firmware."
        exit 1
    fi

    # 获取最新发布的Country.mmdb下载链接
    LATEST_MMDBURL=$(curl -s "https://api.github.com/repos/alecthw/mmdb_china_ip_list/releases/latest" | \
        grep -o '"browser_download_url": *"[^"]*Country\.mmdb"' | \
        cut -d'"' -f4)

    if [ -n "$LATEST_MMDBURL" ]; then
        echo "✅ The latest MMDB link: $LATEST_MMDBURL"
        GEO_MMDB="$LATEST_MMDBURL"
    else
        echo "❌ No matching Country.mmdb found."
        exit 1
    fi

    # 获取最新发布的geosite.dat下载链接
    LATEST_GEOURL=$(curl -s "https://api.github.com/repos/Loyalsoldier/v2ray-rules-dat/releases/latest" | \
        grep -o '"browser_download_url": *"[^"]*geosite\.dat"' | \
        cut -d'"' -f4)

    if [ -n "$LATEST_GEOURL" ]; then
        echo "✅ The Latest GEOSITE link: $LATEST_GEOURL"
        GEO_SITE="$LATEST_GEOURL"
    else
        echo "❌ No matching geosite.dat found."
        exit 1
    fi

#   GEO_IP="https://github.com/Loyalsoldier/v2ray-rules-dat/raw/release/geoip.dat"

    cd ./luci-app-openclash/root/etc/openclash/ || exit 1
    curl -sL -o Model.bin https://github.com/vernesong/mihomo/releases/download/LightGBM-Model/Model.bin && echo "OpenClash Model.bin done!" || exit 1
    curl -sL -o Country.mmdb "$GEO_MMDB" && echo "✅ OpenClash Country.mmdb done!" || exit 1
    curl -sL -o GeoSite.dat "$GEO_SITE" && echo "✅ OpenClash GeoSite.dat done!" || exit 1
#   curl -sL -o GeoIP.dat $GEO_IP && echo "OpenClash GeoIP.dat done!"

    mkdir -p ./core/ && cd ./core/ || exit 1
    curl -sL -o "$FILENAME" "$ASSET_URL" || exit 1

    gunzip -c "$FILENAME" > clash_meta
    if [ $? -eq 0 ]; then
        echo "✅ OpenClash smart core done!"
        chmod +x clash_meta
        rm -f "$FILENAME"
    else
        echo "❌ Decompression failed!"
        exit 1
    fi

     echo "✅ OpenClash smart core, Model and data have been updated!" || exit 1
fi
cd "$ROOT_DIR"

# 修改argon主题字体和颜色和LOGO
ARGON_FILE="$PACKAGE_PATH/luci-theme-argon/root/etc/config/argon"
# 单独复制背景图，和LOGO，不在FIX函数内
cp -f "$GITHUB_WORKSPACE/pics/bg1.jpg" "$PACKAGE_PATH/luci-theme-argon/htdocs/luci-static/argon/background/bg1.jpg"
echo "✅ theme-argon background has been customized!"
cp -f "$GITHUB_WORKSPACE/pics/GWRT-logo-v10.svg" "$PACKAGE_PATH/luci-theme-argon/htdocs/luci-static/argon/img/argon.svg"
echo "✅ theme-argon LOGO has been customized!"
FIX "luci-theme-argon" "$ARGON_FILE" sed -i \
	-e "s/option online_wallpaper '.*'/option online_wallpaper 'bing'/" \
	-e "s/'classic'/'centered'/" \
	-e "s/'0.5'/'0.3'/" \
	-e "s/'10'/'3'/" \
	"$ARGON_FILE"

# 修改carbon主题Logo
mkdir -p "$PACKAGE_PATH/luci-theme-carbon/htdocs/luci-static/carbon/custom/"
cp -f "$GITHUB_WORKSPACE/pics/GWRT-logo-v10.svg" "$PACKAGE_PATH/luci-theme-carbon/htdocs/luci-static/carbon/custom/logo.svg"
echo "✅ theme-carbon LOGO has been customized!"

# 修改mini-diskmanager菜单位置
NDM_FILE="$PACKAGE_PATH/luci-app-mini-diskmanager/luci-app-mini-diskmanager/root/usr/share/luci/menu.d/luci-app-mini-diskmanager.json"
FIX "mini-diskmanager" "$NDM_FILE" sed -i "s/services/system/g" "$NDM_FILE"

# 修复TailScale配置文件冲突
FEEDS_PACKAGES="$FEEDS_PATH/packages"
TS_FILE="$(find "$FEEDS_PACKAGES" -maxdepth 3 -type f -wholename '*/tailscale/Makefile' -print -quit 2>/dev/null)"
FIX "tailscale" "$TS_FILE" sed -i "/files/d" "$TS_FILE"

#修改natmapt菜单位置
NATMAPT_FILE="$PACKAGE_PATH/luci-app-natmapt/root/usr/share/luci/menu.d/luci-app-natmap.json"
FIX "natmapt" "$NATMAPT_FILE" sed -i "s/network/services/g" "$NATMAPT_FILE"
