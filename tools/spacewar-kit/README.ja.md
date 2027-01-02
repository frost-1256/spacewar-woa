[English](README.md) | 日本語

# spacewar-kit — バックアップ・再インストール適用・事前診断ツール

Nothing Phone (1)（`spacewar` / SM7325）の Windows 11 ARM64（22H2 ＆ 26H2）環境で、クリーンインストールや再インストール後の**初回起動から Wi-Fi・Bluetooth・タッチ・WinRM・Akatsuki Epinephrine を確実に立ち上げる**ための外部依存なし MIT PowerShell ツールキットです。

秘密情報（パスワード、SAM 資格情報、証明書秘密鍵）やプロプラバイナリは一切エクスポート・同梱しません。

## スクリプト一覧

| スクリプト | 用途 | 実行モード |
|---|---|---|
| `spacewar-backup.ps1` | `dism /Export-Driver` で失われる重要レジストリ（`QcTrEE`、Wi-Fi `PILC`/`WPSS`/`SSDD`/`WCN6750`）に加え、BCD・PnP ドライバ一覧・サービス構成（`manifest.json`）を退避。 | WinRM / 電話ローカル / オフライン（ガジェット） |
| `spacewar-apply.ps1` | 22H2 ＆ 26H2 向け BCD 設定、ウォッチドッグ除外・起動無効ガード、ADSP/CDSP・Wi-Fi ファーム設定（`00228`/`00816`）、UFS・暗号化・電源ポリシー、任意の USB OTG・タッチキーボード修正、SAM `PwdLastSet` 修復、安全な Akatsuki Epinephrine 強制バインドを一括適用（`-DryRun` 対応）。 | オフライン（ガジェット `R:\`+`Y:\`）/ 電話ローカル |
| `spacewar-doctor.ps1` | 起動・ウォッチドッグガード、UFS・電源ポリシー、Wi-Fi/ADSP/CDSP 設定、およびオンライン PnP 状態（CPU・Akatsuki GPU・バス・タッチ・無線・各 OSS ドライバ）を読み取り専用で自動診断（`PASS / WARN / FAIL`）。 | オフライン（初回起動前検証）/ WinRM / 電話ローカル |

## 典型的な再インストール手順

```powershell
# 1. 壊す前・再インストール前に稼働中端末からバックアップ（リポジトリ外へ保存）
powershell -ExecutionPolicy Bypass -File spacewar-backup.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" `
  -OutDir "C:\backups\spacewar-latest"

# 2. ガジェットモード（WIN=R:\, ESP=Y:\）で Windows 展開＆ドライバ注入後、一括適用
#    DSDT v35+ で spacewar_adsp.mbn 配置済みなら -EnableAdsp、USB-C OTG を使うなら -EnableUsbOtg を付与
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\ `
  -BackupDir "C:\backups\spacewar-latest" -FixPwdLastSet

# 3. 初回起動前にオフライン診断（FAIL 0 件を確認してから安全に取り外す）
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -OfflineWinRoot R:\ -OfflineEspRoot Y:\

# 4. `Mu-spacewar.img`（`Mu-Silicium` `main` / `v38 RELEASE`）で起動後、オンライン診断
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

※ Akatsuki Epinephrine の導入時は、電話側（管理者 PowerShell）で以下を実行すると Microsoft 署名 `display.inf` にランク負けせず強制バインドされます：

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
