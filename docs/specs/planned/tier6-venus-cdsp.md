# Tier 6 Technical Specification: Qualcomm Venus VPU (IRIS2_1 / HFI v6) & Hexagon CDSP FastRPC on Nothing Phone (1) (`spacewar` / SM7325) — Windows 11 ARM64

**Target Device:** Nothing Phone (1) (`spacewar`, Qualcomm Snapdragon 778G+ / SM7325 / Kodiak / Yupik, `SUBSYS_IDP07325`)  
**Host OS:** Windows 11 ARM64 (WDDM 2.2 OSS GPU stack `Akatsuki / Epinephrine`, KMDF 1.31–1.33)  
**Mode:** Strictly read-only engineering specification grounded in local Spacewar artifacts (`spacewar.dts`, `DSDT.dsl`, `MemoryMapLib.c`, live `AppsSmmuGr0.bin`, `qcsmmu7325.inf`, `qcpilEXT7325.inf`, `qcadsprpc7325.inf`, `qcsubsys7325.inf`, `qcsubsys_ext_cdsp7325.inf`, `qcdx7325.inf`, `stock-rom`, `akatsuki`, `spacewar-sensors`, `spacewar-camera`) and Linux mainline (`drivers/media/platform/qcom/venus/`, `drivers/clk/qcom/{videocc,gcc}-sc7280.c`, `drivers/firmware/qcom/qcom_scm.h`, `drivers/misc/fastrpc.c`).  
**Verification Legend:** Facts proven on local hardware dumps, stock binaries, or live runs are cited directly. Items requiring live-device validation on Spacewar Windows 11 are explicitly tagged **`[UNVERIFIED ON LIVE HW]`**.

---

## Executive Summary & Key Discoveries

1. **Venus VPU is `IRIS2_1` (`HFI_VERSION_6XX`, 1 VPP pipe), NOT generic IRIS2:**
   - Local stock firmware is **`vpu20_1v.mbn`** (`2,029,684` B, ELF32 `EM_XTENSA` `0x5E`, `e_entry = 0x0F500000`, 5 MiB footprint `0x0F500000..0x0FA00000`), matching `spacewar.dts` (`vidc,firmware-name = "vpu20_1v"`) and Linux `sc7280_res` (`VPU_VERSION_IRIS2_1`, `num_vpp_pipes = 1`).
   - **Critical IRIS2_1 HW quirk:** During AXI halt / power-collapse (`venus_halt_axi`), **do NOT touch `AON_WRAPPER_MVP_NOC_LPI_CONTROL` (`0x0AAE0000`)** (`if (IS_IRIS2_1) goto skip_aon_mvp_noc;`), and in the ISR **do NOT write `WRAPPER_INTR_CLEAR`** — only clear `CPU_CS_A2HSOFTINTCLR` (`0x0AAA001C`).
   - **Critical ACPI resource ownership fact:** In Spacewar's `DSDT.dsl`, Venus MMIO (`0x0AA00000`, len `0x00200000`, tagged `"VIDEO_REGS"`) and `VIDC_INTERRUPT` (GSI `0x000000CE` = 206 = GIC SPI `0xAE` + 32, Level Active-High) are currently declared inside **`\_SB.GPU0._CRS`** (rebound to `ACPI\AKAT0001` / `Epinephrine.sys`). `Epinephrine.sys` currently ignores them (`epi_hw.cxx` only claims `MDP_REGS`, `DP_PHY_REGS`, `GPU_CC`). For clean Windows PnP ownership of `GSI 0xCE`, either carve `VIDEO_REGS` + `VIDC_INTERRUPT` out of `GPU0` into a dedicated `VEN0` (`ACPI\AKAT0002` / `ACPI\VENU0001`) DSDT node, or forward the interrupt/MMIO via a bus/child PDO from `Epinephrine.sys`.
   - **SMMU CB10 (`S1_VIDEO_HLOS`) is ALREADY wired in live hardware:** Live `AppsSmmuGr0.bin` (`akatsuki/build/v148/w4b_live/AppsSmmuGr0.bin`) confirms `SMR[10] = 0x80202180` (`SID=0x2180`, `MASK=0x0020`) → `S2CR[10] = 0x0000000A` (`TRANS`, **CB10**), matching `qcsmmu7325.inf` Client `0x04` (`VIDEO`). `EpiVenus.sys` can reuse `spacewar-camera/epicam/src/driver/smmu_client.hxx`'s proven `qcsmmu7325.sys` `Vcm*` kernel interface (`GUID {B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}`) with `client = 0x04` to map arbitrary non-contiguous `PMDL` buffers into Venus's required 32-bit IOVA window (`0x25800000..0xE0000000`) with zero raw SMMU conflicts.
   - **Recommended Windows Video Integration Path:** **Option (a) — Standalone KMDF `EpiVenus.sys` + Asynchronous Windows Media Foundation Hardware MFT (`EpiVenusMft.dll`, `IMFTransform` + `MF_SA_D3D11_AWARE`)** paired with lightweight `DXGI_FORMAT_NV12` / `VK_FORMAT_G8_B8R8_2PLANE_420_UNORM` support in `epiumd_vk.dll` + `Epinephrine.sys` zero-copy shared texture import. This immediately lights up Edge, Movies & TV, UWP/WinUI video, FFmpeg (`-c:v h264_mf`), and VLC without requiring the massive DXVA2/D3D11 Video DDI surface inside `epiumd_vk.dll` or waiting for Turnip Vulkan Video (`VK_KHR_video_decode_*` does not exist for Adreno/Venus in upstream Mesa Turnip).

2. **Hexagon CDSP (`qcom,turing@a300000` / ACPI `NSP0` `QCOM0AB0`) & FastRPC:**
   - Local stock firmware lives inside `stock-rom/parts/modem.img` (`image/cdsp.mdt` + `cdsp.b00..b15`, ELF32 `EM_QDSP6` `0xA4`, `e_entry = 0x88F00000`, exact 30.00 MiB span `0x88F00000..0x8AD00000`, PAS ID `18` / `0x12`), plus user-PD shells **`fastrpc_shell_3`** (signed) and **`fastrpc_shell_unsigned_3`** (unsigned) inside `stock-rom/parts/dsp.img` (`CDSP.HT.2.5-00884-LAHAINA-1`).
   - Live `AppsSmmuGr0.bin` confirms **13 CDSP FastRPC compute context banks (`CB25..CB37`, `SMR[26..38]`)** already configured identically to `qcsmmu7325.inf` (`S1_COMPUTE_0_1..13`, Client `0x17`) and `qcadsprpc7325.inf` (`SID 0x1181..0x1188, 0x118B..0x118F`, `MASK 0x0420` covering both `compute_dsp_1_tbu` `0x1000..0x13FF` and `compute_dsp_0_tbu` `0x1400..0x17FF`).
   - **Direct Code Reuse (~75%) from `spacewar-sensors/EpiSensorRpc`:** `epi_glink.cxx` (switching edge `"lpass"` → `"cdsp"`, same channel `"fastrpcglink-apps-dsp"`), `smmu_guard.hxx` (parameterized to CB25..CB37 + SIDs `0x1181..0x118F`), `frpc_wire.hxx` & `frpc_caller.hxx` (parameterized `domain` bits `0..1` = `3` for `CDSP_DOMAIN_ID` and variable `kMaxCallArgs = 64`), and `apps_std.hxx` (serving `C:\ProgramData\spacewar-cdsp\` containing `fastrpc_shell_unsigned_3`, `fastrpc_shell_3`, and CDSP `.so` skels via `cdsp_default_listener`).

---

# Part A — Qualcomm Venus VPU (`IRIS2_1` / HFI v6 on SM7325)

## A.1 Exact Spacewar Hardware Map

### A.1.1 Physical Memory Map, Interrupts, and ACPI/DTS Reconciliation

Sources: `silicium/Mu-Silicium/Resources/DTBs/spacewar.dts` (lines 113–128, 1141–1151, 1326–1343, 9132–9140, 9298–9349, 18938–19005, 19385–19396), `silicium/Mu-Silicium/Silicium-ACPI/Platforms/Nothing/spacewar/Decompiled/DSDT.dsl` (lines 14114–14228), `woa-export/.../MemoryMapLib.c`, `silicium/opus-session/work/qcgx9/qcpilEXT7325.inf.txt`, and Linux mainline `drivers/media/platform/qcom/venus/hfi_venus_io.h`.

| Hardware Block / Resource | Physical Address | Size | DTS / ACPI / Mainline Provenance | Notes |
|---|---|---|---|---|
| **Venus VPU Top (`qcom,vidc`)** | `0x0AA00000` | `0x00100000` (1 MiB) | `spacewar.dts:18941` (`reg = <0xaa00000 0x100000>`) | Full VPU aperture (`0x0AA00000..0x0AAFFFFF`) |
| ↳ `CPU_BASE_V6` / `CPU_CS_BASE_V6` | `0x0AAA0000` (`+0xA0000`) | — | `hfi_venus_io.h` (`CPU_BASE_V6`) | HFI control, `VIDC_CTRL_INIT`, `SCIACMDARG0..3`, `UC_REGION_*`, `SFR_ADDR`, `H2X`/`X2RPMH` |
| ↳ `CPU_IC_BASE_V6` | `0x0AAA0138` (`+0xA0138`) | — | `hfi_venus_io.h` (`CPU_IC_BASE_V6`) | `CPU_IC_SOFTINT` (`+0x18` → **`0x0AAA0150`**, `CPU_IC_SOFTINT_V6`) |
| ↳ `WRAPPER_BASE_V6` | `0x0AAB0000` (`+0xB0000`) | `0x00002000`+ | `spacewar.dts:1328`, `hfi_venus_io.h` | Wrapper version, intr mask/status, core power, debug bridge LPI, preset `0xB0088` |
| ↳ `WRAPPER_TZ_BASE_V6` | `0x0AAC0000` (`+0xC0000`) | — | `hfi_venus_io.h` | TZ-protected wrapper (`WRAPPER_TZ_CPU_STATUS_V6` `+0x10`, `XTSS_SW_RESET` `+0x1000`) |
| ↳ `AON_BASE_V6` | `0x0AAE0000` (`+0xE0000`) | — | `hfi_venus_io.h` | Always-On wrapper (bypassed on `IRIS2_1` during `venus_halt_axi`!) |
| **Video Clock Controller (`video_cc`)** | `0x0AAF0000` | `0x00010000` (64 KiB) | `spacewar.dts:1141–1143` (`qcom,yupik-videocc`) | `video_pll0`, `iris_clk_src`, GDSCs (`0x2004`, `0x3004`), branch CBCRs |
| **ACPI `GPU0` `VIDEO_REGS`** | `0x0AA00000` | `0x00200000` (2 MiB) | `DSDT.dsl:14114–14117, 14218` | Covers `0x0AA00000..0x0ABFFFFF` (Venus + `video_cc` + spare) inside `GPU0._CRS`! |
| **Venus IRQ (`VIDC_INTERRUPT`)** | GIC SPI `0xAE` (174) → **GSI `0xCE` (206)** | Level, Active-High | `spacewar.dts:18942` (`<0x00 0xae 0x04>`), `DSDT.dsl:14118–14121` (`0x000000CE`) | Currently inside `GPU0._CRS` (unused by `Epinephrine.sys`) |
| **GCC Video Clocks** | `0x00128000` (`GCC + 0x28000`) | `0x00001000` | `gcc-sc7280.c` (`0x28004..0x28014`) | `gcc_video_ahb_clk` (`0x28004`), `axi0` (`0x2800C`), `mvp_throttle` (`0x28010`), `xo` (`0x28014`) |
| **GCC MMNOC SF0 TBU Vote** | `0x0017D054` (GDSC) / `0x0017D014` (CLK) | 4 B each | `spacewar.dts:9132–9140`, `epicam_hw.h:50–56` | `hlos1_vote_mmnoc_mmu_tbu_sf0_gdsc` (`0x17D054`) & `EPC_MMU_CLK_SF0` (`0x17D014`) |
| **Apps SMMU (`MMU0`)** | `0x15000000` | `0x00100000` (1 MiB) | `spacewar.dts:19281`, `DSDT.dsl:13686` | `mnoc_sf_0_tbu@151fd000` (`SID 0x2000..0x23FF`) |
| **PIL Firmware Carveout (UEFI)** | `0x85800000` | `0x16F00000` (367 MiB) | `MemoryMapLib.c:21` (`PIL Reserved`, `UNCACHED_UNBUFFERED_XN`) | Encompasses all PIL regions below |
| ↳ Windows `qcpilEXT7325.inf` VENUS | **`0x8A700000`** | `0x00500000` (5 MiB) | `qcpilEXT7325.inf:42–44` (`MemoryAlignment=0`) | Note: `0x8AC00000` = EVA (5 MiB), `0x8B200000` = DHMS (6 MiB, QSM Diag) |
| ↳ Android `spacewar.dts` `pil_video_mem` | `0x8B200000` (`cvp@8b200000`) | `0x00500000` (5 MiB) | `spacewar.dts:119–123, 26458` | Note: `video@8ad00000` is aliased to `pil_camera_mem` (`spacewar.dts:26457`), while `cvp@8b200000` (`phandle 0x33`) is `qcom,venus@aab0000`'s `memory-region`! |

> **Critical PIL Memory Address Warning (`[UNVERIFIED ON LIVE HW]`):**
> In Spacewar's Windows environment, `qcsubsys7325.inf` (`QSM\DHMSS\MemClientInfo`) reserves `0x8B200000` (`0x600000`) for Diag/DHMS, whereas `qcpilEXT7325.inf` assigns `VENUS` to **`0x8A700000` (`0x500000`)**. Both `0x8A700000` and `0x8B200000` sit inside UEFI's `PIL Reserved` carveout (`0x85800000..0x9C700000`) and outside `CDSP` (`0x88F00000..0x8AD00000` in Android vs `0x88900000` in Windows `qcpilEXT7325.inf`!).
> **Watch the overlap!** Android `cdsp.mdt` has `paddr = 0x88F00000..0x8AD00000` (30 MiB), which **overlaps `0x8A700000`!** If CDSP is booted with stock `cdsp.mdt` at `0x88F00000`, Venus MUST NOT be placed at `0x8A700000`. Conversely, `0x8B200000` (5 MiB, `0x8B200000..0x8B700000`) is the exact TZ/XBL-blessed `pil_video_mem` from Spacewar's stock DTB (and `qcsubsys` DHMS has `Disable=1` in `qcsubsys7325.inf:109`). **`EpiVenus` Stage 0 MUST test `PAS_MEM_SETUP(PAS=9, addr, 0x500000)` against TZ (`0x8B200000` first, fallback `0x8A700000` only if CDSP is absent) and verify TZ's XPU whitelist `[UNVERIFIED ON LIVE HW]`.**

---

### A.1.2 Firmware Binary & PAS Authentication (`PAS_ID_VIDEO = 9`)

- **Exact Stock Firmware File:** `stock-rom/vx/firmware/vpu20_1v.mbn` (`2,029,684` bytes; split form `vpu20_1v.mdt` `8,068` B + `vpu20_1v.b01..b19`; `vpu20_2v.mbn` and `vpu20_4v.mbn` are for 2-pipe/4-pipe SKUs like Lahaina/Shima, NOT Spacewar).
- **Verified ELF32 Layout (`vpu20_1v.mbn`):**
  - Header: `EI_CLASS = 1` (ELF32), `e_machine = 0x5E` (`EM_XTENSA`), `e_entry = 0x0F500000`, `e_phoff = 0x34`, `e_phnum = 20`.
  - Metadata (MDT) for `PAS_INIT_IMAGE`: `PH[0]` (`filesz = 0x2B4`, ELF header + 20 Phdrs at file offset `0x0`) + `PH[1]` (`filesz = 0x1CD0`, MBN hash segment at file offset `0x1000`) = **`0x1F84` (8,068 bytes)** — identical to `vpu20_1v.mdt`.
  - Loadable segments (`PT_LOAD`, `PH[2..19]`): `paddr 0x0F500000..0x0F9FF020`, `memsz` span = **`0x00500000` (5 MiB exact)**, total non-zero file data ~`981 KiB` (`PH[9]` = `0xE4E50` code, `PH[10]` = `0xA860` data, `PH[18]` = `0x3F9000` BSS zero-filled!).
  - Notice `vpu20_1v.mbn` is **relocatable (`p_flags` bit `0x08000000` = `MI_PBT_FLAG_SEGMENT_TYPE_RELOCATABLE`)**: each `PT_LOAD` segment copies to `carveout_base + (p_paddr - 0x0F500000)` with `(p_memsz - p_filesz)` zero-padded!
- **TrustZone PAS SCM Sequence (proven pattern from `akatsuki/src/epinephrine/epi_zap.cxx` + Linux `qcom_scm.h`):**
  - `PAS_ID_VIDEO = 9` (`0x09`, proven in `spacewar.dts:1337` and queried in `epi_zap.cxx:114`).
  - Use SMC64 fast/std calling convention (`EpiSmcInvoke`, resuming `x0 == 1` with `x6` session ID and retrying `x0 == -12` `EBUSY` after 30 ms, identical to `epi_zap.cxx`):
    1. `QCOM_SCM_PIL_PAS_IS_SUPPORTED`: `fn = 0x42000207`, `arginfo = 0x01`, `x2 = 9` → verify `x0 == 0` (`x1 == 1` advisory `[UNVERIFIED ON LIVE HW]`).
    2. `QCOM_SCM_PIL_PAS_INIT_IMAGE`: `fn = 0x42000201`, `arginfo = 0x82` (2 args: val, rw-ptr), `x2 = 9`, `x3 = metadata_pa` (contiguous uncached page-aligned copy of `PH[0]` + `PH[1]` = `0x1F84` B).
    3. `QCOM_SCM_PIL_PAS_MEM_SETUP`: `fn = 0x42000202`, `arginfo = 0x03`, `x2 = 9`, `x3 = carveout_pa` (`0x8B200000` or `0x8A700000`), `x4 = 0x00500000`.
    4. Copy all `PT_LOAD` segments (`PH[2..19]`) into `MmMapIoSpaceEx(carveout_pa, 0x500000, PAGE_READWRITE | PAGE_NOCACHE)` using aligned 32-bit stores (`WRITE_REGISTER_ULONG`), zero-filling BSS gaps (`p_memsz > p_filesz`) and issuing `KeMemoryBarrier()` + `MmUnmapIoSpace`.
    5. Enable `video_cc` clocks & `MVSC` GDSC (see §A.1.3) **before** `AUTH_AND_RESET`! (`spacewar.dts:1329–1336` lists `mvsc_gdsc` + `core`/`ahb` clocks as proxy resources for `pil-venus`).
    6. `QCOM_SCM_PIL_PAS_AUTH_AND_RESET`: `fn = 0x42000205`, `arginfo = 0x01`, `x2 = 9`. TZ verifies RSA/hash signatures, locks the 5 MiB carveout with XPU, programs `WRAPPER_TZ` FW/CPA/NONPIX bounds, and releases `WRAPPER_TZ_XTSS_SW_RESET` (`0x0AAC1000`).
    7. **`QCOM_SCM_MP_VIDEO_VAR` (Mandatory for non-secure IOVA bounds!):** `fn = 0x42000C08`, `arginfo = 0x04`, `x2 = 0x00000000` (`cp_start`), `x3 = 0x25800000` (`cp_size`), `x4 = 0x01000000` (`cp_nonpixel_start`), `x5 = 0x24800000` (`cp_nonpixel_size`). Grounded in Linux `venus/core.c` (`sc7280_res`) + `venus/firmware.c`.
    8. **Shutdown:** `QCOM_SCM_PIL_PAS_SHUTDOWN`: `fn = 0x42000206`, `arginfo = 0x01`, `x2 = 9`.
    9. **Warm Power-Collapse Resume/Suspend:** `QCOM_SCM_BOOT_SET_REMOTE_STATE`: `fn = 0x4200010A`, `arginfo = 0x02`, `x2 = resume ? 1 : 0`, `x3 = 0` (`venus_set_hw_state`).

---

### A.1.3 `gcc_video_*`, `video_cc` Clocks, PLL0, and GDSCs

Sources: `spacewar.dts:1141–1151, 9132–9140, 9298–9349, 18945–18952`, `drivers/clk/qcom/videocc-sc7280.c`, `drivers/clk/qcom/gcc-sc7280.c`, and `spacewar-camera/epicam/src/core/epicam_hw.h` + `epicam_clock.c`.

#### A.1.3.1 GCC Prerequisites (`GCC_BASE = 0x00100000`)

| Register | Physical Address | Purpose / Notes |
|---|---|---|
| `GCC_VIDEO_AHB_CLK` | `0x00128004` | Enables `video_cc` register bus (`0x0AAF0000` will hang/return `0xFFFFFFFF` if gated!). Enable bit 0, poll bit 31 (`CLK_OFF`) == 0. |
| `GCC_VIDEO_AXI0_CLK` | `0x0012800C` | Venus ↔ MMNOC AXI0 bus clock (`BRANCH_HALT_SKIP`, `hwcg_bit = 1`). |
| `GCC_VIDEO_MVP_THROTTLE_CORE_CLK` | `0x00128010` | MVP throttle clock (`BRANCH_HALT_SKIP`, `hwcg_bit = 1`). |
| `GCC_VIDEO_XO_CLK` | `0x00128014` | Video XO reference clock. |
| `HLOS1_VOTE_MMNOC_MMU_TBU_SF0_GDSC` | `0x0017D054` | TBU GDSC vote for `mnoc_sf_0_tbu` (Venus SIDs `0x2000..0x23FF`). Clear `SW_COLLAPSE` (bit 0), poll `PWR_ON` (bit 31) == 1. |
| `EPC_MMU_CLK_SF0` / `TCU` / `ALL` | `0x0017D014` / `0x0017D02C` / `0x0017D028` | Shared HLOS1 MMU TBU/TCU clock votes (set bit 0, poll `0xD0000000 == 0` as proven in `epicam_clock.c`). |

#### A.1.3.2 `video_cc` Register Map (`VIDEO_CC_BASE = 0x0AAF0000`)

| Block / Register | Offset | Physical Address | Configuration / Notes |
|---|---|---|---|
| **`VIDEO_PLL0` (Lucid Alpha PLL)** | `0x0000` | `0x0AAF0000` | Parent `bi_tcxo` (19.2 MHz). VCO `249.6–2000 MHz`. Default 400 MHz (`OUT_EVEN`): `L=0x14`, `ALPHA=0xD555`, `CONFIG_CTL=0x20485699`, `CONFIG_CTL_HI=0x2261`, `CONFIG_CTL_HI1=0x329A299C`, `USER_CTL=0x1` (enable `OUT_EVEN` via bit 1), `USER_CTL_HI=0x805`. Same Lucid PLL sequence as `epicam_clock.c`! |
| **`video_cc_iris_clk_src` (RCG2)** | `0x1000` | `0x0AAF1000` | `CMD` `+0x00`, `CFG` `+0x04`. Parents: `0` = `bi_tcxo`, `3` = `VIDEO_PLL0_OUT_EVEN`. OPP Table (`spacewar.dts:18951` & `videocc-sc7280.c`):<br>• **133.33 MHz**: `PLL_EVEN = 400 MHz`, `div = 3` (`HID_DIV = 5`)<br>• **240 MHz**: `PLL_EVEN = 480 MHz`, `div = 2` (`HID_DIV = 3`)<br>• **335 MHz**: `PLL_EVEN = 670 MHz`, `div = 2` (`HID_DIV = 3`)<br>• **424 MHz**: `PLL_EVEN = 848 MHz`, `div = 2` (`HID_DIV = 3`)<br>• **460 MHz**: `PLL_EVEN = 920 MHz`, `div = 2` (`HID_DIV = 3`) |
| **`video_cc_mvsc_gdsc` (`MVSC`)** | `0x2004` | `0x0AAF2004` | Control/Iris core GDSC (`RETAIN_FF_ENABLE`). `en_rest_wait=2, en_few_wait=2, clk_dis_wait=6`. Clear `SW_COLLAPSE` (bit 0), poll `PWR_ON` (bit 31) == 1. |
| **`video_cc_mvsc_core_clk`** (`core_clk`) | `0x2014` | `0x0AAF2014` | Branch CBCR (`BRANCH_HALT`), parent `iris_clk_src`. |
| **`video_cc_mvs0_gdsc` (`MVS0`)** | `0x3004` | `0x0AAF3004` | VCodec0 pipeline GDSC (**`HW_CTRL_TRIGGER | RETAIN_FF_ENABLE`**). Software brings it up (`SW_COLLAPSE = 0`), enables `mvs0_core`/`mvs0_axi`, then hands control to HW (`HW_CONTROL` bit 1 = 1) when idle/active per `pm_helpers.c`! |
| **`video_cc_mvs0_core_clk`** (`vcodec_clk`) | `0x3010` | `0x0AAF3010` | Branch CBCR (`BRANCH_HALT_VOTED`, `hwcg_bit = 1`), parent `iris_clk_src`. |
| **`video_cc_iris_ahb_clk`** | `0x5004` | `0x0AAF5004` | Branch CBCR (`BRANCH_HALT_VOTED`), parent `iris_clk_src`. |
| **`video_cc_sleep_clk_src` / `sleep_clk`** | `0x701C` / `0x7034` | `0x0AAF701C` / `0x0AAF7034` | 32 kHz sleep clock RCG + CBCR (`BRANCH_HALT`). |
| **`video_cc_mvsc_ctl_axi_clk`** (`bus`) | `0x8004` | `0x0AAF8004` | Control AXI branch CBCR (`BRANCH_HALT`). |
| **`video_cc_mvs0_axi_clk`** (`vcodec_bus`) | `0x800C` | `0x0AAF800C` | VCodec0 AXI branch CBCR (`BRANCH_HALT`). |
| **`video_cc_venus_ahb_clk`** (`iface_clk`) | `0x801C` | `0x0AAF801C` | Interface AHB branch CBCR (`BRANCH_HALT`). |

*Note:* `mvs0c_gdsc`, `mvs1_gdsc`, and `mvs1c_gdsc` are explicitly `status = "disabled"` in `spacewar.dts:9311–9338` because SM7325/SC7280 (`IRIS2_1`) is a single-VPP-pipe SKU (`MVS0` + `MVSC` only).

---

### A.1.4 SMMU Stream IDs & Context Banks (Live-Verified!)

Sources: Live phone dump `akatsuki/build/v148/w4b_live/AppsSmmuGr0.bin` cross-checked against `silicium/opus-session/work/dvm/bins/qcsmmu7325.inf` (`0\CTXI` / `0\S2CB\0x04`) and `spacewar.dts:18958–19004`.

| Context Bank | Live `SMR[idx]` | SID / Mask | Live `S2CR[idx]` | `qcsmmu7325.inf` Name (Client `0x04`) | VMID | IOVA Window (`spacewar.dts`) | Role |
|---|---|---|---|---|---|---|---|
| **CB10 (`0x0A`)** | `SMR[10] = 0x80202180` | `0x2180` / `0x0020` (`0x2180`, `0x21A0`) | `0x0000000A` (TRANS) | `S1_VIDEO_HLOS` | `0x04` (HLOS) | **`0x25800000 .. 0xE0000000`** (`size 0xBA800000`) | **Primary non-secure IOVA domain** (`IFACEQ`, `SFR`, bitstream input, NV12/UBWC output, scratch/persist internal buffers!) |
| **CB11 (`0x0B`)** | `SMR[11] = 0x80002187` | `0x2187` / `0x0000` | `0x0000000B` (TRANS) | `S1_VIDEO_HLOS_P` | `0x04` (HLOS) | — | HLOS pixel/secondary non-secure domain (unused when `venus_ns` carries `buffer-types = 0xfff`) |
| **CB12 (`0x0C`)** | `SMR[12] = 0x80002183` | `0x2183` / `0x0000` | `0x0000000C` (TRANS) | `S1_VIDEO_CP_P` | `0x10` (CP_PIXEL) | `0x00500000 .. 0xE0000000` | Widevine/PlayReady DRM secure pixel output (out of scope for OSS) |
| **CB13 (`0x0D`)** | `SMR[13] = 0x80042181` | `0x2181` / `0x0004` | `0x0000000D` (TRANS) | `S1_VIDEO_CP_B` | `0x08` (CP_BITSTREAM) | `0x00500000 .. 0xE0000000` | Secure bitstream input (out of scope) |
| **CB14 (`0x0E`)** | `SMR[14] = 0x80202184` | `0x2184` / `0x0020` | `0x0000000E` (TRANS) | `S1_VIDEO_INT` | `0x40` (CP_NP) | `0x01000000 .. 0x25800000` | Secure non-pixel internal buffers (out of scope) |

**How `EpiVenus.sys` Maps Buffers into CB10 (`S1_VIDEO_HLOS`) on Windows:**
- Reuse `spacewar-camera/epicam/src/driver/smmu_client.hxx` verbatim (changing `EPC_SMMU_CLIENT = 0x04` (`VIDEO`) and `EPC_CAMERA_BANK = 0x0A` (CB10), and setting `kRegionStart = 0x25800000`, `kRegionSize = 0xBA800000`)!
- Call `qcsmmu7325.sys` (`GUID_DEVINTERFACE = {36079AE4-78E8-452D-AF50-0CFF78B2F1CA}`, `IRP_MN_QUERY_INTERFACE = {B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}`):
  1. `GetContextBankConfig(ctx, 0x04, &banks)` → locate `Bank == 0x0A` (`CB10`) handle.
  2. `VcmCreate(0x25800000, 0xBA800000, 0)` → `VcmAssoc(vcm, cb10Handle, 0)` → `SetState(ctx, TRUE)` → `VcmActivate(assoc)`.
  3. For each buffer (`IFACEQ+SFR` 3 MiB block, bitstream input, NV12 output, internal scratch/persist): `VcmReserve(vcm, alignedSize, 0x1E1)` → `VcmBack(res, mdl)` → `VcmGetDevAddr(res)` yields a 32-bit IOVA in `[0x25800000, 0xE0000000)`!
- **Verification note `[UNVERIFIED ON LIVE HW]`:** Verify on live Spacewar that `qcsmmu7325.sys`'s `VcmCreate(0x25800000, 0xBA800000, 0)` accepts `start = 0x25800000` (recall `smmu_client.hxx` noted `qcsmmu` clamps starts `< 0x02000000` to `0`, so `0x25800000` is safely above `0x02000000` and strictly obeys Venus's `cp_size = 0x25800000` floor!). Also confirm `CB10`'s `SCTLR.M == 0` at boot before `VcmActivate`.

---

## A.2 Exact HFI v6 (`IRIS2_1`) Protocol & Lifecycle Specification

Grounded verbatim in Linux mainline `drivers/media/platform/qcom/venus/{hfi_venus_io.h, hfi_venus.c, hfi_cmds.h, hfi_helper.h, core.c, firmware.c, pm_helpers.c}`.

### A.2.1 Shared-Queue (`IFACEQ`) Memory Layout

Allocated as a single contiguous IOVA block (`SHARED_QSIZE = 3 MiB = 0x00300000`, non-cached / write-combined, mapped into CB10 at `da = ifaceq_table.da`):

```text
Offset 0x000000 : struct hfi_queue_table_header (24 bytes)
                  - version      = 0
                  - size         = IFACEQ_TABLE_SIZE (24 + 3 * 56 = 192 bytes)
                  - qhdr0_offset = 24 (sizeof(hfi_queue_table_header))
                  - qhdr_size    = 56 (sizeof(hfi_queue_header))
                  - num_q        = 3
                  - num_active_q = 3
Offset 0x000018 : struct hfi_queue_header[0] (CMDQ: HFI_HOST_TO_CTRL_CMD_Q = 0)
Offset 0x000050 : struct hfi_queue_header[1] (MSGQ: HFI_CTRL_TO_HOST_MSG_Q = 1)
Offset 0x000088 : struct hfi_queue_header[2] (DBGQ: HFI_CTRL_TO_HOST_DBG_Q = 2, rx_req = 0!)
Offset 0x0000C0 : CMDQ Ring Buffer (IFACEQ_QUEUE_SIZE = 1024 * 50 * 16 = 819,200 bytes = 0xC8000)
Offset 0x0C80C0 : MSGQ Ring Buffer (819,200 bytes = 0xC8000)
Offset 0x1900C0 : DBGQ Ring Buffer (819,200 bytes = 0xC8000)
Offset 0x2580C0 : Page-aligned padding to ALIGNED_QUEUE_SIZE (0x259000)
Offset 0x259000 : SFR Buffer (4 KiB = 0x1000, struct hfi_sfr { u32 buf_size = 4096; u8 data[]; })
Offset 0x25A000 : QDSS / reserved tail up to SHARED_QSIZE (0x300000)
```

Each `struct hfi_queue_header` (14 × `u32` = 56 bytes) is initialized with:
- `status = 1`, `type = 0x01010000 | queue_id` (`HFI_HOST_TO_CTRL_CMD_Q=0`, `MSG_Q=1`, `DBG_Q=2`), `q_size = IFACEQ_QUEUE_SIZE / 4` (`0x32000` dwords), `pkt_size = 0` (variable-length packets), `rx_wm = 1`, `tx_wm = 1`, `rx_req = 1` (for CMDQ/MSGQ) or `0` (for DBGQ), `tx_req = 0`, `read_idx = 0`, `write_idx = 0`, `start_addr = desc.da + queue_offset`.
- **Ring Indexing:** `read_idx` and `write_idx` are in **32-bit dwords** (wrapping modulo `q_size`). Every HFI packet starts with `struct hfi_pkt_hdr { u32 size; u32 pkt_type; }`, where `size` is in bytes (always a multiple of 4).
- **Doorbell (Host → Xtensa):** After advancing `CMDQ->write_idx` and executing `KeMemoryBarrier()`, check `CMDQ->rx_req` (or set `MSGQ->rx_req = 1` for sync calls) and write `0x1` (`BIT(0)`) to **`CPU_IC_SOFTINT_V6` (`0x0AAA0150`)**.
- **Interrupt (Xtensa → Host, GSI `0xCE`):**
  1. Read `status = READ_REGISTER_ULONG(0x0AAB000C)` (`WRAPPER_INTR_STATUS`).
  2. Check `status & 0x4` (`A2H`), `status & 0x8` (`A2HWD_V6` watchdog!), or `status & BIT(30)` (`INIT_IDLE_MSG`).
  3. Write `1` to **`CPU_CS_A2HSOFTINTCLR` (`0x0AAA001C`)**. **Do NOT write `WRAPPER_INTR_CLEAR` on `IRIS2_1`!**
  4. Schedule DPC/worker to drain `MSGQ` until `read_idx == write_idx` (and drain `DBGQ` for firmware logs).

---

### A.2.2 Cold Boot & Firmware Initialization Sequence (`IRIS2_1`)

1. **Clocks & Power Domains ON:**
   - Enable GCC votes: `HLOS1_VOTE_MMNOC_MMU_TBU_SF0_GDSC` (`0x0017D054`), `EPC_MMU_CLK_SF0`/`TCU`/`ALL` (`0x0017D014/2C/28`), `GCC_VIDEO_AHB_CLK` (`0x00128004`), `GCC_VIDEO_AXI0_CLK` (`0x0012800C`), `GCC_VIDEO_MVP_THROTTLE_CORE_CLK` (`0x00128010`), `GCC_VIDEO_XO_CLK` (`0x00128014`).
   - Configure & lock `VIDEO_PLL0` (`0x0AAF0000`, Lucid 400 MHz base) and set `video_cc_iris_clk_src` (`0x0AAF1000`) to `133.33 MHz` (or `240 MHz` for bring-up).
   - Power on `video_cc_mvsc_gdsc` (`0x0AAF2004`) → enable `video_cc_venus_ahb_clk` (`0x0AAF801C`), `video_cc_mvsc_ctl_axi_clk` (`0x0AAF8004`), `video_cc_mvsc_core_clk` (`0x0AAF2014`), `video_cc_iris_ahb_clk` (`0x0AAF5004`), `video_cc_sleep_clk` (`0x0AAF7034`).
   - Power on `video_cc_mvs0_gdsc` (`0x0AAF3004`, `SW_COLLAPSE = 0`, poll `PWR_ON`) → enable `video_cc_mvs0_axi_clk` (`0x0AAF800C`), `video_cc_mvs0_core_clk` (`0x0AAF3010`) → switch `mvs0_gdsc` to HW-control mode (`HW_CONTROL` bit 1 = 1) as required by `pm_helpers.c` (`vcodec_control_v4` / `HW_CTRL_TRIGGER`).
2. **SMMU CB10 Activation & Shared Queue Allocation:**
   - Activate CB10 via `qcsmmu7325.sys` `Vcm*`, allocate & map the 3 MiB `IFACEQ + SFR` block at `ifaceq_da` (`>= 0x25800000`, `< 0xE0000000`).
3. **PAS Load & Authenticate (`vpu20_1v.mbn`):**
   - Execute `PAS_INIT_IMAGE(9)` → `PAS_MEM_SETUP(9)` → copy ELF `PT_LOAD` segments → `PAS_AUTH_AND_RESET(9)` → `QCOM_SCM_MP_VIDEO_VAR(0, 0x25800000, 0x01000000, 0x24800000)`.
4. **Register Preset & Boot Handshake (`venus_run` + `venus_boot_core`):**
   - Apply SC7280/SM7325 register preset: `WRITE(0x0AAB0088, 0x00000000)` (`sm7280_reg_preset` / `spacewar.dts:18952`).
   - Program HFI shared region registers in `CPU_CS_BASE_V6` (`0x0AAA0000`):
     - `UC_REGION_ADDR` (`+0x64`) = `ifaceq_da`
     - `UC_REGION_SIZE` (`+0x68`) = `0x00300000` (`SHARED_QSIZE`)
     - `CPU_CS_SCIACMDARG2` (`+0x54`) = `ifaceq_da`
     - `CPU_CS_SCIACMDARG1` (`+0x50`) = `0x00000001`
     - `SFR_ADDR` (`+0x5C`) = `sfr_da` (`ifaceq_da + 0x259000`)
   - Unmask Wrapper interrupts: `WRAPPER_INTR_MASK` (`0x0AAB0010`) `&= ~(0x8 | 0x4)` (`A2HWD_V6 | A2HCPU`).
   - Kick Xtensa boot: `WRITE(0x0AAA0048 /* VIDC_CTRL_INIT */, 0x1)`.
   - Poll `CPU_CS_SCIACMDARG0` (`0x0AAA004C`) every 0.5–1 ms (max 100 ms) until non-zero (`(val & 0xFE) == 4` indicates invalid `UC_REGION`!).
   - Finalize V6 soft-int & RPMh override:
     - `WRITE(0x0AAA0148 /* CPU_CS_H2XSOFTINTEN_V6 */, 0x1)`
     - `WRITE(0x0AAA0168 /* CPU_CS_X2RPMH_V6 */, 0x0)`
   - Read `WRAPPER_HW_VERSION` (`0x0AAB0000`) to log major/minor/step revision.
5. **HFI System Init & Mandatory Properties (`venus_core_init`):**
   - Enqueue `HFI_CMD_SYS_INIT` (`0x10001`, `arch_type = HFI_VIDEO_ARCH_OX = 1`) → wait for `HFI_MSG_SYS_INIT` (returns codec bitmask & hardware capabilities!).
   - Enqueue `HFI_CMD_SYS_GET_PROPERTY` (`0x10006`, `HFI_PROPERTY_SYS_IMAGE_VERSION = 0x6`) → logs firmware build string (e.g. `VIDEO.VE.5.4-...`).
   - Enqueue `HFI_CMD_SYS_SET_PROPERTY` (`0x10005`):
     - `HFI_PROPERTY_SYS_DEBUG_CONFIG` (`0x1`): `HFI_DEBUG_MSG_ERROR | HFI_DEBUG_MSG_FATAL`
     - `HFI_PROPERTY_SYS_CODEC_POWER_PLANE_CTRL` (`0x5`): low-power control
     - **`HFI_PROPERTY_SYS_UBWC_CONFIG` (`0x8`) — MANDATORY on SC7280/SM7325!** Send `sc7280_ubwc_config`: `max_channels = 8`, `mal_length = 32`, `highest_bank_bit = 14`, `bank_swzl_level = {1, 1, 1}` (without this, UBWC/tile memory layouts mismatch LPDDR4X/5 bank swizzling!).

---

### A.2.3 Video Session Lifecycle: Decode (H.264 / HEVC / VP9) & Encode (H.264 / HEVC)

Stock Spacewar `video_system_specs.json` (`stock-rom/vx/etc/media_yupik_v1/video_system_specs.json:118–133`) confirms full hardware support for:
- **Decoders:** H.264 (`HFI_VIDEO_CODEC_H264 = 0x0002`), HEVC (`0x2000`), VP9 (`0x4000`), MPEG-2 (`0x0010`) — up to **4096×2160 @ 60 fps** (`sc7280_bw_table_dec`).
- **Encoders:** H.264 (`0x0002`), HEVC (`0x2000`) — up to **3840×2160 @ 60 fps** (`sc7280_bw_table_enc`), 8-bit/10-bit, up to 1 B-frame (`1080p60`), 2 LTR frames, 6 temporal layers.

#### Buffer Formats & UBWC vs Linear NV12 (Crucial for Windows!)
- `HFI_COLOR_FORMAT_NV12 = 0x02` (8-bit linear NV12 — **native Windows `DXGI_FORMAT_NV12` / `MFVideoFormat_NV12`**, directly consumable by `Akatsuki`, Media Foundation, Edge, Movies & TV, and VLC without a tile-detiler!).
- `HFI_COLOR_FORMAT_NV12_UBWC = 0x8002` (Qualcomm Universal Bandwidth Compression — default on Android, saves DDR bandwidth & supports DPB compression; note that Adreno 642L / Mesa Turnip ALSO natively supports UBWC, so Stage 2+ can optionally use UBWC zero-copy, while **Stage 1–2 SHOULD select linear `HFI_COLOR_FORMAT_NV12` (`0x02`)** on `HFI_BUFFER_OUTPUT2`!).
- **Dual-Output Split Mode (HFI v6 / VPU 2.0 quirk!):** On `IRIS2_1` (`HFI_VERSION_6XX`), the hardware decoder requires **DPB reference buffers (`HFI_BUFFER_OUTPUT = 0x2`) in `HFI_COLOR_FORMAT_NV12_UBWC` (`0x8002`)** and writes displayable **linear `NV12` (`0x02`) to `HFI_BUFFER_OUTPUT2` (`0x3`)** via the OPB (Output Picture Buffer / downscaler/detiler) path! (Or `HFI_BUFFER_OUTPUT` alone if UBWC is consumed directly.) Look at `video_system_specs.json:40`: `"dec_linear_color_format"` — selecting linear output uses `OUTPUT2` for linear NV12 while keeping `OUTPUT` (DPB) compressed UBWC internally.
- `HFI_COLOR_FORMAT_P010 = 0x4003` / `P010_UBWC = 0xC003` for 10-bit HEVC/VP9 HDR10.

#### Exact HFI Packet Sequence (Decode Session)
1. **`HFI_CMD_SYS_SESSION_INIT` (`0x10007`)**: `session_id` (unique non-zero handle), `session_domain = HFI_SESSION_TYPE_DEC (2)` (or `ENC = 1`), `session_codec = HFI_VIDEO_CODEC_H264 (0x2)` / `HEVC (0x2000)` / `VP9 (0x4000)`. Wait for `HFI_MSG_SYS_SESSION_INIT` (returns codec property constraints).
2. **`HFI_CMD_SESSION_SET_PROPERTY` (`0x11001`)**:
   - `HFI_PROPERTY_PARAM_WORK_MODE` (`0x1015`): `VIDC_WORK_MODE_2` (2-stage pipeline) for decode, `WORK_MODE_1` for low-latency.
   - `HFI_PROPERTY_PARAM_WORK_ROUTE` (`0x1017`): `1` (`num_vpp_pipes = 1` on `IRIS2_1`).
   - `HFI_PROPERTY_CONFIG_VIDEOCORES_USAGE` (`0x2002`): `VIDC_CORE_ID_1` (`0x1`).
   - `HFI_PROPERTY_PARAM_FRAME_SIZE` (`0x1001`): initial width/height (e.g., 1920×1080) on `INPUT` and `OUTPUT`/`OUTPUT2`.
   - `HFI_PROPERTY_PARAM_UNCOMPRESSED_FORMAT_SELECT` (`0x1003`): `OUTPUT` = `NV12_UBWC (0x8002)`, `OUTPUT2` = `NV12 (0x02)` (linear!).
   - `HFI_PROPERTY_PARAM_BUFFER_ALLOC_MODE` (`0x201008`): `HFI_BUFFER_MODE_DYNAMIC (0x1000003)` for `OUTPUT`/`OUTPUT2`.
   - `HFI_PROPERTY_PARAM_BUFFER_COUNT_ACTUAL` (`0x201001`): input & output buffer counts.
3. **`HFI_CMD_SESSION_GET_PROPERTY` (`0x211009`, `HFI_PROPERTY_CONFIG_BUFFER_REQUIREMENTS`)**: Query firmware for exact `INTERNAL_SCRATCH`, `INTERNAL_SCRATCH_1`, `INTERNAL_PERSIST`, `INTERNAL_PERSIST_1`, `OUTPUT`, and `OUTPUT2` byte sizes and counts.
4. **`HFI_CMD_SESSION_SET_BUFFERS` (`0x11002`)**: Allocate & map internal `PERSIST` / `PERSIST_1` / `SCRATCH` / `SCRATCH_1` buffers in CB10 (`venus_ns`), register their 32-bit IOVAs with firmware.
5. **`HFI_CMD_SESSION_LOAD_RESOURCES` (`0x211001`)** → wait for `HFI_MSG_SESSION_LOAD_RESOURCES`.
6. **`HFI_CMD_SESSION_START` (`0x211002`)** → wait for `HFI_MSG_SESSION_START`.
7. **Sequence Header & Dynamic Reconfiguration (`EVENT_SYS_ERROR` / `EVENT_SESSION_PROPERTY_CHANGED`):**
   - Submit SPS/PPS/IDR Annex-B NALUs via **`HFI_CMD_SESSION_EMPTY_BUFFER` (`0x211004`, `hfi_session_empty_buffer_compressed_pkt`)**.
   - Firmware fires `HFI_MSG_EVENT_NOTIFY` (`EVT_SESSION_EVENT_CHANGE` — `INSUFFICIENT` / `SUFFICIENT` resources) reporting true bitstream width, height, crop rect, bit depth, and required DPB (`OUTPUT`) + linear (`OUTPUT2`) buffer counts/sizes.
   - Driver reallocates/registers `SCRATCH_1` & `OUTPUT`/`OUTPUT2` buffers, queues output buffers with **`HFI_CMD_SESSION_FILL_BUFFER` (`0x211005`)**, and sends **`HFI_CMD_SESSION_CONTINUE` (`0x21100D`)**.
8. **Steady-State Decode Loop:**
   - Input bitstream → `HFI_CMD_SESSION_EMPTY_BUFFER` → firmware replies `HFI_MSG_SESSION_EMPTY_BUFFER` (input consumed).
   - Output NV12 frame → `HFI_CMD_SESSION_FILL_BUFFER` → firmware replies `HFI_MSG_SESSION_FILL_BUFFER` (`filled_len`, `offset`, `timestamp`, `flags`, `picture_type`).
9. **Flush & Teardown:**
   - `HFI_CMD_SESSION_FLUSH` (`0x211008`, `ALL`) → `HFI_CMD_SESSION_STOP` (`0x211003`) → `HFI_CMD_SESSION_RELEASE_BUFFERS` (`0x21100B`) → `HFI_CMD_SESSION_RELEASE_RESOURCES` (`0x21100C`) → `HFI_CMD_SYS_SESSION_END` (`0x10008`).

---

### A.2.4 Power-Collapse & Hardware Teardown Sequence (`IRIS2_1`)

Grounded in `hfi_venus.c` (`venus_halt_axi`, `venus_power_off`) and `pm_helpers.c` (`core_power_v4`, `poweroff_coreid`):

1. Send `HFI_CMD_SYS_PC_PREP` (`0x10002`) → wait for `HFI_MSG_SYS_PC_PREP`.
2. Poll `CPU_CS_SCIACMDARG0` (`0x0AAA004C`) for `CPU_CS_SCIACMDARG0_PC_READY` (`BIT(8)`) AND `WRAPPER_TZ_CPU_STATUS_V6` (`0x0AAC0010`) for WFI (`BIT(0)`).
3. **`venus_halt_axi` (`IRIS2_1` exact path):**
   - `WRITE(0x0AAA0168 /* CPU_CS_X2RPMH_V6 */, 0x3)`.
   - **SKIP `AON_WRAPPER_MVP_NOC_LPI_CONTROL` (`0x0AAE0000`)** on `IRIS2_1`!
   - `WRITE(0x0AAB0054 /* WRAPPER_DEBUG_BRIDGE_LPI_CONTROL_V6 */, 0x7)`.
   - `WRITE(0x0AAB0054, 0x0)`.
   - Poll `0x0AAB0058` (`WRAPPER_DEBUG_BRIDGE_LPI_STATUS_V6`) until `== 0` (timeout 500 ms).
4. **TZ Power-Off / Shutdown:**
   - For suspend: `QCOM_SCM_BOOT_SET_REMOTE_STATE(0, 0)`. For full unload: `QCOM_SCM_PIL_PAS_SHUTDOWN(9)`.
5. **Clock & GDSC Teardown (Reverse Order):**
   - Bring `mvs0_gdsc` (`0x0AAF3004`) back to SW control (`HW_CONTROL = 0`) → disable `video_cc_mvs0_core_clk` & `video_cc_mvs0_axi_clk` → collapse `mvs0_gdsc` (`SW_COLLAPSE = 1`, poll `PWR_ON == 0`).
   - Disable `video_cc_mvsc_core_clk`, `video_cc_mvsc_ctl_axi_clk`, `video_cc_iris_ahb_clk`, `video_cc_venus_ahb_clk`, `video_cc_sleep_clk` → collapse `mvsc_gdsc` (`0x0AAF2004`).
   - Park `video_cc_iris_clk_src` on `bi_tcxo`, power down `VIDEO_PLL0`.
   - Disable owned GCC video clocks (`0x28004..0x28014`) and `MMNOC_SF0` TBU vote (`0x17D054`, `0x17D014`) ONLY if owned by `EpiVenus` (matching `epicam_clock.c`'s ownership-bit discipline so we never break another driver!).

---

## A.3 Windows Video Acceleration Integration Options & Recommendation

### Comparison Matrix

| Criterion | **(a) Standalone `EpiVenus.sys` KMDF + Async Media Foundation Hardware MFT (`IMFTransform`)** | **(b) D3D11 Video (`ID3D11VideoDevice` / DXVA2) inside `Akatsuki` `epiumd_vk.dll`** | **(c) Vulkan Video (`VK_KHR_video_decode_h264/h265`) inside `vulkan_freedreno.dll` / `epiumd_vk.dll`** |
|---|---|---|---|
| **App Compatibility on Windows 11 ARM64** | **Highest (Native Windows Standard):** Edge (Chromium `MediaFoundationVideoDecodeAccelerator` / `MediaFoundationRenderer`), Movies & TV, Photos, WinUI 3 `MediaPlayerElement`, FFmpeg (`h264_mf`/`hevc_mf`), OBS (encode MFT), VLC (MF backend). Note: Qualcomm's own `qcdx7325.inf` uses HW MFTs (`qcvidencarm64xmfth2647325.dll` / `hevc`)! | **High for legacy DXVA2/D3D11VA players:** VLC (D3D11VA), mpv (`--hwdec=d3d11va`), Chromium D3D11VA path, Windows built-in MS H.264/HEVC MFTs (which call `ID3D11VideoDevice` under the hood!). | **Very Low on Windows today:** Only mpv (`--hwdec=vulkan`) and bleeding-edge FFmpeg (`-hwaccel vulkan`). Edge, Movies & TV, VLC default, and Media Foundation do **NOT** consume Vulkan Video. |
| **Engineering Scope & Risk** | **Clean, Modular, Isolated (~4–6 kLOC):** `EpiVenus.sys` KMDF handles HFI v6 + CB10 SMMU + `vpu20_1v.mbn`. `EpiVenusMft.dll` (COM/ARM64X) implements `IMFTransform` + `IMFMediaEventGenerator` (async MFT) + `MF_SA_D3D11_AWARE`. Crash in MFT never BSODs DWM/GPU! | **Very Heavy (~15–25 kLOC + high DWM risk):** Requires implementing WDDM D3D11.1 Video DDI (`CreateVideoDecoder`, `GetVideoDecoderConfigCount`, `VideoDecoderBeginFrame/SubmitBuffers/EndFrame`, `CreateVideoProcessor` for NV12→BGRA color conversion!) inside `epiumd_vk.dll`, PLUS **bitstream slice/DPB reconstruction** (because DXVA2 passes parsed `DXVA_PicParams_H264` + `DXVA_Slice_H264_Short`, whereas **Venus HFI v6 is a stateful Annex-B bitstream decoder**, NOT a stateless slice decoder!). | **Blocked Upstream + Impedance Mismatch:** Upstream Mesa Turnip (`src/freedreno/vulkan`) has **zero** Vulkan Video implementation because Adreno has no GPU-side video engine — Venus is a separate stateful SoC VPU. Vulkan Video is **stateless** (per-picture/slice params), creating the exact same stateful-vs-stateless impedance mismatch as DXVA2! |
| **Stateful vs Stateless Match to Venus HFI v6** | **100% PERFECT MATCH!** Media Foundation MFTs receive **complete Annex-B / AVCC compressed frames (`IMFMediaBuffer`)** and emit decoded **NV12 frames** — identical to Venus HFI v6 (`EMPTY_BUFFER` / `FILL_BUFFER`). Zero bitstream re-synthesizer needed! | **MISMATCH!** DXVA2/D3D11VA strips SPS/PPS/slice headers into `DXVA_PicParams_*` structs; driving stateful Venus HFI v6 from DXVA2 requires re-synthesizing valid Annex-B SPS/PPS/slice headers (fragile, error-prone, how Qualcomm's huge `qcdx11um` DXVA layer works). | **MISMATCH!** Vulkan Video is stateless (`VkVideoDecodeH264PictureInfoKHR`), requiring the same Annex-B re-synthesis layer on top of Venus HFI v6. |
| **Zero-Copy Integration with `Akatsuki` (`Epinephrine.sys` + `epiumd_vk.dll`)** | **Clean & Incremental:** Stage 2a outputs CPU-mapped NV12 `IMFMediaBuffer` (fast, works immediately even before D3D11 NV12). Stage 2b adds `MF_SA_D3D11_AWARE` + `IMFDXGIDeviceManager`: MFT creates `DXGI_FORMAT_NV12` `ID3D11Texture2D` via `Akatsuki` (backed by `Epinephrine` Aperture BO → shared physical pages/MDL imported into `EpiVenus.sys` CB10 via IOCTL → Venus DMA-writes directly into the GPU texture!). | Native D3D11 texture output, but tightly coupled to `Epinephrine.sys` WDDM KMD. | Would require WDDM KMD/Turnip external memory interop + stateless re-encoder. |

### **Architectural Recommendation**
1. **Primary Path (Immediate & Highest ROI): Option (a) — Standalone `EpiVenus.sys` KMDF + Asynchronous Hardware MFT (`EpiVenusMft.dll`) + Lightweight `NV12` Zero-Copy Hook in `Akatsuki`.**
   - **Why:** Venus HFI v6 is natively a **stateful frame-in / frame-out codec**, which maps 1:1 onto Media Foundation `IMFTransform` (`MFT_ENUM_FLAG_HARDWARE | MFT_ENUM_FLAG_ASYNCMFT | MFT_ENUM_FLAG_LOCALMFT`) for BOTH **Decode** (`MFT_CATEGORY_VIDEO_DECODER`: H.264, HEVC, VP9) and **Encode** (`MFT_CATEGORY_VIDEO_ENCODER`: H.264, HEVC).
   - **Required `Akatsuki` Touchpoints (Minimal & Safe):**
     - `epiumd_vk_fmt.h` currently has **no `DXGI_FORMAT_NV12` entry** (verified by grep). Adding `DXGI_FORMAT_NV12` → `VK_FORMAT_G8_B8R8_2PLANE_420_UNORM` (or paired `R8_UNORM` Y-plane + `R8G8_UNORM` UV-plane SRVs, which Turnip already supports natively!) lets DWM, Edge, and MF Video Renderer sample decoded NV12 textures on Adreno 642L with zero CPU copies!
     - Add a single opt-in `D3DKMTEscape` (or shared NT handle / MDL export) in `Epinephrine.sys` + `EpiVenus.sys` so `EpiVenusMft.dll` can pass the backing D3D11 NV12 allocation's physical pages to `EpiVenus.sys` for CB10 SMMU mapping (`VcmBack`).
   - **ACPI/IRQ Coexistence with `Epinephrine.sys`:**
     - `DSDT.dsl` currently assigns `0x0AA00000` (len `0x200000`) and `GSI 0xCE` to `GPU0` (`ACPI\AKAT0001`).
     - **Stage 0–1 (Zero-DSDT-Change Bring-Up):** `EpiVenus.sys` can install as `ROOT\EPIVENUS`, map `0x0AA00000` (`MmMapIoSpaceEx`) safely because `Epinephrine.sys` never touches `0x0AA00000`, and poll `WRAPPER_INTR_STATUS` (`0x0AAB000C`) / `MSGQ` on a 1 ms timer thread (zero IRQ conflict!).
     - **Stage 2 (Production Interrupt-Driven):** Split `0x0AA00000` (`0x200000`) and `Interrupt 0xCE` out of `GPU0._CRS` (and remove `"VIDEO_REGS"` / `"VIDC_INTERRUPT"` from `GPU0.RESI`) into a dedicated **`Device (VEN0)`** with `_HID "EPIV0001"` (and `_DEP { \_SB.MMU0, \_SB.IMM0, \_SB.PEP0, \_SB.SCM0 }`) in `Silicium-ACPI` (`DSDT.dsl` + compiled `DSDT.aml`). That gives `EpiVenus.sys` native `WdfInterruptCreate` on `GSI 0xCE`!
2. **Optional Future Path (Tier 6+):** If D3D11VA/DXVA2-only apps (like older VLC configs) are later desired, a thin `ID3D11VideoDevice` wrapper in `epiumd_vk.dll` can delegate to the exact same `EpiVenus.sys` IOCTL engine (with a userspace Annex-B header synthesizer). Do **NOT** pursue Vulkan Video first.

---

# Part B — Hexagon CDSP (NPU / Compute DSP) & FastRPC

## B.1 Exact Spacewar CDSP Hardware Map

Sources: `spacewar.dts` (lines 80–84, 98–102, 7737–7755, 7909–7945, 8298–8330, 8745–8914, 9082–9160, 19345–19365), `DSDT.dsl` (lines 13296–13316, 13598–13601, 16051–16075), `stock-rom/parts/modem.img` (`image/cdsp.mdt`, `cdsp.b00..b15`, `cdspr.jsn`), `stock-rom/parts/dsp.img`, `qcsubsys7325.inf`, `qcsubsys_ext_cdsp7325.inf`, `qcadsprpc7325.inf`, `qcsmmu7325.inf`, and live `AppsSmmuGr0.bin`.

### B.1.1 Hardware Blocks, PAS, Firmware, and Memory Regions

| Resource | Value / Address | Provenance | Notes |
|---|---|---|---|
| **CDSP Subsystem (`qcom,turing@a300000`)** | `0x0A300000` (len `0x100000`) | `spacewar.dts:8298–8300` | Turing / Hexagon v68 CDSP with HVX + HMX tensor accelerator |
| **ACPI Device (`NSP0`)** | `_HID "QCOM0AB0"`, `_CID "QCOMFFE8"` | `DSDT.dsl:13296–13316, 13598–13601` | Bound by `qcsubsys7325.sys` (`qcsubsys7325.inf:48`) + `qcsubsys_ext_cdsp7325.inf` |
| **ACPI FastRPC Devices (`ARPC` / `ARPD`)** | `ARPC` = `"QCOM0A5C"`, `ARPD` = `"QCOM0A82"` | `DSDT.dsl:16051–16075` | `ARPC` (`qcadsprpc7325.sys`) is **NOT installed** on Spacewar (problem 28, `FASTRPC_SPEC.md`), leaving GLINK `fastrpcglink-apps-dsp` free for OSS! |
| **PAS ID** | **`18` (`0x12`)** | `spacewar.dts:8310` (`qcom,pas-id = <0x12>`) | Also queried in `epi_zap.cxx:114` |
| **SMEM / SSCTL / Minidump IDs** | `smem-id = 0x259` (601), `ssctl = 0x17` (23), `minidump = 0x07` | `spacewar.dts:8312–8315` | `cdspr.jsn`: `soc="msm", domain="cdsp", subdomain="root_pd", qmi_instance_id=76` |
| **Watchdog IRQ** | GIC SPI `0x242` (578) → **GSI `0x262` (610)** | `spacewar.dts:8321`, `DSDT.dsl:13311` | Edge, Active-High |
| **SMP2P Inbound / Outbound** | `smem = <0x5e 0x1b0>`, IPCC client `0x06`, sig `0x02` | `spacewar.dts:7737–7755` | `cdsp_smp2p_in` (`err-fatal`, `proxy-unvote`, `err-ready`, `stop-ack`, `shutdown-ack`) & `cdsp_smp2p_out` (`force-stop`) |
| **GLINK Edge & Channel** | Edge = **`"cdsp"`**, remote-pid = **`5`**, IPCC client `0x06`, sig `0x00` | `spacewar.dts:7909–7935` | Channels: `"fastrpcglink-apps-dsp"` (FastRPC), `"IPCRTR"` (QRTR), `"glink_ssr"`, `"cdsprmglink-apps-dsp"` (RM). Compare ADSP: edge `"lpass"`, remote-pid `2`, IPCC client `3`, sig `0`. |
| **Stock Firmware (`cdsp.mdt` + `.b00..b15`)** | `stock-rom/parts/modem.img` → `image/cdsp.mdt` (`7,828` B) + `cdsp.b00..b15` | Verified via FAT16 walk | ELF32 `e_machine = 0xA4` (`EM_QDSP6`), `e_entry = 0x88F00000`, 17 Phdrs, **LOAD span `0x88F00000..0x8AD00000` (30.00 MiB exact)** |
| **PIL Carveout (DTS vs Windows INF)** | DTS: `0x88F00000` (`0x1E00000`)<br>Windows `qcpilEXT7325.inf`: `0x88900000` | `spacewar.dts:98–102`, `qcpilEXT7325.inf:56` | Stock `cdsp.mdt` is linked at `0x88F00000` (`0x1E00000` = 30 MiB) inside UEFI `PIL Reserved` (`0x85800000..0x9C700000`). **Check live status of `NSP0` (`qcsubsys7325`) before deciding whether `EpiCdsp` boots CDSP via PAS or attaches to an already-booted CDSP `[UNVERIFIED ON LIVE HW]`!** |
| **CDSP Secure Heap** | `0x81800000` (len `0x01E00000`, 30 MiB) | `spacewar.dts:80–84`, `MemoryMapLib.c:19` | Reserved in UEFI `MemoryMapLib.c`! |
| **CDSP User-PD Shells (`dsp.img`)** | `fastrpc_shell_3` (signed) & `fastrpc_shell_unsigned_3` (unsigned) | Verified in `stock-rom/parts/dsp.img` | Build `CDSP.HT.2.5-00884-LAHAINA-1` — MUST match `cdsp.mdt` firmware build! Also includes `libcvpdsp_2_1.so`, `libsysmon*_skel.so`, `ubwcdma_dynlib.so`. |
| **TBU GDSCs (GCC)** | `hlos1_vote_turing_mmu_tbu0_gdsc` = **`0x0017D05C`**<br>`hlos1_vote_turing_mmu_tbu1_gdsc` = **`0x0017D060`** | `spacewar.dts:9082–9090, 9152–9160` | Power `compute_dsp_0_tbu@151f1000` (`0x1400..0x17FF`) & `compute_dsp_1_tbu@151ed000` (`0x1000..0x13FF`) |

---

### B.1.2 CDSP FastRPC SMMU Context Banks (13 Banks Live-Verified!)

Sources: Live `akatsuki/build/v148/w4b_live/AppsSmmuGr0.bin` (`SMR[26..38]`, `S2CR[26..38]`) cross-checked against `qcsmmu7325.inf` (`0\CTXI` Client `0x17`), `qcadsprpc7325.inf` (`[ARPCReg_7325]`), and `spacewar.dts:8766–8912`.

| Session # | `qcsmmu7325.inf` Name | Live `SMR[idx]` | Base SID | Mask | Matched SIDs (`tbu1` & `tbu0`) | Low-Nibble `sid = SID & 0xF` | Live CB (`S2CR`) | ARID Base (`qcadsprpc7325.inf`) |
|---|---|---|---|---|---|---|---|---|
| 0 (`cb1`) | `S1_COMPUTE_0_1` | `SMR[26] = 0x84201181` | `0x1181` | `0x0420` | `0x1181, 0x11A1, 0x1581, 0x15A1` | **`1`** | **CB25 (`0x19`)** | `0x17030000` |
| 1 (`cb2`) | `S1_COMPUTE_0_2` | `SMR[27] = 0x84201182` | `0x1182` | `0x0420` | `0x1182, 0x11A2, 0x1582, 0x15A2` | **`2`** | **CB26 (`0x1A`)** | `0x17030004` |
| 2 (`cb3`) | `S1_COMPUTE_0_3` | `SMR[28] = 0x84201183` | `0x1183` | `0x0420` | `0x1183, 0x11A3, 0x1583, 0x15A3` | **`3`** | **CB27 (`0x1B`)** | `0x17030008` |
| 3 (`cb4`) | `S1_COMPUTE_0_4` | `SMR[29] = 0x84201184` | `0x1184` | `0x0420` | `0x1184, 0x11A4, 0x1584, 0x15A4` | **`4`** | **CB28 (`0x1C`)** | `0x1703000C` |
| 4 (`cb5`) | `S1_COMPUTE_0_5` | `SMR[30] = 0x84201185` | `0x1185` | `0x0420` | `0x1185, 0x11A5, 0x1585, 0x15A5` | **`5`** | **CB29 (`0x1D`)** | `0x17030010` |
| 5 (`cb6`) | `S1_COMPUTE_0_6` | `SMR[31] = 0x84201186` | `0x1186` | `0x0420` | `0x1186, 0x11A6, 0x1586, 0x15A6` | **`6`** | **CB30 (`0x1E`)** | `0x17030014` |
| 6 (`cb7`) | `S1_COMPUTE_0_7` | `SMR[32] = 0x84201187` | `0x1187` | `0x0420` | `0x1187, 0x11A7, 0x1587, 0x15A7` | **`7`** | **CB31 (`0x1F`)** | `0x17030018` |
| 7 (`cb8`) | `S1_COMPUTE_0_8` | `SMR[33] = 0x84201188` | `0x1188` | `0x0420` | `0x1188, 0x11A8, 0x1588, 0x15A8` | **`8`** | **CB32 (`0x20`)** | `0x1703001C` |
| 8 (`cb13`) | `S1_COMPUTE_0_9` | `SMR[34] = 0x8420118B` | `0x118B` | `0x0420` | `0x118B, 0x11AB, 0x158B, 0x15AB` | **`11` (`0xB`)** | **CB33 (`0x21`)** | `0x17030020` |
| 9 (`cb14`) | `S1_COMPUTE_0_10` | `SMR[35] = 0x8420118C` | `0x118C` | `0x0420` | `0x118C, 0x11AC, 0x158C, 0x15AC` | **`12` (`0xC`)** | **CB34 (`0x22`)** | `0x17030024` |
| 10 (`cb15`) | `S1_COMPUTE_0_11` | `SMR[36] = 0x8420118D` | `0x118D` | `0x0420` | `0x118D, 0x11AD, 0x158D, 0x15AD` | **`13` (`0xD`)** | **CB35 (`0x23`)** | `0x17030028` |
| 11 (`cb16`) | `S1_COMPUTE_0_12` | `SMR[37] = 0x8420118E` | `0x118E` | `0x0420` | `0x118E, 0x11AE, 0x158E, 0x15AE` | **`14` (`0xE`)** | **CB36 (`0x24`)** | `0x1703002C` |
| 12 (extra) | `S1_COMPUTE_0_13` | `SMR[38] = 0x8420118F` | `0x118F` | `0x0420` | `0x118F, 0x11AF, 0x158F, 0x15AF` | **`15` (`0xF`)** | **CB37 (`0x25`)** | `0x17030030` |

*Note:* `cb9` (`SID 0x1189/0x11A9`, `qcom,secure-context-bank`, `vmid = 0x0A`) is intentionally absent from Apps SMMU HLOS SMRs (TZ-managed). Notice also `SMR[26..38]` have **`MASK = 0x0420`** (unlike ADSP's `0x0000` mask) because a single CDSP user-PD issues DMA transactions on both `compute_dsp_0_tbu` (`0x1400..0x17FF`) and `compute_dsp_1_tbu` (`0x1000..0x13FF`) and across bit 5 (`0x20`, cacheable/non-cacheable or HVX/HMX port)!

**CDSP Device-Address Encoding (Grounded in `drivers/misc/fastrpc.c:393,2634` + `FASTRPC_SPEC.md`):**
- On SM7325/SC7280, `sid_pos = 32`: the 4-bit low nibble `sid = SID & 0xF` (`1..8`, `11..15`) is placed into bits **`[35:32]`** of the 36-bit bus address passed to Hexagon CDSP!
- **Stage 0–1 (Zero-Page-Table Bypass Mode, identical to `EpiSensorRpc`):** When CB `k` has `SCTLR.M == 0` (Stage-1 disabled, verified by `smmu_guard`), contiguous memory below 4 GiB is addressed by CDSP as:
  ```cpp
  uint64_t dev_addr = phys_addr | (static_cast<uint64_t>(sid & 0xFu) << 32);
  ```
- **Stage 1b–2 (Scatter-Gather / Large User Buffers via `qcsmmu7325.sys` `Vcm*`):** To map arbitrary multi-megabyte paged user-space tensors (`PMDL`) without contiguous `< 4 GiB` RAM pressure, `EpiCdsp.sys` calls `qcsmmu7325.sys` (`GetContextBankConfig(ctx, 0x17 /* FASTRPC */, &banks)`) to grab a free bank in `CB25..CB37`, activates `VcmCreate(0x80000000, 0x78000000, 0)` (matching `spacewar.dts` `qcom,iommu-dma-addr-pool = <0x80000000 0x78000000>`), backs each buffer's `PMDL` with `VcmReserve`/`VcmBack`, and passes **`(iova & 0xFFFFFFFFULL) | ((uint64_t)(sid & 0xFu) << 32)`** to CDSP! **`[UNVERIFIED ON LIVE HW]`** whether `CB25..CB37` have `SCTLR.M == 0` at boot (expected yes, identical to `CB38..CB40` proven live in `FASTRPC_SPEC.md`) and whether CDSP requires `hlos1_vote_turing_mmu_tbu0/1_gdsc` (`0x17D05C`/`0x17D060`) voted on when `VcmActivate` runs.

---

## B.2 Direct Code Reuse Audit: `spacewar-sensors/EpiSensorRpc` → `EpiCdsp`

We inspected every source file in `spacewar-sensors\src\`. The proven `EpiSensorRpc` architecture can be lifted into `EpiCdsp` with **~75% direct code reuse**:

| `spacewar-sensors` File | Reuse Status | Exact Adaptation Required for `EpiCdsp` |
|---|---|---|
| `src/glink/epi_glink.hxx`<br>`src/glink/epi_glink.cxx` | **100% REUSABLE VERBATIM** | Simply pass `cfg.Edge = "cdsp"` (instead of `"lpass"`) and `cfg.Channel = "fastrpcglink-apps-dsp"` (`spacewar.dts:7916–7917`). Handles `qcglink7325.sys` `IRP_MN_QUERY_INTERFACE` (`{dc424aec-...}`), RX intent reuse, rundown protection, and automatic reconnect across CDSP SSR! |
| `src/rpc/smmu_guard.hxx` | **REUSABLE WITH TABLE + MASK UPDATE** | Generalize `kExpected[]` to CDSP's 13 entries (`{0x1181, 25} .. {0x118F, 37}`) and update the SMR validation from `s.smr == (0x80000000u \| s.sid)` to **`s.smr == (0x84200000u \| s.sid)`** (accounting for CDSP's `MASK = 0x0420`!). For Stage 1b `Vcm*` mode, verify `SCTLR.M == 0` *before* `VcmActivate` and `SCTLR.M == 1` *after*. |
| `src/rpc/frpc_wire.hxx` | **REUSABLE WITH 3 SMALL EXTENSIONS** | 1. Parameterize `kMaxCallArgs` from `4` → `64` (user FastRPC `INVOKE` supports up to 32 in + 32 out buffers + DMA handles).<br>2. Add `FASTRPC_SCALARS_HANDLE` / `inHandles` / `outHandles` (bits `0..7` of `sc`) and multi-page `PhysPage` arrays (`InvokeBuf.count > 1` for scattered MDLs, or 1 contiguous IOVA entry when `Vcm*` is active!).<br>3. Parameterize `kPdSensors` (`2`) → `domainId` (`0` = root/ADSP, `3` = `CDSP_DOMAIN_ID` in `ctx` bits `0..1`!).<br>4. Add RMID constants: `INIT_MMAP (4)`, `INIT_MUNMAP (5)`, `INIT_CREATE (6)`, `INIT_CREATE_ATTR (7)`, `INIT_CREATE_STATIC (8)`, `INIT_MEM_MAP (10)`, `INIT_MEM_UNMAP (11)`. |
| `src/rpc/frpc_caller.hxx` | **REUSABLE WITH CONCURRENCY UPGRADE** | `EpiSensorRpc` runs 1 call at a time (`Caller`). Upgrade to a **slot table (up to 64 concurrent in-flight contexts)** keyed by `ctx` bits `6..13` (`slot`) + `16..63` (`seq`) so multi-threaded user processes can issue concurrent `FASTRPC_IOCTL_INVOKE` calls while a background reverse-tunnel (`next2`) listener runs simultaneously on the same client! |
| `src/rpc/frpc_session.hxx`<br>`src/rpc/apps_std.hxx`<br>`src/rpc/sandbox.hxx` | **REUSABLE FOR `cdsp_default_listener` + `apps_std` + `apps_mem`** | 1. Change default listener interface name from `"adsp_default_listener"` → **`"cdsp_default_listener"`** (confirmed by `stock-rom/vx/lib64/libcdsp_default_listener.so`!).<br>2. Point `sandbox.hxx` root to `C:\ProgramData\spacewar-cdsp\` (serving `/vendor/dsp/cdsp/*` & `/dsp/cdsp/*` → `fastrpc_shell_3`, `fastrpc_shell_unsigned_3`, `libcvpdsp_2_1.so`, `libsysmon_skel.so`, QNN/HTP skels).<br>3. **New reverse-RPC interface required for CDSP user-PDs: `apps_mem`!** Unlike `sensor_pd`, dynamic CDSP user-PDs invoke `apps_mem_request_map64` / `apps_mem_request_unmap64` over the reverse tunnel (`next2`) to dynamically grow their DSP heap! `EpiCdsp.sys` MUST implement `apps_mem` backed by the session's CB (`CB25..CB37`) pool! |
| `src/driver/EpiSensorRpc.inf` | **TEMPLATE FOR `EpiCdsp.inf`** | Use `ROOT\EPICDSP` (KMDF 1.31, zero DSDT changes!) + `AutoGuard` crash-loop protection pattern from `FASTRPC_SPEC.md §6`. |

---

## B.3 CDSP FastRPC User-PD Creation, Unsigned vs Signed PD, and `INVOKE` Flow on SM7325

Grounded in Linux `drivers/misc/fastrpc.c` (`fastrpc_init_create_process`, `fastrpc_internal_invoke`, `is_session_rejected`) and `stock-rom/parts/dsp.img`:

### B.3.1 Unsigned PD vs Signed PD (`cdsp_default_listener`)
- **Signed PD (`fastrpc_shell_3`):** Requires every dynamically loaded Hexagon `.so` to carry a valid Qualcomm/OEM test-signature (`.sig` file verified against device fuses by CDSP's `sigverify` / `cdsp_default_listener`). Works for stock Qualcomm skels (`libsysmon_skel.so`, `libcvpdsp_2_1.so`, Qualcomm-signed QNN HTP skels).
- **Unsigned PD (`fastrpc_shell_unsigned_3`):** Supported natively on SM7325 (`stock-rom/parts/dsp.img` ships **`fastrpc_shell_unsigned_3`** alongside `fastrpc_shell_3`, and `qcadsprpc7325.inf` has `FastRPCBlackListedUnsignedSIDCDSP = ""` — no SIDs blacklisted!).
  - Allows running **arbitrary self-compiled Hexagon HVX/HMX `.so` libraries** (compiled with Qualcomm Hexagon SDK / LLVM `hexagon-clang`) inside a sandboxed CDSP user-PD without test-signing!
  - Triggered by setting **`init.attrs = FASTRPC_MODE_UNSIGNED_MODULE (0x08)`** during `FASTRPC_IOCTL_INIT_CREATE`, loading `fastrpc_shell_unsigned_3` as the shell ELF, and invoking **`FASTRPC_RMID_INIT_CREATE_ATTR` (`7`)** on `FASTRPC_INIT_HANDLE (1)`!
  - **Live-HW Check `[UNVERIFIED ON LIVE HW]`:** Verify whether Spacewar's production fuses (`is_secure_fuse=1` in `spacewar.dts:16`) allow `FASTRPC_MODE_UNSIGNED_MODULE` with `fastrpc_shell_unsigned_3` without requiring a `.testsig` file (on Snapdragon 778G / SM7325 Android/Linux, unsigned PD offload on CDSP is explicitly designed for retail fused devices!).

### B.3.2 Exact User-PD Creation (`INIT_CREATE` / `INIT_CREATE_ATTR`) Wire Sequence
When a Windows user-mode process opens `\\.\EpiCdsp` (`CreateFileW`) and calls `IOCTL_EPICDSP_INIT_CREATE`:
1. **Allocate a CDSP Session Context Bank:** Pick an unused CB from `CB25..CB37` (giving `sid = SID & 0xF` in `{1..8, 11..15}` and unique non-zero `client_id`).
2. **Allocate `imem` (Initial PD Memory):** `memlen = AlignUp(max(2 MiB, filelen * 4), 1 MiB)` (typically 4–8 MiB), map into the session's CB (either `< 4 GiB` contiguous bypass or `Vcm*` IOVA), yielding `imem_dev_addr = addr | ((uint64_t)sid << 32)`.
3. **Map Shell Binary (`fastrpc_shell_unsigned_3` or `fastrpc_shell_3`, `<= 2 MiB`):** Copy into a CB-mapped buffer (`shell_dev_addr`).
4. **Build `FASTRPC_INIT_HANDLE (1)` Remote Call:**
   - `inbuf = { int32 client_id; u32 namelen; u32 filelen; u32 pageslen = 1; u32 attrs; u32 siglen; }`
   - `args[0] = { &inbuf, sizeof(inbuf) }`
   - `args[1] = { process_name, namelen }`
   - `args[2] = { shell_dev_addr, filelen }` (mapped shell ELF)
   - `args[3] = { &{ imem_dev_addr, memlen }, 16 }` (`struct fastrpc_phy_page`)
   - `args[4] = { &inbuf.attrs, 4 }` (when `attrs != 0`)
   - `args[5] = { &inbuf.siglen, 4 }` (when `attrs != 0`)
   - `sc = Scalars(attrs ? FASTRPC_RMID_INIT_CREATE_ATTR (7) : FASTRPC_RMID_INIT_CREATE (6), 4, 0)` (note: mainline passes `in=4, out=0` with `args[4..5]` appended per vendor/mainline `fastrpc_init_create_process` — verify `in=4` vs `in=6` against `frpc-adsprpc.ko` in `stock-rom` during Stage 1!).
   - Send 40-byte `smq_msg` (`pid = 0`, `ctx = seq<<16 | slot<<6 | 3 /* CDSP */`, `handle = 1`, `scalars = sc`) over `"cdsp" / "fastrpcglink-apps-dsp"`.
5. **Start Reverse-Tunnel Listener (`init2` + `next2`)** on the session to answer `apps_std` (loading user `.so` modules from `C:\ProgramData\spacewar-cdsp\`) and `apps_mem` (heap growth requests).
6. **Invoke User Remote Methods (`IOCTL_EPICDSP_INVOKE`):**
   - Step A: `remotectl_open` (`handle = 0`, `method = 0`) with URI `"file:///libcalculator_skel.so?calculator_skel_handle_invoke&_modver=1.0&_dom=cdsp"` → returns `remote_handle` (`u32`).
   - Step B: `IOCTL_EPICDSP_INVOKE(remote_handle, sc, args[])`:
     - Driver pins each user input/output buffer (`MmProbeAndLockPages`), maps each `PMDL` into the session's CB (either zero-copy via `Vcm*` or bounce-copy for small `< 4 KiB` buffers), packs `RemoteArg` + `InvokeBuf` + `PhysPage` + 484-byte trailer into the call's metadata page, sends 40-byte `smq_msg` (`pid = client_id`, `handle = remote_handle`, `scalars = sc`), waits for final `smq_invoke_rspv2`, unpins/flushes caches, and returns `result`!
   - Step C: On handle close (`EvtFileCleanup`), send `FASTRPC_RMID_INIT_RELEASE (1)` on `handle = 1`, drain pending calls, unmap all `apps_mem` & `imem` buffers, deactivate & free the CB!

---

# Part C — Implementation-Ready Architectures & Staged Roadmaps

## C.1 `EpiVenus` (Qualcomm Venus VPU Hardware Codec Stack)

### C.1.1 Module Layout (`spacewar-venus/`)

```text
spacewar-venus/
├── src/
│   ├── common/
│   │   ├── epivenus_ioctl.h          # IOCTLs: PROBE, BOOT, CAPS, SESSION_OPEN/CFG/SUBMIT/DEQUEUE/CLOSE, IMPORT_DMABUF
│   │   ├── venus_hw.h                # Exact IRIS2_1 MMIO offsets (0x0AA00000..0x0AAFFFFF), VIDEO_CC (0x0AAF0000), GCC (0x00128000/0x0017D000)
│   │   └── hfi_v6_abi.h              # Packed HFI v6 structs (queue headers, SYS_INIT, SESSION_*, UBWC_CONFIG, NV12/UBWC)
│   ├── core/                         # Platform-neutral pure C/C++ (host unit-testable, zero WDK deps!)
│   │   ├── venus_clock.c             # GCC video gates + VIDEO_PLL0 Lucid + iris_clk_src + MVSC/MVS0 GDSCs (owner-bit tracked!)
│   │   ├── venus_pas.c               # vpu20_1v.mbn ELF32 validator/loader + SMC64 PAS (PAS=9) + MP_VIDEO_VAR
│   │   ├── venus_hfi.c               # IFACEQ ring read/write, boot handshake, SYS_INIT, UBWC config, IRIS2_1 halt_axi
│   │   └── venus_session.c           # Stateful H.264/HEVC/VP9 decode & H.264/HEVC encode state machine (reconfig, DPB/OPB)
│   ├── driver/
│   │   ├── driver.cxx                # KMDF 1.31 (Stage 0-1: ROOT\EPIVENUS; Stage 2: ACPI\EPIV0001 with GSI 0xCE)
│   │   ├── smmu_cb10.hxx             # Lifted from epicam smmu_client.hxx (client=0x04 VIDEO, CB10=0x0A, 0x25800000..0xE0000000)
│   │   ├── smc_arm64.asm             # ARM64 `smc #0` wrapper (identical to Akatsuki EpiSmcInvoke)
│   │   └── EpiVenus.inf
│   ├── mft/                          # Windows Media Foundation Async Hardware MFT (COM DLL, ARM64 + ARM64EC/ARM64X)
│   │   ├── epivenus_mft_dll.cpp      # DllGetClassObject, MFTRegister/Unregister (H.264/HEVC/VP9 Dec + H.264/HEVC Enc)
│   │   ├── epivenus_dec_mft.cpp      # IMFTransform + IMFMediaEventGenerator + MF_SA_D3D11_AWARE + IMFDXGIDeviceManager
│   │   ├── epivenus_enc_mft.cpp      # Hardware H.264/HEVC Encoder MFT + ICodecAPI (bitrate, GOP, rate control)
│   │   └── d3d11_nv12_bridge.cpp     # Stage 2a CPU-copy NV12 -> Stage 2b zero-copy Akatsuki D3D11 NV12 shared surface import
│   └── cli/
│       └── epivenusctl.cpp           # Stage 0: `probe`, `boot`, `caps`; Stage 1: `decode in.h264 out.nv12`, `encode`
└── tests/
    └── hfi_host_test.cpp             # Host unit tests mocking Venus MMIO/IFACEQ + ELF32 vpu20_1v.mbn parser
```

### C.1.2 Staged Bring-Up Plan (`EpiVenus`)

| Stage | Goal & Concrete Deliverable | Key Verification / Exit Criteria |
|---|---|---|
| **Stage 0: Boot & HFI Handshake (`epivenusctl caps`)** | • Install `EpiVenus.sys` (`ROOT\EPIVENUS`, zero DSDT edits, 1 ms polling loop).<br>• Read-only `probe` command: inspect `GCC_VIDEO_*`, `VIDEO_CC`, `CB10` (`SCTLR.M == 0`), `PAS_IS_SUPPORTED(9)`.<br>• `boot` command: enable GCC/TBU SF0 + `VIDEO_PLL0` + `MVSC`/`MVS0` GDSCs → activate `CB10` via `qcsmmu7325` `Vcm*` → load `C:\Epinephrine\fw\vpu20_1v.mbn` via `PAS(9)` + `MP_VIDEO_VAR` → write `0x0AAB0088 = 0` & `UC_REGION` → `VIDC_CTRL_INIT = 1` → send `HFI_CMD_SYS_INIT` + `SYS_IMAGE_VERSION` + `SYS_UBWC_CONFIG`.<br>• Clean teardown (`venus_halt_axi` skipping AON + `PAS_SHUTDOWN(9)` + reverse clock/GDSC off). | • `CPU_CS_SCIACMDARG0` returns valid init status (`!= error 4`).<br>• `HFI_MSG_SYS_INIT` returns codec caps (H.264/HEVC/VP9 dec + H.264/HEVC enc).<br>• Firmware version string printed.<br>• Clean 3× consecutive boot/teardown cycles with zero SMMU faults (`CB10 FSR == 0`) and zero WHEA/bugchecks. |
| **Stage 1: Raw H.264 → NV12 Decode CLI** | • Implement `venus_session.c` H.264 decode state machine (SPS/PPS reconfig, internal `PERSIST`/`SCRATCH` CB10 buffers, `OUTPUT` = `NV12_UBWC`, `OUTPUT2` = linear `NV12`).<br>• `epivenusctl decode test_1080p.h264 out.nv12` feeds Annex-B NALUs and dumps raw NV12 frames. | • Bit-exact or PSNR > 45 dB match against FFmpeg software H.264 decode of 1080p30 & 4K30 test clips.<br>• Measured decode throughput > 60 fps at 1080p and > 30 fps at 4K.<br>• Clean session close & zero leaked CB10 reservations. |
| **Stage 2: Windows MFT + `Akatsuki` D3D11 Zero-Copy + IRQ** | • **Stage 2a:** Author `Silicium-ACPI` DSDT patch moving `0x0AA00000` (`0x200000`) + `GSI 0xCE` from `GPU0` → `VEN0` (`ACPI\EPIV0001`); switch `EpiVenus.sys` from polling to `WdfInterruptCreate`. Ship `EpiVenusMft.dll` H.264 Decoder Async MFT (CPU-mapped NV12 output first) and register via `MFTRegister`.<br>• **Stage 2b:** Add `DXGI_FORMAT_NV12` support in `akatsuki/src/epinephrine/umd_vk/epiumd_vk_fmt.h` (`R8` + `R8G8` SRVs / `VK_FORMAT_G8_B8R8_2PLANE_420_UNORM`) and buffer-MDL export escape in `Epinephrine.sys` so `EpiVenusMft.dll` advertises `MF_SA_D3D11_AWARE = TRUE` and decodes directly into GPU-visible NV12 textures! | • Edge (`edge://media-internals`), Movies & TV, and `ffplay` select `EpiVenus H.264 Hardware Decoder MFT`.<br>• Smooth 1080p60 & 4K30 YouTube/local playback with < 15% CPU usage.<br>• AppContainer/LPAC ACLs (`S-1-15-2-1:(RX)`, `S-1-15-2-2:(RX)`) verified on `EpiVenusMft.dll` & `\\.\EpiVenus` device SDDL. |
| **Stage 3: HEVC / VP9 Decode & H.264 / HEVC Encode** | • Extend `venus_session.c` + `EpiVenusMft.dll` for HEVC (8-bit NV12 + 10-bit P010), VP9 decode, and H.264/HEVC hardware encode (`ICodecAPI`: CBR/VBR, GOP, B-frames).<br>• Add dynamic OPP scaling (`video_cc_iris_clk_src` 133 → 460 MHz) based on active macroblocks/sec (`sc7280_freq_table`). | • 4K60 HEVC/VP9 YouTube playback + OBS/FFmpeg `h264_mf` 1080p60 hardware encoding functional.<br>• Idle power-collapse (`HFI_CMD_SYS_PC_PREP` + `MVS0`/`MVSC` collapse) cuts idle VPU power to 0. |

---

## C.2 `EpiCdsp` (Hexagon CDSP FastRPC & Compute Offload Stack)

### C.2.1 Module Layout (`spacewar-cdsp/`)

```text
spacewar-cdsp/
├── src/
│   ├── common/
│   │   └── epicdsp_ioctl.h           # IOCTLs: PROBE_SMMU, BOOT_PAS, INIT_ATTACH, INIT_CREATE (signed/unsigned), INVOKE, MMAP, MUNMAP, LOG
│   ├── glink/
│   │   └── epi_glink.{hxx,cxx}       # Copied verbatim from spacewar-sensors/src/glink/ (edge = "cdsp", chan = "fastrpcglink-apps-dsp")
│   ├── rpc/
│   │   ├── cdsp_smmu_guard.hxx       # Adapted from smmu_guard.hxx for CB25..CB37 (SID 0x1181..0x118F, MASK=0x0420)
│   │   ├── cdsp_smmu_vcm.hxx         # Adapted from epicam smmu_client.hxx (client=0x17 FASTRPC, CB25..CB37, 0x80000000..0xF8000000)
│   │   ├── frpc_wire.hxx             # Generalized from EpiSensorRpc (domain=3 CDSP, 64 args, handles, RMID 0..11)
│   │   ├── frpc_mux.hxx              # Multi-slot concurrent Caller multiplexer (64 slots + reverse-tunnel next2)
│   │   ├── apps_std.hxx              # Reused from EpiSensorRpc (root C:\ProgramData\spacewar-cdsp\)
│   │   └── apps_mem.hxx              # NEW: reverse-RPC heap allocator (apps_mem_request_map64/unmap64 via session CB)
│   ├── driver/
│   │   ├── driver.cxx                # KMDF 1.31 (ROOT\EPICDSP), per-FILE_OBJECT user-PD session + AutoGuard
│   │   ├── cdsp_pas.cxx              # Optional PAS_ID=18 booter (if qcsubsys NSP0 is disabled/uninstalled)
│   │   └── EpiCdsp.inf
│   ├── userspace/
│   │   ├── libcdsprpc.dll            # OSS drop-in ABI-compatible Qualcomm FastRPC library: remote_handle64_open/invoke/close, rpcmem_alloc/free/to_fd, remote_session_control(DSPRPC_CONTROL_UNSIGNED_MODULE)
│   │   └── epicdspctl.cpp            # Stage 0: `smmu`, `ping`, `sysmon`; Stage 1: `run-unsigned libcalc_skel.so`
└── tests/
    └── frpc_cdsp_host_test.cpp       # Host tests covering CDSP wire packing, 64-slot mux, apps_mem, and sandbox rules
```

### C.2.2 Staged Bring-Up Plan (`EpiCdsp`)

| Stage | Goal & Concrete Deliverable | Key Verification / Exit Criteria |
|---|---|---|
| **Stage 0: CDSP Alive + GLINK `fastrpcglink-apps-dsp` Ping** | • First check live state of `NSP0` (`ACPI\QCOM0AB0`): determine whether `qcsubsys7325` + `qcpil` already boot `cdsp` on Spacewar or if `EpiCdsp.sys` should boot `cdsp.mdt` + `.b00..b15` via `PAS(18)` at `0x88F00000` (`[UNVERIFIED ON LIVE HW]`).<br>• Run `epicdspctl smmu` (read-only check of `SMR[26..38]`, `CB25..CB37` `SCTLR.M == 0`, `FSR == 0`).<br>• Open GLINK `"cdsp"` / `"fastrpcglink-apps-dsp"` using `EpiGlinkClient`, attach root PD (`handle=1, method=0, domain=3`), register `cdsp_default_listener`, and invoke `remotectl_open("sysmon_cdsp")` or root PD `adsp_current_process` echo! | • GLINK `"cdsp" / "fastrpcglink-apps-dsp"` transitions to `GLINK_EVENT_CONNECTED`.<br>• Root-PD `attach` (`domain=3`) succeeds with `result == 0`, zero SMMU faults across `CB25..CB37`.<br>• `cdsp_default_listener` + `next2` receives and serves reverse-RPC requests cleanly. |
| **Stage 1: User-PD Creation (`fastrpc_shell_unsigned_3`) + SMMU DMA Invoke** | • Implement `FASTRPC_IOCTL_INIT_CREATE` (both signed `fastrpc_shell_3` and unsigned `fastrpc_shell_unsigned_3` with `FASTRPC_MODE_UNSIGNED_MODULE = 0x8`).<br>• Implement `apps_mem` reverse-RPC handler + `qcsmmu7325.sys` `Vcm*` dynamic scatter-gather mapping on `CB25..CB37` (with `< 4 GiB` bypass fallback if `SCTLR.M == 0`).<br>• Build `libcdsprpc.dll` implementing standard `remote_handle64_*` & `rpcmem_*` APIs.<br>• Test with stock `libsysmonquery_skel.so` (signed) AND a minimal Hexagon HVX vector-add `.so` (unsigned)! | • `libsysmonquery_skel.so` returns live CDSP clock/load telemetry.<br>• Unsigned Hexagon `.so` executes vector addition over a 16 MiB non-contiguous user buffer mapped via `CB25` with exact checksum match and zero SMMU faults.<br>• Clean `FileCleanup` (`INIT_RELEASE`) frees `CB25` and survives 100× open/invoke/close loops. |
| **Stage 2: Hexagon Compute / NPU Offload (HVX / HMX / ONNX QNN)** | • Add `FASTRPC_IOCTL_MMAP` / `MUNMAP` (`INIT_MEM_MAP`/`UNMAP`) for persistent DMA weight buffers (neural network weights pinned once, reused across inferences).<br>• Add CDSP Resource Manager (`"cdsprmglink-apps-dsp"`) QoS/clock boost vote or `HAP_power_set` RPC so CDSP scales from sleep to Turbo (HVX + HMX active).<br>• Validate `libcdsprpc.dll` as drop-in backend for Qualcomm QNN HTP (`QnnHtp.dll` / ONNX Runtime `QNNExecutionProvider`) or custom HVX compute kernels (e.g., `libcvpdsp_2_1.so`, image/ML inference, FFmpeg/camera post-processing)! | • Persistent 64 MiB tensor buffer mapped into CDSP CB without copies.<br>• Real neural network (MobileNetV2 / Whisper / YOLO int8) or HVX benchmark runs measurably faster & lower-power than Cortex-A78 CPU.<br>• Zero regressions to ADSP audio/sensors or `Akatsuki` GPU. |

---

## C.3 Consolidated `[UNVERIFIED ON LIVE HW]` Checklist (Pre-Flight Probes)

Before writing Stage 1 code on live Spacewar hardware, Stage 0 read-only probes MUST settle these 6 unknowns:

1. **Venus PIL Carveout & XPU Whitelist (`[UNVERIFIED ON LIVE HW]`):** Does TZ `PAS_MEM_SETUP(9, addr, 0x500000)` accept `0x8B200000` (stock Android `pil_video_mem`, non-overlapping with `cdsp.mdt` `0x88F00000..0x8AD00000`), or does Windows `qcpilEXT7325`'s `0x8A700000` have to be used?
2. **Venus `CB10` (`S1_VIDEO_HLOS`) Live State & `VcmCreate(0x25800000)` (`[UNVERIFIED ON LIVE HW]`):** Confirm `CB10` has `SCTLR.M == 0` at boot and `qcsmmu7325.sys` accepts `VcmCreate(0x25800000, 0xBA800000, 0)` on `Client = 0x04`.
3. **Venus `GCC_VIDEO_*` & `VIDEO_CC` Access Under `qcpep` (`[UNVERIFIED ON LIVE HW]`):** Verify direct MMIO writes to `0x00128004..0x00128014`, `0x0017D054`, and `0x0AAF0000..0x0AAF801C` succeed without XPU faults or `qcpep` conflict (expected yes, identical to `epicam_clock.c` on `CAM_CC`).
4. **CDSP Boot Status on Live Spacewar (`[UNVERIFIED ON LIVE HW]`):** Is `NSP0` (`QCOM0AB0`) already booted by `qcsubsys7325` + `qcpil` (meaning GLINK `"cdsp"` is already `LINK_UP`), or does `EpiCdsp` need to load `cdsp.mdt` + `.b00..b15` via `PAS(18)`?
5. **CDSP `CB25..CB37` `SCTLR.M` & TBU0/1 GDSC State (`[UNVERIFIED ON LIVE HW]`):** Confirm `CB25..CB37` have `SCTLR.M == 0`, `FSR == 0` at boot, and verify whether `hlos1_vote_turing_mmu_tbu0/1_gdsc` (`0x17D05C`/`0x17D060`) must be voted on by `EpiCdsp` before `VcmActivate`.
6. **CDSP Unsigned PD Fuse Policy (`[UNVERIFIED ON LIVE HW]`):** Confirm `FASTRPC_RMID_INIT_CREATE_ATTR (7)` with `FASTRPC_MODE_UNSIGNED_MODULE (0x8)` and `fastrpc_shell_unsigned_3` is accepted on Spacewar's production fuses (`is_secure_fuse=1`), and confirm exact `in` arg count (`4` vs `6`) expected by `CDSP.HT.2.5-00884-LAHAINA-1` (`cdsp.mdt`).
