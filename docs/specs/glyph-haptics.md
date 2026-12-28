English | [日本語](glyph-haptics.ja.md)

# Glyph LEDs (`AW21018`) & Haptics (`PM8350B`) Specification

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`).

Both drivers (`spacewar-glyph` `v1.0.0.3` and `spacewar-haptics` `v1.0.0.3`) are independent open-source Windows kernel drivers based on reverse engineering, requiring zero DSDT edits.

---

# Part A — Glyph LEDs (`spacewar-glyph` / Awinic `AW21018`)

## A.1 Board Wiring & Shared-Bus Safety (**PROVEN**)

| Item | Value | Notes |
|---|---|---|
| Chip / Addr | Awinic **AW21018** @ **`0x20`** | AD0=AD1=GND; broadcast `0x1C` also answers; chip ID **`0x02`** (from `RESET` `0x70`) |
| I2C Bus | `QUP0 SE1` (`0x00984000`) — **GPIO4 (SDA), GPIO5 (SCL)** | Driven as open-drain TLMM (`IO[1]` always `0`, toggle `CTL[9]` only), ≤100 kHz (`tHold=1µs`, `tSetup=4µs`, `tHigh=5µs`) |
| Enable Pin | **GPIO18** (`0x0F112000`) | Active-HIGH push-pull, pull-up, 2 mA; level latched before enabling output. **Also `RTC6226` IRQ in DTS** |
| Co-tenants | `FSA4480` (`0x42`), `RTC6226` (`0x64`), `PM8008` (`0x08/09, 0x0C/0D`) | Shared bus — `EpiGlyph` never addresses them |

- **Fail-closed pin-ownership guard (`tlmm_i2c.hxx`):** Before **every** edge, reads `IO` and `CTL` (`0x3FF` managed bits) back and verifies they still match what `EpiGlyph` programmed. Any mismatch immediately aborts the transfer without touching the pin again (`I2cStatus::PinsLost = -8`). SDA low while sending `1` triggers immediate release (`ArbitrationLost = -9`).
- **Timing budgets:** SCL stretch budget `3,000 µs`, bus silence check `1,000 µs` before up to 9 recovery clocks, frame deadline `100 ms`, start deadline `500 ms`.

## A.2 `AW21018` Register Map (**PROVEN**)

| Addr | Name | Bits / Function | Reset |
|---|---|---|---|
| `0x20` | `GCR` | `[7]` `APSE`, `[6:4]` `CLKFRQ` (`0`=16 MHz), `[2:1]` `PWMRES` (`2`=12-bit / 4 kHz), `[0]` `CHIPEN`. Run value = **`0x85`** | `0x00` |
| `0x21`–`0x44` | `BR00L/H`..`BR17L/H` | 12-bit PWM brightness (`L`: bits 7:0, `H`: bits 11:8) | `0x00` |
| `0x45` | `UPDATE` | Write `0x00` to latch `BR` & `SL` (contiguous with `BR00L`..`BR17H` = 37 B write) | WO |
| `0x46`–`0x57` | `SL00`–`SL17` | Per-channel DC current scaling | `0x00` |
| `0x58` | `GCCR` | Global current control (**retail `0xA0`**; T0 prototype `0x20` too dim) | `0x00` |
| `0x5A`–`0x5D` | `OSDCR` / `OSST0..2` | Open/short detect (unused) | `0x00` |
| `0x5E` | `OTCR` | Over-temp (`[4]` `OTST`, `[3]` `OTPD`, `[2]` `OTDIS`) | `0x00` |
| `0x5F` | `SSCR` | `[7:5]` `DCPWM`, `[4]` `SSE` spread spectrum | `0x00` |
| `0x60` | `UVCR` | `[7:6]` `REXT_ST`, `[5]` `UVST`, `[4]` `PUST`, `[1]` `UVPD`, `[0]` `UVDIS` (`EpiGlyph` writes `0x00` — keeps protections **ON**) | `0x00` |
| `0x61` | `GCR2` | `[4]` `BSDIS`, `[3:2]` `UDMD`, `[1]` `SBMD`, `[0]` `RGBMD` | `0x00` |
| `0x62` | `GCR3` | Slew rate | `0x00` |
| `0x70` | `RESET` | Write `0x00` = soft reset; **Read = chip ID `0x02`** | `0x02` |

- **Current formula:** `I_avg = (160 V / R_EXT) × (GCCR / 255) × (SL / 255) × (BR / 4096)`.
- **Stock protection cap:** `GCCR` clamped to **`0xA0`** max; for every channel, `GCCR × SL <= 0xA0 × stock_SL` enforced even between register writes.

### Per-Channel Retail `SL` Table (EVT/DVT/PVT) & 15-Zone `LampArray` Map (**LIVE `PROVEN`, `EpiGlyph v1.0.0.4` / `wiring=7`**)

| Lamp | GDK Zone | CLI | Ch | LED | (x, y) mm | Retail `SL` | T0 `SL` |
|---:|---|---|---:|---:|---|---:|---:|
| 0 | A1 camera | `camera` | 6 | 7 | (13.7, 21.0) | **`0xE9`** | `0xB2` |
| 1 | B1 diagonal | `diagonal` | 0 | 1 | (58.0, 18.5) | **`0x50`** | `0x44` |
| 2 | C1 ring top-R | `ring1` | **3** | **4** | (56.4, 42.0) | **`0xBF`** | `0xD6` |
| 3 | C2 ring top-L | `ring2` | **4** | **5** | (18.2, 43.6) | **`0xBF`** | `0x3E` |
| 4 | C3 ring bot-L | `ring3` | **1** | **2** | (8.6, 103.2) | **`0xBD`** | `0x90` |
| 5 | C4 ring bot-R | `ring4` | **2** | **3** | (65.0, 107.3) | **`0xBD`** | `0x90` |
| 6 | E1 dot | `dot` | 15 | 16 | (37.9, 151.6) | **`0x07`** | `0x06` |
| 7..14 | D1_1 (bot)..D1_8 (top) | `bar1`..`bar8` | **`7,14,13,9,11,8,10,12`** | **`8,15,14,10,12,9,11,13`** | x=37.9, y=145.7..129.5 | **`0x07`** | `0x06` |
| — | Red rec LED | `red` | 16 | 17 | below diagonal | **`0x2A`** | `0x46` |
| — | Unpopulated | `ch5`, `ch17` | 5, 17 | 6, 18 | — | **`0x00`** | `0x00` |

> [!NOTE]
> White mask = `0x0FFDF`. Ring arc order C1–C4 and bar direction D1_1–D1_8 were live-confirmed by physical walk test on 2026-12-28 (`PROVEN`, `wiring=7`). Per-channel `SL` current limits remain indexed by physical AW21018 channel (`ch1/2=0xBD`, `ch3/4=0xBF`).

## A.3 HID `LampArray` & `\\.\EpiGlyph` IOCTLs (**PROVEN**)

- **VHF HID LampArray:** HUT v1.5 §26, Kind = Chassis (`7`), Purpose = Accent, min interval `16 ms`, VID/PID `1209:0001` (pid.codes test ID). Gamma 2.2 LUT: `luma = (54R + 183G + 19B) / 256`, `level = 4095 × (luma × intensity)^2.2`.
- **IOCTL Base:** `CTL_CODE(0x8E61, 0x800 + fn, METHOD_BUFFERED, access)`.

| Function | IOCTL | Access | Payload |
|---:|---|---|---|
| 0 | `IOCTL_EPIGLYPH_STATUS` | READ | out: `EPIGLYPH_STATUS` (no bus access) |
| 1 | `IOCTL_EPIGLYPH_PROBE` | READ | out: `EPIGLYPH_PROBE` (`0x71` regs + valid bitmap) |
| 2 | `IOCTL_EPIGLYPH_SET` | WRITE | in: `{ULONG Mask; USHORT Levels[18];}` (takes direct control) |
| 3 | `IOCTL_EPIGLYPH_RELEASE` | WRITE | Returns LEDs to HID `LampArray` |
| 4 | `IOCTL_EPIGLYPH_SET_GLOBAL_CURRENT` | WRITE | in: `ULONG` `1..160` |
| 5 | `IOCTL_EPIGLYPH_SET_SCALING` | WRITE | in: `{ULONG Mask; UCHAR Scaling[18];}` |
| 6 | `IOCTL_EPIGLYPH_GET_CURRENTS` | READ | out: `EPIGLYPH_CURRENTS` |
| 7 | `IOCTL_EPIGLYPH_GET_DIAGNOSTICS` | READ | out: `EPIGLYPH_DIAGNOSTICS` (pin CTL/IO & stats) |

---

# Part B — Haptics (`spacewar-haptics` / `PM8350B` HV Haptics)

## B.1 SPMI PMIC Arbiter v5 (`0x50020000`, **PROVEN**)

| Region | Phys Base | Size | Offset Formula / Access |
|---|---|---|---|
| `core` | `0x0C440000` | `0x1100` | Ver `+0x000` (`0x5xxxxxxx`); APID map `+0x900 + 4*APID` (512 APIDs, PPID=`[19:8]`) |
| `cnfg` | `0x0C40A000` | `0x26000` | Owner EE `+0x700 + 4*APID` (`[2:0]`; APPS = EE **`0`**) |
| `obsrvr` | `0x0E600000` | `0x100000` | Read chan: `obsrvr + EE*0x10000 + APID*0x80` (opcode `1` Ext Read Long only!) |
| `chnls` | `0x0C600000` | `0x2000000` | Write chan: `chnls + APID*0x10000` (opcode `0` Ext Write Long) |
| `intr` | `0x0E700000` | `0xA0000` | Never mapped |

- Channel regs: `0x00 CMD` (`[31:27]` op, `[11:4]` reg, `[2:0]` bytes-1), `0x08 STATUS` (bit 0 `DONE`, 1 `FAIL`, 2 `DENIED`, 3 `DROPPED`), `0x10/14 WDATA0/1`, `0x18/1C RDATA0/1`. Poll limit: `1,000 µs`.
- **Live PM8350B (SID 3) discovery:** `HAP_CFG` `0x3F0` → **APID 161, EE 0** (`0x15/0x0A`, rev `2`); `HAP_PTN` `0x3F1` → **APID 162, EE 0** (`0x15/0x0B`, rev `2`); `HAP_BOOST` `0x3F2` → **APID 40, EE 3** (`0x31/0x01`, rev `0.1`, read-only, **`HW_CTRL_FOLLOW=0xE0`**).
- Coexists with `qcspmi` (disjoint channels). **Do NOT enable `HWN1` (`QCOM0A69`).**

## B.2 Register Map (`HAP_CFG` `0xF000`, `HAP_PTN` `0xF100`, `HAP_BOOST` `0xF200`)

| Block | Offset | Name | Bits / Notes |
|---|---|---|---|
| All | `0x00/01/04/05` | `REV1/2`, `TYPE`, `SUBTYPE` | Verified gate before any write |
| `CFG` | `0x09/0A` | `STATUS_DATA` | FIFO fill level (after `0x70=5`, `0x71=0x80`) |
| `CFG` | `0x0C` | `FAULT_STATUS` | `[2]` short, `[1]` auto-res, `[0]` supply not ready |
| `CFG` | `0x46` | `EN_CTL` | `[7]` module enable (left `0x80` after play; cleared on short/watchdog) |
| `CFG` | `0x48` | `VMAX` | **`50 mV`/step** (rounds down) |
| `CFG` | `0x49` | `DRV_WF_SEL` | `[1:0]` `1`=sine, `[4]` `0`=two's complement |
| `CFG` | `0x4A` | `AUTO_SHUTDOWN_CFG` | Read-only (live `0x00`, layout unknown) |
| `CFG` | `0x4C` | `SPMI_PLAY` | `[7]` play, `[3]` brake, `[2:0]` src (`0` FIFO, `1` `DIRECT_PLAY`, `2` `PATTERN1`, `3` `PATTERN2`, `4` SWR) |
| `CFG` | `0x50` | `BRAKE_MODE_CFG` | `[7:6]` `1` closed-loop, `[3:2]` gain, `[1:0]` shape (`0x41`) |
| `CFG` | `0x5C/5D` | `TLRA_OL` | 12-bit, `5 µs`/step. `5880 µs` (170 Hz) → **`1204` (`0x4B4`)** with auto-cal (`×1024/1000`), `1176` (`0x498`) without |
| `CFG` | `0x63` | `AUTORES_CFG` | `[7]` auto-resonance (ON for `DIRECT_PLAY`, OFF for patterns) |
| `CFG` | `0x66` | `FAULT_CLR` | Write `0x07` |
| `CFG` | `0x68` | `VSET_CFG` | `[0]` force supply ready |
| `CFG` | `0x72` | `CAL_EN` | `[3:2]` `1`=auto RC cal (`0x04`) |
| `PTN` | `0x20..0x24, 0x2A` | FIFO (rev 2) | `DIN` (`0x20..23`, 640 samples, 4 B transfers), `RATE` (`0x24`), `EMPTY` (`0x2A`) |
| `PTN` | `0x26` | `DIRECT_PLAY` | Amplitude `0..255` |
| `PTN` | `0x30/31` | `PTRN1_TLRA` | Pattern 1 period |
| `PTN` | `0x34..0x4B` | `PTRN1_CFG` | 8 samples × 3 B (len code + amp[8], amp[7:0]) |
| `PTN` | `0x70..0x77` | `BRAKE_AMP` | Stock `{0xFF, 0x3F, 0x1F, 0,0,0,0,0}` |
| `BOOST` | `0x0B / 0x41 / 0x46 / 0x70` | `STATUS4 / HW_FOLLOW / VREG_EN / CLAMP` | Read-only; require `HW_FOLLOW & 0x80` |

> [!NOTE]
> No PBS/SDAM (`sdam@9d00`) trigger is needed on `spacewar` — `HAP_BOOST` tracks `HAP_CFG` in hardware (`HW_CTRL_FOLLOW=0xE0`, verified **PROVEN** live).

## B.3 Safety Limits, Presets & `\\.\EpiHaptics` IOCTLs

| Mode | Voltage Cap | Max Duration | Extra Guard |
|---|---|---|---|
| `DIRECT_PLAY` | **`1250 mV`** (code 25; spec `Vrms=1270 mV`) | `2000 ms` | Auto-res ON, brake ON |
| Effects / FIFO | **`3600 mV`** (`qcom,wf-vmax-mv`) | `500 ms` | Verified: `tick` (2400 mV), `click`, `heavy`, `double`, `thud` |
| Boosted pulse (explicit) | **`9150 mV`** (`qcom,vmax-mv`) | **`50 ms`** | Mandatory rest `20×` pulse length before pulse (**untested live = `OPEN`**) |

- **`DutyGuard` thermal leaky bucket:** `capacity = 9150² × 50,000` mV²·µs; `leak = 1270²` mV²/µs (~10 clicks/s sustained, ~30 hits/s bursts).
- **Dual watchdogs:** Passive `StopTimer` + dispatch-level `Backstop` at `planned_end + 400 ms`. Note: OS bugcheck during `DIRECT_PLAY` cannot be stopped in software.
- **IOCTL Base:** `CTL_CODE(0x8E63, 0x800 + fn, METHOD_BUFFERED, access)`. Functions: `0` `PROBE`, `1` `STATUS`, `2` `STOP`, `3` `PLAY_DIRECT`, `4` `PLAY_EFFECT` (`0..10`), `5` `PLAY_FIFO` (max `256` samples, rates `0=5880µs`, `1=2940µs`, `2=1470µs`, `3=735µs`, `8=8 kHz`).
