English | [日本語](README.ja.md)

# Windows 11 on Nothing Phone (1) — spacewar

Documentation, patch specs, and tooling for running **Windows 11 ARM64 (22H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / Snapdragon 778G `SM7325`).

## Current Status (2026-12-28)

| Area | Status | Notes |
|---|---|---|
| **Dual-Boot** | Working | Standalone **Das U-Boot** menu for Android (LineageOS 24.0) & Windows 11 ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | Working | All 8 cores, silent UEFI boot with Silicium BGRT logo (`Mu-Silicium` `main` / DSDT `v36`) |
| **Display & GPU** | Working | Open-source **[Akatsuki](https://github.com/frost-1256/akatsuki)** (`v20.0.2.196`): 60/90/120 Hz DWM, D3D11, Vulkan 1.3 (Turnip), brightness, OLED sleep/wake |
| **Touch** | Working | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)** hardware SPI + IRQ with screen sleep/wake |
| **Audio** | Working | Independent open-source **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**: stereo speakers + internal mic (`AMIC5`) full-duplex |
| **Glyph LEDs** | Working | Independent open-source **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)**: 15-zone `LampArray` (Dynamic Lighting) + `EpiGlyphStudio` (Hyper music sync, silent battery fallback, tray/autostart) |
| **Sensors** | Working | Independent open-source **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)**: 6 WinRT sensors (Accel/Gyro/Mag/ALS/Proximity/Orientation) + 360° auto-rotation |
| **Haptics** | Working | Independent open-source **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**: PM8350B 170 Hz LRA + `EpiHapticsStudio` (touch/key feedback, up to 30 hits/s music sync) |
| **Battery, Qi & USB-C** | Working | Independent open-source **[spacewar-port](https://github.com/frost-1256/spacewar-port)** (`EpiPmicGlink` + `EpiPort v1.0.0.8`): OSS `qcpmicglink` replacement, 27ch SoC TSENS temps, Qi wireless RX (`9 V`), 5 W Battery Share (reverse wireless with kernel-level flash boost interlock), live USB VBUS/IBUS, mA current limit, 80% limit, bypass charging, automatic USB-C OTG; Wi-Fi, Bluetooth, buttons, UFS |
| **Cameras & Flash** | Working | Independent open-source **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)** (`EpiFlash v1.0.0.3` + `EpiCamAvs v1.0.0.7` + `EpiCam v1.0.1.0`): native Windows 11 3-camera AVStream (**50 MP with factory QSC / 16 MP / 12.5 MP / 4K 30fps / 1080p 60fps / 120fps profiles**), 3-pass AF (`AK7377`/`DW9800W`), damped AE/AWB, PM8350C native Flash & Torch (with kernel-level reverse-charging boost interlock) |
| **Control Center** | Working | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)** (`v1.0.0.3`): unified 7-tab Nothing OS-style Windows 11 control center & Diagnostics suite (`23/23` driver/platform health, shared audio hub, PMIC boost interlocks, single tray/autostart replacing the individual Studio apps) |
| **Not working** | — | Deep display standby / S4 Hibernate (keep Hibernate OFF), USB-C analog headset, cellular modem, GNSS, NFC; **fingerprint is out of scope** |

## Documentation

| Document | Contents |
|---|---|
| [STATUS.md](STATUS.md) | Detailed subsystem status and operational baseline |
| [docs/install.md](docs/install.md) | Installation, signing, and first boot |
| [docs/uboot-multiboot.md](docs/uboot-multiboot.md) | Standalone U-Boot dual-boot setup and recovery |
| [docs/subsystems.md](docs/subsystems.md) | Per-subsystem technical notes |
| [docs/specs/README.md](docs/specs/README.md) | **Complete SM7325 / `spacewar` hardware & protocol specifications** (master maps + 7 deep-dive specs) |
| [docs/known-issues.md](docs/known-issues.md) | Known issues, past crash root causes, and recovery |
| [docs/oss-roadmap.md](docs/oss-roadmap.md) | Long-term open-source driver roadmap |
| [docs/display-investigation.md](docs/display-investigation.md) | Historical `qcdxkm7325` display investigation archive |
| [patches/README.md](patches/README.md) | Binary patch specs and applicator |
| [tools/README.md](tools/README.md) | Reinstall kit (`spacewar-kit/`), helper scripts, and `DscProbe` |
| [AGENTS.md](AGENTS.md) | Contributor & AI agent rules |

## Companion Repositories

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) — UEFI firmware fork
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) — ACPI / DSDT board tables
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki) — Open-source Adreno 642L display & WDDM GPU driver
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio) — Independent open-source audio driver (speakers + mic)
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) — FocalTech FT3680 touch driver
- [frost-1256/spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) — Independent open-source Glyph LED driver (`LampArray`) & `EpiGlyphStudio`
- [frost-1256/spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — Independent open-source FastRPC (`EpiSensorRpc`) & UMDF (`EpiSensors`) sensor stack
- [frost-1256/spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) — Independent open-source PM8350B LRA haptics driver & `EpiHapticsStudio`
- [frost-1256/spacewar-port](https://github.com/frost-1256/spacewar-port) — Independent open-source USB-C PD/OTG, charge limit, bypass charging driver & `EpiPortStudio`
- [frost-1256/spacewar-camera](https://github.com/frost-1256/spacewar-camera) — Independent open-source 3-camera AVStream (`EpiCamAvs` / `EpiCam`) & PM8350C Flash/Torch (`EpiFlash`) drivers
- [frost-1256/spacewar-manager](https://github.com/frost-1256/spacewar-manager) — Unified Windows 11 ARM64 control center & diagnostics suite (`Spacewar Manager`)
- [frost-1256/spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) — Android (LineageOS 24.0 + KernelSU) ARM64 port of `EpiGlyphStudio`

## Scope & Safety

- **Included:** documentation, patch specs ([patches.json](patches/patches.json)), patch applicator, `DscProbe` source, and scripts.
- **Excluded:** Qualcomm binaries, firmware blobs, Windows images, logs, dumps, certificates, and private keys.
- **Warning:** Experimental port requiring an unlocked bootloader. Back up your device before repartitioning, and keep legacy `qcdxkm7325` disabled (`ConfigFlags=1`) at boot (see [docs/known-issues.md](docs/known-issues.md)).
