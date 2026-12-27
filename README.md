English | [日本語](README.ja.md)

# Windows 11 on Nothing Phone (1) — spacewar

Documentation, patch specs, and tooling for running **Windows 11 ARM64 (22H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / Snapdragon 778G `SM7325`).

## Current Status (2026-12-27)

| Area | Status | Notes |
|---|---|---|
| **Dual-Boot** | Working | Standalone **Das U-Boot** menu for Android (LineageOS 24.0) & Windows 11 ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | Working | All 8 cores, silent UEFI boot with Silicium BGRT logo |
| **Display & GPU** | Working | Open-source **[Akatsuki](https://github.com/frost-1256/akatsuki)** driver: 60/90/120 Hz DWM, D3D11, Vulkan 1.3 (Turnip), brightness, OLED sleep/wake |
| **Touch** | Working | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)** hardware SPI + IRQ with screen sleep/wake |
| **Audio** | Working / WIP | Open-source **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)**: stereo speakers + internal mic (`AMIC5`) full-duplex; mono & multi-mic tuning in progress |
| **Battery** | Working | Automatic battery %, voltage, and charging status |
| **Connectivity & I/O** | Working | Wi-Fi ([spacewar-kit](tools/spacewar-kit/README.md)), Bluetooth (incl. audio), USB gadget, buttons, UFS |
| **Not working** | — | Deep display standby, USB-C analog headset, USB host / PD, cellular modem, cameras, sensors, GNSS, NFC; **fingerprint is out of scope** |

## Documentation

| Document | Contents |
|---|---|
| [STATUS.md](STATUS.md) | Detailed subsystem status and operational baseline |
| [docs/install.md](docs/install.md) | Installation, signing, and first boot |
| [docs/uboot-multiboot.md](docs/uboot-multiboot.md) | Standalone U-Boot dual-boot setup and recovery |
| [docs/subsystems.md](docs/subsystems.md) | Per-subsystem technical notes |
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

## Scope & Safety

- **Included:** documentation, patch specs ([patches.json](patches/patches.json)), patch applicator, `DscProbe` source, and scripts.
- **Excluded:** Qualcomm binaries, firmware blobs, Windows images, logs, dumps, certificates, and private keys.
- **Warning:** Experimental port requiring an unlocked bootloader. Back up your device before repartitioning, and keep legacy `qcdxkm7325` disabled (`ConfigFlags=1`) at boot (see [docs/known-issues.md](docs/known-issues.md)).
