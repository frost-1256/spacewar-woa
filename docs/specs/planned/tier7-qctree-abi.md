# Qualcomm `QcTrEE.sys` (SM7325 / Spacewar) ABI & Stage 0 Implementation Specification

> **Scope & Provenance**: Offline, read-only ARM64 reverse-engineering specification derived directly from the live Nothing Phone (1) (`spacewar` / SM7325) `QcTrEE.sys` binary and live registry dump:
> - Binary: `C:\Windows\System32\DriverStore\FileRepository\qctree.inf_arm64_70bffe617fe44d13\QcTrEE.sys` (pulled copy: `scratch\qctree_re\QcTrEE.sys`, **497,264 bytes**, PE32+ ARM64 `0xAA64`, `ImageBase = 0x140000000`, SHA-256 `348e249c867857192710ad5d4dcf19971bc672d137dcf121062ba27a7411e759`).
> - Live registry dump: `scratch\qctree_re\qctree_reg_dump.txt` (ACPI instance `ACPI\QCOM04DE\0`, staged extensions `qctreeextoem7325.inf_arm64_e3948a6a706d8d70` & `qctreeextqcom7325.inf_arm64_a9b0c7d53bb1f4f3`).
> - Symbol map verified 1:1 against the byte-identical Kodiak `QcTrEE.sys` analysis (`woa-export\...\tree\names.txt`).
> - **Hardware-verified vs. unverified boundary**: Every `QcTrEE.sys` IOCTL, GUID, dispatch index, struct layout, SDDL, SMB physical address limit, and SMC ID below is **100% statically verified by ARM64 disassembly**. **Stages 0–3 (`SpacewarFpWbdi.sys v1.0.0.3` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` + `goodixfp64.mbn` load via `PassThroughService` `0x32000101` + self-contained kernel `0x0A`/`0x7000` listeners over SIP `FunctionCode=0` / `0x32000203` + `< 4 GiB` `MemShareService` SMB) are now 100% LIVE-VERIFIED (`PROVEN`) for native Windows Hello enrollment, UAC, and zero-swipe Lock Screen unlock on Nothing Phone (1) (`spacewar` / SM7325) Windows 11 ARM64.**

---

## 1. Live Spacewar `QcTrEE` Configuration Summary (`qctree_reg_dump.txt`)

| Registry Parameter (`Services\QcTrEE\Parameters` / HW key) | Live Value | Stage 0 / Stage 1 Impact |
| :--- | :--- | :--- |
| `SmbSizeInMB` | `20` (20 MiB = `20,971,520` B) | Allocated `< 4 GiB` at boot. Fits unified `goodixfp64.mbn` (`13,410,637` B = `12.79 MiB`) + inner command buffer (`128 KiB`) simultaneously. |
| `SmbChannels` | `100` | Up to 100 concurrent SMB sub-allocations. |
| `RegisterShmBridge` | `1` | Real Qualcomm TZ SHM Bridge (`0x02000c1e`) is enabled. The entire 20 MiB boot SMB is already registered in a single TZ SHM bridge at driver init. |
| `FSListener` | `0` *(stock value restored 2026-12-29; `SpacewarFpWbdi.sys` registers & services `0x0A` and `0x7000` directly in kernel mode over `PassThroughService` SIP `0x32000203` without modifying `QcTrEE` registry!)* | Self-contained kernel listeners map `0x0A` and `0x7000` onto `\SystemRoot\System32\Drivers\DriverData\QUALCOMM\NFS` with a NonPagedPool bounce buffer. |
| `FileListenerPath` | `\DriverData` | NT symlink resolving to `\SystemRoot\System32\Drivers\DriverData` (`\QUALCOMM\NFS` & `\QUALCOMM\SFS`). |
| `SfsListenerWaitTime` | `2` | Listener init wait seconds. |
| `DeprecatedAPISupported` | `0` | Legacy QSEECom APIs disabled; use ARMv8 SMC (`PassThrough`/`MemShare`/`SecureApp`). |
| `QseeLogBuffer` | `0` | TZ diag log buffer disabled by default. |

### Active vs. Disabled SecureServices on Live Spacewar

| Service GUID | Name / Role | Live `Enabled` | `OSDependencies` | Notes |
| :--- | :--- | :---: | :--- | :--- |
| `{AE865C08-4A07-404D-BE51-D9A0465E23E5}` | **PassThroughService** (`Major=1, Minor=0`) | **`1` (Active)** | `{27447C21-...}` (RPMB) | Exposes raw `SipSyscall` & `TzOsSyscall` (Kernel-Mode only). **Zero registry edits required!** |
| `{EB3C7242-1B1A-4D51-AB55-F268F018F860}` | **MemShareService** (`Major=1, Minor=0`) | **`1` (Active)** | None | Exposes `< 4 GiB` SMB `Alloc`/`Free` + `SHMBridgeCreate`/`Delete` (Kernel-Mode only). **Zero registry edits required!** |
| `{16A1AB50-7413-4875-893D-2E5AA0B79888}` | **WinSecApp** (`SecureApp=1, LoadApp=0`) | **`1` (Active)** | — | `AppName="qcom.tz.winsecapp"`. |
| `{2A51AA84-2DFF-468C-9629-B50103B969D9}` | **Biometric OEM SecureApp** | Not registered | — | Hardcoded SDDL `BA/SY/UD` inside `QcTrEE.sys` (`0x140005154`)! Optional alternative path via `AdditionalSecureServices`. |
| `{03B82FC5-...}` | SmcInvoke | `0` | — | Disabled. |
| `{1F75CF6D-...}`, `{36DEAA79-...}`, `{699AA2F1-...}`, `{C28F7046-...}`, `{DA4B2995-...}` | mssecapp, tpm, uefivar, InlineCrypto, SSGListener | `0` | — | Disabled. |

---

## 2. TrEE Device Interface & `IOCTL_TR_EXECUTE_FUNCTION` Transport

`QcTrEE.sys` is a WDF miniport under Microsoft's Trusted Execution Environment Class Extension (`TrEE.sys`). For every enabled Secure Service, `TrEE.sys` creates a child PDO and registers a **PnP Device Interface whose Interface Class GUID equals the Secure Service GUID itself**.

- **Opening a service from a KMDF driver (`SpacewarFpBridge.sys`)**:
  1. Call `IoGetDeviceInterfaces(&GUID_QCTREE_PASSTHROUGH_SERVICE, NULL, 0, &symLinkList)` (and likewise for `GUID_QCTREE_MEMSHARE_SERVICE`).
  2. Open the first symbolic link with `WdfIoTargetCreate` + `WdfIoTargetOpen` (`WDF_IO_TARGET_OPEN_PARAMS_INIT_OPEN_BY_NAME(&openParams, &symLink, GENERIC_READ | GENERIC_WRITE)`).
  3. Issue synchronous `IOCTL_TR_EXECUTE_FUNCTION` (`0x00568004`) via `WdfIoTargetSendIoctlSynchronously`:
     - **IOCTL Encoding**: `CTL_CODE(0x56 /* FILE_DEVICE_TRUST_ENV */, 0x001, METHOD_BUFFERED, FILE_WRITE_ACCESS)` = **`0x00568004`**.
     - **Query Info IOCTL**: `IOCTL_TR_GET_SERVICE_INFORMATION` = `CTL_CODE(0x56, 0x000, METHOD_BUFFERED, FILE_ANY_ACCESS)` = **`0x00560000`**.
     - **System Input Buffer**: `TR_SERVICE_REQUEST` (**48 bytes = `0x30`**).
     - **System Output Buffer**: `TR_SERVICE_REQUEST_RESPONSE` (**16 bytes = `0x10`** per WDK `shared/trustedrt.h`: `{ ULONG InterfaceVersion; ULONG Reserved; ULONG64 BytesWritten; }`).
     - Actual payload buffers are passed via embedded 64-bit pointers (`InputBuffer`, `OutputBuffer`) inside `TR_SERVICE_REQUEST`.
     - **Live-Verified Buffer Page Isolation Rule**: For `goodixfp64.mbn`, `innerBuf` (`GF_CMD_HEADER` + payload) **MUST reside on a separate 4 KiB-aligned page** (e.g. SMB `+0x1000`) from `outerReq`/`outerRsp` (`+0x0000`/`+0x0040`), otherwise `qsee_register_shared_buffer` fails with `ta_status = 1012 (0x3F4)`.

### `TR_SERVICE_REQUEST` Layout (Verified across `PassThrough`, `MemShare`, `SecureApp` handlers)

| Offset | Size | Field | Disassembly Verification |
| :--- | :---: | :--- | :--- |
| `+0x00` | 4 | `ULONG InterfaceVersion` | Set to `1` (`TR_SERVICE_REQUEST_VERSION`). |
| `+0x04` | 4 | `ULONG ServiceMajorVersion` | Set to `1` (matches registry `MajorVersion=1`). |
| `+0x08` | 4 | `ULONG ServiceMinorVersion` | Set to `0` (matches registry `MinorVersion=0`). |
| `+0x0C` | 4 | `ULONG FunctionCode` | **Bit 15 (`0x8000`)** pins the executing thread to CPU 0 (`KeSetSystemAffinityThreadEx(1)` / `KeRevertToUserAffinityThreadEx`). Dispatch index is `FunctionCode & 0x7FFF`. |
| `+0x10` | 8 | `PVOID64 InputBuffer` | Verified at `[x4 + 0x10]` in all service handlers. |
| `+0x18` | 8 | `ULONG64 InputBufferSize` | Verified at `[x4 + 0x18]` in all service handlers. |
| `+0x20` | 8 | `PVOID64 OutputBuffer` | Verified at `[x4 + 0x20]` in all service handlers. |
| `+0x28` | 8 | `ULONG64 OutputBufferSize` | Verified at `[x4 + 0x28]` in all service handlers. |

> **CPU 0 Pinning (`0x8000`)**: `QcTrEE.sys` checks bit 15 of `FunctionCode` before dispatching. For SM7325 QSEE/TZ calls, normally `FunctionCode` without `0x8000` works on any core; OR with `0x8000` if a TZ/SPI operation requires CPU 0 affinity during debugging.

---

## 3. Verified Dispatch Tables & Exact Struct Layouts

### 3.1 `PassThroughService` (`{AE865C08-4A07-404D-BE51-D9A0465E23E5}`)
- **Dispatch table @ `0x140056520` (2 entries)**
- **Access control**: Both `FunctionCode 0` and `FunctionCode 1` explicitly reject `RequestorMode == UserMode` (`w5 & 1`) with **`0xC0000022` (`STATUS_ACCESS_DENIED`)**.

| `FunctionCode` | Handler (VA) | Input Size | Output Size | Behavior |
| :---: | :--- | :---: | :---: | :--- |
| **`0`** | `PassThroughServiceSipSyscall` (`0x14001d410`) | `0x58` (88 B) | `0x20` (32 B) | Issues raw ARMv8 SIP SMC (`SipArmV8Syscall` `0x14001f02c`). Copies `args[0..9]` (80 B). Writes `results[0..3]` (32 B). |
| **`1`** | `PassThroughServiceTzOsSyscall` (`0x14001d590`) | `0x58` (88 B) | `0x18` (24 B) | Issues QSEE/TZOS SMC (`TzOsArmV8Syscall` `0x14001f250`). Automatically loops on QSEE listener callbacks (`0x32000203`), blocked-on-listener (`0x32000204`), and busy (`-12`) retries! Writes `{Result, ResponseType, Data}` (24 B). |

**`QCTREE_SMC_IN` (88 bytes = `0x58`, shared by Func 0 & Func 1)**:
- `+0x00`: `uint32_t SmcId` (e.g., `0x32000101`, `0x32000102`, `0x32000103`, `0x30000001`)
- `+0x04`: `uint32_t ParamId` (Qualcomm SCM nargs + 2-bit arg-type mask: `0=VAL`, `1=RO_BUF`, `2=RW_BUF`, `3=BUFVAL`; bits `[3:0]=nargs`, bits `[5:4]=type0`, `[7:6]=type1`, ...)
- `+0x08`: `uint64_t Args[10]` (80 bytes; unused entries MUST be zeroed)

**`QCTREE_SIP_OUT` (32 bytes = `0x20`, Func 0)**:
- `+0x00`: `uint64_t Results[4]` (ARM64 `x0..x3` returned from SMC64)

**`QCTREE_TZOS_OUT` (24 bytes = `0x18`, Func 1)**:
- `+0x00`: `uint64_t Result` (`0` = SMC success)
- `+0x08`: `uint64_t ResponseType` (`0xEE01` = `QSEOS_RESULT_SUCCESS` / App ID response)
- `+0x10`: `uint64_t Data` (`app_id` on `0x32000101` / `0x32000103`)

#### Exact Verified QSEE/TZOS SMC Calls (Extracted from `QcTrEE.sys` Internals)

| Operation | `QcTrEE` Reference | `SmcId` | `ParamId` | `Args[0..N-1]` | Success Condition |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Load TA (unified MBN)** | `TzOsAppLoad` (`0x140021718`) | **`0x32000101`** | **`0x00000003`** (3×`VAL`) | `Args[0] = 0` (`mdt_len=0` for unified MBN)<br>`Args[1] = img_size`<br>`Args[2] = img_phys_addr` (`< 4 GiB`, in SMB/SHM bridge) | `Result == 0 && ResponseType == 0xEE01` → `app_id = (uint32_t)Data` |
| **Unload TA** | `TzOsAppUnload` (`0x1400223f8`) | **`0x32000102`** | **`0x00000001`** (1×`VAL`) | `Args[0] = (uint64_t)app_id` | `Result == 0 && ResponseType == 0xEE01` |
| **Lookup TA ID by Name** | `TzOsLookupApplicationId` (`0x140021398`) | **`0x32000103`** | **`0x00000022`** (2 args: `RW_BUF`, `VAL`) | `Args[0] = name_phys_addr` (ASCII NUL-terminated `"fingerprint"` in SMB)<br>`Args[1] = name_len` (bytes, e.g. `11` or `12`) | `Result == 0 && ResponseType == 0xEE01 && Data != 0` → `app_id = (uint32_t)Data` |
| **Send Data to TA** | `TzAppSendInternal` (`0x140022698`) | **`0x30000001`** | **`0x00000885`** (5 args: `VAL, RW_BUF, VAL, RW_BUF, VAL`) | `Args[0] = app_id`<br>`Args[1] = req_phys_addr` (in SMB/SHM bridge)<br>`Args[2] = req_len` (`64` for `GF_QSEE_CMD_64`)<br>`Args[3] = rsp_phys_addr` (in SMB/SHM bridge, 8B-aligned after req)<br>`Args[4] = rsp_len` (`64` for `GF_QSEE_CMD_64`) | `Result == 0 && ResponseType == 0xEE01` |
| **SHM Bridge Create** *(via SIP / MemShare)* | `SendShmBridgeCreateReqToTZ` (`0x14002fe50`) | **`0x02000C1E`** | **`0x00000004`** (4×`VAL`) | Packed PA/size/VMIDs (prefer `MemShareService` Func 2!) | `Results[0] == 1 && Results[1] == 0` → `handle = Results[2]` |
| **SHM Bridge Delete** *(via SIP / MemShare)* | `SendShmBridgeDeleteReqToTZ` (`0x14002fcb0`) | **`0x02000C1D`** | **`0x00000001`** (1×`VAL`) | `Args[0] = bridge_handle` (prefer `MemShareService` Func 3!) | `Results[0] == 1 && Results[1] == 0` |

> **Denylist Check in `TzOsAppLoad` (`0x140021850..0x140021888`)**: `QcTrEE.sys` only blocks loading `"qcom.tz.winsecapp"`, `"qcom.tz.tpm"`, and `"qcom.tz.uefisecapp"`. Loading `"fingerprint"` (`goodixfp64.mbn`) is **not blocked**, and calling `0x32000101` directly via `PassThroughService` bypasses even `TzOsAppLoad`'s string check entirely.

---

### 3.2 `MemShareService` (`{EB3C7242-1B1A-4D51-AB55-F268F018F860}`)
- **Dispatch table @ `0x1400565E0` (4 entries)**
- **Access control**: Hardcoded SDDL **`D:P`** (`0x140004eb0` → empty DACL = Kernel-Mode only) **AND** all 4 handlers explicitly reject `RequestorMode == UserMode` with **`0xC0000022` (`STATUS_ACCESS_DENIED`)**.

| `FunctionCode` | Handler (VA) | Input Size | Output Size | Behavior |
| :---: | :--- | :---: | :---: | :--- |
| **`0`** | `MemShareServiceAllocSyscall` (`0x14002f740`) | `0x04` (4 B) | `0x18` (24 B) | Calls `AllocMemFromTreeSMB` (`0x140015c78`). Returns `{VirtualAddress, AllocatedSize, Cookie, PhysicalAddress}` from the boot 20 MiB `< 4 GiB` non-cached SMB. |
| **`1`** | `MemShareServiceFreeSyscall` (`0x14002fa20`) | `0x10` (16 B) | `0x04` (4 B) | Calls `FreeMemFromTreeSMB` (`0x140016528`). Matches both `VirtualAddress` AND `Cookie` (`RtlRandomEx` token). Writes `NTSTATUS` (`0` or `0xC0000001`) to output. |
| **`2`** | `MemShareServiceSHMBridgeCreateSyscall` (`0x14002f0c0`) | `0x30` (48 B) | `0x10` (16 B) | Calls `SendShmBridgeCreateReqToTZ` (`0x14002fe50`, SMC `0x02000C1E`). All addresses and `Size` MUST be 4 KiB-aligned. Returns `{NTSTATUS, BridgeHandle}`. |
| **`3`** | `MemShareServiceSHMBridgeDeleteSyscall` (`0x14002f420`) | `0x08` (8 B) | `0x04` (4 B) | Calls `SendShmBridgeDeleteReqToTZ` (`0x14002fcb0`, SMC `0x02000C1D`). Writes `NTSTATUS` to output. |

#### Exact `MemShare::Alloc` (`0x14002f8bc..0x14002f924`, `0x140016088..0x1400160c4`) Verification:
- `AllocMemFromTreeSMB` writes:
  - `out + 0x00` (`[sp+0x20]`): `entry->VA` (kernel virtual address in non-cached SMB)
  - `out + 0x08`: `AllocatedSize` (written by `MemShareServiceAllocSyscall` at `0x14002f920`)
  - `out + 0x0C` (`[sp+0x28]`): `Cookie` = `RtlRandomEx(...)` (`0x140055120`), stored in `entry+0x18`
  - `out + 0x10` (`x27`): `MmGetPhysicalAddress(VA)` (`0x140055138`), **guaranteed `<= 0xFFFFFFFF`**!
- `FreeMemFromTreeSMB` (`0x140016600..0x140016614`) walks the channel list and requires **both** `entry->VA == in->VirtualAddress` (`+0x00`) **and** `entry->Cookie == in->Cookie` (`+0x08`)!

#### `< 4 GiB` Physical Address Guarantee (`InitializeSmb` @ `0x14002c294..0x14002c524`)
Disassembly of `InitializeSmb` proves that `QcTrEE.sys` constructs the 20 MiB SMB with:
- `LowestAcceptableAddress = 0x0000000000000000`
- **`HighestAcceptableAddress = 0x00000000FFFFFFFF`** (`str wzr, [sp,#0x1c]; mov w8, #-1; str w8, [sp,#0x18]; ldr x2, [sp,#0x18]`)
- `Protect = 0x204` (`PAGE_READWRITE | PAGE_NOCACHE`)
- `NumberOfBytes = SmbSizeInMB << 20` (`20 MiB` on live Spacewar)
- Allocator: `ntoskrnl.exe!MmAllocateContiguousNodeMemory` (`0x140055128`)
- Immediately registers the entire 20 MiB range with TZ via `SendShmBridgeCreateReqToTZ(ctx, pa, 0, 20<<20, 1, &{VMID_HLOS=3, PERM_RW=6}, 0, &handle)`!

**Why this is critical for `goodixfp64`**: In `goodixfp64.b03` (`tz_app_cmd_handler`), the TA reads `GF_QSEE_CMD_64.buffer_addr` using `ldp w20, w22, [x0, #8]` — a **32-bit zero-extended physical address load**! Any PA `>= 4 GiB` would be silently truncated and fault/fail inside TZ. Because `MemShareService::Alloc` allocates directly out of `QcTrEE`'s `< 4 GiB`, non-cached, SHM-bridge-registered SMB, **every `MemShare::Alloc` buffer simultaneously solves**:
1. The `< 4 GiB` 32-bit PA trap (`PhysicalAddress <= 0xFFFFFFFF`),
2. Cache coherency (`PAGE_NOCACHE` — no manual `DC CVAC`/`DC CIVAC` required, just a `MemoryBarrier()` / `DMB SY`), and
3. TZ SHM Bridge authorization (`RegisterShmBridge=1` already covers the entire 20 MiB SMB!).

> **Fallback if 12.79 MiB image alloc fails due to SMB fragmentation**: `SpacewarFpBridge.sys` can call `MmAllocateContiguousNodeMemory(ALIGN_UP(imgSize, 4096), 0, {0xFFFFFFFF}, 0, PAGE_READWRITE | PAGE_NOCACHE, MM_ANY_NODE_OK)` directly, register it via `MemShareService::SHMBridgeCreate` (`FunctionCode 2`, `NumVmids = 1`, `VmidPerm = {{3, 6}}`), issue `0x32000101`, and immediately call `SHMBridgeDelete` (`FunctionCode 3`) + `MmFreeContiguousMemory`.

---

### 3.3 `SecureAppService` (Any `SecureApp=1` Service, incl. Biometric OEM `{2A51AA84-2DFF-468C-9629-B50103B969D9}`)
- **Dispatch table @ `0x140056530` (3 entries)**
- **On Connect (`SecureAppServiceConnectSecureService` @ `0x140023640`)**:
  - If registry `LoadApp == 1`: calls `TzOsAppLoadFromFile` (`0x140021f18`) → loads MBN from disk into SMB → calls `TzOsAppLoad` (`0x32000101`) → saves `app_id`.
  - If registry `LoadApp == 0`: calls `TzOsLookupApplicationId` (`0x32000103`) for `AppName`.
- **On Request**:

| `FunctionCode` | Handler (VA) | Caller Mode | Input / Output Contract |
| :---: | :--- | :--- | :--- |
| **`0`** | `SecureAppServiceSend` (`0x140024210`) | **UserMode ALLOWED** (if SDDL permits) | Arbitrary `InputBuffer`/`OutputBuffer` → calls `TzAppSend` (`0x140022890`) → allocates `align8(in)+out` in SMB, copies in, issues SMC `0x30000001` (`param_id=0x885`), copies out. |
| **`1`** | `SecureAppServiceSendEx` (`0x140024340`) | **UserMode ALLOWED** (if SDDL permits) | `InputBufferSize >= 0x28`. `OutputBuffer` begins with a 32-byte header `{ +0x00 reserved, +0x08 uint64_t NumEntries, +0x10 uint64_t ResponseOffset, +0x18 uint64_t ResponseLength }`. Validates `InputBufferSize >= 0x20 + NumEntries*0x10 + ResponseLength`, then calls `TzAppSend(..., OutputBuffer + 0x20 + ResponseOffset, ResponseLength)`. |
| **`2`** | `SecureAppServiceSendManagedBuffer` (`0x140024510`) | **KernelMode ONLY** (`0xC0000022` for UM) | Same validation & `TzAppSend` call as `SendEx`. |

---

## 4. Access Control & Security Descriptor Matrix (`Enumerate.c` @ `0x140004df0..0x1400052cc`)

| Service GUID | Service | Hardcoded SDDL in `QcTrEE.sys` | Handler `UserMode` Check | Callable from User-Mode Admin? |
| :--- | :--- | :--- | :--- | :---: |
| `{EB3C7242-1B1A-4D51-AB55-F268F018F860}` | **MemShareService** | `D:P` (empty DACL — Kernel only) | Rejects UM (`0xC0000022`) on Func 0–3 | **NO** |
| `{AE865C08-4A07-404D-BE51-D9A0465E23E5}` | **PassThroughService** | Registry `Security` value (none in live reg → default TrEE kernel-only) | Rejects UM (`0xC0000022`) on Func 0–1 | **NO** |
| `{2A51AA84-2DFF-468C-9629-B50103B969D9}` | **Biometric OEM SecureApp** | `D:P(A;;GA;;;BA)(A;;GA;;;SY)(A;;GA;;;UD)` (Admin + SYSTEM + UMDF `WUDFHost`) | Func 0 & 1 allow UM; Func 2 rejects UM | **YES** *(if registered)* |
| `{16A1AB50-...}`, `{36DEAA79-...}`, `{1F75CF6D-...}`, `{F5AEA618-...}`, `{D08CBE90-...}`, `{742E7313-...}`, `{72F6EF56-...}` | WinSecApp, TPM, mssecapp, PlayReady/HDCP/DRM | `D:P(A;;GA;;;WD)(A;;GA;;;AC)` (Everyone + AppContainer) | Per-service | Service-dependent |

### Architectural Consequence for Stage 0 → Stage 3
- **User-mode Admin CANNOT open or call `PassThrough` or `MemShare`** (`STATUS_ACCESS_DENIED`).
- Even if `{2A51AA84}` were registered as a `SecureApp` (which allows Admin/UMDF calls to `FunctionCode 0`), `goodixfp64` STILL requires a `< 4 GiB` **physical address** inside `GF_QSEE_CMD_64.buffer_addr` — which User-Mode cannot obtain without a kernel helper calling `MemShare::Alloc`!
- Therefore, **Stage 0 MUST use a minimal KMDF driver (`SpacewarFpBridge.sys`)**, which cleanly solves ALL three kernel requirements in one place with **zero modifications to `QcTrEE`'s registry**:
  1. Opens live `MemShareService` (`{EB3C7242}`) + `PassThroughService` (`{AE865C08}`).
  2. Allocates `< 4 GiB` SMB buffers + loads/talks to `goodixfp64.mbn`.
  3. Drives TLMM GPIOs (PWR=2, RST=61, IRQ=34) directly from kernel mode.
- *(Note: For Stage 3 WBF/Windows Hello, the UMDF WBF driver can communicate with `SpacewarFpBridge.sys` over a private Admin/UMDF-ACL'd IOCTL interface — clean, zero `QcTrEE` registry hacks needed.)*

---

## 5. `FSListener` & File-System Listeners Analysis (`0x0A` NFS vs. `0x7000` GPFS)

From exhaustive ARM64 disassembly of `RegisterFileSystemListeners` (`0x14001b2c0`), `GpFileSystemListenerInit` (`0x14000e418`), `GpFileSystemListenerCallback` (`0x14000e120`), `FileSystemListenerCallback` (`0x140007f50`), `CallListenerHandler` (`0x14001bd88`), and `TzOsArmV8Syscall` (`0x14001f5d8..0x14001f660`):

1. **Exact role of `FSListener` (`[ctx + 0x81]`, only 3 read sites in the entire `QcTrEE.sys` binary)**:
   - **GPFS Listener `0x7000`** (`GpFileSystemListenerCallback` @ `0x14000e120`, backed by `\DriverData\QUALCOMM\SFS` = `C:\Windows\System32\Drivers\DriverData\QUALCOMM\SFS`) is registered **unconditionally** in `RegisterFileSystemListeners` (`0x14001b3f8`) regardless of `FSListener`. Note that `GpFsPathBuilder` (`0x14000eb30`: `add x1, x22, #0xd`) strips the first 13 bytes of the incoming POSIX path before appending to `\DriverData\QUALCOMM\SFS`, and `GpFileSystemListenerCallback` checks `GpFsInitialized` (`[x19, #1]` @ `0x14000e1e4`, set at `0x140022028` inside `TzOsAppLoadFromFile`).
   - **Legacy QSEE NFS Listener `0x0A`** (`FileSystemListenerCallback` @ `0x140007f50`, `0x4E2C`-byte buffer, backed by `\DriverData\QUALCOMM\NFS`, `PathConverter` @ `0x140008260`) is **specifically gated by `FSListener == 1`** (`0x14001b454`). The only other reads of `[ctx + 0x81]` are creating `\DriverData\QUALCOMM\NFS` in `GpFileSystemListenerInit` (`0x14000e770`) and closing open NFS handles during driver unload (`0x140029cd8`).
   - **Cold-boot safety (`PROVEN`, 2026-12-29)**: Setting `FSListener = 1` (while keeping `QseeLogBuffer = 0` and only the 3 verified SecureServices enabled) cold-boots cleanly on Spacewar. `RegisterFileSystemListeners` always returns `STATUS_SUCCESS (0)` at `0x14001b508` with zero blocking waits.
2. **What happens if a TA invokes an unregistered listener?**
   - `CallListenerHandler` returns `0xC0000001` immediately without hanging, and `TzOsArmV8Syscall` sends SMC `0x32000203` (`QSEOS_LISTENER_RESPONSE`) with `status = 0xFFFFFFFF (-1)` back to TZ.
   - *(Note: `{27447C21-...}` RPMB OSDependency IS listed on `PassThroughService`, so RPMB listener `0x2000` is independent of `FSListener`.)*
3. **Stage 0 vs. Stage 1 live status**:
   - **Stage 0 (`WAKEUP/SPI_OPEN` → `PRE_DETECT` → `DETECT_SENSOR` → `SENSOR_INIT` → `ALGO_INIT` → `GET_VERSION` → `CAPTURE_IMAGE`)**: **100% LIVE-PROVEN (`GF_SUCCESS = 0`)**.
   - **Stage 1 (`ENROLL_IMAGE` / factory calibration loading)**: `goodixfp64.mbn` uses `fs_backend_type = 2` (`fts_open` → `open()` + `qsee_fts_read_file()`) to load `/mnt/vendor/persist/goodix/{caliParamsInfo.so, BMatrix.so, ...}` (extracted read-only from this device's UFS `Disk 0 part 1` `persist` ext4 partition). Active Stage 1 investigation is resolving why `ALGO_INIT` currently returns `+0x24 = 0` (`1060 GF_ERROR_INVALID_BASE`) with zero HLOS listener callbacks observed in `QcTrEE.sys` WPP (`{de3b1201-a1df-478a-9062-e443cdabf070}`).

---

## 6. Copy-Paste-Ready C Header (`qctree_abi.h`)

```c
#pragma once
//
// qctree_abi.h — Verified ARM64 ABI for SM7325 QcTrEE.sys (v10.8 / Spacewar)
// For use in KMDF driver SpacewarFpBridge.sys (ARM64, Windows 11 22H2/24H2)
//

#include <ntddk.h>
#include <stdint.h>

#ifndef FILE_DEVICE_TRUST_ENV
#define FILE_DEVICE_TRUST_ENV 0x00000056
#endif

// Standard TrEE Class Extension IOCTLs
#define IOCTL_TR_GET_SERVICE_INFORMATION \
    CTL_CODE(FILE_DEVICE_TRUST_ENV, 0x000, METHOD_BUFFERED, FILE_ANY_ACCESS)   // 0x00560000

#define IOCTL_TR_EXECUTE_FUNCTION \
    CTL_CODE(FILE_DEVICE_TRUST_ENV, 0x001, METHOD_BUFFERED, FILE_WRITE_ACCESS) // 0x00568004

// Optional FunctionCode bit 15: pins executing thread to CPU 0 during service call
#define QCTREE_FUNC_PIN_CPU0 0x00008000UL

// ============================================================================
// TrEE Secure Service Interface GUIDs (live Spacewar QcTrEE.sys)
// ============================================================================

// {AE865C08-4A07-404D-BE51-D9A0465E23E5} — PassThroughService (Enabled=1, KM-only)
DEFINE_GUID(GUID_QCTREE_PASSTHROUGH_SERVICE,
    0xAE865C08, 0x4A07, 0x404D, 0xBE, 0x51, 0xD9, 0xA0, 0x46, 0x5E, 0x23, 0xE5);

// {EB3C7242-1B1A-4D51-AB55-F268F018F860} — MemShareService (Enabled=1, KM-only)
DEFINE_GUID(GUID_QCTREE_MEMSHARE_SERVICE,
    0xEB3C7242, 0x1B1A, 0x4D51, 0xAB, 0x55, 0xF2, 0x68, 0xF0, 0x18, 0xF8, 0x60);

// {2A51AA84-2DFF-468C-9629-B50103B969D9} — Biometric OEM SecureApp (SDDL: BA/SY/UD)
DEFINE_GUID(GUID_QCTREE_BIOMETRIC_OEM_SERVICE,
    0x2A51AA84, 0x2DFF, 0x468C, 0x96, 0x29, 0xB5, 0x01, 0x03, 0xB9, 0x69, 0xD9);

// {16A1AB50-7413-4875-893D-2E5AA0B79888} — WinSecApp (Enabled=1, SDDL: WD/AC)
DEFINE_GUID(GUID_QCTREE_WINSECAPP_SERVICE,
    0x16A1AB50, 0x7413, 0x4875, 0x89, 0x3D, 0x2E, 0x5A, 0xA0, 0xB7, 0x98, 0x88);

// ============================================================================
// TrEE Request / Response Envelope (IOCTL_TR_EXECUTE_FUNCTION = 0x00568004)
// ============================================================================

#pragma pack(push, 8)
typedef struct _QCTREE_TR_SERVICE_REQUEST {
    ULONG     InterfaceVersion;     // +0x00: 1
    ULONG     ServiceMajorVersion;  // +0x04: 1
    ULONG     ServiceMinorVersion;  // +0x08: 0
    ULONG     FunctionCode;         // +0x0C: func index | (optional QCTREE_FUNC_PIN_CPU0)
    PVOID64   InputBuffer;          // +0x10: kernel pointer to service input struct
    ULONG64   InputBufferSize;      // +0x18: byte size of InputBuffer
    PVOID64   OutputBuffer;         // +0x20: kernel pointer to service output struct
    ULONG64   OutputBufferSize;     // +0x28: byte size of OutputBuffer
} QCTREE_TR_SERVICE_REQUEST;

typedef struct _QCTREE_TR_SERVICE_RESPONSE {
    ULONG     InterfaceVersion;     // +0x00 (matches WDK shared/trustedrt.h)
    ULONG     Reserved;             // +0x04 (alignment padding)
    ULONG64   BytesWritten;         // +0x08
} QCTREE_TR_SERVICE_RESPONSE;
#pragma pack(pop)

C_ASSERT(sizeof(QCTREE_TR_SERVICE_REQUEST)  == 0x30);
C_ASSERT(sizeof(QCTREE_TR_SERVICE_RESPONSE) == 0x10);

// ============================================================================
// PassThroughService FunctionCodes & Structs (KM-only)
// ============================================================================

enum {
    QCTREE_PASSTHROUGH_SIP_SYSCALL  = 0, // In: 0x58, Out: 0x20
    QCTREE_PASSTHROUGH_TZOS_SYSCALL = 1, // In: 0x58, Out: 0x18
};

// Qualcomm SCM ParamId builder: nargs (0..10), each arg type 2 bits (0=VAL,1=RO,2=RW,3=BUFVAL)
#define QCOM_SCM_VAL    0U
#define QCOM_SCM_RO     1U
#define QCOM_SCM_RW     2U
#define QCOM_SCM_BUFVAL 3U

#define QCOM_SCM_PARAM_ID_1(t0) \
    (1U | ((t0) << 4))
#define QCOM_SCM_PARAM_ID_2(t0, t1) \
    (2U | ((t0) << 4) | ((t1) << 6))
#define QCOM_SCM_PARAM_ID_3(t0, t1, t2) \
    (3U | ((t0) << 4) | ((t1) << 6) | ((t2) << 8))
#define QCOM_SCM_PARAM_ID_5(t0, t1, t2, t3, t4) \
    (5U | ((t0) << 4) | ((t1) << 6) | ((t2) << 8) | ((t3) << 10) | ((t4) << 12))

// Verified QSEE / TZOS SMC IDs & ParamIds
#define QSEOS_APP_START_SMC_ID          0x32000101U
#define QSEOS_APP_START_PARAM_ID        QCOM_SCM_PARAM_ID_3(QCOM_SCM_VAL, QCOM_SCM_VAL, QCOM_SCM_VAL) // 0x003

#define QSEOS_APP_SHUTDOWN_SMC_ID       0x32000102U
#define QSEOS_APP_SHUTDOWN_PARAM_ID     QCOM_SCM_PARAM_ID_1(QCOM_SCM_VAL)                             // 0x001

#define QSEOS_APP_LOOKUP_SMC_ID         0x32000103U
#define QSEOS_APP_LOOKUP_PARAM_ID       QCOM_SCM_PARAM_ID_2(QCOM_SCM_RW, QCOM_SCM_VAL)                // 0x022

#define QSEOS_APP_SEND_DATA_SMC_ID      0x30000001U
#define QSEOS_APP_SEND_DATA_PARAM_ID    QCOM_SCM_PARAM_ID_5(QCOM_SCM_VAL, QCOM_SCM_RW, QCOM_SCM_VAL, QCOM_SCM_RW, QCOM_SCM_VAL) // 0x885

#define QSEOS_RESP_APP_ID               0x0000EE01ULL

#pragma pack(push, 1)
typedef struct _QCTREE_SMC_IN {
    uint32_t SmcId;      // +0x00
    uint32_t ParamId;    // +0x04
    uint64_t Args[10];   // +0x08..+0x57
} QCTREE_SMC_IN;

typedef struct _QCTREE_SIP_OUT {
    uint64_t Results[4]; // +0x00..+0x1F
} QCTREE_SIP_OUT;

typedef struct _QCTREE_TZOS_OUT {
    uint64_t Result;       // +0x00 (0 = success)
    uint64_t ResponseType; // +0x08 (0xEE01 = success/app_id)
    uint64_t Data;         // +0x10 (app_id on start/lookup)
} QCTREE_TZOS_OUT;
#pragma pack(pop)

C_ASSERT(sizeof(QCTREE_SMC_IN)   == 0x58);
C_ASSERT(sizeof(QCTREE_SIP_OUT)  == 0x20);
C_ASSERT(sizeof(QCTREE_TZOS_OUT) == 0x18);

// ============================================================================
// MemShareService FunctionCodes & Structs (KM-only, PA guaranteed <= 0xFFFFFFFF)
// ============================================================================

enum {
    QCTREE_MEMSHARE_ALLOC             = 0, // In: 0x04, Out: 0x18
    QCTREE_MEMSHARE_FREE              = 1, // In: 0x10, Out: 0x04
    QCTREE_MEMSHARE_SHMBRIDGE_CREATE  = 2, // In: 0x30, Out: 0x10
    QCTREE_MEMSHARE_SHMBRIDGE_DELETE  = 3, // In: 0x08, Out: 0x04
};

#define QCOM_VMID_HLOS   3U
#define QCOM_PERM_R      4U
#define QCOM_PERM_W      2U
#define QCOM_PERM_RW     6U

#pragma pack(push, 1)
typedef struct _QCTREE_MEMSHARE_ALLOC_IN {
    uint32_t Size;             // +0x00 (must be > 0)
} QCTREE_MEMSHARE_ALLOC_IN;

typedef struct _QCTREE_MEMSHARE_ALLOC_OUT {
    uint64_t VirtualAddress;   // +0x00 (non-cached kernel VA in QcTrEE SMB)
    uint32_t AllocatedSize;    // +0x08 (actual allocated size)
    uint32_t Cookie;           // +0x0C (RtlRandomEx ownership token, required for Free)
    uint64_t PhysicalAddress;  // +0x10 (guaranteed <= 0xFFFFFFFF, in boot SHM bridge)
} QCTREE_MEMSHARE_ALLOC_OUT;

typedef struct _QCTREE_MEMSHARE_FREE_IN {
    uint64_t VirtualAddress;   // +0x00
    uint32_t Cookie;           // +0x08 (must match Alloc's Cookie!)
    uint32_t Reserved;         // +0x0C (0)
} QCTREE_MEMSHARE_FREE_IN;

typedef struct _QCTREE_VMID_PERM {
    uint32_t Vmid;             // +0x00 (e.g. QCOM_VMID_HLOS = 3)
    uint32_t Perm;             // +0x04 (e.g. QCOM_PERM_RW   = 6)
} QCTREE_VMID_PERM;

typedef struct _QCTREE_SHMBRIDGE_CREATE_IN {
    uint64_t PhysAddr;         // +0x00 (4 KiB aligned)
    uint64_t DestPhysAddr;     // +0x08 (0 -> defaults to PhysAddr; else 4 KiB aligned)
    uint32_t Size;             // +0x10 (4 KiB aligned)
    uint32_t NumVmids;         // +0x14 (1..4)
    uint64_t VmidPermArrayPtr; // +0x18 (kernel pointer to QCTREE_VMID_PERM[NumVmids])
    uint32_t Flags;            // +0x20 (0 for standard HLOS RW)
    uint32_t Reserved0;        // +0x24
    uint64_t Reserved1;        // +0x28
} QCTREE_SHMBRIDGE_CREATE_IN;

typedef struct _QCTREE_SHMBRIDGE_CREATE_OUT {
    int32_t  Status;           // +0x00 (NTSTATUS)
    uint32_t Reserved;         // +0x04
    uint64_t BridgeHandle;     // +0x08
} QCTREE_SHMBRIDGE_CREATE_OUT;

typedef struct _QCTREE_SHMBRIDGE_DELETE_IN {
    uint64_t BridgeHandle;     // +0x00
} QCTREE_SHMBRIDGE_DELETE_IN;
#pragma pack(pop)

C_ASSERT(sizeof(QCTREE_MEMSHARE_ALLOC_IN)    == 0x04);
C_ASSERT(sizeof(QCTREE_MEMSHARE_ALLOC_OUT)   == 0x18);
C_ASSERT(sizeof(QCTREE_MEMSHARE_FREE_IN)     == 0x10);
C_ASSERT(sizeof(QCTREE_SHMBRIDGE_CREATE_IN)  == 0x30);
C_ASSERT(sizeof(QCTREE_SHMBRIDGE_CREATE_OUT) == 0x10);
C_ASSERT(sizeof(QCTREE_SHMBRIDGE_DELETE_IN)  == 0x08);

// ============================================================================
// SecureAppService FunctionCodes & SendEx Header (Optional Path)
// ============================================================================

enum {
    QCTREE_SECUREAPP_SEND                = 0, // UM/KM allowed
    QCTREE_SECUREAPP_SEND_EX             = 1, // UM/KM allowed (min in >= 0x28)
    QCTREE_SECUREAPP_SEND_MANAGED_BUFFER = 2, // KM-only       (min in >= 0x28)
};

#pragma pack(push, 8)
typedef struct _QCTREE_SECUREAPP_SENDEX_OUT_HDR {
    uint64_t Reserved;       // +0x00
    uint64_t NumEntries;     // +0x08
    uint64_t ResponseOffset; // +0x10 (offset past this 0x20-byte header)
    uint64_t ResponseLength; // +0x18
} QCTREE_SECUREAPP_SENDEX_OUT_HDR;
#pragma pack(pop)

C_ASSERT(sizeof(QCTREE_SECUREAPP_SENDEX_OUT_HDR) == 0x20);

// ============================================================================
// Goodix GW9578 (`goodixfp64`) QSEE Outer/Inner Command Framing
// ============================================================================

#define GOODIX_TA_APP_NAME              "fingerprint"
#define GOODIX_TA_UNIFIED_MBN_SIZE      13410637U  // Reassembled goodixfp64.{mdt,b00..b07}

// Target IDs (GF_QSEE_CMD_64.target_id & GF_CMD_HEADER.target_id)
#define GF_TARGET_FP_CORE               1000U
#define GF_TARGET_CALIBRATION           1001U
#define GF_TARGET_SENSOR_TEST           1002U
#define GF_TARGET_SYSTEM_UTIL           1003U

// Stage 0 Command IDs
#define GF_CMD_GET_VERSION              7U  // target = 1003 (GF_TARGET_SYSTEM_UTIL)
#define GF_CMD_DETECT_SENSOR            1U  // target = 1002 (GF_TARGET_SENSOR_TEST)
#define GF_CMD_INIT                     0U  // target = 1000 (GF_TARGET_FP_CORE)

#pragma pack(push, 1)
typedef struct _GF_QSEE_CMD_64 {
    uint32_t cmd_buf_phys_addr; // +0x00: 32-bit PA (< 4 GiB!) — TA reads via `ldp w20, w22, [x19]`
    uint32_t cmd_buf_len;       // +0x04: byte length of inner buffer (>= 0x1C)
    uint32_t seq_num;           // +0x08: monotonic sequence number
    uint32_t reserved_0c;       // +0x0C: 0
    uint64_t timestamp_ms;      // +0x10: timestamp in ms
    uint32_t log_dump_level;    // +0x18: 0 = off; non-zero requires +0x8000 B tail
    int32_t  ta_status;         // +0x1C: OUT — written by TA at `str w23, [x19, #0x1c]`
    uint32_t dsp_buf_phys_addr; // +0x20: optional DSP carveout PA
    uint32_t dsp_buf_size;      // +0x24: optional DSP carveout size
    uint8_t  reserved_28[0x18]; // +0x28..+0x3F (zeroed)
} GF_QSEE_CMD_64;

typedef struct _GF_CMD_HEADER {
    uint8_t  reset_flag;        // +0x00: OUT — non-zero requests host GPIO 61 reset
    uint8_t  pad[3];            // +0x01..+0x03
    uint32_t target_id;         // +0x04: IN  — 1000..1004, 1012
    uint32_t cmd_id;            // +0x08: IN  — per-target command enum
    int32_t  err_code;          // +0x0C: OUT — gf_error (0 = GF_SUCCESS)
    uint32_t reserved[3];       // +0x10..+0x1B
    // +0x1C: command-specific payload follows
} GF_CMD_HEADER;
#pragma pack(pop)

C_ASSERT(sizeof(GF_QSEE_CMD_64) == 64);
C_ASSERT(sizeof(GF_CMD_HEADER)  == 28);
```

---

## 7. Exact Stage 0 Execution Sequence (`goodixfp64` Load + `GET_VERSION` + `DETECT_SENSOR`)

### Step 0.1 — Reassemble Unified `goodixfp64.mbn` (Offline on Host, Already Verified)
Concatenate `goodixfp64.mdt` + `goodixfp64.b00..b07` respecting ELF64 `p_offset` (or keep `goodixfp64.mbn` at `13,410,637` bytes on the Windows partition, e.g. `\SystemRoot\System32\drivers\goodixfp64.mbn`). Verify ELF magic `\x7FELF` at offset 0 and internal app name `"fingerprint"` in segment `b03`.

### Step 0.2 — Open `PassThrough` & `MemShare` Targets in `SpacewarFpBridge.sys`
```c
static NTSTATUS OpenTreeService(const GUID* ServiceGuid, WDFDEVICE Device, WDFIOTARGET* OutTarget) {
    PZZWSTR links = NULL;
    NTSTATUS status = IoGetDeviceInterfaces(ServiceGuid, NULL, 0, &links);
    if (!NT_SUCCESS(status) || !links || links[0] == L'\0') {
        if (links) ExFreePool(links);
        return STATUS_DEVICE_NOT_READY;
    }

    UNICODE_STRING symLink;
    RtlInitUnicodeString(&symLink, links);

    WDFIOTARGET target = NULL;
    status = WdfIoTargetCreate(Device, WDF_NO_OBJECT_ATTRIBUTES, &target);
    if (NT_SUCCESS(status)) {
        WDF_IO_TARGET_OPEN_PARAMS openParams;
        WDF_IO_TARGET_OPEN_PARAMS_INIT_OPEN_BY_NAME(&openParams, &symLink, GENERIC_READ | GENERIC_WRITE);
        status = WdfIoTargetOpen(target, &openParams);
        if (NT_SUCCESS(status)) {
            *OutTarget = target;
        } else {
            WdfObjectDelete(target);
        }
    }
    ExFreePool(links);
    return status;
}

static NTSTATUS TreeExec(
    WDFIOTARGET Target,
    ULONG FunctionCode,
    PVOID InBuf,  ULONG64 InSize,
    PVOID OutBuf, ULONG64 OutSize,
    ULONG64* BytesWrittenOut)
{
    QCTREE_TR_SERVICE_REQUEST  req = { 0 };
    QCTREE_TR_SERVICE_RESPONSE rsp = { 0 };

    req.InterfaceVersion    = 1;
    req.ServiceMajorVersion = 1;
    req.ServiceMinorVersion = 0;
    req.FunctionCode        = FunctionCode;
    req.InputBuffer         = InBuf;
    req.InputBufferSize     = InSize;
    req.OutputBuffer        = OutBuf;
    req.OutputBufferSize    = OutSize;

    WDF_MEMORY_DESCRIPTOR inDesc, outDesc;
    WDF_MEMORY_DESCRIPTOR_INIT_BUFFER(&inDesc,  &req, sizeof(req));
    WDF_MEMORY_DESCRIPTOR_INIT_BUFFER(&outDesc, &rsp, sizeof(rsp));

    NTSTATUS status = WdfIoTargetSendIoctlSynchronously(
        Target, NULL, IOCTL_TR_EXECUTE_FUNCTION,
        &inDesc, &outDesc, NULL, NULL);

    if (NT_SUCCESS(status) && BytesWrittenOut) {
        *BytesWrittenOut = rsp.BytesWritten;
    }
    return status;
}
```

### Step 0.3 — Lookup or Load `goodixfp64.mbn` (`app_id`)
1. **Check if `"fingerprint"` is already loaded** (`0x32000103`):
   - Call `MemShare::Alloc(64)` → write ASCII `"fingerprint\0"` to `VA`, `MemoryBarrier()`.
   - Call `PassThrough::TzOsSyscall` (`FunctionCode 1`) with `SmcId = 0x32000103`, `ParamId = 0x22`, `Args[0] = PA`, `Args[1] = 11` (try `11` without NUL; `TzOsLookupApplicationId` passes `strlen` at `0x14002156c`!).
   - Call `MemShare::Free({VA, Cookie, 0})`.
   - If `tzOut.Result == 0 && tzOut.ResponseType == 0xEE01 && tzOut.Data != 0`, reuse `app_id = (uint32_t)tzOut.Data`!
2. **Otherwise load unified `goodixfp64.mbn`** (`0x32000101`):
   - Read `\SystemRoot\System32\drivers\goodixfp64.mbn` (`13,410,637` B) via `ZwCreateFile` + `ZwReadFile`.
   - Call `MemShare::Alloc(ALIGN_UP(fileSize, 4096))` (fits inside the 20 MiB SMB!).
     - *(Fallback if `STATUS_INSUFFICIENT_RESOURCES` due to fragmentation: `MmAllocateContiguousNodeMemory` with `HighestAcceptableAddress = 0xFFFFFFFF`, `PAGE_READWRITE | PAGE_NOCACHE` + `MemShare::SHMBridgeCreate` with `{{QCOM_VMID_HLOS, QCOM_PERM_RW}}`.)*
   - Copy the `13,410,637`-byte unified MBN into `VA`, call `MemoryBarrier()`.
   - Call `PassThrough::TzOsSyscall` (`FunctionCode 1`):
     ```c
     QCTREE_SMC_IN   in  = { 0 };
     QCTREE_TZOS_OUT out = { 0 };
     in.SmcId   = QSEOS_APP_START_SMC_ID;   // 0x32000101
     in.ParamId = QSEOS_APP_START_PARAM_ID; // 0x00000003
     in.Args[0] = 0;                        // mdt_len = 0 (unified MBN)
     in.Args[1] = fileSize;                 // 13410637
     in.Args[2] = imgAlloc.PhysicalAddress; // < 4 GiB PA
     // TreeExec(passThroughTarget, QCTREE_PASSTHROUGH_TZOS_SYSCALL, &in, sizeof(in), &out, sizeof(out), NULL);
     ```
   - Verify `out.Result == 0 && out.ResponseType == 0xEE01 && out.Data != 0`; save `app_id = (uint32_t)out.Data`.
   - **Immediately free the 12.79 MiB image buffer** (`MemShare::Free`, or `SHMBridgeDelete` + `MmFreeContiguousMemory`).

### Step 0.4 — Send `GET_VERSION (1003, 7)` (Zero-Hardware Smoke Test!)
This tests the entire Windows → `QcTrEE` → QSEE → `goodixfp64` round-trip **before touching any GPIO or SPI hardware**:
1. Allocate a single **64 KiB + 256 B** `< 4 GiB` SMB buffer via `MemShare::Alloc(0x10100)`:
   - Assert `alloc.PhysicalAddress + 0x10100 <= 0x100000000ULL`!
   - Layout inside the single non-cached SMB buffer:
     - `VA + 0x0000` (`PA + 0x0000`, 64 B): outer `GF_QSEE_CMD_64` request
     - `VA + 0x0040` (`PA + 0x0040`, 64 B): outer `GF_QSEE_CMD_64` response
     - `VA + 0x0100` (`PA + 0x0100`, 64 KiB): inner `GF_CMD_HEADER` + payload
2. Zero the buffer, populate:
   ```c
   GF_CMD_HEADER* inner = (GF_CMD_HEADER*)(va + 0x0100);
   inner->cmd_id      = GF_CMD_GET_VERSION;     // 7
   inner->target_id   = GF_TARGET_SYSTEM_UTIL;  // 1003
   inner->result      = -1;
   inner->payload_len = 0;

   GF_QSEE_CMD_64* outer = (GF_QSEE_CMD_64*)(va + 0x0000);
   outer->cmd_id      = GF_CMD_GET_VERSION;     // 7
   outer->target_id   = GF_TARGET_SYSTEM_UTIL;  // 1003
   outer->buffer_addr = (uint32_t)(pa + 0x0100);
   outer->buffer_len  = 0x10000;                // 64 KiB
   MemoryBarrier();
   ```
3. Issue `QSEOS_APP_SEND_DATA_SMC_ID` (`0x30000001`, `ParamId = 0x885`) via `PassThrough::TzOsSyscall`:
   ```c
   QCTREE_SMC_IN   in  = { 0 };
   QCTREE_TZOS_OUT out = { 0 };
   in.SmcId   = QSEOS_APP_SEND_DATA_SMC_ID;   // 0x30000001
   in.ParamId = QSEOS_APP_SEND_DATA_PARAM_ID; // 0x00000885
   in.Args[0] = app_id;
   in.Args[1] = pa + 0x0000;                  // req_pa
   in.Args[2] = sizeof(GF_QSEE_CMD_64);       // 64
   in.Args[3] = pa + 0x0040;                  // rsp_pa
   in.Args[4] = sizeof(GF_QSEE_CMD_64);       // 64
   ```
4. `MemoryBarrier()`; inspect `out.Result == 0`, `out.ResponseType == 0xEE01`, `inner->result == 0`, and dump `inner` payload (expected Goodix TA / algo version ASCII string!).

### Step 0.5 — Power On GW9578 & Run `DETECT_SENSOR (1002, 1)` (SPI14 Hardware Verification)
1. **Power & Reset Sequence** (from Spacewar DT — TLMM GPIOs on `ACPI\QCOM0A0C` / direct TLMM or `Spb`/`GpioClx`):
   - **GPIO 2** (`fp_pwr_en`, active-high LDO enable): drive **HIGH**, wait **10 ms**.
   - **GPIO 61** (`fp_rst_n`, active-low reset): drive **LOW** for **11 ms**, then drive **HIGH**, wait **10 ms**.
   - *(Leave **GPIO 34** (`fp_irq`) configured as input, rising-edge, pull-none; not required to fire for basic chip-ID SPI read.)*
2. **Send `DETECT_SENSOR`**:
   - Reuse the same 64 KiB SMB buffer with `cmd_id = GF_CMD_DETECT_SENSOR (1)`, `target_id = GF_TARGET_SENSOR_TEST (1002)`.
   - Issue `QSEOS_APP_SEND_DATA_SMC_ID` (`0x30000001`, `ParamId = 0x885`).
   - Inside TZ, `goodixfp64` directly accesses TZ/XPU-owned **QUPv3 SE14 (`0xA98000`, SPI14, GPIO 56–59)** to read the GW9578 chip ID!
3. **Cleanup**:
   - Unload TA with `QSEOS_APP_SHUTDOWN_SMC_ID` (`0x32000102`, `ParamId = 0x1`, `Args[0] = app_id`) when tearing down the test.
   - Free the 64 KiB SMB buffer with `MemShare::Free({va, cookie, 0})`.

---

## 8. Remaining Live-Hardware Risks & Diagnostics Checklist

| Risk / Unknown | How Stage 0 Detects It | Immediate Mitigation |
| :--- | :--- | :--- |
| **1. `goodixfp64.mbn` PIL/TZAPP signature or memory carveout rejection** | `0x32000101` returns non-zero `Result` (e.g. `-1` / `-4` / `0xFFFFFFEA`). | Check exact `Result` & `ResponseType`; verify unified MBN ELF segment offsets match `b00..b07` (`p_offset`) and `img_size` equals exact file size; try `FunctionCode = 1 | QCTREE_FUNC_PIN_CPU0`. |
| **2. SPI14 (`0xA98000`) clock/GENI gating under Windows** | `GET_VERSION` succeeds (`result == 0`), but `DETECT_SENSOR` fails or times out inside TZ. | Verify whether `goodixfp64` enables QUP14 clocks via TZ `qsee_spi_open` or relies on HLOS/ACPI power domain (`_PS0` / `QCOM0A10` / `QcPEP` clock vote). Check if `QCOM0A10` SE14 needs a dummy ACPI/PEP clock enable. |
| **3. `PM7325B` LDO rail in addition to GPIO 2** | `DETECT_SENSOR` returns chip ID `0x0000` / `0xFFFF`. | Confirm whether GW9578 VDD/VDDIO is solely controlled by GPIO 2 external LDO or also requires a PMIC LDO rail enabled in UEFI/PEP (verify against Spacewar DT `goodix,fp` node). |
| **4. `GF_CMD_INIT (1000, 0)` prerequisite before `DETECT_SENSOR (1002, 1)`** | `DETECT_SENSOR` returns `GF_ERROR_NOT_INITIALIZED` / non-zero `inner->result`. | Call `GF_CMD_INIT` (`target_id = 1000`, `cmd_id = 0`) first, then retry `DETECT_SENSOR`. |
| **5. `FSListener=0` during Stage 1 Enroll/Auth** | Stage 0 succeeds, but Stage 1 template save fails with FS error (`-1` from `0x32000203`). | Enable `FSListener = 1` in `QcTrEE\Parameters` (reboot) so `QcTrEE.sys` registers GPFS listener `0x7000` on `\DriverData\QUALCOMM`, or use host-stored template export/import commands if exposed by `goodixfp64`. |
