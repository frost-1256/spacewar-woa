English | [日本語](uboot-multiboot.ja.md)

# Standalone Multiboot via Das U-Boot (VERIFIED)

**Status: VERIFIED ON HARDWARE (2027-01-02)** — Mainline **Das U-Boot** (`qcom_defconfig` / `mach-snapdragon`) flashed to `boot_<slot>` on Nothing Phone (1) (`spacewar` / SM7325), cold-booting **Android (LineageOS 24.0)** and **Windows 11 ARM64 (22H2 & 26H2)** standalone without a host PC.

## Boot Flow & Menu

Power-on shows a `1080×2400` Silica-style `simplefb` (`0xE1000000`) splash with a 2.5 s countdown auto-booting **Android (LineageOS)**. Pressing Volume Up/Down opens the 8-item menu:

1. **Android (LineageOS)** — ESP `/EFI/spacewar/android-boot_<slot>.img` (fallback: UFS `boot_<slot>`) + UFS `vendor_boot_<slot>` + preserved ABL FDT
2. **Windows 11 ARM64** — ESP `/EFI/spacewar/Mu-spacewar.bin` (`Mu-Silicium v38 RELEASE`, `a8ca635`: silent BGRT UEFI with **26H2 `10.0.26100.10248` + 22H2 KEP** & `UfsGuardDxe` `fPowerOnWPEn=1`) via `booti`
3. **Android (Recovery)** — Same Android path with `androidboot.force_normal_boot=1` stripped
4. **USB Serial Console** — CDC-ACM shell (`PID 0xd00e`) with `slot_success`, `andlog`, and `android_debug_log`
5. **U-Boot Fastboot** — `PID 0xd00d`, `oem run`/`oem console`, 512 MiB USB live-boot buffer (e.g. postmarketOS)
6. **ABL Fastboot** — Writes mode-bootloader (`0x02 << 1`) to PMK8350 SDAM_2 (`0x7148`) and resets into Qualcomm ABL Fastboot
7. **Restart** / 8. **Power off**

## Install, Update & Recovery

```text
Power On -> ABL (active slot) -> boot_<slot> [u-boot-spacewar.img (~644 KB, os_version=0x220001AA)]
                                   ├─ Android (default, 2.5 s) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                   ├─ Windows 11 ARM64         -> ESP:/EFI/spacewar/Mu-spacewar.bin
                                   └─ Android (Recovery)       -> ESP:/EFI/spacewar/android-boot_<slot>.img (no force_normal_boot)
```

- **Install:**
  1. Back up active `boot_<slot>` (96 MiB) to PC and copy it to ESP `/EFI/spacewar/android-boot_<slot>.img` (verify matching SHA-256).
  2. Confirm `u-boot-spacewar.img`'s v3 header `os_version` matches active `boot_<slot>` (`0x220001AA` for LineageOS 24.0 / `2026-10`).
  3. RAM-test Android, Windows 11, and Recovery via `fastboot boot u-boot-spacewar.img` first.
  4. Flash only `boot_<slot>`: `fastboot flash boot_<slot> u-boot-spacewar.img`.
  5. Mark the slot successful (see **A/B Slot Protection** below).
- **Restore stock:** Enter Qualcomm ABL Fastboot (Volume Down + Power, or menu **ABL Fastboot**) → `fastboot flash boot_<slot> boot_<slot>_orig.img`.
- **Android / KernelSU updates:** Replace `/EFI/spacewar/android-boot_<slot>.img` on ESP. If the OS version or security patch level changes, re-pack `u-boot-spacewar.img` with matching `ANDROID_OS_VERSION` (exact match only — never a higher future version).

## A/B `slot-successful` Protection (`slot_success`)

`fastboot flash boot_<slot>` / `set_active` resets GPT partition attributes (offset `0x36`, bits 48–55) to `Priority=3, Active=1, Tries=7, Successful=0, Unbootable=0`. Without Bit 54 (`Successful=1`), 7 Windows-only boots decrement `Tries` to 0 and set Bit 55 (`Unbootable=1`).

Pick any one of these after flashing:
1. **U-Boot `slot_success` (VERIFIED on UFS LUN 4: 4096 B blocks, 96 entries, `boot_b = scsi 4:35`; runs before Windows UEFI `UfsGuardDxe` latches `fPowerOnWPEn=1`)** — sets Bit 54, clears Bit 55, and updates primary + backup GPT CRC32:
   ```text
   => slot_success check
   => slot_success boot_b
   ```
2. **Boot Android once** — Android's `bootctrl` HAL sets Bit 54 automatically.
3. **`sgdisk` from rooted Android / recovery:**
   ```bash
   ls -l /dev/block/by-name/boot_b           # typically /dev/block/sde
   sgdisk --print /dev/block/sde             # find partition number N
   sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
   ```

## Key Technical Fixes

| Area | Root Cause Solved | Fix |
|---|---|---|
| **UFS Warm-Attach (`Mu-Silicium`)** | `UFSDxe.efi` (`skip_init=1`) expects ABL's HS-Gear4 / 300 MHz link with `HCE=1` & `GCC_UFS_PHY_GDSC` ON; cold U-Boot UFS init downgraded to Gear3/150 MHz and collapsed GDSC | Warm-attach when `HCE&1 && (HCS&0xf)==0xf`; re-enable `vcc`/`vccq` + send SCSI `START STOP UNIT` (ACTIVE) to WLUN `0xD0`; Windows handoff restores ABL rings with `HCE=1`, `DM_FLAG_LEAVE_PD_ON`, and owned SMMU SMR/CB cleanup |
| **Android `AGGRE1` QoS Abort (`0.722 s`)** | `ufs_qcom_remove()` collapsing `GCC_UFS_PHY_GDSC` (`0x177004`) caused `16e0000.interconnect` (`yupik-aggre1_noc`) to hit synchronous external abort `ESR 0x96000010` reading `xm_ufs_mem` QoS (`0x016ea008`) before `ufshcd` probed | Stop DMA/rings (`IE=0`, `HCE=0`) **without** BCR pulse or `dev_power_domain_off()`; keep `GCC_UFS_PHY_GDSC` ON (`DM_FLAG_LEAVE_PD_ON`) + Android-only pre/post GCC check (`UFS 0x177004/0x1770cc`, `USB 0x10f004/0x10f080`) |
| **Android Keymaster FBE Failure (`2.31 s`)** | ABL sends `boot.img` header `os_version` (offset `0x10`) to TrustZone Keymaster (`KM_CMD_SET_BOOT_PARAMS`); U-Boot packed `0x00000000`, so Keymaster rejected `/data` FBE unwrap (`vold: read_key failed`, `keystore2` crash → `reboot recovery` at `7.32 s`) | Pack `u-boot-spacewar.img` with exact matching `--os-version 0x220001AA` (LineageOS 24.0: `17.0.0`, patch `2026-10`; `ANDROID_OS_VERSION` in `build.sh`). Windows is unaffected |
| **Memory Map, FDT & EL1 Handoff** | High-DDR placement collided with reserved page `0xb96ff000`; EL1 jumped with SError unmasked (`DAIF=0x2c0`); `qcom-rpmhpd` OOB-read zero-length `stub_desc` | Early validated ABL FDT snapshot; pin Android to `0xa0080000` (kernel), `0xae000000` (exact 597,877 B ABL FDT), `0xae83c000..0xafffec59` (initrd); `DAIFSet #15` + `ISB`; bounds/order guards in `qcom-rpmhpd`, `qcom-hyp-smmu` (`S2CR`→`SMR`), `rpmh-rsc`; skip `PTE_TYPE_FAULT` on `cont-splash@` |
| **USB Gadget & Diagnostics** | Stale ABL USB state, swapped `REFCLK_SEL` args, PID conflict between Fastboot & ACM, WB-cached `ramoops` lost on watchdog bite | BCR reset on `qcom,snps-dwc3`, `REFCLK_SEL` arg fix + 10 us POR delay, split PIDs (`0xd00d`/`0xd00e`/`0xd00f`), opt-in `android_debug_log=1` (`ramoops` Normal-NC `mem-type=0` + `initcall_debug`) & `andlog <bytes>` |
