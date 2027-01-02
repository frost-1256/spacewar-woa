English | [日本語](known-issues.ja.md)

# Known Issues, Safety Caveats & Recovery

Applies to the 2027-01-02 `spacewar` / Windows 11 ARM64 22H2 (`22621.4317`) & 26H2 (`26300.10253`) baseline (`Mu-Silicium v38 RELEASE` + DSDT `v36`).

---

## Active Issues & Hardware Safety Caveats

### 1. Low-Battery S4 Hibernate Crash (`BugCheck 0x124`) & Touch Keyboard Suppression
- S4 Hibernate (`BugCheck 0x124`): Entering S4 (`SleepInProgress=5`) at critical battery causes `ntoskrnl` to scan TrustZone-protected memory (`ESR=0x96000010`). Keep Hibernate OFF (`powercfg /h off`, `HibernateEnabled=0`) and Critical Battery Action = `Shutdown` on AC & DC (`spacewar-apply.ps1` enforces this).
- Touch keyboard suppressed: Inbox `ButtonConverter` exposes virtual HID keyboard `HID\CONVERTEDDEVICE&COL01`. Disable `COL01` only via `spacewar-apply.ps1 -DisableVirtualButtonKeyboard` so Volume (`COL02`) and Power (`COL03`) stay intact.

### 2. Cellular Modem (`spacewar-modem`): Boot `AMSS` & Dual-Boot EFS Safety
- Never write raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc`); `epirmtfs.exe` serves QMI `RMTFS (0x0E)` strictly Copy-on-Write under `%ProgramData%\spacewar-modem\efs\active\`, leaving Android's stock EFS untouched.
- Keep `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot until `EpiIpa`, `epirmtfs`, and `epiipaqmi` are running.

### 3. PMIC Boost Mutual Interlock (Battery Share vs. USB-PD / Rear Flash)
- Plugging in a USB-PD charger or firing the rear LED flash while 5 W Battery Share (`WLS_BOOST_EN=1`) is active can trip an immediate PM8350B hardware power-off (`Event 41`, no BSOD). Turn Battery Share OFF before connecting a charger (`EpiPort v1.0.0.8` ↔ `EpiFlash v1.0.0.3` and `Spacewar Manager` enforce kernel/UI interlocks).

### 4. Servicing & Driver Update Rules (22H2 & 26H2)
- Exclude `HalExtQCWdogTimer7325.inf` (`HALs\WatchDog`, pre-display `BugCheck 0x124 / Param1=0x11`): Staging this INF registers `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` (matching `CSRT.aml` `0x17C10000`), causing `HalExtQCWdogTimer.dll` to write TZ-protected `APSS_WDOG_CTL` (`0x17C10008`) during `HalInitSystem`. Exclude `HALs\WatchDog` before `dism /Add-Driver`, or delete `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` offline (`spacewar-apply.ps1` removes it automatically).
- 26H2 `QcTrEE.inf` `specialize` overwrite (~10 s boot freeze + PMIC `PS_HOLD` power drop): Clean 26H2 first-boot `specialize` resets `QcTrEE\Parameters` to `FSListener=1`, `QseeLogBuffer=1`, and 5 forbidden `SecureServices`. Pass `-DeferQcTrEE` offline (`QcTrEE Start=4`) through `specialize`/OOBE, then run `spacewar-apply.ps1 -Local` to restore `FSListener=0`, `QseeLogBuffer=0`, `RegisterShmBridge=1`, the exact 3 `SecureServices`, and `Start=3`.
- WPSS `Code 43` (`0xC000009E`) from generic Kodiak `00816` firmware: Generic `qcwlan7325` (`WlanFWVer=00816`) outranks Nothing's OEM-signed `WlanFWVer=00228` (`wpss.mbn`/`bdwlan.elf`/`regdb.bin`) and fails TZ/PIL verification. Remove generic `qcwlan7325` packages and bind the `sarv2-allow`-patched `spacewar` `00228` package.
- ADSP/CDSP `Code 43` (`CM_PROB_FAILED_POST_START`) & missing auto-rotation: Staging `qcsubsys_ext_{adsp,cdsp}7325.inf` while `QCOM0A1B`/`QCOM0AB0` have `ConfigFlags=1` skips Class subkeys (`Interfaces`, `MANU` on ADSP, `RPE_RestartingClientList`). Verify those keys plus `QCOM0A1B` `WaitForVolStartupAppComplete=0`, `C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}`, and `Services\EpiSensorRpc\Parameters\AutoAttach=1`.
- Live `Epinephrine` update (`BugCheck 0x10E`): Do not run `devcon update` against an active `Epinephrine` display driver while DWM is running; stage the package in DriverStore, update references (or apply offline), and reboot.
- Protected DriverStore & kernel debug: Replace protected DriverStore files offline via USB gadget mode only (phone Windows stopped); keep `bcdedit /debug off` outside active WinDbg sessions.
- Unclocked MMIO & `GCC VOTE2`: Never access unclocked LPASS/QUP registers or write `GCC` `VOTE2` (`0x00152008`, privately locked by `qcpep7325`) — triggers `BugCheck 0x124`.

---

## Recovery Procedures

### A. Restoring `ConfigFlags=1` Offline (`SYSTEM` Hive)

`pnputil /enable-device` clears `ConfigFlags` to `0` persistently. If an experimental device (e.g. legacy GPU `ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0` or `AMSS`) causes a boot freeze, stop Windows, expose the Windows volume via U-Boot/UEFI USB gadget mode (example `W:`), and restore `ConfigFlags=1` from an elevated PC prompt:

```bat
copy W:\Windows\System32\config\SYSTEM W:\Windows\System32\config\SYSTEM.pre-recovery
reg load HKLM\PhoneSystem W:\Windows\System32\config\SYSTEM
reg query HKLM\PhoneSystem\Select
```

Confirm the active control set (typically `ControlSet001`), set `ConfigFlags=1`, verify, and unload:

```bat
reg add "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags /t REG_DWORD /d 1 /f
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg unload HKLM\PhoneSystem
```

Keep hive backups outside git, and always verify `ConfigFlags = 0x1` before rebooting after disabling an experimental device.

### B. Capturing Early-Boot Crashes (`DedicatedDumpFile`)

Pre-pagefile bugchecks write no dump by default. Add these values under `ControlSet001\Control\CrashControl` in the offline `SYSTEM` hive, then retrieve `C:\DedicatedDump.sys` offline via gadget mode:

```text
DedicatedDumpFile    (REG_SZ)    = C:\DedicatedDump.sys
DumpFileSize         (REG_DWORD) = 1024          ; MB
CrashDumpEnabled     (REG_DWORD) = 2             ; kernel dump
AlwaysKeepMemoryDump (REG_DWORD) = 1
```

---

## Resolved Historical Issues (Reference)

1. `BugCheck 0x101` (`CLOCK_WATCHDOG_TIMEOUT`, fixed in `Mu-Silicium` `200bed8`+): GICv3 `IRM=1` errata stub clobbered callee-saved `x20–x22` leaving `DAIF.I=1`; switched stub registers to scratch `x11/x12/w13` (all 8 cores active; `numproc=4` obsolete).
2. ADSP / WPSS Boot `BugCheck 0x0A` (fixed in DSDT `v35+`): `qcsubsys7325.sys` waited on an uninitialized QMI mutex before `SSDD` (`QCOM0A20`) initialized; resolved via `_DEP` ordering + `spacewar_adsp.mbn` + `battmgr.jsn` (keep ADSP `ConfigFlags=1` on DSDT `≤ v34b`).
3. Post-Sign-In UI Stall (`SlowSubmit`, fixed in `Epinephrine v20.0.2.196`): Removed synchronous `ZwFlushKey` calls during GPU TLB flushes and added persistent on-disk `VkPipelineCache`.
4. Camera Still-Photo Green Tint & Shutter Blur (fixed in `EpiCamAvs v1.0.0.9`): Still-pin mode switches reset 3A/AWB gains and parked VCM at infinity (`af_stop()`); fixed by snapshotting and resuming converged 3A + VCM DAC via `epc_stream_resume()` and gating shutter capture on AF settlement.

See [install.md](install.md) for the safe baseline and [display-investigation.md](display-investigation.md) for the archived legacy `qcdxkm7325` display investigation.
