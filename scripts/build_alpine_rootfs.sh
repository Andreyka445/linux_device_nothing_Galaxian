#!/bin/bash
# Build an Alpine Linux (aarch64) + OpenRC + Phosh + PipeWire rootfs for Nothing Phone (3a) Lite
# Run as root (or with sudo) on x86_64/arm64 Linux/WSL with qemu-user-static installed.
set -euo pipefail

ROOTFS="${1:-$HOME/galaxian-linux/out/rootfs}"
ALPINE_MIRROR="${ALPINE_MIRROR:-https://dl-cdn.alpinelinux.org/alpine}"
ALPINE_BRANCH="${ALPINE_BRANCH:-edge}"
MINIROOTFS_URL="${MINIROOTFS_URL:-}"
PIN="${GALAXIAN_PIN:-1234}"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root (sudo $0 $ROOTFS)"
  exit 1
fi

mkdir -p "$ROOTFS"

if [ ! -f "$ROOTFS/etc/alpine-release" ]; then
  if [ -z "$MINIROOTFS_URL" ]; then
    TARBALL=$(curl -fsSL "$ALPINE_MIRROR/$ALPINE_BRANCH/releases/aarch64/latest-releases.yaml" \
      | awk '/file: alpine-minirootfs-.*-aarch64\.tar\.gz/{print $2; exit}')
    MINIROOTFS_URL="$ALPINE_MIRROR/$ALPINE_BRANCH/releases/aarch64/$TARBALL"
  fi
  echo "Downloading $MINIROOTFS_URL ..."
  curl -fsSL "$MINIROOTFS_URL" | tar -xz -C "$ROOTFS"
fi

# Enable qemu-aarch64-static when building on x86_64 host
if [ "$(uname -m)" != "aarch64" ]; then
  QEMU_BIN=$(command -v qemu-aarch64-static || true)
  if [ -z "$QEMU_BIN" ]; then
    echo "Install qemu-user-static first (sudo apt install -y qemu-user-static)"
    exit 1
  fi
  cp "$QEMU_BIN" "$ROOTFS/usr/bin/qemu-aarch64-static"
fi

cat > "$ROOTFS/etc/resolv.conf" << 'EOF'
nameserver 1.1.1.1
nameserver 8.8.8.8
EOF

cat > "$ROOTFS/etc/apk/repositories" << EOF
$ALPINE_MIRROR/$ALPINE_BRANCH/main
$ALPINE_MIRROR/$ALPINE_BRANCH/community
$ALPINE_MIRROR/$ALPINE_BRANCH/testing
EOF

mount --bind /dev "$ROOTFS/dev"
mount --bind /proc "$ROOTFS/proc"
mount --bind /sys "$ROOTFS/sys"
cleanup() {
  umount "$ROOTFS/sys" 2>/dev/null || true
  umount "$ROOTFS/proc" 2>/dev/null || true
  umount "$ROOTFS/dev" 2>/dev/null || true
}
trap cleanup EXIT

chroot "$ROOTFS" /bin/sh -eux << CHROOT_EOF
apk update
apk add --no-cache \
  alpine-base openrc eudev udev-init-scripts-openrc dbus dbus-openrc \
  elogind elogind-openrc polkit-elogind polkit-openrc openrc-settingsd openrc-settingsd-openrc \
  udisks2 udisks2-openrc bash shadow doas linux-pam \
  iproute2 iw wpa_supplicant networkmanager networkmanager-wifi networkmanager-openrc \
  bluez bluez-openrc chrony chrony-openrc dropbear dropbear-openrc \
  alsa-utils alsa-ucm-conf pipewire pipewire-openrc wireplumber wireplumber-openrc \
  pipewire-pulse pipewire-alsa pipewire-spa-bluez pipewire-tools pulseaudio-utils \
  mesa-dri-gallium mesa-egl mesa-gles \
  phosh phoc squeekboard tinydm tinydm-openrc xdg-user-dirs grim \
  gnome-control-center gnome-console nautilus firefox python3 py3-gobject3

echo "galaxian-alpine" > /etc/hostname
touch /etc/galaxian-openrc

for grp in wheel video audio input plugdev netdev bluetooth dialout seat; do
  getent group "\$grp" >/dev/null 2>&1 || addgroup "\$grp"
done

if ! id alpine >/dev/null 2>&1; then
  addgroup -g 1000 alpine
  adduser -D -u 1000 -G alpine -s /bin/bash -g "Nothing Phone User" alpine
fi
echo "alpine:$PIN" | chpasswd
for grp in wheel video audio input plugdev netdev bluetooth dialout seat; do
  addgroup alpine "\$grp" 2>/dev/null || true
done

mkdir -p /etc/doas.d
printf 'permit persist :wheel\npermit nopass root\n' > /etc/doas.d/doas.conf
chmod 600 /etc/doas.d/doas.conf

mkdir -p /etc/pam.d /etc/elogind/logind.conf.d /etc/tinydm.d/env-wayland.d \
  /etc/wireplumber/wireplumber.conf.d /etc/NetworkManager/conf.d /etc/xdg/autostart

cat > /etc/pam.d/autologin << 'EOF'
auth     sufficient pam_permit.so
account  required   pam_unix.so
session  required   pam_unix.so
session  required   pam_elogind.so
session  optional   pam_gnome_keyring.so auto_start
EOF

cat > /etc/pam.d/phosh << 'EOF'
auth     required   pam_unix.so nullok
auth     optional   pam_gnome_keyring.so
account  required   pam_unix.so
password required   pam_unix.so
session  required   pam_unix.so
session  optional   pam_elogind.so
session  optional   pam_gnome_keyring.so auto_start
EOF
cp /etc/pam.d/phosh /etc/pam.d/login

cat > /etc/elogind/logind.conf.d/10-galaxian.conf << 'EOF'
[Login]
HandlePowerKey=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
EOF

cat > /etc/machine-info << 'EOF'
PRETTY_HOSTNAME="Nothing Phone (3a) Lite"
CHASSIS="handset"
HARDWARE_VENDOR="Nothing"
HARDWARE_MODEL="Phone (3a) Lite"
EOF

tinydm-set-session -f -s /usr/share/wayland-sessions/phosh.desktop
cat > /etc/tinydm.d/env-wayland.d/10-galaxian.conf << 'EOF'
export HOME=/home/alpine
export USER=alpine
export LOGNAME=alpine
export XDG_DATA_DIRS=/usr/local/share:/usr/share
export XDG_CONFIG_DIRS=/etc/xdg
export WLR_BACKENDS=drm,libinput
export WLR_RENDERER=gles2
export MOZ_ENABLE_WAYLAND=1
EOF

sed -i '/^export HOME=\/root$/d' /etc/profile
sed -i 's|^tty1::respawn:/sbin/getty 38400 tty1|#tty1::respawn:/sbin/getty 38400 tty1|' /etc/inittab

cat > /etc/fstab << 'EOF'
/dev/mmcblk0p1  /       ext4    rw,noatime              0 1
tmpfs           /tmp    tmpfs   defaults,nosuid,nodev   0 0
EOF

cat > /etc/NetworkManager/conf.d/10-galaxian.conf << 'EOF'
[keyfile]
unmanaged-devices=interface-name:usb0;interface-name:ncm0;interface-name:rndis0;interface-name:eth*

[device]
wifi.scan-rand-mac-address=no
EOF

cat > /etc/wireplumber/wireplumber.conf.d/50-galaxian-alsa.conf << 'EOF'
monitor.alsa.rules = [
  {
    matches = [ { node.name = "~alsa_output.*" } ]
    actions = {
      update-props = {
        audio.rate = 48000
        api.alsa.period-size = 1024
        api.alsa.period-num = 4
        api.alsa.headroom = 1024
        api.alsa.disable-batch = true
        session.suspend-timeout-seconds = 0
      }
    }
  }
]
EOF

cat > /etc/wireplumber/wireplumber.conf.d/50-galaxian-bluez.conf << 'EOF'
monitor.bluez.properties = {
  bluez5.enable-sbc-xq = true
  bluez5.enable-msbc = true
  bluez5.enable-hw-volume = false
}
EOF

for s in devfs dmesg udev udev-trigger udev-settle cgroups; do rc-update add "\$s" sysinit; done
for s in modules sysctl hostname bootmisc root localmount loopback hwclock seedrng; do rc-update add "\$s" boot; done
for s in dbus elogind polkit openrc-settingsd udisks2 networkmanager bluetooth chronyd dropbear tinydm; do rc-update add "\$s" default; done
for s in killprocs mount-ro savecache; do rc-update add "\$s" shutdown; done
CHROOT_EOF

echo "Alpine rootfs prepared at: $ROOTFS"
echo "Next: install kernel modules, OpenRC services (galaxian-usb, galaxian-hw), and firmware into $ROOTFS."
