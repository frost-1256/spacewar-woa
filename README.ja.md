[English](README.md) | 日本語

# Nothing Phone (1) で Windows 11 — spacewar

**Nothing Phone (1)**（`A063` / `spacewar` / Snapdragon 778G `SM7325`）で **Windows 11 ARM64 (22H2)** を動かすためのドキュメント・パッチ仕様・補助ツール集です。

## 現状まとめ（2026-12-30）

| 項目 | 状態 | 概要 |
|---|---|---|
| **デュアルブート** | 動作 | 単体 **Das U-Boot** メニューから Android（LineageOS 24.0）と Windows 11 を起動（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 動作 | 全 8 コア稼働、Silicium BGRT ロゴ付きサイレント UEFI 起動（`Mu-Silicium` `main` / DSDT `v36`） |
| **表示・GPU** | 動作 | OSS **[Akatsuki](https://github.com/frost-1256/akatsuki)**（`v20.0.2.209`＋FL 12.0 UMD）：60/90/120 Hz DWM、**D3D11＋Windows 11 標準 `d3d12.dll` ネイティブ Feature Level 12.0**（`epiumd_vk.dll`＋`epiumd12_vk.dll`、タスクマネージャー `DirectX 12 (FL 12.0)`・`dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`、Tiled Resources Tier 2＋HW PRR＋`TypedUAVLoadAdditionalFormats`、Chrome/Electron 向け最適化済）、OS 全体 Vulkan 1.3 ICD/WSI＋Sparse VMA＋HW PRR（`prr=1`・4/4）＋Turnip 遅延ゾンビ BO キュー、`vkd3d-proton v3.2`、動的マルチ SoC/パネルプロファイル、輝度調整、OLED 消灯復帰、**W-7b-2 常時＆時間差（`EpiDeepStandbyDelaySec`）PoFx F1 MDSS GDSC 電源断→R1〜R7 コールド復帰→GPU/W-4b 自動復帰**、**W-5a CB0 自動 Warm Restart 復旧** |
| **QUPv3 バス** | 動作 | 独自 OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)**（`EpiI2c` / `EpiI2cSpb` / `EpiUart` / `EpiGpi` / `EpiSpi`）：純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除 |
| **タッチ** | 動作 | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)**（`v24.0.0.8`）：10 点マルチタッチ対応、ハードウェア `EpiSpi`＋IRQ、画面連動スリープ復帰、DT2W＋近接ポケット誤動作防止 |
| **オーディオ** | 動作 | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**（`v1.1.0.2`）：ステレオスピーカー（`EpiI2c`）＋デュアル内蔵マイク（`AMIC3`/`AMIC5`）同時フルデュプレックス |
| **Glyph LED** | 動作 | 独自 OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**（`v1.0.0.5`）：ハードウェア `EpiI2c` 駆動 15 ゾーン `LampArray`（動的ライティング） |
| **センサー** | 動作 | 独自 OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**：WinRT 6 センサー（加速度・ジャイロ・磁気・照度・近接・姿勢）＋ 360° 自動回転 |
| **ハプティクス** | 動作 | 独自 OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**：PM8350B 170 Hz LRA（タップ／打鍵・最大 30 hits/s 音楽連動） |
| **バッテリー・Qi・USB-C** | 動作 | 独自 OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)**（`EpiPmicGlink`＋`EpiPort v1.0.0.8`）：`qcpmicglink` 互換 OSS 置換、27ch SoC TSENS 温度、Qi ワイヤレス充電（9 V）、5 W バッテリーシェア（逆充電・カーネル間フラッシュ昇圧相互保護付）、USB 実測 VBUS/IBUS、mA 充電制限、80% 上限、給電パススルー、USB-C OTG 自動切替。Wi-Fi、Bluetooth、ボタン、UFS |
| **カメラ＆フラッシュ** | 動作 | 独自 OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)**（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.7`＋`EpiCam v1.0.1.0`）：Windows 11 標準カメラ対応 3眼 AVStream（**50 MP QSC 補正付 / 16 MP / 12.5 MP / 4K 30fps / 1080p 60fps / 120fps プロファイル**）、3段階精密 AF（`AK7377`/`DW9800W`）、無発振 AE/AWB、PM8350C ネイティブフラッシュ＆トーチ（カーネル間逆充電昇圧相互保護付） |
| **画面内指紋認証（Windows Hello）** | 動作 | 独自 OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)**（`SpacewarFpWbdi v1.0.0.3`＋`SpacewarEngineAdapter.dll`＋WinUI 3 `SpacewarFodOverlay.exe`）：Goodix GW9578 ネイティブ Windows Hello（20/20 登録・UAC・ロック画面スワイプ無し即解除・4方向回転対応・Android デュアルブート完全分離） |
| **統合アプリ＆PC ツール** | 動作 | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)**（`v1.0.0.10`、Nothing OS 風 7 タブ統合アプリ＆OSS QUPv3・指紋認証対応診断・DT2W・サインイン設定ショートカット）＆ **[woa-toolbox](https://github.com/frost-1256/woa-toolbox)**（PC 側 Rust＋egui 診断・修復・GPU 切替・UEFI / GPT 復旧ツール） |
| **携帯モデム（Stage 0）** | 立ち上げ中 | 独自 OSS `spacewar-modem` Stage 0（`EpiRmtfsMem.sys v1.0.0.3` 3-VMID `{HLOS, MSS_MSA, NAV=0x2B}`＋前後 XPU ガードページ＋Copy-on-Write `epirmtfs.exe`＋`epimodemprobe.exe`）：純正署名 MPSS 実機起動、2.62 MiB CoW EFS 読み書き（UFS LUN 5 書き込みゼロ）、30 以上の QMI サービス稼働（`DMS`/`UIM`/`NAS`/`WDS`/`VOICE`/`WMS`/`PDC`/`DPM`/`LOC`）、Dual SIM（`USIM READY`＋`ISIM DETECTED`）＆DMS/UIM 情報読取を実機確認済み。RF `ONLINE`・`EpiIpa`/`EpiMbb`（MBBCx）データ通信は次段 Stage 1 |
| **未動作** | — | 休止状態 S4（Hibernate は OFF 推奨）、携帯モバイルデータ通信／VoLTE（Stage 1 MBBCx/IPA 次段）。USB-C アナログヘッドセット・GNSS・NFC・CDSP・OSS GPIO/Batt/Thermal/BT/UCSI は PC ビルド＆テスト署名済み（実機検証待ち） |

## ドキュメント

| 文書 | 内容 |
|---|---|
| [STATUS.ja.md](STATUS.ja.md) | サブシステム別の動作状況と運用基準 |
| [docs/install.ja.md](docs/install.ja.md) | 導入手順、署名、初回起動 |
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | 単体 U-Boot デュアルブートの導入と復旧 |
| [docs/subsystems.ja.md](docs/subsystems.ja.md) | サブシステム別の技術メモ |
| [docs/specs/README.ja.md](docs/specs/README.ja.md) | **SM7325 / `spacewar` ハードウェア＆プロトコル完全詳細仕様**（マスターマップ＋全 7 分野） |
| [docs/known-issues.ja.md](docs/known-issues.ja.md) | 既知の問題、過去のクラッシュ原因、復旧手順 |
| [docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md) | 長期の独自 OSS ドライバ化ロードマップ |
| [docs/display-investigation.ja.md](docs/display-investigation.ja.md) | 旧公式 `qcdxkm7325` 表示調査アーカイブ |
| [patches/README.ja.md](patches/README.ja.md) | バイナリパッチ仕様と適用スクリプト |
| [tools/README.ja.md](tools/README.ja.md) | 再インストール自動化（`spacewar-kit/`）、補助スクリプト、`DscProbe` |
| [AGENTS.ja.md](AGENTS.ja.md) | 開発者・AI エージェント向けルール |

## 関連リポジトリ

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) — UEFI ファームウェア
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) — ACPI / DSDT テーブル
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki) — OSS の Adreno 642L 表示・WDDM GPU ドライバ
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio) — 独自 OSS オーディオドライバ（スピーカー＋マイク）
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) — FocalTech FT3680 タッチドライバ
- [frost-1256/spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) — 独自 OSS Glyph LED ドライバ（`LampArray`）＆ `EpiGlyphStudio`
- [frost-1256/spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — 独自 OSS FastRPC（`EpiSensorRpc`）＆ UMDF（`EpiSensors`）センサー群
- [frost-1256/spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) — 独自 OSS PM8350B LRA ハプティクスドライバ＆ `EpiHapticsStudio`
- [frost-1256/spacewar-port](https://github.com/frost-1256/spacewar-port) — 独自 OSS USB-C PD / OTG 自動切替・80% 充電上限・給電パススルードライバ＆ `EpiPortStudio`
- [frost-1256/spacewar-qup](https://github.com/frost-1256/spacewar-qup) — 独自 OSS QUPv3 GENI バスドライバ群（`EpiI2c` / `EpiI2cSpb` / `EpiUart` / `EpiGpi` / `EpiSpi`）
- [frost-1256/spacewar-camera](https://github.com/frost-1256/spacewar-camera) — 独自 OSS 3眼 AVStream カメラ（`EpiCamAvs` / `EpiCam`）＆ PM8350C フラッシュ／トーチドライバ（`EpiFlash`）
- [frost-1256/spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) — 独自 OSS Windows Hello 画面内指紋認証スタック（`SpacewarFpWbdi` / `SpacewarEngineAdapter` / `SpacewarFodOverlay`）
- [frost-1256/spacewar-manager](https://github.com/frost-1256/spacewar-manager) — Windows 11 ARM64 統合コントロールセンター＆ドライバ診断アプリ（`Spacewar Manager`）
- [frost-1256/woa-toolbox](https://github.com/frost-1256/woa-toolbox) — PC 側 Rust＋egui 診断・修復・GPU 切替・UEFI / GPT 復旧ツールボックス
- [frost-1256/spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) — Android（LineageOS 24.0 + KernelSU）向け `EpiGlyphStudio` ARM64 移植版

## 範囲と注意

- **含むもの**：ドキュメント、パッチ仕様（[patches.json](patches/patches.json)）、適用スクリプト、`DscProbe` ソース、補助スクリプト。
- **含まないもの**：Qualcomm バイナリ、ファームウェア、Windows イメージ、ログ、ダンプ、証明書、秘密鍵。
- **注意**：ブートローダアンロックが必要な実験的移植です。再パーティション前にバックアップを取り、旧公式 `qcdxkm7325` はブート時無効（`ConfigFlags=1`）を維持してください（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。
