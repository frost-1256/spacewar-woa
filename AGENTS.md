English | [日本語](AGENTS.ja.md)

# AGENTS.md — working on spacewar-woa

Contributor and AI agent rules for this repository. For the companion repository index and current subsystem inventory, see [README.md](README.md) and [STATUS.md](STATUS.md); for active issues, safety caveats, and crash recovery, see [docs/known-issues.md](docs/known-issues.md).

## Scope & Exclusions

- **Included:** documentation, hash-verified binary patch specs ([patches/patches.json](patches/patches.json)), patch applicator, `DscProbe` source, and operational scripts for **Windows 11 ARM64 (22H2 `22621.4317` & 26H2 `26300.10253`)** on **Nothing Phone (1)** (`A063` / `spacewar` / `SM7325`).
- **Excluded:** driver binaries, firmware blobs, Windows images, certificates, private keys, logs, crash dumps, and personal or device identifiers. All UEFI, ACPI, driver, and app sources live in the companion repositories linked in [README.md](README.md).

## Key Baseline Invariants (2027-01-02)

- **Boot & UEFI:** Standalone Das U-Boot (`boot_<slot>`) dual-boots Android (LineageOS 24.0) and Windows 11 22H2 & 26H2 via `Mu-Silicium v38 RELEASE` (8 cores, 22H2/26H2 KEP, BGRT, `UfsGuardDxe` `fPowerOnWPEn=1`) + DSDT `v36`. Keep `u-boot-spacewar.img` `os_version` matched to the installed Android `boot.img` (`0x220001AA` for `17.0.0 / 2026-10`).
- **Display & GPU:** Active graphics driver is open-source **Akatsuki / Epinephrine** (`ACPI\AKAT0001`, `v20.0.2.211`). Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot — never claim it works.
- **Excluded / Disabled Stock Components:** Stock QUPv3 drivers (`qci2c`, `qcuart`, `qcgpi`, `qcspi`) are replaced by `spacewar-qup` (keep `qci2c7325` absent or `Start=4`). Keep `qcadcm7325` unloaded, `HalExtQCWdogTimer` (`VEN_QCOM&DEV_100B`) excluded, and `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot.
- **Wi-Fi Firmware:** Pair `sarv2-allow` with Nothing Phone (1) OEM-signed `wpss.mbn` (`WlanFWVer=00228`); never mix generic Kodiak `00816` firmware blobs.

## Evidence Labels

Keep the five labels exact: **PROVEN**, **EXCLUDED**, **INFERENCE**, **OPEN**, **PLANNED** (plus **STATIC** in `docs/specs/`).

- Do not promote hypotheses (e.g., `URS0` `_DEP`) to **PROVEN**.
- Separate evidence levels (driver start ≠ mode-set ≠ register match ≠ verified output).
- Read-only snapshots are not wire traces; cite OS build and date with measurements.

## Closed Investigations (Do Not Re-Open)

- Legacy `qcdxkm7325` display-noise register audit is complete and closed ([docs/display-investigation.md](docs/display-investigation.md)).
- Past `0x101` (UEFI GICv3 IRM stub) and ADSP/WPSS `0x0A` (DSDT `_DEP`) crashes are resolved ([docs/known-issues.md](docs/known-issues.md)).

## Safety & Privacy Rules

- Never hand-edit `patches/patches.json` or patch tables from prose; re-diff real binaries and verify with `apply_patches.py`.
- Never mix **file offsets**, **RVAs**, and **physical MMIO addresses**.
- Never commit binaries, certs, keys, images, logs, dumps, or private data (IPs, hostnames, serials, IMEI/ICCID/IMSI/MSISDN, personal APNs/paths, or accounts).
- Keep English and Japanese documents synchronized in content, top language switcher, and snapshot date.
- **Modem / EFS safety:** Never write directly to raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc` — CoW only).
- **Power / MMIO safety:** Keep Hibernate OFF (`HibernateEnabled=0`, critical battery = Shutdown), never run Battery Share simultaneously with USB-PD charging or rear Flash, and never write MMIO to unclocked blocks or `GCC` `VOTE2` (`0x00152008`).
- **Driver servicing:** Replace active `Epinephrine` DriverStore files only offline via USB gadget (never run live `devcon update` on an active display driver); keep kernel debugging OFF (`bcdedit /debug off`) during normal operation.
