English | [日本語](README.ja.md)

# Windows 11 on Nothing Phone (1) — spacewar

Documentation, patch specs, and tooling for running **Windows 11 ARM64 (22H2 & 26H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / Snapdragon 778G+ `SM7325`).

## Current Status (2027-01-02)

Live-verified on **Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`)**.

| Area | Status | Notes |
|---|---|---|
| **Boot & UEFI** | Working | Standalone U-Boot ([guide](docs/uboot-multiboot.md)), 8-core [Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) `v38 RELEASE` UEFI, and [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) tables. |
| **UFS Guard** | Working | 3-layer UFS write and UNMAP protection via [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard), UEFI `UfsGuardDxe`, and OS TRIM disable. |
| **Display & GPU** | Working | [Akatsuki](https://github.com/frost-1256/akatsuki): 60/90/120 Hz OLED, D3D11, native D3D12 FL 12.0, Vulkan 1.3, brightness, and sleep/wake. |
| **Buses & Touch** | Working | [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (I2C/UART/GPI/SPI) and [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) 10-point multi-touch with double-tap to wake. |
| **Audio & VoLTE** | Working | [spacewar-audio](https://github.com/frost-1256/spacewar-audio): stereo speakers, top earpiece, dual internal mics, and Q6Voice VoLTE call audio. |
| **Glyph & Haptics** | Working | [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) 15-zone `LampArray` LEDs and [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) PM8350B LRA tactile feedback. |
| **Sensors, GNSS & NFC** | Working | [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) (auto-rotation, ALS, proximity), [spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) GPS, and [spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) (Proximity & PC/SC). |
| **Power, USB-C & Wireless** | Working | [spacewar-port](https://github.com/frost-1256/spacewar-port) (battery, Qi, Battery Share, charge limits, USB-C OTG), Wi-Fi, Bluetooth, and buttons. |
| **Cameras & Flash** | Working | [spacewar-camera](https://github.com/frost-1256/spacewar-camera): native 3-camera AVStream (50 MP / 16 MP / 4K30 / 1080p60 / 120fps) with AF and flash. |
| **Fingerprint** | Working | [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint): Windows Hello under-display fingerprint enrollment, UAC, and lock-screen unlock. |
| **Cellular, Phone & SMS** | Working | [spacewar-modem](https://github.com/frost-1256/spacewar-modem), [spacewar-phone](https://github.com/frost-1256/spacewar-phone), and [spacewar-messages](https://github.com/frost-1256/spacewar-messages): 4G/5G data and Dual-SIM VoLTE calls & SMS. |
| **NPU & Video (CDSP / VPU)** | Working | [spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) MCDM NPU (Task Manager + QNN) and [spacewar-venus](https://github.com/frost-1256/spacewar-venus) H.264/HEVC/VP9 HW decode & H.264/HEVC encode. |
| **Control Center & Toolbox** | Working | [spacewar-manager](https://github.com/frost-1256/spacewar-manager) on-device control/diagnostics app and [woa-toolbox](https://github.com/frost-1256/woa-toolbox) PC repair, GPU, and recovery suite. |
| **Not working** | — | S4 Hibernate (keep OFF); USB-C analog headset, DirectML NPU UMD, and pending OSS GPIO/Batt/Thermal/BT/UCSI drivers. |

Android dual-boot companion: [spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) ports `EpiGlyphStudio` to LineageOS 24.0 + KernelSU.

## Documentation

| Document | Contents |
|---|---|
| [STATUS.md](STATUS.md) | Detailed subsystem status and operational baseline |
| [docs/install.md](docs/install.md) | Installation, signing, and first boot |
| [docs/uboot-multiboot.md](docs/uboot-multiboot.md) | Standalone U-Boot dual-boot setup and recovery |
| [docs/subsystems.md](docs/subsystems.md) | Per-subsystem technical notes |
| [docs/specs/README.md](docs/specs/README.md) | SM7325 / `spacewar` hardware and protocol specifications |
| [docs/known-issues.md](docs/known-issues.md) | Active issues, safety caveats, past crash root causes, and recovery |
| [docs/oss-roadmap.md](docs/oss-roadmap.md) | Long-term open-source driver roadmap |
| [docs/display-investigation.md](docs/display-investigation.md) | Historical `qcdxkm7325` display investigation archive |
| [patches/README.md](patches/README.md) | Binary patch specs and applicator |
| [tools/README.md](tools/README.md) | Reinstall kit (`spacewar-kit/`), helper scripts, and `DscProbe` |
| [AGENTS.md](AGENTS.md) | Contributor and AI agent rules |

## Scope & Safety

- **Included:** documentation, patch specs ([patches.json](patches/patches.json)), patch applicator, `DscProbe` source, and scripts.
- **Excluded:** Qualcomm binaries, firmware blobs, Windows images, logs, dumps, certificates, private keys, and personal identifiers.
- **Warning:** Experimental port requiring an unlocked bootloader. Back up your device before repartitioning, keep legacy `qcdxkm7325` and `AMSS` (`QCOM0A1C`) boot-disabled (`ConfigFlags=1`), and never write to raw UFS LUN 5 EFS partitions (see [docs/known-issues.md](docs/known-issues.md)).
