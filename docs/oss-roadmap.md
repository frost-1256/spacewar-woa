English | [日本語](oss-roadmap.ja.md)

# Open-Source Driver Roadmap — spacewar (SM7325)

Snapshot: 2027-01-02 — Nothing Phone (1) `A063` / `SM7325` (`spacewar`), live-verified on Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`) with `Mu-Silicium v38 RELEASE` UEFI.

This roadmap tracks replacing proprietary Qualcomm Windows drivers on Nothing Phone (1) with clean-room open-source drivers derived from reverse engineering and mainline Linux (`sm7325` / `kodiak` / `sc7280`) hardware descriptions, stopping only at physical hardware boundaries.

> **Status labels:** `PROVEN` (verified on hardware), `IN PROGRESS` (built or partially working, hardware validation underway), `PLANNED` (design/engineering target, not yet an active install path), and `OUT OF SCOPE` (hardware boundary).

---

## 1. Guiding Principle: OSS Host Stack vs. Signed Coprocessor Firmware

On SM7325, SoC Secure Boot and TrustZone (`PAS` SMC / QSEE) enforce OEM cryptographic signatures on firmware and TA images loaded onto remote coprocessors (`a660_*`, `adsp.mbn`, `cdsp.mbn`, `wpss.mbn`, `modem.mbn`, `vpu20_1v.mbn`, `goodixfp64.mbn`). Mainline Linux loads these same read-only signed blobs unchanged.

Everything executing on the Windows ARM64 host OS—bootloaders, UEFI/ACPI tables, kernel bus and IPC drivers, and user-mode graphics, audio, camera, NPU, video, biometric, and cellular stacks—can be implemented 100% open source.

---

## 2. Completed OSS Stack (`PROVEN`)

See [STATUS.md](../STATUS.md) for current operational notes and [subsystems.md](subsystems.md) for per-driver architectural rules.

| Layer | Repository | Summary |
|---|---|---|
| Multiboot | `u-boot-spacewar` ([guide](uboot-multiboot.md)) | Standalone Das U-Boot (`boot_<slot>`) for Android, Windows 11, Recovery, and USB live-boot |
| UEFI & ACPI | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 8-core `v38 RELEASE` BGRT UEFI (22H2 + 26H2 KEP, `UfsGuardDxe`) and DSDT `v36` |
| UFS Storage Guard | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) | Boot-Start `EpiUfsGuard.sys` blocking SCSI `UNMAP` and UFS LUN 1–5 writes |
| Display & GPU | [akatsuki](https://github.com/frost-1256/akatsuki) | WDDM 2.2 KMD + D3D11/D3D12 FL 12.0 & Vulkan 1.3 UMDs, 60/90/120 Hz, delayed PoFx deep standby |
| QUPv3 Buses | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | Clean-room I²C, UART, and GPI-DMA SPI drivers replacing stock `qci2c`, `qcuart`, `qcgpi`, `qcspi` |
| Touchscreen | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | 10-point multi-touch over 6 MHz `EpiSpi` + IRQ, display sleep/wake, DT2W + pocket guard |
| Internal Audio & VoLTE | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | PortCls WaveRT Q6APR speakers, earpiece, WCD9385 dual-mic, and CVD 2.4 Q6Voice VoLTE |
| Glyph LEDs | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) | AW21018 15-zone Windows Dynamic Lighting `LampArray` over `EpiI2c` + `EpiGlyphStudio` |
| Sensors | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | ADSP FastRPC file server (`EpiSensorRpc`) + UMDF2 `SensorsCx` (6 sensors, 360° auto-rotation) |
| GNSS / GPS | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) | UMDF2 `EpiGnss` over MPSS QMI `LOC` for Windows Location (`lfsvc`) with A-GNSS injection |
| NFC | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) | UMDF2 `NfcCx` NCI 2.0 driver (`EpiNfc`) over `EpiI2cSpb` (Proximity & PC/SC smartcard) |
| Hexagon CDSP / NPU | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) | GLINK FastRPC (`EpiCdsp`), WDDM 2.6 MCDM NPU (`EpiNpu`), and 27-export QNN `libcdsprpc.dll` |
| Venus Video Codec | [spacewar-venus](https://github.com/frost-1256/spacewar-venus) / [akatsuki](https://github.com/frost-1256/akatsuki) | Multi-session H.264/HEVC/VP9 HW decode, H.264/HEVC HW encode, Async MFT, and D3D11VA |
| Haptics | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | PM8350B 170 Hz LRA driver over SPMI Arbiter v5 + `EpiHapticsStudio` |
| Power, Qi & USB-C | [spacewar-port](https://github.com/frost-1256/spacewar-port) | `EpiPmicGlink` (replaces `qcpmicglink7325`) + `EpiPort` (27ch TSENS, Qi RX, Battery Share, OTG) |
| Cameras & Flash | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | 3-camera Windows AVStream (`IMX471`/`IMX766`/`S5KJN1`), 3-pass AF, and PM8350C Flash/Torch |
| Fingerprint | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | Windows Hello Goodix GW9578 WBDI QSEE bridge, WBF engine adapter, and WinUI 3 FOD overlay |
| Cellular Modem, Phone & SMS | [spacewar-modem](https://github.com/frost-1256/spacewar-modem) / [spacewar-phone](https://github.com/frost-1256/spacewar-phone) / [spacewar-messages](https://github.com/frost-1256/spacewar-messages) | CoW `epirmtfs`, `EpiIpa`, `EpiMbb`, `epiimsd` (LTE/5G NR, DSDV VoLTE & SMS), and WinUI 3 apps |
| Control Center | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | Unified 7-tab Nothing OS-style settings, Dual-SIM switcher, UFS health, and diagnostics |

---

## 3. Remaining OSS Roadmap (`IN PROGRESS` & `PLANNED`)

Implementation-grade register and ABI design specs for all remaining tiers are maintained in [specs/planned/README.md](specs/planned/README.md).

### Tier 1 — USB-C Analog Headset (`IN PROGRESS`)
- *Proven prerequisite:* Internal TFA9873 speakers/earpiece, WCD9385 dual-mic (`AMIC3`/`AMIC5`), and Q6Voice VoLTE are `PROVEN` in `spacewar-audio`.
- *Remaining:* Live hardware validation of `EpiAudio v1.2.0.0` (PC-built & test-signed) driving the `FSA4480` USB-C analog audio switch (`0x42` on `I2C1`) and WCD9385 RX headset endpoint (requires PM7325 `L17` regulator voting).

### Tier 2 — TLMM GPIO, SPMI Arbiter & Platform SMMU (`IN PROGRESS` / `PLANNED`)
- *Proven prerequisite:* All three QUPv3 GENI bus families (I²C, UART, GPI-DMA SPI) are `PROVEN` in `spacewar-qup`.
- *Remaining:*
  - `EpiGpio` (`IN PROGRESS`, PC-built & test-signed): `GPIOClx` controller for TLMM (`0x0F000000`, `pinctrl-sc7280` equivalent) replacing `qcgpio7325`.
  - `EpiSpmi` & `EpiPmicGpio` (`PLANNED`): SPMI PMIC Arbiter v5 (`spmi-pmic-arb` equivalent) and PMIC GPIO drivers replacing `qcspmi`/`qcpmic` across PM7325, PM8350B, PM8350C, and PMK8350.
  - `EpiSmmu` (`PLANNED`): Optional OSS APPS SMMU v2 replacement for `qcsmmu7325` preserving XBL `SMR[0..7]`.

### Tier 3 — Qualcomm IPC, Shared Memory & Subsystem Loader (`PLANNED`)
- *Goal:* Replace `qcipcc`, `qcsmem`, `qcglink`, `qcpil`, `qcsubsys`, `qcrpen`, and `qcipcrouter` underneath the already-`PROVEN` OSS Audio, Port, Sensors, CDSP, GNSS, and Modem stacks.
- *Remaining:*
  1. `EpiIpcc` + `EpiSmem` + `EpiSmp2p` (`qcom-ipcc`, `qcom/smem`, `qcom/smp2p` equivalents).
  2. `EpiGlink` (`qcom_glink_smem` SMEM transport).
  3. `EpiPil` (`qcom_q6v5_pas` TrustZone PAS SMC ELF segment loader and SSR recovery).
  4. `EpiQrtr` (`net/qrtr` Qualcomm IPC Router for QMI services).

### Tier 4 — Battery Miniclass, Thermal Framework & USB-C UCSI (`IN PROGRESS`)
- *Proven prerequisite:* `EpiPmicGlink` and `EpiPort` (27ch TSENS, Qi RX, Battery Share, charge limits, bypass, OTG) are `PROVEN` in `spacewar-port`.
- *Remaining (PC-built & test-signed, awaiting hardware validation):*
  - `EpiBatt`: `BattC` miniclass on `ACPI\QCOM0A2A` replacing `qcbattminiclass7325` / `qcabd`.
  - `EpiThermal`: Windows Thermal Framework cooling zones (`ACPI\QCOM06E5`) backed by 27ch TSENS / `LMh`.
  - `EpiUcsi` + `EpiUsbPhyFilter`: `UcmUcsiCx` USB Type-C PD policy driver (`ACPI\QCOM0AA4`) and DWC3/SNPS USB PHY helper replacing `qcusbcucsi7325` and stock USB filters.

### Tier 5 — Bluetooth HCI UART (`IN PROGRESS`)
- *Proven prerequisite:* Glyph LEDs, ADSP Sensors, PM8350B Haptics, DT2W + pocket guard, QMI GNSS, and NCI 2.0 NFC are `PROVEN`.
- *Remaining:* Hardware bring-up of `EpiBt` (PC-built & test-signed), a `BthMini` / `hci_qca` WCN6750 Bluetooth HCI driver over `EpiUart` (`COM2`, `QUP0 SE7`) replacing stock `qcbtuart`.

### Tier 6 — CDSP DirectML UMD & Venus Zero-Copy (`PLANNED`)
- *Proven prerequisite:* 3-camera AVStream + Flash, CDSP FastRPC + WDDM 2.6 MCDM NPU + QNN HTP v68 ABI, and multi-session Venus HW decode/encode + Async MFT + D3D11VA are `PROVEN`.
- *Remaining (optional enhancements):*
  - CDSP Stage 3B: DirectML metacommand UMD (`OpenAdapter12`) in `epinpu_umd.dll` for inbox Windows DirectML consumers alongside `onnxruntime-qnn`.
  - Venus polish: Zero-copy `CB10` OPB-to-GPU VA surface import, 10-bit `P010`, and Vulkan Video extensions.

### Tier 7 — `ath11k` Wi-Fi & Modem Bluetooth HFP (`PLANNED` / `IN PROGRESS`)
- *Proven prerequisite:* Windows Hello optical UDFPS (`spacewar-fingerprint`) and the full LTE/5G NR + Dual-SIM DSDV VoLTE/SMS stack (`spacewar-modem` / `SpacewarPhone` / `SpacewarMessages`) are `PROVEN`.
- *Remaining:*
  - WCN6750 Wi-Fi (`PLANNED`): Port mainline `ath11k` (SNOC + APPS SMMU `CB53` Stage-1 + QMI/CE) to Windows `WiFiCx 1.0` / `NetAdapterCx 2.2`, replacing `sarv2-allow`-patched `qcwlan7325.sys`.
  - Cellular Voice (`IN PROGRESS`): Bluetooth HFP headset call routing and long-call endurance testing.

### Tier 8 — Modern Standby DRIPS & Multi-SoC GPU Validation (`IN PROGRESS` / `PLANNED`)
- *Proven prerequisite:* All `spacewar` GPU/display targets (D3D11/D3D12 FL 12.0, Vulkan 1.3 + Sparse/PRR, `vkd3d-proton`, `W-7b-2` deep standby, dynamic SoC/panel profiles) are `PROVEN` on 22H2 & 26H2, reducing off-AC standby drain by 31% (`~378 mW → 260.2 mW`, 12/14 DRIPS-constrained devices at `0.00s`).
- *Remaining:*
  - Modern Standby HW DRIPS (`IN PROGRESS`): Resolve the remaining `0%` HW DRIPS blockers isolated via ETW — stock `\_SB.URS0` (`UrsSynopsys`) 1 Hz D0/D3 thrashing, `qcpep` `ARC` (`cx`/`xo`/bus BW) vetoes, and periodic `qcwlan` wakes.
  - Multi-SoC WoA (`PLANNED`): Hardware validation of Akatsuki Phase 6 (`M6`) dynamic SoC/panel profiles on non-`spacewar` Adreno 6xx/7xx/8xx devices.

### Tier 9 — OSS Windows PEP Replacement (`qcpep7325.sys`, `PLANNED`)
- *Target:* Replace boot-critical `qcpep7325.sys` (`Start=0`) with `EpiPep.sys` after Tiers 1–7 minimize proprietary private PEP contracts.
- *Scope:* GCC/DISPCC/GPUCC/CAMCC/VIDEOCC clocks & GDSCs, RPMh (`CMD-DB`/`RSC`/`BCS`/`VRM`) voltage voting, ICB/NoC (`BUSARB`) interconnect voting, and PSCI/CPPC CPU idle + Windows `PoFx` DRIPS coordination, staged via a dual-BCD VHDX anti-brick workflow.

---

## 4. Hardware Boundaries (`OUT OF SCOPE`)

| Component | Reason |
|---|---|
| Coprocessor & TrustZone TA binaries | `.mbn` / `.bin` / `.elf` / `.mdt` images (`a660_*`, `adsp/cdsp/wpss/modem.mbn`, `vpu20_1v.mbn`, `goodixfp64.mbn`) are signature-enforced by SM7325 Secure Boot / TZ PAS & QSEE; OSS host drivers load user-supplied stock blobs at runtime |
| USB-C DisplayPort Alt-Mode / USB 3.x | Nothing Phone (1) wires the USB-C port for USB 2.0 only (no SuperSpeed or DisplayPort lanes) |

---

## 5. Companion Projects (`PROVEN`)

- [woa-toolbox](https://github.com/frost-1256/woa-toolbox): PC diagnostics, repair, GPU switching, and UEFI/GPT recovery suite combining a WinUI 3 desktop frontend with a shared Rust core (`woa-core`), `egui` UI, CLI, and MCP server.
- [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android): LineageOS 24.0 + KernelSU NDK port of `EpiGlyphStudio` sharing `spacewar-glyph`'s C++17 core (`wiring=7`, dot-matrix OLED UI, Playback Capture visualizer).
