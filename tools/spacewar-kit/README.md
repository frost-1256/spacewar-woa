English | [日本語](README.ja.md)

# spacewar-kit — Reinstall Backup, Apply, and Preflight Doctor

Zero-dependency MIT PowerShell toolkit for Nothing Phone (1) (`spacewar` / SM7325) Windows 11 ARM64 so clean installs and reinstalls bring up **Wi-Fi, Bluetooth, Touch, WinRM, and Akatsuki Epinephrine on the first boot** without hitting the classic registry traps.

Never exports or stores user passwords, private keys, certificates, or proprietary driver binaries.

## Scripts

| Script | Purpose | Modes |
|---|---|---|
| `spacewar-backup.ps1` | Exports the critical registry keys lost across `dism /Export-Driver` (`QcTrEE\Parameters`, `PILC (QCOM06E0)`, `WPSS (QCOM0AE2)`, `SSDD (QCOM0A20)`, `WCN6750` Net class) plus BCD and PnP driver inventory | WinRM / Local / Offline (Gadget) |
| `spacewar-apply.ps1` | Applies BCD (`testsigning`, `debug=off`, full 8 cores), 5 boot-disabled subsystems, `qci2c`/`cnghwassist`/`QcTrEE`, Wi-Fi (`PILC`/`WPSS`/`SSDD`/`fwVersion=00816`), `SleepStudyDisabled=1`, optional SAM `PwdLastSet` repair, and optional Akatsuki Epinephrine forced bind (`-DryRun` supported) | Offline (Gadget `R:\`+`Y:\`) / Local |
| `spacewar-doctor.ps1` | Read-only 22-point verifier (`PASS / WARN / FAIL`) covering every reinstall trap offline before first boot, plus live 8-core CPU and PnP checks (Epinephrine, FT3680 Touch, TSCP, Bluetooth, Wi-Fi) online | Offline / WinRM / Local |

## Typical Reinstall Workflow

```powershell
# 1. Snapshot a working phone before reinstalling (keep outside git)
powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 `
  -ComputerName 192.168.1.171 -CredentialXml "$env:USERPROFILE\phone_cred.xml" `
  -OutDir "C:\backups\spacewar-latest"

# 2. After DISM Apply-Image + driver injection in Gadget mode (WIN=R:\, ESP=Y:\), apply baseline
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\ `
  -BackupDir "C:\backups\spacewar-latest" -FixPwdLastSet

# 3. Verify offline before ejecting Gadget volumes (confirm 0 FAIL)
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\

# 4. Boot with `fastboot boot Mu-spacewar.img` (test/v34b-akat-irm-fix), then verify online
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName 192.168.1.171 -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

To trust your public test certificate and force-bind **Akatsuki Epinephrine** (`ACPI\AKAT0001`, overriding inbox `display.inf` rank) on the phone:

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
