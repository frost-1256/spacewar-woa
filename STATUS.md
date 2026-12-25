English | [日本語](STATUS.ja.md)


# Device status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-25**, Nothing Phone (1) A063 / SM7325, with Mu-Silicium (`test/v34b-akat-irm-fix`), Silicium-ACPI (`v34-akat`), and Akatsuki (`Epinephrine v150`) linked in [README](README.md). “Works” records demonstrated functionality on the current device; it does not assert sleep/resume, endurance, certification or compatibility with arbitrary driver builds.

## Working baseline

| Function | Evidence / required mechanism | Boundary |
|---|---|---|
| Windows boot (8 cores stable) | `fastboot boot Mu-spacewar.img` (`test/v34b-akat-irm-fix` `200bed8`) with **BugCheck 0x101 root-caused & cured** across all 8 cores (2.34 GiB GPU paging + Lock2 stress with 0 freezes) | UEFI is not flashed; standalone A/B dual boot is not implemented |
| Display / GPU (Akatsuki Epinephrine) | Clean-room OSS driver [Akatsuki](https://github.com/frost-1256/akatsuki) v150 binds to `ACPI\AKAT0001`: clean built-in display, VSync, brightness, W-3c GPU paging, W-4b zero-copy MDP flip, and W-5a user-mode PM4 IB1 execution proven | General 3D apps (W-5b UMD / W-6 Turnip) in progress; default boot is safe display-only mode |
| Touch | FT3680 driver restores observed GPIO52–55 mux/OE changes before communication under BusMutex | Writer of the remap is unknown; long-duration and sleep/resume coverage is incomplete |
| Wi-Fi | `sarv2-allow` patch + `fwVersion=00816` + DSDT v32+ (WPSS `_DEP`=SSDD) + PILC/WPSS/QcTrEE config (automated via `tools/spacewar-kit/`) | Uses Nothing firmware; patch is tied to the recorded original hash |
| Bluetooth | Start, discovery, pairing and headset audio demonstrated with DSDT v21 Serial Bus RevisionID 2→1 fix | Bluetooth audio success does not imply internal speaker/microphone support |
| USB gadget | Windows/ESP storage exposed to a PC for offline servicing | Separate from USB host and USB Power Delivery |
| Charging | Charging demonstrated | Windows battery capacity/percentage reporting remains absent |
| Physical buttons | Working in baseline | No claim that every application maps every key |
| UFS storage | Windows installed and booted from internal storage | Partitioning still changes device data |

The old touch-rescan “power rail collapse” explanation was superseded by measured pin remapping and the integrated self-restore fix. Wi-Fi and touch coexist; manual startup of the older TrEE dependency chain is no longer needed in the demonstrated baseline. See [subsystems](docs/subsystems.md).

## In progress

| Area | Established | Still open / operating policy |
|---|---|---|
| Display / GPU (Akatsuki W-5b/W-6) | v150 proven through W-5a (user-mode PM4 IB1 execution, 16/16 IBs, 0 errors) | Next: W-5b D3D11 UMD GPU path -> W-6 Turnip + ir3 shaders; legacy `qcdxkm7325` DSC noise record preserved in `display-investigation.md` |
| Platform reliability (0x101) | **PROVEN & CURED (2026-12-25):** UEFI `ErrataPatchesLib/ShellCode.h` `w21` clobber (`DAIF.I` leak) fixed via `x11/x12/w13` rename; 0x101 eliminated on both 4-core and 8-core real silicon | Requires `test/v34b-akat-irm-fix` (`200bed8`); older UEFI images still reproduce 0x101 |

The complete [display investigation](docs/display-investigation.md) includes the live register comparison, closed hypotheses, newest FIFO observation and the escalation ladder. The [known issues](docs/known-issues.md) explain the two different crash families and recovery.

## Not working

| Function | Known state / explanation |
|---|---|
| Battery gauge | Chain starts but Windows reports no battery; downstream data path unresolved |
| Internal audio / microphone | Unavailable; ADSP runtime start alone does not establish audio routing or codecs |
| Cellular modem | Unavailable; no established root cause in the supplied record |
| GNSS | Unavailable; no established root cause |
| NFC | Unavailable; no established root cause |
| Cameras | Unavailable; no established root cause |
| Sensors | Unavailable; ADSP sensor-domain configuration is not proof of sensor functionality |
| Fingerprint | Unavailable; no established root cause |
| USB host / PD negotiation | URS0 does not enumerate; leading hypothesis is `_DEP` on the UCSI device whose driver installation failed |

The USB dependency explanation is a hypothesis, rather than a confirmed firmware or hardware defect. Do not substitute guessed fixes for the missing evidence.

## Operational baseline

Keep kernel debugging off unless a debugger is deliberately attached. Keep GPU and ADSP disabled for boot. Enable GPU only for short, quiet, manual experiments; disable promptly to limit heat and exposure to 0x101. **Check ConfigFlags=1 after each enable and before reboot; repair offline after a crash if necessary.** Runtime enable changes persistent state, including when a helper script never reaches its final log message.

The same platform freeze has occasionally appeared during heavy early-boot work with GPU disabled. A GPU-disabled boot is a mitigation, not a guarantee, and a missing dump does not prove that no freeze occurred.
