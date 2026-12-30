[English](install.md) | 日本語

# 導入手順と安全な保守

**Nothing Phone (1)**（`A063` / `spacewar` / `SM7325`）向け **Windows 11 ARM64 (22H2)** の導入手順です（**2026-12-30 時点**）。パーティション操作前に [STATUS.ja.md](../STATUS.ja.md) と [known-issues.ja.md](known-issues.ja.md) を確認してください。表示・GPU ドライバのビルド＆バインド詳細は [akatsuki/docs/INSTALL_GUIDE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/INSTALL_GUIDE.md) も参照。

## 1. 準備するもの

- ブートローダアンロック済み Nothing Phone (1)（`A063`）、`fastboot` が使える PC、Android データと元パーティションのバックアップ。
- Windows 11 ARM64 **22H2** イメージ（`install.wim` / `.esd`）と展開ツール（`dism`, `bcdboot`）。
- **SM7325（Kodiak）ベースドライバパック：** [woa-a52s/windows_silicon_qcom_kodiak](https://github.com/woa-a52s/windows_silicon_qcom_kodiak)（[patches/patches.json](../patches/patches.json) とハッシュ一致）。
- **UEFI：** [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) の `Mu-spacewar.img` / `Mu-spacewar.bin`（`main` または `v36 RELEASE` サイレント BGRT ビルド・DSDT `v36` 同梱）。
- **OSS ドライバ：** [akatsuki](https://github.com/frost-1256/akatsuki)（表示・GPU）、[spacewar-qup](https://github.com/frost-1256/spacewar-qup)（QUPv3 I²C/UART/SPI バス、純正 `qci2c`/`qcuart`/`qcgpi`/`qcspi` を置換）、[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（タッチ）、[spacewar-audio](https://github.com/frost-1256/spacewar-audio)（スピーカー＆マイク）、および任意の [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)・[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)・[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)・[spacewar-port](https://github.com/frost-1256/spacewar-port)・[spacewar-camera](https://github.com/frost-1256/spacewar-camera)・[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)・[spacewar-modem](https://github.com/frost-1256/spacewar-modem)・[spacewar-manager](https://github.com/frost-1256/spacewar-manager)。
- Python 3（`apply_patches.py` 用）、WDK 署名ツール（`inf2cat`, `signtool`）、自分のテスト署名証明書。
- 既存環境からの再インストール時は、先に [tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で重要レジストリを退避しておく。

## 2. パーティション配置と Windows 展開

実証済みの構成では `userdata` から 2 パーティションを切り出します（破壊的操作のため、必ず実機の GPT とバックアップを先に確認）：

| パーティション | サイズ / 形式 | 用途 |
|---|---|---|
| `ESP` | 512 MiB / FAT32 | Windows UEFI ブートファイル、BCD、（U-Boot 利用時）`/EFI/spacewar/` |
| `WIN` | 64 GiB / NTFS | Windows システムボリューム |

電話の Windows を停止した状態で USB ガジェットモードからボリュームを公開し、割り当て文字を確認します（以下は例：`W:` = WIN、`S:` = ESP、`I:` = Windows ISO）：

```bat
dism /Get-WimInfo /WimFile:I:\sources\install.wim
dism /Apply-Image /ImageFile:I:\sources\install.wim /Index:<ARM64_INDEX> /ApplyDir:W:\
bcdboot W:\Windows /s S: /f UEFI
```

`bcdboot` が必ず電話側の `S:` を向いていることを確認し、ホスト PC の BCD を書き換えないように注意してください。

## 3. ドライバの準備とオフライン注入

1. **Wi-Fi パッチ（必須）：** 原本の `windows_silicon_qcom_kodiak` パックに対し適用します：
   ```console
   python3 patches/apply_patches.py qcwlan7325.sys sarv2-allow
   ```
   `qcwlan7325.inf`（**UTF-16LE**）の `WlanFWVer = "00228"` を `"00816"` に変更し、`.cat` を再生成して `.sys` と `.cat` 両方をテスト署名します。
   *（旧公式 `qcdxkm7325.sys` へのパッチは不要です — **Akatsuki / Epinephrine** で置き換えます。）*
2. **オフライン注入：** 準備したベースパック＋`spacewar-ft3680`＋`spacewar-audio` を `W:\` へ注入します：
   ```bat
   dism /Image:W:\ /Add-Driver /Driver:<PREPARED_DRIVERS_DIR> /Recurse
   ```
   純正 APR ADSP と非互換な `qcadcm7325` は入れないでください。

## 4. オフライン初期設定（`spacewar-kit`）

`dism /Add-Driver` だけでは Wi-Fi や起動に必要な SYSTEM / SOFTWARE ハイブ設定が作られないため、初回起動前に [tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で一括適用します：

```powershell
# （再インストール時）壊す前に稼働中端末から重要キーを退避（リポジトリ外へ保存）
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-backup.ps1 `
  -ComputerName <PHONE_IP> -CredentialXml "$env:USERPROFILE\phone_cred.xml" -OutDir C:\backups\spacewar-latest

# BCD（testsigning=on, debug=off）・QcTrEE・Wi-Fi キー・旧デバイス無効化・SleepStudyDisabled=1 を適用
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-apply.ps1 `
  -OfflineWinRoot W:\ -OfflineEspRoot S:\ -BackupDir C:\backups\spacewar-latest -FixPwdLastSet

# ガジェットを取り外す前にオフライン診断
powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-doctor.ps1 `
  -OfflineWinRoot W:\ -OfflineEspRoot S:\
```

自分のテスト証明書の**公開証明書（`.cer` のみ、秘密鍵は入れない）**を電話側 `SOFTWARE` ハイブの「信頼されたルート証明機関」と「信頼された発行元」へ登録します。

### 重要な基準設定
- **ブート無効を維持（`ConfigFlags=1`）：** 旧公式 GPU（`ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0`）、`AMSS`（`QCOM0A1C`）、`QSM`（`QCOM0A1E`）、`CDSP`（`QCOM0AB0`）。
- **サービス無効を維持（`Start=4`）：** `qci2c`（残存時；`spacewar-qup` で置換・削除済み）、`cnghwassist`。
- **カーネルデバッグ OFF（`bcdedit /debug off`）＆ 休止状態 OFF（`powercfg /h off`, `HibernateEnabled=0`）：** 起動待ちや低バッテリー時の休止状態 `BugCheck 0x124` を防止（[known-issues.ja.md §2](known-issues.ja.md)）。
- **ADSP＆バッテリー（DSDT `v35+` / `v36`）：** Nothing 純正 `modem.img` から再結合した `spacewar_adsp.mbn` ＋ `battmgr.jsn`（`charger_pd`）を配置し、`ADSP\Interfaces` を `{PIL_TZ, GLINK}` にして `ACPI\QCOM0A1B` を有効化します（`spacewar-apply.ps1 -EnableAdsp`）。*（旧 DSDT `≤ v34b` では無効のままにします。）*
- **USB-PD ＆ USB-C OTG ホスト（任意）：** Kodiak パックの `qcusbcucsi7325.inf`、`QcXhciFilter7325.inf`、`QcUsbFnSsFilter7325.inf` をテスト署名・導入し、`spacewar-apply.ps1 -EnableUsbOtg` で Host 既定ロール（`OsDefaultRoleSwitchMode=1`）を有効化します。
- **タッチキーボード自動表示の修正（任意）：** Windows の `ButtonConverter` が出す仮想 HID キーボード（`HID\CONVERTEDDEVICE&COL01`）によりソフトウェアキーボードが自動表示されない場合があります。`spacewar-apply.ps1 -DisableVirtualButtonKeyboard` で `COL01` のみ無効化できます（音量 `COL02`・電源 `COL03` は維持）。

## 5. Windows の起動

- **Qualcomm ABL Fastboot から RAM 起動（非破壊）：**
  ```console
  fastboot boot Mu-spacewar.img
  ```
- **PC なしの単体デュアルブート（Android ＋ Windows 11）：** [docs/uboot-multiboot.ja.md](uboot-multiboot.ja.md) を参照。

## 6. 初回起動後のバインドと確認

1. **Akatsuki / Epinephrine（`ACPI\AKAT0001`）の強制バインド：** Microsoft 署名 `display.inf` にテスト署名がランク負けするため、電話側の管理者 PowerShell で強制バインドします：
   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\spacewar-kit\spacewar-apply.ps1 -Local `
     -TestCertCer "C:\certs\spacewar_test.cer" -EpinephrineInf "C:\epinephrine\Epinephrine.inf"
   ```
2. **任意の OSS ドライバ導入：** 各リポジトリの README に従い [spacewar-qup](https://github.com/frost-1256/spacewar-qup)・[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)・[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)・[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)・[spacewar-port](https://github.com/frost-1256/spacewar-port)・[spacewar-camera](https://github.com/frost-1256/spacewar-camera)・[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)・[spacewar-modem](https://github.com/frost-1256/spacewar-modem)・[spacewar-manager](https://github.com/frost-1256/spacewar-manager) を導入します。
3. **確認チェックリスト（`spacewar-doctor.ps1`）：**
   - 全 8 コア稼働、カーネルデバッグ OFF、休止状態 OFF、旧公式 `qcdxkm7325` が無効（`ConfigFlags=1`）。
   - **Epinephrine** で表示稼働（60/90/120 Hz・輝度調整・OLED 消灯復帰）。
   - タッチ、Wi-Fi、Bluetooth、スピーカー／マイク、バッテリー残量 %、導入済み OSS ドライバ（`EpiGlyph` / `EpiSensors` / `EpiHaptics` / `EpiPort`）が動作。
   - USB ガジェットモードで `WIN` と `ESP` にオフラインアクセスできる。

## 7. 安全な保守とトラブルシューティング

**DriverStore ＆ 稼働中表示ドライバの更新規則：** 稼働中の電話で保護されたドライバファイルを直接上書きしないでください。また、DWM 稼働中に現役の **Epinephrine** へ `devcon update` すると `BugCheck 0x10E` になりうるため、新パッケージを DriverStore へ配置した上で参照切替またはオフライン置換して再起動してください。

| 症状 | 確認・対処 |
|---|---|
| ログオン前に起動が止まる | 電話側 BCD で `debug = No` になっているか確認 |
| バッテリー極低時に `BugCheck 0x124` | 休止状態を無効化（`powercfg /h off`）し、バッテリ切れ動作をシャットダウンへ変更（[known-issues.ja.md §2](known-issues.ja.md)） |
| タッチキーボードが自動で出ない | `HID\CONVERTEDDEVICE&COL01` のみ無効化（`spacewar-apply.ps1 -Local -DisableVirtualButtonKeyboard`）して再起動 |
| ドライバが署名エラーで読めない | `testsigning = Yes`、`.cat` 再生成、`.sys`/`.cat` 両方の署名、`.cer` 登録を確認 |
| Wi-Fi が開始しない | `sarv2-allow` パッチ、`fwVersion=00816`、`QcTrEE\Parameters`、`PILC`/`WPSS`/`SSDD` キーを確認（`spacewar-doctor.ps1`） |
| Bluetooth が Code 10 | UEFI に DSDT `v21+`（推奨 `v36`）が入っているか確認 |
| バッテリー残量・音・センサーが出ない | DSDT `v35+`、`QCOM0A1B` 有効（`ConfigFlags=0`）、`spacewar_adsp.mbn`＋`battmgr.jsn`、各 OSS ドライバ導入を確認 |
| 旧公式 GPU を触ったあと起動凍結 | オフラインで `VEN_QCOM&DEV_0A36` の `ConfigFlags=1` を復元（[known-issues.ja.md](known-issues.ja.md)） |
