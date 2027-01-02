[English](oss-roadmap.md) | 日本語

# オープンソース・ドライバ化ロードマップ — spacewar (SM7325)

スナップショット：2027-01-02 — Nothing Phone (1) `A063` / `SM7325`（`spacewar`）、Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）・`Mu-Silicium v38 RELEASE` UEFI 実機検証済み。

本文書は、物理的なハードウェア制約を除き、Nothing Phone (1) 上の Qualcomm プロプライエタリ Windows ドライバをリバースエンジニアリングと Linux メインライン（`sm7325` / `kodiak` / `sc7280`）のハードウェア仕様に基づく独自オープンソース実装へ置き換える長期ロードマップを記録する。

> **ステータス定義：** `PROVEN`（実機検証済み）・`IN PROGRESS`（ビルドまたは一部実装済み、実機検証進行中）・`PLANNED`（設計・開発目標であり現時点の標準導入経路ではない）・`OUT OF SCOPE`（物理ハードウェア境界）。

---

## 1. 基本方針：OSS ホストスタックと署名済みコプロセッサファームの境界

SM7325 では SoC の Secure Boot と TrustZone（`PAS` SMC / QSEE）が、リモートコプロセッサへロードするファームウェアおよび TA バイナリ（`a660_*`、`adsp.mbn`、`cdsp.mbn`、`wpss.mbn`、`modem.mbn`、`vpu20_1v.mbn`、`goodixfp64.mbn`）の OEM 暗号署名を強制する。Linux メインラインでも同じ署名済みバイナリを読み取り専用でそのままロードする。

一方、Windows ARM64 ホスト OS 側で動作するコード（U-Boot / UEFI / ACPI、カーネルバス・IPC ドライバ、および表示・音声・カメラ・NPU・動画・指紋認証・携帯通信のユーザーモードスタック）はすべて 100% オープンソースで実装できる。

---

## 2. 完成済み OSS スタック（`PROVEN`）

現在の動作状況は [STATUS.ja.md](../STATUS.ja.md)、各ドライバの技術仕様・安全規則は [subsystems.ja.md](subsystems.ja.md) を参照。

| 層 | リポジトリ | 概要 |
|---|---|---|
| マルチブート | `u-boot-spacewar`（[手順](uboot-multiboot.ja.md)） | `boot_<slot>` 常駐の単体 Das U-Boot（Android・Windows 11・Recovery・USB ライブブート） |
| UEFI & ACPI | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 全 8 コア `v38 RELEASE` BGRT UEFI（22H2＋26H2 KEP、`UfsGuardDxe`）および DSDT `v36` |
| UFS ストレージ防御 | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) | SCSI `UNMAP` と UFS LUN 1〜5 への書き込みを遮断する Boot-Start `EpiUfsGuard.sys` |
| 表示 & GPU | [akatsuki](https://github.com/frost-1256/akatsuki) | WDDM 2.2 KMD ＋ D3D11/D3D12 FL 12.0 & Vulkan 1.3 UMD、60/90/120 Hz、時間差ディープスタンバイ |
| QUPv3 バス | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | 純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を置換する独自 I²C・UART・GPI-DMA SPI ドライバ群 |
| タッチパネル | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | 6 MHz `EpiSpi`＋IRQ による 10 点マルチタッチ、画面連動スリープ復帰、DT2W＋ポケット保護 |
| 内蔵オーディオ & VoLTE | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | PortCls WaveRT Q6APR スピーカー、受話口、WCD9385 デュアルマイク、CVD 2.4 Q6Voice VoLTE |
| Glyph LED | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) | `EpiI2c` 上の AW21018 15 ゾーン Windows 動的ライティング `LampArray` ＋ `EpiGlyphStudio` |
| センサー | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | ADSP FastRPC ファイルサーバー（`EpiSensorRpc`）＋ UMDF2 `SensorsCx`（6 センサー・360° 自動回転） |
| GNSS / GPS | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) | MPSS QMI `LOC` 経由で Windows 位置情報（`lfsvc`）を公開する UMDF2 `EpiGnss`（A-GNSS 対応） |
| NFC | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) | `EpiI2cSpb` 上の UMDF2 `NfcCx` NCI 2.0 ドライバ `EpiNfc`（Proximity ＆ PC/SC スマートカード） |
| Hexagon CDSP / NPU | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) | GLINK FastRPC（`EpiCdsp`）、WDDM 2.6 MCDM NPU（`EpiNpu`）、QNN 全 27 API `libcdsprpc.dll` |
| Venus 動画コーデック | [spacewar-venus](https://github.com/frost-1256/spacewar-venus) / [akatsuki](https://github.com/frost-1256/akatsuki) | マルチセッション H.264/HEVC/VP9 HW デコード、H.264/HEVC HW エンコード、非同期 MFT、D3D11VA |
| ハプティクス | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | SPMI Arbiter v5 経由の PM8350B 170 Hz LRA ドライバ ＋ `EpiHapticsStudio` |
| 電源・Qi・USB-C | [spacewar-port](https://github.com/frost-1256/spacewar-port) | `EpiPmicGlink`（`qcpmicglink7325` 置換）＋ `EpiPort`（27ch TSENS・Qi 受信・逆充電・OTG） |
| カメラ & フラッシュ | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | 3 眼 Windows AVStream（`IMX471`/`IMX766`/`S5KJN1`）、3 段階 AF、PM8350C フラッシュ／トーチ |
| 画面内指紋認証 | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | Windows Hello Goodix GW9578 WBDI QSEE ブリッジ、WBF アダプタ、WinUI 3 ロック画面 FOD |
| 携帯モデム・電話 & SMS | [spacewar-modem](https://github.com/frost-1256/spacewar-modem) / [spacewar-phone](https://github.com/frost-1256/spacewar-phone) / [spacewar-messages](https://github.com/frost-1256/spacewar-messages) | CoW `epirmtfs`・`EpiIpa`・`EpiMbb`・`epiimsd`（LTE/5G NR・DSDV VoLTE & SMS）および WinUI 3 アプリ |
| 統合管理アプリ | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | 7 タブ Nothing OS 風設定 UI、Dual-SIM 切替、UFS 健康監視、統合診断スイート |

---

## 3. 残りの OSS 開発ロードマップ（`IN PROGRESS` ＆ `PLANNED`）

各ティアのレジスタ・ABI 実装設計書は [specs/planned/README.ja.md](specs/planned/README.ja.md) に収録している。

### Tier 1 — USB-C アナログヘッドセット（`IN PROGRESS`）
- *達成済み前提：* 内蔵 TFA9873 スピーカー／受話口、WCD9385 デュアルマイク（`AMIC3`/`AMIC5`）、Q6Voice VoLTE は `spacewar-audio` で `PROVEN`。
- *残タスク：* `FSA4480` USB-C アナログスイッチ（`I2C1` `0x42`）＋ WCD9385 RX ヘッドセット経路を駆動する `EpiAudio v1.2.0.0`（PC ビルド・テスト署名済み）の実機検証（PM7325 `L17` 電源投票を含む）。

### Tier 2 — TLMM GPIO・SPMI Arbiter・基盤 SMMU（`IN PROGRESS` / `PLANNED`）
- *達成済み前提：* QUPv3 GENI 全 3 バス（I²C・UART・GPI-DMA SPI）は `spacewar-qup` で `PROVEN`。
- *残タスク：*
  - `EpiGpio`（`IN PROGRESS`、PC ビルド・テスト署名済み）：`qcgpio7325` を置換する TLMM（`0x0F000000`、`pinctrl-sc7280` 相当）`GPIOClx` ドライバ。
  - `EpiSpmi` ＆ `EpiPmicGpio`（`PLANNED`）：PM7325 / PM8350B / PM8350C / PMK8350 上の `qcspmi` / `qcpmic` を置換する SPMI PMIC Arbiter v5（`spmi-pmic-arb` 相当）および PMIC GPIO ドライバ。
  - `EpiSmmu`（`PLANNED`）：XBL `SMR[0..7]` を維持して `qcsmmu7325` を置換する APPS SMMU v2 ドライバ。

### Tier 3 — Qualcomm IPC・共有メモリ・サブシステムローダ（`PLANNED`）
- *目標：* 既存の `PROVEN` OSS スタック（Audio・Port・Sensors・CDSP・GNSS・Modem）の下回りから `qcipcc`、`qcsmem`、`qcglink`、`qcpil`、`qcsubsys`、`qcrpen`、`qcipcrouter` を排除する。
- *残タスク：*
  1. `EpiIpcc` ＋ `EpiSmem` ＋ `EpiSmp2p`（`qcom-ipcc` / `qcom/smem` / `qcom/smp2p` 相当）。
  2. `EpiGlink`（`qcom_glink_smem` SMEM トランスポート）。
  3. `EpiPil`（`qcom_q6v5_pas` TrustZone PAS SMC ELF ローダおよび SSR 復旧）。
  4. `EpiQrtr`（QMI サービス用 `net/qrtr` IPC Router）。

### Tier 4 — バッテリー Miniclass・Windows 熱管理・USB-C UCSI（`IN PROGRESS`）
- *達成済み前提：* `EpiPmicGlink` と `EpiPort`（27ch TSENS・Qi 受信・バッテリーシェア・充電制限・バイパス・OTG）は `spacewar-port` で `PROVEN`。
- *残タスク（PC ビルド・テスト署名済み、実機検証待ち）：*
  - `EpiBatt`：`ACPI\QCOM0A2A` 上で `qcbattminiclass7325` / `qcabd` を置換する `BattC` ミニクラス。
  - `EpiThermal`：27ch TSENS / `LMh` を Windows Thermal Framework（`ACPI\QCOM06E5`）へ接続する熱制御ドライバ。
  - `EpiUcsi` ＋ `EpiUsbPhyFilter`：`qcusbcucsi7325` と純正 USB フィルタを置換する `UcmUcsiCx` USB Type-C PD ドライバ（`ACPI\QCOM0AA4`）および DWC3/SNPS USB PHY 補助フィルタ。

### Tier 5 — Bluetooth HCI UART（`IN PROGRESS`）
- *達成済み前提：* Glyph LED・ADSP センサー・PM8350B ハプティクス・DT2W＋ポケット保護・QMI GNSS・NCI 2.0 NFC はすべて `PROVEN`。
- *残タスク：* `EpiUart`（`COM2`、`QUP0 SE7`）上で純正 `qcbtuart` を置換する WCN6750 `BthMini` / `hci_qca` ドライバ `EpiBt`（PC ビルド・テスト署名済み）の実機検証。

### Tier 6 — CDSP DirectML UMD ＆ Venus ゼロコピー拡張（`PLANNED`）
- *達成済み前提：* 3 眼 AVStream＋フラッシュ、CDSP FastRPC＋WDDM 2.6 MCDM NPU＋QNN HTP v68 ABI、およびマルチセッション Venus HW デコード／エンコード＋非同期 MFT＋D3D11VA はすべて `PROVEN`。
- *残タスク（任意の機能拡張）：*
  - CDSP Stage 3B：`onnxruntime-qnn` に加え、標準 DirectML アプリから直接利用できる `epinpu_umd.dll` の DirectML メタコマンド UMD（`OpenAdapter12`）。
  - Venus 拡張：`CB10` OPB から GPU VA へのゼロコピーサーフェス共有、10-bit `P010`、Vulkan Video 拡張。

### Tier 7 — `ath11k` Wi-Fi ＆ モデム Bluetooth HFP（`PLANNED` / `IN PROGRESS`）
- *達成済み前提：* Windows Hello 光学指紋認証（`spacewar-fingerprint`）および LTE/5G NR＋Dual-SIM DSDV VoLTE/SMS スタック（`spacewar-modem` / `SpacewarPhone` / `SpacewarMessages`）は `PROVEN`。
- *残タスク：*
  - WCN6750 Wi-Fi（`PLANNED`）：Linux `ath11k`（SNOC ＋ APPS SMMU `CB53` Stage-1 ＋ QMI/CE）を Windows `WiFiCx 1.0` / `NetAdapterCx 2.2` へ移植し、`sarv2-allow` パッチ済み `qcwlan7325.sys` を完全置換。
  - 通話音声拡張（`IN PROGRESS`）：Bluetooth HFP ヘッドセットへの通話ルーティングと長時間通話の安定性検証。

### Tier 8 — Modern Standby DRIPS ＆ マルチ SoC GPU 検証（`IN PROGRESS` / `PLANNED`）
- *達成済み前提：* `spacewar` 向け GPU／表示目標（D3D11/D3D12 FL 12.0、Vulkan 1.3＋Sparse/PRR、`vkd3d-proton`、`W-7b-2` ディープスタンバイ、動的 SoC/パネルプロファイル）は 22H2・26H2 で全項目 `PROVEN` に到達し、バッテリー待機電力も 31% 削減済み（約 `378 mW → 260.2 mW`、DRIPS 制約デバイス 14 件中 12 件を `0.00s` 化）。
- *残タスク：*
  - Modern Standby HW DRIPS（`IN PROGRESS`）：ETW で特定した残り HW DRIPS `0%` 要因（純正 `\_SB.URS0` `UrsSynopsys` の 1 Hz D0/D3 遷移、`qcpep` の `ARC` `cx`/`xo`/バス帯域 veto、`qcwlan` 周期ウェイク）の解消。
  - マルチ SoC WoA（`PLANNED`）：`spacewar` 以外の Adreno 6xx/7xx/8xx WoA 端末での Akatsuki Phase 6（`M6`）動的プロファイル実機検証。

### Tier 9 — Windows PEP 完全 OSS 置換（`qcpep7325.sys`、`PLANNED`）
- *目標：* Tier 1〜7 で純正プライベート PEP 契約への依存を縮小した後、起動必須の `qcpep7325.sys`（`Start=0`）を `EpiPep.sys` で置換する。
- *対象範囲：* GCC/DISPCC/GPUCC/CAMCC/VIDEOCC クロック＆GDSC、RPMh（`CMD-DB`/`RSC`/`BCS`/`VRM`）電圧投票、ICB/NoC（`BUSARB`）帯域投票、PSCI/CPPC CPU アイドルと Windows `PoFx` DRIPS 連携（二重 BCD＋VHDX による非破壊検証手順で段階導入）。

---

## 4. ハードウェア仕様上の対象外（`OUT OF SCOPE`）

| 項目 | 理由 |
|---|---|
| コプロセッサ＆TrustZone TA 署名済みバイナリ | `.mbn` / `.bin` / `.elf` / `.mdt`（`a660_*`、`adsp/cdsp/wpss/modem.mbn`、`vpu20_1v.mbn`、`goodixfp64.mbn`）は SM7325 Secure Boot / TZ PAS・QSEE が署名を検証するため、OSS ホストドライバからユーザー抽出の純正バイナリを実行時ロードする |
| USB-C DisplayPort Alt-Mode / USB 3.x | Nothing Phone (1) の USB-C 端子は物理的に USB 2.0 専用配線（SuperSpeed / DisplayPort レーンなし） |

---

## 5. 関連プロジェクト（`PROVEN`）

- [woa-toolbox](https://github.com/frost-1256/woa-toolbox)：WinUI 3 デスクトップ UI と共通 Rust コア（`woa-core`）、`egui` UI、CLI、MCP サーバーを備えた PC 側診断・修復・GPU 切替・UEFI/GPT 復旧スイート。
- [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android)：`spacewar-glyph` の C++17 コアを NDK 共有した LineageOS 24.0 + KernelSU 向け `EpiGlyphStudio`（`wiring=7`、ドットマトリクス OLED UI、Playback Capture ビジュアライザ）。
