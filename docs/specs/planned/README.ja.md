[English](README.md) | 日本語

# 今後の独自 OSS ドライバ実装設計書一覧（`PLANNED` / `STATIC`）

最終更新：**2026-12-29** — 対象：**Nothing Phone (1)**（`A063` / `spacewar` / Qualcomm Snapdragon 778G `SM7325`）、**Windows 11 ARM64**。

本ディレクトリには、静的バイナリ解析、純正 DTS / DSDT / IORT、Linux メインライン（`sm7325` / `sc7280`）、および Windows 11 WDK / EWDK ヘッダから導出した、**実装着手レベルのハードウェア・ABI・ドライバ設計仕様書**をまとめています。

> [!IMPORTANT]
> `docs/specs/planned/` 内の文書はすべて、リバースエンジニアリングに基づく将来的な独自 OSS ドライバの **`PLANNED`（計画・設計）** 文書です。現時点で実装済み・実機検証済みのドライバではなく、実機確認が必要な仮説・未確認事項は各文書内で `[UNVERIFIED ON LIVE HW]` と明記しています。Qualcomm バイナリ、ファームウェア、鍵、私的な環境パスは一切含みません。

## 設計書一覧

| 文書 | ロードマップ階層 | 対象範囲 | 実現可能性・難易度 | 状態 |
|---|---|---|---|---|
| **[tier1-4-headset-batt-thermal.md](tier1-4-headset-batt-thermal.md)** | Tier 1 & 4 | `FSA4480` USB-C アナログヘッドセット＋WCD9385 RX、`EpiBatt`（`BattC` / `ACPI\QCOM0A2A`）、`EpiThermal`（27ch TSENS＋Windows Thermal Framework） | **高**（`EpiBatt` / `EpiThermal` は即着手可；`FSA4480` は PM7325 `L17` PEP 投票が鍵） | `PLANNED` / `STATIC` |
| **[tier2-gpio-spmi.md](tier2-gpio-spmi.md)** | Tier 2 | `EpiGpio`（`GPIOClx` TLMM）、`EpiSpmi`（PMIC Arbiter v5）、`EpiPmicGpio`（1024ピン PMIC GPIO） | **高**（`EpiGpio` はプライベート I/F 0 件；`EpiSpmi` は EE/APID 互換の精密実装が必要） | `PLANNED` / `STATIC` |
| **[platform-smmu-usb-ucsi.md](platform-smmu-usb-ucsi.md)** | 基盤 / Tier 2–4 | `EpiSmmu`（XBL `SMR[0..7]` 保護付き APPS SMMU v2）、`EpiUcsi`（`UcmUcsiCx` / `ACPI\QCOM0AA4`）、`EpiUsbPhyFilter`（約 250 行の DWC3/SNPS PHY 補助） | **段階別**（`EpiUcsi` / `EpiUsbPhyFilter` は**非常に高**；`EpiSmmu` は起動必須の**中〜難**） | `PLANNED` / `STATIC` |
| **[tier3-ipc-pil-qrtr.md](tier3-ipc-pil-qrtr.md)** | Tier 3 | `EpiIpcc` / `EpiSmem` / `EpiSmp2p` / `EpiGlink` / `EpiPil`（TZ PAS `0x020002xx`）/ `EpiQrtr`（6 段階ドミノ計画） | **高〜中**（Linux メインライン仕様完備；全サブシステム間の厳密な ABI 互換が必要） | `PLANNED` / `STATIC` |
| **[tier5-bt-nfc-gnss.md](tier5-bt-nfc-gnss.md)** | Tier 5 | `EpiBt`（`EpiUart` 上の `BthMini`）、`EpiNfc`（NXP `PN557` `NfcCx`）、`EpiGnss`（QMI `LOC` UMDF） | **非常に高**（`EpiBt` はブロッカー 0；`EpiNfc` は `EpiI2cSpb` 560 B 拡張＆DSDT `NFCD._STA`；`EpiGnss` は MPSS 依存） | `PLANNED` / `STATIC` |
| **[tier6-venus-cdsp.md](tier6-venus-cdsp.md)** | Tier 6 | `EpiVenus`（IRIS2_1 HFI v6＋Media Foundation MFT）、`EpiCdsp`（`EpiSensorRpc` から約 75% 再利用の FastRPC） | **高〜中**（`EpiCdsp` は実績流用で短期可；`EpiVenus` は HFI v6 状態機械がやや大きめ） | `PLANNED` / `STATIC` |
| **[tier7-udfps-fingerprint.md](tier7-udfps-fingerprint.md)** | Tier 7 | Goodix `GW9578` 画面内光学指紋認証（`FT3680` FOD＋`RM692E5` Global HBM `0x51 0x0F 0xFE`＋`SpacewarFpBridge`＋Windows Hello `WBDI`） | **中〜高**（REE/HBM/WBDI は明確；実機検証の焦点は `goodixfp64` TA ロード領域と光学 SNR） | `PLANNED` / `STATIC` |
| **[tier7-qctree-abi.md](tier7-qctree-abi.md)** | Tier 7 | `goodixfp64` TA 向け `QcTrEE.sys` `IOCTL_TR_EXECUTE_FUNCTION` ABI ＆ `< 4 GiB` PA 共有メモリ仕様 | **高**（バイナリ ABI 解析完了済み；実機プローブ着手可） | `STATIC` |
| **[tier7-wifi-ath11k.md](tier7-wifi-ath11k.md)** | Tier 7 | WCN6750 `ath11k` SNOC＋APPS SMMU CB53 Stage-1＋`WiFiCx 1.0` / `NetAdapterCx 2.2` | **中（大型ボス枠）**（移植規模は大きいが、WPA3-SAE 暗号・サプリカントは Windows `WiFiCx` 側が担当） | `PLANNED` / `STATIC` |
| **[tier7-modem-volte.md](tier7-modem-volte.md)** | Tier 7 | MPSS PAS 4＋IPA v4.11＋`MBBCx`＋MPSS 内部 VoLTE/IMS＋`EpiAudio` 上の `Q6Voice`＋CoW `EpiRmtfs` | **中〜難（大型ボス枠）**（範囲は最大級だが、SIP/AMR-WB/EVS は MPSS 内部完結・CoW で EFS 保護可） | `PLANNED` / `STATIC` |
| **[tier8-akatsuki-gpu.md](tier8-akatsuki-gpu.md)** | Tier 8 | OS 常設 Vulkan ICD＋`vkd3d-proton`、D3D11 FL 11_1＋Sparse VMA、`W-7b-2` DRIPS、Phase 5 ネイティブ D3D12 UMD（`M5`）、マルチ SoC／他機種汎用化 | **段階別**（`vkd3d-proton` / FL 11_1 は**非常に高**；汎用化は**高〜中**；`W-7b-2` は**中〜難**；ネイティブ D3D12 UMD は**ボス枠**） | `PLANNED` / `STATIC` |
| **[tier9-qcpep-oss.md](tier9-qcpep-oss.md)** | Tier 9 | `qcpep7325.sys` 完全置換 `EpiPep.sys`（純正 `.sys` 全 71 本監査済、28 GDSC / 32 BCM / EPSS DVFS、VHDX 二重 BCD 防御手順） | **難（最終ボス枠）**（`Start=0` 起動必須；Tier 1〜7 で純正依存を減らした後に着手するのが現実的） | `PLANNED` / `STATIC` |
