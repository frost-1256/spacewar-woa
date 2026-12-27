English | [日本語](touch-connectivity-camera.ja.md)

# Touch (`FT3680`), Wi-Fi / BT (`WCN6750`), Camera, NFC & Video Codec Specification

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`).

Covers **PROVEN** Windows subsystems (`spacewar-ft3680` touch, `WCN6750` Wi-Fi + Bluetooth) and **STATIC / UNVERIFIED** reverse-engineered hardware maps from `spacewar.dts` (triple camera, CCI/CSIPHY/CSID, PM8350C flash LED, NFC, Venus video codec).

---

## 1. Touchscreen — FocalTech `FT3680` / `_FT3658U` (`spacewar-ft3680`, **PROVEN**)

Driver: **`v24.0.0.4`** (`ACPI\FTSX3680`, `UpperFilters = mshidkmdf`).

| Property | Value / Detail |
|---|---|
| Hardware Bus | **`QUP1 SE5` SPI (`\_SB.SP14`, `0x00A94000`, `6 MHz`, SPI Mode 0)** via `qcspi7325.sys` (`IOCTL_SPB_FULL_DUPLEX`, fallback `IOCTL_SPB_EXECUTE_SEQUENCE`) |
| Pins (TLMM) | MOSI **GPIO52**, MISO **GPIO53**, CLK **GPIO54**, CS **GPIO55** (mux=1 `qup15` under SPB; bit-bang fallback kept in `Gpio.c` @ `BB_HALF_US=1` ≈ 250–300 kHz, `150 µs` CS-high gap) |
| Interrupt | **GPIO81**, `GpioInt` at **`PASSIVE_LEVEL`** (`PassiveHandling = TRUE`, `WDF_NO_OBJECT_ATTRIBUTES` fixes `0xC020020F`). Stock DT flags `0x2008` (`IRQF_TRIGGER_LOW \| IRQF_ONESHOT`). 10 ms poll fallback + 50 ms release watchdog |
| Reset | **GPIO105** (`reset-gpios` in DTBO entry 53) |
| Rails | PM8350C **`LDO3_C` (2.8 V, `vdd`)** + **`LDO8_C` (1.8 V, `iovdd`)** (voted pre-Windows by UEFI) |
| Resolution / Points | `1080 × 2400`, up to **10 contacts**, `62 B` report (`reg 0x01`: `10 × 6 + 2`), SPI V2 header `7 B` (`addr + cmd + len16 + 3 dummy`) + CRC-16/Kermit |
| Key Registers / IDs | Touch data `0x01`, Chip ID **`0xA3`** (`0x56` running), Power mode **`0xA5`** (**`0x03` = sleep**), Start cmds `0x55`/`0xAA` (`12 ms`), Read ID `0x90`, ROM boot ID **`0x56 0x62`**, PB ID **`0x56 0xE2`** |
| Host Firmware | Volatile PRAM download from `C:\ft3680_fw.bin` (V27, 4 KiB packets, ECC-verified). ~`225 ms` warm resume (`A3=0x56, D0=0x00` skips reload) / ~`810 ms` cold PRAM reload over 6 MHz SPB (vs. `9.5–25 s` bit-bang) |
| Display-State Sleep | `PoRegisterPowerSettingCallback(GUID_CONSOLE_DISPLAY_STATE)` + D3/D0: releases all contacts (`HidReleaseAllActive`) and sends `0xA5 = 0x03` on screen-off |
| HID Rules | **Do NOT add Tip Pressure** (crashes Windows shell `combase.dll` fail-fast). Implement `IOCTL_HID_GET_STRING` or `hidclass` silently rejects the device. Ghost filter drops a contact only after **4 consecutive** raw-zero pressure+area frames |

---

## 2. Wi-Fi & Bluetooth — Qualcomm `WCN6750` (**PROVEN**)

### 2.1 Wi-Fi (`qcwlan7325.sys` + `WPSS`)

Two mandatory start gates over the Kodiak driver pack:
1. **`qcwlan7325.inf` (UTF-16LE):** Change `WlanFWVer` from `00228` → **`00816`**.
2. **`sarv2-allow` binary patch (`patches/patches.json`):**
   - Target `qcwlan7325.sys` pristine SHA-256: `09dd99c2ec0bac3f544ce8a468c66f92815e4c2d0369c7c3e25a85caa9d87f99`
   - Site `sarinit-v2-success`: file offset **`0x12C4E8`**, RVA **`0x12D0E8`**, 4 bytes:
     - Original: `f30b0232` (`orr w19, wzr, #0xc0000001`)
     - Patched: **`f3031f2a`** (`mov w19, wzr` — allows Nothing's stock `bdwlan.elf` SAR v2 in `SarInit`)
   - Re-sign after patching.
- **Required subsystem chain:** `PILC` (`QCOM06E0` + `qcpilEXT7325.inf`) + `WPSS` (`QCOM0AE2` + `qcwlan_ext_wpss7325.inf` + `DSDT` `_DEP = {\_SB.SSDD}`) + `SSDD` (`QCOM0A20`) + `RPEN` (`QCOM06E1`) + `GLNK` (`QCOM0A84`). Keep `GlobalDebugLogOutput=0` outside active debugging.

### 2.2 Bluetooth (`BTH0`, `QCOM0A6B`)

- Bus: **`QUP0 SE7` 4-wire UART (`UAR8`, `0x0099C000`)**, IRQ SPI 608 (`0x260`) / GSI 640 (`0x280`), GPIO28–31.
- **DSDT `v21+` fix:** Serial Bus descriptor **`RevisionID` `2 → 1`** on `BTH0` (and `FTSX3680`), clearing Code 10 and enabling discovery, pairing, and headset audio.

---

## 3. Triple Camera Subsystem & PM8350C Flash (**STATIC / UNVERIFIED**)

> [!NOTE]
> Derived strictly from `spacewar.dts` (`review-camera-spec/report_camera.md`). Sensor model numbers, pixel counts, CSI lane counts, I2C slave addresses, and OIS presence are **not** present in `spacewar.dts` (kept in Android CAMX userspace) and are marked **STATIC / UNVERIFIED**.

### 3.1 Camera Sensors, Clocks & GPIOs

| Role | DT Node (`cell-index`) | CSIPHY (`qcom,csiphy-v1.2.1`) | MCLK (19.2 MHz) | CCI / Master | Reset | VANA | VDIG | VIO (shared) | AF (VCM) / Flash | Mount (R/P/Y) |
|---|---|---|---|---|---|---|---|---|---|---|
| **Rear Wide** | `cci1/cam-sensor0` (`0`) | `CSIPHY3` (`0xACE6000`) | MCLK3 (GPIO67) | `cci1` / m1 (GPIO75/76) | GPIO78 | GPIO79 | GPIO108 | GPIO49 | `actuator0` (1.8 V, EN GPIO96) / `flash@0` | `90 / 0 / 180` |
| **Rear UW** | `cci1/cam-sensor2` (`2`) | `CSIPHY2` (`0xACE4000`) | MCLK2 (GPIO66) | `cci1` / m0 (GPIO73/74) | GPIO77 | GPIO68 | GPIO50 | GPIO49 | `actuator2` (1.8 V, EN GPIO71) / `flash@2` | `90 / 0 / 180` |
| **Front** | `cci0/cam-sensor1` (`1`) | `CSIPHY0` (`0xACE0000`) | MCLK0 (GPIO64) | `cci0` / m0 (GPIO69/70) | GPIO20 | GPIO40 (via `eeprom1`) | GPIO35 | GPIO49 | None / None | `270 / 0 / 0` |

- Extra custom pins: wide `GPIO72` (`CAM_CUSTOM0`), front `GPIO43` (`CAM_CUSTOM1`). Unused PHYs: `CSIPHY1` (`0xACE2000`), `CSIPHY4` (`0xACE8000`).
- **CSID / VFE blocks:** 3 full (`csid0..2` + `vfe0..2`, `qcom,csid165_204`/`vfe165_160`) + 2 lite (`csid-lite0..1` + `vfe-lite0..1`). Power domain: `cam_cc_titan_top_gdsc`.
- **EEPROM:** `eeprom0` (wide, `cci1` m1), `eeprom2` (UW, `cci1` m0), `eeprom1` (front, `cci0` m0).
- **DT label quirks:** `cam-sensor0` labels GPIO67 as `CAMIF_MCLK0` (pinctrl is `mclk3`); `eeprom0` swaps `CAM_CUSTOM0`/`CAM_VDIG0` labels vs. `cam-sensor0`; `actuator0` has `rgltr-load-current = 0x1B7740` (copy of voltage).

### 3.2 PM8350C Camera Flash LED (`qcom,flash_led@ee00`, **STATIC**)

- Node: `/soc/qcom,pm8350c@2/qcom,flash_led@ee00` (`qcom,pm8350c-flash-led`, SID 2, reg `0xEE00`).
- Used by both wide and UW: `flash_0` / `flash_1` (max **`1500 mA`**, duration **`1280 ms`**), `torch_0` / `torch_1` (max **`500 mA`**), `led:switch_2` (`led-mask = 0x0F`), HW strobe `PM8350C GPIO1`. (`flash_2/3`, `torch_2/3` unused.)
- Note: separate `qcom,tri-led` exists at PM8350C `0xEF00` (not camera, not Glyph).

---

## 4. NFC & Venus Video Codec (**STATIC / UNVERIFIED**)

### 4.1 NFC on `QUP1 SE1` (`IC10`, `0x00A84000`, GPIO36/37)

| Node | Addr | Status in `spacewar.dts` | Pins / Supply |
|---|---:|---|---|
| **`nq@28`** (`qcom,sn-nci`) | **`0x28`** | **`okay`** (active NFC chip) | IRQ **GPIO41** (`0x29`), VEN **GPIO38** (`0x26`), FW **GPIO40** (`0x28`), CLKREQ **GPIO39** (`0x27`), `1.8 V` supply (`0x1B7740`, `157 mA` max `0x26548`) |
| `st21nfc@08` (`st,st21nfc`) | `0x08` | `disabled` | IRQ GPIO41, RST GPIO38, CLKREQ GPIO39, `nfc_ref_clk` |

- DSDT `IC10` (`QUP_1_SE_1`, GSI `0x182` = SPI `0x162 + 32`) has child `NFCD` (`NXP1001`, addr `0x28`, **currently `_STA = 0`**).

### 4.2 Video Codec — `qcom,venus@aab0000` (**STATIC**)

- Node: `qcom,venus@aab0000` (`compatible = "qcom,pil-tz-generic"`, reg `0x0AAB0000`, size `0x2000`).
- **PAS ID:** **`9`** (`qcom,pas-id = 0x09`), firmware name `"venus"`, core/AHB freq `200 MHz` (`0x0BEBC200`), proxy timeout `100 ms`.
- Dedicated memory labels: `venus_ns`, `venus_sec_non_pixel`, `venus_sec_bitstream`, `venus_sec_pixel`. Interconnects: `pil-venus`, `venus-cnoc`, `venus-ddr`.
