English | [日本語](uboot-multiboot.ja.md)

# Standalone Multiboot via Das U-Boot

Snapshot: 2027-01-02 — Mainline Das U-Boot (`qcom_defconfig` / `mach-snapdragon`) flashed to `boot_<slot>` on Nothing Phone (1) (`spacewar` / `SM7325`), cold-booting Android (LineageOS 24.0) and Windows 11 ARM64 (22H2 & 26H2) standalone without a PC.

## Boot Flow & Menu

Power-on displays a `1080×2400` `simplefb` (`0xE1000000`) splash with a 2.5 s countdown that auto-boots Android. Pressing Volume Up/Down opens the 8-item menu:

1. Android (LineageOS) — ESP `/EFI/spacewar/android-boot_<slot>.img` (fallback: UFS `boot_<slot>`) + UFS `vendor_boot_<slot>` + preserved ABL FDT
2. Windows 11 ARM64 — ESP `/EFI/spacewar/Mu-spacewar.bin` (`Mu-Silicium v38 RELEASE` `a8ca635`: silent BGRT UEFI with 26H2 `10.0.26100.10248` + 22H2 KEP and `UfsGuardDxe` `fPowerOnWPEn=1`) via `booti`
3. Android (Recovery) — Same Android path with `androidboot.force_normal_boot=1` stripped
4. USB Serial Console — CDC-ACM shell (`PID 0xd00e`) providing `slot_success`, `andlog`, and `android_debug_log`
5. U-Boot Fastboot — `PID 0xd00d`, `oem run`/`oem console`, 512 MiB USB live-boot buffer (e.g. postmarketOS)
6. ABL Fastboot — Writes `mode-bootloader` (`0x02 << 1`) to PMK8350 SDAM_2 (`0x7148`) and resets into Qualcomm ABL Fastboot
7. Restart / 8. Power off

## Install, Update & Recovery

```text
Power On -> ABL (active slot) -> boot_<slot> [u-boot-spacewar.img (~644 KB, os_version=0x220001AA)]
                                   ├─ Android (default, 2.5 s) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                   ├─ Windows 11 ARM64         -> ESP:/EFI/spacewar/Mu-spacewar.bin
                                   └─ Android (Recovery)       -> ESP:/EFI/spacewar/android-boot_<slot>.img (no force_normal_boot)
```

- Install:
  1. Back up active `boot_<slot>` (96 MiB) to PC and copy it to ESP `/EFI/spacewar/android-boot_<slot>.img` (verify matching SHA-256).
  2. Confirm `u-boot-spacewar.img`'s v3 header `os_version` matches active `boot_<slot>` (`0x220001AA` for LineageOS 24.0 / `2026-10`).
  3. RAM-test Android, Windows 11, and Recovery first via `fastboot boot u-boot-spacewar.img`.
  4. Flash `boot_<slot>` only: `fastboot flash boot_<slot> u-boot-spacewar.img`.
  5. Mark the slot successful immediately (see below).
- Restore stock: Enter Qualcomm ABL Fastboot (Volume Down + Power, or menu item 6) and run `fastboot flash boot_<slot> boot_<slot>_orig.img`.
- Android / KernelSU updates: Replace `/EFI/spacewar/android-boot_<slot>.img` on ESP. Whenever Android's OS version or security patch level changes, re-pack `u-boot-spacewar.img` with the exact matching `ANDROID_OS_VERSION` (never a higher future value).

## A/B `slot-successful` Protection (`slot_success`)

`fastboot flash boot_<slot>` and `set_active` reset GPT partition attributes (offset `0x36`, bits 48–55) to `Priority=3, Active=1, Tries=7, Successful=0, Unbootable=0`. Without Bit 54 (`Successful=1`), 7 consecutive Windows-only boots exhaust `Tries` and set Bit 55 (`Unbootable=1`).

Run any one of these after flashing:
1. U-Boot `slot_success` (UFS LUN 4: 4096 B blocks, 96 entries, `boot_b = scsi 4:35`; runs before Windows UEFI `UfsGuardDxe` latches `fPowerOnWPEn=1`) — sets Bit 54, clears Bit 55, and updates primary + backup GPT CRC32:
   ```text
   => slot_success check
   => slot_success boot_b
   ```
2. Boot Android once (`bootctrl` HAL sets Bit 54 automatically).
3. `sgdisk` from rooted Android or recovery:
   ```bash
   ls -l /dev/block/by-name/boot_b           # typically /dev/block/sde
   sgdisk --print /dev/block/sde             # find partition number N
   sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
   ```

## Key Technical Fixes

| Area | Root Cause | Fix |
|---|---|---|
| UFS Warm-Attach (`Mu-Silicium`) | `UFSDxe.efi` (`skip_init=1`) requires ABL's HS-Gear4 / 300 MHz link with `HCE=1` and `GCC_UFS_PHY_GDSC` ON; cold U-Boot init dropped to Gear3/150 MHz and collapsed GDSC | Warm-attach when `HCE&1 && (HCS&0xf)==0xf`, re-enable `vcc`/`vccq`, send SCSI `START STOP UNIT` (ACTIVE) to WLUN `0xD0`, and restore ABL rings (`HCE=1`, `DM_FLAG_LEAVE_PD_ON`) + clean owned SMMU SMR/CBs on Windows handoff |
| Android `AGGRE1` QoS Abort | `ufs_qcom_remove()` collapsing `GCC_UFS_PHY_GDSC` (`0x177004`) caused `16e0000.interconnect` (`yupik-aggre1_noc`) to hit `ESR 0x96000010` reading `xm_ufs_mem` QoS (`0x016ea008`) before `ufshcd` probed | Stop DMA/rings (`IE=0`, `HCE=0`) without BCR pulse or `dev_power_domain_off()`; keep `GCC_UFS_PHY_GDSC` ON (`DM_FLAG_LEAVE_PD_ON`) with Android pre/post GCC check (`UFS 0x177004/0x1770cc`, `USB 0x10f004/0x10f080`) |
| Android Keymaster FBE Failure | ABL passes `boot.img` `os_version` (offset `0x10`) to TZ Keymaster (`KM_CMD_SET_BOOT_PARAMS`); `0x00000000` rejected `/data` FBE key unwrap (`vold`/`keystore2` → recovery reboot) | Pack `u-boot-spacewar.img` with exact matching `--os-version 0x220001AA` (LineageOS 24.0 `17.0.0` / `2026-10`; `ANDROID_OS_VERSION` in `build.sh`) |
| Memory Map, FDT & EL1 Handoff | High-DDR placement hit reserved `0xb96ff000`; EL1 jumped with SError unmasked (`DAIF=0x2c0`); `qcom-rpmhpd` OOB-read zero-length `stub_desc` | Snapshot ABL FDT early; pin Android to `0xa0080000` (kernel), `0xae000000` (597,877 B ABL FDT), `0xae83c000..0xafffec59` (initrd); execute `DAIFSet #15` + `ISB`; harden `qcom-rpmhpd`, `qcom-hyp-smmu` (`S2CR`→`SMR`), `rpmh-rsc`, and skip `PTE_TYPE_FAULT` on `cont-splash@` |
| USB Gadget & Diagnostics | Stale ABL USB state, swapped `REFCLK_SEL` args, Fastboot/ACM PID collision, WB-cached `ramoops` lost on watchdog reset | BCR reset `qcom,snps-dwc3`, fix `REFCLK_SEL` + 10 us POR delay, split PIDs (`0xd00d`/`0xd00e`/`0xd00f`), add opt-in `android_debug_log=1` (`ramoops` Normal-NC `mem-type=0` + `initcall_debug`) and `andlog <bytes>` |
