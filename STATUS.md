English | [日本語](STATUS.ja.md)


# Device status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-27**, Nothing Phone (1) A063 / SM7325, with standalone flashed Das U-Boot multiboot, Mu-Silicium (`main`, includes `200bed8` + DSDT `v36`), Silicium-ACPI (`main`, `v36`), and Akatsuki (`Epinephrine Adreno 642L v20.0.2.192`) linked in [README](README.md). “Works” records demonstrated functionality on the current device; it does not assert sleep/resume, endurance, certification or compatibility with arbitrary driver builds.

## Working baseline

| Function | Evidence / required mechanism | Boundary |
|---|---|---|
| Standalone multiboot (Das U-Boot) | Mainline U-Boot flashed to `boot_<slot>` ([docs/uboot-multiboot.md](docs/uboot-multiboot.md)): 2.5 s auto-boot **Android (LineageOS)** from ESP `/EFI/spacewar/android-boot_<slot>.img`, plus 8-item Silica menu (**Windows 11 ARM64**, **Android Recovery**, **USB Serial**, **U-Boot Fastboot** w/ 512 MiB USB live-boot, **ABL Fastboot**) | UFS warm-attach + OS-specific handoff (`HCE=1` + `DM_FLAG_LEAVE_PD_ON` for `Mu-Silicium`; clean stop + GDSC off for Android). Original `boot_<slot>` backup restores stock in 2 s |
| Windows boot (8 cores stable) | `Mu-Silicium` `main` (includes `200bed8`) via U-Boot menu or `fastboot boot`, with **BugCheck 0x101 root-caused & cured** across all 8 cores | Full cold boot works standalone without a host PC |
| Display / GPU (Akatsuki Epinephrine) | 100% OSS driver [Akatsuki](https://github.com/frost-1256/akatsuki) (`v20.0.2.192`, `Epinephrine Adreno 642L`) binds to `ACPI\AKAT0001`: **OS-wide 60 Hz full-GPU DWM** (`VkApps=*`, Edge/UWP/Terminal, 0 tearing, `0x119`/`0x133` cured), **GMU DVFS (315↔550 MHz)**, **W-5 GPU IRQ wake** (99.3% frames < 12 ms), **3-slot async UMD**, **`W-7a` live warm GPU restart & TDR**, **offscreen diagnostics** (~1.72 s warm restart, 0 visible flicker), **OS brightness slider**, **`W-7b-1` true 0-nit OLED screen-off & Power-button wake** (RM692E5 DCS `0x28`/`0x10` ↔ `0x11`/`0x51`/`0x29`, 3/3 cycles verified), **2 GB GPU aperture** (512 MB single BO & 1152 MB simultaneous live GPU test bit-exact PASS, `WddmApertureMb=2048`), and **D3D11 FL 11_0 full pass (`epid3dtest` 38/38 PASS, including `stream_output`)** | Remaining Phase 4–5: `W-7b-2` (PoFx F1 / MDSS GDSC power collapse + full DSI/MDP re-init), Sparse VMA + FL 11_1, Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 UMD. 2-strike fallback + WARP protect boot |
| Touch | **PROVEN (2026-12-27):** `spacewar-ft3680` (`v24.0.0.4`) runs over **native 6 MHz QUP1 SE5 hardware SPB SPI (`qcspi7325` `\_SB.SP14`, `IOCTL_SPB_FULL_DUPLEX`)** and **native hardware `GpioInt` IRQ (GPIO81 at `PASSIVE_LEVEL`)** with 50 ms release watchdog and **`GUID_CONSOLE_DISPLAY_STATE` + D3/D0 sleep/wake** (0xA5=0x03 on screen-off, **~225 ms** instant resume on wake) — bit-banging and 10 ms polling removed from active path; legacy `TSCP` / bit-bang GPIOs cleaned in DSDT `v36` | Bit-bang kept only as automatic fallback |
| Internal stereo speakers | **PROVEN (2026-12-27):** 100% from-scratch OSS **PortCls WaveRT** driver (`spacewar-audio` / `EpiAudio.sys` `v1.0.0.4`, **`Speakers (TFA9873 Audio)`**) on `ROOT\EPIAUDIO`: GLINK (`\Device\GLINK` / `apr_audio_svc`) → Q6APR (`Q6Core` / `Q6AFE` `PRIMARY_MI2S_RX` `SD1` GPIO99 48 kHz S32_LE 3.072 MHz / `Q6ASM` `PA \| 1<<32` on SMMU CB22 bypass / `Q6ADM`) → dual NXP/Goodix **TFA9873** (`0x34` top/left, `0x35` bottom/right, rev `0x0B73`, TLMM GPIO8/9 open-drain I2C + GPIO101 active-HIGH reset). Full-scale WASAPI stereo playback, Windows master volume & mute, lazy amp power-down on stop/D3, 3-stage pure-integer dynamic speaker protection DSP (180 Hz HPF + thermal RMS auto-ducking + stereo-linked peak limiter; 5.6 us/period on SM7325), 0 underruns, 0 SMMU faults, zero DSDT edits required | Internal microphones (`AMIC1`+`AMIC5` via WCD938x SoundWire TX) and USB-C analog headset remain `PLANNED` (Stage A-4). `qcadcm7325` remains unloaded (incompatible GPR vs stock APR ADSP) |
| Wi-Fi | `sarv2-allow` patch + `fwVersion=00816` + DSDT v32+ (WPSS `_DEP`=SSDD) + PILC/WPSS/QcTrEE config (automated via `tools/spacewar-kit/`) | Uses Nothing firmware; patch is tied to the recorded original hash |
| Bluetooth | Start, discovery, pairing and headset audio demonstrated with DSDT v21 Serial Bus RevisionID 2→1 fix | Bluetooth audio success does not imply internal speaker/microphone support |
| USB gadget | Windows/ESP storage exposed to a PC for offline servicing | Separate from USB host and USB Power Delivery |
| Charging & battery gauge | **PROVEN (2026-12-27):** Automatic cold-boot battery percentage, voltage, charge rate, and charging icon via DSDT `v35` (`ADSP._DEP` on `PEP0/PILC/GLNK/IPC0/RPEN/SSDD/TFTP/PDSR`), reassembled Nothing stock `spacewar_adsp.mbn` + `battmgr.jsn` (`charger_pd`), and `ADSP\Interfaces` `{PIL_TZ, GLINK}` (`5944465_NOTHING_UPI_4500MAH_AVERAGED_MASTERSLAVE_JUL5TH2022`, `Win32_Battery` + `BatteryStatus` live) | Uses reassembled Nothing stock ADSP firmware + Qualcomm PMIC Glink / Battery Miniclass; long-term goal remains an Akatsuki-style open-source replacement |
| Physical buttons | Working in baseline | No claim that every application maps every key |
| UFS storage | Windows installed and booted from internal storage | Partitioning still changes device data |

The old touch-rescan “power rail collapse” and GPIO52–55 “pin poison” explanations were fully resolved: `qcspi7325` (`\_SB.SP14`) was legitimately re-muxing GPIO52–55 to `mux=1` (`qup15`), and switching `spacewar-ft3680` to native hardware SPB + `GpioInt` eliminated both bit-banging and the conflict. Wi-Fi and touch coexist cleanly. See [subsystems](docs/subsystems.md).

## In progress

| Area | Established | Still open / operating policy |
|---|---|---|
| Display / GPU (Akatsuki Phase 4–5) | Phase 1–3 + Phase 4-1/`W-7a`/`W-7b-1`/2 GB aperture/FL 11_0 (`v20.0.2.192`) proven: OS-wide 60 Hz DWM, DVFS 315↔550 MHz, W-5 GPU IRQ wake, 3-slot async UMD, `W-7a` live warm GPU restart/TDR, offscreen diagnostics, `W-7b-1` 0-nit OLED sleep/wake, 2 GB GPU aperture, `epid3dtest` 38/38 FULL PASS | Open in Phase 4–5: `W-7b-2` (PEP0/PoFx F1 MDSS GDSC power collapse + full DSI/MDP re-init), Sparse VMA + FL 11_1, system-wide Vulkan WSI/ICD + `vkd3d-proton`, Phase 5 native D3D12 UMD. Legacy `qcdxkm7325` record preserved in `display-investigation.md` |
| Platform reliability (0x101) | **PROVEN & CURED (2026-12-25):** UEFI `ErrataPatchesLib/ShellCode.h` `w21` clobber (`DAIF.I` leak) fixed via `x11/x12/w13` rename; 0x101 eliminated on both 4-core and 8-core real silicon | Requires `Mu-Silicium` `main` (includes `200bed8`); older UEFI images still reproduce 0x101 |

The complete [display investigation](docs/display-investigation.md) includes the live register comparison, closed hypotheses, newest FIFO observation and the escalation ladder. The [known issues](docs/known-issues.md) explain the two different crash families and recovery.

## Not working & long-term independent OSS targets

| Function | Known state / long-term direction |
|---|---|
| Battery gauge (independent OSS) | **Works via stock ADSP + Qualcomm chain (2026-12-27)**; long-term target (`PLANNED`): Akatsuki-style open-source PMIC Glink / fuel-gauge driver |
| Internal microphones & USB-C headset | **Stereo speakers PROVEN via `spacewar-audio` (`TFA9873 Audio`, 2026-12-27)**; internal microphones (`AMIC1`+`AMIC5` via WCD938x SoundWire TX → `TX_CDC_DMA_TX_3`) and USB-C analog headset (`FSA4480` + WCD938x RX) remain `PLANNED` (Stage A-4) |
| Cellular modem & VoLTE | Unavailable; long-term target (`PLANNED`): full Akatsuki-style independent open-source modem stack (GLINK/QRTR/QMI/IPA/MBIM + IMS/VoLTE) |
| GNSS | Unavailable; long-term target (`PLANNED`): independent open-source stack |
| NFC | Unavailable; long-term target (`PLANNED`): independent open-source stack |
| Cameras | Unavailable; long-term target (`PLANNED`): independent open-source CamX / CCI / CSID / IFE stack |
| Sensors | Unavailable; ADSP sensor-domain config is not proof of function; long-term target (`PLANNED`): independent open-source SLPI/SSC sensor stack |
| USB host / PD negotiation | URS0 does not enumerate (leading hypothesis: `_DEP` on UCSI); long-term target (`PLANNED`): independent open-source UCSI / PMIC Glink PD support |
| Fingerprint | **Out of scope / infeasible** — optical sensor & TrustZone/TEE biometric attestation boundary cannot be replicated on Windows |

The USB dependency explanation is a hypothesis, rather than a confirmed firmware or hardware defect. Do not substitute guessed fixes for the missing evidence.

## Operational baseline

Keep kernel debugging off unless a debugger is deliberately attached. Keep legacy proprietary GPU (`VEN_QCOM&DEV_0A36`) disabled for boot (`ConfigFlags=1`). With DSDT `v35` (`ADSP._DEP`), ADSP (`QCOM0A1B`) now boots safely (`ConfigFlags=0`) for automatic battery reporting (on older DSDTs ≤ `v34b`, keep ADSP `ConfigFlags=1`). Active display/GPU runs on the separate `ACPI\AKAT0001` node via Akatsuki / Epinephrine (`EpiWddmMode=3`, protected by 2-strike automatic fallback to display-only mode and automatic WARP fallback). If the legacy proprietary GPU is ever enabled for historical reproduction, disable it and verify `ConfigFlags=1` before rebooting.
