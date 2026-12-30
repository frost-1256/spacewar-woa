English | [日本語](display-gpu.ja.md)

# Display, Adreno 642L GPU & GICv3 Errata Specification (`Akatsuki / Epinephrine`)

Last updated: **2026-12-30** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325` / Adreno 642L / Visionox Raydium RM692E5).

This specification covers the open-source **Akatsuki / Epinephrine** WDDM 2.2 display and GPU driver stack (`ACPI\AKAT0001`, active baseline **`v20.0.2.209` + D3D11/D3D12 FL 12.0 UMDs**), the SM7325 MDSS/DSI0/DSC display pipeline, the Adreno 642L GMU/SMMU/ZAP bring-up parameters, and the `Mu-Silicium` GICv3 `IRM=1` errata fix.

---

## 1. Software Stack Architecture (**PROVEN**)

```text
Windows 11 Apps / DWM / Edge / WinUI 3 / D3D11
  │
  ▼  (Direct3D 11 / DXGI)
epiumd.dll              WDDM 2.0 UMD router
  ├─ Normal path ──► epiumd_vk.dll        D3D11 → dxbc-spirv → Vulkan 1.3
  │                    │                  (zero-copy VkImportEpinephrineGpuVaInfoEPI)
  │                    ▼
  │                 vulkan_freedreno.dll  Mesa Turnip Vulkan 1.3 (SPIR-V → NIR → ir3 → PM4)
  │                                       WDDM backend: tu_knl_epinephrine.cc
  └─ Emergency  ──► d3d10warp.dll         Automatic WARP fallback
                       │
                       ▼  (D3DKMT* / WDDM 2.2 DDI)
Epinephrine.sys         WDDM 2.2 KMD (ACPI\AKAT0001)
  ├─ VidPn / Panel / VSync / Brightness   bdd*.cxx, epi_dsi.cxx, epi_vsync.cxx, epi_panel.cxx
  ├─ VidMm / Paging / Fences              epi_wddm.cxx, wddm/*.inc
  ├─ W-4b Async Zero-Copy MDP Flip        epi_w4b.inc, wddm/scanout_worker.inc
  ├─ W-5 Protected-Mode PM4 Execution     epi_w5*.inc, runtime/session.inc
  └─ Adreno 642L GMU / SMMU / ZAP         epi_gmu.cxx, epi_smmu.cxx, epi_zap.cxx
```

- Native Vulkan / DXVK / `vkd3d-proton`: `vulkan-1.dll` → `vulkan_freedreno.dll` (`tu_knl_epinephrine.cc` + Win32 WSI) → `Epinephrine.sys`.
- Runtime-loaded Qualcomm-signed firmware (from `C:\Epinephrine\fw\`): **`a660_gmu.bin`**, **`a660_sqe.fw`** (`40,496` bytes; code `40,492` bytes starting at file offset `4`), **`a660_zap.elf`**.
- **WDDM 2.2 contract:** Reporting WDDM 2.3 without `SetVidPnSourceAddressWithMultiPlaneOverlay3` triggers a NULL call (`BugCheck 0x3B`) inside `DisableMPOPlanes` during DWM restart. KMD intentionally reports **WDDM 2.2**.

---

## 2. Memory Segments & Scanout Alignment (**PROVEN**)

| Segment | Size | Attributes | Purpose |
|---|---|---|---|
| **Segment 2** (VidMem) | `128 MiB` contiguous | `MmWriteCombined`, preferred `< 4 GiB` | Primary scanout surfaces read directly by MDP `VIG0` via APPS SMMU CB4 (`SCTLR=0xE0`, `M=0`, physical bypass) |
| **Aperture Segment** | Up to `2 GiB` dynamic PFN table (fallback `1 GiB` / `256 MiB`) | Non-cached WC, single BO up to `2 GiB` | General Mesa Turnip BOs (textures, buffers, command streams) to prevent starving contiguous primary VidMem |

- **Non-64B-aligned scanout pitch:** `1080 × 2400 × 4` bytes gives `pitch = 4320`, which violates Adreno's 64-byte alignment requirement. Handled by Turnip's interleaved aligned copy (within 16-bit MRT bounds) + 64 KiB `CP_INDIRECT_BUFFER_CHAIN` splitting, and `epiumd_vk`'s 64B-aligned staging ring.
- **W-4b asynchronous MDP flip:** VSync-ISR-synchronized non-blocking updates to `VIG0_SSPP_SRC0_ADDR` + `CTL_0_FLUSH`, completing on the next frame-done interrupt (sustains 57–59 Hz on command-mode OLED).

---

## 3. Display Pipeline: MDSS / MDP / DSI0 / RM692E5 / DSC

### 3.1 Panel & Timing (**PROVEN**)

| Property | Value |
|---|---|
| Panel / DDIC | Visionox OLED with Raydium **RM692E5** |
| Resolution / Mode | `1080 × 2400`, DSI command mode, 60 / 90 / 120 Hz |
| Compression | DSC 1.1, SCR rev 0; 2 slices/interface, slice width `540`, 8 compressed bpp |
| Topology | `LM_0` → `PP_0` → `CTL_0` → `DSC_0` → `INTF_1` (`DSI-1`), 1:1:1:1 |
| UEFI POST Framebuffer | Phys **`0xE1000000`**, `1080 × 2400`, `pitch = 4320`, format `21` or `22` |
| Mainline 120 Hz Ref Timing | H: `1080/1106/1145/1181`, V: `2400/2416/2437/2453`, nominal clk `347,639 kHz`, bit clk `687,035,888 Hz`, byte clk `85,879,486 Hz`, INTF pixel clk `114,505,982 Hz`, escape `19.2 MHz`, MDP core `380 MHz` |

### 3.2 Physical Register Bases (**PROVEN**)

| Block | Physical Base | Size | Offset from `MDP_REGS` |
|---|---|---|---|
| `MDP_REGS` (`MDSS`) | `0x0AE00000` | `0x200000` | `0x00000` |
| `CTL_0` | `0x0AE16000` | — | `+0x16000` |
| `INTF_1` | `0x0AE36000` | `0x300` | `+0x36000` |
| `DSC_0` | `0x0AE81000` | — | `+0x81000` |
| `DSI0` | `0x0AE94000` | `0x400` | `+0x94000` |
| `DSI0_PHY` (v4.1) | `0x0AE94400` | `0x780` | `+0x94400` |
| `DSI0_PLL` (5 nm) | `0x0AE94900` | — | `+0x94900` (`PHY + 0x500`) |
| `DISP_CC` | `0x0AF00000` | `0x2000` | Separate (`clock-controller@af00000`) |
| `DP_PHY_REGS` | `0x088E0000` | `0x10000` | Separate (unused) |

### 3.3 Key `DSI0`, `DSI0_PHY`/`PLL`, `INTF1`, `DISP_CC` Registers (**PROVEN**)

| Block | Offset | Name | Bitfields / Constants |
|---|---|---|---|
| `DSI0` | `0x004` | `DSI_CTRL` | bit 0 `ENABLE`, bit 2 `CMD_MODE_EN`, mask `0x07` |
| `DSI0` | `0x008` | `DSI_STATUS0` | bit 0 `ENGINE_BUSY`, bit 1 `DMA_BUSY`, bit 2 `MDP_BUSY` |
| `DSI0` | `0x00C` | `DSI_FIFO_STATUS` | `0xCCCC4489` = all overflow/underflow error bits |
| `DSI0` | `0x048` / `0x04C` | `DSI_DMA_BASE` / `LEN` | Command DMA |
| `DSI0` | `0x058` | `DSI_STREAM0_CTRL` | `(1081 << 16) \| 0x39 = 0x04390039` |
| `DSI0` | `0x05C` | `DSI_STREAM0_TOTAL` | Wide bus: `(2400 << 16) \| ceil(1080/6) = 0x096000B4`; Narrow: `0x09600168` |
| `DSI0` | `0x084` / `0x090` | `DSI_TRIG_CTRL` / `DMA` | `DSI_TRIGGER_SW = 4`, mask `0x7` |
| `DSI0` | `0x0A8` / `0x0AC` | `DSI_LANE_STATUS` / `CTRL` | `0x1F` = 4 data + 1 clock lane stopped |
| `DSI0` | `0x0C4` / `0x110` / `0x118` | `CLKOUT_TIMING` / `INTR_CTRL` / `SOFT_RESET` | `CMD_DMA_DONE = 1`, `MASK_BITS = 0x02220202` |
| `DSI0` | `0x11C` / `0x120` | `DSI_CLK_CTRL` / `STATUS` | `FORCE_ON = 0x00200B3F`, `PLL_UNLOCKED = 0x10000` (W1C) |
| `PHY` | `0x010` / `0x014` | `CLK_CFG0` / `CLK_CFG1` | `CFG0`: `[3:0]` bit div, `[7:4]` pclk div; `CFG1`: bit 5 `CLKS_ON` (`0x20`) |
| `PHY` | `0x01C` / `0x020` / `0x024` / `0x030` / `0x03C` | `RBUF` / `VREG0` / `CTRL0` / `CTRL3` / `PLL_CNTRL` | `PLL_CNTRL` bit 0 starts PLL |
| `PHY` | `0x0A0` / `0x0B4..` | `LANE_CTRL0` / `TIMING_CTRL_0..13` | `12 = T_CLK_PRE`, `13 = T_CLK_POST` |
| `PLL` | `0x0E0` / `0x0E4..0x0EC` / `0x154` / `0x1B0` | `DEC` / `FRAC_L/M/H` / `OUTDIV` / `STATUS` | `OUTDIV[1:0]` divides VCO by `2^n`; `STATUS & 1` = locked |
| `INTF1` | `0x0AC` / `0x288` / `0x2B0` / `0x2B4` | `FRAMES` / `TE_CONFIG` / `WR_LINE` / `AUTOREFRESH` | `TE_EXTERNAL = 0x00100000`, `AUTOREFRESH_ON = 0x80000000` |
| `DISP_CC` | `0x0000` / `0x0004` / `0x0040` / `0x1094` | `PLL0_MODE` / `L` / `ALPHA` / `MDP_CFG` | `MODE` bit 31 = lock; `MDP_CFG`: `[10:8]` src (`0`=XO `19.2M`, `1`=PLL0, `4`=GPLL0 `600M`), `[4:0]` div `(div+1)/2` |

### 3.4 DSI0 Link Speed-Up (`343.5 → 687 Mbit/s/lane`, **PROVEN**)

UEFI leaves the 687.0 MHz VCO divided by 2 (`343.5 Mbit/s`). Setting `OUTDIV` to divide by 1 doubles byte clock (`42.9 → 85.9 MHz`) and pixel clock (`57.3 → 114.5 MHz`) with `DISP_CC` dividers unchanged. Minimum MDP core clock for 1080 px in a `3.17 µs` line with 5% blanking margin: `358 MHz` (`1050 * 1080 * Lines / TransferUs` kHz).

| Mode | `TIMING_CTRL_0..13` |
|---|---|
| UEFI `343.5 Mbit/s` | `00 0E 03 03 1E 1D 04 04 02 02 04 00 0E 14` |
| Boost `687.0 Mbit/s` | `00 18 06 06 21 20 06 06 04 02 04 00 16 16` |

### 3.5 `DSC_0` Active Encoder Registers (`0x0AE81000`, **STATIC** — audited 31/31)

| Offset | Register | Value | Offset | Register | Value |
|---|---|---|---|---|---|
| `+0x000` | `CMN_MAIN_CNF` | `0x00000100` | `+0x168` | `RC_BUF_THRESH_0` | `0x382A1C0E` |
| `+0x100` | `ENC_DF_CTRL` | `0x095C0004` (Win) / `0x095C0003` (ML) | `+0x16C` | `RC_BUF_THRESH_1` | `0x69625446` |
| `+0x130` | `MAIN_CONF` | `0x101202DA` | `+0x170` | `RC_BUF_THRESH_2` | `0x7B797770` |
| `+0x134` | `PICTURE_SIZE` | `0x09600438` | `+0x174` | `RC_BUF_THRESH_3` | `0x00007E7D` |
| `+0x138` | `SLICE_SIZE` | `0x0014021C` | `+0x178` | `RC_MIN_QP_0` | `0x00729480` |
| `+0x13C` | `MISC_SIZE` | `0x0000021C` | `+0x17C` | `RC_MIN_QP_1` | `0x00739CE7` |
| `+0x140` | `HRD_DELAYS` | `0x020E0200` | `+0x180` | `RC_MIN_QP_2` | `0x0115A529` |
| `+0x144` | `RC_SCALE` | `0x00000020` | `+0x184` | `RC_MAX_QP_0` | `0x00B52504` |
| `+0x148` | `RC_SCALE_INC_DEC` | `0x000701E8` | `+0x188` | `RC_MAX_QP_1` | `0x00E6B16B` |
| `+0x14C` | `RC_OFFSETS_1` | `0x0000000C` | `+0x18C` | `RC_MAX_QP_2` | `0x0138C60F` |
| `+0x150` | `RC_OFFSETS_2` | `0x0516050E` | `+0x190` | `RC_RANGE_BPG_OFFSETS_0` | `0x3CF80002` |
| `+0x154` | `RC_OFFSETS_3` | `0x10F01800` | `+0x194` | `RC_RANGE_BPG_OFFSETS_1` | `0x36E38E3A` |
| `+0x158` | `RC_OFFSETS_4` | `0x00000000` | `+0x198` | `RC_RANGE_BPG_OFFSETS_2` | `0x34D34D36` |
| `+0x15C` | `FLATNESS_QP` | `0x00002207` | `+0xF00` | `DSC_CTL` (PP0 mux) | `0x00000000` |
| `+0x160` | `RC_MODEL_SIZE` | `0x00002000` | `+0xF04` | `DSC_CFG` | `0x00020001` |
| `+0x164` | `RC_CONFIG` | `0x0331EF06` | `+0xF08` | `DATA_IN_SWAP` | `0x0002C688` (Win only) |

> [!NOTE]
> Legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) display-noise register audits are **EXCLUDED / CLOSED**. Keep `qcdxkm7325` disabled (`ConfigFlags=1`) at boot.
>
> **Historical RM692E5 XML / `qcdxkm7325` RE notes (**STATIC**):** Panel XML (`_ROM` / `Miniport\DISPLAY\Config\_ROM`, 4 KiB chunked fetch into 32 KiB cache) specifies `DSILanes=4`, `DSIColorFormat=36` (24 bpp), `DSITrafficMode=1`, `DSIRefreshRate=0x3C0000` (60 Hz Q16.16), `DSIDSCProfileID=8`, `SliceWidth=540`, `SliceHeight=20`, `SlicesPerPacket=2`, porches H `26/36/39` & V `16/16/21`, init sequence `106` packets (DCS `0x11`, `0x29`, `15 51 0D BB`), panel reset **GPIO44** (DT). Optional helpers `paneldriver.sys` / `bridgedriver.sys` / `qcdispproxy.sys` are absent from the Kodiak pack.

---

## 4. Adreno 642L, GMU CM3, Adreno SMMU & ZAP (**PROVEN**)

### 4.1 GMU CM3 Registers (base `0x03D00000`, dword offsets)

| Phys / Dword | Name | Value / Purpose |
|---|---|---|
| `0x03D0F000` | `GBIF` | CX-side bus interface (`+0xF000`) |
| `0x03D6D000` (`0x1B400*4`) | `ITCM` | `0x4000` B, GMU IOVA `0x00000000` |
| `0x03D71000` (`0x1C400*4`) | `DTCM` | `0x4000` B, GMU IOVA `0x10004000` (`CORE_FW_VERSION` at `+0x3FE0`) |
| `0x03D7D000` (`0x1F400`) | Page C | `ICACHE_CONFIG` (`0x1F400`), `DCACHE_CONFIG` (`0x1F401`), `SYS_BUS_CONFIG` (`0x1F40F`) |
| `0x03D7E000` (`0x1F800`) | Page A | `CM3_SYSRESET` (`0x1F800`), `BOOT_CONFIG` (`0x1F801`), `FW_BUSY` (`0x1F81A`), `FW_INIT_RESULT` (`0x1F81C`, done `0x100` / mask `0x1FF`), `CM3_CFG` (`0x1F82D = 0x4052`), `IFRAME_CTRL` (`0x1F8C0 = 0x09C40400`), `RPMH_CTRL` (`0x1F8E8 = 0xF11`), `RPMH_POWER_STATE` (`0x1F8EC`), `HFI_CTRL_STATUS` (`0x1F980`), `HFI_SFR_ADDR` (`0x1F982`), `HFI_QTBL_INFO/ADDR` (`0x1F984/85`), `HFI_CTRL_INIT` (`0x1F986`), `GMU2HOST_INTR_CLR/INFO` (`0x1F991/92`), `HOST2GMU_INTR_SET` (`0x1F994`) |
| `0x03D8E000` (`0x23800`) | Page B | `AO_HOST_INTR` (`0x23B05`), `AHB_FENCE_RANGE_0` (`0x23B11 = 0x80000000 \| (0x0A<<18) \| 0xA0`) |
| `0x03D90000` | `GPU_CC` | Size `0x9000` |
| `0x03DE0000` | `RSCC` | Size `0x2000` (covers TCS3 status) |
| `0x00152000` | `GCC` vote | Bit 16 modified for GMU clock vote |
| Chip ID | `V_GMU_CHIPID` | `0x06035000` (a660 family / A635 packing) |

**Fixed GMU IOVAs:** Dummy `0x60000000` (`0x4000`), Log `0x60004000` (`0x4000`), HFI `0x60008000` (`0x4000`), Debug `0x60400000` (`0x7000`).  
**Fixed CP IOVAs:** SQE `0x70000000` (`0xA000` RO), Ring `0x70010000` (`0x8000` RW), RPTR `0x70020000` (`0x1000` privileged RW).  
**Clocks:** GMU `200 MHz`, hub `150 MHz`.

### 4.2 Adreno SMMU (`0x03DA0000`, size `0x17000`, **PROVEN**)

Requires exclusive ownership (DSDT `v34+`; `qcsmmu` must not own `MMU1`).

- Pre-check expectations: `IDR0 = 0x4C017E06`, `IDR1 = 0x30000007`, `IDR2 = 0x5511`, `IDR7 = 0x24`, `sCR0 = 0x002C0406`.
- `FSR` fault mask: `0xC00001FE` (`0x400` in `FORMAT[10:9]` is normal).
- W-2b streams: `SMR0` (`ID 5`, mask `0x400` → `CB1` GMU), `SMR1` (`ID 0`, mask `0x400` → `CB0` GPU), `SMR2` (`ID 1`, mask `0x400` → `CB0` GPU).
- `CB0`: 36-bit `TTBR0` (`ASID 1`), high 32-bit `TTBR1` aliases of boot tables, NC page walks (`MAIR0 = 0x44`).
- Leaf PTE flags: `3 | (1ULL<<11) | (1ULL<<10) | (2ULL<<8) | (1ULL<<5)` (Normal NC, outer-shareable, `nG`, executable for GMU).

### 4.3 ZAP Shader (`a660_zap.elf`, **PROVEN**)

- ELF32, `e_machine = 164` (`EM_QDSP6`), entry `0x5000`, 3 program headers (`0x94` hash/hdr, `0x19A0`/`0x2000` meta at `0x6000`, `0x7B8` loadable at `0x5000`).
- Authenticated once per boot via TrustZone PAS SCM (`EpiSmcInvoke`), guarded by volatile key `EpiDiag\ZapOnce\ZapAuthenticated`.

---

## 5. GICv3 `IRM=1` Errata Fix — `BugCheck 0x101` (**PROVEN**, Resolved)

- **Root cause:** `Mu-Silicium` (`KodiakPkg.dsc.inc`: `HAS_GIC_V3_WITHOUT_IRM_FLAG_SUPPORT_ERRATA = 1`) patches `nt!HalpGic3RequestInterrupt+0xEC` using `Silicon/Qualcomm/QcomPkg/Library/ErrataPatchesLib/ShellCode.h`. The original stub saved only `x29/x30` while clobbering callee-saved **`x20/x21/x22`** and returning **`w21 = 0`**. Caller `nt!HalpInterruptSendIpi` stores its "unmask IRQs" boolean in `w21`, so every broadcast IPI (`IRM=1`) skipped `msr daifclr, #2`, returning with `DAIF.I = 1`. Two CPUs entering `KeFlushProcessWriteBuffers` deadlocked permanently (`BugCheck 0x101`).
- **Fix (`Mu-Silicium` `main`, includes commit `200bed8`):** Renamed the 18 stub words (both x10 and x8 variants) from `x22/x20/w21` to scratch **`x11/x12/w13`**. Verified via Unicorn emulation, QEMU 11.2 GICv3 stress (165,359 overlapping sends), and live 8-core `spacewar` silicon (W-4a scanout + 2.34 GiB paging + 800 MiB `Lock2` readback, 0 freezes). `numproc=4` is obsolete.

---

## 6. Failsafes & `v20.0.2.196`–`v20.0.2.209` Hardening (**PROVEN**)

- **2-strike auto-demote:** If `EpiWddmMode=3` fails to stay healthy for 15 s on boot twice consecutively, KMD falls back to display-only mode (`WddmMode=0`).
- **UMD auto-WARP fallback:** Probes one real GPU job at startup; on failure or `VK_ERROR_DEVICE_LOST`, degrades cleanly to `d3d10warp.dll`.
- **`W-7b-2` deep standby & `W-5a` CB0 auto-recovery (`v20.0.2.208`–`v20.0.2.209`):** 6-component PEP0-aligned PoFx (`EpiDeepStandby=3` + `EpiDeepStandbyDelaySec`) collapses MDSS GDSC and runs R1–R7 cold re-init + warm GPU/W-4b recovery with W1C stale SMMU FSR clear; `W-5a` automatically warm-restarts on CB0 fault (3/60s cap), paired with Turnip's deferred zombie BO queue.
- **Native D3D11 + D3D12 Feature Level 12.0:** `epiumd_vk.dll` + `epiumd12_vk.dll` (`D3d12Apps=*`, `dxil-spirv`) with Tiled Resources Tier 2 via Turnip Sparse VMA + SMMU HW PRR (`prr=1`), persistent per-exe `VkPipelineCache`, and `SlowSubmit` eliminated (`0` stalls).
- **Live update hazard (`BugCheck 0x10E`):** Never run `devcon update` against an active `Epinephrine` driver while DWM is running — triggers **`VIDEO_MEMORY_MANAGEMENT_INTERNAL` (`0x10E`)**. Stage offline or replace references and reboot cleanly.
