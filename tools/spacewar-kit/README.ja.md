[English](README.md) | 日本語

# spacewar-kit — バックアップ・再インストール適用・事前診断ツール

Nothing Phone (1)（`spacewar` / SM7325）の Windows 11 ARM64 環境で、**再インストール時に Wi-Fi や起動で二度と詰まらないようにする**ための PowerShell ツールキット（外部依存なし・MIT）。

秘密情報（パスワード、SAM 資格情報、証明書秘密鍵）やプロプラバイナリは一切エクスポート・同梱しません。

## スクリプト一覧

| スクリプト | 用途 | 実行モード |
|---|---|---|
| `spacewar-backup.ps1` | 稼働中の端末から、`dism /Export-Driver` で失われる重要レジストリ（`QcTrEE\Parameters`, `PILC (QCOM06E0)`, `WPSS (QCOM0AE2)`, `SSDD (QCOM0A20)`, `WCN6750` Net クラス）＋ BCD ＋ ドライバ・サービス一覧（`manifest.json` に OSS QUPv3・`EpiFlash`・`EpiCamAvs`・Windows Hello 指紋認証サービスを含む）を退避 | WinRM / 電話ローカル / オフライン（ガジェット） |
| `spacewar-apply.ps1` | BCD、ブート無効デバイス（`-EnableAdsp`〔`WaitForVolStartupAppComplete=0` 含む〕・`-EnableCdsp` 対応）、`HalExtQCWdogTimer`（`VEN_QCOM&DEV_100B`）自動除去、`qci2c`/`cnghwassist`/`QcTrEE`（26H2 `specialize` 向け `-DeferQcTrEE` 対応）、Wi-Fi（PILC/WPSS/SSDD、`00228`/`00816` 維持または `-WlanFwVersion` 指定）、`PreventDeviceEncryption=1`、`SleepStudyDisabled=1`、`HibernateEnabled=0`、`HiberbootEnabled=0`、`ConvertibleSlateMode=0`、`EpiSensorRpc\Parameters\AutoAttach=1`、任意の `-EnableUsbOtg`・`-DisableVirtualButtonKeyboard`（`COL01`＋`TouchKeyboardTapInvoke=2`）、SAM `PwdLastSet`、安全な Akatsuki Epinephrine 初回強制バインドを一括適用（`-DryRun` 対応） | オフライン（ガジェット `R:\`+`Y:\`）/ 電話ローカル |
| `spacewar-doctor.ps1` | 22H2 ＆ 26H2 必須項目（`HalExtQCWdogTimer` ガード、`qci2c` 不在正常、ADSP/CDSP、`EpiUfsGuard`、`PreventDeviceEncryption`、`EpiSensorRpc\AutoAttach`、休止状態、タブレットモード、`COL01`）＋オンライン PnP 状態（8 コア・Epinephrine・FT3680 タッチ・Bluetooth・Wi-Fi `00228`/`00816`・USB-C・バッテリー・OSS QUPv3・Windows Hello 指紋認証・各 OSS ドライバ `EpiAudio` / `EpiGlyph` / `EpiSensorRpc` / `EpiSensors` / `EpiHaptics` / `EpiPort` / `EpiFlash` / `EpiCamAvs` / `EpiVenus` / `EpiCdsp` / `EpiNpu` / `EpiGnss` / `EpiNfc` / `EpiIpa` / `EpiMbb`）を自動診断（`PASS / WARN / FAIL`） | オフライン（初回起動前検証）/ WinRM / 電話ローカル |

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

# 4. `Mu-spacewar.img`（`Mu-Silicium` `main` / `v36 RELEASE`）で起動後、オンライン診断
powershell -ExecutionPolicy Bypass -File spacewar-doctor.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml"
```

※ Akatsuki Epinephrine の導入時は、電話側（管理者 PowerShell）で以下を実行すると Microsoft 署名 `display.inf` にランク負けせず強制バインドされます：

```powershell
powershell -ExecutionPolicy Bypass -File spacewar-apply.ps1 -Local `
  -TestCertCer "C:\certs\spacewar_test.cer" `
  -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
```
