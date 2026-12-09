# Nothing Phone (3a) Lite (galaxian / MT6878) - Mainline Linux

Mainline Linux 6.18 + U-Boot + Alpine Linux 3.24 (Phosh) running from microSD (`/dev/mmcblk0p1`) without modifying Android userdata/system partitions.

Big thanks to `tetris` devs and `mt6878-mainline` devs.

## Repositories

- Kernel (`galaxian-6.18`): https://github.com/Andreyka445/linux
- U-Boot (`master`): https://github.com/Andreyka445/u-boot
- Device notes & build scripts: https://github.com/Andreyka445/linux_device_nothing_Galaxian

## Current Hardware Status

Working:
- Display (1080x2392 @ 120Hz, native DRM/KMS + backlight) and touchscreen
- GPU (Mali-G615 MC2 via Panfrost / Mesa)
- Power button (screen off/wake, long press power menu) and volume keys
- Battery gauge (calibrated OCV table) and USB NCM gadget (`172.16.42.1`)
- Wi-Fi (`wlan_drv_gen4m_6878`) and Bluetooth + BT audio (`bt_drv_6878`)
- Speaker audio (`mt6878-afe` + `tfa9873` + PipeWire)
- Hardware RTC (`mt6685-rtc` -> `/dev/rtc0`), microSD, UFS storage, clean reboot
- Phosh desktop (`tinydm`, `elogind`, `OpenRC`, PAM lockscreen, Firefox, Nautilus)

Not implemented:
- Cellular modem / RIL / calls
- Cameras (ISP7sp)

Default login (Alpine on microSD):
- User: `alpine`, PIN/password: `1234`
- USB network: `172.16.42.1` (SSH port `22`, telnet recovery port `2324`)

## Prerequisites (Ubuntu / Debian / WSL)

```bash
sudo apt update
sudo apt install -y gcc-aarch64-linux-gnu build-essential bc bison flex \
  libssl-dev libncurses-dev u-boot-tools device-tree-compiler \
  lz4 cpio python3 git
```

## 1. Clone Sources

```bash
mkdir -p ~/galaxian-linux && cd ~/galaxian-linux
git clone -b galaxian-6.18 https://github.com/Andreyka445/linux.git
git clone -b master https://github.com/Andreyka445/u-boot.git
git clone https://github.com/Andreyka445/linux_device_nothing_Galaxian.git
```

## 2. Build U-Boot

```bash
cd ~/galaxian-linux/u-boot
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- mt6878_galaxian_defconfig
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
```

Output: `u-boot.bin`.
Note: in the single-boot image layout, the first 2 MiB (`0x200000` bytes) hold the LK header + U-Boot binary, followed by the FIT image (`Image.gz` + DTB + `ramdisk.img`) and an AVB hash footer.

## 3. Build Mainline Kernel and DTB

```bash
cd ~/galaxian-linux/linux
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  Image mediatek/mt6878-nothing-galaxian-native.dtb modules
```

To install built-in kernel modules into a staging folder:

```bash
KVER=$(cat include/config/kernel.release)
mkdir -p ~/galaxian-linux/out/rootfs
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  INSTALL_MOD_PATH=~/galaxian-linux/out/rootfs INSTALL_MOD_STRIP=1 modules_install
```

## 4. Build Out-of-Tree Connectivity and Audio Modules

Whenever the kernel version or config changes, rebuild the MediaTek vendor modules (`connadp`, `conninfra`, `connfem`, `wmtWifi`, `wlan_drv_gen4m_6878`, `bt_drv_6878`, `mt6685-*`, `mt6878-afe`, `mt6878-mt6369`, `snd-soc-tfa9873`) against the same kernel tree using `scripts/build_conn.sh` and `scripts/build_audio.sh`:

```bash
cd ~/galaxian-linux/linux_device_nothing_Galaxian
LINUX_DIR=~/galaxian-linux/linux DEVMODS_TOP=~/galaxian-linux/conn_build ./scripts/build_conn.sh
LINUX_DIR=~/galaxian-linux/linux DEVMODS_TOP=~/galaxian-linux/conn_build ./scripts/build_audio.sh
```

Copy the resulting `.ko` files to `~/galaxian-linux/out/rootfs/lib/modules/$KVER/extra/` and run `depmod -a $KVER` on the target rootfs (or pack a tarball and extract it to `/` on the microSD card).

## 5. Pack Boot Image (FIT + AVB)

1. Compress the kernel image:
```bash
gzip -9 -c ~/galaxian-linux/linux/arch/arm64/boot/Image > Image.gz
```

2. Build the FIT image (`fit.its` combining `Image.gz`, `mt6878-nothing-galaxian-native.dtb`, and `ramdisk.img`):
```bash
mkimage -f fit.its alpine.itb
```

3. Combine the 2 MiB U-Boot base (`0x200000` bytes) with `alpine.itb`, pad to 4096 bytes, and sign with an AVB hash footer (`partition_size = 67108864`, `partition_name = boot`, `algorithm = NONE`):
```bash
python3 avbtool.py add_hash_footer \
  --image boot.img \
  --partition_size 67108864 \
  --partition_name boot \
  --algorithm NONE
```

## 6. Flash to Device

Only flash `boot_a` (`/dev/sdc36` from Linux on device, or via `fastboot`):

```bash
fastboot flash boot_a boot.img
```

From a running Linux session on the phone (over USB `172.16.42.1`):

```bash
dd if=/tmp/boot.img of=/dev/sdc36 bs=4M conv=fsync
sync
reboot
```
