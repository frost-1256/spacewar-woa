English | [日本語](STATUS.ja.md)


# Device status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-27**, Nothing Phone (1) A063 / SM7325, with standalone flashed Das U-Boot multiboot, Mu-Silicium (`main` + `v36 RELEASE` silent BGRT UEFI), Silicium-ACPI (`main`, `v36`), and Akatsuki (`Epinephrine Adreno 642L v20.0.2.194`) linked in [README](README.md). “Works” records demonstrated functionality on the current device; it does not assert sleep/resume, endurance, certification or compatibility with arbitrary driver builds.

## Working baseline

| Function | Evidence / required mechanism | Boundary |
|---|---|---|
| Standalone multiboot (Das U-Boot) | Mainline U-Boot flashed to `boot_<slot>` ([docs/uboot-multiboot.md](docs/uboot-multiboot.md)): 2.5 s auto-boot **Android (LineageOS 24.0)** from ESP `/EFI/spacewar/android-boot_<slot>.img`, plus 8-item Silica menu (**Windows 11 ARM64**, **Android Recovery**, **USB Serial**, **U-Boot Fastboot** w/ 512 MiB USB live-boot, **ABL Fastboot**) | UFS warm-attach + OS-specific handoff (`HCE=1` + `DM_FLAG_LEAVE_PD_ON` for `Mu-Silicium`; `HCE=0` keeping `GCC_UFS_PHY_GDSC` ON to prevent `AGGRE1` QoS abort for Android), `os_version=0x220001AA` header match for QTEE Keymaster `/data` FBE, and `slot_success` GPT Bit 54 command. Original `boot_<slot>` backup restores stock in 2 s |
| Windows boot (8 cores stable) | `Mu-Silicium` (`200bed8` + DSDT `v36`; `v36 RELEASE` silent boot with Silicium ACPI BGRT logo verified live) via U-Boot menu or `fastboot boot`, with **BugCheck 0x101 root-caused & cured** across all 8 cores | Full cold boot works standalone without a host PC |
| Display / GPU (Akatsuki Epinephrine) | 100% OSS driver [Akatsuki](https://github.com/frost-1256/akatsuki) (`v20.0.2.194`, `Epinephrine Adreno 642L`) binds to `ACPI\AKAT0001`: **OS-wide 60 / 90 / 120 Hz dynamic refresh rate full-GPU DWM** (`EpiDsiBoost=2` 687 Mbps/lane DSI link, `7.59 ms` TX frame time, 120 Hz sleep/wake verified, `VkApps=*`, Edge/UWP/Terminal, 0 tearing, `0x119`/`0x133` cured), **GMU DVFS (315↔550 MHz)**, **W-5 GPU IRQ wake** (99.3% frames < 12 ms), **3-slot async UMD**, **`W-7a` live warm GPU restart & TDR**, **offscreen diagnostics** (~1.72 s warm restart, 0 visible flicker), **OS brightness slider**, **`W-7b-1` true 0-nit OLED screen-off & Power-button wake** (RM692E5 DCS `0x28`/`0x10` ↔ `0x11`/`0x51`/`0x29`, 3/3 cycles verified), **2 GB GPU aperture** (512 MB single BO & 1152 MB simultaneous live GPU test bit-exact PASS, `WddmApertureMb=2048`), and **D3D11 FL 11_0 full pass (`epid3dtest` 38/38 PASS, including `stream_output`)** | Remaining Phase 4–5: persistent `VkPipelineCache` (see [known issues §6](docs/known-issues.md)), `W-7b-2` (PoFx F1 / MDSS GDSC power collapse + full DSI/MDP re-init), Sparse VMA + FL 11_1, Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 UMD. 2-strike fallback + WARP protect boot |
| Touch | **PROVEN (2026-12-27):** `spacewar-ft3680` (`v24.0.0.4`) runs over **native 6 MHz QUP1 SE5 hardware SPB SPI (`qcspi7325` `\_SB.SP14`, `IOCTL_SPB_FULL_DUPLEX`)** and **native hardware `GpioInt` IRQ (GPIO81 at `PASSIVE_LEVEL`)** with 50 ms release watchdog and **`GUID_CONSOLE_DISPLAY_STATE` + D3/D0 sleep/wake** (0xA5=0x03 on screen-off, **~225 ms** instant resume on wake) — bit-banging and 10 ms polling removed from active path; legacy `TSCP` / bit-bang GPIOs cleaned in DSDT `v36` | Bit-bang kept only as automatic fallback |
| Internal stereo speakers & microphone | **PROVEN (2026-12-27):** Independent OSS **PortCls WaveRT** driver based on reverse engineering (`spacewar-audio` / `EpiAudio.sys`) on `ROOT\EPIAUDIO`: GLINK (`\Device\GLINK` / `apr_audio_svc`) → Q6APR (`Q6Core`/`Q6AFE`/`Q6ASM` `PA \| 1<<32` on SMMU CB22 bypass / `Q6ADM`) → dual **TFA9873** stereo speakers (`PRIMARY_MI2S_RX` `SD1` GPIO99, 48 kHz S32_LE, TLMM GPIO8/9 open-drain I2C + GPIO101 reset, 3-stage pure-integer dynamic speaker protection DSP at 5.6 us/period) **plus WCD9385 internal microphone (`AMIC5`) & simultaneous full-duplex Speaker + Mic** verified live on `v1.1.0.0` (0 faults, 0 overruns/underruns, zero DSDT edits) | `v1.1.0.1` (exact mono `PlanFrames` alignment fixing `0x8007001F`, `AMIC5` default, `AMIC3` + `micscan` diagnostic) is built & host-tested (pending phone verification); `AMIC1` silence remains `OPEN`, and USB-C analog headset (`FSA4480` + WCD938x RX) remains `PLANNED`. `qcadcm7325` remains unloaded (incompatible GPR vs stock APR ADSP) |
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
| Display / GPU (Akatsuki Phase 4–5) | Phase 1–3 + Phase 4-1/`W-7a`/`W-7b-1`/2 GB aperture/FL 11_0/60·90·120 Hz (`v20.0.2.194`) proven: OS-wide 60/90/120 Hz DWM (`687 Mbps/lane` DSI boost), DVFS 315↔550 MHz, W-5 GPU IRQ wake, 3-slot async UMD, `W-7a` live warm GPU restart/TDR, offscreen diagnostics, `W-7b-1` 0-nit OLED sleep/wake, 2 GB GPU aperture, `epid3dtest` 38/38 FULL PASS | Open in Phase 4–5: persistent `VkPipelineCache`, `W-7b-2` (PEP0/PoFx F1 MDSS GDSC power collapse + full DSI/MDP re-init), Sparse VMA + FL 11_1, system-wide Vulkan WSI/ICD + `vkd3d-proton`, Phase 5 native D3D12 UMD. Legacy `qcdxkm7325` record preserved in `display-investigation.md` |
| Audio (`spacewar-audio` Stage A-4) | Stereo speakers (`TFA9873`) + WCD9385 internal mic (`AMIC5`) + simultaneous full-duplex verified live (`v1.1.0.0`); `v1.1.0.1` mono `PlanFrames` fix + `AMIC3`/`micscan` built & host-tested (9/9 suites, 113/113 mutations) | Pending live phone verification of `v1.1.0.1` & `micscan`; `AMIC1` silence `OPEN`; USB-C analog headset (`FSA4480` + WCD938x RX) `PLANNED` |
| Platform reliability (0x101) | **PROVEN & CURED (2026-12-25):** UEFI `ErrataPatchesLib/ShellCode.h` `w21` clobber (`DAIF.I` leak) fixed via `x11/x12/w13` rename; 0x101 eliminated on both 4-core and 8-core real silicon | Requires `Mu-Silicium` `main` (includes `200bed8`); older UEFI images still reproduce 0x101 |

The complete [display investigation](docs/display-investigation.md) includes the live register comparison, closed hypotheses, newest FIFO observation and the escalation ladder. The [known issues](docs/known-issues.md) explain the two different crash families and recovery.

## Not working & long-term independent OSS targets

| Function | Known state / long-term direction |
|---|---|
| Battery gauge (independent OSS) | **Works via stock ADSP + Qualcomm chain (2026-12-27)**; long-term target (`PLANNED`): Akatsuki-style open-source PMIC Glink / fuel-gauge driver |
| Multi-mic tuning & USB-C headset | **Stereo speakers + WCD9385 internal mic (`AMIC5`) full-duplex PROVEN via `spacewar-audio` (2026-12-27)**; `v1.1.0.1` mono/`micscan` pending live test, `AMIC1` silence `OPEN`, and USB-C analog headset (`FSA4480` + WCD938x RX) `PLANNED` |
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
