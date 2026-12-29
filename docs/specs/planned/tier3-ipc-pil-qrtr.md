# Tier 3 Technical Specification: Qualcomm IPC, Shared Memory, Subsystem Loader & Router (`IPCC`, `SMEM`, `SMP2P`, `GLINK SMEM`, `PIL/PAS`, `QRTR`)

**Target Platform:** Nothing Phone (1) (`spacewar` / Qualcomm Snapdragon 778G / `SM7325` / Kodiak) — Windows 11 ARM64 (22H2)
**Status:** Strictly READ-ONLY Implementation-Ready Architecture & Binary Interface Specification
**Evidence Policy:** Every address, IRQ, GUID, struct offset, IOCTL, and SMC ID is grounded in local primary sources (`spacewar.dts`, `DSDT.dsl`, `MemoryMapLib.c`, stock `woa-kodiak` PE binaries & INFs, `spacewar-audio`, `spacewar-port`, `spacewar-sensors`, `opus-session` reports) cross-checked against Linux mainline (`torvalds/linux`). Any live-silicon detail not yet directly observed on the phone is explicitly tagged **`[UNVERIFIED ON LIVE HW]`**.

---

## Executive Summary & Critical Corrections

Static disassembly of the shipping SM7325 driver stack (`qcipcc7325.sys`, `qcglink7325.sys`, `qcipcrouter7325.sys`, `qcpil.sys`, `qcsubsys7325.sys`, `qcrpen.sys`, `QcTrEE.sys`) and comparison against `spacewar.dts` and `DSDT.dsl` uncovered **four high-impact architectural realities** that prevent silent failures and regressions during OSS replacement:

1. **CRITICAL CORRECTION — TZ PAS SMC Service ID is `0x02` (`0x020002xx`), NOT `0x05` (`0x020005xx`):**
   Direct inspection of `qcpil.sys` (RVAs `0x0B138`–`0x0F360`) and Linux mainline `drivers/firmware/qcom/qcom_scm.h` proves `QCOM_SCM_SVC_PIL = 0x02`. The exact TrustZone PAS SMC IDs are `PAS_INIT_IMAGE = 0x02000201`, `PAS_MEM_SETUP = 0x02000202`, `PAS_AUTH_AND_RESET = 0x02000205`, `PAS_SHUTDOWN = 0x02000206`, `PAS_IS_SUPPORTED = 0x02000207`, `PAS_MSS_RESET = 0x02000209`, and `0x0200021A` (extended init/state), plus `QCOM_SCM_MP_ASSIGN = 0x02000C16`. Using `0x02000501` would target the wrong TrustZone service and fail every PAS load.
2. **`qcglink7325.sys` Is Monolithic (SMEM + SMP2P + GLINK + GLINK_SSR):**
   On Windows 11 ARM64, there are no separate `qcsmem.sys` or `qcsmp2p.sys` binaries. `qcglink7325.sys` (`ACPI\QCOM0A84`, `\Device\GLINK`) owns all four layers and publishes **four** `IRP_MN_QUERY_INTERFACE` tables (`SMEM_IF` `0x50` B, `SMP2P_V1` `0x60` B, `SMP2P_V2` `0x70` B, `GLINK_IF` `0xC0` B) plus `\Callback\DriverQCSMEMIF`. A drop-in OSS `EpiGlink` must export all active interfaces (`SMEM_IF`, `SMP2P_V2`, `GLINK_IF`, `\Callback\DriverQCSMEMIF`) so `qcpep7325`, `qcsubsys7325`, `qcwlan7325`, `EpiAudio`, `EpiPmicGlink`, and `EpiSensorRpc` continue working without regression.
3. **`qcipcrouter7325.sys` Exposes BOTH `\Device\IPC` IOCTLs AND a `0x100`-Byte Kernel Query Interface:**
   User-mode clients (`EpiSensors`, `qsocketipcrum.dll`) use `\\.\IPC` (`0x122000`–`0x122023` + `ReadFile`/`WriteFile`), while **17 kernel drivers** (`qcsubsys7325`, `qcwlan7325`, `qcpdsr`, `QcTftpKmdf`, `qcipa7325`, etc.) bind device interface `{58354db3-f2a3-406a-a5fd-3ea0d99ddcdb}` / `{80932dc7-7f69-4040-9312-f9997d587c76}` and query a 28-slot (`0x100`-byte) direct-call table.
4. **Carveout Shift Between `spacewar.dts` and A52s `qcpilEXT7325.inf`:**
   `spacewar.dts` places `adsp@86700000` and `cdsp@88f00000`, whereas the A52s Windows pack (`qcpilEXT7325.inf`) places `ADSP = 0x86100000` and `CDSP = 0x88900000` (`-6 MiB` shift), while `MODEM` (`0x8B800000`, `0x0F600000`) and `WPSS` (`0x9AE00000`, `0x01900000`) match identically. Both fit inside UEFI `PIL Reserved` (`0x85800000`–`0x9C700000`), and ELF images carry fixed physical load addresses (`p_paddr`), so an OSS PIL driver must honor ELF segment `p_paddr` validated against UEFI `PIL Reserved` and TrustZone XPU boundaries.

---

## 0. Primary Evidence Inventory

| Source | Path (under ``) | Role |
|---|---|---|
| Device Tree | `silicium/Mu-Silicium/Resources/DTBs/spacewar.dts` | Authoritative SM7325 HW map, IPCC clients/signals, SMEM, SMP2P, GLINK, PAS IDs, carveouts |
| ACPI DSDT | `silicium/Silicium-ACPI-fork/Platforms/Nothing/spacewar/Decompiled/DSDT.dsl` | Windows ACPI `_HID`, `_CRS`, `_DEP`, GIC GSIs |
| UEFI MemMap | `silicium/Mu-Silicium/Platforms/Nothing/spacewarPkg/Library/MemoryMapLib/MemoryMapLib.c` | Reserved DDR & MMIO regions handed to Windows |
| Stock Drivers | `silicium/woa-kodiak/Drivers/SOC/System/IPCC/qcipcc7325.{sys,inf}` | Shipping IPCC driver (`43,648` B) |
| Stock Drivers | `silicium/woa-kodiak/Drivers/SOC/Buses/GLINK/qcglink7325.{sys,inf}` | Shipping SMEM+SMP2P+GLINK driver (`166,016` B) |
| Stock Drivers | `silicium/woa-kodiak/Drivers/Cellular/IPCRouter/qcipcrouter7325.{sys,inf}` | Shipping IPC Router / QRTR driver (`89,312` B) |
| Stock Drivers | `silicium/woa-kodiak/Drivers/SOC/HexagonLoader/PIL/qcpil.{sys,inf}` + `Extensions/HexagonLoader/PIL/qcpilEXT7325.inf` | Shipping PIL driver (`442,592` B) & carveout config |
| Stock Drivers | `silicium/woa-kodiak/Drivers/Subsystems/CombinedSubsystem/qcsubsys7325.{sys,inf}` + `Extensions/Subsystems/{Audio,Compute,Modem,WPSS}/*.inf` | Shipping subsystem orchestrator (`1,068,264` B) |
| Stock Drivers | `silicium/woa-kodiak/Drivers/SOC/TrEE/QcTrEE.{sys,inf}`, `SOC/ResetPower/ResetProtectionEnabler/qcrpen.{sys,inf}` | TrustZone SMC bridge & RPE notifier |
| OSS Clients | `spacewar-audio/src/{GLINK_APR_SPEC.md,epi_glink.hxx,epi_glink.cxx}` | Proven `GLINK_INTERFACE` consumer (`apr_audio_svc`) |
| OSS Clients | `spacewar-port/src/PMIC_GLINK_SPEC.md` | Proven `GLINK_INTERFACE` consumer (`PMIC_RTR_ADSP_APPS`) |
| OSS Clients | `spacewar-sensors/src/{ADSP_SSC_SPEC.md,FASTRPC_SPEC.md,ipcr/ipcr_abi.hxx,ipcr/ipcr_port.cxx}` | Proven `\\.\IPC` QRTR & `fastrpcglink-apps-dsp` consumer |
| Prior RE | `silicium/opus-session/{FINDINGS.md,report_qcrpen_re.md,report_qcsubsys_irql.md,report_subsys1.md}`, `silicium/blob-analysis/report_wpss.md` | Verified PIL/TrEE/WPSS/ADSP/RPE findings |

---

## 1. SM7325 Hardware, Wire Protocol & Windows KMDF Interface Map

### 1.1 IPCC (Inter-Processor Communication Controller)

#### 1.1.1 Hardware Memory Map & Protocol Addressing

- **UEFI MMIO Window:** `IPC_ROUTER_TOP` at **`0x00400000`**, length **`0x00100000`** (1 MiB, `NS_DEVICE`, `MemoryMapLib.c:50`).
- **Per-(Protocol, Client) Register Page Formula** (verified in `qcipcc7325.sys` RVAs `0x2D30`–`0x2D48`, `0x3144`–`0x3158`, `0x35A8`–`0x35B8`):
  ```c
  // local_client_id = 8 (IPCC_CLIENT_APSS), stored at qcipcc7325.sys .data+0x0EC (RVA 0x60EC)
  // mmio_base       = 0x00400000, stored at qcipcc7325.sys .data+0x0F0 (RVA 0x60F0)
  uint64_t page_pa = 0x00400000ULL + ((uint64_t)protocol_id << 18) + ((uint64_t)local_client_id << 12);
  //                 0x00400000    + protocol_id * 0x40000         + local_client_id * 0x1000
  ```
- **Global Version Register:** `0x00400000 + 0xFC000 = 0x004FC000` (read in `qcipcc7325.sys` RVA `0x3BA0` during hardware init).
- **APSS (`client = 8`) Slices & GIC Interrupts** (verified across `spacewar.dts:754`, `DSDT.dsl:15563`, and `qcipcc7325.sys` `.data` table `0x6110`–`0x6168`):

| Protocol ID | Name (`qcipcc7325`) | APSS Page PA (`0x1000` B) | GIC SPI (`spacewar.dts`) | ACPI GSI (`DSDT.dsl` `IPCC._CRS`) | Max Clients / Signals | Trigger |
|---:|---|---|---|---|---|---|
| `0` | `MPROC` (`MPROCIRQ`) | **`0x00408000`** | `0x0E5` (`229`) | **`0x105` (`261`)** | `32` (`0x20`) / `256` (`0x100`) | Edge, ActiveHigh (ACPI) / Level-High (DT) |
| `1` | `COMPUTE_L0` (`COMPL0IRQ`) | **`0x00448000`** | `0x0E6` (`230`) | **`0x106` (`262`)** | `32` / `256` | Edge, ActiveHigh |
| `2` | `COMPUTE_L1` (`COMPL1IRQ`) | **`0x00488000`** | `0x0E7` (`231`) | **`0x107` (`263`)** | `32` / `256` | Edge, ActiveHigh |
| `3` | `PERIPH` (`PCIEIRQ`) | **`0x004C8000`** | `0x2CA` (`714`) | **`0x2EA` (`746`)** | `32` / `256` | Edge, ActiveHigh |

> Note: `spacewar.dts` declares only `qcom,ipcc@408000` (`reg = <0x408000 0x1000>`, `interrupts = <0 0xe5 4>`) because Linux `qcom-ipcc.c` uses only the MPROC APSS slice. Windows `qcipcc7325.sys` maps the full `0x100000` window from `0x00400000` and connects all 4 GSIs from `ACPI\QCOM06C2` (`\_SB.IPCC`). Note also `qcipcc7325.sys` `.data+0x615C` lists `0x384` as a table default for protocol 3, while `DSDT.dsl` supplies `0x2EA` in `_CRS` (used at runtime).

#### 1.1.2 Exact Register Map (Per-Protocol APSS Page, e.g., `0x00408000`)

Verified identically in Linux mainline `drivers/mailbox/qcom-ipcc.c` and `qcipcc7325.sys` (`0x2D58`, `0x3164`, `0x31B4`, `0x33B8`, `0x35C8`, `0x3828`, `0x3A58`):

| Offset | Register | Access | Bit Layout / Semantics | Verified Site (`qcipcc7325.sys`) |
|---:|---|---|---|---|
| `0x00` | `IPCC_REG_VERSION` | RO | `[31:16]` Major, `[15:0]` Minor | Global at `0x4FC000` (`0x3BA0`) |
| `0x04` | `IPCC_REG_CLIENT_ENABLE` | RW | `[0]` Enable client (`1` = enabled) | `[UNVERIFIED ON LIVE HW]` (boot-enabled by XBL/TZ) |
| `0x08` | `IPCC_REG_CLIENT_CLEAR` | RW | `[0]` `CLEAR_ON_RECV_RD`: `1` = hardware auto-clears signal upon reading `RECV_ID`; `0` = software must write `RECV_SIGNAL_CLEAR` | `0x33B8`–`0x33D8`, `0x3A58`–`0x3A78` |
| `0x0C` | `IPCC_REG_SEND_ID` | WO | `[31:16]` Destination Client ID, `[15:0]` Signal ID (`(dest_client << 16) \| signal`) | `0x2D54`–`0x2D5C` (`IPCC_Trigger`) |
| `0x10` | `IPCC_REG_RECV_ID` | RO | `[31:16]` Source Client ID, `[15:0]` Signal ID; reads **`0xFFFFFFFF`** (`IPCC_NO_PENDING_INTERRUPT`) when FIFO/queue empty | `0x3164`–`0x3174`, `0x32F4`–`0x3310` (ISR loop) |
| `0x14` | `IPCC_REG_RECV_SIGNAL_ENABLE` | WO | `[31:16]` Source Client ID, `[15:0]` Signal ID to unmask | `0x35C4`–`0x35CC` (`RegisterInterrupt`) |
| `0x18` | `IPCC_REG_RECV_SIGNAL_DISABLE` | WO | `[31:16]` Source Client ID, `[15:0]` Signal ID to mask | `0x3824`–`0x382C`, `0x38D8`–`0x38E0` (`Deregister`) |
| `0x1C` | `IPCC_REG_RECV_SIGNAL_CLEAR` | WO | `[31:16]` Source Client ID, `[15:0]` Signal ID to clear (written when `bClearOnRecv == 0`) | `0x3090`–`0x3098`, `0x31B0`–`0x31B8` |

#### 1.1.3 SM7325 MPROC Client IDs & Signal IDs (`spacewar.dts` + `qcglink7325.inf`)

| Client ID | Macro (`dt-bindings/mailbox/qcom-ipcc.h`) | Subsystem | Active Signals on SM7325 (`spacewar.dts` / `qcglink7325.inf`) |
|---:|---|---|---|
| `0` (`0x00`) | `IPCC_CLIENT_AOP` | Always-On Processor (QMP) | Signal **`0`**: `qcom,qmp-aop@c300000` (`mboxes = <0xa9 0 0>`, `interrupts = <0 0 1>`) |
| `2` (`0x02`) | `IPCC_CLIENT_MPSS` | Modem (AMSS) | Signal **`0`**: GLINK SMEM (`mpss_smem`); Signal **`2`**: SMP2P (`qcom,smp2p-modem`) |
| `3` (`0x03`) | `IPCC_CLIENT_LPASS` | Audio DSP (ADSP) | Signal **`0`**: GLINK SMEM (`adsp_smem`); Signal **`2`**: SMP2P (`qcom,smp2p-adsp`); Signal **`3`**: `ipcc-self-ping-adsp` |
| `6` (`0x06`) | `IPCC_CLIENT_CDSP` (`NSP0`) | Compute DSP (CDSP) | Signal **`0`**: GLINK SMEM (`dsps_smem`); Signal **`2`**: SMP2P (`qcom,smp2p-nsp`); Signal **`3`**: `ipcc-self-ping-cdsp` |
| `8` (`0x08`) | `IPCC_CLIENT_APSS` | Application Processor (Local) | Signal **`2`**: `ipcc-self-ping-apss` (`mboxes = <0xa9 8 2>`) |
| `24` (`0x18`) | `IPCC_CLIENT_WPSS` | Wireless Processor (WCN6750) | Signal **`0`**: GLINK SMEM (`wpss_smem`); Signal **`2`**: SMP2P (`qcom,smp2p-wpss`) |

#### 1.1.4 Windows KMDF Contract (`\Device\IPCC` / `qcipcc7325.sys`)

- **ACPI Binding:** `ACPI\QCOM06C2` (`\_SB.IPCC`), `StartType = SERVICE_BOOT_START (0)`, `LoadOrderGroup = Filter`.
- **Device Name:** `\Device\IPCC` (`WdfDeviceInitAssignName`).
- **Device Interface Class & Query Interface GUID (same GUID for both, RVA `0x5168`/`0x5180`):**
  **`{2130e2ee-62f7-4e86-af75-0aa920ef6422}`**
- **Complete Consumer List (scanned across all `.sys`/`.dll` in `woa-kodiak/Drivers`):** **ONLY TWO DRIVERS** — **`qcglink7325.sys`** and **`qcpep7325.sys`** (`AOP` QMP doorbell).
- **`IPCC_INTERFACE` (`Size = 0x50`, `Version = 1`, built at `qcipcc7325.sys` `0x1AB8`–`0x1B04`):**

```c
// GUID: {2130e2ee-62f7-4e86-af75-0aa920ef6422}
typedef INT32 IPCC_ERR; // 0=OK, -1=GEN_ERR, -2=NO_MEM, -3=ARG, -4=DUP, -5=NOT_FOUND, -6=UNUSED, -7=UNSUPPORTED
typedef void (*IPCC_CB)(void* CbData, UINT32 ClientId, UINT32 SignalId); // runs in ISR/DIRQL or DPC!

typedef struct _IPCC_INTERFACE {
    UINT16 Size;                         // 0x00: 0x50
    UINT16 Version;                      // 0x02: 1
    UINT32 Reserved04;
    void*  Context;                      // 0x08: NULL
    void (*InterfaceReference)(void*);   // 0x10: NULL
    void (*InterfaceDereference)(void*); // 0x18: NULL
    // 0x20 (RVA 0x2900): Attach to a protocol (0=MPROC, 1=COMPUTE_L0, 2=COMPUTE_L1, 3=PERIPH)
    IPCC_ERR (*Attach)(void** OutHandle, UINT32 ProtocolId);
    // 0x28 (RVA 0x29F0): Detach protocol handle
    IPCC_ERR (*Detach)(void** InOutHandle);
    // 0x30 (RVA 0x2A60 -> 0x3408): Register ISR callback for inclusive range [SigLow..SigHigh] from ClientId
    IPCC_ERR (*RegisterInterrupt)(void* Handle, UINT32 ClientId, UINT32 SigLow, UINT32 SigHigh, IPCC_CB Callback, void* CbData);
    // 0x38 (RVA 0x2BA0 -> 0x36C8): Deregister callback for [SigLow..SigHigh] from ClientId and disable in HW
    IPCC_ERR (*DeregisterInterrupt)(void* Handle, UINT32 ClientId, UINT32 SigLow, UINT32 SigHigh);
    // 0x40 (RVA 0x2CE0): Write SEND_ID (+0x0C) for each signal in [SigLow..SigHigh] to DestClientId
    IPCC_ERR (*Trigger)(void* Handle, UINT32 DestClientId, UINT32 SigLow, UINT32 SigHigh);
    void*  Reserved48;                   // 0x48: NULL
} IPCC_INTERFACE;
static_assert(sizeof(IPCC_INTERFACE) == 0x50, "IPCC_INTERFACE");
```

- **ISR/Spinlock Contract:** `qcipcc7325.sys` dispatches `Callback(CbData, src_client, signal)` directly from its interrupt loop (`0x3290`–`0x329C`) after releasing the per-protocol spinlock (`KeReleaseSpinLock`) and after clearing `RECV_SIGNAL_CLEAR` (when `bClearOnRecv == 0`). `EpiIpcc` must loop reading `RECV_ID` until `0xFFFFFFFF`, clear before callback, and keep the callback non-blocking.

---

### 1.2 SMEM (Qualcomm Shared Memory)

#### 1.2.1 Physical Region, Base Discovery & Hardware Spinlock

| Resource | Physical Base | Size | Source |
|---|---:|---:|---|
| **SMEM Main Region** | **`0x80900000`** | **`0x00200000`** (2 MiB) | `spacewar.dts:62` (`smem@80900000`, `no-map`), `MemoryMapLib.c:18` (`UNCACHED_UNBUFFERED_XN`) |
| **SMEM Partition TOC** | **`0x80AFF000`** (`base + size - 0x1000`) | **`0x00001000`** (4 KiB) | Last 4 KiB of SMEM region (`drivers/soc/qcom/smem.c`) |
| **`TZ_WONCE` / SMEM Target Info** | **`0x01FD4000`** | **`0x00000008`** (8 B) | `qcglink7325.inf:94` (`TZ_WONCE_PA`, inside `TCSR_TCSR_REGS` `0x01FC0000`+`0x30000`). Holds `{u32 smem_base_pa, u32 smem_size}` (`0x80900000`, `0x200000`) written by XBL. `[UNVERIFIED ON LIVE HW]` (confirm exact bytes on live silicon; fallback to `0x80900000`/`0x200000`) |
| **`TCSR_MUTEX` (HW Spinlock)** | **`0x01F40000`** | **`0x00020000`** (128 KiB) | `spacewar.dts:7652` (`syscon@1f40000`, `hwlock` stride `0x1000`, lock index **`3`** -> **`0x01F43000`**); `qcglink7325.inf:92` (`HWMutexReg_PA`) |

- **TCSR Hardware Mutex Protocol (`0x01F43000`, lock #3, APPS owner ID = `1`):**
  - Acquire: Write `1` (`APPS_LOCK_ID`) to `*(volatile uint32_t*)(0x01F43000)`, `dmb sy`, read back; owned iff value == `1`. Spin with bounded timeout (e.g., 100 ms / `KeStallExecutionProcessor`) — must hold local spinlock / disable preemption on APPS first.
  - Release: `dmb sy`, write `0` to `*(volatile uint32_t*)(0x01F43000)`.
- **Mapping Attributes:** Map `0x80900000` (2 MiB) with `MmMapIoSpaceEx(..., PAGE_READWRITE | PAGE_NOCACHE)` (or Write-Combined only if strictly obeying `dmb` + cacheline alignment; `UNCACHED_UNBUFFERED_XN` / `MmNonCached` is mandatory for uncached heap & TOC coherence).

#### 1.2.2 On-Memory SMEM Layout (Verified Against `drivers/soc/qcom/smem.c` & `qcglink7325.sys` Assertions)

1. **Legacy/Global Header at `0x80900000` (`struct smem_header`):**
   - `+0x0000`: `struct smem_proc_comm proc_comm[4]` (`4 × 16 = 0x40` B)
   - `+0x0040`: `uint32_t version[32]` (`0x80` B; APPS writes version at index `SMEM_MASTER_SBL_VERSION_INDEX` / `SMEM_APPS_VERSION_INDEX`, checked by `qcglink7325.sys`: `"smem_init: major version (%d) does not match all procs!"`)
   - `+0x00C0`: `uint32_t initialized` (must be `1`, set by XBL boot loader)
   - `+0x00C4`: `uint32_t free_offset`
   - `+0x00C8`: `uint32_t available`
   - `+0x00CC`: `uint32_t reserved`
   - `+0x00D0`: `struct smem_global_entry toc[512]` (16 B each: `{u32 allocated, u32 offset, u32 size, u32 aux_base}`)
2. **Partition Table (TOC) at `smem_end - 0x1000` (`0x80AFF000`, `struct smem_ptable`):**
   ```c
   #define SMEM_PTABLE_MAGIC        0x544F4324u // "$TOC"
   #define SMEM_PARTITION_MAGIC     0x54525024u // "$PRT"
   #define SMEM_MAX_PARTITIONS      32
   #define SMEM_HOST_GLOBAL         0xFFFFu

   struct smem_ptable_entry {
       uint32_t offset;         // offset from SMEM base (4 KiB aligned)
       uint32_t size;           // partition size in bytes
       uint32_t flags;
       uint16_t host0;          // processor host ID 0
       uint16_t host1;          // processor host ID 1
       uint32_t cacheline;      // cached-heap alignment (typically 64 or 128)
       uint32_t reserved[7];
   }; // 48 bytes

   struct smem_ptable {
       uint32_t magic;          // 0x544F4324 ("$TOC")
       uint32_t version;        // must be 1
       uint32_t num_entries;    // <= 32
       uint32_t reserved[5];
       struct smem_ptable_entry entry[];
   }; // 32-byte header + N * 48 bytes
   ```
3. **Per-Partition Header at `smem_base + entry.offset` (`struct smem_partition_header`):**
   ```c
   struct smem_partition_header {
       uint32_t magic;            // 0x54525024 ("$PRT")
       uint16_t host0;
       uint16_t host1;
       uint32_t size;             // total partition size
       uint32_t offset_free_uncached; // starts at sizeof(header)=0x20, grows UP
       uint32_t offset_free_cached;   // starts at size, grows DOWN
       uint32_t reserved[3];
   }; // 32 bytes

   struct smem_private_entry {
       uint16_t canary;           // 0xA5A5
       uint16_t item;             // SMEM item ID
       uint32_t size;             // payload + padding_data (8-byte aligned)
       uint16_t padding_data;     // bytes of trailing pad inside size
       uint16_t padding_hdr;      // extra header pad (cached entries only)
       uint32_t reserved;
   }; // 16 bytes
   ```
   - Uncached items are allocated linearly from `offset_free_uncached` upward (header immediately precedes payload).
   - Cached items are allocated from `offset_free_cached` downward (header sits at the *top* of the entry: `entry_ptr = part_base + pos - sizeof(smem_private_entry)`).
   - Every allocation or scan that mutates `offset_free_*` MUST hold TCSR hardware mutex #3 (`0x01F43000`).

#### 1.2.3 SM7325 SMEM Host IDs & Key Item IDs

| Host ID | Macro | Subsystem | Partition Partner with APPS (`0`) |
|---:|---|---|---|
| `0` | `SMEM_HOST_APPS` | APSS (Windows 11 ARM64) | Local |
| `1` | `SMEM_HOST_MODEM` | MPSS (AMSS) | `(0, 1)` |
| `2` | `SMEM_HOST_ADSP` | LPASS / ADSP | `(0, 2)` |
| `3` | `SMEM_HOST_WCNSS` | Legacy WCNSS (unused on SM7325; WPSS is `13`) | — |
| `5` | `SMEM_HOST_CDSP` | Turing / NSP0 (CDSP) | `(0, 5)` |
| `7` | `SMEM_HOST_SLPI` | Sensor Low-Power Island (merged into ADSP on SM7325) | — |
| `13` (`0x0D`) | `SMEM_HOST_WPSS` | Wireless Processor Subsystem (WCN6750) | `(0, 13)` |
| `0xFFFF` | `SMEM_HOST_GLOBAL` | Global partition (`host0=0xFFFE, host1=0xFFFE` in TOC) | All |

| Item ID (Dec / Hex) | Name | Partition | Purpose (Verified Source) |
|---:|---|---|---|
| `94` / `0x05E` | `SMEM_SMP2P_CDSP_TO_APPS` | `(0, 5)` | CDSP -> APPS SMP2P (`spacewar.dts:7737`) |
| `137` / `0x089` | `SMEM_HW_SW_BUILD_ID` | Global | SoC ID (`475` = SM7325), platform/board info |
| `421` / `0x1A5` | `SMEM_SSR_REASON_MSS0` | Global / `(0, 1)` | MPSS crash reason string (`spacewar.dts:8250`) |
| `423` / `0x1A7` | `SMEM_SSR_REASON_LPASS0` | Global / `(0, 2)` | ADSP crash reason string (`spacewar.dts:8281`) |
| `428` / `0x1AC` | `SMEM_SMP2P_APPS_TO_MODEM` | `(0, 1)` | APPS -> MPSS SMP2P (`spacewar.dts:7773`) |
| `429` / `0x1AD` | `SMEM_SMP2P_APPS_TO_ADSP` | `(0, 2)` | APPS -> ADSP SMP2P (`spacewar.dts:7680`) |
| `432` / `0x1B0` | `SMEM_SMP2P_APPS_TO_CDSP` | `(0, 5)` | APPS -> CDSP SMP2P (`spacewar.dts:7737`) |
| `435` / `0x1B3` | `SMEM_SMP2P_MODEM_TO_APPS` | `(0, 1)` | MPSS -> APPS SMP2P (`spacewar.dts:7773`) |
| `443` / `0x1BB` | `SMEM_SMP2P_ADSP_TO_APPS` | `(0, 2)` | ADSP -> APPS SMP2P (`spacewar.dts:7680`) |
| `469` / `0x1D5` | `SMEM_IMAGE_VERSION_TABLE` | Global | 32 × 128 B firmware image version entries |
| **`478` / `0x1DE`** | **`SMEM_GLINK_NATIVE_XPRT_DESCRIPTOR`** | Per-edge `(0, host)` | 16-byte GLINK SMEM TX/RX head/tail descriptor |
| **`479` / `0x1DF`** | **`SMEM_GLINK_NATIVE_XPRT_FIFO_0`** | Per-edge `(0, host)` | GLINK SMEM FIFO 0 (TX for lower host ID = APPS `0`) |
| **`480` / `0x1E0`** | **`SMEM_GLINK_NATIVE_XPRT_FIFO_1`** | Per-edge `(0, host)` | GLINK SMEM FIFO 1 (RX for lower host ID = APPS `0`) |
| `601` / `0x259` | `SMEM_SSR_REASON_CDSP0` | Global / `(0, 5)` | CDSP crash reason string (`spacewar.dts:8311`) |
| `616` / `0x268` | `SMEM_SMP2P_APPS_TO_WPSS` | `(0, 13)` | APPS -> WPSS SMP2P (`spacewar.dts:7809`) |
| `617` / `0x269` | `SMEM_SMP2P_WPSS_TO_APPS` | `(0, 13)` | WPSS -> APPS SMP2P (`spacewar.dts:7809`) |
| `626` / `0x272` | `SMEM_SSR_REASON_WPSS0` | Global / `(0, 13)` | WPSS crash reason string (`spacewar.dts:8023`) |

#### 1.2.4 Windows KMDF Contract (`SMEM_INTERFACE` inside `qcglink7325.sys`)

- **Query Interface GUID (RVA `0x1F5E0`):** **`{54415e20-5fc4-4938-8958-31966f441c63}`**, `Size = 0x50`, `Version = 0`.
- **Kernel Callback Object:** `\Callback\DriverQCSMEMIF` (created via `ExCreateCallback` at `qcglink7325.sys` `0x39B24`–`0x39B74`, notified via `ExNotifyCallback` once SMEM is initialized; consumed by `qcpep7325.sys` and `qcdxkm7325.sys`).
- **Consumers (`woa-kodiak` scan):** `qccdi7325.sys`, `qcdxkm7325.sys`, `qcipa7325.sys`, `qcpep7325.sys`, `qcsubsys7325.sys`.
- **6-Slot Vtable (`qcglink7325.sys` `0x39BAC`–`0x39C74`):**

| Offset | RVA | Function (Inferred from Prologue & SMEM API) | Signature |
|---:|---|---|---|
| `0x20` | `0x11930` | `smem_alloc` | `void* (UINT32 smem_type, UINT32 buf_size)` |
| `0x28` | `0x11C50` | `smem_version_set` | `BOOLEAN (UINT32 type, UINT32 version, UINT32 mask)` |
| `0x30` | `0x119E0` | `smem_get_addr` | `void* (UINT32 smem_type, UINT32* buf_size)` |
| `0x38` | `0x12850` | `smem_va_to_pa` (table lookup) | `UINT64 (void* smem_va)` |
| `0x40` | `0x11A90` | `smem_alloc_ex` | `INT32 (smem_alloc_params_type* params)` |
| `0x48` | `0x11B60` | `smem_get_addr_ex` | `INT32 (smem_alloc_params_type* params)` |

> Note: Exact `smem_alloc_params_type` field alignment (flags, remote_host, smem_type, buffer, size) matches Qualcomm's public `smem.h` (`{u32 remote_host, u32 smem_type, void* buffer, u32 size, u32 flags}`); verify each `qcpep7325`/`qcsubsys7325` call site before Stage 2 cutover (`[UNVERIFIED ON LIVE HW]`).

---

### 1.3 SMP2P (Shared Memory Point-to-Point)

#### 1.3.1 Wire Format (`drivers/soc/qcom/smp2p.c`)

```c
#define SMP2P_MAGIC             0x504D5324u // "$SMP"
#define SMP2P_VERSION           1
#define SMP2P_MAX_ENTRY         16
#define SMP2P_MAX_ENTRY_NAME    16
#define SMP2P_FEATURE_SSR_ACK   (1u << 0)
#define SMP2P_FLAGS_RESTART_DONE (1u << 0)
#define SMP2P_FLAGS_RESTART_ACK  (1u << 1)

#pragma pack(push, 1)
typedef struct _SMP2P_SMEM_ITEM {
    UINT32 Magic;                // 0x504D5324 ("$SMP")
    UINT8  Version;              // 1
    UINT8  Features[3];          // bit 0 = SMP2P_FEATURE_SSR_ACK
    UINT16 LocalPid;             // sender SMEM host ID
    UINT16 RemotePid;            // receiver SMEM host ID
    UINT16 TotalEntries;         // 16
    UINT16 ValidEntries;         // number of initialized entries <= 16
    UINT32 Flags;                // RESTART_DONE (0) / RESTART_ACK (1)
    struct {
        CHAR   Name[16];         // NUL-padded ASCII entry name (e.g. "master-kernel")
        UINT32 Value;            // 32-bit state bitmask
    } Entries[16];
} SMP2P_SMEM_ITEM;
#pragma pack(pop)
static_assert(sizeof(SMP2P_SMEM_ITEM) == 20 + 16 * 20, "SMP2P_SMEM_ITEM == 340 bytes");
```

- **Negotiation & SSR Handshake:**
  1. APPS allocates its outbound item (`SMEM_SMP2P_APPS_TO_<PEER>`) in partition `(0, remote_pid)`, initializes `Magic`, `Version=1`, `Features=SSR_ACK`, `LocalPid=0`, `RemotePid`, `TotalEntries=16`, populates outbound entry names, sets `ValidEntries`, executes `dmb sy`, and rings IPCC MPROC `(client, signal=2)`.
  2. On inbound IPCC `(client, signal=2)`, APPS inspects `SMEM_SMP2P_<PEER>_TO_APPS`:
     - If `in->Flags & RESTART_DONE` differs from `out->Flags & RESTART_ACK` (SSR negotiation), mirror `RESTART_ACK` in `out->Flags`, reset cached inbound shadow values, and ring outbound IPCC `(client, signal=2)`.
     - For each valid entry `0 .. in->ValidEntries - 1`, XOR `new_val ^ shadow_val` and dispatch edge/level callbacks for changed bits.

#### 1.3.2 Complete SM7325 SMP2P Table (`spacewar.dts:7678`–`7841` & `qcglink7325.inf:100`–`118`)

> Note: `spacewar.dts` encodes `qcom,smem = <INBOUND_REMOTE_TO_APPS  OUTBOUND_APPS_TO_REMOTE>` (verified against Linux `drivers/soc/qcom/smp2p.c`: `SMP2P_INBOUND = 0`, `SMP2P_OUTBOUND = 1`).

| Peer | SMEM Host (`remote_pid`) | IPCC Client | IPCC Signal (In & Out) | Inbound SMEM Item (`Peer -> APPS`) | Outbound SMEM Item (`APPS -> Peer`) | Entry Names (`Out` / `In`) |
|---|---:|---:|---:|---:|---:|---|
| **ADSP (`lpass`)** | `2` | `3` (`LPASS`) | `2` | **`443` (`0x1BB`)** | **`429` (`0x1AD`)** | `master-kernel` / `slave-kernel`; `rdbg` / `rdbg`; `sleepstate` / `sleepstate_see` |
| **CDSP (`nsp`)** | `5` | `6` (`CDSP/NSP0`) | `2` | **`94` (`0x05E`)** | **`432` (`0x1B0`)** | `master-kernel` / `slave-kernel`; `rdbg` / `rdbg` |
| **MPSS (`modem`)** | `1` | `2` (`MPSS`) | `2` | **`435` (`0x1B3`)** | **`428` (`0x1AC`)** | `master-kernel` / `slave-kernel`; `ipa` / `ipa` |
| **WPSS (`wpss`)** | `13` (`0x0D`) | `24` (`0x18`, `WPSS`) | `2` | **`617` (`0x269`)** | **`616` (`0x268`)** | `master-kernel` / `slave-kernel`; `wlan` / `wlan` |

#### 1.3.3 Exact Subsystem SMP2P Bitmasks (`spacewar.dts:1409`, `8027`, `8256`, `8288`, `8319`)

| Entry | Direction | Bit | Mask | Signal Name (`spacewar.dts` / `qcsubsys7325`) | Meaning |
|---|---|---:|---:|---|---|
| `master-kernel` | APPS -> Peer | `0` | `0x00000001` | `qcom,force-stop` (`ssr` / `stop`) | APPS requests graceful subsystem shutdown/SSR |
| `slave-kernel` | Peer -> APPS | `0` | `0x00000001` | `qcom,err-fatal` (`fatal`) | Subsystem asserted fatal crash (triggers SSR) |
| `slave-kernel` | Peer -> APPS | `1` | `0x00000002` | `qcom,err-ready` (`ready`, `SMP2P_ERR_HDL_RDY`) | Subsystem error handler initialized & alive |
| `slave-kernel` | Peer -> APPS | `2` | `0x00000004` | `qcom,proxy-unvote` (`handover`, `SMP2P_PWR_CLK_RDY`) | Subsystem took over its own clocks/rails; APPS may drop PIL proxy votes |
| `slave-kernel` | Peer -> APPS | `3` | `0x00000008` | `qcom,stop-ack` | Subsystem acknowledged `force-stop` and halted |
| `slave-kernel` | Peer -> APPS | `7` | `0x00000080` | `qcom,shutdown-ack` | Subsystem completed deep shutdown |
| `sleepstate` / `sleepstate_see` | Bi-dir (ADSP) | `0` | `0x00000001` | `smp2p-sleepstate-in` / `out` | APPS awake/sleep notification to ADSP sensor core |
| `wlan` | WPSS -> APPS | `0`, `1` | `0x1`, `0x2` | `qcom,smp2p-force-fatal-error`, `qcom,smp2p-early-crash-ind` | WCN6750 WLAN fatal & early-crash notifications |
| `wlan` | APPS -> WPSS | `0` | `0x00000001` | `wlan-smp2p-out` | APPS -> WCN6750 host state |

#### 1.3.4 Windows KMDF Contract (`SMP2P_V1` / `SMP2P_V2` inside `qcglink7325.sys`)

- **SMP2P v1 GUID (`0x1F620`):** `{42398493-37b3-412a-b8d3-098a9ed09c84}` (`Size = 0x60`, `Version = 1`, 8 slots `+0x20..+0x58`). **Zero consumers** in `woa-kodiak`.
- **SMP2P v2 GUID (`0x1F630`):** **`{4a60e393-4254-45e0-b0e4-0cccf257c3bc}`** (`Size = 0x70`, `Version = 1`, 10 slots `+0x20..+0x68`).
- **Consumers (`woa-kodiak` scan):** **`qcsubsys7325.sys`**, **`qcwlan7325.sys`**, **`qcipa7325.sys`**.
- **10-Slot Vtable (`qcglink7325.sys` `0x39FF8`–`0x3A0EC`):**

| Offset | RVA | Function (Qualcomm `smp2p.h` API) | Role |
|---:|---|---|---|
| `0x20` | `0x0D0C0` | `smp2p_create` | Create/register outbound entry `(ctx**, dest_pid, name)` |
| `0x28` | `0x0D460` | `smp2p_write` | Overwrite outbound 32-bit value `(ctx, data)` -> calls `0xD478(ctx, ~0u, data)` |
| `0x30` | `0x0D470` | `smp2p_modify` | Masked RMW outbound bits `(ctx, clr_mask, set_mask)` & trigger IPCC signal 2 |
| `0x38` | `0x0D560` | `smp2p_register` | Register inbound entry listener `(ctx**, source_pid, name)` |
| `0x40` | `0x0D900` | `smp2p_read` | Read current inbound 32-bit value `(ctx, data*)` |
| `0x48` | `0x0D980` | `smp2p_wait` | Wait on inbound entry event (`KeWaitForSingleObject`, alertable=1) |
| `0x50` | `0x0D9D0` | `smp2p_wait_multiple` | Wait on array of inbound contexts (`KeWaitForMultipleObjects`) |
| `0x58` | `0x0DEF0` | `smp2p_deregister` / `destroy` | Free/deregister context |
| `0x60` | `0x0D380` | `smp2p_modify_ex` (v2) | Extended modify with options/no-irq flag |
| `0x68` | `0x0D860` | `smp2p_deregister_ex` / `get_event` (v2) | v2 extension slot `[UNVERIFIED ON LIVE HW]` (confirm exact args via `qcsubsys7325` call sites before Stage 2) |

---

### 1.4 GLINK SMEM (`qcom_glink_smem` + Windows `\Device\GLINK`)

#### 1.4.1 SMEM Ring Buffer & Pipe Layout (`drivers/rpmsg/qcom_glink_smem.c`)

Each GLINK edge (`mpss`, `lpass`, `cdsp`, `wpss`) lives in SMEM partition `(0, remote_pid)` and uses **3 SMEM items** + **IPCC MPROC signal `0`**:

1. **Descriptor Item `478` (`0x1DE`, 16 bytes = `4 × __le32`):**
   ```c
   typedef struct _GLINK_SMEM_XPRT_DESC {
       volatile UINT32 Fifo0Tail; // Read index of FIFO_0 (written by consumer = remote peer)
       volatile UINT32 Fifo0Head; // Write index of FIFO_0 (written by producer = APPS)
       volatile UINT32 Fifo1Tail; // Read index of FIFO_1 (written by consumer = APPS)
       volatile UINT32 Fifo1Head; // Write index of FIFO_1 (written by producer = remote peer)
   } GLINK_SMEM_XPRT_DESC;
   ```
   - **Rule:** Because APPS has `local_pid = 0 < remote_pid`, **APPS is always FIFO 0 producer (TX) and FIFO 1 consumer (RX)**!
2. **FIFO 0 (`479` / `0x1DF`, TX from APPS) & FIFO 1 (`480` / `0x1E0`, RX to APPS):**
   - Typical size: `16 KiB` (`0x4000`, e.g., allocated by APPS or peer; read actual `size` from `smem_get_addr_ex`!).
   - All commands and payloads are **8-byte aligned** inside the circular FIFO (`aligned_len = (len + 7) & ~7`).
   - **TX write rule:** Available space is `((head >= tail) ? (len - head + tail) : (tail - head))` minus 8-byte sentinel (`sizeof(glink_msg)` so `head != tail` when full). Copy header + payload with wraparound, execute **`dmb st` / `wmb()`**, update `Fifo0Head`, execute **`dmb sy`**, and ring **IPCC MPROC `(remote_ipcc_client, signal = 0)`**.
   - **RX read rule:** Available bytes `avail = (head >= tail) ? (head - tail) : (len - tail + head)`. Read `dmb ld` after reading `Fifo1Head`, peek bytes at `tail + offset (mod len)`, advance `Fifo1Tail`, execute `dmb sy`. If the remote peer sent `GLINK_CMD_READ_NOTIF` (`13`), ring IPCC signal `0` after advancing `Fifo1Tail`.

#### 1.4.2 GLINK Wire Protocol (`drivers/rpmsg/qcom_glink_native.c`)

Every frame starts with an **8-byte little-endian `glink_msg`** header:

```c
typedef struct _GLINK_MSG {
    UINT16 Cmd;
    UINT16 Param1;
    UINT32 Param2;
    // Followed by optional command-specific payload, padded to 8-byte boundary
} GLINK_MSG;
```

| Cmd ID | Macro | `Param1` | `Param2` | Trailing Payload / Semantics |
|---:|---|---|---|---|
| `0` | `GLINK_CMD_VERSION` | `version` (`1`) | `features` (`bit 0` = `INTENTLESS` off for SMEM; `bit 2` = `TRACER_PKT` optional) | Initiates link negotiation (`link_up` once both sides ACK) |
| `1` | `GLINK_CMD_VERSION_ACK` | `version` (`1`) | `features` | Confirms negotiated version/features |
| `2` | `GLINK_CMD_OPEN` | `lcid` (local channel ID) | `name_len` (includes NUL) | Channel ASCII name (`name_len` bytes, 8B padded) |
| `3` | `GLINK_CMD_CLOSE` | `lcid` | `0` | Local channel close request |
| `4` | `GLINK_CMD_OPEN_ACK` | `rcid` | `0` | Peer acknowledges `OPEN` (when both local & remote `OPEN` + `OPEN_ACK` complete -> `GLINK_EVENT_CONNECTED`) |
| `5` | `GLINK_CMD_INTENT` | `lcid` | `count` | `count × {UINT32 size, UINT32 iid}` — advertises RX intent buffers |
| `6` | `GLINK_CMD_RX_DONE` | `rcid` | `iid` | Releases remote's RX intent (`Reuse = FALSE`) |
| `7` | `GLINK_CMD_RX_INTENT_REQ` | `lcid` | `req_size` | Asks remote to queue an RX intent of `>= req_size` bytes |
| `8` | `GLINK_CMD_RX_INTENT_REQ_ACK` | `rcid` | `granted` (`1`/`0`) | Grants or denies peer's intent request |
| `9` | `GLINK_CMD_TX_DATA` | `lcid` | `iid` (remote intent ID) | `{UINT32 chunk_size, UINT32 left_size}` + `chunk_size` payload bytes (8B padded) |
| `11` | `GLINK_CMD_CLOSE_ACK` | `rcid` | `0` | Confirms peer close -> delivers `GLINK_EVENT_LOCAL_DISCONNECTED` |
| `12` | `GLINK_CMD_TX_DATA_CONT` | `lcid` | `iid` | Continuation fragment `{UINT32 chunk_size, UINT32 left_size}` + payload |
| `13` | `GLINK_CMD_READ_NOTIF` | `0` | `0` | Requests peer to kick IPCC doorbell after freeing RX FIFO space |
| `14` | `GLINK_CMD_RX_DONE_W_REUSE` | `rcid` | `iid` | Releases & immediately re-queues same RX intent (`Reuse = TRUE`) |
| `15` | `GLINK_CMD_SIGNALS` | `lcid` | `sigs` (32-bit TIOCM bits) | Out-of-band flow/control signal update (`notify_rx_sigs`) |

#### 1.4.3 SM7325 GLINK Edges & Active Channels (`spacewar.dts` + OSS Drivers)

| Edge (`RemoteSs`) | SMEM Host | IPCC Client / Sig | Key Channels | Primary Consumer on Windows 11 ARM64 |
|---|---:|---|---|---|
| **`lpass`** | `2` | `3` / `0` | `apr_audio_svc` | **`EpiAudio`** (`spacewar-audio`, Q6APR audio) |
| **`lpass`** | `2` | `3` / `0` | `PMIC_RTR_ADSP_APPS` | **`EpiPmicGlink`** (`spacewar-port`, battery/UCSI/charger) |
| **`lpass`** | `2` | `3` / `0` | `fastrpcglink-apps-dsp` | **`EpiSensorRpc`** (`spacewar-sensors`, `sensor_pd` file server) |
| **`lpass`** | `2` | `3` / `0` | `IPCRTR` | **`qcipcrouter7325` / `EpiQrtr`** (QMI SSC `0x190`, `SERVREG_NOTIF` `0x42`) |
| **`lpass`** | `2` | `3` / `0` | `glink_ssr` | Internal SSR broadcast to `mpss`, `cdsp`, `wpss` |
| **`wpss`** | `13` | `24` / `0` | `IPCRTR`, `glink_ssr` | `qcipcrouter7325` / `qcwlan7325` (Wi-Fi QMI) |
| **`mpss`** | `1` | `2` / `0` | `IPCRTR`, `DS`, `DATA*`, `glink_ssr` | `qcipcrouter7325` / future Modem stack |
| **`cdsp`** | `5` | `6` / `0` | `IPCRTR`, `cdsprmglink-apps-dsp`, `glink_ssr` | `qcipcrouter7325` / future CDSP compute |

#### 1.4.4 Exact Windows `\Device\GLINK` KMDF Drop-In Contract (Byte-Verified)

Proven from `qcglink7325.sys` (`0x397BC`–`0x3A298`) and verified live by `EpiAudio`, `EpiPmicGlink`, and `EpiSensorRpc` (`spacewar-audio/src/epi_glink.hxx`):

- **ACPI Binding:** `ACPI\QCOM0A84` (`\_SB.GLNK`), `_DEP = { \_SB.IPCC }` (RPEN removed in v31+ or optional).
- **Device Name:** `\Device\GLINK` (Security ACL: `D:P(A;;GA;;;BA)(A;;GA;;;SY)`).
- **Device Interface Class GUID:** **`{f9d15453-8335-434c-aa72-fcd925f135f3}`**.
- **Query Interface GUID (`IRP_MN_QUERY_INTERFACE`):** **`{dc424aec-4d0f-4a41-8ea6-b33f4ccadf28}`**, `Size = 0xC0`, `Version = 1` (provider writes `Size = 0xC0`, `Version = 0`, `Context/InterfaceReference/InterfaceDereference = NULL` — clients check ref pointers for NULL; OSS `EpiGlink` may set `Version = 1` or `0` and valid ref/deref or NULL, keeping `Size == 0xC0`).
- **Complete `GLINK_INTERFACE` (`0xC0` bytes, 20 slots):**
  - `+0x20` `RegisterLinkStateCb(GLINK_LINK_ID* LinkId, void* Priv)` (`LinkId->Version` MUST be `1`; writes `LinkId->Handle` **before** invoking `LinkNotifier`; invokes `LinkNotifier` synchronously under GLINK spinlock if link is already up)
  - `+0x28` `DeregisterLinkStateCb(GLINK_LINK_HANDLE Handle)` (acquires same spinlock -> guarantees no `LinkNotifier` after return)
  - `+0x30` `Open(GLINK_OPEN_CONFIG* Cfg, GLINK_HANDLE* Handle)` (writes `*Handle` before sending `GLINK_CMD_OPEN`; `CONNECTED` may fire before `Open` returns)
  - `+0x38` `Close(GLINK_HANDLE Handle)` (aborts pending RX intents via `NotifyRxAbort`, pending TX via `NotifyTxAbort`, then delivers `GLINK_EVENT_LOCAL_DISCONNECTED` as final callback)
  - `+0x40` `Tx(Handle, PktPriv, Data, Size, Options)` (IRQL `<= APC_LEVEL`; `Options & 1` = `GLINK_TX_REQ_INTENT` blocks up to `RxIntentReqTimeoutMs` (`0` = infinite); on error frees state & invokes **no** callback; on success `NotifyTxDone` or `NotifyTxAbort` fires exactly once)
  - `+0x48` `Txv(Handle, PktPriv, Iovec, Size, VProvider, PProvider, Options)` (scatter-gather TX)
  - `+0x50` `QueueRxIntent(Handle, PktPriv, Size)` (spinlock-only, safe at `DISPATCH_LEVEL`; provider allocates non-paged buffer)
  - `+0x58` `RxDone(Handle, Ptr, BOOLEAN Reuse)` (spinlock-only, safe at `DISPATCH_LEVEL`; `Reuse=TRUE` sends `GLINK_CMD_RX_DONE_W_REUSE`)
  - `+0x60` `SigsSet`, `+0x68` `SigsLocalGet`, `+0x70` `SigsRemoteGet`
  - `+0x78`–`+0x90` QoS slots (`QosLatency`, `QosCancel`, `QosStart`, `QosGetRampTime` — may return `0` / `-8 NOT_SUPPORTED` for SMEM)
  - `+0x98`–`+0xB8` Tracer packet slots (`TracerPktInit`, `SetEventCfg`, `LogEvent`, `GetSize`, `Copy` — may stub cleanly)
- **Status Codes:** `0` SUCCESS, `-1` INVALID_PARAM, `-3` OUT_OF_RESOURCES, `-4` NO_TRANSPORT, `-5` NO_INTENT, `-6` CHANNEL_NOT_OPEN, `-7` CHANNEL_CLOSED, `-8` NOT_SUPPORTED, `-9` QOS_FAILURE, `-10` INTENT_REFUSED, `-12` INTENT_TIMEOUT.
- **Events:** `0` `CONNECTED`, `1` `LOCAL_DISCONNECTED`, `2` `REMOTE_DISCONNECTED`. Link state: `0` UP, `1` DOWN.
- **Exact `GLINK_OPEN_CONFIG` (`0x90` B) & `GLINK_LINK_ID` (`0x28` B):** Identical to `spacewar-audio/src/epi_glink.hxx:88-123` (verified by `static_assert` against `qcglink7325.sys` `0x1714`–`0x1790` and `0x2738`–`0x282C`).

---

### 1.5 PIL / PAS (`qcom_q6v5_pas` Replacing `qcpil` + `qcsubsys7325`)

#### 1.5.1 TrustZone PAS SMC Interface (PROVEN CORRECTION)

**CRITICAL:** Direct binary inspection of `qcpil.sys` (RVAs `0x0B138`–`0x0F360`) and Linux mainline `drivers/firmware/qcom/qcom_scm.h` proves that **`QCOM_SCM_SVC_PIL = 0x02`** (NOT `0x05`).

- **ARM64 SMC64 Calling Convention** (verified in `QcTrEE.sys` `TREE_ASM` RVA `0x01080`–`0x010D4` and Linux `qcom_scm-smc.c`):
  - `x0` = `ARM_SMCCC_CALL_VAL(ARM_SMCCC_STD_CALL, ARM_SMCCC_SMC_64, ARM_SMCCC_OWNER_SIP, (svc << 8) | cmd)` = **`0xC2000000 | (svc << 8) | cmd`** (note: `FAST_CALL` bit 31 = `0x80000000`, `SMC_64` bit 30 = `0x40000000`, `OWNER_SIP` bits 29:24 = `0x02000000` -> `0xC2000201` on ARM64; legacy 32-bit / PassThrough ID strips bits 31:30 -> `0x02000201`).
  - `x1` = `arginfo` (`nargs | (type0 << 4) | (type1 << 6) | ...`, where `VAL=0`, `RO=1`, `RW=2`, `BUFVAL=3`).
  - `x2..x5` = `arg[0..3]`; if `nargs > 4`, `x5` = physical address of extended 64-bit argument array (DMA-coherent / cache-cleaned).
  - `x6` = session ID (0 for stateless PAS calls).
  - **Busy/Interrupted Retry Loop:** If `smc #0` returns `(INT32)w0 > 0` (`QCOM_SCM_INTERRUPTED = 1`), re-execute `smc #0` (verified in `QcTrEE.sys` `0x10A8`–`0x10B0`: `smc #0; cmp w0, #0; b.gt 0x10A8`). Return values: `x0` = status (`0` success, negative SCM error), `x1..x3` = result words.

| Operation | Legacy / `qcpil.sys` ID | ARM64 SMC64 ID | `arginfo` | Arguments (`arg[0..N]`) | `qcpil.sys` Verified RVA |
|---|---:|---:|---:|---|---|
| **`PAS_INIT_IMAGE`** | **`0x02000201`** | **`0xC2000201`** | `0x22` (2 args: VAL, RW) | `(pas_id, metadata_phys)` | `0x0B150`, `0x0B164`, `0x0BF68` |
| **`PAS_MEM_SETUP`** | **`0x02000202`** | **`0xC2000202`** | `0x03` (3 args: VAL×3) | `(pas_id, mem_phys, mem_size)` | `0x0B148`, `0x0B168`, `0x0D954` |
| **`PAS_AUTH_AND_RESET`** | **`0x02000205`** | **`0xC2000205`** | `0x01` (1 arg: VAL) | `(pas_id)` | `0x0B140`, `0x0B16C`, `0x0CA38` |
| **`PAS_SHUTDOWN`** | **`0x02000206`** | **`0xC2000206`** | `0x01` (1 arg: VAL) | `(pas_id)` | `0x0B138`, `0x0B170`, `0x0B7C0`, `0x0D1A0` |
| **`PAS_IS_SUPPORTED`** | **`0x02000207`** | **`0xC2000207`** | `0x01` (1 arg: VAL) | `(pas_id)` -> `res[0] = 1` if supported | Linux `qcom_scm.c` `[UNVERIFIED ON LIVE HW]` |
| **`PAS_MSS_RESET`** | **`0x02000209`** | **`0xC2000209`** | `0x02` (2 args: VAL×2) | `(pas_id, reset_val)` | `0x0B158`, `0x0B160`, `0x0DEC4` |
| **`PAS_INIT_IMAGE_V2` / Ext** | **`0x0200021A`** | **`0xC200021A`** | extended | Extended PAS metadata / state | `0x0F350`, `0x0F360` |
| **`MP_ASSIGN` (`HYP_ASSIGN`)** | **`0x02000C16`** | **`0xC2000C16`** | `0x1115` (7 args) | Hypervisor stage-2 VMID memory assignment (HLOS=3 <-> MSA/ADSP/WPSS) | `qcpil:0x0EDF8`, `QcTrEE:0x1ED84` |

> **Direct `smc #0` from EL1 on Windows 11 ARM64:** Must be verified in Stage 0 (`[UNVERIFIED ON LIVE HW]`). On SM7325 with VBS/HVCI disabled (current Spacewar baseline), `QcTrEE.sys` executes raw `smc #0` directly from EL1 (`TREE_ASM` `0x10A8`) with no hypervisor proxy required! If HVCI/Hyper-V is ever enabled, SMC calls must either route through `QcTrEE` PassThrough (`{AE865C08-4A07-404D-BE51-D9A0465E23E5}`) or hypercall.

#### 1.5.2 SM7325 PAS IDs, Memory Carveouts & Watchdog IRQs (`spacewar.dts` vs Windows Pack)

UEFI reserves a single contiguous **`PIL Reserved`** block **`0x85800000`–`0x9C700000`** (`0x16F00000` = 367 MiB, `UNCACHED_UNBUFFERED_XN`, `MemoryMapLib.c:21`) plus **`WLAN FW`** **`0x80C00000`** (`0x00C00000` = 12 MiB) and **`IMEM PIL Reloc Table`** at **`0x146AA94C`** (`0xC8` bytes, `spacewar.dts:901`, `qcpilEXT7325.inf:82`).

| Subsystem | PAS ID | Firmware Name (`spacewar.dts` / Win) | `spacewar.dts` Carveout (Base / Size) | A52s `qcpilEXT7325.inf` (Base / Size) | Wdog SPI -> ACPI GSI | Proxy Clocks / Rails (`spacewar.dts`) |
|---|---:|---|---|---|---|---|
| **ADSP (`lpass`)** | **`1` (`0x01`)** | `adsp` / `spacewar_adsp.mbn` | **`0x86700000`** / `0x02800000` (40 MiB) | `0x86100000` / `0x02800000` (`-6 MiB`!) | PDC 6 -> **`0x206`** (`QCOM0A1B`) | `xo`, `vdd_cx`, `vdd_mx`, AOP QMP |
| **MPSS (`modem`)** | **`4` (`0x04`)** | `modem` / `qcmpss7325.mbn` | **`0x8B800000`** / `0x0F600000` (246 MiB) | **`0x8B800000`** / `0x0F600000` (match) | `0x108` -> **`0x128`** (`QCOM0A1C`) | `xo`, `vdd_cx`, `vdd_mss`, AOP QMP |
| **WPSS (`wpss`)** | **`6` (`0x06`)** | `wpss` / `wpss.mbn` | **`0x9AE00000`** / `0x01900000` (25 MiB) | **`0x9AE00000`** / `0x01900000` (match) | `0x24B` -> **`0x26B`** (`QCOM0AE2`) | `xo`, `vdd_cx`, `vdd_mx`, AOP QMP |
| **VENUS (Video)** | **`9` (`0x09`)** | `venus` | **`0x8AD00000`** / `0x00500000` (5 MiB) | `0x8A700000` / `0x00500000` (`-6 MiB`) | — | `vdd`, `core`/`ahb` 200 MHz |
| **GPU Zap (`a660_zap`)** | **`13` (`0x0D`)** | `a660_zap` / `GFXSUC` | **`0x8B71A000`** / `0x00002000` (8 KiB) | `0x8B110000` / `0x00005000` | — | (Handled by GPU/Epinephrine) |
| **IPA (`ipa_fws`)** | **`15` (`0x0F`)** | `yupik_ipa_fws` | **`0x8B710000`** (`ipa_gsi`, `0xA000`) / `0x8B700000` (`ipa_fw`, `0x10000`) | `0x8B100000` / `0x00010000` | — | `pil-force-shutdown` |
| **CDSP (`turing`)** | **`18` (`0x12`)** | `cdsp` / `qccdsp7325.mbn` | **`0x88F00000`** / `0x01E00000` (30 MiB) | `0x88900000` / `0x01E00000` (`-6 MiB`) | `0x242` -> **`0x262`** (`QCOM0AB0`) | `xo`, `vdd_cx`, `vdd_mx`, AOP QMP |
| **TrustedVM** | **`28` (`0x1C`)** | `trustedvm` | `0xD0800000` / `0x076F7000` | N/A | — | Not used on Windows |

> **Carveout Verification Note:** In `report_wpss.md`, `spacewar`'s `wpss.mdt` has `e_entry = 0x9AE00000`. The ELF `PT_LOAD` `p_paddr` range is authenticated by TrustZone against its static XPU table and `PAS_MEM_SETUP(pas_id, min_paddr, aligned_size)`. Relocatable images (`PT_LOAD` flags bit `0x08000000` = `QCOM_MDT_RELOCATABLE`, verified on all 7 LOAD segments of `wpss.mdt` in `report_wpss.md`) may be loaded at any 1 MiB-aligned address inside `PIL Reserved`, and TrustZone adjusts via `PAS_MEM_SETUP`! Still, using the `spacewar.dts` addresses (`ADSP=0x86700000`, `CDSP=0x88F00000`, `MPSS=0x8B800000`, `WPSS=0x9AE00000`) guarantees zero conflict with Android/TrustZone static XPU expectations `[UNVERIFIED ON LIVE HW for non-relocatable segments]`.

#### 1.5.3 ELF32/MBN v6 Segment Loading & Cold-Boot / SSR Recovery Flow

Verified from `report_wpss.md` and Linux `drivers/remoteproc/qcom_q6v5_pas.c` + `drivers/soc/qcom/mdt_loader.c`:

1. **Parse ELF32 Header (`e_machine == 0xA4` Hexagon / DSP6, or ARM for IPA/Venus):**
   - Segment `0` (`PT_NULL`, flags `0x07000000`): ELF header + PHDR table (`b00`).
   - Segment `1` (`PT_NULL`, flags `0x02200000`): MBN v6 Hash Segment (48 B header + 120 B OEM metadata + `N × 48` B SHA-384 hashes + ECDSA P-384 signature + X.509 chain, `b01`).
   - **MDT Metadata Buffer:** Concatenate `ph0` (`ehdr + phdrs`) + `ph1` (`hash segment`) into a physically contiguous, page-aligned DMA buffer (`MmAllocateContiguousMemorySpecifyCache`, `MmCached` + `KeSweepIcacheRange` / clean D-cache to PoC via `dc cvac; dsb sy`).
   - Support **both** single-file `.mbn` (all segments at `p_offset` in one file, e.g., `spacewar_adsp.mbn`, `wpss.mbn`) **and** split `.mdt` + `.bNN` sets.
2. **TrustZone Initialization & Memory Setup:**
   - Call `PAS_INIT_IMAGE(pas_id, mdt_pa)` (`0xC2000201`). TrustZone verifies the OEM root certificate (Nothing NT root `OemId=0x1CF` on `spacewar`), ECDSA P-384 signature, and ELF header SHA-384.
   - Compute `[min_addr, max_addr]` across all `PT_LOAD` segments (`p_memsz > 0`, excluding `QCOM_MDT_TYPE_HASH`); round size up to `MemoryAlignment` (`0x100000` for ADSP/CDSP/WPSS, `0x400000` for MPSS).
   - Call `PAS_MEM_SETUP(pas_id, region_pa, region_size)` (`0xC2000202`).
3. **Load Segments into Carveout:**
   - Map `[region_pa, region_pa + region_size)` uncached (`MmMapIoSpaceEx(..., PAGE_READWRITE | PAGE_NOCACHE)`).
   - For each `PT_LOAD` segment (`p_memsz > 0` and `(p_flags & 0x07000000) != 0x02000000`):
     - `dst = region_va + (p_paddr - min_addr)` (for relocatable) or `p_paddr` (for fixed).
     - Copy `p_filesz` bytes from file offset `p_offset` (or `.bNN`).
     - Zero-fill BSS `[dst + p_filesz, dst + p_memsz)`.
   - `dsb sy`; unmap carveout VA before releasing processor! (Leaving an HLOS VA mapping active after TZ locks the region with XPU risks speculative-prefetch `BugCheck 0x124` external abort — proven by S4 hibernate crash!)
4. **Proxy Votes, Authenticate & Release from Reset:**
   - Vote proxy clocks (`xo`) and rails (`vdd_cx`, `vdd_mx`, `vdd_mss` via RPMh/PEP) + record image base/size in IMEM PIL reloc table (`0x146AA94C`) if desired for crash dumps.
   - Call `PAS_AUTH_AND_RESET(pas_id)` (`0xC2000205`). TZ verifies every LOAD segment's SHA-384 against the hash table, locks XPU permissions, and deasserts Q6V5 reset.
   - Wait (timeout 10 s = `0x2710` ms) for SMP2P `slave-kernel` bits:
     - Bit `1` (`err-ready` = `0x2`) -> subsystem firmware alive.
     - Bit `2` (`proxy-unvote` = `0x4`) -> drop proxy clock/rail votes.
   - Signal `glink` edge bring-up & enumerate ACPI/WDF children (`QWLN` under `WPSS`, etc.).
5. **Subsystem Restart (SSR) Recovery Flow:**
   - **Trigger:** Either GIC Watchdog Bite IRQ (`ADSP 0x206`, `AMSS 0x128`, `CDSP 0x262`, `WPSS 0x26B`) OR SMP2P `slave-kernel` bit `0` (`err-fatal` = `0x1`).
   - **Sequence:**
     1. Read crash reason from SMEM item (`423` ADSP, `421` MPSS, `601` CDSP, `626` WPSS) and log.
     2. Notify local GLINK edge `DOWN` (`GLINK_LINK_DOWN` -> aborts all channels, triggers `EpiAudio`/`EpiPmicGlink`/`EpiSensorRpc` reconnect loops) and send `glink_ssr` cleanup message to sibling edges (`mpss`, `cdsp`, `wpss`, `lpass`), waiting for `glink_ssr` acks.
     3. Notify Windows RPE clients (`\Device\RPEN` / `RPE_PreShutdownClientList` e.g. `qcwlan7325` for WPSS).
     4. If graceful stop requested (not crash): set SMP2P `master-kernel` bit `0` (`force-stop`), wait for `slave-kernel` bit `3` (`stop-ack`, 5 s).
     5. Call `PAS_SHUTDOWN(pas_id)` (`0xC2000206`). TrustZone halts Q6V5 and restores HLOS XPU access to the carveout.
     6. Reset SMP2P `out->Flags` (`RESTART_DONE`/`RESTART_ACK` toggle) and GLINK SMEM FIFO head/tail pointers.
     7. Re-run Steps 1–4 (cold reload) and notify RPE `SUBSYS_AFTER_POWERUP`.

#### 1.5.4 Windows KMDF Contracts (`qcpil.sys` & `qcsubsys7325.sys`)

- **`qcpil.sys` (`ACPI\QCOM06E0`, `\Device\PIL`, `\DosDevices\PIL`):**
  - Device Interface Class: **`GUID_DEVINTERFACE_PIL_TZ = {E2EB84C1-4068-4994-A48F-F3AC0D38DC29}`** (gated on `QcTrEE` PassThrough `{AE865C08-...}` AND SMMU `{B726CD96-...}`).
  - Consumers (`woa-kodiak` scan): **`qcsubsys7325.sys`** and **`qcdxkm7325.sys`** (replaced by `Epinephrine`).
  - Proven IOCTL Set (from `qcpil.sys` `0x4A5D8`–`0x4A628` & `FINDINGS.md` §P2-4):
    - `0x9C412408` `UNLOAD_IMAGE` (`PAS_SHUTDOWN`)
    - `0x9C412410` `AUTH_IMAGE` (`PAS_AUTH_AND_RESET`)
    - `0x9C41241C` `LOAD_IMAGE` (ELF parse + `PAS_INIT_IMAGE` + `PAS_MEM_SETUP` + segment load)
    - `0x9C412434` `REGISTER_SUBSYS` (sent on `PIL_TZ` arrival)
    - `0x9C41245C` `MARK_PRELOADED`, `0x9C412460` `QUERY_LOAD_STATUS`, `0x9C412464` `CHECK_FALLBACK`
    - Additional IOCTLs in table: `0x9C412400`, `0x9C412404`, `0x9C41240C`, `0x9C412420`, `0x9C412428`, `0x9C412454`, `0x9C412458` `[UNVERIFIED ON LIVE HW — decode input/output structs only if keeping stock qcsubsys7325 on top of EpiPil]`.
- **`qcsubsys7325.sys` (`ADSP QCOM0A1B`, `AMSS QCOM0A1C`, `QSM QCOM0A1E`, `SSDD QCOM0A20`, `CDSP QCOM0AB0`, `WPSS QCOM0AE2`):**
  - **Child PDO Enumeration (critical for Wi-Fi):** Once `WPSS` (`QCOM0AE2`) boots, `qcsubsys` enumerates PDO **`QWLN`** (`ACPI\QCOM0A28` / `WPSS\QWLN`, `WaitForD0Entry=1`) to which `qcwlan7325.sys` binds! An OSS `EpiSubsys` replacing `qcsubsys7325.sys` MUST either enumerate the `QWLN` PDO with its `_CRS` resources (`0x17A10040` MSI, `0x80C00000` 12 MiB WLAN FW, 32 GSIs `0x320..0x33F`) or keep `WPSS` PDO pass-through in DSDT so `qcwlan7325.sys` keeps binding.
  - **Known Stock Bug Eliminated by OSS `EpiSubsys`:** `qcsubsys7325.sys` RVA `0x4B214` waits on an uninitialized global QMI `KMUTEX` (`image+0x76568`) unless `SSDD` (`QCOM0A20`) has already completed `EvtDeviceSelfManagedIoInit` (`BugCheck 0x0A`). OSS `EpiSubsys` initializes all synchronization objects in `DriverEntry`.

---

### 1.6 QRTR / IPC Router (`qcipcrouter7325` Replacement)

#### 1.6.1 GLINK `IPCRTR` Transport & Node IDs

- **Local Node ID:** **`ProcessorID = 1`** (`APPS`, verified in `qcipcrouter7325.inf:114`).
- **Configured Edges (`qcipcrouter7325.inf:115`–`191`):** Opens GLINK channel **`"IPCRTR"`** on transport **`"SMEM"`** for 5 edges: **`mpss`**, **`lpass`**, **`dsps`**, **`cdsp`**, **`wpss`**.
- **RX Intent Pools (per edge, from `qcipcrouter7325.inf`):**
  - `16 × 128 B` (`0x80`), `8 × 512 B` (`0x200`), `5 × 1152 B` (`0x480`), `1 × 8320 B` (`0x2080`). (Compare `spacewar.dts`: `5 × 2048 B`, `3 × 8192 B`, `2 × 17408 B` — queueing at least `16 × 128 B`, `8 × 512 B`, `5 × 2048 B`, `3 × 8192 B`, `2 × 17408 B` covers both Windows and jumbo `SNS_CLIENT_JUMBO_REPORT_IND` up to 62 KiB with dynamic `NotifyRxIntentReq`!)
- **Observed / Expected SM7325 QRTR Node IDs:**

| Subsystem | GLINK Edge | QRTR Node ID | Evidence |
|---|---|---:|---|
| **APSS (Windows)** | Local | **`1`** | Proven (`qcipcrouter7325.inf` `ProcessorID=1`) |
| **MPSS (Modem)** | `mpss` | **`0`** | Standard Qualcomm IPC Router processor ID `[UNVERIFIED ON LIVE HW]` |
| **ADSP (incl. `sensor_pd`)** | `lpass` | **`5`** | **LIVE-PROVEN** (`ADSP_SSC_SPEC.md` §8: "The ADSP is node 5: `0x190` v1 at port 14, `0x42` inst 74 at port 3") |
| **CDSP** | `cdsp` | `10` (or `7`/`8`) | `[UNVERIFIED ON LIVE HW]` (discovered dynamically from incoming `NEW_SERVER` / `HELLO` `src_node_id`) |
| **WPSS** | `wpss` | `13` (or `9`) | `[UNVERIFIED ON LIVE HW]` (discovered dynamically from incoming `NEW_SERVER` / `HELLO` `src_node_id`) |

> Note: QRTR routers do **not** hardcode remote node IDs — they learn each edge's remote node ID dynamically from the `src_node_id` of the first `HELLO` / `NEW_SERVER` packet arriving on that GLINK `IPCRTR` channel!

#### 1.6.2 Wire Framing (`net/qrtr/qrtr.c` & `include/uapi/linux/qrtr.h`)

Every packet transmitted over GLINK channel `"IPCRTR"` consists of a **32-byte `qrtr_hdr_v1`** header followed by `size` payload bytes padded to a 4-byte boundary:

```c
#define QRTR_PROTO_VER_1   1u
#define QRTR_PORT_CTRL     0xFFFFFFFEu // (-2) control port
#define QRTR_NODE_BCAST    0xFFFFFFFFu
#define QRTR_TX_FLOW_HIGH  10          // request confirm_rx every 5..10 packets (Windows uses 5/10 window)

typedef struct _QRTR_HDR_V1 {
    UINT32 Version;       // 0x00: 1 (little-endian)
    UINT32 Type;          // 0x04: QRTR_TYPE_*
    UINT32 SrcNodeId;     // 0x08: sender node (1 for APPS)
    UINT32 SrcPortId;     // 0x0C: sender port (0xFFFFFFFE for control)
    UINT32 ConfirmRx;     // 0x10: 1 = request QRTR_TYPE_RESUME_TX flow-control ACK
    UINT32 Size;          // 0x14: payload byte length (excluding 32-byte header & trailing pad)
    UINT32 DstNodeId;     // 0x18: destination node (0xFFFFFFFF for broadcast)
    UINT32 DstPortId;     // 0x1C: destination port (0xFFFFFFFE for control)
} QRTR_HDR_V1;
static_assert(sizeof(QRTR_HDR_V1) == 32, "QRTR_HDR_V1");

typedef enum _QRTR_PKT_TYPE {
    QRTR_TYPE_DATA       = 1,
    QRTR_TYPE_HELLO      = 2,
    QRTR_TYPE_BYE        = 3,
    QRTR_TYPE_NEW_SERVER = 4,
    QRTR_TYPE_DEL_SERVER = 5,
    QRTR_TYPE_DEL_CLIENT = 6,
    QRTR_TYPE_RESUME_TX  = 7,
    QRTR_TYPE_EXIT       = 8,
    QRTR_TYPE_PING       = 9,
    QRTR_TYPE_NEW_LOOKUP = 10,
    QRTR_TYPE_DEL_LOOKUP = 11,
} QRTR_PKT_TYPE;

typedef struct _QRTR_CTRL_PKT {
    UINT32 Cmd;           // 0x00: mirrors hdr.Type (little-endian)
    union {
        struct {
            UINT32 Service;   // 0x04
            UINT32 Instance;  // 0x08 (low byte = QMI version, upper 24 bits = instance)
            UINT32 Node;      // 0x0C
            UINT32 Port;      // 0x10
        } Server;         // NEW_SERVER (4), DEL_SERVER (5), NEW_LOOKUP (10), DEL_LOOKUP (11)
        struct {
            UINT32 Node;      // 0x04
            UINT32 Port;      // 0x08
            UINT32 Reserved[2];
        } Client;         // DEL_CLIENT (6), RESUME_TX (7)
        UINT32 Raw[4];
    };
    UINT32 Padding[5];    // Padded to 40 bytes (0x28) on wire in Linux/Qualcomm IPC Router v1
} QRTR_CTRL_PKT;
static_assert(sizeof(QRTR_CTRL_PKT) == 40, "QRTR_CTRL_PKT");
```

- **Protocol Handshake on GLINK `IPCRTR` Connected:**
  1. Immediately transmit `QRTR_TYPE_HELLO` (`src=(1, 0xFFFFFFFE)`, `dst=(0xFFFFFFFF, 0xFFFFFFFE)`, `size=40`, `ctrl.Cmd=2`).
  2. Remote responds with `QRTR_TYPE_HELLO` followed by one `QRTR_TYPE_NEW_SERVER` per hosted QMI service (e.g., ADSP node `5` advertises `0x190` v1 port `14`, `0x42` inst `74` port `3`, etc.).
  3. Re-announce all locally registered Windows servers (`NEW_SERVER`) to the newly connected edge.
  4. On `GLINK_EVENT_REMOTE_DISCONNECTED` / `GLINK_LINK_DOWN`: purge all routing table entries for that edge's `remote_node_id`, synthesize `REMOVE_SERVER` / `REMOVE_CLIENT` events to local listeners, and fail pending TX waits cleanly.
- **Flow Control:** When a local client sends to `(dst_node, dst_port)` and the per-(src, dst) unconfirmed counter hits the watermark (e.g., 5 packets), set `ConfirmRx = 1`; subsequent sends return `STATUS_DEVICE_BUSY` (`ERROR_BUSY` = 170) until the remote returns `QRTR_TYPE_RESUME_TX` (`Client = {dst_node, dst_port}`). Conversely, whenever an incoming `DATA` packet has `ConfirmRx != 0`, reply immediately with `QRTR_TYPE_RESUME_TX` (`Client = {src_node, src_port}`) to `(src_node, 0xFFFFFFFE)`.

#### 1.6.3 Exact Windows `\Device\IPC` User-Mode & Kernel-Mode Drop-In Contracts

Verified from `qcipcrouter7325.sys` (`0x13300`–`0x150E4`) and live-tested by `spacewar-sensors` (`ipcr_abi.hxx`, `ipcr_port.cxx`):

1. **Device Object, Symlink & Security:**
   - ACPI Binding: `ACPI\QCOM0A0D` (`\_SB.IPC0`), `_DEP = { \_SB.GLNK }`.
   - Device Name: `\Device\IPC`, Symlink: `\DosDevices\IPC` (`\\.\IPC`), Characteristics: `FILE_DEVICE_SECURE_OPEN (0x100)`.
   - Security Descriptor: `D:P(A;;GA;;;BA)(A;;GA;;;SY)(A;;GA;;;LS)(A;;GA;;;S-1-5-84-0-0-0-0-0)` (Administrators, SYSTEM, LocalService, UMDF Host — required by `EpiSensors` UMDF driver!).
2. **User-Mode IOCTLs & `ReadFile`/`WriteFile` Contract (100% Verified):**
   One `HANDLE` = one ephemeral QRTR client port (`(node=1, port=allocated)`).

| IOCTL Code | Method | In / Out Sizes | Semantics (Verified in `qcipcrouter7325.sys` `0x140F4`–`0x150E0`) |
|---:|---|---|---|
| **`0x122000`** | `METHOD_BUFFERED` | `0` / **`20 B`** | Dequeue one control event (pends if queue empty): `{UINT32 event_type, UINT32 f1, UINT32 f2, UINT32 f3, UINT32 f4}`. `event_type`: `0` = `RESUME_TX {node, port}`, `1` = `NEW_SERVER {svc, inst, node, port}`, `2` = `REMOVE_SERVER {svc, inst, node, port}`, `3` = `REMOVE_CLIENT {node, port}` (verified at `0x14498`–`0x1453C`!). |
| **`0x122004`** | `METHOD_BUFFERED` | — | No-op / completes `STATUS_SUCCESS` (`0x14114`–`0x14118`). |
| **`0x122008`** | `METHOD_BUFFERED` | **`16 B`** / **`8 + 16*N B`** | **Find Services:** In `{UINT32 service, UINT32 instance, UINT32 mask, UINT32 capacity}`. Out size MUST equal `8 + 16*capacity` exactly. Compares `service` exactly and `instance & 0xFF` (version byte; `mask` ignored). Out: `{UINT32 total, UINT32 returned, {svc, inst, node, port}[returned]}`. Returns `STATUS_NOT_FOUND` (`ERROR_NOT_FOUND = 1168`) if 0 matches. |
| **`0x12200C`** | `METHOD_BUFFERED` | **`8 B`** / `0` | **Register Server:** In `{UINT32 service, UINT32 instance}` -> announces `QRTR_TYPE_NEW_SERVER` on all edges. |
| **`0x122010`** | `METHOD_BUFFERED` | **`8 B`** / `0` | **Remove Server:** In `{UINT32 service, UINT32 instance}` -> announces `QRTR_TYPE_DEL_SERVER` on all edges. |
| **`0x122017`** | `METHOD_NEITHER` | `0` / `0` | **Wait Data:** Pends until a datagram is queued on this handle; completes with `Information = 8 + payload_size` (including 8-byte address header). Must stay cancellable cleanly (`CancelIoEx`). |
| **`0x12201B`** | `METHOD_NEITHER` | `0` / `0` | **Wait Control Event:** Pends until a control event is queued for `0x122000`. |
| **`0x12201F`** | `METHOD_NEITHER` | `0` / `0` | **Create Port:** Allocates local port ID and binds handle to router database. |
| **`0x122023`** | `METHOD_NEITHER` | `0` / `0` | **Close Port:** Tears down port, announces `DEL_CLIENT` / `DEL_SERVER`, cancels pending waits. |
| **`WriteFile`** | Direct/Buffered | `8 + len` (`len <= 64 KiB`) | Prefix `{UINT32 dst_node, UINT32 dst_port}` + payload. Returns `STATUS_DEVICE_BUSY` (`ERROR_BUSY`) on TX flow-control stall. |
| **`ReadFile`** | Direct/Buffered | `8 + len` | Dequeues next datagram prefixed with `{UINT32 src_node, UINT32 src_port}` + payload. |

3. **Kernel-Mode Device & Query Interfaces (Required by 17 Stock Kernel Drivers!):**
   - **Device Interface Class #1 (`0xD290`):** **`{58354db3-f2a3-406a-a5fd-3ea0d99ddcdb}`** (consumed by `qsocketipcrum.dll` + all 17 kernel clients).
   - **Device Interface Class #2 & Query Interface GUID (`0xD280`):** **`{80932dc7-7f69-4040-9312-f9997d587c76}`**, `Size = 0x100`, `Version = 1`, **28 function pointers** (`+0x20`–`+0xF8`, built at `qcipcrouter7325.sys` `0x1393C`–`0x13B04`: `ipc_router_core_open_with_options`, `close`, `send`, `send_to_name`, `reg_server`, `unreg_server`, `find_all_servers`, `poll`, `qsocket` family `qsocket`/`qbind`/`qconnect`/`qsend`/`qsendto`/`qrecv`/`qrecvfrom`/`qpoll`/`qclose`/`qsetsockopt`/`qgetsockopt`).
   - **Consumers (`woa-kodiak` scan):** `QcTftpKmdf`, `qcSubsysThermalMgr`, `qcadcm7325`, `qcccidbridge7325`, `qcdiagcsi7325`, `qcdiagrouter7325`, `qcdplbridge7325`, `qcipa7325`, `qcmbbnetadapterfilter7325`, `qcpdsr`, `qcremoteat7325`, `qcremotefs7325`, `qcrmnetbridge7325`, `qcslimbus7325`, `qcsubsys7325`, `qcthermalmdm7325`, `qcwlan7325`.
   - **Critical Implication:** If `EpiQrtr` replaces `qcipcrouter7325.sys` while stock `qcsubsys7325`, `qcpdsr`, `QcTftpKmdf`, or `qcwlan7325` are still loaded, `EpiQrtr` MUST implement the `0x100`-byte `{80932dc7-...}` kernel query interface (`[UNVERIFIED ON LIVE HW — exact per-slot signatures of slots +0x20..+0xF8 require a dedicated 1-day static RE pass over qcipcrouter7325.sys RVAs 0x4DB0–0x7640]`).

---

## 2. Replacement Dependency Order (Zero-Regression Domino Plan)

### 2.1 Live Dependency Graph (Proven From Binary GUID Scan & DSDT v36)

```mermaid
flowchart TD
    HW["SM7325 Silicon: IPCC 0x408000 / SMEM 0x80900000 / TCSR 0x1F43000 / TZ SMC"]
    IPCC["1. qcipcc7325 (QCOM06C2)\n-> EpiIpcc\nGUID {2130e2ee}"]
    PEP["qcpep7325 (QCOM0A17)\n(uses IPCC_IF, SMEM_IF, CB_SMEMIF)"]
    GLINK["2. qcglink7325 (QCOM0A84)\n-> EpiGlink (SMEM+SMP2P+GLINK+SSR)\n4 Query IFs + CB_SMEMIF"]
    IPCR["3. qcipcrouter7325 (QCOM0A0D)\n-> EpiQrtr\n\\\\.\\IPC + {80932dc7} 0x100B IF"]
    TREE["QcTrEE (QCOM04DE)\nSMC64 Bridge"]
    PIL["4. qcpil (QCOM06E0)\n-> EpiPil (Direct SMC64 PAS)\nGUID {E2EB84C1}"]
    SUBSYS["5. qcsubsys7325 (ADSP/WPSS/CDSP/AMSS)\n-> EpiSubsys (ADSP/WPSS/CDSP/MPSS)"]
    AUDIO["EpiAudio (OSS)\napr_audio_svc"]
    PMIC["EpiPmicGlink (OSS)\nPMIC_RTR_ADSP_APPS"]
    RPC["EpiSensorRpc (OSS)\nfastrpcglink-apps-dsp"]
    SENS["EpiSensors (OSS)\n\\\\.\\IPC QMI 0x190"]
    WLAN["qcwlan7325 (QWLN)\nSMP2P_V2 + IPCR + WPSS PDO"]

    HW --> IPCC
    HW --> GLINK
    HW --> TREE
    IPCC --> PEP
    IPCC --> GLINK
    GLINK --> PEP
    GLINK --> AUDIO
    GLINK --> PMIC
    GLINK --> RPC
    GLINK --> IPCR
    GLINK --> SUBSYS
    GLINK --> WLAN
    IPCR --> SENS
    IPCR --> SUBSYS
    IPCR --> WLAN
    TREE --> PIL
    PIL --> SUBSYS
    SUBSYS --> WLAN
```

### 2.2 Exact Domino Replacement Sequence (Zero-Regression Order)

Each domino is independently deployable, testable, and reversible via offline `SYSTEM` hive / DriverStore swap without breaking **Boot**, **Touch (`FT3680`)**, **Display (`Epinephrine`)**, **Audio (`EpiAudio`)**, **Charging/Battery (`EpiPmicGlink`)**, **Sensors (`EpiSensorRpc` + `EpiSensors`)**, **Bluetooth (`EpiUart`)**, or **Wi-Fi (`qcwlan7325`)**:

| Domino | Replaces | OSS Module | Required Drop-In Compatibility Surface | Why This Exact Position |
|---:|---|---|---|---|
| **#1** | `qcipcc7325.sys` (`QCOM06C2`) | **`EpiIpcc.sys`** | `\Device\IPCC`, `{2130e2ee-...}` `0x50`-B vtable (5 slots), 4 GSIs (`0x105/106/107/2EA`), `StartType=0` (`BOOT_START`) | **Lowest blast radius** (~400 LOC!). Only **2** consumers (`qcpep7325`, `qcglink7325`). Proves MMIO, GIC ISR dispatch, and boot-start stability first. |
| **#2** | `qcglink7325.sys` (`QCOM0A84`) *(combines SMEM + SMP2P + GLINK + SSR)* | **`EpiGlink.sys`** | `\Device\GLINK`, `{f9d15453-...}`, **all 4 Query IFs** (`SMEM_IF` `0x50`B, `SMP2P_V1` `0x60`B, `SMP2P_V2` `0x70`B, `GLINK_IF` `0xC0`B), `\Callback\DriverQCSMEMIF`, `glink_ssr` | **Single monolithic Windows provider.** Cannot split `qcsmem`/`qcsmp2p`/`qcglink` into separate stock swaps because stock `qcglink7325.sys` owns all 3. Internally modular (`smem.cxx`, `smp2p.cxx`, `glink_smem.cxx`, `glink_ssr.cxx`), deployed as one drop-in binary. |
| **#3** | `qcipcrouter7325.sys` (`QCOM0A0D`) | **`EpiQrtr.sys`** | `\Device\IPC`, `\DosDevices\IPC` (9 IOCTLs + `ReadFile`/`WriteFile` + ACL), `{58354db3-...}`, `{80932dc7-...}` (`0x100`-B 28-slot kernel IF) | Depends strictly on `GLINK_IF` (`IPCRTR`). Replacing it before PIL/Subsys validates `EpiSensors` (`\\.\IPC`), `qcpdsr`, `QcTftpKmdf`, and `qcwlan7325` QMI cleanly. *(Alternative: if `EpiSubsys` is swapped first and stock Wi-Fi is kept, `{80932dc7-...}` is STILL required by `qcwlan7325` and `QcTftpKmdf`, so implementing `{80932dc7-...}` in Domino #3 is mandatory either way.)* |
| **#4** | `qcpil.sys` (`QCOM06E0`) | **`EpiPil.sys`** | `\Device\PIL`, `PIL_TZ` `{E2EB84C1-...}` + IOCTLs (`0x9C412408/10/1C/34/5C/60/64`), OR private `EpiPil` IF if paired with Domino #5 | Decouples subsystem image loading from `QcTrEE`! Uses direct ARM64 `smc #0` (`0xC2000201/02/05/06/07`, `0xC2000C16`), eliminating the fragile `QcTrEE` + `qcpilEXT7325` registry-location chain. |
| **#5** | `qcsubsys7325.sys` (`ADSP`, `WPSS`, `CDSP`, `AMSS`, `SSDD`) | **`EpiSubsys.sys`** | Binds `QCOM0A1B/0AE2/0AB0/0A1C/0A20`; enumerates **`QWLN`** (`QCOM0A28`) child PDO for `qcwlan7325`; uses `EpiPil` + `EpiGlink` (`SMP2P`/`SMEM`) + `EpiQrtr`; eliminates `BugCheck 0x0A` QMI mutex race and `qcrpen` stall gates | Placed **last** because `qcsubsys` depends on all 4 lower layers (`IPCC -> SMEM/SMP2P/GLINK -> QRTR -> PIL`). Can even be cut over **per-subsystem** (`ADSP` first via `ADSP` Hardware ID, then `CDSP`, then `WPSS` with `QWLN` PDO, then `AMSS`). |

> **What about `qcrpen.sys` (`QCOM06E1`)?** `qcwlan7325`, `qcbtfmuart_hsp7325`, `qccdi7325`, and `qcsubsys7325` all query `RPE_V1`/`RPE_V2` (`{59752ed7-...}` / `{FF74923A-...}`). Leave stock `qcrpen.sys` untouched during Dominos #1–#4 (zero-regression!), and only replace/retire `qcrpen` once stock `qcwlan7325` and `qcbtfmuart` are also replaced by OSS equivalents.

---

### 2.3 Concrete Module Layout (`spacewar-ipc` Repository Structure)

```text
spacewar-ipc/
├── include/
│   ├── ipcc_abi.hxx          // {2130e2ee-...} 0x50-B IPCC_INTERFACE + SM7325 client/signal IDs
│   ├── smem_abi.hxx          // {54415e20-...} 0x50-B SMEM_INTERFACE + TOC/PRT/entry wire structs
│   ├── smp2p_abi.hxx         // {42398493-...}/{4a60e393-...} SMP2P_V1/V2 + $SMP wire struct
│   ├── glink_abi.hxx         // {dc424aec-...} 0xC0-B GLINK_INTERFACE (shared verbatim with epi_glink.hxx)
│   ├── qrtr_abi.hxx          // \\.\IPC IOCTLs + {80932dc7-...} 0x100-B IF + qrtr_hdr_v1/ctrl_pkt
│   └── pil_abi.hxx           // SMC64 PAS IDs (0xC20002xx), ELF32/MBN v6 parser, PIL_TZ IOCTLs
├── core/                     // Pure C++17 portable protocol engines (zero WDK deps -> host unit-testable!)
│   ├── ipcc_core.hxx         // Register state machine, signal range dispatch table
│   ├── smem_core.hxx         // TOC/partition parser, uncached/cached allocator, TCSR spinlock wrapper
│   ├── smp2p_core.hxx        // $SMP negotiation, SSR RESTART_DONE/ACK toggle, bit-diff dispatcher
│   ├── glink_smem_core.hxx   // Circular FIFO ring, 8-byte alignment, cmd framing, intent lifecycle
│   ├── glink_ssr_core.hxx    // glink_ssr channel state machine
│   ├── qrtr_core.hxx         // Routing/service DB, flow-control window, HELLO/NEW_SERVER/RESUME_TX
│   └── pil_elf_core.hxx      // ELF32 + MBN v6 validator, MDT builder, carveout bounds checker
├── drivers/
│   ├── EpiIpcc/              // KMDF 1.33, ACPI\QCOM06C2, BOOT_START
│   ├── EpiGlink/             // KMDF 1.33, ACPI\QCOM0A84, hosts smem+smp2p+glink_smem+glink_ssr
│   ├── EpiQrtr/              // KMDF 1.33, ACPI\QCOM0A0D, \\.\IPC + {80932dc7-...}
│   ├── EpiPil/               // KMDF 1.33, ACPI\QCOM06E0, TREE_ASM-style SMC64 PAS engine
│   └── EpiSubsys/            // KMDF 1.33, ADSP/WPSS/CDSP/AMSS orchestrator + QWLN PDO bus
├── probes/
│   └── EpiIpcProbe/          // Read-only Stage 0 hardware verifier (IPCC ver, TZ_WONCE, SMEM TOC, PAS_IS_SUPPORTED)
└── tests/                    // Host clang-cl / MSVC unit + fuzz + mutation test suites (fake HW/SMEM/peer sims)
```

---

### 2.4 Staged Bring-Up Plan (Stage 0 -> Stage 1 -> Stage 2 -> Stage 3)

#### Stage 0 — Read-Only Hardware Verification Probe (`EpiIpcProbe`)
**Goal:** Close every `[UNVERIFIED ON LIVE HW]` item without replacing any stock driver.
- **Host Gate:** Unit tests for TOC parser, ELF/MBN v6 parser, and SMC64 arginfo encoder pass 100%.
- **Live Checks (strictly read-only MMIO/SMC):**
  1. Read IPCC global version `0x004FC000` and MPROC APSS `0x00408000` (`VERSION`, `CLIENT_ENABLE`, `CLIENT_CLEAR`) -> confirm `CLIENT_ENABLE == 1` and exact `CLEAR_ON_RECV_RD` state.
  2. Read `TZ_WONCE` `0x01FD4000` (8 bytes) -> confirm `{0x80900000, 0x00200000}`.
  3. Read SMEM TOC at `0x80AFF000` -> verify `$TOC` magic, version `1`, dump all active `(host0, host1, offset, size)` partitions (`ADSP=2`, `MPSS=1`, `CDSP=5`, `WPSS=13`), verify items `478/479/480` and SMP2P items `429/443/616/617` are present and `$SMP`-valid.
  4. Execute non-mutating `PAS_IS_SUPPORTED` (`0xC2000207`) directly via EL1 `smc #0` for `pas_id = 1, 4, 6, 9, 13, 15, 18` -> confirms direct EL1 SMC64 works without `QcTrEE`!
  5. Query live `qcipcrouter7325` node IDs for `wpss` and `cdsp` (and dump `qcpil` live registry values under `QCOM06E0\Device Parameters`).

#### Stage 1 — Domino #1: `EpiIpcc.sys` Replacing `qcipcc7325.sys`
- **Host Unit Tests:** Mock 4-protocol MMIO register bank; test range overlap rejection (`-4`), deregister masking (`+0x18`), multi-signal ISR drain loop until `0xFFFFFFFF`, `bClearOnRecv=0` vs `1` clear timing, and concurrent `Trigger` (`+0x0C`) under spinlock stress.
- **Live Verification Gate:**
  - Offline backup `SYSTEM` hive (`SYSTEM.bak-pre-epiipcc`), stage `EpiIpcc.inf` (`ACPI\QCOM06C2`), cold boot.
  - **Pass Criteria:** Clean boot (no `BugCheck`), `qcpep7325` Started (AOP QMP active), stock `qcglink7325` Started, `EpiAudio` plays 48 kHz PCM, `EpiPmicGlink` reports battery/USB-C, `EpiSensors` delivers all 5 sensors, `qcwlan7325` connects to Wi-Fi, `EpiIpcc` ISR counter increments on MPROC `0x105` with 0 spurious/unhandled interrupts over 10 min soak.
  - **Rollback:** Offline restore `SYSTEM.bak-pre-epiipcc` via USB gadget.

#### Stage 2 — Domino #2 (`EpiGlink.sys`) & Domino #3 (`EpiQrtr.sys`)
- **Stage 2A (`EpiGlink.sys` replacing `qcglink7325.sys`):**
  - *Prerequisite static RE:* Confirm exact parameter layout of `SMEM_IF` slots `+0x40`/`+0x48` (`smem_alloc_ex`/`smem_get_addr_ex`) and `SMP2P_V2` slots `+0x60`/`+0x68` against `qcpep7325`/`qcsubsys7325`/`qcwlan7325`.
  - *Host Unit Tests:* Simulated shared-memory 2 MiB buffer with virtual ADSP/WPSS peer: test TCSR lock contention, uncached & cached SMEM partition allocation, SMP2P SSR `RESTART_DONE`/`RESTART_ACK`, GLINK FIFO wraparound on every byte offset (`0..4095`), intent starvation/timeout (`-12`), `Reuse=TRUE` (`RX_DONE_W_REUSE`), and channel close abort ordering (`NotifyRxAbort -> NotifyTxAbort -> LOCAL_DISCONNECTED`).
  - *Live Verification Gate:* Cold boot with `EpiIpcc` + `EpiGlink` + stock `qcipcrouter7325`/`qcsubsys7325`/`qcwlan7325`:
    - `qcpep7325` receives `\Callback\DriverQCSMEMIF` & `SMEM_IF`;
    - `EpiAudio` (`apr_audio_svc`), `EpiPmicGlink` (`PMIC_RTR_ADSP_APPS`), `EpiSensorRpc` (`fastrpcglink-apps-dsp`), and `EpiSensors` (via `IPCRTR`) all work concurrently;
    - `qcwlan7325` connects at full throughput;
    - Trigger `sensor_pd` restart (`RESTART_PD`) and verify clean reconnect without leaks or pool corruption (Driver Verifier enabled on `EpiGlink.sys`!).
- **Stage 2B (`EpiQrtr.sys` replacing `qcipcrouter7325.sys`):**
  - *Prerequisite static RE:* Verify all 28 slot signatures of `{80932dc7-...}` (`0x100`-B kernel IF) consumed by `qcsubsys7325`, `qcpdsr`, `QcTftpKmdf`, and `qcwlan7325`.
  - *Host Unit Tests:* Replay golden `EpiSensors` (`ipcr_port_test`) + `QMI` `SNS_CLIENT_SVC` (`0x190`) + `SERVREG_NOTIF` (`0x42`) + `RESUME_TX` flow-control saturation + `DEL_SERVER`/`BYE` edge-drop scenarios.
  - *Live Verification Gate:* Cold boot with `EpiIpcc` + `EpiGlink` + `EpiQrtr`:
    - `episensorprobe check` enumerates all 24+ QMI services on ADSP node `5`; all 5 Windows sensors stream live;
    - `qcwlan7325` Wi-Fi + `qcpdsr` + `QcTftpKmdf` + `qcsubsys7325` all Started with 0 errors.

#### Stage 3 — Domino #4 (`EpiPil.sys`) & Domino #5 (`EpiSubsys.sys`)
- **Stage 3A (`EpiPil.sys` replacing `qcpil.sys`):**
  - *Host Unit Tests:* Parse real `spacewar` `wpss.mdt`+`wpss.b00..b07` and reassembled `spacewar_adsp.mbn`; verify SHA-384 / PHDR bounds, carveout overlap rejection, unmap-before-auth invariant, and mocked SMC64 `0xC2000201/02/05/06` call sequence + retry-on-`1`.
  - *Live Verification Gate:* First test `EpiPil` loading **CDSP** (`pas_id=18`, currently unused -> zero risk to audio/battery/Wi-Fi!), verify `PAS_AUTH_AND_RESET` returns `0` and CDSP raises SMP2P `err-ready` (`0x2`) + `proxy-unvote` (`0x4`) + GLINK `cdsp` link-up! Then swap `QCOM06E0` for `ADSP` + `WPSS` cold boot.
- **Stage 3B (`EpiSubsys.sys` replacing `qcsubsys7325.sys`):**
  - *Per-Subsystem Rollout:*
    1. Bind `EpiSubsys` to `CDSP` (`ACPI\QCOM0AB0`) only -> verify boot + `PAS_SHUTDOWN` + reload SSR cycle.
    2. Bind `EpiSubsys` to `ADSP` (`ACPI\QCOM0A1B`) -> verify cold-boot `spacewar_adsp.mbn` load, `EpiAudio` + `EpiPmicGlink` + `EpiSensorRpc` + `EpiSensors` all come online with **zero** `BugCheck 0x0A` QMI race!
    3. Bind `EpiSubsys` to `WPSS` (`ACPI\QCOM0AE2`) with `QWLN` (`QCOM0A28`) child PDO enumeration -> verify `qcwlan7325` binds and connects to Wi-Fi, plus forced SSR recovery restores Wi-Fi cleanly.
    4. Extend to `AMSS` (`ACPI\QCOM0A1C`, `pas_id=4`) when cellular modem bring-up begins.

---

## 3. Summary of `[UNVERIFIED ON LIVE HW]` Unknowns

| # | Item | Impact | Closed By |
|---:|---|---|---|
| 1 | Exact `TZ_WONCE` (`0x01FD4000`) 8-byte contents on live Nothing Phone (1) | SMEM base auto-discovery (fallback `0x80900000`/`0x200000` is proven) | Stage 0 `EpiIpcProbe` |
| 2 | Live `IPCC` `CLIENT_ENABLE` (`+0x04`) and `CLIENT_CLEAR` (`+0x08`) reset values | Whether `EpiIpcc` must set `CLIENT_ENABLE=1` or leave XBL default | Stage 0 `EpiIpcProbe` |
| 3 | Direct EL1 `smc #0` acceptance for `0xC2000207` (`PAS_IS_SUPPORTED`) under Windows 11 | Determines whether `EpiPil` calls `smc #0` directly (expected) vs via `QcTrEE` | Stage 0 `EpiIpcProbe` |
| 4 | Exact SM7325 live QRTR node IDs for `wpss`, `cdsp`, `mpss` | Informational only (`EpiQrtr` learns dynamically from `HELLO`) | Stage 0 `EpiIpcProbe` |
| 5 | Whether TrustZone accepts `spacewar.dts` `0x86700000` vs A52s `0x86100000` for `spacewar_adsp.mbn` | Carveout placement in `EpiPil` | Stage 3A live check |
| 6 | Exact parameter layouts of `SMEM_IF` `+0x40/+0x48`, `SMP2P_V2` `+0x60/+0x68`, `PIL` secondary IOCTLs, and `IPCR` `{80932dc7}` 28-slot vtable | Required strictly for binary drop-in compatibility with remaining stock consumers | Dedicated pre-Stage-2/3 static RE |
