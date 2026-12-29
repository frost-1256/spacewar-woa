# Tier 1 & Tier 4 Technical Specification: USB-C Analog Headset, Windows Battery Miniclass (`EpiBatt`), and Windows Thermal Framework (`EpiThermal`)

**Target Platform:** Nothing Phone (1) (`spacewar` / Qualcomm SM7325 / Snapdragon 778G+) running Windows 11 ARM64  
**Scope:** Strictly read-only, implementation-ready engineering specification for the three remaining Tier 1 & Tier 4 open-source driver milestones:
- **Part A:** USB-C Analog Audio Headset (`FSA4480` I²C switch + `WCD9385` RX SoundWire + Bolero RX Macro + `MBHC` Jack Detect + `PortCls` dynamic endpoint switching) — extends `spacewar-audio` (`EpiAudio.sys`).
- **Part B:** Windows Battery Miniclass (`EpiBatt.sys` via `BattC`) replacing `qcbattminiclass7325.sys` on `ACPI\QCOM0A2A` (`\_SB.PMBM`) — consumes our live-proven `EpiPmicGlink.sys` (`spacewar-port`) with zero duplicate GLINK channels.
- **Part C:** Windows Thermal Framework (`TSENS` v2.6 + `LMh`/EPSS + ACPI Thermal Zones `TZ0`–`TZ99` + `EpiThermal.sys`) — extends `spacewar-port`'s live-proven 27-channel TSENS reader to provide native Windows passive/critical thermal protection without stock Qualcomm thermal drivers.

**Evidence Tag Legend:**
- `[VERIFIED LOCAL]` — Directly extracted from workspace sources (`spacewar.dts`, `DSDT.dsl`, `mixer_paths_yupikqrd.xml`, `qcpep.wd7325.inf.txt`, `qcbattminiclass7325.sys` disassembly, `spacewar-audio`, `spacewar-port`, `spacewar-qup`).
- `[LIVE-PROVEN]` — Confirmed on Nothing Phone (1) silicon in documented prior test runs cited in workspace specs.
- `[MAINLINE / WDK]` — Verified from Linux mainline (`fsa4480.c`, `wcd938x.c`, `wcd-mbhc-v2.c`, `lpass-rx-macro.c`, `qcom_battmgr.c`, `tsens.c`, `lmh.c`, `sc7280.dtsi`) and Windows WDK (`portcls.h`, `ksmedia.h`, `batclass.h`, `poclass.h`, `wdm.h`).
- `[INFERRED]` — Engineering conclusion derived from verified facts.
- `[UNVERIFIED ON LIVE HW]` — Must be validated on live Spacewar hardware during Stage 0/1 bring-up.

---

## Executive Corrections to Initial Assumptions (Verified Against Local Artifacts)

Before implementation begins, five concrete hardware/ACPI discrepancies caught during local artifact inspection must be locked in:

| Area | Initial Assumption | Verified Spacewar Reality | Primary Source |
|---|---|---|---|
| **Part A: RX AFE Port** | `RX_CDC_DMA_RX_0` = `0xB020`? | **`0xB030`** (`45104` decimal). Headset mic `TX_CDC_DMA_TX_4` = **`0xB039`** (`45113`). | `[VERIFIED LOCAL]` `spacewar.dts:23248`, `WCD938X_MIC_SPEC.md` §9 |
| **Part A: FSA4480 Regs** | `0x12` Reset, `0x1E` Current Source? | **`0x12` = Function Enable**, **`0x1E` = I²C Software Reset (`BIT(0)`)**, **`0x1F` = Current Source Setting (`[3:0]`, default `0x07` = 700 µA)**. | `[MAINLINE / WDK]` ON Semi FSA4480 datasheet & Linux `fsa4480.c` |
| **Part A: Headphone Rail** | Assumed powered like mic rails | **PM7325 L17 (`cdc-vdd-buck`, 1.8 V, SID 1 page `0xD100`) was LIVE-MEASURED OFF under Windows** (L18 is ON at 1800 mV). HPHL/HPHR will stay dead until L17 is enabled. | `[LIVE-PROVEN]` `WCD938X_MIC_SPEC.md` §11 item 1 |
| **Part B: Battery HID** | `ACPI\QCOM0A98` / `BAT0`? | **`ACPI\QCOM0A98` (`\_SB.MPCS`) is a Camera CSIPHY device** (`0x0ACE0000`). There is **no `BAT0`/`PNP0C0A`** in DSDT. The real battery miniclass node is **`\_SB.PMBM` (`ACPI\QCOM0A2A`)** depending on `\_SB.PMGK` (`ACPI\QCOM0A8E`). | `[VERIFIED LOCAL]` `DSDT.dsl:691-712, 18658`, `qcbattminiclass7325.inf.txt:39` |
| **Part C: LMh Bases** | `0x18323000` / `0x18325000`? | SM7325 (Kodiak/SC7280 family) replaces legacy OSM (`0x1832xxxx`) with **EPSS** (`0x18591000`, `0x18592000`, `0x18593000` for CPU domains 0/1/2; `0x18590000` L3) plus TZ/AOP-managed **`qcom,limits-dcvs`** hardware isense limits and MX/CX RDPM policy engines (`0x00637000`/`0x00635000`). | `[VERIFIED LOCAL]` `spacewar.dts:847, 1299, 1320, 2081`, `qcpep.wd7325.inf` `MLRS`; `[MAINLINE / WDK]` `sc7280.dtsi` |

---

# Part A — USB-C Analog Audio Headset (`FSA4480` + `WCD9385` RX + `MBHC` Jack Detect)

## A.1 Spacewar Hardware Wiring & Power Topology

Nothing Phone (1) has **no 3.5 mm jack** (`[VERIFIED LOCAL]` `spacewar.dts:23249-23273`, `report_audio.md` §3.5). Analog headset support is implemented via passive USB Type-C Audio Adapter Accessory Mode (USB Type-C Spec Appendix A), multiplexing USB-C `D+/D-` and `SBU1/SBU2` through an **ON Semiconductor FSA4480** switch into the **Qualcomm WCD9385** split SoundWire codec.

```text
USB-C Receptacle
  ├─ CC1/CC2 ──────────► PM8350B Type-C PD PHY ──► ADSP charger_pd ──► PMIC_RTR_ADSP_APPS
  │                                                                      ├─ UCSI (0x800B): PartnerType=6 (Audio Acc)
  │                                                                      └─ USBC_PAN (0x800C): VCCS (CC1/CC2 orientation)
  ├─ D+/D- & SBU1/SBU2 ─► FSA4480 (I2C 0x42 on QUP0 SE1 0x00984000, GPIO4/5)
  │                        ├─ USB Mode:    D+/D- -> SoC USB2 PHY (DN/DP), SBU -> High-Z / DP AUX
  │                        └─ Audio Mode:  D- -> HPH_L, D+ -> HPH_R, SBU1/2 <-> MIC / AGND+SENSE (CTIA or OMTP)
  └─ Analog Audio Bus ──► WCD9385 Codec (GPIO83 active-LOW reset; EFUSE 0x34B0=0x0A)
                           ├─ RX Slave (0x0D_01170224) ◄── SWR RX Master 0x03210000 (LPI GPIO3/4/5)
                           │                                ◄── Bolero RX Macro 0x03200000
                           │                                ◄── Q6AFE RX_CDC_DMA_RX_0 (0xB030)
                           ├─ TX Slave (0x0D_01170223) ──► SWR TX Master 0x03230000 (LPI GPIO0/1/2/14)
                           │   (ALL codec reg R/W +         ──► Bolero TX Macro 0x03220000 (DEC0)
                           │    AMIC2 headset mic + MBHC)   ──► Q6AFE TX_CDC_DMA_TX_4 (0xB039)
                           └─ Power Rails:
                               ├─ PM7325 L18 (1.8 V, SID1 0xD200) — cdc-vdd-rxtx/vddpx [LIVE-PROVEN ON]
                               ├─ PM8350C BOB (3.296 V)           — cdc-vdd-mic-bias   [LIVE-PROVEN ON]
                               └─ PM7325 L17 (1.8 V, SID1 0xD100) — cdc-vdd-buck 600mA [LIVE-PROVEN OFF!]
```

### Verified Spacewar Bus & Pin Assignments

| Subsystem | Hardware Block | Exact Spacewar Parameters | Status |
|---|---|---|---|
| **FSA4480 I²C** | QUP0 SE1 (`0.1`) `0x00984000`, TLMM GPIO4/5, 7-bit addr **`0x42`** | Device ID `0x00` = **`0xF1`** (`[LIVE-PROVEN]` via `EpiI2c v1.0.0.4` & `EpiI2cSpb v1.0.0.1` GSI 634, bus slot `0`, 400 kHz, `qcom,shared` with ADSP; serialized via `\Device\EpiQupBusLock_v1`). | `[LIVE-PROVEN]` (`spacewar-qup/README.md`, `spacewar.dts:19509-19531`) |
| **Bolero RX Macro** | `rx-macro@3200000` | MMIO **`0x03200000`** (size `0x1000`), `qcom,rx_mclk_mode_muxsel = 0x033240D8`. Clocks: `RX_CORE_MCLK` **`0x30E`** (`22,579,200 Hz` = `0x1588800`), `RX_CORE_NPL_MCLK` **`0x30F`** (`22,579,200 Hz`). | `[VERIFIED LOCAL]` (`spacewar.dts:22996-23007, 26100-26115`) |
| **SWR RX Master** | `rx_swr_master` (`swr_master_id = 2`) | MMIO **`0x03210000`** (size `0x2000`), HCTL clock-gate **`0x032A90A0`**, IRQ SPI `0x9B` (GSI 187), 6 ports, 2 slaves (`wcd938x-rx-slave` `0x0D_01170224` + `swr_haptics` `0x01_F0170220`). | `[VERIFIED LOCAL]` (`spacewar.dts:23009-23045`) |
| **LPI RX SWR Pins** | LPI TLMM `0x033C0000 + 0x1000*n`, Slew `0x0355A000` | **LPI GPIO3** (`0x033C3000`, `rx_swr_clk`, func1, 2 mA, no pull -> active `0x004`, sleep `0x005`), **LPI GPIO4** (`0x033C4000`, `rx_swr_data0`, func1, 2 mA, bus-hold -> active `0x006`, sleep `0x005`), **LPI GPIO5** (`0x033C5000`, `rx_swr_data1`, func1, 2 mA, bus-hold -> active `0x006`, sleep `0x005`). Slew bits for RX pins in `0x0355A000`: `[UNVERIFIED ON LIVE HW]` (check bits `[13:8]` via `qcaucd7325` or read-modify-write preserve TX bits `[7:0]=0x55`). | `[VERIFIED LOCAL]` (`spacewar.dts:22634-22728`) |
| **WCD9385 Reset** | Main TLMM **GPIO83** (`0x0F153000` / `+4`) | Active-LOW (`0x3C0`, output-HIGH = running). Shared by RX & TX halves; already owned by `EpiAudio.sys`. | `[LIVE-PROVEN]` (`epi_wcd938x.hxx:26-29`) |
| **Headphone AFE** | `RX_CDC_DMA_RX_0` | AFE Port **`0xB030`**, 48 kHz (or 44.1 kHz), `S16_LE` (or `S24_LE`), 2 channels, `ActiveChannelsMask = 0x0003` (INT0 + INT1). | `[VERIFIED LOCAL]` (`mixer_paths_yupikqrd.xml:2170-2190`, `spacewar.dts:23248`) |
| **Headset Mic AFE** | `TX_CDC_DMA_TX_4` (or `TX_CDC_DMA_TX_3`) | Stock path (`amic2`): AMIC2 -> ADC2 (`0x3127` bit 7 = `0` -> `INP2`), BIAS2 `0x3023` = **2.70 V** (`(2700-1000)/50 = 0x22`), DP1 ch2 (`SWRM_TX1_CH2`) -> `SWR_MIC1` -> **DEC0** -> `TX_CDC_DMA_TX_4` (**`0xB039`**, mask `0x0001`). Note: `EpiAudio` can alternatively route `SWR_MIC1` -> DEC1 on existing `TX_CDC_DMA_TX_3` (`0xB037`, mask `0x0002`) if reusing `LpassTx` without adding DEC0! | `[VERIFIED LOCAL]` (`mixer_paths_yupikqrd.xml:2040-2052, 2204-2207`, `spacewar.dts:23161`) |

> **CRITICAL BLOCKER — PM7325 L17 (`cdc-vdd-buck`, 1.8 V / 600 mA):**  
> `WCD938X_MIC_SPEC.md` §11 proved on live silicon that **PM7325 L18 is ON (`1800 mV`, `EN_CTL = 0x80`)**, while **PM7325 L17 (`SID 1`, SPMI page `0xD100`, `init-voltage = 1.7 V`, codec requests `1.8 V`) is OFF**. In WCD9385, `IN1_HPHL` and `IN2_HPHR` depend directly on the internal buck powered by `cdc-vdd-buck` (L17).  
> **Forbidden approaches:** Do NOT write `EN_CTL` over SPMI (`0x85B52410` is forbidden), and do NOT issue raw boot-phase RPMh votes outside PEP (causes `SOC_CRITICAL_DEVICE_REMOVED`).  
> **Safe resolution paths `[UNVERIFIED ON LIVE HW]`:**
> 1. **Preferred:** Vote `LDO17_B` (`1,800,000 µV`, enable=1, mode=7) via a dedicated PEP-managed companion device (or `EpiAudio`'s `ACPI\AKAT0002` D0/D3 power resource entry in `PEP0\Device Parameters\Resources`, matching `qcpep7325.sys`'s `PPP_RESOURCE_ID_LDO17_B` table entry already confirmed present in `qcpep7325.sys`!).
> 2. **Alternative (if replacing `qcpep` later):** Dedicated post-boot RPMh TCS vote for `ldo17` (`cmd-db` resource `"ldob17"`) held only while the headset stream is active and released on stop/D3.
> 3. **Coexistence Note (`swr_haptics`):** `spacewar.dts:23025` lists `pm8350b-swr-haptics` on RX SWR port 6 (`ch 0x21`). Because `spacewar-haptics` (`EpiHaptics.sys`) drives PM8350B haptics directly via SPMI (`hv-haptics`, `spacewar-haptics/README.md`) rather than SoundWire, bringing up `0x03210000` will not disrupt `EpiHaptics`. Leave RX SWR port 6 untouched (`mask = 0`) `[UNVERIFIED ON LIVE HW]`.

---

## A.2 Type-C Analog Audio Accessory Detection (via `EpiPmicGlink` / `EpiPort`)

Unlike 3.5 mm jacks, USB-C analog adapters have **no dedicated GPIO jack-insert interrupt** into WCD9385 until FSA4480 closes the audio switches (`[VERIFIED LOCAL]` `WCD938X_MIC_SPEC.md` §9). Detection happens in two chained stages:

### Stage 1: Type-C CC Audio Accessory Notification (PMIC GLINK -> `EpiPmicGlink`)
When a passive USB-C-to-3.5mm analog dongle is plugged in, it pulls **both CC1 and CC2** down with `Ra` (~800–1200 Ω). PM8350B's Type-C state machine detects Audio Adapter Accessory Mode and notifies ADSP `charger_pd`, which emits **two** events over our already-running `EpiPmicGlink` channel (`PMIC_RTR_ADSP_APPS`):

1. **UCSI Notification (`owner = 0x800B`, `op = 0x13`):**
   - `EpiPort` / `EpiPmicGlink` runs `UCSI GET_CONNECTOR_STATUS` (`CONTROL = 0x00010012`, already implemented in `spacewar-port/src/core/ucsi.hxx:43,96`).
   - In `MESSAGE_IN[0..3]` (`word = Le32(msg)`):
     - `Connected` = `(word >> 19) & 1` == `1`
     - `PartnerType` = `(word >> 29) & 7` == **`6` (`UCSI_CONSTAT_PARTNER_TYPE_AUDIO_ACC`)**! (`ucsi.hxx:92` already parses this field, currently mapping `5|6 -> Partner::Other`).
   - On unplug: `Connected == 0` (or `PartnerType != 6`).
   - Also note: `EpiPort`'s `role auto` (`EPIPORT_SPEC.md` §6) already sends `URS_HARDWARE_EVENT = 1` (detach / USB role = `none`) when `PartnerType == 6`, ensuring the Synopsys USB controller stops driving `D+/D-` while FSA4480 switches them to analog audio!
2. **USBC_PAN Pin Assignment Notification (`owner = 0x800C`, `op = 0x16`) `[UNVERIFIED ON LIVE HW]`:**
   - Already received by `EpiPmicGlink` (`pmic_driver.cxx:466-477`) whenever `PlatformConfig\UsbcPinAssignmentNotifyEn = 1` (enabled in `EpiPmicGlink.inf:46`).
   - `DSDT.dsl:849-856` proves the 16-byte payload layout:
     - `byte[0]` = `VPRT` (port `0`)
     - `byte[1]` = `VCCS` (**CC orientation**: `0` = CC1 / Normal, `1` = CC2 / Flipped, `2` = None)
     - `byte[2]` = `VMUX` (mux state)
     - `byte[3]` = HPD/DP flags
   - **Important `[UNVERIFIED ON LIVE HW]`:** Passive analog audio adapters pull *both* CC1 and CC2 to `Ra`, so `VCCS` may report `0` or `2` (or may not fire `0x800C` at all for analog audio, since passive analog adapters are orientation-agnostic on D+/D- while SBU1/SBU2 polarity is resolved by WCD9385 MBHC CTIA/OMTP swap!). Therefore, **UCSI `PartnerType == 6` (with `EPIPMIC_USB_ADAPTER_TYPE` / `op 0x32` cross-check) MUST be the primary trigger**, not `0x800C` alone.

### Kernel Notification Bridge (`EpiPmicGlink` / `EpiPort` -> `EpiAudio`)
Extend `epipmic_ioctl.h` (ABI v2, backward-compatible) with an asynchronous or inverted-call notification IOCTL on `EPIPMIC_INTERFACE_GUID` (`{5B0E0C8E-6D43-4C0B-9E0F-3A2D7C51E4B6}`):
- `IOCTL_EPIPMIC_GET_USBC_AUDIO_STATE`: returns `{ ULONG Generation; UCHAR AudioAccessoryPresent; UCHAR Orientation; UCHAR Reserved[2]; }` (derived from UCSI `PartnerType == 6` + `0x800C` orientation, updated whenever `0x800B op 0x13` arrives).
- `IOCTL_EPIPMIC_WAIT_USBC_EVENT` (inverted call / pending IRP completed on UCSI/PAN change, cancellable via WDF queue): lets `EpiAudio.sys` react in `< 10 ms` without polling UCSI on its own (zero conflict with `EpiPort`!).
- **Cold-start caveat (`EPIPORT_SPEC.md` §5):** If the analog dongle is plugged in *before* Windows boots, UCSI may report empty until replugged `[UNVERIFIED ON LIVE HW]` — check whether `EPIPMIC_USB` property `op 0x32` (specifically `USB_TYPEC_MODE`, property index `6` or `13` in `qti_battery_charger`) reports `POWER_SUPPLY_TYPEC_SINK_AUDIO_ADAPTER` (`1`) even across cold boot!

---

## A.3 `FSA4480` Exact Register Map & Switching Sequences (`0x42` on QUP0 SE1)

Verified against ON Semiconductor FSA4480 datasheet, Linux mainline `drivers/usb/typec/mux/fsa4480.c`, Qualcomm `fsa4480-i2c.c`, and live Spacewar I²C probe (`0x00 -> 0xF1`).

### Complete Register Map (`7-bit I²C addr = 0x42`, 8-bit register address, 8-bit data)

| Reg | Name | Access | Reset | Bitfield Definitions |
|---:|---|:---:|---:|---|
| **`0x00`** | `DEVICE_ID` | R | **`0xF1`** *(Spacewar silicon)* / `0x09` *(rev A)* | `[7:6]` Vendor ID, `[5:3]` Version ID, `[2:0]` Revision ID. **Spacewar live-verified = `0xF1`** (`[LIVE-PROVEN]` via `EpiI2c` & `EpiI2cSpb`). |
| **`0x01`** | `OVP_INT_FLAG` | R/C | `0x00` | Over-voltage protection interrupt flags (D+/D-/SBU/VBUS OVP). |
| **`0x02`** | `OVP_INT_MASK` | R/W | `0x00` | OVP interrupt mask. |
| **`0x03`** | `OVP_STATUS` | R | `0x00` | Live OVP fault status. |
| **`0x04`** | `SWITCH_SETTINGS` *(Enable)* | R/W | **`0x98`** | `BIT(7)` `DEVICE_EN` (1=active, 0=shutdown)<br>`BIT(6)` `SBU1_H_EN` (SBU1 to AUX/SBU1_H)<br>`BIT(5)` `SBU2_H_EN` (SBU2 to AUX/SBU2_H)<br>`BIT(4)` `DN_L_EN` (DN_L switch enable)<br>`BIT(3)` `DP_R_EN` (DP_R switch enable)<br>`BIT(2)` `SENSE_EN` (SENSE to GSBUx)<br>`BIT(1)` `MIC_EN` (MIC to SBUx)<br>`BIT(0)` `AGND_EN` (AGND to SBUx) |
| **`0x05`** | `SWITCH_CONTROL` *(Select)* | R/W | **`0x18`** | `BIT(7)` Reserved (0)<br>`BIT(6)` `SBU1_H_SEL` (0=SBU1, 1=SBU2)<br>`BIT(5)` `SBU2_H_SEL` (0=SBU2, 1=SBU1)<br>`BIT(4)` `DN_L_SEL` (**0=Audio L**, **1=USB DN**)<br>`BIT(3)` `DP_R_SEL` (**0=Audio R**, **1=USB DP**)<br>`BIT(2)` `SENSE_SEL` (0=GSBU1, 1=GSBU2)<br>`BIT(1)` `MIC_SEL` (**0=SBU2**, **1=SBU1**)<br>`BIT(0)` `AGND_SEL` (**0=SBU1**, **1=SBU2**) |
| **`0x06`** | `SWITCH_STATUS0` | R | `0x05` | `[5:4]` DP_R status (`00`=open, `01`=DP, `10`=R), `[3:2]` DN_L status (`00`=open, `01`=DN, `10`=L), `[1:0]` SENSE status (`00`=open, `01`=GSBU1, `10`=GSBU2). |
| **`0x07`** | `SWITCH_STATUS1` | R | `0x00` | `[5:3]` SBU2 switch status (`000`=open, `001`=MIC, `010`=AGND, `011`=SBU2_H), `[2:0]` SBU1 switch status (`000`=open, `001`=MIC, `010`=AGND, `011`=SBU1_H). |
| **`0x08`–`0x0C`** | `SLOW_L/R/MIC/SENSE/GND` | R/W | `0x00` | Slow turn-on ramp times (`100 µs` steps) for pop/click suppression (`0x08` L, `0x09` R, `0x0A` MIC, `0x0B` SENSE, `0x0C` AGND). |
| **`0x12`** | `FUNCTION_ENABLE` | R/W | `0x08` | `BIT(0)` Auto audio-jack detection / polarity detect enable, `BIT(1)` Manual control enable, `BIT(2)` CC_IN unplug detection, `BIT(3)` Slow turn-on enable. Keep `0x08` (or `0x00`) in manual host-controlled mode so FSA4480 never fights WCD9385 MBHC! |
| **`0x17`** | `JACK_STATUS` | R | `0x00` | Hardware auto-detect result (only valid if `0x12 BIT(0)` auto-detect is triggered: `BIT(0)` no audio, `BIT(1)` 3-pole, `BIT(2)` 4-pole CTIA, `BIT(3)` 4-pole OMTP). |
| **`0x1E`** | `RESET` | W/C | `0x00` | Write **`0x01`** to trigger full I²C soft reset (returns all registers to defaults: `0x04=0x98`, `0x05=0x18`). |
| **`0x1F`** | `CURRENT_SOURCE` | W | `0x07` | `[3:0]` Detection current source (`0x01`=100 µA, **`0x07`=700 µA default**, `0x0F`=1500 µA). |

### Exact Switching Truth Table (Break-Before-Make Mandatory!)

**Rule:** Always write **`0x04 = 0x80`** (Device Enabled, ALL switches High-Z) BEFORE changing `0x05`, wait `≥ 1 ms` (`usleep_range(1000, 1005)` in Qualcomm `fsa4480-i2c.c`), then write `0x05`, then write the new `0x04` enable mask. This prevents shorting USB D+/D- to WCD9385 HPHL/HPHR or causing loud speaker/earphone pops.

| Target Mode | Step 1 (`0x04` Open) | Step 2 (`0x05` Select) | Step 3 (`0x04` Close) | Verify (`0x06`, `0x07`) | Signal Routing |
|---|---|---|---|---|---|
| **USB 2.0 Default** (Detached / USB) | `0x80` | **`0x18`** | **`0x98`** | `0x06=0x14` (`DP=01, DN=01`), `0x07=0x00` | `DP_R↔DP`, `DN_L↔DN`, `SBU1/2=Open` |
| **Analog Headset — CTIA / Normal** | `0x80` | **`0x00`** | **`0x9F`** | `0x06=0x29` (`R=10, L=10, SENSE=01`), `0x07=0x0A` (`SBU2=MIC, SBU1=AGND`) | `D-↔L`, `D+↔R`, `SBU2↔MIC`, `SBU1↔AGND`, `GSBU1↔SENSE` |
| **Analog Headset — OMTP / Swapped** (or flipped TRRS/adapter) | `0x80` | **`0x07`** | **`0x9F`** | `0x06=0x2A` (`R=10, L=10, SENSE=10`), `0x07=0x11` (`SBU2=AGND, SBU1=MIC`) | `D-↔L`, `D+↔R`, `SBU1↔MIC`, `SBU2↔AGND`, `GSBU2↔SENSE` |
| **MIC/GND Toggle (MBHC Swap)** | `0x80` | `cur_05 ^ 0x07` | **`0x9F`** | Swaps `SBU1`/`SBU2` between `MIC` and `AGND+SENSE` | Used when WCD9385 MBHC detects OMTP or flipped SBU polarity! |
| **DP Alt-Mode + USB2 (CC1 / CC2)** | `0x80` | `0x18` (CC1) / `0x78` (CC2) | **`0xF8`** | `SBU1/2 -> AUX` | Preserved for future DP Alt-Mode (`fsa4480.c`) |

**I²C Transport in `EpiAudio.sys`:**
Use `EpiAudio`'s existing `\Device\EpiI2c` client (`spacewar-audio/src/epii2c_client.hxx` + `epii2c_ioctl.h`) targeting **`bus_id = 0`** (`QUP0 SE1`, `0x00984000`), **`addr7 = 0x42`**, **`speed_khz = 400`**! Do **not** bit-bang GPIO4/5 — `EpiI2c` already shares `BusLock` cleanly with `EpiI2cSpb` (`AW21018` Glyph on the same bus `0.1`).

---

## A.4 `WCD9385` RX SoundWire + Bolero RX Macro + `RX_CDC_DMA_RX_0` Path

### A.4.1 Register Blocks & Clocks

All LPASS register accesses MUST obey the `EpiLpassMmio` safety contract (`WCD938X_MIC_SPEC.md` §4.4): hold ADSP votes **block 3** (`LPASS_HW_MACRO`) and **block 4** (`LPASS_HW_DCODEC`) before mapping or touching any register, and immediately abort on GLINK disconnect.

1. **Q6AFE Hardware Votes & Clocks (Fixed Order):**
   - `EpiAfeVoteHw(3, &hMacro)` and `EpiAfeVoteHw(4, &hDcodec)` (ref-counted inside `AprHub` so speaker/mic/headset share one vote pair).
   - `EpiAfeSetClock(0x30E, 22579200)` (`RX_CORE_MCLK`, 22.5792 MHz — `0x1588800` from `spacewar.dts:26104`).
   - `EpiAfeSetClock(0x30F, 22579200)` (`RX_CORE_NPL_MCLK`, 22.5792 MHz — `spacewar.dts:26113`).
   - *(Note: TX clocks `0x30C`/`0x30D` at `19,200,000 Hz` are ALSO required because **ALL WCD9385 codec registers `0x3000..0x34FF` are accessed over the TX SoundWire master `0x03230000`**! `[VERIFIED LOCAL]` `WCD938X_MIC_SPEC.md` §5.3.)*
   - Configure `qcom,rx_mclk_mode_muxsel` (`0x033240D8` — `[UNVERIFIED ON LIVE HW]` whether APPS can read/write `0x033240D8` under votes 3+4; probe read-only in Stage 0!).

2. **LPI RX Pins (`0x033C0000` + `0x0355A000`):**
   - LPI GPIO3 (`0x033C3000`) = `0x004`, GPIO4 (`0x033C4000`) = `0x006`, GPIO5 (`0x033C5000`) = `0x006`.
   - Slew `0x0355A000`: read-modify-write preserving `[7:0]` (TX slew `0x55`) `[UNVERIFIED ON LIVE HW: exact RX slew bit positions]`.

3. **Bolero RX Macro Clocks (`RX = 0x03200000`, `VA = 0x03370000`):** `[MAINLINE / WDK]` (`lpass-rx-macro.c`, Bolero 2.0):
   - Enable VA frame-sync generator if not already active (`VA+0x000 [01]=01`, `VA+0x004 [03]=03 -> 01`, `VA+0x080 [02]=02`).
   - `RX+0x100` (`CDC_RX_CLK_RST_CTRL_MCLK_CONTROL`): `[01]=01` (MCLK enable; also verify `RX+0x000` `TOP_CFG0` & `RX+0x104` `FS_CNT_CONTROL [01]=01` on Bolero 2.0 `[UNVERIFIED ON LIVE HW: check whether Bolero 2.0 stock `rx_macro_dlkm.ko` uses 0x000/0x004/0x008 or 0x100/0x104/0x108 in Stage 0!]`).
   - `RX+0x108` (`CDC_RX_CLK_RST_CTRL_SWR_CONTROL`): reset pulse `[02]=02`, clock enable `[01]=01`, release reset `[02]=00`.

4. **SoundWire RX Master (`S_RX = 0x03210000`, HCTL `0x032A90A0`):**
   - Reuse existing `SwrMaster<Mmio, Delay>` (`epi_swr.hxx`) instantiated with `base = 0x03210000` and `kSwrFifoCpu1` (`0x31C/0x320/0x328/0x334`, matching stock Android `swr_ctrl_dlkm.ko`).
   - Clear hardware clock gate: `0x032A90A0 &= ~0x2`, wait 500 µs `[UNVERIFIED ON LIVE HW: bit position in 0x032A90A0]`.
   - Start bus (`Start()`), release WCD9385 GPIO83 if not already running, enumerate **`wcd938x-rx-slave`**:
     - `idLow = 0x01170224`, `idHigh = 0x000D` (`[VERIFIED LOCAL]` `spacewar.dts:23037`, `WCD938X_MIC_SPEC.md` §9).
     - Note: `pm8350b-swr-haptics` (`0xF0170220`, `0x0001`) will also appear on the RX bus; ignore its device number and never open port 6.

### A.4.2 RX SoundWire Data Port Mapping (HPHL + HPHR Stereo + Compander)

From `spacewar.dts:23021` (`qcom,swr-port-mapping`) and `spacewar.dts:23143` (`qcom,rx_swr_ch_map`) `[VERIFIED LOCAL]`:

| Master Port | Codec Slave Port | SWR Channel ID | Channel Mask | Signal Function |
|---:|---:|---:|---:|---|
| **1** | **1** (`0x00`) | `0x09` / `0x0A` | `0x01` / `0x02` (`0x03` stereo) | **HPHL (`0x09`) & HPHR (`0x0A`)** primary PDM audio streams |
| **2** | **2** (`0x01`) | `0x0D` | `0x01` | **CLSH (Class-H)** dynamic rail-control sideband |
| **3** | **3** (`0x02`) | `0x0B` / `0x0C` | `0x01` / `0x02` (`0x03` stereo) | **COMP_L (`0x0B`) & COMP_R (`0x0C`)** compander gain words |
| 4 | 4 (`0x03`) | `0x0E` | `0x01` | LO / AUX (unused on Spacewar) |
| 5 | 5 (`0x04`) | `0x0F` / `0x10` | `0x01` / `0x02` | DSD_L / DSD_R (unused) |
| 6 | *(haptics)* | `0x21` | `0x01` | PM8350B SWR Haptics (**DO NOT ENABLE**) |

- **Initial Bring-up Simplification (Stage 1):** Start with **Port 1 (`HPHL+HPHR`, mask `0x03`) + Port 2 (`CLSH`, mask `0x01`)**, leaving `RX_COMP1/2` and Port 3 disabled until stereo audio is confirmed clean, then enable Companders (`Port 3`, `RX_COMP1/2 Switch = 1`, `HPHL/R_COMP Switch = 1`) for stock noise-floor parity (`mixer_paths_yupikqrd.xml:2178-2183`) `[UNVERIFIED ON LIVE HW: exact RX SWR port interval/offset/lane table in `swr_ctrl_dlkm.ko` `.data`]`.

### A.4.3 Bolero RX Macro Digital Path & WCD9385 Analog HPH Sequence

From `mixer_paths_yupikqrd.xml:2170-2190` (`headphones`), `lpass-rx-macro.c`, and `wcd938x.c`:

1. **Bolero RX Macro (`0x03200000`) Digital Path (`[VERIFIED LOCAL]` mixer controls + `[MAINLINE / WDK]` offsets):**
   - Input muxes: `RX_MACRO RX0 MUX = AIF1_PB`, `RX_MACRO RX1 MUX = AIF1_PB`.
   - Interpolators: `RX INT0_1 MIX1 INP0 = RX0`, `RX INT1_1 MIX1 INP0 = RX1`.
   - DEM muxes: `RX INT0 DEM MUX = CLSH_DSM_OUT`, `RX INT1 DEM MUX = CLSH_DSM_OUT`.
   - Path control (`CDC_RX_RX0_RX_PATH_CTL` `+0x400`, `RX1` `+0x480`): 48 kHz sample rate, soft-reset pulse, PGA mute during bring-up, clock enable (`BIT(5)`).
   - Digital volume (`RX_RX0/RX1 Digital Volume`): `84` = `0 dB` (reg `0x00`).
   - Unmute PGA after codec HPHL/HPHR PA ramp completes (~20 ms) to eliminate pops.

2. **WCD9385 Analog HPH Startup (Written via TX SWR Master `0x03230000`) `[MAINLINE / WDK]`:**
   - Prerequisite: **PM7325 L17 = 1.8 V ON**; WCD9385 common init (`Wcd938x::Init()`, adding the 5 headphone-only init registers previously omitted in `WCD938X_MIC_SPEC.md` §5.5: `0x3132`, `0x3140`, `0x3141`, `0x30DD`, `0x30E2` — exact values verified in stock `wcd938x_dlkm.ko` during Stage 0 `[UNVERIFIED ON LIVE HW]`).
   - Enable internal RX buck/flyback supplies (`WCD938X_ANA_RX_SUPPLIES`, `0x3008`): enable VPOS/VNEG Class-H supply state (`wcd_clsh_ctrl_set_state(WCD_CLSH_STATE_HPHL | WCD_CLSH_STATE_HPHR, CLS_H_ULP/LOHIFI)`).
   - Configure pop-suppression ramp generator (`WCD938X_HPH_CNP_WG_CTL`, `0x30CC`) and RDACs (`HPHL_RDAC Switch = 1`, `HPHR_RDAC Switch = 1`).
   - Set analog HPH gain (`WCD938X_HPH_L_EN` `0x30D3` / `WCD938X_HPH_R_EN` `0x30D6`): stock default `16` (`-6 dB` from max; 1.5 dB steps, `20` = 0 dB).
   - Enable HPHL & HPHR PAs (`WCD938X_ANA_HPH`, `0x3009`: `HPHL_EN` + `HPHR_EN` + `REF_EN`), wait `20 ms` for CNP ramp completion.
   - Tear down in strict reverse order: mute RX macro -> disable HPHL/HPHR PAs (`0x3009`) -> wait 20 ms -> disable RDACs & Class-H supplies (`0x3008`) -> disable RX SWR ports -> stop RX SWR master -> stop RX macro clocks -> release votes/L17.

3. **Q6APR Playback Stream (Reusing `AprHub`):**
   - Bump `AprHub::kSessions` from `2` to **`3`** (`epi_apr_hub.hxx:71`): Session 1 = Speaker (`0x1000`), Session 2 = Mic (`0xB037`/`0xB039`), Session 3 = Headphones (`0xB030`) — OR time-share Session 1 between Speaker and Headphones if only one playback endpoint is active, though **3 independent ASM sessions** allows seamless Windows cross-fade/simultaneous endpoint probing without tearing down active streams!
   - AFE config: `EpiAfeConfigCodecDma(0xB030, {48000, 2, 16}, 0x0003)` -> `EpiAfePortStart(0xB030)`.
   - ADM: `ADM_PATH_PLAYBACK (1)`, `Endpoint1 = 0xB030`, `MatrixId = 0 (AUDIO_RX)`, `Topology = NULL_COPP (0x00010312)`.
   - ASM: `OPEN_WRITE_V3` (`0x10DB3`, session 3) -> `MEDIA_FMT_UPDATE_V2` -> `SHARED_MEM_MAP_REGIONS` (same SID `0x1801`, `PA | 1<<32`) -> `RUN_V2` -> `WRITE_V2`.

---

## A.5 `WCD9385` `MBHC` (Impedance, CTIA/OMTP Polarity & Inline Buttons)

Spacewar DTS (`spacewar.dts:23256-23257, 23273`) sets:
- `qcom,msm-mbhc-hphl-swh = <0x00>` (normally-open mechanical switch)
- `qcom,msm-mbhc-gnd-swh = <0x00>`
- `qcom,msm-mbhc-usbc-audio-supported = <0x01>`

Because detection of the USB-C adapter itself is performed by PM8350B/UCSI (not mechanical HPHL switch), WCD9385 MBHC (`wcd-mbhc-v2.c`, registers `0x3014..0x301A`) is triggered **on demand** right after FSA4480 closes in CTIA mode (`0x05=0x00, 0x04=0x9F`):

1. **Headset Type & CTIA/OMTP Polarity Classification (3-pole Headphones vs 4-pole Headset):**
   - Enable `MIC BIAS2` (`0x3023`) at **2.70 V** (`0x22`, `spacewar.dts:23161`) in pull-up / MBHC sense mode.
   - Read **`WCD938X_ANA_MBHC_RESULT_1` / `RESULT_2` / `RESULT_3`** (`0x3017..0x3019`) after settling (`~50 ms`) with `WCD938X_ANA_MBHC_ELECT` (`0x3015`) enabled:
     - **Case 1 (Valid Mic Voltage ~0.5–2.2 V):** 4-pole CTIA headset detected on current polarity -> keep FSA4480 `0x05=0x00`, report **Headphones + Headset Mic** jacks connected!
     - **Case 2 (Mic line shorted to GND < ~0.2 V):** Either 3-pole TRS headphones OR 4-pole OMTP / flipped-SBU headset -> execute **FSA4480 MIC/GND swap (`0x04=0x80`, wait 1 ms, `0x05=0x07`, `0x04=0x9F`)**, re-sample MBHC `RESULT_3` after 50 ms:
       - If valid Mic Voltage now appears -> 4-pole OMTP (or flipped SBU) headset detected! Keep `0x05=0x07`, report **Headphones + Headset Mic** connected!
       - If still shorted to GND -> 3-pole TRS headphone (no mic)! Revert to `0x05=0x00`, disable `MIC BIAS2`, report **Headphones connected, Headset Mic disconnected**!
   - **Bonus — FSA4480 Built-in Auto-Detect (`0x12 BIT(0)` / `0x17`) `[UNVERIFIED ON LIVE HW]`:** FSA4480 itself includes hardware 3-pole / 4-pole CTIA / 4-pole OMTP resistance detection (`0x17 JACK_STATUS`)! Stage 0 can test whether FSA4480's built-in detection works reliably on Spacewar, which would let us determine CTIA vs OMTP *before even powering up WCD9385*!
2. **Impedance Sensing (`ZDET`, `0x3016` `WCD938X_ANA_MBHC_ZDET`):** Optional Stage 2 refinement — measures HPHL/HPHR load impedance (e.g., 16 Ω / 32 Ω / 300 Ω) before unmuting HPH PAs to select optimal Class-H gain/headroom and prevent excessive volume on low-impedance IEMs.
3. **Inline Button Press Detection (Play/Pause, Vol+, Vol-, Voice Assistant) — Stage 2:**
   - WCD9385 MBHC monitors MIC2 voltage dips (`RESULT_3` / `BTN0..BTN4` thresholds: Play/Pause < 70 Ω, Voice ~110–180 Ω, Vol+ ~210–290 Ω, Vol- ~360–680 Ω) via either TX SWR slave alert (`S+0x1090` state=2) or low-rate polling (e.g., 50 ms) while headset is plugged in, injecting HID Consumer Control reports (`USAGE_PLAY_PAUSE`, `USAGE_VOLUME_INCREMENT`, `USAGE_VOLUME_DECREMENT`) via a tiny virtual HID collection or `EpiPort`/companion service `[UNVERIFIED ON LIVE HW]`.

---

## A.6 Windows `PortCls` Dynamic Jack Detection & Auto-Switching Architecture

Currently, `EpiAudio.sys` (`spacewar-audio/src/driver/`) registers 4 subdevices (`kMaxSubdevices = 4`: `Wave`/`Topology` for Speakers, `WaveMic`/`TopologyMic` for internal Mics), both hardcoding `Jack.IsConnected = TRUE` (`topology.cxx:231`).

To make Windows **automatically switch audio from TFA9873 Speakers to USB-C Headphones** (and switch recording to the Headset Mic when a 4-pole headset is plugged in) — and switch back cleanly on unplug:

### Subdevice Topology Expansion (`kMaxSubdevices = 8`)
Add two new PortCls subdevice pairs to `EpiAudio.sys` (with corresponding `EpiAudio.inf` interface registrations `WaveHeadphones`, `TopologyHeadphones`, `WaveHeadsetMic`, `TopologyHeadsetMic`):
1. **`WaveHeadphones` + `TopologyHeadphones`** (`Endpoint::Headphones`):
   - Bridge pin node type: **`KSNODETYPE_HEADPHONES`** (or `KSNODETYPE_HEADSET`).
   - `KSJACK_DESCRIPTION`: `ConnectionType = eConnTypeOtherDigital` (or `eConnType3Point5mm`), `GeoLocation = eGeoLocBottom`, `GenLocation = eGenLocPrimaryBox`, `PortConnection = ePortConnJack`, `ChannelMapping = KSAUDIO_SPEAKER_STEREO`, **`IsConnected = g_HeadphonesConnected`** (initially `FALSE`).
2. **`WaveHeadsetMic` + `TopologyHeadsetMic`** (`Endpoint::HeadsetMic`):
   - Bridge pin node type: **`KSNODETYPE_HEADSET_MICROPHONE`** (or `KSNODETYPE_MICROPHONE`).
   - `KSJACK_DESCRIPTION`: `ChannelMapping = 0`, `GeoLocation = eGeoLocBottom`, `PortConnection = ePortConnJack`, **`IsConnected = g_HeadsetMicConnected`** (initially `FALSE`).

### Required `PortCls` Properties & Events (`topology.cxx`) `[MAINLINE / WDK]`
1. **`KSPROPERTY_JACK_DESCRIPTION` (`KSPROPSETID_Jack`)**: Returns live `IsConnected` (`TRUE`/`FALSE`).
2. **`KSPROPERTY_JACK_DESCRIPTION2` (`KSPROPSETID_Jack`)**: **Mandatory for Windows dynamic jack detection!** Returns `KSJACK_DESCRIPTION2`:
   ```c
   answer->Jack2.DeviceStateInfo = 0;
   answer->Jack2.JackCapabilities = JACKDESC2_PRESENCE_DETECT_CAPABILITY; // 0x00000001
   ```
   Without `JACKDESC2_PRESENCE_DETECT_CAPABILITY`, Windows Audio Endpoint Builder (`AudioEndpointBuilder`) treats the jack as static and ignores unplug/plug transitions!
3. **`KSEVENT_PINCAPS_JACKINFOCHANGE` (`KSEVENTSETID_PinCapsChange`)**:
   - Attach a `PCEVENT_ITEM` array to the topology filter's `PCAUTOMATION_TABLE` (`DEFINE_PCAUTOMATION_TABLE_PROP_EVENT`) with `KSEVENTSETID_PinCapsChange` / `KSEVENT_PINCAPS_JACKINFOCHANGE` (`PCEVENT_ITEM_FLAG_PIN`) and a standard `EventHandler` that adds the event entry via `PPORTTOPOLOGY` (`IPortEvents::AddEventToEventList`).
   - Store `IPortEvents*` obtained via `Port->QueryInterface(IID_IPortEvents, ...)` inside `TopologyMiniport::Init()`.
   - When `FSA4480` + `MBHC` finishes plug/unplug transition, atomically update `IsConnected` and fire:
     ```cpp
     portEvents_->GenerateEventList(
         const_cast<GUID*>(&KSEVENTSETID_PinCapsChange),
         KSEVENT_PINCAPS_JACKINFOCHANGE,
         TRUE,           // PinEvent
         bridgePinId,    // kHeadphonesTopologyPinOut or kHeadsetMicTopologyPinIn
         FALSE,          // NodeEvent
         ULONG(-1));
     ```
   - **Windows OS Behavior:** Upon receiving `KSEVENT_PINCAPS_JACKINFOCHANGE`, Windows re-queries `KSPROPERTY_JACK_DESCRIPTION`, transitions the Headphones endpoint from `DEVICE_STATE_UNPLUGGED` to `DEVICE_STATE_ACTIVE`, and automatically makes it the default playback endpoint (muting/stopping the TFA9873 speaker stream via WASAPI default-device routing, which triggers `EpiAudio`'s existing lazy power-down of TFA9873)! On unplug, `IsConnected` becomes `FALSE`, `GenerateEventList` fires, and Windows seamlessly falls back to `Speakers (TFA9873 Audio)`.

---

# Part B — Windows Battery Miniclass (`EpiBatt.sys` replacing `qcbattminiclass7325.sys`)

## B.1 Local Architecture & DSDT / INF Reality Check

From `DSDT.dsl`, `qcbattminiclass7325.inf.txt`, `report_batt_miniclass.md`, and `spacewar-port/src/pmic/` (`[VERIFIED LOCAL]` & `[LIVE-PROVEN]`):

```text
Windows Power Manager / CompBatt / Shell Battery UI / Win32_Battery
            ▲
            │  battc.sys (Battery Class Driver — GUID_DEVICE_BATTERY {72631E54-...})
            ▼
   EpiBatt.sys  (binds to ACPI\QCOM0A2A  [\_SB.PMBM], replaces qcbattminiclass7325.sys)
     │   ▲  ▲
     │   │  └─ Exposes GUID_THERMAL_COOLING_INTERFACE (PassiveCooling -> 0x80090FC4 charge %)
     │   └──── Exposes {6C7FF145-BE42-4ED4-ADF1-2ECD06EF23B7} (receives 0x800A0FA4 -> BatteryClassStatusNotify)
     │
     │  Synchronous IOCTLs (0x80090FA4..0x80090FC8) to {F4116444-4837-49A5-B2C7-433FE501F2AA}
     ▼
   EpiPmicGlink.sys  (binds to ACPI\QCOM0A8E [\_SB.PMGK], ALREADY LIVE-PROVEN!)
     │  Owns the SINGLE GLINK channel: SMEM / edge="lpass" / name="PMIC_RTR_ADSP_APPS"
     │  Shared cleanly by: EpiBatt, EpiPort, Qcfgbcl, qccamflash, QcPmicApps, qcabd
     ▼
   ADSP charger_pd (owner 0x800A: Windows opcodes 0x00..0x09, 0x20, 0x22 + Android props 0x30..0x35)
     ▼
   PM8350B Charger & Fuel Gauge
```

### Critical Ground-Truth Findings
1. **Exact Hardware ID (`DSDT.dsl:691-712`):**
   - `\_SB.PMBM` has `_HID = "QCOM0A2A"`, `_SUB = "IDP07325"`, `_DEP = { \_SB.PMGK }`, `_STA = 0x0F`, `_CRS = { 0x79, 0x00 }` (empty EndTag — no MMIO/IRQ resources).
   - `EpiBatt.inf` MUST match **`ACPI\VEN_QCOM&DEV_0A2A&SUBSYS_IDP07325`** and **`ACPI\QCOM0A2A`** (class `Battery`, `ClassGuid = {72631e54-78a4-11d0-bcf7-00aa00b7b32a}`, `Security = "D:P(A;;GA;;;AU)"`), matching `qcbattminiclass7325.inf` with a newer `DriverVer` (`12/29/2026,1.0.0.1`) so Windows PnP ranks `EpiBatt.sys` above `qcbattminiclass7325.sys`.
   - `ACPI\QCOM0A98` (`\_SB.MPCS`) is a Camera CSIPHY node (`DSDT.dsl:18658`) — **never bind a battery driver to `QCOM0A98`**.
2. **Zero Duplicate GLINK Channels:**
   - `qcglink7325.sys` rejects a second open of `PMIC_RTR_ADSP_APPS` (`EPIPORT_SPEC.md` §3).
   - Because `EpiPmicGlink.sys` (`spacewar-port/src/pmic/pmic_driver.cxx`) **already replaces `qcpmicglink7325.sys`** on `ACPI\QCOM0A8E`, owns `PMIC_RTR_ADSP_APPS`, and already fixes the inverted charge-rate sign bug (`RatePositiveCharges = 0` -> negates firmware rate so charging is positive per WDK!), `EpiBatt.sys` does **zero GLINK I/O of its own**. It is a pure, ultra-clean KMDF 1.31 + `BattC` miniclass client of `{F4116444-4837-49A5-B2C7-433FE501F2AA}` (and optionally queries `{5B0E0C8E-...}` `IOCTL_EPIPMIC_INFO` / `IOCTL_EPIPMIC_GET` for enhanced diagnostics or fallback sign correction if `qcpmicglink` is still loaded!).
3. **Why `qcbattminiclass7325.sys` Was Fragile (`report_batt_miniclass.md`):**
   - Stock `qcbattminiclass7325.sys` bugchecks (`KeBugCheckEx(0x97, 0, 0, 0, 0)`) if `{F4116444}` arrives twice! `EpiBatt.sys` will handle repeated arrivals/removals/ADSP restarts gracefully via a ref-counted/lock-protected `WDFIOTARGET`.
   - Stock `qcbattminiclass7325.sys` passes negative charging rates straight to Windows if paired with stock `qcpmicglink7325.sys`. `EpiBatt.sys` checks `EPIPMIC_CAP_RATE_FIXED` (via `IOCTL_EPIPMIC_INFO`); if talking to `EpiPmicGlink`, rate sign is already fixed; if talking to legacy `qcpmicglink`, `EpiBatt` applies sign correction itself!

---

## B.2 Exact Windows `BattC` (`batclass.h`) Miniclass Contract

`EpiBatt.sys` links against `$(DDK_LIB_PATH)\battc.lib` and implements KMDF 1.31 + WDM dispatch integration (`WdfDeviceInitAssignWdmIrpPreprocessCallback` for `IRP_MJ_DEVICE_CONTROL` and `IRP_MJ_SYSTEM_CONTROL` to forward directly to `BatteryClassIoctl` and `BatteryClassSystemControl`, OR standard KMDF `EvtIoDeviceControl` -> `BatteryClassIoctl(ClassData, WdfRequestWdmGetIrp(Request))`!).

> **WDK KMDF + `BattC` Best Practice (`[MAINLINE / WDK]`):**  
> `BatteryClassIoctl` and `BatteryClassSystemControl` expect raw WDM IRPs and complete them themselves when handled (returning `STATUS_NOT_SUPPORTED` if the IOCTL is not a battery class IOCTL, in which case the driver handles its own private IOCTLs such as `0x800A0FA4`!). Using `WdfDeviceInitAssignWdmIrpPreprocessCallback` for `IRP_MJ_SYSTEM_CONTROL` (WMI) and forwarding `IRP_MJ_DEVICE_CONTROL` either in preprocess or via `WdfRequestWdmGetIrp` (with `WdfDeviceInitSetIoInCallerContextCallback` or WDM preprocess) avoids KMDF double-completion bugs! Specifically, in `EvtWdmDeviceControlPreprocess`:
> 1. If `(IoControlCode & 0xFFFF0000) == 0x800A0000` (notification from `EpiPmicGlink`), pass down to KMDF queue (`WdfDeviceWdmDispatchPreprocessedIrp`).
> 2. Otherwise call `BatteryClassIoctl(ctx->ClassData, Irp)`. If it returns anything other than `STATUS_NOT_SUPPORTED`, return that status directly (BattC already completed the IRP!). If `STATUS_NOT_SUPPORTED`, dispatch to KMDF (`WdfDeviceWdmDispatchPreprocessedIrp`).

### `BATTERY_MINIPORT_INFO_V1_1` Registration (`BatteryClassInitializeDevice`)

Called once in `EvtDevicePrepareHardware` (or immediately on FDO start — **unlike `qcbattminiclass7325`, do NOT defer `BatteryClassInitializeDevice` until `F4116444` arrives!** Registering with `BattC` immediately guarantees `GUID_DEVICE_BATTERY` exists from boot; `QueryTag` cleanly returns `STATUS_NO_SUCH_DEVICE` until `EpiPmicGlink` arrives and connects, then `BatteryClassStatusNotify` wakes `BattC` immediately when the ADSP comes online!).

```c
BATTERY_MINIPORT_INFO_V1_1 info = {};
info.MajorVersion        = BATTERY_CLASS_MAJOR_VERSION;    // 1
info.MinorVersion        = BATTERY_CLASS_MINOR_VERSION_1;  // 1 (includes Fdo)
info.Context             = ctx;
info.QueryTag            = EpiBattQueryTag;
info.QueryInformation    = EpiBattQueryInformation;
info.SetInformation      = EpiBattSetInformation;
info.QueryStatus         = EpiBattQueryStatus;
info.SetStatusNotify     = EpiBattSetStatusNotify;
info.DisableStatusNotify = EpiBattDisableStatusNotify;
info.Pdo                 = WdfDeviceWdmGetPhysicalDevice(device);
info.DeviceName          = NULL;
info.Fdo                 = WdfDeviceWdmGetDeviceObject(device);
status = BatteryClassInitializeDevice((PBATTERY_MINIPORT_INFO)&info, &ctx->ClassData);
```
Unregister via `BatteryClassUnload(ctx->ClassData)` in `EvtDeviceReleaseHardware` (after closing the `EpiPmicGlink` target and disabling `{6C7FF145}`).

### Callback-by-Callback Contract & `EpiPmicGlink` Mapping

| `BattC` Callback | `EpiPmicGlink` IOCTL (in/out) | Exact Behavior & Edge-Case Rules |
|---|---|---|
| **`QueryTag(Context, BatteryTag)`** | `0x80090FA4` (0 B / 4 B) | If `EpiPmicGlink` target is not open, or IOCTL fails, or returned `tag == 0`: set `*BatteryTag = BATTERY_TAG_INVALID (0)` and return **`STATUS_NO_SUCH_DEVICE`**. Otherwise cache `ctx->Tag = tag`, set `*BatteryTag = tag`, return `STATUS_SUCCESS`. |
| **`QueryStatus(Context, BatteryTag, BatteryStatus)`** | `0x80090FA8` (4 B / 20 B) | Reject with `STATUS_NO_SUCH_DEVICE` if `BatteryTag != ctx->Tag` or `ctx->Tag == 0`. Send `ULONG tag` -> receive 5 DWORDs `{PowerState, Capacity, Voltage, Rate, 2}`. Copy first 4 DWORDs into `BATTERY_STATUS`. **Sanity guards:** clamp `PowerState` to valid `BATTERY_POWER_ON_LINE \| BATTERY_DISCHARGING \| BATTERY_CHARGING \| BATTERY_CRITICAL` bits; if `Voltage == 0` set `BATTERY_UNKNOWN_VOLTAGE (0xFFFFFFFF)`; if `!pmicFixesSign && Rate != BATTERY_UNKNOWN_RATE (0x80000000)` negate `Rate`. |
| **`QueryInformation(Context, BatteryTag, Level, AtRate, Buffer, BufferLength, ReturnedLength)`** | `0x80090FAC` (12 B / 512 B) | Validate `BatteryTag == ctx->Tag`. Send `{tag, (ULONG)Level, (ULONG)AtRate}` -> receive 512 B buffer from `EpiPmicGlink` (`pmic_proto.hxx:FillInfo`). Map by `BATTERY_QUERY_INFORMATION_LEVEL`:<br>• **`BatteryInformation` (0):** `sizeof(BATTERY_INFORMATION)` (40 B): `Capabilities`, `Technology`, `Chemistry[4]`, `DesignedCapacity` (mWh), `FullChargedCapacity` (mWh), `DefaultAlert1`, `DefaultAlert2`, `CriticalBias`, `CycleCount`.<br>• **`BatteryGranularityInformation` (1):** `BATTERY_REPORTING_SCALE` (8 B): `{Granularity, Capacity}`.<br>• **`BatteryTemperature` (2):** `ULONG` (4 B) in **0.1 K** (e.g. 2982 = 25.1 °C). Validate `2331..3731`; return `STATUS_NOT_SUPPORTED` if 0.<br>• **`BatteryEstimatedTime` (3):** `ULONG` (4 B) = `BATTERY_UNKNOWN_TIME (0xFFFFFFFF)` (Windows Power Manager computes remaining time from capacity/rate).<br>• **`BatteryDeviceName` (4):** UTF-16LE null-terminated string (compute exact byte length `(wcslen + 1) * 2`).<br>• **`BatteryManufactureDate` (5):** `BATTERY_MANUFACTURE_DATE` (4 B: `Day`, `Month`, `USHORT Year`).<br>• **`BatteryManufactureName` (6):** UTF-16LE string.<br>• **`BatteryUniqueID` (7):** UTF-16LE string (Manufacturer + Serial).<br>• **`BatterySerialNumber` (8):** UTF-16LE string.<br>Return `STATUS_BUFFER_TOO_SMALL` if `BufferLength < required` (setting `*ReturnedLength = required`). |
| **`SetStatusNotify(Context, BatteryTag, Notify)`** | `0x80090FB4` (16 B / 0 B) | Send `{tag, Notify->PowerState, Notify->LowCapacity, Notify->HighCapacity}` (16 B). Arms ADSP `0x800A op 0x04` threshold notifications (`EpiPmicGlink` automatically re-arms on ADSP restart!). |
| **`DisableStatusNotify(Context)`** | `0x80090FB8` (0 B / 0 B) | Send 0-byte IOCTL -> ADSP `0x800A op 0x05`. |
| **`SetInformation(Context, BatteryTag, Level, Buffer)`** | `0x80090FB0` / `0xFC4` / `0xFBC` | Match verified `qcbattminiclass7325` behavior (`all.s:0x140003508..0x1400037FC`):<br>• **`BatteryCriticalBias` (0):** forward 56 B `{tag, 0, *(ULONG*)Buffer, ...}` to `0x80090FB0` (or accept & cache).<br>• **`BatteryCharge` (1):** send `{100, 0}` (8 B) to `0x80090FC4` (`op 0x06`, resume charging).<br>• **`BatteryDischarge` (2):** send `{0, 0}` (8 B) to `0x80090FC4` (pause charging).<br>• **`BatteryChargingSource` (3):** read `PBATTERY_CHARGING_SOURCE`: if `MaxCurrent == 0xFFFFFFFE` send `0`, else send `1` (4 B) to `0x80090FBC` (`op 0x03`).<br>• Other levels: return `STATUS_NOT_SUPPORTED`. |
| **`QueryWmiDataBlock` / `SystemControl`** | *(BattC)* | Forward `IRP_MJ_SYSTEM_CONTROL` to `BatteryClassSystemControl(ClassData, &WmiLibContext, DeviceObject, Irp, &disposition)` and implement `EpiBattQueryWmiDataBlock` forwarding to `BatteryClassQueryWmiDataBlock` so `Win32_Battery` / `BatteryStatus` / `BatteryStaticData` / `BatteryFullChargedCapacity` / `BatteryCycleCount` WMI classes work natively! |

### Asynchronous Notifications & Thermal Cooling Interface
1. **Reverse Notification Channel (`{6C7FF145-BE42-4ED4-ADF1-2ECD06EF23B7}`):**
   - `EpiBatt.sys` publishes device interface `{6C7FF145-BE42-4ED4-ADF1-2ECD06EF23B7}` (and symlink `\DosDevices\Global\QCBatteryMiniclass`).
   - When `EpiPmicGlink` receives `0x800A op 0x07` (battery status changed) or GLINK reconnects (`OnConnected`), `EpiPmicGlink` sends `IOCTL 0x800A0FA4` (0 in / 0 out) to `{6C7FF145-...}` (`pmic_driver.cxx:429`).
   - `EpiBatt`'s IOCTL handler calls **`BatteryClassStatusNotify(ctx->ClassData)`**!
   - Also call `BatteryClassStatusNotify` immediately when `{F4116444-...}` arrives via `IoRegisterPlugPlayNotification(EventCategoryDeviceInterfaceChange, PNPNOTIFY_DEVICE_INTERFACE_INCLUDE_EXISTING_INTERFACES)` — and on `GUID_DEVICE_INTERFACE_REMOVAL`, close the target cleanly, set `ctx->Tag = 0`, and call `BatteryClassStatusNotify` so Windows sees clean removal rather than stale cached values!
2. **Passive Thermal Cooling Interface (`GUID_THERMAL_COOLING_INTERFACE`):**
   - Verified in `qcbattminiclass7325.sys` (`+0x1BB58..+0x1BC14`): register `THERMAL_COOLING_INTERFACE` (`Size = 0x38`, `Version = THERMAL_COOLING_INTERFACE_VERSION (1)`, `PassiveCooling = EpiBattPassiveCooling`, `ActiveCooling = NULL`) via `WdfDeviceAddQueryInterface`.
   - `EpiBattPassiveCooling(Context, ULONG Percentage)`: clamps `Percentage` to `0..100` and sends `{Percentage, 0}` (8 B) via `IOCTL 0x80090FC4` to `EpiPmicGlink`.
   - **Coexistence with `EpiPort`:** `EpiPort` (`EPIPORT_SPEC.md` §4) already tracks charge-rate changes and respects cooling requests; when `EpiThermal` (Part C) or Windows Thermal Policy throttles battery charging at high skin/battery temperature, `EpiBattPassiveCooling` seamlessly throttles PM8350B charging without fighting `EpiPort`.
3. **Clean Teardown (`QueryRemove`):**
   - On `EvtDeviceQueryRemove` / `EvtDeviceReleaseHardware`, send `IOCTL 0x80090FC8` (`kReleaseClient`, 0 B / 0 B) to `EpiPmicGlink`, disable `{6C7FF145}`, close `WDFIOTARGET`, and call `BatteryClassUnload`.

---

# Part C — Windows Thermal Framework (`TSENS` + `LMh`/EPSS + ACPI Thermal Zones)

## C.1 SM7325 Thermal Hardware Inventory (100% Grounded)

### C.1.1 SoC TSENS v2.6 Controllers (27 Channels — `[LIVE-PROVEN]`)

Already live-verified on Nothing Phone (1) by `spacewar-port/src/core/tsens.hxx` (`EPIPORT_SPEC.md` §7 & §10: all 27 sensors reading `34–43 °C`):

| Controller | SROT Base | TM Base | Upper/Lower IRQ | Critical IRQ | 0°C IRQ | Sensors |
|---|---|---|---|---|---|---|
| **TSENS0** | `0x0C222000` (len `0x1000`) | `0x0C263000` (len `0x1000`) | SPI `0x1FA` (**GSI 538**) | SPI `0x1FC` (**GSI 540**) | PDC `0x14` | **15** (`0..14`: 0=AOSS0, 1..4=CPU0..3 Little, 5..6=CPUSS0..1, 7..14=CPU4..7 Big 2×/core) |
| **TSENS1** | `0x0C223000` (len `0x1000`) | `0x0C265000` (len `0x1000`) | SPI `0x1FB` (**GSI 539**) | SPI `0x1FD` (**GSI 541**) | PDC `0x15` | **12** (`0..11`: 0=AOSS1, 1..2=GPU0..1, 3..4=NSP0..1, 5=Video, 6=DDR, 7..10=Modem0..3, 11=Camera) |

- **Key TSENS v2.6 MMIO Registers (`[LIVE-PROVEN]` + `[MAINLINE / WDK]` `tsens.h`/`tsens2xxx.c`):**
  - `SROT + 0x004` (`CTRL`): `BIT(0)` = controller enabled; `BITS[18:3]` = bitmask of enabled sensors (`0..15`).
  - `TM + 0x0E4` (`TRDY`): `BIT(3)` = first measurement cycle complete.
  - `TM + 0x0A0 + 4*i` (`STATUS_i`): `BIT(21)` = valid; `BITS[11:0]` = signed 12-bit temperature in **0.1 °C** (`deciK = deciC + 2731` for Windows/ACPI!).
  - **Hardware Threshold / Interrupt Registers (`TM` block, `[MAINLINE / WDK]` `tsens.h`, `[UNVERIFIED ON LIVE HW]` write permission from EL1 under Windows):**
    - `TM + 0x004` (`UPPER_LOWER_INTERRUPT_CTRL`): `BIT(0)` enable upper/lower IRQs.
    - `TM + 0x008` (`UPPER_INTERRUPT_STATUS`), `TM + 0x00C` (`UPPER_INTERRUPT_CLEAR`), `TM + 0x010` (`UPPER_INTERRUPT_MASK`).
    - `TM + 0x014` (`LOWER_INTERRUPT_STATUS`), `TM + 0x018` (`LOWER_INTERRUPT_CLEAR`), `TM + 0x01C` (`LOWER_INTERRUPT_MASK`).
    - `TM + 0x020 + 4*i` (`SN_UPPER_LOWER_THRESHOLD_i`): `[11:0]` lower threshold (0.1 °C signed), `[23:12]` upper threshold (0.1 °C signed).
    - `TM + 0x060 + 4*i` (`SN_CRITICAL_THRESHOLD_i`): critical hardware trip (usually locked/pre-configured by TZ/XBL — **NEVER modify critical/watchdog registers**, read-only!).
  - **Safety Invariant:** Because `qcpep7325.sys` (`LPDC` blob!) also claims GSIs `538..541`, **Stage 0/1 `EpiThermal` MUST treat TSENS MMIO as strictly READ-ONLY** (`PAGE_READONLY | PAGE_NOCACHE`, polling every 1000 ms / 200 ms passive) unless `qcpep`'s thermal driver binding is replaced!

### C.1.2 Exact ACPI Thermal Zone & `NSTC` Sensor Mapping (Decoded from `DSDT.dsl` + `qcpep.wd7325.inf`)

Decoding the `AeoB` binary `NSTC` blob in `qcpep.wd7325.inf.txt` reveals the **exact 1:1 mapping** behind every Spacewar DSDT `ThermalZone` (`TZ0`..`TZ99`) — which currently have **ZERO `_TMP` methods** because Windows expects a sensor driver bound to their `_HID` to answer `IOCTL_THERMAL_READ_TEMPERATURE`!

| DSDT Zone | `_HID` / `_UID` | Sensor Type (`NSTC` Decoded) | Physical Channels | DSDT `_PSV` / `_CRT` | DSDT `_TZD` Cooling Targets |
|---|---|---|---|---|---|
| **`TZ0` / `TZ1`** | `QCOM0A58` / `0, 1` | TSENS Aggregated Max (id 27) | TSENS0 `[1..6]` (Silver CPU0–3 + CPUSS) | `TZ1`: `_PSV = 0x0EC4` (**104.85 °C**), `_MTL = 20%` | `\_SB.PEP0` |
| **`TZ2` / `TZ3`** | `QCOM0A59` / `0, 1` | TSENS Aggregated Max (id 28) | TSENS0 `[5..12]` (Gold CPU4–6 + CPUSS) | `TZ3`: `_PSV = 0x0EC4` (**104.85 °C**), `_MTL = 20%` | `\_SB.PEP0` |
| **`TZ4` / `TZ5`** | `QCOM0AD4` / `0, 1` | TSENS Aggregated Max (id 29) | TSENS0 `[5,6,13,14]` (Prime CPU7 + CPUSS) | `TZ5`: `_PSV = 0x0EC4` (**104.85 °C**), `_MTL = 20%` | `\_SB.PEP0` |
| **`TZ6`** | `QCOM0A91` / `0` | TSENS Aggregated Max (id 31) | TSENS1 `[1,2]` (global `16,17`: **GPU0/1**) | `_PSV = 0x0E60` (**94.85 °C**) | `\_SB.GPU0` |
| **`TZ7`** | `QCOM0A51` / `0` | TSENS Single (global 26) | TSENS1 `[11]` (**Camera/ISP**) | *(monitor only, `_TSP=50`)* | *(none)* |
| **`TZ9`** | `QCOM0A4C` / `0` | TSENS Single (global 21) | TSENS1 `[6]` (**DDR**) | *(monitor only, `_TSP=50`)* | *(none)* |
| **`TZ10`** | `QCOM0A92` / `0` | TSENS Aggregated Max (id 33) | TSENS1 `[7..10]` (global `22..25`: **Modem**) | `_PSV = 0x0E60` (**94.85 °C**) | `\_SB.MJCT` |
| **`TZ11`** | `QCOM0ABF` / `0` | TSENS Aggregated Max (id 32) | TSENS1 `[3,4]` (global `18,19`: **NSP/CDSP**) | `_PSV = 0x0EC4` (**104.85 °C**) | `\_SB.CSW0` |
| **`TZ12`** | `QCOM0A4B` / `0` | TSENS Single (global 20) | TSENS1 `[5]` (**Video/Venus**) | *(monitor only, `_TSP=50`)* | *(none)* |
| **`TZ99`** | `QCOM0A5A` / `0` | TSENS Aggregated Max (id 30) | **ALL 27 sensors** (`0..26`) | `_PSV = 0x0EC4` (**104.85 °C**), `_CRT = 0x0F28` (**114.85 °C**) | `CPU0..CPU7`, `PEP0`, `WLTM`, `CSW0`, `GPU0`, `MJCT` |
| **`TZ13`** | `QCOM0A57` / `0` | BCL (Battery Current Limiter) | `_DEP {PEP0, BCL1}` | *(event-driven)* | `WLTM`, `CSW0`, `GPU0`, `MBCL` |
| **`TZ15/16/18`** | `QCOM0AC8/9/B` | PMIC Temp Alarm (PMIC 1/2/4) | `\_SB.PM01` GpioInt `0xC0/0x100/0x180` | `_PSV = 94.85 °C`, `_CRT = 114.85 °C` | `PEP0`, `WLTM`/`MJCT`, `MBS0..2` |
| **`TZ31/32/33`** | `QCOM0A5F/61/63` | PMIC ADC-TM NTC (`SYS_THERM3/5/7`) | `_DEP {PEP0, ADC1}` (`QCOM0A11`) | `TZ32`: `_PSV = 0x0E2E` (**89.85 °C**), `_CRT = 0x0EF6` (**109.85 °C**) | `TZ32`: `CPU4..7`, `GPU0` |
| **`TZ51..TZ59`** | `QCOM04C0..C8` | Modem QMI PA / mmW / Skin | `\_SB.MPA`, `MPA1`, `MBJ0..3`, `MBS0..2` | `_PSV = 94.85 °C`, `_CRT = 119.85 °C` | `MPA*`, `MBJ*`, `MBS*` |

> **CRITICAL SAFETY INSIGHT (`report_thermal.md` §5.4):**  
> Even with `qcpep7325.sys` running, the stock Galaxy A52s DSDT thresholds are **dangerous for Nothing Phone (1) skin & charging safety**:
> - `TZ32` (`SYS_THERM5` skin) has `_PSV = 89.85 °C` (vs Spacewar Linux `quiet-therm-step`: **50 °C Big CPU, 52 °C GPU, 55 °C Silver CPU**)!
> - There is **NO skin-to-charger thermal zone** in DSDT (vs Spacewar Linux `quiet-nt-pps-step`: **36 °C -> 3 A, 40 °C -> 2 A, 43 °C -> 0 A**; battery temperature `batt-therm` via `EpiPmicGlink` is live-available right now!).
> - Therefore, an open-source Windows thermal stack MUST NOT merely mirror A52s DSDT constants — it must implement **Spacewar-calibrated passive skin/battery/SoC limits**!

### C.1.3 SM7325 LMh (Limits Management Hardware) & EPSS Interaction

Unlike SDM845/SM8150 (which exposed standalone OSM LMh DCVS blocks at `0x18323000`/`0x18325000`), SM7325 / SC7280 uses Qualcomm's **EPSS (Execution Path and Speed Scheduler)** + **TZ-configured LMh** architecture (`[VERIFIED LOCAL]` `spacewar.dts:847, 1299, 1320, 2081`, `[MAINLINE / WDK]` `sc7280.dtsi` & `qcom-cpufreq-hw.c`):

| Hardware Block | Physical Base | Size | Role & OS Interaction |
|---|---|---|---|
| **EPSS L3** | `0x18590000` | `0x1000` | L3 frequency domain & LUT (`+0x100` `ftbl-base`, `+0x340` `perf-base`). |
| **EPSS CPU Domain 0 (Silver CPU0–3)** | `0x18591000` | `0x1000` | Hardware DVFS LUT + target perf state + **LMh hardware-throttled frequency readout** (`REG_PERF_STATE` / `REG_DCVS_PERF` / `LMH_INTR`). |
| **EPSS CPU Domain 1 (Gold CPU4–6)** | `0x18592000` | `0x1000` | Same for Gold cluster (3× Cortex-A78). |
| **EPSS CPU Domain 2 (Prime CPU7)** | `0x18593000` | `0x1000` | Same for Prime core (1× Cortex-A78). |
| **LMh / `qcom,limits-dcvs`** | `0x18300000` / `0x18393A84` / `0x183A3A84` *(in DCC list `spacewar.dts:847`)* | — | Hardware temperature + isense (`isens_vref_0p8` / `1p8`) current/thermal limiter. **Initialized and armed by TrustZone (XBL/TZ) at boot!** Operates autonomously in hardware (clipping CPU PLL/voltage within microseconds when silicon hits ~95–105 °C or peak current limits), completely independent of Windows drivers! `[UNVERIFIED ON LIVE HW: EL1 read permissions on 0x18591000..3000 and 0x18300000]` |
| **MX / CX RDPM Policy Engines** | `0x00637000` / `0x00635000` | `0x1000` | Disabled in `spacewar.dts:26018-26036` (`status = "disabled"`), though listed in `qcpep.wd7325.inf` `MLRS`. Do not touch. |

**Key Architectural Implication for LMh on Windows:**
1. **Silicon Last-Line Safety Is Autonomous:** Even without stock Qualcomm thermal drivers, XBL/TZ arms SM7325's hardware LMh/EPSS thermal & isense clippers + TSENS hardware watchdog reset (~115–120 °C) + PMIC hardware over-temp shutdown (145 °C) before Windows boots (`[MAINLINE / WDK]`, `[UNVERIFIED ON LIVE HW]` exact TZ trip points on Spacewar).
2. **What Windows Still Needs (`EpiThermal`):**
   - **OS-visible telemetry & proactive passive throttling** BEFORE silicon hits LMh hard-clipping (~95 °C) or uncomfortable skin temperatures (> 45–50 °C).
   - **EPSS Throttle Awareness (Stage 2):** Reading EPSS `0x18591000`/`2000`/`3000` (strictly read-only probe first!) lets us observe when LMh is actively clipping CPU clocks and report accurate effective frequency/thermal pressure.
   - **Battery & Skin Thermal Protection:** LMh protects the CPU die ONLY — it does **not** throttle battery charging or GPU clocks when the battery (`EpiPmicGlink` `batt-therm`) or chassis (`PMIC ADC` `quiet-therm` / `SYS_THERM`) overheats!

---

## C.2 Windows Thermal Management Framework Architecture (`EpiThermal.sys`)

### How Windows Thermal Zones Actually Work (`[MAINLINE / WDK]`)

Windows supports **two** thermal zone sensor paths (plus optional cooling device interfaces):

1. **ACPI Control Method Thermal Zones (`_TMP`):** `acpi.sys` evaluates `_TMP` (returns 0.1 K), `_PSV`, `_CRT`, `_HOT`, `_TSP`, `_TC1`, `_TC2`, `_TZD`, `_MTL`.
2. **Driver-Backed Thermal Zones (`IOCTL_THERMAL_READ_TEMPERATURE` — Used by Spacewar DSDT!):**
   - Notice every `ThermalZone (TZ*)` in Spacewar's `DSDT.dsl` has a `_HID` (e.g. `QCOM0A58`, `QCOM0A5A`, `QCOM0A91`, `QCOM0A61`) and **NO `_TMP`**!
   - When an ACPI `ThermalZone` object has a `_HID`, Windows PnP enumerates a PDO for that zone (`ACPI\QCOM0A58\0`, etc.), loads the matching **Thermal Zone Function Driver** (stock: `qcpep7325.sys`), and attaches the Windows Thermal Manager (`nt!PopThermal*` via `acpi.sys` / `GUID_DEVICE_THERMAL_ZONE` `{4AFA3D51-74A7-11D0-BE5E-00A0C9062857}`).
   - Windows sends **`IOCTL_THERMAL_READ_TEMPERATURE`** (`0x00294000`, `METHOD_BUFFERED`, out `ULONG` in **0.1 K**) and **`IOCTL_THERMAL_SET_COOLING_POLICY`** / **`IOCTL_THERMAL_READ_POLICY`** (`poclass.h` / `thermalclient.h`) directly to the zone's FDO!
   - **Windows Passive Cooling Loop (Built into `ntoskrnl.exe`!):**
     Whenever a ThermalZone's temperature exceeds `_PSV`, Windows computes the ACPI passive cooling delta (`ΔP = _TC1 * (T_n - T_{n-1}) + _TC2 * (T_n - _PSV)`) every `_TSP` (0.1 s units), clamps at `_MTL` (minimum throttle %, e.g. 20%), and **automatically throttles every device listed in `_TZD`**:
     - For `\_SB.SYSM.CLUS.CPU0..CPU7`: Windows Processor Power Management (`PPM`) automatically caps P-states / idle-injects CPU cores via standard ACPI/CPPC/EPSS!
     - For any other device in `_TZD` (such as `\_SB.PMBM` = `EpiBatt.sys`, `\_SB.GPU0`, `\_SB.WLTM`): Windows queries **`GUID_THERMAL_COOLING_INTERFACE`** (`{ECBE4769-88F0-4E31-B08F-52F5E5B8898C}`) via `IRP_MN_QUERY_INTERFACE` and invokes **`PassiveCooling(Context, Percentage)`** (`0..100%`)!

### Recommended `EpiThermal.sys` Design (Zero DSDT Dependency for Stage 1, Full Native Windows Integration in Stage 2)

Because `qcpep7325.sys` is still required for SoC PEP (`ACPI\QCOM0A17`) power/clock/RPMh management today, we **MUST NOT** break `ACPI\QCOM0A17`! Crucially, `qcpep.wd7325.inf` binds to `ACPI\QCOM0A17` AND separately to each ThermalZone `_HID` (`QCOM0A58`, `QCOM0A59`, `QCOM0AD4`, `QCOM0A91`, `QCOM0ABF`, `QCOM0A92`, `QCOM0A5A`, `QCOM0A4B`, `QCOM0A4C`, `QCOM0A51`, `QCOM0A5F`, `QCOM0A61`, `QCOM0A63`, `QCOM0AC8`, `QCOM0AC9`, `QCOM0ACB`).

That gives us a **100% clean, surgical replacement strategy**:
1. **`EpiThermal.sys` (KMDF 1.31)** binds ONLY to the **TSENS ThermalZone HIDs** (`QCOM0A58`, `QCOM0A59`, `QCOM0AD4`, `QCOM0A91`, `QCOM0ABF`, `QCOM0A92`, `QCOM0A5A`, `QCOM0A4B`, `QCOM0A4C`, `QCOM0A51`) — leaving `ACPI\QCOM0A17` (`PEP0`) completely untouched on `qcpep7325.sys`!
2. Inside `EpiThermal.sys`:
   - A shared singleton `TsensReader` (reusing `spacewar-port/src/core/tsens.hxx` verbatim!) maps TSENS0 (`0x0C222000` / `0x0C263000`) and TSENS1 (`0x0C223000` / `0x0C265000`) **read-only (`PAGE_READONLY | PAGE_NOCACHE`)** once across all bound TZ FDOs.
   - Each bound TZ FDO inspects its own ACPI `_HID` (via `WdfDeviceAllocAndQueryProperty(DevicePropertyHardwareID)`), maps it to the exact decoded `NSTC` sensor group (e.g., `QCOM0A5A` -> max of all 27 sensors, `QCOM0A91` -> max of TSENS1[1..2], `QCOM0A58` -> max of TSENS0[1..6], etc.), and serves **`IOCTL_THERMAL_READ_TEMPERATURE`** (and `IOCTL_THERMAL_READ_POLICY` / `THERMAL_WAIT_READ` if Windows 11 `ThermalZone` class sends wait-read IRPs!).
   - **Wait-Read IRP Support (`IOCTL_THERMAL_WAIT_READ`, `[MAINLINE / WDK]`):** Modern Windows 10/11 `acpi.sys` thermal zones use `THERMAL_WAIT_READ` (`Timeout`, `LowTemperature`, `HighTemperature` in 0.1 K) on `IOCTL_THERMAL_READ_TEMPERATURE` when `InputBufferLength == sizeof(THERMAL_WAIT_READ)`!
     - If `InputBufferLength == 0`: immediately read TSENS, convert `max_deciC + 2731` -> `ULONG`, complete with 4 bytes.
     - If `InputBufferLength == sizeof(THERMAL_WAIT_READ)`: check current temp against `[LowTemperature, HighTemperature]`. If already outside bounds or `Timeout == 0`, complete immediately. Otherwise park the request in a manual cancellable `WDFQUEUE` and poll TSENS on a 500 ms `WDFTIMER` (or complete when `Timeout` expires or temp crosses trip bounds)! This eliminates busy-looping while giving Windows instant trip-point wakeups without fighting `qcpep` over GIC GSIs `538..541`!
3. **Battery & Skin Thermal Governor (Phase 2 — Replacing `qcadc7325` + `TZ31/32/33`):**
   - **Battery Temperature (`batt-therm`)**: Already available TODAY with zero new hardware access via `EpiPmicGlink` (`0x80090FAC` level 2, or `EPIPMIC_BATTERY` property) — live-verified!
   - **PMIC ADC-TM NTC (`quiet-therm` `0x144`, `sdm-skin-therm` `0x146`, `conn-therm` `0x347`)**: Stock `qcadc7325.sys` binds to `ACPI\QCOM0A11` (`\_SB.ADC1`, SPMI SID 0 PMK8350 VADC `0x3100` + BTM `0x3400` in `DSDT.dsl:21445-21455`). Replacing `qcadc7325` requires SPMI VADC7 read transactions (`[UNVERIFIED ON LIVE HW]` SPMI arbiter ownership for `0x3100` — same safe read-only probe methodology used by `spacewar-haptics`!).
   - **Safe Skin/Battery Charging Policy (Matching Spacewar DTS):**
     - `batt_temp >= 43 °C` (or `quiet_therm >= 43 °C`): call `EpiBatt` / `EpiPmicGlink` charge limit -> `0 mA` (pause charging).
     - `batt_temp >= 40 °C`: limit charge current to `2000 mA` (`EPIPMIC_BATT_CHARGE_LIMIT`).
     - `batt_temp >= 36 °C` (during fast PD/PPS > 3 A): limit to `3000 mA`.
     - `SoC max TSENS >= 85 °C`: stop reverse wireless charging (already in `EpiPort`!) and begin proactive CPU/GPU passive cooling.
     - `SoC max TSENS >= 95 °C` (`TZ6` GPU / `TZ99` SoC): strong passive throttling (GPU + Big CPU cluster).
     - `SoC max TSENS >= 110 °C`: Windows critical thermal event (`_CRT` = 114.85 °C in `TZ99`).

---

# Part D — Implementation-Ready Architecture & Staged Bring-Up Roadmaps

## Architectural Synergy Map (Zero Wasted Effort)

| Component | Target Repo / Driver | Shared Proven Infrastructure Reused | DSDT Changes Needed? |
|---|---|---|---|
| **Part A: USB-C Headset** | Extend **`spacewar-audio`** (`EpiAudio.sys` + `EpiAudioProbe.sys`) + tiny event IOCTL in **`spacewar-port`** (`EpiPmicGlink.sys`) | `EpiI2c` (`0.1` `0x42`), `EpiPmicGlink` (UCSI `0x800B` + PAN `0x800C`), `AprHub` (`apr_audio_svc`), `SwrMaster`, `Wcd938x`, `EpiLpassMmio`, `PortCls` WaveRT/Topology | **No** for Stage 0/1 (except optional PEP L17 rail vote if L17 isn't voted via RPMh) |
| **Part B: Battery Miniclass** | New driver **`EpiBatt.sys`** inside **`spacewar-port`** (`src/batt/`) | Consumes **`EpiPmicGlink.sys`** (`{F4116444}`, `{5B0E0C8E}`) directly; zero new GLINK code; reuses `pmic_proto.hxx` & host test framework | **No** (binds directly to existing `ACPI\QCOM0A2A`) |
| **Part C: Thermal Framework** | New driver **`EpiThermal.sys`** inside **`spacewar-port`** (`src/thermal/`) | Reuses **`tsens.hxx`** (27-ch live-proven reader) + **`EpiPmicGlink`** (`batt-therm` + charge-rate cooling) + host fake-MMIO test suite | **No** for Stage 0/1/2A (binds directly to existing `ACPI\QCOM0A4B`..`0AD4`); optional DSDT `_PSV` tuning for `TZ32`/`TZ99` in Stage 2B |

---

## Staged Bring-Up Plan — Part A: USB-C Analog Headset

### Stage 0 — Read-Only Probe & Static Binary Extraction (Zero Audio/Rail Risk)
1. **Static verification from local `stock-rom/vx/lib/modules/` (`rx_macro_dlkm.ko`, `wcd938x_dlkm.ko`, `swr_ctrl_dlkm.ko`, `mbhc_dlkm.ko`):**
   - Extract exact Bolero 2.0 RX macro clock/interpolator/compander register offsets (`0x000` vs `0x100`), the 5 headphone-only WCD9385 init register values (`0x3132`, `0x3140`, `0x3141`, `0x30DD`, `0x30E2`), RX SWR port parameter table (`interval`, `offset1`, `offset2`, `lane` for ports 1, 2, 3), and LPI RX slew bitmask in `0x0355A000`.
2. **`EpiAudioProbe.sys` new read-only commands (`headset-probe`):**
   - Read `FSA4480` regs `0x00..0x1F` via `\Device\EpiI2c` (`bus=0, addr=0x42`, verify `0x00 == 0xF1`, `0x04 == 0x98`, `0x05 == 0x18`).
   - Plug in a passive USB-C analog adapter and verify via `epiport usbc` that UCSI reports `Connected=1, PartnerType=6 (Audio)` (and test cold-boot vs hot-plug, plus `EPIPMIC_USB` properties!).
   - Under ADSP votes `3`+`4` and clocks `0x30E`/`0x30F` (22.5792 MHz): read-only check of `RX_MACRO` (`0x03200000`), LPI GPIO3/4/5 (`0x033C3000..5000`), `0x032A90A0`, `0x033240D8`, and `SWR_RX` (`0x03210000` version `0x01060000`) `[UNVERIFIED ON LIVE HW]`.
   - Confirm L17 (`SID 1`, `0xD100`) enable mechanism (PEP `LDO17_B` companion or RPMh post-boot vote) and verify `EN_CTL bit 7 == 1`, `VSET == 1800 mV` via SPMI read-only IOCTL `0x85B5240C`.

### Stage 1 — Manual Probe Playback + Headset Mic Capture (`EpiAudioProbe.sys`)
1. Implement header-only, host-tested modules in `spacewar-audio/src/`:
   - `epi_fsa4480.hxx`: break-before-make USB ↔ CTIA ↔ OMTP switching + read-back verification (`0x06`/`0x07`) + clean USB restore on error/unload.
   - `epi_lpass_rx.hxx`: journaled LPI RX pins, RX macro clocks, interpolators RX0/RX1 (no compander first, then compander).
   - Extend `epi_wcd938x.hxx`: add HPHL/HPHR Class-H/RDAC/PA bring-up & teardown, `kMicAmic2` (`ADC2 MUX = INP2`, `BIAS2 = 2.70 V`), and `MBHC` CTIA/OMTP detection.
2. Add `EpiAudioProbe` commands: `fsa-audio [ctia|omtp|usb]`, `hph-tone [ms]`, `hph-rec [ms]` (440 Hz stereo sine to `0xB030` + headset mic recording from `AMIC2`).
3. **Exit Gate:** Audible clean 440 Hz stereo tone in left/right earbuds (L-only and R-only channel-separation verified), zero pops on start/stop, clean voice recording on headset mic (both CTIA & OMTP orientation tested), and full USB 2.0 recovery (`0x04=0x98, 0x05=0x18`) after unplug.

### Stage 2 — Production `EpiAudio.sys` Auto-Switching + MBHC Buttons
1. Extend `EpiPmicGlink.sys` with `IOCTL_EPIPMIC_GET_USBC_AUDIO_STATE` + `IOCTL_EPIPMIC_WAIT_USBC_EVENT` (cancellable inverted call).
2. Extend `AprHub` to 3 ASM sessions (`kSessions = 3`); add `HeadphonesHw` + `HeadsetMicHw` + `HeadsetJackWatcher` worker thread inside `AudioCore`.
3. Add `WaveHeadphones` / `TopologyHeadphones` and `WaveHeadsetMic` / `TopologyHeadsetMic` subdevices to `EpiAudio.sys` + `EpiAudio.inf` with `KSPROPERTY_JACK_DESCRIPTION`, `KSPROPERTY_JACK_DESCRIPTION2` (`JACKDESC2_PRESENCE_DETECT_CAPABILITY`), and `KSEVENT_PINCAPS_JACKINFOCHANGE` via `IPortEvents::GenerateEventList`.
4. **Exit Gate:** Plugging in USB-C analog headset auto-switches Windows playback from `Speakers (TFA9873 Audio)` to `Headphones (WCD9385 Audio)` within `< 500 ms`; unplugging auto-switches back to speakers and restores FSA4480 to USB mode; full-duplex Discord/call test + sleep/resume + ADSP SSR recovery pass with zero faults.

---

## Staged Bring-Up Plan — Part B: Windows Battery Miniclass (`EpiBatt.sys`)

### Stage 0 — Host Unit Tests & Contract Verification (Zero Phone Risk)
1. Create `spacewar-port/src/batt/` (`batt_core.hxx`, `batt_driver.cxx`, `EpiBatt.inf`, `version.rc`) following `spacewar-port`'s zero-FP, host-testable pattern.
2. Write comprehensive x64 ASan host tests (`tests/batt_test.cxx`) with fake `BattC` + fake `EpiPmicGlink` verifying:
   - Exact IOCTL sizes (`0x80090FA4..0x80090FC8`), tag=0 -> `STATUS_NO_SUCH_DEVICE`, stale tag rejection.
   - `QueryInformation` for all 9 `BATTERY_QUERY_INFORMATION_LEVEL`s (including exact UTF-16 byte lengths and `STATUS_BUFFER_TOO_SMALL`).
   - Sign-correction logic (no double-negation with `EpiPmicGlink` `EPIPMIC_CAP_RATE_FIXED`, single negation if paired with legacy `qcpmicglink`).
   - Repeated `{F4116444}` arrival/removal without bugchecking (unlike stock `qcbattminiclass7325` `0x97` crash!).
   - `GUID_THERMAL_COOLING_INTERFACE` `PassiveCooling(0..100)` forwarding to `0x80090FC4`.
   - Zero floating-point instruction check (`tests/check_no_fp.py`).

### Stage 1 — Live Replacement on `ACPI\QCOM0A2A` (`\_SB.PMBM`)
1. Build & test-sign `EpiBatt.sys` + `EpiBatt.inf` + `epibatt.cat` (ARM64, KMDF 1.31, `battc.lib`).
2. Install onto `ACPI\QCOM0A2A` (`pnputil /add-driver EpiBatt.inf /install`), replacing `qcbattminiclass7325.sys` while keeping `EpiPmicGlink.sys` on `ACPI\QCOM0A8E`.
3. **Exit Gate:**
   - Device Manager shows `Nothing Phone (1) Battery (EpiBatt)` under Batteries with Status OK (Code 0).
   - Taskbar battery icon shows accurate SoC %, plugged-in/charging vs discharging state, and time estimate.
   - `Get-CimInstance Win32_Battery` and `powercfg /batteryreport` return real DesignCapacity, FullChargeCapacity, CycleCount, Manufacturer, SerialNumber, Voltage, and **positive** ChargeRate while charging / **negative** DischargeRate on battery.
   - Unplugging/replugging USB-C charger updates UI immediately via `0x800A0FA4` -> `BatteryClassStatusNotify`.

### Stage 2 — Stress, Cooling, Sleep & ADSP Restart Hardening
1. Test `EpiPort` charge limit (`80%`, `2000 mA`), bypass (`0%`), wireless charging, and reverse charging alongside `EpiBatt` (verifying `EpiBatt` accurately reflects `Online=1, Charging=0, Rate≈0 mW` during bypass!).
2. Verify `GUID_THERMAL_COOLING_INTERFACE` passive throttle callback + Windows S0ix/D3 sleep/resume + ADSP subsystem restart recovery (`Tag` invalidates -> re-acquires -> `BatteryClassStatusNotify` restores UI without reboot).

---

## Staged Bring-Up Plan — Part C: Windows Thermal Framework (`EpiThermal.sys`)

### Stage 0 — Live Telemetry Baseline & Safety Audit (Read-Only)
1. **Live Baseline Capture (`[UNVERIFIED ON LIVE HW]`):**
   - Inspect live Windows Event Log & `Get-CimInstance MSAcpi_ThermalZoneTemperature -Namespace root/wmi` and `Get-PnpDevice` for `ACPI\QCOM0A4B`..`QCOM0AD4` to confirm which TZ nodes currently report real temperatures from `qcpep7325.sys` vs fail/return static values.
   - Run a strictly **read-only** MMIO probe (extending `EpiQupProbe` or a small `EpiThermalProbe`) against:
     - TSENS0/1 (`0x0C222000`/`0x0C263000`, `0x0C223000`/`0x0C265000` — already `[LIVE-PROVEN]`) + `TM+0x20..0x9C` threshold registers (read-only) to verify TZ-armed critical trips.
     - EPSS CPU domains (`0x18591000`, `0x18592000`, `0x18593000`, `PAGE_READONLY | PAGE_NOCACHE`) to check whether APPS EL1 can read hardware LMh-clipped frequencies without a bus fault `[UNVERIFIED ON LIVE HW]`.
     - PMIC VADC7 (`ACPI\QCOM0A11` / SPMI SID 0 `0x3100`) read-only check to see if `quiet-therm` (`0x144`) is readable from SPMI arbiter `[UNVERIFIED ON LIVE HW]`.

### Stage 1 — `EpiThermal.sys` Replacing Stock TSENS Thermal Zone Bindings
1. Implement `spacewar-port/src/thermal/` (`thermal_core.hxx`, `thermal_driver.cxx`, `EpiThermal.inf`) reusing `tsens.hxx` verbatim:
   - Binds to the 10 TSENS-backed ThermalZone HIDs (`QCOM0A58`, `QCOM0A59`, `QCOM0AD4`, `QCOM0A91`, `QCOM0ABF`, `QCOM0A92`, `QCOM0A5A`, `QCOM0A4B`, `QCOM0A4C`, `QCOM0A51`), leaving `ACPI\QCOM0A17` (`PEP0`) untouched on `qcpep7325.sys`.
   - Serves `IOCTL_THERMAL_READ_TEMPERATURE` (both immediate 0-byte input and `THERMAL_WAIT_READ` trip-wait IRPs, returning `ULONG` in 0.1 K) with strictly read-only TSENS MMIO and 500 ms timer polling.
   - Publishes diagnostic interface `IOCTL_EPITHERMAL_SNAPSHOT` returning all 27 TSENS channels, per-zone max temps, active wait-read thresholds, and (if Stage 0 passed) EPSS LMh throttle telemetry.
2. **Exit Gate:** All 10 TSENS `ThermalZone` devnodes start cleanly with `EpiThermal.sys`, `MSAcpi_ThermalZoneTemperature` / `perfmon` (`\Thermal Zone Information(*)\Temperature`) reports live, accurate 0.1 K temperatures matching `epiport status`, and zero conflict with `qcpep7325.sys` (`ACPI\QCOM0A17`) or GSIs `538..541`.

### Stage 2 — Spacewar-Calibrated Skin/Battery Protection & Passive Throttling
1. **Battery & Skin Thermal Governor:**
   - Integrate `EpiPmicGlink` battery temperature (`batt-therm`) + (once verified in Stage 0) SPMI VADC7 `quiet-therm` (`0x144`) into `EpiThermal.sys` (binding `TZ31/TZ32/TZ33` `QCOM0A5F/61/63` or exposing a dedicated skin thermal policy).
   - Enforce Spacewar's verified charging thermal curve (`36 °C -> 3 A`, `40 °C -> 2 A`, `43 °C -> 0 A` via `EpiBatt` / `EpiPmicGlink` `EPIPMIC_BATT_CHARGE_LIMIT`) so Windows fast-charging never overheats the battery or back glass!
2. **Passive CPU/GPU Throttling Verification:**
   - Tune `TZ32` / `TZ99` passive trip points (via DSDT update or `PEP0.THTZ` / `IOCTL_THERMAL_SET_COOLING_POLICY`) from Galaxy A52s's overly high 90–105 °C down to Spacewar-appropriate skin/SoC targets (e.g. skin 50–55 °C, GPU 90 °C, SoC 95 °C passive / 110 °C critical).
   - Stress-test sustained 8-core CPU + GPU load while charging at 25 W+ USB-PD: verify Windows `PPM` + `EpiBatt` `PassiveCooling` smoothly cap clocks and charge current, keeping skin < 50 °C, battery < 43 °C, and SoC < 95 °C with zero thermal shutdowns or BSODs.
