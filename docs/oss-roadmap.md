English | [日本語](oss-roadmap.ja.md)


# Full Independent Open-Source Driver Roadmap — spacewar (SM7325)

Snapshot: **2026-12-27**, Nothing Phone (1) A063 / SM7325 (`spacewar`).

This document records the long-term architectural roadmap whose ultimate goal is to bring up **virtually every hardware feature on the Nothing Phone (1)** on Windows 11 ARM64 — writing **independent open-source drivers based on reverse engineering** and mainline Linux (`sm7325` / `kodiak` / `sc7280`) hardware descriptions wherever needed, stopping only at true hardware/TrustZone walls (such as under-display optical fingerprint TEE attestation).

> **Scope note:** Labels follow the repository convention (**PROVEN**, **IN PROGRESS**, **PLANNED**, **OUT OF SCOPE**). `PLANNED` items are research/engineering targets, not promises or currently supported installation paths.

---

## 1. Guiding Principle: OSS Drivers vs. Hardware-Signed Firmware

On SM7325, SoC Secure Boot and TrustZone (`PAS` SMC) enforce cryptographic Qualcomm/Nothing signatures on subsystem firmware images loaded onto remote coprocessors (`a660_gmu.bin`, `a660_sqe.fw`, `a660_zap.elf`, `adsp.mbn`, `wpss.mbn`, `modem.mbn`). Even mainline Linux loads these read-only firmware blobs unchanged.

Everything running on the **Windows ARM64 host OS** (kernel drivers, bus drivers, IPC/transport drivers, user-mode graphics/audio/networking/telephony stacks, and ACPI/UEFI/U-Boot firmware) can be written 100% open source.

---

## 2. Already 100% Open Source (`PROVEN`)

| Layer / Subsystem | Repository | Current Proven Status |
|---|---|---|
| **Multiboot Bootloader** | `u-boot-spacewar` | Mainline Das U-Boot flashed to `boot_<slot>`, UFS warm-attach, verified Android LineageOS 24.0 + Windows 11 dual-boot (`AGGRE1` GDSC fix + QTEE Keymaster `os_version` match + `slot_success` GPT Bit 54), Recovery/Fastboot menu, 512 MiB USB live-boot |
| **UEFI & ACPI** | [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) / [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) | 8-core stable boot (`0x101` cured), DSDT `v36`, verified `v36 RELEASE` silent boot with Silicium ACPI BGRT logo |
| **Display & WDDM 2.2 GPU** | [Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki) | `v20.0.2.194`: OS-wide **60 / 90 / 120 Hz** full-GPU DWM (`687 Mbps/lane` DSI boost, 120 Hz sleep/wake), `epiumd_vk` (`dxbc-spirv`) + Mesa Turnip Vulkan 1.3, GMU DVFS, W-5 GPU IRQ, `W-7a` warm restart/TDR, `W-7b-1` 0-nit OLED sleep/wake, 2 GB GPU aperture, `epid3dtest` 38/38 PASS |
| **Touchscreen** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) | `v24.0.0.4`: 6 MHz native SPB SPI + `GpioInt` IRQ + display-state sleep & ~225 ms wake |
| **Internal Audio (Speakers + Mic)** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) (`EpiAudio.sys`) | Independent PortCls WaveRT driver based on reverse engineering over GLINK (`apr_audio_svc`) → Q6APR → dual **TFA9873** stereo speakers (3-stage pure-integer dynamic speaker protection DSP, 5.6 us/period) **+ WCD9385 internal mic (`AMIC5`) & simultaneous full-duplex** (`v1.1.0.0` verified live; `v1.1.0.1` mono `PlanFrames`/`micscan` built & pending live test) |

---

## 3. Dependency-Ordered OSS Replacement Ladder

Building from the bottom up removes proprietary dependencies layer by layer so each subsystem unlocks the next.

### Tier 1 — Internal Audio & Microphone (`Stage 1 & Full-Duplex Mic PROVEN` / `Multi-Mic & Headset IN PROGRESS / PLANNED`)
- **Replaces:** `qcadcm7325` (incompatible GPR vs stock APR ADSP), `qcaucd7325`, `qcaudminiport7325`, `qcslimbus7325`, missing TFA9873 amp driver.
- **Stage 1 (Stereo Speakers — `PROVEN`, 2026-12-27, `spacewar-audio`):**
  - **Transport & DSP:** Independent Q6APR (`apr_audio_svc` over `\Device\GLINK`) implementing `Q6Core`, `Q6AFE` (`PRIMARY_MI2S_RX` `0x1000` on `SD1` GPIO99, 48 kHz S32_LE, 3.072 MHz), `Q6ADM` (V5/V8), and `Q6ASM` (`PA | 1<<32` contiguous ring verified on SMMU CB22 Stage-1 bypass).
  - **Smart Amps:** Independent dual NXP/Goodix **TFA9873** (`rev 0x0B73`) register driver (`0x34` upper/left slot 0, `0x35` lower/right slot 1 over open-drain TLMM GPIO8/9 I2C + GPIO101 active-HIGH reset; no proprietary DSP firmware required).
  - **Windows Audio:** PortCls WaveRT + Topology driver (`EpiAudio.sys`, `ROOT\EPIAUDIO` / future `ACPI\AKAT0002`, WASAPI, OS volume/mute, lazy power-down, 3-stage pure-integer dynamic speaker protection DSP).
- **Stage 2 (Internal Microphones `PROVEN on AMIC5` / `v1.1.0.1 IN PROGRESS`, USB-C Analog Headset `PLANNED`):**
  - **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro → `TX_CDC_DMA_TX_3` sharing the ref-counted GLINK/APR hub with speakers: `AMIC5` capture & simultaneous full-duplex verified live (`v1.1.0.0`); `v1.1.0.1` (exact mono `PlanFrames`, `AMIC5` default, `AMIC3` + `micscan`) built & host-tested pending live verification (`AMIC1` silence `OPEN`).
  - **FSA4480** USB-C analog switch (`0x42` on I2C1 `0x00984000`) + WCD938x RX headset endpoint (`PLANNED`).

### Tier 2 — SoC Low-Level Bus & Pin Drivers (`PLANNED`)
Small, self-contained MMIO drivers whose hardware programming models are fully documented in mainline Linux; replacing these eliminates Qualcomm's proprietary bus drivers for Touch, Audio, BT, NFC, and PMIC:
1. **TLMM GPIO (`pinctrl-sc7280` equivalent)** — replaces `qcgpio7325`. Direct `0x0F000000` GPIO/IRQ controller (`GPIOClx`).
2. **SPMI PMIC Arbiter (`spmi-pmic-arb` equivalent)** — replaces `qcspmi` / `qcpmic`. Unlocks direct open-source access to PM7325, PM8350B, PM8350C, PMK8350 (regulators, buttons, HV haptics, charger registers).
3. **QUPv3 GENI I2C / SPI / UART (`i2c-qcom-geni` / `spi-geni-qcom` / `qcom_geni_serial` equivalents)** — replaces `qci2c7325`, `qcspi7325`, `qcuart7325` (`SpbCx` / `SerCx2`).

### Tier 3 — Qualcomm IPC, Shared Memory & Subsystem Loader (`PLANNED`)
The backbone shared by ADSP, WPSS, CDSP, and MPSS — replacing this tier eliminates `qcipcc`, `qcsmem`, `qcglink`, `qcpil`, `qcsubsys`, `qcrpen`, and `qcipcrouter`:
1. **IPCC + SMEM + SMP2P** — mainline `qcom-ipcc`, `qcom/smem`, `qcom/smp2p` equivalents.
2. **GLINK SMEM Transport** — mainline `qcom_glink_smem` equivalent; plugs directly underneath OSS Audio, OSS Battery/USB-PD, and OSS Modem.
3. **PIL / PAS Subsystem Loader** — mainline `qcom_q6v5_pas` equivalent (TrustZone PAS SMC authentication + ELF segment loader + SSR crash recovery, reusing Akatsuki's SMC infrastructure).
4. **QRTR (Qualcomm IPC Router)** — mainline `net/qrtr` equivalent (required for QMI services: Modem, Sensors, Thermal, GNSS).

### Tier 4 — Power, Battery Gauge, USB-PD / UCSI, Wireless Charging & Thermal (`PLANNED`)
- **Replaces:** `qcpmicglink7325`, `qcbattmngr`, `qcbcl`, proprietary UCSI plumbing.
- **Battery, USB-PD & OTG:** Mainline `qcom_battmgr` + `pmic_glink_altmode` over OSS GLINK (`PMIC_RTR_ADSP_APPS`) → Windows Battery Miniclass (`BattC`) + Windows UCSI Class Extension (`UcmUcsiCx`, USB-PD 3.0 / PPS fast charging status & role switching) + USB Host / OTG (`URS0`) enablement, plus custom charge-limit (e.g. 80%) and PD diagnostics.
- **Qi Wireless & Reverse Wireless Charging:** 15 W Qi wireless charging & 5 W reverse wireless charging (Battery Share) control via ADSP `charger_pd` / wireless charger IC telemetry.
- **Thermal & Cooling (`TSENS` / `LMh` / `PMIC`):** SoC temperature sensors and battery/skin thermal zones exposed cleanly to Windows Thermal Framework for safe sustained gaming/charging.

### Tier 5 — Bluetooth, Sensors, Haptics & Remaining Peripherals (`PLANNED`)
- **Bluetooth (`btqca` / HCI UART):** Mainline `hci_qca` over QUPv3 UART → Windows Bluetooth HCI (`BthMini` / `SerCx2`).
- **Sensors (SLPI / SSC / ADSP Sensor Hub):** QMI / SSC protobuf client over QRTR → Windows `SensorsCx` (accelerometer, gyro, ambient light, proximity → auto-rotation & auto-brightness).
- **Haptics:** PM8350B HV Haptics over SPMI (`qcom,hv-haptics@f000`) and/or RX SoundWire haptics (`pm8350b-swr-haptics`).
- **Glyph LEDs (Nothing Phone (1) rear LED array):** Awinic `aw210xx` I2C LED driver (`0x20`, `GPIO18` enable, 12-bit per-LED brightness) → Windows `LampArray` HID (Dynamic Lighting) / custom notification & charging-meter control.
- **NFC & GNSS:** I2C NCI driver for NFC; QMI `LOC` client over QRTR for GNSS (`SensorsCx` / Geolocation).

### Tier 6 — Camera Pipeline, Flash & Hardware Video Codec (`PLANNED`)
- **Cameras (`camss` + sensors + OIS/AF + Flash):** Mainline Qualcomm `camss` (CCI I2C + CSIPHY + CSID + IFE/ISP) + rear IMX766 (50 MP OIS) / JN1 (50 MP ultrawide) / front IMX471 (16 MP) sensors + VCM autofocus/OIS actuators + `qcom,pm8350c-flash-led` torch/flash → Windows AVStream (`ks.sys`) camera driver.
- **Hardware Video Encode / Decode (`qcom,venus@aab0000`):** Independent OSS Qualcomm Venus VPU driver (H.264 / HEVC / VP9 hardware decode & encode via PIL Venus firmware) → Windows Media Foundation MFT / D3D11 Video / Vulkan Video.
- **CDSP / Hexagon NPU (`FastRPC`):** Optional OSS FastRPC transport over GLINK for CDSP compute offload.

### Tier 7 — Heavyweight Networking & Telephony Boss Tiers (`PLANNED`)
1. **Wi-Fi (WCN6750 — `ath11k` port):** Replaces proprietary `qcwlan` (`sarv2-allow` patched). Full open-source port of mainline `ath11k` (QMI/CE/HT/VHT/HE + WPSS/MHI/SNOC transport) to Windows `NetAdapterCx` / WiFiCx.
2. **Cellular Modem + IMS / VoLTE:** Full Akatsuki-style independent open-source modem stack on Windows ARM64:
   - MPSS PIL boot + QRTR + QMI (`DMS`/`NAS`/`WDS`/`UIM`/`VOICE`/`IMS`) + IPA hardware data path (`qcom-ipa`) → Windows `MBBCx` / `NetAdapterCx`.
   - Open-source SIP / IMS / VoLTE voice & SMS stack integrated with ADSP Q6Voice / Q6APR audio path.

### Tier 8 — Remaining Akatsuki GPU / Display Goals (`IN PROGRESS` / `PLANNED`)
- **DONE (`PROVEN`, 2026-12-27, `v20.0.2.194`):** **60 / 90 / 120 Hz dynamic refresh rate** (`EpiDsiBoost=2` 687 Mbps/lane DSI link, `7.59 ms` TX frame time, 120 Hz sleep/wake verified).
- Persistent on-disk **`VkPipelineCache`** in `epiumd_vk.dll` + multi-process concurrent `SlowSubmit` profiling (see `docs/known-issues.md` §6).
- System-wide Vulkan WSI/ICD + `vkd3d-proton` (D3D12 over Turnip).
- D3D11 FL 11_1 + Turnip Sparse VMA.
- `W-7b-2`: PoFx F1 / MDSS GDSC power collapse + full cold DSI/MDP/RM692E5 re-init (deep standby DRIPS).
- Phase 5 (`M5`): Native WDDM D3D12 UMD (`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`).

---

## 4. Hardware Boundaries (`OUT OF SCOPE`)

| Component | Reason |
|---|---|
| **Fingerprint sensor** | Optical under-display sensor bound to TrustZone / TEE biometric attestation keys; cannot be replicated on Windows |
| **Remote coprocessor firmware binaries** | Signed `.mbn` / `.bin` / `.elf` images verified by SM7325 hardware Secure Boot / TZ PAS; host drivers remain 100% OSS while loading stock firmware at runtime |
| **USB-C DisplayPort Alt-Mode / USB 3.x** | Hardware limitation: Nothing Phone (1) wires USB-C as USB 2.0 only (no SuperSpeed / DP lanes) |
