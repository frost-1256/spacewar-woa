English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 & 26H2 / spacewar

Snapshot: **2027-01-02** — Nothing Phone (1) `A063` / `SM7325`, live-verified across **Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`)**. "Working" means demonstrated on hardware, without certification or endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0), Windows 11, and Recovery menu from `boot_<slot>` | Boots without a PC; keep `u-boot-spacewar.img` `os_version` matched to Android `boot.img` ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores via [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) `v38 RELEASE` (BGRT, 22H2 & 26H2 KEP, `UfsGuardDxe`) + [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) DSDT `v36` | Power-on write-protect (`fPowerOnWPEn=1`) locks UFS LUN 1–4; DSDT `v35+` required when ADSP is enabled |
| **Display & GPU** | [Akatsuki](https://github.com/frost-1256/akatsuki) (`v20.0.2.211`): 60/90/120 Hz DWM, D3D11, native D3D12 FL 12.0, Vulkan 1.3, `vkd3d-proton`, GMU DVFS, brightness, OLED sleep/wake, and MDSS deep standby | Active on `ACPI\AKAT0001`; keep legacy `qcdxkm7325` disabled (`ConfigFlags=1`); automatic WARP / display-only fallback |
| **QUPv3 Buses** | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (`EpiI2c v1.0.0.9`, `EpiI2cSpb v1.0.0.11`, `EpiUart v1.0.0.11`, `EpiGpi v1.0.0.7`, `EpiSpi v1.0.0.8`) | Replaces stock `qci2c`, `qcuart`, `qcgpi`, and `qcspi` (keep removed or `Start=4`); controllers idle in D3 during Modern Standby |
| **Touch** | [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.8`): 10-point multi-touch over `EpiSpi` + GPIO IRQ, sleep/wake, DT2W, and proximity pocket guard | Bit-bang SPI fallback retained; coexists cleanly with Wi-Fi |
| **Audio & VoLTE Voice** | [spacewar-audio](https://github.com/frost-1256/spacewar-audio) (`v1.3.0.6`): dual TFA9873 stereo speakers, top earpiece receiver, dual mics (`AMIC3`/`AMIC5`), and CVD 2.4 Q6Voice VoLTE audio | `AMIC1` is unused/silent ([details](docs/subsystems.md)); USB-C analog headset not yet supported |
| **Glyph LEDs** | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) (`v1.0.0.5`): AW21018 rear LEDs over `EpiI2c` exposing 15-zone Windows 11 `LampArray` + `EpiGlyphStudio` (Android port: [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android)) | Current-capped to stock retail limits with shared-bus pin-ownership guard |
| **Sensors** | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) (`EpiSensorRpc` + `EpiSensors v1.0.0.1`): ADSP SSC FastRPC + UMDF2 `SensorsCx` (accel, gyro, mag, ALS, proximity, 360° auto-rotation) | Requires ADSP enabled (DSDT `v35+`); magnetometer is uncalibrated |
| **GNSS / GPS** | [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) (`EpiGnss v1.0.0.3`): UMDF 2.31 `GUID_DEVINTERFACE_GNSS` driver over MPSS QMI `LOC` with A-GNSS time/coarse-position injection | Replaces `qcgnss.dll` on `ACPI\QCOM0A6C`; requires MPSS running and Windows Location Service (`lfsvc`) enabled |
| **NFC** | [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) (`EpiNfc v1.0.0.2`): UMDF 2.31 + inbox `NfcCx` NCI 2.0 driver over `EpiI2cSpb` supporting NFC-A ISO-DEP and NFC-F (FeliCa) | Exposes `ProximityDevice` and PC/SC Smart Card reader (`Microsoft IFD 0`); requires companion SSDT (`ACPI\NXP1001`) |
| **Hexagon CDSP / NPU** | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) (`EpiCdsp v1.0.0.9`, `EpiNpu v1.0.0.1` MCDM, `libcdsprpc.dll`): FastRPC (HVX/HMX), DXCore/Task Manager NPU telemetry, and QNN HTP v68 ABI | Compute-only MCDM (`Class=ComputeAccelerator`); requires user-extracted CDSP firmware and FastRPC shell binaries |
| **Venus Video (VPU)** | [spacewar-venus](https://github.com/frost-1256/spacewar-venus) (`EpiVenus v1.0.0.18` + `EpiVenusMft.dll` Async MFT) + [Akatsuki](https://github.com/frost-1256/akatsuki) D3D11VA: H.264/HEVC/VP9 HW decode (up to 4K, 4 sessions) and H.264/HEVC HW encode | Supports Media Foundation, D3D11VA, and 4K browser playback; requires user-extracted `vpu20_1v.mbn` |
| **Haptics (LRA)** | [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) (`EpiHaptics v1.0.0.3` + `EpiHapticsStudio v1.0.0.2`): PM8350B 170 Hz X-axis LRA driver over SPMI | Includes `Vrms`, watchdog, and thermal step-down protection |
| **Battery, Qi, Thermal & USB-C** | [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`): 27-ch TSENS temperatures, Qi RX, 5 W Battery Share, charge/current limits, bypass charging, and auto USB-C OTG | Replaces `qcpmicglink7325.sys`; turn Battery Share OFF before plugging in USB-PD (interlocked with Flash); USB-C is USB 2.0 only |
| **Cameras & Flash** | [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiCamAvs v1.0.0.9`, `EpiCam v1.0.1.0`, `EpiFlash v1.0.0.3`): 3-camera AVStream (50 MP wide/UW, 16 MP front; 4K30 / 1080p60 / 120fps) with 3A/AF and PM8350C Flash/Torch | Shares `qcsmmu7325` `CB19` (never run `EpiCam` CLI and `EpiCamAvs` simultaneously); Flash boost interlocked with Battery Share |
| **Fingerprint (Windows Hello)** | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi v1.0.0.4`, `SpacewarEngineAdapter.dll`, `SpacewarFodOverlay.exe`): Goodix GW9578 UDFPS for Windows Hello enrollment, UAC, and direct lock-screen unlock | Isolated from Android `persist`/RPMB; requires user-extracted `goodixfp64.mbn` and unit-specific `persist/goodix/*.so` |
| **Cellular Modem, Phone & SMS** | [spacewar-modem](https://github.com/frost-1256/spacewar-modem) (`EpiIpa v1.0.0.14`, `EpiMbb v1.0.0.28`, CoW `epirmtfs`, `epiimsd`), [spacewar-phone](https://github.com/frost-1256/spacewar-phone), and [spacewar-messages](https://github.com/frost-1256/spacewar-messages): 4G/5G data, Dual-SIM Dual-VoLTE calls, and SMS | Zero writes to raw UFS LUN 5 (CoW backing only); keep `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot |
| **Control Center & Toolbox** | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) (`v1.0.0.12`) 7-tab on-device control/diagnostics app and [woa-toolbox](https://github.com/frost-1256/woa-toolbox) PC repair, GPU switcher, and UEFI/GPT recovery tool | Consolidates power, Glyph, haptics, Dual-SIM, and UFS health controls; auto-pauses WASAPI audio capture on display-off |
| **Wi-Fi** | Full-rate Wi-Fi via `sarv2-allow` + Nothing Phone (1) OEM-signed `wpss.mbn` / `bdwlan.elf` / `regdb.bin` (`WlanFWVer=00228`) on DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); do not mix generic Kodiak `00816` firmware blobs (causes WPSS Code 43) |
| **Bluetooth** | Device discovery, pairing, and headset audio | Separate from internal speaker/mic driver; Bluetooth HFP VoLTE call routing is in progress |
| **UFS 3-Layer Guard & Buttons** | [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) (`EpiUfsGuard.sys`) + UEFI `UfsGuardDxe` + OS `DisableDeleteNotify=1`, plus physical power/volume buttons | Requires `PreventDeviceEncryption=1` and WinRE disabled; disable `HID\CONVERTEDDEVICE&COL01` only for auto touch keyboard |

## In Progress

| Area | Next Steps |
|---|---|
| **Cellular Voice & Stability** | Bluetooth HFP headset call routing and extended VoLTE call stability testing |
| **Modern Standby & Portability** | Mitigate remaining stock DRIPS blockers (`UrsSynopsys` D0/D3 cycling, `qcpep` bus/clock votes, periodic `qcwlan` wakes) and validate Akatsuki on additional Adreno WoA targets |
| **Pending OSS Drivers** | On-device hardware validation for PC-built `EpiAudio` (USB-C analog headset), `EpiGpio`, `EpiBatt`/`EpiThermal`, `EpiBt`, and `EpiUcsi`/`EpiUsbPhyFilter` |

## Not Working / Out of Scope

- **Not working (planned OSS):** S4 Hibernate (keep OFF), USB-C analog headset, and CDSP DirectML UMD ([docs/oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope (hardware limits):** USB-C DisplayPort Alt-Mode and USB 3.x (port is wired for USB 2.0 only); signing replacement coprocessor or TrustZone firmware (host drivers load stock OEM-signed binaries at runtime).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) and Hibernate **OFF** (`powercfg /h off`, critical battery action = Shutdown).
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- Keep `AMSS` (`ACPI\QCOM0A1C`) disabled (`ConfigFlags=1`) at boot, and **never** write directly to raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc` — CoW only).
- Enable ADSP (`ACPI\QCOM0A1B`, `ConfigFlags=0`) on DSDT `v35+`; keep it disabled on older DSDTs (`≤ v34b`).
- Keep stock `qci2c7325` removed or disabled (`Start=4`), `qcadcm7325` unloaded, and `HalExtQCWdogTimer` (`VEN_QCOM&DEV_100B`) excluded.
