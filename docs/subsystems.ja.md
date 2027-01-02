[English](subsystems.md) | 日本語

# サブシステム別技術メモ

スナップショット：**2027-01-02** — Nothing Phone (1) `A063` / `SM7325`、**Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）**（`Mu-Silicium v38 RELEASE` `a8ca635` ＋ DSDT `v36`）。全体一覧は [STATUS.ja.md](../STATUS.ja.md)、レジスタ／プロトコル詳細は [specs/README.ja.md](specs/README.ja.md)、既知の不具合と復旧手順は [known-issues.ja.md](known-issues.ja.md) を参照してください。

## 1. QUPv3 GENI バス（`spacewar-qup`、`PROVEN`）

- **構成：** [spacewar-qup](https://github.com/frost-1256/spacewar-qup)（`EpiI2c v1.0.0.9`、`EpiI2cSpb v1.0.0.11`、`EpiUart v1.0.0.11`、`EpiGpi v1.0.0.7`、`EpiSpi v1.0.0.8`）。
- **対象範囲：** 純正 `qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` を全 3 バスで完全置換・削除（`0.1`/`0.2`/`1.1` I²C〔560 B NFC 転送＆`qcpep` `AeoB` 経由のデッドロック対策済 `QUP1 SE6` 指紋クロック・ウェイクリース含む〕、`0.5`/`0.7` UART〔Bluetooth `COM2`・`UAR8` ウェイク IRQ・`\\.\EpiUartDiag` 含む〕、タッチ用 `1.5` `SP14` 6 MHz GPI-DMA SPI）。
- **安全＆省電力不変条件：** `GCC` `VOTE2`（`0x00152008`）への書込ゼロ（全バイナリ `PAGE_READONLY`）。クロック・BUSARB は独自 `AeoB`＋KMDF `PoFx`＋`PowerLease` で制御し、全 QUPv3 コントローラが Modern Standby 中 D3（`0.00s`）アイドル。

## 2. タッチ（`spacewar-ft3680`、`PROVEN`）

- **ドライバ：** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（`v24.0.0.8`）。
- **方式と機能：** 6 MHz ハードウェア SPB SPI（`EpiGpi`＋`EpiSpi` `\_SB.SP14`）＋ハードウェア `GpioInt` IRQ（GPIO81、`PASSIVE_LEVEL`）による 10 点マルチタッチ（`GoodFingers=10/10`・62 B QPC タイムスタンプ HID）、画面連動スリープ復帰（`0xA5=0x03`・約 225 ms）、ダブルタップ復帰（`0x25` 2 連 / `0x24`）、`EpiSensors` 近接ポケット保護。ビットバンギングは退避用のみ維持。新規 22H2/26H2 環境では `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin` を配置する。
- **HID 制約：** Tip Pressure は追加禁止（Windows シェル `combase.dll` fail-fast クラッシュ）。レポート変更時はタップ・離し・長押しすべて確認する。

## 3. 内蔵オーディオ＆VoLTE（`spacewar-audio`、`PROVEN`）

- **純正 `qcadcm7325.sys` が使えない理由：** `qcadcm7325` は **GPR / AudioReach**（`adsp_apps`）を話すが、Nothing 純正 ADSP（`ADSP.HT.5.5-00961-LAHAINA-1`）は **APR**（`apr_audio_svc`）のため。
- **構成（`v1.3.0.6`、`ROOT\EPIAUDIO`）：** `\Device\GLINK`（`apr_audio_svc` Q6APR：`Q6Core`/`Q6AFE`/`Q6ADM`/`Q6ASM`、APPS SMMU CB22 `PA | (1<<32)`）上の独自 PortCls WaveRT ドライバ：
  - **スピーカー＆受話口：** デュアル **TFA9873**（`0x34` 左/上、`0x35` 右/下、GPIO101 active-HIGH リセット）を 400 kHz ハードウェア `EpiI2c` で駆動し、純整数 3 段動的保護 DSP と上部受話口単体（`0x34`）Receiver ルーティングを搭載。
  - **マイク＆フルデュプレックス：** **WCD9385** SoundWire TX（`0x03230000`・Reset GPIO83）＋Bolero TX マクロで同時再生録音・1ch 排他（4096 フレーム）／共有録音・デュアルマイクステレオ（**`AMIC3`** メイン＋**`AMIC5`** サブ；`AMIC1` は無音）を実機確認済み。USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は PC ビルド済（`v1.2.0.0`）で実機検証待ち。
  - **VoLTE 通話音声：** **CVD 2.4 Q6Voice**（`\\.\EpiAudioVoice` 経由で `epiimsd` が自動制御する `MVM`/`CVS`/`CVP` Passive Dual-Control）により、スピーカー（`0x34+0x35`）＆上部受話口（`0x34`、`TFA9873 status1=0xE043`）双方で実回線 VoLTE 通話発声を検証済み。

## 4. ADSP・電源・Qi 無線充電・USB-C（`spacewar-port`、`PROVEN`）

- **コールドブート ADSP：** DSDT `v35+`（`v36`）で `ADSP._DEP` に `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}` を追加し、`QCOM0A1B`（純正再結合 `spacewar_adsp.mbn`＋`battmgr.jsn`、`WaitForVolStartupAppComplete=0`、Class サブキー `Interfaces = {PIL_TZ, GLINK}`＋`MANU`＋`RPE_RestartingClientList`）を 22H2・26H2 双方でコールドブート起動（`ConfigFlags=0`）可能。*（旧 DSDT `≤ v34b` では無効維持。）*
- **独自 OSS PMIC GLINK ＆ 充電制御：** [spacewar-port](https://github.com/frost-1256/spacewar-port)（`ACPI\QCOM0A8E` の `qcpmicglink7325.sys` を置換する `EpiPmicGlink v1.0.0.1` ＋ `EpiPort v1.0.0.8`）により、純正 ADSP の充電電力符号反転を補正し、27ch TSENS SoC 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（`EpiFlash` とのカーネル間昇圧相互保護付）、実測 VBUS/IBUS、mA 直指定制限（最大 `6547 mA`）、50〜100% 上限、バイパス給電、`UrsCx` USB-C OTG 自動切替を実現。
- **ハードウェア制約：** USB-C は USB 2.0 専用（DP Alt-Mode なし）；休止状態は OFF 維持（`BugCheck 0x124`、[known-issues.ja.md §2](known-issues.ja.md)）；USB-PD 充電器接続前にバッテリーシェアを OFF にすること。

## 5. Wi-Fi ＆ Bluetooth（`PROVEN`）

- **Wi-Fi（`WCN6750`）：** Kodiak パックに対し 2 点が必須：(1) **Nothing Phone (1) 純正署名 `wpss.mbn`＋`bdwlan.elf`＋`regdb.bin`** と UTF-16LE `qcwlan7325.inf` の **`WlanFWVer = "00228"`**（汎用 Kodiak `00816` ファームウェアの混入は TrustZone/PIL 検証に失敗し WPSS `Code 43` `0xC000009E` になるため不可）、(2) **`sarv2-allow`** パッチ（[patches/README.ja.md](../patches/README.ja.md)）による純正 `bdwlan.elf`（SAR v2）許可。[tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で自動化済み。
- **Bluetooth（`BTH0`）：** 独自 OSS `EpiUart`（`COM2`、`QUP0 SE7`）上で稼働。`Mu-Silicium v38 RELEASE` 同梱の DSDT `v36`（`v21+` の `BTH0`/`FTSX3680` Serial Bus `RevisionID` `2→1` 修正を含む）で Code 10 を解消。

## 6. Glyph LED・センサー・ハプティクス（`PROVEN`）

- **Glyph LED（[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`）：** Awinic **AW21018**（`0x20`・400 kHz ハードウェア `EpiI2c`・GPIO18 EN）を 15 ゾーン Windows 11 動的ライティング VHF `LampArray`（`wiring=7`・市販相当 `GlobalCurrent=0xA0`・チャネル別電流上限）として公開。
- **センサー（[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`）：** 独自 FastRPC ファイルサーバー（`EpiSensorRpc`、APPS SMMU CB38；22H2/26H2 では `Services\EpiSensorRpc\Parameters\AutoAttach=1` を維持）＋UMDF2 `SensorsCx0102`（`EpiSensors`）で `ICM4x6xx` 加速度／ジャイロ、`MMC56x3x` 地磁気、`STK32660` 照度／近接を公開（360° 自動回転＆ポケット誤動作防止）。
- **ハプティクス（[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`）：** SPMI Arbiter v5（`0x50020000`、`HAP_CFG/PTN` EE0 ＋ 読取専用 `HAP_BOOST` EE3）経由の PM8350B 170 Hz LRA。タップ／打鍵振動、音楽キック連動、`Vrms`・ウォッチドッグ保護を搭載。

## 7. カメラ＆フラッシュ（`spacewar-camera`、`PROVEN`）

- **構成：** [spacewar-camera](https://github.com/frost-1256/spacewar-camera)（`EpiFlash v1.0.0.3`＋`EpiCam v1.0.1.0`＋`EpiCamAvs v1.0.0.9`）。Titan CAMCC・CCI0/1・CSIPHY0/2/3・Lite0 CSID/VFE WM0（`qcsmmu7325` `CB19`＋64 KiB 専用ヘッダページ）を独自駆動。
- **機能：** Windows 11 ネイティブ 3眼 AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場出荷 QSC 付、Rear UW `S5KJN1` 50 MP、4K 30fps / 1080p 60fps / 120fps）、モード切替 3A/VCM 引き継ぎ付 `AK7377`/`DW9800W` 3 段階 AF、無発振 AE/AWB、PM8350C フラッシュ＆トーチ（LED 0 ch 0+3、`EpiPort` 逆充電昇圧相互保護付）。`EpiCam` と `EpiCamAvs` は同時起動禁止；**静止画の緑変＆シャッター時ピントボケは `v1.0.0.9` で完治**。

## 8. 画面内指紋認証 / Windows Hello（`spacewar-fingerprint`、`PROVEN`）

- **構成：** [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)（`SpacewarFpWbdi v1.0.0.4`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe` WinUI 3）。
- **方式：** `QcTrEE` `PassThroughService`＋`< 4 GiB` SMB 経由でユーザー抽出の純正 `goodixfp64.mbn` をロードし、QSEE FS（`0x0A`/`0x7000`）をカーネル内リスナーで Windows NTFS 上に完結処理（`FSListener=0` 維持で Android `persist`/`userdata`/RPMB 完全非干渉、`EpiI2cSpb v1.0.0.10+` が省電力 `QUP1 SE6` ウェイクリースを供給し D0Exit で電源遮断・`IC10` D3 アイドル両立）。22H2・26H2 双方で設定 20/20 登録・UAC・スワイプ無しロック画面即解除（`TokenUIAccess=1`、141〜188 ms）を実機確認済み。

## 9. 携帯モデム・電話＆SMS（`spacewar-modem` / `spacewar-phone` / `spacewar-messages`、Stage 1C〜3D＋DSDV `PROVEN`）

- **構成：** [spacewar-modem](https://github.com/frost-1256/spacewar-modem)（`SpacewarModem` / `epimodemd` 自動起動＋`EpiRmtfsMem v1.0.0.3` 3-VMID `{HLOS, MSS_MSA, NAV}`＋XPU ガードページ＋CoW `epirmtfs.exe` UFS LUN 5 書込ゼロ＋`EpiIpa v1.0.0.14` アクティブ時 GSI/PoFx F1/P1＋MMUI 電源遮断＋`epiipaqmi.exe`＋`EpiMbb v1.0.0.28` Dual-SIM・MO/MT SMS `WMS`・5G NR EN-DC＋`epiimsd.exe` `QMI_IMSDCM 0x0302` DSDV＆自動 `\\.\EpiAudioVoice`）＋単独 WinUI 3 **[spacewar-phone](https://github.com/frost-1256/spacewar-phone)**（`SpacewarPhone`）＆ **[spacewar-messages](https://github.com/frost-1256/spacewar-messages)**（`SpacewarMessages`）。
- **状況：** 実 4G LTE デュアルスタック通信・WinRT SIM1/SIM2 切替・実回線 SMS 送受信（GSM-7/日本語 UCS-2/UDH）・デュアル SIM 同時 VoLTE（`sub=0`＋`sub=1` 両方 `VoIP`/`SMSoIP` `REGISTERED`）・全自動 VoLTE 通話音声を実機実証済み。起動時は `AMSS`（`QCOM0A1C`）の `ConfigFlags=1` を維持する。

## 10. GNSS ＆ NFC（`spacewar-gnss` / `spacewar-nfc`、`PROVEN`）

- **GNSS / GPS（[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `EpiGnss v1.0.0.3`）：** `ACPI\QCOM0A6C` 上の `qcgnss.dll` を置換する UMDF 2.31 ドライバ。MPSS QMI `LOC (0x10 v2)`（`\\.\IPC`）経由で Windows Location Service（`lfsvc`）へ `GUID_DEVINTERFACE_GNSS` を公開し、A-GNSS UTC 時刻＆粗位置注入に対応（`Source=Satellite`、20〜22 衛星、精度 15.6〜22 m、コールド 19.4 秒／ウォーム 4.3 秒 TTFF）。
- **NFC（[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `EpiNfc v1.0.0.2`）：** `EpiI2cSpb`（`IC10 0x28`・560 B 転送）＋ SSDT（`ACPI\NXP1001`）上の UMDF 2.31＋Windows 標準 `NfcCx0102` NCI 2.0 ドライバ。`ProximityDevice` および PC/SC `Microsoft IFD 0` を公開（NFC-A ISO-DEP＆NFC-F T3T FeliCa 実機確認済み）。

## 11. Hexagon CDSP / NPU ＆ Venus VPU（`spacewar-cdsp` / `spacewar-venus`、`PROVEN`）

- **Hexagon CDSP / NPU（[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)）：** `EpiCdsp v1.0.0.9` GLINK FastRPC（`ACPI\QCOM0AB0`、SMMU `CB25..CB37` `13/13` 安全、Class サブキー `Interfaces`＋`RPE_RestartingClientList`）＋ **`EpiNpu v1.0.0.1`** MCDM WDDM 2.6 `ComputeOnly=1`（`Class=ComputeAccelerator`「ニューラル プロセッサ」、WDDM 2.6 MCDM プリエンプション用 **`NpuCancelCommand`** 実装、DXCore NPU、タスクマネージャー NPU 稼働率グラフ連動）＋ `libcdsprpc.dll`（QNN HTP v68 全 27 FastRPC API＆Node-0 自動計測）。ユーザー抽出の `spacewar_cdsp.mbn` と FastRPC シェルが必要。
- **Venus VPU（[spacewar-venus](https://github.com/frost-1256/spacewar-venus) ＋ [Akatsuki](https://github.com/frost-1256/akatsuki)）：** `EpiVenus v1.0.0.18`（ABI v5、キャッシュ OPB、`METHOD_OUT_DIRECT`、最大 4 セッション同時デコード、`CB14 CP_NP`＋TrustZone `MP_ASSIGN` `VMID 3→11` ARP による H.264/HEVC HW エンコード）＋ `EpiVenusMft.dll`（`MF_SA_D3D11_AWARE`）＋ Akatsuki SoC 非依存 D3D11VA（`DXGI_FORMAT_NV12`、`ID3D11VideoProcessor`、VP9/H.264/HEVC Main）。100% ビット完全一致（`epivideotest` 14/14、Chrome 4K HW デコード、32.2/32.4 fps HW エンコード往復）を実機確認済み。ユーザー抽出の `vpu20_1v.mbn` が必要。

## 12. UFS 3層ストレージ防御（`spacewar-ufs-guard` ＋ `UfsGuardDxe`、`PROVEN`）

- **3層防御（22H2 ＆ 26H2）：** (1) OS 層 `DisableDeleteNotify=1` / `ScheduledDefrag` 無効化、(2) Boot-Start KMDF **[spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)**（`DiskDrive\LowerFilters` の `EpiUfsGuard.sys`、`protectedLunMask=0x3E`）による SCSI `UNMAP` 遮断および UFS LUN 1〜5 への書込禁止（`IsReadOnly=True`）、(3) `Mu-Silicium v38 RELEASE` UEFI **`UfsGuardDxe`** による `ExitBootServices` 前のハードウェア `fPowerOnWPEn=1`（LUN 1〜4）ラッチ。`Control\BitLocker\PreventDeviceEncryption=1`・WinRE 無効（`reagentc /disable`）・`HiberbootEnabled=0` と併用する。

## 13. デバイスマネージャー未割当ノード（DSDT `v36` 参考）

| 区分 | 主な ACPI ID（DSDT 名） | 扱い |
|---|---|---|
| **モデム診断・温度** | `QCOM04B4..04BF` / `06D4`（モデム温度 12 件）、`0A95`（`RMNT`）、`0AA2`（`CCID`）、`0AD6`（`NRCX`）、`0A07/0A08/0A15/0A70`、`06DE/0A12/0A13`（Diag） | 未使用（`QCOM0A6A` `IPA` は `EpiIpa` が担当、`QCOM0A1C` `AMSS` は起動時 `ConfigFlags=1`） |
| **OSS 置換済・無効** | `ADSP\0A0F`（`qcslimbus`）、`ADSP\0A22`（`qcadcm`）、`QCOM0A5C`（`ARPC`）、`QCOM0A1E`（`QSM`） | OSS ドライバで置換済み（有効な `QCOM0A10` バスは `EpiI2cSpb`、`QCOM0A6C` GNSS は `EpiGnss`、`QCOM0AB0` CDSP は `EpiCdsp`/`EpiNpu` が担当） |
| **デバッグ・スタブ** | `QCOM0A56`（`QDSS`）、`QCOM0A79`（`QWPP`）、`QCOM1120..1122`（`PRT0..2`）、`ACPI\SSDE` | `_STA=0` で非表示化可 |
| **今後の OSS 検証対象** | `QCOM06E5`（`SBTD`/ThermalMgr） | 実機検証待ち（[oss-roadmap.ja.md](oss-roadmap.ja.md)） |
