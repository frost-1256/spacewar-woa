English | [日本語](README.ja.md)

# spacewar-kit — Reinstall Backup, Apply, and Preflight Doctor

Zero-dependency MIT PowerShell toolkit for Nothing Phone (1) (`spacewar` / SM7325) Windows 11 ARM64 so clean installs and reinstalls bring up **Wi-Fi, Bluetooth, Touch, WinRM, and Akatsuki Epinephrine on the first boot** without hitting the classic registry traps.

Never exports or stores user passwords, private keys, certificates, or proprietary driver binaries.

## Scripts

| Script | Purpose | Modes |
|---|---|---|
| `spacewar-backup.ps1` | Exports the critical registry keys lost across `dism /Export-Driver` (`QcTrEE\Parameters`, `PILC (QCOM06E0)`, `WPSS (QCOM0AE2)`, `SSDD (QCOM0A20)`, `WCN6750` Net class) plus BCD, PnP driver inventory, and service inventory (`manifest.json` including OSS QUPv3, `EpiFlash`, `EpiCamAvs`, and Windows Hello Fingerprint services) | WinRM / Local / Offline (Gadget) |
| `spacewar-apply.ps1` | Applies BCD (`testsigning`, `debug=off`, full 8 cores), boot-disabled subsystems (plus `-EnableAdsp` w/ `WaitForVolStartupAppComplete=0`, `-EnableCdsp`), `HalExtQCWdogTimer` (`VEN_QCOM&DEV_100B`) removal, `qci2c`/`cnghwassist`/`QcTrEE` (plus `-DeferQcTrEE` for 26H2 `specialize`), Wi-Fi (`PILC`/`WPSS`/`SSDD`, preserves `00228`/`00816` or sets `-WlanFwVersion`), `PreventDeviceEncryption=1`, `SleepStudyDisabled=1`, `HibernateEnabled=0`, `HiberbootEnabled=0`, `ConvertibleSlateMode=0`, `EpiSensorRpc\Parameters\AutoAttach=1`, optional `-EnableUsbOtg`, optional `-DisableVirtualButtonKeyboard` (`COL01` + `TouchKeyboardTapInvoke=2`), SAM `PwdLastSet` repair, and guarded Akatsuki Epinephrine first-time bind (`-DryRun` supported) | Offline (Gadget `R:\`+`Y:\`) / Local |
| `spacewar-doctor.ps1` | Read-only verifier (`PASS / WARN / FAIL`) covering 22H2 & 26H2 reinstall traps (`HalExtQCWdogTimer` guard, `qci2c` absent-OK, ADSP/CDSP, `EpiUfsGuard`, `PreventDeviceEncryption`, `EpiSensorRpc\AutoAttach`, Hibernate, tablet mode, `COL01`) plus online PnP checks (8-core CPU, Epinephrine, FT3680 Touch, Bluetooth, Wi-Fi `00228`/`00816`, USB-C UCSI/URS/xHCI idle-aware, Battery, OSS QUPv3, Windows Hello Fingerprint, and OSS drivers `EpiAudio` / `EpiGlyph` / `EpiSensorRpc` / `EpiSensors` / `EpiHaptics` / `EpiPort` / `EpiFlash` / `EpiCamAvs` / `EpiVenus` / `EpiCdsp` / `EpiNpu` / `EpiGnss` / `EpiNfc` / `EpiIpa` / `EpiMbb`) | Offline / WinRM / Local |

## Typical Reinstall Workflow

```powershell
# 1. Snapshot a working phone before reinstalling (keep outside git)
powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" `
  -OutDir "C:\backups\spacewar-latest"

# 2. After DISM Apply-Image + driver injection in Gadget mode (WIN=R:\, ESP=Y:\), apply baseline
#    Add -EnableAdsp on DSDT v35+ once spacewar_adsp.mbn is staged, and -EnableUsbOtg if USB-C Host is desired.
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\ `
  -BackupDir "C:\backups\spacewar-latest" -FixPwdLastSet

# 3. Verify offline before ejecting Gadget volumes (confirm 0 FAIL)
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\

# 4. Boot with `Mu-spacewar.img` (`Mu-Silicium` `main` / `v36 RELEASE`), then verify online
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

To trust your public test certificate and force-bind **Akatsuki Epinephrine** (`ACPI\AKAT0001`, overriding inbox `display.inf` rank) on the phone:

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
