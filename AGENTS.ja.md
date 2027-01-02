[English](AGENTS.md) | 日本語

# AGENTS.ja.md — spacewar-woa 作業ガイド

本リポジトリに関わる開発者および AI エージェント向けの簡潔なルール集です。現行の動作状況は [STATUS.ja.md](STATUS.ja.md)、既知の不具合・安全上の注意点・復旧手順は [docs/known-issues.ja.md](docs/known-issues.ja.md) を参照してください。

## 対象範囲

**Nothing Phone (1)**（`spacewar` / `SM7325`）上の **Windows 11 ARM64 (22H2 & 26H2)** 向けドキュメント、ハッシュ検証済みバイナリパッチ仕様（`patches/patches.json`）、パッチ適用スクリプト、`DscProbe` ソース、端末運用スクリプト。

ドライババイナリ、ファームウェア、証明書／秘密鍵、ログ、ダンプ、Windows イメージ、個人識別情報は**一切含みません**。各層のドライバ実装は `frost-1256/{Mu-Silicium,Silicium-ACPI,akatsuki,spacewar-qup,spacewar-ft3680,spacewar-audio,spacewar-glyph,spacewar-sensors,spacewar-gnss,spacewar-nfc,spacewar-cdsp,spacewar-venus,spacewar-haptics,spacewar-port,spacewar-camera,spacewar-fingerprint,spacewar-modem,spacewar-phone,spacewar-messages,spacewar-ufs-guard,spacewar-manager,woa-toolbox}` に配置されています。

## 現行ベースライン（2027-01-02）

- **起動：** 単体 Das U-Boot（`boot_<slot>`）から Android（LineageOS 24.0）と Windows 11 **22H2（`22621.4317`）＆ 26H2（`26300.10253`）**（全 8 コア、`Mu-Silicium` `v38 RELEASE` `a8ca635` BGRT ＋ `UfsGuardDxe` `fPowerOnWPEn=1` ＋ 26H2/22H2 KEP ＋ DSDT `v36`）を起動。`u-boot-spacewar.img` の `os_version` は導入済み Android `boot.img` と完全一致させる（`17.0.0 / 2026-10` では `0x220001AA`）。
- **表示・GPU：** 独自 OSS **Akatsuki / Epinephrine**（`ACPI\AKAT0001`、`v20.0.2.211`＋D3D11/D3D12 FL 12.0＋Vulkan 1.3＋D3D11VA、60/90/120 Hz）。旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）は起動時無効（`ConfigFlags=1`）を維持し、動作中と記載しない。
- **周辺・通信：** 独自 OSS QUPv3 バス（`spacewar-qup`、純正 `qci2c`/`qcuart`/`qcgpi`/`qcspi` を完全置換）、ハードウェア `EpiSpi`＋IRQ タッチ（`spacewar-ft3680`）、ステレオスピーカー＋上部受話口＋`AMIC3`/`AMIC5` マイク＋CVD 2.4 Q6Voice（`spacewar-audio`）、コールドブート ADSP バッテリー＋`EpiPmicGlink`/`EpiPort`（`spacewar-port`）、Glyph・センサー・GNSS・NFC・ハプティクス、Hexagon CDSP/NPU（`spacewar-cdsp`、`NpuCancelCommand` 対応 `EpiNpu` MCDM）、Venus VPU デコード／エンコード（`spacewar-venus`）、3眼カメラ＋フラッシュ（`spacewar-camera`）、Windows Hello 指紋認証（`spacewar-fingerprint`）、4G LTE/5G NR/DSDV VoLTE/SMS 携帯モデム＆電話・SMS アプリ（`spacewar-modem`/`spacewar-phone`/`spacewar-messages`）、UFS 3層防御（`spacewar-ufs-guard`）、Wi-Fi（`sarv2-allow`＋Nothing 純正 `wpss.mbn` `WlanFWVer=00228`）、Bluetooth。`qcadcm7325` は未導入、`HalExtQCWdogTimer`（`VEN_QCOM&DEV_100B`）は除外、`qci2c7325` は削除済／無効（`Start=4`）を維持。

## 根拠ラベル規則

5 つのラベルを厳密に使い分ける：**PROVEN**・**EXCLUDED**・**INFERENCE**・**OPEN**・**PLANNED**（`docs/specs/` では **STATIC** も併用）。

- 仮説（例：URS0 `_DEP`）を事実（PROVEN）に格上げしない。
- 根拠の種類を混同しない（ドライバ起動 ≠ モード設定 ≠ レジスタ一致 ≠ 正常出力）。
- 読み取りスナップショットをワイヤートレース扱いしない。計測値にはビルドと日付を添える。

## クローズ済み調査（再調査しない）

- 旧公式 `qcdxkm7325` の表示ノイズに関するレジスタ設定監査は完了・終了済み（`docs/display-investigation.ja.md`）。
- 過去の `0x101`（UEFI IRM スタブ）および ADSP/WPSS `0x0A`（DSDT `_DEP`）クラッシュは解決済み（詳細は `docs/known-issues.ja.md`）。

## 不変条件とハードウェア安全規則

- `patches/patches.json` やパッチ表を文章から手編集しない。必ず実バイナリを再差分し `apply_patches.py` で検証する。
- **ファイルオフセット**・**RVA**・**物理 MMIO アドレス**を混同しない。
- バイナリ・証明書・鍵・イメージ・ログ・ダンプ・個人情報（IP・ホスト名・シリアル・IMEI/ICCID/IMSI/MSISDN・個人 APN/パス・アカウント）をコミットしない。
- 英語版と日本語版は冒頭の言語切替リンク・日付・内容を同期させる。
- **モデム／EFS 安全：** 起動時は `AMSS`（`ACPI\QCOM0A1C`）の `ConfigFlags=1` を維持し、生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には**絶対に書き込まない**（CoW のみ）。
- **電源／PMIC 安全：** 休止状態 OFF（`HibernateEnabled=0`・バッテリ切れ＝シャットダウン）を維持し、バッテリーシェアと USB-PD 充電／フラッシュを同時稼働させない。未給電ブロックや `GCC` `VOTE2`（`0x00152008`）へ MMIO 書き込みを行わない。
- DriverStore ファイルの置換は USB ガジェット経由のオフライン保守のみ（稼働中 `Epinephrine` への `devcon update` は禁止）；カーネルデバッグは OFF（`bcdedit /debug off`）を維持。
