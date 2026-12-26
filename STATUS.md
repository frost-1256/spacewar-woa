English | [日本語](STATUS.ja.md)


# Device status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-26**, Nothing Phone (1) A063 / SM7325, with Mu-Silicium (`main`, includes `200bed8`), Silicium-ACPI (`main`, `v34b-akat`), and Akatsuki (`Epinephrine Adreno 642L v20.0.2.182`) linked in [README](README.md). “Works” records demonstrated functionality on the current device; it does not assert sleep/resume, endurance, certification or compatibility with arbitrary driver builds.

## Working baseline

| Function | Evidence / required mechanism | Boundary |
|---|---|---|
| Windows boot (8 cores stable) | `fastboot boot Mu-spacewar.img` (`Mu-Silicium` `main`, includes `200bed8`) with **BugCheck 0x101 root-caused & cured** across all 8 cores (2.34 GiB GPU paging + Lock2 stress with 0 freezes) | UEFI is not flashed; standalone A/B dual boot is not implemented |
| Display / GPU (Akatsuki Epinephrine) | 100% OSS driver [Akatsuki](https://github.com/frost-1256/akatsuki) (`v20.0.2.182`, `Epinephrine Adreno 642L`) binds to `ACPI\AKAT0001`: **cold-boot 60 Hz full-GPU DWM composition** via `epiumd_vk.dll` (`dxbc-spirv`) + Mesa Turnip Vulkan 1.3 + async VSync-ISR W-4b zero-copy MDP flip (57.1 flips/s under 3-app load, p99 < 4 ms, 0 errors/BSODs); standalone Vulkan 1.3 WSI (194.9 FPS) and DXVK v3.2.1 (88.2 FPS) proven | Phase 3 (system-wide `VkApps=*` default for Edge/WinUI/UWP, tearing fix, D3 wake) and Phase 4 (`W-7` PEP0 power, DVFS clocks, `vkd3d-proton`) in progress; 2-strike fallback to display-only mode + WARP fallback protect boot |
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
| Display / GPU (Akatsuki Phase 3–4) | Phase 1–2 (`W-1`..`W-6b-1`, `v20.0.2.182`) proven: 60 Hz full-GPU DWM + Task Manager + D3D11 3D + Turnip Vulkan 1.3 WSI + DXVK | Phase 3 (`VkApps=*` OS-wide default, Edge/WinUI/Terminal fixes, tearing, D3 wake) in progress; Phase 4 adds `W-7` PEP0 power, DVFS clocks, async pipelining, `vkd3d-proton`. Legacy `qcdxkm7325` DSC noise record preserved in `display-investigation.md` |
| Platform reliability (0x101) | **PROVEN & CURED (2026-12-25):** UEFI `ErrataPatchesLib/ShellCode.h` `w21` clobber (`DAIF.I` leak) fixed via `x11/x12/w13` rename; 0x101 eliminated on both 4-core and 8-core real silicon | Requires `Mu-Silicium` `main` (includes `200bed8`); older UEFI images still reproduce 0x101 |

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

Keep kernel debugging off unless a debugger is deliberately attached. Keep legacy proprietary GPU (`VEN_QCOM&DEV_0A36`) and ADSP (`QCOM0A1B`) disabled for boot (`ConfigFlags=1`). Active display/GPU runs on the separate `ACPI\AKAT0001` node via Akatsuki / Epinephrine (`EpiWddmMode=3`, protected by 2-strike automatic fallback to display-only mode and automatic WARP fallback). If the legacy proprietary GPU is ever enabled for historical reproduction, disable it and verify `ConfigFlags=1` before rebooting.
