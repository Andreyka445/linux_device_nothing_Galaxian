#!/bin/bash
set -e
K="${LINUX_DIR:-$HOME/galaxian-linux/linux}"
TOP="${DEVMODS_TOP:-$HOME/galaxian-linux/conn_build}"
DEVMODS="$TOP/kernel_device_modules-6.1"
KCF="-DCONFIG_SND_SOC_MT6878=m -DCONFIG_SND_SOC_MT6369=m -DCONFIG_MTK_SPK_AMP=m -DCONFIG_SND_SOC_TFA9873=m -DCONFIG_SND_SOC_MTK_BTCVSD=n -Wno-error -Wno-error=format -Wno-error=missing-prototypes"

a_make() {
  local mod="$1"; shift
  make -j$(nproc) -C "$K" M="$mod" \
    ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    KERNEL_SRC="$K" KERNEL_OUT="$K" KO_CODE_PATH="$mod" \
    DEVICE_MODULES_PATH="$DEVMODS" TOP="$TOP" \
    MTK_PLATFORM=mt6878 CONFIG_MTK_PLATFORM=mt6878 \
    CONFIG_ARM64=y CONFIG_SND_SOC_MT6878=m CONFIG_SND_SOC_MT6369=m \
    CONFIG_SND_SOC_TFA9873=m CONFIG_MTK_SP_SPK_AMP=m \
    KCFLAGS="$KCF" "$@" modules
}

a_make "$DEVMODS/drivers/iio/adc" CONFIG_MTK_SPMI_PMIC_ADC=m
SYM="$DEVMODS/drivers/iio/adc/Module.symvers"
a_make "$DEVMODS/drivers/nvmem" CONFIG_NVMEM_MT635X_EFUSE=m KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $DEVMODS/drivers/nvmem/Module.symvers"
a_make "$DEVMODS/drivers/mfd" CONFIG_MFD_MT6685=m CONFIG_MT6685_AUDCLK=m KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $DEVMODS/drivers/mfd/Module.symvers"
a_make "$DEVMODS/sound/soc/mediatek/common" CONFIG_SND_SOC_MTK_COMMON=m CONFIG_MTK_AFE_EXTERNAL=m KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $DEVMODS/sound/soc/mediatek/common/Module.symvers"
a_make "$DEVMODS/sound/soc/codecs" CONFIG_SND_SOC_MT6369=m KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $DEVMODS/sound/soc/codecs/Module.symvers"
a_make "$DEVMODS/sound/soc/codecs/tfa9873" CONFIG_SND_SOC_TFA9873=m KBUILD_EXTRA_SYMBOLS="$SYM"
SYM="$SYM $DEVMODS/sound/soc/codecs/tfa9873/Module.symvers"
a_make "$DEVMODS/sound/soc/mediatek/mt6878" CONFIG_SND_SOC_MT6878=m CONFIG_SND_SOC_MT6878_MT6369=m KBUILD_EXTRA_SYMBOLS="$SYM"
