English | [日本語](README.ja.md)


# Windows 11 on Nothing Phone (1) — spacewar

Public documentation of Windows 11 ARM64 **22H2** on Nothing Phone (1), model **A063**, codename **spacewar**, Snapdragon 778G / **SM7325**, using the author's Project Silicium forks.

**Status, 2026-12-25:** Windows 11 ARM64 22H2 runs stably on **all 8 cores** with UEFI loaded through `fastboot boot` from `frost-1256/Mu-Silicium` branch **`test/v34b-akat-irm-fix`** (`200bed8`). The chronic inter-processor rendezvous freeze (**BugCheck 0x101**) has been **root-caused and cured** (UEFI GICv3 IRM stub in `ErrataPatchesLib/ShellCode.h` clobbered callee-saved `w21`, leaking `DAIF.I`; `numproc=4` is no longer needed). For display and GPU, the clean-room open-source WDDM 2.3 driver **[Akatsuki / Epinephrine](https://github.com/frost-1256/akatsuki)** (v150) replaces noisy `qcdxkm7325` with clean built-in panel display, VSync, brightness, W-3c GPU paging, W-4b zero-copy MDP flip, and W-5a protected user-mode PM4 IB1 execution. Touch, normal-speed Wi-Fi, Bluetooth, USB gadget mode, charging, buttons, and UFS storage all work. Use **[tools/spacewar-kit/](tools/spacewar-kit/README.md)** to back up, apply, and verify (22 checks) every reinstall-critical Wi-Fi/registry setting. Audio, battery reporting, and several other phone functions remain unavailable.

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

Every document has a full Japanese counterpart, linked at its top. Evidence labels in the investigation distinguish **PROVEN**, **EXCLUDED**, **INFERENCE**, **OPEN** and **PLANNED**; a successful driver start does not certify correct pixels or a stable platform.

## Repository boundaries

Included: documentation, machine-readable binary patch specifications, a hash-checking patch applicator, DscProbe source and build helpers, and small phone-side scripts.

Excluded: original or patched Qualcomm driver binaries, firmware bundles, Windows images, generated probe output, signing certificates and private keys. Obtain the driver pack and operating system separately; build and sign your own outputs. Patch applicability is defined by the pristine hashes in [patches.json](patches/patches.json), rather than a filename or the general label “SM7325 pack”. Keep build outputs, logs and backups outside this repository; the existing ignore protections remain in place.

## Related projects and responsibility split

- [frost-1256/Mu-Silicium](https://github.com/frost-1256/Mu-Silicium): UEFI firmware fork used for this phone. Current baseline is **`test/v34b-akat-irm-fix`** (`200bed8`: BugCheck 0x101 root-cause fix + DSDT v34-akat).
- [frost-1256/Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI): ACPI board description, including Bluetooth Serial Bus revision fix (v21), WPSS→SSDD `_DEP` (v32), and Akatsuki `AKAT0001` + hidden `MMU1/IMM1` (v34-akat).
- [frost-1256/spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680): FocalTech FT3680 touch driver with GPIO mux self-restore.
- [frost-1256/akatsuki](https://github.com/frost-1256/akatsuki): Open-source Windows Adreno 642L display & WDDM 2.3 GPU driver (**Epinephrine**), replacing proprietary `qcdxkm7325` from clean built-in display through W-5a user-mode PM4 IB1 execution.

ACPI fixes, the separate touch driver and driver-pack binary patches are different layers; applying the patch JSON alone does not reproduce the full board configuration.

## Experimental-device warning

Back up device data and the partition layout before repartitioning. This is an experimental port requiring an unlocked bootloader and a known recovery route; freezes may require fastboot or EDL recovery and can leave no dump. Loading UEFI into RAM does not make earlier partition changes reversible. The installation guide preserves the current `fastboot boot` model and does not instruct flashing UEFI or erasing Android boot metadata.

After **every GPU enable**, disable the device and verify **ConfigFlags=1 before reboot**. A crash can interrupt cleanup and leave ConfigFlags=0 persistently, making the next boot start the GPU again. See the [recovery procedure](docs/known-issues.md).

## Longer-term ideas — not started

Standalone Android/Windows dual boot through A/B slots, support for later Windows major versions after 22H2 stabilizes, and a clean-room open-source reimplementation of Qualcomm drivers are future ideas. None is a supported installation route or a promised deliverable.
