[English](README.md) | 日本語

# Windows 11 on Nothing Phone (1) — spacewar

**Nothing Phone (1)**（`A063` / `spacewar` / Snapdragon 778G+ `SM7325`）で **Windows 11 ARM64 (22H2 & 26H2)** を動作させるためのドキュメント・パッチ仕様・ツール集です。

## 現在の動作状況（2027-01-02）

**Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）** の双方で全ハードウェア実機検証済みです。

| 項目 | 状態 | 概要 |
|---|---|---|
| **デュアルブート** | 動作 | 単体 **Das U-Boot** メニューで Android (LineageOS 24.0) / Windows 11 を切替（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 動作 | 全 8 コア、Silicium BGRT ロゴ・**26H2 (`10.0.26100.10248`)＋22H2 両対応 KEP**・`UfsGuardDxe`（`fPowerOnWPEn=1`）付きサイレント `v38 RELEASE` UEFI（`Mu-Silicium` `a8ca635` / DSDT `v36`） |
| **表示・GPU** | 動作 | 独自 OSS **[Akatsuki](https://github.com/frost-1256/akatsuki)**（`v20.0.2.211` ＋ FL 12.0 UMD、**22H2 ＆ 26H2** 実機検証済）：60/90/120 Hz DWM、**D3D11 ＋ ネイティブ標準 D3D12 Feature Level 12.0**、OS 全体 Vulkan 1.3 ICD/WSI ＋ Sparse VMA ＋ HW PRR ＋ Turnip ゾンビ BO キュー、`vkd3d-proton v3.2`、動的 SoC/パネルプロファイル、輝度調整、OLED 消灯復帰、時間差 PoFx F1 ディープスタンバイ（`W-7b-2`）、CB0 自動復旧（`W-5a`） |
| **QUPv3 バス** | 動作 | 独自 OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)**（`EpiI2c` / `EpiI2cSpb` / `EpiUart` / `EpiGpi` / `EpiSpi`）：純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除（全コントローラ D3 アイドル） |
| **タッチ** | 動作 | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)**（`v24.0.0.8`）：ハードウェア `EpiSpi`＋IRQ による 10 点マルチタッチ、画面連動スリープ復帰、ダブルタップ復帰（DT2W）＋近接ポケット保護 |
| **オーディオ＆VoLTE** | 動作 | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**（`v1.3.0.6`）：ステレオスピーカー（`EpiI2c`）、上部受話口（`0x34`）Receiver 修正、内蔵デュアルマイク（`AMIC3`/`AMIC5`）フルデュプレックス、CVD 2.4 Q6Voice VoLTE 通話音声 |
| **Glyph LED** | 動作 | 独自 OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**（`v1.0.0.5`）：ハードウェア `EpiI2c` 駆動の 15 ゾーン `LampArray`（動的ライティング） |
| **センサー・GNSS・NFC** | 動作 | 独自 OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**（WinRT 6 センサー＋360° 自動回転）、**[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss)**（`EpiGnss v1.0.0.3`：20〜22 衛星・4.3 秒ウォーム TTFF）、**[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc)**（`EpiNfc v1.0.0.2`：`NfcCx0102` Proximity＋PC/SC `Microsoft IFD 0`、NFC-A ISO-DEP＆NFC-F FeliCa 実機確認） |
| **ハプティクス** | 動作 | 独自 OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**：PM8350B 170 Hz LRA（タップ／打鍵振動・音楽キック連動） |
| **バッテリー・Qi・USB-C・Wi-Fi/BT** | 動作 | 独自 OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)**（`EpiPmicGlink`＋`EpiPort v1.0.0.8`）：27ch TSENS 温度、Qi 受信（`9 V`）、5 W バッテリーシェア（フラッシュ昇圧相互保護付）、実測 VBUS/IBUS、mA 制限、80% 上限、パススルー給電、USB-C OTG 自動切替；Wi-Fi（`sarv2-allow`＋Nothing 純正 `wpss.mbn` `WlanFWVer=00228`）・Bluetooth・物理ボタン |
| **UFS 3層防御** | 動作 | OS `DisableDeleteNotify=1`＋Boot-Start KMDF **[spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)**（`EpiUfsGuard.sys` による UNMAP 遮断＆LUN 1〜5 書込禁止）＋UEFI `UfsGuardDxe`（`fPowerOnWPEn=1`）、`PreventDeviceEncryption=1`、WinRE 無効 |
| **カメラ＆フラッシュ** | 動作 | 独自 OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)**（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.9`＋`EpiCam v1.0.1.0`）：Windows 11 ネイティブ 3眼 AVStream（50 MP QSC 付 / 16 MP / 4K 30fps / 1080p 60fps / 120fps）、3段階 AF（静止画緑変＆シャッター時ボケ完治）、PM8350C フラッシュ＆トーチ |
| **指紋認証（Windows Hello）** | 動作 | 独自 OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)**（`SpacewarFpWbdi v1.0.0.4`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe`）：Goodix GW9578 UDFPS で 20/20 設定登録・UAC・スワイプ無しロック画面即解除・省電力 QUP1 リース、Android 完全非干渉 |
| **携帯モデム・電話＆SMS** | 動作 | 独自 OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)**＋**[spacewar-phone](https://github.com/frost-1256/spacewar-phone)**＋**[spacewar-messages](https://github.com/frost-1256/spacewar-messages)**（**Stage 3D＋DSDV 実機開通**）：`EpiRmtfsMem`＋CoW `epirmtfs`（UFS LUN 5 書込ゼロ）＋`EpiIpa v1.0.0.14`（アクティブ時 GSI/PoFx 省電力対応）＋`EpiMbb v1.0.0.28`＋`epiimsd`（Dual-SIM 同時 VoLTE＋SMSoIP＋自動 `EpiAudioVoice`）＋単独 WinUI 3 `SpacewarPhone`＆`SpacewarMessages` |
| **管理アプリ＆PC ツール** | 動作 | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)**（`v1.0.0.12`・7 タブ Nothing OS 風 UI＋Dual-SIM 切替・UFS 3層防御＆診断・スリープ時 AudioHub 自動停止）＆ **[woa-toolbox](https://github.com/frost-1256/woa-toolbox)**（Rust + egui PC 診断・修復・GPU 切替・UEFI/GPT 復旧） |
| **Hexagon CDSP / NPU** | 動作 | 独自 OSS **[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)**（`EpiCdsp v1.0.0.9`＋**`EpiNpu v1.0.0.1` MCDM**〔`NpuCancelCommand` プリエンプション対応〕＋`libcdsprpc.dll`＋`epiqnnprobe.exe`）：Stage 1 FastRPC（Root/Signed/Unsigned PD・HVX 3.12 GB/s＆HMX AI 畳み込み実機計算）＋ Stage 2 MCDM（デバイスマネージャー「ニューラル プロセッサ」・DXCore NPU・タスクマネージャー「NPU」稼働率グラフ連動）＋ **Stage 3A QNN HTP v68 FastRPC ABI**（全 27 API・`EpiNpu` Node-0 自動稼働率計測） |
| **Venus 動画コーデック（VPU）** | 動作 | 独自 OSS **[spacewar-venus](https://github.com/frost-1256/spacewar-venus)**（`EpiVenus v1.0.0.18` ABI v5＋`epivenusctl.exe`＋`EpiVenusMft.dll` D3D11 対応非同期 MFT）＋ **[Akatsuki](https://github.com/frost-1256/akatsuki)** D3D11VA（`DXGI_FORMAT_NV12`・`ID3D11VideoProcessor`・SoC 非依存 `ID3D11VideoDevice` VP9・H.264・**HEVC Main**）：H.264/HEVC/VP9 100% ビット完全一致デコード（1080p60 H.264 `64.3 fps` / HEVC `85.4 fps`）、**Chrome 4K HW デコード**、**最大 4 セッション同時デコード**、および **H.264＆HEVC HW 動画エンコード**（`CB14 CP_NP`＋`MP_ASSIGN` ARP、OPP 0 で 32.2/32.4 fps） |
| **未対応・検証待ち** | — | S4 休止状態（OFF 維持）；USB-C アナログヘッドセット・CDSP DirectML UMD（Stage 3B）・OSS GPIO/Batt/Thermal/BT/UCSI（PC ビルド＆テスト署名済・実機検証待ち） |

## ドキュメント一覧

| 文書 | 内容 |
|---|---|
| [STATUS.ja.md](STATUS.ja.md) | サブシステム別の詳細な動作状況と運用基準 |
| [docs/install.ja.md](docs/install.ja.md) | 導入・テスト署名・初回起動手順 |
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | 単体 U-Boot デュアルブート構築・復旧手順 |
| [docs/subsystems.ja.md](docs/subsystems.ja.md) | サブシステム別の技術メモ |
| [docs/specs/README.ja.md](docs/specs/README.ja.md) | **SM7325 / `spacewar` ハードウェア＆プロトコル仕様書**（マスターマップ＋7分野詳細＋設計書） |
| [docs/known-issues.ja.md](docs/known-issues.ja.md) | 既知の不具合・安全上の注意点・過去クラッシュ原因と復旧手順 |
| [docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md) | 完全 OSS ドライバ化ロードマップ |
| [docs/display-investigation.ja.md](docs/display-investigation.ja.md) | 旧公式 `qcdxkm7325` 表示調査アーカイブ |
| [patches/README.ja.md](patches/README.ja.md) | バイナリパッチ仕様と適用ツール |
| [tools/README.ja.md](tools/README.ja.md) | 再インストールキット（`spacewar-kit/`）・補助スクリプト・`DscProbe` |
| [AGENTS.ja.md](AGENTS.ja.md) | 開発者・AI エージェント向けルール |

## 関連リポジトリ

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) — UEFI ファームウェアフォーク
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) — ACPI / DSDT ボードテーブル
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki) — 独自 OSS Adreno 642L 表示＆WDDM GPU ドライバ（D3D11/D3D12 FL 12.0＋Vulkan 1.3）
- [frost-1256/spacewar-qup](https://github.com/frost-1256/spacewar-qup) — 独自 OSS QUPv3 GENI バスドライバ（`EpiI2c`, `EpiI2cSpb`, `EpiUart`, `EpiGpi`, `EpiSpi`）
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) — FocalTech FT3680 タッチドライバ
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio) — 独自 OSS オーディオドライバ（スピーカー＆マイク）
- [frost-1256/spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) — 独自 OSS Glyph LED ドライバ（`LampArray`）＆ `EpiGlyphStudio`
- [frost-1256/spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — 独自 OSS FastRPC（`EpiSensorRpc`）＆ UMDF（`EpiSensors`）センサースタック
- [frost-1256/spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) — 独自 OSS UMDF 2.31 GNSS/GPS ドライバ（`EpiGnss`、QMI `LOC` → Windows 位置情報 `lfsvc`）
- [frost-1256/spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) — 独自 OSS UMDF 2.31 `NfcCx` NCI 2.0 NFC ドライバ（`EpiNfc`、Proximity＆PC/SC スマートカード）
- [frost-1256/spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) — 独自 OSS Hexagon 770 CDSP FastRPC（`EpiCdsp`）・MCDM WDDM 2.6 NPU ミニポート（`EpiNpu`）・`libcdsprpc.dll`・CLI 群
- [frost-1256/spacewar-venus](https://github.com/frost-1256/spacewar-venus) — 独自 OSS Qualcomm SM7325 Venus VPU（`IRIS2_1`）ハードウェア動画デコードドライバ（`EpiVenus`）＆ Windows Media Foundation 非同期 MFT（`EpiVenusMft`）
- [frost-1256/spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) — 独自 OSS PM8350B LRA ハプティクスドライバ＆ `EpiHapticsStudio`
- [frost-1256/spacewar-port](https://github.com/frost-1256/spacewar-port) — 独自 OSS PMIC GLINK・USB-C PD/OTG・Qi/逆無線充電・充電上限＆パススルー給電ドライバ
- [frost-1256/spacewar-camera](https://github.com/frost-1256/spacewar-camera) — 独自 OSS 3眼カメラ AVStream（`EpiCamAvs` / `EpiCam`）＆ PM8350C フラッシュ（`EpiFlash`）
- [frost-1256/spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) — 独自 OSS Windows Hello Goodix GW9578 画面内指紋認証スタック（`SpacewarFpWbdi`, `SpacewarEngineAdapter`, `SpacewarFodOverlay`）
- [frost-1256/spacewar-modem](https://github.com/frost-1256/spacewar-modem) — 独自 OSS SM7325 携帯モデムスタック（`EpiRmtfsMem`, CoW `epirmtfs`, `EpiIpa`, `epiipaqmi`, `EpiMbb`, `epiimsd`）
- [frost-1256/spacewar-phone](https://github.com/frost-1256/spacewar-phone) — 単独 WinUI 3 ARM64 VoLTE 電話アプリ（`SpacewarPhone`）
- [frost-1256/spacewar-messages](https://github.com/frost-1256/spacewar-messages) — 単独 WinUI 3 ARM64 Dual-SIM SMS アプリ（`SpacewarMessages`）
- [frost-1256/spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) — Boot-Start KMDF UFS LUN 1〜5 書込＆UNMAP 防御ドライバ（`EpiUfsGuard`）
- [frost-1256/spacewar-manager](https://github.com/frost-1256/spacewar-manager) — Windows 11 ARM64 統合コントロールセンター＆診断スイート（`Spacewar Manager`）
- [frost-1256/woa-toolbox](https://github.com/frost-1256/woa-toolbox) — PC 側 Rust + egui 診断・修復・GPU 切替・UEFI/GPT 復旧ツールボックス
- [frost-1256/spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) — Android（LineageOS 24.0 + KernelSU）向け `EpiGlyphStudio` ARM64 移植版

## 収録範囲と注意事項

- **収録対象：** ドキュメント、パッチ仕様（[patches.json](patches/patches.json)）、パッチ適用スクリプト、`DscProbe` ソース、運用スクリプト。
- **非収録：** Qualcomm バイナリ、ファームウェア、Windows イメージ、ログ、ダンプ、証明書・秘密鍵、個人識別情報。
- **警告：** ブートローダアンロックが必要な実験的移植です。パーティション変更前に必ずバックアップを取り、起動時は旧公式 `qcdxkm7325` と `AMSS`（`QCOM0A1C`）の無効化（`ConfigFlags=1`）を維持し、生の UFS LUN 5 EFS パーティションへは絶対に書き込まないでください（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。
