English | [日本語](touch-connectivity-camera.ja.md)

# Touch (`FT3680`), Wi-Fi / BT (`WCN6750`), Camera, NFC & Video Codec Specification

Last updated: **2026-12-30** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`).

Covers **PROVEN** Windows subsystems (`spacewar-ft3680` touch, `WCN6750` Wi-Fi + Bluetooth, `spacewar-camera` triple camera & PM8350C flash) and **STATIC** reverse-engineered hardware maps from `spacewar.dts` (NFC, Venus video codec).

---

## 1. Touchscreen — FocalTech `FT3680` / `_FT3658U` (`spacewar-ft3680`, **PROVEN**)

Driver: **`v24.0.0.8`** (`ACPI\FTSX3680`, `UpperFilters = mshidkmdf`, 10-point multi-touch + DT2W + `EpiSensors` proximity pocket guard).

| Property | Value / Detail |
|---|---|
| Hardware Bus | **`QUP1 SE5` SPI (`\_SB.SP14`, `0x00A94000`, `6 MHz`, SPI Mode 0)** via independent OSS **`EpiGpi 1.0.0.5` + `EpiSpi 1.0.0.6`** (`spacewar-qup`, `IOCTL_SPB_FULL_DUPLEX`, fallback `IOCTL_SPB_EXECUTE_SEQUENCE`) |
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

## 3. Triple Camera Subsystem & PM8350C Flash (**`EpiFlash 1.0.0.3` / `EpiCam 1.0.1.0` / `EpiCamAvs 1.0.0.7` LIVE `PROVEN`**)

> [!NOTE]
> Decoded from `spacewar.dts`, all four stock sensor blobs (`com.qti.sensormodule.abra_*.bin`), `camcc-yupik.ko`, `camera.ko`, `camera.qcom.so`, `com.qti.eeprom.*imx766*.so`, UEFI `v36` DSDT/IORT, Windows `qcsmmu7325.sys`/`qcpep7325.sys`/`qccam*7325.sys`, and **live-proven on Nothing Phone (1) Windows 11 ARM64** via [spacewar-camera](https://github.com/frost-1256/spacewar-camera) (`EpiFlash 1.0.0.3`, `EpiCam 1.0.1.0`, `EpiCamAvs 1.0.0.7`): PM8350C torch & flash (with kernel-level `EpiPort` reverse-charging boost interlock), all 3 cameras across all 14 stock modes (up to 4K 60fps, 120.23 fps, and 50 MP), `AK7377`/`DW9800W` AF (EEPROM `0x92`/`0x94`), `IMX766` factory QSC (EEPROM `0x1E30` 3,072 B → `0xC800`), and native Windows 11 Camera 3-camera AVStream.

### 3.1 Camera Sensors, I2C Probe Contract, Power Sequences & Proven Bayer Orders (**PROVEN**)

| Role | Sensor / Slot | CCI.master (SDA/SCL) | MCLK (19.2 MHz) | CSIPHY (`v1.2.1`) | 7-bit I2C / WHOAMI (10/10 Live) | Proven Bayer / Stride | Power & Reset GPIOs (`VIO` shared GPIO49) | AF / EEPROM |
|---|---|---|---|---|---|---|---|---|
| **Rear Wide** | **Sony `IMX766`** (50 MP, slot `0`, QTech) | `cci1.1` (GPIO75/76) | MCLK3 (GPIO67) | `CSIPHY3` (`0xACE6000`) | **`0x10`** / `0x0016 → 0x0766` | **`BGGR`** / `2560 B/line` (`2048×1152`) | `X1` 72, `VANA` 79, `VDIG` 108, `RST` 78 | `AK7377` (VAF GPIO96) / `P24C128E` |
| **Rear UW** | **Samsung `S5KJN1`** (50 MP, slot `2`, QTech) | `cci1.0` (GPIO73/74) | MCLK2 (GPIO66) | `CSIPHY2` (`0xACE4000`) | **`0x2D`** / `0x0000 → 0x38E1` | **`GBRG`** / **`2544 B/line`** (16B padded, `2032×1536`) | `VANA` 68, `VDIG` 50, `RST` 77 | `DW9800W` (VAF GPIO71) / `P24C128E` |
| **Front** | **Sony `IMX471`** (16 MP, slot `1`, QTech / Truly) | `cci0.0` (GPIO69/70) | MCLK0 (GPIO64) | `CSIPHY0` (`0xACE0000`) | **`0x1A`** / `0x0016 → 0x0471` | **`BGGR`** / `2880 B/line` (`2304×1728`) | `X2` 43, `VDIG` 35, `RST` 20 | None / `P24C64F` |

- **Power-up / power-down order** (`+`/`−` assert/deassert, `()` post-step delay in ms, `M` = 19.2 MHz MCLK, live-verified):
  - **Front (`IMX471`)**: Up `X2+ D+ I+(1) M+ R+(1)` / Down `M− R−(1) I− D− X2−`
  - **Rear Wide (`IMX766`)**: Up `X1+ A+ D+ I+(1) R+ M+(2)` / Down `R− M− I− D− A− X1−`
  - **Rear UW (`S5KJN1`)**: Up `R−(1) I+ D+(1) A+(1) R+(1) M+(10)` / Down `M−(1) R−(1) A−(1) D−(1) I−` (WHOAMI & capture succeed without VAF GPIO71)
- **Mount (`R/P/Y`)**: Rear wide/UW **`90 / 0 / 180`**, front **`270 / 0 / 0`** (raw frames are landscape when holding the phone portrait; AVStream handles `_PLD` rotation or 90°/270° rotation). Unused PHYs: `CSIPHY1` (`0xACE2000`), `CSIPHY4` (`0xACE8000`).
- **DT label quirks:** `cam-sensor0` labels GPIO67 as `CAMIF_MCLK0` (pinctrl is `mclk3`); `eeprom0` swaps `CAM_CUSTOM0`/`CAM_VDIG0` labels vs. `cam-sensor0`; `actuator0` has `rgltr-load-current = 0x1B7740` (copy of voltage).

### 3.2 Resolution & Frame-Rate Modes (Decoded from Stock `.bin` Blobs)

All primary streams are 10-bit RAW (`RAW10`, VC0 DT `0x2B`); stream-on `0x0100 ← 0x0103` (16-bit), stream-off `0x0100 ← 0x00` (8-bit).

| Sensor | Mode | Resolution | FPS | Binning | CSI Link / Lane Assign | Pixel Clock | Notes |
|---|---:|---|---:|---|---|---:|---|
| **Front `IMX471`** | 0 | `4608 × 3456` (16 MP 4:3) | **24.00** | 1×1 | 4L D-PHY (`3210`) | 512.5 MHz | Full-res still (identical QTech/Truly) |
| | **1** | **`2304 × 1728` (4 MP 4:3)** | **30.00** | 2×2 | 4L D-PHY (`3210`) | 129.5 MHz | **Recommended first capture** (settle `21`, 1 stream) |
| | 2 | `2304 × 1296` (16:9) | **30.02** | 2×2 | 4L D-PHY (`3210`) | 98.3 MHz | 16:9 video / webcam |
| **Rear Wide `IMX766`** | 0 | `8192 × 6144` (50 MP 4:3) | **24.00** | 1×1 | 3L C-PHY (`0210`) | 1352.8 MHz | Full 50 MP still |
| | 1 | `4096 × 3072` (12.5 MP 4:3) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 676.3 MHz | Standard photo (2 streams) |
| | 2 / 8 | `4096 × 2304` (16:9) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 579.5 MHz | 4K+ 30 fps (2 streams) |
| | **4** | **`4096 × 2304` (16:9)** | **60.20** | 2×2 | 3L C-PHY (`0210`) | 1352.7 MHz | **4K+ 60 fps video** (2 streams) |
| | 5 | `3840 × 2160` (4K UHD) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 380.9 MHz | 4K UHD 30 fps (2 streams) |
| | **3 / 7** | **`2048 × 1152` (16:9)** | **30.02** | 4×4 | 3L C-PHY (`0210`) | 211.8 MHz | Lightweight preview (settle `26`, 2/3 streams) |
| | **6** | **`2048 × 1152` (16:9)** | **120.00** | 4×4 | 3L C-PHY (`0210`) | 1388.8 MHz | **120 fps high-speed** (2 streams) |
| **Rear UW `S5KJN1`** | 0 | `8160 × 6144` (50 MP 4:3) | **15.00** | 1×1 | 4L D-PHY (`3210`) | 558.4 MHz | Full 50 MP still |
| | 1 | `4080 × 3072` (12.5 MP 4:3) | **30.00** | 2×2 | 4L D-PHY (`3210`) | 542.7 MHz | Standard photo (2 streams) |
| | 2 | `4080 × 2296` (16:9) | **30.00** | 2×2 | 4L D-PHY (`3210`) | 491.5 MHz | 16:9 30 fps (2 streams) |
| | **3** | **`3840 × 2160` (4K UHD)** | **60.01** | 2×2 | 4L D-PHY (`3210`) | 696.3 MHz | **4K 60 fps video** (2 streams) |
| | **4** | **`2032 × 1536` (3.1 MP 4:3)** | **30.07** | 4×4 | 4L D-PHY (`3210`) | 322.6 MHz | Lightweight preview (settle `27`, 2 streams) |

### 3.3 Clocks, Power Domain, Receiver Pipeline & SMMU (`CB19`) (**PROVEN**)

- **GCC (`0x00100000`)**: `camera_ahb` `+0x26004` (`HW_CTL` bit 1 set → reads `0x8000000B` when enabled at idle), `camera_hf_axi` `+0x26010`, `camera_sf_axi` `+0x2601C`, `camera_xo` `+0x26028`.
- **SMMU TBU Power & Clocks (`GCC +0x7D0xx`)**: GDS `tbu_hf0` `0x0017D050` / `tbu_hf1` `0x0017D058` / `tcu` `0x0017D068`; CBCRs `mmu_tbu_hf0_clk` `0x0017D018` / `mmu_tbu_hf1_clk` `0x0017D01C` / `mmu_tcu_clk` `0x0017D02C` (running when `(val & 0xD0000000) == 0`).
- **CAMCC (`0x0AD00000`)**:
  - **`cam_cc_titan_top_gdsc` (`0x0AD0C194`)** is already powered on at boot (`0xF822F000`), `gdsc_clk` `+0xC1BC` (`CLK_IS_CRITICAL`); `ife_0_gdsc` (`0x0AD0A004`) starts off (`0x0022F001`) and powers on cleanly (`0xF822F000`).
  - `PLL0` (Lucid `+0x0000`, 1200/600/400 MHz, locks in 10 µs) → `CCI0/1` `37.5 MHz`, `slow_ahb` `80 MHz`, `camnoc_axi` `150 MHz`, `csid`/`cphy_rx`/`csi*phytimer` `300 MHz`, `ife_lite_0` `400 MHz` (`PLL0_OUT_ODD / 1`).
  - `PLL2` (Zonda `+0x2000`, 1440 MHz, locks in 20 µs) → `MCLK0/2/3` `19.2 MHz` (`/1 × 1/75`).
- **CCI / CPAS / CSID / VFE (live versions)**: `CPAS` `0x0AC40000` (`camera 0x00010605`, `CPAS 0x10000000`), `CCI0/1` `0x0AC4A000`/`0x0AC4B000` (`0x10070000`), `Lite0 VFE` `0x0ACC4000` (`0x10060000`, `Bus 0x00020000`), `Lite0 CSID` `0x0ACC8000` (`0x20000004`), `refgen` `0x088E7000` (`+0x80 = 0x01010101`, already active).
- **Critical `WM0` 16-Byte Header Write (`0x220C`)**: `Lite0 VFE WM0` writes **16 bytes** per frame to `HEADER_ADDRESS (0x220C)`. Leaving `0x220C = 0` under physical DMA writes to PA `0x0` and triggers an immediate hardware reset. Map a dedicated 64 KiB header scratch page (e.g., IOVA `0x00100000`) and start `VcmCreate` at `0x00100000` so IOVA `0x0` remains unmapped.
- **APPS SMMU (`0x15000000`) & `qcsmmu7325.sys` `MMUI`**: All 16 IFE SIDs (`0x800..0x8E0`, `0xC00..0xCE0`) route via `SMR19 = 0x84E00800 → CB19`. Query class `{36079AE4-78E8-452D-AF50-0CFF78B2F1CA}` with `IRP_MN_QUERY_INTERFACE` `{B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}` (size `0x190`, tag `0x49554D4D`), call `GetContextBankConfig` (`0x128`-byte buffer) → `VcmCreate` → `Assoc(CB19)` → `SetState(TRUE)` → `Activate` → `Reserve` → `Back` → `GetDevAddr` for active Stage-1 translation (`SCTLR 0x00200069 M=1`).

### 3.4 PM8350C Camera Flash LED (`qcom,flash_led@ee00`, `EpiFlash 1.0.0.3` **PROVEN**)

- **Live SPMI readout**: PMIC Arbiter v5 (`0x50020000`), PPID **`0x2EE`**, **APID `152`**, **owner `EE0`** (`1 mapped, 1 owned`), `REVISION1/2 = 0x01/0x00`, `PERPH_TYPE = 0x18`, `PERPH_SUBTYPE = 0x07`, `TORCH_CLAMP = 0x27` (`500 mA`).
- **PCB wiring (live-proven)**: Nothing Phone (1) populates a single rear flash LED on **LED 0 = channels 0 + 3 (`CHANNEL_ENABLE = 0x09`)**. Channels 1 + 2 (`0x06`) are unpopulated open circuits and immediately raise `STATUS1 = 0x28` if enabled.
- **Verified illumination**: Torch `10 / 50 / 150 mA` (capped at `300 mA`, 10-min limit, auto-off on display off) and flash strobe `100 mA / 50 ms` & `300 mA / 100 ms` (hardware safety timer clean shutoff, capped at `1000 mA / 500 ms`), 0 faults, 0 SPMI errors.
- **PMIC boost mutual interlock (`EpiFlash 1.0.0.3` ↔ `EpiPort 1.0.0.8`)**: Before/after arming torch or flash (and in the torch watch timer, strictly at `PASSIVE_LEVEL` outside wait/spin locks), queries `\Device\EpiPort` via `IOCTL_EPIPORT_STATUS` (optional peer) and refuses/stops illumination (`EPIFLASH_BLOCK_REVERSE = 0x0400`, `STATUS_INVALID_DEVICE_STATE`) whenever 5 W reverse wireless charging is active.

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
