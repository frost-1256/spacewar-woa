# Tier 7 #2 Technical Specification: Cellular Modem (MPSS PIL + QRTR + QMI + IPA + MBBCx) & IMS / VoLTE + Q6Voice — Nothing Phone (1) (`spacewar` / SM7325)

**Date:** 2026-12-29  
**Target:** Nothing Phone (1) (`spacewar` / `A063`, Qualcomm SM7325 / Snapdragon 778G+ / Kodiak, integrated Snapdragon X53 5G Modem-RF, Nothing OS 3.2 firmware, Windows 11 ARM64 22H2)  
**Scope:** Strictly read-only technical & architectural specification for an independent, clean-room open-source Windows 11 ARM64 cellular modem, data (`MBBCx` + IPA v4.11), SMS, and CS/VoLTE/VoNR voice (`Q6Voice` + MPSS IMS) stack (`spacewar-modem`).  
**Evidence Policy:** Every address, IRQ, SID, QMI service ID, firmware size, and driver state is grounded in local workspace artifacts (`spacewar.dts`, `sc7280.dtsi`, `pinctrl-yupik.c`, `DSDT.dsl`, `IORT.dsl`, `MemoryMapLib.c`, `AcpiTableUpdate.c`, `stock-rom/parts/modem.img`, `stock-rom/vx/*`, `silicium/woa-kodiak/*`, `spacewar-audio`, `spacewar-sensors`). All items requiring live hardware confirmation are explicitly tagged **`[UNVERIFIED ON LIVE HW]`**.

---

## Executive Summary of Key Findings

1. **SM7325 MPSS uses TrustZone PAS ID `4` (`qcom,sc7280-mpss-pas`), NOT legacy self-auth MBA:** Stock `modem.img` contains `modem.mdt` + `modem.b00..b28` (`MPSS.HI.4.3.3-00781-LC_ALL_PACK-1`, OEM ID `0x1cf`, "NT Root CA") and **zero `mba.mbn`**. Its PT_LOAD span (`0x8B800000..0x9AE00000`, `0x0F600000` = `246.00 MiB`) matches `spacewar.dts` (`mpss@8b800000`) and the already-installed `PILC` registry (`SubsystemLoad\MODEM`). Reassembling the split files produces an `88,137,868`-byte single `.mbn` whose 30 SHA-384 segment hashes all match `modem.b01` unchanged.
2. **Stage 0 can ride directly on already-installed Qualcomm infrastructure (`\\.\IPC` + `qcPILC` + `qcsubsys` + `qcGLINK` + `QcTftpKmdf`)** before Tier 3 replaces them: `spacewar-sensors` already proved user-mode QMI over `\\.\IPC` (`qcipcrouter7325.sys`, `ACPI\QCOM0A0D`, configured for `mpss/lpass/dsps/cdsp/wpss` `IPCRTR` ports), and `qcsubsys_ext_mpss7325.inf` + `qcpilext7325_spacewar.inf` are already staged in the DriverStore (`pnputil_drivers.txt`).
3. **Critical EFS/NV Gap (`QcTftpKmdf` vs `RMTFS 0x0E`) & Dual-Boot Safety:** `QcTftpKmdf` (`ACPI\QCOM06DC`, installed) only serves TFTP RFS (`\DriverData\Qualcomm\TFTP\rfs\...`), **NOT** modem EFS (`modemst1`/`modemst2`/`fsg`/`fsc` on UFS LUN 5 `sdf2`/`sdf3`/`sdf4`). Modem EFS requires a **QMI `RMTFS` (`0x0E`) CSI server** (`qcremotefs7325.sys` `ACPI\QCOM0A15` is **uninstalled**, and `spacewarPkg/MemoryMapLib.c` lacks `MPSS_EFS` so `RFS0._CRS` patches to `0`). Rather than letting a driver touch live UFS `modemst1`/`modemst2` (which risks corrupting Android's EFS / IMEI / RF cal), **Stage 0 must deploy a user-mode/kernel Copy-on-Write OSS `EpiRmtfs` server** backed by a read-only snapshot of LUN 5 plus Windows-private CoW overlay files.
4. **IPA v4.11 Carveout & Coherency Traps Identified:** `spacewar.dts` (`qcom,ipa-hw-ver = 0x14`) places IPA firmware at `ipa_fw@8b700000` (`0x10000`) + `ipa_gsi@8b710000` (`0xa000`) with stock **`yupik_ipa_fws.elf`** (`33,736` B, OEM ID `0x1cf`), whereas `qcpilEXT7325_spacewar.inf` inherited Kodiak's **`0x8B100000`** (`0x10000`) and `woa-kodiak` ships a test-signed `ipa_fws.elf` (OEM ID `0x000`). Furthermore, `IORT.dsl` marks `\_SB.IPA` (`SID 0x480..0x484`) with `Cache Coherency = 0` while `spacewar.dts` sets `dma-coherent` on `0x480` — requiring live verification before Stage 1 DMA rings go active.
5. **MPSS Runs VoLTE/VoNR SIP + SDP + IPsec/AKA + AMR-WB/EVS RTP Internally (Binary-Proven!):** Scanning stock `modem.b20` proves `SIP/2.0`, `INVITE`, `REGISTER`, `a=rtpmap`, `AMR-WB`, `EVS`, `CVS_`, and `apr_voice_svc` all live inside MPSS, while stock Android `lib-imsservice.so`/`libqcrilNr.so` contain **zero** AP SIP stack and instead use QMI **`VOICE (0x09)`**, **`IMSA (0x21)`**, **`IMSS (0x12)`**, **`WMS (0x05)`**, **`PDC (0x24)`**, and a QMI CSI server **`IMSDCM (0x0302)`** (with `ims_rtp_daemon` only needed for ViLTE video RTP). Audio routing in `mixer_paths_yupikqrd.xml` (`VoiceMMode1`/`VoiceMMode2`) binds **directly to the exact two AFE ports already live-proven in `spacewar-audio`**: **`PRIMARY_MI2S_RX` (`0x1000`)** (dual TFA9873 earpiece/speaker) and **`TX_CDC_DMA_TX_3` (`0xB037`)** (WCD9385 `AMIC3`+`AMIC5`).

---

## 1. SM7325 / Spacewar Modem Hardware & Memory Map (Local Evidence)

### 1.1 Memory Carveouts (`spacewar.dts`, `modem.mdt`, `MemoryMapLib.c`, `pilc_qcom06e0.reg`)

| Region | Physical Base | Size | Source(s) | Notes / Discrepancies |
|---|---:|---:|---|---|
| **SMEM** | `0x80900000` | `0x00200000` (2 MiB) | `spacewar.dts:62`, `MemoryMapLib.c:17` | Shared by APPS, MPSS, ADSP, CDSP, WPSS |
| **PIL Reserved (outer)** | `0x85800000` | `0x16F00000` (367 MiB) | `MemoryMapLib.c:22` | Covers `0x85800000..0x9C6FFFFF`; `PILC PGCM` = `0x86100000` len `0x16600000` |
| **MPSS (`mpss@8b800000`)** | **`0x8B800000`** | **`0x0F600000`** (246 MiB) | `spacewar.dts:143`, `modem.mdt` PT_LOAD, `pilc_qcom06e0.reg` | Exact match: `modem.mdt` loads `0x8B800000..0x9AE00000` (`MemoryAlignment=0x400000`) |
| **IPA FW (`ipa_fw@8b700000`)** | **`0x8B700000`** (DTS) vs **`0x8B100000`** (`pilc`) | `0x00010000` (64 KiB) | `spacewar.dts:125` vs `pilc_qcom06e0.reg` | **MISMATCH!** `yupik_ipa_fws.mdt` is relocatable (`pa=0x0`), but TZ XPU/PAS check must be verified against `0x8B700000` vs `0x8B100000` **`[UNVERIFIED ON LIVE HW]`** |
| **IPA GSI (`ipa_gsi@8b710000`)** | `0x8B710000` | `0x0000A000` (40 KiB) | `spacewar.dts:131` | Dedicated GSI FW scratch/carveout in Android DTB |
| **DHMS (`SubsystemLoad\DHMS`)** | `0x8B200000` | `0x00600000` (6 MiB) | `pilc_qcom06e0.reg`, `qcpilEXT7325_spacewar.inf` | Dynamic Heap Memory Sharing (`0x8B200000..0x8B7FFFFF` — **overlaps** DTS `ipa_fw@8b700000` and `cvp@8b200000`!) |
| **WPSS (`wlan@9ae00000`)** | `0x9AE00000` | `0x01900000` (25 MiB) | `spacewar.dts:149`, `pilc_qcom06e0.reg` | Immediately follows MPSS (`0x8B800000 + 0x0F600000 = 0x9AE00000`) |
| **RMTFS Shared Mem (`MPSS_EFS`)** | **MISSING in Spacewar UEFI** (`0xA0800000` on `lisa`/`a52sxq`) | `0x00280000` (2.5 MiB DTS) / `0x00300000` (3 MiB `lisa`) | `spacewar.dts:8329`, `MemoryMapLib.c`, `AcpiTableUpdate.c:96` | `spacewar.dts` allocates dynamically via `qcom,sharedmem-uio` (`reg = <0x00 0x280000>`, `client-id=1`); Windows `AcpiTableUpdate.c` searches for `"MPSS_EFS"` and writes `RMTB`/`RMTX` (currently `0`) into `\_SB.RFS0._CRS`! |
| **IPA OCIMEM** | `0x146A8000` | `0x00002000` (8 KiB) | `spacewar.dts:8994`, `qcipa7325.inf` | Mapped 1:1 into IPA SMMU AP CB (`OciMemAddr=0x146A8000`, `OciMemSize=0x2000`) |
| **IMEM PIL Cookie** | `0x146AA000` + `0x94C` | `0x00001000` | `pilc_qcom06e0.reg`, `MemoryMapLib.c:45` | Used by `qcpil` for crash/subsystem status cookies |

> **Critical Overlap Warning (`DHMS` vs `ipa_fw`):** In `qcpilEXT7325_spacewar.inf`, `DHMS` spans `0x8B200000..0x8B7FFFFF` (`6 MiB`), which collides with `spacewar.dts`'s `ipa_fw@8b700000` (`64 KiB`) and `ipa_gsi@8b710000` (`40 KiB`), because `qcpilEXT` uses Kodiak's shifted map (`ADSP=0x86100000`, `IPA=0x8B100000`). Since `ADSP` is already live-proven at `0x86100000` under Windows `qcpil`, TrustZone XPU permits relocatable PIL loading within `PIL Reserved` (`0x85800000..0x9C700000`) **`[UNVERIFIED ON LIVE HW for IPA & MPSS]`**. MPSS itself is pinned at **`0x8B800000`** (`0x0F600000`) in **both** DTS and Windows `pilc` — zero conflict.

### 1.2 MPSS (`qcom,mss@4080000` / `remoteproc_mpss` / `ACPI\QCOM0A1C`) Hardware & PAS Boot

| Property | Exact SM7325 / Spacewar Value | Evidence |
|---|---|---|
| **DT / Mainline Compatible** | Downstream: `qcom,pil-tz-generic` @ `0x04080000` (`0x100`) / Mainline: `qcom,sc7280-mpss-pas` @ `0x04080000` (`0x10000`) | `spacewar.dts:8237`, `sc7280.dtsi:3009` |
| **ACPI Device (`DSDT.dsl`)** | `\_SB.AMSS`, `_HID = "QCOM0A1C"`, `_SUB = "IDP07325"`, `_CCA = 0`, `_STA = 0x0F` | `DSDT.dsl:13245, 13603` |
| **Authentication Model** | **TrustZone PAS SMC (`qcom_q6v5_pas`), PAS ID = `4` (`0x04`)** — **NO `mba.mbn`!** | `spacewar.dts:8248`, `sc7280.dtsi:3010`, `modem.img` |
| **Stock Firmware Image** | `MPSS.HI.4.3.3-00781-LC_ALL_PACK-1` (`modem.mdt` + `modem.b00..b28`, ELF32 Hexagon `e_mach=0xA4`, entry `0x8B800000`, 30 phdrs, OEM ID `0x1cf` "NT Root CA"); rebuilt single MBN = `88,137,868` B (`0x540E08C`) | `stock-rom/parts/modem.img`, `ver_info.txt`, `report_cellular.md` |
| **PAS SMC Sequence (Tier 3 OSS)** | 1. Vote `xo`, `cx`, `mss`, DDR BW; 2. `QCOM_SCM_PIL_PAS_INIT_IMAGE` (`svc=0x02, cmd=0x01`, `pas_id=4`, metadata PA of `modem.mdt`); 3. `QCOM_SCM_PIL_PAS_MEM_SETUP` (`svc=0x02, cmd=0x02`, `pas_id=4`, `addr=0x8B800000`, `size=0x0F600000`); 4. Copy all `PT_LOAD` segments (`b02..b28`) to `p_pa`, flush D-cache; 5. `QCOM_SCM_PIL_PAS_AUTH_AND_RESET` (`svc=0x02, cmd=0x05`, `pas_id=4`); 6. Wait for SMP2P `ready` (bit 1) & `handover` (bit 2), then unvote proxy rails/clocks; 7. Shutdown: `QCOM_SCM_PIL_PAS_SHUTDOWN` (`svc=0x02, cmd=0x06`, `pas_id=4`) | Mainline `qcom_q6v5_pas.c` + `qcom_scm.c` |
| **Clocks / Power Domains** | `RPMH_CXO_CLK` (`xo`); RPMh power domains `CX` (`pm8350c_s2_level` `0x24`, proxy corner `0x180`) + `MSS` (`pm8350c_s5_level` `0xb7`, proxy corner `0x180`); `RAMS.bin` votes `/arc/client/rail_cx`, `/arc/client/rail_mss`, `/arc/client/rail_xo`, `ICBID_MASTER_LLCC → ICBID_SLAVE_EBI1`; proxy timeout `10,000 ms` (`0x2710`) | `spacewar.dts:8240-8249`, `sc7280.dtsi:3022`, `RAMS.bin` |
| **AOP QMP Mailbox** | `qcom,qmp-aop@c300000` (`0x0C300000`, len `0x400`, IPCC client `0` signal `0`); Linux sends `{"class":"image","res":"modem","act":"start"}` / `"stop"` | `spacewar.dts:8036, 8256, 8263`, `sc7280.dtsi:3031` |
| **Watchdog IRQ** | GIC SPI **`264`** (`0x108`) → GSI **`296`** (`0x128`, Edge ActiveHigh) | `spacewar.dts:8259`, `sc7280.dtsi:3013`, `DSDT.dsl:13255` |
| **Crash Reason SMEM ID** | `qcom,smem-id = 421` (`0x1A5`); `sysmon-id = 0`; `minidump-id = 3`; `ssctl-instance-id = 0x12` (`18`) | `spacewar.dts:8250-8253` |
| **PD Service Registry** | `/image/modemr.jsn`: `msm/modem/root_pd`, `qmi_instance_id = 180` (`0xB4`), services `tms/servreg`, `gps/gps_service` | `stock-rom/parts/modem.img:/image/modemr.jsn` |

### 1.3 Inter-Processor Communication (IPCC, SMEM, SMP2P, GLINK, QRTR)

| Mechanism | Hardware / Protocol Details | Evidence |
|---|---|---|
| **IPCC (`qcom,ipcc@408000`)** | MMIO `0x00408000` (len `0x1000`, MPROC protocol), GIC SPI **`229`** (`0xE5`) → GSI **`261`** (`0x105`). Remote client ID for MPSS: **`IPCC_CLIENT_MPSS = 2`**. Signals: **`0`** = `IPCC_MPROC_SIGNAL_GLINK_QMP`, **`2`** = `IPCC_MPROC_SIGNAL_SMP2P`. | `spacewar.dts:754, 7852`, `sc7280.dtsi:781, 980, 3039` |
| **SMP2P (`qcom,smp2p-modem`)** | SMEM item IDs: **outbound (AP→MPSS) = `435` (`0x1B3`)**, **inbound (MPSS→AP) = `428` (`0x1AC`)**; `local-pid = 0` (APPS), `remote-pid = 1` (MPSS); IPCC `(client=2, signal=2)`.<br>• Entry `master-kernel` (out): bit `0` = `stop` (`qcom,force-stop`).<br>• Entry `slave-kernel` (in): bit `0` = `fatal`, bit `1` = `ready`, bit `2` = `handover`/`proxy-unvote`, bit `3` = `stop-ack`, bit `7` = `shutdown-ack`.<br>• Entry `ipa` (out): bit `0` = `ipa-clock-enabled-valid`, bit `1` = `ipa-clock-enabled`.<br>• Entry `ipa` (in): bit `0` = `ipa-clock-query`, bit `1` = `ipa-setup-ready`. | `spacewar.dts:7771-7805, 8259-8262`, `sc7280.dtsi:778-810, 3014-3034` |
| **GLINK SMEM (`modem` / `mpss`)** | `remote-pid = 1`, `transport = "smem"`, `label = "modem"`, `glink-label = "mpss"`, IPCC `(client=2, signal=0)`.<br>Configured channels:<br>• **`IPCRTR`** (QRTR / QMI transport; DTS intents: `0x800×5, 0x2000×3, 0x4400×2`; Windows `qcipcrouter7325.inf` intents: `0x80×16, 0x200×8, 0x480×5, 0x2080×1`).<br>• **`DS`** (legacy data/AT/DUN channel; intents `0x4000×2`).<br>• **`glink_ssr`** (subsystem restart notification; notifies `lpass` + `wpss`).<br>• **`DATA40_CNTL`** (used by `qcrmnetbridge7325` if bound). | `spacewar.dts:7849-7875`, `qcipcrouter7325.inf`, `report_cellular.md` |
| **QRTR / IPC Router Node** | Windows `qcipcrouter7325.sys` (`ACPI\QCOM0A0D`, `\\.\IPC`) binds `SMEM/mpss/IPCRTR` as `Parameters\0` (`ProcessorID = 1` for APPS). MPSS QRTR node ID on live Windows **`[UNVERIFIED ON LIVE HW]`** (ADSP was live-verified as node `5` in `spacewar-sensors`; MPSS is typically node `0` or `1` in Qualcomm Windows IPC Router). | `qcipcrouter7325.inf`, `ADSP_SSC_SPEC.md §3, §8` |

### 1.4 Dual-SIM Hardware (`UIM1` & `UIM2` GPIOs & Regulators)

Verified directly from `silicium/los-kernel-full/drivers/pinctrl/qcom/pinctrl-yupik.c` (`L1696-1706`) and `spacewar.dts` (`L26429-26433`):

| SIM Interface | TLMM GPIOs (`0x0F100000`) | Pinmux Function (`pinctrl-yupik.c`) | Nothing DT Evidence | Control Ownership |
|---|---|---|---|---|
| **UIM1** (`uim1_*`) | **GPIO 109** = DATA, **GPIO 110** = CLK, **GPIO 111** = RESET, **GPIO 112** (`0x70`) = PRESENT | `uim1_data`, `uim1_clk`, `uim1_reset`, `uim1_present` (func 1, exclusive) | `slot_state { compatible = "nt,slot_check"; gpio112 = <0x3c 0x70 0x00>; }` | **MPSS directly drives UIM1/UIM2 ISO-7816 controllers & GPIOs** (and requests SIM voltage 1.8 V / 3.0 V via MPSS RPMh/SPMI VRM client) |
| **UIM0** (`uim0_*`, 2nd slot) | **GPIO 113** = DATA, **GPIO 114** = CLK, **GPIO 115** = RESET, **GPIO 116** (`0x74`) = PRESENT | `uim0_data`, `uim0_clk`, `uim0_reset`, `uim0_present` (func 1, exclusive) | `slot_state { gpio116 = <0x3c 0x74 0x00>; }` | Dual-SIM Dual-Standby (DSDS) hardware physically wired (`mcfg_hw/.../LA/DSDS` & `WD/DSSA` present in `modem.img`) |
| **SIM Power Rails (PMIC)** | Candidate dual-voltage `1.62–3.30 V` / `1.65–3.54 V` LDOs on `PM8350C`: `ldoc4` (`pm8350c_l4`, `1.62–3.30 V`), `ldoc5` (`pm8350c_l5`, `1.62–3.30 V`), `ldoc6` (`pm8350c_l6`, `1.65–3.544 V`) — **managed by MPSS RPMh DRV directly**, not voted by AP Linux DTS | `spacewar.dts` RPMh regulators | Exact `LDOx ↔ UIM0/UIM1` board mapping **`[UNVERIFIED ON LIVE HW]`** (verify by reading PMIC SPMI `EN_CTL`/`VSET` before/after SIM insertion or via `QMI UIM GET_SLOT_STATUS`) | AP must **NOT** force-disable MPSS-voted UIM LDOs in `qcpep`! |

> **Windows 11 Dual-SIM Architecture (DSSA vs. DSDS) & Staged Rollout:**
> - **WDK / `WwanSvc` Constraint:** Windows 11 WDK `wwan.h` defines `WWAN_NUMBERS_OF_EXECUTORS_PER_MODEM_SUPPORTED = 1` (one active data executor per `MBBCx` modem instance).
> - **Mode 1 — DSSA (Native Windows 11 Settings UI):** Expose both physical slots via `MBIM_CID_MS_BASIC_CONNECT_DEVICE_SLOT_MAPPING` / `SLOT_INFO_STATUS` backed by QMI `UIM_GET_SLOTS_STATUS (0x0047)` / `UIM_SWITCH_SLOT (0x0048)` so users can switch SIM1 / SIM2 directly from Windows Settings → Cellular.
> - **Mode 2 — True DSDS (Smartphone-Style Dual Standby):** Boot MPSS with `Kodiak/STANDALONE/LA/DSDS` (`mcfg_hw.mbn`). Bind the selected data SIM to `MBBCx` (or optionally expose two virtual `MBBCx` adapters over the shared IPA/QMAP transport), while our user-mode Dialer / SMS daemon binds QMI `VOICE` / `IMSA` / `WMS` on **both** `Sub 0` (SIM1) and `Sub 1` (SIM2) via `BIND_SUBSCRIPTION` for simultaneous dual-SIM incoming VoLTE/CS calls, SMS, and selectable outbound SIM.
> - **Recommended Implementation Order:** (1) SIM1 data (`MBBCx` + IPA) → (2) SIM1 VoLTE / SMS (`Q6Voice` + QMI `VOICE`/`WMS`/`IMSA`) → (3) SIM2 enumeration & DSSA slot switching → (4) full `LA/DSDS` dual-standby telephony/SMS.
> - **Precedent (`lisa`):** `Mu-Silicium/Status.md` notes Xiaomi `lisa` (SM7325) achieved Mobile Data on SIM1 (`SIM2 excepted`); matching the active `mcfg_hw.mbn` (`LA/DSDS` vs `WD/DSSA`) is required for SIM2.

---

### 1.5 IPA v4.11 (`qcom,ipa` / `ipa@1e40000` / `ACPI\QCOM0A6A`) Hardware Map

SM7325/SC7280 integrates **IPA v4.11** (`qcom,ipa-hw-ver = <0x14>` in `spacewar.dts:8942`, mainline `IPA_VERSION_4_11` in `drivers/net/ipa/data/ipa_data-v4.11.c`).

| Resource | Exact SM7325 / Spacewar Value | Evidence |
|---|---|---|
| **ACPI Device (`DSDT.dsl`)** | `\_SB.IPA`, `_HID = "QCOM0A6A"`, `_SUB = "IDP07325"`, `_UID = 0`, child `NTAD (_ADR = 1)`. `_DEP` in current `DSDT.dsl:16126` = `{ PEP0, RPEN, MMU0, GLNK }` (`TREE` already removed in DSDT v36!) | `DSDT.dsl:16124-16163` |
| **MMIO: `ipa-reg`** | **`0x01E40000`**, len `0x8000` (`sc7280.dtsi:2430`) — DSDT maps `0x01E40000` len **`0x60000`** (covering `ipa-reg` + `ipa-shared`!) | `sc7280.dtsi:2430`, `DSDT.dsl:16141` |
| **MMIO: `ipa-shared` (SRAM)** | **`0x01E50000`**, len `0x4AD0` (IPA local SRAM: routing/filter tables, modem/AP header/proc-ctx/NAT/stats regions) | `sc7280.dtsi:2431` |
| **MMIO: `gsi`** | **`0x01E04000`**, len `0x23000` (`sc7280.dtsi:2432`, `spacewar.dts:8938`) — DSDT maps `0x01E00000` len **`0x30000`** (`gsi-base` is at offset `+0x4000` inside `0x01E00000`!) | `spacewar.dts:8938`, `sc7280.dtsi:2432`, `DSDT.dsl:16149` |
| **IRQ: `ipa-irq`** | GIC SPI **`654`** (`0x28E`, Edge Rising) → GSI **`686`** (`0x2AE`) | `spacewar.dts:8940`, `sc7280.dtsi:2437`, `DSDT.dsl:16146` |
| **IRQ: `gsi-irq`** | GIC SPI **`432`** (`0x1B0`, Level High in DTS / Edge in DSDT) → GSI **`464`** (`0x1D0`) | `spacewar.dts:8940`, `sc7280.dtsi:2438`, `DSDT.dsl:16154` |
| **IPA Firmware** | Stock **`stock-rom/vx/firmware/yupik_ipa_fws.elf`** (`33,736` B, OEM ID `0x1cf` "NT Root CA", relocatable ELF32, 3 `PT_LOAD` segments: `ph[2]` VA `0x01E1F000` `0x3FF8`/`0x6000` GSI FW, `ph[3]` VA `0x01E81000` `0x80` HPS, `ph[4]` VA `0x01E81080` `0x348` DPS). Authenticated via **TrustZone PAS ID `15` (`0x0F`, `QCOM_SCM_PAS_ID_IPA_FWS`)** OR `QCOM_SCM_IPA_LOAD_FW` SMC (`svc=0x02`). | `spacewar.dts:8959`, `yupik_ipa_fws.mdt`, `report_cellular.md` |
| **Clock & Interconnects** | Clock: `RPMH_IPA_CLK` (`rpmhcc` ID `0x16` = 22). Interconnects: `ipa_to_llcc`, `llcc_to_ebi1` (`aggre2_noc MASTER_IPA → mc_virt SLAVE_EBI1`), `appss_to_ipa` (`gem_noc MASTER_APPSS_PROC → cnoc2 SLAVE_IPA_CFG`). Windows PEP (`ipa_resources.bin`): `ICBID_MASTER_IPA_CORE → ICBID_SLAVE_IPA_CORE`, NPA `/ipa/pc`. | `spacewar.dts:8962-8973`, `sc7280.dtsi:2446-2452`, `ipa_resources.bin` |
| **SMMU (`apps_smmu` `0x15000000`)** | Kodiak `IORT.dsl` assigns **5 SIDs** to `\_SB.IPA`:<br>• **`0x0480`** (`in=0x0B030000`): `ipa_smmu_ap` (AP ↔ IPA/GSI DMA, IOVA pool `0x20000000` len `0x20000000`, 1:1 OCIMEM `0x146A8000` len `0x2000`)<br>• **`0x0481`** (`in=0x0B030001`): `ipa_smmu_wlan` (WDI3 over GSI)<br>• **`0x0482`** (`in=0x0B030002`): `ipa_smmu_uc` (IPA uC)<br>• **`0x0483`** (`in=0x0B030003`): `ipa_smmu_11ad`<br>• **`0x0484`** (`in=0x0B030004`): auxiliary IPA SID<br>**Coherency discrepancy:** `IORT.dsl` has `Cache Coherency = 0` whereas `spacewar.dts:8995` sets `dma-coherent` on `0x480`! Exact live `SMR`/`S2CR`/Context Bank number & `SCTLR.M` (bypass vs Stage-1) in `apps_smmu` **`[UNVERIFIED ON LIVE HW]`** (must inspect via `qcsmmu7325` `MMUI` interface `GetContextBankConfig`, identically to `spacewar-camera` CB19). | `IORT.dsl`, `spacewar.dts:8990-9024`, `sc7280.dtsi:2428` |
| **IPA ↔ MPSS Clock Handshake** | SMP2P entry `"ipa"` on `smp2p-modem`: MPSS asserts `ipa-clock-query` (in bit 0) when it needs IPA clock active; AP votes `RPMH_IPA_CLK`, sets `ipa-clock-enabled` (out bit 1) and toggles `ipa-clock-enabled-valid` (out bit 0). MPSS asserts `ipa-setup-ready` (in bit 1) once modem IPA init completes. | `spacewar.dts:8978-8988`, `sc7280.dtsi:2439-2459` |
| **GSI Channels & AP↔MPSS Pipes** | `qcipa7325.inf` `NumPipes = 4`, `PipeCfg = { (ep=5, dir=0, ch=0), (ep=6, dir=0, ch=1), (ep=12, dir=1, ch=5), (ep=10, dir=1, ch=3) }` (3-byte tuples: `[ipa_ep, dir(0=TX/1=RX), gsi_ch]` — exact interpretation **`[UNVERIFIED ON LIVE HW]`**; cross-check against mainline `ipa_data-v4.11.c` `GSI_EE_AP = 0`: `AP_COMMAND_TX`, `AP_MODEM_TX` (UL), `AP_MODEM_RX` (DL), `AP_LAN_RX` / `AP_TETHERED`). Exact SC7280 `ipa_gsi_endpoint_data` channel/endpoint/TLV counts & SRAM partition offsets should be verified verbatim against mainline Linux `drivers/net/ipa/data/ipa_data-v4.11.c` before Stage 1 coding. | `qcipa7325.inf`, mainline `drivers/net/ipa/data/ipa_data-v4.11.c` |
| **QMAP Framing (RMNET Mux)** | **QMAP v5** (or **QMAP v4** fallback): negotiated via **QMI `WDA_SET_DATA_FORMAT_REQ` (`0x0020`)** (`UL/DL aggregation = QMAP_V5 (0x08)` or `QMAP_V4 (0x07)`, `link_protocol = RAW_IP (0x02)`, `ep_type = HSIC/EMBEDDED (0x02)`, `iface_id = 1` or `0`).<br>• 4-byte QMAP header: `byte0 = (C/D bit7) | (pad_len[5:0])`, `byte1 = mux_id` (`0x81..0x8B` for PDN 1..11), `byte2..3 = payload_len (big-endian u16)`.<br>• Optional 8-byte QMAPv5 CSUM extension header (`next_hdr=1, hdr_type=0x01`) for hardware IPv4/IPv6/TCP/UDP checksum offload (`IPA_ENDP_INIT_CFG` `CS_OFFLOAD_EN`).<br>• IPA HW performs DL packet aggregation (multiple QMAP frames packed into a single GSI RX buffer, e.g. 16–32 KiB) and UL de-aggregation. | Mainline `drivers/net/ipa/` + `drivers/net/ethernet/qualcomm/rmnet/` + `libqmi` `WDA` |

### 1.6 Existing Windows 11 ARM64 Driver State on Spacewar (Can Stage 0 Ride on Them?)

Cross-referencing device driver enumeration, `pilc` registry parameters, and `spacewar-woa/docs/specs/platform-boot-buses.md` (DSDT `v36`):

| Driver / Device | ACPI ID | Installed on Spacewar (`2026-12-25`)? | Live Status | Role in Stage 0 (Pre-Tier-3) |
|---|---|---|---|---|
| `qcpil.inf` + `qcpilext7325_spacewar.inf` (`qcPILC`) | `QCOM06E0` | **YES** (`oem22.inf`, `oem23.inf`, `oem24.inf`) | **RUNNING** (`ConfigFlags=0`) | **REUSE IN STAGE 0!** Already has `SubsystemLoad\MODEM = 0x8B800000 / 0x0F600000`! |
| `qcsubsys7325.inf` + `qcsubsys_ext_mpss7325.inf` | `QCOM0A1C` (`AMSS`) | **YES** (`oem39.inf`, `oem37.inf`) | **DISABLED at boot** (`ConfigFlags=1` per `install.md`) | **REUSE IN STAGE 0** *only after* replacing pack's OEM-0 `qcmpss7325.mbn` with rebuilt stock NT-signed `spacewar_mpss.mbn` (`88,137,868` B) & verifying `AMSS._DEP` includes `SSDD` + `TFTP` + `PDSR`! |
| `qcglink7325.inf` (`qcGLINK`) | `QCOM0A84` | **YES** (`oem10.inf`) | **RUNNING** (proven by `EpiAudio`, `EpiSensors`, `EpiPmicGlink`) | **REUSE IN STAGE 0!** Exposes `\Device\GLINK` for both `mpss` and `lpass` (`apr_voice_svc`). |
| `qcipcrouter7325.inf` (`QCIPC_ROUTER`) | `QCOM0A0D` (`IPC0`) | **YES** (`oem18.inf`) | **RUNNING** (proven by `EpiSensors` over `\\.\IPC`!) | **REUSE IN STAGE 0!** Already configured with `Parameters\0` = `SMEM / mpss / IPCRTR`! |
| `qcipcc7325.inf`, `qcrpen.inf`, `qcpdsr.inf`, `qcsmmu7325.inf`, `qcscm.inf` | `IPCC`/`RPEN`/`PDSR`/`MMU0`/`SCM0` | **YES** (`oem17/52/20/32/50`) | **RUNNING** | **REUSE IN STAGE 0!** `qcsmmu7325` `MMUI` query interface already proven in `spacewar-camera`. |
| `qctftpkmdf.inf` (`QcTftpKmdf`) | `QCOM06DC` (`TFTP`) | **YES** (`oem41.inf`) | **RUNNING** | **REUSE IN STAGE 0** for TFTP RFS (`\DriverData\Qualcomm\TFTP\rfs\msm\mpss`), **NOT** EFS! |
| `qcsocpartition.inf` (`QcSOCPartition`) | `QCOM06DD` (`SOCP`) | **YES** (`oem33.inf`) | **RUNNING** | Provides raw partition handles if needed (avoid direct writes to `modemst1`/`2`!). |
| `qcremotefs7325.inf` (`QCREMOTEFS`) | `QCOM0A15` (`RFS0`) | **NO** (unbound in DSDT v36; `RFS0._CRS` has zeroed `RMTB`/`RMTX`!) | **MISSING** | **REPLACE WITH OSS `EpiRmtfs` IN STAGE 0!** Safer (CoW EFS) and avoids modifying UEFI `MemoryMapLib.c` unless MPSS requires fixed `MPSS_EFS` PA **`[UNVERIFIED ON LIVE HW]`**. |
| `qcipa7325.inf` / `qcmbbnetadapter7325.inf` / `qcrmnetbridge7325.inf` | `QCOM0A6A` / `IPAB\QCOM0AD7` / `QCOM0A95` | **NO** (unbound in DSDT v36) | **MISSING** | **REPLACE WITH OSS `EpiIpa.sys` + `EpiMbb.sys` IN STAGE 1!** |

> **Verdict on Stage 0 Riding Strategy:** **YES — Stage 0 can ride cleanly on `qcPILC` + `qcsubsys` + `qcGLINK` + `qcipcrouter` (`\\.\IPC`) + `QcTftpKmdf`**, requiring **zero custom PIL/GLINK/QRTR kernel drivers** for initial modem bring-up! The only two Stage 0 prerequisites before enabling `AMSS` (`QCOM0A1C`) are: (1) substituting Nothing's stock reassembled `spacewar_mpss.mbn` (OEM ID `0x1cf`) for the pack's test-signed `qcmpss7325.mbn` (OEM ID `0x000`), and (2) running our OSS CoW `EpiRmtfs` (`QMI 0x0E`) server over `\\.\IPC` (with verified shared-memory PA allocation). Later, Tier 3 replaces `qcipcc`/`qcsmem`/`qcglink`/`qcpil`/`qcipcrouter` cleanly underneath the exact same `EpiModem` transport abstraction.

---

## 2. Control Plane (QRTR + QMI + Windows `MBBCx` / `NetAdapterCx`)

### 2.1 Transport Layer: `\\.\IPC` (Stage 0–2) → OSS QRTR (Tier 3)

Proven live in `spacewar-sensors/src/ipcr/ipcr_abi.hxx` and `ADSP_SSC_SPEC.md §3`:
- Open `\\.\IPC` (`GENERIC_READ | GENERIC_WRITE`, `FILE_FLAG_OVERLAPPED`, accessible to `Administrators` and `LocalService`, and to kernel drivers via `\Device\IPC`). One handle = one QRTR port.
- **IOCTLs (`FILE_DEVICE_NETWORK = 0x12`):**
  - `0x12201F` (`METHOD_NEITHER`): `CreatePort`
  - `0x122023` (`METHOD_NEITHER`): `ClosePort`
  - `0x122008` (`METHOD_BUFFERED`): `FindServices` — in `{u32 service, u32 instance_ver_low8, u32 mask, u32 capacity}`, out `{u32 total, u32 returned, {u32 svc, u32 inst, u32 node, u32 port}[capacity]}` (exact buffer size `8 + 16*capacity` required; returns `ERROR_NOT_FOUND` `1168` if absent).
  - `0x12200C` / `0x122010` (`METHOD_BUFFERED`): `RegisterServer` / `RemoveServer` `{u32 service, u32 instance}` — **enables OSS user-mode QMI CSI servers (`EpiRmtfs` `0x0E` and `EpiImsDcm` `0x0302`) directly over `\\.\IPC`!**
  - `0x122017` (`METHOD_NEITHER`): `WaitData` (pends; `bytesReturned` = exact next datagram byte length including 8-byte address header).
  - `0x122000` (`METHOD_BUFFERED`, 20 B out) / `0x12201B` (`METHOD_NEITHER`): `ReadControlEvent` / `WaitControlEvent` (server add/remove, client remove, TX resume after `ERROR_BUSY` `170`).
- **Framing:** Every `WriteFile` / `ReadFile` begins with `{u32 node, u32 port}` followed by the raw QMI message (`7`-byte header: `u8 cntl_flag` [`0x00`=REQ, `0x02`=RESP, `0x04`=IND], `u16 txn_id`, `u16 msg_id`, `u16 tlv_len`, followed by packed TLVs `{u8 type, u16 len, u8 val[len]}`).

### 2.2 Binary-Verified SM7325 QMI Service IDs & Essential Messages

Every service ID below was extracted directly from Nothing Phone (1) `stock-rom/vx/lib64/libqmiservices.so` and `lib-imscommon.so` ELF IDL tables (except `RMTFS` from `libqmi` / `qcremotefs7325.sys` and `SERVREG_NOTIF` from `spacewar-sensors`):

| Service | ID (Hex / Dec) | IDL Ver | Role | Key Messages (Msg ID) |
|---|---:|---:|---|---|
| **WDS** | `0x0001` (1) | 1 | Packet data sessions (IPv4/IPv6/IPv4v6, APN, DNS, default & IMS PDNs) | `BIND_MUX_DATA_PORT (0x00A2)`, `SET_CLIENT_IP_FAMILY_PREF (0x004D)`, `START_NETWORK_INTERFACE (0x0020)`, `STOP_NETWORK_INTERFACE (0x0021)`, `GET_PKT_SRVC_STATUS (0x0022)`, `GET_RUNTIME_SETTINGS (0x002D)`, `GET_PROFILE_LIST (0x002A)`, `GET_LTE_ATTACH_PARAMETERS (0x0085)`, `GET_DEFAULT_PROFILE_NUMBER (0x0049)` |
| **DMS** | `0x0002` (2) | 1 | Device identity, operating mode, firmware version, RF power | `GET_IDS (0x0025)` (IMEI/MEID), `GET_REV (0x0023)`, `GET_MSISDN (0x0024)`, `GET_OPERATING_MODE (0x002D)`, `SET_OPERATING_MODE (0x002E)` (`0`=Online, `1`=LowPower/Airplane), `GET_SW_VERSION (0x0051)`, `GET_CAPABILITIES (0x0020)`, `SET_EVENT_REPORT (0x0001)` |
| **NAS** | `0x0003` (3) | 1 | Registration, PLMN, LTE/5G NR NSA & SA signal, RAT selection | `GET_SERVING_SYSTEM (0x0024)`, `GET_HOME_NETWORK (0x0025)`, `GET_SIGNAL_INFO (0x004F)` (RSRP/RSRQ/SINR + **5G NR** TLVs `0x17`/`0x18`), `GET_SYS_INFO (0x004D)`, `GET_SYSTEM_SELECTION_PREFERENCE (0x0034)`, `SET_SYSTEM_SELECTION_PREFERENCE (0x0033)`, `INDICATION_REGISTER (0x0003)`, `NETWORK_SCAN (0x0021)`, `GET_CELL_LOCATION_INFO (0x0043)` |
| **QOS** | `0x0004` (4) | 1 | Dedicated EPS/5GS bearers (e.g., QCI=1 VoLTE voice, QCI=5 IMS SIP) | `BIND_DATA_PORT (0x003B)`, `GET_QOS_STATUS (0x0022)`, `INDICATION_REGISTER (0x002E)` |
| **WMS** | `0x0005` (5) | 1 | SMS (3GPP PDU over CS/LTE NAS or SMS-over-IMS) | `RAW_SEND (0x0020)`, `RAW_WRITE (0x0021)`, `RAW_READ (0x0022)`, `DELETE (0x0024)`, `LIST_MESSAGES (0x0031)`, `SET_ROUTES (0x0032)`, `SET_EVENT_REPORT (0x0001)`, `EVENT_REPORT_IND (0x0001)`, `SEND_ACK (0x0034)`, `GET_SMSC_ADDRESS (0x0034)` |
| **VOICE** | `0x0009` (9) | 2 | CS (2G/3G) & VoLTE/VoNR (`CALL_TYPE_VOICE_IP`) call control | `DIAL_CALL (0x0020)`, `END_CALL (0x0021)`, `ANSWER_CALL (0x0022)`, `GET_ALL_CALL_INFO (0x002F)`, `ALL_CALL_STATUS_IND (0x002E)`, `MANAGE_CALLS (0x0031)` (hold/swap/merge), `START_CONT_DTMF (0x0029)`, `STOP_CONT_DTMF (0x002A)`, `INDICATION_REGISTER (0x0003)` |
| **UIM** | `0x000B` (11) | 1 | Dual-SIM status, PIN/PUK, IMSI/ICCID, USIM/ISIM APDU & AKA auth | `GET_CARD_STATUS (0x002F)`, `GET_SLOTS_STATUS (0x0047)`, `SWITCH_SLOT (0x0048)`, `READ_TRANSPARENT (0x0020)` (ICCID `0x2FE2`, IMSI `0x6F07`), `READ_RECORD (0x0021)`, `VERIFY_PIN (0x0026)`, `UNBLOCK_PIN (0x0027)`, `SEND_APDU (0x003B)`, `LOGICAL_CHANNEL (0x003F)`, `AUTHENTICATE (0x0034)` (AKA for IMS/eSIM) |
| **RMTFS** | `0x000E` (14) | 1 | **AP-hosted CSI server** serving `modemst1`/`2`/`fsg`/`fsc` EFS | `OPEN (0x0001)`, `CLOSE (0x0002)`, `RW_IOVEC (0x0003)`, `ALLOC_BUFF_VEC (0x0004)`, `GET_DEV_ERROR (0x0005)`, `FORCE_SYNC (0x0006)` |
| **IMSS** | `0x0012` (18) | 1 | IMS feature toggles & carrier settings (VoLTE/VoWiFi/SMSoIP/VT) | `SET_IMS_SERVICE_ENABLE_CONFIG (0x0048)`, `GET_IMS_SERVICE_ENABLE_CONFIG (0x0049)`, `SET_SIP_CONFIG (0x0020)`, `SET_REG_MGR_CONFIG (0x0022)` |
| **WDA** | `0x001A` (26) | 1 | IPA/RMNET link framing, QMAPv4/v5 aggregation, checksum offload | `SET_DATA_FORMAT (0x0020)`, `GET_DATA_FORMAT (0x0021)`, `SET_LOOPBACK_CONFIG (0x0027)`, `SET_QMAP_SETTINGS (0x002B)` |
| **IMSA** | `0x0021` (33) | 1 | IMS registration state & VoLTE/SMSoIP/VT service readiness | `GET_IMS_REG_STATUS (0x0020)`, `GET_IMS_SRV_STATUS (0x0021)`, `IND_REG (0x0022)`, `REGISTRATION_STATUS_IND (0x0023)`, `SERVICE_STATUS_IND (0x0024)`, `PDP_STATUS_IND (0x0026)` |
| **COEX** | `0x0022` (34) | 1 | LTE/5G NR ↔ WCN6750 Wi-Fi/BT RF coexistence (optional Stage 1+) | `REGISTER_INDICATIONS (0x0020)`, `GET_WWAN_LTE_STATE (0x0022)` |
| **PDC** | `0x0024` (36) | 1 | Carrier MBN (`mcfg_sw`/`mcfg_hw`) provisioning & VoLTE enablement | `RESET (0x0020)`, `GET_SELECTED_CONFIG (0x0022)`, `SET_SELECTED_CONFIG (0x0023)`, `LIST_CONFIGS (0x0024)`, `LOAD_CONFIG (0x0025)`, `ACTIVATE_CONFIG (0x0026)`, `GET_CONFIG_INFO (0x0027)`, `DEACTIVATE_CONFIG (0x0029)` |
| **DSD** | `0x002A` (42) | 1 | Data System Determination (LTE vs 5G NR NSA/SA data bearer status) | `GET_SYSTEM_STATUS (0x0024)`, `SYSTEM_STATUS_CHANGE (0x0025)`, `BIND_SUBSCRIPTION (0x002D)` |
| **SSCTL** | `0x002B` (43) | 2 | Clean MPSS restart / graceful shutdown request | `RESTART (0x0020)`, `SHUTDOWN (0x0021)` |
| **DPM** | `0x002F` (47) | 1 | Data Port Mapper (opens/closes IPA hardware data ports on MPSS!) | `OPEN_PORT (0x0020)` (maps HW endpoint `ep_type=2 (EMBEDDED)`, `iface_id`, `consumer_pipe_num`, `producer_pipe_num`!), `CLOSE_PORT (0x0021)` |
| **SERVREG_NOTIF** | `0x0042` (66) | 1 | Modem PD liveness (`msm/modem/root_pd`, instance `180` / `0xB4`) | `QUERY_STATE (0x0021)`, `REGISTER_LISTENER (0x0020)` |
| **IMSDCM** | `0x0302` (770) | 1 | **AP-hosted CSI server**: MPSS asks AP to activate IMS PDN / report IP | `PDP_ACTIVATE_REQ/IND`, `GET_IP_ADDRESS_REQ`, `LINK_ADDR_REQ`, `ADDRESS_CHANGE_IND` |

> **Important SM7325 Data Bring-Up Detail (`DPM 0x2F` + `WDA 0x1A` + `WDS 0x01`):** On Qualcomm integrated SoCs with IPA, bringing up a cellular IPv4/IPv6 data session requires a strict 3-step QMI sequence:
> 1. **`DPM_OPEN_PORT_REQ` (`0x2F / 0x0020`)** — binds MPSS software data channel (`DATA40_CNTL` / embedded HW channel) to the IPA hardware UL/DL pipe pair (only once at IPA init).
> 2. **`WDA_SET_DATA_FORMAT_REQ` (`0x1A / 0x0020`)** — configures `RAW_IP`, `QMAP_V5` (or `QMAP_V4`), UL/DL aggregation limits (`dl_max_datagrams=32`, `dl_max_size=16384` or `32768`), and EP `{ep_type=2, iface_id=1}`.
> 3. **Per-PDN (`WDS 0x01`):** Open a dedicated `WDS` client per IP family (`IPv4` + `IPv6`) per `mux_id` (`0x81..0x8B`), send `WDS_BIND_MUX_DATA_PORT_REQ (0x00A2)` with `{ep_type=2, iface_id=1, mux_id}`, `WDS_SET_CLIENT_IP_FAMILY_PREF (0x004D)`, `WDS_START_NETWORK_INTERFACE (0x0020)` (APN, auth, profile), then `WDS_GET_RUNTIME_SETTINGS (0x002D)` to extract IP, subnet prefix, gateway, MTU, and primary/secondary DNS!

---

### 2.3 Windows **MBBCx** (`mbbcx.sys` + `NetAdapterCx`) Driver Architecture

Windows 11 ARM64 ships inbox **`MbbCx.sys`** (Mobile Broadband Class Extension on top of **`NetAdapterCx.sys`**) and **`WwanSvc`** (`wwansvc.dll`). Instead of Qualcomm's legacy proprietary NDIS/QBI stack, an OSS KMDF driver (`EpiMbb.sys`) binds cleanly to `MBBCx` and translates standard **MBIM 1.0 + Microsoft MBIM Extensions (`MBIMEx 2.0/3.0/4.0` for 5G NR)** directly into QMI over our transport layer (`\\.\IPC` → OSS QRTR).

#### A. Driver Initialization Sequence (`EvtDriverDeviceAdd` & `EvtDevicePrepareHardware`)

1. **`DriverEntry`**: `WdfDriverCreate` (KMDF `1.33`, linked against `MbbCxStub.lib` + `NetAdapterCxStub.lib`).
2. **`EvtDriverDeviceAdd`**:
   - `NetDeviceInitConfig(DeviceInit)`
   - `MbbDeviceInitConfig(DeviceInit)`
   - `WdfDeviceCreate(&DeviceInit, &attrs, &device)`
   - `MBB_DEVICE_CONFIG_INIT(&mbbConfig, EvtMbbDeviceSendMbimFragment, EvtMbbDeviceReceiveMbimFragment, EvtMbbDeviceSendServiceSessionData, EvtMbbDeviceCreateAdapter)`
   - `MbbDeviceInitialize(device, &mbbConfig)`
3. **`EvtDevicePrepareHardware`**:
   - Open QMI control clients (`DMS`, `NAS`, `UIM`, `WDS`, `WMS`, `WDA`, `DPM`, `DSD`, `PDC`) and bind to `EpiIpa` data plane interface (direct-call WDF query interface).
   - `MBB_DEVICE_MBIM_PARAMETERS_INIT(&mbimParams, MbbMbimVersion1Dot0, 4096 /* maxFragmentSize */, MbbMbimExtendedVersion3Dot0)` (or `2.0` initially for simplest 5G NR / LTE support, upgrading to `3.0`/`4.0` for 5G SA + multi-SIM!).
   - `MbbDeviceSetMbimParameters(device, &mbimParams)`
4. **`EvtMbbDeviceCreateAdapter(WDFDEVICE, NETADAPTER_INIT*)`**:
   - Called by `MbbCx` once for primary PDN (`SessionId = 0`, mapped to QMAP `mux_id = 0x81`) and dynamically for additional PDNs/DSS (`SessionId = 1..10`, `mux_id = 0x82..0x8B`, e.g., IMS PDN or tethering).
   - `NetAdapterCreate(AdapterInit, &attrs, &netAdapter)`
   - `MbbAdapterInitialize(netAdapter)`
   - `MbbAdapterGetSessionId(netAdapter)` → assign `mux_id = 0x81 + sessionId`
   - Configure `NET_ADAPTER_DATAPATH_CALLBACKS` (`EvtAdapterCreateTxQueue`, `EvtAdapterCreateRxQueue`), `NET_ADAPTER_LINK_LAYER_CAPABILITIES` (Raw IP, MTU `1500` or `WDS` runtime MTU e.g. `1428`/`1280`), `NetAdapterSetDataPathCapabilities` (DMA/scatter-gather or system buffer), `NetAdapterStart(netAdapter)`.

#### B. MBIM Control Plane Translation Matrix (MBIM CID ↔ QMI)

All `WwanSvc` requests arrive in `EvtMbbDeviceSendMbimFragment` as standard MBIM Command messages (`MBIM_OPEN_MSG`, `MBIM_CLOSE_MSG`, `MBIM_COMMAND_MSG` with `{ServiceUUID, CID, CommandType(Query/Set), InformationBuffer}`). Responses and unsolicited indications (`MBIM_INDICATE_STATUS_MSG`) are returned via `MbbDeviceResponseAvailable(device)` → `EvtMbbDeviceReceiveMbimFragment`.

| MBIM Service UUID / CID | Type | Exact QMI Translation |
|---|---|---|
| `MBIM_OPEN_MSG` / `CLOSE_MSG` | Ctrl | Verify QMI `DMS`/`NAS`/`UIM` reachable; register `NAS`/`UIM`/`WDS`/`WMS` indications; return `MBIM_STATUS_SUCCESS` |
| `UUID_BASIC_CONNECT` (`a289cc33-...`)<br>**`MBIM_CID_DEVICE_CAPS`** (`1`) | Query | `DMS_GET_IDS` (IMEI), `DMS_GET_REV` + `DMS_GET_SW_VERSION`, `DMS_GET_CAPABILITIES` (CellularClass=GSM, DataClass=LTE\|5G_NSA\|5G_SA, VoiceClass=SimultaneousVoiceData, SimClass=Removable) |
| **`MBIM_CID_SUBSCRIBER_READY_STATUS`** (`2`) | Query / Ind | `UIM_GET_CARD_STATUS (0x2F)` + `UIM_READ_TRANSPARENT` (`ICCID 0x2FE2`, `IMSI 0x6F07`) + `DMS_GET_MSISDN (0x24)` → `MBIMSubscriberReadyStateInitialized` / `SimNotInserted` / `DeviceLocked` |
| **`MBIM_CID_RADIO_STATE`** (`3`) | Query / Set / Ind | `DMS_GET_OPERATING_MODE (0x2D)` / `DMS_SET_OPERATING_MODE (0x2E)` (`Online=0` ↔ `MbimRadioOn`, `LowPower=1` ↔ `MbimRadioOff`) |
| **`MBIM_CID_PIN`** (`4`) | Query / Set | `UIM_GET_CARD_STATUS` (PIN1 state/retries) / `UIM_VERIFY_PIN (0x26)` / `UIM_UNBLOCK_PIN (0x27)` |
| **`MBIM_CID_HOME_PROVIDER`** (`7`) | Query | `NAS_GET_HOME_NETWORK (0x25)` (MCC/MNC + operator name) |
| **`MBIM_CID_REGISTER_STATE`** (`9`) | Query / Set / Ind | `NAS_GET_SERVING_SYSTEM (0x24)` + `NAS_GET_SYS_INFO (0x4D)` + `DSD_GET_SYSTEM_STATUS (0x24)` → `MBIMRegisterStateHome`/`Roaming`/`Searching`, `AvailableDataClasses` (LTE/5G) |
| **`MBIM_CID_PACKET_SERVICE`** (`10`) | Query / Set / Ind | `NAS_GET_SERVING_SYSTEM` (PS attach state) + `DSD` (LTE/5G uplink/downlink max bitrate) / `NAS_INITIATE_ATTACH` |
| **`MBIM_CID_SIGNAL_STATE`** (`11`) | Query / Ind | `NAS_GET_SIGNAL_INFO (0x4F)`: map LTE RSRP (`-140..-44 dBm`) or 5G NR RSRP to MBIM RSSI `0..31` (and full RSRP/SNR via `MBIM_CID_MS_BASIC_CONNECT_SIGNAL_STATE_EX` in MBIMEx 2.0/3.0!) |
| **`MBIM_CID_CONNECT`** (`12`) | Query / Set / Ind | **Activate:** `WDS_BIND_MUX_DATA_PORT (0xA2)` (`mux_id = 0x81 + SessionId`) → `WDS_START_NETWORK_INTERFACE (0x20)` (APN, IPType, Auth) → return `MBIMActivationStateActivated`. **Deactivate:** `WDS_STOP_NETWORK_INTERFACE (0x21)`. |
| **`MBIM_CID_IP_CONFIGURATION`** (`15`) | Query / Ind | `WDS_GET_RUNTIME_SETTINGS (0x2D)` (IPv4/IPv6 addr + prefix length, gateway, DNS servers, MTU) → populates `MBIM_IP_CONFIGURATION_INFO` so Windows TCP/IP assigns IP directly (**no DHCP**!). |
| `UUID_SMS` (`533fbeeb-...`)<br>**`MBIM_CID_SMS_CONFIGURATION`** (`1`) | Query / Set | `WMS_GET_SMSC_ADDRESS` / `WMS_SET_ROUTES` (route class 0/1/2/3 MT SMS to AP) |
| **`MBIM_CID_SMS_SEND`** (`3`) / **`READ`** (`2`) / **`DELETE`** (`4`) | Set / Ind | `WMS_RAW_SEND (0x20)` (raw 3GPP TPDU) / `WMS_EVENT_REPORT_IND (0x01)` → emit `MBIM_CID_SMS_READ` indication + `WMS_SEND_ACK` |
| `UUID_MS_BASIC_CONNECT_EXT` (`3d01dcc5-...`)<br>**`SLOT_INFO_STATUS`**, **`DEVICE_SLOT_MAPPING`**, **`LTE_ATTACH_CONFIG/STATUS`**, **`SYS_CAPS`**, **`DEVICE_CAPS_V2`** | Query / Set | `UIM_GET_SLOTS_STATUS (0x47)` / `UIM_SWITCH_SLOT (0x48)` (Dual-SIM), `WDS_GET_LTE_ATTACH_PARAMETERS (0x85)`, `NAS` 5G NR capabilities |

#### C. Data Plane: `NET_RING` (`NetAdapterCx`) ↔ IPA v4.11 GSI / QMAPv5

```
Windows TCP/IP (Raw IPv4/IPv6 packets, no Ethernet header)
   │
   ▼  NET_RING (TX per SessionId/NETADAPTER)
EpiMbb.sys (EvtTxQueueAdvance)
   │  Prepend 4B QMAPv5 header {pad_len, mux_id = 0x81+SessionId, be16(ip_len)}
   │  (+ optional 8B QMAPv5 UL CSUM offload hdr)
   ▼  Direct-call kernel interface (IoCallDriver-free function pointers)
EpiIpa.sys (IPA v4.11 GSI UL channel — AP_MODEM_TX)
   │  Write GSI Transfer Ring Element (TRE): {u64 iova, u16 len, u16 flags}
   │  Ring GSI Channel Doorbell MMIO (0x01E04000 + EE0_CH_DOORBELL)
   ▼  [SMMU SID 0x480] → IPA HW → MPSS Cellular Radio (LTE / 5G NR)

MPSS Cellular Radio → IPA HW (DL Aggregation + QMAPv5) → [SMMU SID 0x480]
   │  GSI Event Ring Completion + GSI IRQ (GSI 464 / SPI 432) → DPC
   ▼
EpiIpa.sys (GSI DL channel — AP_MODEM_RX)
   │  Walk aggregated QMAPv5 buffer:
   │    • Skip/handle QMAP command packets (byte0 bit7 == 1, e.g. Flow Control ACK)
   │    • Strip 4B (+8B CSUM) QMAPv5 header & trailing pad_len bytes
   │    • Demux by byte1 (mux_id → SessionId → target NETADAPTER RX queue)
   ▼
EpiMbb.sys (EvtRxQueueAdvance / NetRxQueueNotifyMoreReceivedPacketsAvailable)
   │  Fill NET_FRAGMENT + NET_PACKET (Packet->Layout = Layer3 IPv4/IPv6), advance RX ring
   ▼
Windows TCP/IP
```

> **Zero-Copy & Checksum Optimization:** In Stage 1A, use a pool of pre-allocated contiguous/MDL DMA buffers mapped into IPA SMMU SID `0x480` (Stage-1 via `qcsmmu7325` `MMUI` or bypass if live `SMR` shows bypass), copying into `NetAdapterCx` `NET_FRAGMENT` buffers (simple, zero MDL lifetime races, easily saturates >300 Mbps on Cortex-A78). In Stage 1B, upgrade to true zero-copy RX buffer return (`NET_ADAPTER_RX_CAPABILITIES_INIT_DRIVER_MANAGED`) and QMAPv5 hardware checksum offload (`NET_PACKET_CHECKSUM`).

#### D. Windows 11 ARM64 `MBBCx` INF, Test-Signing & `WwanSvc` Requirements

Verified directly against `silicium/woa-kodiak/Drivers/Cellular/MBBNetAdapter/qcmbbnetadapter7325.inf` and Microsoft WDK `MBBCx` specification:
- **INF Class:** `Class = Net`, `ClassGUID = {4d36e972-e325-11ce-bfc1-08002be10318}`.
- **Mandatory NDIS / WWAN INF directives:**
  - `Characteristics = 0x4` (`NCF_PHYSICAL`), `BusType = 15` (`PNPBus`)
  - `*IfType = 243` (`IF_TYPE_WWANPP2`), `*MediaType = 9` (`NdisMediumWirelessWan`), `*PhysicalMediaType = 8` (`NdisPhysicalMediumWirelessWan`)
  - `*IfConnectorPresent = 1`, `EnableDhcp = 0`, `*ConnectionType = 1` (`NET_IF_CONNECTION_DEDICATED`), `*DirectionType = 0`, `*AccessType = 2` (`NET_IF_ACCESS_BROADCAST`), `*HardwareLoopback = 0`
  - `NumberOfNetworkInterfaces = 11` (allows simultaneous default internet + IMS + tethering/MMS PDNs)
  - `HKR, Ndi\Interfaces, UpperRange, 0, "flpp4, flpp6"` and `LowerRange, 0, "ppip"`
  - `LoadOrderGroup = NDIS`; `HKR,, BootFlags, 0x00010001, 1` (`CM_SERVICE_NETWORK_BOOT_LOAD`)
  - `KmdfLibraryVersion = 1.33`
- **Test-Signing on Spacewar Windows 11 ARM64:** Standard `spacewar test` self-signed certificate works cleanly with `MBBCx` / `NetAdapterCx` (identical to `Epinephrine`, `EpiAudio`, `EpiSensors`, `EpiCam`) when `TESTSIGNING ON` is enabled; `MbbCx` imposes no WHQL-only gate for data/SMS **`[UNVERIFIED ON LIVE HW for COSA/eSIM carrier provisioning]`**.
- **`WwanSvc` Behaviors & Gotchas:**
  1. `WwanSvc` auto-starts on MBBCx adapter arrival and immediately issues `MBIM_OPEN_MSG` → `DEVICE_CAPS` → `DEVICE_SERVICES` → `SUBSCRIBER_READY_STATUS` → `RADIO_STATE` → `REGISTER_STATE` → `PACKET_SERVICE`. If any mandatory query times out (>10–30 s) or returns malformed MBIM offsets (all MBIM `Offset`/`Size` pairs are relative to the start of the CID's `InformationBuffer` and 4-byte aligned!), `WwanSvc` tears down the adapter and logs Event ID `10002`/`10004` in `Microsoft-Windows-WWAN-SVC-EVENTS`.
  2. **Windows APN Auto-Connect:** Windows uses its inbox COSA / `apndatabase.xml` to auto-select APNs by IMSI MCC+MNC, or lets the user add manual APNs in **Settings → Network & internet → Cellular → Mobile operator settings**.
  3. **MBIM Fragmentation:** Declaring `MaxControlMessageSize = 4096` avoids multi-fragment splitting for nearly all CIDs (except large `MBIM_CID_VISIBLE_PROVIDERS` / `SMS_READ` lists, which still must support fragment reassembly).

---

## 3. Voice & IMS / VoLTE + Q6Voice Integration

### 3.1 SM7325 Cellular Voice Audio Pipeline (`Q6Voice` ↔ `spacewar-audio`)

Verified directly from `stock-rom/vx/etc/audio/sku_yupik/mixer_paths_yupikqrd.xml` (`L3065-3072, L3481-3493`) and `audio_platform_info_yupikqrd.xml` (`L173-188`):

```xml
<path name="voicemmode1-call handset">
    <ctl name="PRI_MI2S_RX_Voice Mixer VoiceMMode1" value="1"/>
    <ctl name="VoiceMMode1_Tx Mixer TX_CDC_DMA_TX_3_MMode1" value="1"/>
</path>
<path name="voicemmode2-call handset">
    <ctl name="PRI_MI2S_RX_Voice Mixer VoiceMMode2" value="1"/>
    <ctl name="VoiceMMode2_Tx Mixer TX_CDC_DMA_TX_3_MMode2" value="1"/>
</path>
<path name="echo-reference voice-handset">
    <ctl name="AUDIO_REF_EC_UL1 MUX" value="PRI_MI2S_RX"/>
</path>
```

**This plugs directly into our ALREADY-PROVEN `spacewar-audio` (`EpiAudio v1.1.0.2`) hardware stack — zero new codec/amp bring-up needed!**

| Audio Endpoint | AFE Port ID (Proven) | Hardware | Call Mode Profile (Proven in `audio.md`) |
|---|---|---|---|
| **Downlink (RX) Earpiece / Speaker** | **`PRIMARY_MI2S_RX` (`0x1000`)** (SD1 GPIO99, 48 kHz S32_LE, 3.072 MHz BCLK) | Dual **TFA9873** (`0x34` Top/Earpiece slot 0, `0x35` Bottom speaker slot 1) over 400 kHz hardware `EpiI2c` | **Handset (Earpiece):** Enable `0x34` only with **Receiver profile** (`DCA=0` boost off, `INPLEV=1`, `PWMFREQ=0`, `TDMSPKG=15`, `LNMODE=3` — already documented in `audio.md §3.2`!). **Speakerphone:** Enable `0x34`+`0x35` with **Speaker profile** (`DCA=1`). |
| **Uplink (TX) Microphone** | **`TX_CDC_DMA_TX_3` (`0xB037`)** | **WCD9385** SoundWire TX (`0x03230000`) + Bolero TX macro: **`AMIC3`** (primary) + **`AMIC5`** (secondary dual-mic EC/NS) | Identical to `EpiAudio` Stage 2 full-duplex mic config (48 kHz or 16 kHz wideband; DEC1/DEC2). |
| **Echo Cancellation Reference** | `PRIMARY_MI2S_RX` (`0x1000`) | Internal ADSP AFE loopback (`AUDIO_REF_EC_UL1`) | Passed as `ec_ref_port_id = 0x1000` in CVP / AFE loopback command so ADSP `CVP` cancels earpiece/speakerphone echo! |
| **Audio Data Path During Call** | **MPSS ↔ ADSP direct (zero AP PCM copy!)** | MPSS vocoder frames travel directly over MPSS↔ADSP APR (`MVM`/`CVS`), mixed into `PRIMARY_MI2S_RX` (`0x1000`) by ADSP `CVP`/`AFE` | AP does **NOT** pump voice PCM! AP only opens/configures AFE ports + `Q6Voice` (`MVM`/`CVS`/`CVP`) control sessions over `\Device\GLINK` `lpass` `apr_voice_svc`! |

#### `Q6Voice` APR Control Protocol (`\Device\GLINK` `SMEM` / `lpass` / **`apr_voice_svc`**)

Uses the **exact same 20-byte APR header and `\Device\GLINK` vtable** proven in `spacewar-audio` (`src_domain = 5` APPS, `dst_domain = 4` ADSP, plus `dst_domain = 3` MPSS if needed, though on Lahaina/Kodiak `MVM`/`CVS`/`CVP` all live on ADSP `dst_domain = 4` — exact domain/service IDs **`[UNVERIFIED ON LIVE HW]`**, verifiable via Stage 3 probe against `adsp.b10`/`adsp.b21`!):
- **APR Service IDs (standard QDSP6 / mainline `q6voice`):**
  - `APR_SVC_MVM` = **`0x0A`** (Multimode Voice Manager — binds stream + vocproc + call state)
  - `APR_SVC_CVS` = **`0x0B`** (Core Voice Stream — connects to MPSS `VoiceMMode1` / `VoiceMMode2` vocoder session)
  - `APR_SVC_CVP` = **`0x0C`** (Core Voice Processor — binds TX AFE `0xB037` + RX AFE `0x1000` + EC ref `0x1000` + volume/mute/topology)
- **Call Audio Bring-Up Sequence (triggered when QMI `VOICE` reports call state `INCOMING`/`ORIGINATING`/`CONVERSATION`):**
  1. Ensure `EpiAudio` has powered up `PRIMARY_MI2S_RX (0x1000)` (TFA9873 receiver or speaker profile) and `TX_CDC_DMA_TX_3 (0xB037)` (WCD9385 `AMIC3`+`AMIC5`) via `Q6AFE` (`0x1000` + `0xB037` active, LPASS core votes `3` & `4` held).
  2. Open `\Device\GLINK` channel `"apr_voice_svc"` to `"lpass"` (separate channel from `"apr_audio_svc"` — verify on live ADSP that both coexist simultaneously **`[UNVERIFIED ON LIVE HW]`**).
  3. **Create passive MVM session** (`VSS_IMVM_CMD_CREATE_PASSIVE_CONTROL_SESSION`, session name `"default modem voice"` for SIM1 `VoiceMMode1`, or `"11C05000"` / `"11DC5000"` multimode session IDs per stock ADSP `audio_pd` **`[UNVERIFIED ON LIVE HW]`** — extract exact session names from `stock-rom/parts/modem.img` `adsp.b21`/audio_pd and `libaudioroute`/`audio.primary.lahaina.so` before Stage 3 implementation!).
  4. **Create passive CVS stream** (`VSS_ICVS_CMD_CREATE_PASSIVE_CONTROL_SESSION`, same session name).
  5. **Create full CVP vocproc** (`VSS_ICVP_CMD_CREATE_FULL_CONTROL_SESSION_V2`, `direction = TX_AND_RX (2)`, `tx_port_id = 0xB037`, `rx_port_id = 0x1000`, `tx_topology_id`, `rx_topology_id`, `network_id = DEFAULT`).
  6. **Attach & Start:** `VSS_ICVP_CMD_ENABLE` → `VSS_IMVM_CMD_ATTACH_STREAM` (attach CVS handle to MVM) → `VSS_IMVM_CMD_ATTACH_VOCPROC` (attach CVP handle to MVM) → `VSS_IMVM_CMD_START_VOICE`!
  7. **In-Call Controls:** `VSS_ICVP_CMD_SET_RX_VOLUME_INDEX` (earpiece/speaker volume), `VSS_ICVS_CMD_SET_MUTE` (mic mute), `VSS_ICVP_CMD_SET_DEVICE_V2` (live switch between Handset `0x34`-only and Speakerphone `0x34+0x35`).
  8. **Teardown (on QMI `VOICE` call state `END`):** `VSS_IMVM_CMD_STOP_VOICE` → `DETACH_VOCPROC` → `DETACH_STREAM` → `VSS_ICVP_CMD_DISABLE` → destroy CVP/CVS/MVM handles → release `EpiAudio` call hold.

> **Coexistence with `EpiAudio.sys`:** `EpiAudio.sys` already uses a ref-counted `EpiAprHub` and controls TFA9873 + WCD9385 hardware. Add an internal kernel IOCTL / direct-call interface on `EpiAudio.sys` (`IOCTL_EPIAUDIO_VOICE_ACQUIRE` / `VOICE_SET_ROUTE(HANDSET|SPEAKER)` / `VOICE_RELEASE`) so `EpiVoice` never fights `EpiAudio` over TFA9873 I2C, WCD9385 SoundWire, or AFE port `0x1000`/`0xB037` start/stop!

---

### 3.2 IMS / VoLTE / VoNR Architecture on Windows (MPSS-Offloaded vs AP Fallback)

#### Primary Architecture (PROVEN from `modem.b20` + `stock-rom/vx/lib64/`): **MPSS-Offloaded IMS/VoLTE**

Local binary inspection of Nothing Phone (1) stock firmware proves:
- **`/image/modem.b20` (`MPSS.HI.4.3.3-00781-LC_ALL_PACK-1`):** Contains `SIP/2.0` (9 hits), `INVITE` (15 hits), `REGISTER` (43 hits), `a=rtpmap` (4 hits), `AMR-WB`, `EVS` (45 hits), `CVS_`, and `apr_voice_svc`.
- **`stock-rom/vx/lib64/lib-imsservice.so`, `lib-imscommon.so`, `libqcrilNr.so`:** Contain **zero** SIP/SDP parser or stack — they purely drive QMI **`IMSA (0x21)`**, **`IMSS (0x12)`**, **`VOICE (0x09)`**, **`WMS (0x05)`**, and host a QMI CSI server for **`IMSDCM (0x0302)`**.
- **`stock-rom/vx/bin/ims_rtp_daemon` (`lib-rtpcore.so`):** Implements H.264/HEVC RTP/SRTP fragmentation and `AVTimerClock` AV-sync for **ViLTE (Video Telephony)** — **not required for VoLTE/VoNR voice calls**.

Therefore, **VoLTE / VoNR voice calling on Spacewar Windows 11 ARM64 requires only 4 clean OSS components** (zero AP SIP/SDP/IPsec/RTP stack!):

1. **Carrier Profile Activation (`PDC 0x24`):**
   - Load matching carrier `mcfg_sw.mbn` from stock `modem.img` (`/image/modem_pr/mcfg/configs/mcfg_sw/...`, 188 profiles including KDDI, Rakuten, ATT VoLTE, TMO, EU, ROW Commercial) via `PDC_LOAD_CONFIG` → `PDC_SET_SELECTED_CONFIG` → `PDC_ACTIVATE_CONFIG` (with `mcfg_hw` already matching `Kodiak/STANDALONE/LA/DSDS` or `WD/DSSA`).
   - Carrier MBN configures the modem's internal IMS APN name (`ims`), P-CSCF discovery (PCO), IPsec-AKA algorithms, AMR-WB/EVS codec priority, and VoLTE/VoNR registration timers.
2. **IMS Data Connection Manager (`EpiImsDcm` — QMI CSI Server for `0x0302` over `\\.\IPC`):**
   - Registers QMI service **`0x0302`** via `\\.\IPC` `IOCTL 0x12200C`.
   - When MPSS needs the IMS PDN activated (if not brought up internally by modem embedded call **`[UNVERIFIED ON LIVE HW]`**), MPSS sends `QMI_IMS_DCM_PDP_ACTIVATE_REQ_V01` / `GET_IP_ADDRESS_REQ_V01` to `EpiImsDcm`.
   - `EpiImsDcm` brings up a dedicated `WDS` session (e.g., `mux_id = 0x82`, `apn = "ims"`, `IPv4v6`) and responds with `PDP_ACTIVATE_IND` + local IPv4/IPv6 address & P-CSCF addresses! (Note: On many Qualcomm `WD` / Windows MCFG profiles, MPSS brings up the `ims` PDN internally via embedded modem data without even requiring AP `IMSDCM` — verify live during Stage 3 **`[UNVERIFIED ON LIVE HW]`**.)
3. **IMS Settings & Registration Monitor (`IMSS 0x12` + `IMSA 0x21`):**
   - `IMSS_SET_IMS_SERVICE_ENABLE_CONFIG (0x0048)`: set `ims_service_enable = 1`, `volte_enabled = 1`, `sms_enabled = 1`, `vt_enabled = 0`.
   - Subscribe via `IMSA_IND_REG (0x0022)` and observe `IMSA_REGISTRATION_STATUS_IND (0x0023)` (`REGISTERED = 1`) + `IMSA_SERVICE_STATUS_IND (0x0024)` (`voip_service_status = FULL_SERVICE`, `sms_service_status = FULL_SERVICE`).
4. **Call Control (`VOICE 0x09`) + `Q6Voice` Audio Bridge (`EpiVoice`):**
   - Outgoing call: `VOICE_DIAL_CALL_REQ_V02 (0x0020)` with `calling_number` and `call_type = CALL_TYPE_VOICE_IP (0x08)` (when IMSA VoLTE is registered) or `CALL_TYPE_VOICE (0x00)` (CS fallback).
   - Incoming call: `VOICE_ALL_CALL_STATUS_IND_V02 (0x002E)` (`CALL_STATE_INCOMING`) → ring notification (via `Spacewar Manager` / Windows Toast + ringtone over `EpiAudio` + optional Glyph LED ring pattern!) → `VOICE_ANSWER_CALL_REQ_V02 (0x0022)`.
   - Audio latch: On `CALL_STATE_ALERTING`/`CONVERSATION`, trigger `EpiVoice` (`apr_voice_svc` MVM/CVS/CVP + `EpiAudio` handset/speaker route).

#### Optional Fallback / Research Path: AP-Side Open-Source SIP/SDP/RTP over IMS PDN

Only needed if a specific carrier rejects modem-internal IMS or for pure SIP/VoIP experiments:
- Bring up `apn = "ims"` PDN on dedicated `WDS` `mux_id = 0x82` → exposed as a second `NetAdapterCx` interface (hidden from default route, bound only to the IMS daemon).
- Query `WDS_GET_RUNTIME_SETTINGS` for P-CSCF IPv6/IPv4 addresses (TLV `0x1C`/`0x2D`) and `UIM_AUTHENTICATE (0x0034)` (ISIM AKA `RAND`/`AUTN` → `RES`/`CK`/`IK`).
- Run an OSS SIP/IPsec/RTP engine (e.g., `pjsip` / `baresip` + Windows WFP/IPsec transport-mode SA + AMR-WB `opencore-amr`) streaming PCM directly through normal Windows WASAPI (`EpiAudio.sys`).
- **Recommendation:** Do **NOT** build this first; MPSS-offloaded IMS is dramatically simpler, handles IPsec-AKA + dedicated QCI=1 bearer + SRVCC/EPSFB handovers in hardware, and is already compiled into Nothing's stock `modem.b20`.

---

### 3.3 Carrier Profiles (`PDC` MBN) & EFS/NV Storage (`QcTftpKmdf` vs `EpiRmtfs`)

#### Exact Windows Storage Split (Binary-Proven)

| Subsystem | Android Daemon | Windows Driver (Stock Pack) | Spacewar Live State | What It Serves |
|---|---|---|---|---|
| **TFTP RFS** | `/vendor/bin/tftp_server` | `QcTftpKmdf.sys` (`ACPI\QCOM06DC`, `oem41.inf`) | **INSTALLED & RUNNING** | Serves read-only/read-write RFS files over `\\.\IPC` TFTP from `\DriverData\Qualcomm\TFTP\rfs\{msm,mdm}\{mpss,adsp,...}` & `\rfs\shared` & `\data\vendor\pddump`. Used for modem `.so`/`.mbn` plugins, MCFG files, and crash dumps. |
| **RemoteFS EFS (`QMI 0x0E`)** | `/vendor/bin/rmt_storage` | `qcremotefs7325.sys` (`ACPI\QCOM0A15`, `RFS0`) + `QcSOCPartition.sys` (`ACPI\QCOM06DD`, `oem33.inf`) | **`qcremotefs7325` NOT INSTALLED**; `RFS0._CRS` = zeros! | Serves the 4 raw modem EFS partitions on **UFS LUN 5 (`sdf`)**: `modemst1` (`sdf2`), `modemst2` (`sdf3`), `/boot/modem_fsg` (`sdf4`), `/boot/modem_fsc`. **Mandatory for MPSS boot!** |

#### Zero-Corruption Copy-on-Write OSS `EpiRmtfs` Design (CRITICAL SAFETY REQUIREMENT)

Because Nothing Phone (1) dual-boots **Android (LineageOS 24.0) and Windows 11 ARM64**, direct writes to live UFS LUN 5 `modemst1`/`modemst2` from an early-stage Windows modem stack carry catastrophic risk (corrupting factory RF calibration, IMEI NV items, or breaking Android cellular).

**`EpiRmtfs` (OSS QMI `RMTFS 0x0E` Server) Safety Architecture:**
1. **One-time offline read-only extraction** (from Android/recovery or read-only `\\.\PhysicalDrive5` / `QcSOCPartition`): copy raw images of `modemst1.bin`, `modemst2.bin`, `fsg.bin`, `fsc.bin` into `%ProgramData%\spacewar-modem\efs\golden\` (marked read-only + SHA-256 manifest).
2. **Windows-private Copy-on-Write overlay:** Copy `modemst1.bin` and `modemst2.bin` to `%ProgramData%\spacewar-modem\efs\active\`. **`EpiRmtfs` NEVER opens raw UFS LUN 5 for writing!** `fsg` and `fsc` are served strictly read-only (`fsg` = factory golden backup). All MPSS `RMTFS_RW_IOVEC` writes go strictly to `active\modemst1.bin` and `active\modemst2.bin` (with atomic write + `FlushFileBuffers`).
3. **Shared Memory Buffer (`RMTFS_ALLOC_BUFF_VEC`):**
   - On Qualcomm SoCs, `RMTFS_RW_IOVEC` transfers sectors via a **physical DMA buffer** shared between AP and MPSS (`rmtfs_sharedmem`, `2.5–3 MiB`, `4 KiB`-aligned, hypervisor-assigned to `VMID_HLOS | VMID_MSS_MSA` via TrustZone `QCOM_SCM_MP_ASSIGN` SMC — or inside a pre-assigned UEFI `MPSS_EFS` carveout like `lisa`'s `0xA0800000` len `0x300000`).
   - **Important `[UNVERIFIED ON LIVE HW]` Check:** Verify whether MPSS on Spacewar requires a TrustZone `MP_ASSIGN` SMC on the `RMTFS` buffer OR uses `DHMS` (`0x8B200000`) / a UEFI `MPSS_EFS` carveout (`0xA0800000`). In Stage 0, a tiny companion KMDF helper (`EpiRmtfsMem.sys` or `EpiModemCore.sys`) allocates a `3 MiB` contiguous physical buffer (or maps `MPSS_EFS` if added to `MemoryMapLib.c`), calls `QCOM_SCM_MP_ASSIGN` (if required), and exposes it safely to `EpiRmtfs.exe`!
4. **Stock Carrier MBNs (`modem_pr/mcfg`):** Extract Nothing's stock `/image/modem_pr/mcfg/configs/mcfg_sw/` (188 carrier MBNs) and `mcfg_hw/` (including `Kodiak/STANDALONE/LA/DSDS/mcfg_hw.mbn` and **`Kodiak/STANDALONE/WD/DSSA/mcfg_hw.mbn`** — Qualcomm's Windows Dual-SIM HW config already shipped inside Nothing's stock `modem.img`!) plus `/image/modem_pr/so/*.mbn` into `\DriverData\Qualcomm\TFTP\rfs\msm\mpss\readonly\vendor\mbn\` (or serve via `PDC_LOAD_CONFIG` directly over QMI).

---

## 4. Implementation-Ready Architecture & Staged Roadmap

### 4.1 Repository & Module Layout (`spacewar-modem`)

Follows the exact `spacewar-audio` / `spacewar-sensors` / `spacewar-port` / `spacewar-qup` structure (pure host-testable C++17 protocol/state libraries + thin KMDF/NetAdapterCx/MBBCx kernel glue + ARM64 CLI tools):

```text
spacewar-modem/
├── src/
│   ├── common/              # Pure C++17 (100% host unit-testable, zero WDK deps)
│   │   ├── qmi_wire.hxx     # QMI header + TLV encoder/decoder (reusing spacewar-sensors style)
│   │   ├── qmi_services.hxx # Verified service IDs + DMS/NAS/WDS/UIM/WMS/WDA/DPM/PDC/VOICE/IMSA/IMSS/RMTFS/IMSDCM
│   │   ├── mbim_wire.hxx    # MBIM 1.0 / MBIMEx 2.0-3.0 framing & CID serializers
│   │   ├── mbim_qmi_map.hxx # Pure state machine translating MBIM CIDs ↔ QMI transactions
│   │   ├── qmap_wire.hxx    # QMAP v4/v5 header + CSUM offload + DL de-aggregation parser
│   │   └── q6voice_apr.hxx  # APR 20B header + MVM/CVS/CVP packet builders
│   ├── transport/
│   │   ├── ipcr_win.cxx     # \\.\IPC client + CSI server (user-mode & kernel-mode)
│   │   └── qrtr_future.hxx  # Abstract IpcTransport interface for drop-in Tier 3 OSS QRTR swap
│   ├── rmtfs/               # Stage 0: CoW EFS server (QMI 0x0E)
│   │   ├── epirmtfs.cpp     # User-mode QMI CSI server (modemst1/2 CoW + fsg/fsc RO)
│   │   └── rmtfs_mem_sys/   # Minimal KMDF contiguous PA + SCM MP_ASSIGN helper (if needed)
│   ├── probe/               # Stage 0: Read-only diagnostic CLI
│   │   └── epimodemprobe.cpp# Live QRTR/QMI DMS/UIM/NAS/PDC/IMSA/SERVREG probe
│   ├── ipa/                 # Stage 1: EpiIpa.sys (KMDF driver for ACPI\QCOM0A6A)
│   │   ├── ipa_hw_v4_11.hxx # IPA v4.11 + GSI register definitions & endpoint tables
│   │   ├── gsi_ring.cxx     # GSI TRE / Event rings, doorbells, IRQ/DPC
│   │   ├── ipa_smmu.cxx     # qcsmmu7325 MMUI SID 0x480 Stage-1 / bypass binding
│   │   ├── ipa_fw.cxx       # yupik_ipa_fws.elf PAS loader & SMP2P clock handshake
│   │   └── EpiIpa.inf
│   ├── mbb/                 # Stage 1–2: EpiMbb.sys (MBBCx + NetAdapterCx driver)
│   │   ├── mbb_device.cxx   # MbbDeviceInitialize, MBIM fragment dispatch
│   │   ├── mbb_adapter.cxx  # NetAdapterCx TX/RX NET_RING ↔ EpiIpa QMAPv5
│   │   ├── mbb_sms.cxx      # Stage 2: MBIM_CID_SMS_* ↔ QMI WMS (0x05)
│   │   └── EpiMbb.inf       # Class=Net, *IfType=243, NdisMediumWirelessWan
│   └── voice/               # Stage 3: VoLTE / CS Voice & IMS
│       ├── epivoice.sys     # KMDF Q6Voice APR client (apr_voice_svc) ↔ EpiAudio interlock
│       └── epiimsd.exe      # User-mode QMI IMSDCM (0x0302) CSI server + VOICE/IMSA/IMSS/PDC + Dialer IPC
└── tests/                   # Host x64 unit tests (QMI TLV golden vectors, MBIM↔QMI, QMAPv5, CoW RMTFS)
```

---

### 4.2 Staged Bring-Up Roadmap & Concrete Gates

#### Stage 0 — Safe MPSS Boot, CoW EFS & Live QMI CLI Probe (`epimodemprobe.exe`)
*Goal: Boot Nothing's stock MPSS safely without touching live UFS EFS, and prove live QMI communication over `\\.\IPC`.*

1. **Firmware Prep (Offline):** Reassemble stock `modem.mdt` + `modem.b00..b28` → `spacewar_mpss.mbn` (`88,137,868` B, verify all 30 SHA-384 segment hashes against `modem.b01`). Stage stock `modemr.jsn` and `/image/modem_pr/so/*.mbn` under `\DriverData\Qualcomm\TFTP\rfs\msm\mpss\...`.
2. **EFS Snapshot (Read-Only):** Copy UFS LUN 5 `modemst1`, `modemst2`, `fsg`, `fsc` once into `%ProgramData%\spacewar-modem\efs\golden\` + active CoW copies. Start **`epirmtfs.exe`** (`QMI 0x0E` CSI server on `\\.\IPC`).
3. **AMSS Controlled Enable:** Point `AMSS\ImagePath` to `spacewar_mpss.mbn`, ensure `AMSS._DEP` includes `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, enable `ACPI\QCOM0A1C` manually (keep `ConfigFlags=1` at boot until proven crash-free!), and monitor `qcsubsys` ETW (`DEVICE_EVENT_LOAD_IMAGE_SUCCESS` vs `AUTH_IMAGE_ERROR`).
4. **Stage 0 CLI Probe (`epimodemprobe.exe`):**
   - `epimodemprobe check`: Queries `\\.\IPC` `0x122008` for `SERVREG_NOTIF (0x42)` inst `180` (`msm/modem/root_pd`), `DMS (0x02)`, `NAS (0x03)`, `WDS (0x01)`, `UIM (0x0B)`, `WMS (0x05)`, `WDA (0x1A)`, `DPM (0x2F)`, `PDC (0x24)`, `VOICE (0x09)`, `IMSA (0x21)`, `IMSS (0x12)`. Prints MPSS QRTR node ID + port map.
   - `epimodemprobe info`: Sends `DMS_GET_IDS (0x25)` (IMEI), `DMS_GET_REV (0x23)`, `DMS_GET_OPERATING_MODE (0x2D)`.
   - `epimodemprobe sim`: Sends `UIM_GET_CARD_STATUS (0x2F)` + `UIM_GET_SLOTS_STATUS (0x47)` (verifies SIM1 & SIM2 presence/ICCID/IMSI!).
   - `epimodemprobe net`: Sends `NAS_GET_SERVING_SYSTEM (0x24)` + `NAS_GET_SIGNAL_INFO (0x4F)` (verifies LTE/5G NR RSRP/SINR & operator registration!).
   - `epimodemprobe pdc`: Lists loaded carrier MBNs via `PDC_LIST_CONFIGS (0x24)`.
   - **Pass Gate:** MPSS stays up >10 min with zero watchdog/fatal SMP2P, `epirmtfs` serves EFS reads/writes cleanly to CoW files (zero touches to UFS LUN 5), and `epimodemprobe` returns valid IMEI, SIM1 ICCID/IMSI, and live LTE/5G signal bars.

#### Stage 1 — IPA v4.11 + QMAPv5 + `EpiMbb.sys` (Native Windows 11 LTE / 5G NR Mobile Data)
*Goal: Native Windows 11 Cellular taskbar icon, Settings → Cellular UI, and full-speed LTE/5G NR IPv4/IPv6 internet.*

1. **IPA Hardware Audit (`EpiIpaProbe`):** Map `0x01E40000` / `0x01E04000`, inspect live APPS SMMU `SMR`/`S2CR` for SID `0x480..0x484`, verify `yupik_ipa_fws.elf` PAS ID `15` authentication (testing `0x8B700000` vs `0x8B100000`), and verify IPA SMP2P clock handshake.
2. **`EpiIpa.sys` (`ACPI\QCOM0A6A`):** Implement IPA v4.11 init, GSI EE0 UL/DL channels, `DPM_OPEN_PORT`, `WDA_SET_DATA_FORMAT` (`RAW_IP` + `QMAP_V5`), and a direct-call kernel interface to `EpiMbb.sys`.
3. **`EpiMbb.sys` (`MBBCx` + `NetAdapterCx`):** Implement MBIM 1.0 + MBIMEx 2.0/3.0 control path (`DEVICE_CAPS`, `SUBSCRIBER_READY_STATUS`, `RADIO_STATE`, `REGISTER_STATE`, `PACKET_SERVICE`, `CONNECT`, `IP_CONFIGURATION`, `SIGNAL_STATE`, `SLOT_INFO_STATUS`) and `NET_RING` ↔ QMAPv5 data path.
4. **Pass Gate:** Native Windows 11 Cellular connection (auto-connect on boot + airplane mode toggle + sleep/wake), sustained IPv4/IPv6 throughput test (>50 Mbps LTE / >100 Mbps 5G NR), zero SMMU faults, zero `WwanSvc` resets.

#### Stage 2 — Native SMS (`WMS 0x05` ↔ `MBIM_CID_SMS_*`)
*Goal: Send & receive SMS (3GPP GSM-7 / UCS-2 / multipart) over LTE NAS or SMSoIP via Windows Phone Link / Messaging / Spacewar Manager.*

1. Wire `MBIM_CID_SMS_CONFIGURATION`, `MBIM_CID_SMS_SEND`, `MBIM_CID_SMS_READ`, `MBIM_CID_SMS_DELETE`, and `MBIM_CID_SMS_MESSAGE_STORE_STATUS` in `EpiMbb.sys` to QMI `WMS (0x05)` (`RAW_SEND`, `SET_ROUTES`, `EVENT_REPORT_IND`, `SEND_ACK`).
2. Add an SMS inbox/composer view in `Spacewar Manager` (since Windows 11's inbox Messaging UWP app is minimal).
3. **Pass Gate:** Bidirectional SMS send & receive (ASCII + UTF-16 Japanese/emoji multipart) on live carrier network.

#### Stage 3 — CS & VoLTE / VoNR Voice Calling (`Q6Voice` + MPSS IMS + `EpiAudio`)
*Goal: Full bidirectional cellular voice calls (handset earpiece + speakerphone + mic mute + DTMF) over VoLTE/VoNR (and CS fallback).*

1. **Carrier VoLTE Provisioning:** Load matching carrier `mcfg_sw.mbn` via `PDC (0x24)`, enable VoLTE via `IMSS (0x12)`, run `epiimsd.exe` (`IMSDCM 0x0302` CSI server if required), verify `IMSA (0x21)` reaches `REGISTERED` + `VoIP FULL_SERVICE`.
2. **`EpiAudio` Voice Interlock + `EpiVoice.sys` (`apr_voice_svc`):** Probe ADSP `apr_voice_svc` (`MVM`/`CVS`/`CVP` opcodes + exact session names), bind `PRIMARY_MI2S_RX (0x1000)` (TFA9873 receiver `DCA=0` / speaker `DCA=1`) + `TX_CDC_DMA_TX_3 (0xB037)` (WCD9385 `AMIC3`+`AMIC5`) + echo ref `0x1000`.
3. **Dialer UI (`Spacewar Manager` Phone Tab):** Wire QMI `VOICE (0x09)` (`DIAL_CALL`, `ANSWER_CALL`, `END_CALL`, `ALL_CALL_STATUS_IND`, `DTMF`) with Windows toast + Glyph ringtone notifications + proximity-sensor screen-off during handset calls (reusing proven `EpiSensors` proximity!).
4. **Pass Gate:** Outgoing & incoming VoLTE call with clear 2-way AMR-WB/EVS audio, clean echo cancellation, live Handset↔Speakerphone toggle, DTMF tones, and clean audio handoff back to Windows WASAPI media playback after hangup.

#### Stage 4 — Tier 3 Full OSS IPC Migration
- Once Tier 3 (`EpiIpcc` + `EpiSmem` + `EpiSmp2p` + `EpiGlink` + `EpiPil` + `EpiQrtr`) is implemented, swap `transport/ipcr_win.cxx` → `transport/qrtr_oss.cxx` and replace `qcPILC`/`qcsubsys` MPSS loading with `EpiPil` (PAS ID `4` + `15`) — making the entire host cellular + VoLTE stack 100% independent open source.

---

### 4.3 Hard Blockers, Risks & `[UNVERIFIED ON LIVE HW]` Ledger

| # | Risk / Blocker | Severity | Mitigation / Verification Plan |
|---|---|---|---|
| **R1** | **EFS Corruption (`modemst1`/`modemst2`/`fsg`)** on dual-boot UFS LUN 5 (`sdf2..4`) | **CRITICAL** | **NEVER** mount raw LUN 5 R/W for modem testing! Always run CoW `EpiRmtfs` against local `%ProgramData%\spacewar-modem\efs\active\`. Keep an offline PC backup of LUN 5 (`modemst1`/`modemst2`/`fsg`/`fsc`) before ANY Stage 0 boot. |
| **R2** | **MPSS / IPA PAS Authentication Rejection** (`DEVICE_EVENT_AUTH_IMAGE_ERROR`) `[UNVERIFIED ON LIVE HW]` | **HIGH** | Must use Nothing stock NT-signed (`OEM ID 0x1cf`) `spacewar_mpss.mbn` and `yupik_ipa_fws.elf` (never the pack's OEM-0 blobs). Verify in Stage 0 via `qcsubsys` ETW before writing any Stage 1 code. |
| **R3** | **RMTFS Shared Memory Hyp Assignment (`MPSS_EFS` missing in UEFI)** `[UNVERIFIED ON LIVE HW]` | **HIGH** | Check whether MPSS accesses `RMTFS` IOVEC PAs cleanly via `QCOM_SCM_MP_ASSIGN` (`VMID_HLOS → VMID_HLOS|VMID_MSS_MSA`) or requires adding a `3 MiB` `MPSS_EFS` region to `Mu-Silicium` `spacewarPkg/MemoryMapLib.c` (similar to `lisa`'s `0xA0800000`, placed cleanly outside Spacewar's `Kernel` `0xA0000000..0xA0B00000`). |
| **R4** | **IPA FW Carveout (`0x8B700000` vs `0x8B100000`) & `IORT` Coherency (`0` vs `dma-coherent`)** `[UNVERIFIED ON LIVE HW]` | **MEDIUM** | Probe live APPS SMMU `SMR`/`S2CR`/`CB` for SID `0x480..0x484` and test PAS ID `15` load address in Stage 1A before enabling GSI DMA. |
| **R5** | **Modem Thermal Throttling (`QCOM04B4..04BF` absent in DSDT)** | **MEDIUM** | Sustained 5G NR uploads heat the RF transceiver. Monitor modem thermals via QMI `TS` (`0x17`) / `TMD` (`0x18`) in `Spacewar Manager` and enforce TX/radio throttle if modem PA temp > 70°C. |
| **R6** | **ADSP `apr_voice_svc` Exact Session Names / Opcodes / Coexistence with `apr_audio_svc`** `[UNVERIFIED ON LIVE HW]` | **MEDIUM** | Extract exact `VoiceMMode1`/`VoiceMMode2` session strings & topology IDs from stock `adsp.b21` (`ADSP.HT.5.5-00961-LAHAINA-1`) + `audio.primary.lahaina.so` before Stage 3; test passive MVM/CVS open with a read-only probe first. |
| **R7** | **Carrier-Specific VoLTE Restrictions / `IMSDCM` Behavior / SIM2 DSDS** `[UNVERIFIED ON LIVE HW]` | **MEDIUM** | Test with stock carrier `mcfg_sw.mbn` via `PDC`; verify whether `WD/DSSA` vs `LA/DSDS` `mcfg_hw.mbn` works best on Windows and whether MPSS handles `ims` PDN internally or calls AP `IMSDCM (0x0302)`. |
| **R8** | **`AMSS` Boot-Start Stability (Keep `ConfigFlags=1` Initially)** | **LOW** | Following standard safety discipline, keep `AMSS` (`QCOM0A1C`) `ConfigFlags=1` at boot during Stage 0–1 development and enable manually after desktop login until 10+ cold boots pass cleanly. |
