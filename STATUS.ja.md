[English](STATUS.md) | 日本語

# デバイス動作状況 — Windows 11 22H2 / spacewar

スナップショット：**2026-12-30** — Nothing Phone (1) `A063` / `SM7325`。「動作中」は実機確認済みを意味し、認証や長期耐久を保証するものではありません。

## 動作中（Working）

| サブシステム | 状態 | 備考 / 制約 |
|---|---|---|
| **マルチブート（Das U-Boot）** | `boot_<slot>` から Android (LineageOS 24.0) / Windows 11 / Recovery を単体起動 | PC 不要で切替可能、純正 `boot_<slot>` へ復元可能（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 全 8 コア、Silicium BGRT ロゴ付きサイレント `v36 RELEASE` UEFI | `Mu-Silicium` `main`（`200bed8` 以降；GICv3 `IRM=1` `0x101` 完治）を使用 |
| **表示・GPU** | 独自 OSS **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)**（`v20.0.2.209` ＋ FL 12.0 UMD）：60/90/120 Hz DWM、**D3D11 ＋ ネイティブ標準 D3D12 Feature Level 12.0**（`epiumd_vk.dll` + `epiumd12_vk.dll`、`D3d12Apps=*`、`epid3d12demo --all` 6/6、`epid3dtest` 45/45 720 ms、タスクマネージャー `DirectX 12 (FL 12.0)`）、**OS 全体 Vulkan 1.3 ICD/WSI ＋ Sparse VMA ＋ HW PRR（`prr=1`, 4/4）＋ Turnip 遅延ゾンビ BO キュー**、`vkd3d-proton v3.2`（116.1 FPS）、動的 SoC/パネルプロファイル、**W-7b-2 常時＆時間差（`EpiDeepStandbyDelaySec`）MDSS GDSC 電源断→R1〜R7 コールド復帰**、**W-5a CB0 自動 Warm Restart 復旧**、永続 `VkPipelineCache`、GMU DVFS、2 GB アパーチャ、TDR、輝度、0-nit OLED 消灯復帰 | 実機検証済み（GPU 4,352/4,352・失敗 0・`W5Recoveries=0`）；`EpiDeepStandby=3`＋`DelaySec=30` 検証済み；自動 WARP / 表示専用フォールバックあり |
| **QUPv3 バス（I²C / UART / GPI+SPI）** | 独自 OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)**（`EpiI2c v1.0.0.7`、`EpiI2cSpb v1.0.0.5`〔`QUP1 SE6` 指紋クロック対応〕、`EpiUart v1.0.0.9`、`EpiGpi v1.0.0.5`、`EpiSpi v1.0.0.6`） | 純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除；`VOTE2` 書込ゼロ（`PAGE_READONLY`）；Glyph・TFA9873・NFC・COM1・BT `COM2`・FT3680 6 MHz SPI・TZ SPI14 指紋クロックすべてコールドブート実証済み |
| **タッチ** | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)**（`v24.0.0.8`）：ハードウェア `EpiSpi`＋`GpioInt` IRQ による 10 点マルチタッチ（`GoodFingers=10/10`・62 B QPC タイムスタンプ HID）、画面連動スリープ復帰、DT2W（`0x25` 2 連 / `0x24`）、近接ポケット保護 | ビットバンギング退避あり；Wi-Fi と干渉なし |
| **スピーカー＆マイク** | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**（`v1.1.0.2`）：デュアル TFA9873 ステレオスピーカー（400 kHz `EpiI2c`・保護 DSP）＋WCD9385 デュアルマイク（`AMIC3`＋`AMIC5`）モノラル／ステレオ＆フルデュプレックス | モノラル排他 4096 フレーム＆共有録音検証済み；`AMIC1` は無音（`OPEN`、[詳細](docs/subsystems.ja.md)） |
| **Glyph LED** | 独自 OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**（`v1.0.0.5`）：AW21018 背面 LED（`0x20`・400 kHz `EpiI2c`）、Windows 11 動的ライティング（`LampArray`・15 ゾーン・`wiring=7`）＋`EpiGlyphStudio` | 市販相当 `GlobalCurrent=0xA0`、チャネル別電流上限、共有バス所有権ガード |
| **センサー** | 独自 OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**（`EpiSensorRpc`＋`EpiSensors v1.0.0.1`）：ADSP SSC FastRPC ファイルサーバー＋UMDF2 `SensorsCx`（加速度・ジャイロ・地磁気・照度・近接） | 360° 自動回転・照度・近接とも実機確認済み；地磁気は未キャリブレーション |
| **ハプティクス（LRA）** | 独自 OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**（`EpiHaptics v1.0.0.3`＋`EpiHapticsStudio v1.0.0.2`）：SPMI Arbiter v5 経由の PM8350B HV Haptics（170 Hz X 軸 LRA） | タップ／打鍵振動、最大 30 回/秒音楽キック連動（温度ステップダウン付）、`Vrms`・ウォッチドッグ保護 |
| **バッテリー・Qi・温度・USB-C** | 独自 OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)**（`EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`、`ACPI\QCOM0A8E` 上の `qcpmicglink7325.sys` 完全置換）：27ch SoC TSENS 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（カーネル間 `EpiFlash` 昇圧相互保護付）、実測 VBUS/IBUS、mA 直指定制限（最大 `6547 mA`）、50〜100% 上限、パススルー給電、USB-C OTG 自動切替 | USB-PD 充電器を挿す前にバッテリーシェアを OFF にしてください（`Spacewar Manager` が警告＆同時昇圧をブロック）；15%/3550 mV 安全下限；休止状態 OFF 維持；USB-C は USB 2.0 のみ |
| **カメラ＆フラッシュ** | 独自 OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)**（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.7`＋`EpiCam v1.0.1.0`）：Windows 11 ネイティブ 3眼 AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場出荷 QSC 付、Rear UW `S5KJN1` 50 MP、4K 30fps / 1080p 60fps / 120fps、8スレッド純整数 ISP、無発振 AE/AWB、3段階 AF、PM8350C フラッシュ＆トーチ＋`EpiPort` 昇圧相互保護） | `qcsmmu7325` `CB19` 使用（`EpiCam` と `EpiCamAvs` は同時起動禁止）；120fps は MF/OBS 向け `KSCAMERAPROFILE_HighFrameRate` で公開；**未解決：** 静止画撮影が緑変する問題（[known-issues.ja.md](docs/known-issues.ja.md)） |
| **画面内指紋認証（Windows Hello）** | 独自 OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)**（`SpacewarFpWbdi v1.0.0.3`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe` WinUI 3）：`QcTrEE`＋カーネル QSEE FS（`0x0A`/`0x7000`）リスナー＋`EpiI2cSpb v1.0.0.5` `QUP1 SE6` クロックによる Goodix GW9578 UDFPS | 設定 20/20 登録・UAC・スワイプ無しロック画面即解除（`TokenUIAccess=1`、141〜188 ms、4 方向回転対応）；Android `persist`/`userdata`/RPMB 完全非干渉（`FSListener=0`）；ユーザー抽出の `goodixfp64.mbn` と端末固有 `persist/goodix/*.so` が必要 |
| **携帯モデム（4G LTE データ）** | 独自 OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)**（**Stage 1C 実機開通**）：`EpiRmtfsMem v1.0.0.3`＋CoW `epirmtfs`（UFS LUN 5 書込ゼロ）＋`EpiIpa v1.0.0.12`（IPA v4.11 PAS 15・PoFx/PEP・AP EE0 GSI DMA・8B QMAPv5）＋`epiipaqmi`（`QMI_IPA 0x0031`）＋`EpiMbb v1.0.0.18`（`qcipcrouter` 直接 QI 上の Windows 11 標準 `MBBCx`＋`NetAdapterCx`） | Windows 11 `Cellular` で実 4G LTE デュアルスタック通信確認（IPv4＋IPv6 SLAAC、`ping 1.1.1.1` / IPv6 とも 4/4 ロス 0%、IPA ドロップ／不正フレーム 0）；起動時は `AMSS` `ConfigFlags=1` 維持 |
| **コントロールセンター** | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)**（`v1.0.0.10`）：7 タブ Nothing OS 風統合アプリ（ダッシュボード・電源/温度・Glyph・ハプティクス・カメラ＆フラッシュ・診断〔OSS QUPv3・指紋認証含む〕・システム 60/90/120 Hz・DT2W・サインイン設定・DWM 再起動） | `EpiPortStudio` / `EpiGlyphStudio` / `EpiHapticsStudio` を 1 トレイ常駐・共有 WASAPI キャプチャ・UI＋ワーカー昇圧インターロックで統合 |
| **Wi-Fi** | `sarv2-allow`＋`fwVersion=00816`＋DSDT `v32+` で通常速度稼働 | [spacewar-kit](tools/spacewar-kit/README.ja.md) で自動化；元ドライバハッシュ依存 |
| **Bluetooth** | 検出・ペアリング・ヘッドセット音声 | 内蔵スピーカー／マイクとは別系統 |
| **UFS＆物理ボタン** | 内蔵 UFS 起動・音量／電源ボタン | `HID\CONVERTEDDEVICE&COL01` のみ無効化（`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`）するとタッチキーボードが自動表示 |

## 進行中（In Progress）

| 分野 | 次のステップ |
|---|---|
| **携帯モデム（`spacewar-modem`）** | Stage 2〜3：起動時自動立ち上げサービス化、Dual-SIM 切替／DSDS（`QMI_NAS_BIND_SUBSCRIPTION`＋`QMI_WDS_BIND_SUBSCRIPTION`）、SMS（`WMS`）、IMS / VoLTE 通話 |
| **カメラ（`spacewar-camera`）** | `EpiCamAvs` の静止画撮影緑変の原因特定と修正（[known-issues.ja.md §1](docs/known-issues.ja.md)） |
| **Akatsuki GPU** | バッテリー単体時の DRIPS 率計測、`M6` の他 Adreno WoA 機種での検証 |
| **周辺 OSS ドライバ群（PC ビルド＆テスト署名済）** | `EpiAudio v1.2.0.0`（USB-C アナログヘッドセット）、`EpiGpio`、`EpiBatt`+`EpiThermal`、`EpiBt`、`EpiUcsi`+`EpiUsbPhyFilter`、`EpiI2cSpb` 560B＋`EpiNfc`、`EpiGnss`、`EpiCdsp`+`libcdsprpc`（Hexagon NPU / 将来 MCDM）の実機検証 |

## 未対応・対象外

- **未対応（OSS 化 `PLANNED`）：** USB-C アナログヘッドセット、SMS ＆ VoLTE/IMS 通話、GNSS、NFC、ハードウェア動画コーデック（`Venus`）（[oss-roadmap.ja.md](docs/oss-roadmap.ja.md)）。
- **対象外（ハードウェア制約）：** USB-C DisplayPort Alt-Mode / USB 3.x（USB 2.0 専用配線）；コプロセッサ／TA バイナリ自体の再署名（ハードウェア Secure Boot 制約 — ホストドライバが実行時に純正署名済みバイナリを読み込む）。

## 運用基準（Operational Baseline）

- 通常運用時はカーネルデバッグ **OFF**（`bcdedit /debug off`）、休止状態 **OFF**（`powercfg /h off`・バッテリ切れ動作 = シャットダウン）を維持。
- 起動時は旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）を無効（`ConfigFlags=1`）に維持（現行表示は `ACPI\AKAT0001`）。
- 起動時は `AMSS`（`ACPI\QCOM0A1C`）を無効（`ConfigFlags=1`）に維持し、生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には**絶対に書き込まない**（CoW のみ）。
- DSDT `v35+` では ADSP（`QCOM0A1B`）を有効（`ConfigFlags=0`）、旧 DSDT（`≤ v34b`）では無効を維持。
- 純正 `qci2c7325` は `spacewar-qup` で置換・削除済み（残存時は `Start=4` 維持）；`qcadcm7325` は未導入を維持。
