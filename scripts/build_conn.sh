#!/bin/bash
set -e
K="${LINUX_DIR:-$HOME/galaxian-linux/linux}"
TOP="${DEVMODS_TOP:-$HOME/galaxian-linux/conn_build}"
DEVMODS="$TOP/kernel_device_modules-6.1"
CONN="$TOP/vendor/mediatek/kernel_modules/connectivity"
CONN_ADP="$DEVMODS/drivers/misc/mediatek/connectivity"
KCF="-DCONFIG_MTK_COMBO_CHIP_CONSYS_6878=1 -Wno-error -Wno-error=format -Wno-error=format-extra-args -Wno-error=missing-prototypes"

c_make() {
  local mod="$1"; shift
  make -j$(nproc) -C "$K" M="$mod" \
    ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    KERNEL_SRC="$K" KERNEL_OUT="$K" KO_CODE_PATH="$mod" \
    DEVICE_MODULES_PATH="$DEVMODS" TOP="$TOP" \
    MTK_PLATFORM=mt6878 MTK_PLATFORM_WMT=mt6878 CONFIG_MTK_PLATFORM=mt6878 \
    TARGET_BOARD_PLATFORM_WMT=mt6878 TARGET_BUILD_VARIANT=user \
    CONFIG_ARM64=y CONFIG_MTK_COMBO=y CONFIG_MTK_COMBO_WIFI=m \
    CONFIG_MTK_COMBO_CHIP_CONSYS_6878=y CONFIG_MTK_COMBO_WIFI_HIF=axi \
    CONFIG_MTK_BTIF=n CONFIG_MTK_CONNINFRA=m CONFIG_CONNINFRA_PLAT_BUILD_MODE=module \
    CONFIG_WLAN_DRV_BUILD_IN=n MTK_CONSYS_ADIE=MT6631 \
    KCFLAGS="$KCF" "$@" modules
}

c_make "$CONN_ADP" CONFIG_MTK_COMBO=m CONFIG_WLAN_DRV_BUILD_IN=n
SYM="$CONN_ADP/Module.symvers"
c_make "$CONN/conninfra" KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $CONN/conninfra/Module.symvers"
c_make "$CONN/connfem" KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $CONN/connfem/Module.symvers"
c_make "$CONN/wlan/adaptor" CONNAC_VER=2_0 MODULE_NAME=wmtWifi KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $CONN/wlan/adaptor/Module.symvers"
c_make "$CONN/wlan/core/gen4m" MODULE_NAME=wlan_drv_gen4m_6878 WLAN_CHIP_ID=6878 \
  MTK_COMBO_CHIP=CONNAC2X2_SOC7_0 WIFI_IP_SET=1 MTK_ANDROID_WMT=y MTK_ANDROID_EMI=n \
  CONFIG_MTK_CONNSYS_DEDICATED_LOG_PATH=y CONFIG_MTK_WIFI_POWER_THROTTLING=n \
  CONFIG_MODIFY_TX_POWER_BY_BAT_VOLT=n KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $CONN/wlan/core/gen4m/Module.symvers"
c_make "$CONN/bt/mt66xx/6878" BT_PLATFORM=6878 LOG_TAG=bt_drv_6878 USE_DEVICE_NODE=0 KBUILD_EXTRA_SYMBOLS="$SYM"
