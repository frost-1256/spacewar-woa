English | [日本語](README.ja.md)

# SM7325 / Nothing Phone (1) (`spacewar`) — Hardware & Protocol Specifications

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`A063` / `spacewar` / Qualcomm Snapdragon 778G `SM7325`), **Windows 11 ARM64 (22H2)**.

This directory is an exhaustive, implementation-grade hardware and protocol reference synthesized from our independent open-source Windows 11 ARM64 drivers based on reverse engineering and static analysis. It contains **no** Qualcomm binaries, firmware blobs, keys, dumps, or private environment paths.

## Specification Index

| Document | Scope | Key Status |
|---|---|---|
| **[display-gpu.md](display-gpu.md)** | Display (`MDSS`/`MDP`/`DSI0`/`RM692E5`/`DSC`), Adreno 642L GPU, GMU CM3, Adreno SMMU, ZAP PAS, WDDM 2.2 / Turnip, GICv3 IRM=1 errata fix, `v20.0.2.196` hardening | **PROVEN** (live on `spacewar`) |
| **[audio.md](audio.md)** | `\Device\GLINK` ABI (`0xC0` bytes), Q6APR (`apr_audio_svc`), APPS SMMU CB22 (`PA \| 1<<32`), dual TFA9873 (`0x34`/`0x35`, GPIO101), WCD9385 SoundWire TX + Bolero TX macro (`AMIC3`/`AMIC5`), `FSA4480` notes | **PROVEN** speakers + `AMIC3`/`AMIC5`; `AMIC1` silent (`OPEN`); `FSA4480` `PLANNED` |
| **[glyph-haptics.md](glyph-haptics.md)** | Awinic AW21018 (`0x20`, GPIO4/5/18, `LampArray` 15-zone), PM8350B HV Haptics (170 Hz LRA) over SPMI PMIC Arbiter v5 (`0x50020000`), `DutyGuard` & dual watchdogs | **PROVEN** (live; FIFO/boosted pulses >3.6 V `OPEN`) |
| **[sensors.md](sensors.md)** | FastRPC GLINK (`fastrpcglink-apps-dsp`), APPS SMMU SIDs `0x1803`–`0x1805` CB38–40, `adsp_default_listener` / `apps_std` RPC, `\\.\IPC` QMI / SSC protobuf, UMDF2 `SensorsCx0102` | **PROVEN** (5 sensors + 360° auto-rotation) |
| **[power-usbc-thermal.md](power-usbc-thermal.md)** | PMIC GLINK (`PMIC_RTR_ADSP_APPS` / `PMIC_LOGS_ADSP_APPS`), `qcpmicglink7325.sys` IOCTLs & traps, `spacewar_adsp.mbn` rate-sign quirk, UCSI 1.x mailbox, `UrsCx` OTG role switch, `STWLC38` Qi RX / Reverse TX, TSENS v2.6 (27 ch) | Battery/PD/OTG/limit/bypass **PROVEN**; `STWLC38` & TSENS live read **STATIC/UNVERIFIED** |
| **[platform-boot-buses.md](platform-boot-buses.md)** | Stock `abl`/`xbl`/`xbl_config`, standalone Das U-Boot `boot_<slot>`, `qcpep`/`apps_rsc` DRV2/`cmd-db`/`qcabd`/`qcppx`, `qcglink`/`qcspmi`/`qcpil`/`qcsubsys`/`qci2c`, UFS 3.x, DSDT `v36` 42 unbound nodes, Windows quirks (`0x124`/`0x10E`/`COL01`/`0x10D`) | U-Boot/UFS/ADSP/`0x124` **PROVEN**; `qcpep`/XBL/ABL internals **STATIC** |
| **[touch-connectivity-camera.md](touch-connectivity-camera.md)** | `spacewar-ft3680` (6 MHz SPB SPI + `GpioInt`), WCN6750 Wi-Fi (`sarv2-allow`, `fwVersion=00816`) & BT (`BTH0`), triple camera/CCI/CSIPHY/PM8350C flash, NFC (`nq@28`/`st21nfc`), Venus (`PAS 9`) | Touch/Wi-Fi/BT **PROVEN**; Camera/Flash/NFC/Venus **STATIC/UNVERIFIED** |
| **[planned/](planned/README.md)** | Implementation-grade `PLANNED` / `STATIC` research & architecture specs for Tiers 1–9 (Headset/Batt/Thermal, GPIO/SPMI, SMMU/USB/UCSI, IPC/PIL/QRTR, BT/NFC/GNSS, Venus/CDSP, UDFPS/`QcTrEE`, Wi-Fi `ath11k`, Modem/VoLTE, Akatsuki Tier 8, `EpiPep`) | **PLANNED** / **STATIC** (12 specs) |

## Evidence Status Labels

| Label | Meaning |
|---|---|
| **PROVEN** | Verified live on Nothing Phone (1) hardware (or directly confirmed in binary/dump + live run) |
| **STATIC** | Verified from binary disassembly, stock DTS/DSDT, stock firmware, or vendor headers; not yet live-verified on Windows |
| **INFERENCE** | Logical conclusion derived from verified facts, not directly observed on hardware |
| **OPEN** | Unresolved question or hardware behavior requiring further live probing |
| **EXCLUDED** | Hypothesis disproved by evidence (do not reopen) |
| **PLANNED** | Future bring-up target not yet implemented |

---

## 1. Master Physical MMIO Map

| Subsystem | Block | Physical Base | Size / Range | Notes | Evidence |
|---|---|---|---|---|---|
| Clocks | `GCC` | `0x00100000` | — | Always-on GCC root; `0x00117004/008` QUP0 AHB, `0x0011726C/270` QUP0 S2, `0x00152000` GPU/QUP vote | STATIC / PROVEN (GPU) |
| QUP0 | `SE1` (`I2C2`) | `0x00984000` | `0x4000` | Shared bus (GPIO4/5): `AW21018` `0x20`, `FSA4480` `0x42`, `RTC6226` `0x64`, `PM8008`. Do **not** use `qci2c7325` | STATIC |
| QUP0 | `SE2` (`I2C3`) | `0x00988000` | `0x4000` | Dedicated APPS bus (GPIO8/9): dual `TFA9873` (`0x34`/`0x35`). IRQ SPI 603 (`0x25B`) / GSI 635 (`0x27B`) | STATIC |
| LPASS | `RX macro` | `0x03200000` | `0x1000` | Bolero RX macro (headset) | STATIC |
| LPASS | `SWR RX master` | `0x03210000` | `0x2000` | SoundWire RX (headset + haptic slave) | STATIC |
| LPASS | `TX macro` | `0x03220000` | `0x1000` | Bolero TX macro (requires ADSP HW votes 3 & 4) | PROVEN |
| LPASS | `SWR TX master` | `0x03230000` | `0x2000` | SoundWire TX v1.6 (`0x01060000`), CPU1 FIFO set | PROVEN |
| LPASS | `SWR TX clk-gate` | `0x032A90A8` | `4` | Bit 1 clears HW clock gating | PROVEN |
| LPASS | `VA macro` | `0x03370000` | `0x1000` | Bolero v2.0 ID (`+0xC0=0x01`, `+0xC4=0x0F`) & FS-gen | PROVEN |
| LPASS | `LPI TLMM` | `0x033C0000` | `0x20000` | `0x1000` stride per LPI pin | PROVEN |
| LPASS | `LPI slew` | `0x0355A000` | `4` | Shared RX/TX slew register (`TX |= 0x55`) | PROVEN |
| GPU | `Adreno 642L` | `0x03D00000` | — | Core register aperture (`GBIF` at `+0xF000`, `GMU` TCM/pages at `0x03D7D000`..`0x03D8EFFF`) | PROVEN |
| GPU | `GMU Page C / A / B` | `0x03D7D000` / `0x03D7E000` / `0x03D8E000` | `0x1000` each | Dwords `0x1F400`, `0x1F800`, `0x23800` | PROVEN |
| GPU | `GPU_CC` | `0x03D90000` | `0x9000` | GPU clock controller | PROVEN |
| GPU | `Adreno SMMU` | `0x03DA0000` | `0x17000` | Dedicated SMMUv2 (`CB0` GPU, `CB1` GMU) | PROVEN |
| GPU | `GMU RSCC` | `0x03DE0000` | `0x2000` | RPMh subsystem sleep/wake controller | PROVEN |
| Display | `DP_PHY_REGS` | `0x088E0000` | `0x10000` | DisplayPort PHY (unused on `spacewar` Type-C) | STATIC |
| Display | `MDP_REGS` (`MDSS`) | `0x0AE00000` | `0x200000` | Contains `CTL_0` (`+0x16000`), `INTF_1` (`+0x36000`), `DSC_0` (`+0x81000`), `DSI0` (`+0x94000`), `DSI0_PHY` (`+0x94400`), `DSI0_PLL` (`+0x94900`) | PROVEN |
| Display | `DISP_CC` | `0x0AF00000` | `0x2000` | Display clock controller (`PLL0`, `MDP_CFG`) | PROVEN |
| Thermal | `TSENS0` `SROT` / `TM` | `0x0C222000` / `0x0C263000` | — | `qcom,tsens26xx`, 15 sensors (`0..14`: AOSS, Little 0..3, Big 4..7) | STATIC |
| Thermal | `TSENS1` `SROT` / `TM` | `0x0C223000` / `0x0C265000` | — | `qcom,tsens26xx`, 12 sensors (`0..11`: AOSS, GPU, NPU, Video, DDR, Modem, Camera) | STATIC |
| SPMI | `cnfg` | `0x0C40A000` | `0x26000` | PMIC Arbiter v5 ownership (`+0x700 + 4*APID`) | PROVEN |
| SPMI | `core` | `0x0C440000` | `0x1100` | Version (`0x50020000`) & APID map (`+0x900 + 4*APID`, 512 APIDs) | PROVEN |
| SPMI | `chnls` | `0x0C600000` | `0x2000000` | Write channels (`+APID*0x10000`) | PROVEN |
| SPMI | `obsrvr` | `0x0E600000` | `0x100000` | Read channels (`+EE*0x10000 + APID*0x80`) | PROVEN |
| SPMI | `intr` | `0x0E700000` | `0xA0000` | Interrupt region (never mapped by `EpiHaptics`) | STATIC |
| GPIO | `TLMM` pins | `0x0F100000` | `0x300000` | Base block `0x0F000000`; pin regs at **`0x0F100000 + 0x1000 * n`** (`CTL +0`, `IO +4`) | PROVEN |
| SMMU | `APPS SMMU` | `0x15000000` | `0x100000` | SMMUv2 (`IDR0=0x4C017E4B`, `IDR1=0x6000003D`, 75 SMRs, 61 CBs, CB0 at `+0x80000`) | PROVEN |
| RAM | UEFI POST FB | `0xE1000000` | `1080×2400×4` | `pitch=4320`, format `21` or `22` (non-64B-aligned pitch) | PROVEN |

> [!CAUTION]
> **Do NOT touch LPASS clock controllers** `0x03000000`, `0x03380000`, or `0x03900000` — owned by ADSP firmware. Reading unclocked LPASS/QUP registers causes an uncatchable `WHEA_UNCORRECTABLE_ERROR` (`0x124`).

---

## 2. Master SPMI PMIC Arbiter v5 Resource Map

Arbiter version verified live: **`0x50020000`** (`qcom,ee = 0`, APPS).

| Slave (SID) | PMIC | Peripheral | PPID | APID | Owner EE | Type / Subtype | Rev2.Rev1 | Access | Evidence |
|---:|---|---|---|---:|---:|---|---|---|---|
| 1 | PM7325 | `L17` (1.8 V) | `0x1D1` (page `0xD100`) | — | — | `0x04` (LDO) | — | Read-only via `qcspmi` (`0x85B5240C`); **off** at probe (HPH only) | PROVEN |
| 1 | PM7325 | `L18` (1.8 V) | `0x1D2` (page `0xD200`) | — | — | `0x04` (LDO) | — | Read-only via `qcspmi`; **on** (`EN_CTL=0x80`, 1800 mV) | PROVEN |
| 3 | PM8350B | `HAP_CFG` | `0x3F0` (`0xF000`) | `161` | **`0`** | `0x15` / `0x0A` | `2` | R/W (`EpiHaptics`) | PROVEN |
| 3 | PM8350B | `HAP_PTN` | `0x3F1` (`0xF100`) | `162` | **`0`** | `0x15` / `0x0B` | `2` | R/W (`EpiHaptics`) | PROVEN |
| 3 | PM8350B | `HAP_BOOST` | `0x3F2` (`0xF200`) | `40` | **`3`** | `0x31` / `0x01` | `0.1` | **Read-only** (`obsrvr`); `HW_CTRL_FOLLOW=0xE0` | PROVEN |

> [!NOTE]
> Older notes assumed LDO pages at `0x4000 + 0x100*(n-1)`, which points to Type `0x09` pages. Verified live layout on PM7325/PM8350C is **`0xC100 + 0x100*(n-1)`** (`TYPE=0x04`).

---

## 3. Master TLMM & LPI GPIO / Bus Map

### Main TLMM (`0x0F100000 + 0x1000 * n`)

| GPIO | CTL Phys | FUNC_SEL | Function | Electrical / Polarity | Owner / Notes | Evidence |
|---:|---|---:|---|---|---|---|
| 4 | `0x0F104000` | 0 (BB) / 1 (QUP) | `QUP0 SE1` I2C **SDA** | Open-drain, pull-up, 2 mA (`0x003` BB / `0x007` QUP) | `EpiGlyph` (pin-ownership guard; shared with `FSA4480`/`RTC6226`/`PM8008`) | PROVEN |
| 5 | `0x0F105000` | 0 (BB) / 1 (QUP) | `QUP0 SE1` I2C **SCL** | Open-drain, pull-up, 2 mA | `EpiGlyph` | PROVEN |
| 8 | `0x0F108000` | 0 (BB) / 1 (QUP) | `QUP0 SE2` I2C **SDA** | Open-drain, pull-up, 2 mA (`0x007` QUP) | `EpiAudio` (`TFA9873` `0x34`/`0x35`) | PROVEN |
| 9 | `0x0F109000` | 0 (BB) / 1 (QUP) | `QUP0 SE2` I2C **SCL** | Open-drain, pull-up, 2 mA | `EpiAudio` | PROVEN |
| 18 | `0x0F112000` | 0 | `AW21018` **EN** | Push-pull, **active-HIGH**, pull-up, 2 mA | `EpiGlyph` (also `RTC6226` IRQ in DTS — guarded) | PROVEN |
| 81 | `0x0F151000` | 0 | `FT3680` Touch **IRQ** | `GpioInt`, `PASSIVE_LEVEL` | `spacewar-ft3680` (with QUP1 SE5 `\_SB.SP14` 6 MHz SPI) | PROVEN |
| 83 | `0x0F153000` | 0 | `WCD9385` Codec **RST** | **Active-LOW**, 16 mA, no pull (`0x3C0`) | `EpiAudio` (boot state `CTL=0x001`, `IO=0`) | PROVEN |
| 96 | `0x0F160000` | 1 | `pri_mi2s` MCLK | **Unused** | `TFA9873` derives PLL from BCLK | STATIC |
| 97 | `0x0F161000` | 1 | `mi2s0_sck` (BCLK) | 8 mA, no pull (`0x2C4` active / `0x001` sleep) | `EpiAudio` (3.072 MHz) | PROVEN |
| 98 | `0x0F162000` | 1 | `mi2s0_data0` (**SD0**) | 8 mA, no pull (`0x2C4` / `0x001`) | `EpiAudio` (amp → SoC I-sense return) | PROVEN |
| 99 | `0x0F163000` | 1 | `mi2s0_data1` (**SD1**) | 8 mA, no pull (`0x2C4` / `0x001`) | `EpiAudio` (SoC → amp playback) | PROVEN |
| 100 | `0x0F164000` | 1 | `mi2s0_ws` (WS) | 8 mA, no pull (`0x2C4` / `0x001`) | `EpiAudio` (48 kHz internal WS) | PROVEN |
| 101 | `0x0F165000` | 0 | `TFA9873` **RST** | **Active-HIGH** (opposite of GPIO83!) | `EpiAudio` (shared reset; never FUNC_SEL=1) | PROVEN |

### LPI TLMM (`0x033C0000 + 0x1000 * n`)

| LPI Pin | Phys | Signal | Active | Sleep | Slew Bits (`0x0355A000`) | Evidence |
|---:|---|---|---|---|---|---|
| 0 | `0x033C0000` | SWR TX CLK | `0x004` | `0x005` | `[1:0] = 1` | PROVEN |
| 1 | `0x033C1000` | SWR TX DATA0 | `0x006` | `0x006` | `[3:2] = 1` | PROVEN |
| 2 | `0x033C2000` | SWR TX DATA1 | `0x006` | `0x005` | `[5:4] = 1` | PROVEN |
| 14 | `0x033CE000` | SWR TX DATA2 | `0x006` | `0x005` | `[7:6] = 1` | PROVEN |

### I2C Device Addresses

| Bus | Addr (7-bit) | Device | Notes | Evidence |
|---|---:|---|---|---|
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x20` | Awinic `AW21018` | Broadcast `0x1C` also answers; chip ID `0x02` | PROVEN |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x42` | `FSA4480` | USB-C analog audio mux (`PLANNED`) | STATIC |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x64` | `RTC6226` | FM receiver (unused) | STATIC |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x08/09, 0x0C/0D` | `PM8008` | Camera regulators (unused) | STATIC |
| QUP0 SE2 (`0x00988000`, GPIO8/9) | `0x34` | `TFA9873` N1B0 (L/Top) | Earpiece/top speaker, slot 0, rev `0x0B73` | PROVEN |
| QUP0 SE2 (`0x00988000`, GPIO8/9) | `0x35` | `TFA9873` N1B0 (R/Bot) | Bottom speaker, slot 1, rev `0x0B73` | PROVEN |
| SSC I2C 2 (ADSP-owned) | `0x68` | `ICM4x6xx` | Accel + Gyro (IRQ 103) | PROVEN |
| SSC I2C 2 (ADSP-owned) | `0x30` | `MMC56x3x` | Magnetometer (polled) | PROVEN |
| SSC I2C 2 (ADSP-owned) | `0x48` | `STK32660` (`STK3A6x`) | ALS + Proximity (IRQ 142, DRI=1) | PROVEN |

---

## 4. Master SMMU Stream ID & Context Bank Map

### APPS SMMU (`0x15000000`, `sCR0 = 0x00200402`, `USFCFG = 1` unmatched streams fault)

| SID | SMR / S2CR | CB | CB Phys | Name | `SCTLR.M` | Addressing Rule | Evidence |
|---|---|---|---|---|---:|---|---|
| `0x1801` | `SMR[23]=0x80001801` / `S2CR[23]=0x16` | 22 | `0x15096000` | `S1_AUDIO_1` | 0 | `PA \| (1ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN (RX & TX) |
| `0x1803` | `SMR[39]=0x80001803` / `S2CR[39]=0x26` | 38 | `0x150A6000` | `S1_ADSP_2` (FastRPC) | 0 (`0x0C736302`) | `PA \| (3ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN |
| `0x1804` | `SMR[40]=0x80001804` / `S2CR[40]=0x27` | 39 | `0x150A7000` | `S1_ADSP_3` (FastRPC) | 0 (`0x36716708`) | `PA \| (4ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN (SMMU check) |
| `0x1805` | `SMR[41]=0x80001805` / `S2CR[41]=0x28` | 40 | `0x150A8000` | `S1_ADSP_4` (FastRPC) | 0 (`0x1BE30712`) | `PA \| (5ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN (SMMU check) |
| `0x180F` | — | 24 (`0x18`) | — | USB Audio | 0 (INF) | — | STATIC |
| `0x1826` | — | 23 (`0x17`) | — | SLIMbus | 0 (INF) | — | STATIC |
| MDP | — | 4 | — | `VIG0` Scanout | 0 (`0xE0`) | Physical bypass (Segment 2 < 4 GiB) | PROVEN |

### Adreno SMMU (`0x03DA0000`, `Epinephrine` exclusive, `IDR0=0x4C017E06`, `IDR1=0x30000007`, `sCR0=0x002C0406`)

| SMR Slot | Stream ID / Mask | CB | Owner | Evidence |
|---:|---|---|---|
| `SMR0` | `ID 5`, mask `0x400` | `CB1` (W-2b) | GMU CM3 | PROVEN |
| `SMR1` | `ID 0`, mask `0x400` | `CB0` | GPU 3D/CP (`TTBR0` + `TTBR1` alias) | PROVEN |
| `SMR2` | `ID 1`, mask `0x400` | `CB0` | GPU | PROVEN |

---

## 5. Master GLINK Channels & Owners (`SMEM` / `lpass`)

| Channel Name | Remote SS | Owner / Client | Protocol / Purpose | Evidence |
|---|---|---|---|---|
| `apr_audio_svc` | `lpass` | `EpiAudio.sys` (shared hub) | Q6APR (`Q6Core`, `Q6AFE`, `Q6ADM`, `Q6ASM`) — playback & capture | PROVEN |
| `adsp_apps` | `lpass` | `qcadcm7325.sys` (unused) | GPR / AudioReach — **incompatible** with stock `spacewar` ADSP | STATIC |
| `fastrpcglink-apps-dsp` | `lpass` | `EpiSensorRpc.sys` | FastRPC reverse calls (`adsp_default_listener` / `apps_std`) | PROVEN |
| `PMIC_RTR_ADSP_APPS` | `lpass` | `qcpmicglink7325.sys` | Owners `0x800A` (BC), `0x800B` (UCSI), `0x800C` (USBC_PAN), `0x800D` (debug) | PROVEN |
| `PMIC_LOGS_ADSP_APPS` | `lpass` | `EpiPort.sys` (`WLS_PROBE`) | Unoccupied channel for `0x800A` (`0x32/0x34/0x35`) & `0x800D` (`0x15`) | STATIC / UNVERIFIED |
| `IPCRTR` | `mpss`/`lpass`/`dsps`/`cdsp`/`wpss` | `qcipcrouter7325.sys` | QMI IPC Router backend for `\\.\IPC` (`SNS_CLIENT_SVC` `0x190`, `SERVREG_NOTIF` `0x42`) | PROVEN |

---

## 6. Master Windows Device Nodes, Interfaces & GUIDs

| Device / Driver | Hardware ID / Path | Interface / Class GUID | Notes |
|---|---|---|---|
| `qcglink7325.sys` | `\Device\GLINK` | Class `{f9d15453-8335-434c-aa72-fcd925f135f3}` / Query `{dc424aec-4d0f-4a41-8ea6-b33f4ccadf28}` | `GLINK_INTERFACE` (`0xC0` bytes) |
| `qcsmmu7325.sys` | `ACPI\QCOM0A09` (`MMU0`) | Class `{36079ae4-78e8-452d-af50-0cff78b2f1ca}` / Query `{c178bd17-15dc-4145-a907-61327ec6284d}` | `VCM` page-table interface (unused by OSS audio/sensors) |
| `qcpmicglink7325.sys` | `PMGK` | Battery `{f4116444-4837-49a5-b2c7-433fe501f2aa}` / UCSI `{bc8ef524-7dd5-4b44-8846-078f3f43febc}` | SYSTEM & Admin only |
| `qcbattminiclass7325.sys` | `ACPI\QCOM0A2A` | Notification `{6c7ff145-be42-4ed4-adf1-2ecd06ef23b7}` | Code `0x800A0FA4` |
| `UrsCx` / `UrsSynopsys` | `ACPI\QCOM0A8B` (`URS0`) | Role Switch `{5e837b9c-19ba-43fc-b8dd-849e6293e543}` | IOCTLs `0x2A0008..0x2A0014` |
| `qcusbcucsi7325.sys` | `ACPI\QCOM0AA4` (`UCS0`) | `{86261f2e-b53a-4a26-8f26-327900331cf8}` / `{bc289d6f-6a67-4c83-b84f-68e05f68998a}` | No UcmCx; no `PNP0CA0` |
| `qcipcrouter7325.sys` | `ACPI\QCOM0A0D` / `\\.\IPC` | — | ACL: `LocalService` + `Administrators` |
| `qcspmi7325.sys` | `ACPI\QCOM0A0B` / `\Device\Spmi\SUPERUSER` | — | Max 3 opens; read IOCTL `0x85B5240C` |
| `Epinephrine.sys` | `ACPI\AKAT0001` | WDDM 2.2 KMD | Companion `epiumd.dll`, `epiumd_vk.dll`, `vulkan_freedreno.dll` |
| `spacewar-ft3680` | `ACPI\FTSX3680` / `\_SB.SP14` | HID Touch | QUP1 SE5 6 MHz SPI + GPIO81 IRQ |
| `EpiAudio.sys` | `ROOT\EPIAUDIO` | PortCls WaveRT | Speakers + `AMIC3`/`AMIC5` full-duplex |
| `EpiGlyph.sys` | `ROOT\EPIGLYPH` / `\\.\EpiGlyph` | VHF `LampArray` | CTL base `0x8E61`, functions `0x800..0x807` |
| `EpiSensorRpc.sys` | `ROOT\EPISENSORRPC` / `\\.\EpiSensorRpc` | — | KMDF 1.31, SYSTEM & Admin |
| `EpiSensors.dll` | `ROOT\EPISENSORS` | UMDF 2.31 `SensorsCx0102` | Runs as `LocalService` |
| `EpiHaptics.sys` | `ROOT\EPIHAPTICS` / `\\.\EpiHaptics` | — | CTL base `0x8E63`, functions `0x800..0x805` |
| `EpiPort.sys` | `ROOT\EPIPORT` / `\\.\EpiPort` | — | CTL base `0x8E64`, functions `0x800..0x807` |
