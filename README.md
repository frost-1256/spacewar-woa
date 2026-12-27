English | [日本語](README.ja.md)


# Windows 11 on Nothing Phone (1) — spacewar

Public documentation of Windows 11 ARM64 **22H2** on Nothing Phone (1), model **A063**, codename **spacewar**, Snapdragon 778G / **SM7325**, using the author's Project Silicium forks.

**Status, 2026-12-27:** Windows 11 ARM64 22H2 runs stably on **all 8 cores** with UEFI (`frost-1256/Mu-Silicium` **`main`**, includes IRM fix `200bed8` + DSDT `v36`), chainloaded either via `fastboot boot` or directly from the **standalone flashed Das U-Boot multiboot menu** ([docs/uboot-multiboot.md](docs/uboot-multiboot.md), 2.5 s auto-boot Android + Windows 11 / Recovery / Fastboot / USB Serial). The chronic inter-processor rendezvous freeze (**BugCheck 0x101**) has been **root-caused and cured** (UEFI GICv3 IRM stub in `ErrataPatchesLib/ShellCode.h` clobbered callee-saved `w21`, leaking `DAIF.I`; `numproc=4` is no longer needed). For display and GPU, the 100% open-source WDDM 2.2 driver **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)** (`v20.0.2.192`, `Epinephrine Adreno 642L`) + **`epiumd_vk.dll` (`dxbc-spirv`)** + **Mesa Turnip Vulkan 1.3** replaces noisy `qcdxkm7325`, achieving **OS-wide 60 Hz full-GPU DWM composition** (`VkApps=*`, Edge/UWP/Terminal, 0 tearing, `0x119`/`0x133` cured), **dynamic GMU DVFS (315↔550 MHz)**, **W-5 hardware GPU IRQ wake** (99.3% frames < 12 ms), **3-slot async UMD pipelining**, **live warm GPU restart & TDR recovery (`W-7a`)**, **offscreen diagnostics** (~1.72 s warm restart, zero visible flicker), **OS brightness control**, **`W-7b-1` true 0-nit OLED screen-off / Power-button sleep & instant wake** (paired with **`spacewar-ft3680 v24.0.0.4`** display-state touch sleep and ~225 ms wake over native 6 MHz SPB + `GpioInt`), **2 GB GPU aperture** (512 MB single BO & 1152 MB simultaneous GPU stress verified), and **`epid3dtest` 38/38 FULL PASS** (`stream_output` fixed). **Internal stereo speakers now work via a 100% from-scratch open-source Windows PortCls WaveRT driver (`spacewar-audio` / `TFA9873 Audio` `v1.0.0.4`)**, replacing Qualcomm's incompatible GPR `qcadcm7325` stack with direct GLINK → Q6APR (`Q6Core`/`Q6AFE`/`Q6ASM`/`Q6ADM`) → `PRIMARY_MI2S_RX` SD1 → dual NXP/Goodix **TFA9873** stereo output (48 kHz 16/32-bit PCM, Windows volume/mute, 3-stage pure-integer dynamic speaker protection DSP at 5.6 us/period, zero DSDT edits required via `ROOT\EPIAUDIO`). **Battery percentage & charging status also report automatically from cold boot** (DSDT `v35+` `ADSP._DEP` cures the ADSP boot `0x0A` race, paired with reassembled Nothing stock `spacewar_adsp.mbn` + `battmgr.jsn` + `{PIL_TZ, GLINK}` interfaces). Touch, internal stereo speakers, brightness, OLED sleep/wake, normal-speed Wi-Fi, Bluetooth, USB gadget mode, charging, battery gauge, buttons, and UFS storage all work. Use **[tools/spacewar-kit/](tools/spacewar-kit/README.md)** to back up, apply, and verify (22 checks) every reinstall-critical Wi-Fi/registry setting. Deep MDSS GDSC power-collapse (`W-7b-2`), internal microphones, modem, and several other phone functions remain unavailable.

## Read in this order

| Document | Purpose |
|---|---|
| [AGENTS.md](AGENTS.md) | For AI agents: ground truth, closed lines, open questions, invariants and safety rules |
| [STATUS.md](STATUS.md) | Complete subsystem inventory and limits of the working baseline |
| [docs/install.md](docs/install.md) | Prerequisites, image deployment, signing, patch order and safe first boot |
| [docs/known-issues.md](docs/known-issues.md) | Freeze mechanism, persistent ConfigFlags trap, ADSP ordering and recovery |
| [docs/display-investigation.md](docs/display-investigation.md) | Evidence, register comparisons, exclusions and planned experiments |
| [docs/subsystems.md](docs/subsystems.md) | Touch, Wi-Fi, Bluetooth, ADSP, battery and USB details |
| [patches/README.md](patches/README.md) | Verified patch tables, cumulative variants and package changes |
| [tools/README.md](tools/README.md) | **Reinstall automation & preflight kit (`spacewar-kit/`)** and phone helpers |
| [tools/dscprobe/README.md](tools/dscprobe/README.md) | Source-only read-only display probe, build and capture procedure |
| [docs/uboot-multiboot.md](docs/uboot-multiboot.md) | **VERIFIED:** Standalone multiboot via full U-Boot port (Android / Windows 11 / Recovery / USB live-boot) |
| [docs/oss-roadmap.md](docs/oss-roadmap.md) | **ROADMAP:** Full Akatsuki-style independent open-source Windows driver replacement plan across all SM7325 subsystems |

Every document has a full Japanese counterpart, linked at its top. Evidence labels in the investigation distinguish **PROVEN**, **EXCLUDED**, **INFERENCE**, **OPEN** and **PLANNED**; a successful driver start does not certify correct pixels or a stable platform.

## Repository boundaries

Included: documentation, machine-readable binary patch specifications, a hash-checking patch applicator, DscProbe source and build helpers, and small phone-side scripts.

Excluded: original or patched Qualcomm driver binaries, firmware bundles, Windows images, generated probe output, signing certificates and private keys. Obtain the driver pack and operating system separately; build and sign your own outputs. Patch applicability is defined by the pristine hashes in [patches.json](patches/patches.json), rather than a filename or the general label “SM7325 pack”. Keep build outputs, logs and backups outside this repository; the existing ignore protections remain in place.

## Related projects and responsibility split

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium): UEFI firmware fork used for this phone. Current baseline is **`main`** (includes BugCheck 0x101 IRM fix `200bed8` + DSDT `v36`).
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI): ACPI board description on **`main`** (`v36`: Bluetooth Serial Bus revision fix v21, WPSS→SSDD `_DEP` v32, Akatsuki `AKAT0001` + hidden `MMU1` v34b, ADSP `_DEP` v35, legacy `TSCP` / bit-bang GPIO cleanup v36).
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680): FocalTech FT3680 touch driver using native **6 MHz QUPv3 hardware SPB SPI (`IOCTL_SPB_FULL_DUPLEX` on `\_SB.SP14`)** and native **hardware `GpioInt` IRQ (GPIO81)** (bit-bang retained only as fallback).
- [frost-1256/spacewar-audio](https://github.com/frost-1256/spacewar-audio) (**TFA9873 Audio**): 100% from-scratch open-source Windows ARM64 **PortCls WaveRT** audio driver (`EpiAudio.sys` `v1.0.0.4`) implementing GLINK (`apr_audio_svc`) → Q6APR (`Q6Core`/`Q6AFE`/`Q6ASM`/`Q6ADM`) → `PRIMARY_MI2S_RX` SD1 → dual NXP/Goodix **TFA9873** stereo speakers (48 kHz 16/32-bit PCM, Windows volume/mute, lazy amp power-down, 3-stage pure-integer dynamic speaker protection DSP).
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki): 100% open-source Windows ARM64 Adreno 642L display & WDDM 2.2 GPU driver (**Epinephrine** + `epiumd_vk` + Mesa Turnip backend), replacing proprietary `qcdxkm7325` with 60 Hz full-GPU DWM composition, Direct3D 11, and Vulkan 1.3. See its consolidated [docs/ROADMAP.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ROADMAP.md) and [docs/ARCHITECTURE.md](https://github.com/frost-1256/akatsuki/blob/main/docs/ARCHITECTURE.md).

ACPI fixes, the separate touch driver and driver-pack binary patches are different layers; applying the patch JSON alone does not reproduce the full board configuration.

## Experimental-device warning

Back up device data and the partition layout before repartitioning. This is an experimental port requiring an unlocked bootloader and a known recovery route; freezes may require fastboot or EDL recovery and can leave no dump. Loading UEFI into RAM does not make earlier partition changes reversible. The installation guide preserves the current `fastboot boot` model and does not instruct flashing UEFI or erasing Android boot metadata.

Keep proprietary **`VEN_QCOM&DEV_0A36` (`qcdxkm7325`)** disabled (`ConfigFlags=1`) at boot; if you ever re-enable the legacy proprietary GPU for historical experiments, disable it and verify `ConfigFlags=1` before rebooting (see [recovery procedure](docs/known-issues.md)). The active open-source **Akatsuki / Epinephrine** driver binds separately to `ACPI\AKAT0001` with its own 2-strike automatic fallback to display-only mode.

## Longer-term vision — Akatsuki-style independent open-source stacks (`PLANNED`)

Beyond the active Akatsuki Phase 4–5 GPU work (`W-7b-2` deep sleep, FL 11_1 + Sparse VMA, Vulkan WSI/ICD + `vkd3d-proton`, and native WDDM D3D12 UMD) and USB live-boot of postmarketOS / mainline Linux, the long-term research ambition is to rewrite **as many proprietary Qualcomm Windows drivers as possible** as independent 100% open-source drivers (full dependency-ordered blueprint: **[docs/oss-roadmap.md](docs/oss-roadmap.md)**):

- **Cellular modem + IMS / VoLTE (`PLANNED`)**: full independent open-source stack (GLINK/QRTR/QMI/IPA/MBIM + IMS/VoLTE) on Windows ARM64 instead of depending on opaque Qualcomm modem blobs.
- **Other high-difficulty proprietary stacks (`PLANNED`)**: open-source Windows replacements for **internal microphones / WCD938x SoundWire & USB-C headset** (extending `spacewar-audio`), **PMIC Glink battery gauge & USB-PD / UCSI**, **SLPI/ADSP sensors**, **camera pipeline**, **GNSS**, and **NFC**.
- **Out of scope / infeasible**: **Fingerprint** (optical sensor & TrustZone/TEE biometric key boundary cannot be replicated on Windows).
- **Platform tooling (`PLANNED`)**: adb-like Windows ARM64 developer workflow (OpenSSH `sshd` + USB RNDIS/NCM single-cable link) and later Windows major versions after 22H2 stabilizes.

None of the `PLANNED` items above is a supported installation route or a promised deliverable.
