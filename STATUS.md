English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-29** — Nothing Phone (1) `A063` / `SM7325`. “Working” means demonstrated on real hardware; it does not imply certification or long-term endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0) + Windows 11 + Recovery from `boot_<slot>` | Standalone boot without a PC; stock `boot_<slot>` restores cleanly ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores, silent `v36 RELEASE` UEFI with Silicium BGRT logo | Use `Mu-Silicium` `main` (`200bed8` or newer) |
| **Display & GPU** | Open-source **Akatsuki / Epinephrine** (`v20.0.2.209`): 60/90/120 Hz DWM, **D3D11 FL 11_1 (45/45 in 720 ms, `many_objects` 16 ms)**, **system-wide Vulkan 1.3 ICD/WSI + Sparse VMA + HW PRR (`prr=1`, 4/4) + Turnip deferred zombie BO queue**, **D3D12 SM 6.0** (`vkd3d-proton v3.2` 116.1 FPS + **native Windows 11 inbox `d3d12.dll` via `epiumd12_vk.dll` M5.4 `--all` PASS**), dynamic SoC/panel profile selection (`ProfileSocId=1, ProfilePanelId=1, ProfileFallback=0`), **W-7b-2 Stage C1–C3 persistent & delayed (`EpiDeepStandbyDelaySec`) MDSS GDSC collapse + R1–R7 cold re-init + warm GPU/W-4b recovery + W1C SMMU FSR clear**, **W-5a CB0 fault automatic warm-restart recovery (3/60s cap) + PID/FSYNR0 diagnostics**, persistent `VkPipelineCache`, GMU DVFS, 2 GB aperture, TDR, brightness, 0-nit OLED sleep/wake | `D3d12Apps=` defaults OFF for safe WARP D3D12 fallback; `v20.0.2.209` + Turnip deferred zombie BO queue live-verified (4,352/4,352 GPU jobs, 0 paging/render failures, `W5Recoveries=0`); `EpiDeepStandby=3` + `DelaySec=30` live-verified (10s fast wake + 45s delayed deep standby); automatic WARP / display-only fallback |
| **QUPv3 Buses (I²C / UART / GPI+SPI)** | Independent OSS [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (`EpiI2c v1.0.0.7`, `EpiI2cSpb v1.0.0.5` with `QUP1 SE6` UDFPS clock via `qcpep` `AeoB`, `EpiUart v1.0.0.9`, `EpiGpi v1.0.0.5`, `EpiSpi v1.0.0.6`) | Completely replaces & removes stock `qci2c`, `qcuart`, `qcgpi`, `qcspi`; zero `VOTE2` writes (`PAGE_READONLY`); cold-boot proven across Glyph, TFA9873, NFC, COM1, BT `COM2`, FT3680 6 MHz SPI, and TZ SPI14 fingerprint clock |
| **Touch** | `spacewar-ft3680 v24.0.0.8`: 10-point multi-touch (`GoodFingers=10/10`, 62-byte QPC-timed HID report) over hardware `EpiSpi` + `GpioInt` IRQ with display-state sleep/wake, DT2W (`0x25` pair / `0x24`), and proximity pocket guard | Bit-bang kept as fallback; coexists cleanly with Wi-Fi |
| **Speakers & Mic** | Independent OSS `spacewar-audio` (`v1.1.0.2`): dual TFA9873 stereo speakers (400 kHz `EpiI2c`, protection DSP) + WCD9385 dual-mic (`AMIC3` + `AMIC5`) mono/stereo & full-duplex | Exact mono exclusive 4096-frame & shared capture verified; `AMIC1` silent (`OPEN`, [details](docs/subsystems.md)) |
| **Glyph LEDs** | Independent OSS [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) (`v1.0.0.5`): AW21018 rear LEDs (`0x20`, 400 kHz `EpiI2c`), Windows 11 Dynamic Lighting (`LampArray`, 15 zones, `wiring=7`) + `EpiGlyphStudio` | Retail `GlobalCurrent=0xA0`, per-channel stock current cap, shared-bus pin-ownership guard |
| **Sensors** | Independent OSS [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) (`EpiSensorRpc` + `EpiSensors v1.0.0.1`): ADSP SSC FastRPC file server + UMDF2 `SensorsCx` (accel, gyro, mag, ambient light, proximity) | Full 360° Windows auto-rotation & ambient light / proximity verified live; magnetometer uncalibrated |
| **Haptics (LRA)** | Independent OSS [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) (`EpiHaptics v1.0.0.3` + `EpiHapticsStudio v1.0.0.2`): PM8350B HV Haptics (170 Hz X-axis LRA) over SPMI Arbiter v5 | Touch/typing haptic feedback, up to 30 hits/s music kick sync with thermal step-down, `Vrms`/watchdog protection |
| **Battery, Qi, Thermal & USB-C** | Independent OSS [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`) replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E`: 27ch SoC TSENS temps, Qi wireless RX (`9.0 V / 628 mA`), 5 W Battery Share (reverse wireless with kernel-level `EpiFlash` boost interlock), live USB VBUS/IBUS, direct mA limit (`6547 mA` max), 50–100% limit, bypass charging, automatic USB-C OTG | Turn Battery Share OFF before plugging in a USB-PD charger (`Spacewar Manager` warns, notifies & blocks simultaneous USB/Flash); 15%/3550 mV safety floor; keep Hibernate OFF; USB-C is USB 2.0 only |
| **Cameras & Flash** | Independent OSS [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash v1.0.0.3` + `EpiCamAvs v1.0.0.7` + `EpiCam v1.0.1.0`): native Windows 11 3-camera AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP with factory QSC calibration, Rear UW `S5KJN1` 50 MP Quad-Bayer, 4K 30fps / 1080p 60fps / 120fps profiles, 8-thread integer ISP, damped AE/AWB, 3-pass precision AF, PM8350C native Flash & Torch with kernel-level `EpiPort` reverse-charging interlock) | Uses `qcsmmu7325` `CB19` (never run `EpiCam` and `EpiCamAvs` simultaneously); 120fps is published via `KSCAMERAPROFILE_HighFrameRate` for MF/OBS apps (Windows 11 Camera UI itself caps its video dropdown at 60fps) |
| **Under-Display Fingerprint (Windows Hello)** | Independent OSS [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi.sys v1.0.0.3` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` WinUI 3 / Fluent 2): native Goodix GW9578 optical UDFPS via `QcTrEE` + self-contained QSEE FS (`0x0A`/`0x7000`) listeners + `EpiI2cSpb v1.0.0.5` `QUP1 SE6` clock | Full 20/20 Windows Settings enrollment, UAC, and **zero-swipe instant Lock Screen unlock** (`TokenUIAccess=1` `ZBID_UIACCESS` over `LockApp` clock curtain, 141–188 ms SDR 100% match, 4-orientation tracking); 100% isolated from Android `persist`/`userdata`/RPMB (stock `FSListener=0`); requires user-extracted `goodixfp64.mbn` & unit `persist/goodix/*.so` |
| **Control Center** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) (`Spacewar Manager v1.0.0.10`): unified 7-tab Nothing OS-style app (Dashboard, Power/Thermal, Glyph, Haptics, Camera & Flash, Diagnostics incl. OSS QUPv3 & Fingerprint, System 60/90/120 Hz, DT2W, Fingerprint / Sign-in shortcut, & DWM refresh) | Replaces `EpiPortStudio`, `EpiGlyphStudio`, and `EpiHapticsStudio` with one tray icon, coalesced `Paint()` resize, shared WASAPI audio capture, OSS QUPv3 + Windows Hello diagnostics, and UI + worker PMIC boost interlocks |
| **Wi-Fi** | Normal speed via `sarv2-allow` + `fwVersion=00816` + DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); tied to original driver hash |
| **Bluetooth** | Discovery, pairing, and headset audio | Separate from internal speaker/mic driver |
| **UFS & Physical Buttons** | Internal UFS boot and physical volume/power buttons | Disable `HID\CONVERTEDDEVICE&COL01` only (`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`) so Windows 11 auto touch keyboard pops up |

## In Progress

| Area | Current | Next |
|---|---|---|
| **Akatsuki GPU** | `v20.0.2.209`: 60/90/120 Hz, FL 11_1 (45/45, 720 ms), Sparse VMA + **B2b HW PRR (4/4)**, OS-wide Vulkan 1.3 ICD/WSI + **Turnip deferred zombie BO queue**, `vkd3d-proton v3.2` + **M5.4 native inbox D3D12 (`--all` PASS)**, **M6-3 dynamic SoC/panel profiles**, **W-7b-2 Stage C1–C3 persistent & delayed deep standby**, **W-5a CB0 auto warm-restart recovery** | Off-AC DRIPS measurement, `M5` OS-wide D3D12 opt-in, `M6` non-`spacewar` SoC validation |
| **Audio & OSS Peripheral Drivers** | `spacewar-audio` speakers + `AMIC3`/`AMIC5` live (`v1.1.0.2`); 8 OSS drivers **PC-built & test-signed** (`EpiAudio v1.2.0.0` USB-C analog headset, `EpiI2cSpb` 560B + `EpiNfc`, `EpiBatt`+`EpiThermal`, `EpiGpio`, `EpiBt`, `EpiUcsi`+`EpiUsbPhyFilter`, `EpiGnss`, `EpiCdsp`+`libcdsprpc`) | Hardware bring-up & live verification on phone |

## Not Working / Out of Scope

- **Not working (`PLANNED` as OSS):** USB-C analog headset, cellular modem & VoLTE, GNSS, NFC ([oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope (hardware boundaries):** USB-C DisplayPort Alt-Mode / USB 3.x (USB 2.0-only wiring); signing replacement coprocessor/TA binaries (hardware Secure Boot boundary — host drivers load stock signed blobs at runtime).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) outside active debugging.
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- On DSDT `v35+`, keep ADSP (`QCOM0A1B`) enabled (`ConfigFlags=0`); on older DSDTs (`≤ v34b`), keep it disabled.
- Keep `qci2c7325` disabled (`Start=4`) and `qcadcm7325` unloaded.
