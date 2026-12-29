# Tier 8 Technical Specification: Remaining Akatsuki / Epinephrine GPU & Display Milestones

**Target Platform**: Nothing Phone (1) (`spacewar` / Qualcomm SM7325 / Adreno 642L `a635` / `chip_id 0x06030500` / DPU 7.2 / Visionox RM692E5 1080×2400 120 Hz DSC Command-Mode OLED) running **Windows 11 ARM64**
**Baseline Audited**: `akatsuki` `origin/main` @ commit `f806404` (`Epinephrine v20.0.2.196`, 2026-12-27) → **Live Silicon Execution Update (2026-12-29 / `Epinephrine v20.0.2.198`)**:
- **Milestone A1 (OS-Wide Vulkan 1.3 ICD & Win32 WSI)**: **PROVEN LIVE** — `epivkprobe --wsi-test` (zero env vars), `deviceLUIDValid=1`, 4 formats, `FIFO` 58.6 / `IMMEDIATE` 331.4 / `MAILBOX` 329.2 FPS, 10× resize OK, GDI handle delta `0`.
- **Milestone A2 (`vkd3d-proton v3.2` D3D12 SM 6.0)**: **PROVEN LIVE** — zero source patches (`16ff748bd71a866`), `MaxSupportedFL=11_1`, `HighestShaderModel=6.0`, `WaveOps=1 [64..128]`, `Int64ShaderOps=1`, Clear+Triangle `maxErr=(0,0,0)` `bgRows=512/512`, `cs_6_0` `1024/1024` exact, windowed DXGI SwapChain 30/30 frames (`116.1 FPS`).
- **Milestone B1 (D3D11 FL `11_1` in `epiumd_vk.dll`)**: **PROVEN LIVE** — `epid3dtest` reports `feature level B.1`, **44 passed, 0 failed** (including TIR via `VK_EXT_multisampled_render_to_single_sampled`, CB offset, LogicOp, 64 UAVs, ClearView).
- **Milestone B2a (Turnip Sparse VMA + KMD Sparse GpuMmu)**: **PROVEN LIVE** — `v20.0.2.198` `ZeroInPteSupported=1` + Turnip `D3DKMT{Reserve,Update}GpuVirtualAddress`, `epivkprobe --sparse-test` PASS (`sparseBinding=1`, `bufferDeviceAddressCaptureReplay=1`, 256 KiB / 64 KiB tiles `bad=0`). (`B2b` HW PRR probe remains open.)
- **Milestone D / Phase 5 (`M5.0`–`M5.3` Core — Native WDDM 2.2 D3D12 UMD `epiumd12_vk.dll` + `dxil-spirv`)**: **PROVEN LIVE** — verified through **Windows 11 inbox `C:\Windows\System32\d3d12.dll` + `d3d12core.dll` + `dxgi.dll`** (`epiumd.dll!OpenAdapter12` → `epiumd12_vk.dll`, zero `vkd3d-proton`, `KERNEL32.dll` only, safe `D3d12Apps=` opt-in default OFF): `device` (`Epinephrine Adreno 642L`, `FL 11_0`, `SM 6.0`, `WaveOps=1 [64..128]`), `clear_and_triangle` (`maxErr=(0,0,0)`, `bgRows=512/512`), `compute_cs6` (`1024/1024` exact), `lost=0`. (`M5.4` SwapChain / real apps / OS opt-in remains next.)
- **Milestone E / Phase 6 (`M6` Phase 6-1 & 6-2 Multi-SoC / Panel Profiles)**: **PROVEN LIVE on `spacewar`** — `epi_soc_profile.hxx` + `epi_panel_profile.hxx` wired throughout KMD `v20.0.2.198` (`profile_test` 265/265 PASS) + dynamic `EPI_ESCAPE_QUERY_GPU_INFO` Turnip handshake (`chip_id=0x06030500 gpu_id=635 gmem=512KB`). (`M6` Phase 6-3 non-`spacewar` HW validation remains next.)
- **Milestone C (`W-7b-2` + `C0` FOD HBM)**: `C0` (`EPI_ESCAPE_PANEL_HBM = 3`, 10 s watchdog) & core headers (`epi_mdss_snap.hxx`, `epi_dsi_cold.hxx`, 106-cmd RM692E5 init, `mdss_cold_test` 1,530/1,530 PASS) landed in `v20.0.2.198`; live PoFx F1 / GDSC collapse (`C1–C3`) remains next.
**Mode**: Strictly Read-Only Technical Architecture & Implementation Specification
**Verification Convention**: Every assumption requiring physical Nothing Phone (1) execution or silicon observation is explicitly tagged `[UNVERIFIED ON LIVE HW]`.

---

## Table of Contents

1. [Section 1 — Current `akatsuki` Baseline Audit (Local Code Evidence)](#section-1--current-akatsuki-baseline-audit-local-code-evidence)
2. [Section 2 — Milestone A: System-Wide Vulkan WSI/ICD + `vkd3d-proton` (D3D12 on Turnip)](#section-2--milestone-a-system-wide-vulkan-wsiicd--vkd3d-proton-d3d12-on-turnip)
3. [Section 3 — Milestone B: D3D11 Feature Level 11_1 + Turnip Sparse VMA](#section-3--milestone-b-d3d11-feature-level-11_1--turnip-sparse-vma)
4. [Section 4 — Milestone C: `W-7b-2` Deep Standby DRIPS (PoFx F1 + MDSS GDSC Power Collapse + Cold DSI/MDP/RM692E5 Re-Init + FOD HBM Shared DCS IOCTL)](#section-4--milestone-c-w-7b-2-deep-standby-drips-pofx-f1--mdss-gdsc-power-collapse--cold-dsimdprm692e5-re-init)
5. [Section 5 — Milestone D: Phase 5 (`M5`) Native WDDM D3D12 UMD (`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`)](#section-5--milestone-d-phase-5-m5-native-wddm-d3d12-umd-epiumd12_vkdll--openadapter12--dxil-spirv)
6. [Section 6 — Milestone E: Akatsuki Multi-SoC / Multi-Device Generalization (Adreno 6xx / 7xx / 8xx WoA)](#section-6--milestone-e-akatsuki-multi-soc--multi-device-generalization-adreno-6xx--7xx--8xx-woa)
7. [Section 7 — Prioritized Staged Implementation Blueprint & Verification Gates](#section-7--prioritized-staged-implementation-blueprint--verification-gates)

---

## Section 1 — Current `akatsuki` Baseline Audit (Local Code Evidence)

Every claim below is grounded directly in `akatsuki` at commit `f806404` (`v20.0.2.196`).

### 1.1 Kernel-Mode Driver (`Epinephrine.sys`, WDDM 2.2)

| Subsystem | Source Files | Verified Current State (`v20.0.2.196`) | Key Limitations / Gaps for Tier 8 |
|---|---|---|---|
| **Adapter & WDDM Version** | `src/epinephrine/epi_wddm.cxx`, `wddm/adapter.inc`, `Sample/Epinephrine.inf` | Reports **WDDM 2.2** (`DXGK_DRIVERCAPS::WDDMVersion`) to avoid DWM `DisableMPOPlanes` NULL-call `0x3B` (MPO3 not implemented). Binds strictly to `ACPI\AKAT0001`. 2 asymmetric nodes (`EPI_WDDM_NODES=2`: Node 0 = 3D+Paging, Node 1 = Copy) avoiding `dxgmms2` 1-node `0x133` livelock. | `DXGKQAITYPE_NUMPOWERCOMPONENTS` returns `0` (`wddm/adapter.inc:171`); `SetPowerComponentFState` / `PowerRuntimeControlRequest` are stubs (`wddm/control.inc:152-177`). `Epinephrine.inf` registers `epiumd.dll` in all 4 `UserModeDriverName` slots (D3D12 slot 3 has no `OpenAdapter12`). |
| **Memory Segments & GpuMmu** | `epi_wddm.hxx`, `wddm/adapter.inc`, `wddm/lifecycle.inc`, `wddm/paging.inc`, `wddm/submission.inc`, `epi_smmu.cxx` | **Segment 2 (VidMem)**: 128 MiB contiguous `MmWriteCombined` (< 4 GiB preferred) for MDP `VIG0` zero-copy primaries. **Segment 1 (Aperture)**: Dynamic PFN table up to **2 GiB** (`524,288` pages, fallback 1 GiB / 256 MiB) at `BaseAddress=0x80000000`. **GpuMmu**: 36-bit GPU VA, 3-level ARMv8 stage-1 VMSAv8-64 4 KiB granule (`6+9+9+12`), `DXGK_PAGETABLEUPDATE_CPU_VIRTUAL`, per-process `SetRootPageTable`, `W->ZeroPagePa` read-only zero page already wired in `EpiPteToDesc` (`wddm/paging.inc:179`). | `DXGK_GPUMMUCAPS` (`wddm/adapter.inc:181`) does **not** advertise `ZeroInPteSupported`, `ReadOnlyMemorySupported`, or `InvalidPteSupported` (Wait: `ZeroInPteSupported` is needed for WDDM 2.0 sparse tile pools!). Adreno SMMU PRR (Partially Resident Region) HW trap register is not programmed. |
| **GMU, DVFS, IRQ & Warm Restart (`W-7a`)** | `epi_gmu.cxx`, `gmu/hfi.inc`, `gmu/power.inc`, `epi_gpu_irq.cxx`, `epi_zap.cxx`, `wddm/reset.inc`, `runtime/session.inc` | **DVFS**: Verified SM7325 OPP levels `1=315 MHz (LOW_SVS, 0x00400201)`, `2=450 MHz (SVS, 0x00800302)`, `3=550 MHz (SVS_L1, 0x00C00403)` via HFI `PERF_TABLE` + `GX_BW_PERF_VOTE`, 300 ms idle step-down. **W-5 IRQ**: `CACHE_FLUSH_TS` (`0x80000004`) → ISR → DPC → `KEVENT` wakeup (eliminates 15.6 ms timer stall; median ~2 ms). **W-7a**: `a6xx_rpmh_start` RSCC wake + TZ ZAP warm reuse (`0x14FF`) + offscreen diagnostics (`0x71000000`, ~1.72 s warm restart) + `EPI_ESCAPE_WARM_RESTART`. **v196 hardening**: sticky `RBBM_INT_0_STATUS` fault preservation, guarded `CP_RB_WPTR`, bounded W-4b `CLAIMED` spin, priority 16→13. | `EPI_W5_MAX_IB_BYTES = 65536` (64 KiB cap per top-level IB1; Turnip chains entries via `CP_INDIRECT_BUFFER_CHAIN`). Only 1 KMD escape ABI (`EPI_ESCAPE` magic `0x43534550`, ops 1=context status, 2=warm restart); no panel DCS / FOD HBM escape yet. |
| **Display, VSync, Refresh & `W-7b-1`** | `bdd.cxx`, `bdd_dmm.cxx`, `epi_dsi.cxx`, `epi_dsi_boost.inc`, `epi_dsi_refresh.inc`, `epi_w4b.inc`, `epi_vsync.cxx`, `epi_panel.cxx` | **Scanout**: Async VSync-ISR W-4b zero-copy MDP `VIG0` (`MDSS+0x5000`) flip (`CTL0_FLUSH` bit 0, `INTF1` frame counter, Apps SMMU CB4 bypass). **Dynamic Refresh**: 60/90/120 Hz via RM692E5 `FE 40 / BD {00,06,07} / FE 00` + `EpiDsiBoost=2` (5 nm DSI PLL `OUTDIV` `1→0` = **687 Mbps/lane**, 7.6 ms/frame). **W-7b-1**: Monitor D3 sends `0x28` (20 ms) → `0x10` (120 ms) for 0 nit OLED off; Monitor D0 sends `0x11` (60 ms) → refresh rate → `0x51` brightness → `0x29` (20 ms). Adapter D3/D0 suspends/warm-restarts GPU (`EpiSuspendLiveGpu` / `EpiResumeLiveGpu`) while **keeping MDSS/DSI powered** (`DsiCtrlOnWake=0x1F5`). | **W-7b-2 gap**: `disp_cc_mdss_core_gdsc`, `disp_cc` clocks, DSI PHY/PLL, and PMIC LDOs (`LDO6_B`/`LDO10_C`/`LDO8_C`/`LDO12_C`) remain ON during screen-off, blocking Modern Standby **DRIPS** deep standby. No PoFx `G0MD` component registration, no MDP/DPU/DSC cold register programming, no RM692E5 GPIO 44 hardware reset + full `<DSIInitSequence>` replay. |

### 1.2 User-Mode Display Stack (`epiumd.dll`, `epiumd_vk.dll`, `vulkan_freedreno.dll`)

| Component | Source Files | Verified Current State (`v20.0.2.196`) | Key Limitations / Gaps for Tier 8 |
|---|---|---|---|
| **UMD Router (`epiumd.dll`)** | `src/epinephrine/umd/epiumd.cpp`, `epiumd_warp.inc` | Routes `OpenAdapter10_2` to `epiumd_vk.dll` (`VkApps=*` default) with automatic WARP (`d3d10warp.dll`) fallback if GPU probe fails or `ForceWarp=1`. | Exports `OpenAdapter10_2` only (`epiumd.def`); no `OpenAdapter12` forwarding yet. |
| **D3D11-on-Vulkan UMD (`epiumd_vk.dll`)** | `src/epinephrine/umd_vk/*.{cpp,h,inc}` | Full **D3D11 FL 11_0** (`epid3dtest` **38/38 FULL PASS** incl. `stream_output` `CompleteOutputSignature`). 3-slot async command buffer/ring/descriptor pipeline. Persistent per-process `VkPipelineCache` on disk (`epiumd_vk_cache.h` v195/v196). Zero-copy GPU VA import (`VK_STRUCTURE_TYPE_IMPORT_EPINEPHRINE_GPUVA_INFO_EPI = 1000999001`). Already allocates 64 UAV slots (`EPI_VK_UAV_SLOTS=64`), CB offsetting (`cbFirst`/`cbCount`), `OutputMergerLogicOp`, `ClearView`. | `EpiVkGetCaps` caps `3DPIPELINESUPPORT` at `11_0` (`epiumd_vk_entry.cpp:89-96`). `SHADER_MIN_PRECISION_SUPPORT` returns `0`. `D3D11_OPTIONS1`/`OPTIONS2` (Tiled Resources) unimplemented; all 6 tile DDI functions (`UpdateTileMappings`, `CopyTileMappings`, `CopyTiles`, `UpdateTiles`, `TiledResourceBarrier`, `ResizeTilePool`) are stubs (`EpiVkStubVoid`). Loads `vulkan_freedreno.dll` directly via `LoadLibraryExW`, bypassing `vulkan-1.dll`. |
| **Mesa Turnip ICD (`vulkan_freedreno.dll`)** | `src/turnip/tu_knl_epinephrine.cc`, `patches/mesa-win-arm64-epinephrine.patch`, `epinephrine_icd.arm64.json` | Vulkan **1.3.370** on Adreno 642L (`gpu_id=635`, `chip_id=0x06030500`, `a6xx_gen4`, 512 KiB GMEM, 2 CCU). Zero LLVM, inbox DLL imports only (`GDI32`, `KERNEL32`, `USER32`). Direct WDDM `D3DKMT*` IB1 backend with `CP_INDIRECT_BUFFER_CHAIN` (64 KiB chunks), `vk_sync_timeline` on WDDM monitored fences, interleaved 3D unaligned-pitch copy (`pitch=4320`). | **WSI**: `wsi_common_win32.cpp` runs `sw_device = true` (CPU `memcpy` + GDI `StretchBlt`, `FIFO` only, no `IMMEDIATE`/`MAILBOX`, opaque only). **ICD**: JSON hardcoded to `C:\epinephrine\turnip\vulkan_freedreno.dll`, not packaged/registered by INF in `HKLM\SOFTWARE\Khronos\Vulkan\Drivers`. **Sparse VMA**: `has_sparse=false`, `has_sparse_prr=false`, `has_set_iova=false`, `epi_sparse_vma_init` returns `VK_ERROR_FEATURE_NOT_PRESENT`, `epi_submit_add_bind` is a no-op. **Interop**: `deviceLUIDValid=false` (`tu_device.cc:984`), no `VK_KHR_external_*_win32`. |

---

## Section 2 — Milestone A: System-Wide Vulkan WSI/ICD + `vkd3d-proton` (D3D12 on Turnip)

### 2.1 System-Wide Vulkan ICD Registration & Packaging

Currently `src/turnip/epinephrine_icd.arm64.json` points to a manual dev path (`C:\epinephrine\turnip\vulkan_freedreno.dll`) and is not installed or registered by `Epinephrine.inf`. To make Turnip a first-class, OS-wide Vulkan 1.3 ICD usable by native ARM64 apps, emulators, DXVK, `vkd3d-proton`, and AppContainer/LPAC sandboxes:

1. **Driver Store (DIRID 13) + Registry Registration (Recommended Windows 10/11 WDDM standard)**:
   - Ship `vulkan_freedreno.dll` and `epinephrine_icd.arm64.json` inside the `Epinephrine.inf` driver package (DIRID 13 = `%13%`, which automatically inherits DriverStore read/execute ACLs for AppContainer `S-1-15-2-1` and LPAC `S-1-15-2-2` without manual `icacls`!).
   - Set `"library_path": ".\\vulkan_freedreno.dll"` in `epinephrine_icd.arm64.json` (Khronos Vulkan Loader resolves relative paths against the JSON manifest's own directory!).
   - Register in `Epinephrine.inf` `[Epinephrine_Inst.AddReg]` using **both** standard adapter-scoped and global Khronos discovery keys:
     - **PnP Adapter-Scoped (Modern WDDM 2.x Loader Discovery — preferred by LunarG `vulkan-1.dll` 1.3+)**:
       ```ini
       HKR,,VulkanDriverName,%REG_SZ%,%13%\epinephrine_icd.arm64.json
       HKR,,VulkanExplicitLayers,%REG_MULTI_SZ%,
       ```
       *(Vulkan Loader enumerates DXGI/CfgMgr32 Display adapters via `CM_Open_DevNode_Key` and reads `VulkanDriverName` per adapter LUID, ensuring multi-GPU ordering and clean uninstall!)*
     - **Global Fallback (Khronos Legacy/Explicit Registry Key)**:
       ```ini
       HKLM,"SOFTWARE\Khronos\Vulkan\Drivers","%13%\epinephrine_icd.arm64.json",%REG_DWORD%,0
       ```
       *(Value `0` = enabled; `1` = disabled. Do **not** register ARM64 DLL under `WOW6432Node` — `WOW6432Node\Khronos\Vulkan\Drivers` is strictly for 32-bit x86/ARM32 ICDs; `Epinephrine.sys` already declares `SupportsOnly64Bit = 1` in `wddm/adapter.inc:266`. Note: if x64 apps run via Prism emulation on Windows 11 ARM64, they load an x64 `vulkan-1.dll` which cannot directly `LoadLibrary` a pure ARM64 `vulkan_freedreno.dll` unless an **ARM64EC** `vulkan_freedreno.dll` + ARM64EC `vulkan-1.dll` thunk is built!)*
   - **System Loader (`vulkan-1.dll`)**:
     - Install official Khronos/LunarG Windows ARM64 `vulkan-1.dll` (verified at `1.4.370.0` in `src/dxvk/README.md`) into `C:\Windows\System32\vulkan-1.dll` with `S-1-15-2-1:(RX)` and `S-1-15-2-2:(RX)` ACLs (or bundle in the Epinephrine installer script).
   - **Adapter LUID Exposure in Turnip (`tu_device.cc:982` + `tu_knl_epinephrine.cc`)**:
     - Today `tu_get_physical_device_properties_1_1` zeroes `p->deviceLUID` and sets `p->deviceLUIDValid = false`.
     - Populate `memcpy(p->deviceLUID, &epdev->adapter_luid, VK_LUID_SIZE); p->deviceNodeMask = 1; p->deviceLUIDValid = true;` under `#ifdef TU_HAS_EPINEPHRINE`. This allows DXVK, `vkd3d-proton`, and `vulkan-1.dll` adapter-matching (`vkEnumeratePhysicalDevices` ↔ `IDXGIAdapter1::GetDesc1().AdapterLuid`) to bind cleanly.

### 2.2 Win32 WSI & Swapchain Gap Analysis (`vulkan_freedreno.dll`)

Auditing `akatsuki-vendor/mesa/src/vulkan/wsi/wsi_common_win32.cpp` and `src/turnip/patches/mesa-win-arm64-epinephrine.patch` (`tu_wsi.cc:44`):

| Aspect | Current Implementation (`sw_device = true`) | Production Gap & Impact | Concrete Fix (2-Tier Plan) |
|---|---|---|---|
| **Present Path** | `wsi_win32_queue_present` (`wsi_common_win32.cpp:785-814`): GPU renders to optimal image → Turnip WSI blit copies to linear host-mapped BO → **CPU reads Write-Combined memory** (`memcpy` or BGRA↔RGBA byte-swap loop!) into a GDI `CreateDIBSection` → `StretchBlt(chain_dc, ..., SRCCOPY)`. | **Severe performance bottleneck**: CPU reads from Write-Combined (`MmWriteCombined`) VidMem are uncached (~50–150 MB/s on ARM64), causing massive CPU stalls at 1080×2400 (10.3 MB/frame) and limiting swapchain throughput. | **Tier 1 (Immediate, zero D3D12 dep)**: Replace GDI `StretchBlt` with a native **WDDM `D3DKMTPresent` / D3D11 DXGI Flip-Model WSI backend** (`wsi_win32_epinephrine.cpp` or `wsi_common_win32.cpp` D3D11/D3DKMT path). See below! |
| **Present Modes** | Only `VK_PRESENT_MODE_FIFO_KHR` (`present_modes_gdi`, line 416). | No `IMMEDIATE` (tearing/uncapped FPS) or `MAILBOX` (low-latency triple-buffered). Causes pacing issues in `vkd3d-proton` (`SyncInterval=0`) and games. | Expose `FIFO`, `MAILBOX`, and `IMMEDIATE` (with `DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING` or async `D3DKMTPresent` blt/flip). |
| **Present Sync / VSync** | `StretchBlt` does **not** pace to VSync (`FIFO` runs uncapped like `IMMEDIATE`—that is why `epivkprobe` hit 194.9 FPS on a 60 Hz panel!). | Violates Vulkan `FIFO` spec; wastes GPU/battery rendering unpresented frames; tears against DWM composition. | Pace `FIFO` via `D3DKMTWaitForVerticalBlankEvent` (already supported by `Epinephrine.sys` VSync!) or DXGI Flip-Model `Present1(sync_interval=1)`. |
| **Surface Formats & Alpha** | `B8G8R8A8_UNORM`, `R8G8B8A8_UNORM`, `B8G8R8A8_SRGB`; `OPAQUE` only. | Missing `R16G16B16A16_SFLOAT` / `A2B10G10R10_UNORM_PACK32` (for HDR / DXGI scRGB), `R8G8B8A8_SRGB` (commonly requested by `vkd3d-proton`), and `PRE_MULTIPLIED` alpha. | Add `R8G8B8A8_SRGB` and `A2B10G10R10_UNORM` when backed by DXGI Flip-Model / DComp. |
| **Window Resize & Minimized HWND** | `wsi_win32_surface_get_capabilities` returns `GetClientRect` (`0×0` when minimized); `wsi_win32_queue_present` never checks client rect change → fails to return `VK_ERROR_OUT_OF_DATE_KHR` or `VK_SUBOPTIMAL_KHR`! | Resizing a Vulkan / `vkd3d-proton` window stretches or clips instead of triggering swapchain recreation! | Compare `GetClientRect(chain->wnd)` against `chain->extent` in `acquire_next_image` and `queue_present`; return `VK_SUBOPTIMAL_KHR` / `VK_ERROR_OUT_OF_DATE_KHR` when dimensions differ or `0×0`. |
| **Present ID / Wait** | `#if defined(TU_USE_WSI_PLATFORM) && !defined(_WIN32)` disables `VK_KHR_present_id{,2}` and `VK_KHR_present_wait{,2}` (`tu_device.cc:280`). | `vkd3d-proton` uses `VK_KHR_present_id`/`wait` (optional) for `DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT` pacing. | Implement `present_id` / `present_wait` using monitored fence completion counter once DXGI/D3DKMT present path is wired. |
| **GDI DC Leak Bug** | `wsi_win32_image_init` calls `chain->chain_dc = GetDC(chain->wnd)` **inside the per-image loop** (leaking `N-1` DCs!) and `wsi_win32_swapchain_destroy` calls `DeleteDC(chain->chain_dc)` instead of `ReleaseDC(chain->wnd, chain->chain_dc)` (`wsi_common_win32.cpp:585, 623`)! | Upstream Mesa bug in `wsi_common_win32.cpp`! Repeated swapchain recreate (resize / alt-tab) leaks Win32 window DCs until `GetDC` fails (10,000 GDI handle quota). | Fix immediately in `mesa-win-arm64-epinephrine.patch`: move `GetDC` out of `wsi_win32_image_init` into `create_swapchain`, and replace `DeleteDC(chain->chain_dc)` with `ReleaseDC(chain->wnd, chain->chain_dc)`. |

#### Recommended Fast Hardware Win32 WSI Design for Epinephrine (Zero CPU Readback!)
Because `Epinephrine.sys` + `epiumd_vk.dll` already runs full GPU DWM composition with zero-copy shared KMD allocations (`EPI_SURFACE_TRAILER` + `VkImportEpinephrineGpuVaInfoEPI`), Turnip can achieve **zero-CPU-copy GPU presentation** on Windows **without** waiting for Milestone D (D3D12):
- **Option 1 (Cleanest, 100% Zero-Copy DComp/DXGI Flip-Model via D3D11 Shared Handle)**:
  - Add `VK_KHR_external_memory_win32` (`D3DKMTShareObjects` / `KMT_HANDLE` / `DXGI_SHARED_RESOURCE`) to `tu_knl_epinephrine.cc` using `D3DKMTOpenResourceFromNtHandle` / `D3DKMTShareObjects` + `MapGpuVirtualAddress`.
  - In `wsi_common_win32.cpp`, add a `D3D11` flip-model swapchain path (`IDXGIFactory4::CreateSwapChainForHwnd` / `CreateSwapChainForComposition` with `DXGI_SWAP_EFFECT_FLIP_DISCARD`, backed by an internal `ID3D11Device` running on `epiumd_vk.dll`!).
  - Each swapchain backbuffer is an `ID3D11Texture2D` → query `IDXGIResource1::CreateSharedHandle` → import its KMD allocation GPU VA straight into Turnip (`tu_epi_bo_init_import_gpuva` or `OpenResourceFromNtHandle`).
  - `vkQueuePresentKHR` blits (if UBWC/format differs) directly into the imported swapchain buffer on GPU, signals monitored fence, and calls `IDXGISwapChain3::Present1(syncInterval, flags, &params)`!
  - **Result**: True hardware VSync (`FIFO`), `MAILBOX`, `IMMEDIATE` tearing, full DWM MPO / Independent Flip eligibility, **zero CPU readback from WC memory**, and seamless compatibility with `vkd3d-proton`'s DXGI swapchain!
- **Option 2 (Pure `D3DKMT` without D3D11)**:
  - Directly call `D3DKMTPresent` (`Flags.Blt = 1`, `hWindow = hwnd`, `hSource = bo->gem_handle`) from `wsi_win32_queue_present` after GPU blit to a linear KMD surface, plus `D3DKMTWaitForVerticalBlankEvent` for `FIFO`.
  - Caveat: `D3DKMTPresent` legacy bitblt goes through DWM redirection surface (`EpiPbltBuild` in `wddm/submission.inc:56`), which is still CPU-copied unless `EpiWddmPresent` uses GPU blit; Option 1 (DXGI Flip-Model) bypasses legacy redirection completely and unlocks Independent Flip! `[UNVERIFIED ON LIVE HW]`

### 2.3 `vkd3d-proton` Required Vulkan 1.3 Extensions vs Adreno 642L / Turnip Audit

Audited directly against `akatsuki-vendor/mesa/src/freedreno/vulkan/tu_device.cc` + `freedreno_devices.py` (`a6xx_base` + `a6xx_gen4` + `GPUId(chip_id=0x06030500)`):

| Vulkan Extension / Feature | `vkd3d-proton` (2.13/2.14) Requirement | Adreno 642L (`a635`) + Turnip Status | Source Evidence / Gap Action |
|---|---|---|---|
| **Vulkan 1.3 Core API** | **Mandatory** | **EXPOSED (`1.3.370`)** | `tu_knl_epinephrine.cc`, `src/turnip/README.md` |
| **`VK_EXT_descriptor_indexing`** (Vulkan 1.2 core, all `UpdateAfterBind`, `PartiallyBound`, `RuntimeDescriptorArray`, `VariableDescriptorCount`, ≥1M descriptors) | **Mandatory** | **EXPOSED (`16,777,216` descriptors!)** | `tu_device.cc:554-573`, `MAX_SET_SIZE=(1<<28)*4`, `FDL6_TEX_CONST_DWORDS=16` → `max_descriptor_set_size = 16,777,216` (`tu_device.cc:1020, 1087-1101`). |
| **`VK_KHR_timeline_semaphore`** (Vulkan 1.2 core) | **Mandatory** | **EXPOSED** | `tu_device.cc:583`, `tu_knl_epinephrine.cc:1077` (`vk_sync_timeline_get_type(&vk_epi_sync_type)`). **Caveat**: verify multi-queue / out-of-order signal-before-wait edge cases under `vkd3d-proton` worker threads `[UNVERIFIED ON LIVE HW]`. |
| **`VK_KHR_dynamic_rendering`** (Vulkan 1.3 core) | **Mandatory** | **EXPOSED** | `tu_device.cc:241, 606` |
| **`VK_KHR_synchronization2`** (Vulkan 1.3 core) | **Mandatory** | **EXPOSED** | `tu_device.cc:304, 603` |
| **`VK_KHR_buffer_device_address`** (Vulkan 1.2 core) | **Mandatory** | **EXPOSED** | `tu_device.cc:227, 584` (`bufferDeviceAddress = true`). Note: `bufferDeviceAddressCaptureReplay = false` (`has_set_iova = false`, optional). |
| **`VK_KHR_maintenance4` / `5` / `6`** | **Mandatory** (`maintenance4`; `5`/`6` optional) | **EXPOSED** | `tu_device.cc:264-270, 608, 641-651` |
| **`VK_KHR_shader_integer_dot_product`** (Vulkan 1.3 core) | **Optional (SM 6.4+)** | **EXPOSED** | `tu_device.cc:293, 607` (`has_dp2acc=true`, `has_dp4acc=true` in `a6xx_gen4`). |
| **`VK_EXT_transform_feedback`** (`geometryStreams`) | **Required for D3D12 Stream Output** | **EXPOSED (`4` streams)** | `tu_device.cc:439, 922-923` (`num_xfb_streams = 4`). |
| **`VK_EXT_depth_clip_enable` & `VK_EXT_depth_clip_control`** | **Mandatory** | **EXPOSED** | `tu_device.cc:333-334, 717-720` |
| **`VK_EXT_robustness2`** (`nullDescriptor`, `robustBufferAccess2`, `robustImageAccess2`) | **Mandatory** | **EXPOSED** | `tu_device.cc:417, 879-881` |
| **`VK_EXT_mutable_descriptor_type`** (`VALVE` + `EXT`) | **Strongly Recommended (Mandatory for bindless heap perf)** | **EXPOSED** | `tu_device.cc:379, 469, 829` |
| **`VK_EXT_descriptor_buffer`** | **Optional (Fast D3D12 descriptor heap path)** | **EXPOSED** | `tu_device.cc:335, 723-726` (Verify `vkd3d-proton` `VKD3D_CONFIG=nodxr` / descriptor buffer behavior on A635 `[UNVERIFIED ON LIVE HW]`). |
| **`VK_EXT_extended_dynamic_state{1,2,3}`** | **Mandatory (`EDS1`/`EDS2`) / Optional (`EDS3`)** | **EXPOSED** | `tu_device.cc:344-346, 735-777` |
| **`VK_KHR_draw_indirect_count`** (Vulkan 1.2 core) | **Mandatory (`ExecuteIndirect`)** | **EXPOSED** | `tu_device.cc:238, 540` |
| **`VK_EXT_conditional_rendering`** | **Required (`SetPredication`)** | **EXPOSED** | `tu_device.cc:327, 706-707` |
| **`VK_EXT_custom_border_color`** | **Mandatory (D3D12 static/dynamic samplers)** | **EXPOSED** | `tu_device.cc:329, 710-711` |
| **`VK_KHR_shader_float16_int8` + `VK_KHR_16bit_storage`** | **Optional (SM 6.2 min-precision)** | **EXPOSED** | `tu_device.cc:224, 290, 517-518, 548-549` (`storage_16bit = true`). |
| **`VK_KHR_shader_subgroup_extended_types` + `subgroupSizeControl` + `EXT_shader_subgroup_{ballot,vote}`** | **Required for SM 6.0+ Wave Ops** | **EXPOSED (all stages!)** | `tu_device.cc:298, 427-429, 578, 601, 987-1002` (`has_getfiberid = true` in `a6xx_gen4`!). |
| **`VK_EXT_sampler_filter_minmax`** (Vulkan 1.2 core) | **Optional (D3D12 min/max filter)** | **EXPOSED** | `tu_device.cc:419, 575` (`has_sampler_minmax = true`). |
| **`VK_KHR_8bit_storage`** (`storageBuffer8BitAccess`) | **Optional in vkd3d-proton** (Check `VKD3D_FEATURE_LEVEL` / SM 6.2) | **MISSING (A6xx HW limit)** | `freedreno_devices.py:782` (`storage_8bit` is A7xx-only!). Verify `vkd3d-proton` does not hard-require `storageBuffer8BitAccess` (same pattern as DXVK patch!). |
| **`VK_KHR_shader_atomic_int64`** (`shaderBufferInt64Atomics`) | **Optional (SM 6.6 64-bit atomics)** | **MISSING (A6xx HW limit)** | `freedreno_devices.py:854` (A7xx-only). Limits max shader model to **SM 6.5** (or SM 6.6 without `Int64ShaderOps` atomics). |
| **`VK_EXT_conservative_rasterization`** | **Optional (Conservative Raster Tier 1–3)** | **MISSING (A6xx HW limit)** | `tu_device.cc:328` (`chip >= 7`). D3D12 reports `CONSERVATIVE_RASTERIZATION_TIER_NOT_SUPPORTED`. |
| **`VK_KHR_acceleration_structure` / `VK_KHR_ray_query`** | **Optional (DXR)** | **MISSING (A6xx HW limit)** | `freedreno_devices.py:857` (A7xx-only). D3D12 reports `RAYTRACING_TIER_NOT_SUPPORTED`. |
| **`VK_KHR_fragment_shading_rate`** | **Optional (VRS)** | **MISSING (A6xx HW limit)** | `freedreno_devices.py:804` (A7xx-only). D3D12 reports `VARIABLE_SHADING_RATE_TIER_NOT_SUPPORTED`. |
| **`sparseBinding` / `sparseResidency*`** | **Optional (Tiled Resources / `CreateReservedResource`)** | **MISSING (SW gap in `tu_knl_epinephrine.cc`)** | Currently `false` (`tu_knl_epinephrine.cc:1091`). Needed by games using `CreateReservedResource` (addressed in Milestone B!). |
| **Multiple Queues (Direct + Compute + Copy)** | **Optional (falls back to 1 graphics+compute+transfer queue)** | **1 Queue Family, 1 Queue** | `tu_knl_epinephrine.cc` creates 1 `D3DKMTCreateContextVirtual` on Node 0. Sufficient for `vkd3d-proton` bring-up; async compute / copy queue mapping to Node 1 can be added later. |
| **Max Memory Allocation / Heap Size** | **>= 2 GiB VRAM recommended** | **Exposed via `SharedSystemMemorySize`** | `tu_knl_epinephrine.cc:1085` queries `KMTQAITYPE_GETSEGMENTSIZE` (~4 GiB on 8 GB Phone (1)); **WAIT**: `epi_bo_init` (`tu_knl_epinephrine.cc:649`) caps single BO at `0x7FFFFFFF` (~2 GiB), matching KMD 2 GiB aperture! |

**Critical Takeaway from Audit**: Adreno 642L (`a6xx_gen4`) + Akatsuki Turnip **ALREADY exposes 100% of `vkd3d-proton`'s mandatory Vulkan 1.3 extensions**! The only blockers for running `vkd3d-proton` on Nothing Phone (1) are:
1. Fixing `wsi_common_win32.cpp` DC leak + resize `OUT_OF_DATE` + fast DXGI/D3DKMT present path (and `deviceLUIDValid = true`).
2. Building `vkd3d-proton` (`d3d12.dll` + `d3d12core.dll`) for **Windows ARM64** (and optionally **ARM64EC** for Prism x64 games).
3. Verifying `vkd3d-proton` `vkd3d_check_device_extensions` / `storageBuffer8BitAccess` / `VK_EXT_descriptor_buffer` stability on live Adreno 642L silicon `[UNVERIFIED ON LIVE HW]`.

### 2.4 Concrete `vkd3d-proton` Windows ARM64 Build & Integration Plan

1. **Source & Toolchain**:
   - Shallow-clone `HansKristian-Work/vkd3d-proton` (with `--recurse-submodules` for `subprojects/dxil-spirv`, `subprojects/SPIRV-Headers`, `subprojects/Vulkan-Headers`) into `akatsuki-vendor\vkd3d-proton`.
   - Use the exact same `clang-cl` + `lld-link` + `meson` + mounted EWDK ARM64 cross-file architecture already proven in `src/dxvk/build_dxvk_arm64.cmd` and `src/turnip/win-arm64-clang-cl.txt`!
   - **Why `clang-cl` / `llvm-mingw` matters**: Upstream `vkd3d-proton` builds with MinGW-w64 GCC (`aarch64-w64-mingw32` via `llvm-mingw`) on Linux/Windows because of GCC/Clang POSIX extensions (`__attribute__`, C11 atomics, `pthreads`/winpthreads, `widl` for COM IDL headers). Using **LLVM-MinGW (`aarch64-w64-mingw32-clang` / `arm64ec-w64-mingw32-clang`)** on the Windows x64 host avoids MSVC/C11-atomics porting churn and produces clean standalone `d3d12.dll` + `d3d12core.dll` with zero external CRT DLLs (`-static-libgcc -static-libstdc++`).
   - **Important Windows-native vs Wine caveat**: Upstream `vkd3d-proton` assumes Wine's `dxgi.dll` (`IWineDXGISwapChainFactory`) when creating swapchains! When deploying `vkd3d-proton` on **native Windows 11** (not Wine):
     - Either pair `vkd3d-proton`'s `d3d12.dll` + `d3d12core.dll` with **DXVK's `dxgi.dll`** (built with `-Denable_d3d12=true` or `vkd3d-proton` + DXVK `dxgi.dll` implementing `IDXGIVkInteropFactory` / `IWineDXGISwapChainFactory` — note DXVK's `dxgi.dll` already compiles and runs on Nothing Phone (1)!), **OR**
     - Implement a thin `vkd3d_win32_swapchain` shim inside `vkd3d-proton` that wraps `VK_KHR_win32_surface` directly when `IDXGIFactory` creates a swapchain on an `ID3D12CommandQueue` (only needed when using Windows inbox `dxgi.dll`; pairing with DXVK `dxgi.dll` is the standard zero-patch solution for per-app drop-in!).
2. **ARM64EC Consideration for Prism x64 Games**:
   - Native Windows ARM64 D3D12 test apps load ARM64 `d3d12.dll` + `d3d12core.dll` + ARM64 `vulkan-1.dll` + ARM64 `vulkan_freedreno.dll`.
   - x64 Windows games running under Windows 11 Prism emulation load **x64** `d3d12.dll`. Building **ARM64EC** `d3d12.dll` + `d3d12core.dll` + **ARM64EC** `vulkan-1.dll` + **ARM64EC** `vulkan_freedreno.dll` allows x64 games to call straight into native ARM64 Turnip with zero x64 emulation overhead inside the Vulkan/D3D12 driver! (Requires `llvm-mingw` `arm64ec-w64-mingw32` or MSVC `clang-cl --target=arm64ec-pc-windows-msvc`).
3. **Verification Test Matrix (`Milestone A`)**:
   - `A1`: `vulkaninfo --summary` via system `vulkan-1.dll` (no `VK_ICD_FILENAMES` env var!) lists `Turnip Adreno 7c+ Gen 3` with valid `deviceLUID` and `apiVersion = 1.3.370`.
   - `A2`: `epivkprobe` + `vkcube` (windowed resize, minimize/restore, 1000+ frames, 0 GDI DC leaks, 0 `VK_ERROR_DEVICE_LOST`, VSync paced in `FIFO` and uncapped in `IMMEDIATE`).
   - `A3`: DXVK `epid3d11demo` using system-wide ICD (no manual env overrides) → ≥ 60 FPS (or 120 FPS in 120 Hz mode), 0 errors.
   - `A4`: Standalone ARM64 D3D12 Clear + RGB Triangle + Compute Shader (`epid3d12demo`, compiled with `dxc` to `vs_6_0`/`ps_6_0`/`cs_6_0` DXIL) running on `vkd3d-proton` (`d3d12.dll` + `d3d12core.dll` + DXVK `dxgi.dll`) → bit-exact readback (`maxErr=(0,0,0)`) + 600+ swapchain frames without TDR or `DEVICE_LOST` `[UNVERIFIED ON LIVE HW]`.
   - `A5`: `vkd3d-proton` `d3d12_tests` subset (root signatures, descriptor heaps, barriers, indirect draw, compute, timeline fences, copy queues) pass rate audit `[UNVERIFIED ON LIVE HW]`.

---

## Section 3 — Milestone B: D3D11 Feature Level 11_1 + Turnip Sparse VMA

### 3.1 Exact D3D11 Feature Level 11_1 Gap Audit in `epiumd_vk.dll`

Contrary to naive assumptions, reading `src/epinephrine/umd_vk/` reveals that **most FL 11_1 mechanics are ALREADY implemented** in `epiumd_vk.dll`, and only a focused, surgical set of gaps remains before advertising `D3D11_1DDI_3DPIPELINELEVEL_11_1`:

| D3D11 FL 11_1 Requirement | Current `epiumd_vk.dll` Status | Exact Local Evidence | Required Implementation Change |
|---|---|---|---|
| **Pipeline Level Cap Advertisement** | **NOT ADVERTISED** (`11_0` max) | `epiumd_vk_entry.cpp:89-96` omits `D3D11_1DDI_3DPIPELINELEVEL_11_1`. | Add `D3D11DDI_ENCODE_3DPIPELINESUPPORT_CAP(D3D11_1DDI_3DPIPELINELEVEL_11_1)` once all items below pass `epid3dtest` 11_1 cases! |
| **Constant Buffer Offsetting & Partial Update** (`VSSetConstantBuffers1`, `UpdateSubresource1`) | **ALREADY IMPLEMENTED** | `epiumd_vk_pipe.inc:311-319` (`cbFirst`/`cbCount`), `epiumd_vk_pipe.inc:777` (`EpiVkViewRange` in 16-byte constants, offset aligned to 256 B ≥ Turnip's 64 B `minUniformBufferOffsetAlignment`), `epiumd_vk_res.inc:391` (`UpdateBuffer(..., copyFlags)`). | Verify `UpdateBuffer` honors `D3D11_COPY_DISCARD` (0x2) and `D3D11_COPY_NO_OVERWRITE` (0x1) on constant buffers and partial-range `pBox` updates; add dedicated `epid3dtest` FL 11_1 CB offset + partial-update tests. |
| **Output Merger Logic Ops** (`OutputMergerLogicOp`) | **ALREADY IMPLEMENTED** | `epiumd_vk_entry.cpp:109` (`OutputMergerLogicOp = TRUE`), `epiumd_vk_dev.cpp:445` (`D3D11_1DDI_FORMAT_SUPPORT_OUTPUT_MERGER_LOGIC_OP`), `epiumd_vk_pipe.inc:618-621` (`cb.logicOpEnable = VK_TRUE`). | Verify `BlendEnable` vs `LogicOpEnable` mutual exclusion per D3D11.1 spec and integer RTV formats (`R8G8B8A8_UINT`, `R32_UINT`, etc.) on live Adreno 642L `[UNVERIFIED ON LIVE HW]`. |
| **64 UAV Slots Across All Graphics Stages** (`VS`/`HS`/`DS`/`GS`/`PS`) | **ALREADY WIRED (Needs Audit + Test!)** | `epiumd_vk_util.h:29,43-46` (`EPI_VK_UAV_SLOTS = 64u`, shared bindings `128..191` & counters `192..255`), `epiumd_vk_pipe.inc:432,718` (`omUav[64]`, `BoundView` checks `b.stage == Cs ? csUav : omUav`), `epiumd_vk_dev.cpp:146` (`WANT(f2, features.vertexPipelineStoresAndAtomics)` — **true on Turnip!** `tu_device.cc:491`). | **Gap**: `epiumd_vk_dev.cpp:146` uses `WANT` instead of `NEED` for `vertexPipelineStoresAndAtomics` — promote to `NEED` for FL 11_1! Verify `VkSetRenderTargets` (`epiumd_vk_pipe.inc:415-434`) handles `uavStart` + `numUavs` up to 64 (specifically `uavRangeStart` / `uavRangeSize` partial preservation when `D3D11_KEEP_RENDER_TARGETS_AND_DEPTH_STENCIL` / `KEEP_UNORDERED_ACCESS_VIEWS` semantics are translated by runtime) and `CreateLayout` merges `stageFlags` when both VS and PS reference the same UAV slot (`epiumd_vk_pipe.inc:469` already does `same->stageFlags |= StageBit(b.stage)`!). |
| **`ClearView` (`ID3D11DeviceContext1::ClearView`)** | **ALREADY IMPLEMENTED** | `epiumd_vk_dev.cpp:508` (`f->pfnClearView = VkClearView`). | Verify `ClearView` on RTV, DSV, and UAV (buffer + 1D/2D/3D texture + rect list) passes FL 11_1 tests. |
| **UAV-Only Rendering + `ForcedSampleCount` (TIR)** | **PARTIAL (Max 4× HW Limit!)** | `epiumd_vk_pipe.inc:662` reads `d->rast->desc.ForcedSampleCount` into `key.samples` when `PassSize == 0`; `StartPass` (`epiumd_vk_view.inc:289`) uses `ViewportArea(d)`. | **2 Gaps**: (1) **Target-Independent Rasterization (TIR) with RTV**: When a 1× RTV *is* bound AND `ForcedSampleCount > 1` (e.g., `ForcedSampleCount = 4` with a 1× RTV, used by Direct2D!), `GetPipeline` (`epiumd_vk_pipe.inc:650-663`) currently overwrites `key.samples = v->res->samples` (= 1) and ignores `ForcedSampleCount`! In Vulkan, `rasterizationSamples` MUST match attachment sample counts, so TIR-with-RTV requires either `VK_EXT_multisampled_render_to_single_sampled` (Wait: **Turnip EXPOSES `EXT_multisampled_render_to_single_sampled = true`**! `tu_device.cc:378, 954`!) OR rendering to a transient MSAA attachment and resolving! Using `VK_EXT_multisampled_render_to_single_sampled` solves Direct2D TIR-with-1×-RTV cleanly on Adreno 642L! (2) **Adreno 642L HW MSAA max is 4×** (`tu_device.cc:1022`: `1|2|4`, no `8|16`). FL 11_1 mandates `ForcedSampleCount` 1, 4, 8, 16 for UAV-only. Clamp `ForcedSampleCount > 4` → `4` (matching DXVK on Adreno) and document as known Adreno 642L HW limit (`[UNVERIFIED ON LIVE HW]` for Direct2D TIR visual quality). |
| **Shader Min Precision (`min16float` / `min16int` / `min16uint`)** | **STUBBED TO 0** | `epiumd_vk_entry.cpp:117-120` zeroes `D3D11_1DDI_SHADER_MIN_PRECISION_SUPPORT_DATA`. | Actually, returning `0` is legal on FL 11_1 if the hardware doesn't advertise 10/16-bit native math — *however*, Turnip A635 **natively supports `shaderFloat16 = true` and `shaderInt16 = true`**! Check `dxbc-spirv` min-precision lowering (`LowerMinPrecision` vs native 16-bit); keep `0` initially for safety (runtime translates `min16*` to 32-bit cleanly) and opt-in `D3D11_1DDI_SHADER_MIN_PRECISION_16_BIT` once `dxbc-spirv` FP16/I16 paths are validated. |
| **Discard APIs (`DiscardView` / `DiscardResource`)** | **STUBBED (No-Op)** | `epiumd_vk_dev.cpp:481` fills unhooked slots with `EpiVkStubVoid`. | Safe as no-op for correctness; hook `pfnDiscard` later as an optimization to invalidate `imgReady` / avoid GMEM load (`VK_ATTACHMENT_LOAD_OP_DONT_CARE`) on Adreno TBDR! |
| **Double Precision / SAD4 / Extended Resource Sharing** | **HW-Gated / Partial** | `epiumd_vk_entry.cpp:102` omits doubles (`shaderFloat64 = false` on Adreno); `dxbc-spirv` sets `lowerMsad = true` (`epiumd_vk_dxbc.cpp:192`) so `msad4` works in software! | `D3D11_1DDICAPS_D3D11_OPTIONS` only has 2 driver fields (`OutputMergerLogicOp`, `AssignDebugBinarySupport`) — D3D11 runtime derives `ConstantBufferOffsetting`, `ClearView`, `SAD4ShaderInstructions`, `UAVOnlyRenderingForcedSampleCount`, etc. automatically from FL 11_1 + WDDM 1.2+! |
| **Tiled / Sparse Resources (`D3D11_2` / `D3D11_TILED_RESOURCES_TIER`)** | **NOT IMPLEMENTED** | `epiumd_vk_entry.cpp` falls through to `memset(0)` for `D3DWDDM1_3DDICAPS_D3D11_OPTIONS1` and `D3DWDDM2_0DDICAPS_D3D11_OPTIONS2`; all 6 tile DDIs (`pfnUpdateTileMappings`, `pfnCopyTileMappings`, `pfnCopyTiles`, `pfnUpdateTiles`, `pfnTiledResourceBarrier`, `pfnResizeTilePool`) are stubs. | Requires **Turnip Sparse VMA + KMD Sparse GpuMmu** (Section 3.2 below). Note: Tiled Resources is optional for FL 11_1 (`TIER_NOT_SUPPORTED` is valid for FL 11_1, so FL 11_1 can ship *before* Sparse VMA!). |

### 3.2 Turnip Sparse VMA + KMD GpuMmu (`UpdateGpuVirtualAddress` / SMMU Zero-Page & PRR)

Enabling `VK_FEATURE_SPARSE_BINDING` and `VK_FEATURE_SPARSE_RESIDENCY_*` in Turnip (`tu_knl_epinephrine.cc`) unlocks **both** Vulkan/vkd3d-proton `CreateReservedResource` (D3D12 tiled resources) and D3D11.2 `D3D11_TILED_RESOURCES_TIER_1/2`.

#### 3.2.1 Current KMD GpuMmu Assets & Exact Gaps

Inspecting `src/epinephrine/wddm/adapter.inc`, `wddm/submission.inc`, `wddm/paging.inc`, and `epi_wddm.cxx`:

- **Already Built in `Epinephrine.sys`**:
  1. 3-level ARMv8 VMSAv8-64 4 KiB page tables (`36-bit` VA, `64 GiB` address space per process).
  2. `W->ZeroPage[PAGE_SIZE]` (page-aligned zeroed buffer, `W->ZeroPagePa`) allocated at `EpiWddmStart` (`wddm/lifecycle.inc:141`).
  3. `EpiPteToDesc` (`wddm/paging.inc:179-192`) **already translates `DXGK_PTE::Zero == 1`** to `W->ZeroPagePa | EPI_LPAE_VALID | EPI_LPAE_AP_RO`!
  4. `DXGK_OPERATION_UPDATE_PAGE_TABLE` (`wddm/submission.inc:261-288`) already supports both per-entry and `Flags.Repeat` fill (which VidMm uses for bulk zero-mapping a 64 KiB tile = 16 contiguous 4 KiB PTEs!).
  5. `DXGK_OPERATION_FLUSH_TLB` (`wddm/paging.inc:756`) already dispatches SMMU TLB invalidation via `EpiW2FlushTlb`!

- **Missing in `Epinephrine.sys` KMD**:
  1. **`DXGK_GPUMMUCAPS` Flags (`wddm/adapter.inc:176-188`)**:
     - Add `m->ZeroInPteSupported = 1;` (tells `dxgmms2` VidMm that `D3DDDI_UPDATEGPUVIRTUALADDRESS_OPERATION_MAP_PROTECT` with `Protection.Zero = 1` and `D3DKMTReserveGpuVirtualAddress` are valid!).
     - Add `m->ReadOnlyMemorySupported = 1;` (`EpiPteToDesc` already sets `EPI_LPAE_AP_RO` when `e.ReadOnly` is set!).
     - Add `m->DualPteSupported = 0;` (keep 4 KiB single-granule leaf tables for clean 64 KiB = 16×4 KiB tile mapping).
     - Note: Check `DXGK_DRIVERCAPS::MemoryManagementCaps.PagingNode` and `DXGK_GPUMMUCAPS::InvalidPteSupported` (`EpiPteToDesc` returns `0` for `!e.Valid`).
  2. **Write-Drop / PRR (Partially Resident Region) Behavior on Unmapped Sparse Tiles**:
     - **Critical Hardware Detail**: In `EpiPteToDesc`, a `Zero` PTE currently maps to `W->ZeroPagePa` with `EPI_LPAE_AP_RO` (read-only!).
     - If a shader **reads** an unmapped sparse tile, it reads `0` from `W->ZeroPagePa` — **good**.
     - If a shader **writes** to an unmapped sparse tile (which Vulkan `sparseResidencyNonResidentStrict` and D3D11/D3D12 Tiled Resources **require to be silently dropped without faulting!**), writing to an `AP_RO` page in ARM SMMUv2 triggers an **SMMU Permission Fault** (`CB0_FSR`), halting the GPU context!
     - **Two Solutions on Adreno 642L**:
       - **Solution 1 (Hardware PRR — Preferred, matches Linux `msm` / KGSL)**: Program the Adreno A6xx / SMMU PRR register with a dedicated scratch/PRR physical address (`W->ZeroPagePa`) so the GPU/SMMU intercepts accesses to that PA (returning 0 on read, dropping writes silently without hitting DDR or faulting) `[UNVERIFIED ON LIVE HW — exact SM7325 A635 SMMU/TBU PRR register offset & whether TZ locks SMMU PRR bit must be probed read-only on live hardware first]`.
       - **Solution 2 (Software-Safe Fallback for `sparseBinding` + Read-Only Zero Page + Separate Writable Scratch Sink)**: For `VK_FEATURE_SPARSE_BINDING` (Tier 0 — no unmapped access allowed by spec, only dynamic remapping of 64 KiB tiles!) **NO PRR IS NEEDED AT ALL!** For `sparseResidencyBuffer` / D3D11 Tiled Tier 1 where writes to null tiles must not fault: if PRR is TZ-locked on SM7325, map `Zero` PTEs to a writable scratch page? No—that would corrupt subsequent reads of `0`! Instead, only expose `sparseBinding = true` until PRR is verified on live HW, and expose `sparseResidency*` (`has_sparse_prr = true`) strictly after live HW PRR read-0 / write-drop validation passes!
  3. **64 KiB Tile Alignment & `UpdateGpuVirtualAddress` Batching**:
     - WDDM `D3DKMTReserveGpuVirtualAddress` reserves a contiguous VA range in the process's 36-bit GpuMmu VA space (`MinimumAddress = 0x100000000ULL` or `0`, `Size` multiple of 64 KiB).
     - `D3DKMTUpdateGpuVirtualAddress` submits an array of `D3DDDI_UPDATEGPUVIRTUALADDRESS_OPERATION` (`MAP`, `UNMAP`, `COPY`, `MAP_PROTECT` with `Protection.Zero = 1`) on `hPagingQueue`, returning a `FenceValue` on `hPagingFence`. `dxgmms2` automatically converts these into `DXGK_OPERATION_UPDATE_PAGE_TABLE` + `DXGK_OPERATION_FLUSH_TLB` paging buffers in `Epinephrine.sys`!
     - **Watch out**: Verify `EpiWddmBuildPagingBuffer` (`wddm/submission.inc:261`) handles large `UpdatePageTable` bursts (>64 KiB paging buffer → returns `STATUS_GRAPHICS_INSUFFICIENT_DMA_BUFFER` cleanly, which `EpiPagingNoSpace` already does!) and verify `W->PagingStore` slot count (`paging_store.inc`) does not overflow under rapid `vkQueueBindSparse` bursts!

#### 3.2.2 Concrete Turnip `tu_knl_epinephrine.cc` Sparse VMA Implementation

Replace the current stubs in `src/turnip/tu_knl_epinephrine.cc` (lines 847-853, 931-945, 1088-1096):

1. **`struct tu_sparse_vma` (extend in `tu_knl.h` under `#ifdef TU_HAS_EPINEPHRINE`)**:
   - Store `uint64_t iova; uint64_t size; bool mapped_zero;` inside `struct tu_sparse_vma`.
2. **`epi_sparse_vma_init(...)`**:
   - Round `size` up to 64 KiB (`align64(size, 65536)`), ensure `align >= 65536`.
   - Call `D3DKMTReserveGpuVirtualAddress`:
     ```cpp
     D3DDDI_RESERVEGPUVIRTUALADDRESS r = {};
     r.hPagingQueue = edev->hPagingQueue;
     r.BaseAddress = (flags & TU_SPARSE_VMA_REPLAYABLE) ? client_iova : 0;
     r.MinimumAddress = 0x100000000ull;
     r.MaximumAddress = (1ull << 36) - 65536ull;
     r.Size = alloc_size;
     r.ReservationType = (flags & TU_SPARSE_VMA_MAP_ZERO)
         ? D3DDDI_RESERVEGPUVIRTUALADDRESS_RESERVATION_TYPE_ZERO
         : D3DDDI_RESERVEGPUVIRTUALADDRESS_RESERVATION_TYPE_NOP;
     ```
   - Wait on `r.PagingFenceValue` (or track pending paging fence to wait before GPU submit).
   - Return `*out_iova = r.VirtualAddress`.
3. **`epi_sparse_vma_finish(...)`**:
   - Wait for `edev->render_fence_val` (or ensure no active GPU use), then call `D3DKMTFreeGpuVirtualAddress` (`hAdapter`, `BaseAddress = vma->iova`, `Size = vma->size`).
4. **`epi_submit_add_bind(...)` & `epi_queue_submit(...)`**:
   - Append `{ vma->iova + vma_offset, bo ? bo->gem_handle : 0, bo_offset, size, vma->mapped_zero }` into `struct epi_queue_submit` (`struct util_dynarray binds`).
   - In `epi_queue_submit`, when `binds` is non-empty:
     - Translate each bind entry into `D3DDDI_UPDATEGPUVIRTUALADDRESS_OPERATION`:
       - `bo != NULL`: `OperationType = D3DDDI_UPDATEGPUVIRTUALADDRESS_MAP`, `Map.BaseAddress = dst_va`, `Map.SizeInBytes = size`, `Map.hAllocation = bo->gem_handle`, `Map.AllocationOffsetInBytes = bo_offset`, `Map.AllocationSizeInBytes = size`, `Map.Protection.Write = 1`.
       - `bo == NULL && mapped_zero`: `OperationType = D3DDDI_UPDATEGPUVIRTUALADDRESS_MAP_PROTECT` with `MapProtect.Protection.Zero = 1`.
       - `bo == NULL && !mapped_zero`: `OperationType = D3DDDI_UPDATEGPUVIRTUALADDRESS_UNMAP`.
     - Wait on any GPU `waits` (`D3DKMTWaitForSynchronizationObjectFromGpu` on `hPagingQueue` or CPU wait if needed), call `D3DKMTUpdateGpuVirtualAddress(&u)` on `edev->hPagingQueue`, then synchronize `edev->hContext` to wait on `edev->hPagingFence >= u.FenceValue` (via `D3DKMTWaitForSynchronizationObjectFromGpu` on `hContext`, or `epi_wait_paging_fence` before signaling `vk_sync`!).
5. **Capability Gating (`tu_knl_epinephrine_load`)**:
   - **Stage B1**: Set `device->has_sparse = true;` and `device->has_set_iova = true;` (using `D3DDDI_RESERVEGPUVIRTUALADDRESS::BaseAddress` for capture/replay) and `device->va_start = 0x100000000ull; device->va_size = (1ull << 36) - 0x100000000ull;`. Keep `has_sparse_prr = false` until live HW PRR trap is verified.
   - **Stage B2** (after live HW PRR verification `[UNVERIFIED ON LIVE HW]`): Set `device->has_sparse_prr = true;` → enables `sparseResidencyBuffer`, `sparseResidencyAliased`, `shaderResourceResidency`. Note that `tu_device.cc:505` additionally gates `sparseResidencyImage2D` on `pdevice->info->props.ubwc_all_formats_compatible` (which is `false` on `a635`, A7xx-only in upstream Mesa because UBWC metadata tiles cannot alias across formats). Since `tu_image.cc:344` already disables UBWC on `VK_IMAGE_CREATE_SPARSE_RESIDENCY_BIT` images, linear/macrotiled non-UBWC 2D sparse residency on A635 can be evaluated behind a feature flag `[UNVERIFIED ON LIVE HW]`.
6. **D3D11.2 Tiled Resources in `epiumd_vk.dll` (Stage B3)**:
   - Implement `D3DWDDM1_3DDICAPS_D3D11_OPTIONS1` (`TiledResourcesTier = D3D11_1DDI_TILED_RESOURCES_TIER_1` once PRR + 2D sparse residency pass) and wire `pfnUpdateTileMappings`, `pfnCopyTileMappings`, `pfnCopyTiles`, `pfnUpdateTiles`, `pfnTiledResourceBarrier`, `pfnResizeTilePool` onto `vkQueueBindSparse` + `vkCmdCopyBufferToImage`/`vkCmdCopyImageToBuffer`.

---

## Section 4 — Milestone C: `W-7b-2` Deep Standby DRIPS (PoFx F1 + MDSS GDSC Power Collapse + Cold DSI/MDP/RM692E5 Re-Init)

### 4.1 Hardware & ACPI/PEP0 Ground Truth (SM7325 `spacewar`)

Verified directly from `woa-export/.../spacewar/Decompiled/DSDT.dsl` (`G0MD` lines 3566–4191, `GPU0` lines 14038–14133), `silicium/Mu-Silicium/Resources/DTBs/spacewar.dts`, `silicium/review-qcdx/refs/dtb_rm692e5_node.txt`, and `silicium/Device-Binaries/spacewar/RawFiles/Panel_rm692e5_fhd_plus_120hz_dsc_cmd.xml`:

#### 4.1.1 PEP0 (`\_SB.PEP0`) Display Component Contract (`G0MD` / `G4MD` / `G5MD`)
- `\_SB.GPU0` has `_DEP = { MMU0, MMU1(hidden), IMM0, IMM1, PEP0, PMIC, RPEN, SCM0 }`.
- `\_SB.PEP0` defines **3 components** for `\_SB.GPU0`, ALL display-only (zero GPU_CC clocks!):
  - **Component 0 (`G0MD`) — Primary DSI/MDP Display**:
    - `INIT_FSTATE = 0` (F0 = Active), `PRELOAD_FSTATE = 1` (F1 = Off / Collapsed).
    - **F0 (`EXIT` from F1 → F0)**:
      1. Bus Arbitrator: `ICBID_MASTER_APPSS_PROC → ICBID_SLAVE_DISPLAY_CFG` (`0x047868C0`), `ICBID_MASTER_MDP0 → ICBID_SLAVE_EBI1` / `MNOC_HF_MEM_NOC`.
      2. GCC/DISP_CC Root & GDSC: `gcc_disp_xo_clk`, `gcc_disp_ahb_clk`, `disp_cc_xo_clk`, `dsi_phy_refgen_en`, **`disp_cc_mdss_core_gdsc`** (GDSC ON!).
      3. Display Branch Clocks: `gcc_disp_hf_axi_clk`, `disp_cc_mdss_rscc_ahb_clk`, `disp_cc_mdss_rscc_vsync_clk`, `disp_cc_mdss_ahb_clk`, `disp_cc_mdss_vsync_clk`, `disp_cc_mdss_mdp_clk`, `disp_cc_mdss_pclk0_clk`, `disp_cc_mdss_esc0_clk`, `disp_cc_mdss_byte0_clk`, `disp_cc_mdss_byte0_intf_clk`.
      4. PMIC Regulator Votes (`PMICVREGVOTE`):
         - `PPP_RESOURCE_ID_LDO6_B` = `1.20 V` (`0x124F80` µV) → `pm7325_l6` = DSI0 `vdda-1p2` (`spacewar.dts:2359`).
         - `PPP_RESOURCE_ID_LDO10_C` = `0.88 V` (`0xD6D80` µV) → `pm8350c_l10` = DSI0 PHY `vdda-0p9` (`spacewar.dts:2905`).
         - `PPP_RESOURCE_ID_LDO8_C` = `1.80 V` (`0x1B7740` µV).
         - `PPP_RESOURCE_ID_LDO12_C` = `1.80 V` (`0x1B7740` µV) → `pm8350c_l12` = RM692E5 `vddio` (`spacewar.dts:2964`).
    - **CRITICAL `spacewar` DELTA**: Look at `spacewar.dts:26273-26293` (`dsi_panel_pwr_supply_rm692e5`, phandle `0x5ad`) + `spacewar.dts:2982-2990`:
      - RM692E5 uses **`vddio` = `pm8350c_l12` (1.8 V, IN `G0MD`!)** AND **`vdd` = `pm8350c_l13` (`3.0 V` / `0x2dc6c0` µV, phandle `0x30b` — NOT in `G0MD`!)**.
      - `pm8350c_l13` (3.0 V panel `VCI`/`VDD`) is powered at boot by UEFI/ABL and has no `G0MD` vote in the A52s-derived DSDT! Thus on F1 entry, `pm8350c_l12` (`vddio` 1.8 V) **will** be unvoted by PEP0 while `pm8350c_l13` (`vdd` 3.0 V) may stay ON (or drop if no other voter holds it — **must verify whether `LDO12_C` dropping with `LDO13_C` still high causes RM692E5 leakage/latch-up, or add `PPP_RESOURCE_ID_LDO13_C` to `G0MD` in DSDT!** `[UNVERIFIED ON LIVE HW]`).
  - **Component 4 (`G4MD`)**: eDP clocks (`disp_cc_mdss_edp_*`) — unused on `spacewar`, keep idle in F1!
  - **Component 5 (`G5MD`)**: DP clocks (`disp_cc_mdss_dp_*`) + USB-C DP LDOs — unused on `spacewar`, keep idle in F1!

#### 4.1.2 RM692E5 Panel Hardware & Exact DCS Sequences
- **Reset GPIO**: TLMM **GPIO 44 (`0x2C`)** — present in **both** `spacewar.dts` (`qcom,platform-reset-gpio = <0x3c 0x2c 0x00>`) AND `GPU0._CRS` (`DSDT.dsl:14122-14127`: `GpioIo(Exclusive, PullUp, ..., "\\_SB.GIO0", { 0x002C })`)!
  - Reset pulse sequence (`dtb_rm692e5_node.txt:25`): `qcom,mdss-dsi-reset-sequence = <1 10, 0 1, 1 32>` (HIGH 10 ms → LOW 1 ms → HIGH 32 ms; PCFG `<DisplayResetInfo>0 2000 2000 32000 0</DisplayResetInfo>` = 2 ms / 2 ms / 32 ms).
- **TE GPIO**: TLMM **GPIO 80 (`0x50`)** (`qcom,platform-te-gpio = <0x3c 0x50 0x00>`), muxed to `mdp_vsync_p` (INTF1 external TE).
- **MDSS / DSI / DISP_CC Physical Map**:
  - `MDP_REGS`: `0x0AE00000` (len `0x200000`), containing:
    - `MDP_TOP`: `+0x00000`, `VIG0`: `+0x05000`, `LM0`: `+0x45000`, `DSPP0`: `+0x55000`, `PINGPONG0`: `+0x71000`, `DSC0`: `+0x80000`, `CTL0`: `+0x16000`, `INTF1`: `+0x36000` (verify exact DPU 7.2 offsets against `mdss_full_android.txt` & UEFI snapshot before writing!).
    - `DSI0_CTRL`: `+0x94000` (`0x0AE94000`, len `0x400`, HW v2.5 / 6G layout).
    - `DSI0_PHY`: `+0x94400` (`0x0AE94400`, len `0x800`, PHY v4.1).
    - `DSI0_PLL`: `+0x94900` (`0x0AE94900`, len `0x27C`, 5 nm DSI PLL).
    - `DSI0_DYN_REFRESH`: `+0x94200` (`0x0AE94200`, len `0x100`).
  - `DISP_CC`: `0x0AF00000` (len `0x20000`), `disp_cc_mdss_core_gdsc` (`gdscr`) at `0x0AF01004` (`spacewar.dts:18530`: `reg = <... 0xaf01004 0x08>`, `reg-names = "... gdsc_base"`!).
  - `REFGEN`: `0x088E7000` (len `0x84`, `refgen-regulator`).
  - **Apps SMMU (`0x15000000`) CB4**: Verified by W-4b-0 (`epi_w4b.hxx:4`): `SMR[4] = 0x84020900` → `CB4 SCTLR = 0xE0` (`M=0` bypass) — check whether Apps SMMU CB4 survives MDSS GDSC collapse (Apps SMMU is in `MMU0` / MNOC, NOT inside MDSS GDSC, so CB4 stays intact `[UNVERIFIED ON LIVE HW]`).

### 4.2 Why `W-7b-1` Blocks DRIPS and How PoFx Registration Works in WDDM 2.2

In Windows 11 Modern Standby (S0ix / DRIPS), `qcpep7325` refuses to allow `CX_RET` / `AOSS Sleep` (DRIPS) unless **every** PEP-managed device component enters its deepest idle F-state (F1) or D3!
Today in `Epinephrine.sys`:
- `DXGKQAITYPE_NUMPOWERCOMPONENTS` returns `0` (`wddm/adapter.inc:171`), so `dxgkrnl` never registers any PoFx components for `\_SB.GPU0` with `PoFx` / `qcpep7325`.
- Because `\_SB.PEP0` has `INIT_FSTATE = 0` for `G0MD` (Component 0), `qcpep7325` treats `G0MD` as permanently **active in F0**, keeping `disp_cc_mdss_core_gdsc`, `disp_cc_mdss_*` clocks, `ICBID_MASTER_MDP0 → EBI1` vote, and `LDO6_B`/`LDO10_C`/`LDO8_C`/`LDO12_C` permanently ON even when the OLED is dark in `W-7b-1`!

#### Exact WDDM 2.2 PoFx Registration Architecture (Required for `W-7b-2`)
1. **Expose 1 Active Display Component (or 6 sparse indices matching PEP0 indices 0, 4, 5!)**:
   - **CRITICAL PEP0 INDEX MATCHING RULE**: In `\_SB.PEP0`, `G0MD` is `"COMPONENT", 0`, `G4MD` is `"COMPONENT", 4`, `G5MD` is `"COMPONENT", 5`!
   - Verify on live HW (`[UNVERIFIED ON LIVE HW]`) whether `qcpep7325` requires `DXGKQAITYPE_NUMPOWERCOMPONENTS = 6` (indices `0..5`, with `1..3` as dummy/no-op engines or GPU/memory components and `4, 5` permanently idle in F1) OR accepts `NUMPOWERCOMPONENTS = 1` (component 0 = `G0MD`, leaving 4/5 unreferenced). Note: Look at `G0_GPU_SURVEY.md:44` — stock `qcdxkm7325` uses `G0MD` = component `0`, `G4MD` = component `4`, `G5MD` = component `5`, which implies `NumPowerComponents >= 6` (with components 1,2,3 being GPU engine/memory/3D components that have no PEP0 clock entries and are always idle or software-only)!
   - Implement `DXGKQAITYPE_POWERCOMPONENTINFO` (`wddm/adapter.inc`):
     - Component `0`: `ComponentType = DXGK_POWER_COMPONENT_MONITOR_REFRESH` (or `DXGK_POWER_COMPONENT_OTHER` / `DXGK_POWER_COMPONENT_DISPLAY`, matching `qcdxkm7325` — **note**: `DXGK_POWER_COMPONENT_OTHER` lets KMD drive active/idle explicitly via `DxgkCbSetPowerComponentActive(0)` / `DxgkCbSetPowerComponentIdle(0)` without `dxgkrnl` unexpectedly idling it during VSync!).
     - `FStateCount = 2` (`F0`: transition latency 0, residency 0; `F1`: transition latency ~150 ms, residency ~500 ms).
     - `Flags.DriverCompletesFStateTransition = 0` (synchronous F-state transitions inside `DxgkDdiSetPowerComponentFState` at `PASSIVE_LEVEL`, or async via `DxgkCbCompleteFStateTransition` if lengthy DCS waits are offloaded to a worker!).
   - **Boot-Time Safety Gate (`EpiDeepStandby` DWORD, default `0` → opt-in `1` → persistent `2` with 2-strike rollback!)**:
     - Never enable GDSC collapse without a persistent-strike fail-safe identical to `EpiDsiBoost` (`epi_dsi_boost.inc:289-325`)! If `D0` cold re-init fails or hangs on wake, auto-clear `EpiDeepStandby = 0` on next boot.

### 4.3 Exact Golden Snapshot Strategy (Eliminating Guesswork in Cold MDP/DPU/DSC Re-Init!)

Instead of hand-coding 200+ undocumented DPU 7.2 / DSC 1.1 / DSI PHY v4.1 magic registers from scratch and risking a black screen or DSC slice corruption (remember the Nov 2026 `qcdxkm` DSC framing saga!), **capture the live, known-good UEFI/boosted register snapshot once during `StartDevice` (while the display is already cleanly running at 687 Mbps/lane)!**:

1. **At `StartDevice` (after `EpiDsiBoostLocked` completes at 687 Mbps/lane, before first flip)**:
   - Snapshot read-only into non-paged `EPI_MDSS_SNAPSHOT`:
     - **DSI0 PHY v4.1 (`0xAE94400`, size `0x500`)**: Lane config (`0x0A0..`), strength ctrl, regulator settings (`VREG_CTRL*`), `CLK_CFG0/1`, `TIMING_CTRL_0..13` (687 Mbps table), `CMN_CTRL_0/3`, `RBUF_CTRL`.
     - **DSI0 5 nm PLL (`0xAE94900`, size `0x27C`)**: `DEC_START`, `FRAC_START_{LOW,MID,HIGH}`, `OUTDIV` (`0`), `SSC_*`, `KVCO`, `CP_CTRL`, `PLL_LOCKDET`, `CMODE`, `CLOCK_INVERTERS`, `SYSCLK_EN_SEL`.
     - **DSI0 Controller (`0xAE94000`, size `0x400`)**: `DSI_CTRL` (`0x1F5`), `STREAM0_CTRL` (`0x04390039`), `STREAM0_TOTAL` (`0x096000B4`), `TRIG_CTRL`, `CLK_CTRL` (`0x23F`), `EOT_PACKET_CTRL`, `COMMAND_MODE_MDP_CTRL`, `COMMAND_COMPRESSION_MODE_CTRL` / `CTRL2`, `LANE_SWAP_CTRL`, `TIMING_HS/LP`.
     - **MDP / DPU 7.2 Pipeline (`0xAE00000`)**:
       - `MDP_TOP` (`+0x00000..0x200`): `CLK_CTRL*`, `HW_INTR_EN`.
       - `VIG0` (`+0x05000..0x200`): `SRC_SIZE`, `SRC_XY`, `OUT_SIZE`, `OUT_XY`, `SRC_FORMAT`, `SRC_UNPACK`, `SRC_OP_MODE`, `YSTRIDE0`, `SRC0_ADDR` (always restored to current active primary or `0xE1000000`), `QOS_LUT*`.
       - `LM0` (`+0x45000..0x100`): `OP_MODE`, `OUT_SIZE`, `BORDER_COLOR`, `BLEND0_OP`, `BLEND0_CONST_ALPHA`.
       - `PINGPONG0` (`+0x71000..0x100`): `TEAR_CHECK`, `DSC_MODE`, `DITHER`, `DCE_DATA_OUT_SWAP`.
       - `DSC0` (`+0x80000..0x100`): `DSC_COMMON_MODE`, `DSC_ENC` (`slice_w=540`, `slice_h=20`, `bpp=8`, `bpc=10`, `block_pred=1`), `DSC_PICTURE_SIZE`, `DSC_SLICE_SIZE`, `DSC_RC_*`, `DSC_RANGE_*` (all 15 RC tables — bit-exact copy of UEFI's proven DSC config!).
       - `CTL0` (`+0x16000..0x120`): `LAYER0`, `TOP`, `FETCH_PIPE_ACTIVE`, `DSC_ACTIVE`, `INTF_ACTIVE`, `MERGE_3D_ACTIVE`.
       - `INTF1` (`+0x36000..0x300`): `TE_CONFIG`, `TE_VSYNC_INIT_VAL`, `TE_START_POS`, `TE_WR_PTR`, `AUTOREFRESH`, `PANEL_FORMAT`, `INTF_INTR_EN`.
     - **DISP_CC (`0xAF00000`)**: `PLL0` / `MDP_CFG` / `BYTE0_CFG` / `PCLK0_CFG` / `ESC0_CFG` (for readback verification after PEP0 F0 restore!).
   - **Key Insight**: Because UEFI already boots the exact RM692E5 1080×2400 DSC 1.1 pipeline on this hardware, replaying the exact captured register state (in the proper hardware enable order: clocks/PLL → PHY → DSI LP11 → panel reset + DCS init → MDP/DSC/VIG0/CTL0/INTF1 → `CTL0_FLUSH` → autorefresh/TE) eliminates 100% of DSC/MDP register-calculation bugs!

### 4.4 Exact Teardown Sequence (Active F0 → Deep Standby F1 / MDSS GDSC Collapse)

Triggered when **both** Monitor enters D3 (`SetPowerState(MON0, D3)`) and Adapter enters D3 (or idle timer expires after Monitor D3):

| Step | Action | Hardware Target & Wait | Safety / Invariant |
|---|---|---|---|
| **T1** | **Quiesce GPU & WDDM Worker** | `EpiSuspendLiveGpu(W)` (`wddm/reset.inc:189`) | Stops GMU/GX (`cause=2`), drains W-3 fences, parks worker in `EpiSuspended`. |
| **T2** | **Disarm VSync ISR & W-4b Flip** | `EpiVsyncPowerDown(&m_Vsync)` + wait `W->ScanLock` + `EpiW4bRestoreBootFb(W, fbVa, 2)` | Guarantees zero MMIO accesses to `INTF1`/`VIG0`/`CTL0` from ISR, timer, or DPC! Also cancel `ExTimer` (`EpiVsyncTimer`) so timer never polls `INTF1` while GDSC is OFF (reading unclocked MDSS causes SError / Bus Hang!). |
| **T3** | **Send Panel Off DCS** | Under `m_Dsi.Lock`: `FE 00` → `0x28 DISPLAY_OFF` (20 ms) → `0x10 SLEEP_IN` (120 ms). | Same proven `W-7b-1` sequence (`epi_dsi.cxx:355-363`). Panel OLED is at 0 nit and in Sleep In. |
| **T4** | **Quiesce MDP/INTF1 & DSI0** | Clear `INTF_TE_CONFIG` bit 20 (`INTF_TE_EXTERNAL`), clear `INTF_AUTOREFRESH` bit 31, wait `EpiDsiLinkIdle` (≤60 ms, `DSI_STATUS0_ANY_BUSY==0` & `DSI_LANES_STOPPED==0x1F`). | Ensures no in-flight MDP fetch or HS burst when clocks stop. |
| **T5** | **Disable DSI0 Controller & PHY/PLL** | `DSI_CTRL &= ~DSI_CTRL_MODES`; `DSI_PHY_CLK_CFG1 &= ~DSI_PHY_CLKS_ON`; `DSI_PHY_PLL_CNTRL = 0`; `DSI_PHY_RBUF_CTRL = 0`; `DSI_PHY_CTRL0 = 0` (power down PHY analog). | Prevents glitches on DSI lanes before GDSC collapses. |
| **T6** | **Assert Panel Reset LOW** | Drive TLMM **GPIO 44 (`0x2C`) = LOW** (via `IOCTL_GPIO_WRITE_PINS` on `\_SB.GIO0` connection ID from `_CRS`, or TLMM MMIO fallback). Wait 2 ms. | Prevents back-powering RM692E5 when `LDO12_C` (`vddio`) turns off in T7! |
| **T7** | **Transition PoFx Component 0 → F1** | Call `DxgkCbSetPowerComponentIdle(hDevice, 0)` (after marking `m_MdssPowered = FALSE` under lock!). `dxgkrnl` invokes `DxgkDdiSetPowerComponentFState(0, 1)`. | `qcpep7325` executes `G0MD` F1 `ENTER`: gates `disp_cc_mdss_*` clocks, collapses **`disp_cc_mdss_core_gdsc`**, drops `MDP0→EBI1` bus vote, and drops `LDO6_B`/`LDO10_C`/`LDO8_C`/`LDO12_C`. **SoC can now enter DRIPS!** `[UNVERIFIED ON LIVE HW]` |

> **CRITICAL ANTI-CRASH INVARIANT**: While `m_MdssPowered == FALSE` (between T7 and R3 below), **EVERY** code path that could touch `MDP_REGS`, `DSI0`, `INTF1`, `VIG0`, `CTL0`, or `DISP_CC` (`InterruptRoutine`, `EpiVsyncIsr`, `EpiVsyncTimer`, `EpiDsiSendBrightness`, `EpiDsiSetRefreshRate`, `EpiW4bService`, `GetScanLine`) **MUST** check an atomic `m_MdssPowered` flag (synchronized with ISR via `DxgkCbSynchronizeExecution` before T7!) and immediately return without touching hardware MMIO! Any MMIO read to `0x0AE00000..0x0AEFFFFF` with `disp_cc_mdss_core_gdsc` OFF triggers an unrecoverable **SError / synchronous external abort (`BugCheck 0x124`)**!

### 4.5 Exact Cold Re-Init Sequence (Deep Standby F1 → Active F0, Zero DWM Black-Screen / TDR)

Triggered on wake (`SetPowerState(ADAPTER, D0)` and/or `SetPowerState(MON0, D0)`):

| Step | Action | Hardware Target & Wait | Zero-TDR / Zero-Black-Screen Guarantee |
|---|---|---|---|
| **R1** | **Activate PoFx Component 0 → F0** | Call `DxgkCbSetPowerComponentActive(hDevice, 0)` → `qcpep7325` runs `G0MD` F0 `EXIT`. | Turns ON `LDO6_B` (1.2V), `LDO10_C` (0.88V), `LDO8_C` (1.8V), `LDO12_C` (1.8V `vddio`), `dsi_phy_refgen_en`, **`disp_cc_mdss_core_gdsc`**, `disp_cc_mdss_*` clocks, and `MDP0→EBI1` ICB vote. Poll `DISPCC_MDSS_CORE_GDSCR` (`0x0AF01004` bit 31 `PWR_ON == 1`) ≤ 5 ms! `[UNVERIFIED ON LIVE HW]` |
| **R2** | **Verify `DISP_CC` Clocks & Re-Program DSI0 5 nm PLL + PHY v4.1** | Verify `DISPCC_PLL0_MODE` bit 31 locked & `MDP_CLK >= 380 MHz`. Replay captured `DSI0_PHY` (regulator, lane config, strength, 687 Mbps `TIMING_CTRL_0..13`), `DSI0_PLL` (`DEC`, `FRAC`, `OUTDIV=0`), set `DSI_PHY_PLL_CNTRL = 1`, poll `DSI_PLL_STATUS & 1` (≥400 µs, timeout 5 ms), enable `DSI_PHY_CLK_CFG1 |= 0x20`, toggle `DSI_PHY_RBUF_CTRL` `0→1`. | Identical register sequence already proven live in `epi_dsi_boost.inc:91-126` (`EpiDsiSwitchPll`)! Ensure `DISP_CC` `BYTE0_CFG` & `PCLK0_CFG` muxes select `DSI0_PHY_PLL_OUT_BYTECLK` / `DSICLK` (`R2` must verify these RCGs survived or re-select them!). `[UNVERIFIED ON LIVE HW]` |
| **R3** | **Bring DSI0 Controller into LP11 Command Mode** | Replay captured `DSI0_CTRL` config (`CLK_CTRL=0x23F`, `STREAM0_CTRL=0x04390039`, `STREAM0_TOTAL=0x096000B4`, `TRIG_CTRL=0x04`, `COMMAND_COMPRESSION_MODE_CTRL/2`), `EpiDsiSoftReset`, enable `DSI_CTRL = 0x1F5` (`EN | CMD_MODE_EN | 4 lanes | CLK_EN`). Verify `DSI_LANE_STATUS & 0x1F == 0x1F` (all lanes in LP11 stop state!). | Matches `qcom,mdss-dsi-lp11-init` (`dtb_rm692e5_node.txt:24`). |
| **R4** | **RM692E5 Hardware Reset (GPIO 44)** | Drive TLMM **GPIO 44**: HIGH (10 ms) → LOW (2 ms) → HIGH (32 ms). | Exact `qcom,mdss-dsi-reset-sequence = <1 10, 0 1, 1 32>`. |
| **R5** | **Send Full RM692E5 `<DSIInitSequence>` (LP Mode)** | Replay all **94 DCS commands** from `Panel_rm692e5_fhd_plus_120hz_dsc_cmd.xml` (lines 67–168) in LP mode (`DSI_CMD_MODE_DMA_CTRL` LP bit set, chunked cleanly through `pDsi->Buf` 4 KiB DMA buffer): Page `FE 40` (`BD <00|06|07>` for saved `ActiveRefreshHz` 60/90/120 Hz!) → Page `FE D2` (full 80-register DSC 1.1 PPS parameters `50..AA`, `A0=80`) → `FE A1` (`CD 6B`, `CE BB`) → `FE D1` (`B4 01`) → `FE 38` (`17 0F`, `18 0F`) → `FE 00` (`FA 01`, `C2 08`, `35 00` TE ON, `51 <saved_level>` brightness) → `05 11` (`SLEEP_OUT`) → wait **60 ms** → `05 29` (`DISPLAY_ON`) → wait **20 ms**. | Restores exact DSC decoder state, TE signal, refresh rate, and cached brightness on the panel! |
| **R6** | **Restore MDP / DPU 7.2 Pipeline (`VIG0` → `LM0` → `PINGPONG0` → `DSC0` → `CTL0` → `INTF1`)** | Replay captured `MDP_TOP`, `VIG0` (`SRC0_ADDR = 0xE1000000`), `LM0`, `PINGPONG0`, `DSC0` (all RC tables + `DSC_COMMON_MODE`), `CTL0` (`LAYER0`, `TOP`, `FETCH_PIPE_ACTIVE`, `DSC_ACTIVE`, `INTF_ACTIVE`), `INTF1` (with `TE_CONFIG` updated for `ActiveRefreshHz`, `AUTOREFRESH=0x80000001`). Issue `CTL0_FLUSH` (all active bits: `VIG0 | LM0 | PINGPONG0 | DSC0 | INTF1`). | Wait for `EpiDsiWatchFrames(..., 2, 100)` to confirm ≥2 live frames scanning out before marking `m_MdssPowered = TRUE`! |
| **R7** | **Re-Arm VSync, W-4b Flip & Warm-Resume GPU** | Mark `m_MdssPowered = TRUE` (synchronized with ISR), re-verify `EpiW4bCheckHwPrecond == 0` → `W->W4b.Disabled = FALSE`, re-arm `EpiVsyncControl(TRUE)`, call `EpiResumeLiveGpu(W, &warmSt)` (W-7a offscreen warm restart, ~1.7 s), trigger `EpiWddmRescan(W)`. | **Zero DWM Black-Screen / Zero TDR**: Because DWM already sees valid `CrtcVsync` ticks immediately after R7 and `EpiWddmRescan` repaints the last committed primary to `VIG0`, DWM resumes seamlessly with no `0x116` TDR or `0x8898008D` exit! |

> **Important Timeout Budget Note**: Steps R1–R6 take ~150 ms total (well inside Windows' 2 s `SetPowerState` / PoFx F0 budget). Step R7 (`EpiResumeLiveGpu`) takes ~1.7 s; run `EpiResumeLiveGpu` strictly **after** R6 brings pixels back so the user sees instant screen wake (~150–200 ms) while GPU warm-restart finishes cleanly!

### 4.6 Shared Minimal DCS Command Escape for FOD Global HBM (`0x51 0x0F 0xFE`)

From our sibling specification (`FINGERPRINT_UDFPS_QSEE_RESEARCH.md` §§1.3 & Stage 2), Nothing Phone (1)'s optical UDFPS does **not** need proprietary Visionox LHBM sequences — it uses **standard MIPI DCS `0x51 = 0x0FFE` (Global HBM, ~1018 nits)** while `SpacewarFodOverlay.exe` renders a dimmed fullscreen + pure `#FFFFFF` circle at `(540, 2170, r=94)`.

`Epinephrine.sys` (`epi_dsi.cxx` + `wddm/control.inc`) can support this cleanly in **~35 lines of code** by adding **Op `3`** to the existing `EPI_ESCAPE` struct (`epi_wddm.hxx:116`, currently `1=CONTEXT_STATUS`, `2=WARM_RESTART`):
- **ABI Extension (`EPI_ESCAPE_PANEL_HBM = 3`, Admin / SYSTEM `SE_LOAD_DRIVER_PRIVILEGE` gated)**:
  - Input: `Magic = EPI_ESCAPE_MAGIC`, `Op = 3`, `Dropped = 1` (enable FOD HBM) or `0` (restore user brightness).
  - KMD Action (under `m_Dsi.Lock`, guarded by `m_MdssPowered && !m_Dsi.PanelOff`):
    - **Enable (`1`)**: Save `m_Dsi.SavedUserLevel = m_Dsi.Level`, set `m_Dsi.HbmActive = TRUE`, call `EpiDsiUserPageLocked` + `EpiDsiSendBrightnessLocked(&m_Dsi, 0x0FFE)`. While `HbmActive == TRUE`, Windows slider updates via `EpiDsiSendBrightness` update `SavedUserLevel` in memory without overriding `0x0FFE`!
    - **Disable (`0`)**: Clear `m_Dsi.HbmActive = FALSE`, immediately replay `EpiDsiSendBrightnessLocked(&m_Dsi, m_Dsi.SavedUserLevel)`.
    - **Fail-Safe**: On `SetPowerState(D3)` or `StopDevice` or a 10-second kernel safety watchdog timer, automatically drop `HbmActive` and restore `SavedUserLevel` so a crashed FOD overlay can never burn in the OLED at 1018 nits!
- Because `EpiDsiSendBrightnessLocked` already encodes `39 C0 51 <hi> <lo>` over DSI0 CMD DMA (`epi_dsi.cxx:299`), **zero new DSI packet code is required** — and it shares `m_Dsi.Lock` cleanly with `W-7b-2` power collapse and 60/90/120 Hz refresh switching!

---

## Section 5 — Milestone D: Phase 5 (`M5`) Native WDDM D3D12 UMD (`epiumd12_vk.dll` / `OpenAdapter12` + `dxil-spirv`)

### 5.1 Architectural Choice: Native WDDM D3D12 UMD vs `vkd3d-proton` Drop-In

While Milestone A (`vkd3d-proton` drop-in) brings up D3D12 quickly for individual apps/games, Windows 11 OS components (DirectML, WebGPU/Dawn, WinUI 3 / Media Foundation D3D12, UWP/Store games, D3D11on12, DXGI adapter enumeration) always load the **inbox `C:\Windows\System32\d3d12.dll` + `d3d12core.dll`**, which queries `dxgkrnl` for the adapter's registered **WDDM D3D12 User-Mode Display Driver** (`OpenAdapter12`).

Building **`epiumd12_vk.dll`** (modeled directly on the proven `epiumd_vk.dll` architecture in `src/epinephrine/umd_vk/`, reusing Mesa Turnip `vulkan_freedreno.dll` + `VkImportEpinephrineGpuVaInfoEPI` + `dxil-spirv` static lib) delivers **OS-wide native D3D12 on Adreno 642L with zero per-app DLL drop-ins**.

### 5.2 INF Registration & Adapter Handshake (`OpenAdapter12`)

1. **INF `UserModeDriverName` Slot 3 (`Epinephrine.inf`)**:
   - In WDDM `REG_MULTI_SZ UserModeDriverName`, `dxgkrnl` indexes by `KMTUMDVERSION`:
     - Index `0`: D3D9 (`epiumd.dll` — unused / returns `E_FAIL`)
     - Index `1`: D3D10 / 10.1 (`epiumd.dll`)
     - Index `2`: D3D11 (`epiumd.dll` → routes to `epiumd_vk.dll` / WARP)
     - **Index `3`: D3D12** → point directly to `%13%\epiumd12.dll` (thin router mirroring `epiumd.dll` with `ForceWarp` / GPU-probe gate + `epiumd12_vk.dll`, or export `OpenAdapter12` from `epiumd.dll` delegating to `epiumd12_vk.dll`!).
     ```ini
     [Epinephrine_Inst.AddReg]
     HKR,,UserModeDriverName,%REG_MULTI_SZ%,%13%\epiumd.dll,%13%\epiumd.dll,%13%\epiumd.dll,%13%\epiumd12.dll
     ```
   - **Critical Safety Rule**: Just like `epiumd.dll` / `epiumd_vk.dll`, `OpenAdapter12` MUST run `EpiVkGpuUsable()` (or read `umd.cfg` `D3d12Apps` / `ForceWarp`) and return `E_FAIL` if the GPU is not ready, so `d3d12core.dll` cleanly falls back to Microsoft WARP D3D12 (`d3d10warp.dll`) instead of crashing OS apps!
2. **DDI Version Target**:
   - Because `Epinephrine.sys` reports **WDDM 2.2** (`DXGK_WDDMVERSION_2_2`), `epiumd12_vk.dll` targets **`D3D12DDI_SUPPORTED_0022`** (WDDM 2.2 / `D3D12DDI_INTERFACE_VERSION_0022`, RS2/1703 baseline, supported by all Windows 11 22H2–24H2 `d3d12core.dll` runtimes) and can optionally advertise up to `0050`/`0073` later as KMD advances to WDDM 2.4+ (if needed for Enhanced Barriers / Render Passes).
   - **Exported Entry Point (`epiumd12_vk.def`)**:
     ```cpp
     extern "C" HRESULT APIENTRY OpenAdapter12(D3D12DDIARG_OPENADAPTER* pOpenAdapter);
     ```
     - Validates `pOpenAdapter->pAdapterCallbacks->pfnQueryAdapterInfoCb` returns `EPI_UMD_ADAPTER_MAGIC` (`'EPUM'`).
     - Populates `*pOpenAdapter->pAdapterFuncs` (`D3D12DDI_ADAPTERFUNCS`):
       - `pfnCalcPrivateDeviceSize`
       - `pfnCreateDevice`
       - `pfnCloseAdapter`
       - `pfnGetSupportedVersions` (returns `D3D12DDI_SUPPORTED_0022` / `0020`)
       - `pfnGetCaps` (answers `D3D12DDICAPS_TYPE_D3D12_OPTIONS`, `ARCHITECTURE_INFO` (`TileBasedRenderer=TRUE`, `UMA=TRUE`, `CacheCoherentUMA=FALSE`), `GPUVA_CAPS` (`MaxGPUVirtualAddressBitsPerResource=36`, `MaxGPUVirtualAddressBitsPerProcess=36`), `SHADER` (`D3D12DDI_SHADER_MODEL_6_0`..`6_5`), `MEMORY_ARCHITECTURE`, `D3D12_HARDWARE_SCHEDULING_CAPS`, `TEXTURE_LAYOUT_SETS` / `TEXTURE_LAYOUT`, `3DPIPELINESUPPORT` = FL `11_0`/`11_1`/`12_0`!)
       - `pfnGetOptionalDdiTables` (returns `0` initially; later exposes `D3D12DDI_TABLE_TYPE_0022_DEVICE_FUNCS` / `COMMAND_LIST_FUNCS` extensions)
       - `pfnFillDdiTable` (populates `D3D12DDI_DEVICE_FUNCS_CORE_0022`, `D3D12DDI_COMMAND_LIST_FUNCS_3D_0022`, `D3D12DDI_COMMAND_QUEUE_FUNCS_CORE_0022`, `DXGI1_4_DDI_BASE_FUNCTIONS`)

### 5.3 Core `D3D12DDI` Table Mapping onto Mesa Turnip Vulkan 1.3

| D3D12DDI Table | Key DDI Callbacks | Clean Vulkan 1.3 / Turnip Mapping |
|---|---|---|
| **`D3D12DDI_DEVICE_FUNCS_CORE`** | `CreateHeapAndResource`, `OpenResource`, `DestroyHeapAndResource`, `CreateCommittedResource` (combined in DDI!), `GetImplicitHeapAllocationInfo`, `MakeResident`, `Evict`, `CreateDescriptorHeap`, `CreateShaderResourceView`, `CreateUnorderedAccessView`, `CreateRenderTargetView`, `CreateDepthStencilView`, `CreateConstantBufferView`, `CreateSampler`, `CopyDescriptorsSimple`, `CreateRootSignature`, `CreatePipelineState`, `CreateCommandAllocator`, `CreateCommandList`, `CreateCommandQueue`, `CreateFence`, `CheckFormatSupport` | - **Resources & Heaps**: Non-shared heaps back onto Turnip `VkDeviceMemory` (`D3DKMTCreateAllocation2` Aperture WC); Primary/Present/Shared resources allocate via `pKTCallbacks->pfnAllocateCb` (`EPI_ALLOC_PRIMARY` / `EPI_ALLOC_SHARED` + `EPI_SURFACE_TRAILER`) and zero-copy import via `VkImportEpinephrineGpuVaInfoEPI` (exact same proven pattern as `epiumd_vk_res.inc`!).<br>- **Descriptor Heaps**: Leverage Turnip's **`VK_EXT_descriptor_buffer`** (`tu_device.cc:335`) OR a single giant `VK_EXT_descriptor_indexing` `UPDATE_AFTER_BIND` set (`16,777,216` slots!) so CPU descriptor handles map `O(1)` directly into descriptor buffer/set offsets!<br>- **Fences**: Map `D3D12DDI_HFENCE` directly to WDDM `D3DDDI_MONITORED_FENCE` (`pKTCallbacks->pfnCreateSynchronizationObject2Cb`) + `vk_sync_timeline`!<br>- **Pipeline Cache**: Reuse `epiumd_vk_cache.h` persistent disk `VkPipelineCache`! |
| **`D3D12DDI_COMMAND_LIST_FUNCS_3D`** | `ResetCommandList`, `CloseCommandList`, `ResourceBarrier`, `ClearRenderTargetView`, `ClearDepthStencilView`, `OMSetRenderTargets`, `RSSetViewports`, `RSSetScissorRects`, `IASetVertexBuffers`, `IASetIndexBuffer`, `IASetPrimitiveTopology`, `SetPipelineState`, `SetGraphicsRootSignature`, `SetComputeRootSignature`, `SetDescriptorHeaps`, `SetGraphicsRootDescriptorTable`, `SetGraphicsRoot32BitConstants`, `SetGraphicsRootConstantBufferView`, `DrawInstanced`, `DrawIndexedInstanced`, `Dispatch`, `ExecuteIndirect`, `CopyBufferRegion`, `CopyTextureRegion`, `CopyResource`, `ResolveSubresource` | - `CreateCommandAllocator` → `VkCommandPool`; `CreateCommandList` → `VkCommandBuffer`.<br>- **Dynamic Rendering (`VK_KHR_dynamic_rendering`)**: Start `vkCmdBeginRendering` lazily on first Draw/Clear after `OMSetRenderTargets`, end on `ResourceBarrier`/Copy/Dispatch/Close (same battle-tested state machine as `epiumd_vk_view.inc`!).<br>- **Root Constants & Root CBVs/SRVs/UAVs**: Map to Vulkan Push Constants (128 B on Turnip) + `VK_KHR_buffer_device_address` / `VK_KHR_push_descriptor` (`tu_device.cc:285`).<br>- **`ResourceBarrier`**: Translate `D3D12DDI_RESOURCE_BARRIER_TYPE_TRANSITION` / `UAV` / `ALIASING` into `vkCmdPipelineBarrier2` (`VK_KHR_synchronization2`). |
| **`D3D12DDI_COMMAND_QUEUE_FUNCS_CORE`** | `ExecuteCommandLists`, `Signal`, `Wait`, `UpdateTileMappings`, `CopyTileMappings` | - `ExecuteCommandLists` → `vkQueueSubmit2` on Turnip's graphics/compute queue.<br>- `Signal` / `Wait` → `VK_KHR_timeline_semaphore` wait/signal values on `vkQueueSubmit2` + mirror to KMD monitored fence so `D3D12` CPU waits (`ID3D12Fence::SetEventOnCompletion`) wake on KMD W-5 GPU IRQ! |
| **`DXGI1_4_DDI_BASE_FUNCTIONS`** | `Present1` (`Present1` / `PresentMultiplaneOverlay`), `Blt1`, `RotateResourceIdentities`, `ResolveSharedResource`, `QueryResourceResidency` | - Identical KMD surface publish + `EPI_SURFACE_TRAILER` + `pDXGIBaseCallbacks->pfnPresentCb` path already proven in `epiumd_vk_dxgi.inc`! |

### 5.4 Shader Translation: DXIL → SPIR-V via `dxil-spirv` vs Mesa `dxil_to_nir`

| Option | Library / Integration | Pros | Cons | Verdict |
|---|---|---|---|---|
| **Option A (Recommended)**: **`dxil-spirv`** (from `vkd3d-proton`, MIT/LGPL-2.1) | Link static `libdxil-spirv.a` (zero LLVM!) directly into `epiumd12_vk.dll` — exact mirror of `epiumd_vk.dll` linking `libdxbc_spv.a`! | Battle-tested on thousands of D3D12 AAA titles; emits clean Vulkan 1.3 SPIR-V supporting `VK_EXT_descriptor_buffer`, `VK_EXT_descriptor_indexing`, root constants, SM 6.0–6.6, wave ops, BDA, dynamic rendering; cleanly decouples `epiumd12_vk.dll` from Turnip internals. | Needs a small C++ adapter translating `D3D12DDI_ROOT_SIGNATURE` into `dxil_spv_compiled_shader` resource remapping callbacks (`dxil_spv_converter_set_srv_remapper`, etc.). | **PRIMARY CHOICE** (also already listed in `docs/ROADMAP.md` §5!). |
| **Option B**: Mesa `dxil_to_nir` | Bypass SPIR-V and compile DXIL straight into Mesa NIR inside Turnip. | Eliminates SPIR-V serialization step. | Couples UMD tightly to Mesa internal ABI; far less game-tested on Turnip than `dxil-spirv` (built primarily for D3D12-on-D3D12 / Dozen); lacks `dxil-spirv`'s mature D3D12 root-signature / descriptor-buffer lowering. | **Not recommended**. |

### 5.5 Phased Bring-Up Plan for `epiumd12_vk.dll` (Phase 5 / `M5`)

- **M5.0 — Adapter Handshake & Logging Stub**: Build `epiumd12_vk.dll` exporting `OpenAdapter12`, register in `Epinephrine.inf` slot 3 behind `umd.cfg` `D3d12Apps=epid3d12demo.exe` opt-in (default OFF so OS apps stay on WARP!). Verify `D3D12CreateDevice` selects `Epinephrine Adreno 642L` (`FL 11_0`/`12_0`) and passes `CheckFeatureSupport`.
- **M5.1 — Clear + Present + Copy**: Implement `CreateCommittedResource`, `CreateDescriptorHeap` (RTV), `CreateCommandAllocator`/`List`/`Queue`, `CreateFence`, `ClearRenderTargetView`, `ResourceBarrier`, `CopyTextureRegion`, `ExecuteCommandLists`, `DXGI Present1`. Gate: solid-color animated window + CPU readback bit-exact.
- **M5.2 — `dxil-spirv` + Graphics Pipeline + RGB Triangle**: Link `libdxil-spirv.a`, implement `CreateRootSignature` (root constants + CBV/SRV/UAV descriptor tables + static samplers), `CreateGraphicsPipelineState`, `IASet*`, `RSSet*`, `DrawInstanced`/`DrawIndexedInstanced`. Gate: 3D textured/depth-tested rotating cube (`vs_6_0`/`ps_6_0`) bit-exact (`maxErr=(0,0,0)`).
- **M5.3 — Compute Pipeline + Indirect + Queries**: Implement `CreateComputePipelineState`, `Dispatch`, `ExecuteIndirect`, `VK_EXT_descriptor_buffer` (or full bindless `UPDATE_AFTER_BIND` heap), timestamp/occlusion queries. Gate: compute shader buffer write + indirect draw pass.
- **M5.4 — Real Apps & OS Opt-In (`D3d12Apps=*`)**: Test DirectML / Dawn WebGPU / WinUI / D3D12 sample suite + persistent `VkPipelineCache` + automatic WARP fallback on `DEVICE_LOST`.

---

## Section 6 — Milestone E: Akatsuki Multi-SoC / Multi-Device Generalization (Adreno 6xx / 7xx / 8xx WoA)

Roughly **70% of Akatsuki** (`epiumd_vk.dll`, Mesa Turnip which already supports Adreno 6xx/7xx/8xx upstream, `tu_knl_epinephrine.cc`, and the WDDM 2.2 KMD VidPn/VidMm/Paging/Fence/W-5 pipeline) is already device-agnostic. Generalizing Akatsuki from a Nothing Phone (1) (`SM7325` / Adreno 642L) build into a reusable Windows on ARM64 driver platform requires factoring the remaining ~30% hardware-specific constants into declarative profiles:

1. **SoC / GPU Profile Abstraction (`epi_soc_profile.hxx` + ACPI `_DSD` / INF Selection)**:
   - Move hardcoded SM7325 constants out of `epi_gmu.cxx`, `epi_smmu.cxx`, `epi_zap.cxx`, and `wddm/adapter.inc` into a `const EPI_SOC_PROFILE` descriptor table (with optional ACPI `_DSD` overrides):
     - `chip_id` / `gpu_id` (e.g., `0x06030500` A642L / SM7325, `0x06050002` A650 / SM8250, `0x06060001` A660 / SM8350, `0x07030001` A730 / SM8450, `0x07040001` A740 / SM8550), GMEM size, CCU count, adapter display name.
     - GMU / GPU_CC / RSCC / RBBM / GX MMIO base addresses, IRQ vectors, HFI `PERF_TABLE` OPP entries, ZAP PAS ID & firmware filenames (`a660_*`, `a650_*`, `a740_*`, etc.).
     - Adreno SMMU & Apps SMMU Context Bank indices, Stream IDs, and `sCR0`/TLB flush parameters.
2. **Dynamic KMD → Turnip Capability Handshake (`tu_knl_epinephrine.cc`)**:
   - Add a read-only KMD Escape / PrivateDriverData query returning `{ chip_id, gpu_id, gmem_size, gmem_base, ccu_count, va_bits, max_freq_hz, flags }` so `vulkan_freedreno.dll` initializes Mesa Turnip dynamically for the attached Adreno silicon instead of hardcoding `0x06030500` / `635` / `512 KiB GMEM`.
3. **Display / Panel Profile Abstraction (`epi_panel_profile.hxx`)**:
   - Separate generic UEFI GOP / MDP `VIG0` zero-copy scanout (works on any DPU 5.x–9.x with minimal base/offset table) from board-specific DSI command-mode/video-mode panel sequences (RM692E5 DCS brightness/refresh/sleep commands, DSI PHY/PLL boost parameters, TE sync divisor).
   - Provide a **safe generic fallback display profile** (UEFI GOP + MDP `VIG0` scanout without panel-specific DCS writes) so new WoA devices can bring up accelerated WDDM 2.2 + Turnip Vulkan/D3D11 on day 1 before authoring panel DCS tables `[UNVERIFIED ON LIVE HW]`.
4. **Packaging & ACPI Hardware ID Strategy**:
   - Keep `ACPI\AKAT0001` (`spacewar` default) while supporting per-SoC/board INF hardware IDs (e.g. `ACPI\AKATxxxx` or `ACPI\VEN_AKAT&DEV_...&SUBSYS_...`) and single-binary profile selection, verified by host unit tests for every added SoC profile table.

---

## Section 7 — Prioritized Staged Implementation Blueprint & Verification Gates

### 7.1 Recommended Execution Order & Risk Matrix

| Priority | Milestone | Complexity | Hardware/Crash Risk | Dependency Chain | Estimated Scope (Files / LOC) |
|---|---|---|---|---|---|
| **1 (Highest ROI)** | **Milestone A — System-Wide Vulkan WSI/ICD + `vkd3d-proton`** | Medium | **Low** (user-mode only; zero kernel risk; instant rollback) | Independent (builds on proven `v20.0.2.196` + Turnip 1.3.370) | ~5 files (`Epinephrine.inf`, `epinephrine_icd.arm64.json`, `tu_device.cc`, `tu_knl_epinephrine.cc`, `wsi_common_win32.cpp`) + `vkd3d-proton` build scripts (~600–900 LOC) |
| **2 (High Value, Clean Win)** | **Milestone B1 — D3D11 FL 11_1 in `epiumd_vk.dll`** | Low–Medium | **Low** (user-mode only; WARP fallback intact) | Independent of Sparse VMA! | ~4 files (`epiumd_vk_entry.cpp`, `epiumd_vk_dev.cpp`, `epiumd_vk_pipe.inc`, `epiumd_vk_res.inc`) + `epid3dtest` FL 11_1 tests (~300–500 LOC) |
| **3 (Unlocks D3D12/D3D11 Tiled)** | **Milestone B2 — Turnip Sparse VMA + KMD Sparse GpuMmu** | Medium–High | **Medium** (KMD GpuMmu PTEs + SMMU TLB/PRR — guarded by host `smmu_test` + 2-strike fallback) | `B2a` (`sparseBinding`) needs KMD `ZeroInPteSupported`; `B2b` (`sparseResidency`) needs live HW PRR probe | ~4 files (`wddm/adapter.inc`, `wddm/paging.inc`, `tu_knl_epinephrine.cc`, `tu_knl.h`) + host tests (~500–800 LOC) |
| **4 (Platform Multiplier)** | **Milestone E — Akatsuki Multi-SoC / Multi-Device Generalization** | Medium–High | **Low on `spacewar`** (pure refactor + profile table verified by host tests & `spacewar` parity; new targets tested separately) | Independent (cleanest after `v20.0.2.197` KMD stabilization; zero regression gate on `spacewar`) | New `epi_soc_profile.hxx` / `epi_panel_profile.hxx` + KMD/Turnip capability query (~800–1,400 LOC) |
| **5 (Highest Battery Impact, Highest HW Risk)** | **Milestone C — `W-7b-2` Deep Standby DRIPS (PoFx F1 + MDSS GDSC + Cold Re-Init + FOD HBM Escape)** | **High** | **High** (SError `0x124` on unclocked MDSS MMIO; black screen on wake if DSC/PLL/RM692E5 fails — MUST gate behind one-shot `EpiDeepStandby` + strike rollback!) | Independent; shares `m_Dsi.Lock` with FOD HBM Escape (Op 3 can land **immediately** in Step 0!) | ~8 files (`epi_dsi.cxx`, `epi_dsi_cold.inc` [new], `epi_mdss_snap.inc` [new], `wddm/adapter.inc`, `wddm/control.inc`, `wddm/display.inc`, `bdd.cxx`, `epi_vsync.cxx`) + host tests (~1,200–1,800 LOC) |
| **6 (Long-Term OS-Native Goal)** | **Milestone D — Phase 5 (`M5`) Native WDDM D3D12 UMD (`epiumd12_vk.dll`)** | **Very High** | **Low–Medium** (user-mode only; per-app `D3d12Apps` opt-in + WARP fallback) | Benefits from Milestone A (`vkd3d-proton` / `dxil-spirv` ARM64 build proven) and Milestone B2 (Sparse VMA for `CreateReservedResource`) | New `src/epinephrine/umd12_vk/` module (~4,000–6,000 LOC) + `Epinephrine.inf` slot 3 |

### 7.2 Concrete Verification Gates & Host-Test Coverage

Before ANY live-device deployment, every milestone follows Akatsuki's established host-test + zero-FP/stack-check + fail-closed discipline:

1. **Milestone A Gates**:
   - **Host**: `meson compile` of patched `vulkan_freedreno.dll` (zero warnings on `tu_knl_epinephrine.cc` / `wsi_common_win32.cpp`) + `vkd3d-proton` ARM64 `d3d12.dll`/`d3d12core.dll` link check (only inbox DLL imports).
   - **Live**: `vulkaninfo --summary` (zero env vars) shows `Turnip Adreno 7c+ Gen 3` + valid LUID; `vkcube` 1000 frames + 20 window resizes (0 GDI handle leaks, 0 `DEVICE_LOST`); `epid3d12demo` on `vkd3d-proton` renders bit-exact triangle + compute buffer + 600 frames without TDR `[UNVERIFIED ON LIVE HW]`.
2. **Milestone B Gates**:
   - **Host**: New `tools/smmu_test/sparse_test.cxx` verifying `DXGK_GPUMMUCAPS::ZeroInPteSupported`, `Repeat` PTE fill to `ZeroPagePa`, and `PagingStore` burst stress; `epid3dtest` extended with FL 11_1 tests (CB offsetting, partial CB update, LogicOp on UINT RTV, 64-slot VS+PS UAV writes, `ClearView`, TIR `ForcedSampleCount=4` with 1× RTV and UAV-only).
   - **Live**: `epid3dtest` reports `D3D_FEATURE_LEVEL_11_1` with **100% PASS (≥45/45)**; `epivkprobe --sparse-bind` allocates 16 MiB sparse VMA, binds/unbinds 64 KiB tiles dynamically, verifies GPU fill + readback bit-exact with `CP_HW_FAULT=0` and `WddmPagingErrorMask=0` `[UNVERIFIED ON LIVE HW]`.
3. **Milestone C Gates (`W-7b-2` + FOD HBM Escape)**:
   - **Host**: New `tools/edid_test/mdss_cold_test.cxx` verifying golden snapshot save/restore sequencing, `m_MdssPowered` MMIO guard against ISR/timer races, RM692E5 94-command DCS packet chunking, and `EpiDeepStandby` 1-shot/strike rollback; `tools/check_stack.ps1` + `tools/check_gpu_irq.ps1` PASS.
   - **Live — Staged Risk Ladder**:
     - **C0 (Zero-Risk)**: Land `EPI_ESCAPE_PANEL_HBM` (`Op=3`, `0x51 0x0F 0xFE` + 10 s safety watchdog) and verify live brightness jump + clean restore for UDFPS.
     - **C1 (PoFx Read-Only Probe)**: Register `NUMPOWERCOMPONENTS` (`G0MD` / `G4MD` / `G5MD`) while keeping Component 0 pinned in `F0`; verify zero boot regressions and `powercfg /sleepstudy` recognizes `\_SB.GPU0` PoFx components `[UNVERIFIED ON LIVE HW]`.
     - **C2 (One-Shot GDSC Collapse + Cold Re-Init)**: Trigger single screen-off → F1 (`disp_cc_mdss_core_gdsc` PWR_ON drops `1→0`!) → power-button wake → R1–R7 cold re-init (`DsiCtrlOnWake` transitions `0→0x1F5`, 687 Mbps PLL locks, 60/90/120 Hz intact, W-4b flip preconditions `0`, `epid3dtest` 100% PASS, 0 `0x124`/`0x116`) `[UNVERIFIED ON LIVE HW]`.
     - **C3 (DRIPS Soak)**: 10 consecutive screen-off/wake cycles + 15-minute Modern Standby soak verifying `powercfg /sleepstudy` **DRIPS > 0% (target > 80%)** and low standby battery drain `[UNVERIFIED ON LIVE HW]`.
4. **Milestone D Gates (`M5` Native D3D12 UMD)**:
   - **Host**: Build `epiumd12_vk.dll` + static `libdxil-spirv.a` cleanly on ARM64; unit-test `dxil-spirv` root-signature/binding remapper on host with precompiled `vs_6_0`/`ps_6_0`/`cs_6_0` DXIL blobs.
   - **Live**: `epid3d12demo` using **inbox `C:\Windows\System32\d3d12.dll`** (no `vkd3d-proton` DLLs!) enumerates `Epinephrine Adreno 642L`, runs Clear → Triangle → Textured 3D Cube → Compute Shader with bit-exact readback and 0 TDRs; verify `ForceWarp=1` cleanly drops back to WARP D3D12 `[UNVERIFIED ON LIVE HW]`.

---

## Live-Hardware Unknowns Register (`[UNVERIFIED ON LIVE HW]`)

1. **A635 / SM7325 SMMU PRR Register Access**: Whether TrustZone permits AP/KMD writes to the Adreno SMMU/UCHE PRR zero-page trap address on SM7325 (gating `sparseResidency*` vs `sparseBinding`-only in Milestone B2).
2. **`vkd3d-proton` on A635 `a6xx_gen4`**: Whether latest `vkd3d-proton` requires a 1-line patch for missing `storageBuffer8BitAccess` (like DXVK) and whether `VK_EXT_descriptor_buffer` runs fault-free on Adreno 642L under `Epinephrine.sys` 64 KiB IB1 chaining.
3. **DXGI Flip-Model Shared-Handle Win32 WSI**: Latency and zero-copy synchronization stability of importing D3D11-created DXGI Flip-Model backbuffers into Turnip under live DWM.
4. **RM692E5 `LDO12_C` vs `LDO13_C` Power Sequencing in `G0MD` F1**: Whether unvoting `pm8350c_l12` (1.8 V `vddio` in `G0MD`) while `pm8350c_l13` (3.0 V `vdd`, absent from stock A52s `G0MD`) stays high causes panel current leakage or reset latch-up, or requires adding `PPP_RESOURCE_ID_LDO13_C` to `spacewar` DSDT `G0MD`.
5. **PEP0 Component Count Contract (`NUMPOWERCOMPONENTS`)**: Whether `qcpep7325` accepts `NUMPOWERCOMPONENTS = 1` (Component 0 `G0MD` only) or requires `NUMPOWERCOMPONENTS = 6` (`0=G0MD`, `1..3=dummy`, `4=G4MD`, `5=G5MD`) to enter DRIPS.
6. **`DISP_CC` RCG State & Apps SMMU CB4 Across `disp_cc_mdss_core_gdsc` Collapse**: Whether `DISP_CC` `BYTE0_CFG`/`PCLK0_CFG` muxes and Apps SMMU CB4 (`SMR[4]`, `SCTLR=0xE0`) retain state across GDSC collapse or require explicit re-programming in Step R2/R6.
7. **Direct2D TIR with `VK_EXT_multisampled_render_to_single_sampled`**: Visual conformance of Direct2D FL 11_1 `ForcedSampleCount=4` on 1× RTV and clamping `ForcedSampleCount > 4 → 4` on Adreno 642L hardware.
