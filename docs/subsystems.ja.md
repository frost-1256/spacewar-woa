[English](subsystems.md) | 日本語

# サブシステム別技術メモ

スナップショット：2027-01-02 — Nothing Phone (1) `A063` / `SM7325`、Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）（`Mu-Silicium v38 RELEASE` `a8ca635` ＋ DSDT `v36`）。全体状況は [STATUS.ja.md](../STATUS.ja.md)、レジスタ／プロトコル仕様は [specs/README.ja.md](specs/README.ja.md)、既知の注意点と復旧手順は [known-issues.ja.md](known-issues.ja.md) を参照してください。

## 1. QUPv3 GENI バス（`spacewar-qup`）

- 構成：[spacewar-qup](https://github.com/frost-1256/spacewar-qup)（`EpiI2c`、`EpiI2cSpb`、`EpiUart`、`EpiGpi`、`EpiSpi`）により、純正 `qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` を置換。
- 担当バス：I²C `0.1`/`0.2`/`1.1`（560 B NFC 転送、`qcpep` `AeoB` 経由の `QUP1 SE6` 指紋クロック＆ウェイクリース）；UART `0.5`/`0.7`（Bluetooth `COM2`、`UAR8` ウェイク IRQ、`\\.\EpiUartDiag`）；GPI-DMA SPI `1.5`（タッチ用 `SP14` 6 MHz）。
- 安全・省電力規則：`GCC` `VOTE2`（`0x00152008`、全バイナリ `PAGE_READONLY`）への書き込みは厳禁。クロック・`BUSARB` は `AeoB`＋KMDF `PoFx`＋`PowerLease` で制御し、Modern Standby 中は全コントローラが D3 へ遷移する。

## 2. タッチ（`spacewar-ft3680`）

- 通信と機能：[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) が 6 MHz SPB SPI（`EpiGpi`＋`EpiSpi` `\_SB.SP14`）＋ `GpioInt` IRQ（GPIO81、`PASSIVE_LEVEL`）上で 10 点マルチタッチ HID、画面連動スリープ復帰（`0xA5=0x03`）、DT2W（`0x25` 2 連 / `0x24`）、`EpiSensors` 近接ポケット保護を提供する（ビットバンギングは退避用のみ保持）。
- ファームウェア＆HID 規則：新規 22H2/26H2 環境では `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin` を配置する。HID Tip Pressure は追加禁止（Windows シェル `combase.dll` fail-fast クラッシュの原因）；レポート変更時はタップ・離し・長押しを確認する。

## 3. 内蔵オーディオ＆VoLTE（`spacewar-audio`）

- 純正ドライバ非互換の理由：`qcadcm7325.sys` は GPR / AudioReach（`adsp_apps`）を使用するが、Nothing 純正 ADSP（`ADSP.HT.5.5-00961-LAHAINA-1`）は APR（`apr_audio_svc`）のため。
- トランスポート（`ROOT\EPIAUDIO`）：[spacewar-audio](https://github.com/frost-1256/spacewar-audio) が `\Device\GLINK`（`apr_audio_svc` Q6APR：`Q6Core`/`Q6AFE`/`Q6ADM`/`Q6ASM`、APPS SMMU `CB22` `PA | (1<<32)`）上で PortCls WaveRT を実装。
- スピーカー＆受話口：デュアル TFA9873（`0x34` 左/上、`0x35` 右/下、GPIO101 active-HIGH リセット）を 400 kHz `EpiI2c` で駆動し、3 段整数保護 DSP と上部受話口単体（`0x34`）Receiver ルーティングを備える。
- マイク＆ヘッドセット：WCD9385 SoundWire TX（`0x03230000`、Reset GPIO83）＋ Bolero TX マクロによるフルデュプレックス録音およびデュアルマイクステレオ（`AMIC3` メイン＋`AMIC5` サブ；`AMIC1` は無音）。USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX、`v1.2.0.0`）は実機検証待ち。
- VoLTE 通話音声：`\\.\EpiAudioVoice` 経由で `epiimsd` が自動制御する CVD 2.4 Q6Voice（`MVM`/`CVS`/`CVP` Passive Dual-Control）により、スピーカー（`0x34+0x35`）と受話口（`0x34`）の双方で通話音声を出力。

## 4. ADSP・電源・Qi 無線充電・USB-C（`spacewar-port`）

- コールドブート ADSP（`ACPI\QCOM0A1B`）：DSDT `v35+`（`v36`）で `ADSP._DEP` に `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}` を追加し、`C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,battmgr.jsn}`、`WaitForVolStartupAppComplete=0`、および Class サブキー `Interfaces = {PIL_TZ, GLINK}`＋`MANU`＋`RPE_RestartingClientList` により 22H2/26H2 でコールドブート起動（`ConfigFlags=0`）が可能。旧 DSDT `≤ v34b` では無効を維持する。
- PMIC GLINK ＆ ポート制御：[spacewar-port](https://github.com/frost-1256/spacewar-port)（`ACPI\QCOM0A8E` の `qcpmicglink7325.sys` を置換する `EpiPmicGlink` ＋ `EpiPort`）が充電電力の符号反転を補正し、27ch TSENS 温度、Qi 受信、5 W バッテリーシェア（`EpiFlash` とのカーネル昇圧相互ロック付）、VBUS/IBUS 計測、mA（最大 `6547 mA`）・50〜100% 充電上限、バイパス給電、`UrsCx` USB-C OTG 自動切替を提供する。
- ハードウェア・安全制約：USB-C は USB 2.0 専用（DP Alt-Mode なし）；休止状態は OFF 維持（`BugCheck 0x124`、[known-issues.ja.md §1](known-issues.ja.md)）；USB-PD 充電器接続前にバッテリーシェアを OFF にする。

## 5. Wi-Fi ＆ Bluetooth

- Wi-Fi（`WCN6750`）：(1) Nothing Phone (1) 純正署名 `wpss.mbn`＋`bdwlan.elf`＋`regdb.bin` と UTF-16LE `qcwlan7325.inf` の `WlanFWVer = "00228"`（汎用 Kodiak `00816` ファームウェア混入は TZ/PIL 検証失敗で WPSS `Code 43` `0xC000009E`）、および (2) `sarv2-allow` パッチ（[patches/README.ja.md](../patches/README.ja.md)）の 2 点が必須。[tools/spacewar-kit/](../tools/spacewar-kit/README.ja.md) で自動化済み。
- Bluetooth（`BTH0`）：`EpiUart`（`COM2`、`QUP0 SE7`）上で稼働。`Mu-Silicium v38 RELEASE` 同梱の DSDT `v36`（`v21+` の `BTH0`/`FTSX3680` Serial Bus `RevisionID` `2→1` 修正を含む）で Code 10 を解消。

## 6. Glyph LED・センサー・ハプティクス

- Glyph LED（[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)）：Awinic AW21018（`0x20`、400 kHz `EpiI2c`、GPIO18 EN）を 15 ゾーン Windows 動的ライティング VHF `LampArray`（`wiring=7`、`GlobalCurrent=0xA0`、チャネル別電流上限）として公開。
- センサー（[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)）：FastRPC ファイルサーバー（`EpiSensorRpc`、APPS SMMU `CB38`；22H2/26H2 では `Services\EpiSensorRpc\Parameters\AutoAttach=1` 必須）＋ UMDF2 `SensorsCx0102`（`EpiSensors`）で `ICM4x6xx` 加速度／ジャイロ、`MMC56x3x` 未較正地磁気、`STK32660` 照度／近接を公開（360° 自動回転＆ポケット保護）。
- ハプティクス（[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)）：SPMI Arbiter v5（`0x50020000`、`HAP_CFG/PTN` EE0 ＋ 読取専用 `HAP_BOOST` EE3）経由の PM8350B 170 Hz LRA（`Vrms`・ウォッチドッグ保護付）。

## 7. カメラ＆フラッシュ（`spacewar-camera`）

- ハードウェア経路：[spacewar-camera](https://github.com/frost-1256/spacewar-camera)（`EpiFlash`＋`EpiCam`＋`EpiCamAvs`）が Titan CAMCC、CCI0/1、CSIPHY0/2/3、Lite0 CSID/VFE WM0（`qcsmmu7325` `CB19`＋64 KiB 専用ヘッダページ）を駆動。
- 機能と規則：3 眼 Windows AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場 QSC 付、Rear UW `S5KJN1` 50 MP；4K30 / 1080p60 / 120fps）、モード切替 3A/VCM 引き継ぎ付 `AK7377`/`DW9800W` 3 段階 AF、AE/AWB、PM8350C フラッシュ／トーチ（LED 0 ch 0+3、`EpiPort` 逆充電昇圧相互ロック付）。`EpiCam` と `EpiCamAvs` の同時起動は禁止。

## 8. 画面内指紋認証 / Windows Hello（`spacewar-fingerprint`）

- 構成：[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)（`SpacewarFpWbdi` ＋ `SpacewarEngineAdapter.dll` ＋ `TokenUIAccess=1` 対応 WinUI 3 `SpacewarFodOverlay.exe`）。
- TrustZone ＆ デュアルブート分離：`QcTrEE` `PassThroughService`＋`< 4 GiB` SMB 経由でユーザー抽出の `goodixfp64.mbn`（および個体 `persist/goodix/*.so`）をロードし、QSEE FS（`0x0A`/`0x7000`）をカーネル内で Windows NTFS 上に完結処理（`FSListener=0` で Android `persist`/`userdata`/RPMB 非干渉）。`EpiI2cSpb` の省電力 `QUP1 SE6` ウェイクリースと D0Exit 電源遮断により `IC10` の D3 アイドルを維持。

## 9. 携帯モデム・電話＆SMS（`spacewar-modem` / `spacewar-phone` / `spacewar-messages`）

- 構成：[spacewar-modem](https://github.com/frost-1256/spacewar-modem)（`SpacewarModem` / `epimodemd` 自動起動、`EpiRmtfsMem` 3-VMID `{HLOS, MSS_MSA, NAV}`＋XPU ガードページ、CoW `epirmtfs.exe`、`EpiIpa` IPA v4.11 PAS 15＋`qcsmmu7325` MMUI＋アクティブ時 GSI/PoFx F1/P1 遮断、`epiipaqmi.exe`、`EpiMbb` Dual-SIM / QMI `WMS` SMS / 5G NR EN-DC、`epiimsd.exe` `QMI_IMSDCM 0x0302` DSDV VoLTE/SMSoIP＋`\\.\EpiAudioVoice`）および WinUI 3 [spacewar-phone](https://github.com/frost-1256/spacewar-phone)・[spacewar-messages](https://github.com/frost-1256/spacewar-messages)。
- ファームウェア＆安全規則：ユーザー抽出の `C:\Windows\System32\drivers\Firmware\EpiModem\spacewar_mpss.mbn` を配置し、起動時は `AMSS`（`ACPI\QCOM0A1C`）を `ConfigFlags=1` に保ち、生の UFS LUN 5 EFS パーティションへは一切書き込まない。

## 10. GNSS ＆ NFC（`spacewar-gnss` / `spacewar-nfc`）

- GNSS（[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `EpiGnss`）：`ACPI\QCOM0A6C` 上の `qcgnss.dll` を置換する UMDF 2.31 ドライバ。MPSS QMI `LOC (0x10 v2)`（`\\.\IPC`）経由で Windows Location Service（`lfsvc`）へ `GUID_DEVINTERFACE_GNSS` を公開し、A-GNSS UTC 時刻・粗位置注入に対応。
- NFC（[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `EpiNfc`）：`EpiI2cSpb`（`IC10 0x28`、560 B 転送）＋ SSDT（`ACPI\NXP1001`）上の UMDF 2.31＋標準 `NfcCx0102` NCI 2.0 ドライバ。`ProximityDevice` と PC/SC `Microsoft IFD 0`（NFC-A ISO-DEP ＆ NFC-F T3T FeliCa）を公開。

## 11. Hexagon CDSP / NPU ＆ Venus VPU（`spacewar-cdsp` / `spacewar-venus`）

- Hexagon CDSP / NPU（[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)）：`EpiCdsp` GLINK FastRPC（`ACPI\QCOM0AB0`、SMMU `CB25..CB37`、Class サブキー `Interfaces`＋`RPE_RestartingClientList`）＋ `EpiNpu` WDDM 2.6 MCDM（`Class=ComputeAccelerator`、`ComputeOnly=1`、`NpuCancelCommand` プリエンプション、DXCore／タスクマネージャー NPU）＋ QNN HTP v68 全 27 API `libcdsprpc.dll`（Node-0 自動計測）。ユーザー抽出の `C:\Windows\System32\drivers\spacewar\spacewar_cdsp.mbn` と FastRPC シェルが必要。
- Venus VPU（[spacewar-venus](https://github.com/frost-1256/spacewar-venus) ＋ [akatsuki](https://github.com/frost-1256/akatsuki)）：`EpiVenus`（`qcom,venus@aab0000`、ABI v5、キャッシュ OPB、`METHOD_OUT_DIRECT`、最大 4 セッション H.264/HEVC/VP9 HW デコード、`CB14 CP_NP`＋TZ `MP_ASSIGN` `VMID 3→11` ARP による H.264/HEVC HW エンコード）＋ `EpiVenusMft.dll`（`MF_SA_D3D11_AWARE`）＋ Akatsuki D3D11VA（`DXGI_FORMAT_NV12`、`ID3D11VideoProcessor`、VP9/H.264/HEVC Main）。ユーザー抽出の `vpu20_1v.mbn` が必要。

## 12. UFS 3層ストレージ防御（`spacewar-ufs-guard` ＋ `UfsGuardDxe`）

- 防御層：(1) OS `DisableDeleteNotify=1` と `ScheduledDefrag` 無効化、(2) Boot-Start KMDF [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)（`DiskDrive\LowerFilters` の `EpiUfsGuard.sys`、`protectedLunMask=0x3E`）による SCSI `UNMAP` 遮断および UFS LUN 1〜5 書込禁止（`IsReadOnly=True`）、(3) `Mu-Silicium v38 RELEASE` UEFI `UfsGuardDxe` による `ExitBootServices` 前のハードウェア `fPowerOnWPEn=1`（LUN 1〜4）ラッチ。
- 必須併用設定：`Control\BitLocker\PreventDeviceEncryption=1`、WinRE 無効（`reagentc /disable`）、`HiberbootEnabled=0`。

## 13. デバイスマネージャー未割当ノード（DSDT `v36` 参考）

| 区分 | 主な ACPI ID（DSDT 名） | 扱い |
|---|---|---|
| モデム診断・温度 | `QCOM04B4..04BF` / `06D4`（モデム温度）、`0A95`（`RMNT`）、`0AA2`（`CCID`）、`0AD6`（`NRCX`）、`0A07/0A08/0A15/0A70`、`06DE/0A12/0A13`（Diag） | 未使用（`QCOM0A6A` `IPA` は `EpiIpa` が担当、`QCOM0A1C` `AMSS` は起動時 `ConfigFlags=1`） |
| OSS 置換済・無効 | `ADSP\0A0F`（`qcslimbus`）、`ADSP\0A22`（`qcadcm`）、`QCOM0A5C`（`ARPC`）、`QCOM0A1E`（`QSM`） | OSS ドライバで置換済み（`QCOM0A10` は `EpiI2cSpb`、`QCOM0A6C` は `EpiGnss`、`QCOM0AB0` は `EpiCdsp`/`EpiNpu` が担当） |
| デバッグ・スタブ | `QCOM0A56` (`QDSS`)、`QCOM0A79` (`QWPP`)、`QCOM1120..1122` (`PRT0..2`)、`ACPI\SSDE` | `_STA=0` で非表示化可 |
| 今後の OSS 検証対象 | `QCOM06E5`（`SBTD` / ThermalMgr） | `EpiThermal` 実機検証対象（[oss-roadmap.ja.md](oss-roadmap.ja.md)） |
