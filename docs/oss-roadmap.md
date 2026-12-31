English | [日本語](oss-roadmap.ja.md)


# Full Independent Open-Source Driver Roadmap — spacewar (SM7325)

Snapshot: **2026-12-31**, Nothing Phone (1) A063 / SM7325 (`spacewar`).

This document records the long-term architectural roadmap whose ultimate goal is to bring up **virtually every hardware feature on the Nothing Phone (1)** on Windows 11 ARM64 — writing **independent open-source drivers based on reverse engineering** and mainline Linux (`sm7325` / `kodiak` / `sc7280`) hardware descriptions wherever needed, stopping only at true physical hardware boundaries (such as USB-C USB 2.0-only wiring and SoC Secure Boot signatures on remote coprocessor/TA binaries).

> **Scope note:** Labels follow the repository convention (**PROVEN**, **IN PROGRESS**, **PLANNED**, **OUT OF SCOPE**). `PLANNED` items are research/engineering targets, not promises or currently supported installation paths.

---

## 1. Guiding Principle: OSS Drivers vs. Hardware-Signed Firmware

On SM7325, SoC Secure Boot and TrustZone (`PAS` SMC) enforce cryptographic Qualcomm/Nothing signatures on subsystem firmware images loaded onto remote coprocessors (`a660_gmu.bin`, `a660_sqe.fw`, `a660_zap.elf`, `adsp.mbn`, `wpss.mbn`, `modem.mbn`). Even mainline Linux loads these read-only firmware blobs unchanged.

Everything running on the **Windows ARM64 host OS** (kernel drivers, bus drivers, IPC/transport drivers, user-mode graphics/audio/networking/telephony stacks, and ACPI/UEFI/U-Boot firmware) can be written 100% open source.

---

## 2. Already 100% Open Source (`PROVEN`)

| Layer / Subsystem | Repository | Current Proven Status |
|---|---|---|
| **Multiboot Bootloader** | `u-boot-spacewar` | Standalone Das U-Boot (`boot_<slot>`) for Android & Windows 11, Recovery/Fastboot, USB live-boot |
| **UEFI & ACPI** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 8-core silent BGRT UEFI (`v37-ufs-guard RELEASE`, `UfsGuardDxe` `fPowerOnWPEn=1`) + DSDT `v36` |
| **UFS 3-Layer Storage Guard** | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) | OS `DisableDeleteNotify=1` + Boot-Start KMDF `EpiUfsGuard.sys` (blocks UNMAP & LUN 1–5 writes) + UEFI `fPowerOnWPEn=1` + JEDEC `bPreEOLInfo` health |
| **Display & WDDM 2.2 GPU** | [Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki) | `v20.0.2.209` + FL 12.0 UMDs: 60/90/120 Hz DWM, **D3D11 + native inbox D3D12 FL 12.0** (`D3d12Apps=*`, Tiled Resources Tier 2 + HW PRR), OS-wide Vulkan 1.3 ICD/WSI + Sparse VMA + Turnip zombie BO queue, `vkd3d-proton v3.2`, dynamic SoC/panel profiles, `W-7b-2` delayed PoFx F1 deep standby, `W-5a` CB0 auto-recovery |
| **Touchscreen** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | `v24.0.0.8`: 10-point multi-touch over 6 MHz `EpiSpi` + `GpioInt` IRQ, display sleep/wake, DT2W + `EpiSensors` proximity pocket guard |
| **Internal Audio (Speakers, Earpiece, Mic & VoLTE Q6Voice)** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | `v1.3.0.6` PortCls WaveRT + Q6Voice CVD 2.4 (`MVM/CVS/CVP` passive dual-control): dual TFA9873 speakers, top-earpiece (`0x34`) Receiver fix, WCD9385 dual-mic full-duplex, and live audible VoLTE audio |
| **Glyph LEDs** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) / [Android](https://github.com/frost-1256/spacewar-glyph-android) | `v1.0.0.5` AW21018 KMDF/VHF `LampArray` (400 kHz `EpiI2c`, `wiring=7`) + `EpiGlyphStudio` + LineageOS 24.0 port |
| **QUPv3 GENI All 3 Buses (I²C / UART / GPI+SPI)** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | 5-driver OSS stack (`EpiI2c v1.0.0.9`, `EpiI2cSpb v1.0.0.11`, `EpiUart v1.0.0.11`, `EpiGpi v1.0.0.7`, `EpiSpi v1.0.0.8`): completely replaces & removes stock `qci2c`, `qcuart`, `qcgpi`, `qcspi` (zero `VOTE2` writes, all idle in D3) |
| **Sensors (ADSP SSC)** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | `EpiSensorRpc` FastRPC file server + UMDF2 `SensorsCx` (`EpiSensors v1.0.0.1`): accel, gyro, mag, ALS, proximity & 360° auto-rotation |
| **GNSS / GPS (MPSS QMI `LOC`)** | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) | `EpiGnss v1.0.0.3` UMDF 2.31 (`ACPI\QCOM0A6C` → `GUID_DEVINTERFACE_GNSS`): replaces `qcgnss.dll`, live-verified 20–22 SVs, 15.6–22 m accuracy, 4.3 s warm TTFF, A-GNSS time + position injection |
| **NFC (NXP NCI 2.0 / `NfcCx`)** | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) | `EpiNfc v1.0.0.2` UMDF 2.31 + `NfcCx0102` over `EpiI2cSpb v1.0.0.9` (`IC10 0x28`) + companion SSDT: `ProximityDevice`, PC/SC `Microsoft IFD 0`, NFC-A ISO-DEP & NFC-F T3T (FeliCa) verified live |
| **Hexagon CDSP / NPU (FastRPC + MCDM)** | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) | `EpiCdsp v1.0.0.7` + **`EpiNpu v1.0.0.1` MCDM** + `libcdsprpc.dll`: `13/13` SMMU CBs safe, Root/Signed/Unsigned PDs, HVX (`3.12 GB/s`) & HMX AI conv (`262.7 µs/iter`), Device Manager *Neural processors*, DXCore NPU & live Task Manager NPU utilization (`99.2%`) |
| **Venus VPU Hardware Video Decode, D3D11VA & Media Foundation MFT** | [spacewar-venus](https://github.com/frost-1256/spacewar-venus) / [Akatsuki](https://github.com/frost-1256/akatsuki) | `EpiVenus v1.0.0.13` (ABI v5, `OUTPUT_ORDER_DECODE`, `VenusSocProfile`) + `EpiVenusMft.dll` (`MF_SA_D3D11_AWARE` DXGI NV12) + Akatsuki SoC-agnostic D3D11VA (`DXGI_FORMAT_NV12`, `ID3D11VideoProcessor`, VP9/H.264): 100% bit-exact, 1080p60 64.3/85.4 fps, **live Chrome HW video decode up to 4K** |
| **Haptics (PM8350B LRA)** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | `EpiHaptics v1.0.0.3` over SPMI Arbiter v5: 170 Hz LRA touch/typing feedback & music kick sync |
| **USB-C PD / OTG, Qi, Thermal & PMIC GLINK** | [spacewar-port](https://github.com/frost-1256/spacewar-port) | `EpiPmicGlink v1.0.0.1` (replaces `qcpmicglink7325.sys`) + `EpiPort v1.0.0.8` (w/ `EpiFlash` boost interlock): 27ch TSENS, Qi RX, 5 W Battery Share, live VBUS/IBUS, mA limit, 50–100% limit, bypass charging, automatic OTG |
| **3-Camera Stack & PM8350C Flash** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | `EpiFlash v1.0.0.3` + `EpiCam v1.0.1.0` + `EpiCamAvs v1.0.0.9`: native Windows 11 3-camera AVStream (50 MP w/ QSC / 16 MP / 4K30 / 1080p60 / 120fps), 3-pass AF w/ mode-switch 3A/VCM resume (still-photo green tint & shutter blur cured), PM8350C Flash & Torch |
| **Under-Display Optical Fingerprint (Windows Hello)** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | `SpacewarFpWbdi v1.0.0.4` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` (WinUI 3): 20/20 Settings enrollment, UAC, zero-swipe Lock Screen unlock (`TokenUIAccess=1`), scoped QUP1 standby lease, Android-isolated QSEE FS |
| **Cellular Modem, Phone & Messages (LTE / 5G NR / DSDV VoLTE / SMS)** | [spacewar-modem](https://github.com/frost-1256/spacewar-modem) / [spacewar-phone](https://github.com/frost-1256/spacewar-phone) / [spacewar-messages](https://github.com/frost-1256/spacewar-messages) | **Stage 0–3D + DSDV live-verified**: `SpacewarModem` boot service + `EpiRmtfsMem` + CoW `epirmtfs` + `EpiIpa v1.0.0.14` + `epiipaqmi` + `EpiMbb v1.0.0.28` (Dual-SIM, MO/MT SMS `WMS`, 5G NR EN-DC) + `epiimsd` (DSDV `sub=0`+`sub=1` VoLTE/SMSoIP + automatic `EpiAudioVoice` + Dual-SIM SMS IPC) + standalone WinUI 3 **`SpacewarPhone`** & **`SpacewarMessages`** (Fluent 2 & Nothing OS themes) |
| **Unified Control Center** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | `Spacewar Manager v1.0.0.12`: 7-tab Nothing OS UI + WinRT Dual-SIM switcher, UFS 3-layer Guard & JEDEC Health, Diagnostics (OSS QUPv3, Fingerprint, UFS), DT2W, PMIC boost interlocks, standby AudioHub pause, 60/90/120 Hz, DWM refresh |

---

## 3. Dependency-Ordered OSS Replacement Ladder

Building from the bottom up removes proprietary dependencies layer by layer so each subsystem unlocks the next. Detailed implementation-grade `PLANNED` / `STATIC` design specifications for all remaining tiers (Tiers 1–9 plus SMMU/USB/UCSI and `QcTrEE` ABI) are archived in **[docs/specs/planned/](specs/planned/README.md)**.

### Tier 1 — Internal Audio & Microphone (`Stage 1 & Full-Duplex Mic PROVEN` / `Multi-Mic & Headset IN PROGRESS / PLANNED`)
- **Replaces:** `qcadcm7325` (incompatible GPR vs stock APR ADSP), `qcaucd7325`, `qcaudminiport7325`, `qcslimbus7325`, missing TFA9873 amp driver.
- **Stage 1 (Stereo Speakers — `PROVEN`, 2026-12-27, `spacewar-audio`):**
  - **Transport & DSP:** Independent Q6APR (`apr_audio_svc` over `\Device\GLINK`) implementing `Q6Core`, `Q6AFE` (`PRIMARY_MI2S_RX` `0x1000` on `SD1` GPIO99, 48 kHz S32_LE, 3.072 MHz), `Q6ADM` (V5/V8), and `Q6ASM` (`PA | 1<<32` contiguous ring verified on SMMU CB22 Stage-1 bypass).
  - **Smart Amps:** Independent dual NXP/Goodix **TFA9873** (`rev 0x0B73`) register driver (`0x34` upper/left slot 0, `0x35` lower/right slot 1 over open-drain TLMM GPIO8/9 I2C + GPIO101 active-HIGH reset; no proprietary DSP firmware required).
  - **Windows Audio:** PortCls WaveRT + Topology driver (`EpiAudio.sys`, `ROOT\EPIAUDIO` / future `ACPI\AKAT0002`, WASAPI, OS volume/mute, lazy power-down, 3-stage pure-integer dynamic speaker protection DSP).
- **Stage 2 (Internal Microphones `PROVEN`, `v1.1.0.1`; USB-C Analog Headset `PLANNED`):**
  - **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro → `TX_CDC_DMA_TX_3` sharing the ref-counted GLINK/APR hub with speakers: verified live on real silicon for 1ch exclusive (`4096` frames) & shared capture, simultaneous full-duplex, and dual-mic stereo (**`AMIC3`** primary + **`AMIC5`** secondary; `AMIC1` silent).
  - **FSA4480** USB-C analog switch (`0x42` on I2C1 `0x00984000`) + WCD938x RX headset endpoint (`PLANNED`).

### Tier 2 — SoC Low-Level Bus & Pin Drivers (`PLANNED`)
Small, self-contained MMIO drivers whose hardware programming models are fully documented in mainline Linux; replacing these eliminates Qualcomm's proprietary bus drivers for Touch, Audio, BT, NFC, and PMIC:
1. **TLMM GPIO (`pinctrl-sc7280` equivalent)** — replaces `qcgpio7325`. Direct `0x0F000000` GPIO/IRQ controller (`GPIOClx`).
2. **SPMI PMIC Arbiter (`spmi-pmic-arb` equivalent)** — replaces `qcspmi` / `qcpmic`. Unlocks direct open-source access to PM7325, PM8350B, PM8350C, PMK8350 (regulators, buttons, HV haptics, charger registers).
3. **QUPv3 GENI I2C / UART / GPI+SPI (ALL 3 BUSES `PROVEN` in [spacewar-qup](https://github.com/frost-1256/spacewar-qup)!)** — completely replaces and removes stock `qci2c7325`, `qcuart7325`, `qcgpi7325`, and `qcspi7325`. Built with independent clean-room `AeoB` + KMDF `PoFx` registration and zero `VOTE2` (`0x00152008`) writes (`PAGE_READONLY` across all 6 binaries): `EpiI2c v1.0.0.7` + `EpiI2cSpb v1.0.0.5` (`0.1`/`0.2`/`1.1` + `QUP1 SE6` UDFPS clock, zero I²C bit-banging), `EpiUart v1.0.0.9` (`COM1` all 8 live gates + WCN6750 BT `COM2`), and `EpiGpi v1.0.0.5` + `EpiSpi v1.0.0.6` (`SP14` 48 MHz DFS Lv2 via `CONFIG0.D2=0x00020008`, FT3680 6 MHz full-duplex `~605–643 µs` avg, 0 errors/timeouts) — all cold-boot proven live on silicon.

### Tier 3 — Qualcomm IPC, Shared Memory & Subsystem Loader (`PLANNED`)
The backbone shared by ADSP, WPSS, CDSP, and MPSS — replacing this tier eliminates `qcipcc`, `qcsmem`, `qcglink`, `qcpil`, `qcsubsys`, `qcrpen`, and `qcipcrouter`:
1. **IPCC + SMEM + SMP2P** — mainline `qcom-ipcc`, `qcom/smem`, `qcom/smp2p` equivalents.
2. **GLINK SMEM Transport** — mainline `qcom_glink_smem` equivalent; plugs directly underneath OSS Audio, OSS Battery/USB-PD, and OSS Modem.
3. **PIL / PAS Subsystem Loader** — mainline `qcom_q6v5_pas` equivalent (TrustZone PAS SMC authentication + ELF segment loader + SSR crash recovery, reusing Akatsuki's SMC infrastructure).
4. **QRTR (Qualcomm IPC Router)** — mainline `net/qrtr` equivalent (required for QMI services: Modem, Sensors, Thermal, GNSS).

### Tier 4 — Power, Battery Gauge, USB-PD / UCSI, Wireless Charging & Thermal (`EpiPmicGlink + Qi/Reverse + TSENS PROVEN` / `BattC & Windows Thermal Framework PLANNED`)
- **PMIC GLINK, Qi Wireless, Reverse Charging & TSENS (`PROVEN`, [spacewar-port](https://github.com/frost-1256/spacewar-port) `EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`):** Full independent OSS drop-in replacement for `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` (`PMIC_RTR_ADSP_APPS`, all 19 IOCTLs + `qcabd`/ACPI compatibility + inverted battery rate sign fix), unlocking 27ch SM7325 TSENS SoC temperatures, live Qi RX (`9.0 V / 628 mA`), 5 W Battery Share (`STWLC38` `WLS_BOOST_EN` with kernel-level `EpiFlash` & USB-PD safety guards), live USB VBUS/IBUS, direct mA charge current limit (`6547 mA` max), 50–100% charge limit, hardware bypass charging, and automatic USB-C OTG role switching.
- **Remaining Tier 4 (`PLANNED`):** Optional OSS `BattC` miniclass (`qcbattminiclass` replacement) and Windows Thermal Framework (`TSENS` / `LMh` cooling zones).

### Tier 5 — Bluetooth, Sensors, GNSS, NFC, Glyph LEDs & Haptics (`Sensors, GNSS, NFC, Glyph & Haptics PROVEN` / `BT PLANNED`)
- **Glyph LEDs (`PROVEN`, [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`):** Awinic AW21018 (`0x20`, 400 kHz hardware `EpiI2c` + GPIO18 EN) → Windows VHF `LampArray` (Dynamic Lighting, live-verified `wiring=7` physical ring/bar coordinates) + `EpiGlyphStudio` (`v1.0.0.6`).
- **Sensors (`PROVEN`, [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`):** Independent FastRPC `apps_std` file server (`EpiSensorRpc`) + QMI/SSC protobuf UMDF2 `SensorsCx` (`EpiSensors`) exposing accel, gyro, mag, ambient light, and proximity (360° auto-rotation & auto-brightness).
- **Haptics (`PROVEN`, [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`):** PM8350B HV Haptics (`0x3F0`/`0x3F1` EE0 + read-only `0x3F2` EE3 over SPMI Arbiter v5) → `EpiHaptics.sys` + `EpiHapticsStudio` (touch/typing feedback, up to 30 hits/s music kick sync, `Vrms`/watchdog protection).
- **Double-Tap-to-Wake (DT2W) + Proximity Pocket Guard (`PROVEN`, [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) `v24.0.0.8` + [spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.10`):** FocalTech `FT3680` low-power gesture standby (`0xD0 = 0x01`, `0xD3` gesture read pairing stock `0x25` single-tap interrupts within `40–600 ms` plus `0x24`) wakes Windows 11 via `PoSetSystemState`, gated by `EpiSensors` (`PKEY_SensorData_ProximityDetection`) to prevent pocket mistouches, with a System-tab toggle in `Spacewar Manager`.
- **GNSS / GPS (`PROVEN`, [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `v1.0.0.3`):** UMDF 2.31 driver replacing `qcgnss.dll` on `ACPI\QCOM0A6C`, publishing `GUID_DEVINTERFACE_GNSS` for Windows Location Service (`lfsvc`) over MPSS QMI `LOC (0x10 v2)` (`\\.\IPC`) with A-GNSS UTC time & coarse position injection — live-verified on silicon with `Windows.Devices.Geolocation.Geolocator` (`Source=Satellite`, 20–22 SVs used, `15.6–22 m` accuracy, `PDOP=1.4 / HDOP=1.2 / VDOP=0.8`, 19.4 s cold / 4.3 s warm TTFF).
- **NFC (`PROVEN`, [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `v1.0.0.2`):** UMDF 2.31 + Windows inbox `NfcCx0102` NXP NCI 2.0 driver over `EpiI2cSpb v1.0.0.9` (`IC10 0x28`, 560 B transfers) + companion SSDT (`ACPI\NXP1001`) — live-verified `ProximityDevice`, PC/SC `Microsoft IFD 0` smartcard reader, NFC-A ISO-DEP (contactless EMV/smartcard + tap chime), and NFC-F T3T (FeliCa) detection.
- **Bluetooth (`btqca` / HCI UART, `PLANNED`):** Mainline `hci_qca` over QUPv3 UART → Windows Bluetooth HCI (`BthMini` / `SerCx2`).

### Tier 6 — Camera Pipeline, Flash, Hexagon CDSP/NPU & Hardware Video Codec (`3-Camera, Flash, CDSP Stage 1–2 & Venus Decode/MFT PROVEN` / `Venus Encode & DirectML UMD PLANNED`)
- **3-Camera Stack & PM8350C Flash (`PROVEN`, [spacewar-camera](https://github.com/frost-1256/spacewar-camera) `EpiFlash v1.0.0.3` + `EpiCam v1.0.1.0` + `EpiCamAvs v1.0.0.9`):** Independent OSS Titan CAMCC, CCI0/1, CSIPHY0/2/3 (D-PHY & 3-trio C-PHY), and Lite0 CSID/VFE WM0 (dedicated 64 KiB header page + `qcsmmu7325` `CB19` Stage-1) stack exposing Front `IMX471` (16 MP), Rear Wide `IMX766` (50 MP with factory QSC `0x1E30→0xC800`, 4K30, 1080p60, 120fps profiles), and Rear UW `S5KJN1` (50 MP Quad-Bayer, 4K30, 1080p60) natively to Windows 11 Camera with 3-pass `AK7377`/`DW9800W` AF, damped AE/AWB, and PM8350C Flash/Torch (with `EpiPort` boost interlock).
- **Hardware Video Decode, D3D11VA & Media Foundation MFT (`qcom,venus@aab0000`):**
  - **Stage 0–2 (`PROVEN`, [spacewar-venus](https://github.com/frost-1256/spacewar-venus) `EpiVenus v1.0.0.13` + `epivenusctl.exe` + `EpiVenusMft.dll` + [Akatsuki](https://github.com/frost-1256/akatsuki) `epiumd_vk.dll` D3D11VA):** Independent OSS Qualcomm Venus `IRIS2_1` KMDF driver (SoC-profiled `VenusSocProfile`, cached OPB + `METHOD_OUT_DIRECT`, `OUTPUT_ORDER_DECODE`, AppContainer `GUID_DEVINTERFACE_EPIVENUS` ABI v5) + D3D11-aware `IMFDXGIDeviceManager` Async MFT (`MF_SA_D3D11_AWARE`, multi-frame pipelining) + SoC-agnostic Akatsuki `epiumd_vk.dll` `DXGI_FORMAT_NV12` / Y-UV SRVs / `ID3D11VideoProcessor` / D3D11VA (`VP9_VLD_PROFILE0` & `H264_VLD_NOFGT`, auto-disables cleanly on non-VPU devices) — live-verified on silicon with **H.264 / HEVC / VP9 720p 100% bit-exact to `ffmpeg`**, 1080p60 **64.3 fps H.264 / 85.4 fps HEVC** (CLI) & **45.8/47.6 fps** (pipelined MFT), `epivideotest` **12/12 PASS**, and **live Google Chrome (`chrome.exe`) HW video decode up to 4096×2160** with zero clock/GDSC leaks.
  - **Stage 3 (`PLANNED`):** Multi-session concurrent VPU decode, hardware video encode, zero-copy CB10 OPB → GPU VA import, and optional 10-bit `P010` / Vulkan Video.
- **CDSP / Hexagon NPU (`FastRPC` → Windows NPU / MCDM):**
  - **Stage 1 (`PROVEN`, [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) `EpiCdsp v1.0.0.7`):** Independent OSS FastRPC driver (`EpiCdsp.sys`, `Class=System`) + `libcdsprpc.dll` + `epicdspctl` over GLINK (`13/13` SMMU `CB25..CB37` safe, `adsp_default_listener` `apps_std` + `apps_mem` `INIT_MMAP`/`INIT_MUNMAP`, live-verified Root-PD, Signed User-PD `libsysmonquery_skel.so` `0` & `libbenchmark_skel.so` `benchmark_get_hvx_units = 512`, Unsigned User-PD `fastrpc_shell_unsigned_3`, and `libcdsprpc.dll` ABI).
  - **Stage 2 (`PROVEN`, [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) `EpiNpu v1.0.0.1` — Windows NPU visibility & utilization):** Independent **MCDM WDDM 2.6 (`Class=ComputeAccelerator` / `ComputeOnly=1`) miniport** (`EpiNpu.sys` + `epinpu_umd.dll`) registering `DXCORE_HARDWARE_TYPE_ATTRIBUTE_NPU` (`2` execution nodes: Compute + Copy/Paging, 2-level CPU_VIRTUAL `GpuMmu`, 0 FP instructions) — live-verified under Device Manager (*Neural processors*), `DXCore`, and Windows 11 Task Manager **NPU** (`99.2%` live utilization synchronized with real Hexagon 770 HMX+HVX execution via `epinpudemo.exe`).
  - **Stage 3 (`PLANNED` — ONNX Runtime QNN EP & DirectML integration):** Expand `libcdsprpc.dll` FastRPC ABI coverage for `onnxruntime-qnn` (`QnnHtpV68Stub.dll` + `libQnnHtpV68Skel.so`, matching SM7325 Hexagon v68 / HTP) with automatic `EpiNpu` Node-0 utilization tracking, and optionally add a DirectML metacommand UMD (`OpenAdapter12`) on `epinpu_umd.dll`.

### Tier 7 — Heavyweight Networking, Telephony & Biometrics (`UDFPS Fingerprint PROVEN` / `Modem Stage 3D DSDV VoLTE+SMS PROVEN` / `Wi-Fi PLANNED`)
1. **Wi-Fi (WCN6750 — `ath11k` port, `PLANNED`):** Replaces proprietary `qcwlan` (`sarv2-allow` patched). Full open-source port of mainline `ath11k` (QMI/CE/HT/VHT/HE + WPSS/MHI/SNOC transport) to Windows `NetAdapterCx` / WiFiCx.
2. **Cellular Modem + IMS / VoLTE + Dual SIM DSDV (`Stage 0–3D PROVEN`, `spacewar-modem` + [spacewar-phone](https://github.com/frost-1256/spacewar-phone)):** Full Akatsuki-style independent open-source modem stack on Windows ARM64:
   - **Stage 0 (`PROVEN`, 2026-12-30):** Independent KMDF `EpiRmtfsMem.sys v1.0.0.3` (3 MiB `< 4 GiB` contiguous DMA buffer with 4 KiB lower/upper XPU guard pages and `QcTrEE` `QCOM_SCM_MP_ASSIGN` 3-VMID `{HLOS(3), MSS_MSA(15), NAV(0x2B)}` matching `qcom,vm-nav-path`) + SSR-safe Copy-on-Write `epirmtfs.exe` (zero raw UFS LUN 5 writes) + `epimodemprobe.exe`.
   - **Stage 1A–1C (`PROVEN`, 2026-12-30):** Independent KMDF **`EpiIpa.sys v1.0.0.12`** (IPA v4.11 PAS 15 `yupik_ipa_fws.elf` auth, PoFx/PEP `AeoB`, `qcsmmu7325` MMUI, SMP2P `ipa`, AP EE0 GSI rings `ep=7/9/2/16`, 6/6 immediate init commands, 8-byte QMAPv5 Generic(4) UL/DL DMA) + **`epiipaqmi.exe`** (`QMI_IPA 0x0031` handshake `result=0`) + **`EpiMbb.sys`** (`MBBCx 1.0` + `NetAdapterCx 2.2` over direct `qcipcrouter7325.sys` KMDF `QUERY_INTERFACE`). **Live-verified on real 4G LTE** dual-stack IPv4 + IPv6 SLAAC.
   - **Stage 2–2.5 (`PROVEN`, 2026-12-31):** `SpacewarModem` (`epimodemd.exe`) cold-boot auto-start service, **`EpiMbb.sys v1.0.0.27`** Dual-SIM (`MobileBroadbandSlotManager` switching in `Spacewar Manager v1.0.0.11`), full `MBIM_UUID_SMS` ↔ QMI `WMS` (`0x05`) with dedicated `kPortWms` MT indication ring (live OTA MO/MT SMS verified with Windows 11 notification), and 5G NR NSA/SA EN-DC (`NAS 0x4D` + `MBIM_RSRP_SNR_INFO`).
   - **Stage 3A–3D + DSDV (`PROVEN`, 2026-12-31):** **`epiimsd.exe`** AP-hosted `QMI_IMSDCM (0x0302)` CSI server (`WDS BIND_MUX -> BIND_SUB` + `OPT 0x31/0x35`) + dual-subscription `IMSA`/`VOICE` monitors achieving **simultaneous Dual-SIM Dual-VoLTE (`sub=0` + `sub=1` `VoIP=FULL_SERVICE`, `SMSoIP=FULL_SERVICE`)**, automatically driving **`EpiAudio.sys v1.3.0.6`** CVD 2.4 Q6Voice (`MVM/CVS/CVP` passive dual-control `0x11327`, CVP API v2 `0x1328F/0x1328E`, stereo MFC `0x10912`, `VoiceInterlock`, speaker `0x34+0x35` & top-earpiece `0x34`) over `\\.\EpiAudioVoice`, paired with the standalone WinUI 3 ARM64 **[SpacewarPhone](https://github.com/frost-1256/spacewar-phone)** app (Fluent 2 & Nothing OS themes) via `\\.\pipe\SpacewarPhone`.
3. **Under-Display Optical Fingerprint (`Goodix GW9578` QSEE Bridge + Native Windows Hello WBF, `PROVEN` — Stages 0–3 Complete, [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)):** Inspired by `UniXNU/NativeTouchID`'s QSEE TA bridge architecture, instead of touching TZ-locked `QUP1 SE6` directly from Windows, **`SpacewarFpWbdi.sys v1.0.0.3`** loads Nothing's stock signed **`goodixfp64.mbn`** TA (reassembled at runtime from user firmware, never committed) into TrustZone via `QcTrEE`'s `PassThroughService` (`0x32000101` / `0x32000203`) + `< 4 GiB` `MemShareService` SMB, services QSEE FS (`0x0A`) and GPFS/FTS (`0x7000`) directly in kernel mode on Windows NTFS (keeping stock `QcTrEE\Parameters\FSListener = 0` and leaving Android `persist`/`userdata`/RPMB completely untouched), while `EpiI2cSpb v1.0.0.5` supplies the `QUP1 SE6` clock via `qcpep` `AeoB`. Paired with **`SpacewarEngineAdapter.dll`** (WBF V3 `/INTEGRITYCHECK`, SHA-256 + SHA-1 OIDs, orphan TA slot sync, alongside inbox `WinBioSensorAdapter.dll` & `WinBioStorageAdapter.dll`) and **`SpacewarFodOverlay.exe`** (LocalSystem service -> Session-N `TokenUIAccess=1` `ZBID_UIACCESS` broker -> WinUI 3 / Fluent 2 32-bit ARGB overlay with 4-orientation tracking and instant `#FFFFFF` SDR 100% illumination), native **Windows 11 Settings 20/20 enrollment**, **UAC**, and **zero-swipe instant Lock Screen unlock right over the clock curtain** (141–188 ms) are all **live-proven on silicon**.

### Tier 8 — Remaining Akatsuki GPU / Display Goals (`ALL SPACEWAR TARGETS PROVEN in v20.0.2.209 + FL 12.0`)
- **DONE (`PROVEN`, `v20.0.2.194`–`v20.0.2.209` + FL 12.0 UMDs):**
  - **60 / 90 / 120 Hz dynamic refresh rate** (`EpiDsiBoost=2`, `7.59 ms`), persistent **`VkPipelineCache`**, KMD W-2b `SlowSubmit` elimination, **W-5a CB0 auto warm-restart recovery + Turnip deferred zombie BO queue** (4,352/4,352 GPU jobs, 0 failures), and **Chrome/Electron `epiumd_vk.dll` optimization + `PagingFenceValue` sync fix** (`epid3dtest` 45/45 in 720 ms / `many_objects` 16 ms = 27.4×).
  - **Milestones A & B (`PROVEN`):** OS-wide Vulkan 1.3 ICD & Win32 WSI + zero-patch **`vkd3d-proton v3.2`** (116.1 FPS) + **Turnip Sparse VMA & SMMU HW PRR** (`prr=1`, `epivkprobe --sparse-prr-test` 4/4 PASS).
  - **Milestone D / Phase 5 (`M5.0`–`M5.4` + Genuine FL 12.0 `PROVEN`, `0faf658`):** Native WDDM 2.2 D3D12 UMD (**`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`**) and D3D11 UMD (**`epiumd_vk.dll`**) upgraded to genuine **Feature Level 12.0** (`ResourceBindingTier=2`, `TiledResourcesTier=2` via Turnip sparse + HW PRR, `TypedUAVLoadAdditionalFormats=TRUE`, `epid3d12demo.exe --all` 6/6 PASS, OS-wide `D3d12Apps=*`, `dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`, Task Manager **`DirectX 12 (FL 12.0)`** live-verified).
  - **Milestone E / Phase 6 (`M6-1`–`M6-3` `PROVEN` on `spacewar`):** Dynamic SoC/panel profile selection (`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`), `EPI_ESCAPE_QUERY_GPU_INFO` Turnip handshake, and `docs/PORTING_GUIDE.md`.
  - **Milestone C / `W-7b-2` Deep Standby Stage C1–C3 + Delayed Collapse (`PROVEN`):** 6-component PEP0-aligned PoFx (`G0MD/G4MD/G5MD`), configurable `EpiDeepStandbyDelaySec`, W1C stale SMMU FSR clear on warm restart, `VidMem` `PreservedDuringStandby=TRUE`, W-4b automatic wake recovery (verified on `EpiDeepStandby=3` + `DelaySec=30`: 10s fast wake + 45s deep standby collapse/wake, 0 failures).
- **PC-Built & Test-Signed OSS Peripheral Drivers (`IN PROGRESS` — hardware validation pending):**
  - `EpiAudio v1.2.0.0` (Tier 1 USB-C analog headset `FSA4480` + WCD938x RX), `EpiGpio` (Tier 2 TLMM), `EpiBatt`+`EpiThermal` (Tier 4), `EpiBt` (Tier 5 WCN6750 HCI UART), `EpiUcsi`+`EpiUsbPhyFilter` (USB-C).
- **Remaining Tier 8 (`PLANNED`):** Off-AC DRIPS residency benchmark and `M6` validation on non-`spacewar` Adreno 6xx/7xx/8xx WoA devices.

### Tier 9 — Final Boss Tier: Windows PEP (`qcpep7325.sys` Full OSS Replacement, `PLANNED`)
- **Target:** `qcpep7325.sys` (`Start=0` boot-critical SoC power, clock, and interconnect coordinator).
- **Subsystems (all register/protocol specs documented in mainline Linux `sm7325` / `sc7280`):**
  1. **Clock trees & PLLs** (GCC / DISPCC / GPUCC / CAMCC / VIDEOCC) + **GDSC power domains**.
  2. **RPMh (CMD-DB / RSC / BCS / VRM)** voltage/regulator voting (CX / MX / EBI / PMIC) and **ICB / NoC interconnect bandwidth voting (`BUSARB`)**.
  3. **CPU idle (PSCI / LPM / cluster collapse / CPPC DVFS)** integrated with Windows `PoFx` and Modern Standby (DRIPS).
  4. **Staged rollout:** Undertake after Tier 1–7 drivers are open-sourced (minimizing proprietary private PEP contracts); boot a minimal OSS PEP first (clocks + GDSCs + RPMh + ICB + basic PSCI idle), then layer deep LPM/DRIPS power savings on top.

---

## 4. Hardware Boundaries (`OUT OF SCOPE`)

| Component | Reason |
|---|---|
| **Remote coprocessor & TrustZone TA binaries** | Signed `.mbn` / `.bin` / `.elf` / `.mdt` images (`a660_*`, `adsp/wpss/modem.mbn`, `goodixfp64.mbn`) verified by SM7325 hardware Secure Boot / TZ PAS & QSEE; host drivers remain 100% OSS while loading stock firmware/TAs at runtime |
| **USB-C DisplayPort Alt-Mode / USB 3.x** | Hardware limitation: Nothing Phone (1) wires USB-C as USB 2.0 only (no SuperSpeed / DP lanes) |

---

## 5. Companion / Side Projects (`PROVEN`)

- **PC Diagnostics & Recovery Toolbox (`PROVEN`, [woa-toolbox](https://github.com/frost-1256/woa-toolbox)):** Rust + egui PC utility for diagnostics, repair, GPU switching, and UEFI / GPT recovery.
- **Android port of `EpiGlyphStudio` (`PROVEN`, [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) `v2.0.2`):** Reuses `spacewar-glyph`'s C++17 core via NDK on LineageOS 24.0 + KernelSU (`/sys/class/leds/aw210xx_led`), with live-verified `wiring=7`, dot-matrix OLED UI, Playback Capture & `SCALING_MODE_AS_PLAYED` Visualizer smoothness fix.
