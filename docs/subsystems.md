English | [日本語](subsystems.ja.md)

# Subsystem Notes

Snapshot: **2026-12-27** — Nothing Phone (1) `A063` / `SM7325`, Windows 11 ARM64 22H2. See [STATUS.md](../STATUS.md) for the summary and [known-issues.md](known-issues.md) for crash history and recovery.

## 1. Touch (`spacewar-ft3680`)

- **Driver:** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.4`).
- **Transport & IRQ:** Native **6 MHz QUP1 SE5 hardware SPB SPI** (`qcspi7325` `\_SB.SP14`, `IOCTL_SPB_FULL_DUPLEX`) + hardware **`GpioInt` IRQ** (GPIO81, `PASSIVE_LEVEL`), 50 ms release watchdog, and **`GUID_CONSOLE_DISPLAY_STATE` + D3/D0 sleep/wake** (`0xA5=0x03` on screen-off, ~225 ms resume).
- **DSDT & fallback:** Legacy `TSCP` / bit-bang GPIO resources were removed in DSDT `v36`; bit-bang remains only as automatic fallback.
- **HID descriptor note:** Omit Tip Pressure and keep the simple ID/Tip/InRange/X/Y layout with parser-side ghost filtering; verify tap, release, **and long press** on any reporting change.

## 2. Internal Audio (`spacewar-audio`)

- **Why stock `qcadcm7325.sys` is unused:** It speaks **GPR / AudioReach** (`adsp_apps`), whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) speaks **APR** (`apr_audio_svc`).
- **Architecture:** Independent open-source Windows **PortCls WaveRT** driver based on reverse engineering (`EpiAudio.sys`, `ROOT\EPIAUDIO`, zero DSDT edits):
  - **GLINK → Q6APR:** Shared ref-counted hub over `\Device\GLINK` (`SMEM/lpass/apr_audio_svc`) implementing `Q6Core`, `Q6AFE` (`PRIMARY_MI2S_RX` `0x1000` on `SD1` GPIO99, 48 kHz `S32_LE`, plus `TX_CDC_DMA_TX_3`), `Q6ASM` (`PA | (1<<32)` contiguous ring on APPS SMMU SID `0x1801` → CB22 bypass), and `Q6ADM`.
  - **Speakers (`PROVEN`):** Dual NXP/Goodix **TFA9873** (`0x34` Left/Top, `0x35` Right/Bottom, rev `0x0B73`, GPIO101 active-HIGH reset) over open-drain TLMM GPIO8/9 I2C (avoids `qci2c7325`), with 3-stage pure-integer dynamic speaker protection DSP (180 Hz HPF + thermal RMS ducking + stereo-linked peak limiter).
  - **Microphone & Full-Duplex (`PROVEN`, `v1.1.0.1`):** **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro verified live with simultaneous speaker + mic, 1ch exclusive (`4096` frames) & shared capture, and dual-mic stereo (**`AMIC3`** primary + **`AMIC5`** secondary; `AMIC1` silent on test hardware). USB-C analog headset (`FSA4480` + WCD938x RX) is `PLANNED`.

## 3. ADSP & Battery (`PROVEN`)

- **Battery & charging:** DSDT `v35+` adds `ADSP._DEP` on `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, allowing ADSP (`QCOM0A1B`) to start cleanly at cold boot (`ConfigFlags=0`).
- **Firmware & config:** Uses Nothing's reassembled stock `spacewar_adsp.mbn` (`adsp.mdt` + `adsp.b00..b36` from stock `modem.img`) + `battmgr.jsn` (`charger_pd`) + `ADSP\Interfaces` `{PIL_TZ, GLINK}` for automatic `Win32_Battery` / taskbar reporting.
- **Note for older DSDTs (`≤ v34b`):** Keep ADSP boot-disabled (`ConfigFlags=1`) to avoid the start-order race documented in [known-issues.md §3](known-issues.md).

## 4. Wi-Fi

- **Two required start gates (`PROVEN`):**
  1. Set `WlanFWVer` to **`00816`** in UTF-16LE `qcwlan7325.inf` (donor pack expects `00228`).
  2. Apply the **`sarv2-allow`** binary patch ([patches/README.md](../patches/README.md)) so Nothing's stock `bdwlan.elf` (SAR v2) does not abort `SarInit`.
- Automated and verified via [tools/spacewar-kit/](../tools/spacewar-kit/README.md). Keep `GlobalDebugLogOutput=0` outside active debugging.

## 5. Bluetooth

- DSDT `v21+` sets Serial Bus descriptor `RevisionID` `2→1` on `BTH0` (UART) and `FTSX3680` (SPI), clearing Code 10 and enabling discovery, pairing, and Bluetooth headset audio.
- Source of truth: [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI). Verify generated descriptor bytes rather than blindly recompiling disassembled ASL macros.

## 6. USB Host (OTG), Power Delivery & Gadget (`PROVEN`)

- **Working (USB-PD & Host OTG):** Staging the test-signed Kodiak pack drivers `qcusbcucsi7325.inf` (`ACPI\QCOM0AA4` / `UCS0`), `QcXhciFilter7325.inf`, and `QcUsbFnSsFilter7325.inf` unblocks `URS0` (`ACPI\QCOM0A8B` / `UrsSynopsys`) immediately. Setting `HKLM\SYSTEM\CurrentControlSet\Control\USB\OsDefaultRoleSwitchMode = 1` switches `URS0` into host mode (`USBXHCI` + `USB Root Hub 3.0`), enabling USB-C OTG peripherals (verified live with an external USB keyboard + 5V VBUS) and USB-PD charging.
- **Working (USB Gadget):** U-Boot/UEFI USB gadget mode exposes Windows/ESP for offline servicing (shut down phone Windows first).
- **Important power note:** Keep Windows Hibernate disabled (`powercfg /h off`) and critical-battery action set to Shutdown; attempting S4 hibernate on SM7325 triggers `BugCheck 0x124` (`ESR 0x96000010`) when `ntoskrnl` scans TrustZone-protected memory.

## 7. Glyph LEDs (`spacewar-glyph`, `PROVEN`)

- **Driver & Studio:** [spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) (`v1.0.0.3`, `ROOT\EPIGLYPH`, zero DSDT edits).
- **Hardware:** Awinic **AW21018** (`0x20`, chip ID `0x02`) over open-drain TLMM GPIO4/5 I2C + GPIO18 enable (15 white zones + `ch16` red recording LED), retail `GlobalCurrent=0xA0` with per-channel `GCCR*SL` stock-current protection cap and fail-closed pin-ownership guard on every clock edge.
- **Windows integration:** Native Virtual HID Framework (**VHF**) `LampArray` for Windows 11 Dynamic Lighting (Gamma 2.2) plus direct IOCTL (`\\.\EpiGlyph`) and native ARM64 Direct2D **`EpiGlyphStudio`** (Raw 16ch PWM+DC scaling, Step Sequencer, Battery gauge, and per-band AGC Hyper Music Visualizer).

## 8. Sensors (`spacewar-sensors`, `PROVEN`)

- **Stack:** [spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) — independent OSS two-driver stack without `qcSensors.dll` or Qualcomm FastRPC:
  1. **`EpiSensorRpc.sys` (`ROOT\EPISENSORRPC`):** Serves staged `/vendor/etc/sensors` + `/mnt/vendor/persist/sensors` + virtual `/sys/devices/soc0/*` over `\Device\GLINK` (`fastrpcglink-apps-dsp`, APPS SMMU SID `0x1803` → CB38 bypass) via `adsp_default_listener` / `apps_std`.
  2. **`EpiSensors.dll` (`v1.0.0.1`, `ROOT\EPISENSORS`, UMDF2 `SensorsCx0102`):** Connects directly to ADSP `SNS_CLIENT_SVC (0x190)` over `\\.\IPC` and exposes all 5 physical sensors (`ICM4x6xx` accel/gyro, `MMC56x3x` uncalibrated mag, `Sensortek STK32660` ambient light & proximity) to Windows WinRT and `SensorService` (full 360° auto-rotation & ambient light verified live).

## 9. Haptics (`spacewar-haptics`, `PROVEN`)

- **Driver & Studio:** [spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) (`EpiHaptics v1.0.0.3` + `EpiHapticsStudio v1.0.0.2`, `ROOT\EPIHAPTICS`, zero DSDT edits).
- **Hardware:** Qualcomm **PM8350B HV Haptics** 170 Hz X-axis LRA (`HAP_CFG` `0x3F0` APID 161 EE0, `HAP_PTN` `0x3F1` APID 162 EE0, read-only `HAP_BOOST` `0x3F2` APID 40 EE3 with `HW_CTRL_FOLLOW=0xE0`) driven directly over SPMI PMIC Arbiter v5 (`0x50020000`) with fail-closed ownership/ID checks, `Vrms=1270 mV` continuous / `3600 mV` crisp preset caps, leaky-bucket thermal guard, and dual watchdogs.
- **Features:** Global touch-tap & keyboard-typing feedback (with touch-keyboard dedup), WASAPI loopback music kick sync (up to 30 hits/s with thermal step-down, coexists with `EpiGlyphStudio`), tester pads, and tray/autostart.

## 10. Device Manager Unbound Nodes (DSDT Cleanup Reference)

Live classification of the 42 unbound / disabled Device Manager entries on DSDT `v36` (`2026-12-28`):

| Group | Count | Key ACPI IDs (DSDT name) | Disposition |
|---|---|---|---|
| **Cellular modem & diag** | 24 | `QCOM0A1C` (`AMSS`), `QCOM04B4..04BF` / `06D4` (12 modem thermal), `0A6A` (`IPA`), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` (Diag) | Unused until modem bring-up; hide via DSDT `_STA=0` if desired |
| **Replaced by OSS / intentionally disabled** | 9 | `QCOM0A10` ×5 (`qci2c`), `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | Superseded by `spacewar-audio` / `spacewar-glyph` / `spacewar-sensors`; ACPI nodes can be hidden via `_STA=0` |
| **Debug / stubs** | 6 | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | No driver needed; safe to hide via `_STA=0` |
| **Pending features** | 3 | `QCOM0A6C` (`GPS` / GNSS), `QCOM0AB0` (`NSP0` / CDSP NPU), `QCOM06E5` (`SBTD` / ThermalMgr) | Future bring-up targets (`qcgnss7325.inf` / `qcSubsysThermalMgr.inf` exist) |

## 11. Other Subsystems

UFS, physical buttons, charging, USB-PD, USB host OTG, battery gauge, speakers, `AMIC3`/`AMIC5` mics, Glyph LEDs, all 5 ADSP sensors, and LRA haptics work. USB-C analog headset, cellular modem, GNSS, NFC, cameras, and fingerprint remain unavailable or planned (see [oss-roadmap.md](oss-roadmap.md)).
