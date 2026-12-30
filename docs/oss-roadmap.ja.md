[English](oss-roadmap.md) | 日本語


# 完全オープンソース・独自ドライバ化ロードマップ — spacewar (SM7325)

スナップショット：**2026-12-29**、Nothing Phone (1) A063 / SM7325（`spacewar`）。

本文書の最終目標は、物理的なハードウェア制約（USB-C の USB 2.0 専用配線や Secure Boot によるコプロセッサ／TA バイナリ署名検証など）を除き、**Nothing Phone (1) のほぼすべてのハードウェア機能を Windows 11 ARM64 上で動作させること**である。**[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)** と同じ手法（Linux メインライン `sm7325` / `kodiak` / `sc7280` のハードウェア記述・レジスタ仕様・リバースエンジニアリングによるプロトコル解析）を用い、必要なドライバを可能な限りすべてリバースエンジニアリングに基づく独自の OSS 実装で書き直す全体ロードマップを記録する。

> **ラベル方針**：本文書でも本リポジトリ共通の **PROVEN（実機確定）**・**IN PROGRESS（進行中）**・**PLANNED（計画）**・**OUT OF SCOPE（対象外）** を厳密に区別する。`PLANNED` 項目は研究・開発目標であり、現時点の導入経路や完成保証ではない。

---

## 1. 基本方針：OSS ドライバとハードウェア署名ファームの境界

SM7325 では SoC の Secure Boot と TrustZone（PAS SMC）が、各コプロセッサへロードするファームウェア本体（`a660_gmu.bin` / `a660_sqe.fw` / `a660_zap.elf` / `adsp.mbn` / `wpss.mbn` / `modem.mbn` 等）の Qualcomm / Nothing 署名を強制する。これは Linux メインラインでも同じバイナリをそのまま読み込むハードウェア境界である。

一方で、**Windows ARM64 ホスト OS 上で動作するすべてのコード**（カーネルドライバ、バスドライバ、IPC / トランスポート、ユーザーモード GPU / 音声 / 通信スタック、ACPI / UEFI / U-Boot）は 100% オープンソースで置き換えられる。

---

## 2. すでに 100% OSS 達成済み（`PROVEN`）

| 層・サブシステム | リポジトリ | 実機確定ステータス |
|---|---|---|
| **単体マルチブート** | `u-boot-spacewar` | 単体 Das U-Boot（`boot_<slot>`）で Android＆Windows 11・Recovery/Fastboot・USB ライブブート |
| **UEFI / ACPI** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 全 8 コア・サイレント BGRT UEFI ＋ DSDT `v36` |
| **表示・WDDM 2.2 GPU** | [Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki) | `v20.0.2.209`：60/90/120 Hz DWM、**D3D11 FL 11_1（`epid3dtest` 45/45・720 ms・`many_objects` 16 ms・Chrome/Electron 向けサブアロケータ最適化＆`PagingFenceValue` 同期修正）**、**OS 全体 Vulkan 1.3 ICD/WSI（`FIFO` 58.6 / `IMMEDIATE` 331.4 / `MAILBOX` 329.2 FPS）＋ Sparse VMA ＋ `B2b` HW PRR（`prr=1`・4/4 PASS）＋ Turnip 遅延ゾンビ BO キュー**、**`vkd3d-proton v3.2` D3D12 SM 6.0（116.1 FPS SwapChain）**、**Windows 11 標準 `d3d12.dll` ネイティブ UMD（`epiumd12_vk.dll` + `dxil-spirv`、M5.4 `--all` PASS）**、**M6-3 動的 SoC/パネルプロファイル選択（`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`）**、**W-7b-2 Stage C1〜C3 常時＆時間差（`EpiDeepStandbyDelaySec`）MDSS GDSC 電源断→R1〜R7 コールド復帰→GPU/W-4b 自動復帰**、**W-5a CB0 自動 Warm Restart 復旧**、`VkPipelineCache` 永続化、GMU DVFS、2 GB アパーチャ、TDR、OLED 消灯復帰、C0 FOD HBM Escape |
| **タッチパネル** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | `v24.0.0.8`：10 点マルチタッチ（`GoodFingers=10/10`・62 byte QPC タイムスタンプ HID）＋ 6 MHz ハードウェア SPB SPI ＋ `GpioInt` IRQ ＋ 画面連動スリープ復帰 ＋ ダブルタップ画面復帰（`0x25` 2連 / `0x24`）＆ `EpiSensors` 近接ポケット誤動作防止 |
| **内蔵オーディオ（スピーカー＆マイク）** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | 独自 OSS PortCls WaveRT（`v1.1.0.2`）：400 kHz ハードウェア `EpiI2c`（平均 `285 µs`・脱ビットバンキング）駆動デュアル TFA9873 スピーカー＋WCD9385 デュアルマイク（`AMIC3`＋`AMIC5`）モノラル／ステレオ＆フルデュプレックス |
| **Glyph LED** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) / [Android](https://github.com/frost-1256/spacewar-glyph-android) | 独自 OSS AW21018 KMDF/VHF `LampArray`（`v1.0.0.5`・400 kHz ハードウェア `EpiI2c` 1 フレーム `912 µs`・脱ビットバンキング・実機配線 `wiring=7`）＋ `EpiGlyphStudio`（`v1.0.0.6`）＋ LineageOS 24.0 ARM64 移植版（`v2.0.2`） |
| **QUPv3 GENI 全 3 バス（I²C / UART / GPI+SPI）** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | 独自 OSS 5 ドライバ（`EpiI2c v1.0.0.7`・`EpiI2cSpb v1.0.0.5`〔`qcpep` `AeoB` 経由の `QUP1 SE6` 指紋クロック対応〕・`EpiUart v1.0.0.9`・`EpiGpi v1.0.0.5`・`EpiSpi v1.0.0.6`）：独自 `AeoB`/KMDF `PoFx`・`VOTE2` 書き込みゼロ（`PAGE_READONLY`）で純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全削除・全 3 バス実機コールドブート検証済み（Glyph・TFA9873・NFC・COM1・BT `COM2`・FT3680 タッチ 6 MHz SPI・TZ SPI14 指紋クロック） |
| **センサー（ADSP SSC）** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | 独自 OSS FastRPC `apps_std` ファイルサーバー（`EpiSensorRpc`）＋ UMDF2 `SensorsCx`（`EpiSensors v1.0.0.1`）：加速度・ジャイロ・地磁気・照度・近接＆360° 自動回転 |
| **ハプティクス（PM8350B LRA）** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | 独自 OSS SPMI Arbiter v5 KMDF ドライバ（`EpiHaptics v1.0.0.3`）＋ `EpiHapticsStudio`（`v1.0.0.2`）：170 Hz LRA タップ／打鍵振動＆音楽キック連動 |
| **USB-C PD / OTG・Qi・温度・PMIC GLINK** | [spacewar-port](https://github.com/frost-1256/spacewar-port) | 独自 OSS `EpiPmicGlink v1.0.0.1`（`qcpmicglink7325.sys` 完全互換置換）＋ `EpiPort v1.0.0.8`（カーネル間 `EpiFlash` 昇圧相互保護付）：27ch TSENS 温度・Qi 受信・5 W バッテリーシェア・実測 VBUS/IBUS・mA 直指定制限・UCSI PD/OTG 自動切替・50〜100% 上限・給電パススルー |
| **3眼カメラ＆PM8350C フラッシュ** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | 独自 OSS `EpiFlash v1.0.0.3`（PM8350C LED 0 ch 0+3・カーネル間 `EpiPort` 逆充電昇圧相互保護付）＋ `EpiCam v1.0.1.0`（全14モード実機検証）＋ `EpiCamAvs v1.0.0.7`（Windows 11 ネイティブ 3眼 AVStream：50 MP 工場出荷 QSC 補正付 / 16 MP / 12.5 MP / 4K 30fps / 1080p 60fps / 120fps プロファイル、8スレッド純整数 ISP、無発振 AE/AWB、3段階精密 AF、ネイティブフラッシュ＆トーチ連動） |
| **画面内光学指紋認証（Windows Hello）** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | 独自 OSS 3 コンポーネント構成のネイティブ WBF スタック（`SpacewarFpWbdi.sys v1.0.0.3`〔自前 QSEE FS `0x0A`/`0x7000` リスナー内蔵・純正 `FSListener=0` 維持〕＋ `SpacewarEngineAdapter.dll`〔WBF V3・`/INTEGRITYCHECK`〕＋ `SpacewarFodOverlay.exe`〔WinUI 3 / Fluent 2 調 32-bit ARGB・`TokenUIAccess=1` `ZBID_UIACCESS`〕）：Windows 11 設定 20/20 登録・UAC・**ロック画面時計カーテン上からのスワイプ無し即解除**（SDR 100% 輝度 141〜188 ms・4方向回転対応・Android `persist`/`userdata`/RPMB 完全非干渉）を実機達成 |
| **統合コントロールセンター** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | `Spacewar Manager v1.0.0.10`：7 タブ Nothing OS 統一アプリ＆全ドライバ診断（OSS QUPv3 5種・Windows Hello 指紋認証 `SpacewarFpWbdi` / `WbioSrvc` / `SpacewarFodOverlay`・`qci2c` 削除済対応・UAC AutoGuard リセット）、`Paint()` リサイズ統合、DT2W＋近接センサーポケット保護トグル、サインイン設定ショートカット、PMIC 昇圧インターロック、共有 WASAPI 音声キャプチャ、60/90/120 Hz・DWM 再起動、1 トレイ／1 自動起動 |

---

## 3. 依存関係順・完全 OSS 書き直しラダー

下の土台から順に書き直すことで、プロプラドライバ依存をドミノ倒しで取り除ける構成になっている。未実装ティア（Tier 1〜9・SMMU/USB/UCSI・`QcTrEE` ABI）の実装着手レベルの詳細設計書（`PLANNED` / `STATIC`、全 12 本）は **[docs/specs/planned/](specs/planned/README.ja.md)** にまとめている。

### Tier 1 — 内蔵オーディオ / マイク（`第 1 段階＆フルデュプレックスマイク PROVEN` / `マルチマイク＆ヘッドセット IN PROGRESS・PLANNED`）
- **置換対象**：`qcadcm7325`（純正 APR ADSP と非互換の GPR ドライバ）/ `qcaucd7325` / `qcaudminiport7325` / `qcslimbus7325` ＋ 未実装の TFA9873 アンプドライバ。
- **第 1 段階（ステレオスピーカー・`PROVEN`、2026-12-27、`spacewar-audio`）**：
  - **トランスポート & DSP**：独自実装 Q6APR（`\Device\GLINK` / `apr_audio_svc` 経由）で `Q6Core` / `Q6AFE`（`PRIMARY_MI2S_RX` `0x1000`・`SD1` GPIO99・48 kHz S32_LE・3.072 MHz）/ `Q6ADM`（V5/V8）/ `Q6ASM`（SMMU CB22 Stage-1 bypass 上の `PA | 1<<32` 連続リング）を実機検証済み。
  - **スマートアンプ**：NXP/Goodix **TFA9873 ×2**（`rev 0x0B73`、`0x34` 上・左 slot 0、`0x35` 下・右 slot 1、TLMM GPIO8/9 オープンドレイン I2C ＋ GPIO101 active-HIGH リセット）の独自レジスタ制御ドライバ（プロプラ DSP ファーム不要）。
  - **Windows 音声基盤**：PortCls WaveRT ＋ Topology ドライバ（`EpiAudio.sys`、`ROOT\EPIAUDIO` / 将来 `ACPI\AKAT0002`、WASAPI・OS 音量／ミュート・待機時自動電源オフ・純整数 3 段動的スピーカー保護 DSP）。
- **第 2 段階（内蔵マイク `PROVEN`・`v1.1.0.1`、USB-C アナログヘッドセット `PLANNED`）**：
  - **WCD9385** SoundWire TX（`0x03230000`、Reset GPIO83）＋ Bolero TX マクロ → `TX_CDC_DMA_TX_3` をスピーカーと同一の参照カウント GLINK/APR ハブ上で駆動：1ch 排他（`4096` フレーム）＆共有録音、同時フルデュプレックス、**`AMIC3`**（メイン）＋ **`AMIC5`**（サブ）のデュアルマイク・ステレオを実機確認済み（`AMIC1` は無音）。
  - **FSA4480** USB-C アナログスイッチ（I2C1 `0x00984000` 上の `0x42`）＋ WCD938x RX ヘッドセットエンドポイント（`PLANNED`）。

### Tier 2 — SoC 基本バス＆ピン制御層（`PLANNED`）
Linux メインラインに完全なレジスタ仕様がある小〜中規模 MMIO ドライバ群。ここを OSS 化するとタッチ・音声・BT・NFC・PMIC から Qualcomm プロプラバスドライバを追い出せる：
1. **TLMM GPIO（`pinctrl-sc7280` 相当）**：`qcgpio7325` 置換。`0x0F000000` GPIO / 割り込みコントローラ（`GPIOClx`）。
2. **SPMI PMIC Arbiter（`spmi-pmic-arb` 相当）**：`qcspmi` / `qcpmic` 置換。PM7325 / PM8350B / PM8350C / PMK8350 のレギュレータ・ボタン・HV ハプティクス・充電 IC を直接制御可能に。
3. **QUPv3 GENI I2C / UART / GPI+SPI（全 3 バス [spacewar-qup](https://github.com/frost-1256/spacewar-qup) で `PROVEN`！）**：`qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` を完全置換・Driver Store から削除済み。独自 `AeoB`＋KMDF `PoFx` 登録と `VOTE2` (`0x00152008`) 書き込みゼロ（全 6 ドライバ `PAGE_READONLY`）を徹底し、`EpiI2c v1.0.0.7`＋`EpiI2cSpb v1.0.0.5`（`0.1`/`0.2`/`1.1`＋`QUP1 SE6` 指紋クロック、全 I²C 脱ビットバンキング）、`EpiUart v1.0.0.9`（`COM1` 全 8 ゲート＆WCN6750 BT `COM2`）、`EpiGpi v1.0.0.5`＋`EpiSpi v1.0.0.6`（`SP14` 48 MHz DFS Lv2 `CONFIG0.D2=0x00020008`、FT3680 6 MHz フルデュプレックス平均 `~605–643 µs`・エラー 0）すべて実機コールドブート検証済み。

### Tier 3 — Qualcomm IPC・共有メモリ・サブシステムローダ基盤（`PLANNED`）
ADSP・WPSS・CDSP・MPSS すべてが共有する心臓部。ここを書き直すと `qcipcc` / `qcsmem` / `qcglink` / `qcpil` / `qcsubsys` / `qcrpen` / `qcipcrouter` を丸ごとプロプラ 0 本で置き換えられる：
1. **IPCC + SMEM + SMP2P**：Linux `qcom-ipcc` / `qcom/smem` / `qcom/smp2p` 相当。
2. **GLINK SMEM トランスポート**：Linux `qcom_glink_smem` 相当。OSS Audio / OSS Battery / OSS Modem の共通下回りになる。
3. **PIL / PAS サブシステムローダ**：Linux `qcom_q6v5_pas` 相当（Akatsuki の SMC 基盤を流用した TZ PAS 認証・ELF ローダ・SSR 復旧）。
4. **QRTR（Qualcomm IPC Router）**：Linux `net/qrtr` 相当（Modem / Sensors / Thermal / GNSS の QMI 通信基盤）。

### Tier 4 — 電源・バッテリー残量・USB-PD / UCSI・ワイヤレス充電・熱制御（`EpiPmicGlink・Qi/逆充電・TSENS PROVEN` / `BattC・Windows 熱管理 PLANNED`）
- **PMIC GLINK 置換・Qi ワイヤレス・リバース充電・TSENS（`PROVEN`、2026-12-28、[spacewar-port](https://github.com/frost-1256/spacewar-port) `EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.7`＋`EpiPortStudio v1.0.0.4`）**：`ACPI\QCOM0A8E`（`qcpmicglink7325.sys`）の独自 OSS 完全互換置換（全 19 IOCTL＋`qcabd`/ACPI 互換＋バッテリー符号バグ修正）により、SM7325 TSENS 全 27ch 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（`STWLC38` `WLS_BOOST_EN`＋USB-PD 衝突保護＆Windows 通知）、USB 実測 VBUS/IBUS、mA 直指定充電制限（最大 `6547 mA`）、50〜100% 上限、ハードウェア給電パススルー、USB-C OTG 自動切替を実機達成。
- **残タスク（`PLANNED`）**：任意での `qcbattminiclass`（`BattC`）OSS 置換、Windows Thermal Framework 連携（`TSENS` / `LMh`）。

### Tier 5 — Bluetooth・センサー・Glyph LED・ハプティクス・NFC・GNSS（`センサー＆Glyph＆ハプティクス PROVEN` / `その他 PLANNED`）
- **Glyph LED（`PROVEN`、2026-12-28、[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.4`）**：Awinic AW21018（`0x20`、GPIO4/5 I2C＋GPIO18 EN）→ Windows VHF `LampArray`（動的ライティング・実機配線 `wiring=7` 同期済み）＋ `EpiGlyphStudio`（`v1.0.0.6`）。
- **センサーハブ（`PROVEN`、2026-12-27、[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`）**：独自 OSS FastRPC `apps_std` ファイルサーバー（`EpiSensorRpc`）＋ QMI/SSC protobuf UMDF2 `SensorsCx`（`EpiSensors`）で加速度・ジャイロ・地磁気・照度・近接（360° 自動回転・自動輝度）を公開。
- **ハプティクス（`PROVEN`、2026-12-27、[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`）**：SPMI Arbiter v5 経由の PM8350B HV Haptics（`0x3F0`/`0x3F1` EE0 ＋ 読み取り専用 `0x3F2` EE3）→ `EpiHaptics.sys` ＋ `EpiHapticsStudio`（画面タップ／打鍵振動、最大 30 回/秒音楽キック連動、`Vrms`・ウォッチドッグ保護）。
- **ダブルタップで画面復帰（DT2W）＋近接センサー連携ポケット誤動作防止（`PROVEN`、2026-12-28、[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) `v24.0.0.6`＋[spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.5`）**：画面消灯時に FocalTech `FT3680` 低電力ジェスチャ待機（`0xD0 = 0x01`、`0xD3` から純正 `0x25` タップ 2 連 40〜600 ms ＆ `0x24` を検出）で `PoSetSystemState` 画面復帰を実現し、`EpiSensors`（`PKEY_SensorData_ProximityDetection`）でポケット内誤復帰を抑止（`Spacewar Manager` システムタブにトグル搭載）。
- **Bluetooth（`btqca` / HCI UART、`PLANNED`）**：QUPv3 UART 上の Linux `hci_qca` 相当 → Windows `BthMini` / `SerCx2`。
- **NFC & GNSS（`PLANNED`）**：NFC は I2C NCI ドライバ、GNSS は QRTR 上の QMI `LOC` クライアント（`SensorsCx` / 位置情報）。

### Tier 6 — カメラパイプライン・フラッシュ・ハードウェア動画デコード／エンコード（`3眼カメラ＆フラッシュ PROVEN` / `Venus & CDSP PLANNED`）
- **3眼カメラ＆PM8350C フラッシュ（`PROVEN`、2026-12-28、[spacewar-camera](https://github.com/frost-1256/spacewar-camera) `EpiFlash v1.0.0.2`＋`EpiCam v1.0.1.0`＋`EpiCamAvs v1.0.0.7`）**：Titan CAMCC・CCI0/1・CSIPHY0/2/3（D-PHY / 3トリオ C-PHY）・Lite0 CSID/VFE WM0（64 KiB ヘッダ専用ページ＋`qcsmmu7325` `CB19` Stage-1）の独自 OSS ドライバにより、Windows 11 標準カメラで Front `IMX471`（16 MP）・Rear Wide `IMX766`（50 MP 工場出荷 QSC `0x1E30→0xC800` / 4K30 / 1080p60 / 120fps プロファイル）・Rear UW `S5KJN1`（50 MP Quad-Bayer / 4K30 / 1080p60）、`AK7377`/`DW9800W` 3段階精密 AF、無発振 AE/AWB、PM8350C ネイティブフラッシュ＆トーチ連動をすべて実機達成。
- **ハードウェア動画エンコード／デコード（`qcom,venus@aab0000`）**：Qualcomm Venus VPU（H.264 / HEVC / VP9 ハードウェア動画処理、PIL Venus ファーム使用）の独自 OSS ドライバ → Windows Media Foundation MFT / D3D11 Video / Vulkan Video。
- **CDSP / Hexagon NPU（`FastRPC` → Windows NPU / MCDM）**：
  - **Stage 1（`IN PROGRESS` — PC ビルド＆テスト署名済、`spacewar-cdsp`）**：GLINK 経由の独自 OSS FastRPC ドライバ（`EpiCdsp.sys`、`Class=System`）＋ `libcdsprpc.dll` による CDSP オフロード（Hexagon SDK / QNN / ONNX Runtime QNN EP 向け）。
  - **Stage 2（`PLANNED` — Windows NPU 表示＆稼働率監視）**：`EpiCdsp` の上に **MCDM（Microsoft Compute Driver Model、`Class=ComputeAccelerator` / `ComputeOnly=1`）ミニポート** を載せ、Windows 11 デバイスマネージャー（「ニューラル プロセッサ」）およびタスクマネージャーの **「NPU」タブ／稼働率グラフ** に Hexagon CDSP をネイティブ表示させる。
  - **Stage 3（`PLANNED` — DirectML / OS 標準 AI 連携）**：MCDM 対応 UMD（DirectML メタコマンド／QNN ブリッジ）を追加し、Windows 標準の DirectML・AI 推論ワークロードから Hexagon NPU を使えるようにする。

### Tier 7 — 超大型ボス枠：Wi-Fi・携帯モデム＋VoLTE・画面内指紋認証（`画面内指紋認証 PROVEN` / `モデム Stage 1C 4G LTE PROVEN` / `Wi-Fi PLANNED`）
1. **Wi-Fi（WCN6750 — `ath11k` 移植、`PLANNED`）**：`sarv2-allow` パッチ済み公式 `qcwlan` の完全置換。Linux `ath11k`（QMI / CE / HT・VHT・HE / SNOC トランスポート）を Windows `NetAdapterCx` / `WiFiCx` へ移植。
2. **携帯モデム ＋ IMS / VoLTE ＋ Dual SIM（`Stage 0〜1C PROVEN`、`Stage 2〜3 NEXT`、`spacewar-modem`）**：Akatsuki 流独自オープンソース実装のラスボス枠：
   - **Stage 0（`PROVEN`、2026-12-30）**：独自 KMDF `EpiRmtfsMem.sys v1.0.0.3`（3-VMID `{HLOS(3), MSS_MSA(15), NAV(0x2B)}`＋前後 4 KiB XPU ガードページ）＋ SSR 耐性 Copy-on-Write `epirmtfs.exe`（UFS LUN 5 書き込みゼロ）＋ `epimodemprobe.exe`。
   - **Stage 1A〜1C（`PROVEN`、2026-12-30）**：独自 KMDF **`EpiIpa.sys v1.0.0.12`**（IPA v4.11 PAS 15 `yupik_ipa_fws.elf` 認証・PoFx/PEP `AeoB`・`qcsmmu7325` MMUI・SMP2P `ipa`・AP EE0 GSI リング `ep=7/9/2/16`・6/6 初期コマンド・8B QMAPv5 Generic(4) UL/DL DMA）＋ **`epiipaqmi.exe`**（`QMI_IPA 0x0031` `result=0`）＋ **`EpiMbb.sys v1.0.0.18`**（`qcipcrouter7325.sys` 直接 KMDF `QUERY_INTERFACE` `{80932dc7-...}`・`DrainActive` 直列化・`GUID_EPIIPA_DATA_INTERFACE` 直接接続による Windows 11 標準 `MBBCx 1.0`＋`NetAdapterCx 2.2`）。**実 4G LTE で実機開通**：Windows 11 `Cellular` が `Connected` となりキャリア IPv4＋IPv6 SLAAC を取得、`ping 1.1.1.1` および IPv6 とも 4/4 ロス 0%（IPA ドロップ／不正フレーム 0）を達成。
   - **Stage 2〜3（`NEXT`）**：起動時自動立ち上げサービス化、Dual SIM 切替／DSDS 同時待受、SMS（`MBIM_UUID_SMS` ↔ QMI `WMS`）、および `spacewar-audio` の ADSP Q6Voice / Q6APR 経路と統合した IMS / VoLTE 通話。
3. **画面内光学指紋認証（`Goodix GW9578` QSEE Bridge ＋ ネイティブ Windows Hello WBF、`PROVEN` — Stage 0〜3 全完了、[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)）**：`UniXNU/NativeTouchID` の QSEE TA ブリッジ設計に着想を得て、TZ 保護された `QUP1 SE6` を Windows から直接叩くのではなく、**`SpacewarFpWbdi.sys v1.0.0.3`** が `QcTrEE` の `PassThroughService`（`0x32000101`/`0x32000203`）＋ `< 4 GiB` `MemShareService` SMB 経由で純正署名済み **`goodixfp64.mbn`** TA（実行時にユーザー所有ファームから再結合・リポ非収録）を TrustZone へロードし、カーネル内自前リスナーで QSEE FS（`0x0A`）と GPFS/FTS（`0x7000`）を Windows NTFS 上に完結処理する（純正 `QcTrEE\Parameters\FSListener = 0` のまま・Android の `persist`/`userdata`/RPMB は一切非干渉、`EpiI2cSpb v1.0.0.5` が `qcpep` `AeoB` 経由で `QUP1 SE6` クロック供給）。**`SpacewarEngineAdapter.dll`**（WBF V3・`/INTEGRITYCHECK`・SHA-256/SHA-1 OID・孤立 TA スロット自動掃除、Windows 純正 `WinBioSensorAdapter.dll`/`WinBioStorageAdapter.dll` と連携）および **`SpacewarFodOverlay.exe`**（LocalSystem サービス→Session-N `TokenUIAccess=1` `ZBID_UIACCESS` ブローカー→WinUI 3 / Fluent 2 調 32-bit ARGB オーバーレイ、4方向画面回転対応、SDR 100% 純白発光）との組み合わせにより、**Windows 11 設定からの 20/20 登録・UAC・ロック画面時計カーテン上からのスワイプ無し即解除（141〜188 ms）** まで全段実機達成した。

### Tier 8 — Akatsuki GPU / 表示の残マイルストーン（`v20.0.2.208 で spacewar 目標すべて PROVEN`）
- **完了（`PROVEN`、2026-12-27〜29、`v20.0.2.194`〜`v20.0.2.208`）**：
  - **60 / 90 / 120 Hz 動的リフレッシュレート**（`EpiDsiBoost=2`、`7.59 ms`）、永続 **`VkPipelineCache`**、W-2b `SlowSubmit` 解消、および **Chrome / Electron 向け `epiumd_vk.dll` 高速化＆`PagingFenceValue` 同期修正**（`EpiVkSubAllocator`・`FirstSlices`・非同期 `VkFlush`・16 MiB/slot リング、`umd_vk_test` 21,303/21,303 PASS、実機 `epid3dtest` **45/45 PASS 720 ms** / `many_objects` **16 ms = 27.4×**）。
  - **Milestone A1 & A2（`PROVEN`）**：OS 全体 Vulkan 1.3 ICD & Win32 WSI ＋ 無改変 **`vkd3d-proton v3.2`** D3D12 SM 6.0（116.1 FPS DXGI SwapChain）。
  - **Milestone B1・B2a・B2b（`PROVEN`）**：**D3D11 FL 11_1**（`epid3dtest` **45/45 FULL PASS**）＋ **Turnip Sparse VMA & SMMU HW PRR**（`GpuPrrSupported=1`, `GpuPrrTzLocked=0`, `GpuPrrRbActlr=0x23`、ウォーム再起動跨ぎの永続 PRR ページ PA、Turnip `prr=1`、`epivkprobe --sparse-prr-test` **4/4 PASS**）。
  - **Milestone D / Phase 5（`M5.0`〜`M5.4`＋ネイティブ FL 12.0 `PROVEN`、`0faf658`）**：ネイティブ WDDM 2.2 D3D12 UMD（**`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`**）および D3D11 UMD（**`epiumd_vk.dll`**）を正式 **Feature Level 12.0** へ引き上げ（`ResourceBindingTier=2`・Turnip Sparse＋HW PRR による `TiledResourcesTier=2`・`TypedUAVLoadAdditionalFormats=TRUE`、`epid3d12demo.exe --all` 6/6 PASS、OS 全体 `D3d12Apps=*`、`dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`、タスクマネージャー **`DirectX 12 (FL 12.0)`** 実機確認済）。
  - **Milestone E / Phase 6（`M6-1`〜`M6-3` `spacewar` 実機 `PROVEN`）**：動的 SoC/パネルプロファイル選択（`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`）、`EPI_ESCAPE_QUERY_GPU_INFO` Turnip ハンドシェイク、`docs/PORTING_GUIDE.md`。
  - **Milestone C / `W-7b-2` ディープスタンバイ Stage C1〜C3＆時間差遮断（`v20.0.2.208` `PROVEN`）**：6 コンポーネント PEP0 整合 PoFx（`G0MD/G4MD/G5MD`）、`EpiDeepStandbyDelaySec`（`0..3600` 秒）、ウォーム再起動時の残留 `CB0_FSR`/`CB1_FSR`/`sGFSR` W1C クリア、`VidMem` `PreservedDuringStandby=TRUE`、W-4b 自動復帰（`PofxWakeW4bPrecond=0`）。実機 `EpiDeepStandby=3`＋`DelaySec=30` で 10 秒即復帰（`Cancelled=1`）＋45 秒時間差発動（`Fired=1, Collapses=1, Wakes=1, LastStep=7`）、**GPU 1,671/1,671**・**W-4b 1,097/1,097**・失敗 0 を達成。
- **PC ビルド＆テスト署名済みの周辺 OSS ドライバ群（`IN PROGRESS` — 実機検証待ち）**：
  - `EpiAudio v1.2.0.0`（Tier 1 USB-C アナログヘッドセット `FSA4480`＋WCD938x RX）、`EpiGpio`（Tier 2 TLMM）、`EpiBatt`+`EpiThermal`（Tier 4）、`EpiBt`（Tier 5 WCN6750 HCI UART）、`EpiUcsi`+`EpiUsbPhyFilter`（USB-C）、`EpiI2cSpb` 560B＋`EpiNfc`（Tier 5）、`EpiGnss`（Tier 5 QMI LOC）、`EpiCdsp`+`libcdsprpc`（Tier 6 FastRPC）。
- **残マイルストーン（`PLANNED`）**：バッテリー単体時の DRIPS 率計測、`M5` OS 既定化、および他 Adreno 6xx/7xx/8xx WoA 実機での `M6` 検証。

### Tier 9 — 最終ボス枠：Windows PEP（`qcpep7325.sys` 完全 OSS 置換、`PLANNED`）
- **置換対象**：`qcpep7325.sys`（`Start=0` ブート必須、SoC 全体のクロック・電源・バス総司令塔）。
- **構成要素（すべて Linux メインライン `sm7325` / `sc7280` に仕様あり）**：
  1. **クロックツリー＆PLL**（GCC / DISPCC / GPUCC / CAMCC / VIDEOCC）＋ **GDSC 電源ドメイン**。
  2. **RPMh（CMD-DB / RSC / BCS / VRM）** による CX / MX / EBI / PMIC 電圧投票、および **ICB / NoC インターコネクト帯域投票（`BUSARB`）**。
  3. **CPU アイドル（PSCI / LPM / クラスタ電源遮断 / CPPC DVFS）** と Windows `PoFx` / Modern Standby（DRIPS）統合。
  4. **段階的移行**：Tier 1〜7 のドライバ群が OSS 化して純正専用のプライベート PEP 契約への依存が減った後、まず「クロック＋GDSC＋RPMh＋ICB＋最小 PSCI アイドル」で安全にブート可能な最小 OSS PEP を立ち上げ、その上に深い省電力（LPM / DRIPS）を積み上げる。

---

## 4. ハードウェア仕様上の対象外（`OUT OF SCOPE`）

| 項目 | 理由 |
|---|---|
| **コプロセッサ＆TrustZone TA の署名済みバイナリ本体** | `.mbn` / `.bin` / `.elf` / `.mdt`（`a660_*`, `adsp/wpss/modem.mbn`, `goodixfp64.mbn`）自体は SM7325 Secure Boot / TZ PAS・QSEE により署名検証されるため、ホスト側ドライバを 100% OSS 化しつつ実行時に純正ファーム／TA を読み込む形となる |
| **USB-C DisplayPort Alt-Mode / USB 3.x** | ハードウェア仕様上の制限：Nothing Phone (1) の USB-C 端子は物理的に USB 2.0 のみ配線（SuperSpeed / DP レーンなし） |

---

## 5. 番外編・サイドプロジェクト（**達成済み `PROVEN`**）

- **統合コントロールセンター（`PROVEN`、[spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.4`）**：電源/温度・Glyph・ハプティクス・フラッシュ/カメラ・60/90/120 Hz 表示切替・DWM 再起動・PMIC 昇圧インターロック・23 項目ドライバ診断タブを 1 本の Nothing 風モノクロ＋`#D71921` UI・単一トレイ常駐・単一自動起動・共有 WASAPI 音声キャプチャへ統合。
- **Android 版 `EpiGlyphStudio`（`PROVEN`、[spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) `v2.0.2`）**：`spacewar-glyph` の C++17 コアを NDK 流用して LineageOS 24.0 + KernelSU（`/sys/class/leds/aw210xx_led`）へ移植、実機配線 `wiring=7`・ドットマトリクス OLED UI・Playback Capture＆`SCALING_MODE_AS_PLAYED` Visualizer 滑らか化まで実装・リリース済み。
