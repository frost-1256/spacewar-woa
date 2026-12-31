[English](STATUS.md) | 日本語

# デバイス動作状況 — Windows 11 22H2 / spacewar

スナップショット：**2026-12-31** — Nothing Phone (1) `A063` / `SM7325`。「動作中」は実機確認済みを意味し、認証や長期耐久を保証するものではありません。

## 動作中（Working）

| サブシステム | 状態 | 備考 / 制約 |
|---|---|---|
| **マルチブート（Das U-Boot）** | `boot_<slot>` から Android (LineageOS 24.0) / Windows 11 / Recovery を単体起動 | PC 不要で切替可能、純正 `boot_<slot>` へ復元可能（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | 全 8 コア、Silicium BGRT ロゴ＆ハードウェア `fPowerOnWPEn=1` 付きサイレント `v37-ufs-guard RELEASE` UEFI | `Mu-Silicium` `main`（`a95e873` 以降；GICv3 `IRM=1` `0x101` 完治＋`UfsGuardDxe` LUN 1〜4 HW ライトプロテクト）を使用 |
| **表示・GPU** | 独自 OSS **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)**（`v20.0.2.209` ＋ FL 12.0 UMD）：60/90/120 Hz DWM、**D3D11 ＋ ネイティブ標準 D3D12 Feature Level 12.0**（`epiumd_vk.dll` + `epiumd12_vk.dll`、`D3d12Apps=*`、`epid3d12demo --all` 6/6、`epid3dtest` 45/45 720 ms、タスクマネージャー `DirectX 12 (FL 12.0)`）、**OS 全体 Vulkan 1.3 ICD/WSI ＋ Sparse VMA ＋ HW PRR（`prr=1`, 4/4）＋ Turnip 遅延ゾンビ BO キュー**、`vkd3d-proton v3.2`（116.1 FPS）、動的 SoC/パネルプロファイル、**W-7b-2 常時＆時間差（`EpiDeepStandbyDelaySec`）MDSS GDSC 電源断→R1〜R7 コールド復帰**、**W-5a CB0 自動 Warm Restart 復旧**、永続 `VkPipelineCache`、GMU DVFS、2 GB アパーチャ、TDR、輝度、0-nit OLED 消灯復帰 | 実機検証済み（GPU 4,352/4,352・失敗 0・`W5Recoveries=0`）；`EpiDeepStandby=3`＋`DelaySec=30` 検証済み；自動 WARP / 表示専用フォールバックあり |
| **QUPv3 バス（I²C / UART / GPI+SPI）** | 独自 OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)**（`EpiI2c v1.0.0.8`、`EpiI2cSpb v1.0.0.10`〔560 B NFC 転送・`QUP1 SE6` 指紋クロック・利用者ウェイクリース対応〕、`EpiUart v1.0.0.11`〔`UAR8` ウェイク IRQ＆`\\.\EpiUartDiag` 対応〕、`EpiGpi v1.0.0.6`、`EpiSpi v1.0.0.7`） | 純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を完全置換・削除；`VOTE2` 書込ゼロ（`PAGE_READONLY`）；全 QUPv3 コントローラが Modern Standby 中 D3（`0.00s`）アイドル；Glyph・TFA9873・NFC・COM1・BT `COM2`・FT3680 6 MHz SPI・TZ SPI14 指紋クロックすべてコールドブート実証済み |
| **タッチ** | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)**（`v24.0.0.8`）：ハードウェア `EpiSpi`＋`GpioInt` IRQ による 10 点マルチタッチ（`GoodFingers=10/10`・62 B QPC タイムスタンプ HID）、画面連動スリープ復帰、DT2W（`0x25` 2 連 / `0x24`）、近接ポケット保護 | ビットバンギング退避あり；Wi-Fi と干渉なし |
| **スピーカー・受話口・マイク＆VoLTE 音声** | 独自 OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**（`v1.3.0.6`）：デュアル TFA9873 ステレオスピーカー＋上部受話口単体（`0x34`）Receiver 修正＋WCD9385 デュアルマイク（`AMIC3`＋`AMIC5`）フルデュプレックス＋**CVD 2.4 Q6Voice（`MVM/CVS/CVP` Passive Dual-Control）** | モノラル排他 4096 フレーム＆共有録音＋**実回線 VoLTE 通話音声の発声（`TFA9873 status1=0xE043`）**を実機検証済み；`AMIC1` は無音（`OPEN`、[詳細](docs/subsystems.ja.md)） |
| **Glyph LED** | 独自 OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**（`v1.0.0.5`）：AW21018 背面 LED（`0x20`・400 kHz `EpiI2c`）、Windows 11 動的ライティング（`LampArray`・15 ゾーン・`wiring=7`）＋`EpiGlyphStudio` | 市販相当 `GlobalCurrent=0xA0`、チャネル別電流上限、共有バス所有権ガード |
| **センサー** | 独自 OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**（`EpiSensorRpc`＋`EpiSensors v1.0.0.1`）：ADSP SSC FastRPC ファイルサーバー＋UMDF2 `SensorsCx`（加速度・ジャイロ・地磁気・照度・近接） | 360° 自動回転・照度・近接とも実機確認済み；地磁気は未キャリブレーション |
| **GNSS / GPS** | 独自 OSS **[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss)**（`EpiGnss v1.0.0.3`）：`ACPI\QCOM0A6C` 上の `qcgnss.dll` を置換する UMDF 2.31 ドライバ（MPSS QMI `LOC (0x10 v2)` / `\\.\IPC` → Windows Location Service `lfsvc` `GUID_DEVINTERFACE_GNSS`、A-GNSS UTC 時刻＆粗位置注入対応） | `Windows.Devices.Geolocation.Geolocator` で実機測位検証済み：`Source=Satellite`、**20〜22 衛星捕捉**、精度 `15.6〜22 m`、`PDOP=1.4 / HDOP=1.2 / VDOP=0.8`、コールド 19.4 秒／**ウォーム 4.3 秒 TTFF**；MPSS 起動＆Windows 位置情報オンが必要 |
| **NFC（Proximity＆PC/SC スマートカード）** | 独自 OSS **[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc)**（`EpiNfc v1.0.0.2`）：`EpiI2cSpb v1.0.0.9`（`IC10 0x28`）＋ SSDT（`ACPI\NXP1001`）上の UMDF 2.31＋Windows 標準 `NfcCx0102` NCI 2.0 ドライバ | 実機検証済み：`ProximityDevice`＆PC/SC スマートカードリーダー（`Microsoft IFD 0`）稼働；**NFC-A ISO-DEP**（タッチ決済クレカ／IC カード＋Windows 認識音）＆**NFC-F T3T（FeliCa）**の読み取り検出を確認 |
| **Hexagon CDSP / NPU（FastRPC Stage 1＋MCDM Stage 2）** | 独自 OSS **[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)**（`EpiCdsp v1.0.0.7`＋**`EpiNpu v1.0.0.1`** MCDM WDDM 2.6 `ComputeOnly=1`＋`libcdsprpc.dll`＋`epicdspctl`/`epinpudemo`）：GLINK FastRPC（`adsp_default_listener`, `apps_std`＋`apps_mem` `INIT_MMAP`）＋ `Class=ComputeAccelerator`（「ニューラル プロセッサ」、`DXCORE_HARDWARE_TYPE_ATTRIBUTE_NPU`） | 実機検証済み（`ACPI\QCOM0AB0` `OK`、SMMU `CB25..CB37` `13/13` 安全）：Root/Signed/Unsigned PD、HVX ヒストグラム（**256/256 完全一致**・`3.12 GB/s`・CPU 比 6.1 倍）、HVX BoxFilter（`1,953 MPix/s`）、HMX+HVX AI 畳み込み（`262.7 µs/iter`）、**DXCore NPU＆タスクマネージャー NPU カウンタ（`99.2%`）連動**を確認；ユーザー抽出の CDSP ファーム＆シェルが必要 |
| **ハプティクス（LRA）** | 独自 OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**（`EpiHaptics v1.0.0.3`＋`EpiHapticsStudio v1.0.0.2`）：SPMI Arbiter v5 経由の PM8350B HV Haptics（170 Hz X 軸 LRA） | タップ／打鍵振動、最大 30 回/秒音楽キック連動（温度ステップダウン付）、`Vrms`・ウォッチドッグ保護 |
| **バッテリー・Qi・温度・USB-C** | 独自 OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)**（`EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`、`ACPI\QCOM0A8E` 上の `qcpmicglink7325.sys` 完全置換）：27ch SoC TSENS 温度、Qi 受信（`9.0 V / 628 mA`）、5 W バッテリーシェア（カーネル間 `EpiFlash` 昇圧相互保護付）、実測 VBUS/IBUS、mA 直指定制限（最大 `6547 mA`）、50〜100% 上限、パススルー給電、USB-C OTG 自動切替 | USB-PD 充電器を挿す前にバッテリーシェアを OFF にしてください（`Spacewar Manager` が警告＆同時昇圧をブロック）；15%/3550 mV 安全下限；休止状態 OFF 維持；USB-C は USB 2.0 のみ |
| **カメラ＆フラッシュ** | 独自 OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)**（`EpiFlash v1.0.0.3`＋`EpiCamAvs v1.0.0.9`＋`EpiCam v1.0.1.0`）：Windows 11 ネイティブ 3眼 AVStream（Front `IMX471` 16 MP、Rear Wide `IMX766` 50 MP 工場出荷 QSC 付、Rear UW `S5KJN1` 50 MP、4K 30fps / 1080p 60fps / 120fps、8スレッド純整数 ISP、無発振 AE/AWB、モード切替 3A/VCM 引き継ぎ付 3段階 AF、PM8350C フラッシュ＆トーチ＋`EpiPort` 昇圧相互保護） | `qcsmmu7325` `CB19` 使用（`EpiCam` と `EpiCamAvs` は同時起動禁止）；120fps は MF/OBS 向け `KSCAMERAPROFILE_HighFrameRate` で公開；**静止画の緑変＆シャッター時ピントボケは `v1.0.0.9` で完治** |
| **画面内指紋認証（Windows Hello）** | 独自 OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)**（`SpacewarFpWbdi v1.0.0.4`＋`SpacewarEngineAdapter.dll`＋`SpacewarFodOverlay.exe` WinUI 3）：`QcTrEE`＋カーネル QSEE FS（`0x0A`/`0x7000`）リスナー＋`EpiI2cSpb v1.0.0.10` 動的 `QUP1 SE6` ウェイクリースによる Goodix GW9578 UDFPS | 設定 20/20 登録・UAC・スワイプ無しロック画面即解除（`TokenUIAccess=1`、141〜188 ms、4 方向回転対応）、D0Exit 電源遮断（`IC10` D3 アイドル両立）；Android `persist`/`userdata`/RPMB 完全非干渉（`FSListener=0`）；ユーザー抽出の `goodixfp64.mbn` と端末固有 `persist/goodix/*.so` が必要 |
| **携帯モデム（4G LTE / 5G NR / Dual-SIM DSDV / SMS / VoLTE）** | 独自 OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)**＋**[spacewar-phone](https://github.com/frost-1256/spacewar-phone)**＋**[spacewar-messages](https://github.com/frost-1256/spacewar-messages)**（**Stage 1C〜3D＋DSDV 実機開通**）：`SpacewarModem` 自動起動＋`EpiRmtfsMem`＋CoW `epirmtfs`（UFS LUN 5 書込ゼロ）＋`EpiIpa v1.0.0.14`（アクティブ時 GSI/PoFx F1/P1＋MMUI 電源遮断・待機時 88% 超アイドル）＋`epiipaqmi`＋`EpiMbb v1.0.0.28`（Dual-SIM・MO/MT SMS `WMS`・5G NR EN-DC）＋`epiimsd`（`QMI_IMSDCM 0x0302` DSDV＋`\\.\EpiAudioVoice` 自動起動/停止＋`\\.\pipe\SpacewarPhone`＋`\\.\pipe\SpacewarMessages` Dual-SIM SMS）＋単独 WinUI 3 **`SpacewarPhone`**＆**`SpacewarMessages`**（Fluent 2 / Nothing OS テーマ切替） | 実 4G LTE デュアルスタック通信・WinRT SIM1/SIM2 切替・**実回線 SMS 送受信（GSM-7/日本語 UCS-2/長文 UDH）**・**デュアル SIM 同時 VoLTE（`sub=0`＋`sub=1` 両方 `VoIP`/`SMSoIP` `REGISTERED`）**・**全自動 VoLTE 通話音声**（スピーカー＆上部受話口 `0x34`）を実機実証済み；起動時は `AMSS` `ConfigFlags=1` 維持 |
| **コントロールセンター** | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)**（`v1.0.0.12`）：7 タブ Nothing OS 風統合アプリ（ダッシュボード〔Dual-SIM 切替＆UFS 3層防御・健康状態カード付〕・電源/温度・Glyph・ハプティクス・カメラ＆フラッシュ・診断〔OSS QUPv3・指紋認証・UFS 含む〕・システム 60/90/120 Hz・DT2W・サインイン設定・DWM 再起動） | `EpiPortStudio` / `EpiGlyphStudio` / `EpiHapticsStudio` を 1 トレイ常駐・共有 WASAPI キャプチャ（画面消灯／スリープ時自動停止で `AudioSrv` ブロッカー解消）・WinRT SIM 切替・JEDEC `bPreEOLInfo` 監視・UI＋ワーカー昇圧インターロックで統合 |
| **Wi-Fi** | `sarv2-allow`＋`fwVersion=00816`＋DSDT `v32+` で通常速度稼働 | [spacewar-kit](tools/spacewar-kit/README.ja.md) で自動化；元ドライバハッシュ依存 |
| **Bluetooth** | 検出・ペアリング・ヘッドセット音声 | 内蔵スピーカー／マイクとは別系統 |
| **UFS 3層防御＆物理ボタン** | 3層防御付き内蔵 UFS 起動（OS 層 `DisableDeleteNotify=1`＋Boot-Start KMDF **[spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)** `EpiUfsGuard.sys` による UNMAP 握り潰し＆LUN 1〜5 書込遮断＋UEFI `UfsGuardDxe` `fPowerOnWPEn=1`）・音量／電源ボタン | LUN 1〜5 `IsReadOnly=True`・`fPowerOnWPEn=1`・JEDEC `bPreEOLInfo` 確認済み；`HID\CONVERTEDDEVICE&COL01` のみ無効化（`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`）するとタッチキーボードが自動表示 |

## 進行中（In Progress）

| 分野 | 次のステップ |
|---|---|
| **携帯モデム（`spacewar-modem` / `spacewar-phone` / `spacewar-messages`）** | 共通連絡先・着信音＆SMS 通知音・サインイン時自動起動まで実機反映済み；次は Bluetooth HFP/ヘッドセット通話切替・長時間通話検証 |
| **Akatsuki GPU / Modern Standby** | バッテリー単体 Modern Standby 待機電力を **-31% 削減（約 `378 mW` → `260.2 mW`〔15 mWh / 207.6 秒〕**、DSDV VoLTE＋SMSoIP＋Wi-Fi＋`EpiDeepStandby=3` 込み）；**DRIPS 制約デバイス 14個中 12個を `0.00s`／アイドル化**（`EpiI2cSpb`/`EpiSpi`/`EpiGpi`/`EpiI2c`/`EpiUart`/`SpacewarFpWbdi`/`EpiIpa`/`SpacewarManager`）；残り HW DRIPS `0%` 要因は ETW により純正 `\_SB.URS0`（`UrsSynopsys`）1 Hz D0/D3 バタつき＋`qcpep` `ARC cx/xo/Required Bus BW` veto＋`qcwlan` 周期復帰へ絞り込み済み；`M6` 他 Adreno WoA 検証 |
| **周辺 OSS ドライバ群（PC ビルド＆テスト署名済）** | `EpiAudio v1.2.0.0`（USB-C アナログヘッドセット）、`EpiGpio`、`EpiBatt`+`EpiThermal`、`EpiBt`、`EpiUcsi`+`EpiUsbPhyFilter` の実機検証 |

## 未対応・対象外

- **未対応（OSS 化 `PLANNED`）：** USB-C アナログヘッドセット、ハードウェア動画コーデック（`Venus`）（[oss-roadmap.ja.md](docs/oss-roadmap.ja.md)）。
- **対象外（ハードウェア制約）：** USB-C DisplayPort Alt-Mode / USB 3.x（USB 2.0 専用配線）；コプロセッサ／TA バイナリ自体の再署名（ハードウェア Secure Boot 制約 — ホストドライバが実行時に純正署名済みバイナリを読み込む）。

## 運用基準（Operational Baseline）

- 通常運用時はカーネルデバッグ **OFF**（`bcdedit /debug off`）、休止状態 **OFF**（`powercfg /h off`・バッテリ切れ動作 = シャットダウン）を維持。
- 起動時は旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）を無効（`ConfigFlags=1`）に維持（現行表示は `ACPI\AKAT0001`）。
- 起動時は `AMSS`（`ACPI\QCOM0A1C`）を無効（`ConfigFlags=1`）に維持し、生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には**絶対に書き込まない**（CoW のみ）。
- DSDT `v35+` では ADSP（`QCOM0A1B`）を有効（`ConfigFlags=0`）、旧 DSDT（`≤ v34b`）では無効を維持。
- 純正 `qci2c7325` は `spacewar-qup` で置換・削除済み（残存時は `Start=4` 維持）；`qcadcm7325` は未導入を維持。
