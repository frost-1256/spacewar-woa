English | [日本語](README.ja.md)

# spacewar-kit — Reinstall Backup, Apply, and Preflight Doctor

Zero-dependency MIT PowerShell toolkit for Nothing Phone (1) (`spacewar` / SM7325) running Windows 11 ARM64 (22H2 & 26H2) so clean installs and reinstalls bring up **Wi-Fi, Bluetooth, Touch, WinRM, and Akatsuki Epinephrine on the first boot** without hitting registry traps.

Never exports or stores user passwords, private keys, certificates, or proprietary driver binaries.

## Scripts

| Script | Purpose | Modes |
|---|---|---|
| `spacewar-backup.ps1` | Exports reinstall-critical registry keys omitted by `dism /Export-Driver` (`QcTrEE`, Wi-Fi `PILC`/`WPSS`/`SSDD`/`WCN6750`) plus BCD, PnP driver list, and service inventory (`manifest.json`). | WinRM / Local / Offline (Gadget) |
| `spacewar-apply.ps1` | Applies 22H2 & 26H2 BCD settings, watchdog & boot-disable guards, ADSP/CDSP & Wi-Fi firmware config (`00228`/`00816`), UFS/encryption/power policies, optional USB OTG & touch-keyboard fixes, SAM `PwdLastSet` repair, and guarded Akatsuki Epinephrine binding (`-DryRun` supported). | Offline (Gadget `R:\`+`Y:\`) / Local |
| `spacewar-doctor.ps1` | Read-only preflight and live verifier (`PASS / WARN / FAIL`) checking boot/watchdog guards, UFS & power policies, Wi-Fi/ADSP/CDSP config, and online PnP health across CPU, Akatsuki GPU, buses, touch, wireless, and OSS drivers. | Offline / WinRM / Local |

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

# 4. Boot with `Mu-spacewar.img` (`Mu-Silicium` `main` / `v38 RELEASE`), then verify online
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

To trust your public test certificate and force-bind **Akatsuki Epinephrine** (`ACPI\AKAT0001`, overriding inbox `display.inf` rank) on the phone:

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
