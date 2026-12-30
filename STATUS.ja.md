[English](STATUS.md) | 日本語

# 動作状況 — Windows 11 22H2 / spacewar

スナップショット：**2026-12-30** — Nothing Phone (1) `A063` / `SM7325`。「動作」は現構成の実機確認を指し、認証や長期耐久性を保証するものではありません。

## 動作する機能

| サブシステム | 現状 | 補足・限界 |
|---|---|---|
| **マルチブート（Das U-Boot）** | `boot_<slot>` 常駐で Android（LineageOS 24.0）＋ Windows 11 ＋ Recovery を起動 | PC なしで単体起動。純正 `boot_<slot>` で復元可（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 全 8 コア稼働、Silicium BGRT ロゴ付きサイレント `v36 RELEASE` UEFI | `Mu-Silicium` `main`（`200bed8` 以降）を使用 |
| **表示・GPU** | OSS **Akatsuki / Epinephrine**（`v20.0.2.209`＋FL 12.0 UMD）：60/90/120 Hz DWM、**D3D11＋Windows 11 標準 `d3d12.dll` ネイティブ Feature Level 12.0**（`epiumd_vk.dll`＋`epiumd12_vk.dll`、`epid3d12demo --all` 6/6・Tiled Resources Tier 2＋HW PRR、タスクマネージャー `DirectX 12 (FL 12.0)`・`dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`、`epid3dtest` 45/45・720 ms）、**OS 全体 Vulkan 1.3 ICD/WSI＋Sparse VMA＋HW PRR（`prr=1`・4/4）＋Turnip 遅延ゾンビ BO キュー**、`vkd3d-proton v3.2`（116.1 FPS）、動的 SoC/パネルプロファイル選択（`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`）、**W-7b-2 Stage C1〜C3 常時＆時間差（`EpiDeepStandbyDelaySec`）MDSS GDSC 電源断→R1〜R7 コールド復帰→GPU/W-4b 自動復帰＋SMMU W1C FSR クリア**、**W-5a CB0 フォルト自動 Warm Restart 復旧（60 秒 3 回上限）＋PID/FSYNR0 診断**、`VkPipelineCache` 永続化、GMU DVFS、2 GB アパーチャ、TDR、輝度、0 nit OLED 消灯復帰 | OS 全体ネイティブ D3D12（`umd.cfg` `D3d12Apps=*`）＋D3D11 FL 12.0 実機検証済。`v20.0.2.209`＋Turnip 遅延ゾンビ BO キュー実機 PASS（GPU 4,352/4,352・失敗 0、`W5Recoveries=0`）、`EpiDeepStandby=3`＋`DelaySec=30` 実機検証済。自動 WARP／表示専用フォールバックあり |
| **QUPv3 バス（I²C / UART / GPI+SPI）** | 独自 OSS [spacewar-qup](https://github.com/frost-1256/spacewar-qup)（`EpiI2c v1.0.0.7`・`EpiI2cSpb v1.0.0.5`〔`qcpep` `AeoB` 経由の `QUP1 SE6` 指紋クロック対応〕・`EpiUart v1.0.0.9`・`EpiGpi v1.0.0.5`・`EpiSpi v1.0.0.6`） | 純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除。`VOTE2` 書き込みゼロ（`PAGE_READONLY`）。Glyph・TFA9873・NFC・COM1・BT `COM2`・FT3680 6 MHz SPI・TZ SPI14 指紋クロックまでコールドブート検証済み |
| **タッチ** | `spacewar-ft3680 v24.0.0.8`：10 点マルチタッチ対応（`GoodFingers=10/10`・62 byte QPC タイムスタンプ HID レポート）、ハードウェア `EpiSpi`＋`GpioInt` IRQ、画面連動スリープ復帰、DT2W（`0x25` 2連 / `0x24`）＆近接ポケット保護 | ビットバンギングはフォールバックのみ。Wi-Fi と共存 |
| **スピーカー＆マイク** | 独自 OSS `spacewar-audio`（`v1.1.0.2`）：デュアル TFA9873 ステレオスピーカー（400 kHz `EpiI2c`・保護 DSP 付き）＋ WCD9385 デュアルマイク（`AMIC3`＋`AMIC5`）モノラル／ステレオ＆フルデュプレックス | 1ch 排他 4096 フレーム＆共有録音も実機確認済み、`AMIC1` は無音（`OPEN`、[詳細](docs/subsystems.ja.md)） |
| **Glyph LED** | 独自 OSS [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)（`v1.0.0.5`）：背面 AW21018（`0x20`・400 kHz `EpiI2c`）、Windows 11 動的ライティング（`LampArray` 15 ゾーン・`wiring=7`）＋ `EpiGlyphStudio` | 純正輝度 `GlobalCurrent=0xA0`、チャンネル別電流上限保護、共有バスピン監視あり |
| **センサー** | 独自 OSS [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)（`EpiSensorRpc`＋`EpiSensors v1.0.0.1`）：ADSP SSC FastRPC ファイルサーバー＋UMDF2 `SensorsCx`（加速度・ジャイロ・地磁気・照度・近接） | Windows 360° 自動回転・照度・近接を実機確認済み（地磁気のみ未キャリブレーション） |
| **ハプティクス（LRA）** | 独自 OSS [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)（`EpiHaptics v1.0.0.3`＋`EpiHapticsStudio v1.0.0.2`）：SPMI Arbiter v5 経由の PM8350B HV Haptics（170 Hz X 軸 LRA） | 画面タップ・打鍵振動、最大 30 回/秒の音楽キック連動（熱ステップダウン付き）、`Vrms`・ウォッチドッグ保護 |
| **バッテリー・Qi・温度・USB-C** | 独自 OSS [spacewar-port](https://github.com/frost-1256/spacewar-port)（`EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`）で `ACPI\QCOM0A8E`（`qcpmicglink`）を完全互換置換：27ch SoC TSENS 温度、Qi ワイヤレス充電（`9.0 V / 628 mA`）、5 W バッテリーシェア（逆充電・カーネル間 `EpiFlash` 昇圧相互保護付）、USB 実測 VBUS/IBUS、mA 直指定制限（最大 `6547 mA`）、50〜100% 上限、給電パススルー、USB-C OTG 自動切替 | USB-PD 充電器を挿す前にバッテリーシェアを OFF 推奨（`Spacewar Manager` で赤帯警告＋通知＋USB/ライト同時起動ブロック）。15%/3550 mV 保護、休止状態 OFF 維持、USB 2.0 のみ |
| **カメラ＆フラッシュ** | 独自 OSS [spacewar-camera](https://github.com/frost-1256/spacewar-camera)（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.7`＋`EpiCam v1.0.1.0`）：Windows 11 標準カメラ対応 3眼 AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場出荷 QSC 補正付、Rear UW `S5KJN1` 50 MP Quad-Bayer、4K 30fps・1080p 60fps・120fps プロファイル、8スレッド純整数 ISP、無発振 AE/AWB、3段階精密 AF、PM8350C ネイティブフラッシュ＆トーチ・カーネル間 `EpiPort` 逆充電相互保護付） | `qcsmmu7325` `CB19` 利用（`EpiCam` と `EpiCamAvs` は排他運用）。120fps は `KSCAMERAPROFILE_HighFrameRate` で Media Foundation / OBS 等から利用可（Windows 11 標準カメラ UI 自体は 60fps 上限） |
| **画面内光学指紋認証（Windows Hello）** | 独自 OSS [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)（`SpacewarFpWbdi.sys v1.0.0.3`＋`SpacewarEngineAdapter.dll`＋WinUI 3 / Fluent 2 調 `SpacewarFodOverlay.exe`）：`QcTrEE`＋自前 QSEE FS (`0x0A`/`0x7000`) リスナー＋`EpiI2cSpb v1.0.0.5` `QUP1 SE6` クロックによる Goodix GW9578 ネイティブ Windows Hello 指紋認証 | Windows 設定での 20/20 登録・UAC・**ロック画面時計カーテン上からのスワイプ無し即解除**（`TokenUIAccess=1` `ZBID_UIACCESS`・SDR 100% 輝度 141〜188 ms・4方向画面回転対応）を実機達成。Android `persist`/`userdata`/RPMB とは完全分離（`QcTrEE` `FSListener=0` 純正値維持）。ユーザー所有の `goodixfp64.mbn` と個体 `persist/goodix/*.so` が初回のみ必要 |
| **統合コントロールセンター** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager)（`Spacewar Manager v1.0.0.10`）：Nothing OS 統一デザインの 7 タブ統合アプリ（ダッシュボード・電源/温度・Glyph・ハプティクス・カメラ＆ライト・OSS QUPv3／指紋認証対応診断・システム 60/90/120 Hz・DT2W・指紋／サインイン設定＆DWM 再起動） | 旧 `EpiPortStudio` / `EpiGlyphStudio` / `EpiHapticsStudio` を 1 トレイ・`Paint()` リサイズ統合・共有 WASAPI 音声キャプチャ・OSS QUPv3＆Windows Hello 診断・PMIC 昇圧インターロックに統合 |
| **Wi-Fi** | `sarv2-allow` ＋ `fwVersion=00816` ＋ DSDT `v32+` で通常速度稼働 | [spacewar-kit](tools/spacewar-kit/README.ja.md) で自動化可能。原本ハッシュ一致が前提 |
| **携帯モデム（4G LTE データ通信）** | 独自 OSS `spacewar-modem`（**Stage 1C 実機開通**）：`EpiRmtfsMem v1.0.0.3`＋CoW `epirmtfs`（UFS LUN 5 書き込みゼロ）＋`EpiIpa v1.0.0.12`（IPA v4.11 PAS 15 認証・PoFx/PEP・AP EE0 GSI DMA・8B QMAPv5 UL/DL）＋`epiipaqmi`（`QMI_IPA 0x0031`）＋`EpiMbb v1.0.0.18`（直接 `qcipcrouter` QI 経由の Windows 11 標準 `MBBCx`＋`NetAdapterCx`） | Windows 11 `Cellular` 上で実 4G LTE デュアルスタック通信を確認（IPv4＋IPv6 SLAAC、`ping 1.1.1.1` / IPv6 4/4 ロス 0%、IPA ドロップ/不正パケット 0）。ブート時 `AMSS` `ConfigFlags=1` 維持中。SMS・VoLTE/IMS は Stage 2〜3 |
| **Bluetooth** | 検出・ペアリング・ヘッドセット音声が動作 | 内蔵スピーカー／マイクとは別経路 |
| **UFS・物理ボタン** | 内蔵 UFS 起動・音量／電源ボタン | タッチキーボード自動表示のため `HID\CONVERTEDDEVICE&COL01` のみ無効化推奨（`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`） |

## 作業中

| 分野 | 現状 | 次 |
|---|---|---|
| **Akatsuki GPU** | `v20.0.2.209`＋FL 12.0 UMD（`0faf658`）：60/90/120 Hz、**D3D11＋標準 D3D12 ネイティブ FL 12.0**（タスクマネージャー `DirectX 12 (FL 12.0)`・Tiled Resources Tier 2＋HW PRR）、Sparse VMA＋**B2b HW PRR（4/4）**、OS 全体 Vulkan 1.3 ICD/WSI＋**Turnip 遅延ゾンビ BO キュー**、**M6-3 動的 SoC/パネル選択**、**W-7b-2 Stage C1〜C3 常時＆時間差ディープスタンバイ**、**W-5a CB0 自動 Warm Restart 復旧** | 非充電時 DRIPS 計測、`M6` 他 SoC 実機検証 |
| **携帯モデム（`spacewar-modem`）** | **Stage 0〜1C 実機達成**：`EpiRmtfsMem v1.0.0.3`＋CoW `epirmtfs`＋`EpiIpa v1.0.0.12`（IPA v4.11 GSI EE0・6/6 初期コマンド・8B QMAPv5 UL/DL）＋`epiipaqmi`（`QMI_IPA` `result=0`）＋`EpiMbb v1.0.0.18`（直接 `qcipcrouter` QI 経由 `MBBCx`＋`NetAdapterCx`）→ Windows 11 `Cellular` で実 4G LTE デュアルスタック IPv4＋IPv6 インターネット疎通（`ping` 4/4 ロス 0%、ドロップ・不正パケット 0） | Stage 2〜3：自動起動サービス化、Dual SIM 切替／DSDS、SMS（`WMS`）、IMS / VoLTE 通話 |
| **オーディオ＆OSS 周辺ドライバ群** | `spacewar-audio` スピーカー＋`AMIC3`/`AMIC5` 実機確認済み（`v1.1.0.2`）。8 系統の OSS ドライバを **PC ビルド＆テスト署名済み**（`EpiAudio v1.2.0.0` USB-C アナログヘッドセット、`EpiI2cSpb` 560B＋`EpiNfc`、`EpiBatt`+`EpiThermal`、`EpiGpio`、`EpiBt`、`EpiUcsi`+`EpiUsbPhyFilter`、`EpiGnss`、`EpiCdsp`+`libcdsprpc`） | 実機導入＆動作検証 |

## 未動作・対象外

- **未動作（独自 OSS 化を `PLANNED`）：** USB-C アナログヘッドセット、SMS ＆ VoLTE/IMS 通話、GNSS、NFC（[oss-roadmap.ja.md](docs/oss-roadmap.ja.md)）。
- **対象外（ハードウェア制約）：** USB-C DisplayPort Alt-Mode / USB 3.x（物理的に USB 2.0 のみ配線）、およびコプロセッサ／TA バイナリ本体の再署名（Secure Boot 境界のためホスト側ドライバを OSS 化し純正署名バイナリを実行時ロード）。

## 運用基準

- デバッグ時以外はカーネルデバッグを **OFF**（`bcdedit /debug off`）にする。
- 旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）はブート時無効（`ConfigFlags=1`）を維持し、表示は `ACPI\AKAT0001` を使う。
- DSDT `v35+` では ADSP（`QCOM0A1B`）はブート時有効（`ConfigFlags=0`）、旧 DSDT（`≤ v34b`）では無効を維持する。
- `qci2c7325` は無効（`Start=4`）、`qcadcm7325` は未ロードを維持する。
