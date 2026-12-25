[English](README.md) | 日本語

# spacewar-kit — バックアップ・再インストール適用・事前診断ツール

Nothing Phone (1)（`spacewar` / SM7325）の Windows 11 ARM64 環境で、**再インストール時に Wi-Fi や起動で二度と詰まらないようにする**ための PowerShell ツールキット（外部依存なし・MIT）。

秘密情報（パスワード、SAM 資格情報、証明書秘密鍵）やプロプラバイナリは一切エクスポート・同梱しません。

## スクリプト一覧

| スクリプト | 用途 | 実行モード |
|---|---|---|
| `spacewar-backup.ps1` | 稼働中の端末から、`dism /Export-Driver` で失われる重要レジストリ（`QcTrEE\Parameters`, `PILC (QCOM06E0)`, `WPSS (QCOM0AE2)`, `SSDD (QCOM0A20)`, `WCN6750` Net クラス）＋ BCD ＋ ドライバ一覧を退避 | WinRM / 電話ローカル / オフライン（ガジェット） |
| `spacewar-apply.ps1` | BCD、ブート無効 5 デバイス、`qci2c`/`cnghwassist`/`QcTrEE`、Wi-Fi（PILC/WPSS/SSDD/`fwVersion=00816`）、`SleepStudyDisabled=1`、SAM `PwdLastSet`、テスト証明書・Akatsuki Epinephrine 強制バインドを一括適用（`-DryRun` 対応） | オフライン（ガジェット `R:\`+`Y:\`）/ 電話ローカル |
| `spacewar-doctor.ps1` | 上記すべての必須項目＋オンライン PnP 状態（8 コア・Epinephrine・FT3680 タッチ・TSCP・Bluetooth・Wi-Fi）を **22 項目で自動診断**（`PASS / WARN / FAIL`） | オフライン（初回起動前検証）/ WinRM / 電話ローカル |

## 典型的な再インストール手順

```powershell
# 1. 壊す前・再インストール前に稼働中端末からバックアップ（リポジトリ外へ保存）
powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 `
  -ComputerName 192.168.1.171 -CredentialXml "$env:USERPROFILE\phone_cred.xml" `
  -OutDir "C:\backups\spacewar-latest"

# 2. ガジェットモード（WIN=R:\, ESP=Y:\）で Windows 展開＆ドライバ注入後、一括適用
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\ `
  -BackupDir "C:\backups\spacewar-latest" -FixPwdLastSet

# 3. 初回起動前にオフライン診断（FAIL 0 件を確認してから安全に取り外す）
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\

# 4. fastboot boot Mu-spacewar.img（test/v34b-akat-irm-fix）で起動後、オンライン診断
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName 192.168.1.171 -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

※ Akatsuki Epinephrine の導入時は、電話側（管理者 PowerShell）で以下を実行すると Microsoft 署名 `display.inf` にランク負けせず強制バインドされます：

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
