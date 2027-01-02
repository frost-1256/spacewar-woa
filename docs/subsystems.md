English | [日本語](subsystems.ja.md)

# Subsystem Notes

Snapshot: **2027-01-02** — Nothing Phone (1) `A063` / `SM7325`, **Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`)** (`Mu-Silicium v38 RELEASE` `a8ca635` + DSDT `v36`). See [STATUS.md](../STATUS.md) for the summary, [specs/README.md](specs/README.md) for register/protocol details, and [known-issues.md](known-issues.md) for active issues and recovery.

## 1. QUPv3 GENI Buses (`spacewar-qup`, `PROVEN`)

- **Stack:** [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (`EpiI2c v1.0.0.9`, `EpiI2cSpb v1.0.0.11`, `EpiUart v1.0.0.11`, `EpiGpi v1.0.0.7`, `EpiSpi v1.0.0.8`).
- **Scope:** Completely replaces and removes stock `qci2c7325`, `qcuart7325`, `qcgpi7325`, and `qcspi7325` across all three QUPv3 buses (`0.1`/`0.2`/`1.1` I²C incl. 560 B NFC transfers & `QUP1 SE6` UDFPS clock with deadlock-free consumer wake leases via `qcpep` `AeoB`, `0.5`/`0.7` UART incl. Bluetooth `COM2` / `UAR8` wake IRQ & `\\.\EpiUartDiag`, and `1.5` `SP14` 6 MHz GPI-DMA SPI for Touch).
- **Safety & power invariant:** Zero writes to `GCC` `VOTE2` (`0x00152008`, mapped `PAGE_READONLY` across all binaries); all clocks/BUSARB go through clean-room `AeoB` + KMDF `PoFx` + `PowerLease`, and all QUPv3 controllers idle in D3 (`0.00s` in Modern Standby).

## 2. Touch (`spacewar-ft3680`, `PROVEN`)

- **Driver:** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.8`).
- **Transport & features:** 10-point multi-touch (`GoodFingers=10/10`, 62 B QPC-timed HID) over 6 MHz hardware SPB SPI (`EpiGpi` + `EpiSpi` `\_SB.SP14`) + hardware `GpioInt` IRQ (GPIO81, `PASSIVE_LEVEL`), display-state sleep/wake (`0xA5=0x03`, ~225 ms resume), Double-Tap-to-Wake (`0x25` pair / `0x24`), and `EpiSensors` proximity pocket guard. Bit-bang remains as fallback only. On clean 22H2/26H2 installs, stage `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin`.
- **HID rule:** Omit Tip Pressure (crashes Windows shell `combase.dll` fail-fast) and verify tap, release, and long press on any reporting change.

## 3. Internal Audio & VoLTE (`spacewar-audio`, `PROVEN`)

- **Why stock `qcadcm7325.sys` is unused:** It speaks **GPR / AudioReach** (`adsp_apps`), whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) speaks **APR** (`apr_audio_svc`).
- **Architecture (`v1.3.0.6`, `ROOT\EPIAUDIO`):** Independent PortCls WaveRT driver over `\Device\GLINK` (`apr_audio_svc` Q6APR: `Q6Core`, `Q6AFE`, `Q6ADM`, `Q6ASM` on APPS SMMU CB22 `PA | (1<<32)`):
  - **Speakers & Earpiece:** Dual **TFA9873** (`0x34` Left/Top, `0x35` Right/Bottom, GPIO101 active-HIGH reset) driven over 400 kHz hardware `EpiI2c` with 3-stage pure-integer speaker protection DSP and top-earpiece-only (`0x34`) Receiver routing.
  - **Microphones & Full-Duplex:** **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro verified live with simultaneous speaker + mic, 1ch exclusive (`4096` frames) & shared capture, and dual-mic stereo (**`AMIC3`** primary + **`AMIC5`** secondary; `AMIC1` silent). USB-C analog headset (`FSA4480` + WCD938x RX) is PC-built (`v1.2.0.0`) awaiting hardware validation.
  - **VoLTE Voice Calls:** **CVD 2.4 Q6Voice** (`MVM`/`CVS`/`CVP` passive dual-control over `\\.\EpiAudioVoice`, driven automatically by `epiimsd`), verified live for audible VoLTE calls on speaker (`0x34+0x35`) and top earpiece (`0x34`, `TFA9873 status1=0xE043`).

## 4. ADSP, Power, Qi Wireless & USB-C (`spacewar-port`, `PROVEN`)

- **Cold-boot ADSP:** DSDT `v35+` (`v36`) adds `ADSP._DEP` on `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, allowing `QCOM0A1B` (`spacewar_adsp.mbn` + `battmgr.jsn`, `WaitForVolStartupAppComplete=0`, Class subkey `Interfaces = {PIL_TZ, GLINK}` + `MANU` + `RPE_RestartingClientList`) to start cleanly at cold boot (`ConfigFlags=0`) on both 22H2 and 26H2. *(Keep ADSP disabled on DSDTs `≤ v34b`.)*
- **OSS PMIC GLINK & Port Control:** [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink v1.0.0.1` replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` + `EpiPort v1.0.0.8`) fixes the stock ADSP inverted battery-rate sign and provides 27ch TSENS SoC temps, Qi wireless RX (`9.0 V / 628 mA`), 5 W Battery Share (with kernel-level `EpiFlash` boost interlock), live VBUS/IBUS, direct mA limit (`6547 mA` max), 50–100% limit, bypass charging, and automatic `UrsCx` USB-C OTG switching.
- **Hardware limits:** USB-C is USB 2.0 only (no DP Alt-Mode); keep Hibernate OFF (`BugCheck 0x124`, [known-issues.md §2](known-issues.md)); turn Battery Share OFF before plugging in a USB-PD charger.

## 5. Wi-Fi & Bluetooth (`PROVEN`)

- **Wi-Fi (`WCN6750`):** Requires two gates over the Kodiak pack: (1) **Nothing Phone (1) OEM-signed `wpss.mbn` + `bdwlan.elf` + `regdb.bin`** with **`WlanFWVer = "00228"`** in UTF-16LE `qcwlan7325.inf` — do **not** mix generic Kodiak `00816` firmware blobs on Nothing Phone (1), as TrustZone/PIL rejects them and WPSS fails with `Code 43` (`0xC000009E`); and (2) the **`sarv2-allow`** patch ([patches/README.md](../patches/README.md)) so Nothing's stock `bdwlan.elf` (SAR v2) does not abort `SarInit`. Automated via [tools/spacewar-kit/](../tools/spacewar-kit/README.md).
- **Bluetooth (`BTH0`):** Runs over OSS `EpiUart` (`COM2`, `QUP0 SE7`); `Mu-Silicium v38 RELEASE` bundles DSDT `v36` (which includes the `v21+` Serial Bus `RevisionID` `2→1` fix on `BTH0` and `FTSX3680`), clearing Code 10 and enabling discovery, pairing, and headset audio.

## 6. Glyph LEDs, Sensors & Haptics (`PROVEN`)

- **Glyph LEDs ([spacewar-glyph](https://github.com/frost-1256/spacewar-glyph) `v1.0.0.5`):** Awinic **AW21018** (`0x20`, 400 kHz hardware `EpiI2c`, GPIO18 EN) exposing a 15-zone Windows 11 Dynamic Lighting VHF `LampArray` (`wiring=7`, retail `GlobalCurrent=0xA0`, per-channel current cap).
- **Sensors ([spacewar-sensors](https://github.com/frost-1256/spacewar-sensors) `v1.0.0.1`):** Independent FastRPC file server (`EpiSensorRpc`, APPS SMMU CB38; keep `Services\EpiSensorRpc\Parameters\AutoAttach=1` on 22H2/26H2) + UMDF2 `SensorsCx0102` (`EpiSensors`) exposing `ICM4x6xx` accel/gyro, `MMC56x3x` uncalibrated mag, and `STK32660` ALS & proximity (360° auto-rotation & pocket guard).
- **Haptics ([spacewar-haptics](https://github.com/frost-1256/spacewar-haptics) `v1.0.0.3`):** PM8350B HV Haptics 170 Hz LRA over SPMI Arbiter v5 (`0x50020000`, `HAP_CFG/PTN` EE0 + read-only `HAP_BOOST` EE3) with touch/typing feedback, music kick sync, and `Vrms`/watchdog protection.

## 7. Cameras & Flash (`spacewar-camera`, `PROVEN`)

- **Stack:** [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash v1.0.0.3` + `EpiCam v1.0.1.0` + `EpiCamAvs v1.0.0.9`) driving Titan CAMCC, CCI0/1, CSIPHY0/2/3, and Lite0 CSID/VFE WM0 (`qcsmmu7325` `CB19` + 64 KiB dedicated header page).
- **Capabilities:** Native Windows 11 3-camera AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP w/ factory QSC, Rear UW `S5KJN1` 50 MP, 4K 30fps / 1080p 60fps / 120fps), 3-pass `AK7377`/`DW9800W` AF w/ mode-switch 3A/VCM resume, damped AE/AWB, and PM8350C Flash/Torch (LED 0 ch 0+3, with `EpiPort` reverse-charging interlock). Never run `EpiCam` and `EpiCamAvs` simultaneously; **still-photo green tint & shutter focus blur are cured in `v1.0.0.9`**.

## 8. Under-Display Fingerprint / Windows Hello (`spacewar-fingerprint`, `PROVEN`)

- **Stack:** [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi v1.0.0.4` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` WinUI 3).
- **Architecture:** Loads user-extracted stock `goodixfp64.mbn` via `QcTrEE` `PassThroughService` + `< 4 GiB` SMB while servicing QSEE FS (`0x0A`/`0x7000`) in kernel mode on Windows NTFS (`FSListener=0` — zero Android `persist`/`userdata`/RPMB interference), with `EpiI2cSpb v1.0.0.10+` supplying a scoped `QUP1 SE6` wake lease and D0Exit power-down (`IC10` idles in D3). Verified live on 22H2 & 26H2 for 20/20 Settings enrollment, UAC, and zero-swipe Lock Screen unlock (`TokenUIAccess=1`, 141–188 ms).

## 9. Cellular Modem, Phone & Messages (`spacewar-modem` / `spacewar-phone` / `spacewar-messages`, Stage 1C–3D + DSDV `PROVEN`)

- **Stack:** [spacewar-modem](https://github.com/frost-1256/spacewar-modem) (`SpacewarModem` / `epimodemd` boot auto-start + `EpiRmtfsMem v1.0.0.3` 3-VMID `{HLOS, MSS_MSA, NAV}` w/ XPU guard pages + CoW `epirmtfs.exe` zero UFS LUN 5 writes + `EpiIpa v1.0.0.14` active-mode GSI/PoFx F1/P1 + MMUI collapse + `epiipaqmi.exe` + `EpiMbb v1.0.0.28` Dual-SIM / MO-MT SMS `WMS` / 5G NR EN-DC + `epiimsd.exe` `QMI_IMSDCM 0x0302` DSDV & automatic `\\.\EpiAudioVoice`) + standalone WinUI 3 **[spacewar-phone](https://github.com/frost-1256/spacewar-phone)** (`SpacewarPhone`) & **[spacewar-messages](https://github.com/frost-1256/spacewar-messages)** (`SpacewarMessages`).
- **Status:** Live dual-stack 4G LTE internet, WinRT SIM 1/SIM 2 switching, OTA MO/MT SMS (GSM-7/UCS-2/UDH), simultaneous Dual-SIM Dual-VoLTE (`sub=0` + `sub=1` `VoIP`/`SMSoIP` `REGISTERED`), and hands-free audible VoLTE calls verified on silicon. Keep `AMSS` (`QCOM0A1C`) `ConfigFlags=1` at boot.

## 10. GNSS & NFC (`spacewar-gnss` / `spacewar-nfc`, `PROVEN`)

- **GNSS / GPS ([spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `EpiGnss v1.0.0.3`):** UMDF 2.31 driver replacing `qcgnss.dll` on `ACPI\QCOM0A6C`, publishing `GUID_DEVINTERFACE_GNSS` for Windows Location Service (`lfsvc`) over MPSS QMI `LOC (0x10 v2)` (`\\.\IPC`) with A-GNSS UTC time & coarse position injection (`Source=Satellite`, 20–22 SVs used, 15.6–22 m accuracy, 19.4 s cold / 4.3 s warm TTFF).
- **NFC ([spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `EpiNfc v1.0.0.2`):** UMDF 2.31 + inbox `NfcCx0102` NCI 2.0 driver over `EpiI2cSpb` (`IC10 0x28`, 560 B transfers) + companion SSDT (`ACPI\NXP1001`), exposing `ProximityDevice` and PC/SC `Microsoft IFD 0` (NFC-A ISO-DEP & NFC-F T3T FeliCa verified live).

## 11. Hexagon CDSP / NPU & Venus VPU (`spacewar-cdsp` / `spacewar-venus`, `PROVEN`)

- **Hexagon CDSP / NPU ([spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)):** `EpiCdsp v1.0.0.9` FastRPC over GLINK (`ACPI\QCOM0AB0`, `13/13` SMMU `CB25..CB37` safe, Class subkey `Interfaces` + `RPE_RestartingClientList`) + **`EpiNpu v1.0.0.1`** MCDM WDDM 2.6 `ComputeOnly=1` (`Class=ComputeAccelerator` *Neural processors*, implementing **`NpuCancelCommand`** for WDDM 2.6 MCDM preemption, DXCore NPU, live Task Manager NPU utilization) + `libcdsprpc.dll` (all 27 QNN HTP v68 FastRPC exports with automatic Node-0 telemetry). Requires user-extracted `spacewar_cdsp.mbn` & FastRPC shells.
- **Venus VPU ([spacewar-venus](https://github.com/frost-1256/spacewar-venus) + [Akatsuki](https://github.com/frost-1256/akatsuki)):** `EpiVenus v1.0.0.18` (ABI v5, cached OPB, `METHOD_OUT_DIRECT`, 4-session concurrent decode, H.264/HEVC HW encode via `CB14 CP_NP` + TrustZone `MP_ASSIGN` `VMID 3→11` ARP) + `EpiVenusMft.dll` (`MF_SA_D3D11_AWARE`) + Akatsuki SoC-agnostic D3D11VA (`DXGI_FORMAT_NV12`, `ID3D11VideoProcessor`, VP9/H.264/HEVC Main). Verified 100% bit-exact (`epivideotest` 14/14, live Chrome 4K HW decode, 32.2/32.4 fps HW encode roundtrip). Requires user-extracted `vpu20_1v.mbn`.

## 12. UFS 3-Layer Storage Guard (`spacewar-ufs-guard` + `UfsGuardDxe`, `PROVEN`)

- **3-layer protection (22H2 & 26H2):** (1) OS `DisableDeleteNotify=1` / `ScheduledDefrag` disabled, (2) Boot-Start KMDF **[spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard)** (`EpiUfsGuard.sys` in `DiskDrive\LowerFilters`, `protectedLunMask=0x3E`) blocking SCSI `UNMAP` and all writes to UFS LUN 1–5 (`IsReadOnly=True`), and (3) `Mu-Silicium v38 RELEASE` UEFI **`UfsGuardDxe`** latching hardware `fPowerOnWPEn=1` on LUN 1–4 before `ExitBootServices`. Pair with `Control\BitLocker\PreventDeviceEncryption=1`, WinRE off (`reagentc /disable`), and `HiberbootEnabled=0`.

## 13. Device Manager Unbound Nodes (DSDT `v36` Reference)

| Group | Key ACPI IDs (DSDT name) | Disposition |
|---|---|---|
| **Cellular diag & thermal** | `QCOM04B4..04BF` / `06D4` (12 modem thermal), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` (Diag) | Unused (`QCOM0A6A` `IPA` is bound by `EpiIpa`; `QCOM0A1C` `AMSS` stays `ConfigFlags=1` at boot) |
| **Replaced by OSS / disabled** | `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | Superseded by OSS drivers (`QCOM0A10` active buses bound by `EpiI2cSpb`; `QCOM0A6C` GNSS bound by `EpiGnss`; `QCOM0AB0` CDSP bound by `EpiCdsp`/`EpiNpu`) |
| **Debug / stubs** | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | Safe to hide via `_STA=0` |
| **Pending OSS features** | `QCOM06E5` (`SBTD` / ThermalMgr) | Future hardware validation target (see [oss-roadmap.md](oss-roadmap.md)) |
