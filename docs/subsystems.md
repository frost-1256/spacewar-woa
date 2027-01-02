English | [日本語](subsystems.ja.md)

# Subsystem Notes

Snapshot: 2027-01-02 — Nothing Phone (1) `A063` / `SM7325`, Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`) (`Mu-Silicium v38 RELEASE` `a8ca635` + DSDT `v36`). See [STATUS.md](../STATUS.md) for status overview, [specs/README.md](specs/README.md) for register/protocol specs, and [known-issues.md](known-issues.md) for active caveats and recovery.

## 1. QUPv3 GENI Buses (`spacewar-qup`)

- Stack: [spacewar-qup](https://github.com/frost-1256/spacewar-qup) (`EpiI2c`, `EpiI2cSpb`, `EpiUart`, `EpiGpi`, `EpiSpi`), replacing stock `qci2c7325`, `qcuart7325`, `qcgpi7325`, and `qcspi7325`.
- Bus coverage: I²C `0.1`/`0.2`/`1.1` (560 B NFC transfers, `QUP1 SE6` UDFPS clock and consumer wake leases via `qcpep` `AeoB`); UART `0.5`/`0.7` (Bluetooth `COM2`, `UAR8` wake IRQ, `\\.\EpiUartDiag`); GPI-DMA SPI `1.5` (`SP14` 6 MHz Touch).
- Safety & power invariant: Never write `GCC` `VOTE2` (`0x00152008`, mapped `PAGE_READONLY`); manage clocks and `BUSARB` through `AeoB` + KMDF `PoFx` + `PowerLease` so all controllers idle in D3 during Modern Standby.

## 2. Touch (`spacewar-ft3680`)

- Transport: [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) drives 10-point multi-touch HID over 6 MHz SPB SPI (`EpiGpi` + `EpiSpi` `\_SB.SP14`) + `GpioInt` IRQ (GPIO81, `PASSIVE_LEVEL`), with display-state sleep/wake (`0xA5=0x03`), DT2W (`0x25` pair / `0x24`), and `EpiSensors` proximity pocket guard (bit-bang fallback retained).
- Firmware & HID rule: Stage `C:\Windows\System32\drivers\Firmware\FT3680\ft3680_fw.bin` on clean 22H2/26H2 installs. Omit HID Tip Pressure (causes Windows shell `combase.dll` fail-fast crashes) and verify tap, release, and long press on any report change.

## 3. Internal Audio & VoLTE (`spacewar-audio`)

- Stock incompatibility: `qcadcm7325.sys` speaks GPR/AudioReach (`adsp_apps`), whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) uses APR (`apr_audio_svc`).
- Transport (`ROOT\EPIAUDIO`): [spacewar-audio](https://github.com/frost-1256/spacewar-audio) PortCls WaveRT driver over `\Device\GLINK` (`apr_audio_svc` Q6APR: `Q6Core`, `Q6AFE`, `Q6ADM`, `Q6ASM` on APPS SMMU `CB22` `PA | (1<<32)`).
- Speakers & earpiece: Dual TFA9873 (`0x34` Left/Top, `0x35` Right/Bottom, GPIO101 active-HIGH reset) over 400 kHz `EpiI2c` with 3-stage integer protection DSP and top-earpiece (`0x34`) Receiver routing.
- Microphones & headset: WCD9385 SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro supporting full-duplex capture and dual-mic stereo (`AMIC3` primary + `AMIC5` secondary; `AMIC1` is silent). USB-C analog headset (`FSA4480` + WCD938x RX, `v1.2.0.0`) awaits hardware validation.
- VoLTE calls: CVD 2.4 Q6Voice (`MVM`/`CVS`/`CVP` passive dual-control on `\\.\EpiAudioVoice`, driven automatically by `epiimsd`) across speaker (`0x34+0x35`) and earpiece (`0x34`).

## 4. ADSP, Power, Qi Wireless & USB-C (`spacewar-port`)

- Cold-boot ADSP (`ACPI\QCOM0A1B`): DSDT `v35+` (`v36`) adds `ADSP._DEP` on `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, enabling cold-boot start (`ConfigFlags=0`) on 22H2/26H2 with `C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,battmgr.jsn}`, `WaitForVolStartupAppComplete=0`, and Class subkey `Interfaces = {PIL_TZ, GLINK}` + `MANU` + `RPE_RestartingClientList`. Keep ADSP disabled on DSDT `≤ v34b`.
- PMIC GLINK & port control: [spacewar-port](https://github.com/frost-1256/spacewar-port) (`EpiPmicGlink` replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` + `EpiPort`) corrects the stock ADSP battery-rate sign and exposes 27ch TSENS temperatures, Qi RX, 5 W Battery Share (with `EpiFlash` kernel boost interlock), VBUS/IBUS telemetry, mA (`6547 mA` max) and 50–100% charge limits, bypass charging, and `UrsCx` USB-C OTG switching.
- Hardware & safety limits: USB-C is USB 2.0 only (no DP Alt-Mode); keep Hibernate OFF (`BugCheck 0x124`, [known-issues.md §1](known-issues.md)); turn Battery Share OFF before connecting a USB-PD charger.

## 5. Wi-Fi & Bluetooth

- Wi-Fi (`WCN6750`): Requires (1) Nothing Phone (1) OEM-signed `wpss.mbn` + `bdwlan.elf` + `regdb.bin` with `WlanFWVer = "00228"` in UTF-16LE `qcwlan7325.inf` (generic Kodiak `00816` blobs fail TZ/PIL verification with WPSS `Code 43` `0xC000009E`), and (2) the `sarv2-allow` patch ([patches/README.md](../patches/README.md)). Automated by [tools/spacewar-kit/](../tools/spacewar-kit/README.md).
- Bluetooth (`BTH0`): Runs over `EpiUart` (`COM2`, `QUP0 SE7`); `Mu-Silicium v38 RELEASE` bundles DSDT `v36` (incl. `v21+` Serial Bus `RevisionID` `2→1` on `BTH0` and `FTSX3680`), clearing Code 10.

## 6. Glyph LEDs, Sensors & Haptics

- Glyph LEDs ([spacewar-glyph](https://github.com/frost-1256/spacewar-glyph)): Awinic AW21018 (`0x20`, 400 kHz `EpiI2c`, GPIO18 EN) exposing a 15-zone Windows Dynamic Lighting VHF `LampArray` (`wiring=7`, `GlobalCurrent=0xA0`, per-channel current cap).
- Sensors ([spacewar-sensors](https://github.com/frost-1256/spacewar-sensors)): FastRPC file server (`EpiSensorRpc`, APPS SMMU `CB38`; require `Services\EpiSensorRpc\Parameters\AutoAttach=1` on 22H2/26H2) + UMDF2 `SensorsCx0102` (`EpiSensors`) for `ICM4x6xx` accel/gyro, `MMC56x3x` uncalibrated mag, and `STK32660` ALS/proximity (360° auto-rotation and pocket guard).
- Haptics ([spacewar-haptics](https://github.com/frost-1256/spacewar-haptics)): PM8350B 170 Hz LRA over SPMI Arbiter v5 (`0x50020000`, `HAP_CFG/PTN` EE0 + read-only `HAP_BOOST` EE3) with `Vrms` and watchdog protection.

## 7. Cameras & Flash (`spacewar-camera`)

- Hardware path: [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash` + `EpiCam` + `EpiCamAvs`) drives Titan CAMCC, CCI0/1, CSIPHY0/2/3, and Lite0 CSID/VFE WM0 (`qcsmmu7325` `CB19` + 64 KiB dedicated header page).
- Capabilities & rule: 3-camera Windows AVStream (Front `IMX471` 16 MP, Rear Wide `IMX766` 50 MP w/ factory QSC, Rear UW `S5KJN1` 50 MP; 4K30 / 1080p60 / 120fps), 3-pass `AK7377`/`DW9800W` AF with mode-switch 3A/VCM resume, damped AE/AWB, and PM8350C Flash/Torch (LED 0 ch 0+3, `EpiPort` boost interlock). Never run `EpiCam` and `EpiCamAvs` simultaneously.

## 8. Under-Display Fingerprint / Windows Hello (`spacewar-fingerprint`)

- Components: [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi` + `SpacewarEngineAdapter.dll` + WinUI 3 `SpacewarFodOverlay.exe` with `TokenUIAccess=1`).
- TrustZone & dual-boot isolation: Loads user-extracted `goodixfp64.mbn` (and unit `persist/goodix/*.so`) via `QcTrEE` `PassThroughService` + `< 4 GiB` SMB; services QSEE FS (`0x0A`/`0x7000`) in kernel mode on Windows NTFS (`FSListener=0`, zero writes to Android `persist`/`userdata`/RPMB); uses `EpiI2cSpb` scoped `QUP1 SE6` wake leases with D0Exit power-down (`IC10` idles in D3).

## 9. Cellular Modem, Phone & Messages (`spacewar-modem` / `spacewar-phone` / `spacewar-messages`)

- Stack: [spacewar-modem](https://github.com/frost-1256/spacewar-modem) (`SpacewarModem` / `epimodemd` boot service, `EpiRmtfsMem` 3-VMID `{HLOS, MSS_MSA, NAV}` w/ XPU guard pages, CoW `epirmtfs.exe`, `EpiIpa` IPA v4.11 PAS 15 w/ `qcsmmu7325` MMUI & active-mode GSI/PoFx F1/P1 collapse, `epiipaqmi.exe`, `EpiMbb` Dual-SIM / QMI `WMS` SMS / 5G NR EN-DC, `epiimsd.exe` `QMI_IMSDCM 0x0302` DSDV VoLTE/SMSoIP + `\\.\EpiAudioVoice`) paired with WinUI 3 [spacewar-phone](https://github.com/frost-1256/spacewar-phone) and [spacewar-messages](https://github.com/frost-1256/spacewar-messages).
- Firmware & safety rules: Stage user-extracted `C:\Windows\System32\drivers\Firmware\EpiModem\spacewar_mpss.mbn`, keep `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot, and never write raw UFS LUN 5 EFS partitions.

## 10. GNSS & NFC (`spacewar-gnss` / `spacewar-nfc`)

- GNSS ([spacewar-gnss](https://github.com/frost-1256/spacewar-gnss) `EpiGnss`): UMDF 2.31 driver replacing `qcgnss.dll` on `ACPI\QCOM0A6C`, publishing `GUID_DEVINTERFACE_GNSS` (`lfsvc`) over MPSS QMI `LOC (0x10 v2)` (`\\.\IPC`) with A-GNSS UTC time and coarse position injection.
- NFC ([spacewar-nfc](https://github.com/frost-1256/spacewar-nfc) `EpiNfc`): UMDF 2.31 + inbox `NfcCx0102` NCI 2.0 driver over `EpiI2cSpb` (`IC10 0x28`, 560 B transfers) + companion SSDT (`ACPI\NXP1001`), exposing `ProximityDevice` and PC/SC `Microsoft IFD 0` (NFC-A ISO-DEP and NFC-F T3T FeliCa).

## 11. Hexagon CDSP / NPU & Venus VPU (`spacewar-cdsp` / `spacewar-venus`)

- Hexagon CDSP / NPU ([spacewar-cdsp](https://github.com/frost-1256/spacewar-cdsp)): `EpiCdsp` GLINK FastRPC (`ACPI\QCOM0AB0`, SMMU `CB25..CB37`, Class subkey `Interfaces` + `RPE_RestartingClientList`) + `EpiNpu` WDDM 2.6 MCDM (`Class=ComputeAccelerator`, `ComputeOnly=1`, `NpuCancelCommand` preemption, DXCore & Task Manager NPU) + 27-export QNN HTP v68 `libcdsprpc.dll` (auto Node-0 telemetry). Requires user-extracted `C:\Windows\System32\drivers\spacewar\spacewar_cdsp.mbn` and FastRPC shells.
- Venus VPU ([spacewar-venus](https://github.com/frost-1256/spacewar-venus) + [akatsuki](https://github.com/frost-1256/akatsuki)): `EpiVenus` (`qcom,venus@aab0000`, ABI v5, cached OPB, `METHOD_OUT_DIRECT`, 4-session H.264/HEVC/VP9 HW decode, H.264/HEVC HW encode via `CB14 CP_NP` + TZ `MP_ASSIGN` `VMID 3→11` ARP) + `EpiVenusMft.dll` (`MF_SA_D3D11_AWARE`) + Akatsuki D3D11VA (`DXGI_FORMAT_NV12`, `ID3D11VideoProcessor`, VP9/H.264/HEVC Main). Requires user-extracted `vpu20_1v.mbn`.

## 12. UFS 3-Layer Storage Guard (`spacewar-ufs-guard` + `UfsGuardDxe`)

- Protection layers: (1) OS `DisableDeleteNotify=1` and `ScheduledDefrag` disabled, (2) Boot-Start KMDF [spacewar-ufs-guard](https://github.com/frost-1256/spacewar-ufs-guard) (`EpiUfsGuard.sys` in `DiskDrive\LowerFilters`, `protectedLunMask=0x3E`) blocking SCSI `UNMAP` and writes to UFS LUN 1–5 (`IsReadOnly=True`), and (3) `Mu-Silicium v38 RELEASE` UEFI `UfsGuardDxe` latching hardware `fPowerOnWPEn=1` on LUN 1–4 before `ExitBootServices`.
- Required OS pairing: `Control\BitLocker\PreventDeviceEncryption=1`, WinRE disabled (`reagentc /disable`), and `HiberbootEnabled=0`.

## 13. Device Manager Unbound Nodes (DSDT `v36` Reference)

| Group | Key ACPI IDs (DSDT name) | Disposition |
|---|---|---|
| Cellular diag & thermal | `QCOM04B4..04BF` / `06D4` (modem thermal), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` (Diag) | Unused (`QCOM0A6A` `IPA` is bound by `EpiIpa`; `QCOM0A1C` `AMSS` stays `ConfigFlags=1` at boot) |
| Replaced by OSS / disabled | `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | Superseded by OSS drivers (`QCOM0A10` bound by `EpiI2cSpb`; `QCOM0A6C` by `EpiGnss`; `QCOM0AB0` by `EpiCdsp`/`EpiNpu`) |
| Debug / stubs | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | Safe to hide via `_STA=0` |
| Pending OSS features | `QCOM06E5` (`SBTD` / ThermalMgr) | Future `EpiThermal` validation target ([oss-roadmap.md](oss-roadmap.md)) |
