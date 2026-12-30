[English](README.md) | 日本語

# Windows 11 on Nothing Phone (1) — spacewar

**Nothing Phone (1)**（`A063` / `spacewar` / Snapdragon 778G+ `SM7325`）で **Windows 11 ARM64 (22H2)** を動作させるためのドキュメント・パッチ仕様・ツール集です。

## 現在の動作状況（2026-12-30）

| 項目 | 状態 | 概要 |
|---|---|---|
| **デュアルブート** | 動作 | 単体 **Das U-Boot** メニューで Android (LineageOS 24.0) / Windows 11 を切替（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 動作 | 全 8 コア、Silicium BGRT ロゴ付きサイレント UEFI 起動（`Mu-Silicium` `main` / DSDT `v36`） |
| **表示・GPU** | 動作 | 独自 OSS **[Akatsuki](https://github.com/frost-1256/akatsuki)**（`v20.0.2.209` ＋ FL 12.0 UMD）：60/90/120 Hz DWM、**D3D11 ＋ ネイティブ標準 D3D12 Feature Level 12.0**、OS 全体 Vulkan 1.3 ICD/WSI ＋ Sparse VMA ＋ HW PRR ＋ Turnip ゾンビ BO キュー、`vkd3d-proton v3.2`、動的 SoC/パネルプロファイル、輝度調整、OLED 消灯復帰、時間差 PoFx F1 ディープスタンバイ（`W-7b-2`）、CB0 自動復旧（`W-5a`） |
| **QUPv3 バス** | 動作 | 独自 OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)**（`EpiI2c` / `EpiI2cSpb` / `EpiUart` / `EpiGpi` / `EpiSpi`）：純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除 |
| **タッチ** | 動作 | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)**（`v24.0.0.8`）：ハードウェア `EpiSpi`＋IRQ による 10 点マルチタッチ、画面連動スリープ復帰、ダブルタップ復帰（DT2W）＋近接ポケット保護 |
| **オーディオ** | 動作 | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**（`v1.1.0.2`）：ステレオスピーカー（`EpiI2c`）＋内蔵デュアルマイク（`AMIC3`/`AMIC5`）フルデュプレックス |
| **Glyph LED** | 動作 | 独自 OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**（`v1.0.0.5`）：ハードウェア `EpiI2c` 駆動の 15 ゾーン `LampArray`（動的ライティング） |
| **センサー** | 動作 | 独自 OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**：WinRT 6 センサー（加速度・ジャイロ・地磁気・照度・近接・向き）＋360° 自動回転 |
| **ハプティクス** | 動作 | 独自 OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**：PM8350B 170 Hz LRA（タップ／打鍵振動・音楽キック連動） |
| **バッテリー・Qi・USB-C** | 動作 | 独自 OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)**（`EpiPmicGlink`＋`EpiPort v1.0.0.8`）：27ch TSENS 温度、Qi 受信（`9 V`）、5 W バッテリーシェア（フラッシュ昇圧相互保護付）、実測 VBUS/IBUS、mA 制限、80% 上限、パススルー給電、USB-C OTG 自動切替；Wi-Fi・Bluetooth・物理ボタン・UFS |
| **カメラ＆フラッシュ** | 動作 | 独自 OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)**（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.7`＋`EpiCam v1.0.1.0`）：Windows 11 ネイティブ 3眼 AVStream（50 MP QSC 付 / 16 MP / 4K 30fps / 1080p 60fps / 120fps）、3段階 AF、PM8350C フラッシュ＆トーチ *（静止画撮影の緑変は調査中）* |
| **指紋認証（Windows Hello）** | 動作 | 独自 OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)**（`SpacewarFpWbdi v1.0.0.3`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe`）：Goodix GW9578 UDFPS で 20/20 設定登録・UAC・スワイプ無しロック画面即解除、Android 完全非干渉 |
| **携帯モデム（4G LTE）** | 動作 | 独自 OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)**（**Stage 1C 実機開通**）：`EpiRmtfsMem v1.0.0.3`＋CoW `epirmtfs`（UFS LUN 5 書込ゼロ）＋`EpiIpa v1.0.0.12`（IPA v4.11 GSI EE0・8B QMAPv5）＋`epiipaqmi`＋`EpiMbb v1.0.0.18`（Windows 11 標準 `MBBCx`/`NetAdapterCx`）で実 4G LTE IPv4＋IPv6 通信開通 |
| **管理アプリ＆PC ツール** | 動作 | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)**（`v1.0.0.10`・7 タブ Nothing OS 風 UI＋診断）＆ **[woa-toolbox](https://github.com/frost-1256/woa-toolbox)**（Rust + egui PC 診断・修復・GPU 切替・UEFI/GPT 復旧） |
| **未対応・検証待ち** | — | S4 休止状態（OFF 維持）、Dual-SIM 切替／SMS／VoLTE-IMS（`spacewar-modem` Stage 2〜3）；USB-C アナログヘッドセット・GNSS・NFC・CDSP・OSS GPIO/Batt/Thermal/BT/UCSI（PC ビルド＆テスト署名済・実機検証待ち） |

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
- [frost-1256/spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) — 独自 OSS PM8350B LRA ハプティクスドライバ＆ `EpiHapticsStudio`
- [frost-1256/spacewar-port](https://github.com/frost-1256/spacewar-port) — 独自 OSS PMIC GLINK・USB-C PD/OTG・Qi/逆無線充電・充電上限＆パススルー給電ドライバ
- [frost-1256/spacewar-camera](https://github.com/frost-1256/spacewar-camera) — 独自 OSS 3眼カメラ AVStream（`EpiCamAvs` / `EpiCam`）＆ PM8350C フラッシュ（`EpiFlash`）
- [frost-1256/spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) — 独自 OSS Windows Hello Goodix GW9578 画面内指紋認証スタック（`SpacewarFpWbdi`, `SpacewarEngineAdapter`, `SpacewarFodOverlay`）
- [frost-1256/spacewar-modem](https://github.com/frost-1256/spacewar-modem) — 独自 OSS SM7325 携帯モデムスタック（`EpiRmtfsMem`, CoW `epirmtfs`, `EpiIpa`, `epiipaqmi`, `EpiMbb`）
- [frost-1256/spacewar-manager](https://github.com/frost-1256/spacewar-manager) — Windows 11 ARM64 統合コントロールセンター＆診断スイート（`Spacewar Manager`）
- [frost-1256/woa-toolbox](https://github.com/frost-1256/woa-toolbox) — PC 側 Rust + egui 診断・修復・GPU 切替・UEFI/GPT 復旧ツールボックス
- [frost-1256/spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) — Android（LineageOS 24.0 + KernelSU）向け `EpiGlyphStudio` ARM64 移植版

## 収録範囲と注意事項

- **収録対象：** ドキュメント、パッチ仕様（[patches.json](patches/patches.json)）、パッチ適用スクリプト、`DscProbe` ソース、運用スクリプト。
- **非収録：** Qualcomm バイナリ、ファームウェア、Windows イメージ、ログ、ダンプ、証明書・秘密鍵、個人識別情報。
- **警告：** ブートローダアンロックが必要な実験的移植です。パーティション変更前に必ずバックアップを取り、起動時は旧公式 `qcdxkm7325` と `AMSS`（`QCOM0A1C`）の無効化（`ConfigFlags=1`）を維持し、生の UFS LUN 5 EFS パーティションへは絶対に書き込まないでください（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。
