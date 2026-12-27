English | [日本語](AGENTS.ja.md)

# AGENTS.md — working on spacewar-woa

Short reference for contributors and AI agents working on this repository. See [STATUS.md](STATUS.md) for current capabilities and [docs/known-issues.md](docs/known-issues.md) for past crash root causes.

## Scope

Documentation, hash-verified binary patch specs (`patches/patches.json`), patch applicator, `DscProbe` source, and phone scripts for **Windows 11 ARM64 (22H2)** on **Nothing Phone (1)** (`spacewar` / `SM7325`).

Contains **no** driver binaries, firmware blobs, certificates/keys, logs, dumps, or Windows images. Code for other layers lives in `frost-1256/{Mu-Silicium,Silicium-ACPI,akatsuki,spacewar-audio,spacewar-ft3680}`.

## Active Baseline (2026-12-27)

- **Boot:** Standalone Das U-Boot (`boot_<slot>`) boots Android (LineageOS 24.0) and Windows 11 (8 cores, `Mu-Silicium` `v36 RELEASE` BGRT + DSDT `v36`). Keep `u-boot-spacewar.img` `os_version` matched to installed Android `boot.img` (`0x220001AA` for `17.0.0 / 2026-10`).
- **Display / GPU:** Open-source **Akatsuki / Epinephrine** (`ACPI\AKAT0001`, 60/90/120 Hz). Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot — never claim it works.
- **Peripherals:** Hardware SPI+IRQ touch (`spacewar-ft3680`), independent OSS speakers + `AMIC5` mic (`spacewar-audio`), cold-boot ADSP battery (`DSDT v35+`), Wi-Fi, Bluetooth. Keep `qci2c7325` disabled (`Start=4`) and `qcadcm7325` unloaded.

## Evidence Rules

Keep the five labels exact: **PROVEN**, **EXCLUDED**, **INFERENCE**, **OPEN**, **PLANNED**.

- Do not upgrade hypotheses (e.g. URS0 `_DEP`) to proven facts.
- Separate evidence kinds (driver start ≠ mode-set ≠ register match ≠ valid output).
- Read-only snapshots are not wire traces; cite build and date with measurements.

## Closed Lines (Do Not Re-Open)

- Legacy `qcdxkm7325` display-noise register configuration is audited and closed (`docs/display-investigation.md`): PPS/encoder regs, `CTRL2`, packetizer constants, active DSC writes, `CMN_MAIN_CNF`, `DF_CTRL`, 1:1:1:1 topology, `CONFIG2`/`STREAM0_TOTAL`, HS timers, 1-slice-per-packet (`v25`), PCFG `DT=0x07` (`v26`/`v27`), and "Windows never reads DSI errors".
- Past `0x101` (UEFI IRM stub) and ADSP `0x0A` (DSDT `_DEP`) crashes are resolved; see `docs/known-issues.md` for reference.

## Invariants & Hardware Safety

- Never hand-edit `patches/patches.json` or patch tables from prose; re-diff real binaries and verify with `apply_patches.py`.
- Never mix **file offsets**, **RVAs**, and **physical MMIO addresses**.
- Never commit binaries, certs, keys, images, logs, dumps, or private info (IPs, hostnames, serials, accounts).
- Keep English and Japanese docs equivalent with the top language switcher and synced dates.
- If legacy `qcdxkm7325` is ever tested: sign-in screen only, short session, disable and verify `ConfigFlags=1` **before rebooting**.
- Replace DriverStore files only offline via USB gadget; keep kernel debugging OFF (`bcdedit /debug off`); do not bounce battery/PMIC-GLink devices or write MMIO to unclocked blocks.
