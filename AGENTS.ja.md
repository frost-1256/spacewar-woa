[English](AGENTS.md) | 日本語

# AGENTS.ja.md — spacewar-woa 作業ガイド

本リポジトリに関わる開発者および AI エージェント向けのルール集です。関連リポジトリ一覧とサブシステム別の現行動作状況は [README.ja.md](README.ja.md) および [STATUS.ja.md](STATUS.ja.md)、既知の不具合・安全上の注意点・復旧手順は [docs/known-issues.ja.md](docs/known-issues.ja.md) を参照してください。

## 対象範囲と除外物

- **収録対象：** **Nothing Phone (1)**（`A063` / `spacewar` / `SM7325`）上の **Windows 11 ARM64（22H2 `22621.4317` ＆ 26H2 `26300.10253`）** 向けドキュメント、ハッシュ検証済みバイナリパッチ仕様（[patches/patches.json](patches/patches.json)）、パッチ適用スクリプト、`DscProbe` ソース、運用スクリプト。
- **非収録：** ドライババイナリ、ファームウェア、Windows イメージ、証明書、秘密鍵、ログ、クラッシュダンプ、個人・端末識別情報。UEFI・ACPI・各ドライバ・アプリのソースコードは [README.ja.md](README.ja.md) に記載の関連リポジトリに配置されています。

## 主要ベースライン不変条件（2027-01-02）

- **起動・UEFI：** 単体 Das U-Boot（`boot_<slot>`）から `Mu-Silicium v38 RELEASE`（全 8 コア、22H2/26H2 KEP、BGRT、`UfsGuardDxe` `fPowerOnWPEn=1`）＋ DSDT `v36` を介して Android（LineageOS 24.0）と Windows 11 22H2 ＆ 26H2 をデュアルブート。`u-boot-spacewar.img` の `os_version` は導入済み Android `boot.img` と一致させること（`17.0.0 / 2026-10` では `0x220001AA`）。
- **表示・GPU：** 現行グラフィックスドライバはオープンソースの **Akatsuki / Epinephrine**（`ACPI\AKAT0001`、`v20.0.2.211`）。旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）は起動時無効（`ConfigFlags=1`）を維持し、動作中と記載しない。
- **除外・無効化する純正コンポーネント：** 純正 QUPv3 ドライバ（`qci2c` / `qcuart` / `qcgpi` / `qcspi`）は `spacewar-qup` で置換済み（`qci2c7325` は削除または `Start=4` 維持）。`qcadcm7325` は未導入、`HalExtQCWdogTimer`（`VEN_QCOM&DEV_100B`）は除外、`AMSS`（`ACPI\QCOM0A1C`）は起動時 `ConfigFlags=1` を維持。
- **Wi-Fi ファームウェア：** `sarv2-allow` と Nothing Phone (1) 純正署名 `wpss.mbn`（`WlanFWVer=00228`）を組み合わせ、汎用 Kodiak `00816` ファームウェアを混入させない。

## 根拠ラベル規則

5 つのラベルを厳密に使い分ける：**PROVEN**・**EXCLUDED**・**INFERENCE**・**OPEN**・**PLANNED**（`docs/specs/` では **STATIC** も併用）。

- 仮説（例：`URS0` `_DEP`）を **PROVEN**（実証済み）に格上げしない。
- 根拠の段階を混同しない（ドライバ起動 ≠ モード設定 ≠ レジスタ一致 ≠ 正常出力）。
- 読み取りスナップショットをワイヤートレース扱いしない。計測値には OS ビルドと日付を添える。

## クローズ済み調査（再調査しない）

- 旧公式 `qcdxkm7325` の表示ノイズに関するレジスタ設定監査は完了・終了済み（[docs/display-investigation.ja.md](docs/display-investigation.ja.md)）。
- 過去の `0x101`（UEFI GICv3 IRM スタブ）および ADSP/WPSS `0x0A`（DSDT `_DEP`）クラッシュは解決済み（[docs/known-issues.ja.md](docs/known-issues.ja.md)）。

## 安全・プライバシ規則

- `patches/patches.json` やパッチ表を文章から手編集しない。必ず実バイナリを再差分し `apply_patches.py` で検証する。
- **ファイルオフセット**・**RVA**・**物理 MMIO アドレス**を混同しない。
- バイナリ・証明書・鍵・イメージ・ログ・ダンプ・個人情報（IP・ホスト名・シリアル・IMEI/ICCID/IMSI/MSISDN・個人 APN/パス・アカウント）をコミットしない。
- 英語版と日本語版は冒頭の言語切替リンク・スナップショット日付・内容を同期させる。
- **モデム／EFS 安全：** 生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には**絶対に直接書き込まない**（CoW のみ）。
- **電源／MMIO 安全：** 休止状態 OFF（`HibernateEnabled=0`・バッテリ切れ＝シャットダウン）を維持し、バッテリーシェアと USB-PD 充電またはフラッシュを同時稼働させない。未給電ブロックや `GCC` `VOTE2`（`0x00152008`）へ MMIO 書き込みを行わない。
- **ドライバ保守：** 稼働中の `Epinephrine` DriverStore ファイル置換は USB ガジェット経由のオフライン保守のみ（稼働中ディスプレイへの `devcon update` 禁止）；通常運用時はカーネルデバッグ OFF（`bcdedit /debug off`）を維持。
