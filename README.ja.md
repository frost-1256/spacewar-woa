[English](README.md) | 日本語

# Nothing Phone (1) で Windows 11 — spacewar

**Nothing Phone (1)**（`A063` / `spacewar` / Snapdragon 778G `SM7325`）で **Windows 11 ARM64 (22H2)** を動かすためのドキュメント・パッチ仕様・補助ツール集です。

## 現状まとめ（2026-12-27）

| 項目 | 状態 | 概要 |
|---|---|---|
| **デュアルブート** | 動作 | 単体 **Das U-Boot** メニューから Android（LineageOS 24.0）と Windows 11 を起動（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 動作 | 全 8 コア稼働、Silicium BGRT ロゴ付きサイレント UEFI 起動 |
| **表示・GPU** | 動作 | OSS **[Akatsuki](https://github.com/frost-1256/akatsuki)** ドライバ：60/90/120 Hz DWM、D3D11、Vulkan 1.3（Turnip）、輝度調整、OLED 消灯復帰 |
| **タッチ** | 動作 | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)** ハードウェア SPI＋IRQ、画面連動スリープ復帰 |
| **オーディオ** | 動作 / 開発中 | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**：ステレオスピーカー＋内蔵マイク（`AMIC5`）同時フルデュプレックス。モノラル／複数マイク調整中 |
| **バッテリー** | 動作 | 残量 %・電圧・充電状態を自動表示 |
| **通信・I/O** | 動作 | Wi-Fi（[spacewar-kit](tools/spacewar-kit/README.ja.md)）、Bluetooth（音声含む）、USB ガジェット、ボタン、UFS |
| **未動作** | — | 表示の深い待機、USB-C アナログヘッドセット、USB ホスト / PD、携帯モデム、カメラ、センサー、GNSS、NFC。**指紋認証は対象外** |

## ドキュメント

| 文書 | 内容 |
|---|---|
| [STATUS.ja.md](STATUS.ja.md) | サブシステム別の動作状況と運用基準 |
| [docs/install.ja.md](docs/install.ja.md) | 導入手順、署名、初回起動 |
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | 単体 U-Boot デュアルブートの導入と復旧 |
| [docs/subsystems.ja.md](docs/subsystems.ja.md) | サブシステム別の技術メモ |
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

## 範囲と注意

- **含むもの**：ドキュメント、パッチ仕様（[patches.json](patches/patches.json)）、適用スクリプト、`DscProbe` ソース、補助スクリプト。
- **含まないもの**：Qualcomm バイナリ、ファームウェア、Windows イメージ、ログ、ダンプ、証明書、秘密鍵。
- **注意**：ブートローダアンロックが必要な実験的移植です。再パーティション前にバックアップを取り、旧公式 `qcdxkm7325` はブート時無効（`ConfigFlags=1`）を維持してください（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。
