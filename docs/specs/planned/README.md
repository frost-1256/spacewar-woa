English | [日本語](README.ja.md)

# Planned Independent Open-Source Driver Specifications (`PLANNED` / `STATIC`)

Last updated: **2026-12-30** — Target: **Nothing Phone (1)** (`A063` / `spacewar` / Qualcomm Snapdragon 778G+ `SM7325`), **Windows 11 ARM64**.

This directory holds **implementation-grade architectural and register/protocol design specifications** synthesized from static binary analysis, stock DTS/DSDT/IORT tables, mainline Linux `sm7325` / `sc7280` references, and Windows 11 WDK/EWDK headers.

> [!IMPORTANT]
> Documents in `docs/specs/planned/` were authored as **`PLANNED` / `STATIC`** architectural design specs for independent OSS drivers. Several have since shipped and reached **`PROVEN`** on hardware (see Status column below); remaining unverified assumptions inside individual specs are tagged `[UNVERIFIED ON LIVE HW]`. No Qualcomm binaries, firmware images, keys, or private environment paths are included.

## Planned Specification Index

| Document | Roadmap Tier | Scope | Feasibility / Complexity | Status |
|---|---|---|---|---|
| **[tier1-4-headset-batt-thermal.md](tier1-4-headset-batt-thermal.md)** | Tier 1 & 4 | `FSA4480` USB-C analog headset + WCD9385 RX, `EpiBatt` (`BattC` on `ACPI\QCOM0A2A`), `EpiThermal` (27ch TSENS + Windows Thermal Framework) | **High** (`EpiBatt` / `EpiThermal` straightforward; `FSA4480` needs PM7325 `L17` PEP vote) | `PLANNED` / `STATIC` |
| **[tier2-gpio-spmi.md](tier2-gpio-spmi.md)** | Tier 2 | `EpiGpio` (`GPIOClx` TLMM), `EpiSpmi` (PMIC Arbiter v5), `EpiPmicGpio` (1024-pin PMIC GPIO) | **High** (`EpiGpio` has zero private stock interfaces; `EpiSpmi` requires careful EE/APID parity) | `PLANNED` / `STATIC` |
| **[platform-smmu-usb-ucsi.md](platform-smmu-usb-ucsi.md)** | Platform / Tier 2–4 | `EpiSmmu` (APPS SMMU v2 preserving XBL `SMR[0..7]`), `EpiUcsi` (`UcmUcsiCx` on `ACPI\QCOM0AA4`), `EpiUsbPhyFilter` (~250 LOC DWC3/SNPS PHY helper) | **Mixed** (`EpiUcsi` / `EpiUsbPhyFilter` **Very High**; `EpiSmmu` **Medium-Hard** boot-critical) | `PLANNED` / `STATIC` |
| **[tier3-ipc-pil-qrtr.md](tier3-ipc-pil-qrtr.md)** | Tier 3 | `EpiIpcc`, `EpiSmem`, `EpiSmp2p`, `EpiGlink`, `EpiPil` (TZ PAS `0x020002xx`), `EpiQrtr` (6-stage domino plan) | **High–Medium** (well-documented mainline Linux protocols; strict multi-subsystem ABI compatibility) | `PLANNED` / `STATIC` |
| **[tier5-bt-nfc-gnss.md](tier5-bt-nfc-gnss.md)** | Tier 5 | `EpiBt` (`BthMini` over `EpiUart`), `EpiNfc` (NXP `PN557` `NfcCx`), `EpiGnss` (QMI `LOC` UMDF) | **Very High** (`EpiBt` has 0 blockers; `EpiNfc` needs `EpiI2cSpb` 560 B & DSDT `NFCD._STA`; `EpiGnss` depends on MPSS) | `PLANNED` / `STATIC` |
| **[tier6-venus-cdsp.md](tier6-venus-cdsp.md)** | Tier 6 | `EpiVenus` (IRIS2_1 HFI v6 + Media Foundation MFT), `EpiCdsp` (FastRPC ~75% reuse from `EpiSensorRpc`) | **High–Medium** (`EpiCdsp` reuses proven FastRPC code; `EpiVenus` HFI v6 state machine is larger) | `PLANNED` / `STATIC` |
| **[tier7-udfps-fingerprint.md](tier7-udfps-fingerprint.md)** | Tier 7 | Goodix `GW9578` under-display optical fingerprint + Windows Hello `WBDI` | Implemented in [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi v1.0.0.3` + `SpacewarEngineAdapter` + `SpacewarFodOverlay`) | **`PROVEN`** |
| **[tier7-qctree-abi.md](tier7-qctree-abi.md)** | Tier 7 | Complete `QcTrEE.sys` `IOCTL_TR_EXECUTE_FUNCTION` ABI & `< 4 GiB` PA Shared Memory Buffer contract | Live-verified via `spacewar-fingerprint` (`goodixfp64` TA) and `spacewar-modem` (`EpiRmtfsMem` / `EpiIpa`) | **`PROVEN`** |
| **[tier7-wifi-ath11k.md](tier7-wifi-ath11k.md)** | Tier 7 | WCN6750 `ath11k` SNOC + APPS SMMU CB53 Stage-1 + `WiFiCx 1.0` / `NetAdapterCx 2.2` | **Medium (Boss Tier)** (large port, but Windows `WiFiCx` handles WPA3-SAE/EAPOL/supplicant) | `PLANNED` / `STATIC` |
| **[tier7-modem-volte.md](tier7-modem-volte.md)** | Tier 7 | MPSS PAS 4 + IPA v4.11 + `MBBCx` + MPSS-internal VoLTE/IMS + `Q6Voice` on `EpiAudio` + CoW `EpiRmtfs` | Stage 0–1C live-verified in [spacewar-modem](https://github.com/frost-1256/spacewar-modem) (4G LTE IPv4+IPv6); Dual-SIM / SMS / VoLTE-IMS next | **Stage 0–1C `PROVEN`** / Stage 2–3 `NEXT` |
| **[tier8-akatsuki-gpu.md](tier8-akatsuki-gpu.md)** | Tier 8 | System Vulkan ICD + `vkd3d-proton`, D3D11 + Native D3D12 FL 12.0 + Sparse VMA/PRR, `W-7b-2` deep standby, Multi-SoC profiles | All `spacewar` targets shipped in [akatsuki](https://github.com/frost-1256/akatsuki) (`v20.0.2.209` + FL 12.0 UMDs); off-AC DRIPS & non-`spacewar` `M6` remaining | **`PROVEN` (spacewar)** |
| **[tier9-qcpep-oss.md](tier9-qcpep-oss.md)** | Tier 9 | `EpiPep.sys` replacing `qcpep7325.sys` (all 71 stock `.sys` audited, 28 GDSCs, 32 BCMs, EPSS DVFS, VHDX dual-BCD anti-brick rollout) | **Hard (Final Boss)** (`Start=0` boot-critical; undertake after Tiers 1–7 shrink private PEP contracts) | `PLANNED` / `STATIC` |
