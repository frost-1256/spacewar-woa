English | [日本語](install.ja.md)

# Installation & Safe Servicing

Guide for **Windows 11 ARM64 (22H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / `SM7325`, snapshot **2026-12-27**). Read [STATUS.md](../STATUS.md) and [known-issues.md](known-issues.md) before modifying partitions. For building and binding the display/GPU driver, see [akatsuki/docs/INSTALL_GUIDE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/INSTALL_GUIDE.md).

## 1. Prerequisites

- Unlocked Nothing Phone (1) (`A063`), PC with `fastboot`, and a full backup of Android data and original partition images.
- Windows 11 ARM64 **22H2** image (`install.wim` / `.esd`) and Windows servicing tools (`dism`, `bcdboot`).
- **Base SM7325 (Kodiak) driver pack:** [woa-a52s/windows_silicon_qcom_kodiak](https://github.com/woa-a52s/windows_silicon_qcom_kodiak) (verified against [patches/patches.json](../patches/patches.json)).
- **UEFI:** `Mu-spacewar.img` / `Mu-spacewar.bin` from [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) (`main` or `v36 RELEASE` silent BGRT build; includes DSDT `v36`).
- **Open-source drivers:** [akatsuki](https://github.com/frost-1256/akatsuki) (display & GPU), [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (touch), and [spacewar-audio](https://github.com/frost-1256/spacewar-audio) (speakers & mic).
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
   Edit `qcwlan7325.inf` in **UTF-16LE** and change `WlanFWVer = "00228"` to `"00816"`. Regenerate its `.cat` and sign both `.sys` and `.cat` with your test certificate.
   *(Legacy `qcdxkm7325.sys` patching is unnecessary — **Akatsuki / Epinephrine** replaces it.)*
2. **Stage drivers offline:** Inject the prepared base pack plus `spacewar-ft3680` and `spacewar-audio` into `W:\`:
   ```bat
   dism /Image:W:\ /Add-Driver /Driver:<PREPARED_DRIVERS_DIR> /Recurse
   ```
   Do not install `qcadcm7325` (incompatible with stock APR ADSP).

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
- **Keep services disabled (`Start=4`):** `qci2c`, `cnghwassist`.
- **Keep kernel debugging OFF (`bcdedit /debug off`):** prevents stalling when no debugger is attached.
- **ADSP & Battery (DSDT `v35+` / `v36`):** Place Nothing's reassembled stock `spacewar_adsp.mbn` + `battmgr.jsn` (`charger_pd`), set `ADSP\Interfaces` to `{PIL_TZ, GLINK}`, and enable `ACPI\QCOM0A1B` (`ConfigFlags=0`). *(Note: `spacewar-apply.ps1` disables `QCOM0A1B` conservatively by default; re-enable it once `spacewar_adsp.mbn` and DSDT `v35+` are in place. On older DSDTs `≤ v34b`, keep ADSP disabled.)*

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
2. **Verify baseline:**
   - All 8 CPU cores active, kernel debugging OFF, legacy `qcdxkm7325` disabled (`ConfigFlags=1`).
   - Display running on **Epinephrine** (60/90/120 Hz, brightness, OLED sleep/wake).
   - Touch (tap, release, long press, screen-wake resume), Wi-Fi, Bluetooth, speakers/mic, and battery % working.
   - USB gadget mode can expose `WIN` and `ESP` for offline recovery.

## 7. Safe Servicing & Troubleshooting

**DriverStore rule:** Never overwrite protected driver files live on a running phone. Shut down Windows, mount via USB gadget mode, back up the target package, replace with properly re-signed files, and eject cleanly.

| Symptom | Check / Fix |
|---|---|
| Boot stalls before logon | Verify `debug = No` in the phone's BCD store |
| Driver fails to load (signature error) | Verify `testsigning = Yes`, regenerated `.cat`, both `.sys`/`.cat` signed, and `.cer` in Root + Trusted Publishers |
| Wi-Fi fails to start | Verify `sarv2-allow` patch, `fwVersion=00816`, `QcTrEE\Parameters`, and `PILC`/`WPSS`/`SSDD` keys (`spacewar-doctor.ps1`) |
| Bluetooth Code 10 | Ensure UEFI bundles DSDT `v21+` (`v36` recommended) |
| Battery % or audio missing | Confirm DSDT `v35+`, `QCOM0A1B` enabled (`ConfigFlags=0`), `spacewar_adsp.mbn` + `battmgr.jsn`, and `spacewar-audio` installed |
| Boot freeze after touching legacy GPU | Inspect `VEN_QCOM&DEV_0A36` offline and restore `ConfigFlags=1` ([known-issues.md §2](known-issues.md)) |
