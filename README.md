English | [日本語](README.ja.md)

# Windows 11 on Nothing Phone (1) — spacewar

Documentation, patch specs, and tooling for running **Windows 11 ARM64 (22H2 & 26H2)** on **Nothing Phone (1)** (`A063` / `spacewar` / Snapdragon 778G+ `SM7325`).

## Current Status (2027-01-02)

Live-verified with full hardware parity on **Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`)**.

| Area | Status | Notes |
|---|---|---|
| **Dual-Boot** | Working | Standalone **Das U-Boot** menu for Android (LineageOS 24.0) & Windows 11 ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | Working | All 8 cores, silent `v38 RELEASE` UEFI (`Mu-Silicium` `a8ca635` / DSDT `v36`) with Silicium BGRT logo, **26H2 (`10.0.26100.10248`) + 22H2 KEP**, & `UfsGuardDxe` (`fPowerOnWPEn=1`) |
| **Display & GPU** | Working | Open-source **[Akatsuki](https://github.com/frost-1256/akatsuki)** (`v20.0.2.211` + FL 12.0 UMDs, verified on **22H2 & 26H2**): 60/90/120 Hz DWM, **D3D11 + native inbox D3D12 Feature Level 12.0**, OS-wide Vulkan 1.3 ICD/WSI + Sparse VMA + HW PRR + Turnip zombie BO queue, `vkd3d-proton v3.2`, dynamic SoC/panel profiles, brightness, OLED sleep/wake, delayed PoFx F1 deep standby (`W-7b-2`), and CB0 auto-recovery (`W-5a`) |
| **QUPv3 Buses** | Working | Independent OSS **[spacewar-qup](https://github.com/frost-1256/spacewar-qup)** (`EpiI2c` / `EpiI2cSpb` / `EpiUart` / `EpiGpi` / `EpiSpi`): replaces & removes stock `qci2c`, `qcuart`, `qcgpi`, `qcspi` (all idle in D3) |
| **Touch** | Working | **[spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)** (`v24.0.0.8`): 10-point multi-touch over hardware `EpiSpi` + IRQ, sleep/wake, DT2W + proximity pocket guard |
| **Audio & VoLTE** | Working | Independent OSS **[spacewar-audio](https://github.com/frost-1256/spacewar-audio)** (`v1.3.0.6`): stereo speakers (`EpiI2c`), top-earpiece (`0x34`) Receiver fix, dual internal mic (`AMIC3`/`AMIC5`) full-duplex, and CVD 2.4 Q6Voice VoLTE audio |
| **Glyph LEDs** | Working | Independent OSS **[spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)** (`v1.0.0.5`): 15-zone `LampArray` (Dynamic Lighting) over hardware `EpiI2c` |
| **Sensors, GNSS & NFC** | Working | Independent OSS **[spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)** (6 WinRT sensors + 360° auto-rotation), **[spacewar-gnss](https://github.com/frost-1256/spacewar-gnss)** (`EpiGnss v1.0.0.3`: 20–22 SVs, 4.3 s warm TTFF), & **[spacewar-nfc](https://github.com/frost-1256/spacewar-nfc)** (`EpiNfc v1.0.0.2`: `NfcCx0102` Proximity + PC/SC `Microsoft IFD 0`, NFC-A ISO-DEP & NFC-F FeliCa live-verified) |
| **Haptics** | Working | Independent OSS **[spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)**: PM8350B 170 Hz LRA (touch/key feedback, music kick sync) |
| **Battery, Qi, USB-C & Wi-Fi/BT** | Working | Independent OSS **[spacewar-port](https://github.com/frost-1256/spacewar-port)** (`EpiPmicGlink` + `EpiPort v1.0.0.8`): 27ch TSENS temps, Qi wireless RX (`9 V`), 5 W Battery Share (with flash boost interlock), live VBUS/IBUS, mA limit, 80% limit, bypass charging, automatic USB-C OTG; Wi-Fi (`sarv2-allow` + Nothing stock `wpss.mbn` `WlanFWVer=00228`), Bluetooth, physical buttons |
| **UFS 3-Layer Guard** | Working | OS `DisableDeleteNotify=1` + Boot-Start KMDF **[spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)** (`EpiUfsGuard.sys` blocking UNMAP & LUN 1–5 writes) + UEFI `UfsGuardDxe` (`fPowerOnWPEn=1`), `PreventDeviceEncryption=1`, WinRE off |
| **Cameras & Flash** | Working | Independent OSS **[spacewar-camera](https://github.com/frost-1256/spacewar-camera)** (`EpiFlash v1.0.0.3` + `EpiCamAvs v1.0.0.9` + `EpiCam v1.0.1.0`): native Windows 11 3-camera AVStream (50 MP w/ QSC / 16 MP / 4K 30fps / 1080p 60fps / 120fps profiles), 3-pass AF (still-photo green tint & shutter blur cured), PM8350C Flash & Torch |
| **Fingerprint (Windows Hello)** | Working | Independent OSS **[spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint)** (`SpacewarFpWbdi v1.0.0.4` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe`): native Goodix GW9578 UDFPS with 20/20 Settings enrollment, UAC, zero-swipe Lock Screen unlock, scoped QUP1 standby lease, and Android dual-boot isolation |
| **Cellular Modem, Phone & SMS** | Working | Independent OSS **[spacewar-modem](https://github.com/frost-1256/spacewar-modem)** + **[spacewar-phone](https://github.com/frost-1256/spacewar-phone)** + **[spacewar-messages](https://github.com/frost-1256/spacewar-messages)** (**Stage 3D + DSDV live-verified**): `EpiRmtfsMem` + CoW `epirmtfs` (zero UFS LUN 5 writes) + `EpiIpa v1.0.0.14` (active-mode GSI/PoFx idle collapse) + `EpiMbb v1.0.0.28` + `epiimsd` (Dual-SIM Dual-VoLTE + Dual-SIM SMSoIP + auto `EpiAudioVoice`) + standalone WinUI 3 `SpacewarPhone` & `SpacewarMessages` |
| **Control Center & Toolbox** | Working | **[spacewar-manager](https://github.com/frost-1256/spacewar-manager)** (`v1.0.0.12`, 7-tab Nothing OS UI + Dual-SIM switcher, UFS 3-layer Guard & Diagnostics, standby AudioHub pause) & **[woa-toolbox](https://github.com/frost-1256/woa-toolbox)** (Rust + egui PC diagnostics, repair, GPU switcher, UEFI & GPT recovery) |
| **Hexagon CDSP / NPU** | Working | Independent OSS **[spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)** (`EpiCdsp v1.0.0.9` + **`EpiNpu v1.0.0.1` MCDM** w/ `NpuCancelCommand` preemption + `libcdsprpc.dll` + `epiqnnprobe.exe`): Stage 1 FastRPC (Root/Signed/Unsigned PD, real HVX 3.12 GB/s & HMX AI conv) + Stage 2 MCDM (`ComputeAccelerator` *Neural processors*, DXCore NPU, live Windows 11 Task Manager **NPU** graph) + **Stage 3A QNN HTP v68 FastRPC ABI** (27/27 exports, automatic fail-open `EpiNpu` Node-0 utilization tracking) |
| **Venus Video Codec (VPU)** | Working | Independent OSS **[spacewar-venus](https://github.com/frost-1256/spacewar-venus)** (`EpiVenus v1.0.0.18` ABI v5 + `epivenusctl.exe` + `EpiVenusMft.dll` D3D11-aware Async MFT) + **[Akatsuki](https://github.com/frost-1256/akatsuki)** D3D11VA (`DXGI_FORMAT_NV12`, `ID3D11VideoProcessor`, SoC-agnostic `ID3D11VideoDevice` VP9, H.264 & **HEVC Main**): 100% bit-exact H.264/HEVC/VP9 decode (1080p60 64.3 fps H.264 / 85.4 fps HEVC), **live Chrome 4K HW decode**, **4-session concurrent VPU decode**, and **H.264 & HEVC HW video encode** (`CB14 CP_NP` + `MP_ASSIGN` ARP, 32.2/32.4 fps @ OPP 0) |
| **Not working** | — | S4 Hibernate (keep OFF); USB-C analog headset, CDSP DirectML UMD (Stage 3B), OSS GPIO/Batt/Thermal/BT/UCSI (PC-built & test-signed, hardware validation pending) |

## Documentation

| Document | Contents |
|---|---|
| [STATUS.md](STATUS.md) | Detailed subsystem status and operational baseline |
| [docs/install.md](docs/install.md) | Installation, signing, and first boot |
| [docs/uboot-multiboot.md](docs/uboot-multiboot.md) | Standalone U-Boot dual-boot setup and recovery |
| [docs/subsystems.md](docs/subsystems.md) | Per-subsystem technical notes |
| [docs/specs/README.md](docs/specs/README.md) | **SM7325 / `spacewar` hardware & protocol specifications** (master maps + 7 deep-dive specs + planned specs) |
| [docs/known-issues.md](docs/known-issues.md) | Active issues, safety caveats, past crash root causes, and recovery |
| [docs/oss-roadmap.md](docs/oss-roadmap.md) | Long-term open-source driver roadmap |
| [docs/display-investigation.md](docs/display-investigation.md) | Historical `qcdxkm7325` display investigation archive |
| [patches/README.md](patches/README.md) | Binary patch specs and applicator |
| [tools/README.md](tools/README.md) | Reinstall kit (`spacewar-kit/`), helper scripts, and `DscProbe` |
| [AGENTS.md](AGENTS.md) | Contributor & AI agent rules |

## Companion Repositories

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium) — UEFI firmware fork
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI) — ACPI / DSDT board tables
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki) — Open-source Adreno 642L display & WDDM GPU driver (D3D11/D3D12 FL 12.0 + Vulkan 1.3)
- [frost-1256/spacewar-qup](https://github.com/frost-1256/spacewar-qup) — Independent OSS QUPv3 GENI bus drivers (`EpiI2c`, `EpiI2cSpb`, `EpiUart`, `EpiGpi`, `EpiSpi`)
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) — FocalTech FT3680 touch driver
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio) — Independent OSS audio driver (speakers + mic)
- [frost-1256/spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) — Independent OSS Glyph LED driver (`LampArray`) & `EpiGlyphStudio`
- [frost-1256/spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — Independent OSS FastRPC (`EpiSensorRpc`) & UMDF (`EpiSensors`) sensor stack
- [frost-1256/spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) — Independent OSS UMDF 2.31 GNSS/GPS driver (`EpiGnss`, QMI `LOC` → Windows Location `lfsvc`)
- [frost-1256/spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) — Independent OSS UMDF 2.31 `NfcCx` NCI 2.0 NFC driver (`EpiNfc`, Proximity & PC/SC Smart Card)
- [frost-1256/spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp) — Independent OSS Hexagon 770 CDSP FastRPC (`EpiCdsp`), MCDM WDDM 2.6 NPU miniport (`EpiNpu`), `libcdsprpc.dll`, & CLIs
- [frost-1256/spacewar-venus](https://github.com/frost-1256/spacewar-venus) — Independent OSS Qualcomm SM7325 Venus VPU (`IRIS2_1`) hardware video decode driver (`EpiVenus`) & Windows Media Foundation Async MFT (`EpiVenusMft`)
- [frost-1256/spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) — Independent OSS PM8350B LRA haptics driver & `EpiHapticsStudio`
- [frost-1256/spacewar-port](https://github.com/frost-1256/spacewar-port) — Independent OSS PMIC GLINK, USB-C PD/OTG, Qi/reverse wireless, charge limit & bypass driver
- [frost-1256/spacewar-camera](https://github.com/frost-1256/spacewar-camera) — Independent OSS 3-camera AVStream (`EpiCamAvs` / `EpiCam`) & PM8350C Flash/Torch (`EpiFlash`) drivers
- [frost-1256/spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) — Independent OSS Windows Hello Goodix GW9578 UDFPS stack (`SpacewarFpWbdi`, `SpacewarEngineAdapter`, `SpacewarFodOverlay`)
- [frost-1256/spacewar-modem](https://github.com/frost-1256/spacewar-modem) — Independent OSS SM7325 cellular modem stack (`EpiRmtfsMem`, CoW `epirmtfs`, `EpiIpa`, `epiipaqmi`, `EpiMbb`, `epiimsd`)
- [frost-1256/spacewar-phone](https://github.com/frost-1256/spacewar-phone) — Standalone WinUI 3 ARM64 VoLTE Phone app (`SpacewarPhone`)
- [frost-1256/spacewar-messages](https://github.com/frost-1256/spacewar-messages) — Standalone WinUI 3 ARM64 Dual-SIM SMS app (`SpacewarMessages`)
- [frost-1256/spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) — Boot-Start KMDF UFS LUN 1–5 write & UNMAP guard (`EpiUfsGuard`)
- [frost-1256/spacewar-manager](https://github.com/frost-1256/spacewar-manager) — Unified Windows 11 ARM64 control center & diagnostics suite (`Spacewar Manager`)
- [frost-1256/woa-toolbox](https://github.com/frost-1256/woa-toolbox) — PC-side Rust + egui diagnostics, repair, GPU switcher, UEFI & GPT recovery toolbox
- [frost-1256/spacewar-glyph-android](https://github.com/frost-1256/spacewar-glyph-android) — Android (LineageOS 24.0 + KernelSU) ARM64 port of `EpiGlyphStudio`

## Scope & Safety

- **Included:** documentation, patch specs ([patches.json](patches/patches.json)), patch applicator, `DscProbe` source, and scripts.
- **Excluded:** Qualcomm binaries, firmware blobs, Windows images, logs, dumps, certificates, private keys, and personal identifiers.
- **Warning:** Experimental port requiring an unlocked bootloader. Back up your device before repartitioning, keep legacy `qcdxkm7325` and `AMSS` (`QCOM0A1C`) boot-disabled (`ConfigFlags=1`), and never write to raw UFS LUN 5 EFS partitions (see [docs/known-issues.md](docs/known-issues.md)).
