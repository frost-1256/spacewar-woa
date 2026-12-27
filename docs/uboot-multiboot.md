English | [日本語](uboot-multiboot.ja.md)

# Standalone Multiboot via Full U-Boot Port (VERIFIED)

**Status: VERIFIED ON HARDWARE (2026-12-27 — standalone Android LineageOS 24.0 + Windows 11 ARM64 dual-boot verified on real silicon)**

Mainline **Das U-Boot** (`qcom_defconfig` / `mach-snapdragon`) ported to Nothing Phone (1) (`spacewar` / SM7325) with a custom `1080×2400` Silica-style `simplefb` (`0xE1000000`) boot splash and interactive volume/power-key boot menu.

## Boot Flow & Menu

On power-on, U-Boot displays a 2.5-second progress bar auto-booting **Android (LineageOS)** by default. Pressing Volume Up or Volume Down opens the 8-item boot menu:

1. **Android (LineageOS)** — Boots Android from ESP `/EFI/spacewar/android-boot_<slot>.img` (fallback: UFS `boot_<slot>`) + UFS `vendor_boot_<slot>` + preserved ABL external FDT (`bootargs`, DTBO overlay, and `/memory` carveouts)
2. **Windows 11 ARM64** — Chainloads `Mu-Silicium` UEFI (`/EFI/spacewar/Mu-spacewar.bin` on UFS ESP — `v36 RELEASE` silent boot with Silicium ACPI BGRT logo) via `booti`
3. **Android (Recovery)** — Same Android boot path with `androidboot.force_normal_boot=1` stripped so `first_stage_init` enters LineageOS Recovery
4. **USB Serial Console** — CDC-ACM gadget shell (`PID 0xd00e`, `bDeviceClass = 0x02`) separated from Fastboot WinUSB (`PID 0xd00d`), including opt-in `slot_success`, `andlog`, and `android_debug_log` commands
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
  - **Android (LineageOS Linux) — `AGGRE1` QoS External Abort Fix (2026-12-27)**:
    - Calling `dev_power_domain_off()` (collapsing `GCC_UFS_PHY_GDSC` at `0x00177004`) or pulsing `GCC_UFS_PHY_BCR` during `ufs_qcom_remove()` caused Linux to take a **synchronous external abort (`ESR 0x96000010`) at `0.722 s`** inside `16e0000.interconnect` (`yupik-aggre1_noc`) when reading `xm_ufs_mem` QoS (`0x016ea008`), because `aggre1_noc` probes before `ufshcd` takes its own GDSC vote and `yupik.c` proceeds to QoS MMIO without checking `clk_bulk_prepare_enable()`.
    - Fixed by draining doorbells, stopping rings, setting `IE = 0` and `HCE = 0`, and **keeping `GCC_UFS_PHY_GDSC` ON (`DM_FLAG_LEAVE_PD_ON`) without BCR pulse or domain collapse**, plus an Android-only pre/post-removal GCC GDSC/CBCR guard (`UFS 0x177004/0x1770cc`, `USB 0x10f004/0x10f080`). Linux `ufs-qcom.c` performs its own host/PHY reset cleanly once `ufshcd` probes.

### 2. Android QTEE Keymaster `os_version` Match (2026-12-27, Critical)
- **Root cause of `2.31 s` `vold` / `keystore2` FBE failure (`reboot: Restarting system with command 'recovery'` at `7.32 s`)**:
  - Before jumping to `boot_<slot>` (or a `fastboot boot` RAM image), Qualcomm ABL reads the 32-bit `os_version` / `os_patch_level` field at offset `0x10` of the Android Boot Image v3 header and sends it to the **TrustZone Keymaster TA (`KM_CMD_SET_BOOT_PARAMS`)**, locking it for the entire boot.
  - Because `u-boot-spacewar.img` previously packed `os_version = 0x00000000` (`0.0.0` / `2000-00`), TrustZone Keymaster rejected hardware-backed `/data` FBE key unwrap (`vold: read_key failed in mount_fstab` → `keystore2` crash → `cryptfs init_user0 Failed` → clean reboot to `recovery`).
- **Fix**:
  - Pack `u-boot-spacewar.img` with **`--os-version 0x220001AA`** (exact match to LineageOS 24.0 `boot.img`: Android `17.0.0`, patch `2026-10`; configurable via `ANDROID_OS_VERSION` in `build.sh`).
  - **Safety rule**: Always match the installed Android `boot.img`'s exact `os_version` (never set an artificially high future patch level, which would trigger an irreversible Keymaster FBE key blob upgrade). Update `ANDROID_OS_VERSION` whenever a LineageOS update bumps its OS version or security patch level. Windows (`Mu-Silicium`) is unaffected.

### 3. Memory Map, Exact ABL FDT Preservation & ARM64 Handoff Hardening
- Skip `PTE_TYPE_FAULT` mapping on `cont-splash@` so the `0xE1000000` framebuffer stays usable.
- Prefer ABL's `external_fdt` `/memory` map over raw SMEM so TZ/QSEE carveouts (`0xb9700000..0xc0000000`) remain excluded.
- Take a validated early snapshot of ABL's raw `external_fdt` before LMB/DM setup, pin Android kernel (`0xa0080000`), FDT (`0xae000000`), and combined initrd (`0xae83c000..0xafffec59`, avoiding the `0xb96ff000` reserved page), and replay the exact 597,877-byte ABL DT layout with only `/chosen/bootargs` and initrd bounds updated.
- Mask `DAIF` (`DAIFSet #15` + `ISB`) before removal and before cache shutdown (fixing an EL1 ARM64 boot-protocol violation where SError `A` remained unmasked at `DAIF=0x2c0`), guard zero-length `qcom-rpmhpd.c` `stub_desc` indexing, enforce `S2CR`→barrier→`SMR` ordering and CB capacity checks in `qcom-hyp-smmu.c`, and bound busy-TCS timeouts in `rpmh-rsc.c`.
- Opt-in diagnostics via USB Serial Console: `setenv android_debug_log 1` patches `/reserved-memory/ramoops/mem-type` to `0` (`Normal-NC`) and appends `initcall_debug ignore_loglevel loglevel=8`, allowing `andlog <bytes>` to capture kernel panics and early userspace errors across warm resets.

### 4. USB Gadget Fixes (`dwc3-generic.c`, `phy-qcom-snps-femto-v2.c`, `dwc3/gadget.c`)
- Assert BCR reset on flat-DT `qcom,snps-dwc3` to clear stale ABL Fastboot USB state.
- Fix swapped `(mask, val)` arguments on `USB2_PHY_USB_PHY_REFCLK_CTRL` and add 10 us POR settle delays.
- Separate USB gadget PIDs in `g_dnl_bind_fixup()` (`0xd00d` Fastboot / `0xd00e` ACM / `0xd00f` UMS) and demote noisy `ep dequeue` logs so `fastboot oem console` never overflows.

## Persistent Install Layout & Recovery

```text
Power On -> ABL (active slot) -> boot_<slot> [u-boot-spacewar.img (~644 KB, os_version=0x220001AA)]
                                   ├─ Android (default, 2.5s) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                   ├─ Windows 11 ARM64        -> ESP:/EFI/spacewar/Mu-spacewar.bin (Mu-Silicium v36 RELEASE BGRT)
                                   └─ Android (Recovery)      -> ESP:/EFI/spacewar/android-boot_<slot>.img (no force_normal_boot)
```

- **Install steps**:
  1. Back up the active `boot_<slot>` (96 MiB) to host PC and copy it to ESP `/EFI/spacewar/android-boot_<slot>.img` (verify identical SHA-256 across all three copies).
  2. Verify `u-boot-spacewar.img`'s v3 header `os_version` matches the active Android `boot_<slot>` header (`0x220001AA` for LineageOS 24.0 / `2026-10`).
  3. Verify Android auto-boot, Windows 11, and Recovery via `fastboot boot u-boot-spacewar.img` (RAM boot) first.
  4. Flash only `boot_<slot>`: `fastboot flash boot_<slot> u-boot-spacewar.img` (leave `vendor_boot_<slot>`, `dtbo_<slot>`, and the inactive slot untouched).
  5. Immediately mark the slot successful (see below) by either booting Android once or running `slot_success boot_<slot>` from U-Boot USB Serial Console.
- **Restore to stock**: Hold Volume Down + Power to enter Qualcomm ABL Fastboot (or select **ABL Fastboot** in U-Boot) and run `fastboot flash boot_<slot> boot_<slot>_orig.img`.
- **Android / KernelSU updates**: Update `/EFI/spacewar/android-boot_<slot>.img` on ESP (and re-pack `u-boot-spacewar.img` with the new `ANDROID_OS_VERSION` if the Android version or security patch level changed). If a LineageOS OTA switches to the inactive slot, ABL boots the updated slot cleanly without bricking.

## A/B `slot-successful` Bit Caveat & `slot_success` Command

- Running `fastboot flash boot_<slot>` or `fastboot set_active <slot>` initializes the Qualcomm ABL GPT partition attributes on `boot_<slot>` (entry offset `0x36`, bits 48–55) as:
  - **Bit 48–49 (Priority)**: `3`
  - **Bit 50 (Active)**: `1`
  - **Bit 51–53 (Tries Remaining)**: `7`
  - **Bit 54 (Successful)**: `0`
  - **Bit 55 (Unbootable)**: `0`
- While Bit 54 (`Successful`) is `0`, ABL decrements `Tries Remaining` on every boot; after 7 Windows-only boots (or failed boots), ABL sets **Bit 55 (`Unbootable = 1`)** and drops into ABL Fastboot (or falls back to the other slot).
- **Verified solutions**:
  1. **U-Boot opt-in `slot_success` command (VERIFIED on UFS LUN 4, 2026-12-27)**: handles Nothing Phone (1)'s actual UFS LUN 4 GPT geometry (4096-byte blocks, 96 entries; `boot_b` is `scsi 4:35`), sets Bit 54 (`Successful = 1`), clears Bit 55 (`Unbootable = 0`), and updates both primary and backup GPT CRC32 checksums:
     ```text
     => slot_success check
     => slot_success boot_b
     ```
  2. **Boot Android once** on the active slot so Android's `bootctrl` HAL / `update_verifier` sets Bit 54 = `1` (recover from Fastboot first via `fastboot set_active <slot>` if needed).
  3. **Set Bit 54 directly with `sgdisk`** (from rooted Android or recovery — automatically recalculates both primary & backup GPT CRC32 checksums):
     ```bash
     ls -l /dev/block/by-name/boot_b           # find the UFS LUN (typically /dev/block/sde)
     sgdisk --print /dev/block/sde             # find partition number N of boot_b
     sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
     ```
