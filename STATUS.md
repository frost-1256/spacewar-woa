English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-28** — Nothing Phone (1) `A063` / `SM7325`. “Working” means demonstrated on real hardware; it does not imply certification or long-term endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0) + Windows 11 + Recovery from `boot_<slot>` | Standalone boot without a PC; stock `boot_<slot>` restores cleanly ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores, silent `v36 RELEASE` UEFI with Silicium BGRT logo | Use `Mu-Silicium` `main` (`200bed8` or newer) |
| **Display & GPU** | Open-source **Akatsuki / Epinephrine** (`v20.0.2.196`): 60/90/120 Hz DWM, D3D11 FL 11_0, Vulkan 1.3 (Turnip), persistent `VkPipelineCache`, GMU DVFS, 2 GB aperture, TDR, brightness, 0-nit OLED sleep/wake | `SlowSubmit` stalls eliminated (`v20.0.2.195`) + freeze-audit KMD/UMD hardening (`v20.0.2.196`); automatic WARP / display-only fallback |
| **Touch** | `spacewar-ft3680 v24.0.0.4` over hardware SPI + `GpioInt` IRQ with display-state sleep/wake | Bit-bang kept as fallback; coexists cleanly with Wi-Fi |
| **Speakers & Mic** | Independent OSS `spacewar-audio` (`v1.1.0.1`): dual TFA9873 stereo speakers (with protection DSP) + WCD9385 dual-mic (`AMIC3` + `AMIC5`) mono/stereo & full-duplex | Exact mono exclusive 4096-frame & shared capture verified; `AMIC1` silent (`OPEN`, [details](docs/subsystems.md)) |
| **Glyph LEDs** | Independent OSS [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) (`v1.0.0.3`): AW21018 rear LEDs (`0x20`), Windows 11 Dynamic Lighting (`LampArray`, 15 zones) + `EpiGlyphStudio` (Raw 16ch, Sequencer, Music Visualizer) | Retail `GlobalCurrent=0xA0`, per-channel stock current cap, shared-bus pin-ownership guard |
| **Sensors** | Independent OSS [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) (`EpiSensorRpc` + `EpiSensors v1.0.0.1`): ADSP SSC FastRPC file server + UMDF2 `SensorsCx` (accel, gyro, mag, ambient light, proximity) | Full 360° Windows auto-rotation & ambient light / proximity verified live; magnetometer uncalibrated |
| **Haptics (LRA)** | Independent OSS [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) (`EpiHaptics v1.0.0.3` + `EpiHapticsStudio v1.0.0.2`): PM8350B HV Haptics (170 Hz X-axis LRA) over SPMI Arbiter v5 | Touch/typing haptic feedback, up to 30 hits/s music kick sync with thermal step-down, `Vrms`/watchdog protection |
| **Battery, Qi, Thermal & USB-C** | Independent OSS [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`) replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E`: 27ch SoC TSENS temps, Qi wireless RX (`9.0 V / 628 mA`), 5 W Battery Share (reverse wireless with kernel-level `EpiFlash` boost interlock), live USB VBUS/IBUS, direct mA limit (`6547 mA` max), 50–100% limit, bypass charging, automatic USB-C OTG | Turn Battery Share OFF before plugging in a USB-PD charger (`Spacewar Manager` warns, notifies & blocks simultaneous USB/Flash); 15%/3550 mV safety floor; keep Hibernate OFF; USB-C is USB 2.0 only |
| **Cameras & Flash** | Independent OSS [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash v1.0.0.3` + `EpiCamAvs v1.0.0.7` + `EpiCam v1.0.1.0`): native Windows 11 3-camera AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP with factory QSC calibration, Rear UW `S5KJN1` 50 MP Quad-Bayer, 4K 30fps / 1080p 60fps / 120fps profiles, 8-thread integer ISP, damped AE/AWB, 3-pass precision AF, PM8350C native Flash & Torch with kernel-level `EpiPort` reverse-charging interlock) | Uses `qcsmmu7325` `CB19` (never run `EpiCam` and `EpiCamAvs` simultaneously); 120fps is published via `KSCAMERAPROFILE_HighFrameRate` for MF/OBS apps (Windows 11 Camera UI itself caps its video dropdown at 60fps) |
| **Control Center** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) (`Spacewar Manager v1.0.0.3`): unified 7-tab Nothing OS-style app (Dashboard, Power/Thermal, Glyph, Haptics, Camera & Flash, Diagnostics `23/23`, System 60/90/120 Hz & DWM refresh) | Replaces `EpiPortStudio`, `EpiGlyphStudio`, and `EpiHapticsStudio` with one tray icon, one autostart entry, shared WASAPI audio capture, and UI + worker PMIC boost interlocks |
| **Wi-Fi** | Normal speed via `sarv2-allow` + `fwVersion=00816` + DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); tied to original driver hash |
| **Bluetooth** | Discovery, pairing, and headset audio | Separate from internal speaker/mic driver |
| **UFS & Physical Buttons** | Internal UFS boot and physical volume/power buttons | Disable `HID\CONVERTEDDEVICE&COL01` only (`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`) so Windows 11 auto touch keyboard pops up |

## In Progress

| Area | Current | Next |
|---|---|---|
| **Akatsuki GPU** | 60/90/120 Hz, FL 11_0, persistent `VkPipelineCache`, 2 GB aperture, TDR, OLED sleep | Deep MDSS GDSC standby (`W-7b-2`), FL 11_1 + Sparse VMA, Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 |
| **Audio (`spacewar-audio`)** | Speakers + `AMIC3`/`AMIC5` mono/stereo & full-duplex live (`v1.1.0.1`) | USB-C analog headset (`FSA4480` + WCD938x RX, `PLANNED`) |

## Not Working / Out of Scope

- **Not working (`PLANNED` as OSS):** USB-C analog headset, cellular modem & VoLTE, GNSS, NFC ([oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope:** Under-display optical fingerprint (TrustZone/TEE biometric key boundary).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) outside active debugging.
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- On DSDT `v35+`, keep ADSP (`QCOM0A1B`) enabled (`ConfigFlags=0`); on older DSDTs (`≤ v34b`), keep it disabled.
- Keep `qci2c7325` disabled (`Start=4`) and `qcadcm7325` unloaded.
