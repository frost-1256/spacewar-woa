English | [日本語](install.ja.md)

# Installation & Safe Servicing

Guide for Windows 11 ARM64 (22H2 `22621.4317` & 26H2 `26300.10253`) on Nothing Phone (1) (`A063` / `spacewar` / `SM7325`, snapshot 2027-01-02). Read [STATUS.md](../STATUS.md) and [known-issues.md](known-issues.md) before modifying partitions. For building and binding the display/GPU driver, see [akatsuki/docs/INSTALL_GUIDE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/INSTALL_GUIDE.md).

## 1. Prerequisites

- Unlocked Nothing Phone (1) (`A063`), PC with `fastboot`, and full backups of Android data and original partition images.
- Windows 11 ARM64 22H2 (`22621.4317`) or 26H2 (`26300.10253`) image (`install.wim` / `.esd`) plus `dism` and `bcdboot`.
- Base SM7325 (Kodiak) driver pack: [woa-a52s/windows_silicon_qcom_kodiak](https://github.com/woa-a52s/windows_silicon_qcom_kodiak) (verified against [patches/patches.json](../patches/patches.json)).
- UEFI: `Mu-spacewar.img` / `Mu-spacewar.bin` from [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) (`v38 RELEASE` silent BGRT build; includes DSDT `v36`, `UfsGuardDxe` LUN 1–4 `fPowerOnWPEn=1`, and 26H2 `10.0.26100.10248` + 22H2 KEP).
- Open-source drivers: core packages (`akatsuki`, `spacewar-ufs-guard`, `spacewar-qup`, `spacewar-ft3680`, `spacewar-audio`) plus optional subsystem packages — see the full repository list in [README.md](../README.md) and [STATUS.md](../STATUS.md).
- Python 3 (for `apply_patches.py`), WDK signing tools (`inf2cat`, `signtool`), and your own private test-signing certificate.
- When reinstalling over a working setup, snapshot critical registry keys first with [tools/spacewar-kit/](../tools/spacewar-kit/README.md).

## 2. Partition Layout & Image Deployment

A proven layout carves two partitions from `userdata` (repartitioning is destructive — verify your GPT layout and backups first):

| Partition | Size / Format | Purpose |
|---|---|---|
| `ESP` | 512 MiB / FAT32 | Windows UEFI boot files, BCD, and (for U-Boot) `/EFI/spacewar/` |
| `WIN` | 64 GiB / NTFS | Windows system volume |

Expose the phone partitions in USB gadget mode (phone Windows stopped) and confirm drive letters (example: `W:` = WIN, `S:` = ESP, `I:` = Windows ISO):

```bat
dism /Get-WimInfo /WimFile:I:\sources\install.wim
dism /Apply-Image /ImageFile:I:\sources\install.wim /Index:<ARM64_INDEX> /ApplyDir:W:\
bcdboot W:\Windows /s S: /f UEFI
```

Confirm `bcdboot` targets the phone's `S:` store — never touch the host PC's BCD.

## 3. Prepare & Stage Drivers

1. **Patch Wi-Fi (required):** From the pristine `windows_silicon_qcom_kodiak` pack:
   ```console
   python3 patches/apply_patches.py qcwlan7325.sys sarv2-allow
   ```
   Pair the patched `qcwlan7325.sys` with Nothing Phone (1) OEM-signed `wpss.mbn` + `bdwlan.elf` + `regdb.bin` (`WlanFWVer = "00228"` in `qcwlan7325.inf`). Do not stage generic Kodiak `WlanFWVer = "00816"` blobs — TrustZone/PIL rejects them with WPSS `Code 43` (`0xC000009E`). Regenerate the `.cat` and test-sign both `.sys` and `.cat`. (Legacy `qcdxkm7325.sys` patching is obsolete; Akatsuki / Epinephrine replaces it.)
2. **Stage drivers offline:** Inject the prepared base pack plus core OSS boot/bus/touch/audio drivers into `W:\`:
   ```bat
   dism /Image:W:\ /Add-Driver /Driver:<PREPARED_DRIVERS_DIR> /Recurse
   ```
   Exclude `qcadcm7325` (incompatible with stock APR ADSP) and `HALs\WatchDog\HalExtQCWdogTimer7325.inf` (registers CSRT `VEN_QCOM&DEV_100B` and writes TZ-protected `APSS_WDOG_CTL` `0x17C10008` during `HalInitSystem`, causing a pre-display silent `BugCheck 0x124 / 0x11`; see [known-issues.md §4](known-issues.md)).

## 4. Offline Baseline Setup (`spacewar-kit`)

`dism /Add-Driver` does not create required `SYSTEM`/`SOFTWARE` hive keys. Configure the offline image before first boot with [tools/spacewar-kit/](../tools/spacewar-kit/README.md):

```powershell
# Optional: back up a working phone before wiping (keep backups outside git)
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-backup.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" -OutDir C:\backups\spacewar-latest

# Apply BCD (testsigning=on, debug=off), QcTrEE, Wi-Fi keys, disabled legacy devices, SleepStudyDisabled=1
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-apply.ps1 `
  -OfflineWinRoot W:\ -OfflineEspRoot S:\ -BackupDir C:\backups\spacewar-latest -FixPwdLastSet

# Verify offline before ejecting USB gadget volumes
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-doctor.ps1 `
  -OfflineWinRoot W:\ -OfflineEspRoot S:\
```

Import your public test certificate (`.cer` only, never the private key) into the phone's `SOFTWARE` hive (`Trusted Root Certification Authorities` and `Trusted Publishers`).

### Key Baseline Rules

- Keep boot-disabled (`ConfigFlags=1`): legacy GPU (`ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0`), `AMSS` (`QCOM0A1C`), `QSM` (`QCOM0A1E`), and `CDSP` (`QCOM0AB0` until CDSP firmware is staged).
- Keep services disabled (`Start=4`): `qci2c` (if present; replaced by `spacewar-qup`) and `cnghwassist`.
- Keep kernel debugging OFF (`bcdedit /debug off`) and Hibernate OFF (`powercfg /h off`, `HibernateEnabled=0`): prevents boot stalls and low-battery S4 `BugCheck 0x124` ([known-issues.md §1](known-issues.md)).
- ADSP & Battery (DSDT `v35+` / `v36`): stage Nothing's reassembled `spacewar_adsp.mbn` + `battmgr.jsn` (`charger_pd`), set `ADSP\Interfaces = {PIL_TZ, GLINK}`, and enable `ACPI\QCOM0A1B` (`spacewar-apply.ps1 -EnableAdsp`; keep disabled on DSDT `≤ v34b`).
- USB-PD & USB-C OTG Host (optional): test-sign and stage `qcusbcucsi7325.inf`, `QcXhciFilter7325.inf`, and `QcUsbFnSsFilter7325.inf`, then enable Host default role via `spacewar-apply.ps1 -EnableUsbOtg` (`OsDefaultRoleSwitchMode=1`).
- Touch keyboard auto-invoke fix (optional): pass `-DisableVirtualButtonKeyboard` to `spacewar-apply.ps1` to disable virtual HID keyboard `HID\CONVERTEDDEVICE&COL01` only (Volume `COL02` and Power `COL03` stay active; `-Local` also sets `EnableDesktopModeAutoInvoke=1`, `DisableNewKeyboardExperience=0`, `TouchKeyboardTapInvoke=2`).

### Additional Requirements for Windows 11 26H2 (`26300.10253`)

1. **UEFI `v38 RELEASE` (`Mu-Silicium`):** Required for 26H2 (`winload.efi`/`ntoskrnl.exe` `10.0.26100.10248`), bundling `HAS_AMCNTENSET0_EL0_UNIMPLEMENTED_ERRATA=1`, EBS re-application of `ApplyPlatformErrataPatches`, `TryPatchWinload10248`, and `UfsGuardDxe` (remains 22H2-compatible).
2. **`QcTrEE.inf` first-boot `specialize` guard:** Clean 26H2 `specialize` resets `QcTrEE\Parameters` to `FSListener=1`, `QseeLogBuffer=1`, and 5 forbidden `SecureServices`, causing a ~10 s boot freeze and PMIC `PS_HOLD` power drop. Pass `-DeferQcTrEE` to `spacewar-apply.ps1` offline (`QcTrEE Start=4`) through `specialize`/OOBE, then re-run `spacewar-apply.ps1 -Local` (without `-DeferQcTrEE`) to restore safe `QcTrEE\Parameters` and `Start=3`.
3. **3-layer UFS LUN 1–5 protection:** Pair UEFI `UfsGuardDxe` with Boot-Start `EpiUfsGuard.sys` in `DiskDrive\LowerFilters` (`EhStorClass`, `EpiUfsGuard`), `Control\BitLocker\PreventDeviceEncryption=1`, WinRE disabled (`reagentc /disable`), and `HiberbootEnabled=0`.
4. **Per-device firmware & extension INFs:** Stage `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin`, Nothing `wpss.mbn`/`bdwlan.elf`/`regdb.bin` (`WlanFWVer=00228`), `C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}`, and `C:\Windows\System32\drivers\Firmware\EpiModem\spacewar_mpss.mbn`. Set `QCOM0A1B` `WaitForVolStartupAppComplete=0`, verify ADSP/CDSP Class subkeys retain `Interfaces`, `MANU` (ADSP), and `RPE_RestartingClientList` (skipped if devices were disabled when extension INFs were staged), and set `Services\EpiSensorRpc\Parameters\AutoAttach=1`.

## 5. Booting Windows

- RAM boot from Qualcomm ABL Fastboot (non-invasive):
  ```console
  fastboot boot Mu-spacewar.img
  ```
- Standalone dual-boot (Android + Windows 11 without a PC): see [uboot-multiboot.md](uboot-multiboot.md).

## 6. Post-Boot Setup & Checklist

1. **Bind Akatsuki / Epinephrine (`ACPI\AKAT0001`):** Inbox `display.inf` outranks test-signed packages, so force-bind from an elevated PowerShell prompt on the phone:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-apply.ps1 -Local `
     -TestCertCer "C:\certs\spacewar_test.cer" -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
   ```
2. **Install optional OSS drivers:** Install any remaining OSS packages (buses, peripherals, camera, NPU/VPU, fingerprint, cellular modem, and `Spacewar Manager`) following each repository's README listed in [README.md](../README.md) and [STATUS.md](../STATUS.md).
3. **Verify baseline (`spacewar-doctor.ps1`):**
   - All 8 CPU cores active, kernel debugging OFF, Hibernate OFF, legacy `qcdxkm7325` disabled (`ConfigFlags=1`), UFS 3-layer guard active.
   - Display bound to Epinephrine (60/90/120 Hz, brightness, OLED sleep/wake).
   - Touch, Wi-Fi, Bluetooth, speakers/mic, battery %, and installed OSS subsystems healthy; USB gadget mode exposes `WIN` and `ESP` offline.

## 7. Safe Servicing & Troubleshooting

Never overwrite protected DriverStore files live on a running phone, and avoid live `devcon update` on an active Epinephrine display driver while DWM is running (`BugCheck 0x10E`) — stage the new package in DriverStore, update service/class references or replace offline, and reboot cleanly.

| Symptom | Check / Fix |
|---|---|
| Boot stalls before logon | Verify `debug = No` in the phone's BCD store |
| `BugCheck 0x124` at critical battery | Disable Hibernate (`powercfg /h off`) and set Critical Battery Action = Shutdown ([known-issues.md §1](known-issues.md)) |
| Touch keyboard does not pop up | Disable `HID\CONVERTEDDEVICE&COL01` only (`spacewar-apply.ps1 -Local -DisableVirtualButtonKeyboard`) and reboot |
| Driver signature error | Verify `testsigning = Yes`, regenerated `.cat`, signed `.sys`/`.cat`, and `.cer` in Root + Trusted Publishers |
| Wi-Fi fails / WPSS Code 43 | Verify `sarv2-allow`, Nothing `wpss.mbn`/`bdwlan.elf`/`regdb.bin` (`WlanFWVer=00228`, not Kodiak `00816`), `QcTrEE\Parameters`, and `PILC`/`WPSS`/`SSDD` keys (`spacewar-doctor.ps1`) |
| Bluetooth Code 10 | Use UEFI bundling DSDT `v21+` (`Mu-Silicium v38 RELEASE`) |
| Battery %, audio, CDSP, or sensors missing | Confirm DSDT `v35+`, `QCOM0A1B`/`QCOM0AB0` enabled, `WaitForVolStartupAppComplete=0`, `spacewar_{adsp,cdsp}.mbn` + `battmgr.jsn`, Class `Interfaces` keys, `EpiSensorRpc\Parameters\AutoAttach=1`, and OSS drivers installed |
| Boot freeze after touching legacy GPU | Restore `VEN_QCOM&DEV_0A36` `ConfigFlags=1` offline ([known-issues.md](known-issues.md#a-restoring-configflags1-offline-system-hive)) |
