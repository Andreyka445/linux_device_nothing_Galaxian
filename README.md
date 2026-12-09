# Nothing Phone (3a) Lite (galaxian / MT6878) - Mainline Linux

Mainline Linux 6.18 + U-Boot + Alpine Linux (Phosh) running from microSD (`/dev/mmcblk0p1`) without modifying Android userdata/system partitions.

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
  lz4 cpio python3 git curl qemu-user-static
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

## 4. Build Out-of-Tree Connectivity and Audio Modules

Whenever the kernel version or config changes, rebuild the MediaTek vendor modules (`connadp`, `conninfra`, `connfem`, `wmtWifi`, `wlan_drv_gen4m_6878`, `bt_drv_6878`, `mt6685-*`, `mt6878-afe`, `mt6878-mt6369`, `snd-soc-tfa9873`) against the same kernel tree using `scripts/build_conn.sh` and `scripts/build_audio.sh`:

```bash
cd ~/galaxian-linux/linux_device_nothing_Galaxian
LINUX_DIR=~/galaxian-linux/linux DEVMODS_TOP=~/galaxian-linux/conn_build ./scripts/build_conn.sh
LINUX_DIR=~/galaxian-linux/linux DEVMODS_TOP=~/galaxian-linux/conn_build ./scripts/build_audio.sh
```

## 5. Build Alpine Linux Rootfs (microSD)

Format the first partition of your microSD card as `ext4`:

```bash
sudo mkfs.ext4 -L alpine-galaxian /dev/sdX1
```

Build the Alpine rootfs (with OpenRC, `elogind`, `tinydm`, Phosh, PipeWire, user `alpine` / PIN `1234`):

```bash
cd ~/galaxian-linux/linux_device_nothing_Galaxian
sudo ./scripts/build_alpine_rootfs.sh ~/galaxian-linux/out/rootfs
```

Install built-in and out-of-tree kernel modules into the rootfs:

```bash
cd ~/galaxian-linux/linux
KVER=$(cat include/config/kernel.release)
sudo make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  INSTALL_MOD_PATH=~/galaxian-linux/out/rootfs INSTALL_MOD_STRIP=1 modules_install
```

Copy the out-of-tree `.ko` modules from step 4 into `~/galaxian-linux/out/rootfs/lib/modules/$KVER/extra/`, add the OpenRC hardware init scripts (`galaxian-usb` in `sysinit`, `galaxian-hw` in `boot`) plus device firmware (`/lib/firmware/` from stock `connsys_wifi.img`, `connsys_bt.img`, `WIFI_NVRAM`, `BT_ADDR`, and ALSA UCM2 `mt6878-mt6369`), then run `depmod -a $KVER` (in chroot or on first boot) and copy the rootfs onto `/dev/sdX1`.

## 6. Pack Boot Image (FIT + AVB)

1. The `ramdisk.img` init mounts `/dev/mmcblk0p1` and runs `switch_root` to `/sbin/init` (OpenRC) when `/etc/galaxian-openrc` exists on the microSD rootfs.
2. Compress the kernel image:
```bash
gzip -9 -c ~/galaxian-linux/linux/arch/arm64/boot/Image > Image.gz
```
3. Build the FIT image (`fit.its` combining `Image.gz`, `mt6878-nothing-galaxian-native.dtb`, and `ramdisk.img`):
```bash
mkimage -f fit.its alpine.itb
```
4. Combine the 2 MiB U-Boot base (`0x200000` bytes) with `alpine.itb`, pad to 4096 bytes, and sign with an AVB hash footer (`partition_size = 67108864`, `partition_name = boot`, `algorithm = NONE`):
```bash
python3 avbtool.py add_hash_footer \
  --image boot.img \
  --partition_size 67108864 \
  --partition_name boot \
  --algorithm NONE
```

## 7. Flash to Device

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
