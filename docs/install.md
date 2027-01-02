English | [日本語](install.ja.md)

# Installation & Safe Servicing

Guide for **Windows 11 ARM64 (22H2 & 26H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / `SM7325`, snapshot **2027-01-02**). Read [STATUS.md](../STATUS.md) and [known-issues.md](known-issues.md) before modifying partitions. For building and binding the display/GPU driver, see [akatsuki/docs/INSTALL_GUIDE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/INSTALL_GUIDE.md).

## 1. Prerequisites

- Unlocked Nothing Phone (1) (`A063`), PC with `fastboot`, and a full backup of Android data and original partition images.
- Windows 11 ARM64 **22H2** (`22621.4317`) or **26H2** (`26300.10253`) image (`install.wim` / `.esd`) and Windows servicing tools (`dism`, `bcdboot`).
- **Base SM7325 (Kodiak) driver pack:** [woa-a52s/windows_silicon_qcom_kodiak](https://github.com/woa-a52s/windows_silicon_qcom_kodiak) (verified against [patches/patches.json](../patches/patches.json)).
- **UEFI:** `Mu-spacewar.img` / `Mu-spacewar.bin` from [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) (`v38 RELEASE` silent BGRT build; includes DSDT `v36`, `UfsGuardDxe` LUN 1–4 HW write-protect, and 26H2 `10.0.26100.10248` + 22H2 KEP).
- **Open-source drivers:** [akatsuki](https://github.com/frost-1256/akatsuki) (display & GPU), [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (QUPv3 I²C/UART/SPI buses, replacing stock `qci2c`/`qcuart`/`qcgpi`/`qcspi`), [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (touch), [spacewar-audio](https://github.com/frost-1256/spacewar-audio) (speakers & mic), plus optional [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph), [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors), [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics), [spacewar-port](https://github.com/frost-1256/spacewar-port), [spacewar-camera](https://github.com/frost-1256/spacewar-camera), [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint), [spacewar-modem](https://github.com/frost-1256/spacewar-modem), and [spacewar-manager](https://github.com/frost-1256/spacewar-manager).
- Python 3 (for `apply_patches.py`), WDK catalog/signing tools (`inf2cat`, `signtool`), and your own private test-signing certificate.
- If reinstalling over an existing setup, snapshot critical registry keys first with [tools/spacewar-kit/](../tools/spacewar-kit/README.md).

## 2. Partition Layout & Image Deployment

A demonstrated layout carves two partitions from `userdata` (repartitioning is destructive — verify your exact GPT layout and backups first):

| Partition | Size / Format | Purpose |
|---|---|---|
| `ESP` | 512 MiB / FAT32 | Windows UEFI boot files, BCD, and (for U-Boot) `/EFI/spacewar/` |
| `WIN` | 64 GiB / NTFS | Windows system volume |

Expose the phone partitions in USB gadget mode (with phone Windows stopped) and confirm their drive letters (example placeholders: `W:` = WIN, `S:` = ESP, `I:` = Windows ISO):

```bat
dism /Get-WimInfo /WimFile:I:\sources\install.wim
dism /Apply-Image /ImageFile:I:\sources\install.wim /Index:<ARM64_INDEX> /ApplyDir:W:\
bcdboot W:\Windows /s S: /f UEFI
```

Always confirm `bcdboot` targeted the phone's `S:` store — never modify the host PC's BCD.

## 3. Prepare & Stage Drivers

1. **Patch Wi-Fi (required):** From the pristine `windows_silicon_qcom_kodiak` pack:
   ```console
   python3 patches/apply_patches.py qcwlan7325.sys sarv2-allow
   ```
   Pair the patched `qcwlan7325.sys` with **Nothing Phone (1) OEM-signed `wpss.mbn` + `bdwlan.elf` + `regdb.bin`** (`WlanFWVer = "00228"` in `qcwlan7325.inf`). Do **not** install generic Kodiak `WlanFWVer = "00816"` firmware blobs on Nothing Phone (1) — TrustZone/PIL rejects them and WPSS fails with `Code 43` (`0xC000009E`). Regenerate its `.cat` and sign both `.sys` and `.cat` with your test certificate.
   *(Legacy `qcdxkm7325.sys` patching is unnecessary — **Akatsuki / Epinephrine** replaces it.)*
2. **Stage drivers offline:** Inject the prepared base pack plus `spacewar-ft3680` and `spacewar-audio` into `W:\`:
   ```bat
   dism /Image:W:\ /Add-Driver /Driver:<PREPARED_DRIVERS_DIR> /Recurse
   ```
   Exclude `qcadcm7325` (incompatible with stock APR ADSP) and **`HALs\WatchDog\HalExtQCWdogTimer7325.inf`** (registers CSRT `VEN_QCOM&DEV_100B` and writes to TZ-protected `APSS_WDOG_CTL` at `0x17C10008` during early `HalInitSystem`, causing a pre-display silent `BugCheck 0x124 / 0x11`; see [known-issues.md §5](known-issues.md)).

## 4. Offline Baseline Setup (`spacewar-kit`)

Because `dism /Add-Driver` does not recreate required SYSTEM/SOFTWARE hive settings, configure the offline image before first boot using [tools/spacewar-kit/](../tools/spacewar-kit/README.md):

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

Import your **public** test certificate (`.cer`, never the private key) into the phone's `SOFTWARE` hive (`Trusted Root Certification Authorities` and `Trusted Publishers`).

### Key Baseline Rules
- **Keep disabled at boot (`ConfigFlags=1`):** legacy GPU (`ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0`), `AMSS` (`QCOM0A1C`), `QSM` (`QCOM0A1E`), `CDSP` (`QCOM0AB0`).
- **Keep services disabled (`Start=4`):** `qci2c` (if still present; replaced/removed by `spacewar-qup`), `cnghwassist`.
- **Keep kernel debugging OFF (`bcdedit /debug off`) and Hibernate OFF (`powercfg /h off`, `HibernateEnabled=0`):** prevents boot stalls and low-battery S4 `BugCheck 0x124` (see [known-issues.md §2](known-issues.md)).
- **ADSP & Battery (DSDT `v35+` / `v36`):** Place Nothing's reassembled stock `spacewar_adsp.mbn` + `battmgr.jsn` (`charger_pd`), set `ADSP\Interfaces` to `{PIL_TZ, GLINK}`, and enable `ACPI\QCOM0A1B` (`spacewar-apply.ps1 -EnableAdsp`). *(On older DSDTs `≤ v34b`, keep ADSP disabled.)*
- **USB-PD & USB-C OTG Host (optional):** Test-sign and stage `qcusbcucsi7325.inf`, `QcXhciFilter7325.inf`, and `QcUsbFnSsFilter7325.inf` from the Kodiak pack, then enable Host default role via `spacewar-apply.ps1 -EnableUsbOtg` (`OsDefaultRoleSwitchMode=1`).
- **Touch keyboard auto-invoke fix (optional):** Windows' `ButtonConverter` exposes a virtual HID keyboard (`HID\CONVERTEDDEVICE&COL01`) that can suppress the on-screen touch keyboard. Pass `-DisableVirtualButtonKeyboard` to `spacewar-apply.ps1` to disable `COL01` only (Volume `COL02` and Power `COL03` stay intact; in `-Local` mode it also sets `EnableDesktopModeAutoInvoke=1`, `DisableNewKeyboardExperience=0`, `TouchKeyboardTapInvoke=2`).

### Additional Requirements for Windows 11 26H2 (`26300.10253`)

1. **UEFI `v38` (`Mu-Silicium`):** Required for 26H2 (`winload.efi`/`ntoskrnl.exe` `10.0.26100.10248`), enabling `HAS_AMCNTENSET0_EL0_UNIMPLEMENTED_ERRATA=1`, EBS re-application of `ApplyPlatformErrataPatches`, `TryPatchWinload10248`, and `UfsGuardDxe` (remains 100% 22H2 compatible).
2. **`QcTrEE.inf` first-boot `specialize` guard:** On clean 26H2 installs, first-boot `specialize` overwrites offline `QcTrEE\Parameters` back to `FSListener=1`, `QseeLogBuffer=1`, and 5 forbidden `SecureServices`, causing a ~10 s boot freeze and PMIC `PS_HOLD` power drop. Pass `-DeferQcTrEE` to `spacewar-apply.ps1` offline (`QcTrEE Start=4`) through `specialize`/OOBE, then re-run `spacewar-apply.ps1 -Local` (without `-DeferQcTrEE`) to restore `Start=3` with safe `QcTrEE\Parameters`.
3. **3-layer UFS LUN 1–5 protection:** Keep `UfsGuardDxe` in UEFI, stage Boot-Start `EpiUfsGuard.sys` in `DiskDrive\LowerFilters` (`EhStorClass`, `EpiUfsGuard`), set `Control\BitLocker\PreventDeviceEncryption=1`, disable WinRE (`reagentc /disable`), and keep `HiberbootEnabled=0`.
4. **Per-device firmware & extension INFs:** Stage `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin` (touch), Nothing Phone (1) `wpss.mbn`/`bdwlan.elf`/`regdb.bin` (`WlanFWVer=00228`), and `C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}` + `Firmware\EpiModem\spacewar_mpss.mbn`. Set `QCOM0A1B` `WaitForVolStartupAppComplete=0`, verify ADSP/CDSP Class subkeys retain `Interfaces`, `MANU` (ADSP), and `RPE_RestartingClientList` (extension INFs skip these if devices were disabled when staged), and ensure `Services\EpiSensorRpc\Parameters\AutoAttach=1` for sensors/auto-rotation.

## 5. Booting Windows

- **RAM boot from Qualcomm ABL Fastboot (non-invasive):**
  ```console
  fastboot boot Mu-spacewar.img
  ```
- **Standalone dual-boot (Android + Windows 11 without a PC):** See [docs/uboot-multiboot.md](uboot-multiboot.md).

## 6. Post-Boot Setup & Checklist

1. **Bind Akatsuki / Epinephrine (`ACPI\AKAT0001`):** Inbox `display.inf` outranks test-signed packages, so force-bind on the phone from an elevated PowerShell prompt:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-apply.ps1 -Local `
     -TestCertCer "C:\certs\spacewar_test.cer" -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
   ```
2. **Install optional OSS drivers:** Follow each repository's README for [spacewar-qup](https://github.com/frost-1256/spacewar-qup), [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph), [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors), [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics), [spacewar-port](https://github.com/frost-1256/spacewar-port), [spacewar-camera](https://github.com/frost-1256/spacewar-camera), [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint), [spacewar-modem](https://github.com/frost-1256/spacewar-modem), and [spacewar-manager](https://github.com/frost-1256/spacewar-manager).
3. **Verify baseline (`spacewar-doctor.ps1`):**
   - All 8 CPU cores active, kernel debugging OFF, Hibernate OFF, legacy `qcdxkm7325` disabled (`ConfigFlags=1`).
   - Display running on **Epinephrine** (60/90/120 Hz, brightness, OLED sleep/wake).
   - Touch, Wi-Fi, Bluetooth, speakers/mic, battery %, and any installed OSS drivers (`EpiGlyph`, `EpiSensors`, `EpiHaptics`, `EpiPort`) working.
   - USB gadget mode can expose `WIN` and `ESP` for offline recovery.

## 7. Safe Servicing & Troubleshooting

**DriverStore & active-display rule:** Never overwrite protected driver files live on a running phone. Also avoid live `devcon update` on an already-active **Epinephrine** display driver while DWM is running (`BugCheck 0x10E`) — stage the new package in DriverStore, update the service/class references or replace offline, and reboot cleanly.

| Symptom | Check / Fix |
|---|---|
| Boot stalls before logon | Verify `debug = No` in the phone's BCD store |
| `BugCheck 0x124` when battery hits critical % | Disable Hibernate (`powercfg /h off`) and set Critical Battery Action = Shutdown ([known-issues.md §2](known-issues.md)) |
| Touch keyboard does not pop up automatically | Disable `HID\CONVERTEDDEVICE&COL01` only (`spacewar-apply.ps1 -Local -DisableVirtualButtonKeyboard`) and reboot |
| Driver fails to load (signature error) | Verify `testsigning = Yes`, regenerated `.cat`, both `.sys`/`.cat` signed, and `.cer` in Root + Trusted Publishers |
| Wi-Fi fails to start / WPSS Code 43 | Verify `sarv2-allow` patch, Nothing Phone (1) `wpss.mbn`/`bdwlan.elf`/`regdb.bin` (`WlanFWVer=00228`, not generic Kodiak `00816`), `QcTrEE\Parameters`, and `PILC`/`WPSS`/`SSDD` keys (`spacewar-doctor.ps1`) |
| Bluetooth Code 10 | Ensure UEFI bundles DSDT `v21+` (`v38` recommended) |
| Battery %, audio, CDSP, or sensors missing | Confirm DSDT `v35+`, `QCOM0A1B`/`QCOM0AB0` enabled, `WaitForVolStartupAppComplete=0`, `spacewar_{adsp,cdsp}.mbn` + `battmgr.jsn`, Class `Interfaces` keys, `EpiSensorRpc\Parameters\AutoAttach=1`, and OSS drivers installed |
| Boot freeze after touching legacy GPU | Inspect `VEN_QCOM&DEV_0A36` offline and restore `ConfigFlags=1` ([known-issues.md](known-issues.md#a-restoring-configflags1-offline-system-hive)) |
