[English](oss-roadmap.md) | 日本語


# 完全オープンソース・独自ドライバ化ロードマップ — spacewar (SM7325)

スナップショット：**2027-01-02**、Nothing Phone (1) A063 / SM7325（`spacewar`）、**Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）**双方で全ハードウェア実機検証済み。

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
| **UEFI / ACPI** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 全 8 コア・サイレント BGRT UEFI（`v38 RELEASE` `a8ca635`、**26H2 `10.0.26100.10248`＋22H2 両対応 KEP**、`UfsGuardDxe` `fPowerOnWPEn=1`）＋ DSDT `v36` |
| **UFS 3層ストレージ防御** | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) | OS `DisableDeleteNotify=1`＋Boot-Start KMDF `EpiUfsGuard.sys`（UNMAP 遮断＆LUN 1〜5 書込禁止）＋UEFI `fPowerOnWPEn=1`＋JEDEC `bPreEOLInfo` 監視（**22H2 ＆ 26H2** 実機確認済） |
| **表示・WDDM 2.2 GPU** | [Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki) | `v20.0.2.211`＋FL 12.0 UMD（**22H2 ＆ 26H2** 実機検証済）：60/90/120 Hz DWM、**D3D11＋ネイティブ標準 D3D12 FL 12.0**（`D3d12Apps=*`、Tiled Resources Tier 2＋HW PRR）、OS 全体 Vulkan 1.3 ICD/WSI＋Sparse VMA＋Turnip ゾンビ BO キュー、`vkd3d-proton v3.2`、動的 SoC/パネルプロファイル、`W-7b-2` 時間差 PoFx F1 ディープスタンバイ、`W-5a` CB0 自動復旧 |
| **タッチパネル** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | `v24.0.0.8`：6 MHz `EpiSpi`＋`GpioInt` IRQ による 10 点マルチタッチ、画面連動スリープ復帰、DT2W＋`EpiSensors` 近接ポケット保護 |
| **内蔵オーディオ（スピーカー・受話口・マイク＆VoLTE Q6Voice）** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | `v1.3.0.6` PortCls WaveRT＋Q6Voice CVD 2.4（`MVM/CVS/CVP` Passive Dual-Control）：デュアル TFA9873 スピーカー、上部受話口（`0x34`）Receiver 修正、WCD9385 デュアルマイク、実回線 VoLTE 通話音声 |
| **Glyph LED** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) / [Android](https://github.com/frost-1256/spacewar-glyph-android) | `v1.0.0.5` AW21018 KMDF/VHF `LampArray`（400 kHz `EpiI2c`、`wiring=7`）＋`EpiGlyphStudio`＋LineageOS 24.0 移植版 |
| **QUPv3 GENI 全 3 バス（I²C / UART / GPI+SPI）** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | 独自 OSS 5 ドライバ（`EpiI2c v1.0.0.9`・`EpiI2cSpb v1.0.0.11`・`EpiUart v1.0.0.11`・`EpiGpi v1.0.0.7`・`EpiSpi v1.0.0.8`）：純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除（`VOTE2` 書込ゼロ・全コントローラ D3 アイドル対応） |
| **センサー（ADSP SSC）** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | `EpiSensorRpc` FastRPC ファイルサーバー＋UMDF2 `SensorsCx`（`EpiSensors v1.0.0.1`）：加速度・ジャイロ・地磁気・照度・近接＆360° 自動回転 |
| **GNSS / GPS（MPSS QMI `LOC`）** | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) | `EpiGnss v1.0.0.3` UMDF 2.31（`ACPI\QCOM0A6C` → `GUID_DEVINTERFACE_GNSS`）：`qcgnss.dll` を置換、20〜22 衛星・精度 15.6〜22 m・ウォーム 4.3 秒 TTFF・A-GNSS 時刻＆位置注入を実機実証済み |
| **NFC（NXP NCI 2.0 / `NfcCx`）** | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) | `EpiNfc v1.0.0.2` UMDF 2.31＋`NfcCx0102`（`EpiI2cSpb v1.0.0.9` `IC10 0x28`＋SSDT）：`ProximityDevice`・PC/SC `Microsoft IFD 0`・NFC-A ISO-DEP＆NFC-F T3T（FeliCa）検出を実機実証済み |
| **Hexagon CDSP / NPU（FastRPC＋MCDM＋QNN EP）** | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) | `EpiCdsp v1.0.0.9`＋**`EpiNpu v1.0.0.1` MCDM**（WDDM 2.6 `NpuCancelCommand` プリエンプション対応）＋`libcdsprpc.dll`（QNN HTP v68 全 27 API＆Node-0 自動計測）：SMMU CB `13/13` 安全、Root/Signed/Unsigned PD、HVX（`3.12 GB/s`）＆HMX AI 畳み込み（`262.7 µs/iter`）、デバイスマネージャー「ニューラル プロセッサ」・DXCore NPU・タスクマネージャー NPU 稼働率（`99.2%`）実機実証済み |
| **Venus VPU ハードウェア動画デコード/エンコード・D3D11VA＆Media Foundation MFT** | [spacewar-venus](https://github.com/frost-1256/spacewar-venus) / [Akatsuki](https://github.com/frost-1256/akatsuki) | `EpiVenus v1.0.0.18`（ABI v5・`OUTPUT_ORDER_DECODE`・`VenusSocProfile`・最大 4 セッション同時デコード・`CB14 CP_NP`＋`MP_ASSIGN` ARP による H.264/HEVC HW エンコード）＋`EpiVenusMft.dll`（`MF_SA_D3D11_AWARE` DXGI NV12）＋Akatsuki SoC 非依存 D3D11VA（`DXGI_FORMAT_NV12`・`ID3D11VideoProcessor`・VP9/H.264/**HEVC Main**）：100% ビット完全一致・1080p60 64.3/85.4 fps・**Chrome 4K HW デコード**＆32.2/32.4 fps HW エンコード往復実機実証済 |
| **ハプティクス（PM8350B LRA）** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | `EpiHaptics v1.0.0.3`（SPMI Arbiter v5）：170 Hz LRA タップ／打鍵振動＆音楽キック連動 |
| **USB-C PD / OTG・Qi・温度・PMIC GLINK** | [spacewar-port](https://github.com/frost-1256/spacewar-port) | `EpiPmicGlink v1.0.0.1`（`qcpmicglink7325.sys` 完全置換）＋`EpiPort v1.0.0.8`（`EpiFlash` 昇圧相互保護付）：27ch TSENS・Qi 受信・5 W バッテリーシェア・実測 VBUS/IBUS・mA 制限・50〜100% 上限・バイパス給電・自動 OTG |
| **3眼カメラ＆PM8350C フラッシュ** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | `EpiFlash v1.0.0.3`＋`EpiCam v1.0.1.0`＋`EpiCamAvs v1.0.0.9`：Windows 11 ネイティブ 3眼 AVStream（50 MP QSC 付 / 16 MP / 4K30 / 1080p60 / 120fps）、モード切替 3A/VCM 引き継ぎ付 3段階 AF（静止画緑変＆シャッター時ボケ完治）、PM8350C フラッシュ＆トーチ |
| **画面内光学指紋認証（Windows Hello）** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | `SpacewarFpWbdi v1.0.0.4`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe`（WinUI 3）：設定 20/20 登録・UAC・スワイプ無しロック画面即解除（`TokenUIAccess=1`）・省電力 QUP1 リース・Android 非干渉 QSEE FS |
| **携帯モデム・単独電話＆SMS アプリ（LTE / 5G NR / DSDV VoLTE / SMS）** | [spacewar-modem](https://github.com/frost-1256/spacewar-modem) / [spacewar-phone](https://github.com/frost-1256/spacewar-phone) / [spacewar-messages](https://github.com/frost-1256/spacewar-messages) | **Stage 0〜3D＋DSDV 実機開通**：`SpacewarModem` 自動起動＋`EpiRmtfsMem`＋CoW `epirmtfs`＋`EpiIpa v1.0.0.14`＋`epiipaqmi`＋`EpiMbb v1.0.0.28`（Dual-SIM・MO/MT SMS `WMS`・5G NR EN-DC）＋`epiimsd`（DSDV `sub=0`+`sub=1` VoLTE/SMSoIP＋自動 `EpiAudioVoice`＋Dual-SIM SMS IPC）＋単独 WinUI 3 **`SpacewarPhone`**＆**`SpacewarMessages`**（Fluent 2 / Nothing OS テーマ切替） |
| **統合コントロールセンター** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | `Spacewar Manager v1.0.0.12`：7 タブ Nothing OS 風 UI＋WinRT Dual-SIM 切替、UFS 3層防御＆JEDEC 健康状態、診断（OSS QUPv3・指紋認証・UFS）、DT2W、PMIC 昇圧インターロック、スリープ時 AudioHub 自動停止、60/90/120 Hz、DWM 再起動 |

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
3. **QUPv3 GENI I2C / UART / GPI+SPI（全 3 バス [spacewar-qup](https://github.com/frost-1256/spacewar-qup) で `PROVEN`！）**：`qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` を完全置換・Driver Store から削除済み。独自 `AeoB`＋KMDF `PoFx` 登録と `VOTE2` (`0x00152008`) 書き込みゼロ（全バイナリ `PAGE_READONLY`）を徹底し、`EpiI2c v1.0.0.9`＋`EpiI2cSpb v1.0.0.11`（`0.1`/`0.2`/`1.1`・560 B NFC 転送・デッドロック対策済 `QUP1 SE6` 指紋ウェイクリース・全 I²C 脱ビットバンキング）、`EpiUart v1.0.0.11`（`COM1` 全 8 ゲート＆WCN6750 BT `COM2`・`UAR8` ウェイク IRQ）、`EpiGpi v1.0.0.7`＋`EpiSpi v1.0.0.8`（`SP14` 48 MHz DFS Lv2 `CONFIG0.D2=0x00020008`、FT3680 6 MHz フルデュプレックス平均 `~605–643 µs`・エラー 0）すべて実機コールドブート検証＆Modern Standby 中 D3（`0.00s`）アイドル済み。

### Tier 3 — Qualcomm IPC・共有メモリ・サブシステムローダ基盤（`PLANNED`）
ADSP・WPSS・CDSP・MPSS すべてが共有する心臓部。ここを書き直すと `qcipcc` / `qcsmem` / `qcglink` / `qcpil` / `qcsubsys` / `qcrpen` / `qcipcrouter` を丸ごとプロプラ 0 本で置き換えられる：
1. **IPCC + SMEM + SMP2P**：Linux `qcom-ipcc` / `qcom/smem` / `qcom/smp2p` 相当。
2. **GLINK SMEM トランスポート**：Linux `qcom_glink_smem` 相当。OSS Audio / OSS Battery / OSS Modem の共通下回りになる。
3. **PIL / PAS サブシステムローダ**：Linux `qcom_q6v5_pas` 相当（Akatsuki の SMC 基盤を流用した TZ PAS 認証・ELF ローダ・SSR 復旧）。
4. **QRTR（Qualcomm IPC Router）**：Linux `net/qrtr` 相当（Modem / Sensors / Thermal / GNSS の QMI 通信基盤）。

### Tier 4 — 電源・バッテリー残量・USB-PD / UCSI・ワイヤレス充電・熱制御（`EpiPmicGlink・Qi/逆充電・TSENS PROVEN` / `BattC・Windows 熱管理 PLANNED`）
- **PMIC GLINK 置換・Qi ワイヤレス・リバース充電・TSENS（`PROVEN`、[spacewar-port](https://github.com/frost-1256/spacewar-port) `EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`）**：`ACPI\QCOM0A8E`（`qcpmicglink7325.sys`）の独自 OSS 完全互換置換（全 19 IOCTL＋`qcabd`/ACPI 互換＋バッテリー符号バグ修正）により、SM7325 TSENS 全 27ch 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（`STWLC38` `WLS_BOOST_EN`＋カーネル間 `EpiFlash`/USB-PD 衝突保護）、USB 実測 VBUS/IBUS、mA 直指定充電制限（最大 `6547 mA`）、50〜100% 上限、ハードウェア給電パススルー、USB-C OTG 自動切替を実機達成。
- **残タスク（`PLANNED`）**：任意での `qcbattminiclass`（`BattC`）OSS 置換、Windows Thermal Framework 連携（`TSENS` / `LMh`）。

### Tier 5 — Bluetooth・センサー・GNSS・NFC・Glyph LED・ハプティクス（`センサー＆GNSS＆NFC＆Glyph＆ハプティクス PROVEN` / `BT PLANNED`）
- **Glyph LED（`PROVEN`、[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`）**：Awinic AW21018（`0x20`、400 kHz ハードウェア `EpiI2c`＋GPIO18 EN）→ Windows VHF `LampArray`（動的ライティング・実機配線 `wiring=7` 同期済み）＋ `EpiGlyphStudio`（`v1.0.0.6`）。
- **センサーハブ（`PROVEN`、[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`）**：独自 OSS FastRPC `apps_std` ファイルサーバー（`EpiSensorRpc`）＋ QMI/SSC protobuf UMDF2 `SensorsCx`（`EpiSensors`）で加速度・ジャイロ・地磁気・照度・近接（360° 自動回転・自動輝度）を公開。
- **ハプティクス（`PROVEN`、[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`）**：SPMI Arbiter v5 経由の PM8350B HV Haptics（`0x3F0`/`0x3F1` EE0 ＋ 読み取り専用 `0x3F2` EE3）→ `EpiHaptics.sys` ＋ `EpiHapticsStudio`（画面タップ／打鍵振動、最大 30 回/秒音楽キック連動、`Vrms`・ウォッチドッグ保護）。
- **ダブルタップで画面復帰（DT2W）＋近接センサー連携ポケット誤動作防止（`PROVEN`、[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) `v24.0.0.8`＋[spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.10`）**：画面消灯時に FocalTech `FT3680` 低電力ジェスチャ待機（`0xD0 = 0x01`、`0xD3` から純正 `0x25` タップ 2 連 40〜600 ms ＆ `0x24` を検出）で `PoSetSystemState` 画面復帰を実現し、`EpiSensors`（`PKEY_SensorData_ProximityDetection`）でポケット内誤復帰を抑止（`Spacewar Manager` システムタブにトグル搭載）。
- **GNSS / GPS（`PROVEN`、[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `v1.0.0.3`）**：`ACPI\QCOM0A6C` 上の `qcgnss.dll` を置換する UMDF 2.31 ドライバ（MPSS QMI `LOC (0x10 v2)` / `\\.\IPC` → Windows Location Service `lfsvc` `GUID_DEVINTERFACE_GNSS`、A-GNSS UTC 時刻＆粗位置注入対応）。`Windows.Devices.Geolocation.Geolocator` にて `Source=Satellite`・20〜22 衛星捕捉・精度 `15.6〜22 m`・`PDOP=1.4 / HDOP=1.2 / VDOP=0.8`・コールド 19.4 秒／ウォーム 4.3 秒 TTFF を実機実証済み。
- **NFC（`PROVEN`、[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `v1.0.0.2`）**：`EpiI2cSpb v1.0.0.9`（`IC10 0x28`・560 B 転送）＋ SSDT（`ACPI\NXP1001`）上の UMDF 2.31＋Windows 標準 `NfcCx0102` NCI 2.0 ドライバ。`ProximityDevice`・PC/SC `Microsoft IFD 0` スマートカードリーダー・NFC-A ISO-DEP（タッチ決済クレカ／IC カード＋認識音）・NFC-F T3T（FeliCa）検出を実機実証済み。
- **Bluetooth（`btqca` / HCI UART、`PLANNED`）**：QUPv3 UART 上の Linux `hci_qca` 相当 → Windows `BthMini` / `SerCx2`。

### Tier 6 — カメラパイプライン・フラッシュ・Hexagon CDSP/NPU・ハードウェア動画コーデック（`3眼カメラ＆フラッシュ＆CDSP Stage 1〜3A＆Venus デコード/エンコード＆HEVC D3D11VA PROVEN` / `DirectML UMD・ゼロコピー任意拡張`）
- **3眼カメラ＆PM8350C フラッシュ（`PROVEN`、[spacewar-camera](https://github.com/frost-1256/spacewar-camera) `EpiFlash v1.0.0.3`＋`EpiCam v1.0.1.0`＋`EpiCamAvs v1.0.0.9`）**：Titan CAMCC・CCI0/1・CSIPHY0/2/3（D-PHY / 3トリオ C-PHY）・Lite0 CSID/VFE WM0（64 KiB ヘッダ専用ページ＋`qcsmmu7325` `CB19` Stage-1）の独自 OSS ドライバにより、Windows 11 標準カメラで Front `IMX471`（16 MP）・Rear Wide `IMX766`（50 MP 工場出荷 QSC `0x1E30→0xC800` / 4K30 / 1080p60 / 120fps プロファイル）・Rear UW `S5KJN1`（50 MP Quad-Bayer / 4K30 / 1080p60）、`AK7377`/`DW9800W` 3段階精密 AF、無発振 AE/AWB、PM8350C ネイティブフラッシュ＆トーチ（`EpiPort` 昇圧相互保護付）をすべて実機達成。
- **ハードウェア動画デコード/エンコード・D3D11VA＆Media Foundation MFT（`qcom,venus@aab0000`）**：
  - **Stage 0〜2（`PROVEN`、[spacewar-venus](https://github.com/frost-1256/spacewar-venus) `EpiVenus v1.0.0.18`＋`epivenusctl.exe`＋`EpiVenusMft.dll`＋[Akatsuki](https://github.com/frost-1256/akatsuki) `epiumd_vk.dll` D3D11VA）**：SoC プロファイル分離済 `VenusSocProfile`・キャッシュ OPB＋`METHOD_OUT_DIRECT`・`OUTPUT_ORDER_DECODE`・AppContainer `GUID_DEVINTERFACE_EPIVENUS` ABI v5 の独自 OSS KMDF ドライバ ＋ D3D11 対応 `IMFDXGIDeviceManager` 非同期 MFT（`MF_SA_D3D11_AWARE`・マルチフレームパイプライン） ＋ SoC 非依存 Akatsuki `epiumd_vk.dll` `DXGI_FORMAT_NV12` / Y・UV SRV / `ID3D11VideoProcessor` / D3D11VA（**`VP9_VLD_PROFILE0`・`H264_VLD_NOFGT`・`HEVC_VLD_MAIN`**〔VPS/SPS/PPS 合成＋スライスヘッダ SPS-RPS インライン化〕、VPU 未搭載端末は自動フォールバック）。**H.264 / HEVC / VP9 720p 100% ビット完全一致**、1080p60 **H.264 `64.3 fps` / HEVC `85.4 fps`**（CLI）・**45.8/47.6 fps**（MFT）、`epivideotest` **14/14 PASS**（`decoderProfileCount=3`）、および **Google Chrome（`chrome.exe`）最大 4096×2160 HW 動画デコード**をクロック／GDSC リークゼロで実機実証済み。
  - **Stage 3A＆3B（`PROVEN`、2026-12-31、`EpiVenus v1.0.0.18`）**：最大 4 セッション同時 VPU デコード（`WDFFILEOBJECT` 単位回収・参照カウント付コア起動停止、H.264＋VP9 同時 `multi-test` ビット完全一致 PASS）および **H.264 / HEVC ハードウェア動画エンコード**（`IOCTL_EPIVENUS_ENC_*`、保護 ARP `INTERNAL_PERSIST` 用 `CB14 CP_NP` 専用 VCM＋QcTrEE SiP `MP_ASSIGN` `VMID 3→11`／回収 `11→3`、`CBmask=0x4C00/0x7C00`）を実機達成 — OPP 0（133 MHz）で **H.264 720p `32.2 fps`・HEVC 720p `32.4 fps`** → 30/30 HW デコード往復 PASS・リークゼロ。将来の任意拡張：CB10 OPB → GPU VA ゼロコピーインポート、10-bit `P010` / Vulkan Video。
- **CDSP / Hexagon NPU（`FastRPC` → Windows NPU / MCDM）**：
  - **Stage 1（`PROVEN`、[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) `EpiCdsp v1.0.0.9`）**：GLINK 経由の独自 OSS FastRPC ドライバ（`EpiCdsp.sys`、`Class=System`、`CdspSocProfile`）＋`libcdsprpc.dll`＋`epicdspctl`（SMMU `CB25..CB37` `13/13` 安全、`adsp_default_listener` `apps_std`＋`apps_mem` `INIT_MMAP`/`INIT_MUNMAP`、Root-PD・Signed User-PD `libsysmonquery_skel.so` `0`＆`libbenchmark_skel.so` `benchmark_get_hvx_units = 512`・Unsigned User-PD `fastrpc_shell_unsigned_3`・`libcdsprpc.dll` ABI すべて実機実証済み）。
  - **Stage 2（`PROVEN`、[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) `EpiNpu v1.0.0.1` — Windows NPU 表示・稼働率監視＆プリエンプション）**：独自 **MCDM WDDM 2.6（`Class=ComputeAccelerator` / `ComputeOnly=1`）ミニポート**（`EpiNpu.sys`＋`epinpu_umd.dll`、`DXCORE_HARDWARE_TYPE_ATTRIBUTE_NPU` 登録、2 ノード Compute+Copy/Paging、2 段 CPU_VIRTUAL `GpuMmu`、WDDM 2.6 MCDM プリエンプション用 **`NpuCancelCommand`** 実装、FP 命令 0）を実機開通。Windows 11 デバイスマネージャー（「ニューラル プロセッサ」）、`DXCore`、およびタスクマネージャー **「NPU」稼働率グラフ（実 Hexagon 770 HMX+HVX 実行と同期して `99.2%` 稼働）** を実機実証済み。
  - **Stage 3A（`PROVEN`、2026-12-31 — ONNX Runtime QNN EP FastRPC ABI＆自動稼働率計測）**：`libcdsprpc.dll`（`KERNEL32.dll` のみ依存）を `onnxruntime-qnn`（`QnnHtpV68Stub.dll`＋`libQnnHtpV68Skel.so`）向け **全 27 Qualcomm FastRPC エクスポート**へ拡充（`ARCH_VER=0x68` / `VTCM=4 MiB` / `4×128B HVX` / `HMX` / `UNSIGNED_PD=1`）し、フェイルオープン **`EpiNpu` Node-0 タスクマネージャー NPU 自動計測**（`EPINPU_DISABLE_TELEMETRY=1` で無効化可）を統合 — `epiqnnprobe.exe` で全 27 API・HMX+HVX 500 iter・Node-0 自動増分（`+6 jobs, +111.8 ms`）を実機実証済み。将来の任意 Stage 3B：`epinpu_umd.dll` への DirectML メタコマンド UMD（`OpenAdapter12`）。

### Tier 7 — 超大型ボス枠：Wi-Fi・携帯モデム＋VoLTE・画面内指紋認証（`画面内指紋認証 PROVEN` / `モデム Stage 3D DSDV VoLTE+SMS PROVEN` / `Wi-Fi PLANNED`）
1. **Wi-Fi（WCN6750 — `ath11k` 移植、`PLANNED`）**：`sarv2-allow` パッチ済み公式 `qcwlan` の完全置換。Linux `ath11k`（QMI / CE / HT・VHT・HE / SNOC トランスポート）を Windows `NetAdapterCx` / `WiFiCx` へ移植。
2. **携帯モデム ＋ IMS / VoLTE ＋ Dual SIM DSDV（`Stage 0〜3D PROVEN`、`spacewar-modem`＋[spacewar-phone](https://github.com/frost-1256/spacewar-phone)＋[spacewar-messages](https://github.com/frost-1256/spacewar-messages)）**：Akatsuki 流独自オープンソース実装のラスボス枠：
   - **Stage 0（`PROVEN`、2026-12-30）**：独自 KMDF `EpiRmtfsMem.sys v1.0.0.3`（3-VMID `{HLOS(3), MSS_MSA(15), NAV(0x2B)}`＋前後 4 KiB XPU ガードページ）＋ SSR 耐性 Copy-on-Write `epirmtfs.exe`（UFS LUN 5 書き込みゼロ）＋ `epimodemprobe.exe`。
   - **Stage 1A〜1C（`PROVEN`、2026-12-30）**：独自 KMDF **`EpiIpa.sys v1.0.0.14`**（IPA v4.11 PAS 15 `yupik_ipa_fws.elf` 認証・アクティブ時 GSI/PoFx F1/P1＋MMUI 電源遮断・`qcsmmu7325` MMUI・SMP2P `ipa`・AP EE0 GSI リング `ep=7/9/2/16`・8B QMAPv5 Generic(4) UL/DL DMA）＋ **`epiipaqmi.exe`**（`QMI_IPA 0x0031` `result=0`）＋ **`EpiMbb.sys`**（`qcipcrouter7325.sys` 直接 KMDF `QUERY_INTERFACE` 上の `MBBCx 1.0`＋`NetAdapterCx 2.2`）。**実 4G LTE** でデュアルスタック IPv4＋IPv6 通信を開通。
   - **Stage 2〜2.5（`PROVEN`、2026-12-31）**：`SpacewarModem`（`epimodemd.exe`）コールドブート自動起動サービス、**`EpiMbb.sys v1.0.0.28`** Dual-SIM（`Spacewar Manager v1.0.0.12` からの WinRT `MobileBroadbandSlotManager` 切替）、`MBIM_UUID_SMS` ↔ QMI `WMS`（`0x05`、専用 `kPortWms` 着信リング、Windows 11 標準通知＆単独 WinUI 3 **`SpacewarMessages`** での実回線 SMS 送受信を確認）、5G NR NSA/SA EN-DC（`NAS 0x4D`＋`MBIM_RSRP_SNR_INFO`）。
   - **Stage 3A〜3D＋DSDV（`PROVEN`、2026-12-31）**：**`epiimsd.exe`** AP 側 `QMI_IMSDCM (0x0302)` CSI サーバー（`WDS BIND_MUX -> BIND_SUB`＋`OPT 0x31/0x35`）＋両スロット `IMSA`/`VOICE` 監視により **デュアル SIM 同時 VoLTE（`sub=0`＋`sub=1` 両方 `VoIP=FULL_SERVICE` / `SMSoIP=FULL_SERVICE`）** を達成し、通話状態連動で **`EpiAudio.sys v1.3.0.6`** の CVD 2.4 Q6Voice（`MVM/CVS/CVP` Passive Dual-Control `0x11327`、CVP API v2 `0x1328F/0x1328E`、ステレオ MFC `0x10912`、`VoiceInterlock`、スピーカー `0x34+0x35`＆上部受話口 `0x34`）を `\\.\EpiAudioVoice` 経由で全自動制御、単独 WinUI 3 ARM64 アプリ **[SpacewarPhone](https://github.com/frost-1256/spacewar-phone)**（Fluent 2 / Nothing OS テーマ切替）と `\\.\pipe\SpacewarPhone` で連携。
3. **画面内光学指紋認証（`Goodix GW9578` QSEE Bridge ＋ ネイティブ Windows Hello WBF、`PROVEN` — Stage 0〜3 全完了、[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)）**：`UniXNU/NativeTouchID` の QSEE TA ブリッジ設計に着想を得て、TZ 保護された `QUP1 SE6` を Windows から直接叩くのではなく、**`SpacewarFpWbdi.sys v1.0.0.4`** が `QcTrEE` の `PassThroughService`（`0x32000101`/`0x32000203`）＋ `< 4 GiB` `MemShareService` SMB 経由で純正署名済み **`goodixfp64.mbn`** TA（実行時にユーザー所有ファームから再結合・リポ非収録）を TrustZone へロードし、カーネル内自前リスナーで QSEE FS（`0x0A`）と GPFS/FTS（`0x7000`）を Windows NTFS 上に完結処理する（純正 `QcTrEE\Parameters\FSListener = 0` のまま・Android の `persist`/`userdata`/RPMB は一切非干渉、`EpiI2cSpb v1.0.0.10+` が `qcpep` `AeoB` 経由で省電力 `QUP1 SE6` ウェイクリースを供給し D0Exit で電源遮断・`IC10` D3 アイドル両立）。**`SpacewarEngineAdapter.dll`**（WBF V3・`/INTEGRITYCHECK`・SHA-256/SHA-1 OID・孤立 TA スロット自動掃除、Windows 純正 `WinBioSensorAdapter.dll`/`WinBioStorageAdapter.dll` と連携）および **`SpacewarFodOverlay.exe`**（LocalSystem サービス→Session-N `TokenUIAccess=1` `ZBID_UIACCESS` ブローカー→WinUI 3 / Fluent 2 調 32-bit ARGB オーバーレイ、4方向画面回転対応、SDR 100% 純白発光）との組み合わせにより、**Windows 11 設定からの 20/20 登録・UAC・ロック画面時計カーテン上からのスワイプ無し即解除（141〜188 ms）** まで全段実機達成した。

### Tier 8 — Akatsuki GPU / 表示の残マイルストーン（`v20.0.2.211＋FL 12.0 で 22H2 ＆ 26H2 の spacewar 目標すべて PROVEN`）
- **完了（`PROVEN`、`v20.0.2.194`〜`v20.0.2.211`＋FL 12.0 UMD、Windows 11 22H2 ＆ 26H2 `26300.10253` 実機検証済）**：
  - **60 / 90 / 120 Hz 動的リフレッシュレート**（`EpiDsiBoost=2`、`7.59 ms`）、永続 **`VkPipelineCache`**、W-2b `SlowSubmit` 解消、**W-5a CB0 自動 Warm Restart 復旧＋Turnip 遅延ゾンビ BO キュー**（GPU 4,352/4,352・失敗 0）、および **Chrome / Electron 向け `epiumd_vk.dll` 高速化＆`PagingFenceValue` 同期修正**（`epid3dtest` 45/45 720 ms / `many_objects` 16 ms = 27.4×）。
  - **Milestone A & B（`PROVEN`）**：OS 全体 Vulkan 1.3 ICD & Win32 WSI ＋ 無改変 **`vkd3d-proton v3.2`**（116.1 FPS）＋ **Turnip Sparse VMA & SMMU HW PRR**（`prr=1`、`epivkprobe --sparse-prr-test` 4/4 PASS）。
  - **Milestone D / Phase 5（`M5.0`〜`M5.4`＋ネイティブ FL 12.0 `PROVEN`、`0faf658`）**：ネイティブ WDDM 2.2 D3D12 UMD（**`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`**）および D3D11 UMD（**`epiumd_vk.dll`**）を正式 **Feature Level 12.0** へ引き上げ（`ResourceBindingTier=2`・Turnip Sparse＋HW PRR による `TiledResourcesTier=2`・`TypedUAVLoadAdditionalFormats=TRUE`、`epid3d12demo.exe --all` 6/6 PASS、OS 全体 `D3d12Apps=*`、`dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`、タスクマネージャー **`DirectX 12 (FL 12.0)`** 実機確認済）。
  - **Milestone E / Phase 6（`M6-1`〜`M6-3` `spacewar` 実機 `PROVEN`）**：動的 SoC/パネルプロファイル選択（`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`）、`EPI_ESCAPE_QUERY_GPU_INFO` Turnip ハンドシェイク、`docs/PORTING_GUIDE.md`。
  - **Milestone C / `W-7b-2` ディープスタンバイ Stage C1〜C3＆時間差遮断（`PROVEN`）**：6 コンポーネント PEP0 整合 PoFx（`G0MD/G4MD/G5MD`）、`EpiDeepStandbyDelaySec`、ウォーム再起動時の残留 SMMU FSR W1C クリア、`VidMem` `PreservedDuringStandby=TRUE`、W-4b 自動復帰（`EpiDeepStandby=3`＋`DelaySec=30` で 10 秒即復帰＋45 秒時間差発動・失敗 0 を確認）。
- **PC ビルド＆テスト署名済みの周辺 OSS ドライバ群（`IN PROGRESS` — 実機検証待ち）**：
  - `EpiAudio v1.2.0.0`（Tier 1 USB-C アナログヘッドセット `FSA4480`＋WCD938x RX）、`EpiGpio`（Tier 2 TLMM）、`EpiBatt`+`EpiThermal`（Tier 4）、`EpiBt`（Tier 5 WCN6750 HCI UART）、`EpiUcsi`+`EpiUsbPhyFilter`（USB-C）。
- **残マイルストーン（`IN PROGRESS` / `PLANNED`）**：バッテリー単体 Modern Standby 待機電力を **-31% 削減（約 `378 mW` → `260.2 mW`）** し DRIPS 制約デバイス 14個中 12個を `0.00s` 化済み（残り HW DRIPS `0%` 要因は ETW で純正 `URS0` 1 Hz D0/D3 バタつき＋`qcpep` `ARC` veto＋`qcwlan` 周期復帰へ絞り込み）、および他 Adreno 6xx/7xx/8xx WoA 実機での `M6` 検証。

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

## 5. 関連・サイドプロジェクト（`PROVEN`）

- **PC 診断＆復旧ツールボックス（`PROVEN`、[woa-toolbox](https://github.com/frost-1256/woa-toolbox)）**：Rust + egui 製の PC 側診断・修復・GPU 切替・UEFI / GPT 復旧ツール。
- **Android 版 `EpiGlyphStudio`（`PROVEN`、[spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) `v2.0.2`）**：`spacewar-glyph` の C++17 コアを NDK 流用して LineageOS 24.0 + KernelSU（`/sys/class/leds/aw210xx_led`）へ移植、実機配線 `wiring=7`・ドットマトリクス OLED UI・Playback Capture＆`SCALING_MODE_AS_PLAYED` Visualizer 滑らか化まで実装・リリース済み。
