[English](README.md) | 日本語


# Nothing Phone (1) で Windows 11 — spacewar

Nothing Phone (1)（型番 **A063**、コードネーム **spacewar**、Snapdragon 778G / **SM7325**）で、作者の Project Silicium フォークを使って Windows 11 ARM64 **22H2** を動かすための公開ドキュメント。

**2026-12-27 時点の状況：** UEFI（`frost-1256/Mu-Silicium` **`main`** ＋実機検証済み **`v36 RELEASE`** サイレント起動＋Silicium ACPI BGRT ロゴ、`200bed8` ＋ DSDT `v36` 取り込み済み）を `fastboot boot` または **常駐済み Das U-Boot 単体マルチブートメニュー**（[docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md)、2.5 秒自動起動 **Android LineageOS 24.0** ＋ **Windows 11 ARM64** / Recovery / Fastboot / USB Serial、`AGGRE1` GDSC 修正・QTEE Keymaster `os_version` 一致・`slot_success` GPT Bit 54 対応済み）から起動する構成で、**8 コア全開**の Windows 11 22H2 が安定動作する。長年の持病だったプロセッサ間ランデブー凍結（**BugCheck 0x101**）は、UEFI の GICv3 IRM スタブ（`ErrataPatchesLib/ShellCode.h`）による `w21` 破壊（`DAIF.I` リーク）と特定し**根治済み**（`numproc=4` 制限不要）。表示と GPU は、ノイズの出た公式 `qcdxkm7325` に代わり 100% オープンソースの WDDM 2.2 ドライバ **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)**（`v20.0.2.194`、`Epinephrine Adreno 642L`）＋ **`epiumd_vk.dll`（`dxbc-spirv`）** ＋ **Mesa Turnip Vulkan 1.3** が稼働し、**OS 全体での 60 / 90 / 120 Hz 動的リフレッシュレート・フル GPU DWM 合成**（`EpiDsiBoost=2` 687 Mbps/lane DSI リンク・実測フレーム転送 `7.59 ms`・120 Hz スリープ復帰確認済み、`VkApps=*`、Edge / UWP / Terminal、ティアリング 0、`0x119`・`0x133` 根治）、**GMU 動的 DVFS（315↔550 MHz）**、**W-5 ハードウェア GPU IRQ 起床**（99.3% が 12 ms 未満）、**3 スロット非同期 UMD パイプライン**、**GPU ライブ温間再起動・TDR 復帰（`W-7a`）**、**診断描画のオフスクリーン化**（温間再起動 ~1.72 秒・チラつき 0）、**OS 標準輝度調整**、**`W-7b-1` 真の 0 nit OLED 画面消灯・電源ボタンスリープ／即復帰**（`spacewar-ft3680 v24.0.0.4` の画面連動スリープ＋225 ms 即復帰と連携）、**2 GB GPU アパーチャ拡張**（単一 512 MB BO・同時 1152 MB ライブ確保検証済み）、および **`epid3dtest` 全 38/38 件 FULL PASS**（`stream_output` 修正）まで実機達成している。**内蔵ステレオスピーカー・WCD9385 内蔵マイク（`AMIC5`）・同時フルデュプレックス音声もリバースエンジニアリングに基づく独自 OSS の Windows PortCls WaveRT ドライバ（`spacewar-audio` / `EpiAudio.sys`）で実機開通**し、非互換の Qualcomm GPR `qcadcm7325` を排して GLINK → Q6APR（`Q6Core`/`Q6AFE`/`Q6ASM`/`Q6ADM`）→ デュアル **TFA9873** スピーカー（`PRIMARY_MI2S_RX` SD1・純整数 3 段動的スピーカー保護 DSP 5.6 μs/period）および **WCD9385** SoundWire TX 録音（`TX_CDC_DMA_TX_3`、`ROOT\EPIAUDIO` により DSDT 無変更で導入可、`v1.1.0.1` モノラル `PlanFrames`/`micscan` 更新はビルド済み・実機確認待ち）を実現した。**バッテリー残量・充電状態表示もコールドブートから自動動作**する（DSDT `v35+` の `ADSP._DEP` で起動時 `0x0A` を根治し、Nothing 純正 `modem.img` から再結合した `spacewar_adsp.mbn` ＋ `battmgr.jsn` ＋ `{PIL_TZ, GLINK}` 構成で `Win32_Battery` / タスクバー残量を表示）。タッチ、内蔵ステレオスピーカー＆マイク（`AMIC5`）、輝度調整、120 Hz OLED スリープ復帰、通常速度の Wi-Fi、Bluetooth、USB ガジェット、充電・バッテリー残量、ボタン、UFS ストレージが動作。再インストール時の Wi-Fi／レジストリ再現ツールとして **[tools/spacewar-kit/](tools/spacewar-kit/README.ja.md)** を提供している。MDSS GDSC 完全遮断の深い待機（`W-7b-2`）、USB-C アナログヘッドセット、モデム等の未動作機能が残る。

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
| [docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md) | **実機検証・常駐済み**：フル U-Boot 移植による端末単体マルチブート（Android / Windows 11 / Recovery / USB ライブブート） |
| [docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md) | **全体計画**：SM7325 上のプロプラドライバを可能な限りすべて 100% OSS で書き直す Akatsuki 流の独自実装設計図 |

各文書には全文に対応する英語版があり、冒頭から切り替えられる。調査文書では **PROVEN（確定）**、**EXCLUDED（除外）**、**INFERENCE（推論）**、**OPEN（未確定）**、**PLANNED（計画）**を区別する。ドライバの開始成功だけでは、正しい画素の出力やプラットフォームの安定性は保証されない。

## このリポジトリの範囲

含むものは、文書、機械可読のバイナリパッチ仕様、ハッシュ照合付き適用スクリプト、DscProbe のソースとビルド補助、小規模な電話側スクリプト。

含まないものは、Qualcomm ドライバの原本・パッチ済みバイナリ、ファームウェア一式、Windows イメージ、プローブの生成結果、署名証明書、秘密鍵。ドライバパックと OS は別途入手し、成果物は各自でビルド・署名する。適用可否を決めるのはファイル名や「SM7325 パック」という呼び名ではなく、[patches.json](patches/patches.json) の原本ハッシュ。ビルド成果物、ログ、バックアップはリポジトリ外で管理し、既存の ignore 保護も維持する。

## 関連プロジェクトと役割

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium)：この端末で使う UEFI フォーク。現在の基準は **`main`**（BugCheck 0x101 根治 `200bed8` ＋ DSDT `v36` 同梱、および実機検証済みの **`v36 RELEASE`** サイレント起動＋Silicium ACPI BGRT ロゴ）。
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI)：ACPI のボード記述（**`main`**：`v36` — Bluetooth 修正 v21、WPSS→SSDD `_DEP` v32、Akatsuki 用 `AKAT0001` ＋ `MMU1` 非表示 v34b、バッテリー残量用 ADSP `_DEP` v35、旧 `TSCP` / ビットバンギング GPIO 削除 v36）。
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)：**6 MHz QUPv3 ハードウェア SPB SPI（`\_SB.SP14` / `IOCTL_SPB_FULL_DUPLEX`）＋ ハードウェア `GpioInt` 割り込み（GPIO81）**で動作する FocalTech FT3680 タッチドライバ（ビットバンギングは自動フォールバックのみ残存）。
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio)：リバースエンジニアリングに基づく独自 OSS の Windows ARM64 **PortCls WaveRT** オーディオドライバ（`EpiAudio.sys`）。GLINK（`apr_audio_svc`）→ Q6APR（`Q6Core`/`Q6AFE`/`Q6ASM`/`Q6ADM`）→ デュアル **TFA9873** ステレオスピーカー（`PRIMARY_MI2S_RX` SD1・純整数 3 段動的スピーカー保護 DSP）に加え、**WCD9385** 内蔵マイク（`AMIC5`）と同時フルデュプレックス再生／録音に対応（`v1.1.0.0` 実機検証済み、`v1.1.0.1` モノラル／`micscan` 実機確認待ち）。
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki)：100% オープンソースの Windows ARM64 向け Adreno 642L 表示・WDDM 2.2 GPU ドライバ（**Epinephrine** `v20.0.2.194` ＋ `epiumd_vk` ＋ Mesa Turnip バックエンド）。公式 `qcdxkm7325` の代替として 60/90/120 Hz フル GPU DWM 合成・Direct3D 11・Vulkan 1.3 を実現。ロードマップと設計は [docs/ROADMAP.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ROADMAP.md)・[docs/ARCHITECTURE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ARCHITECTURE.md) を参照。

ACPI 修正、別リポジトリのタッチドライバ、ドライバパックのバイナリパッチはそれぞれ別の層にある。パッチ JSON の適用だけではボード全体の構成を再現できない。

## 実験端末としての注意

再パーティション前にデータとパーティション配置をバックアップする。ブートローダのアンロックと復旧経路の確保が必要な実験的移植であり、フリーズすると fastboot／EDL での復旧が必要になる場合や、ダンプが残らない場合がある。UEFI を RAM 起動しても、その前に行ったパーティション変更が元に戻るわけではない。導入ガイドは現在の `fastboot boot` 構成を対象とし、UEFI のフラッシュや Android のブート情報の消去は指示しない。

旧公式ドライバ **`VEN_QCOM&DEV_0A36`（`qcdxkm7325`）** はブート時無効（`ConfigFlags=1`）を維持する。歴史的検証のため旧公式 GPU を手動有効化した場合は、終了後に無効化して再起動前に `ConfigFlags=1` を確認すること（[復旧手順](docs/known-issues.ja.md)）。現行のオープンソース **Akatsuki / Epinephrine** ドライバは別ノード `ACPI\AKAT0001` にバインドし、独自の 2 ストライク自動表示専用降格機構を持つ。

## 長期構想 — Akatsuki 流の完全オープンソース独自スタック（`PLANNED`）

進行中の Akatsuki Phase 4〜5（`W-7b-2` 深い待機、FL 11_1＋Sparse VMA、Vulkan WSI/ICD＋`vkd3d-proton`、ネイティブ WDDM D3D12 UMD）および U-Boot からの postmarketOS / メインライン Linux 起動に加え、長期目標として **Qualcomm プロプラ系 Windows ドライバを可能な限りすべてリバースエンジニアリングに基づく独自の OSS 実装で書き直す**（依存関係順の全体設計図：**[docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md)**）：

- **携帯モデム ＋ IMS / VoLTE（`PLANNED`）**：Qualcomm プロプラスタック依存を排し、GLINK / QRTR / QMI / IPA / MBIM から IMS / **VoLTE 通話**までカバーする完全オープンソースのモデムスタックを Windows ARM64 上に構築する。
- **その他超高難易度プロプラスタック群（`PLANNED`）**：同じく完全解析・オープンソース化の対象として、**内蔵マイク（WCD938x SoundWire）＆ USB-C アナログヘッドセット**（`spacewar-audio` 拡張）、**PMIC Glink バッテリー残量＆USB-PD / UCSI**、**SLPI/ADSP センサー**、**カメラパイプライン**、**GNSS**、**NFC** を位置づける。
- **対象外（技術的に不可）**：**指紋認証**（光学センサー＋TrustZone / TEE 生体認証境界のため Windows 側での再現は不可）。
- **開発基盤（`PLANNED`）**：adb 風の開発ワークフロー（Windows OpenSSH Server・USB RNDIS/NCM 単一ケーブル接続）、22H2 安定後の Windows 大型バージョン対応。

上記 `PLANNED` 項目はいずれも現時点の対応済み導入経路や提供を約束する成果物ではない。
