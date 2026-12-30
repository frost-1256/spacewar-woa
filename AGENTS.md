English | [日本語](AGENTS.ja.md)

# AGENTS.md — working on spacewar-woa

Short reference for contributors and AI agents working on this repository. See [STATUS.md](STATUS.md) for current capabilities and [docs/known-issues.md](docs/known-issues.md) for active issues, safety caveats, and crash recovery.

## Scope

Documentation, hash-verified binary patch specs (`patches/patches.json`), patch applicator, `DscProbe` source, and phone scripts for **Windows 11 ARM64 (22H2)** on **Nothing Phone (1)** (`spacewar` / `SM7325`).

Contains **no** driver binaries, firmware blobs, certificates/keys, logs, dumps, Windows images, or personal identifiers. Driver code lives in companion repositories under `frost-1256/{Mu-Silicium,Silicium-ACPI,akatsuki,spacewar-qup,spacewar-ft3680,spacewar-audio,spacewar-glyph,spacewar-sensors,spacewar-haptics,spacewar-port,spacewar-camera,spacewar-fingerprint,spacewar-modem,spacewar-manager,woa-toolbox}`.

## Active Baseline (2026-12-30)

- **Boot:** Standalone Das U-Boot (`boot_<slot>`) boots Android (LineageOS 24.0) and Windows 11 (8 cores, `Mu-Silicium` `main` / `v36 RELEASE` BGRT + DSDT `v36`). Keep `u-boot-spacewar.img` `os_version` matched to installed Android `boot.img` (`0x220001AA` for `17.0.0 / 2026-10`).
- **Display / GPU:** Open-source **Akatsuki / Epinephrine** (`ACPI\AKAT0001`, `v20.0.2.209` + D3D11/D3D12 FL 12.0 + Vulkan 1.3, 60/90/120 Hz). Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot — never claim it works.
- **Peripherals & Connectivity:** Independent OSS QUPv3 buses (`spacewar-qup`, replacing stock `qci2c`/`qcuart`/`qcgpi`/`qcspi`), hardware `EpiSpi`+IRQ touch (`spacewar-ft3680`), stereo speakers + `AMIC3`/`AMIC5` mic (`spacewar-audio`), cold-boot ADSP battery + `EpiPmicGlink`/`EpiPort` (`spacewar-port`), Glyph/Sensors/Haptics, 3-camera AVStream + flash (`spacewar-camera`), Windows Hello UDFPS (`spacewar-fingerprint`), 4G LTE dual-stack cellular modem (`spacewar-modem` Stage 1C), Wi-Fi (`sarv2-allow`), and Bluetooth. Keep `qcadcm7325` unloaded and `qci2c7325` absent/disabled (`Start=4`).

## Evidence Rules

Keep the five labels exact: **PROVEN**, **EXCLUDED**, **INFERENCE**, **OPEN**, **PLANNED** (plus **STATIC** in `docs/specs/`).

- Do not upgrade hypotheses (e.g. URS0 `_DEP`) to proven facts.
- Separate evidence kinds (driver start ≠ mode-set ≠ register match ≠ valid output).
- Read-only snapshots are not wire traces; cite build and date with measurements.

## Closed Lines (Do Not Re-Open)

- Legacy `qcdxkm7325` display-noise register configuration is audited and closed (`docs/display-investigation.md`).
- Past `0x101` (UEFI IRM stub) and ADSP/WPSS `0x0A` (DSDT `_DEP`) crashes are resolved; see `docs/known-issues.md` for reference.

## Invariants & Hardware Safety

- Never hand-edit `patches/patches.json` or patch tables from prose; re-diff real binaries and verify with `apply_patches.py`.
- Never mix **file offsets**, **RVAs**, and **physical MMIO addresses**.
- Never commit binaries, certs, keys, images, logs, dumps, or private info (IPs, hostnames, serials, IMEI/ICCID/IMSI/MSISDN, personal APNs/paths, accounts).
- Keep English and Japanese docs equivalent with the top language switcher and synced dates.
- **Modem / EFS safety:** Keep `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot during bring-up and **never** write raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc` — CoW only).
- **Power / PMIC safety:** Keep Hibernate OFF (`HibernateEnabled=0`, critical battery = Shutdown), do not run Battery Share simultaneously with USB-PD charging or rear Flash, and do not write MMIO to unclocked blocks or `GCC` `VOTE2` (`0x00152008`).
- Replace DriverStore files only offline via USB gadget (never live `devcon update` on an active `Epinephrine` driver); keep kernel debugging OFF (`bcdedit /debug off`).
