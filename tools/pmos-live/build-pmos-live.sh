#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Build a self-contained postmarketOS RAM live-boot Android Boot Image v2
# for Nothing Phone (1) (nothing-spacewar / SM7325), booted over USB via
# U-Boot Fastboot (`fastboot boot out/pmos-spacewar-phosh-live.img`) without
# modifying internal UFS storage.
set -euo pipefail

# Restore Nix devShell PATH if sudo -E stripped it, and ensure FHS paths exist for chroot triggers
export PATH="${PMOS_NIX_PATH:+$PMOS_NIX_PATH:}$PATH:/usr/sbin:/usr/bin:/sbin:/bin"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root (needed for chroot & rootfs ownership): sudo -E $0" >&2
  exit 1
fi

# Resolve TLS CA bundle for Alpine apk.static (NixOS does not use /etc/ssl/certs/ca-certificates.crt)
CA_BUNDLE=""
for cand in \
  "${PMOS_CA_BUNDLE:-}" \
  "${SSL_CERT_FILE:-}" \
  "${NIX_SSL_CERT_FILE:-}" \
  /etc/ssl/certs/ca-certificates.crt \
  /etc/ssl/certs/ca-bundle.crt \
  /etc/pki/tls/certs/ca-bundle.crt; do
  if [ -n "$cand" ] && [ -r "$cand" ]; then
    CA_BUNDLE="$cand"
    break
  fi
done
if [ -n "$CA_BUNDLE" ]; then
  export SSL_CERT_FILE="$CA_BUNDLE"
  export CURL_CA_BUNDLE="$CA_BUNDLE"
  echo "Using CA bundle: $CA_BUNDLE"
fi

PMOS_BRANCH="${PMOS_BRANCH:-v26.12}"
ALPINE_BRANCH="${ALPINE_BRANCH:-latest-stable}"
PMOS_UI="${PMOS_UI:-postmarketos-ui-phosh}"
LIVE_USER="${LIVE_USER:-user}"
LIVE_PIN="${LIVE_PIN:-147147}"
ZSTD_LEVEL="${ZSTD_LEVEL:-15}"
WORK="${WORK_DIR:-/tmp/pmos-spacewar-live}"
OUT_DIR="${OUT_DIR:-$(pwd)/out}"
OUT_IMG="$OUT_DIR/pmos-spacewar-phosh-live.img"

ROOTFS="$WORK/rootfs"
INITFS="$WORK/initfs"
HOST_ARCH="$(uname -m)"
TEMP_BINFMT=""
mkdir -p "$WORK" "$OUT_DIR"

cleanup() {
  if [ -n "$TEMP_BINFMT" ] && [ -w "$TEMP_BINFMT" ]; then
    echo -1 > "$TEMP_BINFMT" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "=== [1/7] Fetching apk.static ($HOST_ARCH) & busybox.static (aarch64) ==="
cd "$WORK"
if [ ! -x "$WORK/apk.static" ]; then
  APK_PKG=$(python3 - "$HOST_ARCH" "$ALPINE_BRANCH" <<'PY'
import sys, urllib.request, re
arch, br = sys.argv[1], sys.argv[2]
h = urllib.request.urlopen(f"https://dl-cdn.alpinelinux.org/alpine/{br}/main/{arch}/").read().decode()
pkgs = sorted(set(re.findall(r'apk-tools-static-[0-9][^"]+\.apk', h)))
assert pkgs, f"apk-tools-static not found for {arch}"
print(pkgs[-1])
PY
)
  curl -fsSL "https://dl-cdn.alpinelinux.org/alpine/$ALPINE_BRANCH/main/$HOST_ARCH/$APK_PKG" -o apk-tools-static.apk
  tar -xzf apk-tools-static.apk sbin/apk.static
  mv sbin/apk.static "$WORK/apk.static"
  rmdir sbin 2>/dev/null || true
  chmod +x "$WORK/apk.static"
fi

if [ ! -x "$WORK/busybox.static" ]; then
  BB_PKG=$(python3 - "$ALPINE_BRANCH" <<'PY'
import sys, urllib.request, re
br = sys.argv[1]
h = urllib.request.urlopen(f"https://dl-cdn.alpinelinux.org/alpine/{br}/main/aarch64/").read().decode()
pkgs = sorted(set(re.findall(r'busybox-static-[0-9][^"]+\.apk', h)))
assert pkgs, "busybox-static not found for aarch64"
print(pkgs[-1])
PY
)
  curl -fsSL "https://dl-cdn.alpinelinux.org/alpine/$ALPINE_BRANCH/main/aarch64/$BB_PKG" -o busybox-static.apk
  tar -xzf busybox-static.apk bin/busybox.static
  mv bin/busybox.static "$WORK/busybox.static"
  rmdir bin 2>/dev/null || true
  chmod +x "$WORK/busybox.static"
fi

echo "=== [2/7] Bootstrapping postmarketOS $PMOS_BRANCH (nothing-spacewar + $PMOS_UI) ==="
rm -rf "$ROOTFS"
mkdir -p "$ROOTFS/etc/apk" "$ROOTFS/usr/bin" "$ROOTFS/usr/sbin" "$ROOTFS/usr/lib"
# Pre-create merged-/usr symlinks so postmarketOS triggers (depmod, etc.) succeed on first pass
ln -s usr/bin "$ROOTFS/bin"
ln -s usr/sbin "$ROOTFS/sbin"
ln -s usr/lib "$ROOTFS/lib"

QEMU_IN_ROOTFS=""
if [ "$HOST_ARCH" != "aarch64" ]; then
  # Mount binfmt_misc if needed
  if [ ! -e /proc/sys/fs/binfmt_misc/register ] && [ -d /proc/sys/fs/binfmt_misc ]; then
    mount -t binfmt_misc none /proc/sys/fs/binfmt_misc 2>/dev/null || true
  fi

  HAS_FIXBIN=0
  HAS_ANY=0
  for f in /proc/sys/fs/binfmt_misc/*aarch64*; do
    [ -f "$f" ] || continue
    HAS_ANY=1
    if grep -q '^flags:.*F' "$f" 2>/dev/null; then
      HAS_FIXBIN=1
      echo "Using existing binfmt_misc fix-binary handler: $(basename "$f")"
      break
    fi
  done

  if [ "$HAS_ANY" -eq 0 ]; then
    QBIN="${PMOS_QEMU_AARCH64:-$(command -v qemu-aarch64-static || command -v qemu-aarch64 || true)}"
    if [ -z "$QBIN" ] || [ ! -x "$QBIN" ]; then
      echo "ERROR: qemu-aarch64 not found and no aarch64 binfmt_misc registered" >&2
      exit 1
    fi
    if [ -w /proc/sys/fs/binfmt_misc/register ]; then
      echo "Temporarily registering binfmt_misc aarch64 handler ($QBIN)..."
      printf ':pmos-qemu-aarch64:M::\\x7fELF\\x02\\x01\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x02\\x00\\xb7\\x00:\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\x00\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xff\\xfe\\xff\\xff\\xff:%s:OCF\n' "$QBIN" \
        > /proc/sys/fs/binfmt_misc/register
      TEMP_BINFMT="/proc/sys/fs/binfmt_misc/pmos-qemu-aarch64"
      HAS_FIXBIN=1
    else
      echo "ERROR: cannot write /proc/sys/fs/binfmt_misc/register; enable boot.binfmt.emulatedSystems = [ \"aarch64-linux\" ];" >&2
      exit 1
    fi
  fi

  if [ "$HAS_FIXBIN" -eq 0 ]; then
    QBIN="${PMOS_QEMU_AARCH64:-$(command -v qemu-aarch64-static || command -v qemu-aarch64 || true)}"
    if [ -z "$QBIN" ] || [ ! -x "$QBIN" ]; then
      echo "ERROR: binfmt_misc lacks F flag and qemu-aarch64-static not found" >&2
      exit 1
    fi
    cp "$QBIN" "$ROOTFS/usr/bin/qemu-aarch64-static"
    QEMU_IN_ROOTFS="$ROOTFS/usr/bin/qemu-aarch64-static"
  fi
fi

cat > "$ROOTFS/etc/apk/repositories" <<EOF
https://mirror.nura.eco/postmarketos/$PMOS_BRANCH
https://dl-cdn.alpinelinux.org/alpine/$ALPINE_BRANCH/main
https://dl-cdn.alpinelinux.org/alpine/$ALPINE_BRANCH/community
EOF

# Note: postmarketos-mkinitfs trigger may return non-zero inside chroot (we build our own live initramfs)
"$WORK/apk.static" \
  --arch aarch64 \
  --root "$ROOTFS" \
  --initdb \
  --allow-untrusted \
  --no-progress \
  add \
  alpine-keys \
  postmarketos-keys \
  postmarketos-base \
  postmarketos-base-openrc \
  device-nothing-spacewar \
  device-nothing-spacewar-openrc \
  "$PMOS_UI" \
  postmarketos-base-ui-networkmanager \
  mesa-dri-gallium \
  mesa-vulkan-freedreno \
  mesa-egl \
  mesa-gles \
  gnome-console \
  openssh || true

if [ ! -d "$ROOTFS/usr/lib/modules" ] || [ ! -f "$ROOTFS/boot/vmlinuz" ]; then
  echo "ERROR: apk package bootstrap failed (missing kernel/modules in $ROOTFS). CA_BUNDLE=${CA_BUNDLE:-unset}" >&2
  exit 1
fi

KVER="$(ls "$ROOTFS/usr/lib/modules" | head -n1)"
echo "Kernel version: $KVER"
chroot "$ROOTFS" /sbin/depmod "$KVER"

echo "=== [3/7] Configuring live rootfs (user=$LIVE_USER, PIN=$LIVE_PIN, zero UFS mounts) ==="
echo "nothing-spacewar" > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/hosts" <<'EOF'
127.0.0.1	localhost nothing-spacewar
::1		localhost nothing-spacewar
EOF

# Never mount any internal UFS partition in live RAM mode
cat > "$ROOTFS/etc/fstab" <<'EOF'
tmpfs /tmp tmpfs defaults,nosuid,nodev 0 0
EOF

mkdir -p "$ROOTFS/etc/ssh/sshd_config.d"
cat > "$ROOTFS/etc/ssh/sshd_config.d/99-live.conf" <<'EOF'
PasswordAuthentication yes
PermitRootLogin yes
EOF

# Fallback USB RNDIS gadget (172.16.42.1) if usb-moded does not configure usb0
mkdir -p "$ROOTFS/etc/local.d"
cat > "$ROOTFS/etc/local.d/10-usb-net.start" <<'EOF'
#!/bin/sh
if ! ip link show usb0 >/dev/null 2>&1; then
  modprobe libcomposite 2>/dev/null || true
  modprobe usb_f_rndis 2>/dev/null || true
  if [ -d /sys/kernel/config/usb_gadget ] && [ ! -d /sys/kernel/config/usb_gadget/g1 ]; then
    UDC=$(ls /sys/class/udc 2>/dev/null | head -n1)
    if [ -n "$UDC" ]; then
      G=/sys/kernel/config/usb_gadget/g1
      mkdir -p "$G"
      echo 0x18d1 > "$G/idVendor"
      echo 0xd001 > "$G/idProduct"
      mkdir -p "$G/strings/0x409"
      echo "Nothing" > "$G/strings/0x409/manufacturer"
      echo "Phone (1) postmarketOS Live" > "$G/strings/0x409/product"
      mkdir -p "$G/configs/c.1/strings/0x409"
      echo "rndis" > "$G/configs/c.1/strings/0x409/configuration"
      mkdir -p "$G/functions/rndis.usb0"
      ln -sf "$G/functions/rndis.usb0" "$G/configs/c.1/"
      echo "$UDC" > "$G/UDC" 2>/dev/null || true
      sleep 1
    fi
  fi
fi
for IFACE in usb0 ncm0; do
  if ip link show "$IFACE" >/dev/null 2>&1; then
    ip link set "$IFACE" up 2>/dev/null || true
    ip addr show "$IFACE" | grep -q "172.16.42.1" || ip addr add 172.16.42.1/24 dev "$IFACE" 2>/dev/null || true
  fi
done
EOF
chmod +x "$ROOTFS/etc/local.d/10-usb-net.start"

chroot "$ROOTFS" /bin/sh -e -s "$LIVE_USER" "$LIVE_PIN" <<'CHROOT'
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
USER_NAME="$1"
USER_PIN="$2"
if ! id "$USER_NAME" >/dev/null 2>&1; then
  adduser -D -u 10000 -g "postmarketOS User" "$USER_NAME"
fi
for grp in wheel audio video input plugdev netdev seat feedbackd dialout; do
  if grep -q "^${grp}:" /etc/group; then
    addgroup "$USER_NAME" "$grp" 2>/dev/null || true
  fi
done
echo "${USER_NAME}:${USER_PIN}" | chpasswd
echo "root:${USER_PIN}" | chpasswd

mkdir -p /etc/sudoers.d
echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel

for svc in devfs dmesg udev udev-trigger udev-settle; do
  [ -x "/etc/init.d/$svc" ] && rc-update add "$svc" sysinit 2>/dev/null || true
done
for svc in modules hostname sysctl bootmisc; do
  [ -x "/etc/init.d/$svc" ] && rc-update add "$svc" boot 2>/dev/null || true
done
for svc in dbus udev-postmount elogind seatd networkmanager sshd greetd hexagonrpcd hexagonrpcd-adsp-sensorspd bluetooth local chronyd usb-signaller; do
  [ -x "/etc/init.d/$svc" ] && rc-update add "$svc" default 2>/dev/null || true
done
# Disable swapfile in pure-RAM live mode (zram swap stays active)
rc-update del swapfile default 2>/dev/null || true
CHROOT

echo "=== [4/7] Extracting kernel, DTB, and squashfs/overlay modules ==="
cp "$ROOTFS/boot/vmlinuz" "$WORK/vmlinuz"
cp "$ROOTFS/boot/dtbs/qcom/sm7325-nothing-spacewar.dtb" "$WORK/spacewar.dtb"
zstd -d -f "$ROOTFS/usr/lib/modules/$KVER/kernel/fs/squashfs/squashfs.ko.zst" -o "$WORK/squashfs.ko"
zstd -d -f "$ROOTFS/usr/lib/modules/$KVER/kernel/fs/overlayfs/overlay.ko.zst" -o "$WORK/overlay.ko"

[ -n "$QEMU_IN_ROOTFS" ] && rm -f "$QEMU_IN_ROOTFS"
rm -rf "$ROOTFS/var/cache/apk"/* "$ROOTFS/boot"/* "$ROOTFS/usr/share/doc"/* "$ROOTFS/usr/share/man"/* "$ROOTFS/tmp"/*
mkdir -p "$ROOTFS/run/live"

echo "=== [5/7] Building SquashFS rootfs (zstd -$ZSTD_LEVEL) ==="
rm -f "$WORK/rootfs.sqsh"
mksquashfs "$ROOTFS" "$WORK/rootfs.sqsh" \
  -comp zstd -Xcompression-level "$ZSTD_LEVEL" \
  -b 262144 \
  -noappend \
  -processors "$(nproc)"
ls -lh "$WORK/rootfs.sqsh"

echo "=== [6/7] Building RAM live initramfs ==="
rm -rf "$INITFS"
mkdir -p "$INITFS"/{bin,sbin,dev,proc,sys,mnt/ro,mnt/rw,mnt/root,live,lib/modules}
cp "$WORK/busybox.static" "$INITFS/bin/busybox"
chmod +x "$INITFS/bin/busybox"
for cmd in sh mount umount mkdir cp mv ls cat echo sleep insmod losetup switch_root mdev ip dmesg; do
  ln -sf busybox "$INITFS/bin/$cmd"
done
cp "$WORK/squashfs.ko" "$INITFS/lib/modules/squashfs.ko"
cp "$WORK/overlay.ko" "$INITFS/lib/modules/overlay.ko"
cp "$WORK/rootfs.sqsh" "$INITFS/rootfs.sqsh"

cat > "$INITFS/init" <<'INIT'
#!/bin/sh
export PATH=/bin:/sbin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev

log() {
  echo "[pmos-live] $*" > /dev/kmsg 2>/dev/null || true
  echo "[pmos-live] $*" > /dev/tty0 2>/dev/null || true
}

log "Starting postmarketOS RAM live boot for Nothing Phone (1)..."

insmod /lib/modules/squashfs.ko || log "WARN: insmod squashfs failed"
insmod /lib/modules/overlay.ko || log "WARN: insmod overlay failed"

mount -t tmpfs -o size=1G tmpfs /live
mv /rootfs.sqsh /live/rootfs.sqsh

mount -t squashfs -o loop,ro /live/rootfs.sqsh /mnt/ro || {
  log "ERROR: failed to mount squashfs!"
  exec /bin/sh
}

mount -t tmpfs -o size=3G tmpfs /mnt/rw
mkdir -p /mnt/rw/upper /mnt/rw/work

mount -t overlay overlay -o lowerdir=/mnt/ro,upperdir=/mnt/rw/upper,workdir=/mnt/rw/work /mnt/root || {
  log "ERROR: failed to mount overlayfs!"
  exec /bin/sh
}

mkdir -p /mnt/root/run/live/sqsh /mnt/root/run/live/ro /mnt/root/run/live/rw
mount --move /live /mnt/root/run/live/sqsh
mount --move /mnt/ro /mnt/root/run/live/ro
mount --move /mnt/rw /mnt/root/run/live/rw

log "Switching root to postmarketOS..."
umount /proc /sys /dev 2>/dev/null || true
exec switch_root /mnt/root /sbin/init
INIT
chmod +x "$INITFS/init"

(cd "$INITFS" && find . -print0 | cpio --null -o -H newc > "$WORK/initramfs.cpio")
ls -lh "$WORK/initramfs.cpio"

echo "=== [7/7] Packing Android Boot Image v2 ==="
python3 - "$WORK/vmlinuz" "$WORK/initramfs.cpio" "$WORK/spacewar.dtb" "$OUT_IMG" <<'PY'
import sys, struct, os, shutil

kpath, rpath, dpath, outpath = sys.argv[1:5]
PAGE = 4096

def align(n, a=PAGE):
    return (n + a - 1) // a * a

ksize = os.path.getsize(kpath)
rsize = os.path.getsize(rpath)
dsize = os.path.getsize(dpath)

cmdline = b"console=tty0 loglevel=4 init=/sbin/init"
assert len(cmdline) < 512

hdr = struct.pack(
    "<8s10I16s512s32s1024sIQIIQ",
    b"ANDROID!",
    ksize, 0x00008000,
    rsize, 0x01000000,
    0, 0x00000000,
    0x00000100,
    PAGE,
    2,
    0,
    b"pmos-spacewar".ljust(16, b"\x00"),
    cmdline.ljust(512, b"\x00"),
    b"\x00" * 32,
    b"\x00" * 1024,
    0, 0,
    1660,
    dsize, 0x01f00000,
)
assert len(hdr) == 1660, f"bad hdr size {len(hdr)}"

with open(outpath, "wb") as f:
    f.write(hdr.ljust(PAGE, b"\x00"))
    for p, sz in ((kpath, ksize), (rpath, rsize), (dpath, dsize)):
        with open(p, "rb") as src:
            shutil.copyfileobj(src, f, 4 * 1024 * 1024)
        pad = align(sz) - sz
        if pad:
            f.write(b"\x00" * pad)

sz = os.path.getsize(outpath)
print(f"Wrote {outpath}: {sz} bytes ({sz / (1024*1024):.1f} MiB)")
print(f"  kernel={ksize} B, ramdisk={rsize} B, dtb={dsize} B")
PY
echo "=== DONE: $OUT_IMG ==="
