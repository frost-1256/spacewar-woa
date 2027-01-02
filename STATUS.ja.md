[English](STATUS.md) | 日本語

# デバイス動作状況 — Windows 11 22H2 & 26H2 / spacewar

スナップショット：**2027-01-02** — Nothing Phone (1) `A063` / `SM7325`、**Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）** の双方で実機検証済み。「動作中」は実機での動作確認を意味し、認証や長期耐久を保証するものではありません。

## 動作中（Working）

| サブシステム | 状態 | 備考 / 制約 |
|---|---|---|
| **マルチブート（Das U-Boot）** | `boot_<slot>` から Android (LineageOS 24.0)、Windows 11、Recovery を単体起動 | PC 不要で切替可能；`u-boot-spacewar.img` の `os_version` は導入済み Android `boot.img` と一致させること（[手順](docs/uboot-multiboot.ja.md)） |
| **UEFI / CPU** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) `v38 RELEASE`（BGRT、22H2 ＆ 26H2 KEP、`UfsGuardDxe`）＋ [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) DSDT `v36` による全 8 コア動作 | ハードウェア電源投入時保護（`fPowerOnWPEn=1`）で UFS LUN 1〜4 を保護；ADSP 有効化には DSDT `v35+` が必要 |
| **表示・GPU** | [Akatsuki](https://github.com/frost-1256/akatsuki)（`v20.0.2.211`）：60/90/120 Hz DWM、D3D11、標準 D3D12 FL 12.0、Vulkan 1.3、`vkd3d-proton`、GMU DVFS、輝度調整、OLED スリープ復帰、MDSS ディープスタンバイ | `ACPI\AKAT0001` で稼働；旧公式 `qcdxkm7325` は起動時無効（`ConfigFlags=1`）を維持；自動 WARP / 表示専用フォールバックあり |
| **QUPv3 バス** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup)（`EpiI2c v1.0.0.9`、`EpiI2cSpb v1.0.0.11`、`EpiUart v1.0.0.11`、`EpiGpi v1.0.0.7`、`EpiSpi v1.0.0.8`） | 純正 `qci2c` / `qcuart` / `qcgpi` / `qcspi` を置換（削除または `Start=4` 維持）；Modern Standby 中は全コントローラが D3 アイドル |
| **タッチ** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（`v24.0.0.8`）：`EpiSpi`＋GPIO IRQ による 10 点マルチタッチ、画面連動スリープ復帰、DT2W、近接ポケット保護 | ビットバンギング SPI 退避経路を保持；Wi-Fi との干渉なし |
| **音声・VoLTE 通話音声** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio)（`v1.3.0.6`）：デュアル TFA9873 ステレオスピーカー、上部受話口レシーバー、内蔵デュアルマイク（`AMIC3`/`AMIC5`）、CVD 2.4 Q6Voice VoLTE 音声 | `AMIC1` は未使用・無音（[詳細](docs/subsystems.ja.md)）；USB-C アナログヘッドセットは未対応 |
| **Glyph LED** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)（`v1.0.0.5`）：`EpiI2c` 経由の AW21018 背面 LED ドライバ（Windows 11 `LampArray` 15 ゾーン）＋ `EpiGlyphStudio`（Android 移植版：[spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android)） | 市販相当の電流上限および共有バス所有権ガードを適用 |
| **センサー** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)（`EpiSensorRpc`＋`EpiSensors v1.0.0.1`）：ADSP SSC FastRPC ＋ UMDF2 `SensorsCx`（加速度・ジャイロ・地磁気・照度・近接・360° 自動回転） | ADSP 有効化（DSDT `v35+`）が必要；地磁気は未キャリブレーション |
| **GNSS / GPS** | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss)（`EpiGnss v1.0.0.3`）：MPSS QMI `LOC` 経由の UMDF 2.31 `GUID_DEVINTERFACE_GNSS` ドライバ（A-GNSS 時刻・粗位置注入対応） | `ACPI\QCOM0A6C` 上の `qcgnss.dll` を置換；MPSS 起動および Windows 位置情報サービス（`lfsvc`）有効化が必要 |
| **NFC** | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc)（`EpiNfc v1.0.0.2`）：`EpiI2cSpb` 上の UMDF 2.31 ＋ 標準 `NfcCx` NCI 2.0 ドライバ（NFC-A ISO-DEP および NFC-F FeliCa 対応） | `ProximityDevice` と PC/SC スマートカードリーダー（`Microsoft IFD 0`）を公開；追加 SSDT（`ACPI\NXP1001`）が必要 |
| **Hexagon CDSP / NPU** | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)（`EpiCdsp v1.0.0.9`、`EpiNpu v1.0.0.1` MCDM、`libcdsprpc.dll`）：FastRPC（HVX/HMX）、DXCore／タスクマネージャー NPU 稼働率計測、QNN HTP v68 ABI | 演算専用 MCDM（`Class=ComputeAccelerator`）；ユーザー抽出の CDSP ファームウェアおよび FastRPC シェルが必要 |
| **Venus 動画 (VPU)** | [spacewar-venus](https://github.com/frost-1256/spacewar-venus)（`EpiVenus v1.0.0.18`＋`EpiVenusMft.dll` 非同期 MFT）＋ [Akatsuki](https://github.com/frost-1256/akatsuki) D3D11VA：H.264/HEVC/VP9 HW デコード（4K・4 セッション対応）および H.264/HEVC HW エンコード | Media Foundation・D3D11VA・ブラウザ 4K 再生に対応；ユーザー抽出の `vpu20_1v.mbn` が必要 |
| **ハプティクス (LRA)** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)（`EpiHaptics v1.0.0.3`＋`EpiHapticsStudio v1.0.0.2`）：SPMI 経由の PM8350B 170 Hz X 軸 LRA ドライバ | `Vrms`・ウォッチドッグ・温度ステップダウン保護を内蔵 |
| **バッテリー・Qi・温度・USB-C** | [spacewar-port](https://github.com/frost-1256/spacewar-port)（`EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`）：27ch TSENS 温度、Qi 受信、5 W バッテリーシェア、充電上限・電流制限、パススルー給電、USB-C OTG 自動切替 | `qcpmicglink7325.sys` を置換；USB-PD 接続前にバッテリーシェアを OFF にすること（フラッシュ昇圧と相互保護）；USB-C は USB 2.0 専用 |
| **カメラ・フラッシュ** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera)（`EpiCamAvs v1.0.0.9`、`EpiCam v1.0.1.0`、`EpiFlash v1.0.0.3`）：3 眼 AVStream（50 MP 広角/超広角・16 MP 前面、4K30 / 1080p60 / 120fps）、3A/AF、PM8350C フラッシュ／トーチ | `qcsmmu7325` `CB19` を共有（`EpiCam` CLI と `EpiCamAvs` の同時起動禁止）；フラッシュ昇圧はバッテリーシェアと相互排他 |
| **指紋認証（Windows Hello）** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)（`SpacewarFpWbdi v1.0.0.4`、`SpacewarEngineAdapter.dll`、`SpacewarFodOverlay.exe`）：Goodix GW9578 光学式 UDFPS による Windows Hello 登録・UAC・ロック画面直接解除 | Android 側 `persist`/RPMB と完全分離；ユーザー抽出の `goodixfp64.mbn` と端末固有 `persist/goodix/*.so` が必要 |
| **携帯モデム・電話・SMS** | [spacewar-modem](https://github.com/frost-1256/spacewar-modem)（`EpiIpa v1.0.0.14`、`EpiMbb v1.0.0.28`、CoW `epirmtfs`、`epiimsd`）、[spacewar-phone](https://github.com/frost-1256/spacewar-phone)、[spacewar-messages](https://github.com/frost-1256/spacewar-messages)：4G/5G データ通信、Dual-SIM Dual-VoLTE 通話、SMS | 生の UFS LUN 5 への書き込みゼロ（CoW 退避のみ）；起動時は `AMSS`（`ACPI\QCOM0A1C`）の `ConfigFlags=1` を維持 |
| **管理アプリ・PC ツール** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager)（`v1.0.0.12`）7 タブ端末統合管理・診断アプリと [woa-toolbox](https://github.com/frost-1256/woa-toolbox) PC 側診断・GPU 切替・UEFI/GPT 復旧ツール | 電源・Glyph・振動・Dual-SIM・UFS 健康管理を統合；画面消灯時は WASAPI 音声キャプチャを自動停止 |
| **Wi-Fi** | `sarv2-allow` ＋ Nothing Phone (1) 純正署名 `wpss.mbn` / `bdwlan.elf` / `regdb.bin`（`WlanFWVer=00228`）＋ DSDT `v32+` による通常速度通信 | [spacewar-kit](tools/spacewar-kit/README.ja.md) で自動適用；汎用 Kodiak `00816` ファームウェアの混入禁止（WPSS Code 43 の原因） |
| **Bluetooth** | デバイス検出・ペアリング・ヘッドセット音声再生 | 内蔵スピーカー／マイクとは別系統；Bluetooth HFP 通話音声ルーティングは開発中 |
| **UFS 3層防御・物理ボタン** | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)（`EpiUfsGuard.sys`）＋ UEFI `UfsGuardDxe` ＋ OS `DisableDeleteNotify=1`、および電源・音量ボタン | `PreventDeviceEncryption=1` と WinRE 無効化が必要；`HID\CONVERTEDDEVICE&COL01` のみ無効化するとタッチキーボードが自動表示 |

## 進行中（In Progress）

| 分野 | 次のステップ |
|---|---|
| **携帯通話音声・安定性** | Bluetooth HFP ヘッドセットへの通話音声ルーティングと長時間 VoLTE 通話の安定性検証 |
| **Modern Standby・他機種展開** | 残存する純正 DRIPS 阻害要因（`UrsSynopsys` D0/D3 周期遷移、`qcpep` バス／クロック要求、`qcwlan` 周期復帰）の軽減と他 Adreno WoA 端末での Akatsuki 検証 |
| **周辺 OSS ドライバ群** | PC ビルド・テスト署名済みの `EpiAudio`（USB-C アナログヘッドセット）、`EpiGpio`、`EpiBatt`/`EpiThermal`、`EpiBt`、`EpiUcsi`/`EpiUsbPhyFilter` の実機検証 |

## 未対応・対象外

- **未対応（OSS 化予定）：** S4 休止状態（OFF 維持）、USB-C アナログヘッドセット、CDSP DirectML UMD（[docs/oss-roadmap.ja.md](docs/oss-roadmap.ja.md)）。
- **対象外（ハードウェア制約）：** USB-C DisplayPort Alt-Mode および USB 3.x（ポート配線が USB 2.0 専用）；コプロセッサ／TrustZone ファームウェア自体の再署名（ホストドライバが純正署名済みバイナリを実行時に読み込む）。

## 運用基準（Operational Baseline）

- 通常運用時はカーネルデバッグ **OFF**（`bcdedit /debug off`）、休止状態 **OFF**（`powercfg /h off`・バッテリ切れ動作＝シャットダウン）を維持。
- 起動時は旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）を無効（`ConfigFlags=1`）に維持（現行表示は `ACPI\AKAT0001`）。
- 起動時は `AMSS`（`ACPI\QCOM0A1C`）を無効（`ConfigFlags=1`）に維持し、生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には**絶対に書き込まない**（CoW のみ）。
- ADSP（`ACPI\QCOM0A1B`、`ConfigFlags=0`）は DSDT `v35+` 環境でのみ有効化し、旧 DSDT（`≤ v34b`）では無効を維持。
- 純正 `qci2c7325` は削除または無効（`Start=4`）、`qcadcm7325` は未導入、`HalExtQCWdogTimer`（`VEN_QCOM&DEV_100B`）は除外を維持。
