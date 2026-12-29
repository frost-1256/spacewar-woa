# Tier 7 #1 Technical Specification: Open-Source WCN6750 Wi-Fi Driver (`ath11k` SNOC → Windows `WiFiCx` / `NetAdapterCx`)

**Target Platform:** Nothing Phone (1) (`spacewar`, A063) — Qualcomm Snapdragon 778G+ (`SM7325` / `Kodiak` / `SC7280`-family) + integrated **WCN6750 (`Moselle`)** Wi-Fi 6E (2×2 2.4/5/6 GHz)  
**Target OS:** Windows 11 ARM64 (baseline `22H2` Build `22621` / `0x585D`, WDI `0x20003`, `WiFiCx 1.0`, `NetAdapterCx 2.2`, `KMDF 1.33`; forward-compatible with `WiFiCx 1.1/1.2` & `24H2+`)  
**Driver Goal:** Clean-room, independent open-source Windows 11 ARM64 `WiFiCx` + `NetAdapterCx` client driver (`EpiWifi.sys`) replacing proprietary `qcwlan7325.sys` (which currently requires the `00228→00816` INF version edit and `sarv2-allow` binary patch), grounded in mainline Linux `drivers/net/wireless/ath/ath11k/` and Spacewar local hardware/firmware/ACPI/live-KD evidence.  
**Audit Date:** 2026-12-29 (strictly read-only offline investigation; live-hardware unknowns are explicitly tagged `[UNVERIFIED ON LIVE HW]`).

---

## Table of Contents

1. [Spacewar WCN6750 Hardware, Firmware & ACPI/SMMU Map (Local Evidence)](#1-spacewar-wcn6750-hardware-firmware--acpismmu-map-local-evidence)
2. [Linux `ath11k` WCN6750 Bring-up & Control/Data Path Architecture](#2-linux-ath11k-wcn6750-bring-up--controldata-path-architecture)
3. [Windows `WiFiCx` + `NetAdapterCx` Driver Architecture](#3-windows-wificx--netadaptercx-driver-architecture)
4. [Implementation-Ready Module Blueprint & Staged Bring-up Roadmap](#4-implementation-ready-module-blueprint--staged-bring-up-roadmap)
5. [Risk Register & Open `[UNVERIFIED ON LIVE HW]` Items](#5-risk-register--open-unverified-on-live-hw-items)

---

## 1. Spacewar WCN6750 Hardware, Firmware & ACPI/SMMU Map (Local Evidence)

Every hardware constant in this section is grounded directly in Spacewar local artifacts:
- Stock DTB/DTS: `silicium/Mu-Silicium/Resources/DTBs/spacewar.dts`
- ACPI DSDT: `woa-export/woa-spacewar-export-20261105/06_acpi/Silicium-ACPI-fork/Platforms/Nothing/spacewar/Decompiled/DSDT.dsl` (and DSDT `v35/v36` updates documented in `spacewar-woa/docs/specs/platform-boot-buses.md` & `touch-connectivity-camera.md`)
- Live Spacewar Windows 11 KD capture: `silicium/session-logs/kdlog.txt` (real `qcwlan7325.sys` boot trace on Nothing Phone (1) Build `22621`)
- Stock firmware & BDF analyses: `silicium/blob-analysis/report_wpss.md`, `report_bdwlan.md`, `stock-rom/blobs/modem-image/`, `stock-rom/vx/etc/wifi/qca6750/WCNSS_qcom_cfg.ini`
- Windows driver pack INFs & registry dumps: `qcwlan7325.inf`, `qcwlan_ext_wpss7325.inf`, `qcsubsys7325.inf`, `qcsubsys_ext_wpss7325.inf`, `qcpil.inf`, `qcipcrouter7325.inf`, `qcsmmu7325.inf`, and live Windows registry dumps
- Static RE reports: `silicium/opus-session/report_qcwlan_start.md`, `report_qcwlan_tail.md`, `touch-poison-bundle/01_reports/report_qcsubsys.md`

### 1.1 Integrated SNOC / AHB Device Tree & Memory Map (`spacewar.dts` vs. Mainline `sc7280.dtsi`)

Unlike discrete PCIe QCA6390/WCN6855 cards, **WCN6750 (`Moselle`)** on SM7325 is an **integrated SNOC/AHB Wi-Fi subsystem** hosted by the **WPSS (Wireless Processor Subsystem, Hexagon QDSP6)** coprocessor. It uses **GICv3-ITS / MBI MSI writes** (`0x17A10040`) and **QRTR/QMI over GLINK SMEM** for firmware bring-up, while exposing a **2 MiB SNOC register BAR** dynamically reported by WPSS over QMI.

| Resource / Node | Stock `spacewar.dts` / Mainline `sc7280.dtsi` | Physical Base | Size | Purpose & Evidence |
|---|---|---:|---:|---|
| Wi-Fi Device Node | Stock `qcom,wcn6750` (`phandle 0x2cc`, alias `icnss2`) / Mainline `wifi@17a10040` (`qcom,wcn6750-wifi`) | — | — | `dma-coherent`, `use-nv-mac`, `qcom,cmd_db_name = "smpb7"` |
| GICv3-ITS / MBI MSI Doorbell (`msi_addr`) | `reg[0]` in `spacewar.dts:1375`, `DSDT.dsl` `QWLN._CRS` `Memory32Fixed[0]` | **`0x17A10040`** | `0x10` (DT: `0x0`, DSDT: `0x10`) | Target writes 32-bit MSI data (`800..831`) to SMMU-mapped IOVA of `0x17A10040` to raise GIC SPIs `768..799` |
| WCN6750 Fixed MSA0 Region (`wlan_fw_mem`) | `spacewar.dts:74` (`wlan_fw@80c00000`, `no-map`, `phandle 0x35`), `QWLN._CRS` `Memory32Fixed[1]` | **`0x80C00000`** | **`0x00C00000`** (`12 MiB`) | Fixed MSA (Modem/WLAN Shared Area) memory handed to WPSS via QMI `RESPOND_MEM` (`MEM_TYPE_MSA`) |
| WPSS PIL Reserved Region (`pil_wpss_mem`) | `spacewar.dts:149` (`wlan@9ae00000`, `no-map`, `phandle 0xb0`), `PIL\SubsystemLoad\WPSS` | **`0x9AE00000`** | **`0x01900000`** (`25 MiB`) | TrustZone PAS ELF load region for `wpss.mbn` (`e_entry = 0x9AE00000`, `align = 0x100000`) |
| WCN6750 SNOC Register BAR (`mem` / `bar_addr`) | **Not in DT/DSDT `_CRS`**; returned dynamically by `QMI_WLFW_DEVICE_INFO_REQ_V01 (0x004C)` | **`0x0C000000`** (`[UNVERIFIED ON LIVE HW]` exact PA; mainline SC7280/WCN6750 = `0x0C000000`) | **`0x00200000`** (`2 MiB`, live-verified in `kdlog.txt:789` & `qcwlan+0x1227B0` `cmp w4, #0x200, lsl #12`) | Windowed UMAC/DP/CE/Shadow register aperture mapped via `MmMapIoSpaceEx(..., PAGE_READWRITE \| PAGE_NOCACHE)` |
| SMMU IPA IOVA Window (`smmu_iova_ipa`) | `reg[1]` in `spacewar.dts:1375` | `0xB0000000` (IOVA) | `0x10000` | Android IPA offload IOVA reservation (not used on Windows without IPA) |
| RPMh TCS Command Reg (`tcs_cmd`) | `reg[2]` in `spacewar.dts:1375` | `0x0B2E5510` | `0x5C0` | RPMh rail `smpb7` (`pm7325_s7` `vdd-cx-mx`) direct vote address (handled by `qcpep7325` / WPSS on Windows) |
| WPSS Remoteproc Node | `qcom,wpss@8a00000` (`spacewar.dts:8007`) | `0x08A00000` | — | `compatible = "qcom,pil-tz-generic"`, **`qcom,pas-id = 6`**, `qcom,smem-id = 0x272`, `qcom,ssctl-instance-id = 0x19`, `qcom,minidump-id = 4` |
| CNSS CMA Pool (`cnss_wlan_region`) | `spacewar.dts:286` | dynamic `<4 GiB` | `0x01400000` (`20 MiB`) | Android CMA pool; on Windows replaced by `MmAllocateContiguousNodeMemory` + SMMU CB53 IOVA mapping |

#### Power Rails & Pins (`spacewar.dts:1387–1435, 16282`)
- **WLAN/BT shared PM7325 supplies:**
  - `vdd-cx-mx`: `pm7325_s7` (`smpb7`, phandle `0x36`), `824–1120 mV` (`0xC92C0..0x111700 µV`)
  - `vdd-1.8-xo`: `pm7325_s1` (`smpb1`, phandle `0x37`), `1.872–2.040 V` (`0x1C9080..0x1F20C0 µV`)
  - `vdd-1.3-rfa`: `pm7325_s8` (`smpb8`, phandle `0x38`), `1.256–1.500 V` (`0x132A40..0x16E360 µV`)
- **WPSS PIL proxy supplies:** `vdd_cx` (`pm8350c_s2_level`, phandle `0x24`), `vdd_mx` (phandle `0x27`), clock `xo` (`19.2 MHz`).
- **GPIO:** `GPIO84` (`0x54` = `wl-reset-gpio` / `cnss_wlan_en_active`: TLMM `0x0F000000`, mux=`gpio`, 16 mA drive, pull-up, output-HIGH). On Windows, `qcpep7325` + `qcsubsys7325` + `qcpil` manage WPSS rail/reset sequencing via `RWPS.bin` and TZ PAS SMC.

---

### 1.2 Interrupt Map: GIC SPIs, ACPI GSIs, CE0–CE8 & DP Interrupt Groups

`spacewar.dts:1378` declares **32 rising-edge GIC SPIs** (`0x300..0x31F` = `768..799`). In ACPI DSDT (`\_SB.WPSS.QWLN._CRS`), GIC SPIs map as `GSI = SPI + 32` → **GSIs `0x320..0x33F` (`800..831`)**.

Live `kdlog.txt:86–149, 808–915` proves the exact MSI/IRQ assignment on Spacewar:
- MSI base address written to WCN6750 SRNG/CE registers: **IOVA `0x00000000D8C00040`** (SMMU CB53 → PA `0x17A10040`).
- MSI base data (`hif_msi_manager_init, endpoint base data = 0x320`): **`800` (`0x320`)**.

| MSI Index | GIC SPI | ACPI GSI (Hex / Dec) | Trigger / DSDT Flag | Live Assignment (`kdlog.txt` / `ath11k` WCN6750) |
|---:|---:|---:|---|---|
| **0** | `0x300` (768) | **`0x320` (800)** | Edge High, Exclusive | **CE0** (H2T: HTC Control `0x0001`; `msi_data = 800`) |
| **1** | `0x301` (769) | **`0x321` (801)** | Edge High, Exclusive | **CE1** (T2H: HTT Data/Events `0x0300`; `msi_data = 801`) |
| **2** | `0x302` (770) | **`0x322` (802)** | Edge High, Exclusive | **CE2** (T2H: HTC Control `0x0001` + WMI Control `0x0100`; `msi_data = 802`) |
| **3** | `0x303` (771) | **`0x323` (803)** | Edge High, Exclusive | **CE3** (H2T: WMI Control `0x0100`; `msi_data = 803`) |
| **4** | `0x304` (772) | **`0x324` (804)** | Edge High, Exclusive | **CE4** (H2T: HTT Data `0x0300`; polled/completion-free on `ath11k`, `msi_data = 804`) |
| **5** | `0x305` (773) | **`0x325` (805)** | Edge High, Exclusive | **CE5** (T2H: Packet Log / Trace / Diag; `msi_data = 805`) |
| **6** | `0x306` (774) | **`0x326` (806)** | Edge High, Exclusive | **CE6** (Target autonomous — unused by host) |
| **7** | `0x307` (775) | **`0x327` (807)** | Edge High, Exclusive | **CE7** (T2H: WMI Diag/Aux `0x0107`; `msi_data = 807`) |
| **8** | `0x308` (776) | **`0x328` (808)** | Edge High, Exclusive | **CE8** (Target autonomous — unused by host; `ce_count = 9` total) |
| **9** | `0x309` (777) | **`0x329` (809)** | Edge High, Exclusive | Reserved in CE MSI block (`msi_start = 800, msi_count = 10`) |
| **10** | `0x30A` (778) | **`0x32A` (810)** | Edge High, Exclusive | **DP Ext IRQ Group 0** (`TCL/WBM2SW TX completion` / `REO Dest 0` per `hw_ring_mask`) |
| **11** | `0x30B` (779) | **`0x32B` (811)** | Edge High, Exclusive | **DP Ext IRQ Group 1** (`REO Dest 1` / TX comp 1) |
| **12** | `0x30C` (780) | **`0x32C` (812)** | Edge High, Exclusive | **DP Ext IRQ Group 2** (`REO Dest 2` / TX comp 2) |
| **13** | `0x30D` (781) | **`0x32D` (813)** | Edge High, Exclusive | **DP Ext IRQ Group 3** (`REO Dest 3`) |
| **14** | `0x30E` (782) | **`0x32E` (814)** | Edge High, Exclusive | **DP Ext IRQ Group 4** (`REO Err`, `RX WBM Rel`, `REO Status`, `RXDMA2Host`, `Host2RXDMA`) |
| **15..27** | `0x30F..0x31B` | `0x32F..0x33B` (815..827) | Edge High, Exclusive | Additional DP Ext IRQ Groups (`ath11k` uses up to 11 DP ext groups: indices `10..20`) / spare |
| **28** | `0x31C` (796) | **`0x33C` (828)** | Edge High, **`ExclusiveAndWake`** | **WoWLAN / Wake MSI** (explicitly flagged `ExclusiveAndWake` in `DSDT.dsl:13485`!) |
| **29..31** | `0x31D..0x31F` | `0x33D..0x33F` (829..831) | Edge High, Exclusive | Spare / QDSS / MHI-reserved |

- **WPSS Subsystem Watchdog IRQ:** `spacewar.dts:8027` SPI `0x24B` (`587`) → DSDT `\_SB.WPSS._CRS` GSI **`0x026B` (`619`)**, Edge ActiveHigh Exclusive (live-confirmed in device `WPSS` `BootConfig`).
- **WPSS IPC / SMP2P Interrupts (`spacewar.dts:7807–7965`):**
  - GLINK SMEM edge `"wpss"` (channels `"IPCRTR"` and `"glink_ssr"`): `remote-pid = 0x0D (13)`, IPCC client `0x18 (24)`, signal `0x00`.
  - SMP2P `qcom,smp2p-wpss`: SMEM items `0x269` (out) / `0x268` (in), `local-pid = 0`, `remote-pid = 0x0D (13)`, IPCC client `0x18 (24)`, signal `0x02`. Sub-entries: `master-kernel` (`force-stop`), `slave-kernel` (`err-fatal`, `proxy-unvote`, `err-ready`, `stop-ack`, `shutdown-ack`), `qcom,smp2p-wlan-1-in` (`force-fatal-error`, `early-crash-ind`), `qcom,smp2p-wlan-1-out` (`wlan-smp2p-out`).

---

### 1.3 SMMU SIDs & Context Bank (`qcsmmu7325.inf` + Live `kdlog.txt` Proof!)

| Property | Value | Source |
|---|---|---|
| SMMU Controller | APPS SMMU-500 (`\_SB.MMU0`, `ACPI\QCOM0A09`, `0x15000000`, size `0x100000`) | `DSDT.dsl:13671`, `spacewar.dts:19297` (`phandle 0x1a`) |
| PnP Interface GUID | `{36079AE4-78E8-452D-AF50-0CFF78B2F1CA}` (`MMU0`, index `0`) | `qcsmmu7325.inf:56`, `kdlog.txt:63` |
| `IRP_MN_QUERY_INTERFACE` GUID | `{B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}` (size `0x190`, tag `'MMUI'` = `0x49554D4D`) | Proven in `EpiCam` (`spacewar-camera`) & `qcsmmu7325.sys` |
| WLAN Client ID / VMID / Context Bank | **Client `0x11`**, **VM `0x04` (HLOS)**, **Context Bank `CB53` (`0x35`)** (`S1_PCIE_0`) | `qcsmmu7325.inf:163, 397` |
| Stream IDs & Mask | **`StreamID = 0x1C00`**, **`Mask = 0x0001`** → matches SIDs **`0x1C00` and `0x1C01`** | `spacewar.dts:1377` (`iommus = <0x1a 0x1c00 0x01>`), `qcsmmu7325.inf:397` (`0xFF, 0x1C, 0x00, 0x00, 0x01`) |
| IOVA Aperture (DT vs Live Windows) | DT `qcom,iommu-dma-addr-pool = <0xA0000000 0x10000000>` (`256 MiB`); Live Windows `qcwlan7325` maps **32-bit IOVAs starting at `0xD8C00000`** | `spacewar.dts:1381`, `kdlog.txt:142–145, 190–960` |

> **CRITICAL LIVE-EVIDENCE CORRECTION:** `qcsmmu7325.inf:397` carries a stale bring-up comment (`"S1 Disabled as SCTLR is not configured. WLAN driver has S1disabled for BU"`). **Live `kdlog.txt` disproves Stage-1 bypass for `qcwlan7325`:** `qcwlan7325.sys` (`enableSMMU = 1`) **actively enables Stage-1 translation on CB53** via `qcsmmu7325`:
> 1. Maps the GICv3-ITS MSI doorbell page PA `0x17A10000` → **IOVA `0xD8C00000`** (`msi_low = 0xD8C00040`, `msi_high = 0x0`).
> 2. Maps the 12 MiB MSA0 reserved memory PA `0x80C00000` → **IOVA `0xD8C01000`** (`size = 0xC00000`).
> 3. Maps all host DMA buffers (whose physical addresses on 8–12 GB Nothing Phone (1) sit **above 4 GiB**, e.g. `pa 0x107bcb000`, `0x2760ba000`) into **32-bit IOVAs (`0xD9801000..0xDB19xxxx`)**!
>
> **Engineering implication for `EpiWifi.sys`:** Do **NOT** assume WCN6750 can DMA directly to >4 GiB physical addresses or bypass CB53. Reuse the exact proven `qcsmmu7325` `MMUI` workflow (`GetContextBankConfig` → `VcmCreate` → `Assoc(CB53)` → `SetState(TRUE)` → `Activate` → `Reserve`/`Back`/`GetDevAddr`) already live-proven on CB19 by `spacewar-camera` (`EpiCam`), keeping IOVA `0x0` unmapped and mapping `0x17A10000` (4 KiB, Device-nGnRnE) + `0x80C00000` (12 MiB) + all CE/DP/packet rings into 32-bit IOVAs (e.g., `0xA0000000..0xCFFFFFFF` or `0xD8C00000..0xEFFFFFFF`). Note also `qcsmmu7325.inf:163` comment: avoid `0xFDAxxxxx` IOVA range (NOC error observed during Qualcomm bring-up).

---

### 1.4 Firmware, Board Data (`bdwlan.elf`), Regulatory DB (`regdb.bin`) & MAC Storage

| Asset | Spacewar Stock Artifact | Size & SHA-256 | Critical Details |
|---|---|---|---|
| **WPSS Firmware** | `stock-rom/blobs/modem-image/wpss.{mdt,b00..b07}` → reassembled `spacewar_wpss.mbn` | `7,496,496 B` (`0x726330`), ELF32 DSP6 (`0xA4`), MBN v6 | `e_entry = 0x9AE00000`, `QC_IMAGE_VERSION_STRING = WLAN.MSL.1.0.1-00816-QCAMSLSWPLZ-1.517516.3.699646.3`, variant `QCAHNALAMSLKODIAKQ` / `moselle.core.prodQ`, SoC HW `0x6018` (SM7325), **OEM ID `0x1CF` (NT Root CA, ECDSA P-384)**. Reassembly at exact `p_offset` (`b00@0`, `b01@0x1000`, `b02@0x3000`, `b03@0x6000`, `b04@0x7000`, `b05@0x58C000`, `b06@0x5C5000`, `b07@0x607000`, ph8 BSS) preserves TZ signature without re-signing. (A52s pack `wpss.mbn` is build `c3-00228`, OEM ID `0x20` Samsung.) |
| **Board Data (BDF)** | `stock-rom/blobs/modem-image/bdwlan.elf` | `60,000 B` (`0xEA60`), SHA-256 `201a14df...` | Plain ELF32/ARM wrapper (`PT_LOAD` `.data` @ `0x400`, `58,180 B` = `0xE344`). BDF preamble `01 00 04 04`, `0x408`-byte header + TLV records ID `2..34`. **Advertises SAR v2 (`sar_version = 1`)** in firmware `WMI_SERVICE_READY_EXT_EVENTID`. Sent verbatim over QMI `BDF_DOWNLOAD` with `bdf_type = ELF` (or raw `.data` with `bdf_type = BIN`). |
| **Regulatory DB** | `spacewar/regdb.bin` (or pack `regdb.bin`) | `24,278 B` (`0x5ED6`), SHA-256 `711439c2...` | Qualcomm binary regdb: 6-byte header (`F1 91 04 00 37 00`), 201 × 16 B country records (`AF..JP..XA`), plus power/CTL tables. **Mandatory:** downloaded via QMI `BDF_DOWNLOAD` (`bdf_type = REGDB = 4`) before `WLAN_MODE_REQ`. |
| **WPSS QDB & PD JSON** | `qcwlan_ext_wpss7325.inf`: `wpss.qdb` (`245,212 B`), `wpssr.jsn` (`404 B`), `RWPS.bin` (`1,021 B`) | Pack files | `wpss.qdb` mapped via TFTP `\rfs\msm\wpss\readonly\firmware\image\kodiak\wpss.qdb`; `wpssr.jsn` declares `msm/wpss/root_pd`, `qmi_instance_id = 111`. |
| **MAC Address Storage** | `spacewar.dts:1397`: `use-nv-mac;` | — | On Windows, `QcSOCPartition` DPP returns `0xC000009D` (Android device has no Windows DPP partition), `macaddress.txt` is absent, and `WMI_READY_EVENTID` reports **`00:00:00:00:00:00`** (`kdlog.txt:1104`). `qcwlan7325` synthesizes a locally-administered MAC (`02:03:7f:xx:xx:xx`) and sets it via `WMI_PDEV_SET_BASE_MACADDR_CMDID (0x400D)`. Exact factory MAC location on Nothing's Android `persist` partition (`/mnt/vendor/persist/wlan_mac.bin` vs. QMI DMS NV `4678`) is **`[UNVERIFIED ON LIVE HW]`**. `EpiWifi.sys` should support (1) registry `NetworkAddress` override, (2) optional `wlan_mac.bin` / `macaddress.txt` file in DriverStore/registry, (3) deterministic locally-administered MAC derived from SoC serial/SMBIOS UUID as fallback, pushed via `WMI_PDEV_SET_BASE_MACADDR_CMDID`. |
| **Calibration (`caldb` / XO)** | Optional `caldb.bin`, `wlfw_cal_00..04.bin`, PMIC XO cal | — | `kdlog.txt:43–55, 804`: `wlfw_cal_*.bin` and DPP PMIC XO cal all fail (`0xC0000034`/`0xC000009D`) on Spacewar; firmware falls back cleanly to BDF/FW defaults (`"Informing FW to use FW default"`). Cold-boot calibration (`DoColdCalibration`, mode 7) is optional (`0` by default in `qcwlan7325.inf` regtable). |

---

### 1.5 ACPI DSDT Binding & Current `qcwlan7325.sys` Behavior (`sarv2-allow`)

#### DSDT Device Hierarchy (`DSDT.dsl:13033–16049`, `v35/v36` proven chain)
```
\_SB
 ├── PILC  (ACPI\QCOM06E0)  qcpil.sys        — PIL TZ loader; SubsystemLoad\WPSS = 0x9AE00000 / 0x1900000
 ├── RPEN  (ACPI\QCOM06E1)  qcrpen.sys       — Reset Power Error Notifier
 ├── IPCC  (ACPI\QCOM06C2)  qcipcc7325.sys   — IPCC interrupt controller (GSIs 0x105..0x107, 0x2EA)
 ├── GLNK  (ACPI\QCOM0A84)  qcglink7325.sys  — _DEP {IPCC, RPEN}; GLINK SMEM + SMP2P {F9D15453-...}
 ├── IPC0  (ACPI\QCOM0A0D)  qcipcrouter7325  — _DEP {GLNK}; Transport 4 = SMEM / RemoteSS="wpss" / PortName="IPCRTR"
 ├── SSDD  (ACPI\QCOM0A20)  qcsubsys7325.sys — _DEP {GLNK}; initializes QSM QoS mutex (prevents BugCheck 0x0A)
 ├── TFTP  (ACPI\QCOM06DC)  QcTftpKmdf.sys   — Remote FS TFTP server for wpss.qdb
 ├── PDSR  (ACPI\QCOM06DF)  qcpdsr           — PD Service Registry (json\wpssr\path -> wpssr.jsn)
 ├── MMU0  (ACPI\QCOM0A09)  qcsmmu7325.sys   — APPS SMMU 0x15000000 (CB53 Client 0x11 SID 0x1C00 mask 0x1)
 ├── WLTM  (ACPI\QCOM0AD5)  qcwlan_ext7325   — _DEP {WPSS, SBTD}; WLAN Thermal Mitigation QMI "wlan_tmd" inst 0x10
 └── WPSS  (ACPI\QCOM0AE2)  qcsubsys7325.sys — _DEP {SSDD} (DSDT v35+); _CRS GSI 0x26B (WDOG); Mappings from qcwlan_ext_wpss7325.inf
      └── QWLN (_ADR = 0)   Enumerated by qcsubsys Desktop\0 -> PDO "WPSS\VEN_QCOM&DEV_0A28&SUBSYS_IDP07325"
                            _DEP {PEP0, MMU0, IPC0}; _PRW {0,0}; _S0W=3; _S4W=3; _PRR {WRST}
                            _CRS: Mem 0x17A10040 (0x10), Mem 0x80C00000 (0xC00000), 32× IRQ GSI 0x320..0x33F (0x33C Wake)
```

#### How `qcwlan7325.sys` Binds & Why Two Patches Were Mandatory
1. **PnP Binding:** `qcsubsys7325.sys` (bound to `ACPI\QCOM0AE2`) loads `wpss.mbn` via `qcpil.sys` (`\Device\PIL`), verifies `HKR\Mappings` (from `qcwlan_ext_wpss7325.inf`, else `0xC0000225`), and enumerates child PDO `WPSS\VEN_QCOM&DEV_0A28&SUBSYS_IDP07325\3&37f13ffa&0&0` from `Desktop\0` (`DeviceObjectName="QWLN"`, `_HID="QCOM0A28"`). `qcwlan7325.inf` matches `WPSS\VEN_QCOM&DEV_0A28`.
2. **Gate 1 — Firmware Version Check (`WlanFwVersionValidation` `+0x12DBA8`):** `qcwlan7325.sys` compares `(QMI_CAP.fw_version & 0x7FFF) == atoi(reg "fwVersion")`. A52s INF shipped `"00228"`, while Nothing's stock WPSS reports **`816`** (`WLAN.MSL.1.0.1-00816`). Updating `fwVersion` to `"00816"` passes this gate.
3. **Gate 2 — `sarv2-allow` Binary Patch (`RVA 0x12D0E8` / file offset `0x12C4E8`):** Nothing's stock `bdwlan.elf` causes firmware to report `sar_version = 1` ("SAR limit feature from BDF - v2") in `WMI_SERVICE_READY_EXT_EVENTID`. In `qcwlan7325.sys`, `SarInit` (`+0x2D000`) explicitly rejects `field == 1` with `0xC0000001` (`orr w19, wzr, #0xc0000001` = `f30b0232`). Patching that single instruction to `mov w19, wzr` (`f3031f2a`) bypasses the rejection so `MpInitializeAdapter` succeeds. **In `EpiWifi.sys`, neither artificial gate exists:** we accept any `WLAN.MSL.1.0.1-*` firmware build and cleanly support SAR v1/v2/v3 (or gracefully ignore SAR backoff if no ACPI `QPWL` table is present).

---

## 2. Linux `ath11k` WCN6750 Bring-up & Control/Data Path Architecture

This section maps mainline Linux `drivers/net/wireless/ath/ath11k/` (`core.c`, `ahb.c`, `hw.c`, `qmi.c`, `ce.c`, `htc.c`, `wmi.c`, `hal.c`, `dp.c`, `dp_tx.c`, `dp_rx.c`, `mac.c`, `reg.c`, `wow.c`) directly onto Spacewar's verified WCN6750 hardware.

### 2.1 WCN6750 Hardware Parameters (`ATH11K_HW_WCN6750_HW10`)

Cross-checked between mainline `ath11k/core.c` and Spacewar live `kdlog.txt`:

| Parameter | Value for WCN6750 (`hw1.0`) | Spacewar Live Evidence (`kdlog.txt`) |
|---|---|---|
| `hw_rev` / `target_type` / `hif_type` | `ATH11K_HW_WCN6750_HW10` / `0x1C` (`TARGET_TYPE_QCA6750`) / `0x17` (`HIF_TYPE_QCA6750`) | Line 739: `hif_type = 0x17, target_type = 0x1c` |
| `qmi_service_id` / `qmi_service_ins_id` | Service **`0x45` (`WLFW`)**, IDL v1, Instance **`0x03`** (`ATH11K_QMI_WLFW_SERVICE_INS_ID_V01_WCN6750`) | `report_qcwlan_start.md`: lib v6, svc `0x45`, IDL v1, max msg `6188` |
| `max_radios` / `single_pdev_only` | `1` / `true` (`pdev_id = 1`, `phy_id = 0`, `DBS = 0`, `SBS = 0`) | Lines 1049–1085: `num of hw modes [1]`, `MAC0: tx_ss:2 rx_ss:2 bw_idx:7 band_cap:3` |
| `ce_count` / `target_ce_count` | **`9`** (`CE0..CE8`; CE6 and CE8 target-autonomous) | Line 808: `_hif_config_ce, ce_count 9` |
| `max_tx_ring` (TCL) | **`3`** (`DP_TCL_NUM_RING_MAX_QCA6390` — TCL1, TCL2, TCL3/CMD) | `ath11k/hw.c` (`wcn6750_ops`) |
| `num_reo_dest_rings` | **`4`** (REO1..REO4) | Line 941: `dp_soc_cmn_setup: num_reo_dest_rings 4` |
| `rxdma1_enable` / `num_rxdma_per_pdev` / `rx_mac_buf_ring` | `false` / `1` / `true` (`dp_rxdma_ring_config: DBS disabled, max_mac_rings 1`) | Line 1176 |
| `hal_desc_sz` | `sizeof(struct hal_rx_desc_wcn6855)` (`hal_rx_desc_wcn6855` TLV layout) | Matches `TARGET_TYPE_QCA6750` / Hastings-Moselle HAL |
| `supports_regdb` / `current_cc_support` | `true` / `true` | `regdb.bin` loaded + `WMI_REG_CHAN_LIST_CC_EXT_EVENTID (0x3A003)` |
| `credit_flow` | `true` (EP2 WMI starts with **1 credit**!) | Lines 980, 1201: `Endpoint2 initial credit:1`, `HTCProcessCreditRpt` |
| `static_window_map` / `supports_shadow_regs` | **`true`** (DP window 1, CE window 2) / **`true`** (shadow regs v2) | Lines 795, 1191: `hal_get_shadow_config`, `wait a moment to allow shadow update` |
| `fixed_fw_mem` / `fixed_bdf_addr` | **`true`** (fixed 12 MiB MSA0 @ `0x80C00000`) / `false` (QMI chunked BDF download) | Line 144: `wlan_update_msa0_addr: msa at 0xD8C01000, size 0xC00000` |
| `support_fw_mac_sequence` / `vdev_start_delay` | `true` / `true` | Mainline `ath11k/core.c` |
| `HTT` Protocol Version | Target **`3.104`** (compatible with `ath11k` HTT 3.x) | Line 1178: `target uses HTT version 3.104` |

---

### 2.2 Boot & QMI `WLFW` (`0x45`) Handshake State Machine

On Windows, WPSS (`wpss.mbn`) is booted by `qcsubsys7325` + `qcpil` (or our future Tier 3 OSS PAS loader). Once WPSS's Hexagon QDSP6 boots, it opens the GLINK `"wpss"` / `"IPCRTR"` edge and publishes **QMI Service `0x45` (`WLFW`, version `1`, instance `0x03`)** on QRTR / IPC Router (`\Device\IPC`, PnP interface `{58354DB3-F2A3-406A-A5FD-3EA0D99DDCDB}`).

#### Complete QMI Message Sequence (Order Proven in `report_qcwlan_start.md` §3a + `ath11k/qmi.c`)

```mermaid
sequenceDiagram
    participant Host as EpiWifi (Host)
    participant IPCR as IPC Router / QRTR (GLINK wpss:IPCRTR)
    participant WPSS as WCN6750 WPSS Firmware (Svc 0x45)

    Host->>IPCR: Lookup QMI Service 0x45 (inst 0x03, timeout 6s)
    IPCR-->>Host: Service Ready (node/port)
    Host->>WPSS: 1. QMI_WLFW_INDICATION_REGISTER_REQ_V01 (0x0020)
    WPSS-->>Host: IND_REGISTER_RESP (fw_status bit2 = already_ready?)
    Host->>WPSS: 2. QMI_WLFW_HOST_CAP_REQ_V01 (0x0034)
    Note right of Host: num_clients=1, wake_msi=828 (GSI 0x33C), host_ddr_support, mem_cfg_mode=0, cal_done
    WPSS-->>Host: HOST_CAP_RESP
    WPSS--)Host: 3. QMI_WLFW_REQUEST_MEM_IND_V01 (0x0035)
    Note left of WPSS: Requests MSA0 (12 MiB fixed 0x80C00000->IOVA), BDF/Cal/M3/Host-DDR chunks
    Host->>WPSS: 4. QMI_WLFW_RESPOND_MEM_REQ_V01 (0x0036)
    Note right of Host: Returns 32-bit CB53 IOVAs + sizes + types
    WPSS--)Host: 5. QMI_WLFW_FW_MEM_READY_IND_V01 (0x0037)
    Host->>WPSS: 6. QMI_WLFW_CAP_REQ_V01 (0x0024)
    WPSS-->>Host: CAP_RESP (chip_id, chip_family, board_id, soc_id, fw_version, fw_build_id)
    Host->>WPSS: 7. QMI_WLFW_DEVICE_INFO_REQ_V01 (0x004C)
    WPSS-->>Host: DEVICE_INFO_RESP (bar_addr, bar_size >= 0x200000)
    Note right of Host: MmMapIoSpaceEx(bar_addr, bar_size)
    Host->>WPSS: 8. QMI_WLFW_BDF_DOWNLOAD_REQ_V01 (0x0025) [type=REGDB (4)]
    Note right of Host: Stream regdb.bin in <= 6144 B chunks (total_size, seg_id, end)
    WPSS-->>Host: BDF_DOWNLOAD_RESP
    Host->>WPSS: 9. QMI_WLFW_BDF_DOWNLOAD_REQ_V01 (0x0025) [type=ELF (0)]
    Note right of Host: Stream bdwlan.elf (60,000 B) in <= 6144 B chunks
    WPSS-->>Host: BDF_DOWNLOAD_RESP
    Host->>WPSS: 10. (Optional) QMI_WLFW_M3_INFO_REQ_V01 (0x003C) / Coldboot Cal (mode=7)
    WPSS--)Host: 11. QMI_WLFW_FW_INIT_DONE_IND_V01 (0x0038) [timeout 60s]
    Host->>WPSS: 12. QMI_WLFW_WLAN_INI_REQ_V01 (0x002F) [optional diag/ini]
    Host->>WPSS: 13. QMI_WLFW_WLAN_CFG_REQ_V01 (0x0023)
    Note right of Host: target_ce_cfg[9], svc_to_ce_map[14], shadow_reg_v2_cfg[<=36]
    WPSS-->>Host: WLAN_CFG_RESP
    Host->>WPSS: 14. QMI_WLFW_WLAN_MODE_REQ_V01 (0x0022) [mode = 0 (MISSION)]
    WPSS-->>Host: WLAN_MODE_RESP -> Target enters Mission Mode; CE/HTC ready!
```

#### Exact QMI `WLFW` Message IDs & Key TLVs (`ath11k/qmi.h` & `qcwlan7325.sys`)

| Msg ID | Symbol | Direction | Key Fields / WCN6750 Notes |
|---:|---|---|---|
| `0x0020` | `QMI_WLFW_INDICATION_REGISTER_REQ/RESP_V01` | H→T | Enables `fw_ready`, `initiate_cal_update`, `initiate_cal_download`, `msa_ready`, `pin_connect_result`, `request_mem`, `fw_mem_ready`, `fw_init_done`, `cal_done`, `qdss_trace_*`, `xo_cal`. If `RESP.fw_status & 0x04` (warm reload where WPSS stayed up — seen in `kdlog.txt:786` `fw status 0xc`), skip steps 2–11 and reuse cached `bar_addr`/`bar_size` + jump to `WLAN_CFG` / `WLAN_MODE`! |
| `0x0022` | `QMI_WLFW_WLAN_MODE_REQ/RESP_V01` | H→T | `mode`: `0 = QMI_WLFW_MISSION_V01`, `1 = FTM`, `4 = OFF` (teardown, `kdlog.txt:1487`), `7 = COLD_BOOT_CAL`. Optional `hw_debug_info` / `pmic_xo` TLV. |
| `0x0023` | `QMI_WLFW_WLAN_CFG_REQ/RESP_V01` | H→T | Passes `tgt_cfg` (9 CE pipe configs), `svc_cfg` (service-to-pipe map), and `shadow_reg_v2` (up to 36 `{addr}` entries for target-managed shadow registers). |
| `0x0024` | `QMI_WLFW_CAP_REQ/RESP_V01` | H→T | Returns `chip_info` (`chip_id`, `chip_family`), `board_info.board_id`, `soc_info.soc_id`, `fw_version_info` (`fw_version`, `fw_build_timestamp`), `fw_build_id` (`"WLAN.MSL.1.0.1-00816..."`). |
| `0x0025` | `QMI_WLFW_BDF_DOWNLOAD_REQ/RESP_V01` | H→T | Chunked transfer (`max_chunk = 6144` bytes; `qcwlan` max QMI msg = `6188` B). `bdf_type`: `0 = ELF` (`bdwlan.elf`), `1 = BIN`, `4 = REGDB` (`regdb.bin`), `5 = CALDATA`. Fields: `valid`, `file_id`, `total_size`, `seg_id`, `data_len`, `data[]`, `end` (1 on final chunk). |
| `0x0026` | `QMI_WLFW_CAL_REPORT_REQ/RESP_V01` | H→T | Reports calibration/BDF load status or triggers coldboot cal completion. |
| `0x0034` | `QMI_WLFW_HOST_CAP_REQ/RESP_V01` | H→T | `num_clients = 1`, `wake_msi = 828` (GSI `0x33C`), `gpios`, `nm_modem`, `bdf_support = 1`, `bdf_cache_support`, `m3_support`, `m3_cache_support`, `cal_filesys_support`, `cal_done`, `mem_bucket`, `ddr_range`, `host_build_type`. |
| `0x0035` | `QMI_WLFW_REQUEST_MEM_IND_V01` | T→H | Array of `{size, type}` segments: `MSA (1)` → map fixed `0x80C00000` (`12 MiB`) to CB53 IOVA; `BDF_MEM (0)` / `HOST_DDR (2)` / `CALDB (3)` / `M3_DUMP (4)` → allocate contiguous nonpaged RAM, map via CB53 to 32-bit IOVA! |
| `0x0036` | `QMI_WLFW_RESPOND_MEM_REQ/RESP_V01` | H→T | Returns `{addr (32-bit CB53 IOVA), size, type}` for each requested segment. |
| `0x0037` | `QMI_WLFW_FW_MEM_READY_IND_V01` | T→H | Target confirms MSA/DDR regions are accessible; host may now issue `CAP`, `DEVICE_INFO`, `REGDB`, `BDF`. |
| `0x0038` | `QMI_WLFW_FW_INIT_DONE_IND_V01` | T→H | Firmware initialized with BDF+regdb; ready for `WLAN_CFG` + `WLAN_MODE(MISSION)`. |
| `0x003C` | `QMI_WLFW_M3_INFO_REQ/RESP_V01` | H→T | Optional M3 dump buffer registration (`addr`, `size`). |
| `0x004C` | `QMI_WLFW_DEVICE_INFO_REQ/RESP_V01` | H→T | **SNOC/WCN6750 critical:** Returns `bar_info.bar_addr` (64-bit PA) and `bar_info.bar_size` (`>= 0x200000` = 2 MiB). Verified in `qcwlan7325.sys` at `0x140122648`. |
| `0x004E` | `QMI_WLFW_CAL_DONE_IND_V01` | T→H | Indicates cold-boot calibration completed (if mode `7` was used). |

> **Cold-boot vs. Warm-reload Trap:** On Windows, if `EpiWifi.sys` unloads and reloads without WPSS restarting, WPSS remains alive (`fw_status` bit 2 set in `INDICATION_REGISTER_RESP`, as observed in `kdlog.txt:786`). Either send `WLAN_MODE_REQ(OFF = 4)` on clean `D0Exit`/`ReleaseHardware` AND handle the `fw_status & 0x04` fast-path (cache `bar_addr`/`bar_size`, or re-query `DEVICE_INFO_REQ`), or request WPSS restart via `\Device\SUBSYS_WPSS` IOCTL `0x81292004`.

---

### 2.3 WCN6750 SNOC Register Windowing & Shadow Registers

This is the **single most important WCN6750 hardware quirk** compared to IPQ8074/QCA6390:

1. **Static 2 MiB Window Map (`ahb.c`: `ath11k_ahb_read32_wcn6750` / `write32_wcn6750`):**
   WCN6750's internal UMAC/DP (`0x00A00000..`) and CE (`0x01B80000..`) registers lie outside the `2 MiB` (`0x00200000`) BAR aperture. WCN6750 hardware provides **static address windows** (`ATH11K_PCI_WINDOW_START = 0x80000`, `ATH11K_PCI_WINDOW_RANGE_MASK = 0x7FFFF` = 512 KiB per window):
   - **Direct range (`offset < 0x80000`):** `BAR + offset` (includes shadow registers at `0x000008FC..0x00000998`!).
   - **Window 1 — DP / UMAC (`(offset ^ 0x00A00000) < 0x80000`):** `BAR + 0x80000 + (offset & 0x7FFFF)` (covers REO `0x00A38000`, TCL `0x00A44000`, WBM `0x00A34000`, UMAC global `0x00A00000`).
   - **Window 2 — Copy Engine (`(offset ^ 0x01B80000) < 0x80000`):** `BAR + 0x100000 + (offset & 0x7FFFF)` (covers `WFSS_CE` `0x01B80000..0x01B8FFFF`).
   - **Dynamic/Fallback Window (if accessing CMEM or SRAM outside static windows):** Program the window select register (`PCIE_REMAP_BAR_CTRL` / `WCN6750` remap) under a spinlock, or use `HAL_SHADOW_REG`. Exact WCN6750 CMEM/fallback window register offset on Spacewar silicon is `[UNVERIFIED ON LIVE HW]` (not needed for normal CE/DP mission mode, which uses only Window 0/1/2 + shadow registers!).

2. **Shadow Register v2 (`HAL_SHADOW_BASE_ADDR = 0x000008FC`):**
   Writing directly to UMAC/CE ring Head/Tail pointer registers while WCN6750 is in low-power sleep/ILP can hang the SNOC bus or wake the target unnecessarily. Instead:
   - During `QMI_WLFW_WLAN_CFG_REQ_V01`, the host sends an array `shadow_reg_v2[N]` (`N <= 36`) listing the **target physical register addresses** of host-written SRNG Head/Tail pointers (CE0/3/4 SRC HP, CE1/2/5/7 DST HP, TCL1/2/CMD HP, REO1–4 TP, REO_CMD HP, WBM2SW0–2 TP, WBM_IDLE_LINK HP, RXDMA_BUF HP, etc.).
   - Firmware maps slot `i` (`0 <= i < N`) to **`BAR + 0x000008FC + (4 * i)`** (`HAL_SHADOW_REG(i)`).
   - At runtime, the host updates a ring's HP or TP by writing a single 32-bit MMIO store to `BAR + 0x8FC + 4*i` (`WRITE_REGISTER_ULONG`) — **no force-wake required**!
   - Target-updated pointers (TP of SRC rings, HP of DST rings) are DMA-written by hardware directly into host coherent memory (`hp_addr` / `tp_addr` 32-bit slots allocated in CB53 IOVA space — visible in `kdlog.txt:790–791, 1168`: `hp_addr 0xdaf97000 tp_addr 0xdaf96200`).

3. **Key WCN6750 HAL Register Offsets (`ath11k/hw.c` `wcn6750_regs`):**
   - `HAL_SEQ_WCSS_UMAC_OFFSET` = `0x00A00000`
   - `HAL_SEQ_WCSS_UMAC_REO_REG` = `0x00A38000`
     - `hal_reo1_ring_base_lsb` = `0x01EC`, `msb` = `0x01F0`, `id` = `0x01F4`, `misc` = `0x01FC`, `reo2_base_lsb` = `0x0244`
     - `REO_R0_DESTINATION_RING_CTRL_IX_2` / `IX_3` = `0x43214321` (distributes RSS flows across REO1..REO4; live-confirmed `kdlog.txt:954–955`!)
     - `REO_R0_ERROR_DESTINATION_MAPPING_IX_0` = `0x05055555` (live-confirmed `kdlog.txt:956`!)
   - `HAL_SEQ_WCSS_UMAC_TCL_REG` = `0x00A44000`
     - `hal_tcl1_ring_base_lsb` = `0x0694`, `msb` = `0x0698`, `id` = `0x069C`, `misc` = `0x06A4`, `tp_addr_lsb` = `0x06B0`, `tp_addr_msb` = `0x06B4`
     - `hal_tcl2_ring_base_lsb` = `0x06EC`, `hal_tcl_ring_base_lsb` = `0x079C`, `hal_tcl_status_ring_base_lsb` = `0x08A4`
   - `HAL_SEQ_WCSS_UMAC_WBM_REG` = `0x00A34000` (WBM idle link, SW release, WBM2SW0–2 TX completion rings)
   - `HAL_CE_WFSS_CE_REG_BASE` = `0x01B80000` (stride `0x1000` per CE pipe `0..8`)
   - `HAL_SHADOW_BASE_ADDR` = `0x000008FC`

---

### 2.4 Copy Engine (CE0–CE8), HTC & WMI Control Plane

#### Copy Engine Table (Verified 1:1 Against `kdlog.txt:808–865` & `ath11k/ce.c` `qca6390/wcn6750`)

| CE ID | Direction | Ring Types | Entries (Live `kdlog.txt` Alloc) | Max Buf | MSI Data (GSI) | Mapped HTC Service(s) |
|---:|---|---|---|---:|---:|---|
| **CE0** | Host → Target | SRC (`8 B/entry`) | `16`–`32` (`0x108` B = 32+1) | `2048 B` | `800` (`0x320`) | `HTC_SVC_RSVD_CTRL (0x0001)` UL |
| **CE1** | Target → Host | DST (`8 B`) + STATUS (`16 B`) | `512` (`0x1008` / `0x2008` B) | `2048 B` | `801` (`0x321`) | `HTT_DATA_MSG_SVC (0x0300)` DL |
| **CE2** | Target → Host | DST (`8 B`) + STATUS (`16 B`) | `32` (`0x108` / `0x208` B) | `2048 B` | `802` (`0x322`) | `HTC_SVC_RSVD_CTRL (0x0001)` + `WMI_CONTROL_SVC (0x0100)` DL |
| **CE3** | Host → Target | SRC (`8 B/entry`) | `32`–`64` (`0x208` B = 64+1) | `2048 B` | `803` (`0x323`) | `WMI_CONTROL_SVC (0x0100)` UL |
| **CE4** | Host → Target | SRC (`8 B/entry`) | `256`–`4096` (`0x8008` B) | `2048 B` | `804` (`0x324`, irq disabled in `ath11k`) | `HTT_DATA_MSG_SVC (0x0300)` UL (HTT H2T setup msgs) |
| **CE5** | Target → Host | DST + STATUS | `512` (`0x1008` / `0x2008` B) | `2048 B` | `805` (`0x325`) | Packet Log / FW Trace (optional; keep disabled in Stage 0–2) |
| **CE6** | Target-only | — | — | — | — | Target autonomous (do not initialize) |
| **CE7** | Target → Host | DST + STATUS | `32` (`0x108` / `0x208` B) | `2048 B` | `807` (`0x327`) | `WMI_CONTROL_DIAG_SVC (0x0107)` DL (optional) |
| **CE8** | Target-only | — | — | — | — | Target autonomous (do not initialize) |

#### HTC Handshake (Live-Confirmed in `kdlog.txt:869–990`)
1. Pre-post RX buffers to CE1, CE2 (and optionally CE5/CE7) DST rings and unmask CE interrupts.
2. Target sends **`HTC_MSG_READY_ID (1)`** on CE2 (`transmit_resources = 1, max_msg_size = 2176`).
3. Host connects endpoints via **`HTC_MSG_CONNECT_SERVICE_ID (2)`** on EP0 (CE0 → CE2) and receives **`HTC_MSG_CONNECT_SERVICE_RESP_ID (3)`**:
   - **EP 0**: `HTC_SVC_RSVD_CTRL (0x0001)` — UL CE0 / DL CE2
   - **EP 1**: `HTT_DATA_MSG_SVC (0x0300)` — UL CE4 / DL CE1 (TX flow control disabled, 0 credits)
   - **EP 2**: `WMI_CONTROL_SVC (0x0100)` — UL CE3 / DL CE2 (**initial credit = 1**! **CRITICAL:** Host MUST implement HTC credit flow control and wait for `HTC_RECORD_CREDITS` trailers on CE2 before sending the next WMI command, otherwise EP2 overflows!)
   - **EP 3** (optional): `0x0107` — DL CE7 (0 credits)
4. Host sends **`HTC_MSG_SETUP_COMPLETE_EX_ID (5)`** on EP0.

#### WMI Initialization & Core Control Commands (Live Spacewar Values from `kdlog.txt:991–1385`)
1. Target sends **`WMI_SERVICE_AVAILABLE_EVENTID (0x00000003)`** (ext bitmaps `0x4D75F488, 0x02DDE942, 0x7C38D15A, 0x6CFDFCB5`; ext2 `0x232CEE6E, 0x00020001`).
2. Target sends **`WMI_SERVICE_READY_EVENTID (0x00000001)`** (`num_rf_chain=2`, `ht_cap=0x381B`, `vht_cap=0x339139F6`, `vht_mcs=0x0103FFFA`, `11ax` supported, `WMI MGMT TX` supported, `fw_build=0x009B4F1A` / `10178330`, `low_2g=2312..2732`, `low_5g=4900..7125` → **6 GHz Wi-Fi 6E capable!**).
3. Target sends **`WMI_SERVICE_READY_EXT_EVENTID (0x00004009)`** (`1` HW mode, `pdev_id=1`, `phy_id=0`, 2×2 MIMO on 2G/5G/6G, `HE` 2G/5G caps, `SAR v2` from BDF).
4. Host responds with **`WMI_INIT_CMDID (0x00000001)`** containing `wmi_resource_config` (live proven values: `num_vdevs=4`, `num_peers=16`, `num_offload_peers=3`, `num_offload_reorder_buffs=3`, `num_peer_keys=2`, `num_tids=36`, `ast_skid_limit=16`, `rx_decap_mode=1` [Ethernet II / 802.3!], `scan_max_pending_req=4`, `num_msdu_desc=1024`, `max_frag_entries=10`, `num_wow_filters=22`, `tx_chain_mask=3`, `rx_chain_mask=3`) + `host_mem_chunks` (if requested).
5. Target sends **`WMI_REG_CHAN_LIST_CC_EXT_EVENTID (0x0003A003)`** (580 bytes — full 2.4/5/6 GHz regulatory channel rules from `regdb.bin`) followed by **`WMI_READY_EVENTID (0x00000002)`** (timeout 10 s).
6. Post-ready WMI bring-up commands:
   - `WMI_PDEV_SET_BASE_MACADDR_CMDID (0x0000400D)` (mandatory since `WMI_READY` reports `00:00:00:00:00:00`!)
   - `WMI_PDEV_SET_PARAM_CMDID (0x00004003)`: `DYNAMIC_BW=1`, `BURST_ENABLE=1`, `TX_CHAINMASK=3`, `RX_CHAINMASK=3`, `ARP_AC_OVERRIDE`, `PCIE_HW_ILP=1`
   - `WMI_SET_CURRENT_COUNTRY_CMDID (0x0003A001)` / `WMI_PDEV_SET_REGDOMAIN_CMDID (0x00004001)` + `WMI_SCAN_CHAN_LIST_CMDID (0x00003003)` (sent in batches, e.g. 58 + 40 channels covering 2.4/5/6 GHz)
   - **Operational WMI set for Station mode:**
     - **VDEV lifecycle:** `WMI_VDEV_CREATE_CMDID (0x5001)` (`type=STA`, `subtype=0`, MAC addr) → `WMI_VDEV_SET_PARAM_CMDID (0x5009)` (DTIM, listen interval, RTS/frag, PMF, TX/RX streams, HE ops) → `WMI_VDEV_START_REQUEST_CMDID (0x5003)` (wait `WMI_VDEV_START_RESP_EVENTID`) → `WMI_VDEV_UP_CMDID (0x5005)` (with `assoc_id` & BSSID) → `WMI_VDEV_DOWN_CMDID (0x5007)` / `WMI_VDEV_STOP_CMDID (0x5006)` / `WMI_VDEV_DELETE_CMDID (0x5002)`.
     - **Peer lifecycle:** `WMI_PEER_CREATE_CMDID (0x6001)` → `WMI_PEER_SET_PARAM_CMDID (0x6005)` (auth, QoS, UAPSD, PMF) → `WMI_PEER_ASSOC_CMDID (0x6007)` (wait `WMI_PEER_ASSOC_CONF_EVENTID`, carries HT/VHT/HE caps, MCS rates, spatial streams, bandwidth) → `WMI_PEER_DELETE_CMDID (0x6002)`.
     - **Scan:** `WMI_START_SCAN_CMDID (0x3001)` + `WMI_STOP_SCAN_CMDID (0x3002)`; receives `WMI_SCAN_EVENTID (0x3001)` (`STARTED`, `FOREIGN_CHANNEL`, `COMPLETED`, `BSS_CHANNEL`) and raw 802.11 Beacons/Probe Responses via **`WMI_MGMT_RX_EVENTID (0x2002)`**.
     - **Management TX/RX (Auth, Assoc, SAE, Action):** `WMI_MGMT_TX_SEND_CMDID (0x2003)` (passing DMA-mapped CB53 IOVA of 802.11 management frame + `desc_id`), completion via `WMI_MGMT_TX_COMPLETION_EVENTID (0x2003)`; RX via `WMI_MGMT_RX_EVENTID (0x2002)`.
     - **Crypto Keys:** `WMI_VDEV_INSTALL_KEY_CMDID (0x500A)` (`WMI_KEY_PAIRWISE` / `WMI_KEY_GROUP`, cipher `AES_CCM` / `AES_GCM` / `AES_GCM_256` / `AES_CMAC` BIP for PMF/WPA3, `key_idx`, `key_len`, `key_data`, `rsc_counter`).
     - **Power / WoW:** `WMI_STA_POWERSAVE_MODE_CMDID (0x7001)`, `WMI_STA_POWERSAVE_PARAM_CMDID (0x7002)`, `WMI_WOW_ENABLE_CMDID`, `WMI_WOW_ADD_WAKE_PATTERN_CMDID`, `WMI_WOW_HOSTWAKEUP_FROM_SLEEP_CMDID`.

---

### 2.5 Data Path Rings (TCL, WBM, REO, RXDMA, HTT) for WCN6750

WCN6750 uses Qualcomm's **Wi-Fi 6 SRNG (Status Ring) datapath architecture** (`ath11k/dp.c`, `dp_tx.c`, `dp_rx.c`, `hal.c`) with hardware Ethernet II (`NWIFI` or `ETHERNET` decap/encap — `rx_decap_mode = 1` Ethernet II is optimal for Windows `NetAdapterCx`!).

| Ring Block | Rings Configured on WCN6750 | Entries (Live `kdlog.txt`) | Direction / Role |
|---|---|---:|---|
| **HW Link Descriptors** | `WBM_IDLE_LINK` (8 banks × `128 KiB` = `1 MiB`, `8192 × 128 B` link descs) | `8192` | Shared hardware scatter/gather link pool (`dp_hw_link_desc_pool_setup`) |
| **TX Data (TCL)** | **3× `SW2TCL` (`TCL1`, `TCL2`, `TCL3`)** + `TCL_CMD` + `TCL_STATUS` | `512`–`3072` (`dp_tx_ring_size=3072`, `4096` sw descs) | Host submits `hal_tcl_data_cmd` descriptors (with `buf_addr_info` pointing to CB53 IOVA of packet or MSDU ext desc + `bank_id`/metadata + `encap_type=ETHERNET` + checksum offload flags) |
| **TX Completion (WBM)** | **3× `WBM2SW` (`WBM2SW0`, `WBM2SW1`, `WBM2SW2`)** | `512`–`4096` | Hardware returns TX completion status (`hal_wbm_release_ring`) with host `desc_id` (`sw_cookie`) so host unmaps/completes `NET_PACKET` |
| **RX Buffer Refill (RXDMA)** | **1× `RXDMA_BUF`** (`ring_id 128`, `htt_ring_id 5`, `4096` entries) + `RXDMA_DST` (`1024`) | `4096` (`2048 B` bufs) | Host replenishes empty CB53 IOVA RX buffers; registered with firmware via `HTT_H2T_MSG_TYPE_SRING_SETUP` on HTC EP1 |
| **RX Reordered Data (REO)** | **4× `REO2SW` (`REO1..REO4`)** (`REO_R0_DESTINATION_RING_CTRL_IX_2/3 = 0x43214321`) | `1024` each | Hardware performs full 802.11 A-MPDU BA reordering, decryption (CCMP/GCMP), 802.11→802.3 decap, and Toeplitz/flow steering into 4 RSS rings! |
| **RX Exceptions / Release** | `REO_EXCEPTION` (`1024`), `REO_REINJECT` (`32`), `REO_CMD` (`128`), `REO_STATUS` (`128`), `WBM2SW_RX_RELEASE` (`1024`) | `32`–`1024` | Handles fragmented frames, BAR/Pn-error frames, PN replay checks, and SW buffer reclaim |
| **HTT Control** | HTC EP1 (CE4 UL / CE1 DL) — `HTT_H2T_MSG_TYPE_VER_REQ`, `SRING_SETUP`, `RX_RING_SELECTION_CFG_EXT` | — | Configures RXDMA/Mon rings, enables `rx_tlv_filter` (MSDU_START, MPDU_START, MSDU_END, ATTENTION), and delivers `HTT_T2H_MSG_TYPE_PEER_MAP` / `PEER_UNMAP` (`peer_id` ↔ MAC/vdev mapping) |

- **Critical WCN6750 802.11ax / 6E Specifics:**
  - Single MAC (`MAC0`, `pdev_id = 1`) capable of **2×2 MIMO**, **2.4 GHz (20/40 MHz)**, **5 GHz (20/40/80/160 MHz)**, and **6 GHz (20/40/80/160 MHz, Wi-Fi 6E)**.
  - Live `kdlog.txt:1058–1149` confirms: `HT` 2×2 LDPC/STBC/SGI, `VHT` 2×2 MCS 0–9 + 160 MHz + SU/MU Beamformee (`ic_vhtcap=0x339139F6`), `HE` 2×2 MCS 0–11 (plus 12/13), STA TWT, OBSS PD / BSS Color collision offload, and 160 MHz (`bw_idx=7`).
  - **6 GHz Note:** 6 GHz channels require **WPA3-SAE / OWE + PMF Mandatory** and use Reduced Neighbor Reports (RNR) from 2.4/5 GHz beacons or PSC (Preferred Scanning Channels) for discovery.

---

### 2.6 Regulatory Domain, SAR & Power-Save / Modern Standby Behavior

- **Regulatory (`regdb.bin` + 11d):** Firmware parses the downloaded `regdb.bin` and emits `WMI_REG_CHAN_LIST_CC_EXT_EVENTID (0x3A003)` containing exact allowed frequencies, max EIRP, PSD (for 6 GHz LPI/SP), DFS, and passive-only flags. On Spacewar (`kdlog.txt:1234–1294`), default BDF regdomain reports `0x3A` (`US`/`840`), and host updates country via `WMI_SET_CURRENT_COUNTRY_CMDID` (when OS/802.11d beacon country IE requests a change) and syncs scan channels via `WMI_SCAN_CHAN_LIST_CMDID`.
- **SAR (`bdwlan.elf` v2):** Nothing's stock `bdwlan.elf` advertises SAR v2 (`sar_version = 1` in `WMI_SERVICE_READY_EXT_EVENTID`). DSDT on Spacewar has no ACPI `QPWL` / geo-offset / 6 GHz bitmap methods (`kdlog.txt:8–16` all return `0xC0000034`). `EpiWifi.sys` records `sar_version` from firmware without failing init; optional SAR table updates can be sent later via `WMI_PDEV_SET_SAR_LIMITS_CMDID`.
- **Power-Save & Modern Standby (AOAC / S0ix):**
  - Connected Idle PS: `WMI_STA_POWERSAVE_MODE_CMDID` (`ENABLE`) + `WMI_PDEV_PARAM_PCIE_HW_ILP = 1`.
  - Modern Standby (`D3` armed for wake, `_S0W = 3` in `QWLN`):
    1. Windows `WiFiCx` installs protocol offloads (`ARP`, `NS`, `RSN GTK rekey`) and wake triggers (`OID_WDI_SET_ADD_WOL_PATTERN`, `NLO` scan, `AP disconnect`, `4-way handshake`).
    2. Driver sends `WMI_ARP_OFFLOAD` / `WMI_NS_OFFLOAD` / `WMI_GTK_OFFLOAD_CMDID` / `WMI_WOW_ADD_WAKE_PATTERN_CMDID` + `WMI_WOW_ENABLE_CMDID`.
    3. Driver suspends CE/DP rings cleanly, leaving **Wake MSI GSI `0x33C` (`828`, `ExclusiveAndWake`)** armed.
    4. On wake interrupt, host executes `WMI_WOW_HOSTWAKEUP_FROM_SLEEP_CMDID`, reads `WMI_WOW_WAKEUP_HOST_EVENTID` (wake reason), calls `WifiAdapterReportWakeReason()`, and resumes rings.
  - Note: Mainline `ath11k` sets `.smp2p_wow_exit = false` on WCN6750 (`hw_params`), meaning WoW exit uses the standard WMI wake command over CE rather than SMP2P toggling (SMP2P `wlan-smp2p-out` is used for fatal-error/SSR signaling). Exact Modern Standby D3 power-collapse behavior with `qcsubsys`/`qcpep` on Spacewar is `[UNVERIFIED ON LIVE HW]`.

---

## 3. Windows `WiFiCx` + `NetAdapterCx` Driver Architecture

All API signatures, structures, WDI versions, and EWDK paths below are verified directly against the locally installed **EWDK `10.0.28000.0`** (`<EWDK>\`) and live **`qcwlan7325.sys`** PE bindings (`WifiCx 1.0.0`, `NetAdapterCx 2.2.0`, `KMDF 1.33`, OS WDI `0x20003`).

### 3.1 Driver & Adapter Initialization Contract

```
DriverEntry
 └── WdfDriverCreate (EvtDriverDeviceAdd = EpiWifiEvtDeviceAdd)

EpiWifiEvtDeviceAdd
 ├── NetDeviceInitConfig(DeviceInit)
 ├── WifiDeviceInitConfig(DeviceInit)
 ├── WdfDeviceInitSetPnpPowerEventCallbacks (PrepareHardware, ReleaseHardware, D0Entry, D0EntryPostInterruptsEnabled, D0Exit)
 ├── WdfDeviceCreate(&DeviceInit, ..., &wdfDevice)
 ├── WIFI_DEVICE_CONFIG_INIT(&wifiCfg, WDI_VERSION_2_0_3,  // or min(OsWdiVer, WDI_VERSION_2_0_3)
 │       EpiWifiEvtSendCommand,
 │       EpiWifiEvtCreateAdapter,
 │       EpiWifiEvtCreateWifiDirectDevice /* optional in Stage 1-2 */)
 └── WifiDeviceInitialize(wdfDevice, &wifiCfg)

EvtDevicePrepareHardware
 ├── Parse _CRS resources: Mem[0] = 0x17A10040 (MSI doorbell), Mem[1] = 0x80C00000 (12 MiB MSA0), 32× Interrupts (GSIs 800..831)
 ├── Open qcsmmu7325 MMUI interface ({36079AE4-...} -> QI {B7DDB2A6-...}) & activate CB53 (Client 0x11, SID 0x1C00 mask 1)
 ├── Map PA 0x17A10000 -> CB53 IOVA (msi_iova + 0x40) & PA 0x80C00000 -> CB53 IOVA (msa0_iova)
 ├── Create WDFINTERRUPT objects for CE (0..5, 7), DP Ext Groups (10..14+), and Wake (28 = GSI 0x33C)
 └── Open IPC Router (\Device\IPC, {58354DB3-...}) + optional \Device\SUBSYS_WPSS

EvtDeviceD0EntryPostInterruptsEnabled (Cold Boot / Resume)
 ├── QMI WLFW (0x45 inst 0x03) bring-up -> DEVICE_INFO -> MmMapIoSpaceEx(bar_addr, bar_size)
 ├── BDF + regdb download -> WLAN_CFG (CE + Shadow v2) -> WLAN_MODE(MISSION)
 ├── CE0..8 + HTC (EP0/1/2) + WMI_INIT -> WMI_READY + Base MAC + Regdomain + Scan Channels
 ├── HAL SRNG + DP Rings (TCL, WBM, REO1..4, RXDMA) + HTT_H2T_SRING_SETUP
 └── Publish WiFiCx Capabilities (all PASSIVE_LEVEL, verified in wificx.h 1.0):
      ├── WifiDeviceSetDeviceCapabilities   (2x2 streams, ActionFrames, MAC randomization, SAE, FastTransition, MU-MIMO)
      ├── WifiDeviceSetStationCapabilities  (Auth/Cipher pairs: Open, WPA2-PSK, WPA3-SAE + CCMP/GCMP/BIP, MFP, KeyTable)
      ├── WifiDeviceSetBandCapabilities     (2.4 GHz, 5 GHz, 6 GHz channel lists & widths 20/40/80/160 MHz from regdb)
      └── WifiDeviceSetPhyCapabilities      (802.11a/b/g/n/ac/ax data rate tables)

EpiWifiEvtCreateAdapter (called by WiFiCx after caps set)
 ├── Check WifiAdapterInitGetType(AdapterInit) == WIFI_ADAPTER_EXTENSIBLE_STATION
 ├── NetAdapterInitSetDatapathCallbacks(AdapterInit, &EvtCreateTxQueue, &EvtCreateRxQueue)
 ├── Configure Tx Demux: WIFI_ADAPTER_TX_WMMINFO_DEMUX_INIT(&wmmDemux) -> WifiAdapterInitAddTxDemux(...)
 ├── NetAdapterCreate(AdapterInit, ..., &netAdapter)
 ├── WifiAdapterInitialize(netAdapter)
 ├── Set NetAdapterSetLinkLayerCapabilities (MaxTx/Rx 2400 Mbps for 11ax 2x2 160MHz), MTU (1500), Permanent/Current MAC
 ├── Set Offload Capabilities (Rx/Tx IPv4/TCP/UDP Checksum, RSS 4 queues -> REO1..4)
 ├── WifiAdapterSetWakeCapabilities & WifiAdapterPowerOffloadSetRsnRekeyCapabilities (Stage 3)
 └── NetAdapterStart(netAdapter)
```

---

### 3.2 WDI Command / OID Contract & OS Supplicant vs. Firmware Split

WiFiCx delivers all control-plane commands to `EvtWifiDeviceSendCommand(WDFDEVICE, WIFIREQUEST)`. The driver inspects `WifiRequestGetMessageId(Request)` (`WDI_*` IDs verified in `dot11wificxintf.h`) and TLV payload via `WifiRequestGetInOutBuffer()`, completes the command with `WifiRequestComplete()` (M3), and sends asynchronous task completions/events via `WifiDeviceReceiveIndication()` (M4).

#### Crucial Architectural Split: What Windows OS (`wlansvc` / `WiFiCx`) Handles vs. What `EpiWifi` + WCN6750 Firmware Handle

| Layer / Operation | Handled by Windows OS (`WiFiCx` / `wlansvc`) | Handled by `EpiWifi.sys` (Host MLME / WMI Glue) | Handled by WCN6750 Firmware |
|---|---|---|---|
| **Scan Scheduling & BSS Cache** | Triggers `WDI_TASK_SCAN`, maintains OS BSS list, renders UI networks | Translates `WDI_TASK_SCAN` (SSIDs, channels, dwell, active/passive) → `WMI_START_SCAN_CMDID`; forwards each Beacon/ProbeResp from `WMI_MGMT_RX_EVENTID` as `WDI_INDICATION_BSS_ENTRY_LIST`; sends `WDI_INDICATION_SCAN_COMPLETE` on `WMI_SCAN_EVENT_COMPLETED` | RF channel hopping, Probe Request TX, Beacon/ProbeResp RX delivery over WMI |
| **802.11 Open Auth & Assoc** | Issues `WDI_TASK_CONNECT` with candidate BSSID(s), SSID, Auth/Cipher algo, Assoc Req IEs (RSN IE, etc.) | Creates VDEV/Peer (`WMI_VDEV_START_REQUEST`, `WMI_PEER_CREATE`), builds & transmits 802.11 Auth + (Re)Assoc Request via `WMI_MGMT_TX_SEND_CMDID`, parses Auth/Assoc Response from `WMI_MGMT_RX_EVENTID`, runs `WMI_PEER_ASSOC_CMDID` + `WMI_VDEV_UP_CMDID`, calls `WifiAdapterAddPeer()`, indicates `WDI_INDICATION_ASSOCIATION_RESULT` + `WDI_INDICATION_CONNECT_COMPLETE` | Air TX/RX of management frames, rate control, BA session setup, link tracking |
| **WPA2-PSK (4-Way EAPOL)** | **100% in Windows OS supplicant!** OS generates/verifies EAPOL-Key M1–M4 frames, sends them as normal `NET_PACKET` TX frames with `NET_PACKET_WIFI_EXEMPTION_ACTION` (unencrypted), and derives PTK/GTK/IGTK | Passes unencrypted EAPOL (`EtherType 0x888E`) through TCL TX and REO RX when port is unauthorized (`OID_WDI_SET_PRIVACY_EXEMPTION_LIST`); on `WDI_SET_ADD_CIPHER_KEYS`, installs PTK/GTK/IGTK via `WMI_VDEV_INSTALL_KEY_CMDID` | Hardware AES-CCMP / GCMP-256 / BIP-CMAC encryption & decryption once keys are installed |
| **WPA3-SAE (Dragonfly)** | **100% cryptography in Windows OS!** OS computes ECC P-256/P-384 `scalar`, `element`, `confirm`, and anti-clogging tokens | During `WDI_TASK_CONNECT` with `WDI_AUTH_ALGO_WPA3_SAE (9)`: indicates `WDI_INDICATION_SAE_AUTH_PARAMS_NEEDED (134)` → OS replies with `WDI_SET_SAE_AUTH_PARAMS (135)` (Commit/Confirm bytes) → driver wraps into 802.11 Auth frame (Algo=`3` SAE, Seq `1`/`2`) and transmits via `WMI_MGMT_TX_SEND_CMDID`; forwards peer SAE Auth frames back via `WDI_INDICATION_SAE_AUTH_PARAMS_NEEDED`; once OS sends `SAE_STATUS_SUCCESS`, driver proceeds to Assoc Request + 4-way EAPOL! | Air TX/RX of SAE Auth frames, PMF management frame protection (BIP) |
| **Roaming (`WDI_TASK_ROAM`)** | Decides when to roam and provides preferred BSSIDs + PMKIDs | Tears down old peer (`WMI_VDEV_DOWN`, `WMI_PEER_DELETE`), authenticates/associates to new BSSID (using PMKID fast re-assoc if provided), updates `WifiAdapterRemovePeer`/`AddPeer`, indicates `WDI_INDICATION_ROAM_COMPLETE` | Channel switch, new peer rate/BA state |
| **Disconnect & Reset** | Issues `WDI_TASK_DISCONNECT` or `WDI_TASK_DOT11_RESET` | Sends 802.11 Deauth via `WMI_MGMT_TX_SEND_CMDID`, `WMI_VDEV_DOWN/STOP`, `WMI_PEER_DELETE`, flushes TX queues, removes peer | Stops beacon monitor, frees peer resources |

> **Key Simplification vs. Linux `mac80211`:** Because Windows `WiFiCx` owns the full WPA2-PSK 4-way handshake, WPA3-SAE Dragonfly cryptography, 802.1X EAP supplicant, PMKID cache, and BSS database in OS user/kernel space, `EpiWifi.sys` needs **ZERO cryptographic math (no ECC/PBKDF2/HMAC-SHA256)** in kernel mode! It only needs a lean **~1,500-LOC 802.11 Station MLME** (Beacon/ProbeResp IE extractor, Auth/Assoc/Deauth frame builder/parser, SAE Commit/Confirm relay, and `WMI_VDEV_INSTALL_KEY` translator).

#### Priority WDI Command & Indication Mapping Table (`dot11wificxintf.h` IDs)

| WDI Message ID | Symbol | Type | `ath11k` / WMI Translation | Stage |
|---:|---|---|---|---|
| `1` | `WDI_TASK_OPEN` | Task | Validate WMI ready, return success | S1 |
| `12` | `WDI_TASK_CREATE_PORT` | Task | `WMI_VDEV_CREATE_CMDID` (STA port `0`) | S1 |
| `4` | `WDI_TASK_SCAN` | Task | `WMI_START_SCAN_CMDID` → `WMI_MGMT_RX_EVENTID` → `WDI_INDICATION_BSS_ENTRY_LIST (62)` → `WDI_INDICATION_SCAN_COMPLETE (60)` | S1 |
| `7` | `WDI_TASK_DOT11_RESET` | Task | Stop scan, `WMI_VDEV_DOWN/STOP`, delete peers, clear keys | S1 |
| `6` | `WDI_TASK_CONNECT` | Task | `WMI_VDEV_START` → `WMI_PEER_CREATE` → Auth (Open or SAE `134`/`135`) → Assoc → `WMI_PEER_ASSOC` → `WMI_VDEV_UP` → `WDI_INDICATION_ASSOCIATION_RESULT (76)` + `CONNECT_COMPLETE (64)` | S2 |
| `8` | `WDI_TASK_DISCONNECT` | Task | TX Deauth → `WMI_VDEV_DOWN/STOP` → `WMI_PEER_DELETE` | S2 |
| `28` | `WDI_SET_PRIVACY_EXEMPTION_LIST` | Set | Allow unencrypted `0x888E` (EAPOL) on TCL TX (`encrypt_type = 0`) | S2 |
| `29` | `WDI_SET_ADD_CIPHER_KEYS` | Set | `WMI_VDEV_INSTALL_KEY_CMDID` (PTK/GTK/IGTK CCMP-128/GCMP-256/BIP) | S2 |
| `134` / `135` | `WDI_INDICATION_SAE_AUTH_PARAMS_NEEDED` / `WDI_SET_SAE_AUTH_PARAMS` | Ind / Set | Relay SAE Commit/Confirm frames to/from `WMI_MGMT_TX_SEND_CMDID` / `WMI_MGMT_RX_EVENTID` | S2 |
| `100` | `WDI_TASK_ROAM` | Task | Fast re-assoc / BSSID switch + `WDI_INDICATION_ROAM_COMPLETE` | S3 |
| `19` / `41` / `79` | `WDI_SET_POWER_STATE` / `NETWORK_LIST_OFFLOAD` / `ADD_WOL_PATTERN` | Set | `WMI_STA_POWERSAVE_*`, `WMI_WOW_ADD_WAKE_PATTERN`, `WMI_WOW_ENABLE` | S3 |

---

### 3.3 `NetAdapterCx` TX/RX Ring Mapping to `ath11k` TCL / WBM / REO / RXDMA

`NetAdapterCx 2.2` uses lock-free **Ring Buffers (`NET_RING_COLLECTION`: `NET_PACKET` + `NET_FRAGMENT`)** with **Polling / Notification** (`EvtPacketQueueAdvance`, `EvtPacketQueueSetNotificationEnabled`, `EvtPacketQueueCancel`) — a **near 1:1 structural match** to Linux NAPI + `ath11k` SRNG rings!

#### TX Path (`NetAdapterCx` TX Queue → WCN6750 `TCL1..3` → `WBM2SW0..2`)
1. **Queue Demux:** Register `WIFI_ADAPTER_TX_WMMINFO_DEMUX_INIT` (8 WMM TIDs `0..7` → mapped to 3 hardware TCL rings: `TCL0` = BE/BK, `TCL1` = VI, `TCL2` = VO/EAPOL).
2. **`EvtTxQueueAdvance`:**
   - Iterate `[BeginIndex .. EndIndex)` of the `NET_PACKET` ring.
   - Check `WifiExtensionGetExemptionAction()` (`NET_PACKET_WIFI_EXEMPTION_ACTION` in `shared/netcx/shared/1.0/net/wifi/exemptionaction.h`) for unencrypted EAPOL frames.
   - Gather `NET_FRAGMENT` physical addresses (`NET_FRAGMENT_LOGICAL_ADDRESS` or bounce into a pre-allocated CB53 IOVA TX slab pool for Stage 2 simplicity, avoiding per-packet SMMU page-table churn! Pre-mapped `4096 × 2048 B = 8 MiB` CB53 IOVA TX buffer pool gives zero SMMU overhead at ~10+ Gbps!).
   - Allocate SW TX descriptor (`sw_cookie` = `pool_id | desc_idx`), populate 32-byte `hal_tcl_data_cmd` (`buf_addr_info = CB53_IOVA`, `encap_type = HAL_TCL_ENCAP_TYPE_ETHERNET`, `data_len`, `tid`, `search_index`/`vdev_id`, IPv4/TCP/UDP checksum flags from `NetExtensionGetPacketChecksum()`), advance TCL SRNG HP, and write **single 32-bit shadow register** `BAR + 0x8FC + 4*tcl_shadow_idx`.
3. **TX Completion (`WBM2SW` MSI → DPC → `NetTxQueueNotifyMoreCompletedPacketsAvailable`):**
   - ISR disables group interrupt (or acknowledges edge MSI) and queues DPC.
   - DPC drains `WBM2SW0..2` SRNG up to budget, extracts `sw_cookie`, frees TX bounce slot, advances `NET_PACKET` `BeginIndex`, and re-arms notification.

#### RX Path (WCN6750 `RXDMA_BUF` → `REO1..4` → `NetAdapterCx` RX Queues)
1. **Pre-mapped RX Buffer Pool:** Allocate `4096 × 2048 B` (`8 MiB`) contiguous nonpaged RX buffers mapped once into CB53 32-bit IOVAs, and populate `RXDMA_BUF` (`ring_id 128`, `htt_ring_id 5`) with `{iova, sw_cookie}`.
2. **4 RSS RX Queues:** Map `REO1..REO4` (`num_reo_dest_rings = 4`, `REO_R0_DESTINATION_RING_CTRL_IX_2/3 = 0x43214321`) 1:1 to 4 `NetAdapterCx` RX queues (`*NumRSSQueues = 4`, `*RssBaseProcNumber = 4` targeting the 4 Cortex-A78 Gold cores `4..7`, matching `qcwlan7325.inf`!).
3. **`EvtRxQueueAdvance`:**
   - **Deliver received frames:** Pop entries from `REO[q]` SRNG (`hal_reo_dest_ring`), look up `sw_cookie` → RX buffer, parse `hal_rx_desc_wcn6855` TLV header (`msdu_len`, `l3_hdr_pad`, `ip_csum_fail`, `l4_csum_fail`, `decap_format == ETHERNET`), populate `NET_FRAGMENT` (either zero-copy via `NetRxQueueInitGetQueueId` / `NET_ADAPTER_RX_CAPABILITIES_INIT_DRIVER_MANAGED` or copy into `NetAdapterCx` system-managed fragment buffer in Stage 2 for rapid bring-up!), set `NET_PACKET_CHECKSUM` verified flags, and advance `BeginIndex`.
   - **Refill `RXDMA_BUF`:** Whenever returned RX buffers accumulate (batch ≥ 32), push fresh `{iova, sw_cookie}` back into `RXDMA_BUF` and write its shadow register.
   - **Exception/Release rings:** Drain `REO_EXCEPTION` and `WBM2SW_RX_RELEASE` in DP Ext Group 4 DPC to return dropped/error buffers to the refill pool so the ring never starves.

---

### 3.4 Zero-FP Kernel Compliance & WDK ARM64 Build / INF Requirements

Verified directly against local EWDK `10.0.28000.0` and Spacewar's proven driver build scripts (`spacewar-port/src/build_epiport.cmd`, `spacewar-camera/epicam/src/build_epicam.cmd`):

- **Zero-FP / Kernel Safety Contract (ARM64):**
  - Strictly **zero `float`/`double`/NEON FP** anywhere in kernel code (`EpiWifi.sys`); all RSSI (dBm), SNR, link speed (Kbps), dwell timers, and credit counters use pure 32/64-bit integer arithmetic.
  - Compiler flags: `/kernel /std:c++17 /permissive- /GR- /EHs-c- /W4 /WX /O2 /GS /Gy /Zi /utf-8 /D_ARM64_ /DARM64 /D_WIN64 /D_WIN32_WINNT=0x0A00 /DWINVER=0x0A00 /DNTDDI_VERSION=0x0A00000C` (and `/D_KERNEL_MODE`).
  - Pass `RtlZeroMemory` / `ExAllocatePool2(POOL_FLAG_NON_PAGED, ...)` exclusively (no deprecated `ExAllocatePoolWithTag`).
  - All `ath11k` portable core locks abstracted over `KSPIN_LOCK` (at `DISPATCH_LEVEL` for rings/CE/HTC) and `FAST_MUTEX` / `KEVENT` (at `PASSIVE_LEVEL` for QMI/WMI waits) — never wait on an event at `DISPATCH_LEVEL`.
- **Exact EWDK `10.0.28000.0` Include & Link Paths (Verified Present in EWDK):**
  - Includes:
    - `%KIT%\Include\10.0.28000.0\km` (contains `dot11wdi.h`, `dot11wificxintf.h`, `dot11wificxtypes.hpp`, `wditypes.hpp`)
    - `%KIT%\Include\10.0.28000.0\km\wificx\1.0` (`wificx.h`, `wificxtypes.h`, `wificxpoweroffload.h`, `wificxwakesource.h`)
    - `%KIT%\Include\10.0.28000.0\km\netcx\kmdf\adapter\2.2` (`netadapter.h`, `nettxqueue.h`, `netrxqueue.h`)
    - `%KIT%\Include\10.0.28000.0\shared\netcx\shared\1.0` (`net\wifi\exemptionaction.h`, `net\packet.h`, `net\checksum.h`)
    - `%KIT%\Include\wdf\kmdf\1.33` (`wdf.h`)
  - Static Stub Libraries (`arm64`):
    - `%KIT%\Lib\10.0.28000.0\km\arm64\wificx\1.0\wificxstub.lib`
    - `%KIT%\Lib\10.0.28000.0\km\arm64\netcx\kmdf\adapter\2.2\netadaptercxstub.lib`
    - `%KIT%\Lib\wdf\kmdf\arm64\1.33\wdfdriverentry.lib` + `wdfldr.lib`
    - `%KIT%\Lib\10.0.28000.0\km\arm64\ntoskrnl.lib`, `hal.lib`, `wmilib.lib`, `BufferOverflowFastFailK.lib`
- **INF Requirements (`EpiWifi.inf`, matching `qcwlan7325.inf` + `WiFiCx 1.0` / `NetAdapterCx 2.2`):**
  - Target HWID: **`WPSS\VEN_QCOM&DEV_0A28`** (drop-in replacement for `qcwlan7325.sys` without changing DSDT or `qcsubsys`!).
  - Class: `Net`, `ClassGUID = {4d36e972-e325-11ce-bfc1-08002be10318}`, `PnpLockdown = 1`.
  - `[EpiWifi.ndi.NTARM64]`:
    - `Characteristics = 0x84` (`NCF_PHYSICAL | NCF_HAS_UI`), `BusType = 5` (or `1` / `15` PNPBus; `5` proven on Spacewar!)
    - `*IfType = 71` (`IF_TYPE_IEEE80211`), `*MediaType = 16` (`NdisMediumNative802_11`), `*PhysicalMediaType = 9` (`NdisPhysicalMediumNative802_11`)
    - `*IfConnectorPresent = 1`, `*ConnectionType = 1`, `*DirectionType = 0`, `*AccessType = 2`, `*HardwareLoopback = 0`
    - `HKR, Ndi, Service, 0, "EpiWifi"`, `HKR, Ndi\Interfaces, UpperRange, 0, "ndis5"`, `HKR, Ndi\Interfaces, LowerRange, 0, "wlan,ethernet"`
  - `[EpiWifi.ndi.NTARM64.Wdf]`: `KmdfService = EpiWifi, EpiWifi_wdfsect` (`KmdfLibraryVersion = 1.33`).
  - `[EpiWifi.ndi.NTARM64.Interfaces]`: Keep `AddInterface = {9B8EC8E5-7F1B-4970-A38D-51901FECE0A5},, EpiWifi.I.addPath` (`HKR,, Local,, %13%\wpss.mbn`) so `qcsubsys`/`qcpil` continues locating Nothing's stock `wpss.mbn` at runtime!
  - CopyFiles (`DestinationDirs = 13`): `EpiWifi.sys` (firmware blobs `wpss.mbn`, `bdwlan.elf`, `regdb.bin` are supplied by user/install script from stock ROM, never committed to git).

---

## 4. Implementation-Ready Module Blueprint & Staged Bring-up Roadmap

### 4.1 Clean Repository & Module Layout (`spacewar-wifi`)

Strictly separate **portable, host-unit-testable C11/C++17 WCN6750 core** from **Windows kernel / `WiFiCx` / Qualcomm-bus glue** (so Tier 3 OSS IPC/PIL/SMMU can swap cleanly underneath later):

```
spacewar-wifi/
├── README.md
├── LICENSE                              # Dual MIT / BSD-3-Clause (matching ath11k / spacewar-*)
├── core/                                # 100% OS-independent, zero-FP C++17 (unit-testable on host x64/ARM64!)
│   ├── include/ath11k_os_shim.h         # Thin PAL: mmio_read32/write32, dma_alloc/free, spinlock, sleep, qmi_tx/rx
│   ├── wcn6750_hw.h                     # Exact wcn6750_regs, static window map, shadow_reg_v2 table, CE0..8 config
│   ├── qmi_wlfw.h / qmi_wlfw.cpp        # QMI TLV wire codec + WLFW 0x45 state machine (0x20..0x4C, BDF/regdb chunker)
│   ├── hal_srng.h / hal_srng.cpp        # SRNG init, shadow-reg HP/TP updates, TCL/WBM/REO/RXDMA descriptor codecs
│   ├── ce.h / ce.cpp                    # Copy Engine 0..8 ring manager + RX buffer replenish + IRQ demux
│   ├── htc.h / htc.cpp                  # HTC handshake, EP0/1/2 framing, strict EP2 credit flow control
│   ├── wmi.h / wmi.cpp                  # WMI TLV builder/parser (INIT, PDEV, VDEV, PEER, SCAN, MGMT_TX/RX, KEY, WOW)
│   ├── dp_tx.h / dp_tx.cpp              # TX descriptor pool, TCL ring enqueue, WBM2SW completion reaper
│   ├── dp_rx.h / dp_rx.cpp              # RXDMA refill pool, REO1..4 + REO_ERR + WBM_REL drain, hal_rx_desc_wcn6855 parser
│   ├── regdb.h / regdb.cpp              # WMI_REG_CHAN_LIST_CC_EXT parser + 2.4/5/6 GHz channel table builder
│   └── mlme_sta.h / mlme_sta.cpp        # Lean 802.11 STA MLME: Beacon/ProbeResp IE parser, Auth/SAE/Assoc/Deauth builder
├── win/                                 # Windows 11 ARM64 KMDF + WiFiCx 1.0 + NetAdapterCx 2.2 glue
│   ├── bus/
│   │   ├── smmu_cb53.h / .cpp           # qcsmmu7325 MMUI client (CB53, Client 0x11, SID 0x1C00 mask 1, 32-bit IOVA allocator)
│   │   ├── ipcr_qmi.h / .cpp            # \Device\IPC ({58354DB3-...}) QMI transport client (swappable for Tier 3 OSS QRTR!)
│   │   ├── subsys_wpss.h / .cpp         # Optional \Device\SUBSYS_WPSS handle & SSR IOCTL 0x81292004
│   │   └── fw_loader.h / .cpp           # ZwCreateFile reader for bdwlan.elf, regdb.bin, optional macaddress.txt
│   ├── driver/
│   │   ├── driver.cpp                   # DriverEntry, EvtDeviceAdd, PrepareHardware, D0EntryPostInterruptsEnabled, D0Exit
│   │   ├── wificx_caps.cpp              # WifiDeviceSet{Device,Station,Band,Phy}Capabilities from WMI_SERVICE_READY_EXT
│   │   ├── wificx_oid.cpp               # EvtWifiDeviceSendCommand dispatcher (WDI TLV <-> mlme_sta/wmi) + indications
│   │   ├── netcx_datapath.cpp           # EvtCreateTxQueue/RxQueue, Advance/Notify/Cancel <-> dp_tx/dp_rx
│   │   ├── wowlan_pm.cpp                # Stage 3: Modern Standby D3/D0, Wake MSI GSI 0x33C, ARP/NS/GTK offload
│   │   └── EpiWifi.inf                  # WiFiCx 1.0 / NetAdapterCx 2.2 / KMDF 1.33 INF for WPSS\VEN_QCOM&DEV_0A28
│   └── probe/                           # Stage 0 standalone CLI bring-up probe (no WiFiCx dependency!)
│       ├── EpiWifiProbe.inf             # Minimal KMDF driver on WPSS\VEN_QCOM&DEV_0A28 (or IOCTL side-channel)
│       ├── probe_driver.cpp             # Drives core/ through QMI -> BDF/regdb -> CE/HTC -> WMI_READY + raw scan dump
│       └── epiwifi_cli.cpp              # User-mode CLI (epiwifi.exe status|qmi|wmi|scan|regs|dump)
├── tests/                               # Host unit tests (run on PC without phone!)
│   ├── test_qmi_codec.cpp               # Wire-format golden tests for QMI WLFW 0x20..0x4C TLVs
│   ├── test_wmi_tlv.cpp                 # WMI_INIT / SCAN / PEER_ASSOC / MGMT_TX TLV packing & parsing
│   ├── test_srng_ce.cpp                 # Ring wrap-around, shadow register index mapping, fake MMIO BAR
│   └── test_mlme_frames.cpp             # 802.11 Beacon/ProbeResp/Auth/SAE/Assoc frame parse & build tests
└── scripts/
    ├── build_epiwifi.cmd                # EWDK 10.0.28000.0 ARM64 compile + inf2cat + infverif + signtool
    └── build_host_tests.cmd             # Host x64 unit test runner
```

---

### 4.2 Staged Bring-up Roadmap & Gate Criteria

#### Stage 0 — Hardware Bring-up & `WMI_READY` CLI Probe (`EpiWifiProbe.sys` + `epiwifi.exe`)
- **Goal:** Prove end-to-end OSS ownership of WCN6750 without `WiFiCx` complexity.
- **Scope:**
  1. Bind minimal KMDF driver to `WPSS\VEN_QCOM&DEV_0A28` (disabling `qcwlan7325` cleanly).
  2. Activate SMMU CB53 via `qcsmmu7325` `MMUI`; map `0x17A10000` → IOVA + `0x80C00000` (12 MiB) → IOVA; verify zero SMMU faults.
  3. Open `\Device\IPC` (`{58354DB3-...}`), connect QMI Service `0x45` inst `0x03`, run full `INDICATION_REGISTER` → `HOST_CAP` → `MEM_REQ/RESPOND` → `CAP` → `DEVICE_INFO` (log exact `bar_addr` & `bar_size`!) → `BDF_DOWNLOAD(regdb.bin, bdwlan.elf)` → `FW_INIT_DONE` → `WLAN_CFG` → `WLAN_MODE(MISSION)`.
  4. Map `bar_addr`, init CE0–CE5 + CE7 with MSI GSIs `800..807`, run HTC connect (EP0/1/2), receive `WMI_SERVICE_AVAILABLE`, `WMI_SERVICE_READY`, `WMI_SERVICE_READY_EXT`, send `WMI_INIT_CMDID`, receive `WMI_READY_EVENTID` + `WMI_REG_CHAN_LIST_CC_EXT_EVENTID`.
  5. Issue one `WMI_START_SCAN_CMDID` from `epiwifi.exe scan` and print SSIDs/BSSIDs/RSSI/channels parsed from `WMI_MGMT_RX_EVENTID`!
- **Exit Gate:** 10/10 clean unload/reload cycles (`WLAN_MODE(OFF)` on teardown), zero SMMU faults, live SSID list printed over CLI, exact `bar_addr` & `shadow_reg_v2` verified on live Spacewar silicon.

#### Stage 1 — Native Windows 11 `WiFiCx 1.0` Passive/Active Scan (`EpiWifi.sys`)
- **Goal:** Appear natively in Windows 11 Quick Settings / Settings → Wi-Fi and list nearby 2.4/5/6 GHz APs.
- **Scope:**
  1. Wrap Stage 0 core inside `WiFiCx 1.0` + `NetAdapterCx 2.2` (`WifiDeviceInitConfig`, `WifiDeviceInitialize`, `WifiDeviceSet*Capabilities`, `EvtCreateAdapter` with stub TX/RX queues).
  2. Implement `WDI_TASK_OPEN`, `WDI_TASK_CREATE_PORT` (`WMI_VDEV_CREATE`), `WDI_TASK_DOT11_RESET`, `WDI_TASK_SCAN` → `WMI_START_SCAN_CMDID` → `WDI_INDICATION_BSS_ENTRY_LIST` + `WDI_INDICATION_SCAN_COMPLETE`.
  3. Wire permanent/fallback MAC address + `WMI_PDEV_SET_BASE_MACADDR_CMDID` + `WMI_SCAN_CHAN_LIST_CMDID`.
- **Exit Gate:** Windows 11 Wi-Fi flyout displays live 2.4 GHz & 5 GHz (and 6 GHz if present) networks; `netsh wlan show networks mode=bssid` works; Airplane Mode / disable-enable clean.

#### Stage 2 — WPA2-PSK & WPA3-SAE Connect + Full Data Path
- **Goal:** Daily-driver Internet connectivity (DHCP, DNS, HTTPS, streaming) on Open, WPA2-PSK, and WPA3-SAE networks.
- **Scope:**
  1. Implement `mlme_sta` + `WDI_TASK_CONNECT` (`WMI_VDEV_START`, `WMI_PEER_CREATE`, Open Auth & WPA3-SAE `134`/`135` relay, Assoc Req/Resp, `WMI_PEER_ASSOC`, `WMI_VDEV_UP`, `WifiAdapterAddPeer`), `WDI_TASK_DISCONNECT`, `WDI_SET_PRIVACY_EXEMPTION_LIST`, `WDI_SET_ADD_CIPHER_KEYS` (`WMI_VDEV_INSTALL_KEY`).
  2. Bring up HAL SRNG datapath: `WBM_IDLE_LINK`, `TCL1`, `WBM2SW0`, `RXDMA_BUF`, `REO1`, `REO_EXCEPTION`, `WBM2SW_RX_RELEASE`, and `HTT_H2T_MSG_TYPE_SRING_SETUP` + `PEER_MAP`/`PEER_UNMAP`.
  3. Connect `NetAdapterCx` single TX/RX queue (pre-mapped CB53 IOVA bounce pools first for guaranteed correctness) to `dp_tx`/`dp_rx` with `rx_decap_mode = 1` (Ethernet II).
- **Exit Gate:** Connects to WPA2-PSK and WPA3-SAE APs, obtains DHCPv4/v6 lease, passes sustained `iperf3` + web browsing + 10× disconnect/reconnect + Airplane mode toggle with zero leaks, zero TX hangs, zero BugChecks.

#### Stage 3 — 802.11ax 2×2 160 MHz / 6E Throughput, Modern Standby & Tier 3 Decoupling
- **Goal:** Feature & performance parity with `qcwlan7325.sys` and full OSS stack readiness.
- **Scope:**
  1. **Throughput:** Enable all 3 TCL rings (WMM demux) + 4 REO rings (`RSS` pinned to Gold cores `4..7`), IPv4/TCP/UDP TX & RX checksum offload, zero-copy `NET_FRAGMENT` mapping, 802.11ax HE 2×2 160 MHz + 6 GHz channels + TWT + `WMI_TASK_ROAM` (`OID_WDI_TASK_ROAM`).
  2. **Modern Standby & WoWLAN:** Implement `WDI_SET_POWER_STATE`, `WDI_SET_ADD_WOL_PATTERN`, `WDI_SET_NETWORK_LIST_OFFLOAD`, `WifiAdapterPowerOffloadSetRsnRekeyCapabilities`, `WMI_ARP/NS/GTK_OFFLOAD`, `WMI_WOW_ENABLE_CMDID`, arm Wake MSI GSI `0x33C` (`ExclusiveAndWake`), report wake reason via `WifiAdapterReportWakeReason()`.
  3. **SAR & Coex:** Optional `WMI_PDEV_SET_SAR_LIMITS_CMDID` + BT coexistence (`WMI_COEX_CONFIG_CMDID`, `kdlog.txt:1219`).
  4. **Tier 3 Decoupling:** Swap `win/bus/ipcr_qmi.cpp` and `qcsubsys`/`qcpil` dependency onto Spacewar's future Tier 3 OSS `EpiQrtr` + `EpiPil` + `EpiSmmu` stack — achieving a 100% open-source Wi-Fi host stack (only Nothing's hardware-signed `wpss.mbn` + `bdwlan.elf` + `regdb.bin` loaded at runtime).

---

## 5. Risk Register & Open `[UNVERIFIED ON LIVE HW]` Items

| # | Unknown / Risk | Current Evidence | How Stage 0 Resolves It |
|---|---|---|---|
| 1 | Exact physical `bar_addr` returned by `QMI_WLFW_DEVICE_INFO_REQ_V01 (0x004C)` on Nothing Phone (1) | Mainline `sc7280`/WCN6750 uses `0x0C000000`, `bar_size = 0x00200000` (size `2 MiB` live-confirmed in `kdlog.txt:789`); exact PA is **`[UNVERIFIED ON LIVE HW]`** | Stage 0 logs `resp.bar_addr` & `resp.bar_size` directly from `DEVICE_INFO_RESP` |
| 2 | Exact QMI `REQUEST_MEM_IND` segment list on Nothing `WLAN.MSL.1.0.1-00816` cold boot | `kdlog.txt` captured warm-ready (`fw_status = 0xC`); exact cold-boot `MEM_REQ` segment count/types (MSA0 12 MiB + BDF/Host DDR/M3 sizes) is **`[UNVERIFIED ON LIVE HW]`** | Stage 0 dumps every `{type, size}` in `QMI_WLFW_REQUEST_MEM_IND_V01` on a fresh boot |
| 3 | Exact `\Device\IPC` (`qcipcrouter7325.sys`) KMDF/WDM IOCTL ABI vs. user-mode `qsocketipcrum.dll` | `qcwlan7325.sys` `ipcr_xport_open (+0xAFB0)` opens `{58354DB3-F2A3-406A-A5FD-3EA0D99DDCDB}`; exact IOCTL codes/struct layouts for kernel `qcipcrouter7325` are **`[UNVERIFIED ON LIVE HW]`** (disassemblable offline from `work/qcwlan/all.s` around `+0xAFB0`) | Disassemble `qcwlan7325` `+0xAFB0..+0xC000` (`qmi_cci_xport_ipc_wdf.c`) before Stage 0 coding, OR use Tier 3 OSS GLINK/QRTR directly |
| 4 | Exact `hal_get_shadow_config` register list (≤ 36 offsets) accepted by `WLAN.MSL.1.0.1-00816` | Mainline `ath11k` shadow_reg_v2 list exists; exact subset checked by `hal_validate_shadow_register` (`qcwlan+0x1AD3D0`) on `00816` is **`[UNVERIFIED ON LIVE HW]`** | Cross-check against `ath11k/hal.c` `ath11k_hw_shadow_reg_v2_wcn6750` + Stage 0 `WLAN_CFG_RESP` |
| 5 | Factory Wi-Fi MAC storage on Nothing Phone (1) Android `persist` partition | `spacewar.dts` has `use-nv-mac`; Windows `WMI_READY` reports `00:00:00:00:00:00`; exact `persist` path/format (`wlan_mac.bin` vs QMI DMS NV 4678) is **`[UNVERIFIED ON LIVE HW]`** | Use registry `NetworkAddress` / `macaddress.txt` + deterministic locally-administered fallback in Stage 0–2 |
| 6 | Modern Standby (`S0ix` / `D3`) interaction between `EpiWifi`, `qcsubsys` WPSS, and `qcpep` | DSDT `QWLN` declares `_S0W = 3` and Wake GSI `0x33C` `ExclusiveAndWake`, but live WoWLAN wake timing and D3/D0 ring teardown on `00816` are **`[UNVERIFIED ON LIVE HW]`** | Defer to Stage 3; keep `S0IdleEnable = 0` during Stages 0–2 |
| 7 | `qcsmmu7325` CB53 `GetContextBankConfig` / `VcmCreate` IOVA base constraints | `kdlog.txt` proves `0xD8C00000..0xDB19xxxx` works; `qcsmmu7325.inf` warns against `0xFDAxxxxx`; exact upper bound of CB53 safe range is **`[UNVERIFIED ON LIVE HW]`** | Restrict `EpiWifi` CB53 IOVA allocator to `0xA0000000..0xEFFFFFFF` (well below `0xFDA00000`) |
