English | [日本語](power-usbc-thermal.ja.md)

# Power, Battery, USB-C PD/OTG, Wireless Charging & TSENS Thermal Specification

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`, `spacewar_adsp.mbn` + `EpiPmicGlink v1.0.0.1` + `EpiPort v1.0.0.8`).

Independent open-source reference based on reverse engineering. `EpiPmicGlink` (`qcpmicglink7325` drop-in replacement), battery telemetry, charge limit, hardware bypass charging, direct mA current limit, USB-PD contract, automatic `UrsCx` OTG role switching, `STWLC38` Qi wireless RX & 5 W reverse charging, all 27ch `TSENS` reads, and kernel-level PMIC boost mutual protection with `EpiFlash 1.0.0.3` are all **PROVEN** live on real hardware.

---

## 1. PMIC GLINK Architecture & Owners

```text
EpiPort.sys ──IOCTL──► qcpmicglink7325.sys ──GLINK PMIC_RTR_ADSP_APPS──► ADSP charger_pd ──► PM8350B
                           ▲          ▲
           qcbattminiclass ┘          └ qcfgbcl, qccamflash, QcPmicApps, qcsubsys
EpiPort.sys ──IOCTL──► UrsCx / UrsSynopsys ──► USBXHCI (host) or Function stack (device)
EpiPort.sys ──GLINK──► PMIC_LOGS_ADSP_APPS (WLS_PROBE, STATIC/UNVERIFIED)
```

- **GLINK channels (`SMEM` / `lpass`):**
  - `PMIC_RTR_ADSP_APPS`: exclusively held by `qcpmicglink7325.sys` (no third-party pass-through or client registration!).
  - `PMIC_LOGS_ADSP_APPS`: present in `spacewar.dts:4188`, unopened by `qcpmicglink7325.sys`. Targeted by `EpiPort` `WLS_PROBE`.
- **PMIC GLINK owners (`pmic_glink_hdr`, 12 bytes LE: `{u32 owner, u32 type, u32 opcode}`; `type=1` req/resp, `2` notify):**
  - **`0x800A`** (`32778`): Battery Charger (`BC`)
  - **`0x800B`**: UCSI (`ucsi_glink` — **not** `0x800E`)
  - **`0x800C`**: `USBC_PAN` (`altmode-glink` — **not** `0x800F`)
  - **`0x800D`**: Battery Debug (`qti_battery_debug`, opcode `0x15` `BD_GET_AGGREGATOR_INFO_REQ`)
- **Important limitation:** `qcpmicglink7325.sys` only forwards opcodes `0, 1, 3, 4, 5, 6, 9, 0x20` to `0x800A`. Direct opcodes **`0x30`–`0x36`** (`BC_BATTERY_STATUS_*`, `BC_USB_STATUS_*`, `BC_WLS_STATUS_*`, `BC_SHIP_MODE_REQ_SET`) are **unreachable** through `qcpmicglink7325.sys`.

### 1.1 Device Interface GUIDs (**PROVEN**)

| GUID | Owner | Purpose |
|---|---|---|
| `{f4116444-4837-49a5-b2c7-433fe501f2aa}` | `qcpmicglink7325.sys` | Battery manager IOCTLs (SYSTEM & Admin only) |
| `{bc8ef524-7dd5-4b44-8846-078f3f43febc}` | `qcpmicglink7325.sys` | UCSI mailbox IOCTLs |
| `{5e837b9c-19ba-43fc-b8dd-849e6293e543}` | `UrsCx` | USB role-switch IOCTLs |
| `{6c7ff145-be42-4ed4-adf1-2ecd06ef23b7}` | `qcbattminiclass7325.sys` | Notification (`0x800A0FA4`, unused) |
| `{86261f2e-b53a-4a26-8f26-327900331cf8}` | `qcusbcucsi7325.sys` | Query iface for `qcdxkm` (unused) |
| `{bc289d6f-6a67-4c83-b84f-68e05f68998a}` | `qcusbcucsi7325.sys` | Query iface for `QcXhciFilter`/`qcpep` (unused) |

---

## 2. `qcpmicglink7325.sys` IOCTL Compatibility Table & Traps (**PROVEN**)

`qcpmicglink7325.sys` dispatches **16 battery codes** and **3 UCSI codes** at `0xD1C0` (size table `0x200C0`; **exact equality check** at `0x99B0`). Only the verified codes below are documented; undocumented codes are unused and unverified.

| IOCTL | In | Out | Mapping / Semantics | Traps / Safety Notes |
|---|---:|---:|---|---|
| **`0x80090FA4`** | `0` | `4` | Get battery tag (`0` = none) | Cached 250 ms |
| **`0x80090FA8`** | `4` | `20` | `{tag}` → `{PowerState, Capacity mWh, Voltage mV, Rate mW, extra}` | **`spacewar_adsp.mbn` negative-rate quirk** (see §2.1)! Also returns stale cached values when ADSP link is down (`0x88D0`) |
| **`0x80090FAC`** | `12` | `512` | `{tag, level, 0}` → `level=0`: `BATTERY_INFORMATION` (`Design` `+12`, `Full` `+16`, `Cycles` `+32`); `level=2`: temp in `0.1 K` | `deciC = raw - 2731` |
| **`0x80090FBC`** | `4` | `0` | `0` or `1` → opcode `3` | **DO NOT USE** — may cut external input completely |
| **`0x80090FC4`** | `8` | `0` | `{ULONG percent; UCHAR 0;}` → opcode `6` (`charge_perc`, `0..100`) | **Primary lever for limit & hardware bypass** (see §2.2) |
| **`0x80330FA0`** | `48` | `0` | UCSI mailbox write → opcode `0x12` | Always returns success even if nothing sent (`0xA100`); hides FW reply (`0xA2FC`) |
| **`0x80330FA4`** | **`4`** | `48` | UCSI mailbox read → opcode `0x11` | **CRITICAL:** MUST pass 4-byte `ULONG = 48` input! `qcpmicglink` dereferences input pointer unchecked (`0xA3B4`) → BSOD without it |

### 2.1 `spacewar_adsp.mbn` Negative-Rate-Means-Charging Quirk (**PROVEN**)

- While charging, Nothing's stock ADSP firmware reports **negative** `RateMw` (`-4433, -2396, -1469, -644 mW` while capacity and voltage rose `3956 → 4064 mV`), opposite to Windows' convention. Neither `qcpmicglink` nor `qcbattminiclass` negates it.
- `EpiPort` negates `RateMw` so positive = charging (`Parameters\RatePositiveCharges = 1` overrides for standard firmware). Unknown sentinel: `0x80000000`.

### 2.2 Charge Limit & Hardware Bypass Traps (**PROVEN**)

- Setting `0x80090FC4` = `0` drops battery current from `554 mA` to **`1 mA` within 2 s** while keeping the phone powered from the charger (hardware bypass). Setting `100` resumes charging.
- **Deduplication trap (`0x9E8C`):** Repeated identical values are silently dropped before transmission, even if the previous attempt failed. To retry `100`, send `99` first.
- **`STATUS_TIMEOUT` (`0x102`) trap (`0x5E30`):** `NT_SUCCESS(0x102)` is `TRUE`! Always check `status == STATUS_SUCCESS`.
- **Safety floor (`EpiPort`):** Forces `100%` below **`15%` or `3550 mV`** (resumes policy at `20%` and `3650 mV`), after 3 failed reads (15 s), or if charging ≥ `0.3 W` continues 30 s after pause. Restores `100%` on unload, disable, sleep, and `IRP_MJ_SHUTDOWN`.

---

## 3. UCSI 1.x Mailbox & Cold-Boot Behavior (**PROVEN**)

48-byte mailbox layout: `0x00 VERSION (u16)`, `0x04 CCI (u32)`, `0x08 CONTROL (u64)`, `0x10 MESSAGE IN (16 B)`, `0x20 MESSAGE OUT (16 B)`. No `PNP0CA0` / `UcmCx` client exists on `spacewar`.

- **CCI bits:** `[7:1]` connector change (`0xFE`), `[25]` not supported, `[27]` reset complete, `[28]` busy, `[29]` ack complete, `[30]` error, `[31]` command complete.
- **Android-matching init sequence (`EpiPort` `START_UCSI`):**
  1. `PPM_RESET` (`0x01`) — send once, allow `0.8 s` (retry once max; live phone returned `CCI=0x08000000` after `640 ms`).
  2. `SET_NOTIFICATION_ENABLE` (`0x05`, mask `0x8001` → `0x80010005`).
  3. `GET_CAPABILITY` (`0x06`) → live reply `46400000 01000000 00002001 00033001` (1 connector, BC 1.2, PD 3.0, Type-C 1.3).
  4. `GET_CONNECTOR_CAPABILITY` (`0x10007`) → live reply `7F03`.
  5. `GET_CONNECTOR_STATUS` (`0x10012`) → live plugged reply `445A0B20 2CB10413` (5 V / 3 A PD contract).
  6. `SET_NOTIFICATION_ENABLE` all (`0xDBE70005`) if external power present with no partner.
- **Cold-boot replug behavior (**PROVEN**):** After cold-booting Windows with a charger already plugged in, UCSI reports **empty connector** until the cable is replugged. `EpiPort` sets `EPIPORT_FLAG_REPLUG` and holds the current USB role so OTG host mode is not disrupted.
- **Live VBUS / IBUS telemetry (**PROVEN** via `EpiPmicGlink`):** UCSI alone does not report VBUS/IBUS, but replacing `qcpmicglink7325.sys` with **`EpiPmicGlink.sys`** unlocks `BC_USB_STATUS_GET (0x32)` (`USB_VOLT_NOW`, `USB_CURR_NOW`, `USB_ADAP_TYPE` — verified live e.g. `4684 mV / 600 mA, 2.81 W, adapter 2`, `EPIPORT_VALID_VBUS`).
- **PD contract decoding:** Fixed PDO (`pdo>>30==0`): `mV = ((pdo>>10)&0x3FF)*50`, `mA = ((rdo>>10)&0x3FF)*10`. SPR PPS APDO (`pdo>>28==0xC`): `mV = ((rdo>>9)&0x7FF)*20`, `mA = (rdo&0x7F)*50`.

---

## 4. `UrsCx` Automatic USB-C OTG Role Switch (**PROVEN**)

`URS0` (`ACPI\QCOM0A8B`) has no ID-pin IRQ in `_CRS` and `qcusbcucsi` does not use `UcmCx`, so `OsDefaultRoleSwitchMode = 6` leaves the role as `"none"`. `EpiPort` replaces `UcmCx` via `{5e837b9c-19ba-43fc-b8dd-849e6293e543}`:

| IOCTL | Dir | Values (`ULONG`) |
|---|---|---|
| **`0x2A0008`** | out | Get mode: `1` host, `2` function, `3` automatic, `4` none |
| **`0x2A000C`** | in | Set mode (`1..6`; `5` = OEM default; persists to `RoleSwitchMode`) |
| **`0x2A0010`** | out | Get active role: `0` none, `1` host, `2` function |
| **`0x2A0014`** | in | Inject `URS_HARDWARE_EVENT`: `1` detach, `2` ID ground, `3` ID float, `4` partner UFP (we are DFP/host), `5` we are UFP/device |

- **Automatic policy (1 Hz poll, 2 consecutive confirmations before switching, 3 s retry):** UFP / powered cable+UFP → event `4` (host); DFP w/ USB data bit (PC) → event `5` (device, or `1` with `--no-device`); charger / none / accessory → event `1`.
- **Hardware note:** Nothing Phone (1) USB-C port is **USB 2.0 only** (no DP Alt-Mode).

---

## 5. `STWLC38` Wireless RX, Reverse Wireless Charging & `EpiPmicGlink` (**PROVEN**)

From `qti_battery_charger.c` (`CONFIG_STWLC38_FW`, owner **`0x800A`**). Live probing proved `0x800A` does **not** answer on `PMIC_LOGS_ADSP_APPS` (only `0x800D` debug responds there), and lives exclusively on `PMIC_RTR_ADSP_APPS`. Replacing `qcpmicglink7325.sys` on `ACPI\QCOM0A8E` with **`EpiPmicGlink.sys`** (`{5b0e0c8e-6d43-4c0b-9e0f-3a2d7c51e4b6}`) unlocks all `0x30`/`0x31`/`0x32`/`0x34`/`0x35` properties (full 19-IOCTL spec in `spacewar-port/src/PMIC_GLINK_SPEC.md`):
- **Live verified on Nothing Phone (1):** `BATT_CHG_CTRL_LIM_MAX = 6547 mA`, live Qi wireless RX **`9008 mV / 628 mA (type 3)`**, live USB input **`4684 mV / 600 mA (2.81 W)`**, direct mA limit (`1000 mA` / `max`), and **5 W Reverse Wireless Charging (Battery Share, `WLS_BOOST_EN=1`)**.
- **Hardware hazard (**PROVEN**):** Plugging in a USB-PD charger while `WLS_BOOST_EN=1` (5 V boost) is active triggers an instant PM8350B hardware power-off (`Event 41`, no BSOD). `EpiPort 1.0.0.7` blocks Reverse Charging whenever USB/wireless power is present and monitors at 1 Hz; `EpiPortStudio 1.0.0.4` displays an inline warning banner and Windows 11 tray toast notifications.

### 5.1 PMIC GLINK Opcodes (`0x800A`)

| Opcode | Name | Request Payload (24 B total) | Response Payload (24 B total) |
|---|---|---|---|
| `0x04` / `0x07` | `BC_SET_NOTIFY_REQ` / `BC_NOTIFY_IND` | Notifications | — |
| `0x30` / `0x31` | `BC_BATTERY_STATUS_GET` / `SET` | `{hdr(12), batt_id(0), prop_id, value}` | `{hdr(12), prop_id, value, ret_code}` |
| `0x32` / `0x33` | `BC_USB_STATUS_GET` / `SET` | Same | Same |
| **`0x34` / `0x35`** | **`BC_WLS_STATUS_GET` / `SET`** | Same | Same |
| `0x36` | `BC_SHIP_MODE_REQ_SET` | `{hdr(12), ship_mode_type}` | — |
| `0x40`–`0x44` | `BC_WLS_FW_*` | `CHECK_UPDATE`, `PUSH_BUF_REQ`, `UPDATE_STATUS_RESP`, `PUSH_BUF_RESP`, `GET_VERSION` | 128 B chunks |

### 5.2 Property Enums (`qti_battery_charger.c`)

- **`battery_property_id` (`0x30`/`0x31`):** `0` `STATUS`, `1` `HEALTH`, `2` `PRESENT`, `3` `CHG_TYPE`, `4` `CAPACITY`, `5` `SOH`, `6` `VOLT_OCV`, `7` `VOLT_NOW`, `8` `VOLT_MAX`, `9` `CURR_NOW`, `10` `CHG_CTRL_LIM` (µA), `11` `CHG_CTRL_LIM_MAX`, `12` `TEMP`, `13` `TECHNOLOGY`, `14` `CHG_COUNTER`, `15` `CYCLE_COUNT`, `16` `CHG_FULL_DESIGN`, `17` `CHG_FULL`, `18` `MODEL_NAME`, `19` `TTF_AVG`, `20` `TTE_AVG`, `21` `RESISTANCE`, `22` `POWER_NOW`, `23` `POWER_AVG`.
- **`usb_property_id` (`0x32`/`0x33`):** `0` `ONLINE`, `1` `VOLT_NOW`, `2` `VOLT_MAX`, `3` `CURR_NOW`, `4` `CURR_MAX`, `5` `INPUT_CURR_LIMIT`, `6` `TYPE`, `7` `ADAP_TYPE`, `8` `MOISTURE_DET_EN`, `9` `MOISTURE_DET_STS`, `10` `TEMP`, `11` `REAL_TYPE`, `12` `TYPEC_COMPLIANT`, `13` `SCOPE`, `14` `CONNECTOR_TYPE`, `15` `CHARGE_PUMP_ENABLE`, `16` `CC_ORIENTATION`, `17` `CHARGE_ENABLE`, `18` `SLOWCHARGE_ENABLE`, `19` `CHARGE_POWER`.
- **`wireless_property_id` (`0x34`/`0x35`, `CONFIG_STWLC38_FW`):** `0` `WLS_ONLINE`, `1` `WLS_VOLT_NOW`, `2` `WLS_VOLT_MAX`, `3` `WLS_CURR_NOW`, `4` `WLS_CURR_MAX`, `5` `WLS_TYPE`, **`6` `WLS_BOOST_EN`**, `7` `WLS_VOLT_TX`, `8` `WLS_CURR_TX`, `9` `WLS_ST38_REG`, `10` `WLS_ST38_DATA`, **`11` `WLS_REVERSE_STATUS`**, `12` `WLS_REVERSE_FOD`, **`13` `WLS_ST38_EN`**.

**`EpiPort 1.0.0.8` reverse-charging safety guards (`PROVEN`):**
- Allow ON only at `>=25%` / `>=3650 mV`; auto-STOP below **`20%` / `3600 mV`**, battery `>45.0 °C`, SoC `>85.0 °C`, USB power (`VBUS >= 1000 mV`), wireless RX charger, or suspend.
- **PMIC boost mutual interlock (`EpiPort 1.0.0.8` ↔ `EpiFlash 1.0.0.3`):** Running 5 W reverse wireless charging simultaneously with the rear LED boost (up to 300 mA) can trip an instant PMIC hardware reset (`BugcheckCode = 0`). Before/after enabling reverse charging and on periodic ticks (strictly at `PASSIVE_LEVEL` outside wait locks), `EpiPort` queries `\Device\EpiFlash` (optional peer) and refuses/stops reverse charging (`EPIPORT_REVERSE_FLASH = 10`) whenever the LED is lit.
- **Physical cable warning:** Physically plugging in a USB-PD charger while reverse charging is active can cut power within milliseconds; always switch Battery Share OFF before plugging in a charger (`Spacewar Manager` displays a red banner and enforces UI + worker interlocks).

---

## 6. SM7325 SoC Thermal Sensors — TSENS v2.6 (**PROVEN**)

Two `qcom,tsens26xx` controllers (`ver_major=2, ver_minor=6`, all **27 channels verified live** under Windows via read-only MMIO in `EpiPort 1.0.0.5+`; live `TSENS0 CTRL=0x9D63FFF9 TRDY=0x09`, `TSENS1 CTRL=0x9D607FF9 TRDY=0x08`, idle readings `32.5–43.2 °C`).

| Controller | `SROT` Phys | `TM` Phys | Channels | IRQs |
|---|---|---|---|---|
| **`TSENS0`** | `0x0C222000` | `0x0C263000` | **15** (`0..14`) | `upper-lower`, `critical`, `0C` |
| **`TSENS1`** | `0x0C223000` | `0x0C265000` | **12** (`0..11`) | `upper-lower`, `critical`, `0C` |

### 6.1 Register Layout & Decoding (`tsens.h`, `tsens2xxx.c`)

| Region | Offset | Register | Bitfields / Decoding |
|---|---|---|---|
| `SROT` | `+0x04` | `CTRL` | `[0]` `TSENS_EN`; `[18:3]` sensor enable bitmap (`bit (3+i)`) |
| `TM` | `+0x04` | `INT_EN` | `[2]` critical, `[1]` upper, `[0]` lower |
| `TM` | `+0x08/0C/10` | `UPPER_LOWER_INT_STATUS/CLEAR/MASK` | Upper `[31:16]`, Lower `[15:0]` |
| `TM` | `+0x14/18/1C` | `CRITICAL_INT_STATUS/CLEAR/MASK` | `[31]` WD bark, `[30]` cycle monitor, `[15:0]` sensors |
| `TM` | `+0x20 + 4*n` | `SN_UPPER_LOWER_THRESHOLD` | `[23:12]` upper, `[11:0]` lower |
| `TM` | `+0x60 + 4*n` | `SN_CRITICAL_THRESHOLD` | `[11:0]` critical |
| `TM` | **`+0xA0 + 4*n`** | **`SN_STATUS`** | **`[21]` `VALID`**, `[19]` critical, `[18]` upper, `[17]` lower, **`[11:0]` signed 12-bit temp in `0.1 °C`** (sign-extend bit 11; reject `0xFFFFFFFF` or outside `-40.0..+130.0 °C`; retry up to 3× if `!VALID`) |
| `TM` | `+0xE0` | `0C_INT_STATUS` | Zero-C status |
| `TM` | **`+0xE4`** | **`TRDY`** | **`[3]` `FIRST_ROUND_COMPLETE`** (must be `1` before reading sensors!) |
| `TM` | `+0x13C` | `WATCHDOG_LOG` | (`+0x170` on v2.3 only) |

### 6.2 All 27 Channel Assignments (`spacewar.dts`)

| Global # | Ctrl : Idx | DTS Zone (`-usr`) | Subsystem Assignment |
|---:|---|---|---|
| 0 | `TSENS0:0` | `aoss-0-usr` | AOSS 0 |
| 1–4 | `TSENS0:1..4` | `cpu-0-0..3-usr` | Little cores CPU0–CPU3 (`110 °C` iso / `112 °C` hotplug in DT) |
| 5–6 | `TSENS0:5..6` | `cpuss-0..1-usr` | Little cluster aggregate 0–1 |
| 7–8 | `TSENS0:7..8` | `cpu-1-0..1-usr` | Big core CPU4 (2-sensor pair; `108 °C` iso / `110 °C` HP) |
| 9–10 | `TSENS0:9..10` | `cpu-1-2..3-usr` | Big core CPU5 (2-sensor pair) |
| 11–12 | `TSENS0:11..12` | `cpu-1-4..5-usr` | Big core CPU6 (2-sensor pair) |
| 13–14 | `TSENS0:13..14` | `cpu-1-6..7-usr` | Big core CPU7 (2-sensor pair) |
| 15 | `TSENS1:0` | `aoss-1-usr` | AOSS 1 |
| 16–17 | `TSENS1:1..2` | `gpuss-0..1-usr` | Adreno 642L GPU 0–1 |
| 18–19 | `TSENS1:3..4` | `nspss-0..1-usr` | NSP / CDSP 0–1 |
| 20 | `TSENS1:5` | `video-usr` | Video (Venus) |
| 21 | `TSENS1:6` | `ddr-usr` | DDR |
| 22–25 | `TSENS1:7..10` | `mdmss-0..3-usr` | Modem subsystem 0–3 (`95/105/115 °C` in DT) |
| 26 | `TSENS1:11` | `camera-0-usr` | Camera / ISP |

> [!WARNING]
> **Windows does NOT read `spacewar.dts`!** DT's 102 thermal zones (including `50–55 °C` skin throttling, `36/40/43 °C` PPS charge limits, and `6.5 A → 0 A` mitigation table) do **not** run under Windows. Fork DSDT exposes 29 generic PEP-delegated `ThermalZone` stubs with **0 `_TMP` methods**; effective Windows throttling depends on `qcpep`/PMIC firmware (`95/115/145 °C` PMIC alarms).

---

## 7. `\\.\EpiPort` IOCTLs (`v7`, `CTL_CODE(0x8E64, 0x800 + fn, METHOD_BUFFERED, access)`)

`0` `PROBE` (read-only), `1` `STATUS` (`236 B`, including `EPIPORT_REVERSE_FLASH = 10`), `2` `SET_CHARGE` (`NORMAL=0`, `LIMIT=1`, `BYPASS=2`, `MaxCurrentMa 500..6500`), `3` `SET_ROLE` (`DEFAULT=0`, `AUTO=1`, `HOST=2`, `DEVICE=3`), `4` `START_UCSI`, `5` `THERMAL` (read-only TSENS), `6` `WLS_PROBE` (`PMIC_LOGS_ADSP_APPS`), `7` `SET_REVERSE` (`ULONG 0/1`).
