# Tier 9 Technical Specification: Full Independent Open-Source Replacement of `qcpep7325.sys` (`EpiPep.sys` — Windows 11 ARM64 Platform Extension Plugin for SM7325 / Nothing Phone (1))

**Target Platform**: Nothing Phone (1) (`spacewar`, Qualcomm Snapdragon 778G+ / SM7325 / Kodiak / `yupik` / `sc7280`-family), Windows 11 ARM64  
**Scope**: Strictly read-only architectural and implementation-ready specification for `EpiPep.sys` (independent clean-room WDM/KMDF Platform Extension Plugin replacing `qcpep7325.sys`).  
**Verification Discipline**: Every physical address, GUID, RVA, ACPI table field, and WDK contract below is grounded in local workspace artifacts and Linux mainline `sc7280`/`yupik` reference drivers. Every hardware detail not yet directly observed on live Spacewar silicon is explicitly tagged `[UNVERIFIED ON LIVE HW]`.

---

## 0. Primary Evidence Inventory

| Artifact / Source | Exact Path / Reference | Key Facts Grounded |
|---|---|---|
| Stock PEP binary | `silicium/woa-kodiak/Drivers/SOC/PowerManagement/qcpep7325.sys` (`2,744,448` B, SHA-256 `FDE4D75443101F3771692F15224CDA13B8EF7C4B3E571ACC44E6BFBB7AA27071`) | `PoFxRegisterPluginEx` call (`0x25d558`), 26 DPM handlers (`0x1be9e0`), 23 PPM handlers (`0x1beca0`), `AcceptAcpiNotification == NULL`, 10 device interfaces, 8 query interfaces, 4 `PoFxPowerControl` GUIDs, 28 GDSC phys addresses (`0x1cef80..0x1cf8c8`), 32 BCMs (`0x1e1b90..0x1e1c88`), `APPS_RSC_DRV2` (`0x1d1060`), `EPSS` (`0x1bdc08..0x1bdc38`), `TZT_ASM` (`0x19e000`), `cmd_db` lookup (`0x156230`/`0x156468`) |
| Stock PEP INF | `silicium/woa-kodiak/Drivers/SOC/PowerManagement/qcpep.wd7325.inf` | `ACPI\QCOM0A17`, `SUBSYS_IDP07325`, `StartType=0`, `LoadOrderGroup=Base`, `PrefBigCpus=0x7546`, `EnableDirectedPStateFeatures=1`, `DomainCoordinationType=2` (`HW_ALL`), 12 registry `AeoB` resource keys + `LVDD`/`LPDC`, `PPMSettings-7325Profiles.wd.ppkg` |
| 71 Stock SM7325 `.sys` binaries | `silicium/woa-kodiak/Drivers/**/*.sys` | Exhaustive binary cross-reference of every `qcpep7325.sys` GUID and `PoFx*` import across the entire stock driver stack |
| Spacewar Device Tree | `silicium/build-vm/Resources/DTBs/spacewar.dts` | `cmd_db@80860000` (`0x20000`), `apps_rsc@18200000` (DRV2 `0x18220000`, `tcs-offset=0xd00`, IRQ SPI 5, 2/3/3/0 TCS), `disp_rsc@af20000`, 5 CCs (`GCC`/`GPUCC`/`VIDEOCC`/`CAMCC`/`DISPCC`), `APSSCC`/`MCCC`, `EPSS` (`0x18591000..3000`, `lut-row-size=4`, SPIs `0x1e`/`0x1f`/`0x13`), `PDC` (`0x0b220000`), 48 RPMh regulators, `qcom,lpm-levels` PSCI params, sleep stats (`0x0b221200`, `0x0c3f0000`, `0x0c300000`), `protected-clocks` |
| Spacewar ACPI Tables | `silicium/opus-session/work/dsdt_v30/DSDT.dsl`, `silicium/build-vm/Silicium-ACPI/Silicon/Qualcomm/Kodiak/Decompiled/FACP.dsl` | `Device (PEP0)` (`_HID="QCOM0A17"`, `_CID="PNP0D80"`, 11 `_CRS` IRQs, `INTR`, `PPPP`, `_DSM`), `SYSM`/`CLUS`/`CPU0..7` `_LPI` states, `FACP` (`Hardware Reduced=1`, `Low Power S0 Idle=1`, `PSCI Compliant=1`, `SMC` mode) |
| Windows WDK 10.0.28000.0 | `<EWDK>\Include\10.0.28000.0\km\pepfx.h`, `pep_x.h` | `PEP_INFORMATION` (`V3` vs `V2`), `PEP_KERNEL_INFORMATION_STRUCT_V3` (`0x60` B) vs `V2` (`0x58` B), `PoFxRegisterPluginEx`, `PEP_DPM_*`, `PEP_NOTIFY_PPM_*`, `PEP_NOTIFY_ACPI_*`, `PO_FX_CORE_DEVICE` |
| Local QUP / SMMU / Touch Audits | `spacewar-qup/build/REPORT_QUP_POFX_CONTRACT.md`, `REPORT_STAGE2D_UART_1008.md`, `REPORT_STAGE2E_ZERO_VOTE_RMW.md`, `scratch/REPORT_STAGE2D_30S_SERROR_AUDIT.md`, `scratch/SMMU_PEP_CAMERA_DMA_SPEC.md`, `harvest/claude_prompt_pep.md`, `claude_prompt_rpmh2.md` | `AeoB` binary wire format, `0x00152008` `VOTE2` 29-clock race, QUP `BUSARB` tuples, UART P-state `0x14E` trap, MMSS NoC QoS (`0x01750000`/`0x01750180`), FT3680 `ldoc3`/`ldoc8` rail drop root cause |
| Linux Mainline Reference | `drivers/clk/qcom/{gcc,dispcc,gpucc,videocc,camcc}-sc7280.c`, `drivers/soc/qcom/{cmd-db,rpmh-rsc,rpmh}.c`, `drivers/regulator/qcom-rpmh-regulator.c`, `drivers/interconnect/qcom/sc7280.c`, `drivers/cpufreq/qcom-cpufreq-hw.c`, `drivers/cpuidle/cpuidle-psci.c` | Register bitfields, RCG2/Lucid-5LPE PLL/GDSC programming sequences, RSC v2.7 TCS state machine, VRM/ARC/BCM encoding, EPSS LUT/DVFS offsets |

---

## 1. Windows PEP Architecture & Boot Contract (`pepfx.h` / `PoFxRegisterPluginEx`)

### 1.1 ACPI Identity, INF Service Configuration, and Boot Ordering

> **Important Identity Correction**: On SM7325 / Kodiak (`spacewar`), the DSDT PEP node is **`ACPI\QCOM0A17`** (with `_CID = "PNP0D80"`, Windows-compatible System Power Management Controller), **not** `ACPI\QCOM0A00`. In `dsdt_v30/DSDT.dsl:231`, `Name (PSUB, "IDP07325")` causes Windows ACPI to generate the subsystem-qualified hardware ID `ACPI\VEN_QCOM&DEV_0A17&SUBSYS_IDP07325`, which matches `[PEP_Device_IDP07325]` in `qcpep.wd7325.inf:52`.

- **INF Service Contract** (`qcpep.wd7325.inf:206-214`):
  - `ServiceType = 1` (`SERVICE_KERNEL_DRIVER`)
  - `StartType = 0` (`SERVICE_BOOT_START`) — loaded by `winload.efi` into the boot-start driver image list so `DriverEntry` executes during Phase 0/1 I/O init, **before** PnP enumerates dependent ACPI devices that declare `_DEP (\_SB.PEP0)` (e.g., `UFS0`, `USB0`, `QUP0/1` `I2C2`/`IC10`/`UARD`/`UAR8`/`SP14`, `MMU0`, `GPU0`, `ADSP`, `AMSS`, `WPSS`, `PCI0`).
  - `ErrorControl = 1` (`SERVICE_ERROR_NORMAL`)
  - `LoadOrderGroup = Base` (Windows also supports `System Bus Extender`; `Base` starts even earlier in the boot-start order, matching stock `qcpep7325.sys`).
  - **Multiple Hardware IDs bound to `qcpep.wd7325.inf`**: Notice `qcpep.wd7325.inf:31-52` also binds `ACPI\QCOM0A58..0ACB` (17 virtual TSENS / ADC / BCL / PMIC thermal sensor PDOs) to `qcpep`. In `EpiPep.sys`, `EvtDriverDeviceAdd` MUST inspect the Hardware ID (`ACPI\QCOM0A17` / `PNP0D80` vs thermal sensor child IDs) and only perform master PEP initialization (`PoFxRegisterPluginEx` + MMIO mapping) on the primary `PEP0` FDO (`QCOM0A17`), either ignoring or trivially starting thermal stub PDOs in Stage 1.

- **ACPI `Device (PEP0)` `_CRS` Resource Map** (`dsdt_v30/DSDT.dsl:3032-3081`):
  `PEP0` declares **0 MMIO regions** and **11 GIC Interrupts** in `_CRS`. MMIO regions are mapped via `MmMapIoSpaceEx(..., PAGE_READWRITE | PAGE_NOCACHE)` from `EpiPep`'s static SM7325 SoC table (cross-checked against `PEP0.INTR` method values):

| `_CRS` Index | ACPI GSI (Hex / Dec) | GIC SPI (`GSI - 32`) | Trigger / Polarity | SM7325 Hardware Source | Stage Needed |
|---:|---:|---:|---|---|---|
| 0–3 | `0x21A, 0x21C, 0x21B, 0x21D` (`538..541`) | `506..509` | Level, ActiveHigh, ExclusiveAndWake | TSENS0/1 & Thermal/BCL PDC wake interrupts (`LPDC` in INF) | Stage 2/3 |
| **4** | **`0x0025` (`37`)** | **`5`** | **Level, ActiveHigh, Exclusive** | **`apps_rsc` (`0x18220000`) DRV2 HLOS TCS Completion IRQ** (`spacewar.dts:2189`) | **Stage 1 (Critical)** |
| **5** | **`0x003E` (`62`)** | **`30` (`0x1e`)** | **Level, ActiveHigh, Exclusive** | **`EPSS` Domain 0 (`0x18591000`, Silver CPU 0–3) `dcvsh0_int`** (`spacewar.dts:1187`) | **Stage 2** |
| **6** | **`0x003F` (`63`)** | **`31` (`0x1f`)** | **Level, ActiveHigh, Exclusive** | **`EPSS` Domain 1 (`0x18592000`, Gold CPU 4–6) `dcvsh1_int`** (`spacewar.dts:1187`) | **Stage 2** |
| **7** | **`0x0033` (`51`)** | **`19` (`0x13`)** | **Level, ActiveHigh, Exclusive** | **`EPSS` Domain 2 (`0x18593000`, Prime CPU 7) `dcvsh2_int`** (`spacewar.dts:1187`) | **Stage 2** |
| 8–10 | `0x265` (`613`), `0x10D` (`269`), `0x113` (`275`) | `581, 237, 243` | Edge, ActiveHigh, Exclusive | AOP / IPCC / Subsystem sleep / thermal mitigation notifications `[UNVERIFIED ON LIVE HW]` | Stage 3 |

- **ACPI `FACP` / `FADT` Flags** (`Kodiak/Decompiled/FACP.dsl:88-115`):
  - `Hardware Reduced (V5) = 1`, `Low Power S0 Idle (V5) = 1` (Modern Standby / S0ix enabled).
  - `ARM Boot Arch Flags = 0x0001`: **`PSCI Compliant = 1`**, **`Must use HVC for PSCI = 0`** (all PSCI calls use `SMC #0`!).

### 1.2 `PoFxRegisterPluginEx` Registration Contract (`pepfx.h` vs `qcpep7325.sys`)

In Windows 11 ARM64 WDK (`pepfx.h:1451-1510`), a modern PEP registers with the Power Manager (`ntoskrnl!PopFx`) during `EvtDevicePrepareHardware` (or `DriverEntry` / `EvtDriverDeviceAdd` — stock `qcpep7325.sys` registers in `EvtDevicePrepareHardware` at `RVA 0x25d480..0x25d560` after mapping MMIO and connecting DRV2 IRQ):

```c
// <EWDK>\Include\10.0.28000.0\km\pepfx.h
typedef struct _PEP_INFORMATION {
    USHORT Version;                                    // PEP_INFORMATION_V3 (3) [stock qcpep uses V2 (2)]
    USHORT Size;                                       // sizeof(PEP_INFORMATION) == 0x20
    PPEPCALLBACKNOTIFYDPM AcceptDeviceNotification;    // <= DISPATCH_LEVEL
    PPEPCALLBACKNOTIFYPPM AcceptProcessorNotification; // <= HIGH_LEVEL (optional, NULL disables PPM)
    PPEPCALLBACKNOTIFYACPI AcceptAcpiNotification;     // <= HIGH_LEVEL (NULL in qcpep7325.sys!)
} PEP_INFORMATION, *PPEP_INFORMATION;

typedef struct _PEP_KERNEL_INFORMATION_STRUCT_V3 {
    USHORT Version;                                    // PEP_KERNEL_INFORMATION_V3 (3) [stock qcpep uses V2 (2)]
    USHORT Size;                                       // sizeof == 0x60 [V2 == 0x58]
    POHANDLE Plugin;                                   // OUT: opaque handle returned by PoFx
    PPOFXCALLBACKREQUESTWORKER RequestWorker;          // Request asynchronous PEP_DPM_WORK (0x0D) callback
    PPOFXCALLBACKENUMERATEUNMASKEDINTERRUPTS EnumerateUnmaskedInterrupts; // <= HIGH_LEVEL
    PPOFXCALLBACKPROCESSORHALT ProcessorHalt;          // <= HIGH_LEVEL (only if implementing PPM_IDLE_EXECUTE)
    PPOFXCALLBACKREQUESTINTERRUPT RequestInterrupt;    // <= HIGH_LEVEL
    PPOFXCALLBACKCRITICALRESOURCE TransitionCriticalResource; // <= HIGH_LEVEL (clock/GIC/timer core devices)
    PPOFXCALLBACKPROCESSORIDLEVETO ProcessorIdleVeto;  // Runtime processor idle state veto
    PPOFXCALLBACKPLATFORMIDLEVETO PlatformIdleVeto;    // Runtime platform idle state veto
    PPOFXCALLBACKUPDATEPROCESSORIDLESTATE UpdateProcessorIdleState;
    PPOFXCALLBACKUPDATEPLATFORMIDLESTATE UpdatePlatformIdleState;
    PPOFXCALLBACKREQUESTCOMMON RequestCommon;          // PEPv3 only (e.g., PEP_PPM_REQUEST_ALLOCATE_VETO_REASONS)
} PEP_KERNEL_INFORMATION_STRUCT_V3;

NTSTATUS status = PoFxRegisterPluginEx(&pepInfo, PEP_FLAG_WORKER_CONCURRENCY /* 1 */, &kernelInfo);
```

- **Note on `AcceptWork` and `AcceptCriticalResource`**:
  - Windows `PEP_INFORMATION` has **3** top-level callback pointers (`AcceptDeviceNotification`, `AcceptProcessorNotification`, `AcceptAcpiNotification`).
  - Asynchronous PEP work ("AcceptWork") is delivered via **`PEP_DPM_WORK` (`0x0D`)** inside `AcceptDeviceNotification`, triggered whenever the PEP calls `g_KernelInfo.RequestWorker(g_KernelInfo.Plugin)`. Setting `Flags = PEP_FLAG_WORKER_CONCURRENCY` (`1`) allows Windows to issue concurrent `PEP_DPM_WORK` callbacks across CPUs (the PEP must drain its work queue safely under a lock).
  - Critical resources ("AcceptCriticalResource") are handled via **`g_KernelInfo.TransitionCriticalResource(DeviceHandle, Component, Active)`** for core devices registered with `PoFxRegisterCoreDevice` (`PO_FX_CORE_DEVICE` — e.g., GIC, arch timers, core clocks).
- **Exact Stock `qcpep7325.sys` Registration (`RVA 0x25d480..0x25d560`)**:
  - `Version = 2`, `Size = 0x20`, `Flags = 1` (`PEP_FLAG_WORKER_CONCURRENCY`), `KernelInfo` at `0x1fe410` (`Version = 2`, `Size = 0x58`).
  - `AcceptDeviceNotification = RVA 0x0765f0`
  - `AcceptProcessorNotification = RVA 0x089060` (gated by a registry/config feature flag at `0x25d508`)
  - **`AcceptAcpiNotification = NULL`** (Qualcomm delegates PCIe ACPI PEP proxy to a separate driver, `qcppx7280.sys`).
- **Recommendation for `EpiPep.sys`**: Include `<pepfx.h>` (WDK 10.0.28000.0) and register with **`PEP_INFORMATION_V3`** (`Version = 3`, `Size = 0x20`) + **`PEP_KERNEL_INFORMATION_V3`** (`Version = 3`, `Size = 0x60`), `AcceptAcpiNotification = NULL` (unless later absorbing `qcppx7280.sys`), and `Flags = PEP_FLAG_WORKER_CONCURRENCY`.

### 1.3 Complete Binary Audit of `qcpep7325.sys` Standard Notifications

#### A. `AcceptDeviceNotification` (`PEP_DPM_*`) — Exact 26-Entry Dispatch Table (`RVA 0x1be9e0`)

`AcceptDeviceNotification` (`0x0765f0`) bounds-checks `Notification < 0x29`, looks up `{ ULONG Id; ULONG Pad; PFN Handler; }` at `0x1be9e0 + Notification * 16`, and returns `FALSE` for NULL slots:

| ID | WDK Constant (`pepfx.h`) | `qcpep7325` RVA | Role in `qcpep7325.sys` | `EpiPep.sys` Requirement |
|---:|---|---|---|---|
| `0x01` | `PEP_DPM_PREPARE_DEVICE` | `0x076aa0` | Matches `DeviceId` (`\_SB.xxx`) against loaded resource DB (registry + dynamic `AeoB`); sets `DeviceAccepted = TRUE` if known | **Stage 1 (Required)** |
| `0x02` | `PEP_DPM_ABANDON_DEVICE` | `0x077790` | Releases pre-registration tracking if device start aborted | **Stage 1 (Required)** |
| `0x03` | `PEP_DPM_REGISTER_DEVICE` | `0x0781b0` | Verifies component count matches DB, allocates `PEPHANDLE`, binds `KernelHandle`, sets `DeviceAccepted = PepDeviceAccepted (2)` | **Stage 1 (Required)** |
| `0x04` | `PEP_DPM_UNREGISTER_DEVICE` | `0x0793a0` | Tears down device handle and releases lingering clock/rail/BCM votes | **Stage 1 (Required)** |
| `0x05` | `PEP_DPM_DEVICE_POWER_STATE` | `0x0572b0` | Executes `DSTATE 0` (`PowerDeviceD0`, `Complete == FALSE`) before driver `D0Entry`, and `DSTATE 3` (`PowerDeviceD3`, `Complete == TRUE`) after driver `D0Exit` | **Stage 1 (Required)** |
| `0x0D` | `PEP_DPM_WORK` | `0x079f90` | Drains async completions (`PepWorkCompleteIdleState`, `PepWorkCompletePerfState`, `PepWorkRequestPowerControl`) | **Stage 1 (Required)** |
| `0x0E` | `PEP_DPM_POWER_CONTROL_REQUEST` | `0x083480` | Handles `PoFxPowerControl` GUIDs (notably UART P-state `{3404daac-...}`, Display `{c9a3994a-...}`) | **Stage 1 (Required)** |
| `0x0F` | `PEP_DPM_POWER_CONTROL_COMPLETE` | `0x087b20` | Completion callback for PEP-initiated `PepWorkRequestPowerControl` | Stage 2 |
| `0x10` | `PEP_DPM_SYSTEM_LATENCY_UPDATE` | `0x004730` | Records OS system latency tolerance (used to gate deep LPI states) | Stage 1 (stub `TRUE`) / Stage 3 |
| `0x13` | `PEP_DPM_NOTIFY_COMPONENT_IDLE_STATE` | `0x067240` | Executes `FSTATE 0` (before driver notified) and `FSTATE 1..N` (after driver notified); sets `Completed = TRUE` synchronously or queues `PEP_DPM_WORK` | **Stage 1 (Required)** |
| `0x15` | `PEP_DPM_REGISTER_DEBUGGER` | `0x07ae00` | Pins debugger device (`GBDL` `\_SB.UARD` / `\_SB.USB1`) clocks/BCMs | Stage 1 (keep-alive) |
| `0x19` | `PEP_DPM_REGISTER_CRASHDUMP_DEVICE` | `0x031e70` | Registers `PowerOnDumpDeviceCallback` for UFS (`\_SB.UFS0`) crashdump bring-up | Stage 2 |
| `0x1A` | `PEP_DPM_DEVICE_IDLE_CONSTRAINTS` | `0x06f050` | Reports minimum D-state required for each platform idle state (DRIPS blocker) | Stage 3 (DRIPS) |
| `0x1B` | `PEP_DPM_COMPONENT_IDLE_CONSTRAINTS` | `0x06f250` | Reports minimum F-state per component for platform idle (DRIPS blocker) | Stage 3 (DRIPS) |
| `0x1C`–`0x22` | `PEP_DPM_QUERY/REGISTER/REQUEST_COMPONENT_PERF_*` | `0x0c5220..0x0ce970` | Standard Windows PoFx Component P-state sets (used by `qcspi`/`EpiSpi` `SP14` 48 MHz DFS, `qccamplatform` RT/CAMNOC sets 3 & 4, `qcdxkm`) | **Stage 1 (SPI/QUP)** / Stage 2 |
| `0x24`–`0x28` | `PEP_DPM_QUERY_SOC_SUBSYSTEM_*` | `0x0178b0..0x018720` | Reports subsystem (`ADSP`, `CDSP`, `MPSS`, `WPSS`) DRIPS blocking times from `rpmh-master-stats@0x0B221200` for `powercfg /sleepstudy` | Stage 3 |

*(Explicitly unimplemented in `qcpep7325.sys`: `0x12 PEP_DPM_DEVICE_STARTED`, `0x23 PEP_DPM_QUERY_DEBUGGER_TRANSITION_REQUIREMENTS`, and all legacy Win8 `0x06..0x0C, 0x11, 0x14, 0x18`.)*

#### B. `AcceptProcessorNotification` (`PEP_NOTIFY_PPM_*`) — Exact 23-Entry Dispatch Table (`RVA 0x1beca0`)

`AcceptProcessorNotification` (`0x089060`) bounds-checks `Notification < 0x2C` and dispatches via `0x1beca0 + Notification * 16`:

| ID | WDK Constant (`pepfx.h`) | `qcpep7325` RVA | Role in `qcpep7325.sys` | `EpiPep.sys` Requirement |
|---:|---|---|---|---|
| `0x01` | `PEP_NOTIFY_PPM_QUERY_CAPABILITIES` | `0x0895a0` | Reports `FeedbackCounterCount`, `IdleStateCount = 0` (uses ACPI `_LPI`!), `PerformanceStatesSupported`, `ParkingSupported`, `DiscretePerformanceStateCount` | **Stage 1 (Required)** |
| `0x09`–`0x0A` | `QUERY_FEEDBACK_COUNTERS` / `FEEDBACK_READ` | `0x040a60` / `0x040780` | Exposes per-domain delivered frequency counter from `EPSS REG_CYCLE_CNTR (+0x3C4)` | Stage 2 |
| `0x0B`–`0x0C` | `QUERY_PERF_CAPABILITIES` / `PERF_CONSTRAINTS` | `0x03fe30` / `0x03fe80` | Reports `Highest`/`Nominal`/`LowestNonlinear`/`Lowest` perf + `DomainId` (`0/1/2`) and thermal/DCVSh limit (`GuaranteedPerformanceLimit`) | Stage 2 |
| `0x0E`, `0x1F`, `0x20` | `PARK_SELECTION`, `PARK_SELECTION_V2`, `PARK_MASK` | `0x0424f0`, `0x040d00`, `0x040c10` | Big/Little core parking preferences (`PrefBigCpus = 0x7546` -> Gold 5,6,4, Prime 7) | Stage 2 |
| `0x17` | `QUERY_PLATFORM_STATE_RESIDENCIES` | `0x017870` | Reads residency/count from `soc-sleep-stats@0x0C3F0000` (`AOSD`/`CXSD`) | Stage 3 |
| `0x18`–`0x1A` | `QUERY_VETO_REASONS` / `QUERY_VETO_REASON` / `ENUMERATE_BOOT_VETOES` | `0x106ce0..0x107130` | Exposes named veto reasons (active RPMh TCS, non-idle subsystem, display active) | Stage 3 |
| `0x21` | `PEP_NOTIFY_PPM_PERF_CHECK_COMPLETE` | `0x040d80` | End-of-evaluation-window hook after `PERF_SET_STATE` across domains | Stage 2 |
| **`0x22`** | **`PEP_NOTIFY_PPM_LPI_SUPPORTED`** | **`0x1064e0`** | **Sets `OverrideLpiStates = FALSE` (`strb wzr, [x9]`) — tells Windows to use ACPI `_LPI` directly!** | **Stage 1 (Required)** |
| **`0x23`** | **`PEP_NOTIFY_PPM_LPI_PROCESSOR_STATES`** | **`0x106510`** | **Inspects/filters DSDT per-CPU `_LPI` (`C1`/`C2`/`C3`/`C4`); can clear `Flags.Enabled` on C3/C4 in Stage 1!** | **Stage 1 (Required)** |
| **`0x24`** | **`PEP_NOTIFY_PPM_LPI_COORDINATED_STATES`** | **`0x106820`** | **Inspects/filters DSDT coordinated `_LPI` (`L3Cluster.D4`, `platform.DRIPS`); disable in Stage 1, enable in Stage 3!** | **Stage 1 (Required)** |
| **`0x25`** | **`PEP_NOTIFY_PPM_LPI_PRE_EXECUTE`** | **`0x106930`** | **Pre-entry hook before coordinated cluster/platform PSCI suspend: flushes RPMh Sleep/Wake TCSs & arms PDC wake IRQs** | Stage 1 (no-op) / **Stage 3** |
| **`0x26`** | **`PEP_NOTIFY_PPM_LPI_COMPLETE`** | **`0x106b10`** | **Post-wake hook after coordinated LPI exit: marks RPMh wake complete & updates stats** | Stage 1 (no-op) / **Stage 3** |
| `0x27`–`0x28` | `ENTER_SYSTEM_STATE` / `RESUME_FROM_SYSTEM_STATE` | `0x0892a0` / `0x089420` | S0ix/S4/S5 system transition notifications | Stage 1 (stub `TRUE`) / Stage 3 |
| `0x29`–`0x2B` | `QUERY_DISCRETE_PERF_STATES` / `QUERY_DOMAIN_INFO` / `PERF_SET_STATE` | `0x040e40`, `0x041080`, `0x041170` | Exposes `EPSS` discrete OPP table (MHz), reports `HW_ALL (2)` + `SchedulerDirectedTransitionsSupported = TRUE`, writes target index to `EPSS REG_PERF_STATE (+0x320)` | **Stage 2** |

> **Architectural Breakthrough for `EpiPep.sys`**: Notice that `qcpep7325.sys` implements **ZERO** legacy `PPM_IDLE_EXECUTE` (`0x05`) / `PPM_IDLE_COMPLETE` (`0x06`) / `ProcessorHalt` handlers. Because `FACP.ARM_BOOT_ARCH.PSCI_COMPLIANT = 1` and `DSDT` defines `_LPI` packages using `FFixedHW` PSCI parameters, **Windows HAL executes ARM64 `WFI` and `SMC PSCI_CPU_SUSPEND` natively**. `EpiPep.sys` simply returns `OverrideLpiStates = FALSE` in `0x22`, disables `C3/C4/D4/DRIPS` in `0x23/0x24` during Stage 1 (leaving `C1` WFI enabled), and enables deeper states in Stage 3 once RPMh Sleep/Wake TCS flushing in `0x25/0x26` is ready!

### 1.4 Complete Audit of Qualcomm Private Interfaces & `PoFxPowerControl` GUIDs

Exhaustive disassembly of all `WdfDeviceCreateDeviceInterface` (`0x46918`) and `WdfDeviceAddQueryInterface` (`0x45fe0`) call sites in `qcpep7325.sys`, cross-referenced byte-for-byte against all **71** stock SM7325 `.sys` binaries in `silicium/woa-kodiak/Drivers/`:

| Interface / Control GUID | Kind & `qcpep` Callback RVAs | Stock SM7325 Drivers Referencing It | Purpose | OSS Replacement Status (Tiers 1–8) |
|---|---|---|---|---|
| `{55beca03-ba2c-4fbc-9efc-ee8eca56f0c7}` | Device Interface (`0x2548fc`) | 17 drivers (`qci2c`, `qcuart`, `qcspi`, `qccam*`, `qcdxkm`, `qcsmmu`, `qcscm`, `qcsubsys`, `qcipa`, `qcslimbus`, `qcbtfmuart`, `qcusbcucsi`) + our `EpiI2cSpb`/`EpiUart`/`EpiSpi` | Primary PEP PnP discovery interface for querying `AeoB` registration & runtime interfaces | **Keep in Stage 1–2** (`EpiQup` + remaining stock drivers); optional in pure-OSS end-state |
| `{a0e1dd36-dfb9-4c0e-bbaa-78f0746be181}` | Device + Query Interface (`v1, size=0x28`, `+0x20 -> 0x20e50`) | 16 drivers (`qcadcm`, `qcaucd`, `qcslimbus`, `qcbtfmuart`, `qccam*`, `qci2c`, `qcspi`, `qcscm`, `qcsmmu`, `qcuart`, `qcsubsys`) + `EpiI2cSpb`/`EpiUart`/`EpiSpi` | Dynamic `AeoB` binary resource package registration (`NTSTATUS (*RegisterAeoB)(const void* pkg)`) | **Keep in Stage 1–2** (our `src/core/pep_aeob.hxx` already implements a clean encoder!) |
| `{1964f671-9f87-4d91-938e-2b15002f249b}` | Device Interface (`0x293968`, no Query IF) | 31 stock drivers (`qcpil`, `qciommu`, `qcsmmu`, `qcscm`, `qcsubsys`, `qcpmic*`, `qcbattminiclass`, `QcXhciFilter`, `QcUsbFnSsFilter`, `qcipa`, `qcadsprpc`, etc.) | PEP-ready PnP notification interface (`IoRegisterPlugPlayNotification` arrival gate) | **Keep in Stage 1** (trivial 1-line `WdfDeviceCreateDeviceInterface` call so stock drivers do not deadlock waiting for PEP!) |
| `{3404daac-8e2c-41e4-8458-3158e5ad442b}` | `PoFxPowerControl` (`0x1a4fe0`, compared `0x7deb0`) | `qcuart7325.sys` + our `EpiUart.sys` | UART P-state selector: In=`DWORD[2]{comp, idx}` (8 B), Out=`DWORD[3]{3, comp, idx}` (12 B) | **Keep in Stage 1** (clean, simple; or migrate `EpiUart` to standard `PoFxIssueComponentPerfStateChange`) |
| `{99f8bbdb-5b65-444b-adbe-5b87efedd76c}` | Device + Query Interface (`size=0x38`, `0x2ef0`, `0x2d30`, `0x42f0`) | `qcdxkm7325.sys`, `qcsmmu7325.sys` | Direct NPA/clock/GDS voting & power query | **Eliminated** once `Epinephrine`/`Akatsuki` replaces `qcdxkm` & OSS SMMU/IOMMU replaces `qcsmmu` (stub or implement for `qcsmmu` in Stage 1!) |
| `{09195dae-6bd7-4a9c-8f3b-c835873d4dae}` | Device + Query Interface (`0x21150`, `0x21580`) | `qcipa7325.sys`, `qcdxkm7325.sys`, `qcusbcucsi7325.sys` | Direct PEP clock/rail/BW request bypass | **Eliminated** by `Epinephrine` + `EpiPort`/`EpiPmicGlink` + Tier 7 `EpiModem/IPA` |
| `{ecbe47a8-c498-4bb9-bd70-e867e0940d22}` | Query Interface (`0xdb4e0`) | `qcbattminiclass`, `qcthermalmdm`, `qcdxkm`, `qcSubsysThermalMgr`, `QcUsbFnSsFilter`, `QcXhciFilter` | Thermal / BCL / charging mitigation notification interface | **Stub `STATUS_SUCCESS`** in Stage 1 for `QcXhciFilter`/`QcUsbFnSsFilter`; eliminated as stock thermal/USB filters are replaced |
| `{902fe583-d28a-49c4-a8e0-23efcedcf7c7}` | Device + Query Interface (`0xbb80`) | `QcXhciFilter7325.sys` | USB3 XHCI PHY / GDSC / wake coordination | **Needed only while `QcXhciFilter7325.sys` is stock** (investigate callback `0xbb80` before Stage 1 USB test; or replace `QcXhciFilter` with OSS USB3 power filter!) |
| `{b923df84-dc45-48da-a023-65a59ee2e62a}` + `{a1a32ce8-899d-4b9b-b089-ba84d1da5caf}` | Device + Query Interface (`0x21ce0`) | `qcppx7280.sys` | PCIe ACPI PEP proxy forwarding (`qcppx` -> `qcpep`) | **Eliminated** if `EpiPep` handles PCIe0 directly via `AcceptAcpiNotification` or PCIe0 `AeoB` (note Spacewar WCN6750 Wi-Fi is SNOC/AHB, NOT PCIe — see `SPEC_TIER7_WIFI_ATH11K.md`!) |
| `{ff4f9890-6da8-4beb-a515-fca745286f3d}` + `{c9a3994a-e72c-4e73-8c8f-41225dcdc154}` | Query IF (`0x180e10`) + `PoFxPowerControl` (`0x1a4fc0`) | `qcdxkm7325.sys` **only** | Display/GPU private PEP hooks | **Already eliminated** by `Epinephrine.sys` + `Akatsuki`! |
| `{9942b45e-2c94-41f3-a15c-c1a591c70469}`, `{e53980f7-db8c-4ae4-88de-9ff10825ca10}` | `PoFxPowerControl` (`0x1a4408`, `0x1a4fd0`) | 0 stock `.sys` matches (internal/diagnostic or UMD/ACPI test hooks) | PEP PowerControl sub-handlers | Not needed |
| `{99f8bbdb-...efede76c}`, `{c5a3f341-...}`, `{e1a4c30e-...}` | Device/Query IFs (`0xcb4a0`, `0x25f414`, `0x25f694`) | 0 stock `.sys` matches | Unused / test / telemetry interfaces | Not needed |

- **Stock Registry `AeoB` Blobs** (`qcpep.wd7325.inf`): `qcpep7325.sys` parses a closed table of **12** `REG_BINARY` `AeoB` keys under `HKR\Resources` (`MLRS`, `VRDL`, `NSTC`, `DSGP`, `DMPP`, `UDDN`, `GBDL`, `SRDL`, `CSRL`, `CCGP`, `MTPS`, `HLCB`) plus `SystemLibResources` (`LVDD`, `LPDC`). `EpiPep.sys` does **not** depend on stock registry blobs — it compiles its clean SM7325 board power table in C++ (derived from `spacewar.dts` and our OSS driver specs) AND accepts dynamic per-device `AeoB` registrations on `{55beca03}/{a0e1dd36}`!

### 1.5 How Completing Tiers 1–7 Collapses the Proprietary Surface

| Driver Stack | Stock Binary (Calls Private `qcpep`?) | OSS Replacement (Tiers 1–8) | Remaining `EpiPep` Contract Needed |
|---|---|---|---|
| Display + GPU | `qcdxkm7325.sys` (5 private GUIDs!) | `Epinephrine.sys` + `Akatsuki` (done) | Standard `PoFx` D0/D3 + F0/F1 + `disp_cc`/`gpu_cc` clocks/GDSCs/BCMs (`MM0/MM1/SH0/MC0`) |
| QUPv3 (I2C/UART/SPI/GPI) | `qci2c`, `qcuart`, `qcspi`, `qcgpi` (`AeoB` + `{3404daac}`) | `EpiI2cSpb`, `EpiI2c`, `EpiUart`, `EpiSpi`, `EpiGpi` (Tier 1–2) | Standard `PoFx` + `AeoB` (`{55beca03}/{a0e1dd36}`) + `{3404daac}` (or standard PoFx PerfSets) |
| Audio | `qcadcm`, `qcaucd`, `qcslimbus` (`AeoB`) | `EpiAudio.sys` (done) | QUP0 SE2 lease (`EpiI2cSpb`) + ADSP GLINK (no private `qcpep` IF) |
| Camera | `qccam*` (`AeoB` + PoFx PerfSets 3/4) | `EpiCam` / `EpiCamAvs` / `EpiFlash` | Standard `PoFx` + `cam_cc` clocks/GDSCs + `CAMNOC_HF` BCM (`MM1/MM0/SH0/MC0`) |
| Touch + Power/Port | `qcbattminiclass`, `qcusbcucsi`, `qcpmicglink` (`09195dae`, `ecbe47a8`) | `EpiFt3680`, `EpiPort`, `EpiPmicGlink` (done) | `EpiPep` pins `ldoc3` (2.8V) & `ldoc8` (1.8V) persistently in VRM Active+Sleep+Wake sets! |
| IPC / PIL / Subsystems | `qcpil`, `qcsubsys`, `qcscm`, `qcglink` (`1964f671`, `AeoB`) | Tier 3 `EpiIpc`/`EpiPil` (`SPEC_TIER3_IPC_PIL_QRTR.md`) | Standard `PoFx` + proxy clock/rail votes during PAS auth |
| BT / NFC / GNSS | `qcbtfmuart_hsp7325.sys` (`AeoB`) | Tier 5 `EpiBt`/`EpiNfc`/`EpiGnss` (`SPEC_TIER5_BT_NFC_GNSS.md`) | `EpiUart` (`UAR8`) + WCN6750 VRM rail votes (`ldob17`/`ldob18`/`ldoc1`/`ldoc10`) |
| Venus VPU + CDSP | `qcdxkm` / `qcadsprpc` | Tier 6 `EpiVenus`/`EpiCdsp` (`SPEC_TIER6_VENUS_CDSP.md`) | `video_cc` clocks/GDSCs (`0x0AAF0000`) + `MM0/SH0/MC0` BCM |
| Wi-Fi (WCN6750 SNOC) | `qcwlan7325.sys` (no `AeoB`, uses `WPSS`/SNOC) | Tier 7 `EpiWifi` (`ath11k` SNOC, `SPEC_TIER7_WIFI_ATH11K.md`) | `WPSS` PIL + `SN0/CN0/MC0` BCM + WCN6750 VRM rails |
| Modem + IPA | `qcipa7325`, `qcmbb*` (`09195dae`) | Tier 7 `EpiModem`/`EpiIpa` (`SPEC_TIER7_MODEM_VOLTE.md`) | `IP0`/`SN0`/`MC0` BCM + `gcc_ipa_*` clocks |
| **Remaining Stock (Stage 1)** | **`QcXhciFilter7325.sys`, `QcUsbFnSsFilter7325.sys`, `qcsmmu7325.sys`/`qciommu.sys`, `stornvme`/inbox `ufshci`** | Replaceable later; inbox `ufshci`/`usbxhci` use standard ACPI/PoFx | Stage 1 exposes `{1964f671}`, `{55beca03}/{a0e1dd36}`, `{3404daac}`, plus minimal stubs/bridges for `{99f8bbdb}`, `{902fe583}`, `{ecbe47a8}` while stock USB/SMMU remain loaded! |

---

## 2. SM7325 Core Subsystems Inside `EpiPep.sys`

### 2.1 Clock Controllers, PLLs, RCG2s, CBCRs, and GDSCs

#### A. Physical MMIO Base Map (`spacewar.dts:1089-1178` & `qcpep7325.sys`)

| Clock Controller | Physical Base | MMIO Size | Clock Count in `qcpep` | PLLs (`qcpep` & `sc7280`) | Supply Rail(s) |
|---|---:|---:|---:|---|---|
| **GCC** (`qcom,yupik-gcc`) | **`0x00100000`** | `0x1F0000` | 257 | `GPLL0` (600 MHz, `0x00100000`), `GPLL0_OUT_EVEN` (300 MHz), `GPLL1` (1066 MHz), `GPLL4` (806 MHz), `GPLL9` (500 MHz), `GPLL10` (300 MHz) | `cx.lvl` |
| **GPUCC** (`qcom,yupik-gpucc`) | **`0x03D90000`** | `0x009000` | 46 | `GPU_CC_PLL0`, `GPU_CC_PLL1` (Lucid-5LPE) | `cx.lvl`, `mx.lvl`, `gfx.lvl` |
| **VIDEOCC** (`qcom,yupik-videocc`) | **`0x0AAF0000`** | `0x010000` | 20 | `VIDEO_CC_MVS0_PLL` / `VIDEO_PLL0` (Lucid-5LPE) | `cx.lvl` |
| **CAMCC** (`qcom,yupik-camcc`) | **`0x0AD00000`** | `0x010000` | 132 | `CAM_CC_PLL0`..`PLL6` (7 Lucid-5LPE PLLs) | `cx.lvl`, `mx.lvl` |
| **DISPCC** (`qcom,yupik-dispcc`) | **`0x0AF00000`** | `0x020000` | 59 | `DISP_CC_PLL0` (Lucid-5LPE) | `cx.lvl` |
| **APSSCC** (syscon) | `0x182A0000` | `0x00001C` | — | Driven by `EPSS` HW | — |
| **MCCC** (syscon) | `0x090BA000` | `0x000054` | — | Driven by `MC0` BCM / DDR | — |

#### B. `GCC_APCS_CLOCK_BRANCH_ENA_VOTE_2` (`0x00152008`) — Single-Owner Serialization

As proven in `REPORT_STAGE2D_30S_SERROR_AUDIT.md`, `0x00152008` packs **29 shared APCS clock vote bits** into one 32-bit register:
- **PCIe0 / Aggre-NoC (7 bits)**: `bit 0` `gcc_pcie_0_slv_axi_clk`, `bit 1` `gcc_pcie_0_mstr_axi_clk`, `bit 2` `gcc_pcie_0_cfg_ahb_clk`, `bit 3` `gcc_pcie_0_aux_clk`, `bit 4` `gcc_pcie_0_pipe_clk`, `bit 5` `gcc_pcie_0_slv_q2a_axi_clk`, `bit 28` `gcc_aggre_noc_pcie_center_sf_axi_clk`.
- **QUP0 (12 bits)**: `bits 6..9` (`0x000003C0`: `wrap_0_m_ahb`, `wrap_0_s_ahb`, `wrap0_core`, `wrap0_core_2x`) + `bits 10..17` (`0x0003FC00`: `wrap0_s0..s7`; `s1`=I2C2, `s2`=Audio TFA9873, `s5`=UARD/COM1, `s7`=UAR8/COM2 BT).
- **QUP1 (10 bits)**: `bits 18..21` (`0x003C0000`: `wrap1_core_2x`, `wrap1_core`, `wrap_1_m_ahb`, `wrap_1_s_ahb`) + `bits 22..27` (`0x0FC00000`: `wrap1_s0..s5`; `s1`=IC10 NFC, `s5`=SP14 Touch).

**`EpiPep.sys` Invariant**: `EpiPep.sys` is the **sole kernel writer** to `GCC_APCS_CLOCK_BRANCH_ENA_VOTE` (`0x00152000`), `VOTE_1` (`0x00152004`), and `VOTE_2` (`0x00152008`). Every clock enable/disable acquires `KSPIN_LOCK g_ClockLock` (at `DISPATCH_LEVEL`), updates a per-clock `INT32 RefCount`, performs RMW + trailing readback + CBCR poll ONLY on `0 -> 1` or `1 -> 0` transitions, and **never** clears any clock listed in `spacewar.dts` `protected-clocks` (`<0x07 0x08 0x13 0x25..0x39 0x75 0x0b 0x11 0x8e..0x93 0x99..0x9d 0xa7..0xa9>`).

#### C. Standard Qualcomm Clock Primitive Algorithms (`sc7280` Mainline + `qcpep` Verified)

1. **Branch Clock (`CBCR`)**:
   - Direct CBCR: set/clear `bit 0` (`CLK_ENABLE`). Votable CBCR (like `VOTE_2`): set/clear bit mask in `vote_reg`, then poll the branch's CBCR.
   - **Hardware-ON check** (verified in `qcpep7325.sys` `0x1421B0–0x1421D8`): `(READ_REGISTER_ULONG(cbcr) & 0xD0000000) == 0` (i.e., `bit 31 CLK_OFF == 0` and `bits 30:28 NOC_FSM_STATUS` idle/on; timeout 500 µs via `KeStallExecutionProcessor`). Note: if `bit 1 HW_CTL` is set (e.g., `m_ahb`/`s_ahb`), hardware may gate `CLK_OFF` when bus is idle — do not fail on HWCG branches.
2. **Root Clock Generator (`RCG2`: `CMD_RCGR +0x0`, `CFG_RCGR +0x4`, `M +0x8`, `N +0xC`, `D +0x10`)**:
   - `CFG_RCGR`: `SRC_SEL` = `bits[10:8]` (e.g., `0 = bi_tcxo 19.2 MHz`, `1 = gpll0 600 MHz`, `2 = gpll0_out_even 300 MHz`, `6 = gpll0_out_odd 200 MHz`), `SRC_DIV` = `bits[4:0]` (`2 * div - 1`), `MODE` = `bits[13:12]` (`0 = bypass`, `2 = dual-edge MND`).
   - If `MODE == 2` (fractional MND, e.g., UART 7.3728 / 14.7456 / 29.4912 MHz): write `M`, `~(N - M)` to `N_VAL`, `~N` (or `~(2*D)`) to `D_VAL`.
   - Write `CFG_RCGR`, then set `CMD_RCGR.UPDATE` (`bit 0`), poll until `(CMD_RCGR & 1) == 0` (timeout 500 µs). Check `CMD_RCGR.ROOT_OFF` (`bit 31 == 0`) once a child branch is enabled.
   - **QUP0/QUP1 Verified Physical CBCR/CMD_RCGR Map** (`REPORT_QUP_POFX_CONTRACT.md` & `REPORT_STAGE2D_UART_1008.md`):
     - QUP0: `core=0x00123000`, `core_2x=0x00123008` (CMD `0x0012300C`), `m_ahb=0x00117004`, `s_ahb=0x00117008`, `s1 (I2C2)=0x0011713C/140`, `s2 (Audio)=0x0011726C/270`, `s5 (UARD)=0x001175FC/600`, `s7 (UAR8)=0x0011785C/860`.
     - QUP1: `core=0x00123138`, `core_2x=0x00123140` (CMD `0x00123144`), `m_ahb=0x00118004`, `s_ahb=0x00118008`, `s1 (IC10)=0x0011813C/140`, `s5 (SP14)=0x001185FC/600`.
     - **QUP SE RCG Frequency Table** (`qcpep` `0x1C9720`, 11 entries): `7.3728, 14.7456, 19.2, 29.4912, 32, 48, 64, 75, 80, 96, 100` MHz (note: `102.4 MHz` is NOT valid on QUP SEs — return `STATUS_NOT_SUPPORTED` cleanly instead of stock `qcpep`'s `KeBugCheckEx(0x14E)`!).
3. **Lucid-5LPE PLLs** (`DISPCC`, `GPUCC`, `VIDEOCC`, `CAMCC`):
   - Standard Linux `clk_lucid_5lpe_pll_configure()` / `enable()` sequence (`L_VAL`, `ALPHA_VAL`, `USER_CTL`, `USER_CTL_U`, `CONFIG_CTL`, `CONFIG_CTL_U`, `TEST_CTL`, `OPMODE = STANDBY(1) -> RUN(3)`, poll `STATUS.LOCK_DET` bit 31). `[UNVERIFIED ON LIVE HW]` — verify exact UEFI-initialized `PLL_L_VAL` and `PLL_CONFIG_CTL` values in Stage 0 before ever reconfiguring a running PLL!
4. **Complete 28-Entry SM7325 GDSC Table** (extracted directly from `qcpep7325.sys` `0x1cef80..0x1cf8c8`, ops `0x1d0910`):
   - Enable sequence (`qcpep` `0x142700–0x142784`): clear `SW_COLLAPSE` (`bit 0 = 0`), poll `PWR_ON` (`bit 31 == 1`, timeout 500 µs). For GDSCs with `HW_CONTROL` (`bit 1`) or `RETAIN_FF_ENABLE` (`bit 11` in `CFG`), follow `drivers/clk/qcom/gdsc.c` (`PWRSTS_OFF_ON` / `VOTABLE`).
   - Disable sequence: set `SW_COLLAPSE` (`bit 0 = 1`), poll `PWR_ON` (`bit 31 == 0`) — **never collapse `VOTABLE` HLOS1 TBU/SMMU GDSCs if another client holds a vote, and never collapse `gcc_ufs_phy_gdsc` or `disp_cc_mdss_core_gdsc` in Stage 1!**

| # | GDSC Name (`qcpep7325.sys`) | Physical `GDSCR` Address | Controller | Notes |
|---:|---|---:|---|---|
| 1 | `gcc_usb30_prim_gdsc` | `0x0010F004` | GCC | Primary USB3 controller (`USB0`) |
| 2 | `gcc_pcie_0_gdsc` | `0x0016B004` | GCC | PCIe0 (unused on Spacewar WCN6750 SNOC) |
| 3 | `gcc_ufs_phy_gdsc` | `0x00177004` | GCC | **Boot-critical UFS storage — keep ON in Stage 1** |
| 4 | `gcc_hlos1_vote_gpu_smmu_gds` | `0x0017D03C` | GCC (Votable) | GPU SMMU TBU |
| 5 | `gcc_hlos1_vote_aggre_noc_mmu_audio_tbu_gds` | `0x0017D040` | GCC (Votable) | Audio SMMU TBU |
| 6 | `gcc_hlos1_vote_aggre_noc_mmu_tbu1_gds` | `0x0017D044` | GCC (Votable) | Aggre-NoC TBU1 (UFS/USB/QUP DMA) |
| 7 | `gcc_hlos1_vote_aggre_noc_mmu_tbu2_gds` | `0x0017D048` | GCC (Votable) | Aggre-NoC TBU2 |
| 8 | `gcc_hlos1_vote_aggre_noc_mmu_pcie_tbu_gds` | `0x0017D04C` | GCC (Votable) | PCIe TBU |
| 9 | `gcc_hlos1_vote_mmnoc_mmu_tbu_hf0_gds` | `0x0017D050` | GCC (Votable) | MMNOC HF0 TBU (Display/Camera) — CBCR `0x0017D018` |
| 10 | `gcc_hlos1_vote_mmnoc_mmu_tbu_sf0_gds` | `0x0017D054` | GCC (Votable) | MMNOC SF0 TBU (Video/Camera SF) — CBCR `0x0017D014` |
| 11 | `gcc_hlos1_vote_mmnoc_mmu_tbu_hf1_gds` | `0x0017D058` | GCC (Votable) | MMNOC HF1 TBU (Display/Camera) — CBCR `0x0017D01C` |
| 12 | `gcc_hlos1_vote_turing_mmu_tbu0_gds` | `0x0017D05C` | GCC (Votable) | CDSP/Turing TBU0 |
| 13 | `gcc_hlos1_vote_turing_mmu_tbu1_gds` | `0x0017D060` | GCC (Votable) | CDSP/Turing TBU1 |
| 14 | `gcc_hlos1_vote_all_smmu_mmu_gds` | `0x0017D064` | GCC (Votable) | All-SMMU vote — CBCR `0x0017D028` |
| 15 | `gcc_hlos1_vote_mmu_tcu_gds` | `0x0017D068` | GCC (Votable) | **SMMU TCU — keep ON!** — CBCR `0x0017D02C` |
| 16 | `gcc_pcie_1_gdsc` | `0x0018D004` | GCC | PCIe1 |
| 17 | `gcc_usb30_sec_gdsc` | `0x0019E004` | GCC | Secondary USB3 |
| 18 | `gpu_cc_gx_gdsc` | `0x03D9100C` | GPUCC | Adreno 642L GX (GMU-controlled) |
| 19 | `gpu_cc_cx_gdsc` | `0x03D9106C` | GPUCC | Adreno 642L CX |
| 20 | `video_cc_mvsc_gdsc` | `0x0AAF2004` | VIDEOCC | Venus control domain |
| 21 | `video_cc_mvs0_gdsc` | `0x0AAF3004` | VIDEOCC | Venus core domain |
| 22–27 | `cam_cc_{bps,ipe_0,ife_0,ife_1,ife_2,titan_top}_gdsc` | `0x0AD07004`, `0x0AD08004`, `0x0AD0A004`, `0x0AD0B004`, `0x0AD0B070`, `0x0AD0C194` | CAMCC | Camera Titan / IFE / BPS / IPE domains |
| 28 | `disp_cc_mdss_core_gdsc` | `0x0AF01004` | DISPCC | **MDSS Display core — keep ON in Stage 1; Stage 3 `W-7b-2` collapse** |

---

### 2.2 RPMh (`CMD-DB` + `APPS RSC` + `VRM` / `ARC` / `BCM`)

#### A. `CMD-DB` (`0x80860000`, Size `0x20000` = 128 KiB)

Grounded in `spacewar.dts:43-48` (`cmd_db@80860000`, `no-map`), `qcpep7325.sys` (`0x156230`/`0x156468`), and Linux `drivers/soc/qcom/cmd-db.c`:
- **Mapping**: `MmMapIoSpaceEx(0x80860000, 0x20000, PAGE_READONLY | PAGE_NOCACHE)` (read-only shared memory populated by XBL/AOP before UEFI).
- **Binary Header Layout** (little-endian, packed):
  ```c
  #define CMD_DB_MAGIC 0x0C434244u // "DB\x43\x0c"
  struct cmd_db_rsc_hdr {
      uint16_t slv_id;      // 3 = ARC, 4 = VRM, 5 = BCM
      uint16_t header_offset;
      uint16_t data_offset; // Offset from end of cmd_db_header (0x90)
      uint16_t cnt;         // Number of 24-byte entry_header records
      uint16_t version;     // Major/minor
      uint16_t reserved[3];
  }; // 16 bytes
  struct cmd_db_header {
      uint32_t version;     // 1
      uint32_t magic;       // CMD_DB_MAGIC (0x0C434244)
      struct cmd_db_rsc_hdr header[8]; // 128 bytes
      uint32_t checksum;
      uint32_t reserved;
      uint8_t  data[];      // Offset 0x90
  };
  struct cmd_db_entry_header {
      uint8_t  id[8];       // Zero-padded ASCII name, e.g. "ldoc3\0\0\0", "cx.lvl\0\0", "QUP0\0\0\0\0"
      uint32_t priority[2];
      uint32_t addr;        // 20-bit RPMh command address! (bits[19:16] == slv_id: 3=ARC, 4=VRM, 5=BCM)
      uint16_t len;         // Aux data byte length
      uint16_t offset;      // Aux data offset within rsc_hdr's data section
  }; // 24 bytes
  ```
- **Lookup Contract** (matches `qcpep7325.sys` `0x156230–0x156310` bit-for-bit!):
  - Pack up to 8 ASCII bytes into `uint64_t key` (little-endian, zero-padded), scan `rsc_hdr[0..7]` entries where `slv_id in {3, 4, 5}`, return `entry.addr` and aux data pointer `&hdr->data[rsc->data_offset + entry.offset]` of length `entry.len`.
  - `[UNVERIFIED ON LIVE HW]`: Exact `entry.addr` and `aux` bytes for every SM7325 resource on Nothing Phone (1) firmware — **Stage 0 `EpiPepProbe.sys` dumps the entire 128 KiB `cmd-db` live with zero risk!**

#### B. `APPS RSC` (`0x18200000`, HLOS `DRV2` at `0x18220000`, TCS Base `0x18220D00`)

Grounded in `spacewar.dts:2183-2193`, `qcpep7325.sys` (`0x1d1030..0x1d1070`), `DSDT.dsl:3050`, and Linux `drivers/soc/qcom/rpmh-rsc.c`:
- **Hardware Parameters**:
  - `DRV2` MMIO base = **`0x18220000`**, length `0x10000` (DRV0 `0x18200000` = TZ, DRV1 `0x18210000` = Hyp/QHEE — **NEVER touch DRV0/DRV1!**).
  - `tcs-offset = 0x0D00` -> TCS register block starts at **`0x18220D00`**.
  - **TCS Configuration** (`qcom,tcs-config = <2 2, 0 3, 1 3, 3 0>`):
    - **TCS 0–1 (2 slots)**: `ACTIVE_TCS` (software-triggered immediate AMC commands; fires DRV2 IRQ on completion!)
    - **TCS 2–4 (3 slots)**: `SLEEP_TCS` (hardware-triggered automatically by RSC solver on SoC sleep entry!)
    - **TCS 5–7 (3 slots)**: `WAKE_TCS` (hardware-triggered automatically by RSC solver on SoC wake!)
    - **Control TCS**: `0` (none on APPS DRV2).
    - **Commands per TCS**: `16` (`0x10`, verified in `qcpep` `0x1d1054 = 0x10`).
  - **Interrupt**: GIC INTID **`37` (`0x25`)** = SPI `5`, Level ActiveHigh (`PEP0._CRS` index 4).
  - **Note on `disp_rsc@0x0AF20000`**: Separate RSC owned by Display (`MDSS` HW DRV). `EpiPep.sys` uses `APPS_RSC DRV2` (`0x18220000`) for all HLOS votes (and can optionally coordinate `disp_rsc` in Stage 3 `W-7b-2`).

- **RSC v2.7 Register Map (Relative to `DRV2_BASE = 0x18220000` / `TCS_BASE = 0x18220D00`)**:
  - `[UNVERIFIED ON LIVE HW]`: Verify `RSC_DRV_ID` (`+0x00`) major/minor version (expected `v2.7`, `major=2, minor=7`, where per-TCS stride is `0x2A0` vs `v3` stride `0x2A0`/`0x340`) in Stage 0!

| Offset (from `0x18220000`) | Register | Bitfields / Usage |
|---:|---|---|
| `0x0000` | `RSC_DRV_ID` | `[23:16]` Major, `[15:8]` Minor (`v2.7` on SM7325/SC7280) |
| `0x000C` | `RSC_DRV_PRNT_CHLD_CONFIG` | `[31:26]` NUM_TCS_DRV, `[25:20]` NCPT (cmds per TCS = 16) |
| `0x0020` | `RSC_DRV_SOLVER_CONFIG` | Bit 0 `SOLVER_STATUS_IDLE` (read-only HW solver state) |
| `0x0D00` (`TCS_BASE + 0x00`) | `RSC_DRV_IRQ_ENABLE` | Bit `t` enables completion IRQ for Active TCS `t` (`0x3` for TCS 0..1) |
| `0x0D04` (`TCS_BASE + 0x04`) | `RSC_DRV_IRQ_STATUS` | Bit `t` = 1 when TCS `t` AMC completed |
| `0x0D08` (`TCS_BASE + 0x08`) | `RSC_DRV_IRQ_CLEAR` | Write `1 << t` to clear TCS `t` completion IRQ |
| `TCS_BASE + 0x10 + t*0x2A0` | `TCS_t_CMD_WAIT_FOR_CMPL` | Bit `c` = 1: wait for RPMh response on cmd `c` (set `1` for fire-and-wait, `0` for fire-and-forget) |
| `TCS_BASE + 0x14 + t*0x2A0` | `TCS_t_CONTROL` | Bit 16 `AMC_MODE_EN`, Bit 24 `AMC_MODE_TRIGGER` (0->1 rising edge launches TCS!) |
| `TCS_BASE + 0x18 + t*0x2A0` | `TCS_t_STATUS` | Bit 0 `CONTROLLER_IDLE` (1 = TCS idle and free to program) |
| `TCS_BASE + 0x1C + t*0x2A0` | `TCS_t_CMD_ENABLE` | Bitmask of valid commands `0..(n-1)` in TCS `t` |
| `TCS_BASE + 0x30 + t*0x2A0 + c*0x14` | `TCS_t_CMD_c_MSGID` | `bit 16` = `WRITE_FLAG (1)`, `bit 8` = `RESP_REQ`, `bits[3:0]` = `LEN (8)` -> `0x00010108` (wait) or `0x00010008` (no-wait) |
| `TCS_BASE + 0x34 + t*0x2A0 + c*0x14` | `TCS_t_CMD_c_ADDR` | 20-bit `cmd-db` address (+ VRM register offset `0x0/0x4/0x8/0xC`) |
| `TCS_BASE + 0x38 + t*0x2A0 + c*0x14` | `TCS_t_CMD_c_DATA` | 32-bit payload (VRM mV/enable/mode, ARC VLVR level, or BCM vote word) |
| `TCS_BASE + 0x3C + t*0x2A0 + c*0x14` | `TCS_t_CMD_c_STATUS` | Bit 0 `ISSUED`, Bit 16 `COMPL` |

- **Active TCS Programming Sequence (Spinlock-Protected, IRQL <= `DISPATCH_LEVEL`)**:
  1. Acquire `g_RscLock`, select free Active TCS `t` (`0` or `1`) where `TCS_t_STATUS & 1 == 1` and `!(g_ActiveBusyMask & (1 << t))`.
  2. Write `TCS_t_CMD_ENABLE = 0` (reset), then for `c = 0..n-1` write `MSGID`, `ADDR`, `DATA`.
  3. Write `TCS_t_CMD_WAIT_FOR_CMPL = wait_mask`, `TCS_t_CMD_ENABLE = (1u << n) - 1`.
  4. Write `TCS_t_CONTROL = (1u << 16)` (`AMC_MODE_EN`), `dsb sy`, then `TCS_t_CONTROL = (1u << 16) | (1u << 24)` (`AMC_MODE_TRIGGER`).
  5. Wait for completion via DRV2 ISR (`IRQ_STATUS & (1 << t)`, clear via `IRQ_CLEAR`, wake waiter event) — or bounded poll when called at `DISPATCH_LEVEL`/`HIGH_LEVEL` (e.g., crashdump or LPI flush).
  6. **Conflict Rule**: NEVER submit two commands with the **same 20-bit `ADDR`** in-flight concurrently across TCS 0 and TCS 1 (hardware RSC rejects duplicate in-flight addresses; track `in_flight_addrs[]` per TCS and serialize!).
- **Sleep / Wake TCS Programming (Stage 3)**:
  - On `PEP_NOTIFY_PPM_LPI_PRE_EXECUTE` (only when entering `cx-ret` / `llcc-off` / `platform.DRIPS`): invalidate TCS 2–7 (`CMD_ENABLE = 0`), pack all dirty Sleep-state votes into TCS 2–4 and Active-restore votes into TCS 5–7 with `AMC_MODE_EN = 0` (hardware-triggered mode!). On wake, the RSC hardware automatically fires TCS 5–7 BEFORE releasing the APPS cluster from reset!

#### C. `VRM`, `ARC`, and `BCM` Command Encoding + Complete SM7325 Regulator Map

1. **VRM (`SLV_ID = 4` — PMIC LDOs, SMPSs, BOB, XO Buffers)**:
   - Each VRM resource has a base `cmd-db` address `addr` (e.g., `ldoc3`, `ldoc8`) with 4 sub-registers:
     - `addr + 0x0`: **Voltage** in millivolts (`mV = uV / 1000`, e.g., `2800 = 0xAF0` for `ldoc3`, `1800 = 0x708` for `ldoc8`).
     - `addr + 0x4`: **Enable** (`0` = OFF, `1` = ON).
     - `addr + 0x8`: **Mode** (`PMIC5`: `4` = LPM, `6` = AUTO, `7` = HPM/NPM).
     - `addr + 0xC`: **Headroom** in mV.
   - **48 SM7325 Regulators Verified in `spacewar.dts`**:
     - **PM7325 (PMIC B, 19 VRM)**: `smpb1`, `smpb7`, `smpb8`, `ldob1`, `ldob2`, `ldob3`, `ldob6..9`, `ldob11..19`.
     - **PM8350C (PMIC C, 16 VRM)**: `bobc1`, `smpc1`, `smpc9`, `ldoc1..13` (notably **`ldoc3` = FT3680 Touch 2.8V VDD**, **`ldoc8` = Touch/GPU 1.8V IOVDD**, `ldoc1`/`ldoc10` = USB/WCN).
     - **PMIC D (1 VRM)**: `ldod1`.
     - **PMR735A (PMIC E, 5 VRM)**: `ldoe2..6` (Camera sensors/AVDD/DVDD).
     - **ARC Corners (7 ARC)**: `cx.lvl`, `mx.lvl`, `ebi.lvl`, `gfx.lvl`, `lcx.lvl`, `lmx.lvl`, `mss.lvl` (plus `xo.lvl` / `rfclk1`/`rfclk2`/`bbclk2`).
   - **Permanent Fix for the Spacewar FT3680 Touch Rail Drop Bug**:
     - Remember `harvest/claude_prompt_pep.md` & `claude_prompt_rpmh2.md`: under stock `qcpep7325.sys`, `ldoc3` (2.8V) was raised by UEFI outside `qcpep`'s voter model, and PnP rescans / `QcBluetooth` caused `qcpep` to overwrite or drop `ldoc3`!
     - In `EpiPep.sys`, `EpiPep` aggregates ALL VRM voters (including a **board-level persistent pin for `ldoc3` = 2800 mV / HPM(7) / EN=1 and `ldoc8` = 1800 mV / HPM(7) / EN=1** in **both Active and Wake TCS sets** — and Sleep set while touch is awake). Because `EpiPep` owns DRV2 exclusively, no PnP rescan or driver start can ever drop `ldoc3`/`ldoc8`!
2. **ARC (`SLV_ID = 3` — Voltage Corners: `cx.lvl`, `mx.lvl`, `ebi.lvl`, `gfx.lvl`, `lcx.lvl`, `lmx.lvl`, `mss.lvl`, `xo.lvl`)**:
   - `cmd-db` aux data for an ARC resource is an array of `uint16_t vlvl[]` (voltage level values like `0x10=RET`, `0x30=MIN_SVS`, `0x40=LOW_SVS`, `0x80=SVS`, `0xC0=SVS_L1`, `0x100=NOM`, `0x140=NOM_L1`, `0x180=TURBO`, `0x1A0=TURBO_L1`).
   - To vote corner `vlvl_req`, find the lowest index `idx` where `vlvl[idx] >= vlvl_req`, and send `DATA = idx` to `entry.addr`.
   - `EpiPep.sys` MUST maintain an aggregated max-corner voter table per ARC rail (e.g., `cx.lvl` >= `NOMINAL` during Stage 1 boot, scaling dynamically in Stage 2 based on active clock frequencies!).
3. **BCM (`SLV_ID = 5` — Bus Clock Manager for NoC / Interconnect)**:
   - `cmd-db` aux data (`struct bcm_db`, 8 bytes, little-endian):
     ```c
     struct bcm_db {
         uint32_t unit;       // Bandwidth unit in bytes/sec (e.g. 1000 or 1000000)
         uint16_t width;      // Bus width in bytes (e.g. 4, 8, 16, 32)
         uint8_t  vcd;        // Virtual Clock Domain ID (group BCMs with same VCD!)
         uint8_t  reserved;
     };
     ```
   - **32-bit BCM Vote Word (`DATA`)**:
     - `bits[13:0]` = `VOTE_Y` (peak bandwidth vote: `min(0x3FFF, ceil(peak_bps / unit))`)
     - `bits[27:14]` = `VOTE_X` (average bandwidth vote: `min(0x3FFF, ceil(avg_bps / unit))`)
     - `bit 29` = `VOTE_VALID` (`1` when non-zero or explicit clear)
     - `bit 30` = `COMMIT` (**set `1` ONLY on the LAST BCM command in each `vcd` group within a TCS batch!**)

---

### 2.3 ICB / NoC Interconnect (`sc7280` / SM7325 BCM Engine)

#### A. Complete 32-BCM SM7325 Inventory (`qcpep7325.sys` `0x1e1b90..0x1e1c88`)

Extracted directly from the master BCM pointer array in `qcpep7325.sys` (matching Linux `drivers/interconnect/qcom/sc7280.c`):

| Domain Group | Exact `cmd-db` BCM Names | Role on SM7325 |
|---|---|---|
| **Memory / DDR / LLCC** | **`MC0`**, `MC2`, **`SH0`**, `SH2`, `SH3`, `SH4`, `SH5`, **`ACV`** | DDR (`MC0`), GEM-NoC / LLCC (`SH0`–`SH5`; `SH2`=TCU, `SH4`=APPS), Active-only CX/DDR retention veto (`ACV`) |
| **QUPv3 Core Clocks** | **`QUP0`**, **`QUP1`** | QUPv3 wrapper 0 & wrapper 1 core clock frequency BCMs (note exact name is **`QUP0`/`QUP1`**, NOT `QU0`!) |
| **Config NoC (CNOC)** | **`CN0`**, `CN1`, `CN2` | APPS-to-peripheral register/config slave paths (`CN1` = `cnoc2_cnoc3` bridge) |
| **System / Aggre NoC** | **`SN0`**, `SN2`, `SN3`, `SN4`, `SN5`, `SN6`, `SN7`, `SN8`, `SN11`, `SN12`, `SN14` | System NoC (`SN0`), Aggre1 (`SN7` = UFS/USB/QUP0), Aggre2 (`SN8` = QUP1/IPA/Wi-Fi), PCIe (`SN5`) |
| **Multimedia NoC** | **`MM0`**, **`MM1`**, `MM4`, `MM5` | Display (`MDP0`), Camera (`CAMNOC_HF`/`SF`), Venus (`VENUS0`) -> GEM-NoC/LLCC |
| **Crypto / Compute / IPA** | **`CE0`**, **`CO0`**, `CO3`, **`IP0`** | Crypto engine (`CE0`), CDSP/Compute (`CO0`/`CO3`), Modem IPA (`IP0`) |

#### B. Exact Mapping of Decoded `BUSARB` Tuples & Major Subsystem Paths to SM7325 BCMs

Every `AeoB` `BUSARB` record `[type=3, ICBID_MASTER_x, ICBID_SLAVE_y, avg_bw, peak_bw]` (and every OSS driver bandwidth request) traverses a static shortest path in the SM7325 NoC graph and aggregates `(avg_bw, peak_bw)` onto each traversed BCM:

| Path (`ICBID_MASTER` -> `ICBID_SLAVE`) | Decoded Active Tuple (`avg, peak`) | Traversed SM7325 BCMs (Linux `sc7280.c` + `qcpep`) | Keep-Alive / Notes |
|---|---|---|---|
| **`MASTER_QUP_0` -> `SLAVE_EBI1`** | `153600000, 1666` (from `REPORT_QUP_POFX_CONTRACT.md`) | `SN7` (Aggre1) -> `SN0` (SysNoC) -> `SH0` (GEM/LLCC) -> `MC0` (DDR) + `ACV` | DMA/FIFO QUP0 path (`I2C2`/`UARD`/`UAR8`) |
| **`MASTER_APPSS_PROC` -> `SLAVE_QUP_0`** | `148000000, 50000000` | `SH4` (APPS) -> `SH0` -> `CN0`/`CN1` (CNOC2/3) -> `qhs_qup0` | **Critical APPS MMIO path to QUP0 SEs!** (Dropping this caused the 21 s SError!) |
| **`MASTER_QUP_CORE_0` -> `SLAVE_QUP_CORE_0`** | `5000, 3000` | **`QUP0`** | QUP0 core clock vote |
| **`MASTER_QUP_1` -> `SLAVE_EBI1`** | `153600000, 1666` | `SN8` (Aggre2) -> `SN0` -> `SH0` -> `MC0` + `ACV` | QUP1 DMA path (`IC10`/`SP14`/`QGP1`) |
| **`MASTER_APPSS_PROC` -> `SLAVE_QUP_1`** | `148000000, 50000000` | `SH4` -> `SH0` -> `CN0`/`CN1` -> `qhs_qup1` | **Critical APPS MMIO path to QUP1 SEs!** |
| **`MASTER_QUP_CORE_1` -> `SLAVE_QUP_CORE_1`** | `5000, 3000` | **`QUP1`** | QUP1 core clock vote |
| **`MASTER_MDP0` -> `SLAVE_EBI1`** (Display) | Dynamic (120 Hz OLED) | `MM1` -> `MM0` -> `SH0` -> `MC0` + `ACV` | Verified in `qcpep` `0x1EE250` (`SMMU_PEP_CAMERA_DMA_SPEC.md`) |
| **`MASTER_CAMNOC_HF` -> `SLAVE_EBI1`** (Camera) | `200000000, 200000000` (`CAMP_RES_MTP`) | `MM1` -> `MM0` -> `SH0` -> `MC0` + `ACV` | Shares `MM1/MM0/SH0/MC0` with Display; MMSS NoC QoS ports `0x01750000` & `0x01750180` |
| **`MASTER_GFX3D` -> `SLAVE_EBI1`** (GPU) | Dynamic (Adreno 642L) | `SH0` -> `MC0` + `ACV` (GMU votes GX directly) | `qnm_gpu -> qns_llcc -> ebi` |
| **`MASTER_VIDEO_P0` -> `SLAVE_EBI1`** (Venus) | Dynamic | `MM0` -> `SH0` -> `MC0` + `ACV` | `qxm_venus0 -> qns_mem_noc_sf -> qns_llcc -> ebi` |
| **`MASTER_UFS_MEM` -> `SLAVE_EBI1`** (UFS) | Boot-critical | `SN7` -> `SN0` -> `SH0` -> `MC0` + `ACV` | **Keep-alive in Stage 1** |
| **`MASTER_USB3_0` -> `SLAVE_EBI1`** (USB3) | Boot/debug | `SN7` -> `SN0` -> `SH0` -> `MC0` + `ACV` | **Keep-alive in Stage 1** |
| **`MASTER_WPSS` / `IPA` -> `SLAVE_EBI1`** (Wi-Fi/Modem) | Dynamic | `SN8`/`IP0` -> `SN0` -> `SH0` -> `MC0` + `ACV` | Tier 7 WCN6750 SNOC & MPSS/IPA |

- **Keep-Alive BCM Floor (Stage 1 Anti-SError Policy)**: In Stage 1, `EpiPep.sys` initializes active-set floor votes on `MC0`, `SH0`, `SH2`, `SH4`, `CN0`, `CN1`, `SN0`, `SN7`, `SN8`, `MM0`, `MM1`, `QUP0`, `QUP1`, and `ACV` (`0x00000008` active-only) immediately after `cmd-db` + DRV2 init, and **never zeroes** `CN0`/`SN0`/`SH0`/`MC0`/`QUP0`/`QUP1` while any device is active! Dynamic scaling down to zero happens only in Stage 2/3 after per-device tracking is proven.

---

### 2.4 CPU Idle & Frequency Scaling (`EPSS` DVFS + PSCI `_LPI` + Windows PPM / DRIPS)

#### A. SM7325 3-Domain `EPSS` Architecture (`spacewar.dts:1180-1325` & `qcpep7325.sys` `0x1bdc08..0x1bdc38`)

| Domain | CPUs | Microarchitecture | Physical Base | Size | DCVSh IRQ (GSI / SPI) | `spacewar.dts` Capacity (`dmips`) |
|---:|---|---|---:|---:|---:|---:|
| **0 (Silver)** | CPU 0–3 (`MPIDR 0x000..0x300`) | 4x Kryo 670 Silver (Cortex-A55) | **`0x18591000`** | `0x1000` | `0x3E` (`62` / SPI `30`) | `0x400` (`1024`) |
| **1 (Gold)** | CPU 4–6 (`MPIDR 0x400..0x600`) | 3x Kryo 670 Gold (Cortex-A78) | **`0x18592000`** | `0x1000` | `0x3F` (`63` / SPI `31`) | `0x79A` (`1946`) |
| **2 (Prime)** | CPU 7 (`MPIDR 0x700`) | 1x Kryo 670 Prime (Cortex-A78) | **`0x18593000`** | `0x1000` | `0x33` (`51` / SPI `19`) | `0x7C1` (`1985`) |

- **EPSS Register Offsets** (Linux mainline `drivers/cpufreq/qcom-cpufreq-hw.c` `epss_offsets`, `qcom,lut-row-size = 4` from `spacewar.dts:1185`):
  - `+0x000` `REG_ENABLE`: Bit 0 = 1 if EPSS enabled by firmware (note `spacewar.dts:1186` sets `qcom,skip-enable-check`, meaning SM7325 firmware enables EPSS before HLOS and `REG_ENABLE` may read 0 or 1 — verify in Stage 0 `[UNVERIFIED ON LIVE HW]`!).
  - `+0x020` `REG_DOMAIN_STATE`: Current HW-granted frequency/voltage index (`bits[7:0]` = index, `bits[15:8]` = thermal/DCVSh throttled limit index).
  - `+0x0BC` `REG_DCVS_CTRL`: Bit 0 enables hardware DCVS throttle interrupt.
  - `+0x110` `REG_LUT_TABLE`: Up to 40 entries, **4-byte stride** (`lut_row_size = 4`). Each 32-bit entry `data`:
    - `src = (data >> 30) & 0x3`, `lval = data & 0xFF` (or `0x3FF` on newer EPSS; check `bits[9:0]` in Stage 0 `[UNVERIFIED ON LIVE HW]`), `core_count = (data >> 16) & 0x7`.
    - Frequency: `freq_hz = (src ? 19200000ULL : 19200000ULL) * lval` (for XO=19.2 MHz, `lval * 19.2 MHz`; stop scanning when `data == prev_data` or `lval == 0`).
  - `+0x304` `REG_INTR_EN`, `+0x308` `REG_INTR_CLR`, `+0x30C` `REG_INTR_STATUS`: Thermal/LMh DCVSh throttle IRQ control.
  - `+0x320` `REG_PERF_STATE`: Write target LUT index `0..(N-1)` here to change cluster frequency! (Hardware performs voltage+PLL ramp autonomously in ~50 µs.)
  - `+0x3C4` `REG_CYCLE_CNTR`: Free-running delivered cycle counter for `PEP_NOTIFY_PPM_FEEDBACK_READ` (`ActualCount` vs `CNTVCT_EL0` `NominalCount`).

- **Windows PPM Integration**:
  - `PEP_NOTIFY_PPM_QUERY_DOMAIN_INFO` (`0x2A`): Report `DomainId = 0/1/2`, `CoordinationType = PROCESSOR_DOMAIN_COORDINATION_HW_ALL (2)`, `SchedulerDirectedTransitionsSupported = TRUE`, `IdleProcessorsDiscounted = TRUE` (matches `qcpep.wd7325.inf:176-177`).
  - `PEP_NOTIFY_PPM_QUERY_DISCRETE_PERF_STATES` (`0x29`): Populate directly from the Stage 0/boot-read EPSS LUT (in MHz), scaling `Performance` proportionally to `capacity-dmips-mhz` (`Silver=1024`, `Gold=1946`, `Prime=1985` -> heterogeneous HGS ranking for Windows 11 scheduler!).
  - `PEP_NOTIFY_PPM_PERF_SET_STATE` (`0x2B`): Clamp `DesiredPerformanceState` to `[Min, Max]` and write `WRITE_REGISTER_ULONG(epss_base + 0x320, idx)`.
  - `PEP_NOTIFY_PPM_PARK_SELECTION_V2` (`0x1F`): Prefer parking Silver/Gold cleanly per `PrefBigCpus = 0x7546` (Gold 5, 6, 4, Prime 7 unpark order).

#### B. PSCI 1.0 CPU/Cluster/Platform Idle (`_LPI`) & Modern Standby (DRIPS)

Grounded in `spacewar.dts:16708-16895` and `dsdt_v30/DSDT.dsl:16155-16450`:

| Hierarchy Level | DSDT `_LPI` Name | DSDT Entry Param (`FFixedHW` / Int) | `spacewar.dts` PSCI Param | Residency / Latency (µs) | Context Lost | `EpiPep` Stage Enabled |
|---|---|---|---|---:|---|---|
| **CPU 0–7 (C1)** | `KryoSilver/Gold*.C1` | `0xFFFFFFFF` (WFI) | `0x00000001` | `0 / 0` (`121 / 60`) | None | **Stage 1 (Always ON)** |
| **CPU 0–7 (C2)** | `Kryo*.C2` | `0x00000002` | — | `400 / 100` | None (Disabled in DSDT `Flags=0`) | Disabled |
| **CPU 0–7 (C3)** | `Kryo*.C3` (`pc`) | **`0x40000003`** | **`0x40000003`** | `1774 / 901` (Silver), `2207 / 1244` (Gold) | `CoreContextLost (1)` + Local Timer Stop | **Stage 3** |
| **CPU 0–7 (C4)** | `Kryo*.C4` (`rail-pc`) | **`0x40000004`** | **`0x40000004`** | `4001 / 915` (Silver), `5555 / 1854` (Gold) | `CoreContextLost (1)` + ParentLevel 2 | **Stage 3** |
| **Cluster (`CLUS`)** | `L3Cluster.D2` | `0x0020` | `0x0010` | `5900 / 3000` | Disabled in DSDT (`Flags=0`) | Disabled |
| **Cluster (`CLUS`)** | `L3Cluster.D4` (`l3-pc`) | **`0x0040`** | **`0x0040`** | `6000 / 3300` | L3 Cache/Cluster reset (`is-reset`) | **Stage 3** |
| **Platform (`SYSM`)** | **`platform.DRIPS`** | **`0xB300`** (`0xB300 \| 0x40 = 0xB340` `llcc-off`; `0x1340` `cx-ret`) | **`0x1340` / `0xB340`** | `9500 / 6000` | SoC CX retention / LLCC-off + **RPMh Notify** | **Stage 3 (DRIPS)** |

- **Critical Stage 3 DRIPS Requirements**:
  1. **RPMh Sleep/Wake TCS Flush**: Inside `PEP_NOTIFY_PPM_LPI_PRE_EXECUTE` (`0x25`), when `CoordinatedStates` contains `platform.DRIPS` (`0xB300`), verify Active TCS 0–1 are idle (if busy, return `STATUS_UNSUCCESSFUL` or veto!) and program Sleep TCS 2–4 (dropping `ACV`, lowering `cx.lvl`/`mx.lvl` to retention, keeping `ldoc3`/`ldoc8` or wake-critical rails as configured) and Wake TCS 5–7 (restoring active rails/BCMs).
  2. **PDC Wake Interrupt Controller (`0x0B220000`, `0x30000` + `0x17C000F0`, `0x60`)**: Before `cx-ret`/`llcc-off`, mirror unmasked wake-capable GIC SPIs (queried via `g_KernelInfo.EnumerateUnmaskedInterrupts`) into the PDC enable/polarity registers using the exact `qcom,pdc-ranges` pin-to-SPI table in `spacewar.dts:636` (`[0..39]->SPI 480..519`, `[40..53]->SPI 140..153`, etc.) `[UNVERIFIED ON LIVE HW]`.
  3. **Sleep Stats Accounting**: Read `rpmh-master-stats@0x0B221200` (`0x60`) for `PEP_DPM_QUERY_SOC_SUBSYSTEM_BLOCKING_TIME` (`0x27`) and `soc-sleep-stats@0x0C3F0000` (`0x400`) for `PEP_NOTIFY_PPM_QUERY_PLATFORM_STATE_RESIDENCIES` (`0x17`).
  4. **Display `W-7b-2` Integration**: `EpiPep.sys` reports `MinimumDStates[DRIPS] = PowerDeviceD3` for `\_SB.GPU0` (`Epinephrine`) in `PEP_DPM_DEVICE_IDLE_CONSTRAINTS` (`0x1A`), blocking `platform.DRIPS` until `Epinephrine` cleanly parks DSI/DPU and transitions to D3 (allowing `disp_cc_mdss_core_gdsc` `0x0AF01004` to collapse and `MM0/MM1` BCMs to drop to 0).

---

## 3. Minimal Bootable OSS PEP Strategy & Anti-Brick Safety

### 3.1 Anti-Brick Testing Architecture for `Start = 0` Boot-Critical Drivers

Replacing a `Start = 0` PEP on a phone's primary Windows partition without isolation carries high risk: a bugcheck in `DriverEntry` or `PEP_DPM_REGISTER_DEVICE` halts boot before `ntfs.sys` crashdump or USB networking comes up. **Never replace `qcpep7325.sys` in-place on the daily-driver Windows installation until Stage 1 passes 10+ cold boots in isolation.**

#### Recommended Gold-Standard Isolation: Native-Boot VHDX Dual BCD Entry
Because a plain `bcdedit /copy {current}` shares the **same** `\Windows\System32\config\SYSTEM` hive (meaning changing `PEP0`'s driver or `Services\qcpep` affects *both* BCD entries!), use a **separate 20 GB native-boot VHDX** on the existing Windows NTFS partition:
1. Create `C:\EpiPepTest.vhdx` (20 GB fixed or dynamic VHDX), clone/apply the known-good Windows 11 ARM64 image + current OSS drivers (`Epinephrine`, `EpiQup`, `EpiFt3680`, `EpiAudio`, `EpiPmicGlink`) onto it.
2. Add a second boot entry via `bcdedit /copy {current} /d "Windows 11 ARM64 (EpiPep Test)"` and point its `device` & `osdevice` to `vhd=[C:]\EpiPepTest.vhdx`, with `testsigning on`, `bootmenupolicy legacy`, `timeout 5`, and `debug on` (KDNET over USB-C Ethernet or UART `COM1` `\_SB.UARD`!).
3. Leave the **default** BCD entry (`{current}`) 100% untouched on stock `qcpep7325.sys`.
4. **Offline Emergency Backstop**: Because Spacewar already supports fastboot-booted Mu-Silicium UEFI + U-Boot multiboot (Android / postmarketOS / WinPE), keep a verified offline rollback script (`restore_stock_pep_offline.ps1`) that mounts the VHDX/partition offline and restores `Services\qcpep Start=0` + `Services\EpiPep Start=4` + `ACPI\QCOM0A17` driver binding.

#### Stage 1 "Zero-Regression / Keep-Clocks-On" MVP Safety Policy
To maximize first-boot probability in Stage 1:
- **Never disable any boot-active clock, GDSC, VRM rail, or BCM** that UEFI enabled (`GCC_UFS_PHY_GDSC`, `DISP_CC_MDSS_CORE_GDSC`, `GCC_HLOS1_VOTE_MMU_TCU_GDS`, `ldoc3`, `ldoc8`, `MC0`/`SH0`/`CN0`/`SN0`/`MM0`/`MM1`/`QUP0`/`QUP1`, `protected-clocks`).
- **Keep `C1` WFI as the ONLY enabled `_LPI` state**: In `PEP_NOTIFY_PPM_LPI_PROCESSOR_STATES` (`0x23`), clear `LpiStates[i].Flags.Enabled = 0` for every state with `Address != 0xFFFFFFFF` (disables `C2`/`C3`/`C4`), and in `PEP_NOTIFY_PPM_LPI_COORDINATED_STATES` (`0x24`), clear `Flags.Enabled = 0` on `L3Cluster.D4` and `platform.DRIPS`. Windows boots and idles safely in WFI with zero CPU context-loss or Sleep-TCS risk!
- **Disable bugcheck-on-unknown-request**: Unlike `qcpep7325.sys` (which calls `KeBugCheckEx(0x14E)` on unsupported clock rates or resource errors), `EpiPep.sys` logs to an in-RAM ring buffer + `DbgPrintEx` and returns `STATUS_NOT_SUPPORTED` / `STATUS_SUCCESS` cleanly.

---

### 3.2 Concrete 4-Stage Implementation Roadmap

#### Stage 0: Read-Only Telemetry Probe (`EpiPepProbe.sys`, `Start = 3`, ZERO Risk)
- **Objective**: Eliminate every `[UNVERIFIED ON LIVE HW]` unknown on live Spacewar silicon while stock `qcpep7325.sys` remains active.
- **Implementation**: Minimal manual-start KMDF driver (`EpiPepProbe.sys`) + CLI (`epipep-probe.exe`) mapping physical ranges strictly **`PAGE_READONLY | PAGE_NOCACHE`** (zero MMIO writes, zero interference with `qcpep7325.sys`!).
- **Live Data to Capture & Freeze into `sm7325_hw_snapshot.h`**:
  1. Full **`cmd-db`** dump (`0x80860000`, `0x20000`): verify magic `0x0C434244`, enumerate EVERY ARC (`SLV_ID=3`), VRM (`SLV_ID=4`), and BCM (`SLV_ID=5`) resource name, 20-bit `addr`, and exact aux bytes (`vlvl[]` corners, BCM `unit`/`width`/`vcd`).
  2. **`APPS_RSC DRV2`** (`0x18220000`): read `RSC_DRV_ID` (`+0x00`), `PRNT_CHLD_CONFIG` (`+0x0C`), `SOLVER_CONFIG` (`+0x20`), `IRQ_ENABLE` (`+0xD00`), and snapshot TCS 0..7 (`+0xD10 + t*0x2A0` stride check!) to verify active/sleep/wake layout and UEFI/qcpep votes for `ldoc3`/`ldoc8`.
  3. **`EPSS` Domains 0/1/2** (`0x18591000`, `0x18592000`, `0x18593000`): read `REG_ENABLE (+0x0)`, `REG_DOMAIN_STATE (+0x20)`, full 40-row `REG_LUT_TABLE (+0x110)` (exact MHz OPPs for Silver/Gold/Prime!), and `REG_CYCLE_CNTR (+0x3C4)`.
  4. **Clock Controllers & GDSCs**: read `GCC` `VOTE0/1/2` (`0x00152000..08`), all 28 GDSC `GDSCR` values (`0x1cef80..0x1cf8c8`), `GPLL0`/`GPLL9`/`GPLL10`/`DISP_CC_PLL0`/`GPU_CC_PLL0` `L_VAL` & `STATUS`, and `MMSS_NOC` QoS (`0x01750000`, `0x01750180`).
  5. **Sleep Stats & PDC**: read `rpmh-master-stats@0x0B221200`, `soc-sleep-stats@0x0C3F0000`, `ddr-stats@0x0C300000`, and `PDC@0x0B220000` ID/enable snapshot.
- **Pass Gate**: 100% clean read-only dump with zero WHEA/SError events; all Stage 1 physical offsets and `cmd-db` entries verified against silicon.

#### Stage 1: Minimal Bootable `EpiPep.sys` (`Start = 0` on Isolated VHDX BCD Entry)
- **Objective**: Boot Windows 11 ARM64 to Desktop with **`qcpep7325.sys` completely disabled (`Start = 4`)** inside the test VHDX, with UFS, USB3, Display (`Epinephrine`), Touch (`EpiFt3680` with `ldoc3`/`ldoc8` pinned!), QUP (`EpiI2cSpb`/`EpiI2c`/`EpiUart`/`EpiSpi`), Audio (`EpiAudio`), and Wi-Fi all alive!
- **Core Modules (`spacewar-pep/src/`)**:
  - `pep_entry.cxx`: `DriverEntry`, `EvtDriverDeviceAdd` (only bind master PEP to `QCOM0A17`/`PNP0D80`; stub thermal PDOs), `EvtDevicePrepareHardware` (connect DRV2 IRQ GSI `0x25`, map MMIO, init `CMD-DB` -> `RSC` -> `GCC` -> `BCM` -> `VRM/ARC` -> `PoFxRegisterPluginEx(V3)`).
  - `pep_cmddb.hxx` + `pep_rsc.hxx`: Read-only `CMD-DB` parser + spinlock-serialized DRV2 Active TCS 0–1 submitter with duplicate-address protection & ISR completion.
  - `pep_rpmh_reg.hxx`: VRM (`mV`/`enable`/`mode`) + ARC (`vlvl` max-corner) aggregator + **persistent board pin for `ldoc3` (2.8V HPM ON) & `ldoc8` (1.8V HPM ON)** + `cx.lvl`/`mx.lvl`/`ebi.lvl` boot floor.
  - `pep_bcm.hxx`: 32-BCM VCD-grouped aggregator + SM7325 `BUSARB` shortest-path router + boot keep-alive floor (`MC0`/`SH0`/`SH2`/`SH4`/`CN0`/`CN1`/`SN0`/`SN7`/`SN8`/`MM0`/`MM1`/`QUP0`/`QUP1`/`ACV`).
  - `pep_clk_gcc.hxx`: Spinlock-serialized `GCC` (`VOTE0/1/2`, CBCR, RCG2 with exact QUP 11-rate table, 28 GDSCs, `protected-clocks` guard).
  - `pep_aeob_parser.hxx`: Clean-room `AeoB` parser + `{55beca03}/{a0e1dd36}` + `{1964f671}` + `{3404daac}` UART P-state + minimal compatibility stubs for `{99f8bbdb}`/`{902fe583}`/`{ecbe47a8}` (if stock USB/SMMU remain present in VHDX).
  - `pep_dpm.cxx`: `PREPARE`, `ABANDON`, `REGISTER`, `UNREGISTER`, `DEVICE_POWER_STATE` (D0/D3), `NOTIFY_COMPONENT_IDLE_STATE` (F0/F1), `POWER_CONTROL_REQUEST`, `WORK`, `REGISTER_DEBUGGER`, and `QUERY/REGISTER/REQUEST_COMPONENT_PERF_*` (for SPI `SP14` 48 MHz DFS).
  - `pep_ppm.cxx`: `QUERY_CAPABILITIES` (`PerformanceStatesSupported = FALSE` in Stage 1, `ParkingSupported = FALSE`, `IdleStateCount = 0`), `LPI_SUPPORTED` (`OverrideLpiStates = FALSE`), `LPI_PROCESSOR_STATES` (enable `C1` WFI only!), `LPI_COORDINATED_STATES` (disable `D4`/`DRIPS`), `LPI_PRE_EXECUTE`/`LPI_COMPLETE` (no-op `STATUS_SUCCESS`).
- **Host-Side Unit Tests (x64 ASan, Mandatory Before First Live Boot)**:
  - `cmd_db_test.cxx` (replays real Stage 0 `cmd-db` binary dump!), `rsc_tcs_test.cxx` (verifies TCS packing, VCD commit bit placement, duplicate-address serialization, ISR completion), `gcc_vote2_test.cxx` (multithreaded RMW serialization & `protected-clocks` refusal), `aeob_test.cxx` (replays `EpiI2cSpb`/`EpiUart`/`EpiSpi` packages), `bcm_router_test.cxx` (verifies QUP/Display/Camera/UFS BCM aggregation).
- **Live Pass Gates (Test VHDX)**:
  - 5 consecutive cold boots to Desktop past 10 minutes with KDNET attached and **zero** WHEA `0x124`, `0x14E`, or `0xA0` bugchecks.
  - `epii2c-spb-test`, `epii2c tfa-id/glyph-id`, `epiuart-test loopback 3000000`, Touch (`EpiFt3680`) survives **10 consecutive Device Manager hardware rescans** without `ldoc3` dropping!
  - UFS read/write soak + USB3 enumeration + Display 120 Hz + Audio playback + Wi-Fi traffic simultaneously clean.

#### Stage 2: Full Clock/GDSC/ICB Dynamics + 3-Domain `EPSS` CPPC DVFS
- **Objective**: Achieve full native SM7325 performance, thermal safety, and active power gating (matching/exceeding stock Windows efficiency).
- **Additions**:
  - Enable `DISPCC` (`0x0AF00000`), `GPUCC` (`0x03D90000`), `VIDEOCC` (`0x0AAF0000`), `CAMCC` (`0x0AD00000`) clock/RCG2/Lucid-5LPE PLL/GDSC drivers with `cx.lvl`/`mx.lvl` voltage-corner prerequisite voting before raising clock rates!
  - Enable **3-Domain `EPSS` DVFS** in `pep_ppm.cxx`:
    - `QUERY_CAPABILITIES`: `PerformanceStatesSupported = TRUE`, `FeedbackCounterCount = 1`, `ParkingSupported = TRUE`, `DiscretePerformanceStateCount = N_domain`.
    - `QUERY_DOMAIN_INFO` (`HW_ALL = 2`, `SchedulerDirectedTransitionsSupported = TRUE`), `QUERY_DISCRETE_PERF_STATES`, `PERF_SET_STATE` -> `EPSS + 0x320`, `FEEDBACK_READ` -> `EPSS + 0x3C4`.
    - Connect `dcvsh0/1/2_int` IRQs (GSIs `0x3E`/`0x3F`/`0x33`) to update `PERF_CONSTRAINTS` (`GuaranteedPerformanceLimit` + `PERFORMANCE_LIMIT_THERMAL`) and fire `GUID_PPM_PERF_CONSTRAINT_CHANGE`.
    - Enable `PARK_SELECTION_V2` / `PARK_MASK` (Silver-first / Gold `0x7546` unpark order).
  - Remove Stage 1 BCM/clock keep-alive floors on non-boot subsystems (`CAMCC`, `VIDEOCC`, `QUP` idle when closed, `USB` suspended) so devices dynamically power-gate on D3/F1; implement `PEP_DPM_REGISTER_CRASHDUMP_DEVICE` (`0x19`) for UFS crashdump bring-up.
- **Live Pass Gates**:
  - Task Manager / `epipep-cli` confirms independent Silver (0–3), Gold (4–6), and Prime (7) frequency scaling from min OPP to boost OPP under load and back to min OPP at idle, with thermal DCVSh throttling verified under sustained workload.
  - Camera (`EpiCam`), Venus (`EpiVenus`), Audio (`EpiAudio`), QUP (`EpiUart`/`EpiI2cSpb`), and GPU (`Akatsuki`) survive repeated D0<->D3 and F0<->F1 cycles with zero SError.

#### Stage 3: Deep Idle / LPM / Modern Standby (DRIPS) & `W-7b-2` Display Collapse
- **Objective**: Full battery-life parity with Android — per-core power collapse (`C3`/`C4`), L3 cluster collapse (`L3Cluster.D4`), and SoC `platform.DRIPS` (`cx-ret` / `llcc-off`) in Modern Standby!
- **Additions**:
  1. **Step 3A — Per-Core PSCI Power Collapse (`C3 = 0x40000003`, `C4 = 0x40000004`)**: Enable `C3` then `C4` in `LPI_PROCESSOR_STATES` (`0x23`); verify wake latency, broadcast timer handoff, and zero spurious hangs across 1-hour idle + bursty workloads.
  2. **Step 3B — L3 Cluster Collapse (`L3Cluster.D4 = 0x40`)**: Enable `D4` in `LPI_COORDINATED_STATES` (`0x24`); verify cache coherency and wake across all 8 cores.
  3. **Step 3C — `platform.DRIPS` (`0xB300` -> `0x1340` `cx-ret`, then `0xB340` `llcc-off`)**:
     - Implement `APPS RSC` **Sleep TCS 2–4 & Wake TCS 5–7** programming in `LPI_PRE_EXECUTE` (`0x25`) / `LPI_COMPLETE` (`0x26`), with `PlatformIdleVeto` whenever Active TCS 0–1 are busy or a non-idle blocker exists.
     - Implement **`PDC` (`0x0B220000`)** wake IRQ mirroring via `g_KernelInfo.EnumerateUnmaskedInterrupts` so power button, touch wake, RTC alarm, Wi-Fi/BT/Modem wake IRQs reliably exit `cx-ret`/`llcc-off`.
     - Implement `PEP_DPM_DEVICE_IDLE_CONSTRAINTS` (`0x1A`), `PEP_DPM_COMPONENT_IDLE_CONSTRAINTS` (`0x1B`), `PEP_NOTIFY_PPM_QUERY_PLATFORM_STATE_RESIDENCIES` (`0x17` from `0x0C3F0000`), and `PEP_DPM_QUERY_SOC_SUBSYSTEM_*` (`0x24..0x28` from `0x0B221200`) for `powercfg /sleepstudy`.
     - Integrate **`W-7b-2` Display Collapse**: when `Epinephrine` transitions to D3 (screen off in Modern Standby), drop `MM0`/`MM1` BCMs, gate `disp_cc` clocks, collapse `disp_cc_mdss_core_gdsc` (`0x0AF01004`), and cleanly re-enable + re-vote on D0 wake!
- **Live Pass Gates**:
  - `powercfg /sleepstudy` reports **>85% SW/HW DRIPS residency** during a 30-minute screen-off Modern Standby session with zero watchdog resets and instant (<1 s) power-button wake with display, touch, audio, BT, and Wi-Fi fully functional.
  - Only after Stage 3 passes on the test VHDX, promote `EpiPep.sys` to the primary Windows installation (retaining `qcpep7325.sys` backup + offline rollback script).

---

## 4. Explicit List of `[UNVERIFIED ON LIVE HW]` Items (Resolved by Stage 0)

1. Exact `cmd-db` (`0x80860000`) 20-bit `addr` and aux payload bytes (`vlvl[]` ARC tables, BCM `unit`/`width`/`vcd`) on Spacewar firmware.
2. Exact `APPS_RSC DRV2` (`0x18220000`) `RSC_DRV_ID` hardware revision (`v2.7` vs `v3`) and confirmed TCS register stride (`0x2A0`), plus snapshot of UEFI's pre-Windows TCS contents for `ldoc3`/`ldoc8`.
3. Exact `EPSS` (`0x18591000..3000`) `REG_ENABLE` boot value, LUT row count, and `lval` bitfield width (`[7:0]` vs `[9:0]`) for Silver, Gold, and Prime clusters.
4. Exact Lucid-5LPE PLL boot-time `L_VAL`/`CONFIG_CTL` registers across `DISPCC`/`GPUCC`/`VIDEOCC`/`CAMCC`.
5. Exact role of `PEP0._CRS` edge IRQs #8–10 (`0x265`, `0x10D`, `0x113`) and exact `PDC` (`0x0B220000`) enable/polarity register offsets on SM7325.
6. Exact contract of `QcXhciFilter7325.sys`'s private query interface `{902fe583-d28a-49c4-a8e0-23efcedcf7c7}` (`0xbb80`) if Stage 1 runs while stock `QcXhciFilter7325.sys` is still installed.
