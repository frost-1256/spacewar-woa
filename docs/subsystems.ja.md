[English](subsystems.md) | 日本語

# サブシステム別技術メモ

スナップショット：**2026-12-30** — Nothing Phone (1) `A063` / `SM7325`、Windows 11 ARM64 22H2。全体一覧は [STATUS.ja.md](../STATUS.ja.md)、レジスタ／プロトコル詳細は [specs/README.ja.md](specs/README.ja.md)、既知の不具合と復旧手順は [known-issues.ja.md](known-issues.ja.md) を参照してください。

## 1. QUPv3 GENI バス（`spacewar-qup`、`PROVEN`）

- **構成：** [spacewar-qup](https://github.com/frost-1256/spacewar-qup)（`EpiI2c v1.0.0.7`、`EpiI2cSpb v1.0.0.5`、`EpiUart v1.0.0.9`、`EpiGpi v1.0.0.5`、`EpiSpi v1.0.0.6`）。
- **対象範囲：** 純正 `qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` を全 3 バスで完全置換・削除（`0.1`/`0.2`/`1.1` I²C＋`qcpep` `AeoB` 経由の `QUP1 SE6` 指紋クロック、`0.5`/`0.7` UART〔Bluetooth `COM2` 含む〕、タッチ用 `1.5` `SP14` 6 MHz GPI-DMA SPI）。
- **安全不変条件：** `GCC` `VOTE2`（`0x00152008`）への書込ゼロ（全バイナリ `PAGE_READONLY`）。クロック・BUSARB は独自 `AeoB`＋KMDF `PoFx`＋`PowerLease` で制御。

## 2. タッチ（`spacewar-ft3680`、`PROVEN`）

- **ドライバ：** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（`v24.0.0.8`）。
- **方式と機能：** 6 MHz ハードウェア SPB SPI（`EpiGpi`＋`EpiSpi` `\_SB.SP14`）＋ハードウェア `GpioInt` IRQ（GPIO81、`PASSIVE_LEVEL`）による 10 点マルチタッチ（`GoodFingers=10/10`・62 B QPC タイムスタンプ HID）、画面連動スリープ復帰（`0xA5=0x03`・約 225 ms）、ダブルタップ復帰（`0x25` 2 連 / `0x24`）、`EpiSensors` 近接ポケット保護。ビットバンギングは退避用のみ維持。
- **HID 制約：** Tip Pressure は追加禁止（Windows シェル `combase.dll` fail-fast クラッシュ）。レポート変更時はタップ・離し・長押しすべて確認する。

## 3. 内蔵オーディオ（`spacewar-audio`、`PROVEN`）

- **純正 `qcadcm7325.sys` が使えない理由：** `qcadcm7325` は **GPR / AudioReach**（`adsp_apps`）を話すが、Nothing 純正 ADSP（`ADSP.HT.5.5-00961-LAHAINA-1`）は **APR**（`apr_audio_svc`）のため。
- **構成（`v1.1.0.2`、`ROOT\EPIAUDIO`）：** `\Device\GLINK`（`apr_audio_svc` Q6APR：`Q6Core`/`Q6AFE`/`Q6ADM`/`Q6ASM`、APPS SMMU CB22 `PA | (1<<32)`）上の独自 PortCls WaveRT ドライバ：
  - **スピーカー：** デュアル **TFA9873**（`0x34` 左/上、`0x35` 右/下、GPIO101 active-HIGH リセット）を 400 kHz ハードウェア `EpiI2c` で駆動し、純整数 3 段動的保護 DSP を搭載。
  - **マイク＆フルデュプレックス：** **WCD9385** SoundWire TX（`0x03230000`・Reset GPIO83）＋Bolero TX マクロで同時再生録音・1ch 排他（4096 フレーム）／共有録音・デュアルマイクステレオ（**`AMIC3`** メイン＋**`AMIC5`** サブ；`AMIC1` は無音）を実機確認済み。USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は PC ビルド済（`v1.2.0.0`）で実機検証待ち。

## 4. ADSP・電源・Qi 無線充電・USB-C（`spacewar-port`、`PROVEN`）

- **コールドブート ADSP：** DSDT `v35+`（`v36`）で `ADSP._DEP` に `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}` を追加し、`QCOM0A1B`（純正再結合 `spacewar_adsp.mbn`＋`battmgr.jsn`、`Interfaces = {PIL_TZ, GLINK}`）をコールドブート起動（`ConfigFlags=0`）可能。*（旧 DSDT `≤ v34b` では無効維持。）*
- **独自 OSS PMIC GLINK ＆ 充電制御：** [spacewar-port](https://github.com/frost-1256/spacewar-port)（`ACPI\QCOM0A8E` の `qcpmicglink7325.sys` を置換する `EpiPmicGlink v1.0.0.1` ＋ `EpiPort v1.0.0.8`）により、純正 ADSP の充電電力符号反転を補正し、27ch TSENS SoC 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（`EpiFlash` とのカーネル間昇圧相互保護付）、実測 VBUS/IBUS、mA 直指定制限（最大 `6547 mA`）、50〜100% 上限、バイパス給電、`UrsCx` USB-C OTG 自動切替を実現。
- **ハードウェア制約：** USB-C は USB 2.0 専用（DP Alt-Mode なし）；休止状態は OFF 維持（`BugCheck 0x124`、[known-issues.ja.md §2](known-issues.ja.md)）；USB-PD 充電器接続前にバッテリーシェアを OFF にすること。

## 5. Wi-Fi ＆ Bluetooth（`PROVEN`）

- **Wi-Fi（`WCN6750`）：** Kodiak パックに対し 2 点が必須：(1) UTF-16LE `qcwlan7325.inf` の `WlanFWVer = "00816"`、(2) **`sarv2-allow`** パッチ（[patches/README.ja.md](../patches/README.ja.md)）による純正 `bdwlan.elf`（SAR v2）許可。[tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で自動化済み。
- **Bluetooth（`BTH0`）：** 独自 OSS `EpiUart`（`COM2`、`QUP0 SE7`）上で稼働。DSDT `v21+` で `BTH0`（および `FTSX3680`）の Serial Bus `RevisionID` を `2→1` にして Code 10 を解消。

## 6. Glyph LED・センサー・ハプティクス（`PROVEN`）

- **Glyph LED（[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`）：** Awinic **AW21018**（`0x20`・400 kHz ハードウェア `EpiI2c`・GPIO18 EN）を 15 ゾーン Windows 11 動的ライティング VHF `LampArray`（`wiring=7`・市販相当 `GlobalCurrent=0xA0`・チャネル別電流上限）として公開。
- **センサー（[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`）：** 独自 FastRPC ファイルサーバー（`EpiSensorRpc`、APPS SMMU CB38）＋UMDF2 `SensorsCx0102`（`EpiSensors`）で `ICM4x6xx` 加速度／ジャイロ、`MMC56x3x` 地磁気、`STK32660` 照度／近接を公開（360° 自動回転＆ポケット誤動作防止）。
- **ハプティクス（[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`）：** SPMI Arbiter v5（`0x50020000`、`HAP_CFG/PTN` EE0 ＋ 読取専用 `HAP_BOOST` EE3）経由の PM8350B 170 Hz LRA。タップ／打鍵振動、音楽キック連動、`Vrms`・ウォッチドッグ保護を搭載。

## 7. カメラ＆フラッシュ（`spacewar-camera`、`PROVEN`）

- **構成：** [spacewar-camera](https://github.com/frost-1256/spacewar-camera)（`EpiFlash v1.0.0.3`＋`EpiCam v1.0.1.0`＋`EpiCamAvs v1.0.0.7`）。Titan CAMCC・CCI0/1・CSIPHY0/2/3・Lite0 CSID/VFE WM0（`qcsmmu7325` `CB19`＋64 KiB 専用ヘッダページ）を独自駆動。
- **機能：** Windows 11 ネイティブ 3眼 AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場出荷 QSC 付、Rear UW `S5KJN1` 50 MP、4K 30fps / 1080p 60fps / 120fps）、`AK7377`/`DW9800W` 3 段階 AF、無発振 AE/AWB、PM8350C フラッシュ＆トーチ（LED 0 ch 0+3、`EpiPort` 逆充電昇圧相互保護付）。`EpiCam` と `EpiCamAvs` は同時起動禁止；静止画撮影の緑変は `OPEN`。

## 8. 画面内指紋認証 / Windows Hello（`spacewar-fingerprint`、`PROVEN`）

- **構成：** [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)（`SpacewarFpWbdi v1.0.0.3`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe` WinUI 3）。
- **方式：** `QcTrEE` `PassThroughService`＋`< 4 GiB` SMB 経由でユーザー抽出の純正 `goodixfp64.mbn` をロードし、QSEE FS（`0x0A`/`0x7000`）をカーネル内リスナーで Windows NTFS 上に完結処理（`FSListener=0` 維持で Android `persist`/`userdata`/RPMB 完全非干渉、`EpiI2cSpb v1.0.0.5` が `QUP1 SE6` クロック供給）。設定 20/20 登録・UAC・スワイプ無しロック画面即解除（`TokenUIAccess=1`、141〜188 ms）を実機確認済み。

## 9. 携帯モデム（`spacewar-modem`、Stage 1C `PROVEN`）

- **構成：** [spacewar-modem](https://github.com/frost-1256/spacewar-modem) — `EpiRmtfsMem v1.0.0.3`（3-VMID `{HLOS, MSS_MSA, NAV}`＋XPU ガードページ）＋CoW `epirmtfs.exe`（UFS LUN 5 書込ゼロ）＋`EpiIpa v1.0.0.12`（IPA v4.11 PAS 15・PoFx/PEP・AP EE0 GSI DMA・8B QMAPv5）＋`epiipaqmi.exe`（`QMI_IPA 0x0031`）＋`EpiMbb v1.0.0.18`（`qcipcrouter` 直接 QI 上の Windows 11 標準 `MBBCx`/`NetAdapterCx`）。
- **状況：** 実 4G LTE でデュアルスタック通信（IPv4＋IPv6 SLAAC、ping ロス 0%、IPA ドロップ／不正フレーム 0）を実機確認済み。起動時は `AMSS` `ConfigFlags=1` を維持；起動時自動立ち上げ・Dual-SIM 切替・SMS（`WMS`）・VoLTE/IMS が次の対象。

## 10. デバイスマネージャー未割当ノード（DSDT `v36` 参考）

| 区分 | 主な ACPI ID（DSDT 名） | 扱い |
|---|---|---|
| **モデム診断・温度** | `QCOM04B4..04BF` / `06D4`（モデム温度 12 件）、`0A95`（`RMNT`）、`0AA2`（`CCID`）、`0AD6`（`NRCX`）、`0A07/0A08/0A15/0A70`、`06DE/0A12/0A13`（Diag） | 未使用（`QCOM0A6A` `IPA` は `EpiIpa` が担当、`QCOM0A1C` `AMSS` は起動時 `ConfigFlags=1`） |
| **OSS 置換済・無効** | `ADSP\0A0F`（`qcslimbus`）、`ADSP\0A22`（`qcadcm`）、`QCOM0A5C`（`ARPC`）、`QCOM0A1E`（`QSM`） | OSS ドライバで置換済み（有効な `QCOM0A10` バスは `EpiI2cSpb` が担当） |
| **デバッグ・スタブ** | `QCOM0A56`（`QDSS`）、`QCOM0A79`（`QWPP`）、`QCOM1120..1122`（`PRT0..2`）、`ACPI\SSDE` | `_STA=0` で非表示化可 |
| **今後の OSS 検証対象** | `QCOM0A6C`（`GPS`/GNSS）、`QCOM0AB0`（`NSP0`/CDSP NPU）、`QCOM06E5`（`SBTD`/ThermalMgr） | 実機検証待ち（[oss-roadmap.ja.md](oss-roadmap.ja.md)） |
