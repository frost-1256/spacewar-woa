# Tier 2 Technical Specification: SoC Base Buses & Pin Control (`EpiGpio` + `EpiSpmi` / `EpiPmic` / `EpiPmicGpio`)

**Target Platform:** Nothing Phone (1) (`spacewar`, Qualcomm Snapdragon 778G / SM7325 / `sc7280` / `kodiak` / `yupik`)  
**Target OS:** Windows 11 ARM64 (22H2+ / EWDK `10.0.28000.0`, KMDF 1.31+, `GPIOClx` v4)  
**Scope:** Strictly read-only, clean-room, implementation-ready specification replacing:
- **Part A:** `qcgpio.sys` (`ACPI\QCOM0A0C`, `\_SB.GIO0`) → **`EpiGpio.sys`** (`GPIOClx` client driver)
- **Part B:** `qcspmi7325.sys` (`ACPI\QCOM0A0B`, `\_SB.SPMI`) + `qcpmic7325.sys` (`ACPI\QCOM0A2B`, `\_SB.PMIC`) + `qcpmicgpio7325.sys` (`ACPI\QCOM0A2D`, `\_SB.PM01`) → **`EpiSpmi.sys`**, **`EpiPmic.sys`**, **`EpiPmicGpio.sys`**

**Evidence Legend:**
- `[DTS]` — `silicium\build-vm\Resources\DTBs\spacewar.dts` and `akatsuki\build\v194\ref\sc7280.dtsi`
- `[DSDT]` — `silicium\Silicium-ACPI-fork\Platforms\Nothing\spacewar\Decompiled\DSDT.dsl`
- `[BIN]` — Static reverse engineering of shipped `woa-kodiak` ARM64 binaries (`qcgpio.sys`, `qcspmi7325.sys`, `qcpmic7325.sys`, `qcpmicgpio7325.sys`, `qcadc7325.sys`) and `woa-export\...\report_spmi_read.md`
- `[LIVE]` — Previously validated live hardware evidence on Nothing Phone (1) (`spacewar-haptics`, `spacewar-camera`, `spacewar-ft3680`, `spacewar-qup`, `tlmm-probe`)
- `[UP]` — Linux mainline (`pinctrl-sc7280.c`, `pinctrl-msm.c`, `spmi-pmic-arb.c`, `pinctrl-spmi-gpio.c`, `sm7325-nothing-spacewar.dts`)
- `[WDK]` — EWDK `10.0.28000.0` `km\gpioclx.h`
- `[UNVERIFIED ON LIVE HW]` — Not yet verified by direct measurement on the live Nothing Phone (1) under Windows

---

# Part A — TLMM GPIO (`EpiGpio.sys` Replacing `qcgpio.sys` via `GPIOClx`)

## A.1 SM7325 (`sc7280`) TLMM & PDC Hardware Map

### A.1.1 Physical Address Windows
| Hardware Block | Physical Base | Size | Evidence & Notes |
|---|---|---|---|
| **TLMM Wrapper (DT root)** | `0x0F000000` | `0x01000000` | `[DTS]` `spacewar.dts` `pinctrl@f000000` (`qcom,yupik-pinctrl`). Wrapper offset `+0x100000` is the single North/South/West unified tile. |
| **TLMM Pin Register Tile (ACPI `GIO0`)** | **`0x0F100000`** | **`0x00300000`** | `[DSDT]` `\_SB.GIO0._CRS`, `[DTS]` `sc7280.dtsi` `pinctrl@f100000`, `[LIVE]` `FT3680Touch`, `EpiI2c`, `EpiUart`, `EpiSpi`. **All 175 pins (`0..174`) live in this single tile at `0x0F100000 + pin * 0x1000`.** |
| **LPASS LPI TLMM (DO NOT TOUCH)** | `0x033C0000` | `0x00020000` | `[DTS]` Audio DSP / LPI pins (`lpass_tlmm`). Separate block owned by ADSP. |
| **PDC (Power Domain Controller)** | `0x0B220000` | `0x00030000` | `[DTS]` `interrupt-controller@b220000` (`qcom,yupik-pdc`), `[BIN]` `qcgpio.sys` RVA `0x5CF4..0x5D2C` maps `0x0B220010 + 4*(pdc>>5)` (`IRQ_ENABLE_BANK`) and `0x0B220110 + 4*pdc` (`IRQ_i_CFG`). |
| **GICv3 Distributor (GICD)** | `0x17A00000` | `0x00170000` | `[BIN]` `qcgpio.sys` RVA `0x1A94` maps GICD for direct-connect IRQ control/status. **See §A.4.2 for why `EpiGpio` should avoid raw GICD pokes where possible.** |

### A.1.2 Per-Pin TLMM Register Layout (`0x0F100000 + 0x1000 * pin`, `pin ∈ [0, 174]`)
Verified against `[BIN]` `qcgpio.sys` (`0x24A0`, `0x24F8`, `0x2A18`, `0x2CB0`, `0x32C0`), `[LIVE]` `spacewar-ft3680/Gpio.c` & `spacewar-qup`, and `[UP]` `pinctrl-sc7280.c`:

| Offset | Name | Width | Bitfield Layout & Semantics |
|---|---|---|---|
| **`+0x00`** | `TLMM_GPIO_CFG` (`CTL`) | 32-bit RW | `[1:0]` **`GPIO_PULL`**: `0=NO_PULL`, `1=PULL_DOWN`, `2=KEEPER`, `3=PULL_UP`<br>`[5:2]` **`FUNC_SEL`**: `0=GPIO`, `1..15=AltMux` (QUP/PCIe/DSI/CCI/etc.)<br>`[8:6]` **`DRV_STRENGTH`**: `0=2mA`, `1=4mA`, `2=6mA`, `3=8mA`, `4=10mA`, `5=12mA`, `6=14mA`, `7=16mA`<br>`[9]` **`GPIO_OE`**: `0=Input`, `1=Output`<br>`[10]` **`GPIO_HIHYS_EN`** (input hysteresis)<br>`[11]` **`EGPIO_PRESENT`** (RO: `1` if pin is shared with LPASS/eGPIO)<br>`[12]` **`EGPIO_ENABLE`** (`1=Route to APPS TLMM`, `0=Route to eGPIO/LPASS`). **CRITICAL (`[BIN]` `qcgpio.sys:0x25E0`):** Whenever `EGPIO_PRESENT` (bit 11) is `1`, `EpiGpio` MUST set bit 12 (`EGPIO_ENABLE = 1`) when configuring the pin for APPS GPIO! |
| **`+0x04`** | `TLMM_GPIO_IN_OUT` (`IO`) | 32-bit RW | `[0]` **`GPIO_IN`** (RO: sampled pad level)<br>`[1]` **`GPIO_OUT`** (RW: driven output level when `GPIO_OE=1`) |
| **`+0x08`** | `TLMM_GPIO_INTR_CFG` | 32-bit RW | `[0]` **`INTR_ENABLE`**: `1=Enable summary IRQ`, `0=Masked`<br>`[1]` **`INTR_POL_CTL`**: `0=ActiveLow / FallingEdge`, `1=ActiveHigh / RisingEdge`<br>`[3:2]` **`INTR_DECT_CTL`**: `00=Level`, `01=PosEdge`, `10=NegEdge`, `11=DualEdge` (Note: `[BIN]` `qcgpio.sys:0x2B68..0x2B8C` sets bit 2 for edge vs level and bit 1 for polarity, relying on `EmulateActiveBoth=1` in `GPIOClx` rather than hardware dual-edge!)<br>`[4]` **`INTR_RAW_STATUS_EN`**: `1=Latch edge into INTR_STATUS even while masked`<br>`[7:5]` **`TARGET_PROC`**: **`3` (`0b011` = `0x60`) = APPS / KPSS** (`[BIN]` `qcgpio.sys:0x2ADC` writes `bfi w10, #3, #5, #3`; `7` = none/disabled)<br>`[8]` **`DIR_CONN_EN`**: `1=Route to direct-connect / PDC`, `0=Route to summary IRQ` |
| **`+0x0C`** | `TLMM_GPIO_INTR_STATUS` | 32-bit RW | `[0]` **`INTR_STATUS`**: `1=Interrupt latched/active`. **WRITE `0` TO CLEAR** (`[BIN]` `qcgpio.sys:0x2D98` executes `str wzr, [pin+0x0C]`, matching `[UP]` `pinctrl-msm.c` `MSM_GPIO_INTR_STATUS` write-0-to-clear semantics!). |
| **`+0x10`** | `TLMM_GPIO_LP_CFG` / Tile Presence | 32-bit RO/RW | `[BIN]` `qcgpio.sys:0x24C0` reads bit 0 to verify tile presence (always tile offset `0` on SM7325 single-tile `0x0F100000`). |

> **Special Pin Note (`GPIO 175` / `UFS_RESET`):** `spacewar.dts` L1463 lists `reset-gpios = <0x3c 0xaf 0x01>` (index `175` = `0xAF`). On SC7280/SM7325, physical GPIOs are `0..174` (count = **175** = `0xAF`, confirmed by `GIO0.OFNI` returning `{0xAF, 0x00}` and `sc7280.dtsi` `gpio-ranges = <&tlmm 0 0 175>`). Pin `175` is the dedicated `UFS_RESET` pad at a special TLMM offset (`0xB8000` in `[UP]` `pinctrl-sc7280.c`), NOT at `0xAF * 0x1000`. Windows UFS storage does not consume pin `175` via `GIO0`; `EpiGpio` MUST enforce `pin < 175` for standard `0x1000`-strided TLMM MMIO.

### A.1.3 Summary Interrupt vs. PDC Direct-Connect Interrupts
1. **Summary IRQ:**
   - GIC SPI **`208`** (`0xD0`) → ACPI GSI **`240` (`0x000000F0`)**, Level-triggered, ActiveHigh, Shared (`[DTS]` `sc7280.dtsi` L4928, `[DSDT]` `\_SB.GIO0._CRS` interrupts 0, 1, 2).
   - Shared across all 3 physical TLMM banks (`Bank 0: pins 0..63`, `Bank 1: pins 64..127`, `Bank 2: pins 128..174`).
   - Any pin with `INTR_CFG.TARGET_PROC == 3`, `INTR_CFG.DIR_CONN_EN == 0`, `INTR_CFG.INTR_ENABLE == 1`, and `INTR_STATUS[0] == 1` asserts GSI `240`.
2. **Direct-Connect / PDC Wakeup Interrupts (`[BIN]` `qcgpio.sys` `.data + 0xA0`, 92 entries, stride `0x28`):**
   - `qcgpio.sys` embeds the complete 92-entry SM7325 `(pdc_id, tlmm_gpio, gsi)` mapping table (matching `[DTS]` `pdc` `qcom,pdc-ranges` and `[UP]` `sc7280_pdc_map[]`).
   - Key Spacewar pins present in the SM7325 PDC table:

| TLMM GPIO | Function on Spacewar | PDC Pin ID | GIC SPI | ACPI GSI | Used in `DSDT.dsl`? |
|---:|---|---:|---:|---:|---|
| `3` (`0x03`) | PCIe1 / WLAN Wake (`PCI1.RP1`, `GIO0._AEI`) | `131` (`0x83`) | `616` | `648` (`0x288`) | Summary IRQ (pin `0x0003`) |
| `23` (`0x17`) | Debug UART RX Wake (`UARD`) | `99` (`0x63`) | `549` | `581` (`0x245`) | Summary IRQ (pin `0x0017`) |
| `31` (`0x1F`) | BT HCI UART RX Wake (`UAR8` / `EpiUart`) | `90` (`0x5A`) | `540` | `572` (`0x23C`) | Summary IRQ (pin `0x001F`) |
| `34` (`0x22`) | Goodix Fingerprint IRQ (**TZ/XPU RISK**) | `77` (`0x4D`) | `527` | `559` (`0x22F`) | Not in DSDT (DO NOT TOUCH) |
| `41` (`0x29`) | NFC IRQ (`NFCD`) | `98` (`0x62`) | `548` | `580` (`0x244`) | Summary IRQ (pin `0x0029`) |
| `56` (`0x38`) | Goodix Secure SPI14 (**TZ/XPU LOCKED**) | `108` (`0x6C`) | `558` | `590` (`0x24E`) | **DENYLISTED** |
| `59` (`0x3B`) | Goodix Secure SPI14 (**TZ/XPU LOCKED**) | `110` (`0x6E`) | `560` | `592` (`0x250`) | **DENYLISTED** |
| `81` (`0x51`) | FT3680 Touch IRQ (`TSC1`) | `119` (`0x77`) | `569` | `601` (`0x259`) | Summary IRQ (pin `0x0051`) |
| `91` (`0x5B`) | SDC2 Card Detect (`SDC2`, `_STA=0`) | `76` (`0x4C`) | `526` | **`558` (`0x22E`)** | **Direct-Connect Bank 3 (`0x00C0`)** |
| `0xFFFF` | Non-GPIO PDC IRQ (ADSP codec `AUCD`) | `70` (`0x46`) | `520` | **`552` (`0x228`)** | **Direct-Connect Bank 4 (`0x0100`)** |
| `93` (`0x5D`) | `GIO0._AEI` Wake (`0x0180` -> Bank 6? See §A.3.2!) | `128` (`0x80`) | `613` | **`645` (`0x285`)** | **Direct-Connect Bank 5 (`0x0140` vs `_AEI 0x0180`!)** |

---

## A.2 CRITICAL TZ / XPU Reserved GPIO Ranges on Spacewar (SError `0x124` Prevention)

On SM7325 with Qualcomm TrustZone (`TZ`) and Access Control (`XPU` / `VMIDMT`), reading or writing a TLMM register page (`0x0F100000 + pin * 0x1000`) owned by TrustZone (`TZ`), QSEE, or a secured peripheral triggers an **immediate synchronous or asynchronous SError (`WHEA_UNCORRECTABLE_ERROR` BugCheck `0x124`, Arg1 `0x11` or `0x12`)** with zero recovery.

> **Architectural Rule (Hard Requirement for `EpiGpio`):**
> `EpiGpio` MUST implement a **compile-time immutable pin access policy** (`PinPolicy[175]`) enforced at the lowest MMIO wrapper layer BEFORE every single `READ_REGISTER_ULONG` or `WRITE_REGISTER_ULONG`. A denied pin MUST NEVER issue any MMIO read or write — even inside bank-wide sweeps like `QueryActiveInterrupts` or `ReadGpioPinsUsingMask`!

### A.2.1 Definitive Spacewar GPIO Denylist & Risk Classification

| Pin Range | Pin Count | Assignment on Spacewar | Risk Tier | Evidence & Policy |
|---|---:|---|---|---|
| **`56..59`** (`0x38..0x3B`) | 4 | **QUP1 SE6 (`spi@a98000`) — Goodix Fingerprint Secure SPI** | **HARD DENY (Guaranteed XPU SError)** | `[UP]` `sm7325-nothing-spacewar.dts`: `gpio-reserved-ranges = <56 4>;`. `[LIVE]` `spacewar-qup` explicitly excludes QUP1 SE6 (`0x00A98000`) as TZ-locked. **NEVER read or write.** |
| **`2, 34, 61`** (`0x02, 0x22, 0x3D`) | 3 | `goodix_fp@0` power/IRQ/reset (`spacewar.dts` L20394-20396). Note: `GPIO 2` is ALSO referenced by `QPPX` (`\_SB.GIO0` `0x0002` with VendorData `{0x01}` — PCIe0 PERST/CLKREQ muxed differently on A52s vs Spacewar!) | **CONDITIONAL / AUDIT** | `[DTS]` L18884 (`perst-gpio = <0x3c 0x02 0x00>`) AND L20394 (`fp-gpio-power = <0x3c 0x02 0x00>`). `GPIO 34` and `61` are NOT in Windows DSDT — **DENY `34, 61`** by default. Verify `GPIO 2` read safety in Stage 0 `[UNVERIFIED ON LIVE HW]`. |
| **`0..3`** (`0x00..0x03`) | 4 | QUP0 SE0 (`0x00980000`, `status="disabled"` in `spacewar.dts`). `GPIO 2` = `QPPX`, `GPIO 3` = `PCI1.RP1` + `GIO0._AEI` | **PIN-BY-PIN** | `0, 1`: unused/disabled SE0 (deny by default unless Stage 0 probe proves readable). `2, 3`: actively requested by Windows DSDT (`QPPX`, `PCI1.RP1`, `_AEI`). |
| **`12..15`** (`0x0C..0x0F`) | 4 | QUP0 SE3 (`0x0098C000`, `status="disabled"` — often eSE/TZ SPI on QCOM SKU) | **DEFAULT DENY** | Unused in Windows DSDT. `[UNVERIFIED ON LIVE HW]` whether XPU-protected by Nothing TZ. Keep in denylist. |
| **`16..19`** (`0x10..0x13`) | 4 | QUP0 SE4 (`0x00990000`, `status="disabled"`). `GPIO 18` = `enable-gpio`, `GPIO 19` = `nt,hwid gpio_id1` | **DEFAULT DENY** | Unused in Windows DSDT. Keep in denylist unless needed. |
| **`24..27`** (`0x18..0x1B`) | 4 | QUP0 SE6 (`0x00998000`, `status="disabled"`) | **DEFAULT DENY** | Unused in Windows DSDT. `[UNVERIFIED ON LIVE HW]` for TZ ownership. |
| **`32..35`** (`0x20..0x23`) | 4 | QUP1 SE0 (`0x00A80000`, `status="disabled"`). `GPIO 35` (`0x23`) is in `UCS0._CRS` (`QCOM0AA4`) | **PIN-BY-PIN** | `32, 33, 34`: deny (`34` is `fp-gpio-irq`). `35`: requested by `UCS0` (`[DSDT]` L19602) — verify in Stage 0 `[UNVERIFIED ON LIVE HW]`. |
| **`42..43, 45..51`** | 9 | QUP1 SE2/SE3/SE4 (`0x00A88000`, `0x00A8C000`, `0x00A90000` — all `status="disabled"` in `spacewar.dts`, commonly TZ/SSC/eSE SEs on SM7325!) | **DEFAULT DENY** | Unused in Windows DSDT. **High TZ/XPU probability** on SM7325 (QUP1 SE3/SE4 are standard TZ eSE/SSC channels on Qualcomm platforms `[UNVERIFIED ON LIVE HW]`). |
| **`60..63`** (`0x3C..0x3F`) | 4 | QUP1 SE7 (`0x00A9C000`, `status="disabled"`). `61` = `fp-gpio-reset`, `62..63` (`0x3E..0x3F`) in `ADSP.ADCM.AUCD` | **DEFAULT DENY** | `60, 61`: deny (`61` is Goodix FP reset). `62, 63`: ADSP audio codec (only allow if `AUCD` needs them and Stage 0 confirms non-XPU `[UNVERIFIED ON LIVE HW]`). |
| **`116..174`** (unclaimed) | — | Modem RFFE / UIM / GRFC / SSC pins (often MPSS/TZ XPU-owned on Qualcomm phones!) | **DEFAULT DENY** | On Qualcomm SoCs, modem RF/UIM/GRFC pins (e.g. `117..147`) are frequently XPU-locked to MPSS/TZ. **Zero pins `>= 106` are used by any active Windows DSDT consumer on Spacewar!** |

### A.2.2 Spacewar Active Windows Allowlist (Safe-by-Default Strategy)
Instead of probing all 175 pins blindly, **`EpiGpio` MUST use an explicit Allowlist (with Denylist hard-override for `56..59`)**:
- **Already LIVE-PROVEN readable/writable from Windows on Nothing Phone (1) (`[LIVE]`):**
  - `4, 5` (QUP0 SE1 I2C2 — `EpiI2c`)
  - `8, 9` (QUP0 SE2 I2C — `EpiI2c`)
  - `22, 23` (QUP0 SE5 Debug UART — `EpiUart`, `UARD` `GpioInt 0x17`)
  - `28, 29, 30, 31` (QUP0 SE7 BT UART — `EpiUart`, `UAR8` `GpioInt 0x1F`)
  - `36, 37` (QUP1 SE1 NFC I2C — `EpiI2cSpb`)
  - `52, 53, 54, 55` (QUP1 SE5 FT3680 Touch SPI — `FT3680Touch`, `EpiSpi`)
  - `81` (`0x51`, FT3680 Touch INT — `FT3680Touch`, `TlmmProbe`)
  - `105` (`0x69`, FT3680 Touch RESET — `FT3680Touch`, `TlmmProbe`)
- **Active Windows DSDT consumers needing Stage 0 read-only probe confirmation (`[UNVERIFIED ON LIVE HW]`):**
  - `2` (`0x02` — `QPPX`), `3` (`0x03` — `PCI1.RP1` / `GIO0._AEI`), `35` (`0x23` — `UCS0`), `38, 39, 40, 41` (`0x26..0x29` — `NFCD`), `44` (`0x2C` — `GPU0.MON0` panel reset), `83` (`0x53` — `ADSP.ADCM.AUCD`), `85` (`0x55` — `BTH0` BT reset), `91` (`0x5B` — `SDC2`, disabled `_STA=0`).
- **Any pin NOT in the allowlist:**
  - `ConnectIoPins` / `EnableInterrupt` returns `STATUS_ACCESS_DENIED` (or `STATUS_INVALID_PARAMETER`) and logs a one-shot diagnostic event.
  - `QueryActiveInterrupts` ONLY iterates over the `EnabledMask` bitmask passed by `GPIOClx` (which can ONLY contain bits that previously passed `EnableInterrupt` and the allowlist!). **NEVER loop `0..63` unconditionally reading `INTR_STATUS`!** That single invariant guarantees `QueryActiveInterrupts` can NEVER touch an XPU-locked pin.

---

## A.3 Spacewar DSDT `\_SB.GIO0` (`ACPI\QCOM0A0C`) & Complete Consumer Matrix

### A.3.1 Exact DSDT Definition (`DSDT.dsl` L15423–15564)
- **Hardware ID:** `ACPI\QCOM0A0C`, `_UID = 0`, `_SUB = \_SB.PSUB`
- **`_CRS`:**
  1. `Memory32Fixed(ReadWrite, 0x0F100000, 0x00300000)`
  2. `Interrupt(Level, ActiveHigh, Shared) { 0x000000F0 }` (GSI 240 — Bank 0 summary)
  3. `Interrupt(Level, ActiveHigh, Shared) { 0x000000F0 }` (GSI 240 — Bank 1 summary)
  4. `Interrupt(Level, ActiveHigh, Shared) { 0x000000F0 }` (GSI 240 — Bank 2 summary)
  5. `Interrupt(Level, ActiveHigh, Shared) { 0x0000022E }` (GSI 558 — Direct-Connect Bank 3, PDC 76 / GPIO 91)
  6. `Interrupt(Level, ActiveHigh, Shared) { 0x00000228 }` (GSI 552 — Direct-Connect Bank 4, PDC 70 / non-GPIO)
  7. `Interrupt(Level, ActiveHigh, Exclusive) { 0x00000285 }` (GSI 645 — Direct-Connect Bank 5, PDC 128 / GPIO 93)
- **`OFNI` Method:** Returns `Buffer(2) { 0xAF, 0x00 }` (`USHORT` little-endian = **`175`** physical pins). Evaluated by `qcgpio.sys:0x1720` via `IOCTL_ACPI_EVAL_METHOD`.
- **`_REG(Arg0, Arg1)`:** Tracks `GeneralPurposeIO` (`Arg0 == 0x08`) OpRegion availability in `GABL` (used by `NFCD` `MGPE`/`MGFE` ACPI GPIO Field writes!).
- **`_AEI` (ACPI Event Interrupts):**
  - If `SKUV == 1`: `GpioInt(Edge, ActiveHigh, Exclusive, PullDown, 0x01F4, "\_SB.GIO0") { 0x0003 }`
  - Else: `0x0003` AND `GpioInt(Edge, ActiveLow, ExclusiveAndWake, PullUp, 0x0000, "\_SB.GIO0") { 0x0180 }`
  - Handler `_EBD` notifies `\_SB.GPU0` with `0x92`.
- **`_DSM` (`4f248f40-d5e2-499f-834c-27758ea1cd3f`, Microsoft GPIO Controller DSM):**
  - Function 0: `Buffer(1) { 0x03 }` (supports Function 1)
  - Function 1: `Package(1) { 0x0100 }` (tells `GPIOClx` which pin/bank uses ActiveBoth/special interrupt semantics).

### A.3.2 Critical Bank Partitioning & `_CRS` Interrupt Alignment Discovery
`[BIN]` `qcgpio.sys` (`0x1B6C..0x1D54`, `0x5BE0`, `0x2120`) reveals a crucial interaction with `GPIOClx`:
- `GPIOClx` enforces `NumberOfPinsPerBank <= 64`. For `175` physical pins, `phys_banks = (175 >> 6) + 1 = 3`:
  - **Bank 0:** pins `0..63` → `_CRS` Interrupt 0 (GSI `0xF0`)
  - **Bank 1:** pins `64..127` → `_CRS` Interrupt 1 (GSI `0xF0`)
  - **Bank 2:** pins `128..174` (47 pins) → `_CRS` Interrupt 2 (GSI `0xF0`)
- **HOWEVER**, `\_SB.GIO0._CRS` provides **6 Interrupt descriptors**, not 3!
- In `qcgpio.sys`, every extra interrupt `idx >= phys_banks` (`idx = 3, 4, 5`) is matched against its hardcoded 92-entry PDC table by GSI (`0x22E`, `0x228`, `0x285`), and creates a **virtual 64-pin bank** (`Bank 3` starts at pin `0x00C0 = 192`, `Bank 4` at `0x0100 = 256`, `Bank 5` at `0x0140 = 320`), setting `TotalPins = (phys_banks + extra_banks) * 64 = 384` (`0x180`).
  - *Note on `_AEI` pin `0x0180` (`384`):* With 3 physical + 3 extra banks, `TotalPins = 384` (`0..383`), so `_AEI` pin `0x0180` is actually out-of-range (`>= TotalPins`) on stock `qcgpio.sys` too (inherited from A52s DSDT when a 4th direct-connect IRQ was trimmed) and fails cleanly in `EnableInterrupt` without bugchecking!
- **Two clean design options for `EpiGpio` (`[WDK]` `gpioclx.h`):**
  1. **Option 1 (Recommended — Full Compatibility with Unmodified Spacewar DSDT):**
     - Implement `CLIENT_QuerySetControllerInformation` handling **`QueryBankInterruptBindingInformation`** (`[WDK]` `gpioclx.h:350-409`).
     - Report `TotalPins = 384` (6 banks × 64 pins) if direct-connect banks `3..5` are supported (matching `qcgpio.sys` 1:1), **OR** report `TotalPins = 175` (3 banks × 64 pins: `0..63`, `64..127`, `128..174`) and explicitly return `ResourceMapping[0] = 0, ResourceMapping[1] = 1, ResourceMapping[2] = 2` via `QueryBankInterruptBindingInformation` so `GPIOClx` cleanly binds only the 3 summary interrupts (`0xF0`) and ignores extra GSIs (`0x22E`, `0x228`, `0x285`)!
     - **Why Option 1B (`TotalPins = 175` + `QueryBankInterruptBindingInformation`) is cleaner & safer for Stage 1:**
       - `SDC2` (`0x00C0`) has `_STA = 0` (Nothing Phone 1 has no SD card slot).
       - `ADSP.ADCM.AUCD` (`0x0100`) is ADSP 3.5mm jack detect (Nothing Phone 1 has no 3.5mm jack).
       - `_AEI` `0x0180` is already out-of-range in stock `qcgpio.sys`.
       - It **completely eliminates** any need to map GICD (`0x17A00000`) or PDC (`0x0B220000`) MMIO in `EpiGpio`!
       - If any future consumer needs a PDC direct-connect bank (e.g., Bank 3–5), adding virtual banks in Stage 3 is strictly additive.
       - `[UNVERIFIED ON LIVE HW]`: Confirm Windows `GPIOClx` accepts `TotalBanks = 3` when `_CRS` has 6 interrupts and `QueryBankInterruptBindingInformation` maps indices `{0, 1, 2}` (per WDK docs, `QueryBankInterruptBindingInformation` explicitly exists for controllers where `_CRS` interrupt count != bank count).

### A.3.3 Complete Audit of All Windows `\_SB.GIO0` Consumers on Spacewar

| Consumer Device | `_HID` / Driver | `_STA` | Resource Type & Pins | Pull / Trigger / VendorData | Compatibility Requirements for `EpiGpio` |
|---|---|---|---|---|---|
| **`TSC1`** | `FTSX3680` (`FT3680Touch.sys`) | `0x0F` | `GpioInt`: `0x51` (81)<br>`GpioIo`: `0x69` (105, Out), `0x34` (52, Out), `0x35` (53, In), `0x36` (54, Out), `0x37` (55, Out) | `81`: Edge ActiveLow PullUp<br>`105`: PullUp<br>`52..55`: PullNone | **HIGH PRIORITY.** `FT3680Touch` currently bypasses `qcgpio` via direct TLMM MMIO because `qcgpio` failed `WdfInterruptCreate` (`0xC020020F`) and `WRITE_PINS` (`DEVICE_NOT_READY`) on earlier builds, AND PnP rescan re-muxed `52..55` (`FtAutoRestorePins`). With `EpiGpio`, `GpioInt 81` + `GpioIo 105` must work cleanly AND `EpiGpio` MUST NOT touch `52..55` unless `ConnectIoPins` is explicitly called (never reset pin mux on `PrepareController` / `StartController`!). |
| **`UAR8`** | `QCOM0A16` (`EpiUart.sys` / `qcuart7325`) | `0x0B` | `GpioInt`: `0x1F` (31) | Edge, ActiveLow, Exclusive, PullDown | **CRITICAL (Bluetooth).** `EpiUart` calls `WdfInterruptCreate` on `GpioInt 31` for BT RX wake (`spacewar-qup/src/uart/driver.cxx:1112`). Must support `EnableInterrupt`, `DisableInterrupt`, `MaskInterrupts`, `UnmaskInterrupt` without corrupting `FUNC_SEL` when `31` is muxed as UART RX! **WAIT — CRITICAL DETAIL:** Look at `qcgpio.sys:0x25A8`: `qcgpio` **PRESERVES `FUNC_SEL` `[5:2]`** when configuring a pin for interrupt (`ubfx w9, w14, #2, #4` -> writes back the existing `FUNC_SEL`)! If `EpiGpio` overwrote `FUNC_SEL` to `0` on `GPIO 31`, **BT UART RX would break!** `EpiGpio` MUST preserve `FUNC_SEL` on `EnableInterrupt`! |
| **`UARD`** | `QCOM0A16` (`EpiUart.sys` / `qcuart7325`) | `0x0F` | `GpioInt`: `0x17` (23) | Edge, ActiveLow, Exclusive, PullDown | Debug UART RX wake. Same `FUNC_SEL`-preserving rule applies! |
| **`BTH0`** | `QCOM0A6B` (`qcbtuart` / MS BT) | `0x0F` | `GpioIo`: `0x55` (85) | Exclusive, PullDown, IoRestrictionNone | BT reset/enable GPIO (`qcom,bt-reset-gpio`). Standard `ConnectIoPins` + `WriteGpioPins`. |
| **`QPPX`** | `QCOM0A96` (`qcppx7280.sys`) | `0x0F` | `GpioIo`: `0x02` (2) | Shared, PullNone, **VendorData `{0x01}`** | `[BIN]` `qcgpio.sys:0x48F0..0x490C` saves `VendorData[0]` into an internal per-pin byte array (`[ctx+0x20][pin] = VendorData[0]`), then sets pull/OE without failing! `EpiGpio` MUST accept optional `VendorData` on `ConnectIoPins` (do not reject non-NULL `VendorData`). |
| **`GPU0.MON0`** | Display (`Epinephrine` / `qcdxkm`) | `0x0F` | `GpioIo`: `0x2C` (44) | Exclusive, PullUp | Panel reset GPIO (`qcom,platform-reset-gpio`). Standard `GpioIo`. |
| **`NFCD`** | `NXP1001` | `0x0F` (if enabled) | `GpioInt`: `0x29` (41, Level High)<br>`GpioIo`: `0x27` (39), `0x26` (38, `MGPE`), `0x28` (40, `MGFE`) | `PullDefault`, ACPI `GeneralPurposeIO` OpRegion (`\_SB.GIO0.MGPE`/`MGFE`) | `GPIOClx` automatically handles ACPI `GeneralPurposeIO` OpRegion (`_REG(8, 1)`) via standard `ConnectIoPins` / `WriteGpioPins` callbacks! |
| **`UCS0`** | `QCOM0AA4` (`qcusbcucsi7325`) | `0x0F` | `GpioIo`: `0x23` (35) | Exclusive, PullDown | USB-C orientation/CC helper GPIO. |
| **`PCI1.RP1` + `GIO0._AEI`** | PCIe1 / ACPI | `0x00` (`PRP1`) / Active | `GpioInt`: `0x03` (3) | Edge ActiveLow/High, Wake | PCIe1 WAKE# (`_AEI` registers on `GIO0` start; pin `3` must be allowlisted). |
| **`SDC2`** | `QCOM2466` | **`0x00` (Disabled)** | `GpioInt 0xC0`, `GpioIo 0x5B` (91) | Disabled on Spacewar | Not started on Spacewar. |
| **`ADSP.ADCM.AUCD`** | `AUCD\QCOM0A29` | Boot-disabled | `GpioIo 0x53 (83), 0x3E (62), 0x3F (63)`, `GpioInt 0x100` | Audio codec GPIOs | Only active if ADSP audio manually enabled. |
| **Private `qcgpio` Interfaces?** | **NONE!** | — | Verified in `[BIN]` `qcgpio.sys:0x3490` (`EvtDeviceAdd`) | ZERO `WdfDeviceCreateDeviceInterface`, ZERO `WdfDeviceAddQueryInterface`, ZERO symbolic links | Only `CLIENT_ControllerSpecificFunction` (`0x4740` → `0x32C0`), which is a WDTF test-only SW-interrupt flip (`INTR_POL_CTL` toggle). No production Windows driver requires it (`EpiGpio` can omit it or return `STATUS_NOT_IMPLEMENTED`). |

---

## A.4 `EpiGpio.sys` (`GPIOClx` v4) Implementation Blueprint

### A.4.1 Driver Registration & `GPIO_CLIENT_REGISTRATION_PACKET`
Link against `$(KIT)\Lib\$(VER)\km\arm64\msgpioclx.lib` (or `GPIOClx` class bind via `gpioclx.h` / `GPIO_CLX_*`) and declare `Dependencies = GPIOClx0101` + `StartType = SERVICE_BOOT_START (0)` in `EpiGpio.inf` (matching `qcgpio7325.inf`).

```c
GPIO_CLIENT_REGISTRATION_PACKET reg = {};
reg.Version               = GPIO_CLIENT_VERSION; // 4
reg.Size                  = sizeof(GPIO_CLIENT_REGISTRATION_PACKET); // 0xD8
reg.Flags                 = GPIO_CLIENT_REGISTRATION_FLAGS_NONE;
reg.ControllerContextSize = sizeof(EPI_GPIO_CONTEXT);

reg.CLIENT_PrepareController              = EpiGpioPrepareController;
reg.CLIENT_ReleaseController              = EpiGpioReleaseController;
reg.CLIENT_StartController                = EpiGpioStartController;
reg.CLIENT_StopController                 = EpiGpioStopController;
reg.CLIENT_QueryControllerBasicInformation = EpiGpioQueryBasicInfo;
reg.CLIENT_QuerySetControllerInformation  = EpiGpioQuerySetControllerInfo; // Bank->IRQ binding!

reg.CLIENT_EnableInterrupt                = EpiGpioEnableInterrupt;
reg.CLIENT_DisableInterrupt               = EpiGpioDisableInterrupt;
reg.CLIENT_MaskInterrupts                 = EpiGpioMaskInterrupts;
reg.CLIENT_UnmaskInterrupt                = EpiGpioUnmaskInterrupt;
reg.CLIENT_QueryActiveInterrupts          = EpiGpioQueryActiveInterrupts;
reg.CLIENT_ClearActiveInterrupts          = EpiGpioClearActiveInterrupts;
reg.CLIENT_ReconfigureInterrupt           = EpiGpioReconfigureInterrupt;

reg.CLIENT_ConnectIoPins                  = EpiGpioConnectIoPins;
reg.CLIENT_DisconnectIoPins               = EpiGpioDisconnectIoPins;
reg.CLIENT_ReadGpioPinsUsingMask          = EpiGpioReadPinsUsingMask;   // FormatIoRequestsAsMasks = 1
reg.CLIENT_WriteGpioPinsUsingMask         = EpiGpioWritePinsUsingMask;  // FormatIoRequestsAsMasks = 1
```

### A.4.2 Exact `CLIENT_CONTROLLER_BASIC_INFORMATION` Flags
```c
Information->Version             = GPIO_CONTROLLER_BASIC_INFORMATION_VERSION; // 1
Information->Size                = sizeof(CLIENT_CONTROLLER_BASIC_INFORMATION); // 0x10
Information->TotalPins           = 175;   // 3 banks: [0..63], [64..127], [128..174] (validated against OFNI)
Information->NumberOfPinsPerBank = 64;    // Max allowed by GPIOClx
Information->DeviceIdleTimeout   = 0;
Information->Flags.AsULONG       = 0;
Information->Flags.MemoryMappedController          = 1; // DIRQL interrupt callbacks allowed
Information->Flags.ActiveInterruptsAutoClearOnRead = 0; // Explicit write-0 clear via ClearActiveInterrupts
Information->Flags.FormatIoRequestsAsMasks         = 1; // Clean ULONG64 bitmask Read/Write callbacks
Information->Flags.DeviceIdlePowerMgmtSupported    = 0; // TLMM always-on (like qcgpio)
Information->Flags.BankIdlePowerMgmtSupported      = 0;
Information->Flags.EmulateDebouncing               = 1; // Software debounce by GPIOClx (like qcgpio)
Information->Flags.EmulateActiveBoth               = 1; // GPIOClx ActiveBoth emulation (like qcgpio)
Information->Flags.IndependentIoHwSupported        = 1; // TLMM IN_OUT (+0x04) is independent of INTR_CFG/STATUS (+0x08/+0x0C)!
```
> **Note on `FormatIoRequestsAsMasks = 1` vs `0`:** `ReadGpioPinsUsingMask` receives NO explicit pin mask of which pins to read—it returns a 64-bit `PinValues` bitmask for the whole bank! **CRITICAL XPU TRAP:** If `FormatIoRequestsAsMasks = 1`, `ReadGpioPinsUsingMask` MUST ONLY read pins in `(ConnectedIoMask[BankId] & AllowMask[BankId])` (never all 64 pins of a bank!), leaving non-connected/non-allowed bits as `0`! Alternatively, setting `FormatIoRequestsAsMasks = 0` (`CLIENT_ReadGpioPins` / `CLIENT_WriteGpioPins` pin-array mode, just like stock `qcgpio.sys`!) passes the exact `PinNumberTable[]` of requested pins on every call, making accidental reads of unconnected/reserved pins structurally impossible. **RECOMMENDATION: Follow stock `qcgpio.sys` and use `FormatIoRequestsAsMasks = 0` (`CLIENT_ReadGpioPins` / `CLIENT_WriteGpioPins`) for maximum XPU safety**, OR maintain a strict per-bank `ConnectedIoMask[3]` if using mask mode!

### A.4.3 Exact Callback Hardware Specifications

1. **`CLIENT_PrepareController` (`PASSIVE_LEVEL`):**
   - Scan `ResourcesTranslated`: locate exactly one `CmResourceTypeMemory` with `Start == 0x0F100000` and `Length >= 0x00100000` (expected `0x00300000`), and count `CmResourceTypeInterrupt` descriptors (expect `>= 3`, specifically 6 on Spacewar DSDT with the first 3 being GSI `0xF0`).
   - Map `0x0F100000` with `MmMapIoSpaceEx(Start, Length, PAGE_READWRITE | PAGE_NOCACHE)`.
   - Evaluate ACPI `OFNI` via `IOCTL_ACPI_EVAL_METHOD` on PDO target; verify `PinCount == 175` (default to `175` if `OFNI` absent, refuse if `> 175`).
   - **DO NOT touch any TLMM pin registers in `PrepareController` or `StartController`!** Leave UEFI/bootloader/QUP pin muxing completely undisturbed until a client explicitly connects a pin.
2. **`CLIENT_QuerySetControllerInformation` (`PASSIVE_LEVEL`):**
   - Handle `QueryBankInterruptBindingInformation`:
     - Verify `InputBuffer->BankInterruptBinding.TotalBanks == 3`.
     - Scan `ResourcesRaw` / `ResourcesTranslated` for the 3 summary interrupt indices (GSI `0xF0`, indices `0, 1, 2`) and write `OutputBuffer->BankInterruptBinding.ResourceMapping[0..2] = {0, 1, 2}`.
     - Return `STATUS_SUCCESS`.
   - For all other `RequestType` values, return `STATUS_NOT_SUPPORTED`.
3. **`CLIENT_ConnectIoPins` (`PASSIVE_LEVEL`):**
   - For each `relPin` in `PinNumberTable[0..PinCount-1]`:
     - `pin = BankId * 64 + relPin`.
     - Check `IsPinAllowed(pin)` (hard-reject `56..59`, `>= 175`, or non-allowlisted pin with `STATUS_ACCESS_DENIED`).
     - Acquire per-bank spinlock / interrupt lock if needed (`TLMM_GPIO_CFG` is shared between IO pull/OE and `EnableInterrupt` pull).
     - Read `ctl = READ_REGISTER_ULONG(PIN_CFG(pin))`.
     - Set `FUNC_SEL[5:2] = 0` (GPIO) **only for `ConnectIoPins`** (never for `EnableInterrupt`!).
     - Set `GPIO_OE[9] = (ConnectMode == ConnectModeOutput) ? 1 : 0`.
     - Map `PullConfiguration`:
       - `GPIO_PIN_PULL_CONFIGURATION_PULLUP (1)` → `3`
       - `GPIO_PIN_PULL_CONFIGURATION_PULLDOWN (2)` → `1`
       - `GPIO_PIN_PULL_CONFIGURATION_NONE (3)` → `0`
       - `GPIO_PIN_PULL_CONFIGURATION_DEFAULT (0)` → preserve existing `ctl[1:0]`!
     - If `DriveStrength != 0`, map mA (in 100ths of mA: `200`→`0 (2mA)` .. `1600`→`7 (16mA)` via `clamp((DriveStrength/200)-1, 0, 7)`).
     - **eGPIO Preservation (`[BIN]` `qcgpio.sys:0x25E0`):** If `ctl & (1u << 11)` (`EGPIO_PRESENT`), set `ctl |= (1u << 12)` (`EGPIO_ENABLE`).
     - `WRITE_REGISTER_ULONG(PIN_CFG(pin), ctl)` + `KeMemoryBarrier()`.
4. **`CLIENT_DisconnectIoPins` (`PASSIVE_LEVEL`):**
   - If `DisconnectFlags.PreserveConfiguration == 1`: do nothing to hardware.
   - Else: optionally leave `FUNC_SEL` untouched and clear `GPIO_OE` only if pin was output (conservative; avoids glitching shared rails or BT reset on suspend).
5. **`CLIENT_ReadGpioPins` / `CLIENT_WriteGpioPins` (or `...UsingMask`):**
   - **Read:** For each allowed pin, read `io = READ_REGISTER_ULONG(PIN_IO(pin))`. If `Flags.WriteConfiguredPins == 1`, return `(io >> 1) & 1` (`GPIO_OUT`); else return `io & 1` (`GPIO_IN`).
   - **Write:** For each allowed pin, read-modify-write `PIN_IO(pin)` bit 1 (`GPIO_OUT`), keeping `PIN_CFG` untouched.
6. **`CLIENT_EnableInterrupt` (`PASSIVE_LEVEL`):**
   - `pin = BankId * 64 + PinNumber`. Enforce `IsPinAllowed(pin)`.
   - Acquire `GPIO_CLX_AcquireInterruptLock(Context, BankId)`.
   - **Step 1 — Configure pad without clobbering `FUNC_SEL`:** Read `PIN_CFG(pin)`. Set `GPIO_OE = 0` (input), apply `PullConfiguration` if not `DEFAULT`, set `EGPIO_ENABLE` if `EGPIO_PRESENT`, **PRESERVE `FUNC_SEL[5:2]`** (so UART RX wake pins `23, 31` keep their QUP UART mux!).
   - **Step 2 — Clear any stale latched status:** `WRITE_REGISTER_ULONG(PIN_INTR_STATUS(pin), 0)`.
   - **Step 3 — Program `PIN_INTR_CFG(pin)`:**
     - `TARGET_PROC[7:5] = 3` (`0x60`, APPS/KPSS)
     - `DIR_CONN_EN[8] = 0` (route via summary IRQ GSI `240`)
     - `INTR_RAW_STATUS_EN[4] = 1`
     - `INTR_DECT_CTL[3:2]`:
       - `LevelSensitive`: `0b00` (`0x00`), `INTR_POL_CTL[1] = (Polarity == InterruptActiveLow) ? 0 : 1`
       - `Latched` (Edge): `Polarity == InterruptActiveHigh` → `DECT=0b01` (`0x04`), `POL=1` (`0x02`); `Polarity == InterruptActiveLow` → `DECT=0b10` (`0x08`) or `DECT=0b01, POL=0` (`0x04`, matching `[BIN]` `qcgpio.sys:0x2B74..0x2B8C`!); `InterruptActiveBoth` → handled by `EmulateActiveBoth=1` (or `DECT=0b11`).
     - `INTR_ENABLE[0] = 1`
     - Write `PIN_INTR_CFG(pin)` + `dsb sy`.
   - Record bit `PinNumber` in `SoftwareEnabledMask[BankId]`.
   - Release `GPIO_CLX_ReleaseInterruptLock(Context, BankId)`.
7. **`CLIENT_DisableInterrupt` (`PASSIVE_LEVEL`):**
   - Acquire interrupt lock, clear `INTR_ENABLE[0]` and `INTR_RAW_STATUS_EN[4]` in `PIN_INTR_CFG(pin)` (optionally set `TARGET_PROC = 7` none), write `0` to `PIN_INTR_STATUS(pin)`, clear bit in `SoftwareEnabledMask[BankId]`, release lock.
8. **`CLIENT_MaskInterrupts` (`DIRQL`):**
   - For each set bit `b` in `PinMask` (using `_BitScanForward64`), validate `IsPinAllowed(pin)`, read-modify-write `PIN_INTR_CFG(pin) &= ~1u` (clear `INTR_ENABLE`), leaving `INTR_RAW_STATUS_EN` intact for edge-triggered interrupts so edges during mask are not lost. Set `FailedMask = 0`.
9. **`CLIENT_UnmaskInterrupt` (`DIRQL`):**
   - Validate `IsPinAllowed(pin)`. Read-modify-write `PIN_INTR_CFG(pin) |= 1u` (`INTR_ENABLE = 1`).
10. **`CLIENT_QueryActiveInterrupts` (`DIRQL`):**
    - `ActiveMask = 0`.
    - Iterate ONLY over set bits `b` in `QueryActiveParameters->EnabledMask & AllowMask[BankId]`!
    - For each bit `b`: if `(READ_REGISTER_ULONG(PIN_INTR_STATUS(BankId*64 + b)) & 1u) != 0`, set bit `b` in `ActiveMask`.
    - **O(active enabled pins) — typically 1–5 MMIO reads per ISR, ZERO possibility of touching reserved/XPU pins!**
11. **`CLIENT_ClearActiveInterrupts` (`DIRQL`):**
    - Iterate over set bits `b` in `ClearActiveMask & AllowMask[BankId]`.
    - Write `WRITE_REGISTER_ULONG(PIN_INTR_STATUS(BankId*64 + b), 0)` (write-0-to-clear!). Set `FailedClearMask = 0`.
12. **`CLIENT_ReconfigureInterrupt` (`DIRQL`):**
    - Called by `GPIOClx` during `EmulateActiveBoth` edge flipping!
    - Validate `IsPinAllowed(pin)`. Temporarily clear `INTR_ENABLE`, update `INTR_DECT_CTL` & `INTR_POL_CTL` per new `(InterruptMode, Polarity)`, clear `INTR_STATUS = 0`, re-enable `INTR_ENABLE = 1`.

---

# Part B — SPMI PMIC Arbiter v5 (`EpiSpmi` + `EpiPmic` + `EpiPmicGpio`)

## B.1 SM7325 SPMI PMIC Arbiter v5 Hardware Map

Proven live on Nothing Phone (1) (`[LIVE]` `spacewar-haptics` v1.0.0.2, `spacewar-camera` `EpiFlash` v1.0.0.1) and cross-verified against `[DTS]` `spacewar.dts` L3125–4101, `[DSDT]` `\_SB.SPMI`, `[BIN]` `qcspmi7325.sys`, and `[UP]` `drivers/spmi/spmi-pmic-arb.c`:

### B.1.1 Physical Regions (Single Contiguous ACPI `_CRS` Window)
`\_SB.SPMI._CRS` supplies a single `Memory32Fixed` covering all five sub-regions:
**ACPI Base: `0x0C400000`, Length: `0x02800000` (`0x0C400000 .. 0x0EBFFFFF`)**.

| DT `reg-name` | Physical Base | Offset from `0x0C400000` | Size | Purpose & Mapping Strategy |
|---|---:|---:|---:|---|
| **`cnfg`** | `0x0C40A000` | `+0x0000A000` | `0x00026000` | `PMIC_ARB_OWNERSHIP_TABLE[apid]` at **`cnfg + 0x700 + 4 * apid`** (`[2:0] = Owner EE`). Read-only discovery! |
| **`core`** | `0x0C440000` | `+0x00040000` | `0x00001100` | `+0x000` `PMIC_ARB_VERSION` (`[LIVE]`: **`0x50020000`**, nibble `[31:28] == 5`);<br>`+0x900 + 4 * apid` `PMIC_ARB_APID_MAP[apid]` (`apid = 0..511`): `[19:8] = PPID (SID<<8 | PID)`, `[24] = IRQ_OWNER`. |
| **`chnls`** | `0x0C600000` | `+0x00200000` | `0x02000000` | Per-APID **Write & IRQ Control** channel (`stride = 0x10000`, 512 APIDs × 64 KiB = 32 MiB):<br>`+0x0000` `CMD`, `+0x0008` `STATUS`, `+0x0010` `WDATA0`, `+0x0014` `WDATA1`, `+0x0018` `RDATA0`, `+0x001C` `RDATA1`,<br>`+0x0100` `ACC_ENABLE` (`[0]=1` enables IRQ accumulation into `intr`),<br>`+0x0104` `IRQ_STATUS` (`[7:0]` per-peripheral 8-bit IRQ pending),<br>`+0x0108` `IRQ_CLEAR` (`[7:0]` W1C per-peripheral IRQ clear). **ONLY map/write pages where `OwnerEE == 0`!** |
| **`obsrvr`** | `0x0E600000` | `+0x02200000` | `0x00100000` | Per-EE Per-APID **Read-Only Observer** channel at **`obsrvr + EE * 0x10000 + apid * 0x80`** (`EE=0`: `0x0E600000 + apid * 0x80`):<br>`+0x00` `CMD`, `+0x08` `STATUS`, `+0x18` `RDATA0`, `+0x1C` `RDATA1`. Hardware prevents PMIC writes through `obsrvr`; safe to read even non-EE0 peripherals (e.g. `HAP_BOOST` APID 40 owned by EE3 `[LIVE]`). |
| **`intr`** | `0x0E700000` | `+0x02300000` | `0x000A0000` | **`SPMI_PIC_OWNERm_ACC_STATUSn`** at **`intr + EE * 0x10000 + 4 * n`** (`n = 0..15`, 16 × 32-bit words = 512 APID bits). Bit `apid % 32` of word `apid / 32` is `1` when APID `apid` has an active unmasked peripheral interrupt! |

> **Virtual Memory & XPU Safety Tip:** `qcspmi7325.sys` maps the entire 40 MiB `0x0C400000..0x0EBFFFFF` window at once, which puts non-EE0 `chnls` pages in kernel VA space. **`EpiSpmi` should map ONLY:**
> 1. `core` (`0x0C440000`, `0x2000`), `cnfg` (`0x0C40A000`, `0x1000`), `obsrvr[EE=0]` (`0x0E600000`, `0x10000` — covers all 512 APIDs × `0x80` = 64 KiB!), `intr[EE=0]` (`0x0E700000`, `0x1000` — 16 words = 64 bytes!), and
> 2. **Per-APID 4 KiB page mappings in `chnls` (`0x0C600000 + apid * 0x10000`, `0x1000`) ONLY for APIDs verified as `OwnerEE == 0` (APPS) AND not excluded by external owner reservation!**
> This makes writing to a TZ/AOP/ADSP/MODEM-owned APID (`EE != 0`) **architecturally impossible** (no page table entry exists!).

### B.1.2 SPMI Command & Transaction Mechanics (`[LIVE]` `spacewar-haptics/src/core/spmi_arb.hxx`)
- **Command Word (`+0x00` `CMD`):**
  ```c
  CMD = (opcode << 27) | ((reg_offset & 0xFF) << 4) | ((byte_count - 1) & 0x7);
  // opcode 0 = Extended Register Write Long (chnls only)
  // opcode 1 = Extended Register Read Long  (obsrvr only)
  // byte_count = 1..8 (chunks >8 bytes split in software; offset wraps inside 256-byte peripheral!)
  ```
- **Status Register (`+0x08` `STATUS`):**
  - Bit 0 (`0x01`): `DONE`
  - Bit 1 (`0x02`): `FAILURE` (SPMI bus NACK / parity error)
  - Bit 2 (`0x04`): `DENIED` (XPU / EE ownership violation)
  - Bit 3 (`0x08`): `DROPPED` (arbiter dropped transaction)
  - `0xFFFFFFFF`: dead bus / unclocked / bus fault
- **Transaction Sequence (under single bus `WDFSPINLOCK`):**
  - **Read (`obsrvr`):** Write `CMD(1, off, n)` → poll `STATUS` with `KeStallExecutionProcessor(1)` up to `400..1000 µs` until `DONE` → check `DENIED|FAILURE|DROPPED` → read `RDATA0` (`+0x18`) and if `n > 4`, `RDATA1` (`+0x1C`).
  - **Write (`chnls`, ONLY if `OwnerEE[apid] == 0`):** Write `WDATA0` (`+0x10`) and if `n > 4`, `WDATA1` (`+0x14`) → write `CMD(0, off, n)` → poll `STATUS` until `DONE`.
- **SPMI Interrupt (`periph_irq`):**
  - `[DTS]` `interrupts-extended = <&pdc 1 IRQ_TYPE_LEVEL_HIGH>` → PDC 1 = GIC SPI `481` (`0x1E1`) → **ACPI GSI `513` (`0x00000201`)** (`[DSDT]` `\_SB.PM01._CRS`!).
  - **Crucial Architectural Detail:** In Windows DSDT, GSI `0x201` is attached to **`\_SB.PM01`** (`qcpmicgpio7325.sys`), NOT `\_SB.SPMI` (`qcspmi7325.sys`)! `PM01` handles GSI `0x201` via `GPIOClx` (`PASSIVE_LEVEL` off-SoC ISR) and calls into `qcspmi7325.sys` direct-call interface slots `+0x40..+0x68` to read `SPMI_PIC_OWNER0_ACC_STATUS[0..15]`, read `IRQ_STATUS`, enable `ACC_ENABLE`, and write `IRQ_CLEAR`!

### B.1.3 Exact Nothing Phone (1) PMIC7 Single-SID Topology (`[DTS]` + `[DSDT]` `PMIC.PMCF`)
Unlike older dual-SID PMICs (PMIC5), SM7325 uses **PMIC7 single-SID chips** (one USID per PMIC; confirmed by `PMIC.PMCF` `{0,0x10}, {1,0x10}, {2,0x10}, {3,0x10}, {4,0x10}` and `spacewar.dts` L3140–4100):

| USID (SID) | PMIC Chip | Key Peripherals (`PID << 8`) | Known APIDs / Ownership | Windows Consumers on Spacewar |
|---:|---|---|---|---|
| **`0`** | **PMK8350** | `0x0800` `pon_pbs`, `0x1300` `pon_hlos` (`kpdpwr` bit 7, `resin` bit 6), `0x3100` `vadc`, `0x3400` `adc_tm`, `0x6100/6200` `rtc/alarm`, `0x7100..9D00` `sdam`, `0xB000` `pmk8350-gpio` | `[UNVERIFIED ON LIVE HW]` (APIDs discovered dynamically from `core+0x900`) | `BTNS` (Power `0x07`, Vol- `0x06`), `ADC1` (`VUSR 0x031`, `VBTM 0x034`), `PRTC`/`PMAP`, `PM01` |
| **`1`** | **PM7325** | `0x0A00` `temp-alarm`, `0x8800` `pm7325-gpio` (GPIO1..GPIO9 at `0x8800..0x9000`; **GPIO6 = `0x8D00` = `key_vol_up`**), Regulators (`S1..S8`, `L1..L19` — AOP/RPMh owned!) | `[UNVERIFIED ON LIVE HW]` (Regulators are AOP/EE!=0; GPIOs/temp-alarm expected EE0) | `BTNS` (Vol+ `0xC6` = GPIO6), `TZ15` (`0xC0`), `PM01` |
| **`2`** | **PM8350C** | `0x0A00` `temp-alarm`, `0x4700` `bcl-v5`, `0x8800` `pm8350c-gpio` (GPIO1..9; GPIO3/4 = `pm8008i/j_reset`), `0xE800/EB00` `lpg`, **`0xEE00` `flash_led`**, `0xEF00` `tri-led`, Regulators (`S1..S10`, `BOB`, `L1..L13` — AOP owned!) | **`0x2EE` = APID 152, EE0 (`[LIVE]` `EpiFlash`)**; LDOs AOP-owned | `BCL1` (`0x108..0x10B`), `TZ16` (`0x100`), **`EpiFlash`** (`0x2EE`, coexists!) |
| **`3`** | **PM8350B** | `0x0A00` `temp-alarm`, `0x1900` `pbs`, `0x4700` `bcl-v5`, `0x8800` `pm8350b-gpio` (GPIO1..8), **`0xF000` `HAP_CFG`, `0xF100` `HAP_PTN`, `0xF200` `HAP_BOOST`**, `0xF900` `amoled-ecm` | **`0x3F0` = APID 161 EE0, `0x3F1` = APID 162 EE0, `0x3F2` = APID 40 EE3 (`[LIVE]` `EpiHaptics`)** | `BCL1` (`0x160..0x163`), **`EpiHaptics`** (`0x3F0..0x3F2`, coexists!) |
| **`4`** | **PMR735A** | `0x0A00` `temp-alarm`, `0x8800` `pmr735a-gpio` | `[UNVERIFIED ON LIVE HW]` | `TZ18` (`0x180`) |

> **EE0 Ownership Invariant (Never Violate):**
> On SM7325, some PPIDs have **multiple APIDs** in `core+0x900` (one per EE), while other PPIDs (like `HAP_BOOST` `0x3F2` = APID 40, EE 3, or RPMh-managed regulators/VRM, or TZ/ADSP-owned peripherals) have **NO EE0 APID**.
> - **Writes & IRQ Acc Control (`chnls`):** Allowed ONLY on an APID where `OwnerEE(cnfg+0x700+4*apid) == 0`. If multiple APIDs match a PPID, select the unique one with `OwnerEE == 0` (matching `[UP]` `spmi-pmic-arb.c`). If zero APIDs have `OwnerEE == 0`, **refuse writes with `DENIED` without touching `chnls` MMIO!**
> - **Reads (`obsrvr`):** Always use `obsrvr + 0 * 0x10000 + apid * 0x80`, which is safe even for non-EE0 APIDs (proven `[LIVE]` for `HAP_BOOST` EE3).

---

## B.2 Stock Qualcomm Windows PMIC Stack Contracts (`[BIN]` Ground Truth)

Binary scan across the entire `woa-kodiak\Drivers` tree proved that **ONLY FIVE stock `.sys` binaries** participate in the SPMI/PMIC stack:

```
┌────────────────────────────────────────────────────────────────────────────┐
│ ACPI\QCOM0A0B (\_SB.SPMI)  — qcspmi7325.sys   (Boot-Start, LoadOrder=Filter)│
│  • \Device\Spmi (\SUPERUSER [max 3 opens] & \<16-hex-ResHub-ConnId>)       │
│  • Device Interface GUID: {a44da282-4b15-4271-82c3-a69a08119097}           │
│  • Query Interface GUID:  {72c96e71-eb2d-48e3-99ac-9894a59f9c4c} (0x70 B)  │
│  • IOCTLs: 0x85B5240C (Read), 0x85B52410 (Write), 0x85B52414 (RMW),        │
│            0x85B52418 (PPID update), 0x85B52223 (Internal QI bind)         │
└───────────────┬───────────────────────────────┬────────────────────────────┘
                │ SUPERUSER + QI                │ SUPERUSER + QI            │ ResHub ConnId
                ▼                               ▼                           ▼
┌──────────────────────────────┐  ┌─────────────────────────────┐  ┌─────────────────────────┐
│ ACPI\QCOM0A2B (\_SB.PMIC)    │  │ ACPI\QCOM0A2D (\_SB.PM01)   │  │ ACPI\QCOM0A11 (\_SB.ADC1)│
│ qcpmic7325.sys (Boot-Start)  │  │ qcpmicgpio7325.sys (GPIOClx)│  │ qcadc7325.sys           │
│  • \DosDevices\Global\       │  │  • Owns GSI 0x201 (periph)  │  │  • VUSR(0x031) VBTM(034)│
│    QCOMPMIC                  │  │  • 1024 virtual pins (16×64)│  │  • PM01 GpioInt 0x20/28 │
│  • IOCTL DevTypes 0x8002..35 │  │  • Serves BTNS, BCL1, ADC1, │  │  • \??\QCOM_ADC         │
└──────────────┬───────────────┘  │    TZ15/16/18, (PML0 off)   │  └─────────────────────────┘
               │ \QCOMPMIC        └─────────────────────────────┘
               ▼
┌──────────────────────────────┐
│ ACPI\QCOM0A2C (\_SB.PMAP)    │   Coexisting Independent Drivers (Direct Arbiter v5):
│ QcPmicApps7325.sys           │   • EpiHaptics.sys -> PPIDs 0x3F0 (APID 161), 0x3F1 (162), 0x3F2 (40 RO)
│  • \DosDevices\Global\       │   • EpiFlash.sys   -> PPID  0x2EE (APID 152)
│    QCOMPMICAPPS (DMF dumps)  │   (Neither conflicts with PMIC/PM01/ADC1 while HWN1 & FLSH stay disabled!)
└──────────────────────────────┘
```

### B.2.1 Exact `qcspmi7325.sys` ABI (`EpiSpmi.sys` Drop-In Contract)
To allow **staged, independent replacement** of `qcspmi7325.sys` FIRST (while stock `qcpmic7325.sys`, `qcpmicgpio7325.sys`, and `qcadc7325.sys` continue running unchanged!), `EpiSpmi.sys` MUST implement the exact contract proven in `[BIN]` `report_spmi_read.md` & `qcspmi.asm`:

1. **`SPMI.CONF` ACPI Evaluation (`DSDT.dsl` L15409):**
   - 26-byte big-endian descriptor: `[0]=OwnerEE (0)`, `[3..4]=maxApid (0x01FF)`, `[6..7]=numChannels (0x0200)`, `[14]=numAccWords (0x10 = 16)`, `[17]=numControllers (1)`, `[18..21]=physBase (0x0C400000)`, `[22..25]=physLen (0x02800000)`. Cross-check against `_CRS`!
2. **Symbolic Link & Device Interface:**
   - Symbolic link: `\Device\Spmi` (so `\Device\Spmi\SUPERUSER` and `\Device\Spmi\<16-hex-ConnId>` arrive in `EvtDeviceFileCreate`).
   - Device interface GUID: `{a44da282-4b15-4271-82c3-a69a08119097}` (no reference string).
3. **File Create Modes (`EvtDeviceFileCreate`):**
   - **`\SUPERUSER` (case-insensitive):** Allow concurrent opens (bump limit from stock's fragile `3` to `>= 8` so diagnostic tools + `EpiPmic` + `EpiPmicGpio` + `EpiHaptics`/`EpiFlash` never starve!). Address format: `(SID[3:0] << 16) | (PID[7:0] << 8) | Offset[7:0]`.
   - **`\<16-hex-digits>` (Resource Hub Connection ID — used by `qcadc7325.sys`!):** Open `\Device\RESOURCE_HUB`, send IOCTL `0x2AC000` (`IOCTL_RH_QUERY_CONNECTION_PROPERTIES`) to retrieve the `ACPI_SPMI` vendor serial bus descriptor (`VUSR`: `SID=0, PID=0x31`; `VBTM`: `SID=0, PID=0x34` at bytes `+0x0F` / `+0x10`), bind client strictly to that single `(SID, PID)` (ignoring upper address bits on I/O).
4. **IOCTL Contract (`EvtIoDeviceControl`):**
   - `0x85B5240C` (**Read**): In `{ULONG Priority; ULONG Address; ULONG ByteCount;}` (≥12 B) → Out `UCHAR[ByteCount]`.
   - `0x85B52410` (**Write**): In `{ULONG Priority; ULONG Address; ULONG ByteCount; UCHAR Data[];}` → Out none. **Enforce `OwnerEE == 0` and non-reserved APID!**
   - `0x85B52414` (**RMW**): In `{ULONG Priority; ULONG Address; ULONG ByteCount==1; UCHAR Data; UCHAR Mask;}` → Out optional 1 B. Atomic under bus spinlock!
   - `0x85B52418` (**PPID Table Update**, superuser-only): Return `STATUS_SUCCESS` (no-op / validate against hardware `APID_MAP`) or `STATUS_NOT_SUPPORTED` for non-superuser.
   - `0x85B52223` (`METHOD_NEITHER`, internal): Binds the `0x70`-byte direct-call interface to `WDFFILEOBJECT`.
5. **Direct-Call Query Interface (`{72c96e71-eb2d-48e3-99ac-9894a59f9c4c}`, Size `0x70`, Version `1`):**
   - `+0x00` `Size (0x70)`, `+0x02` `Version (1)`, `+0x08` `Context`, `+0x10` `InterfaceReference`, `+0x18` `InterfaceDereference`, `+0x20` `Client (WDFFILEOBJECT)`
   - `+0x28` `Read(client, prio, addr, buf, n, ULONG* xfer) -> uint32_t` (0 = OK)
   - `+0x30` `Write(client, prio, addr, buf, n) -> uint32_t`
   - `+0x38` `ReadModifyWrite(client, prio, addr, data, mask, UCHAR* out) -> uint32_t`
   - `+0x40` `EnableInterruptAcc(client, ppid)` → sets bit 0 of `chnls + apid*0x10000 + 0x100` (`ACC_ENABLE`) (`[BIN]` `qcspmi:0x21D0 → 0x7460`)
   - `+0x48` `DisableInterruptAcc(client, ppid)` → clears bit 0 of `ACC_ENABLE` (`[BIN]` `qcspmi:0x23B0 → 0x7460(en=0)`)
   - `+0x50` / `+0x58` `ClearInterrupt(client, ppid, mask8)` / `GetInterruptStatus(client, ppid, UCHAR* sts)` → `chnls + apid*0x10000 + 0x108` (`IRQ_CLEAR`) / `+0x104` (`IRQ_STATUS`) (`[BIN]` `qcspmi:0x7550`)
   - `+0x60` / `+0x68` `ReadAccStatus` / `NextPendingInterrupt` → scans `intr + EE*0x10000 + 4*word` (`0..15`) (`[BIN]` `qcspmi:0x7600`)
   - `[UNVERIFIED ON LIVE HW]`: Exact argument order of slots `+0x50..+0x68` should be 1:1 verified against `qcspmi.asm` RVAs `0x2590`, `0x2770`, `0x2950`, `0x2B40` before Stage 1 drop-in test with stock `qcpmicgpio7325.sys`.

---

## B.3 `EpiPmicGpio.sys` (`GPIOClx` Off-SoC Model for `ACPI\QCOM0A2D` `\_SB.PM01`)

### B.3.1 `GPIOClx` Off-SoC Configuration (`[BIN]` `qcpmicgpio7325.sys:0x1EB60` & `[WDK]` `gpioclx.h`)
Because PMIC peripherals sit behind the SPMI bus (and can invoke `WdfIoTarget` / spinlock-protected SPMI transactions), `EpiPmicGpio` registers as an **Off-SoC `GPIOClx` client**:

```c
Information->Version             = GPIO_CONTROLLER_BASIC_INFORMATION_VERSION; // 1
Information->Size                = sizeof(CLIENT_CONTROLLER_BASIC_INFORMATION);
Information->TotalPins           = 0x400; // 1024 virtual pins (16 banks x 64 pins), matching DSDT pin IDs!
Information->NumberOfPinsPerBank = 64;
Information->Flags.MemoryMappedController          = 0; // CRITICAL: Off-SoC -> ALL callbacks run at PASSIVE_LEVEL!
Information->Flags.ActiveInterruptsAutoClearOnRead = 0; // Clear via ClearActiveInterrupts
Information->Flags.FormatIoRequestsAsMasks         = 0; // Pin-array mode (avoid reading unmapped pins!)
Information->Flags.EmulateDebouncing               = 1; // GPIOClx SW debounce
Information->Flags.EmulateActiveBoth               = 0; // PMIC7 INT_POLARITY_HIGH + INT_POLARITY_LOW support native ActiveBoth!
```
- **Single Shared Interrupt (`GSI 0x0201`):** Because `MemoryMappedController == 0`, `GPIOClx` connects the single `\_SB.PM01._CRS` interrupt (`0x0201` = SPMI `periph_irq`, Level ActiveHigh Shared) and dispatches `QueryActiveInterrupts` / `ClearActiveInterrupts` / `MaskInterrupts` / `UnmaskInterrupt` at **`PASSIVE_LEVEL`** on a `GPIOClx` worker thread across all 16 banks!

### B.3.2 Exact `\_SB.PM01` Virtual Pin Mapping Table (Spacewar DSDT Ground Truth)
Extracted directly from `[BIN]` `qcpmicgpio7325.sys` static table at `VA 0x192D0` (`12 B/entry`, verified against every single pin in `DSDT.dsl`):

| `PM01` Pin ID | Bank:Pin | SID | PMIC | PID | IRQ Bit | `is_gpio` | Spacewar DSDT Consumer & Role |
|---:|---|---:|---|---:|---:|---:|---|
| **`0x0006`** | B0:6 | `0` | PMK8350 | `0x13` (`pon_hlos`) | `6` | `0` | **`BTNS` — Volume Down (`RESIN`, Usage `0x0C/0xEA`)** |
| **`0x0007`** | B0:7 | `0` | PMK8350 | `0x13` (`pon_hlos`) | `7` | `0` | **`BTNS` — Power Button (`KPDPWR`, Usage `0x01/0x81`, Wake)** |
| **`0x0020`** | B0:32 | `0` | PMK8350 | `0x31` (`vadc`) | `0` | `0` | **`ADC1` — VADC EOC IRQ** (VendorData `{0x02}`) |
| **`0x0028`** | B0:40 | `0` | PMK8350 | `0x34` (`adc_tm`) | `0` | `0` | **`ADC1` — ADC_TM Thermal IRQ** (VendorData `{0x02}`) |
| `0x0040` | B1:0 | `0` | PMK8350 | `0x62` (`rtc_alarm`) | `1` | `0` | RTC Alarm IRQ (unused unless RTC alarm enabled) |
| `0x00B1` | B2:49 | `0` | PMK8350 | `0xB2` (GPIO3) | `0` | `1` | PMK8350 GPIO3 |
| **`0x00C0`** | B3:0 | `1` | PM7325 | `0x0A` (`temp-alarm`) | `0` | `0` | **`TZ15` Thermal Zone IRQ** |
| `0x00C1..0x00C9` | B3:1..9 | `1` | PM7325 | `0x88..0x90` | `0` | `1` | PM7325 GPIOs 1..9 (**`0x00C6` = `PID 0x8D` = GPIO6 = `BTNS` Volume Up, Usage `0x0C/0xE9`!**) |
| **`0x0100`** | B4:0 | `2` | PM8350C | `0x0A` (`temp-alarm`) | `0` | `0` | **`TZ16` Thermal Zone IRQ** |
| **`0x0108..0x010B`** | B4:8..11 | `2` | PM8350C | `0x47` (`bcl-v5`) | `0..3` | `0` | **`BCL1` — `PM3_BCLBIG_LVL0..BAN`** |
| `0x0110..0x0118` | B4:16..24 | `2` | PM8350C | `0x88..0x90` | `0` | `1` | PM8350C GPIOs 1..9 (`0x0112`=GPIO3, `0x0113`=GPIO4 for `PML0`, `_STA=0`) |
| `0x0128..0x012E` | B4:40..46 | `2` | PM8350C | `0xEE` (`flash_led`) | `0..6` | `0` | **RESERVED FOR `EpiFlash` — DO NOT ENABLE IN `EpiPmicGpio`!** |
| `0x0140` | B5:0 | `3` | PM8350B | `0x0A` (`temp-alarm`) | `0` | `0` | PM8350B temp-alarm |
| `0x0148..0x014F` | B5:8..15 | `3` | PM8350B | `0x88..0x8F` | `0` | `1` | PM8350B GPIOs 1..8 |
| **`0x0160..0x0163`** | B5:32..35 | `3` | PM8350B | `0x47` (`bcl-v5`) | `0..3` | `0` | **`BCL1` — `PM4_BCLBIG_LVL0..BAN`** |
| **`0x0180`** | B6:0 | `4` | PMR735A | `0x0A` (`temp-alarm`) | `0` | `0` | **`TZ18` Thermal Zone IRQ** |

### B.3.3 PMIC7 Peripheral Interrupt & GPIO Register Map (`[UP]` `pinctrl-spmi-gpio.c`)
Every PMIC7 peripheral (`0x100`-byte SPMI register block at `(SID, PID)`) uses the uniform Qualcomm SPMI interrupt & LV/MV GPIO layout:

| Offset | Register | Semantics |
|---:|---|---|
| `+0x04/+0x05` | `PERPH_TYPE` / `PERPH_SUBTYPE` | GPIO: `TYPE = 0x10`, `SUBTYPE = 0x10` (LV) or `0x11` (MV). Used as pre-flight identity check before any write! |
| `+0x08` | `STATUS1` | Bit 0: real-time digital input level (`GPIO_IN`) for `is_gpio=1` pins! |
| **`+0x10`** | **`INT_RT_STS`** | Real-time status bits `[7:0]` (bit `irq_bit` = current pressed/active state for PON `kpdpwr`/`resin` & GPIOs!) |
| **`+0x11`** | **`INT_SET_TYPE`** | `0 = Level`, `1 = Edge` (per bit `[7:0]`) |
| **`+0x12`** | **`INT_POLARITY_HIGH`** | `1 = Rising Edge / Active High` (set BOTH `+0x12` and `+0x13` for native `ActiveBoth`!) |
| **`+0x13`** | **`INT_POLARITY_LOW`** | `1 = Falling Edge / Active Low` |
| **`+0x14`** | **`INT_LATCHED_CLR`** | Write `1 << irq_bit` to clear latched interrupt inside the PMIC peripheral |
| **`+0x15`** | **`INT_EN_SET`** | Write `1 << irq_bit` to enable/unmask interrupt |
| **`+0x16`** | **`INT_EN_CLR`** | Write `1 << irq_bit` to disable/mask interrupt |
| **`+0x18`** | **`INT_LATCHED_STS`** | Latched pending interrupt bits `[7:0]` |
| **`+0x40`** | **`MODE_CTL`** (`is_gpio=1` only) | `[1:0]`: `0=Digital Input`, `1=Digital Output`, `2=In+Out`, `3=Analog Pass-Through` |
| **`+0x41`** | **`DIG_VIN_CTL`** (`is_gpio=1` only) | `[2:0]`: Voltage source `VIN0..VIN3` (preserve firmware default unless explicitly configured!) |
| **`+0x42`** | **`DIG_PULL_CTL`** (`is_gpio=1` only) | `[2:0]`: `0=PU 30µA`, `1=PU 1.5µA`, `2=PU 31.5µA`, `3=PU 1.5µA+30µA boost`, `4=Pull-Down 10µA`, `5=No Pull` |
| **`+0x44`** | **`DIG_OUT_SRC_CTL`** (`is_gpio=1` only) | `[7]`: `OUT_VAL` (`0=Low`, `1=High`); `[3:0]`: `OUT_SRC` (`0=Constant/GPIO`) |
| **`+0x45`** | **`DIG_OUT_DRV_CTL`** (`is_gpio=1` only) | `[5:4]`: Output type (`0=CMOS`, `1=OpenDrain NMOS`, `2=OpenDrain PMOS`); `[1:0]`: Drive strength (`1=Low`, `2=Med`, `3=High`) |
| **`+0x46`** | **`EN_CTL`** (`is_gpio=1` only) | `[7]`: `1=Peripheral Enabled`, `0=Disabled` |

### B.3.4 Safe Coexistence & Arbitration with `EpiHaptics` & `EpiFlash`
1. **Current Coexistence Model (Stage 0–2, independent drivers active simultaneously):**
   - The SPMI PMIC Arbiter v5 hardware arbitrates across independent APIDs natively (just as APPS, ADSP, MPSS, and AOP share the bus concurrently).
   - **Strict Channel Partitioning Rule:** No two drivers may EVER write to the same APID `chnls` page or manipulate the same APID's `ACC_ENABLE`/`IRQ_CLEAR`:
     - **`EpiHaptics.sys`** exclusively owns `PPID 0x3F0` (APID 161), `0x3F1` (APID 162), and reads `0x3F2` (APID 40, EE3).
     - **`EpiFlash.sys`** exclusively owns `PPID 0x2EE` (APID 152).
     - **`EpiSpmi.sys`** maintains a **Channel Reservation Table** (`ReservedPpids[] = {0x3F0, 0x3F1, 0x3F2, 0x2EE}` while `EpiHaptics`/`EpiFlash` operate standalone via raw MMIO) and refuses to map `chnls` or touch `ACC_ENABLE`/`IRQ_CLEAR` for reserved PPIDs!
     - **`EpiPmicGpio.sys`** explicitly denylists `0x0128..0x012E` (`PPID 0x2EE`) while `EpiFlash` is standalone, and never touches `0x3F0..0x3F2` (which aren't even in `PM01`).
2. **Unified Stage 3 Architecture (Optional Future Consolidation):**
   - Once `EpiSpmi.sys` is stable and boot-proven, `EpiHaptics` and `EpiFlash` can optionally migrate from direct MMIO to opening `\Device\Spmi\SUPERUSER` (or a new versioned `EpiSpmi` direct-call bus interface with per-PPID exclusive claims), giving single-driver ownership of the SPMI arbiter, unified transaction counters, and zero duplicate mappings.

---

# Part C — Staged Implementation, Verification & Rollback Plans

## C.1 Repository & Build Layout
Both drivers follow the proven `spacewar-haptics` / `spacewar-qup` clean-room template:
- Header-only pure C++17 hardware logic under `src/core/` (zero mutable globals, zero floating-point arithmetic verified via `dumpbin + check_no_fp.py`, 100% host-unit-testable with fake MMIO models under x64 ASan!).
- Thin KMDF 1.31 driver shell under `src/driver/` built with EWDK `10.0.28000.0` (`/W4 /WX /kernel /Zc:threadSafeInit- /forceInterlockedFunctions-`).
- User-mode diagnostic CLI under `src/cli/` (`epigpio-probe.exe`, `epispmi-probe.exe`) for Stage 0 read-only telemetry before ANY stock driver replacement.

## C.2 `EpiGpio` (`qcgpio.sys` Replacement) — Stage 0 → Stage 3 Rollout

| Stage | Deliverable | Live Actions & Pass Criteria | Safety & Rollback Gate |
|---|---|---|---|
| **Stage 0** | `EpiGpioProbe.sys` (non-PnP, demand-start, read-only) + `epigpio-probe.exe` | 1. Map ONLY individual 4 KiB pages (`PAGE_READONLY \| PAGE_NOCACHE`) for the 14 DSDT-referenced non-QUP pins (`2, 3, 35, 38, 39, 40, 41, 44, 83, 85, 91`) one pin at a time (hard-blocking `56..59` and all unrequested pins!).<br>2. Log `CTL`, `IO`, `INTR_CFG`, `INTR_STATUS`, `EGPIO_PRESENT` for every DSDT pin.<br>3. Verify zero BugCheck `0x124` and confirm `GPIO 2` and `GPIO 35` are non-XPU.<br>4. Confirm `OFNI` & `GIO0._CRS` resource count on live Windows. | Demand-start service only (`sc delete` on finish); `qcgpio.sys` stays untouched. Any XPU fault on a single probed pin isolates that exact pin immediately without affecting boot. |
| **Stage 1** | `EpiGpio.sys` (`GPIOClx` v4, **IO-only + Allowlist**, `QueryBankInterruptBindingInformation` for 3 summary banks) | 1. Offline backup of `DriverStore` `qcgpio` INF/SYS + SYSTEM registry hive via USB gadget (`R:`/`Y:`).<br>2. Install `EpiGpio.inf` targeting `ACPI\QCOM0A0C` (higher DriverVer than `06/12/2024, 1.0.4056.4400`).<br>3. **Gate 1A (Boot):** Clean cold boot to Windows 11 desktop with zero `0x124`, `EpiGpio` Code 0 in Device Manager.<br>4. **Gate 1B (IO Consumers):** `BTH0` (`GPIO 85`), `QPPX` (`GPIO 2`), `GPU0.MON0` (`GPIO 44`), `FT3680Touch` (`GPIO 105` + `52..55` untouched) all operational. | **Instant Offline Rollback:** Boot into USB gadget mode → remove `EpiGpio` PnP binding / restore `qcgpio` service `ImagePath` & `Enum\ACPI\QCOM0A0C` from backup hive (verify read-back!). |
| **Stage 2** | `EpiGpio.sys` **Full Interrupt Support** (Summary IRQ GSI `240` across Banks 0–2) | 1. Enable `EnableInterrupt`, `DisableInterrupt`, `MaskInterrupts`, `UnmaskInterrupt`, `QueryActiveInterrupts` (iterating ONLY `EnabledMask & AllowMask`), `ClearActiveInterrupts` (write-0), `ReconfigureInterrupt`.<br>2. **Gate 2A (BT Wake):** `EpiUart` on `UAR8` connects `GpioInt 31` (`0x1F`) cleanly, preserves `FUNC_SEL`, BT audio pairs & streams with zero wake storms.<br>3. **Gate 2B (Touch IRQ):** `FT3680Touch` `GpioInt 81` (`0x51`) delivers real interrupts without polling fallback!<br>4. **Gate 2C (PnP Rescan Stress):** Run `pnputil /scan-devices` 5× — verify `GPIO 52..55` are NEVER poisoned/re-muxed and zero spurious IRQ storms occur. | Same offline USB gadget rollback gate + `ETW` / ring-buffer telemetry of every `Enable`/`Query`/`Clear` call. |
| **Stage 3** | Optional PDC Direct-Connect Banks (`3..5`) & Hardening | Only if a real Spacewar consumer needs direct-connect wake (`_AEI` / `AUCD` / Modern Standby wake): add verified PDC `0x0B220000` (`IRQ_ENABLE_BANK` / `IRQ_i_CFG`) support with strict pin allowlist; otherwise keep 3-bank summary-only design permanently. | Regression-test Stages 1–2 + 30-minute soak + warm reboot into Android to confirm zero persistent TLMM state corruption. |

## C.3 `EpiSpmi` / `EpiPmic` / `EpiPmicGpio` — Stage 0 → Stage 3 Rollout

| Stage | Deliverable | Live Actions & Pass Criteria | Safety & Rollback Gate |
|---|---|---|---|
| **Stage 0** | `EpiSpmiProbe.sys` (non-PnP, demand-start, read-only `core` + `cnfg` + `obsrvr` only!) + `epispmi-probe.exe` | 1. Dump ALL 512 entries of `core+0x900` (`APID_MAP`) and `cnfg+0x700` (`OWNERSHIP_TABLE`) on live Nothing Phone (1)!<br>2. Produces the **complete, live-verified SM7325 Spacewar APID-to-PPID-to-EE Ownership Census** (confirming EE0 ownership for `0x013` PON, `0x031`/`0x034` ADC, `0x18D` Vol+, `0x10A/20A/30A/40A` temp-alarm, `0x247/347` BCL, and exact non-EE0 APIDs for TZ/AOP/ADSP/MPSS!).<br>3. Perform read-only `obsrvr` identity reads (`PERPH_TYPE`/`SUBTYPE` `+0x04/+0x05`) of all target EE0 peripherals while stock `qcspmi7325` runs.<br>4. Verify `EpiHaptics` and `EpiFlash` continue working with 0 bus errors. | Zero writes to `chnls` or `intr`! Demand-start only. Eliminates every single `[UNVERIFIED ON LIVE HW]` SPMI ownership unknown before writing a single line of replacement write code. |
| **Stage 1** | **`EpiSpmi.sys`** replacing **`qcspmi7325.sys`** (`ACPI\QCOM0A0B`) while stock `qcpmic7325`, `qcpmicgpio7325`, and `qcadc7325` remain active! | 1. Implements full `\Device\Spmi\SUPERUSER`, Resource Hub `\Device\Spmi\<ConnId>`, Device Interface `a44da282-...`, Query Interface `72c96e71-...` (all 9 ops including `intr`/`ACC_ENABLE`/`IRQ_CLEAR`), and IOCTLs `0x85B5240C..18` & `0x85B52223`.<br>2. Maps `chnls` pages ONLY for verified `OwnerEE == 0` APIDs NOT reserved by `EpiHaptics`/`EpiFlash` (`0x3F0..0x3F2`, `0x2EE`).<br>3. **Gate 1A:** Cold boot to desktop with stock `qcpmic7325`, `qcpmicgpio7325`, `qcadc7325`, `QcPmicApps7325` ALL starting Code 0 on top of `EpiSpmi.sys`!<br>4. **Gate 1B:** Power, Vol+, Vol− buttons (`BTNS` via `PM01`) work; `qcadc7325` reads temperatures/voltage; `EpiHaptics` + `EpiFlash` work concurrently with 0 errors. | Offline backup of `qcspmi7325` + SYSTEM hive before swap. Because `EpiSpmi` is 100% ABI-compatible with stock `qcpmic*`, rollback is a single-driver revert! |
| **Stage 2** | **`EpiPmicGpio.sys`** replacing **`qcpmicgpio7325.sys`** (`ACPI\QCOM0A2D`, `\_SB.PM01`) on top of `EpiSpmi.sys` | 1. Off-SoC `GPIOClx` (`MemoryMappedController=0`, 1024 pins, 16×64 banks, single shared GSI `0x201`).<br>2. Implements the exact Spacewar `PM01` pin table (`0x0006/0007` PON, `0x0020/0028` ADC, `0x00C6` Vol+ GPIO6, `0x00C0/0100/0180` temp-alarm, `0x0108..010B` & `0x0160..0163` BCL, PMIC7 GPIOs), denylisting `0x2EE` (`EpiFlash`) and `0x3F0..0x3F2` (`EpiHaptics`).<br>3. **Gate 2A:** Power button sleep/wake, Volume Up (`PM7325 GPIO6`), Volume Down (`PMK8350 RESIN`) all deliver clean HID events via `BTNS` (`ACPI0011`).<br>4. **Gate 2B:** `ADC1` (`qcadc7325`) receives EOC interrupts (`0x0020`/`0x0028`) without timeout.<br>5. **Gate 2C:** Zero interrupt storms on GSI `0x201`; `EpiHaptics` + `EpiFlash` unaffected. | `qcpmicgpio7325` is `StartType = DEMAND_START (3)` — easiest driver in the entire stack to hot-swap and roll back via `pnputil` or offline USB gadget! |
| **Stage 3** | **`EpiPmic.sys`** replacing **`qcpmic7325.sys`** (`ACPI\QCOM0A2B`, `\_SB.PMIC`) + Optional `EpiHaptics`/`EpiFlash` Bus Unification | 1. Audit which `QCOMPMIC` IOCTL DeviceTypes (`0x8002..0x8035`) are actually called during Windows boot/runtime on Spacewar (`QcPmicApps7325` only, since `PML0`, `HWN1`, `FLSH` are disabled and `qcpmicglink7325` runs over GLINK, not `QCOMPMIC`!).<br>2. Implement minimal clean-room `EpiPmic.sys` (PMIC identity/PON status logging + required `QCOMPMIC` IOCTL subset + watchdog pet if active `[UNVERIFIED ON LIVE HW]`).<br>3. Optionally migrate `EpiHaptics` & `EpiFlash` to exclusive PPID claims on `EpiSpmi.sys`. | Test with `QcPmicApps7325` disabled vs enabled; verify battery (`PMBM`/`PMGK`), USB-C (`UCS0`), and sleep/shutdown (`PON` clean power-off, no spurious reboot!) before retiring `qcpmic7325.sys`. |

---

## C.4 Consolidated List of Live-Hardware Unknowns (`[UNVERIFIED ON LIVE HW]`)

1. **TLMM XPU Readability of Remaining DSDT Pins:** `GPIO 2` (`QPPX`), `GPIO 3` (`PCI1.RP1`/`_AEI`), `GPIO 35` (`UCS0`), `GPIO 38..41` (`NFCD`), `GPIO 44` (`GPU0.MON0`), `GPIO 62, 63, 83` (`AUCD`), `GPIO 85` (`BTH0`) — must be verified one-by-one in `EpiGpio` Stage 0 before inclusion in the active allowlist.
2. **TLMM Unused SEs & Modem Pins:** Exact TZ/XPU status of disabled QUP SEs (`0..1`, `12..19`, `24..27`, `32..34`, `42..43`, `45..51`, `60..61`) and high pins (`106..174`) — keep permanently denylisted until proven needed and readable.
3. **`GPIOClx` `QueryBankInterruptBindingInformation` with 6 `_CRS` Interrupts / 3 Banks:** Must be verified on Windows 11 ARM64 `msgpioclx.sys` in Stage 1 (fallback: expose 6 banks with stubbed direct-connect banks `3..5`, matching `qcgpio.sys`).
4. **Full 512-APID Spacewar SPMI Ownership Census:** Exact APID numbers and EE owners for PMK8350 (`SID 0`), PM7325 (`SID 1`), PM8350C (`SID 2` beyond `0x2EE`), PM8350B (`SID 3` beyond `0x3F0..0x3F2`), and PMR735A (`SID 4`) — settled completely by `EpiSpmi` Stage 0 read-only dump.
5. **`qcspmi7325.sys` Direct-Call Interface Slots `+0x50..+0x68` Exact Parameter Signatures:** Confirm exact argument ordering of `0x2590`, `0x2770`, `0x2950`, `0x2B40` in `qcspmi.asm` before Stage 1 coexistence with stock `qcpmicgpio7325.sys`.
6. **`qcpmic7325.sys` Runtime IOCTLs & PMIC Watchdog (`PMIC_WD_RESET_PET`):** Verify whether Windows/UEFI leaves the PMIC PON watchdog enabled on Spacewar and which `QCOMPMIC` (`0x80xx`) IOCTLs `QcPmicApps7325` sends at runtime before Stage 3 `EpiPmic.sys` swap.
