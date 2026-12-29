# Technical Specification: ARM SMMU-500 (`EpiSmmu.sys`) & USB DWC3 / UCSI / Role-Switch (`EpiUcsi.sys` / `EpiUsbPhyFilter.sys`) for Nothing Phone (1) (`spacewar` / SM7325) on Windows 11 ARM64

**Target:** Nothing Phone (1) (`spacewar` / Qualcomm SM7325 / `yupik` / `kodiak`), Windows 11 ARM64  
**Scope:** Implementation-ready, clean-room OSS replacement specifications for the final two remaining Qualcomm SoC platform driver families:
- **Part A:** ARM CoreLink SMMU-500 (`qcsmmu7325.sys` & `qciommu.sys` → **`EpiSmmu.sys`**)
- **Part B:** USB Type-C UCSI, DWC3 Role-Switch & PHY Filters (`qcusbcucsi7325.sys`, `QcUsbFnSsFilter7325.sys`, `QcXhciFilter7325.sys` → **`EpiUcsi.sys`** + **`EpiUsbPhyFilter.sys`** over inbox `UrsSynopsys.sys` / `usbxhci.sys` / `ufxsynopsys.sys` + proven `EpiPmicGlink.sys`)

**Evidence Standard:**
- **[PROVEN-HW]** = Directly observed in live Nothing Phone (1) Windows hardware captures (`akatsuki/build/v148/w4b_live/*`, `EpiPort`/`EpiPmicGlink` live captures, `EpiCam` live captures).
- **[PROVEN-BIN]** = Verified directly from binary disassembly / INF / ACPI DSDT / IORT / DTB in `local workspace`.
- **[REF-LINUX / REF-WDK]** = Verified from mainline/downstream Linux reference code (`arm-smmu-qcom.c`, `dwc3-qcom.c`, `phy-qcom-snps-femto-v2.c`, `ucsi_glink.c`) or Windows 10/11 EWDK `10.0.28000.0` headers (`UcmUcsi\1.0\*`, `urs\1.0\*`).
- **`[UNVERIFIED ON LIVE HW]`** = Any hardware behavior, EL2/TZ trap boundary, or live interaction not yet tested on the physical device.

---

# PART A — ARM SMMU-500 (`EpiSmmu.sys`)

## A.1 Hardware & ACPI Topology on SM7325 (`spacewar`)

SM7325 contains **two** ARM CoreLink SMMU-500 (SMMUv2 architecture) instances, both described in `spacewar.dts` (`qcom,qsmmu-v500`), `IORT.dsl` (`Oem Revision 0x7325`, 18 nodes), and `DSDT.dsl` (`MMU0`/`MMU1` + `IMM0`/`IMM1`):

| Property | **APPS SMMU (`MMU0`)** | **GPU / KGSL SMMU (`MMU1`)** | Evidence |
|---|---|---|---|
| **ACPI Device / `_HID` / `_UID`** | `\_SB.MMU0` / `ACPI\QCOM0A09` / `_UID=0` | `\_SB.MMU1` / `ACPI\QCOM0A09` / `_UID=1` (`_STA=0` in DSDT v34+ for `Epinephrine`) | [PROVEN-BIN] `DSDT.dsl:13671,13953` |
| **Paired HAL IOMMU ACPI Node** | `\_SB.IMM0` / `ACPI\QCOM068F` / `_UID=0` (`qciommu.sys`) | `\_SB.IMM1` / `ACPI\QCOM068F` / `_UID=1` (`qciommu.sys`) | [PROVEN-BIN] `DSDT.dsl:14020,14027` |
| **MMIO Base / Span** | `0x15000000` / `0x00100000` (1 MiB) | `0x03DA0000` / `0x00020000` (128 KiB) | [PROVEN-BIN] `IORT.dsl`, `DSDT.dsl`, `spacewar.dts` |
| **TCU Base (Debug/Version)** | `0x151DA000` / `0x20` | `0x03DD6000` / `0x20` | [PROVEN-BIN] `spacewar.dts:19245,19283` |
| **Device Interface Class GUID** | `{36079AE4-78E8-452D-AF50-0CFF78B2F1CA}` (`Parameters\0`) | `{9833C712-3292-4FFB-B0F4-2BD20E1F7F66}` (`Parameters\1`) | [PROVEN-BIN] `qcsmmu7325.inf:65,86` |
| **Live `sCR0` (`+0x000`)** | `0x00200402` (`CLIENTPD=0, GFRE=1, GFIE=0, EXIDENABLE=0, USFCFG=1, SMCFCFG=1`) | `0x002C0406` (`CLIENTPD=0, GFRE=1, GFIE=1, USFCFG=1, FB=0, ...`) | [PROVEN-HW] `AppsSmmuGr0.bin`, `GpuSmmuIdSnapshot.bin` |
| **Live `IDR0` (`+0x020`)** | `0x4C017E4B` (`S1TS=1, S2TS=0, NTS=0, SMS=1, ATOSNS=1, CTTW=1, BTM=1, NUMSIDB=15, EXIDS=0, NUMSMRG=75`) | `0x4C017E06` (`S1TS=1, S2TS=0, SMS=1, ATOSNS=1, CTTW=1, BTM=1, NUMSIDB=15, NUMSMRG=6`) | [PROVEN-HW] `AppsSmmuGr0.bin`, `GpuSmmuIdSnapshot.bin` |
| **Live `IDR1` (`+0x024`)** | `0x6000003D` (`PAGESIZE=4KB, NUMPAGENDXB=6 → 128 global pages, NUMCB=61`) | `0x30000007` (`PAGESIZE=4KB, NUMPAGENDXB=3 → 16 global pages, NUMCB=7`) | [PROVEN-HW] `AppsSmmuGr0.bin`, `GpuSmmuIdSnapshot.bin` |
| **Live `IDR2` (`+0x028`)** | `0x00005111` (`PTFSV8_4KB=1, PTFSV8_64KB=1, UBS=1 (36b), OAS=1 (36b), IAS=1 (36b)`) | `0x00005511` (`PTFSV8_4KB=1, PTFSV8_64KB=1, UBS=5 (48b), OAS=1 (36b), IAS=1 (36b)`) | [PROVEN-HW] `AppsSmmuGr0.bin`, `GpuSmmuIdSnapshot.bin` |
| **Page Layout (`OFFI`)** | GR0=`+0x0000`, GR1=`+0x1000`, IMPL0=`+0x2000`, PMU=`+0x3000`, SSD=`+0x4000`, **CB0=`+0x80000`** (`0x80 * 4KB`), stride `0x1000` | GR0=`+0x0000`, GR1=`+0x1000`, IMPL0=`+0x2000`, PMU=`+0x3000`, IMPL1=`+0x6000`, **CB0=`+0x10000`** (`0x10 * 4KB`), stride `0x1000` | [PROVEN-BIN] `qcsmmu7325.inf:67,88`; [PROVEN-HW] |
| **Global / Context IRQs (GIC INTID)** | `NSgIrpt=0x61` (SPI `0x41`); 80 CB IRQs in IORT (`0x80..0x96`, `0xD5..0xE0`, `0x15B..0x179`, `0x1AB..0x1B8`; 65 listed in `MMU0._CRS`) | `NSgIrpt=0x2C1` (SPI `0x2A1`); 10 CB IRQs (`0x2C6..0x2CF`) | [PROVEN-BIN] `IORT.dsl`, `DSDT.dsl` |
| **PEP Power/Clock (`SMMC.bin`)** | `\_SB.MMU0`: `gcc_hlos1_vote_mmu_tcu_clk` | `\_SB.MMU1`: `gcc_hlos1_vote_gpu_smmu_gds`, `gcc_hlos1_vote_gpu_smmu_clk` | [PROVEN-BIN] `SMMC.bin` |
| **TBUs (`spacewar.dts`)** | 9 TBUs: `anoc_1` (`0x000..0x3FF`), `anoc_2` (`0x400..0x7FF`), `mnoc_hf_0` (`0x800..0xBFF`), `mnoc_hf_1` (`0xC00..0xFFF`), `cdsp_1` (`0x1000..0x13FF`), `cdsp_0` (`0x1400..0x17FF`), `adsp` (`0x1800..0x1BFF`), `anoc_1_pcie` (`0x1C00..0x1FFF`), `mnoc_sf_0` (`0x2000..0x23FF`) | 2 TBUs: `gfx_0` (`0x000..0x3FF`), `gfx_1` (`0x400..0x7FF`) | [PROVEN-BIN] `spacewar.dts:19264..19397` |

### `qcsmmu7325.sys` vs. `qciommu.sys` Architectural Split [PROVEN-BIN]

Disassembly of `qcsmmu7325.sys` (`ACPI\QCOM0A09`, `MMU0`/`MMU1`) and `qciommu.sys` (`ACPI\QCOM068F`, `IMM0`/`IMM1`) establishes:
1. **`qcsmmu7325.sys`** is the **hardware SMMU-500 driver**. It directly maps `0x15000000` (and `0x03DA0000` when `MMU1` is enabled), programs `SMR`/`S2CR`/`CBAR`/`CBA2R`/`CB_*` registers via MMIO, registers with `PEP0` via `SMMC.bin` (`PoFxRegisterDevice`), and exports the **`MMUI` Query Interface** with **`IsIommu() == FALSE`** (`RVA 0x39690: mov w0, #0; ret`).
2. **`qciommu.sys`** is Qualcomm's **Windows HAL DMA-Remapping (`IoGetIommuInterface`) adapter** for platforms where Windows itself owns the SMMU via ACPI IORT (e.g., Hyper-V / DMA Guard enabled). It imports `IoGetIommuInterface`, exports the same `MMUI` GUIDs (`{B7DDB2A6-...}` etc.) with `IsIommu() == TRUE`, and does **not** directly map SMMU hardware registers from `_CRS` (`IMM0`/`IMM1` in `DSDT.dsl:14020-14034` have **no `_CRS` at all**).
3. On Spacewar (`spacewar-camera` `EpiCam` live verification), `EpiCam` explicitly rejects `IsIommu() != 0` (`smmu_client.hxx:143`) and binds to **`qcsmmu7325.sys`** on `MMU0`. Furthermore, on `Epinephrine` (DSDT v34+), `MMU1` (`0x03DA0000`) has `_STA = 0` because `Epinephrine` (`epi_smmu.cxx`) owns the GPU SMMU directly. Therefore, **`EpiSmmu.sys` replaces `qcsmmu7325.sys` on `ACPI\QCOM0A09` (`MMU0`, and optionally `MMU1` if enabled)**. `qciommu.sys` (`ACPI\QCOM068F`) can be left disabled (`Start=4`) or replaced by a minimal no-op stub when `EpiSmmu` owns `MMU0`.

---

## A.2 Complete Spacewar SMMU Context Bank & StreamID (`SMR`/`S2CR`) Master Table

### Critical Live-Hardware Discovery: XBL/UEFI Pre-Populated `SMR[0..7]` (`CB0..CB6`) & `CB4` vs `CB8` Reuse [PROVEN-HW] [PROVEN-BIN]

Cross-referencing the live hardware register capture **`akatsuki/build/v148/w4b_live/AppsSmmuGr0.bin`** (identical to `v147/w4b0/AppsSmmuGr0.bin`) against **`qcsmmu7325.inf`** and **`qcsmmu7325.sys`** disassembly (`PopulateXBLEntries` @ `0x59870`, `ProgramStreamGroupForXBLAssignedContextBank` @ `0x59AF8`) reveals a **critical boot-time invariant**:

1. **Before Windows boots**, Qualcomm XBL / UEFI (`HALIOMMUDxe`) and `qhee`/TZ pre-configure **`SMR[0..7]` → `CB0..CB6`** for boot-critical DMA masters (**SDC1, SDC2, UFS0, MDP Display, USB0/URS0, USB1/URS1, Crypto**), with `S2CR.TYPE = 0` (`TRANSLATE`) pointing to Stage-1 Context Banks whose **`CB_SCTLR.M = 0` (Stage-1 Disabled = Identity/Bypass)**.
   - Proven live on `CB4` (`AppsSmmuMdpCb.bin`): `SCTLR = 0x000000E0` (`M=0`, Stage-1 disabled bypass), `TTBR0 = 0`, `TCR = 0`, `FSR = 0x00000400` (`FORMAT=2` AArch64, zero fault bits).
2. When `qcsmmu7325.sys` initializes `MMU0` (`SmmuInitHardware`), it **MUST first scan all 75 hardware `SMR[0..74]`/`S2CR[0..74]` pairs (`PopulateXBLEntries`)**.
   - Any stream already matched by an XBL-configured SMR (specifically **MDP `0x0900/0x0402` → `SMR[4]` / `CB4`**) is **REUSED in place (`CB4`)** instead of writing a duplicate SMR for `CB8`! Writing a second SMR matching `0x0900` would trigger an immediate **`SMCFCFG` Stream Match Conflict Fault** (since `sCR0.SMCFCFG = 1` on live hardware!) and hang display/bus DMA.
   - All remaining HLOS streams from `CTXI`/`S2CB` are placed into free SMR slots sequentially starting at **`SMR[8]`** (`SMR[8..60]` → `CB9..CB53`).
3. **`CB56..CB60`** (out of `IDR1.NUMCB = 61` banks, `0..60`) are **NOT** in `qcsmmu7325.inf` and are reserved for TZ / Hypervisor / Secure subsystems (`[UNVERIFIED ON LIVE HW]` exact owner of CB56..60 — **DO NOT TOUCH**).

### Master Table 1: APPS SMMU (`0x15000000`, `MMU0`, 75 SMRs, 61 CBs)

> **Mode Legend:**
> - **XBL-S1-Bypass:** Pre-installed by XBL/UEFI before Windows (`S2CR.TYPE=0` → CB with `SCTLR.M=0`). **NEVER overwrite SMR/S2CR; preserve or reuse CB.**
> - **HLOS-S1-Dynamic:** Programmed by SMMU driver into SMR/S2CR; boots with `SCTLR.M=0` (Stage-1 bypass) until client calls `VcmActivate` → `SCTLR.M=1` (Stage-1 AArch64 translation).
> - **HLOS-S1-Bypass-Only:** Mapped to Stage-1 CB with `SCTLR.M=0` permanently because Windows client uses physical addresses only (e.g., QUP UART/GSI, QDSS, Slimbus, USB Audio, WCN6750 WLAN during bring-up).
> - **TZ/Secure (`CP_*`):** Protected Content / Secure VM (`VMID != 0x04`: `0x10=CP_PIXEL`, `0x08=CP_B`, `0x40=CP_NP`). `SMR`/`S2CR` programmed in GR0, but **CB page / CBAR is TZ/Hyp-controlled** (`[UNVERIFIED ON LIVE HW]` whether EL1 writes to CB9/12/13/14/47 trap under `qhee` — do NOT touch CB registers from EL1 unless requested via secure VM flow).

| Live SMR Index | Live `SMR` (`V\|Mask\|SID`) | Live `S2CR` | CB # | INF Client / Name | VM ID | Subsystem / Device (`IORT.dsl` / `spacewar.dts`) | Translation Mode & Safety Policy |
|---:|---|---|---:|---|---|---|---|
| **0** | `0x800000C0` (`0x00C0`/`0x0000`) | `0x00000000` | **CB0** | *(XBL)* | HLOS | `sdhci@7c4000` (`SDC1`, eMMC; note `IORT.dsl` lists `0x0C00`, live HW & DTS use `0x00C0`) | **XBL-S1-Bypass** — **DO NOT MODIFY** |
| **1** | `0x80000100` (`0x0100`/`0x0000`) | `0x00000001` | **CB1** | *(XBL)* | HLOS | `sdhci@8804000` (`SDC2`, SD primary) | **XBL-S1-Bypass** — **DO NOT MODIFY** |
| **2** | `0x80000060` (`0x0060`/`0x0000`) | `0x00000002` | **CB2** | *(XBL)* | HLOS | `SDC2` secondary (`IORT.dsl` `\_SB.SDC2` #2) | **XBL-S1-Bypass** — **DO NOT MODIFY** |
| **3** | `0x80000080` (`0x0080`/`0x0000`) | `0x00000003` | **CB3** | *(XBL)* | HLOS | **`ufshc@1d84000` (`UFS0` — Windows boot disk!)** | **XBL-S1-Bypass** — **CRITICAL: NEVER TOUCH** |
| **4** | `0x84020900` (`0x0900`/`0x0402`) | `0x00000004` | **CB4** | `0x00` `MDP` *(INF CB8 aliased→CB4)* | `0x04` HLOS | **MDSS / MDP Display** (`0x0900, 0x0902, 0x0D00, 0x0D02`) | **XBL-S1-Bypass** (`SCTLR=0xE0` live!) — Reuse CB4; `Epinephrine` requires bypass (`SCTLR.M=0`) for Segment 2 direct scanout! |
| **5** | `0x800000A0` (`0x00A0`/`0x0000`) | `0x00000005` | **CB5** | *(XBL)* | HLOS | `hsusb@8c00000` (`URS1` secondary USB, disabled) | **XBL-S1-Bypass** — **DO NOT MODIFY** |
| **6** | `0x800000E0` (`0x00E0`/`0x0000`) | `0x00000005` | **CB5** | *(XBL)* | HLOS | **`ssusb@a600000` (`URS0` primary USB DWC3!)** | **XBL-S1-Bypass** — **CRITICAL: NEVER TOUCH** (breaks USB/KDNET!) |
| **7** | `0x801104E4` (`0x04E4`/`0x0011`) | `0x00000006` | **CB6** | *(XBL)* | TZ/HLOS | `qcrypto@1de0000` (Crypto Engine ICE/TZ) | **XBL-S1-Bypass** — **DO NOT MODIFY** |
| *(none)* | — | — | **CB7** | *(unmapped)* | — | Unused / Reserved gap | Do not allocate unless needed |
| *(aliased)* | *(skipped: matched SMR[4])* | — | **CB8** | `0x00` `S1_DISPLAY_HLOS` | `0x04` HLOS | INF target for MDP `0x0900/0x0402` → **reuses CB4!** | Never program duplicate SMR `0x0900/0x0402` |
| **8–9** | `0x80000901`, `0x80000D01` | `0x00000009` | **CB9** | `0x00` `S1_DISPLAY_CP_P` | `0x10` CP_PIXEL | MDSS Protected Display (`qcom,smmu_sde_sec_cb`) | **TZ/Secure** — SMR/S2CR only; do NOT write CB9 regs from EL1 |
| **10** | `0x80202180` (`0x2180`/`0x0020`) | `0x0000000A` | **CB10** | `0x04` `S1_VIDEO_HLOS` | `0x04` HLOS | **Venus Video** (`qcom,vidc/non_secure_cb`: `0x2180, 0x21A0`) | **HLOS-S1-Dynamic** (used by `EpiVenus` / `qcvidc`) |
| **11** | `0x80002187` (`0x2187`/`0x0000`) | `0x0000000B` | **CB11** | `0x04` `S1_VIDEO_HLOS_P` | `0x04` HLOS | Venus Video HLOS secondary (`0x2187`) | **HLOS-S1-Dynamic** |
| **12** | `0x80002183` (`0x2183`/`0x0000`) | `0x0000000C` | **CB12** | `0x04` `S1_VIDEO_CP_P` | `0x10` CP_PIXEL | Venus Secure Pixel (`secure_pixel_cb`) | **TZ/Secure** |
| **13** | `0x80042181` (`0x2181`/`0x0004`) | `0x0000000D` | **CB13** | `0x04` `S1_VIDEO_CP_B` | `0x08` CP_B | Venus Secure Bitstream (`0x2181, 0x2185`) | **TZ/Secure** |
| **14** | `0x80202184` (`0x2184`/`0x0020`) | `0x0000000E` | **CB14** | `0x04` `S1_VIDEO_INT` | `0x40` CP_NP | Venus Secure Non-Pixel (`0x2184, 0x21A4`) | **TZ/Secure** |
| **15** | `0x802020C0` (`0x20C0`/`0x0020`) | `0x0000000F` | **CB15** | `0x02` `S1_JPEG_HLOS` | `0x04` HLOS | JPEG Encoder (`\_SB.JPGE`: `0x20C0, 0x20E0`) | **HLOS-S1-Dynamic** |
| **16** | `0x80202000` (`0x2000`/`0x0020`) | `0x00000010` | **CB16** | `0x01` `S1_BPS_HLOS` | `0x04` HLOS | Camera BPS (`0x2000, 0x2020`) | **HLOS-S1-Dynamic** |
| **17** | `0x80002040` (`0x2040`/`0x0000`) | `0x00000011` | **CB17** | `0x01` `S1_CDM_HLOS` | `0x04` HLOS | Camera CPAS CDM (`0x2040`) | **HLOS-S1-Dynamic** |
| **18** | `0x80002062` (`0x2062`/`0x0000`) | `0x00000012` | **CB18** | `0x01` `S1_CAMERA_FW` | `0x04` HLOS | Camera ICP FW (`0x2062`) | **HLOS-S1-Dynamic** |
| **19** | `0x84E00800` (`0x0800`/`0x04E0`) | `0x00000013` | **CB19** | `0x01` `S1_CAMERA_HLOS` | `0x04` HLOS | **Camera IFE/VFE (`EpiCam`!)** (16 streams `0x800..0x8E0`, `0xC00..0xCE0` step `0x20`) | **HLOS-S1-Dynamic** (**PROVEN LIVE** via `EpiCam` `MMUI` client!) |
| **20–21** | `0x80202080`, `0x80002140` | `0x00000014` | **CB20** | `0x01` `S1_IPE_HLOS` | `0x04` HLOS | Camera IPE (`0x2080, 0x20A0, 0x2140`) | **HLOS-S1-Dynamic** |
| **22** | `0x80202100` (`0x2100`/`0x0020`) | `0x00000015` | **CB21** | `0x01` `S1_LRME_HLOS` | `0x04` HLOS | Camera LRME (`0x2100, 0x2120`) | **HLOS-S1-Dynamic** |
| **23** | `0x80001801` (`0x1801`/`0x0000`) | `0x00000016` | **CB22** | `0x07` `S1_AUDIO_1` | `0x04` HLOS | **Audio ADSP ION** (`\_SB.ADSP.ADCM`: `0x1801`, `qcadcm7325`) | **HLOS-S1-Dynamic** |
| **24** | `0x80001826` (`0x1826`/`0x0000`) | `0x00000017` | **CB23** | `0x07` `S1_AUDIO_SB` | `0x04` HLOS | Slimbus (`slim@3ac0000`: `0x1826`) | **HLOS-S1-Bypass-Only** (INF comment: uses PA only) |
| **25** | `0x8000180F` (`0x180F`/`0x0000`) | `0x00000018` | **CB24** | `0x07` `S1_AUDIO_USB` | `0x04` HLOS | USB Audio Offload (`\_SB.USBA`: `0x180F`) | **HLOS-S1-Bypass-Only** |
| **26–38** | `0x84201181`..`0x84201188`, `0x8420118B`..`0x8420118F` (mask `0x0420`) | `0x00000019`..`0x25` | **CB25–37** | `0x17` `S1_COMPUTE_0_1..13` | `0x04` HLOS | **CDSP FastRPC** (`\_SB.ARPC`, `qcadsprpc7325`: 13 domains × 4 SIDs each: `0x118x/11Ax/158x/15Ax`; note `0x1189` is secure cb9 and excluded!) | **HLOS-S1-Dynamic** |
| **39–41** | `0x80001803`, `0x80001804`, `0x80001805` | `0x00000026`..`0x28` | **CB38–40** | `0x17` `S1_ADSP_2..4` | `0x04` HLOS | ADSP FastRPC (`\_SB.ARPC`: `0x1803..0x1805`) | **HLOS-S1-Dynamic** |
| **42–46** | `0x80000480`..`0x80000484` | `0x00000029`..`0x2D` | **CB41–45** | `0x0B` `S1_IPA_*` | `0x04` HLOS | **IPA** (`\_SB.IPA`, `qcipa7325`: `GP=0x480`, `PERIPH_1=0x481`, `UC=0x482`, `PERIPH_2=0x483`, `PERIPH_3=0x484`) | **HLOS-S1-Dynamic** |
| **47–50** | `0x801104E6`, `0x800004F2`, `0x800104F8`, `0x800004FF` | `0x0000002E` | **CB46** | `0x0C` `S1_CRYPTO_USER` | `0x04` HLOS | Crypto NS (`qcedev`: `0x4E6/4E7/4F6/4F7`, `0x4F2`, `0x4F8/4F9`, `0x4FF`) | **HLOS-S1-Dynamic** |
| **51–53** | `0x800004F3`, `0x800104FC`, `0x800004FE` | `0x0000002F` | **CB47** | `0x0C` `S1_Crypto_CP_B` | `0x08` CP_B | Crypto Secure (`qcom_cedev_s_cb`: `0x4F3, 0x4FC/4FD, 0x4FE`) | **TZ/Secure** |
| **54–55** | `0x800004A0`, `0x800004C0` | `0x00000030` | **CB48** | `0x19` `S1_QDSS_ETR` | `0x04` HLOS | QDSS ETR (`\_SB.QDSS`: `0x4A0, 0x4C0`) | **HLOS-S1-Bypass-Only** |
| **56** | `0x80000123` (`0x0123`/`0x0000`) | `0x00000031` | **CB49** | `0x13` `S1_QUP_0_SE` | `0x04` HLOS | QUPv3_0 GENI SE (`0x9c0000`, `0x123`) | **HLOS-S1-Bypass-Only** |
| **57** | `0x80000136` (`0x0136`/`0x0000`) | `0x00000032` | **CB50** | `0x13` `S1_QUP_0_GSI` | `0x04` HLOS | QUPv3_0 GPI DMA (`0x900000`, `0x136`) | **HLOS-S1-Bypass-Only** |
| **58** | `0x80000043` (`0x0043`/`0x0000`) | `0x00000033` | **CB51** | `0x10` `S1_QUP_1_SE` | `0x04` HLOS | QUPv3_1 GENI SE (`0xac0000`, `0x043`) | **HLOS-S1-Bypass-Only** |
| **59** | `0x80000056` (`0x0056`/`0x0000`) | `0x00000034` | **CB52** | `0x10` `S1_QUP_1_GSI` | `0x04` HLOS | **QUPv3_1 GPI DMA (`QGP1` `0xa00000`, `0x056`)** | **HLOS-S1-Bypass-Only** |
| **60** | `0x80011C00` (`0x1C00`/`0x0001`) | `0x00000035` | **CB53** | `0x11` `S1_PCIE_0` (WLAN) | `0x04` HLOS | **WCN6750 Wi-Fi (`\_SB.WPSS.QWLN`, `qcwlan7325`: `0x1C00, 0x1C01`)** | **HLOS-S1-Bypass-Only / Dynamic** (INF comment: S1 disabled for BU; `qcwlan7325` queries `MMUI v2`!) |
| **61–62** | `0x00000000` (`V=0` in live dump!) | `0x00000036`..`0x37` | **CB54–55** | `0x17` `S1_ADSP_5..6` | `0x04` HLOS | ADSP FastRPC (`0x1806, 0x1807`) | **HLOS-S1-Dynamic** (SMR valid bit cleared in live snapshot `[UNVERIFIED ON LIVE HW]` why V=0) |
| **63–74** | `0x00000000` (`V=0`) | `0x000200FF` (`FAULT`) | **CB56–60** | *(unassigned in INF)* | TZ/Hyp | Free SMR slots (63..74) & TZ/Hyp-reserved banks (56..60) | **DO NOT TOUCH CB56..60** |

### Master Table 2: GPU / KGSL SMMU (`0x03DA0000`, `MMU1`, 6 SMRs, 7 CBs)

| INF / `EpiSmmu` SMR | SID / Mask | CB # | INF Client / Name | VM ID | Owner on Spacewar | Live HW Status |
|---:|---|---:|---|---|---|---|
| `SMR[0]` (`Epinephrine` W-2b: `SMR[0]`→CB1) | `0x0000` / `0x0400` | **CB0** | `0x03` `S1_GPU` (`gfx3d_user`) | `0x04` HLOS | **`Epinephrine` (`epi_smmu.cxx`)** owns directly in DSDT v34+ (`MMU1._STA=0`) | **[PROVEN-HW]** 36-bit TTBR0 + high 32-bit TTBR1 split tables (`TCR=0xA020201C`) |
| — | `0x0002` / `0x0400` | **CB1** | `0x03` `S1_GPU_P` (`gfx3d_secure`) | `0x10` CP_PIXEL | *(In `Epinephrine` W-2b, CB1 is used for GMU SID `0x0005/0x0400`)* | **[PROVEN-HW]** Direct EL1 RW works on `CB0` & `CB1`! |
| `SMR[2]` | `0x0001` / `0x0400` | **CB2** | `0x03` `S1_GPU_LPAC` (`gfx3d_lpac`) | `0x04` HLOS | `Epinephrine` shares CB0 for SIDs 0 & 1 | **[PROVEN-HW]** `SMR[1..2]` writable from EL1 |
| — | `0x0004` / `0x0400` | **CB3** | `0x03` `S1_GPU_ECP` | `0x04` HLOS | Unused on Spacewar | `[UNVERIFIED ON LIVE HW]` |
| `SMR[0]` | `0x0005` / `0x0400` | **CB4** | `0x03` `S1_GPU_ECP_FW` (GMU CM3) | `0x04` HLOS | GMU CM3 (`0x0005/0x0400`) | **[PROVEN-HW]** Works via `Epinephrine` CB0/CB1 |

---

## A.3 Exact `qcsmmu7325.sys` `MMUI` / `Vcm*` Query Interface Contract [PROVEN-BIN]

Every Qualcomm client driver on Spacewar discovers the SMMU via `IoGetDeviceInterfaces(&GUID_MMU0_CLASS, ...)` and issues **`IRP_MJ_PNP` / `IRP_MN_QUERY_INTERFACE`**.

### Device Interface Class GUIDs & Query Interface Versions

| Role | GUID | `Size` | `Version` | Consumers in `woa-kodiak` & OSS [PROVEN-BIN] |
|---|---|---:|---:|---|
| **MMU0 Device Class** (APPS SMMU) | `{36079AE4-78E8-452D-AF50-0CFF78B2F1CA}` | — | — | `EpiCam`, `qccamavs7325`, `qccamjpege7325`, `qcwlan7325`, `qcipa7325`, `qcadcm7325`, `qcadsprpc7325`, `qcdxkm7325` |
| **MMU1 Device Class** (GPU SMMU) | `{9833C712-3292-4FFB-B0F4-2BD20E1F7F66}` | — | — | `qcdxkm7325` (unused when `Epinephrine` owns `0x03DA0000`) |
| **`MMUI` Query Interface v0** | `{B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}` | `0x190` | `0` | **`EpiCam`**, `qccamavs7325`, `qccamjpege7325`, `qcdxkm7325` |
| **`MMUI` Query Interface v1** | `{FBF4F730-5D06-4B12-A3E3-83BD94ED1A45}` | `0x198` | `1` | `qcdxkm7325` (adds `+0x190`, returns `STATUS_NOT_SUPPORTED` `0xC00000BB` in `qcsmmu7325`) |
| **`MMUI` Query Interface v2** | `{C178BD17-15DC-4145-A907-61327EC6284D}` | `0x1A0` | `2` | **`qcwlan7325`**, **`qcipa7325`**, **`qcadcm7325`**, **`qcadsprpc7325`**, `qcdxkm7325` (adds `+0x198` `SetStateEx(ctx, on, flags)`) |

> **CRITICAL FOR `EpiSmmu.sys`:** `EpiSmmu.sys` **MUST support ALL THREE Query Interface GUIDs (v0 `0x190`, v1 `0x198`, v2 `0x1A0`)**, because `EpiCam` queries **v0 (`0x190`)** while `qcwlan7325` (Wi-Fi), `qcadcm7325` (Audio), `qcadsprpc7325` (FastRPC), and `qcipa7325` query **v2 (`0x1A0`)**!

### Exact `BankRecord` & `BankList` ABI (`GetContextBankConfig`) [PROVEN-BIN]

```c
#define MMUI_TAG 0x49554D4DUL /* 'MMUI' */
#define MMUI_MAX_BANKS 12     /* sizeof(BankList) == 0x128 */

typedef struct _SMMU_BANK_RECORD {
    UCHAR Bank;        /* +0x00: Hardware Context Bank index (e.g., 19 for Camera, 4 for MDP, 53 for WLAN) */
    UCHAR Pad[7];
    PVOID Handle;      /* +0x08: Opaque CB handle passed to VcmAssoc() */
    ULONG Flags;       /* +0x10: VM/capability flags (VMID bits etc.) */
    ULONG Reserved;    /* +0x14 */
} SMMU_BANK_RECORD;    /* sizeof == 0x18 */

typedef struct _SMMU_BANK_LIST {
    ULONGLONG Count;                        /* +0x00: Number of valid entries */
    SMMU_BANK_RECORD Record[MMUI_MAX_BANKS];/* +0x08..+0x127 (qcsmmu zeroes full 0x128 bytes) */
} SMMU_BANK_LIST;                           /* sizeof == 0x128 */
```

### Complete 47-Slot `MMUI` Vtable Layout (`0x000..0x19F`) [PROVEN-BIN]

Extracted directly from `qcsmmu7325.sys` RVAs `0x7700..0x7CF8` and `smmu_client.hxx` / `report_qcdx_smmu.md`:

| Offset | Field / Method | `qcsmmu7325` RVA | Internal Target | Verified Signature / Semantics |
|---:|---|---|---|---|
| `+0x000` | `USHORT Size` | — | — | `0x190` (v0), `0x198` (v1), `0x1A0` (v2) |
| `+0x002` | `USHORT Version` | — | — | `0` (v0), `1` (v1), `2` (v2) |
| `+0x008` | `PVOID Context` | — | — | SMMU device context pointer (`DeviceExtension`) |
| `+0x010` | `InterfaceReference` | `0x07760` | — | `VOID (*)(PVOID Context)` |
| `+0x018` | `InterfaceDereference` | `0x07800` | — | `VOID (*)(PVOID Context)` |
| `+0x020` | `ULONG Tag` | — | — | `0x49554D4D` (`'MMUI'`) |
| `+0x028` | **`SetState`** | `0x36450` | `0x34EC8` | `NTSTATUS (*)(PVOID Context, BOOLEAN On)` — votes SMMU TCU clocks (`PoFxActivateComponent` / `PoFxIdleComponent`) |
| `+0x030` | **`GetContextBankConfig`** | `0x366D0` | `0x34D50` | `NTSTATUS (*)(PVOID Context, ULONG ClientId, SMMU_BANK_LIST* Out)` — returns all CB handles for `ClientId` (`0x00`=MDP, `0x01`=VFE/Camera, `0x04`=Video, `0x07`=Audio, `0x11`=WLAN, `0x17`=FastRPC, etc.) |
| `+0x038` | `GetContextBankConfigEx` / FaultCB | `0x389D0` | `0x35EC0` | Fault handler registration / extended config |
| `+0x040` | `UnregisterFaultCb` | `0x38B20` | `0x36100` | Companion to `+0x038` |
| `+0x048` | `GetBankBase/Id` | `0x36810` | `0x1B970` | Helper query |
| `+0x050` | **`VcmCreate`** | `0x368B0` | `0x2B130` | `PVOID (*)(ULONGLONG Start, ULONGLONG Size, ULONG Flags)` — **no `Context` arg!** Allocates VCM (IOVA allocator + 4KB page-table root). Any `Start < 0x02000000` is accepted; first allocation begins at `Start`. |
| `+0x058` | **`VcmFree`** | `0x369F0` | `0x2B870` | `NTSTATUS (*)(PVOID Vcm)` — frees VCM & page tables (must be disassociated & unreserved) |
| `+0x060` | **`VcmReserve`** | `0x36B20` | `0x2C3A0` | `PVOID (*)(PVOID Vcm, ULONGLONG Size, ULONG Flags)` — reserves aligned IOVA range (`Flags=0x1E1` = RW, non-cached, etc.) |
| `+0x068` | `VcmReserveAt` | `0x36C60` | `0x2C3A0` | Fixed-IOVA variant of `VcmReserve` |
| `+0x070` | `VcmReserveAlign` | `0x36DB0` | `0x2CB30` | Custom-alignment reservation |
| `+0x078` | **`VcmUnreserve`** | `0x36F00` | `0x2D350` | `NTSTATUS (*)(PVOID Reservation)` — releases IOVA range |
| `+0x080` | `VcmReserveQuery` | `0x37030` | `0x2D968` | Query reservation properties |
| `+0x088` | `VcmSetAttr` | `0x37170` | `0x2DCC0` | Modify mapping attributes |
| `+0x090` | **`VcmBack`** | `0x372A0` | `0x2DF28` | `NTSTATUS (*)(PVOID Reservation, PMDL Mdl)` — writes LPAE L3 leaf PTEs for `Mdl` pages + TLBI/TLBSYNC if active |
| `+0x098` | **`VcmUnBack`** | `0x37520` | `0x2EFF0` | `NTSTATUS (*)(PVOID Reservation)` — clears PTEs + TLBI/TLBSYNC |
| `+0x0A0` | **`VcmAssoc`** | `0x37650` | `0x2F6A0` | `PVOID (*)(PVOID Vcm, PVOID BankHandle, ULONG Flags)` — associates VCM with a Context Bank |
| `+0x0A8` | **`VcmDisassoc`** | `0x37790` | `0x2FEA8` | `NTSTATUS (*)(PVOID Assoc)` — disassociates VCM from CB |
| `+0x0B0` | **`VcmActivate`** | `0x378C0` | `0x302B0` | `NTSTATUS (*)(PVOID Assoc)` — programs `CBAR`/`CBA2R`/`TCR`/`TCR2`/`MAIR0`/`TTBR0`, TLBI+sync, sets **`SCTLR.M = 1`** |
| `+0x0B8` | **`VcmDeactivate`** | `0x379F0` | `0x30640` | `NTSTATUS (*)(PVOID Assoc)` — clears **`SCTLR.M = 0`**, TLBI+sync (`TTBR0`/`TCR` may retain values) |
| `+0x0C0` | **`VcmGetDevAddr`** | `0x37B20` | `0x309D0` | `ULONGLONG (*)(PVOID Reservation)` — returns mapped IOVA, or **`1` (`kNoAddress`)** on failure |
| `+0x0C8..0x0D8` | `VcmGetPhysAddr` / `VcmMapPhys` | `0x37C50..0x37ED0` | `0x30C00..0x316D0` | Physical address lookup & combined reserve/map helpers |
| `+0x0E0` | **`VcmAllocAndMap`** | `0x38010` | `0x316D0` | `PVOID (*)(PVOID Vcm, SIZE_T Size, ULONG AlignShift, ULONG Flags)` — used by `qcdxkm7325` (`report_qcdx_smmu.md`); rounds to 4K, optional guard page (`EnableGuardPages`), reserves IOVA & allocates/maps |
| `+0x0E8..0x160` | Extended VCM / SGL / Secure / Cache / Domain Ops | `0x38160..0x39530` | `0x31F30..0x1DA80` | Unmap/free, scatter-gather list backing (`+0x150`), domain queries (`+0x158/+0x160` share `0x1DA80`) |
| `+0x170..0x178` | Stubs (return `0`) | `0x39660` | — | Legacy no-op slots |
| `+0x180` | **`IsIommu`** | `0x39690` | — | `BOOLEAN (*)(VOID)` — **MUST return `FALSE` (`0`)** (`EpiCam` checks `IsIommu() == 0`!) |
| `+0x188` | `VcmGetCapabilities` | `0x396A0` | `0x2ABA8` | Capability query |
| `+0x190` | *(v1+ only)* | `0x397D0` | — | Returns `STATUS_NOT_SUPPORTED` (`0xC00000BB`) in `qcsmmu7325.sys` |
| `+0x198` | **`SetStateEx`** *(v2 only)* | `0x36590` | `0x35000` → `0x1ACC8` | `NTSTATUS (*)(PVOID Context, BOOLEAN On, ULONG Flags)` — used by v2 clients (`qcwlan7325`, `qcadcm7325`, `qcadsprpc7325`, `qcipa7325`) |

> **Client Call Sequence Verified by `EpiCam` (`smmu_client.hxx`):**
> `Open` → `QueryInterface(v0/v2)` → `IsIommu()==0` → `GetContextBankConfig(client)` → `VcmCreate` → `VcmAssoc(vcm, bank, 0)` → `SetState(TRUE)` → `VcmActivate(assoc)` → `VcmReserve` → `VcmBack(res, mdl)` → `VcmGetDevAddr(res)` → *(DMA active)* → `VcmUnBack` → `VcmUnreserve` → `VcmDeactivate` → `SetState(FALSE)` → `VcmDisassoc` → `VcmFree` → `Dereference`.

---

## A.4 ARM64 LPAE Page Tables, Registers & TLBI Requirements

Based on live `AppsSmmuGr0.bin` (`IDR2 = 0x5111`), `spacewar.dts` (`qcom,use-3-lvl-tables`), `epi_smmu.cxx` (live-proven on `0x03DA0000`), and `qcsmmu7325.sys` (`report_qcdx_smmu.md`):

### 1. Address Space & Page Table Format (AArch64 Stage-1, 4 KiB Granule)
- **Hardware limits (APPS SMMU `IDR2 = 0x5111`):** `IAS = 1` (36-bit IPA/IOVA), `OAS = 1` (36-bit PA, `< 64 GiB`), `UBS = 1` (36-bit VA/IOVA), `PTFSV8_4KB = 1`, `PTFSV8_64KB = 1`.
- **3-level LPAE tables (`L1 → L2 → L3`, 4 KiB each, 512 × 64-bit descriptors per page):**
  - Covers 36-bit or 32-bit IOVA (`T0SZ = 32` for 32-bit `[0, 4 GiB)` with 4 L1 entries of 1 GiB each; `T0SZ = 28` for 36-bit `[0, 64 GiB)` with 64 L1 entries of 1 GiB each). Note `qcsmmu7325.sys` allocates a 4 KiB table per level on demand via `MmAllocateContiguousMemorySpecifyCache(0x1000, 0, -1, 0, CacheType)` (`EnablePtCaching=1` → `MmCached` when `CTTW=1` coherent walk is enabled, or `MmNonCached` for strict non-coherent safety).
  - **Table descriptor (L1/L2):** `PA | 0x3 | (1ULL << 63)` (`Valid | Table | NSTable`).
  - **Leaf 4 KiB page descriptor (L3):**
    - Bits `[1:0] = 3` (Valid Page), `[4:2] = AttrIndx` (`0` = Normal Non-Cacheable `MAIR=0x44`, or `1` = Normal WB-RWA `MAIR=0xFF` when `EnableIOCoherentPTW=1` and client requests cached), `[5] = NS (1)`, `[7:6] = AP` (`00`=Priv RW, `01`=RW all, `10`=Priv RO, `11`=RO all), `[9:8] = SH` (`10`=Outer Shareable, `11`=Inner Shareable for coherent), `[10] = AF (1)`, `[11] = nG (1)` (non-global so `TLBIASID` invalidates leaves!).
    - Note `EpiCam` passes `Flags = 0x1E1` (`RW`, non-cached). Exact `qcsmmu` flag bits must be decoded per client before Stage 2 (`[UNVERIFIED ON LIVE HW]` for non-camera clients like `qcwlan7325`/`qcadcm7325` — verify via Stage 0/1 logging shim!).
- **Memory barriers & cache maintenance:**
  - If page-table pages use `MmNonCached` (`EnablePtCaching=0`): issue `dsb ishst` (`KeMemoryBarrier()`) after writing PTEs before TLBI/DMA.
  - If page-table pages use `MmCached` (`EnablePtCaching=1`, matching `qcsmmu7325.inf` + `IDR0.CTTW=1`): APPS SMMU supports coherent table walks (`CTTW=1` in live `IDR0=0x4C017E4B`, `dma-coherent` in `spacewar.dts:19292`), so `TCR.IRGN0/ORGN0 = WB-RWA`, `SH0 = ISH` eliminates software cache flush; still issue `dsb ishst` before `TLBI`.

### 2. Per-Context-Bank Register Programming (`CB_BASE + cb * 0x1000`)
1. **Disable CB first:** `CB_SCTLR (+0x000) = 0`.
2. **Global Bank Attributes (GR1 `+0x1000`):**
   - `GR1_CBA2R(cb) (+0x1800 + 4*cb)`: bit `0` (`VA64 = 1`) for AArch64 format.
   - `GR1_CBAR(cb) (+0x1000 + 4*cb)`: `TYPE[17:16] = 1` (Stage-1 with Stage-2 bypass), `VMID[7:0] = cb + 1` (unique non-zero VMID), `BPSHCFG[9:8] = 3` (NSH) or `0x1F300` (as proven in `epi_smmu.cxx`).
   - `CB_ACTLR (+0x004)` (Optional performance tuning from `spacewar.dts:19294` `qcom,actlr`):
     - Camera (`0x800/0x24E1`, `0x2000/0x163`, `0x2080/0x461`, `0x2100/0x161`): `ACTLR = 0x001` (`CMTLB=1`)
     - MDP (`0x900/0x407`) & Video (`0x2180/0x27`): `ACTLR = 0x103` (`CMTLB=1, CPRE=1, PREFETCH=1`)
     - CDSP (`0x1000/0x7FF`): `ACTLR = 0x303` (`CMTLB=1, CPRE=1, PREFETCH=3`)
     - GPU (`0x000/0x7FF`): `ACTLR = 0x32B`
3. **Translation Control & Memory Attributes (write `TCR` before `TTBR0`!):**
   - `CB_TCR2 (+0x010)`: `SEP[17:15]=7` (no upper sign-ext), `PASIZE[2:0]=1` (36-bit PA), `AS[4]=1` (16-bit ASID) → e.g. `0x00038011`. *(Live quirk on GPU SMMU: mask bits `0x60` on readback.)*
   - `CB_TCR (+0x030)`: `T0SZ[5:0]=32` (`0x20`, 32-bit IOVA) or `28` (`0x1C`, 36-bit IOVA), `EPD1[23]=1` (disable TTBR1 for single-table APPS CBs), `TG0[15:14]=0` (4 KB), `SH0[13:12]` (`2`=OSH for NC / `3`=ISH for coherent), `ORGN0[11:10]`, `IRGN0[9:8]`.
   - `CB_MAIR0 (+0x038)`: `0x0000FF44` (`Idx0 = 0x44` Normal NC, `Idx1 = 0xFF` Normal WB-RWA, `Idx2 = 0x00` Device-nGnRnE); `CB_MAIR1 (+0x03C) = 0`.
   - `CB_TTBR0 (+0x020/+0x024)`: `RootPa | ((ULONGLONG)Asid << 48)` (use `Asid = cb + 1`).
4. **Mandatory TLBI + Sync Sequence:**
   ```c
   KeMemoryBarrier();                                     // dsb ishst
   WRITE_REGISTER_ULONG(cb + 0x610, Asid);                // CB_TLBIASID (or +0x600 CB_TLBIVA for single page)
   WRITE_REGISTER_ULONG(cb + 0x7F0, 0xFFFFFFFFUL);        // CB_TLBSYNC
   for (ULONG i = 0; i < 1000; ++i) {
       if ((READ_REGISTER_ULONG(cb + 0x7F4) & 1UL) == 0)  // CB_TLBSTATUS.SACTIVE == 0
           break;
       KeStallExecutionProcessor(10);                     // 10 ms max timeout
   }
   KeMemoryBarrier();
   ```
   *(On TLB sync timeout: NEVER free page tables or collapse clocks! Log `TCU` / `CB_FSR` and retain mappings until device reset — proven safety discipline from `epi_smmu.cxx` and `arm-smmu-qcom.c`.)*
5. **Enable Translation (`VcmActivate`):**
   - `CB_SCTLR (+0x000) = 0x00001127` (`ASIDPNE | HUPCF | CFRE | AFE | TRE | M`, with `CFIE=0` unless fault ISR wired, `CFCFG=0` **stall-on-fault DISABLED** matching `EnableSMMUStallOnFault=0` in `qcsmmu7325.inf`!).
   - On `VcmDeactivate`: clear `SCTLR.M = 0` (`WRITE_REGISTER_ULONG(cb + 0x000, sctlr & ~1UL)`), then run `TLBIASID` + `TLBSYNC`.

---

## A.5 EL2 Hypervisor (`qhee`), TrustZone (`TZ_WONCE`) & SCM Safety Constraints

| Register / Operation | Direct AP EL1 MMIO Access? | Evidence & Safety Rule |
|---|---|---|
| **`sCR0` (`+0x000`)** | **NO — READ-ONLY!** | `epi_smmu.cxx` never writes `sCR0` on GPU SMMU; `sCR0` is configured by TZ/XBL (`0x00200402` APPS / `0x002C0406` GPU). Writing `sCR0` on Qualcomm SMMU-500 is trapped/ignored or faults under `qhee`. |
| **`sACR` (`+0x010`)** | **Restricted (`qsmmuv500_cfg_probe`)** | `arm-smmu-qcom.c:1825` notes non-secure `sACR` is only writable if permitted by secure `sACR` (`ARM_MMU500_ACR_CACHE_LOCK`). Do not rely on writing `sACR`. |
| **XBL-Pinned `SMR[0..7]` & `S2CR[0..7]` (`CB0..CB6`)** | **DO NOT WRITE!** | Live `AppsSmmuGr0.bin` + `qcsmmu7325.sys` `PopulateXBLEntries` prove `SMR[0..7]` own boot-critical **UFS0 (`CB3`), USB0 (`CB5`), MDP (`CB4`), SDC1/2 (`CB0..2`), Crypto (`CB6`)**. Overwriting them crashes Windows storage/USB/display immediately. |
| **HLOS `SMR[8..60]` & `S2CR[8..60]` (`CB9..CB53`)** | **YES — Direct EL1 MMIO (Zero SCM/HVC!)** | `qcsmmu7325.sys` contains **0 `SMC` and 0 `HVC` instructions** [PROVEN-BIN] and directly writes `SMR[8..60]`/`S2CR[8..60]` during `SmmuInitHardware` (confirmed in live `AppsSmmuGr0.bin`). |
| **HLOS Context Banks (`CB10,11,15..46,48..53`)** | **YES — Direct EL1 MMIO** | `CB19` (Camera) proven live via `EpiCam` + `qcsmmu7325`; GPU `CB0`/`CB1` proven live via `Epinephrine` `epi_smmu.cxx`. `[UNVERIFIED ON LIVE HW]` for direct `EpiSmmu` writes to `CB22..53` — must validate CB-by-CB in Stage 1. |
| **Secure Context Banks (`CB9, 12, 13, 14, 47`) & `CB56..60`** | **NO — TZ / Hyp Owned!** | Marked `qcom,secure-context-bank` in `spacewar.dts` and `VM = 0x10/0x08/0x40` in `qcsmmu7325.inf`. Managed by TZ (`qhee` hyp-assign). EL1 writes may trap/bugcheck (`[UNVERIFIED ON LIVE HW]` — strictly never touch from `EpiSmmu`). |
| **SCM Calls (`QCOM_SCM_SMMU_*` / `qcom_scm_io_readl`)** | **NOT required for normal operation!** | `arm-smmu-qcom.c` only uses `qcom_scm_qsmmu500_wait_safe_toggle(0)` on SDM845 (`qcom_sdm845_smmu500_reset`) and `qcom_scm_io_readl` strictly inside TLB-timeout debug dumps (`qsmmuv500_tlb_sync_timeout`). **`qcsmmu7325.sys` makes ZERO SCM/HVC calls** (`SMC=0, HVC=0`). |
| **PEP TCU Clock (`gcc_hlos1_vote_mmu_tcu_clk`)** | **Required before GR0/CB MMIO** | `SMMC.bin` binds `\_SB.MMU0` to `gcc_hlos1_vote_mmu_tcu_clk` via `PEP0`. `EpiSmmu.sys` must register with `PoFxRegisterDevice` (1 component) or hold PEP D0 active before accessing `0x15000000` (and verify clock status before MMIO). |

---

# PART B — USB DWC3 Role-Switch (`URS`), PHY Filters & UCSI (`EpiUcsi.sys` + `EpiUsbPhyFilter.sys`)

## B.1 Complete Spacewar USB Hardware, PHY & ACPI Map [PROVEN-BIN] [PROVEN-HW]

> **Clarification on `ACPI\QCOM0A08`:** In Spacewar's `DSDT.dsl:18106`, **`ACPI\QCOM0A08`** is **`Device (RMAT)`** (RemoteFS/Modem AT), **NOT** USB! The actual Spacewar USB/Type-C/PMIC ACPI devices are:

| Hardware Block / ACPI Node | `_HID` / `_CID` / `_ADR` | MMIO Base / Size | IRQs (GIC INTID / DT SPI) | Current Driver | Role & Hardware Reality on Nothing Phone (1) |
|---|---|---|---|---|---|
| **Primary USB3 DWC3 + QSCRATCH** (`ssusb@a600000` / `\_SB.URS0`) | `ACPI\QCOM0A8B` / `_CID PNP0CA1` | `0x0A600000` / `0xFFFFF` (DWC3 core `+0x0000..0xE000`, QSCRATCH wrapper **`+0xF8800` = `0x0A6F8800`**) | Child `USB0` (`_ADR=0`): `0xA5` (SPI `0x85` DWC3), `0xA2` (SPI `0x82` pwr_evnt), `0x211, 0x20F, 0x20E` (PDC PHY wake). Child `UFN0` (`_ADR=1`): `0xA5, 0xA2` | **Inbox `UrsSynopsys.sys`** (`UrsCx`) | Dual-role controller (SID `0x00E0` → APPS SMMU `CB5` bypass). Enumerates `URS\QCOM0A8B&HOST` (`USB0`) and `URS\QCOM0A8B&FUNCTION` (`UFN0`). **`_DEP`: `PEP0`, `UCS0`!** |
| **USB Host Child (`\_SB.URS0.USB0`)** | `URS\QCOM0A8B&HOST` | Inherited `0x0A600000` | `0xA5, 0xA2, 0x211, 0x20F, 0x20E` | **Inbox `usbxhci.sys`** + Lower Filter **`QcXhciFilter7325.sys`** | xHCI Host mode (OTG). `_DSM {ce2ee385-...}` fn 2=0, 3=0, 4=2. `PHYC` returns empty package `{}`. |
| **USB Function Child (`\_SB.URS0.UFN0`)** | `URS\QCOM0A8B&FUNCTION` | Inherited `0x0A600000` | `0xA5, 0xA2` | **Inbox `ufxsynopsys.sys`** + Lower Filter **`QcUsbFnSsFilter7325.sys`** (`Start=0`) | USB Gadget / Device mode (MTP, KDNET-EEM, Mass Storage). `_DSM {fe56cfeb-...}` fn1=`0x20`; `_DSM {18de299f-...}` fn1=`0x39`. `PHYC` empty `{}`. |
| **HS USB 2.0 Femto v2 PHY** (`hsphy@88e3000`) | *(mapped by filters & UCS0)* | **`0x088E3000` / `0x114`** (EUD enable `0x088E2000/4`) | PDC `dp/dm_hs_phy_irq` | `QcXhciFilter` + `QcUsbFnSsFilter` | **CRITICAL:** Nothing Phone (1) USB-C port is **USB 2.0 High-Speed ONLY** (no SuperSpeed TX/RX lanes, no DP Alt-Mode wired [PROVEN-HW]). Tuning from `spacewar.dts:19081`: `qcom,param-override-seq = <0xe6 0x6c, 0x0b 0x70, 0x14 0x74>`. |
| **SS USB3 QMP DP Combo PHY** (`ssphy@88e8000`) | *(mapped by UCS0)* | `0x088E8000` / `0x3000` | PDC `ss_phy_irq` | `qcusbcucsi7325.sys` | Present in SoC silicon, **physically unwired on Nothing Phone (1) PCB** (`USB 2.0 only`). |
| **Secondary USB (`hsusb@8c00000` / `\_SB.USB1`)** | `ACPI\QCOM0AA1` (`_STA=0`) | `0x08C00000` / `0xFFFFF` | `0x112, 0x111, 0x20D, 0x20C` | Disabled | Disabled in BOTH `spacewar.dts` (`status="disabled"`) and `DSDT.dsl` (`_STA=0`). |
| **Qualcomm Type-C MUX/Power (`\_SB.UCS0`)** | **`ACPI\QCOM0AA4`** | Maps `0x00100000` (GCC), `0x088E0000` (PHYs), `0x0A600000` (USB0), `0x08C00000` (USB1) | `GpioIo` pin `0x23` (GPIO 35!) | **`qcusbcucsi7325.sys`** (currently disabled `Start=4` in `fix_ucsi_breaks_touch.bat`!) | **NOT a `UcmUcsiCx` driver!** Loads `UCS0.bin` PEP power/clocks, evaluates `MUXV`/`CCVL`/`DPVL`/`HPDM`/`HPDI`, exports custom DP/XHCI query interfaces (`{86261f2e-...}`, `{bc289d6f-...}`). **Wait:** `URS0._DEP` lists `\_SB.UCS0`, so replacing `qcusbcucsi7325.sys` with **`EpiUcsi.sys` on `ACPI\QCOM0AA4`** simultaneously satisfies `URS0._DEP` AND brings up native Windows `UcmUcsiCx`! |
| **PMIC GLINK Router (`\_SB.PMGK`)** | **`ACPI\QCOM0A8E`** | GLINK SMEM (`PMIC_RTR_ADSP_APPS`) | GLINK LPASS | **`EpiPmicGlink.sys`** (PROVEN LIVE OSS replacement!) | Owns `PMIC_RTR_ADSP_APPS` channel to ADSP `charger_pd`. Exposes `{bc8ef524-7dd5-4b44-8846-078f3f43febc}` UCSI mailbox IOCTLs (`0x80330FA0` / `0x80330FA4`) + `qcabd` `PMGK.UCSI` region. |
| **Missing ACPI UCSI Node (`\_SB.UCSI`)** | `ACPI\PNP0CA0` *(ABSENT!)* | — | — | *(None — inbox `UcmUcsiAcpiClient.sys` never loads!)* | `DSDT.dsl:208-211` has `External(_SB_.UCSI)` and `PMGK.USBN` calls `Notify(\_SB.UCSI, 0x80)`, but no `Device(UCSI)` exists in DSDT! |

---

## B.2 `EpiPmicGlink` ADSP UCSI Transport Protocol [PROVEN-HW] [PROVEN-BIN]

Already proven live on Nothing Phone (1) in `spacewar-port/src/pmic/` (`pmic_proto.hxx`, `pmic_link.hxx`, `pmic_driver.cxx`) and matching mainline Linux `drivers/usb/typec/ucsi/ucsi_glink.c`:

### Wire Format over `PMIC_RTR_ADSP_APPS` (`EPI_GLINK_EDGE_LPASS`)

All messages begin with a 12-byte little-endian `pmic_glink_hdr { uint32_t owner; uint32_t type; uint32_t opcode; }`:
- **`owner = 0x800B`** (`kUcsi`, **NOT** `0x800E`), **`type = 1`** (`kTypeRequest` req/resp) or **`2`** (`kTypeNotify` async indication).

| Opcode | Name | Direction | Total Size | Payload Layout (after 12-byte header) |
|---:|---|---|---:|---|
| **`0x11`** | `UCSI_READ_BUFFER_REQ` (`kOpUcsiRead`) | AP → ADSP | 12 B | *(none)* |
| **`0x11`** | `UCSI_READ_BUFFER_RESP` | ADSP → AP | **64 B** | `uint8_t buf[48]` (`+12..+59`, 48-byte UCSI 1.x `UCSI_DATA_BLOCK`) + `uint32_t ret_code` (`+60`, `0` = success) |
| **`0x12`** | `UCSI_WRITE_BUFFER_REQ` (`kOpUcsiWrite`) | AP → ADSP | **64 B** | `uint8_t buf[48]` (`+12..+59`, 48-byte `UCSI_DATA_BLOCK`) + `uint32_t reserved` (`+60`, `0`) |
| **`0x12`** | `UCSI_WRITE_BUFFER_RESP` | ADSP → AP | **16 B** | `uint32_t ret_code` (`+12`, `0` = success) |
| **`0x13`** | `UCSI_NOTIFY_IND` (`kOpUcsiNotify`) | ADSP → AP (`type=2`) | **24 B** | `uint32_t notification` (`+12`), `uint32_t receiver` (`+16`, **only `receiver == 0` is for AP/OS!**), `uint32_t reserved` (`+20`) |

### Existing `EpiPmicGlink.sys` IOCTL Contract (`{bc8ef524-7dd5-4b44-8846-078f3f43febc}`) [PROVEN-HW]

- **`0x80330FA0` (`kUcsiWrite`)**: In = 48 bytes (`UCSI_DATA_BLOCK`), Out = 0 bytes. Sends `kOpUcsiWrite` (`0x12`). If ADSP is disconnected and `box[8] == 0x01` (`PPM_RESET`), sets `ResetWanted = true` and returns `STATUS_SUCCESS`.
- **`0x80330FA4` (`kUcsiRead`)**: **In = 4 bytes (`ULONG length = 48`)**, Out = 48 bytes (`UCSI_DATA_BLOCK`). Sends `kOpUcsiRead` (`0x11`). *(Always pass the 4-byte length input for compatibility with both `EpiPmicGlink` and `qcpmicglink`!)*
- **Missing Piece for Event-Driven `EpiUcsi.sys` (Recommended Small Addition to `EpiPmicGlink.sys`):**
  Currently, when `EpiPmicGlink::OnNotify` receives `kOpUcsiNotify` (`owner=0x800B, opcode=0x13, receiver==0`), `EvtUsbWork` only calls ACPI `PMGK.USBN(0x80)` — which goes to the non-existent `\_SB.UCSI`!
  **Clean, zero-DSDT-change solution:** Add **one** buffered inverted-call IOCTL to `EpiPmicGlink.sys` (`{5B0E0C8E-6D43-4C0B-9E0F-3A2D7C51E4B6}` `EPIPMIC_INTERFACE_GUID`):
  - **`IOCTL_EPIPMIC_UCSI_WAIT_NOTIFY` (`EPIPMIC_CODE(3, FILE_READ_ACCESS)`)**: In = 0 B, Out = `48` B (`UCSI_DATA_BLOCK`). Held in a manual cancelable WDFQUEUE (`UcsiNotifyQueue`); whenever `OnNotify(kUcsi, receiver==0)` fires (or on ADSP reconnect), `EpiPmicGlink` performs `ReadMailbox()` in `EvtUsbWork` and completes the pending request with the fresh 48-byte `UCSI_DATA_BLOCK` (coalescing missed notifications via a sticky `UcsiNotifyPending` flag so no event is ever lost between calls!).
  - *Fallback compatibility:* If running on stock `qcpmicglink7325.sys` (without `EPIPMIC_INTERFACE_GUID`), `EpiUcsi` can degrade to 250 ms polling of `0x80330FA4` — zero hard dependency!

### Live-Proven Spacewar UCSI Quirks (from `spacewar-port/src/core/ucsi.hxx` & `power-usbc-thermal.md`)

1. **`PPM_RESET` Latency:** Live ADSP takes **~640 ms** to assert `CCI.ResetCompletedIndicator` (`0x08000000`). Do NOT re-spam `PPM_RESET` every 20 ms (which causes infinite reset loops on Spacewar!); send once, allow up to 1.0 s (retry once max).
2. **Capabilities (Live):** `UCSI 1.0`, `GET_CAPABILITY` returns `46400000 01000000 00002001 00033001` (**1 connector**, BC 1.2, PD 3.0, Type-C 1.3); `GET_CONNECTOR_CAPABILITY` returns `0x037F`.
3. **Cold-Boot Empty-Connector Quirk:** After cold-booting Windows with a cable already plugged in, ADSP UCSI reports `Connected=0` until the cable is physically replugged. `EpiUcsi` must NOT force-disconnect an active USB role on boot when `Connected=0` with `VBUS` already present, or must leave `UrsCx` untouched until the first real connector change (`[UNVERIFIED ON LIVE HW]` exact `UcmUcsiCx` interaction with cold-boot empty connector — test in Stage 1!).

---

## B.3 Exact Windows `UcmUcsiCx` Contract for `EpiUcsi.sys` [REF-WDK]

Verified directly from EWDK `10.0.28000.0` headers (`<EWDK>\Include\10.0.28000.0\km\UcmUcsi\1.0\UcmucsiDevice.h`, `UcmucsiPpm.h`, `UcmucsiPpmRequests.h`, `UcmucsiSpec.h`):

### 1. Driver Binding & INF
- **Hardware ID:** Bind `EpiUcsi.sys` directly to **`ACPI\QCOM0AA4`** (`\_SB.UCS0`), replacing `qcusbcucsi7325.sys`!
  - **Why `ACPI\QCOM0AA4` is ideal:** (a) Eliminates `qcusbcucsi7325.sys` cleanly; (b) satisfies `URS0._DEP = { PEP0, UCS0 }` so `UrsSynopsys` starts properly without DSDT edits; (c) does NOT load `UCS0.bin` or touch unrelated PEP rails (avoiding the historical touch-rail bug!), while keeping optional PEP vote support only if needed.
  - **Link libraries:** `UcmUcsiCxStub.lib` (`WdfVersionBindClass` for `UcmUcsiCx` v1.0, Class Extension `Class = USBDevice` or `System`, `StartType = 3` Demand Start).
  - **INF `[DDInstall.NT.Wdf]`:** `KmdfService = EpiUcsi, EpiUcsi_wdfsect`, `UcmUcsiService = EpiUcsi, EpiUcsi_ucmucsisect` (`UcmUcsiLibraryVersion = 1.0` — verify exact INF directive against WDK `ucmucsicx` sample!).
- **Important `URS0` Connector Link (`_PLD`):** Windows `UcmUcsiCx` correlates the UCSI connector with `URS0` (`USB0`/`UFN0`) via ACPI **`_PLD`** (Physical Location of Device) OR via `UcmUcsiConnectorCollectionAddConnector` + `ConnectorId` (`1`). Note `DSDT.dsl:19070` and `19219` ALREADY define identical `_PLD` on `URS0.USB0.RHUB.PRT1` and `URS0.UFN0.RHUB.PRT1` (`Panel="BACK", VerticalPosition="CENTER", HorizontalPosition="LEFT", GroupToken=0, GroupPosition=0`)!
  - **`[UNVERIFIED ON LIVE HW]`:** `\_SB.UCS0` does NOT have a child `CON0` with `_PLD` in `DSDT.dsl`. When `UcmUcsiCx` calls into `UcmCx` to drive `UrsCx` role switch (`URS0`), Windows matches the UCM connector to `URS0` via `_PLD` (if `UCS0` exposes matching `_PLD` on connector 1 in DSDT/ACPI, or via `UcmUcsiConnectorCollectionAddConnector` with `ConnectorId = 1` + `UsbDeviceControllerEnabled = TRUE`!). Verify during Stage 1 whether `UcmUcsiCx` automatically drives `URS0` without DSDT `_PLD` on `UCS0`, or if adding a tiny `Device(CON0) { Name(_ADR, 0); Name(_UPC, ...); Name(_PLD, ...) }` under `UCS0` (matching `USB0.RHUB.PRT1._PLD`) is required for zero-glue `UcmUcsiCx → UrsCx` role switching!

### 2. Exact `UcmUcsiCx` Lifecycle & Request Flow

```c
// 1. In EvtDriverDeviceAdd (PASSIVE_LEVEL):
status = UcmUcsiDeviceInitInitialize(DeviceInit);
// ... WdfDeviceCreate(&DeviceInit, &attrs, &device) ...
UCMUCSI_DEVICE_CONFIG devCfg;
UCMUCSI_DEVICE_CONFIG_INIT(&devCfg);
status = UcmUcsiDeviceInitialize(device, &devCfg);

// 2. In EvtDevicePrepareHardware (PASSIVE_LEVEL):
UCMUCSI_CONNECTOR_COLLECTION coll;
status = UcmUcsiConnectorCollectionCreate(device, WDF_NO_OBJECT_ATTRIBUTES, &coll);
UCMUCSI_CONNECTOR_INFO connInfo;
UCMUCSI_CONNECTOR_INFO_INIT(&connInfo);
connInfo.ConnectorId = 1; // 1-based UCSI connector index
status = UcmUcsiConnectorCollectionAddConnector(coll, &connInfo);

UCMUCSI_PPM_CONFIG ppmCfg;
UCMUCSI_PPM_CONFIG_INIT(&ppmCfg, coll);
ppmCfg.UsbDeviceControllerEnabled = TRUE; // Enable dual-role (URS0 Host + Function!)
status = UcmUcsiPpmCreate(device, &ppmCfg, WDF_NO_OBJECT_ATTRIBUTES, &ctx->Ppm);

// Create sequential PASSIVE_LEVEL WDFQUEUE for PPM commands:
WDF_IO_QUEUE_CONFIG_INIT(&qCfg, WdfIoQueueDispatchSequential);
qCfg.EvtIoDeviceControl = EvtPpmIoDeviceControl;
WdfIoQueueCreate(device, &qCfg, &qAttrs, &ctx->PpmQueue);
UcmUcsiPpmSetUcsiCommandRequestQueue(ctx->Ppm, ctx->PpmQueue);

// 3. In EvtDeviceD0Entry (after EpiPmicGlink target is open):
status = UcmUcsiPpmStart(ctx->Ppm);
// Start inverted-call reader loop (IOCTL_EPIPMIC_UCSI_WAIT_NOTIFY)

// 4. In EvtDeviceD0Exit:
// Cancel pending notify IRP
UcmUcsiPpmStop(ctx->Ppm);
```

### 3. Exact `EvtPpmIoDeviceControl` Handler (`UcmUcsiPpmRequests.h`)

`UcmUcsiCx` sends **exactly two IOCTLs** to `ctx->PpmQueue`:

| IOCTL | Struct Layout (`#include <pshpack1.h>`) | Exact Translation to `EpiPmicGlink` |
|---|---|---|
| **`IOCTL_UCMUCSI_PPM_SEND_UCSI_DATA_BLOCK`** (`CTL_CODE(FILE_DEVICE_UCMUCSI, 0, METHOD_BUFFERED, FILE_WRITE_ACCESS)`) | Input: `UCMUCSI_PPM_SEND_UCSI_DATA_BLOCK_IN_PARAMS { UCMUCSIPPM PpmObject; UCSI_DATA_BLOCK UcmUcsiDataBlock; }` (`8 + 48 = 56` B) | Forward `in->UcmUcsiDataBlock` (48 B) synchronously to `EpiPmicGlink` via **`0x80330FA0` (`kUcsiWrite`)**. Complete with `STATUS_SUCCESS` and `Information = 0`. *(Note: `UcmUcsiCx` waits for `UcmUcsiPpmNotification()` after sending a command! If `EpiPmicGlink` does not receive an async `kOpUcsiNotify` for `PPM_RESET` within ~800 ms, poll `0x80330FA4` until `CCI.ResetCompletedIndicator` is set and call `UcmUcsiPpmNotification`!)* |
| **`IOCTL_UCMUCSI_PPM_GET_UCSI_DATA_BLOCK`** (`CTL_CODE(FILE_DEVICE_UCMUCSI, 1, METHOD_BUFFERED, FILE_READ_ACCESS)`) | Input: `{ UCMUCSIPPM PpmObject; }` (8 B)<br>Output: `UCMUCSI_PPM_GET_UCSI_DATA_BLOCK_OUT_PARAMS { UCSI_DATA_BLOCK UcmUcsiDataBlock; }` (48 B) | Send `ULONG len = 48;` to `EpiPmicGlink` via **`0x80330FA4` (`kUcsiRead`)**, copy 48 B into `out->UcmUcsiDataBlock`, complete with `Information = sizeof(UCSI_DATA_BLOCK)` (`48`). |

- **Asynchronous Notification (`UcmUcsiPpmNotification`):** Whenever `IOCTL_EPIPMIC_UCSI_WAIT_NOTIFY` completes with a 48-byte `UCSI_DATA_BLOCK` (from ADSP `kOpUcsiNotify`, `receiver == 0`), invoke **`UcmUcsiPpmNotification(ctx->Ppm, &dataBlock)`** (callable `<= DISPATCH_LEVEL`).
- **48-byte `UCSI_DATA_BLOCK` (`UcmUcsiSpec.h`, packed 1-byte):**
  `+0x00 UCSI_VERSION (2B)`, `+0x02 Reserved (2B)`, `+0x04 UCSI_CCI (4B)`, `+0x08 UCSI_CONTROL (8B)`, `+0x10 UCSI_MESSAGE_IN (16B)`, `+0x20 UCSI_MESSAGE_OUT (16B)`. **Exact byte-for-byte match** with `EpiPmicGlink`'s 48-byte ADSP mailbox!

---

## B.4 Forensic Verdict on `URS`, `QcUsbFnSsFilter7325.sys` & `QcXhciFilter7325.sys` [PROVEN-BIN]

### 1. Does Spacewar Need a Custom `URS` Driver (`EpiUsbRole.sys`)? **NO!**
- `\_SB.URS0` (`ACPI\QCOM0A8B`, `_CID = "PNP0CA1"`) **already runs Microsoft's inbox `UrsSynopsys.sys`** (a `UrsCx` client driver implementing `UrsDeviceInitialize` with `UrsHostInterfaceTypeXhci` and `EVT_URS_SET_ROLE` for Synopsys DWC3 `GCTL.PRTCAPDIR`!).
- `EpiPort` already **proved live** (`power-usbc-thermal.md §4`) that inbox `UrsSynopsys.sys` cleanly switches between **Host (`USB0` / `usbxhci.sys`)** and **Function (`UFN0` / `ufxsynopsys.sys`)** whenever `UrsCx` receives `URS_HARDWARE_EVENT` (`4` = `UrsHardwareEventPortTypeDfp` → Host, `5` = `UrsHardwareEventPortTypeUfp` → Function, `1` = `UrsHardwareEventDetach`)!
- Therefore, **no custom `EpiUsbRole.sys` is needed** — inbox `UrsSynopsys.sys` + inbox `usbxhci.sys` + inbox `ufxsynopsys.sys` stay 100% inbox!
- **One optional bridge:** If `UcmUcsiCx` cannot automatically correlate `ACPI\QCOM0AA4` to `URS0` without a DSDT `_PLD` child node, `EpiUcsi.sys` can optionally retain the 30-line `UrsCx` IOCTL bridge (`{5e837b9c-19ba-43fc-b8dd-849e6293e543}`, IOCTL `0x2A0014` `UrsHardwareEvent*`) as a clean fallback until DSDT `_PLD` is verified.

### 2. WHY Do `QcUsbFnSsFilter7325.sys` & `QcXhciFilter7325.sys` Exist on SM7325? [PROVEN-BIN]

Static analysis and ARM64 disassembly of **`QcUsbFnSsFilter7325.sys`** (343 KB, `StartType = 0` Boot-Start lower filter on `URS\QCOM0A8B&FUNCTION` under `ufxsynopsys.sys`) and **`QcXhciFilter7325.sys`** (409 KB, `StartType = 3` lower filter on `URS\QCOM0A8B&HOST` under `usbxhci.sys`) **proves** they share the exact same Qualcomm USB PHY & PEP filter engine:

1. **Qualcomm Synopsys Femto v2 HS USB 2.0 PHY Initialization (`0x088E3000`):**
   Both `QcUsbFnSsFilter7325.sys` (`RVA 0x12C50..0x12DC0`, `0x12E50` literal `0x088E3000`) and `QcXhciFilter7325.sys` (`RVA 0xF688..0xF7F8`, `0xF888` literal `0x088E3000`) map **`0x088E0000`** (`+0x3000` = **`0x088E3000`**) and execute the **exact Qualcomm Femto v2 HS PHY register sequence** (`phy-qcom-snps-femto-v2.c`):

   | Offset (from `0x088E0000`) | PHY Offset (`0x088E3000+`) | Register Name (`phy-qcom-snps-femto-v2.c`) | Observed Bit Operation in Disassembly (`fn(base, off, val, mask)`) |
   |---:|---:|---|---|
   | `0x30B4` | `+0xB4` | `USB2_PHY_USB_PHY_CTRL` / `REFCLK` | Clear bit `0` (`val=0, mask=1`) |
   | `0x305C` | `+0x5C` | `USB2_PHY_USB_PHY_HS_PHY_CTRL_COMMON2` | Set `VREGBYPASS` (`val=1, mask=1`) |
   | `0x3050` | `+0x50` | `USB2_PHY_USB_PHY_UTMI_CTRL5` | Clear `POR` bit `0` (`val=0, mask=1`) |
   | `0x3084` | `+0x84` | `USB2_PHY_USB_PHY_HS_PHY_OVERRIDE_X1` / `CTRL` | Clear bit `4` (`0x10`), clear bit `6` (`0x40`) |
   | `0x3054` | `+0x54` | `USB2_PHY_USB_PHY_HS_PHY_CTRL_COMMON0` | Clear bits `[1:0]` (`0x03`, `SIDDQ`/`FSEL`), later clear bit `2` (`0x04`) |
   | `0x3080` | `+0x80` | `USB2_PHY_USB_PHY_HS_PHY_OVERRIDE_X0` | Clear bits `[7:0]` (`0xFF`) |
   | `0x3064` | `+0x64` | `USB2_PHY_USB_PHY_HS_PHY_CTRL2` | Set bit `3` (`0x08` `USB2_SUSPEND_N_SEL`), set bit `2` (`0x04` `USB2_SUSPEND_N`), then clear bit `3` (`0x08`) |
   | `0x303C` | `+0x3C` | `USB2_PHY_USB_PHY_UTMI_CTRL0` | Set bit `0` (`0x01` `SLEEPM`) |
   | `0x3050` | `+0x50` | `USB2_PHY_USB_PHY_UTMI_CTRL5` | Clear bit `1` (`0x02` `POR`) |
   | `0x3094` | `+0x94` | `USB2_PHY_USB_PHY_CFG0` | Clear bit `1` (`0x02` `UTMI_PHY_CMN_CTRL_OVERRIDE_EN`) after 20 µs delay, wait 20 µs |
   | `+0x6C/+0x70/+0x74` | `+0x6C/70/74` | `PARAM_OVERRIDE_X0/X1/X2` (`spacewar.dts:19081`) | Board HS eye-diagram tuning (`0xE6`, `0x0B`, `0x14`) — read from ACPI `PHYC` if present (empty on Spacewar DSDT) |

2. **DWC3 QSCRATCH Wrapper (`0x0A6F8800`) & Speed Cap (`DevSpeedMax`):**
   - Inbox `usbxhci.sys` and `ufxsynopsys.sys` only know standard Synopsys DWC3 registers (`0x0A600000..0x0A60E000`). They do **NOT** know Qualcomm's QSCRATCH wrapper (`0x0A6F8800`, offset `+0xF8800` inside `URS0._CRS`), specifically `QSCRATCH_HS_PHY_CTRL (+0x10)` (`UTMI_OTG_VBUS_VALID = BIT(20)`, `SW_SESSVLD_SEL = BIT(28)`), `QSCRATCH_GENERAL_CFG (+0x08)` (`PIPE_UTMI_CLK_SEL` — critical on a **USB 2.0-only** board where no SS PIPE clock exists from the unwired QMP PHY!), and `DevSpeedMax` (High-Speed cap on `QcUsbFnSsFilter`).
3. **PEP Power / Clock / Reset Management (`DMF_AcpiPepDevice`):**
   - Both filters use DMF's `DMF_AcpiPepDevice` module to coordinate D0/D3 power transitions with `PEP0` (keeping `gcc_usb30_prim_gdsc` and USB clocks alive across role switches and sleep/resume, and querying `QcUsbC` `{bc289d6f-...}` in `QcXhciFilter` for mux/orientation — unnecessary on USB 2.0-only Spacewar).
4. **Why Removing Them Blindly Is Risky (`[UNVERIFIED ON LIVE HW]`):**
   - On cold boot from UEFI (`UsbfnDwc3Dxe`), the HS PHY (`0x088E3000`) and QSCRATCH (`0x0A6F8800`) are already initialized by UEFI, so inbox `ufxsynopsys.sys` / `usbxhci.sys` might work initially **until the first D0↔D3 cycle, host↔function role switch, or PHY reset** — at which point the Femto v2 HS PHY needs the 12-write re-init sequence above and QSCRATCH `PIPE_UTMI_CLK_SEL` / `SW_SESSVLD_SEL`!
   - **Clean OSS Replacement (`EpiUsbPhyFilter.sys`):** A single tiny (~250 LOC) KMDF Lower Filter installed on **both** `URS\QCOM0A8B&HOST` (under inbox `usbxhci.sys`) and `URS\QCOM0A8B&FUNCTION` (under inbox `ufxsynopsys.sys`), with `StartType = 0` (`Group = filter`, matching `QcUsbFnSsFilter7325.inf` so boot-time USB gadget/KDNET works):
     - In `EvtDeviceD0Entry`: performs the exact 12-write Femto v2 HS PHY init (`0x088E3000`) + `spacewar.dts` board tuning (`+0x6C=0xE6, +0x70=0x0B, +0x74=0x14`) + QSCRATCH `0x0A6F8800` `HS_PHY_CTRL` (`SW_SESSVLD_SEL | UTMI_OTG_VBUS_VALID` in function mode, cleared on detach) & `GENERAL_CFG` (`PIPE_UTMI_CLK_SEL` for USB 2.0-only operation).
     - **Result:** 100% OSS + Windows Inbox USB stack (`UrsSynopsys.sys` + `usbxhci.sys` + `ufxsynopsys.sys` + `EpiUcsi.sys` + `EpiUsbPhyFilter.sys` + `EpiPmicGlink.sys`), **ZERO Qualcomm USB binaries remaining!**

---

# PART C — Implementation-Ready Blueprints & Staged Rollout Plans

## C.1 `EpiUcsi.sys` + `EpiUsbPhyFilter.sys` Rollout Plan (Low Risk — Build First!)

### Target Architecture
```text
ADSP charger_pd ◄──GLINK PMIC_RTR_ADSP_APPS──► EpiPmicGlink.sys (ACPI\QCOM0A8E) [PROVEN]
                                                     │
                                                     │ IOCTL 0x80330FA0/FA4 + IOCTL_EPIPMIC_UCSI_WAIT_NOTIFY
                                                     ▼
                                               EpiUcsi.sys (ACPI\QCOM0AA4, UcmUcsiCx 1.0)
                                                     │
                                                     │ UcmUcsiCx → UcmCx → UrsCx (or IOCTL 0x2A0014 fallback)
                                                     ▼
                                               UrsSynopsys.sys [INBOX] (ACPI\QCOM0A8B / PNP0CA1)
                                                  ├──► usbxhci.sys [INBOX] + EpiUsbPhyFilter.sys (HOST)
                                                  └──► ufxsynopsys.sys [INBOX] + EpiUsbPhyFilter.sys (FUNCTION)
```

### Staged Rollout

| Stage | Scope & Deliverables | Verification Criteria | Rollback / Safety Gate |
|---|---|---|---|
| **Stage 0** *(Zero-Risk Prep)* | 1. Add `IOCTL_EPIPMIC_UCSI_WAIT_NOTIFY` (`EPIPMIC_CODE(3, FILE_READ_ACCESS)`) to `EpiPmicGlink.sys` (host-tested via `spacewar-port/tests/pmic_test.cxx`).<br>2. Build a **read-only probe** (or extend `epiport.exe`) to snapshot `0x088E3000..0x088E3114` (HS PHY) and `0x0A6F8800..0x0A6F8900` (QSCRATCH) live in both Host and Function modes while `QcXhciFilter`/`QcUsbFnSsFilter` are active. | `EpiPmicGlink` unit tests pass; live HS PHY & QSCRATCH register baselines captured in Host & Function modes. | Read-only; zero impact on existing USB/KDNET/touch. |
| **Stage 1** *(EpiUcsi Bring-Up)* | 1. Implement `EpiUcsi.sys` (KMDF + `UcmUcsiCx` v1.0, `ACPI\QCOM0AA4`), **without** `UCS0.bin` PEP voting.<br>2. Handle `SEND_UCSI_DATA_BLOCK`, `GET_UCSI_DATA_BLOCK`, `UcmUcsiPpmNotification`, and `PPM_RESET` 1.0 s timeout guard.<br>3. Verify touch (`FT3680`) stays 100% unaffected, Windows Settings → USB displays Type-C connector, and `UcmUcsiCx` receives live attach/detach/PD contract notifications. | Device Manager shows `EpiUcsi` started (`CM_PROB = 0`); `UcmUcsiCx` completes `PPM_RESET` + `GET_CAPABILITY` + `GET_CONNECTOR_STATUS`; test plug/unplug of PC, USB-PD charger, and OTG flash drive. Check whether `UcmUcsiCx` drives `URS0` automatically or needs DSDT `UCS0.CON0._PLD` / `0x2A0014` bridge. | `Start=4` on `EpiUcsi` (or uninstall via `pnputil`) immediately restores previous state. Keep `EpiPort` auto-role disabled during test to avoid fighting `UcmUcsiCx`. |
| **Stage 2** *(Replace USB Filters)* | 1. Implement `EpiUsbPhyFilter.sys` (`StartType=0`, `Group=filter`, `URS\QCOM0A8B&HOST` + `URS\QCOM0A8B&FUNCTION`) using Stage 0's live-verified HS PHY (`0x088E3000`) & QSCRATCH (`0x0A6F8800`) values.<br>2. Test **Host mode first** (`URS\QCOM0A8B&HOST`, `Start=3`), then **Function mode** (`URS\QCOM0A8B&FUNCTION`, `Start=0`). | USB OTG flash drive enumerates across 5× replugs & host↔function role switches; USB Function (MTP/mass storage + KDNET) survives cold boot and sleep/resume; `QcXhciFilter7325`, `QcUsbFnSsFilter7325`, and `qcusbcucsi7325` all uninstalled! | **MANDATORY SAFETY:** Never replace `QcUsbFnSsFilter7325` (`Start=0`) without an offline recovery path (Mass Storage gadget in recovery/fastboot) and tested `R:` registry rollback (`LowerFilters` restore). |

---

## C.2 `EpiSmmu.sys` Rollout Plan (High-Care — Staged CB-by-CB Verification!)

### Crucial Boot-Safety Facts
- **`qcsmmu7325.inf` uses `StartType = 3` (Demand Start)**, NOT `StartType = 0` — Windows PnP starts `MMU0` early via ACPI `_DEP` chains (`VFE0`, `GPU0`, etc.). **NEVER** set `EpiSmmu.sys` to `StartType = 0` unnecessarily, and **ALWAYS** preserve `SMR[0..7]` (`CB0..CB6`: UFS0, USB0, MDP, SDC1/2, Crypto) completely untouched!
- **Absolute Golden Rule for `EpiSmmu.sys`:**
  1. **NEVER write `sCR0`.**
  2. **NEVER overwrite any SMR that is already valid (`V=1`) at driver entry (`PopulateXBLEntries` first!).**
  3. **NEVER touch `CB0..CB6` (except reusing `CB4` read-only/bypass if MDP asks) or `CB56..CB60` or Secure CBs (`CB9, 12, 13, 14, 47`).**
  4. **ALWAYS enforce `TLBIASID` + `TLBSYNC` + `TLBSTATUS` polling, and retain page tables if `TLBSYNC` times out.**
  5. **On `Epinephrine` (DSDT v34+), `MMU1` (`0x03DA0000`) has `_STA = 0`**; `EpiSmmu.sys` binds to `MMU0` (`0x15000000`) only, unless `MMU1` is explicitly enabled (`_UID = 1`).

### Staged Rollout

| Stage | Scope & Deliverables | Verification Criteria | Rollback / Safety Gate |
|---|---|---|---|
| **Stage 0** *(Read-Only Telemetry & Client Call Audit)* | 1. **Read-Only SMMU Full Dump Tool** (one-shot IOCTL/diag driver, zero MMIO writes): dump `GR0` (`sCR0, IDR0..7, sGFSR, SMR[0..74], S2CR[0..74]`), **`GR1` (`CBAR[0..60], CBA2R[0..60]`)**, and **all non-secure `CB[0..55]`** (`SCTLR, ACTLR, TTBR0, TCR, TCR2, MAIR0, FSR`) on a live boot with `qcsmmu7325.sys` running.<br>2. **Optional MMUI Call Logger:** Log every `MMUI` vtable slot & flags invoked by `qcwlan7325`, `qcadcm7325`, `qcadsprpc7325`, `EpiCam` (or statically verify their exact slot calls from binary disassembly first!). | Complete verified map of which CBs (`CB0..60`) have `SCTLR.M=1` vs `M=0`, exact `CBAR`/`CBA2R`/`TCR`/`TCR2`/`MAIR0`/`ACTLR` values programmed by `qcsmmu7325` and XBL, and exact `MMUI` slots actually invoked by all live Spacewar drivers. | 100% read-only; zero hardware state modified. |
| **Stage 1** *(Minimal Standalone `EpiSmmu.sys` on `MMU0` — CB19 Camera + Bypass-Only Streams)* | 1. Implement `EpiSmmu.sys` (`ACPI\QCOM0A09`, `StartType = 3`, host-tested with independent LPAE page-table walker + fake MMIO register model modeled after `akatsuki/tools/smmu_test`!).<br>2. `SmmuInitHardware`: register `PEP0` TCU clock (`PoFxRegisterDevice` + `SMMC.bin` or `EpiPmic`/PEP D0), run `PopulateXBLEntries()`, install HLOS `SMR[8..60]`/`S2CR[8..60]` (skipping any XBL match like `MDP → CB4`!), leave all non-active CBs in Stage-1 Disabled (`SCTLR.M=0`), never touch `sCR0` or Secure CBs.<br>3. Implement full **`MMUI` v0 (`0x190`), v1 (`0x198`), v2 (`0x1A0`)** core slots (`SetState`, `SetStateEx`, `GetContextBankConfig`, `VcmCreate/Free`, `VcmReserve/Unreserve`, `VcmBack/UnBack`, `VcmAssoc/Disassoc`, `VcmActivate/Deactivate`, `VcmGetDevAddr`, `VcmAllocAndMap`, `IsIommu()==0`).<br>4. Test on live HW with `qcsmmu` disabled (`Start=4`) and **`EpiSmmu`** bound to `MMU0`: verify boot (UFS0 `CB3`, USB0 `CB5`, Display `CB4`, QUP `CB49..52`), Wi-Fi (`qcwlan7325` `CB53`), and **Camera (`EpiCam` `CB19` live capture with Stage-1 translation ON!)**. | Windows boots cleanly with zero `sGFSR`/`CB_FSR` faults; UFS/USB/Display/Touch/Bluetooth work; **`EpiCam` captures a valid RAW10 frame through `EpiSmmu` `CB19` Stage-1 translation**; `qcwlan7325` Wi-Fi connects normally through `CB53`. | Proven offline recovery via `disable_smmu.bat` / `restore_smmu.bat` on mounted `R:` (`Start=4` on `EpiSmmu`, `Start=3` on `qcsmmu`). |
| **Stage 2** *(Full Platform Parity — Audio ADSP, FastRPC, Video Venus, Multi-Client Stress)* | 1. Verify & harden any additional `MMUI` v2 slots used by `qcadcm7325` (`CB22`), `qcadsprpc7325` (`CB25..40`), `EpiVenus` (`CB10..11`), and `qcipa7325` (`CB41..45`), including scatter-gather backing (`+0x150`), guard pages (`EnableGuardPages`), coherent PTW (`EnablePtCaching=1`), and concurrent multi-CB spinlock/mutex locking.<br>2. Add optional fault-interrupt reporting (`NSgIrpt` + per-CB fault log ring buffer) and read-only diagnostic IOCTL (`\\.\EpiSmmu`) for live telemetry.<br>3. Sleep/resume (`D0Exit`/`D0Entry`) state preservation & verification. | Zero faults across concurrent Wi-Fi + Audio + Camera + Video + Display (`Epinephrine`) + sleep/resume cycles; `qcsmmu7325.sys` & `qciommu.sys` completely replaced. | Instant driver rollback via `R:` registry swap; `EpiSmmu` retains tables on any teardown/TLBSYNC error. |

---

## Summary of Remaining `[UNVERIFIED ON LIVE HW]` Items to Close in Stage 0

1. **APPS SMMU `CB[0..55]` & `GR1` live register values** (exact `CBAR`, `CBA2R`, `TCR`, `TCR2`, `MAIR0`, `ACTLR`, and whether `SMR[61..62]` `CB54..55` are intentionally unmapped or blocked by `qhee`).
2. **Exact EL1 MMIO write boundaries on APPS SMMU under `qhee`** for `CB22..53` and whether `CB9/12/13/14/47` trap on read or only write.
3. **Exact `MMUI v2` slots & `VcmReserve` flag bits** invoked by `qcwlan7325`, `qcadcm7325`, `qcadsprpc7325`, and `qcipa7325` at runtime.
4. **Whether `UcmUcsiCx` on `ACPI\QCOM0AA4` automatically drives `URS0` (`UrsSynopsys`)** without adding a `_PLD` child node (`CON0`) to `UCS0` in DSDT, and how `UcmUcsiCx` handles Spacewar's cold-boot empty-connector UCSI quirk.
5. **Exact live HS PHY (`0x088E3000`) & QSCRATCH (`0x0A6F8800`) register deltas** between `QcXhciFilter7325` (Host), `QcUsbFnSsFilter7325` (Function), and cold-boot UEFI state, plus whether `URS0` power/clocks require explicit PEP voting from `EpiUsbPhyFilter.sys` during S0ix/D3 resume.
