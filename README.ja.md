[English](README.md) | 日本語

# Windows 11 on Nothing Phone (1) — spacewar

**Nothing Phone (1)**（`A063` / `spacewar` / Snapdragon 778G+ `SM7325`）で **Windows 11 ARM64 (22H2 & 26H2)** を動作させるためのドキュメント・パッチ仕様・ツール集です。

## 現在の動作状況（2027-01-02）

**Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）** の双方で実機検証済みです。

| 項目 | 状態 | 概要 |
|---|---|---|
| **起動・UEFI** | 動作 | 単体 U-Boot（[手順](docs/uboot-multiboot.ja.md)）、8 コア [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) `v38 RELEASE` UEFI、[Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) テーブル。 |
| **UFS 防御** | 動作 | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)、UEFI `UfsGuardDxe`、OS TRIM 無効化による 3 層書き込み・UNMAP 保護。 |
| **表示・GPU** | 動作 | [Akatsuki](https://github.com/frost-1256/akatsuki)：60/90/120 Hz OLED、D3D11、標準 D3D12 FL 12.0、Vulkan 1.3、輝度調整、スリープ復帰。 |
| **バス・タッチ** | 動作 | [spacewar-qup](https://github.com/frost-1256/spacewar-qup)（I2C/UART/GPI/SPI）と [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) 10 点タッチ（ダブルタップ復帰対応）。 |
| **音声・VoLTE** | 動作 | [spacewar-audio](https://github.com/frost-1256/spacewar-audio)：ステレオスピーカー、上部受話口、内蔵デュアルマイク、Q6Voice VoLTE 通話音声。 |
| **Glyph・振動** | 動作 | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) 15 ゾーン `LampArray` LED と [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) PM8350B LRA 振動。 |
| **センサー・GPS・NFC** | 動作 | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)（自動回転・照度・近接）、[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) GPS、[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc)（Proximity / PC/SC）。 |
| **電源・USB-C・無線** | 動作 | [spacewar-port](https://github.com/frost-1256/spacewar-port)（電池・Qi・逆充電・充電上限・USB-C OTG）、Wi-Fi、Bluetooth、物理ボタン。 |
| **カメラ・フラッシュ** | 動作 | [spacewar-camera](https://github.com/frost-1256/spacewar-camera)：3 眼ネイティブ AVStream（50 MP / 16 MP / 4K30 / 1080p60 / 120fps）、AF、LED フラッシュ。 |
| **指紋認証** | 動作 | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)：Windows Hello 画面内光学式指紋の登録・UAC・ロック画面解除。 |
| **携帯通信・電話・SMS** | 動作 | [spacewar-modem](https://github.com/frost-1256/spacewar-modem)、[spacewar-phone](https://github.com/frost-1256/spacewar-phone)、[spacewar-messages](https://github.com/frost-1256/spacewar-messages)：4G/5G 通信と Dual-SIM VoLTE 通話・SMS。 |
| **NPU・動画 (CDSP/VPU)** | 動作 | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) MCDM NPU（タスクマネージャー・QNN 対応）と [spacewar-venus](https://github.com/frost-1256/spacewar-venus) H.264/HEVC/VP9 HW デコード＆エンコード。 |
| **管理アプリ・PC ツール** | 動作 | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) 端末統合管理・診断アプリと [woa-toolbox](https://github.com/frost-1256/woa-toolbox) PC 側修復・復旧スイート。 |
| **未対応・検証待ち** | — | S4 休止状態（OFF 維持）；USB-C アナログヘッドセット、DirectML NPU UMD、周辺 OSS ドライバ（GPIO/Batt/Thermal/BT/UCSI）実機検証。 |

Android デュアルブート向け関連ツール：[spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android)（LineageOS 24.0 + KernelSU 用 `EpiGlyphStudio` 移植版）。

## ドキュメント一覧

| 文書 | 内容 |
|---|---|
| [STATUS.ja.md](STATUS.ja.md) | サブシステム別の詳細な動作状況と運用基準 |
| [docs/install.ja.md](docs/install.ja.md) | 導入・テスト署名・初回起動手順 |
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | 単体 U-Boot デュアルブート構築・復旧手順 |
| [docs/subsystems.ja.md](docs/subsystems.ja.md) | サブシステム別の技術メモ |
| [docs/specs/README.ja.md](docs/specs/README.ja.md) | SM7325 / `spacewar` ハードウェア＆プロトコル仕様書 |
| [docs/known-issues.ja.md](docs/known-issues.ja.md) | 既知の不具合・安全上の注意点・過去クラッシュ原因と復旧手順 |
| [docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md) | オープンソースドライバ化ロードマップ |
| [docs/display-investigation.ja.md](docs/display-investigation.ja.md) | 旧公式 `qcdxkm7325` 表示調査アーカイブ |
| [patches/README.ja.md](patches/README.ja.md) | バイナリパッチ仕様と適用ツール |
| [tools/README.ja.md](tools/README.ja.md) | 再インストールキット（`spacewar-kit/`）・補助スクリプト・`DscProbe` |
| [AGENTS.ja.md](AGENTS.ja.md) | 開発者・AI エージェント向けルール |

## 収録範囲と注意事項

- **収録対象：** ドキュメント、パッチ仕様（[patches.json](patches/patches.json)）、パッチ適用スクリプト、`DscProbe` ソース、運用スクリプト。
- **非収録：** Qualcomm バイナリ、ファームウェア、Windows イメージ、ログ、ダンプ、証明書・秘密鍵、個人識別情報。
- **警告：** ブートローダアンロックが必要な実験的移植です。パーティション変更前に必ずバックアップを取り、起動時は旧公式 `qcdxkm7325` と `AMSS`（`QCOM0A1C`）の無効化（`ConfigFlags=1`）を維持し、生の UFS LUN 5 EFS パーティションへは絶対に書き込まないでください（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。
