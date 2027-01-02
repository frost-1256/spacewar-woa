English | [日本語](known-issues.ja.md)

# Known Issues, Safety Caveats & Recovery

Applies to the **2027-01-02** `spacewar` / Windows 11 **22H2 & 26H2 (`26300.10253`)** baseline (`Mu-Silicium` `v38` + DSDT `v36`).

---

## Active Issues & Hardware Safety Caveats

### 1. Camera (`spacewar-camera`): Still photos turn green & lose focus (`RESOLVED` in `EpiCamAvs v1.0.0.9`, 2026-12-31)
- **Root cause:** Still-pin mode switch (`Launch()` → `Drain()`) stopped the stream (`af_stop()` parked VCM at `Infinity`), wiped 3A/AWB gains back to unity `4096/4096/4096`, and `FOCUSMODE=AUTO` at shutter press restarted AF sweeps from `Position=0`.
- **Fix:** `EpiCamAvs v1.0.0.9` snapshots converged 3A + pre-`af_stop` VCM DAC, resumes via `epc_stream_resume()` across all 3 cameras, preserves locked focus on unchanged-scene `AUTO`/`LOCK`, rebases cross-profile sharpness scores, and gates still capture on AF settlement.

### 2. Low-battery S4 Hibernate crash (`BugCheck 0x124`) & Touch Keyboard suppression
- **S4 Hibernate (`PROVEN`, 2026-12-28):** When the battery drops to critical (~2%) with Hibernate enabled, Windows enters S4 (`SleepInProgress=5`) and `ntoskrnl` scans TrustZone-protected memory, triggering an ARM64 external abort (`ESR=0x96000010`).
  - **Fix:** Keep Hibernate OFF (`powercfg /h off`, `HibernateEnabled=0`) and Critical Battery Action = **Shutdown** (AC & DC); `spacewar-apply.ps1` sets this automatically.
- **Software touch keyboard not popping up:** Windows' inbox `ButtonConverter` exposes `COL01` (virtual Windows-key HID keyboard), `COL02` (Volume), and `COL03` (Power). Disabling **`HID\CONVERTEDDEVICE&COL01` only** (`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`) restores automatic touch-keyboard invocation while keeping Volume and Power intact.

### 3. Cellular Modem (`spacewar-modem`): Boot `AMSS` & Dual-Boot EFS Safety
- **Never write raw UFS LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc`):** `epirmtfs.exe` serves QMI `RMTFS (0x0E)` strictly Copy-on-Write under `%ProgramData%\spacewar-modem\efs\active\` so Android's stock EFS remains untouched.
- **Keep `AMSS` (`ACPI\QCOM0A1C`) `ConfigFlags=1` at boot** during bring-up until `EpiIpa` + `epirmtfs` + `epiipaqmi` are running.

### 4. PMIC Boost Mutual Interlock (Battery Share vs. USB-PD / Rear Flash)
- Plugging in a USB-PD charger or firing the rear LED flash while 5 W reverse wireless charging (`WLS_BOOST_EN=1`) is active can trip an instant PM8350B hardware power-off (`Event 41`, no BSOD).
- Always turn Battery Share OFF before plugging in a charger; `EpiPort v1.0.0.8` ↔ `EpiFlash v1.0.0.3` and `Spacewar Manager` enforce mutual kernel/UI interlocks.

### 5. Servicing & Driver Update Rules (22H2 & 26H2)
- **Never stage `HalExtQCWdogTimer7325.inf` (`HALs\WatchDog`) offline (`PROVEN`, `BugCheck 0x124 / Param1=0x11`):** Staging `HalExtQCWdogTimer7325.inf` from the Kodiak pack via `dism /Add-Driver` registers `SYSTEM\ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B`, matching `Kodiak/CSRT.aml` (`0x17C10000`) so `winload.efi` loads `HalExtQCWdogTimer.dll`. During early `HalInitSystem`, `HalExtQCWdogTimer.dll+0x1140` executes `str wzr, [x9]` to physical `0x17C10008` (`APSS_WDOG_CTL`), which hits Nothing Phone (1)'s TZ/XPU firewall and triggers a Synchronous External Abort (`DFSC=0x10`) → pre-display silent `WHEA_UNCORRECTABLE_ERROR` (`0x124`, `Param1=0x11` `WheaErrSrcTypeSea`).
  - **Prevention / recovery:** Exclude `HALs\WatchDog` before `dism /Add-Driver`. If already staged, delete `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` from the offline `SYSTEM` hive (`spacewar`'s DSDT does not declare `QCOM0A04`, so PnP will not recreate it; `spacewar-apply.ps1` removes it automatically).
- **26H2 `QcTrEE.inf` `specialize` overwrite (~10 s spinning-dots freeze + PMIC `PS_HOLD` power drop, `PROVEN`):** On a clean 26H2 install, first-boot `specialize` re-applies `QcTrEE.inf` and overwrites offline `QcTrEE\Parameters` back to `FSListener=1`, `QseeLogBuffer=1`, and 5 forbidden `SecureServices`. Keep `QcTrEE` `Start=4` through `specialize` (`spacewar-apply.ps1 -DeferQcTrEE`), then re-apply safe `QcTrEE\Parameters` (`FSListener=0`, `QseeLogBuffer=0`, `RegisterShmBridge=1`, exact 3 `SecureServices`) and `Start=3` post-specialize.
- **WPSS `Code 43` (`0xC000009E`) & missing WCN6750 from generic Kodiak `00816` firmware (`PROVEN`):** Generic Kodiak `qcwlan7325` (`WlanFWVer=00816`, generic `wpss.mbn`/`bdwlan.elf`/`regdb.bin`) outranks Nothing Phone (1)'s `WlanFWVer=00228` OEM-signed `wpss.mbn` package and fails TZ/PIL verification. Delete any generic `qcwlan7325` package and bind the `sarv2-allow`-patched `spacewar` `00228` package.
- **ADSP/CDSP `Code 43` (`CM_PROB_FAILED_POST_START`) & missing auto-rotation on 26H2 (`PROVEN`):** If `qcsubsys_ext_{adsp,cdsp}7325.inf` are staged while `QCOM0A1B`/`QCOM0AB0` are disabled (`ConfigFlags=1`), their Class subkeys miss `Interfaces`, `MANU` (ADSP), and `RPE_RestartingClientList`. Also ensure `QCOM0A1B` `WaitForVolStartupAppComplete=0`, `C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}`, and `Services\EpiSensorRpc\Parameters\AutoAttach=1` (required for accelerometer / auto-rotation / light sensor).
- **Live `Epinephrine` update (`BugCheck 0x10E`):** Running `devcon update` against an active `Epinephrine` display driver while DWM is running can trigger `VIDEO_MEMORY_MANAGEMENT_INTERNAL` (`0x10E`). Stage the new package in DriverStore, update references (or apply offline), and reboot cleanly.
- **Protected DriverStore files:** Replace offline via USB gadget mode only (phone Windows stopped). Keep `bcdedit /debug off` outside active WinDbg sessions.
- **Unclocked MMIO / `GCC VOTE2`:** Never read/write unclocked LPASS/QUP registers or write `GCC` `VOTE2` (`0x00152008`, owned by `qcpep7325` under a private lock) — triggers `WHEA_UNCORRECTABLE_ERROR` (`0x124`).

---

## Recovery Procedures

### A. Restoring `ConfigFlags=1` Offline (`SYSTEM` Hive)

`pnputil /enable-device` clears a device's `ConfigFlags` to `0` persistently across reboots. If an experimental device (e.g. legacy `qcdxkm7325` `ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0` or `AMSS`) causes a boot freeze, shut down Windows, expose the Windows partition in U-Boot/UEFI USB gadget mode (example `W:`), and restore `ConfigFlags=1` from an elevated PC prompt:

```bat
copy W:\Windows\System32\config\SYSTEM W:\Windows\System32\config\SYSTEM.pre-recovery
reg load HKLM\PhoneSystem W:\Windows\System32\config\SYSTEM
reg query HKLM\PhoneSystem\Select
```

Confirm the active control set (typically `ControlSet001`), restore `ConfigFlags=1`, unload, and reload once to verify persistence before ejecting:

```bat
reg add "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags /t REG_DWORD /d 1 /f
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg unload HKLM\PhoneSystem
```

Keep recovery backups outside git. On a running phone, always verify `ConfigFlags = 0x1` after disabling an experimental device before rebooting.

### B. Capturing Early-Boot Crashes (`DedicatedDumpFile`)

Pre-pagefile bugchecks leave no dump by default. To capture them, add these values to the offline `SYSTEM` hive under `ControlSet001\Control\CrashControl`, then retrieve `C:\DedicatedDump.sys` offline via gadget mode (or a SYSTEM-context copy):

```text
DedicatedDumpFile    (REG_SZ)    = C:\DedicatedDump.sys
DumpFileSize         (REG_DWORD) = 1024          ; MB
CrashDumpEnabled     (REG_DWORD) = 2             ; kernel dump
AlwaysKeepMemoryDump (REG_DWORD) = 1
```

---

## Resolved Historical Crashes (Reference)

1. **`BugCheck 0x101` (`CLOCK_WATCHDOG_TIMEOUT` — RESOLVED 2026-12-25):**
   - **Root cause (`PROVEN`):** `Mu-Silicium`'s GICv3 `IRM=1` errata stub (`ShellCode.h`, patching `nt!HalpGic3RequestInterrupt+0xEC`) clobbered callee-saved `x20/x21/x22` and returned `w21 = 0`, causing `nt!HalpInterruptSendIpi` to skip `msr daifclr, #2` and leave `DAIF.I = 1`, deadlocking concurrent `KeFlushProcessWriteBuffers` callers.
   - **Fix:** `Mu-Silicium` `main` (`200bed8`+) switched the 18 stub words to scratch `x11/x12/w13`. All 8 cores run cleanly (`numproc=4` is obsolete).
2. **ADSP / WPSS Boot `BugCheck 0x0A` (`IRQL_NOT_LESS_OR_EQUAL` — RESOLVED 2026-11-07 / 2026-12-27):**
   - **Root cause (`PROVEN`):** `qcsubsys7325.sys` waited at RVA `0x4B214` on an uninitialized QMI mutex (`image+0x76568`) before `SSDD` (`QCOM0A20`) registered and ran initializer `0x48210`.
   - **Fix:** `Silicium-ACPI` DSDT `v35+` adds `_DEP` on `SSDD` (and `ADSP`'s full dependency list excluding uninstalled `ARPC`), paired with stock reassembled `spacewar_adsp.mbn` + `battmgr.jsn`. *(On older DSDTs `≤ v34b`, keep ADSP `ConfigFlags=1`.)*
3. **Transient Post-Sign-In UI Stall (`SlowSubmit` — RESOLVED in `Epinephrine v20.0.2.196`):**
   - **Root cause & fix:** Removed 5× synchronous `ZwFlushKey` calls per TLB flush on the GPU owner thread, added a persistent on-disk `VkPipelineCache`, and hardened GX readiness/ISR handling (`0` stalls observed).

See [install.md](install.md) for the safe baseline and [display-investigation.md](display-investigation.md) for the closed legacy `qcdxkm7325` display-noise archive.
