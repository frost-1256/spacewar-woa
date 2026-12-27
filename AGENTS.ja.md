[English](AGENTS.md) | 日本語

# AGENTS.md — spacewar-woa の歩き方

本リポジトリを扱う開発者・AI エージェント向けの簡潔なガイドです。現在の動作状況は [STATUS.ja.md](STATUS.ja.md)、過去のクラッシュ原因は [docs/known-issues.ja.md](docs/known-issues.ja.md) を参照してください。

## 範囲

**Nothing Phone (1)**（`spacewar` / `SM7325`）で **Windows 11 ARM64 (22H2)** を動かすためのドキュメント、ハッシュ検証済みパッチ仕様（`patches/patches.json`）、適用スクリプト、`DscProbe` ソース、補助スクリプトを収録。

ドライババイナリ、ファームウェア、証明書／鍵、ログ、ダンプ、Windows イメージは**含まない**。他層は `frost-1256/{Mu-Silicium,Silicium-ACPI,akatsuki,spacewar-audio,spacewar-ft3680}` で管理。

## 現行構成の前提（2026-12-27）

- **起動：** 単体 Das U-Boot（`boot_<slot>`）から Android（LineageOS 24.0）と Windows 11（全 8 コア、`Mu-Silicium` `v36 RELEASE` BGRT ＋ DSDT `v36`）を起動。`u-boot-spacewar.img` の `os_version` は導入済み Android `boot.img` と一致させる（`17.0.0 / 2026-10` は `0x220001AA`）。
- **表示・GPU：** OSS の **Akatsuki / Epinephrine**（`ACPI\AKAT0001`、60/90/120 Hz）。旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）はブート時無効（`ConfigFlags=1`）を維持し、動作すると書いてはならない。
- **周辺機能：** ハードウェア SPI＋IRQ タッチ（`spacewar-ft3680`）、独自 OSS スピーカー＋`AMIC5` マイク（`spacewar-audio`）、コールドブート ADSP バッテリー（DSDT `v35+`）、Wi-Fi、Bluetooth。`qci2c7325` は無効（`Start=4`）、`qcadcm7325` は未ロードを維持。

## 証拠の規律

5 ラベル（**PROVEN / EXCLUDED / INFERENCE / OPEN / PLANNED**）を維持する。

- 仮説（例：URS0 の `_DEP`）を確定事項に格上げしない。
- 証拠の種類を混ぜない（ドライバ開始 ≠ モード設定 ≠ レジスタ一致 ≠ 正常描画）。
- 読み取り専用スナップショットはワイヤトレースではない。実測にはビルドと日付を添える。

## 閉じた線（蒸し返さない）

- 旧公式 `qcdxkm7325` のノイズ原因としてのレジスタ監査は完了済み（`docs/display-investigation.ja.md`）：PPS／エンコーダ、CTRL2、パケタイザ定数、アクティブ DSC 書込み、`CMN_MAIN_CNF`、`DF_CTRL`、1:1:1:1 トポロジ、`CONFIG2`/`STREAM0_TOTAL`、HS タイマ、1 スライス/パケット（`v25`）、PCFG 挿入 `DT=0x07`（`v26`/`v27`）、「Windows は DSI エラーを読まない」。
- 過去の `0x101`（UEFI IRM スタブ）および ADSP `0x0A`（DSDT `_DEP`）は解消済み（詳細は `docs/known-issues.ja.md`）。

## 不変条件・安全ルール

- `patches/patches.json` やパッチ表を文章から手書き編集しない（実バイナリ再差分＋`apply_patches.py` 検証が必須）。
- **ファイルオフセット**・**RVA**・**物理 MMIO アドレス**を混ぜない。
- バイナリ、証明書、鍵、イメージ、ログ、ダンプ、個人情報・インフラ情報（IP・ホスト名・シリアル・アカウント）をコミットしない。
- 英日ドキュメントを対訳で揃え、先頭の言語切替行と日付を同期する。
- 旧公式 `qcdxkm7325` を試す場合はサインイン画面の短時間のみとし、終了後に無効化して**再起動前に `ConfigFlags=1` を確認**する。
- DriverStore の差し替えは USB ガジェット経由のオフラインのみ。カーネルデバッグは既定オフ（`bcdedit /debug off`）。バッテリー／PMIC-GLink を実行時無効化せず、未クロック MMIO へ書かない。
