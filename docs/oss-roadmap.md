English | [日本語](oss-roadmap.ja.md)


# Full Independent Open-Source Driver Roadmap — spacewar (SM7325)

Snapshot: **2026-12-29**, Nothing Phone (1) A063 / SM7325 (`spacewar`).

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
| **UEFI & ACPI** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 8-core silent BGRT UEFI + DSDT `v36` |
| **Display & WDDM 2.2 GPU** | [Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki) | `v20.0.2.209`: 60/90/120 Hz DWM, **D3D11 FL 11_1 (`epid3dtest` 45/45 in 720 ms, `many_objects` 16 ms, Chrome/Electron suballocator optimized + `PagingFenceValue` sync hardened)**, **system-wide Vulkan 1.3 ICD/WSI (`FIFO` 58.6 / `IMMEDIATE` 331.4 / `MAILBOX` 329.2 FPS) + Sparse VMA + `B2b` HW PRR (`prr=1`, 4/4 PASS) + Turnip deferred zombie BO queue**, **`vkd3d-proton v3.2` D3D12 SM 6.0 (116.1 FPS SwapChain)**, **native Windows 11 inbox `d3d12.dll` (`epiumd12_vk.dll` + `dxil-spirv`, M5.4 `--all` PASS)**, **M6-3 dynamic SoC/panel profiles (`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`)**, **W-7b-2 Stage C1–C3 persistent & delayed (`EpiDeepStandbyDelaySec`) MDSS GDSC deep standby + R1–R7 cold re-init + warm GPU/W-4b recovery**, **W-5a CB0 auto warm-restart recovery**, persistent `VkPipelineCache`, GMU DVFS, 2 GB aperture, TDR, OLED sleep/wake, C0 FOD HBM Escape |
| **Touchscreen** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | `v24.0.0.8`: 10-point multi-touch (`GoodFingers=10/10`, 62-byte QPC-timed HID) + Native 6 MHz SPB SPI + `GpioInt` IRQ + display-state sleep/wake + Double-Tap-to-Wake (`0x25` pair / `0x24`) & `EpiSensors` proximity pocket guard |
| **Internal Audio (Speakers + Mic)** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) | Independent PortCls WaveRT driver (`v1.1.0.2`): dual TFA9873 speakers over 400 kHz hardware `EpiI2c` (`285 µs` avg, zero bit-bang) + WCD9385 dual-mic (`AMIC3` + `AMIC5`) mono/stereo & full-duplex |
| **Glyph LEDs** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) / [Android](https://github.com/frost-1256/spacewar-glyph-android) | Independent AW21018 KMDF/VHF `LampArray` driver (`v1.0.0.5`, 400 kHz hardware `EpiI2c` `912 µs` full frame, zero bit-bang, live-verified `wiring=7`) + `EpiGlyphStudio` (`v1.0.0.6`) + LineageOS 24.0 ARM64 port (`v2.0.2`) |
| **QUPv3 GENI All 3 Buses (I²C / UART / GPI+SPI)** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) | Independent OSS 5-driver stack (`EpiI2c v1.0.0.7`, `EpiI2cSpb v1.0.0.5` with `QUP1 SE6` UDFPS clock via `qcpep` `AeoB`, `EpiUart v1.0.0.9`, `EpiGpi v1.0.0.5`, `EpiSpi v1.0.0.6`) with clean-room `AeoB`/KMDF `PoFx` and zero `VOTE2` writes (`PAGE_READONLY`): completely replaced & removed stock `qci2c`, `qcuart`, `qcgpi`, `qcspi` — live cold-boot proven across Glyph, TFA9873, NFC, COM1, BT `COM2`, FT3680 6 MHz SPI touch, and TZ SPI14 fingerprint clock |
| **Sensors (ADSP SSC)** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) | Independent FastRPC `apps_std` file server (`EpiSensorRpc`) + UMDF2 `SensorsCx` (`EpiSensors v1.0.0.1`): accel, gyro, mag, ALS, proximity & 360° auto-rotation |
| **Haptics (PM8350B LRA)** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) | Independent SPMI Arbiter v5 KMDF driver (`EpiHaptics v1.0.0.3`) + `EpiHapticsStudio` (`v1.0.0.2`): 170 Hz LRA touch/typing feedback & music kick sync |
| **USB-C PD / OTG, Qi, Thermal & PMIC GLINK** | [spacewar-port](https://github.com/frost-1256/spacewar-port) | Independent OSS `EpiPmicGlink v1.0.0.1` (replaces `qcpmicglink7325.sys`) + `EpiPort v1.0.0.8` (with kernel-level `EpiFlash` boost interlock): 27ch TSENS SoC temps, Qi wireless RX, 5 W Battery Share, live VBUS/IBUS, direct mA limit, UCSI PD/OTG auto switch, 50–100% limit, bypass charging |
| **3-Camera Stack & PM8350C Flash** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) | Independent OSS `EpiFlash v1.0.0.3` (PM8350C LED 0 ch 0+3, with kernel-level `EpiPort` reverse-charging boost interlock) + `EpiCam v1.0.1.0` (all 14 modes live-proven) + `EpiCamAvs v1.0.0.7` (native Windows 11 3-camera AVStream: 50 MP with factory QSC / 16 MP / 12.5 MP / 4K30 / 1080p60 / 120fps profiles, 8-thread integer ISP, damped AE/AWB, 3-pass precision AF, native Flash & Torch) |
| **Under-Display Optical Fingerprint (Windows Hello)** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) | Independent OSS 3-component native WBF stack (`SpacewarFpWbdi.sys v1.0.0.3` KMDF 1.31 with self-contained QSEE FS `0x0A`/`0x7000` listeners & stock `FSListener=0` + `SpacewarEngineAdapter.dll` WBF V3 `/INTEGRITYCHECK` + `SpacewarFodOverlay.exe` WinUI 3 / Fluent 2 with `TokenUIAccess=1` `ZBID_UIACCESS` over `LockApp` clock curtain): full 20/20 Settings enrollment, UAC, and **zero-swipe instant Lock Screen unlock** (141–188 ms SDR 100%, 4-orientation tracking, zero Android `persist`/`userdata`/RPMB interference) |
| **Unified Control Center** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) | `Spacewar Manager v1.0.0.10`: unified 7-tab Nothing OS-style Windows 11 control center & Diagnostics suite (incl. OSS QUPv3 5-driver & Windows Hello Fingerprint `SpacewarFpWbdi` / `WbioSrvc` / `SpacewarFodOverlay` checks, absent `qci2c` support, UAC AutoGuard reset), coalesced `Paint()` resize, DT2W + zero-CPU proximity bridge toggle, Sign-in options shortcut, PMIC boost interlocks, shared WASAPI audio hub, 60/90/120 Hz, DWM refresh, single tray & autostart |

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
- **PMIC GLINK, Qi Wireless, Reverse Charging & TSENS (`PROVEN`, 2026-12-28, [spacewar-port](https://github.com/frost-1256/spacewar-port) `EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.7` + `EpiPortStudio v1.0.0.4`):** Full independent OSS drop-in replacement for `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` (`PMIC_RTR_ADSP_APPS`, all 19 IOCTLs + `qcabd`/ACPI compatibility + inverted battery rate sign fix), unlocking 27ch SM7325 TSENS SoC temperatures, live Qi RX (`9.0 V / 628 mA`), 5 W Battery Share (`STWLC38` `WLS_BOOST_EN` with USB-PD safety guard & Windows notifications), live USB VBUS/IBUS, direct mA charge current limit (`6547 mA` max), 50–100% charge limit, hardware bypass charging, and automatic USB-C OTG role switching.
- **Remaining Tier 4 (`PLANNED`):** Optional OSS `BattC` miniclass (`qcbattminiclass` replacement) and Windows Thermal Framework (`TSENS` / `LMh` cooling zones).

### Tier 5 — Bluetooth, Sensors, Glyph LEDs, Haptics & Remaining Peripherals (`Sensors, Glyph & Haptics PROVEN` / `Others PLANNED`)
- **Glyph LEDs (`PROVEN`, 2026-12-28, [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.4`):** Awinic AW21018 (`0x20`, GPIO4/5 I2C + GPIO18 EN) → Windows VHF `LampArray` (Dynamic Lighting, live-verified `wiring=7` physical ring/bar coordinates) + `EpiGlyphStudio` (`v1.0.0.6`).
- **Sensors (`PROVEN`, 2026-12-27, [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`):** Independent FastRPC `apps_std` file server (`EpiSensorRpc`) + QMI/SSC protobuf UMDF2 `SensorsCx` (`EpiSensors`) exposing accel, gyro, mag, ambient light, and proximity (360° auto-rotation & auto-brightness).
- **Haptics (`PROVEN`, 2026-12-27, [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`):** PM8350B HV Haptics (`0x3F0`/`0x3F1` EE0 + read-only `0x3F2` EE3 over SPMI Arbiter v5) → `EpiHaptics.sys` + `EpiHapticsStudio` (touch/typing feedback, up to 30 hits/s music kick sync, `Vrms`/watchdog protection).
- **Double-Tap-to-Wake (DT2W) + Proximity Pocket Guard (`PROVEN`, 2026-12-28, [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) `v24.0.0.6` + [spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.5`):** FocalTech `FT3680` low-power gesture standby (`0xD0 = 0x01`, `0xD3` gesture read pairing stock `0x25` single-tap interrupts within `40–600 ms` plus `0x24`) wakes Windows 11 via `PoSetSystemState`, gated by `EpiSensors` (`PKEY_SensorData_ProximityDetection`) to prevent pocket mistouches, with a System-tab toggle in `Spacewar Manager`.
- **Bluetooth (`btqca` / HCI UART, `PLANNED`):** Mainline `hci_qca` over QUPv3 UART → Windows Bluetooth HCI (`BthMini` / `SerCx2`).
- **NFC & GNSS (`PLANNED`):** I2C NCI driver for NFC; QMI `LOC` client over QRTR for GNSS (`SensorsCx` / Geolocation).

### Tier 6 — Camera Pipeline, Flash & Hardware Video Codec (`3-Camera & Flash PROVEN` / `Venus & CDSP PLANNED`)
- **3-Camera Stack & PM8350C Flash (`PROVEN`, 2026-12-28, [spacewar-camera](https://github.com/frost-1256/spacewar-camera) `EpiFlash v1.0.0.2` + `EpiCam v1.0.1.0` + `EpiCamAvs v1.0.0.7`):** Independent OSS Titan CAMCC, CCI0/1, CSIPHY0/2/3 (D-PHY & 3-trio C-PHY), and Lite0 CSID/VFE WM0 (dedicated 64 KiB header page + `qcsmmu7325` `CB19` Stage-1) stack exposing Front `IMX471` (16 MP), Rear Wide `IMX766` (50 MP with factory QSC `0x1E30→0xC800`, 4K30, 1080p60, 120fps profiles), and Rear UW `S5KJN1` (50 MP Quad-Bayer, 4K30, 1080p60) natively to Windows 11 Camera with 3-pass `AK7377`/`DW9800W` AF, damped AE/AWB, and PM8350C Flash/Torch.
- **Hardware Video Encode / Decode (`qcom,venus@aab0000`):** Independent OSS Qualcomm Venus VPU driver (H.264 / HEVC / VP9 hardware decode & encode via PIL Venus firmware) → Windows Media Foundation MFT / D3D11 Video / Vulkan Video.
- **CDSP / Hexagon NPU (`FastRPC` → Windows NPU / MCDM):**
  - **Stage 1 (`IN PROGRESS` — PC-built & test-signed, `spacewar-cdsp`):** Independent OSS FastRPC driver (`EpiCdsp.sys`, `Class=System`) + `libcdsprpc.dll` over GLINK for Hexagon SDK / QNN / ONNX Runtime QNN EP compute offload.
  - **Stage 2 (`PLANNED` — Windows NPU visibility & utilization):** Layer an **MCDM (`Class=ComputeAccelerator` / `ComputeOnly=1`) miniport** on top of `EpiCdsp` (reusing Akatsuki's WDDM infrastructure) so Hexagon CDSP appears natively under Device Manager (*Neural processors*) and the Windows 11 Task Manager **NPU** performance tab.
  - **Stage 3 (`PLANNED` — DirectML / Windows AI integration):** Add an MCDM user-mode driver (DirectML metacommand / QNN bridge) to run standard Windows DirectML AI workloads on the Hexagon NPU.

### Tier 7 — Heavyweight Networking, Telephony & Biometrics (`UDFPS Fingerprint PROVEN` / `Modem Stage 1C 4G LTE PROVEN` / `Wi-Fi PLANNED`)
1. **Wi-Fi (WCN6750 — `ath11k` port, `PLANNED`):** Replaces proprietary `qcwlan` (`sarv2-allow` patched). Full open-source port of mainline `ath11k` (QMI/CE/HT/VHT/HE + WPSS/MHI/SNOC transport) to Windows `NetAdapterCx` / WiFiCx.
2. **Cellular Modem + IMS / VoLTE + Dual SIM (`Stage 0–1C PROVEN`, `Stage 2–3 NEXT`, `spacewar-modem`):** Full Akatsuki-style independent open-source modem stack on Windows ARM64:
   - **Stage 0 (`PROVEN`, 2026-12-30):** Independent KMDF `EpiRmtfsMem.sys v1.0.0.3` (3 MiB `< 4 GiB` contiguous DMA buffer with 4 KiB lower/upper XPU guard pages and `QcTrEE` `QCOM_SCM_MP_ASSIGN` 3-VMID `{HLOS(3), MSS_MSA(15), NAV(0x2B)}` matching `qcom,vm-nav-path`) + SSR-safe Copy-on-Write `epirmtfs.exe` (zero raw UFS LUN 5 writes) + `epimodemprobe.exe`.
   - **Stage 1A–1C (`PROVEN`, 2026-12-30):** Independent KMDF **`EpiIpa.sys v1.0.0.12`** (IPA v4.11 PAS 15 `yupik_ipa_fws.elf` auth, PoFx/PEP `AeoB`, `qcsmmu7325` MMUI, SMP2P `ipa`, AP EE0 GSI rings `ep=7/9/2/16`, 6/6 immediate init commands, 8-byte QMAPv5 Generic(4) UL/DL DMA) + **`epiipaqmi.exe`** (`QMI_IPA 0x0031` handshake `result=0`) + **`EpiMbb.sys v1.0.0.18`** (native Windows 11 `MBBCx 1.0` + `NetAdapterCx 2.2` over direct `qcipcrouter7325.sys` KMDF `QUERY_INTERFACE` `{80932dc7-...}`, `DrainActive` serialization, direct-call `GUID_EPIIPA_DATA_INTERFACE`). **Live-verified on real 4G LTE**: native Windows 11 `Cellular` `Connected` with dual-stack carrier IPv4 + IPv6 SLAAC (`ping 1.1.1.1` & IPv6 4/4 0% loss, 0 dropped/malformed IPA packets).
   - **Stage 2–3 (`NEXT`):** Boot auto-start services, Dual-SIM switching / DSDS standby, SMS (`MBIM_UUID_SMS` ↔ QMI `WMS`), and IMS / VoLTE voice integration with `spacewar-audio`'s ADSP Q6Voice / Q6APR path.
3. **Under-Display Optical Fingerprint (`Goodix GW9578` QSEE Bridge + Native Windows Hello WBF, `PROVEN` — Stages 0–3 Complete, [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)):** Inspired by `UniXNU/NativeTouchID`'s QSEE TA bridge architecture, instead of touching TZ-locked `QUP1 SE6` directly from Windows, **`SpacewarFpWbdi.sys v1.0.0.3`** loads Nothing's stock signed **`goodixfp64.mbn`** TA (reassembled at runtime from user firmware, never committed) into TrustZone via `QcTrEE`'s `PassThroughService` (`0x32000101` / `0x32000203`) + `< 4 GiB` `MemShareService` SMB, services QSEE FS (`0x0A`) and GPFS/FTS (`0x7000`) directly in kernel mode on Windows NTFS (keeping stock `QcTrEE\Parameters\FSListener = 0` and leaving Android `persist`/`userdata`/RPMB completely untouched), while `EpiI2cSpb v1.0.0.5` supplies the `QUP1 SE6` clock via `qcpep` `AeoB`. Paired with **`SpacewarEngineAdapter.dll`** (WBF V3 `/INTEGRITYCHECK`, SHA-256 + SHA-1 OIDs, orphan TA slot sync, alongside inbox `WinBioSensorAdapter.dll` & `WinBioStorageAdapter.dll`) and **`SpacewarFodOverlay.exe`** (LocalSystem service -> Session-N `TokenUIAccess=1` `ZBID_UIACCESS` broker -> WinUI 3 / Fluent 2 32-bit ARGB overlay with 4-orientation tracking and instant `#FFFFFF` SDR 100% illumination), native **Windows 11 Settings 20/20 enrollment**, **UAC**, and **zero-swipe instant Lock Screen unlock right over the clock curtain** (141–188 ms) are all **live-proven on silicon**.

### Tier 8 — Remaining Akatsuki GPU / Display Goals (`ALL SPACEWAR TARGETS PROVEN in v20.0.2.208`)
- **DONE (`PROVEN`, 2026-12-27–29, `v20.0.2.194`–`v20.0.2.208`):**
  - **60 / 90 / 120 Hz dynamic refresh rate** (`EpiDsiBoost=2`, `7.59 ms` TX frame time), persistent **`VkPipelineCache`**, KMD W-2b `SlowSubmit` elimination, and **Chrome/Electron `epiumd_vk.dll` optimization + `PagingFenceValue` sync fix** (`EpiVkSubAllocator`, `FirstSlices`, async private `VkFlush`, 16 MiB/slot upload ring; `umd_vk_test` 21,303/21,303 PASS; live `epid3dtest` **45/45 PASS in 720 ms** / `many_objects` **16 ms = 27.4×**).
  - **Milestone A1 & A2 (`PROVEN`):** System-wide Vulkan 1.3 ICD & Win32 WSI + zero-patch **`vkd3d-proton v3.2`** D3D12 SM 6.0 (116.1 FPS DXGI SwapChain).
  - **Milestone B1, B2a & B2b (`PROVEN`):** **D3D11 FL 11_1** (`epid3dtest` **45/45 FULL PASS**) + **Turnip Sparse VMA & SMMU HW PRR** (`GpuPrrSupported=1`, `GpuPrrTzLocked=0`, `GpuPrrRbActlr=0x23`, persistent PRR page PA across warm restarts, Turnip `prr=1`, `epivkprobe --sparse-prr-test` **4/4 PASS**).
  - **Milestone D / Phase 5 (`M5.0`–`M5.4` + Genuine FL 12.0 `PROVEN`, `0faf658`):** Native WDDM 2.2 D3D12 UMD (**`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`**) and D3D11 UMD (**`epiumd_vk.dll`**) upgraded to genuine **Feature Level 12.0** (`ResourceBindingTier=2`, `TiledResourcesTier=2` via Turnip sparse + HW PRR, `TypedUAVLoadAdditionalFormats=TRUE`, `epid3d12demo.exe --all` 6/6 PASS, OS-wide `D3d12Apps=*`, `dxdiag` `DDI Version: 12` / `Feature Levels: 12_0,...`, Task Manager **`DirectX 12 (FL 12.0)`** live-verified).
  - **Milestone E / Phase 6 (`M6-1`–`M6-3` `PROVEN` on `spacewar`):** Dynamic SoC/panel profile selection (`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`), `EPI_ESCAPE_QUERY_GPU_INFO` Turnip handshake, and `docs/PORTING_GUIDE.md`.
  - **Milestone C / `W-7b-2` Deep Standby Stage C1–C3 + Delayed Collapse (`PROVEN` in `v20.0.2.208`):** 6-component PEP0-aligned PoFx (`G0MD/G4MD/G5MD`), configurable `EpiDeepStandbyDelaySec` (`0..3600` s), W1C stale SMMU `CB0_FSR`/`CB1_FSR`/`sGFSR` clear on warm restart, `VidMem` `PreservedDuringStandby=TRUE`, W-4b automatic wake recovery (`PofxWakeW4bPrecond=0`), live-verified on `EpiDeepStandby=3` + `DelaySec=30` (10s fast wake `Cancelled=1` + 45s deep standby `Fired=1, Collapses=1, Wakes=1, LastStep=7`, **1,671/1,671 GPU jobs**, **1,097/1,097 W-4b flips**, 0 failures).
- **PC-Built & Test-Signed OSS Peripheral Drivers (`IN PROGRESS` — hardware validation pending):**
  - `EpiAudio v1.2.0.0` (Tier 1 USB-C analog headset `FSA4480` + WCD938x RX), `EpiGpio` (Tier 2 TLMM), `EpiBatt`+`EpiThermal` (Tier 4), `EpiBt` (Tier 5 WCN6750 HCI UART), `EpiUcsi`+`EpiUsbPhyFilter` (USB-C), `EpiI2cSpb` 560B + `EpiNfc` (Tier 5), `EpiGnss` (Tier 5 QMI LOC), `EpiCdsp`+`libcdsprpc` (Tier 6 FastRPC).
- **Remaining Tier 8 (`PLANNED`):** Off-AC DRIPS residency benchmark, `M5` OS-wide D3D12 opt-in, and `M6` validation on non-`spacewar` Adreno 6xx/7xx/8xx WoA devices.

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

## 5. Bonus / Side Projects (`PROVEN`!)

- **Unified Spacewar Control Center (`PROVEN`, [spacewar-manager](https://github.com/frost-1256/spacewar-manager) `v1.0.0.4`):** Consolidates Power/Thermal, Glyph, Haptics, Flash/Camera, 60/90/120 Hz display switching, DWM refresh, PMIC boost interlocks, and a 23-point Diagnostics tab into one Nothing monochrome + `#D71921` app with one tray icon, one autostart entry, and a shared WASAPI audio capture hub.
- **Android port of `EpiGlyphStudio` (`PROVEN`, [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) `v2.0.2`):** Reuses `spacewar-glyph`'s C++17 core via NDK on LineageOS 24.0 + KernelSU (`/sys/class/leds/aw210xx_led`), with live-verified `wiring=7`, dot-matrix OLED UI, Playback Capture & `SCALING_MODE_AS_PLAYED` Visualizer smoothness fix.
