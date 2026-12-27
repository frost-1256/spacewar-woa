English | [日本語](uboot-multiboot.ja.md)

# Standalone Multiboot via Full U-Boot Port (VERIFIED)

**Status: VERIFIED ON HARDWARE (2026-12-26 — flashed to `boot_<slot>`, cold-booting standalone without a host PC)**

Mainline **Das U-Boot** (`qcom_defconfig` / `mach-snapdragon`) ported to Nothing Phone (1) (`spacewar` / SM7325) with a custom `1080×2400` Silica-style `simplefb` (`0xE1000000`) boot splash and interactive volume/power-key boot menu.

## Boot Flow & Menu

On power-on, U-Boot displays a 2.5-second progress bar auto-booting **Android (LineageOS)** by default. Pressing Volume Up or Volume Down opens the 8-item boot menu:

1. **Android (LineageOS)** — Boots Android from ESP `/EFI/spacewar/android-boot_<slot>.img` (fallback: UFS `boot_<slot>`) + UFS `vendor_boot_<slot>` + preserved ABL external FDT (`bootargs`, DTBO overlay, and `/memory` carveouts)
2. **Windows 11 ARM64** — Chainloads `Mu-Silicium` UEFI (`/EFI/spacewar/Mu-spacewar.bin` on UFS ESP) via `booti`
3. **Android (Recovery)** — Same Android boot path with `androidboot.force_normal_boot=1` stripped so `first_stage_init` enters LineageOS Recovery
4. **USB Serial Console** — CDC-ACM gadget shell (`PID 0xd00e`, `bDeviceClass = 0x02`) separated from Fastboot WinUSB (`PID 0xd00d`)
5. **U-Boot Fastboot** — `PID 0xd00d`, `fastboot oem run` / `fastboot oem console`, plus 512 MiB `fastboot_bootcmd` buffer for USB live-booting postmarketOS / mainline Linux
6. **ABL Fastboot** — Writes mode-bootloader (`0x02 << 1`) to PMK8350 SDAM_2 (`0x7148`) and resets directly into Qualcomm ABL Fastboot
7. **Restart**
8. **Power off**

## Key Technical Findings & Fixes

### 1. UFS Warm-Attach & OS-Specific Handoff (`ufs-uclass.c`, `ufs-qcom.c`)
- **Why cold U-Boot UFS init broke `Mu-Silicium` (`UFSDxe.efi`)**:
  - `UFSDxe.efi` sets `skip_init = 1` on real silicon, skipping controller reset, clock setup, QMP PHY init, and link startup, and expecting ABL's active **HS-Gear4 / 300 MHz** UFS state with `HCE = 1` and `GCC_UFS_PHY_GDSC` ON.
  - Cold U-Boot UFS init downgraded `GCC_UFS_PHY_UNIPRO_CORE_CLK` to 150 MHz, downgraded QMP PHY to HS-Gear3, and enabled `REG_UFS_CFG2` clock gating; additionally, omitting `DM_FLAG_LEAVE_PD_ON` caused U-Boot's `device-remove.c` to collapse `GCC_UFS_PHY_GDSC` during `OS_PREPARE`, crashing `UFSDxe.efi` on its first `HCS` (`0x01d84030`) read.
- **Warm-attach solution**:
  - When `HCE & 1` and `(HCS & 0x0f) == 0x0f`, U-Boot warm-attaches to ABL's running HS-Gear4 / 300 MHz UFS link without touching clocks, QMP PHY, `REG_UFS_CFG2`, TLMM GPIO 175, or BCR resets.
  - Because ABL places the UFS device into Sleep mode and disables `vcc-supply` (`vreg_l7b_2p96`) on exit (matching `UFSDxe.efi`'s `ufs_bsp_volt_set(0, ON)` before `skip_init = 1`), U-Boot re-enables `vcc-supply` / `vccq-supply` via RPMh and sends SCSI `START STOP UNIT` (`CDB 1B 00 00 00 10 00`, Power Condition = `1` ACTIVE) to UFS Device WLUN (`0xD0`), guarding zero-length DMA cache ops (`dc civac` on NULL `pdata`) and clearing timed-out slots via `UTRLCLR`.
- **OS-specific `OS_PREPARE` handoff (`ufs_cold_handoff`)**:
  - **Windows 11 (`Mu-Silicium`)**: restores ABL's original `UTRLBA/U`, `UTMRLBA/U`, `UTRLRSR`, `UTMRLRSR` with `IE = 0`, `HCE = 1`, and `GCC_UFS_PHY_GDSC` ON (`DM_FLAG_LEAVE_PD_ON`), and restores any U-Boot-owned SMMU SMR/CB entries.
  - **Android (LineageOS Linux)**: cleanly stops UFS (`IE = 0`, rings off, `HCE = 0`, 20 us `GCC_UFS_PHY_BCR` reset pulse, `dev_power_domain_off()` for GDSC off) and leaves SMMU untouched (upstream Linux-compatible behavior).

### 2. Memory Map & FDT Preservation (`arch/arm/mach-snapdragon/board.c`, `mem_map.c`)
- Skip `PTE_TYPE_FAULT` mapping on `cont-splash@` so the `0xE1000000` framebuffer stays usable.
- Prefer ABL's `external_fdt` `/memory` map over raw SMEM so TZ/QSEE carveouts (`0xb9700000..0xc0000000`) remain excluded when `booti` fixes up `/memory` for Android.
- Preserve ABL's full `external_fdt` (with `vendor_boot` DTB, applied `dtbo` overlay, and `/chosen/bootargs`) in an LMB buffer at `qcom_late_init()`.

### 3. USB Gadget Fixes (`dwc3-generic.c`, `phy-qcom-snps-femto-v2.c`, `dwc3/gadget.c`)
- Assert BCR reset on flat-DT `qcom,snps-dwc3` to clear stale ABL Fastboot USB state.
- Fix swapped `(mask, val)` arguments on `USB2_PHY_USB_PHY_REFCLK_CTRL` and add 10 us POR settle delays.
- Separate USB gadget PIDs in `g_dnl_bind_fixup()` (`0xd00d` Fastboot / `0xd00e` ACM / `0xd00f` UMS) and demote noisy `ep dequeue` logs so `fastboot oem console` never overflows.

## Persistent Install Layout & Recovery

```text
Power On -> ABL (active slot) -> boot_<slot> [u-boot-spacewar.img (640 KB)]
                                   ├─ Android (default, 2.5s) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                   ├─ Windows 11 ARM64        -> ESP:/EFI/spacewar/Mu-spacewar.bin
                                   └─ Android (Recovery)      -> ESP:/EFI/spacewar/android-boot_<slot>.img (no force_normal_boot)
```

- **Install steps**:
  1. Back up the active `boot_<slot>` (96 MiB) to host PC and copy it to ESP `/EFI/spacewar/android-boot_<slot>.img` (verify identical SHA-256 across all three copies).
  2. Verify Android auto-boot, Windows 11, and Recovery via `fastboot boot u-boot-spacewar.img` (RAM boot) first.
  3. Flash only `boot_<slot>`: `fastboot flash boot_<slot> u-boot-spacewar.img` (leave `vendor_boot_<slot>`, `dtbo_<slot>`, and the inactive slot untouched).
- **Restore to stock**: Hold Volume Down + Power to enter Qualcomm ABL Fastboot (or select **ABL Fastboot** in U-Boot) and run `fastboot flash boot_<slot> boot_<slot>_orig.img`.
- **Android / KernelSU updates**: Update `/EFI/spacewar/android-boot_<slot>.img` on ESP. If a LineageOS OTA switches to the inactive slot, ABL boots the updated slot cleanly without bricking.

## A/B `slot-successful` Bit Caveat (Important)

- Running `fastboot flash boot_<slot>` or `fastboot set_active <slot>` initializes the Qualcomm ABL GPT partition attributes on `boot_<slot>` (entry offset `0x36`, bits 48–55) as:
  - **Bit 48–49 (Priority)**: `3`
  - **Bit 50 (Active)**: `1`
  - **Bit 51–53 (Tries Remaining)**: `7`
  - **Bit 54 (Successful)**: `0`
  - **Bit 55 (Unbootable)**: `0`
- While Bit 54 (`Successful`) is `0`, ABL decrements `Tries Remaining` on every boot; after 7 Windows-only boots (or failed boots), ABL sets **Bit 55 (`Unbootable = 1`)** and drops into ABL Fastboot (or falls back to the other slot).
- **Workarounds**:
  1. **Boot Android once** on the active slot so Android's `bootctrl` HAL / `update_verifier` sets Bit 54 = `1` (recover from Fastboot first via `fastboot set_active <slot>` if needed).
  2. **Set Bit 54 directly with `sgdisk`** (from rooted Android or recovery — automatically recalculates both primary & backup GPT CRC32 checksums):
     ```bash
     ls -l /dev/block/by-name/boot_b           # find the UFS LUN (typically /dev/block/sde)
     sgdisk --print /dev/block/sde             # find partition number N of boot_b
     sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
     ```
     *(If ever editing raw GPT entry offset `0x36` directly, OR `0x40` / clear `0x80` AND recalculate CRC32 for the partition entry array plus both primary and backup GPT headers, or ABL will treat the GPT as corrupt.)*
- **Planned improvement (`u-boot-spacewar`)**: Automatically set GPT Bit 54 (`Successful`) & clear Bit 55 (`Unbootable`) with proper primary/backup GPT CRC32 update directly from U-Boot (or a Windows-side helper) so repeated Windows-only boots never exhaust `slot-retry-count`.
