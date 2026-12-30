English | [日本語](subsystems.ja.md)

# Subsystem Notes

Snapshot: **2026-12-30** — Nothing Phone (1) `A063` / `SM7325`, Windows 11 ARM64 22H2. See [STATUS.md](../STATUS.md) for the summary, [specs/README.md](specs/README.md) for register/protocol details, and [known-issues.md](known-issues.md) for active issues and recovery.

## 1. QUPv3 GENI Buses (`spacewar-qup`, `PROVEN`)

- **Stack:** [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (`EpiI2c v1.0.0.7`, `EpiI2cSpb v1.0.0.5`, `EpiUart v1.0.0.9`, `EpiGpi v1.0.0.5`, `EpiSpi v1.0.0.6`).
- **Scope:** Completely replaces and removes stock `qci2c7325`, `qcuart7325`, `qcgpi7325`, and `qcspi7325` across all three QUPv3 buses (`0.1`/`0.2`/`1.1` I²C + `QUP1 SE6` UDFPS clock via `qcpep` `AeoB`, `0.5`/`0.7` UART incl. Bluetooth `COM2`, and `1.5` `SP14` 6 MHz GPI-DMA SPI for Touch).
- **Safety invariant:** Zero writes to `GCC` `VOTE2` (`0x00152008`, mapped `PAGE_READONLY` across all binaries); all clocks/BUSARB go through clean-room `AeoB` + KMDF `PoFx` + `PowerLease`.

## 2. Touch (`spacewar-ft3680`, `PROVEN`)

- **Driver:** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.8`).
- **Transport & features:** 10-point multi-touch (`GoodFingers=10/10`, 62 B QPC-timed HID) over 6 MHz hardware SPB SPI (`EpiGpi` + `EpiSpi` `\_SB.SP14`) + hardware `GpioInt` IRQ (GPIO81, `PASSIVE_LEVEL`), display-state sleep/wake (`0xA5=0x03`, ~225 ms resume), Double-Tap-to-Wake (`0x25` pair / `0x24`), and `EpiSensors` proximity pocket guard. Bit-bang remains as fallback only.
- **HID rule:** Omit Tip Pressure (crashes Windows shell `combase.dll` fail-fast) and verify tap, release, and long press on any reporting change.

## 3. Internal Audio (`spacewar-audio`, `PROVEN`)

- **Why stock `qcadcm7325.sys` is unused:** It speaks **GPR / AudioReach** (`adsp_apps`), whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) speaks **APR** (`apr_audio_svc`).
- **Architecture (`v1.1.0.2`, `ROOT\EPIAUDIO`):** Independent PortCls WaveRT driver over `\Device\GLINK` (`apr_audio_svc` Q6APR: `Q6Core`, `Q6AFE`, `Q6ADM`, `Q6ASM` on APPS SMMU CB22 `PA | (1<<32)`):
  - **Speakers:** Dual **TFA9873** (`0x34` Left/Top, `0x35` Right/Bottom, GPIO101 active-HIGH reset) driven over 400 kHz hardware `EpiI2c` with 3-stage pure-integer speaker protection DSP.
  - **Microphones & Full-Duplex:** **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro verified live with simultaneous speaker + mic, 1ch exclusive (`4096` frames) & shared capture, and dual-mic stereo (**`AMIC3`** primary + **`AMIC5`** secondary; `AMIC1` silent). USB-C analog headset (`FSA4480` + WCD938x RX) is PC-built (`v1.2.0.0`) awaiting hardware validation.

## 4. ADSP, Power, Qi Wireless & USB-C (`spacewar-port`, `PROVEN`)

- **Cold-boot ADSP:** DSDT `v35+` (`v36`) adds `ADSP._DEP` on `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, allowing `QCOM0A1B` (`spacewar_adsp.mbn` + `battmgr.jsn`, `Interfaces = {PIL_TZ, GLINK}`) to start cleanly at cold boot (`ConfigFlags=0`). *(Keep ADSP disabled on DSDTs `≤ v34b`.)*
- **OSS PMIC GLINK & Port Control:** [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink v1.0.0.1` replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` + `EpiPort v1.0.0.8`) fixes the stock ADSP inverted battery-rate sign and provides 27ch TSENS SoC temps, Qi wireless RX (`9.0 V / 628 mA`), 5 W Battery Share (with kernel-level `EpiFlash` boost interlock), live VBUS/IBUS, direct mA limit (`6547 mA` max), 50–100% limit, bypass charging, and automatic `UrsCx` USB-C OTG switching.
- **Hardware limits:** USB-C is USB 2.0 only (no DP Alt-Mode); keep Hibernate OFF (`BugCheck 0x124`, [known-issues.md §2](known-issues.md)); turn Battery Share OFF before plugging in a USB-PD charger.

## 5. Wi-Fi & Bluetooth (`PROVEN`)

- **Wi-Fi (`WCN6750`):** Requires two gates over the Kodiak pack: (1) `WlanFWVer = "00816"` in UTF-16LE `qcwlan7325.inf`, and (2) the **`sarv2-allow`** patch ([patches/README.md](../patches/README.md)) so Nothing's stock `bdwlan.elf` (SAR v2) does not abort `SarInit`. Automated via [tools/spacewar-kit/](../tools/spacewar-kit/README.md).
- **Bluetooth (`BTH0`):** Runs over OSS `EpiUart` (`COM2`, `QUP0 SE7`); DSDT `v21+` sets Serial Bus `RevisionID` `2→1` on `BTH0` (and `FTSX3680`), clearing Code 10 and enabling discovery, pairing, and headset audio.

## 6. Glyph LEDs, Sensors & Haptics (`PROVEN`)

- **Glyph LEDs ([spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`):** Awinic **AW21018** (`0x20`, 400 kHz hardware `EpiI2c`, GPIO18 EN) exposing a 15-zone Windows 11 Dynamic Lighting VHF `LampArray` (`wiring=7`, retail `GlobalCurrent=0xA0`, per-channel current cap).
- **Sensors ([spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`):** Independent FastRPC file server (`EpiSensorRpc`, APPS SMMU CB38) + UMDF2 `SensorsCx0102` (`EpiSensors`) exposing `ICM4x6xx` accel/gyro, `MMC56x3x` uncalibrated mag, and `STK32660` ALS & proximity (360° auto-rotation & pocket guard).
- **Haptics ([spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`):** PM8350B HV Haptics 170 Hz LRA over SPMI Arbiter v5 (`0x50020000`, `HAP_CFG/PTN` EE0 + read-only `HAP_BOOST` EE3) with touch/typing feedback, music kick sync, and `Vrms`/watchdog protection.

## 7. Cameras & Flash (`spacewar-camera`, `PROVEN`)

- **Stack:** [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash v1.0.0.3` + `EpiCam v1.0.1.0` + `EpiCamAvs v1.0.0.7`) driving Titan CAMCC, CCI0/1, CSIPHY0/2/3, and Lite0 CSID/VFE WM0 (`qcsmmu7325` `CB19` + 64 KiB dedicated header page).
- **Capabilities:** Native Windows 11 3-camera AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP w/ factory QSC, Rear UW `S5KJN1` 50 MP, 4K 30fps / 1080p 60fps / 120fps), 3-pass `AK7377`/`DW9800W` AF, damped AE/AWB, and PM8350C Flash/Torch (LED 0 ch 0+3, with `EpiPort` reverse-charging interlock). Never run `EpiCam` and `EpiCamAvs` simultaneously; still-photo green tint is currently `OPEN`.

## 8. Under-Display Fingerprint / Windows Hello (`spacewar-fingerprint`, `PROVEN`)

- **Stack:** [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi v1.0.0.3` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` WinUI 3).
- **Architecture:** Loads user-extracted stock `goodixfp64.mbn` via `QcTrEE` `PassThroughService` + `< 4 GiB` SMB while servicing QSEE FS (`0x0A`/`0x7000`) in kernel mode on Windows NTFS (`FSListener=0` — zero Android `persist`/`userdata`/RPMB interference), with `EpiI2cSpb v1.0.0.5` supplying the `QUP1 SE6` clock. Verified live for 20/20 Settings enrollment, UAC, and zero-swipe Lock Screen unlock (`TokenUIAccess=1`, 141–188 ms).

## 9. Cellular Modem (`spacewar-modem`, Stage 1C `PROVEN`)

- **Stack:** [spacewar-modem](https://github.com/frost-1256/spacewar-modem) — `EpiRmtfsMem v1.0.0.3` (3-VMID `{HLOS, MSS_MSA, NAV}` + XPU guard pages) + CoW `epirmtfs.exe` (zero UFS LUN 5 writes) + `EpiIpa v1.0.0.12` (IPA v4.11 PAS 15, PoFx/PEP, AP EE0 GSI DMA, 8B QMAPv5) + `epiipaqmi.exe` (`QMI_IPA 0x0031`) + `EpiMbb v1.0.0.18` (native Windows 11 `MBBCx`/`NetAdapterCx` over direct `qcipcrouter` QI).
- **Status:** Live dual-stack 4G LTE internet verified (IPv4 + IPv6 SLAAC, 0% ping loss, 0 dropped/malformed IPA packets). `AMSS` stays `ConfigFlags=1` at boot; boot auto-start, Dual-SIM switching, SMS (`WMS`), and VoLTE/IMS are next.

## 10. Device Manager Unbound Nodes (DSDT `v36` Reference)

| Group | Key ACPI IDs (DSDT name) | Disposition |
|---|---|---|
| **Cellular diag & thermal** | `QCOM04B4..04BF` / `06D4` (12 modem thermal), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` (Diag) | Unused (`QCOM0A6A` `IPA` is now bound by `EpiIpa`; `QCOM0A1C` `AMSS` stays `ConfigFlags=1` at boot) |
| **Replaced by OSS / disabled** | `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | Superseded by OSS drivers (`QCOM0A10` active buses bound by `EpiI2cSpb`) |
| **Debug / stubs** | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | Safe to hide via `_STA=0` |
| **Pending OSS features** | `QCOM0A6C` (`GPS` / GNSS), `QCOM0AB0` (`NSP0` / CDSP NPU), `QCOM06E5` (`SBTD` / ThermalMgr) | Future hardware validation targets (see [oss-roadmap.md](oss-roadmap.md)) |
