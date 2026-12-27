[English](subsystems.md) | 日本語

# サブシステム技術メモ

スナップショット：**2026-12-27** — Nothing Phone (1) `A063` / `SM7325`、Windows 11 ARM64 22H2。一覧は [STATUS.ja.md](../STATUS.ja.md)、過去のクラッシュ経緯や復旧手順は [known-issues.ja.md](known-issues.ja.md) を参照してください。

## 1. タッチ（`spacewar-ft3680`）

- **ドライバ：** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（`v24.0.0.4`）。
- **転送＆割り込み：** **6 MHz QUP1 SE5 ハードウェア SPB SPI**（`qcspi7325` `\_SB.SP14` / `IOCTL_SPB_FULL_DUPLEX`）＋ ハードウェア **`GpioInt` IRQ**（GPIO81 / `PASSIVE_LEVEL`）、50 ms リリース監視、**`GUID_CONSOLE_DISPLAY_STATE`＋D3/D0 画面連動スリープ／復帰**（消灯時 `0xA5=0x03`・復帰 ~225 ms）。
- **DSDT＆フォールバック：** DSDT `v36` で旧 `TSCP` / ビットバンギング GPIO を削除済み。ビットバンギングは自動フォールバックのみ残存。
- **HID 記述子の注意：** Tip Pressure を除いた単純な ID/Tip/InRange/X/Y 構成＋ゴーストフィルタを維持。報告経路を変更する際はタップ・リリース・**長押し**を必ず確認する。

## 2. 内蔵オーディオ（`spacewar-audio`）

- **公式 `qcadcm7325.sys` を使わない理由：** 公式は **GPR / AudioReach**（`adsp_apps`）を喋る一方、Nothing 純正 ADSP（`ADSP.HT.5.5-00961-LAHAINA-1`）は **APR**（`apr_audio_svc`）のみ実装しているため。
- **構成：** リバースエンジニアリングに基づく独自 OSS の Windows **PortCls WaveRT** ドライバ（`EpiAudio.sys`、`ROOT\EPIAUDIO`、DSDT 無変更）：
  - **GLINK → Q6APR：** `\Device\GLINK`（`SMEM/lpass/apr_audio_svc`）上の参照カウント共有ハブで `Q6Core`、`Q6AFE`（`PRIMARY_MI2S_RX` `0x1000` `SD1` GPIO99・48 kHz `S32_LE`、および `TX_CDC_DMA_TX_3`）、`Q6ASM`（APPS SMMU SID `0x1801` → CB22 bypass 上の `PA | (1<<32)` 連続リング）、`Q6ADM` を実装。
  - **スピーカー（`PROVEN`）：** デュアル NXP/Goodix **TFA9873**（`0x34` 左/上、`0x35` 右/下、rev `0x0B73`、GPIO101 active-HIGH リセット）を TLMM GPIO8/9 オープンドレイン I2C で制御（`qci2c7325` 回避）。純整数 3 段動的スピーカー保護 DSP（180 Hz HPF＋熱 RMS ダッキング＋ステレオリンクピークリミッタ）を搭載。
  - **マイク＆フルデュプレックス（`PROVEN`、`v1.1.0.1`）：** **WCD9385** SoundWire TX（`0x03230000`・Reset GPIO83）＋ Bolero TX マクロをスピーカーと同時実機確認済み。1ch 排他（`4096` フレーム）＆共有録音、および **`AMIC3`**（メイン）＋ **`AMIC5`**（サブ）のデュアルマイク・ステレオを確認済み（`AMIC1` は無音）。USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は `PLANNED`。

## 3. ADSP とバッテリー（`PROVEN`）

- **バッテリー＆充電表示：** DSDT `v35+` で `ADSP._DEP`（`PEP0/PILC/GLNK/IPC0/RPEN/SSDD/TFTP/PDSR`）を追加したことで、ADSP（`QCOM0A1B`）がコールドブートから安全に起動（`ConfigFlags=0`）。
- **ファームウェア＆設定：** 純正 `modem.img` から再結合した `spacewar_adsp.mbn`（`adsp.mdt`＋`adsp.b00..b36`）＋ `battmgr.jsn`（`charger_pd`）＋ `ADSP\Interfaces` `{PIL_TZ, GLINK}` により `Win32_Battery`／タスクバー残量を自動表示。
- **旧 DSDT（`≤ v34b`）での注意：** 開始順競合を避けるため ADSP はブート無効（`ConfigFlags=1`）を維持すること（[known-issues.ja.md §3](known-issues.ja.md)）。

## 4. Wi-Fi

- **必要な 2 つの設定（`PROVEN`）：**
  1. UTF-16LE の `qcwlan7325.inf` で `WlanFWVer` を **`00816`** に変更（ドナーパック既定は `00228`）。
  2. **`sarv2-allow`** バイナリパッチ（[patches/README.ja.md](../patches/README.ja.md)）を適用し、純正 `bdwlan.elf`（SAR v2）での `SarInit` 失敗を回避。
- [tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で自動化・検証可能。デバッグ時以外は `GlobalDebugLogOutput=0` を維持。

## 5. Bluetooth

- DSDT `v21+` で `BTH0`（UART）と `FTSX3680`（SPI）の Serial Bus 記述子 `RevisionID` を `2→1` に変更し、Code 10 解消・検出・ペアリング・ヘッドセット音声を確認。
- 正本は [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI)。逆コンパイル結果をそのまま再ビルドすると修正が戻りうるため生成バイトを確認すること。

## 6. USB ホスト（OTG）・Power Delivery・ガジェット（`PROVEN`）

- **動作（USB-PD＆ホスト OTG）：** テスト署名済みの Kodiak パック `qcusbcucsi7325.inf`（`ACPI\QCOM0AA4` / `UCS0`）・`QcXhciFilter7325.inf`・`QcUsbFnSsFilter7325.inf` を導入すると `_DEP` が解けて `URS0`（`ACPI\QCOM0A8B` / `UrsSynopsys`）が即座に起動する。`HKLM\SYSTEM\CurrentControlSet\Control\USB\OsDefaultRoleSwitchMode = 1` に設定すると `USBXHCI`＋`USB Root Hub 3.0` が立ち上がり、USB-C OTG 機器（外付け USB キーボード＋5V VBUS 給電を実機確認済み）および USB-PD 急速充電が動作する。
- **動作（USB ガジェット）：** U-Boot / UEFI の USB ガジェットモードで Windows / ESP を PC へ公開しオフライン保守可能（先に電話の Windows を終了すること）。
- **電源設定の注意：** Windows の休止状態（Hibernate）は無効（`powercfg /h off`）、低残量時アクションはシャットダウンにしておくこと。SM7325 で S4 休止状態に入ると `ntoskrnl` のメモリ保存走査が TrustZone 保護領域を踏んで `BugCheck 0x124`（`ESR 0x96000010`）になる。

## 7. Glyph LED（`spacewar-glyph`、`PROVEN`）

- **ドライバ＆アプリ：** [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)（`v1.0.0.3`、`ROOT\EPIGLYPH`、DSDT 無変更）。
- **ハードウェア：** Awinic **AW21018**（`0x20`、チップ ID `0x02`）を TLMM GPIO4/5 オープンドレイン I2C＋GPIO18 イネーブルで制御（白色 15 ゾーン＋`ch16` 赤色録画 LED）。純正輝度 `GlobalCurrent=0xA0`、チャンネル別 `GCCR*SL` 上限保護、および全エッジでのピン所有権チェック（共有バス保護）を搭載。
- **Windows 連携：** Virtual HID Framework（**VHF**）による Windows 11 動的ライティング（`LampArray`・Gamma 2.2）と、直接 IOCTL（`\\.\EpiGlyph`）＋ ARM64 ネイティブ Direct2D アプリ **`EpiGlyphStudio`**（Raw 16ch PWM+DC 制御・シーケンサー・バッテリーゲージ・帯域別 AGC 音楽ビジュアライザー）。

## 8. センサー（`spacewar-sensors`、`PROVEN`）

- **構成：** [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — `qcSensors.dll` や Qualcomm FastRPC を使わない独自 OSS 2 段スタック：
  1. **`EpiSensorRpc.sys`（`ROOT\EPISENSORRPC`）：** `\Device\GLINK`（`fastrpcglink-apps-dsp`、APPS SMMU SID `0x1803` → CB38 bypass）上で `adsp_default_listener` / `apps_std` を実装し、`/vendor/etc/sensors`・`/mnt/vendor/persist/sensors`・仮想 `/sys/devices/soc0/*` を ADSP `sensor_pd` へ配信。
  2. **`EpiSensors.dll`（`v1.0.0.1`、`ROOT\EPISENSORS`、UMDF2 `SensorsCx0102`）：** `\\.\IPC` 経由で ADSP `SNS_CLIENT_SVC (0x190)` へ直接接続し、全 5 物理センサー（`ICM4x6xx` 加速度／ジャイロ、`MMC56x3x` 未キャリブレーション地磁気、`Sensortek STK32660` 照度／近接）を Windows WinRT および `SensorService` へ公開（360° 自動回転・照度・近接を実機確認済み）。

## 9. ハプティクス（`spacewar-haptics`、`PROVEN`）

- **ドライバ＆アプリ：** [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)（`EpiHaptics v1.0.0.3`＋`EpiHapticsStudio v1.0.0.2`、`ROOT\EPIHAPTICS`、DSDT 無変更）。
- **ハードウェア：** Qualcomm **PM8350B HV Haptics** 170 Hz X 軸 LRA（`HAP_CFG` `0x3F0` APID 161 EE0、`HAP_PTN` `0x3F1` APID 162 EE0、読み取り専用 `HAP_BOOST` `0x3F2` APID 40 EE3・`HW_CTRL_FOLLOW=0xE0`）を SPMI PMIC Arbiter v5（`0x50020000`）経由で直接駆動。フェイルクローズ所有権・ID 検証、`Vrms=1270 mV` 連続上限／`3600 mV` プリセット上限、リーキーバケット熱保護、二重ウォッチドッグを搭載。
- **機能：** 画面タップ・キーボード打鍵フィードバック（ソフトキーボード二重振動抑止付き）、WASAPI ループバック音楽キック連動（最大 30 回/秒・熱ステップダウン付き、`EpiGlyphStudio` と同時稼働）、テスターパッド、トレイ常駐＆自動起動。

## 10. デバイスマネージャ未割り当てノード整理（DSDT クリーンアップ用メモ）

現在の DSDT（`v36`）でデバイスマネージャに不明／無効として残る 42 件の正体一覧（実機 `2026-12-28` 確認）：

| グループ | 件数 | 主な ACPI ID（DSDT 名） | 扱い |
|---|---|---|---|
| **モデム＆診断一式** | 24 | `QCOM0A1C` (`AMSS`), `QCOM04B4..04BF` / `06D4` (モデム熱 12), `0A6A` (`IPA`), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` (Diag) | モデム未着手のため未使用。非表示にするなら DSDT `_STA=0` |
| **OSS 置換済み／意図的無効** | 9 | `QCOM0A10` ×5 (`qci2c`), `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | 音声・Glyph・センサーを独自 OSS 化済み。DSDT `_STA=0` で非表示可（ADSP 子 2 件除く） |
| **デバッグ／スタブ** | 6 | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | ドライバ不要。DSDT `_STA=0` で非表示可 |
| **未着手機能** | 3 | `QCOM0A6C` (`GPS` / GNSS), `QCOM0AB0` (`NSP0` / CDSP NPU), `QCOM06E5` (`SBTD` / ThermalMgr) | 今後の検証対象（`qcgnss7325.inf` / `qcSubsysThermalMgr.inf` あり） |

## 11. その他

UFS、物理ボタン、充電、USB-PD、USB ホスト OTG、バッテリー残量、スピーカー、`AMIC3`/`AMIC5` マイク、Glyph LED、ADSP 全 5 センサー、および LRA ハプティクスは動作確認済み。USB-C アナログヘッドセット、携帯モデム、GNSS、NFC、カメラ、指紋は未動作または計画中（[oss-roadmap.ja.md](oss-roadmap.ja.md)）。
