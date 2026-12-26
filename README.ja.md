[English](README.md) | 日本語


# Nothing Phone (1) で Windows 11 — spacewar

Nothing Phone (1)（型番 **A063**、コードネーム **spacewar**、Snapdragon 778G / **SM7325**）で、作者の Project Silicium フォークを使って Windows 11 ARM64 **22H2** を動かすための公開ドキュメント。

**2026-12-26 時点の状況：** UEFI（`frost-1256/Mu-Silicium` **`main`**、`200bed8` 取り込み済み）を `fastboot boot` で読み込む構成で、**8 コア全開**で Windows 11 22H2 が安定動作する。長年の持病だったプロセッサ間ランデブー凍結（**BugCheck 0x101**）は、UEFI の GICv3 IRM スタブ（`ErrataPatchesLib/ShellCode.h`）による `w21` 破壊（`DAIF.I` リーク）と特定し**根治済み**（`numproc=4` 制限不要）。表示と GPU は、ノイズの出た公式 `qcdxkm7325` に代わり 100% オープンソースの WDDM 2.2 ドライバ **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)**（`v20.0.2.182`、`Epinephrine Adreno 642L`）＋ **`epiumd_vk.dll`（`dxbc-spirv`）** ＋ **Mesa Turnip Vulkan 1.3** が稼働し、**コールドブートからの 60 Hz フル GPU DWM デスクトップ合成**（3 アプリ同時負荷 57.1 flips/s、p99 < 4 ms、エラー・BSOD 0）、独立 Vulkan 1.3 + Win32 WSI（194.9 FPS）、DXVK v3.2.1（88.2 FPS）まで実機達成している。タッチ、通常速度の Wi-Fi、Bluetooth、USB ガジェット、充電、ボタン、UFS ストレージが動作。再インストール時の Wi-Fi／レジストリ再現ツールとして **[tools/spacewar-kit/](tools/spacewar-kit/README.ja.md)** を提供している。音声、バッテリー残量など未動作の機能も残る。

## 読む順序

| 文書 | 内容 |
|---|---|
| [AGENTS.ja.md](AGENTS.ja.md) | AIエージェント向け：現状の正解、閉じた線、開いている問題、不変条件と安全ルール |
| [STATUS.ja.md](STATUS.ja.md) | サブシステム別の動作状況と基準構成の限界 |
| [docs/install.ja.md](docs/install.ja.md) | 前提条件、イメージ展開、署名、パッチ順序、安全な初回起動 |
| [docs/known-issues.ja.md](docs/known-issues.ja.md) | フリーズの機構、ConfigFlags の罠、ADSP の開始順序と復旧 |
| [docs/display-investigation.ja.md](docs/display-investigation.ja.md) | 証拠、レジスタ比較、除外済みの線と今後の実験 |
| [docs/subsystems.ja.md](docs/subsystems.ja.md) | タッチ、Wi-Fi、Bluetooth、ADSP、バッテリー、USB の詳細 |
| [patches/README.ja.md](patches/README.ja.md) | 検証済みパッチ表、累積変種、パッケージの変更 |
| [tools/README.ja.md](tools/README.ja.md) | **再インストール自動化・診断ツール（`spacewar-kit/`）**と電話側補助スクリプト |
| [tools/dscprobe/README.ja.md](tools/dscprobe/README.ja.md) | 読み取り専用表示プローブのソース、ビルド、採取手順 |
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | **PLANNED**：フル U-Boot 移植による端末単体マルチブート計画（Windows / Android / Linux） |

各文書には全文に対応する英語版があり、冒頭から切り替えられる。調査文書では **PROVEN（確定）**、**EXCLUDED（除外）**、**INFERENCE（推論）**、**OPEN（未確定）**、**PLANNED（計画）**を区別する。ドライバの開始成功だけでは、正しい画素の出力やプラットフォームの安定性は保証されない。

## このリポジトリの範囲

含むものは、文書、機械可読のバイナリパッチ仕様、ハッシュ照合付き適用スクリプト、DscProbe のソースとビルド補助、小規模な電話側スクリプト。

含まないものは、Qualcomm ドライバの原本・パッチ済みバイナリ、ファームウェア一式、Windows イメージ、プローブの生成結果、署名証明書、秘密鍵。ドライバパックと OS は別途入手し、成果物は各自でビルド・署名する。適用可否を決めるのはファイル名や「SM7325 パック」という呼び名ではなく、[patches.json](patches/patches.json) の原本ハッシュ。ビルド成果物、ログ、バックアップはリポジトリ外で管理し、既存の ignore 保護も維持する。

## 関連プロジェクトと役割

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium)：この端末で使う UEFI フォーク。現在の基準は **`main`**（BugCheck 0x101 根治 `200bed8` ＋ DSDT `v34b-akat` 同梱）。
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI)：ACPI のボード記述（**`main`**：`v34b-akat` — Bluetooth 修正 v21、WPSS→SSDD `_DEP` v32、Akatsuki 用 `AKAT0001` ＋ `MMU1` 非表示）。
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)：GPIO mux 自動復元を備えた FocalTech FT3680 タッチドライバ。
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki)：100% オープンソースの Windows ARM64 向け Adreno 642L 表示・WDDM 2.2 GPU ドライバ（**Epinephrine** ＋ `epiumd_vk` ＋ Mesa Turnip バックエンド）。公式 `qcdxkm7325` の代替として 60 Hz フル GPU DWM 合成・Direct3D 11・Vulkan 1.3 を実現。ロードマップと設計は [docs/ROADMAP.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ROADMAP.md)・[docs/ARCHITECTURE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ARCHITECTURE.md) を参照。

ACPI 修正、別リポジトリのタッチドライバ、ドライバパックのバイナリパッチはそれぞれ別の層にある。パッチ JSON の適用だけではボード全体の構成を再現できない。

## 実験端末としての注意

再パーティション前にデータとパーティション配置をバックアップする。ブートローダのアンロックと復旧経路の確保が必要な実験的移植であり、フリーズすると fastboot／EDL での復旧が必要になる場合や、ダンプが残らない場合がある。UEFI を RAM 起動しても、その前に行ったパーティション変更が元に戻るわけではない。導入ガイドは現在の `fastboot boot` 構成を対象とし、UEFI のフラッシュや Android のブート情報の消去は指示しない。

旧公式ドライバ **`VEN_QCOM&DEV_0A36`（`qcdxkm7325`）** はブート時無効（`ConfigFlags=1`）を維持する。歴史的検証のため旧公式 GPU を手動有効化した場合は、終了後に無効化して再起動前に `ConfigFlags=1` を確認すること（[復旧手順](docs/known-issues.ja.md)）。現行のオープンソース **Akatsuki / Epinephrine** ドライバは別ノード `ACPI\AKAT0001` にバインドし、独自の 2 ストライク自動表示専用降格機構を持つ。

## 将来の構想 — 未着手

フル **Das U-Boot** 移植による端末単体の Android／Windows／Linux マルチブート（[docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md)、**PLANNED**）、adb 風の開発ワークフロー（Windows OpenSSH Server・USB RNDIS/NCM 単一ケーブル接続・安全な fastboot 再起動）、22H2 安定後の Windows 大型バージョン対応、その他サブシステムのオープンソース化は将来の構想。現時点の対応済み導入経路でも、提供を約束した成果物でもない。
