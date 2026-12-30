English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-30** — Nothing Phone (1) `A063` / `SM7325`. “Working” means demonstrated on real hardware; it does not imply certification or long-term endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0) + Windows 11 + Recovery from `boot_<slot>` | Standalone boot without a PC; stock `boot_<slot>` restores cleanly ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores, silent `v36 RELEASE` UEFI with Silicium BGRT logo | Use `Mu-Silicium` `main` (`200bed8` or newer; GICv3 `IRM=1` `0x101` cured) |
| **Display & GPU** | Open-source **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)** (`v20.0.2.209` + FL 12.0 UMDs): 60/90/120 Hz DWM, **D3D11 + native inbox D3D12 Feature Level 12.0** (`epiumd_vk.dll` + `epiumd12_vk.dll`, `D3d12Apps=*`, `epid3d12demo --all` 6/6, `epid3dtest` 45/45 in 720 ms, Task Manager `DirectX 12 (FL 12.0)`), **OS-wide Vulkan 1.3 ICD/WSI + Sparse VMA + HW PRR (`prr=1`, 4/4) + Turnip deferred zombie BO queue**, `vkd3d-proton v3.2` (116.1 FPS), dynamic SoC/panel profiles, **W-7b-2 persistent/delayed (`EpiDeepStandbyDelaySec`) MDSS GDSC deep standby + R1–R7 cold re-init**, **W-5a CB0 auto warm-restart recovery**, persistent `VkPipelineCache`, GMU DVFS, 2 GB aperture, TDR, brightness, 0-nit OLED sleep/wake | Live-verified on silicon (4,352/4,352 GPU jobs, 0 paging/render failures, `W5Recoveries=0`); `EpiDeepStandby=3` + `DelaySec=30` verified; automatic WARP / display-only fallback |
| **QUPv3 Buses (I²C / UART / GPI+SPI)** | Independent OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)** (`EpiI2c v1.0.0.7`, `EpiI2cSpb v1.0.0.5` w/ `QUP1 SE6` UDFPS clock, `EpiUart v1.0.0.9`, `EpiGpi v1.0.0.5`, `EpiSpi v1.0.0.6`) | Completely replaces & removes stock `qci2c`, `qcuart`, `qcgpi`, `qcspi`; zero `VOTE2` writes (`PAGE_READONLY`); cold-boot proven across Glyph, TFA9873, NFC, COM1, BT `COM2`, FT3680 6 MHz SPI, and TZ SPI14 fingerprint clock |
| **Touch** | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)** (`v24.0.0.8`): 10-point multi-touch (`GoodFingers=10/10`, 62 B QPC-timed HID) over hardware `EpiSpi` + `GpioInt` IRQ, display-state sleep/wake, DT2W (`0x25` pair / `0x24`), proximity pocket guard | Bit-bang kept as fallback; coexists cleanly with Wi-Fi |
| **Speakers & Mic** | Independent OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)** (`v1.1.0.2`): dual TFA9873 stereo speakers (400 kHz `EpiI2c`, protection DSP) + WCD9385 dual-mic (`AMIC3` + `AMIC5`) mono/stereo & full-duplex | Exact mono exclusive 4096-frame & shared capture verified; `AMIC1` silent (`OPEN`, [details](docs/subsystems.md)) |
| **Glyph LEDs** | Independent OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)** (`v1.0.0.5`): AW21018 rear LEDs (`0x20`, 400 kHz `EpiI2c`), Windows 11 Dynamic Lighting (`LampArray`, 15 zones, `wiring=7`) + `EpiGlyphStudio` | Retail `GlobalCurrent=0xA0`, per-channel stock current cap, shared-bus pin-ownership guard |
| **Sensors** | Independent OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)** (`EpiSensorRpc` + `EpiSensors v1.0.0.1`): ADSP SSC FastRPC file server + UMDF2 `SensorsCx` (accel, gyro, mag, ambient light, proximity) | Full 360° Windows auto-rotation & ambient light / proximity verified live; magnetometer uncalibrated |
| **Haptics (LRA)** | Independent OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)** (`EpiHaptics v1.0.0.3` + `EpiHapticsStudio v1.0.0.2`): PM8350B HV Haptics (170 Hz X-axis LRA) over SPMI Arbiter v5 | Touch/typing haptic feedback, up to 30 hits/s music kick sync with thermal step-down, `Vrms`/watchdog protection |
| **Battery, Qi, Thermal & USB-C** | Independent OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)** (`EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`) replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E`: 27ch SoC TSENS temps, Qi wireless RX (`9.0 V / 628 mA`), 5 W Battery Share (with kernel-level `EpiFlash` boost interlock), live VBUS/IBUS, direct mA limit (`6547 mA` max), 50–100% limit, bypass charging, automatic USB-C OTG | Turn Battery Share OFF before plugging in a USB-PD charger (`Spacewar Manager` warns & blocks simultaneous USB/Flash); 15%/3550 mV safety floor; keep Hibernate OFF; USB-C is USB 2.0 only |
| **Cameras & Flash** | Independent OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)** (`EpiFlash v1.0.0.3` + `EpiCamAvs v1.0.0.7` + `EpiCam v1.0.1.0`): native Windows 11 3-camera AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP w/ factory QSC, Rear UW `S5KJN1` 50 MP, 4K 30fps / 1080p 60fps / 120fps profiles, 8-thread integer ISP, damped AE/AWB, 3-pass AF, PM8350C Flash & Torch w/ `EpiPort` boost interlock) | Uses `qcsmmu7325` `CB19` (never run `EpiCam` and `EpiCamAvs` simultaneously); 120fps published via `KSCAMERAPROFILE_HighFrameRate` for MF/OBS; **open issue:** still photos turn green ([known-issues.md](docs/known-issues.md)) |
| **Under-Display Fingerprint (Windows Hello)** | Independent OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)** (`SpacewarFpWbdi v1.0.0.3` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` WinUI 3): native Goodix GW9578 optical UDFPS via `QcTrEE` + kernel QSEE FS (`0x0A`/`0x7000`) listeners + `EpiI2cSpb v1.0.0.5` `QUP1 SE6` clock | Full 20/20 Settings enrollment, UAC, zero-swipe Lock Screen unlock (`TokenUIAccess=1`, 141–188 ms, 4-orientation tracking); 100% isolated from Android `persist`/`userdata`/RPMB (`FSListener=0`); requires user-extracted `goodixfp64.mbn` & unit `persist/goodix/*.so` |
| **Cellular Modem (4G LTE Data)** | Independent OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)** (**Stage 1C live-verified**): `EpiRmtfsMem v1.0.0.3` + CoW `epirmtfs` (zero UFS LUN 5 writes) + `EpiIpa v1.0.0.12` (IPA v4.11 PAS 15, PoFx/PEP, AP EE0 GSI DMA, 8B QMAPv5) + `epiipaqmi` (`QMI_IPA 0x0031`) + `EpiMbb v1.0.0.18` (native Windows 11 `MBBCx` + `NetAdapterCx` over direct `qcipcrouter` QI) | Live dual-stack 4G LTE internet verified on Windows 11 `Cellular` (IPv4 + IPv6 SLAAC, `ping 1.1.1.1` & IPv6 4/4 0% loss, 0 dropped/malformed IPA packets); `AMSS` kept `ConfigFlags=1` at boot |
| **Control Center** | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)** (`v1.0.0.10`): unified 7-tab Nothing OS-style app (Dashboard, Power/Thermal, Glyph, Haptics, Camera & Flash, Diagnostics incl. OSS QUPv3 & Fingerprint, System 60/90/120 Hz, DT2W, Sign-in shortcut, & DWM refresh) | Consolidates `EpiPortStudio`, `EpiGlyphStudio`, and `EpiHapticsStudio` with one tray icon, shared WASAPI capture, and UI + worker PMIC boost interlocks |
| **Wi-Fi** | Normal speed via `sarv2-allow` + `fwVersion=00816` + DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); tied to original driver hash |
| **Bluetooth** | Discovery, pairing, and headset audio | Separate from internal speaker/mic driver |
| **UFS & Physical Buttons** | Internal UFS boot and physical volume/power buttons | Disable `HID\CONVERTEDDEVICE&COL01` only (`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`) so Windows 11 auto touch keyboard pops up |

## In Progress

| Area | Next Steps |
|---|---|
| **Cellular Modem (`spacewar-modem`)** | Stage 2–3: boot auto-start services, Dual-SIM switching / DSDS (`QMI_NAS_BIND_SUBSCRIPTION` + `QMI_WDS_BIND_SUBSCRIPTION`), SMS (`WMS`), and IMS / VoLTE voice |
| **Cameras (`spacewar-camera`)** | Investigate & fix still-photo green tint in `EpiCamAvs` ([known-issues.md §1](docs/known-issues.md)) |
| **Akatsuki GPU** | Off-AC DRIPS residency measurement and `M6` non-`spacewar` Adreno WoA validation |
| **OSS Peripheral Drivers (PC-built & test-signed)** | Hardware bring-up & live verification for `EpiAudio v1.2.0.0` (USB-C analog headset), `EpiGpio`, `EpiBatt`+`EpiThermal`, `EpiBt`, `EpiUcsi`+`EpiUsbPhyFilter`, `EpiI2cSpb` 560B + `EpiNfc`, `EpiGnss`, and `EpiCdsp`+`libcdsprpc` (Hexagon NPU / future MCDM) |

## Not Working / Out of Scope

- **Not working (`PLANNED` as OSS):** USB-C analog headset, SMS & VoLTE/IMS voice, GNSS, NFC, hardware video codec (`Venus`) ([oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope (hardware boundaries):** USB-C DisplayPort Alt-Mode / USB 3.x (USB 2.0-only wiring); signing replacement coprocessor/TA binaries (hardware Secure Boot boundary — host drivers load stock signed blobs at runtime).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) and Hibernate **OFF** (`powercfg /h off`, critical battery = Shutdown).
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- Keep `AMSS` (`ACPI\QCOM0A1C`) disabled (`ConfigFlags=1`) at boot during bring-up; **never** write raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc` — CoW only).
- On DSDT `v35+`, keep ADSP (`QCOM0A1B`) enabled (`ConfigFlags=0`); on older DSDTs (`≤ v34b`), keep it disabled.
- Stock `qci2c7325` is replaced/removed by `spacewar-qup` (keep `Start=4` if still present); keep `qcadcm7325` unloaded.
