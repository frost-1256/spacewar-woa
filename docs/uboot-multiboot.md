English | [日本語](uboot-multiboot.ja.md)

# Standalone Multiboot Plan via Full U-Boot Port (PLANNED)

**Status: PLANNED (not started — design note, 2026-12-26)**

Plan to port mainline **Das U-Boot** (`qcom_defconfig` / `mach-snapdragon`) to Nothing Phone (1) (`spacewar` / SM7325) so the device can boot directly from a standalone `simplefb` (`0xE1000000`) + volume-key menu without a host PC:

1. **Windows 11 ARM64** (chainload `Mu-Silicium` `main` UEFI payload via `booti`)
2. **Android (LineageOS)** (direct boot via `abootimg` / `bootm` with `boot` + `vendor_boot` + `dtbo` + ABL-supplied `bootargs`/FDT)
3. **Linux (postmarketOS / mainline)** (optional triple-boot)

## Staged Verification Plan (Safety Rule: `fastboot boot` RAM boot first)

### Step 0: Primary Capture from Rooted Android
- `cat /proc/cmdline` (complete set of ABL-injected `androidboot.*` arguments)
- `/sys/firmware/fdt` (ABL-patched FDT: `memory`, `reserved-memory`, `chosen`, `simple-framebuffer`, etc.)
- `boot_a` / `vendor_boot_a` / `dtbo_a` header layout (Boot Image Header v3/v4, ramdisk offsets, load addresses)
- `gpio-keys` (Volume Up / Down / Power) and UFS (`1d84000.ufshc`) DTS nodes

### Step 1: Standalone U-Boot RAM Boot (`fastboot boot u-boot-spacewar.img`)
- Build mainline U-Boot (`qcom_defconfig` + SM7325/SC7280 DTB), wrap `u-boot-nodtb.bin` + DTB as an Android boot image, and test strictly via **`fastboot boot`** (RAM-only, no flashing).
- Targets: `simplefb` console/menu output, volume-key input, UFS partition reads (ESP `FAT32`, `boot`, `vendor_boot`), USB gadget console.

### Step 2: U-Boot → `Mu-Silicium` (Windows 11) Direct Chainload
- Load the `Mu-spacewar.img` kernel payload from ESP and jump via `booti`.
- Key check: ensure U-Boot's `cleanup_before_linux()` cleanly hands off MMU-off, flushed caches, stopped UFS, and intact `0xE1000000` framebuffer matching what `Mu-Silicium` expects from ABL.

### Step 3: U-Boot → Android (LineageOS) Direct Boot
- Preserve ABL's dynamic `chosen/bootargs` (verified against Step 0's `/proc/cmdline`) and launch the Android kernel directly via U-Boot `abootimg` (Header v3/v4: `boot` + `vendor_boot` ramdisk concatenation + `dtbo` overlays).

### Step 4: Persistent Install Evaluation (Only After Full RAM-Boot Stability)
- Never run `fastboot flash` until both Windows and Android boot reliably via `fastboot boot`.
- Keep Recovery / fastboot escape paths and full original `boot` backups mandatory.
