# Nothing Phone (1) (`spacewar` / SM7325) Under-Display Optical Fingerprint (UDFPS) for Windows 11 ARM64 — Implementation-Ready Technical Specification

> **Status**: **ALL STAGES (0–3) LIVE-PROVEN ON SILICON (2026-12-29)** in [spacewar-fingerprint](https://github.com/frost-1256/spacewar-fingerprint) (`SpacewarFpWbdi.sys v1.0.0.3` + `SpacewarEngineAdapter.dll` + `SpacewarFodOverlay.exe` WinUI 3 / Fluent 2). Live-verified across native Windows 11 Settings 20/20 enrollment, UAC, and **zero-swipe instant Lock Screen unlock** right over the `LockApp` clock curtain (`TokenUIAccess=1` `ZBID_UIACCESS`), 141–188 ms optical match at standard SDR 100% brightness (no DSI HBM required), 4-orientation display tracking (`DMDO_DEFAULT/90/180/270`), stock `QcTrEE\Parameters\FSListener = 0` (self-contained kernel `0x0A`/`0x7000` listeners), and 100% dual-boot isolation from Android (`persist`/`userdata`/RPMB untouched).
> **Key Live Findings Added Over Static Spec**:
> - `QcTrEE.sys` does NOT register listeners `0x0A`/`0x7000` in TZ by default; `SpacewarFpWbdi.sys` registers & services `0x0A` (`0x5000` B) and `0x7000` (`0x7E000` B) directly over `PassThroughService` SIP (`FunctionCode=0`, `Results[0] == 1ULL` on SMC success, reply SMC `0x32000203`) with a NonPagedPool bounce buffer targeting `\SystemRoot\System32\Drivers\DriverData\QUALCOMM\NFS`, eliminating `1060 GF_ERROR_INVALID_BASE` with stock `FSListener = 0`.
> - `WINBIO_CAPTURE_DATA.SensorStatus` MUST be `WINBIO_SENSOR_ACCEPT (1)` (or `WINBIO_SENSOR_REJECT (2)` on capture fail — NOT `WINBIO_SENSOR_READY (3)`).
> - `SpacewarEngineAdapter.dll` MUST be linked with `/INTEGRITYCHECK` (`IMAGE_DLLCHARACTERISTICS_FORCE_INTEGRITY`), advertise SHA-1 (`1.3.14.3.2.26`) alongside SHA-256 in `QueryHashAlgorithms`, set `Identity.Value.Wildcard = WINBIO_IDENTITY_WILDCARD` (`0x25066282`), and treat `WINBIO_E_DATABASE_NO_SUCH_RECORD` (`0x8009801B`) as empty DB.
> - `WinBio\Configurations\0\DatabaseId` must omit curly braces (`7C4A8E10-9F5B-4B6D-8E2A-314159265359`), and `WbioSrvc\Databases\{...}` requires `Format = "00000000-0000-0000-0000-000000000000"`.
> - Goodix TA `GF_CMD_BIO_AUTHENTICATE` (`0x30` packed), `GF_CMD_ALGO_AUTH_IMAGE` (`0x9C`, `gid @ +0x2C`, `matched_fid @ +0x30`), `GF_CMD_BIO_REMOVE` (`0x78`), and `GF_CMD_BIO_ENUMERATE` (`0x70`) layouts verified live; `1004 (GF_ERROR_BAD_PARAMS)` on 0-finger auth normalized to `1008 (GF_ERROR_NOT_MATCH)`.
> - Original static research specification retained verbatim below for full hardware/protocol provenance.

---

## 0. Executive Verdict

1. **Path B (Pure AP-Side Open-Source SPI Driver) is hardware-impossible on retail Spacewar.**
   - SPI14 (`0x00A98000`, QUPv3 Wrapper 1 SE 6, TLMM GPIO 56–59) is **TrustZone / XPU-protected Secure SPI (`secspi`)** (`gpio-reserved-ranges = <56 4>` in mainline `sm7325-nothing-spacewar.dts`, strictly excluded from `spacewar-qup`).
   - All SPI I/O is executed inside TrustZone by the signed Goodix TA (`goodixfp64.mdt` + `.b00`–`.b07`) via `qsee_spi_open(14)` / `qsee_spi_write` / `qsee_spi_full_duplex`.
2. **Path A (QSEE Bridge + Stock Signed `goodixfp64` TA + Windows GPIO/FOD Helper + WBF) is technically viable and uniquely well-positioned on Spacewar.**
   - **No proprietary Visionox LHBM DSI sequence is required**: Spacewar's stock RM692E5 kernel display driver (`sde_connector.c`) implements FOD illumination via **Global HBM using standard MIPI DCS `0x51 = 0x0FFE` (`4094`, ~1018 nits)** plus a full-screen alpha dimming layer around a pure white circle at **`(540, 2170)`, radius `94` px** (`1080×2400`).
   - **No AP PMIC LDO regulator voting is required**: Sensor power is switched purely by **TLMM GPIO 2** (output HIGH = ON, LOW = OFF).
   - **Goodix TA uses legacy QSEECom (`0x32000101` / `QSEECom_send_modified_cmd`)**, NOT MinkIPC/SMCInvoke. Qualcomm's `QcTrEE.sys` (already running at boot on Spacewar with `RegisterShmBridge=1`, `SmbSizeInMB=20`) already contains **`TzOsAppLoadFromFile`** (`0x32000101`), **`SecureAppServiceSend/SendEx/SendManagedBuffer`**, **`PassThroughService` (`{AE865C08}`)**, and **`MemShareService` (`{EB3C7242}`)**, plus an official SM7325 OEM biometric extension template (`QcTreeExtOem7325.inf`, `{2A51AA84-2dFF-468C-9629-B50103B969D9}`, `AppName="fingerprint"` — matching `goodixfp64.b03`'s embedded `n=fingerprint`!).
   - **`UniXNU/NativeTouchID` is NOT a Windows driver**: It is a **macOS Mesa (`BiometricKitXPCServer`) daemon** for Xiaomi Pad 6S Pro (`sheng`, SM8550, capacitive FPC1020) whose kernel QSEE bridge lives in `UniXNU/UniXNU-sheng` (`FingerprintProbe.cpp` + `QcomTeeWire.h`, using SMCInvoke + CAppLoader UID 122 + UFS RPMB listener). Its state machine, RPMB listener design, and template-DB architecture are valuable references, but Windows ARM64 must bridge via `QcTrEE` (or a custom KMDF SCM bridge) and integrate with **Windows Biometric Framework (WBF / WBDI + custom Engine/Storage adapters)**.

---

## 1. Spacewar (`SM7325`) Fingerprint Hardware & Firmware Map

### 1.1 Sensor IC & Family Identification
| Property | Value | Primary Evidence |
|---|---|---|
| Vendor / Platform Family | **Goodix Optical UDFPS ("Shenzhen" platform)** | `stock-rom/vx/lib64/libgf_hal.so` (`[GF_HAL][ShenzhenSensor]`, `[GF_HAL][ShenzhenAlgo]`, `GF_CHIP_SHENZHEN_SE1/SE2/SE3`), `goodixfp64.b02` (`ta/optics/shenzhen/sensor/hw/sz_dc/gf_hw_dc.c`) |
| Exact Sensor IC | **Goodix GW9578** (`GW9578` optical lens-type UDFPS; HAL also contains support tables for `GW9518C0`, `GW9518CH4`, `GW9538`, `GW9558`, `GW9568`) | `libgf_hal.so` chip strings + Spacewar community/LineageOS bring-up specs; runtime chip ID verified by TA command `(1002, 1)` `GF_CMD_SENSOR_DETECT_SENSOR` (`[UNVERIFIED ON LIVE HW]`) |
| Device Tree Node | `/soc/spi@a98000/goodix_fp@0`, `compatible = "goodix,fingerprint"` | `woa-export/.../04_analysis/review-sensors-spec/spacewar.dts:20370-20401` |
| ACPI Status (current DSDT) | **No ACPI device node exists** in `Silicium-ACPI-fork/Platforms/Nothing/spacewar/Decompiled/DSDT.dsl` | Confirmed via full DSDT search + `DEVICE_SPEC.md` §10 |

### 1.2 Exact Hardware Wiring, Bus, GPIOs & TZ/XPU Ownership

From `spacewar.dts:13961-13985, 20370-20401`, `LineageOS/android_kernel_nothing_sm7325/drivers/input/fingerprint/{gf_spi.h,gf_spi.c,platform.c}`, mainline `sm7325-nothing-spacewar.dts:1275-1283`, and `goodixfp64.b04` (`0x6543b0`):

| Signal / Resource | Exact Spacewar Value | Owner / Access | Notes / Timing |
|---|---|---|---|
| **SPI Controller** | **QUPv3 Wrapper 1, SE 6** (global **SE 14**, `qupv3_se14_spi`, MMIO `0x00A98000`–`0x00A9BFFF`, GIC SPI `0x170` = GSI `400`, GPI DMA QGP1 ch 6) | **TrustZone / XPU (`secspi`)** | **DO NOT map `0xA98000` or touch GPIO 56–59 from Windows AP!** Causes TZ/XPU fault. TA calls `qsee_spi_open(14)` (`QSEE_SPI_DEVICE_15`). |
| **SPI Pins** | TLMM **GPIO 56, 57, 58, 59**, pinctrl function `qup16` | **TrustZone / XPU reserved** | Mainline DT: `gpio-reserved-ranges = <56 4>;`. `spacewar-qup` explicitly excludes `A98000` and GPIO 56–59. |
| **SPI Clocks (TA)** | High: **9.6 MHz** (`0x00927c00`), Med: **4.8 MHz** (`0x00493e00`), Low: **960 kHz** (`0x000ea600`), 8 bits/word, CS0 | Configured by `goodixfp64` TA (`b04+0x13b0`) | Stock DT lists `spi-max-frequency = <6000000>` (`0x5b8d80`), but `AP_CONTROL_CLK` is disabled in `gf_spi.h`; TZ manages SPI clocks (GCC VOTE1 bit 13 observed in `epiqup_probe.cxx`). |
| **Power Enable (`fp-gpio-power`)** | TLMM **GPIO 2** (`<0x3c 0x02 0x00>`) | **AP (HLOS)** | Output **HIGH (1)** = power ON; **LOW (0)** = power OFF (`platform.c:gf_power_on/off`). No PMIC RPMh LDO voting needed! |
| **Reset (`fp-gpio-reset`)** | TLMM **GPIO 61** (`<0x3c 0x3d 0x00>`) | **AP (HLOS)** | Output, initialized LOW. Hardware reset sequence (`platform.c:gf_hw_reset`): Drive **LOW** → wait **11 ms** (`usleep_range(11000, 11000)`) → Drive **HIGH** → wait `delay_ms` (typically 3–10 ms). |
| **Interrupt (`fp-gpio-irq`)** | TLMM **GPIO 34** (`<0x3c 0x22 0x00>`) | **AP (HLOS)** | Input, **Rising-Edge (`IRQF_TRIGGER_RISING | IRQF_ONESHOT`)**, wake-capable (`gf_spi.c:irq_setup`). |
| **Panel Link** | `panel = <0x5af>` (`Visionox RM692E5`) | AP Display Driver | Used in Linux only for DRM blank/unblank notifier (`GF_NET_EVENT_FB_BLACK=2`, `UNBLACK=3`). |

> **Windows ACPI / GPIO Bring-up Note**: Because GPIO 2, 34, and 61 are standard AP TLMM pins (NOT in `56..59`), a minimal Windows KMDF driver (or DSDT device `GF00` with `GpioIo` for GPIO 2 & 61 and `GpioInt(Edge, ActiveHigh, ...)` for GPIO 34 — or direct TLMM MMIO at `0x0F100000` matching `spacewar-ft3680/Gpio.c` during Stage 0 bring-up) can control power, reset, and IRQ with **zero SPI or PMIC LDO dependencies**.

### 1.3 Optical UDFPS Geometry & RM692E5 OLED Illumination (HBM)

From `LineageOS/android_device_nothing_Spacewar/properties/vendor.prop`, `SystemUI/res/values/config.xml`, `configs/displayconfig/display_id_4630946480328692354.xml`, `spacewar.dts:18088-18185`, `stock-rom/vx/build.prop`, and `ExTV/android_kernel_msm-5.4_nothing_sm7325/techpack/display/msm/sde/sde_connector.c`:

| Parameter | Exact Value | Evidence |
|---|---|---|
| Panel IC & Resolution | **Visionox RM692E5** AMOLED, **1080 × 2400** (portrait) | `spacewar.dts`, `DEVICE_SPEC.md` §4 |
| Pixel Pitch | **63.18 µm/px** | `LOS SystemUI/res/values/config.xml` |
| **UDFPS Center (X, Y)** | **X = `540` px, Y = `2170` px** | `LOS properties/vendor.prop`: `persist.vendor.fingerprint.sensor_location=540\|2170\|94` |
| **UDFPS Circle Radius** | **R = `94` px** (diameter `188` px ≈ 11.88 mm) | Same (`vendor.prop`) |
| **Normal Brightness Range** | DCS `0x51` 12-bit big-endian (`bl-inverted-dbv`): min `0x0001` (2 nits), max `0x0DBB` (`3515`, ~480–672 nits) | `spacewar.dts:18089-18093`, `display_id_4630946480328692354.xml` |
| **HBM Brightness Level** | DCS `0x51` = **`0x0FFE` (`4094`, ~1018 nits)** (`ro.vendor.display.hbm.maxbacklight=4095`) | `spacewar.dts:18091`: `qcom,mdss-dsi-bl-hbm-level = <0xffe>;`, `dsi_panel.c: #define BACKLIGHT_HBM_LEVEL 4094` |
| **Illumination Mode** | **Global HBM (GHBM) + Dimming Overlay** (NOT Local HBM / LHBM!) | `sde_connector.c`: when `finger_hbm_flag` or `hbm_mode_flag` is set, kernel simply sets `bl_lvl = panel->bl_config.bl_hbm_level` (`0x0FFE`), waits 1 VBLANK, and SurfaceFlinger dims everything outside the white FOD circle! `stock-rom/vx/build.prop: ro.vendor.display.skip_fingerlayer_colormatrix=1` |
| **Exact DSI Command for HBM ON** | MIPI DCS Long Write (DT `0x39` or `0x15` 3-byte): **`51 0F FE`** (restore normal brightness e.g. `51 0D BB` or saved DBV on HBM OFF) | `spacewar.dts` (`qcom,mdss-dsi-bl-pmic-control-type = "bl_ctrl_dcs"`, `qcom,mdss-dsi-bl-inverted-dbv`, init sequence uses `15 01 00 00 00 00 03 51 0d bb`) |
| **HAL Notification on HBM Ready** | `UdfpsHandler.cpp` polls `/sys/devices/platform/soc/soc:qcom,dsi-display-primary/fod_ui` and calls `goodixExtCmd(dev, on ? 1 : 0, 0)` | `LOS udfps/UdfpsHandler.cpp` |

**Practical Impact for Windows 11 ARM64**:
1. **Can a bright white circle WITHOUT DSI HBM work?**
   - At normal 100% brightness (`0x0DBB` ≈ 480–672 nits), a pure white (`#FFFFFF`) circle at `(540, 2170, r=94)` provides **~47%–66% of HBM luminance**. Goodix GW9578 has dynamic exposure control (`GF_SZ_CMD_SET_EXPO`), so **Stage 1/2 capture tests MAY succeed at max SDR brightness in indoor light**, especially with a longer exposure time — **`[UNVERIFIED ON LIVE HW]`**.
   - However, Goodix's factory calibration (K/B base calibration stored in OTP/persist) and ambient sunlight rejection are tuned for **HBM (`0x0FFE`, ~1018 nits)**.
   - **Implementing true HBM on Spacewar WoA is trivial once DSI command injection is available** (via `Akatsuki/Epinephrine` display driver IOCTL): send a single DCS write `0x51 0x0F 0xFE` before capture, wait 1 VSync (~8.3 ms @ 120 Hz / 16.7 ms @ 60 Hz), draw a fullscreen topmost window with alpha-dimmed background + `#FFFFFF` circle `(540, 2170, r=94)`, capture, then restore `0x51 <prev_dbv>`.

### 1.4 `FT3680Touch` FOD Integration (`spacewar-ft3680`)

From `LineageOS/android_kernel_nothing_sm7325/drivers/input/touchscreen/focaltech_touch/{focaltech_core.h,focaltech_common.h,focaltech_gesture.c}` and local `spacewar-ft3680/{Ft3680.h,ft3680_ioctl.h}`:

1. **Screen-ON FOD press detection (zero firmware register changes needed)**:
   - `FT3680Touch` (`Ft3680.h`) already reads full 10-point contact frames (`FT_REG_TOUCH_DATA = 0x01`, 62 bytes) containing `{Id, Flag (0=down,1=up,2=contact), X (0..1080), Y (0..2400), Pressure, Area}`!
   - A finger press inside the UDFPS zone is simply:
     `(X - 540)^2 + (Y - 2170)^2 <= 94^2` (with optional `Area >= min_area` threshold to reject accidental brush touches).
   - We can either detect this in user mode via raw pointer/WM_POINTER input on the transparent/overlay FOD window, OR expose an event/IOCTL on `\\.\FT3680Ctrl` (`ft3680_ioctl.h`, `CTL_CODE(0x8E66, ...)`) so the FOD daemon gets sub-frame kernel notification even on the Windows Lock Screen / Secure Desktop (`Winlogon`)!
2. **Screen-OFF / AOD FOD hardware gesture (exact FT3680 registers already supported by stock V27 FW!)**:
   - `FT3680Touch` already implements DT2W suspend gesture mode (`0xD0 = 0x01`, reading `0xD3`, 26 bytes).
   - Stock FocalTech driver enables FOD gesture on suspend by writing:
     - `0xD0` (`FTS_REG_GESTURE_EN`) = `0x01`
     - `0xCF` (`FACTORY_REG_OPEN_ADDR`) = `0x02` (`FACTORY_REG_OPEN_ADDR_FOD`)
   - When a finger touches the FOD zone while suspended, `0xD3` returns **Gesture ID `0x26` (`GESTURE_FINGER`)**.
   - Immediately read **9 bytes from register `0xE1` (`FTS_REG_FOD_INFO`)**:
     ```c
     // val[9] read from FT3680 register 0xE1
     uint8_t  fp_id        = val[0];
     uint8_t  event_type   = val[1];
     uint8_t  fp_area_rate = val[2];
     uint16_t fp_x         = ((uint16_t)val[4] << 8) | val[5];
     uint16_t fp_y         = ((uint16_t)val[6] << 8) | val[7];
     uint8_t  fp_down      = (val[8] == 0) ? 1 : 0; // 0 = DOWN, 1 = UP
     ```

---

## 2. Stock Goodix TA (`goodixfp64`) & HAL (`libgf_hal.so`) Binary Protocol Specification

All facts below were extracted by directly parsing and disassembling `stock-rom/vx/firmware/goodixfp64.{mdt,b00..b07}` and `stock-rom/vx/lib64/libgf_hal.so` with Python + Capstone.

### 2.1 TA Binary Layout & Single-File `.mbn` Reconstruction

- **Source Files**: `goodixfp64.{mdt,b00..b07}` (extracted from user device vendor firmware; never committed)
- **Format**: ELF64 AArch64 (`e_machine = 0xB7`), Qualcomm **MBN v6** signed split image (`b01` header `04 00 00 00 06 00 00 00 ...`), built from Nothing OS 2.0 TZ tree (`/data/dujunyu/NT2.0/bp/TZ.XF.5.11/trustzone_images/ssg/securemsm/trustzone/qsapps/goodixfp/...`).
- **Embedded TA Metadata (`goodixfp64.b03`, 199 bytes)**:
  - **Internal QSEE App Name**: **`"fingerprint"`** (`m=x;n=fingerprint;p=8:cc7738cf7fe389,61,84:1001,b4,400`)
  - Notice: Android loads the file `/vendor/firmware/goodixfp64.mdt` (filename `"goodixfp64"`), whereas inside TrustZone the TA registers under `n=fingerprint` — **exact match** to Qualcomm's `QcTreeExtOem7325.inf` `AppName = "fingerprint"`!
- **Program Headers & Lossless Single-File `.mbn` Reassembly** (required by `QcTrEE.sys` `TzOsAppLoadFromFile`, which reads a single `.mbn` via `ZwReadFile`):

| Segment | `p_type` | `p_offset` | `p_vaddr` | `p_filesz` (`bNN` exact match) | Contents |
|---|---|---|---|---|---|
| `ph[0]` / `b00` | `0x0` | `0x000000` | `0x000000` | `0x000200` (512 B) | ELF64 header + PHDRs (`mdt[:512]`) |
| `ph[1]` / `b01` | `0x0` | `0x001000` | `0xCC8000` | `0x001A90` (6,800 B) | MBN v6 hash table + RSA cert chain (`mdt[512:]`) |
| `ph[2]` / `b02` | `0x1` (`PT_LOAD`, RX) | `0x003000` | `0x000000` | `0x651610` (6.32 MiB) | TA AArch64 code + `.rodata` |
| `ph[3]` / `b03` | `0x1` (`PT_LOAD`, RW) | `0x655000` | `0x652000` | `0x0000C7` (199 B) | TA metadata (`n=fingerprint`, privileges, heap/stack) |
| `ph[4]` / `b04` | `0x1` (`PT_LOAD`, RW) | `0x656000` | `0x653000` | `0x641F80` (6.26 MiB) | TA `.data` / algorithm models / SPI config (`0x6543b0`) |
| `ph[5]` / `b05` | `0x1` (`PT_LOAD`, RW) | `0xC98000` | `0xC95000` | `0x000700` (1,792 B) | GOT / `.got.plt` |
| `ph[6]` / `b06` | `0x2` (`PT_DYNAMIC`) | `0xC99000` | `0xC96000` | `0x000150` (336 B) | Dynamic table (prefix of `b07`) |
| `ph[7]` / `b07` | `0x1` (`PT_LOAD`, RW) | `0xC99000` | `0xC96000` | `0x03114D` (196 KiB) | `.dynamic` + `.dynsym` + `.dynstr` + `.rela.dyn` |

**Total reconstructed single-file `goodixfp64.mbn` size**: **`13,410,637` bytes (12.79 MiB)** (fits inside `QcTrEE` `SmbSizeInMB=20` and `TZApps Reserved = 57 MiB` at `0xC1800000..0xC5100000`).

```python
# Reconstruct single-file goodixfp64.mbn losslessly (preserves MBN v6 signature):
import struct, os
fw = r'<extracted-stock-firmware-dir>'
mdt = open(os.path.join(fw, 'goodixfp64.mdt'), 'rb').read()
e_phoff, = struct.unpack_from('<Q', mdt, 32)
e_phentsize, e_phnum = struct.unpack_from('<HH', mdt, 54)
segs = []
total = 0
for i in range(e_phnum):
    _, _, p_offset, _, _, p_filesz, _, _ = struct.unpack_from('<IIQQQQQQ', mdt, e_phoff + i*e_phentsize)
    b = open(os.path.join(fw, f'goodixfp64.b{i:02d}'), 'rb').read()
    assert len(b) == p_filesz
    segs.append((p_offset, b))
    total = max(total, p_offset + len(b))
out = bytearray(total)
for p_offset, b in segs:          # ph[7] overwrites ph[6] cleanly at 0xc99000
    out[p_offset:p_offset+len(b)] = b
# open('goodixfp64.mbn', 'wb').write(out)  # 13,410,637 bytes
```

### 2.2 QSEECom Transport Protocol (`CaEntry` ↔ `tz_app_cmd_handler`)

`libgf_hal.so` links `libQSEEComAPI.so` (legacy QSEECom — **NO MinkIPC**).
1. **Start TA** (`CaEntry::startTap` @ `0x02c048`):
   - Calls `QSEECom_start_app(&handle, path, "goodixfp64", 0x1000)` (**4 KiB** QSEECom control buffer).
2. **Send Command** (`CaEntry::sendCommand` @ `0x02c4ec` ↔ TA `tz_app_cmd_handler` @ `0x009860..0x009b44`):
   - Uses **`QSEECom_send_modified_cmd(handle, req, 0x40, resp, 0x40, &ifd_data)`** where `req == resp` (in-place 64-byte control block):

```c
// Outer 64-byte (0x40) QSEECom request/response struct (verified against BOTH
// libgf_hal.so::CaEntry::sendCommand @ 0x2c4ec AND goodixfp64.b02::tz_app_cmd_handler @ 0x9860)
#pragma pack(push, 1)
typedef struct _GF_QSEE_CMD_64 {
    uint32_t cmd_buf_phys_addr;   // +0x00: IN  — 32-bit PA of shared command buffer! MUST BE < 4 GiB!
                                  //             (Linux patches via ifd_data[0].cmd_buf_offset = 0x00)
    uint32_t cmd_buf_len;         // +0x04: IN  — byte length of inner GF command struct (>= 0x1C)
    uint32_t seq_num;             // +0x08: IN  — monotonic call sequence number (1, 2, 3...)
    uint32_t reserved_0c;         // +0x0C: IN  — 0
    uint64_t timestamp_ms;        // +0x10: IN  — time-of-day in ms ((h*3600+m*60+s)*1000 + us/1000)
    uint32_t log_dump_level;      // +0x18: IN  — 0 = off; if != 0, shared buffer MUST have +0x8000 (32 KiB) tail
    int32_t  ta_status;           // +0x1C: OUT — written by TA (gf_error, 0 = GF_SUCCESS)
    uint32_t dsp_buf_phys_addr;   // +0x20: IN  — optional DSP carveout PA (0 if unused; ifd_data[1].offset=0x20)
    uint32_t dsp_buf_size;        // +0x24: IN  — optional DSP carveout size (0 if unused)
    uint8_t  reserved_28[0x18];   // +0x28..0x3F: zero
} GF_QSEE_CMD_64;
static_assert(sizeof(GF_QSEE_CMD_64) == 0x40, "Must be 64 bytes");
#pragma pack(pop)
```

> **CRITICAL IMPLEMENTATION TRAP (CAUGHT BY DISASSEMBLY)**:
> At `goodixfp64.b02` `0x0098c4`, `tz_app_cmd_handler` executes `ldp w20, w22, [x19]`, loading `cmd_buf_phys_addr` as a **32-bit unsigned integer (`w20`)** and calling `qsee_register_shared_buffer(x20, w21)`! On Spacewar's 8 GiB RAM (`0x80000000`–`0x27FFFFFFF`), if the shared command buffer is allocated at physical address `>= 0x100000000`, the upper 32 bits are truncated and TZ will fail or fault!
> **Mandatory Rule**: Allocate the shared command buffer strictly **below 4 GiB** (`HighestAcceptableAddress.QuadPart = 0xFFFFFFFFULL`) and register it with an SHM bridge (`0x02000c1e` or `QcTrEE` `MemShareService`) before calling the TA!

### 2.3 Inner Goodix Command Header (`gf_cmd_header_t`) & Complete Target/Command ID Table

Inside the shared buffer at `cmd_buf_phys_addr`, `gf_modules_cmd_entry_point` (`goodixfp64.b02` @ `0x006540`) validates `len >= 0x1C` (28 bytes) and dispatches on `target_id` (`+0x04`) and `cmd_id` (`+0x08`):

```c
typedef struct _GF_CMD_HEADER {
    uint8_t  reset_flag;          // +0x00: OUT — if non-zero, host MUST pulse GPIO 61 reset!
    uint8_t  pad[3];              // +0x01..0x03
    uint32_t target_id;           // +0x04: IN  — GF_TARGET_* (1000..1003)
    uint32_t cmd_id;              // +0x08: IN  — per-target command enum
    int32_t  err_code;            // +0x0C: OUT — gf_error (0 = GF_SUCCESS)
    uint32_t reserved[3];         // +0x10..0x1B: zero (cmd-specific flags/status)
    // +0x1C: command-specific IN/OUT payload begins here
} GF_CMD_HEADER;
static_assert(sizeof(GF_CMD_HEADER) == 0x1C, "Must be 28 bytes");
```

#### Verified `target_id` & `cmd_id` Map (Cross-Verified in `libgf_hal.so` AND `goodixfp64.b02`)

| `target_id` | Target Name | `cmd_id` | TA Handler / HAL Method | Payload / Notes |
|---|---|---|---|---|
| **`1002` (`0x3EA`)** | `GF_TARGET_SENSOR` | `0` | `gf_sensor_pre_detect` (`SensorDetector::init`) | Init before chip detection |
| `1002` | `GF_TARGET_SENSOR` | **`1`** | `gf_sensor_detect` (`SensorDetector::detectSensor`) | **Total size = `0x2C` (44 B)**; writes 16-byte `gf_sensor_info` at `+0x1C`. Retries up to 3× with GPIO61 reset on `0x458` (`CHIP_ID_NOT_CORRECT`). **Best Stage 0/1 ping!** |
| `1002` | `GF_TARGET_SENSOR` | **`2`** | `gf_sensor_init` (`SZSensor::init`) | Initializes GW9578 registers & OTP/calibration |
| `1002` | `GF_TARGET_SENSOR` | **`3`** | `gf_sensor_capture_image` (`Sensor::captureImage`) | Triggers optical frame capture over Secure SPI14 (HBM must be ON!) |
| `1002` | `GF_TARGET_SENSOR` | `5` | `gf_sensor_get_irq_type` | Reads sensor IRQ status after GPIO 34 rising edge |
| `1002` | `GF_TARGET_SENSOR` | `8` / `9` | `gf_sensor_sleep` / `gf_sensor_wakeup` | Sensor sleep/wake |
| `1002` | `GF_TARGET_SENSOR` | `11` / `13` / `14` | `STOP_CAPTURE_IMAGE` / `RESET` / `SET_EXPO` | Shenzhen optical capture stop, soft reset, exposure level |
| **`1001` (`0x3E9`)** | `GF_TARGET_ALGO` | **`0`** | `gf_algo_init` (`SZAlgo::init`) | Initialize Shenzhen matching algorithm |
| `1001` | `GF_TARGET_ALGO` | **`1`** | `gf_algo_enroll` (`Algo::enrollImage`) | Process captured image for enrollment |
| `1001` | `GF_TARGET_ALGO` | **`2`** | `gf_algo_authenticate` (`SZAlgo::authImage`) | Match captured image against loaded group templates |
| `1001` | `GF_TARGET_ALGO` | `4` / `22` / `23` / `24` | `KPI` / `FORCE_STUDY` / `SET_ENV_LEVEL` / `REMAIN_ENROLL` | Diagnostics & Shenzhen adaptive learning |
| **`1000` (`0x3E8`)** | `GF_TARGET_BIO` (`fpcore`) | **`0`** | `gf_fpcore_set_activity_group` | **`+0x1C`: `uint32_t gid`; `+0x20`: `char path[256]`** (template storage path; total `0x120` B) |
| `1000` | `GF_TARGET_BIO` | **`1`** | `gf_fpcore_authenticate` | Start auth session (`operation_id`, `gid`) |
| `1000` | `GF_TARGET_BIO` | `2` / `3` / `4` | `pre_enroll` / `enroll` / `post_enroll` | Enrollment lifecycle (note: `enroll` validates HAT unless untrusted enroll is used — see §5.2!) |
| `1000` | `GF_TARGET_BIO` | `5` / `16` | `get_authenticator_id` / `invalidate_authenticator_id` | Authenticator ID query |
| `1000` | `GF_TARGET_BIO` | `6` / `7` / `8` / `9` | `remove` / `enumerate` / `cancel` (`0x1C` B) / `save_template` | Template management (`save_template` uses QSEE SFS/FTS!) |
| `1000` | `GF_TARGET_BIO` | `11` / `12` / `17` / `18` | `screen_state` / `post_authenticate` / `on_auth_end` / `reset_lockout` | Session & display state |
| **`1003` (`0x3EB`)** | `GF_TARGET_PRODUCT_TEST` | `7` / `9` / `16` / `19` / `20` | `GET_VERSION` / `GET_CONFIG` / `GET_SENSOR_INFO` / `FACTORY_INIT` / `FACTORY_EXIT` | **Non-auth diagnostics — works WITHOUT Keymaster HAT or SFS templates!** |

#### Key `gf_error` Codes (verified from disassembly)
- `0` (`0x000`): `GF_SUCCESS`
- `1002` (`0x3EA`): `GF_ERROR_OPEN_TA_FAILED`
- `1003` (`0x3EB`): `GF_ERROR_MODULE_NOT_INITED` / unknown target
- `1004` (`0x3EC`): `GF_ERROR_BAD_PARAMS`
- `1012` (`0x3F4`): `qsee_register_shared_buffer` / buffer map error in `tz_app_cmd_handler`
- `1024` (`0x400`): `GF_ERROR_MEMORY_COPY_FAILED` / buffer too short
- `1025` (`0x401`): `qsee_spi_write` failed
- `1026` (`0x402`): `qsee_spi_open` failed (e.g., SPI14 clock/power or XPU issue)
- `1051` (`0x41B`): `QSEECom_send_modified_cmd` transport failure
- `1112` (`0x458`): `GF_ERROR_CHIP_ID_NOT_CORRECT` (sensor unpowered, stuck in reset, or SPI wiring/clock fault)

---

## 3. `UniXNU/NativeTouchID` & `UniXNU-sheng` Architecture vs. Windows 11 ARM64

### 3.1 What `UniXNU/NativeTouchID` Actually Is
`https://github.com/UniXNU/NativeTouchID` is **NOT** a Windows driver. It is a **macOS/XNU user-space Touch ID daemon** for the **Xiaomi Pad 6S Pro (`sheng`, SM8550)**, paired with a kernel QSEE bridge in **`UniXNU/UniXNU-sheng`**:

| Layer | `UniXNU/NativeTouchID` + `UniXNU-sheng` (SM8550, macOS) | Spacewar Windows 11 ARM64 Equivalent (SM7325) |
|---|---|---|
| **Sensor** | Side-mounted **capacitive FPC1020** (no display illumination, RPMh `ldob9` 3.3V, GPIO 41 RST, GPIO 40 IRQ) | Under-display **optical Goodix GW9578** (TLMM GPIO 2 PWR, GPIO 61 RST, GPIO 34 IRQ, RM692E5 HBM `0x0FFE` + white circle `(540,2170,94)`, FT3680 FOD touch) |
| **TrustZone Protocol** | **MinkIPC / SMCInvoke** (`0x32000602` / `0x32000601`, `QcomTeeWire.h`): `CAppLoader` UID `122` loads `fpcsheng.mbn` + `keymint.mbn`, `SHMBridge` (`0x02000c1c/1e`), `QSEEComCompat` (`OP_SEND_REQ = 0`) | **Legacy QSEECom** (`0x32000101` load, `0x32000102` send, `0x32000103` lookup) via **`QcTrEE.sys` + `WindowsTrustedRT.sys`** (`IOCTL_TR_EXECUTE_FUNCTION = 0x00568004`) |
| **SCM Locking** | `ShengScm.c` global mutex (`sheng_scm_lock`) serializing yielding SMC calls + looping on `QCOM_SCM_INTERRUPTED (1)` and retrying `EBUSY (-12)` | Already handled inside `QcTrEE.sys` (`TzLockAcquire`/`TzLockRelease` + SMC trampoline loop) |
| **RPMB / Storage** | `FingerprintProbe.cpp` registers UFS RPMB listener (`service_id = 0x2000`) via `CRegisterListenerCBO` (UID `87`) and executes raw UFS SCSI `SECURITY PROTOCOL IN/OUT` (`0xA2`/`0xB5`); FPC TA returns encrypted `db_blob` to userland (`/var/db/...`) | `QcTrEE.sys` already has built-in `RpmbListenerCallback` (`UfsRpmbRead`/`UfsRpmbWrite`, OS service `{27447C21}`) and `FileSystemListenerCallback` (`\DriverData`, gated by `FSListener`); **however**, Spacewar currently runs `FSListener=0` — see §4.3! |
| **Kernel ↔ User IPC** | Root-only Darwin kernel control socket `org.unixnu.fingerprint` (`ShengFingerprint.h` + `sheng_fpc_bridge.c`) | Custom KMDF bridge driver (`\\.\SpacewarFpBridge`) + WBDI UMDF/KMDF driver (`GUID_DEVINTERFACE_BIOMETRIC_READER`) |
| **OS Biometric Stack** | Replaces `/usr/libexec/biometrickitd` (`sheng_biometricd.m`, Objective-C), implements Apple `BiometricKitXPCServer`, arms AKS `BioUnlocked` & ACM context match | **Windows Biometric Framework (WBF / `WbioSrvc`)**: WBDI driver + custom **Engine Adapter** + **Storage Adapter** DLLs (or Sensor Adapter) for Windows Hello sign-in |

### 3.2 Reusable Lessons from `UniXNU/NativeTouchID`
Even though OS, SoC, and sensor differ, four architectural patterns transfer directly to Spacewar WoA:
1. **Single-owner operation lock** (`sheng_fpc_lock`): Serialize all TA + sensor + HBM operations so enroll/auth/cancel/reset never race on TrustZone or GPIO state.
2. **Per-boot TA/BIO init receipt**: Load and initialize the TA (`SENSOR_PRE_DETECT` → `DETECT` → `SENSOR_INIT` → `ALGO_INIT`) once per boot rather than tearing down TZ memory on every unlock.
3. **Graceful template-DB / HAT strategy**: On FPC1020, `UniXNU` loads `keymint.mbn` only because FPC's `BEGIN_ENROLL` requires a Gatekeeper/Keymint HAT, OR uses untrusted/internal enroll where available. On Goodix `goodixfp64`, `libgf_hal.so` ALSO exposes **`GF_SZ_CMD_UNTRUST_ENROLL_ENABLE` / `CMD_TEST_SZ_UNTRUSTED_ENROLL` / `CMD_TEST_SZ_UNTRUSTED_AUTHENTICATE`** — meaning **Stage 1/2 bring-up can test full enroll + match WITHOUT needing Android `keymaster64` HAT signing!** (And for Stage 3 Windows Hello, Windows Hello itself validates identity via WBF + TPM/NGC, not Android Keymaster.)
4. **Pure host-testable wire codec**: Keep `gf_wire.h` (64-byte QSEECom header + 28-byte `GF_CMD_HEADER` + FT3680 FOD parser) pure C with zero WDK dependencies so every packet encoder/decoder can be unit-tested on the host PC before touching the phone.

---

## 4. Spacewar Windows `QcTrEE` / `WindowsTrustedRT` Interface Status

### 4.1 Verified Live Baseline on Spacewar WoA
From device registry inspection, `woa-toolbox/crates/woa-core/src/doctor.rs:29,642-691`, `spacewar-woa/tools/spacewar-kit/spacewar-{apply,doctor}.ps1`:

- **Service**: `HKLM\SYSTEM\CurrentControlSet\Services\QcTrEE` → `Start = 3` (Demand Start, automatically started at boot by PnP for `ACPI\QCOM04DE`).
- **Parameters (`Services\QcTrEE\Parameters`)**:
  - `SmbSizeInMB = 0x14` (**20 MiB**)
  - `SmbChannels = 0x64` (100)
  - `RegisterShmBridge = 1`
  - `FSListener = 0` *(enforced by `doctor.rs` to prevent boot hang)*
  - `QseeLogBuffer = 0` *(enforced by `doctor.rs`)*
  - `FileListenerPath = "\DriverData"`
  - `DeprecatedAPISupported = 0`
- **Active Secure Services (3 enabled, verified working at boot for PIL/WPSS/Wi-Fi)**:
  1. `{AE865C08-4A07-404D-BE51-D9A0465E23E5}` — **PassThroughService** (`Enabled=1`) — publishes device interface consumed by `qcpil`, `qcsmmu7325`, `qcipa7325`!
  2. `{EB3C7242-1B1A-4D51-AB55-F268F018F860}` — **MemSharingService** (`Enabled=1`) — SMB/SHMBridge alloc/free/create/delete!
  3. `{16A1AB50-7413-4875-893D-2E5AA0B79888}` — **WinSecApp** (`Enabled=1`, `SecureApp=1`, `LoadApp=0`, `AppName="qcom.tz.winsecapp"`)
- **Disabled Secure Services**:
  - `{03B82FC5-2052-44D6-9462-F22C72499337}` (`SmcInvokeService`), `{1F75CF6D}` (`mssecapp`), `{36DEAA79}` (`tpm`), `{699AA2F1}` (`uefivar`), `{C28F7046}` (`InlineCrypto`), `{DA4B2995}` (`SSGListener`).

### 4.2 Official `QcTrEE` Biometric SecureApp Mechanism (`QcTreeExtOem7325.inf`)
From local `woa-export/.../work/infs/Extensions__SOC__TrEE__OEM__QcTreeExtOem7325.inf.txt` and `work/tree/names.txt`:

`QcTrEE.sys` natively enumerates `AdditionalSecureServices\{<GUID>}` under the `ACPI\QCOM04DE` hardware key (`TreeEnumAdditionalSecureServicesFromRegistry` @ `0x1400065e0`):

```ini
; Official Qualcomm SM7325 Biometric SecureApp registration (QcTreeExtOem7325.inf):
; Hardware key: HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\QCOM04DE\<instance>\Device Parameters\
;   AdditionalSecureServices\{2A51AA84-2dFF-468C-9629-B50103B969D9}
"Enabled"        = dword:00000001
"SecureApp"      = dword:00000001
"LoadApp"        = dword:00000001
"AppName"        = "fingerprint"                         ; Matches goodixfp64.b03 n=fingerprint!
"FileName"       = "C:\DriverData\goodixfp64.mbn"        ; Prefixed with \DosDevices\ by QcTrEE!
"MajorVersion"   = dword:00000001
"MinorVersion"   = dword:00000000
"OSDependencies" = multi_sz: "{27447C21-BCC3-4D07-A05B-A3395BB4EEE7}", "{1CFE8948-E8FE-43b4-A5C5-DB9802278947}"
```

> **WARNING**: Do **NOT** blindly enable `AdditionalSecureServices\{2A51AA84...}` on boot until Stage 0 verifies two things:
> 1. `doctor.rs` (`woa-toolbox`) only checks `Services\QcTrEE\Parameters\SecureServices`, NOT `Enum\...\AdditionalSecureServices`, so adding it there won't break `doctor.rs` — **HOWEVER**, `OSDependencies` lists `{27447C21}` (RPMB) and `{1CFE8948}` (`TzAppsOsService`); if `{1CFE8948}` is not published on Spacewar, `WindowsTrustedRT` will hold back `{2A51AA84}` from starting! Testing without `{1CFE8948}` (or with empty `OSDependencies`) must be verified on live HW **`[UNVERIFIED ON LIVE HW]`**.
> 2. If `TzOsAppLoadFromFile` fails or hits an unexpected TZ/QSEE listener request during boot, it could hang/reset boot! Always test **on-demand** first (or via `PassThroughService`!).

### 4.3 `WindowsTrustedRT` (`trustedrt.h`) IOCTL Contract & Two Bridge Options

Every `QcTrEE` secure service is exposed as a PnP device interface GUID managed by Microsoft's `WindowsTrustedRT.sys` class extension:

```c
// Official Windows TrEE IOCTLs (trustedrt.h, FILE_DEVICE_TRUST_ENV = 0x00000056)
#define FILE_DEVICE_TRUST_ENV            0x00000056
#define IOCTL_TR_GET_SERVICE_INFORMATION CTL_CODE(FILE_DEVICE_TRUST_ENV, 0, METHOD_BUFFERED, FILE_ANY_ACCESS)   // 0x00560000
#define IOCTL_TR_EXECUTE_FUNCTION        CTL_CODE(FILE_DEVICE_TRUST_ENV, 1, METHOD_BUFFERED, FILE_WRITE_ACCESS) // 0x00568004

typedef struct _TR_SERVICE_REQUEST_V1 {
    ULONG   InterfaceVersion;      // 1
    ULONG   ServiceMajorVersion;   // 1
    ULONG   ServiceMinorVersion;   // 0
    ULONG   FunctionCode;          // Service-specific function ID (see below)
    PVOID64 InputBuffer;           // Pointer to service-specific IN struct
    ULONG64 InputBufferSize;
    PVOID64 OutputBuffer;          // Pointer to service-specific OUT struct
    ULONG64 OutputBufferSize;
} TR_SERVICE_REQUEST;

typedef struct _TR_SERVICE_REQUEST_RESPONSE_V1 {
    ULONG   InterfaceVersion;
    ULONG64 BytesWritten;
} TR_SERVICE_REQUEST_RESPONSE;
```

**Two Concrete Ways to Bridge `goodixfp64` on Spacewar Windows 11 ARM64**:

| Approach | How It Works | Pros | Risks / Unknowns (`[UNVERIFIED ON LIVE HW]`) |
|---|---|---|---|
| **Bridge 1 (Recommended First): `QcTrEE` `SecureAppService` (`{2A51AA84-2dFF-468C-9629-B50103B969D9}`)** | Register `goodixfp64.mbn` under `AdditionalSecureServices\{2A51AA84...}` with `LoadApp=1`, `SecureApp=1`, `AppName="fingerprint"`. Open `{2A51AA84}` interface from KMDF driver and call `IOCTL_TR_EXECUTE_FUNCTION` (`SecureAppServiceSend` / `SendEx` / `SendManagedBuffer`) + `{EB3C7242}` (`MemShareService`) for `< 4 GiB` SHM buffer. | Zero raw SMC code; shares `QcTrEE`'s `TzLock` (never races Wi-Fi/PIL/SMMU!); `QcTrEE` already handles `0x32000101` load, SHM bridge, and listener dispatch! | Exact `FunctionCode` integers for `SecureAppServiceProcessSecureServiceRequest` (`0x140023f50`) & `MemShareServiceProcessSecureServiceRequest` (`0x14002ecxx`) must be read from `QcTrEE.sys` binary (on phone `C:\Windows\System32\drivers\QcTrEE.sys`, not stored in this workspace); `OSDependencies` `{1CFE8948}` availability; `FSListener=0` impact on `qsee_sfs_*`. |
| **Bridge 2 (Fallback / Direct): `QcTrEE` `PassThroughService` (`{AE865C08-4A07-404D-BE51-D9A0465E23E5}`)** | Open the **already-running** `{AE865C08}` interface (zero registry changes to `QcTrEE`!). Call `PassThroughServiceTzOsSyscall` (`0x14001d590`) and `PassThroughServiceSipSyscall` (`0x14001d410`) via `IOCTL_TR_EXECUTE_FUNCTION (0x00568004)` to issue QSEE `0x32000101` (app load), `0x32000102` (send cmd), `0x02000c1e` (SHM bridge create) directly, serialized through `QcTrEE`'s own `TzLock`! | **Zero boot risk** (never touches `QcTrEE` boot registry or `doctor.rs` baseline!); works dynamically at runtime after login; exact SMC IDs (`0x32000101/102/103`, `0x02000c1e`) are already proven! | Must inspect `PassThroughServiceProcessSecureServiceRequest` (`0x14001d1a0`) in `QcTrEE.sys` on the phone/driver-pack to confirm the exact `FunctionCode` & syscall request struct layout (already partially documented in `report_boot_lottery_claude.md` line 41 for `qcpil`!). |

> **Important Note on `QcTrEE.sys` Binary**: `QcTrEE.sys` itself is NOT stored inside `local workspace` (excluded as a vendor binary; previously analyzed from `kodiak driver pack `Drivers/SOC/TrEE/QcTrEE.sys``, SHA-256 `348e249c867857192710ad5d4dcf19971bc672d137dcf121062ba27a7411e759`). Full offline Capstone disassembly of `0x14001d1a0` (`PassThrough`), `0x140023f50` (`SecureApp`), and `0x14002ec00` (`MemShare`) has since been completed in **[tier7-qctree-abi.md](tier7-qctree-abi.md)**.

> **Do NOT issue raw `smc #0` from a separate KMDF driver while `QcTrEE.sys` is loaded!** `QcTrEE` holds its own `TzLock` (`WdfWaitLock`) and waits unboundedly on `QCOM_SCM_V2_EBUSY (-12)` (`report_qctree_reset.md` §1.4). Bypassing `QcTrEE` risks colliding with PIL/WPSS/SMMU SMCs and hanging the system. Always tunnel through `QcTrEE` (`SecureAppService` or `PassThroughService`).

---

## 5. Windows Biometric Framework (WBF / Windows Hello) Architecture

From WDK `10.0.26100.0` (`shared/winbio_ioctl.h`, `um/winbio_adapter.h`):

### 5.1 Why Standard "Raw Image" WBF Doesn't Fit (and the Exact WBF Adapter Model Needed)
Windows Biometric Service (`WbioSrvc`) runs a 3-adapter user-mode pipeline per Biometric Unit:
```
Windows Hello / Winlogon / Credential Provider
         │  (WinBio API)
         ▼
   WbioSrvc (SYSTEM)
    ├── Sensor Adapter DLL  (WINBIO_SENSOR_INTERFACE)  ──► WBDI Driver (GUID_DEVINTERFACE_BIOMETRIC_READER)
    ├── Engine Adapter DLL  (WINBIO_ENGINE_INTERFACE)  ──► Matching / Enrollment / Feature Extraction
    └── Storage Adapter DLL (WINBIO_STORAGE_INTERFACE) ──► Template Persistence (or TEE-backed handle map)
```

Because `goodixfp64` TA performs **all capture, feature extraction, anti-spoofing, and matching INSIDE TrustZone** (never returning raw fingerprint images in normal mode), we MUST use the **Match-on-Chip / Match-in-TEE WBF Adapter Model**:
1. **WBDI Driver (`SpacewarFpWbdi.sys` / UMDF2)**:
   - Exposes `GUID_DEVINTERFACE_BIOMETRIC_READER` (`{E2B5183A-99EA-4CC3-AD6B-80CA8D715B80}`), `FILE_DEVICE_BIOMETRIC = 0x00000044`.
   - Implements the **5 mandatory WBDI IOCTLs** (`METHOD_BUFFERED`, `FILE_ANY_ACCESS`):
     - `IOCTL_BIOMETRIC_GET_ATTRIBUTES` (`0x00440004`) → returns `WINBIO_SENSOR_ATTRIBUTES` (`SensorType = WINBIO_TYPE_FINGERPRINT`, `SensorSubType = WINBIO_FP_SENSOR_SUBTYPE_TOUCH`, `Capabilities = WINBIO_CAPABILITY_SENSOR | WINBIO_CAPABILITY_MATCHING | WINBIO_CAPABILITY_DATABASE | WINBIO_CAPABILITY_PROCESSING`, `WinBioVersion = {1, 0}`, vendor format `{Owner, Type}`).
     - `IOCTL_BIOMETRIC_RESET` (`0x00440008`) → pulses GPIO 61 + `GF_CMD_SENSOR_INIT`, returns `WINBIO_BLANK_PAYLOAD`.
     - `IOCTL_BIOMETRIC_CALIBRATE` (`0x0044000C`) → no-op/cached OTP check, returns `WINBIO_CALIBRATION_INFO`.
     - `IOCTL_BIOMETRIC_GET_SENSOR_STATUS` (`0x00440010`) → returns `WINBIO_DIAGNOSTICS` (`WINBIO_SENSOR_READY`).
     - `IOCTL_BIOMETRIC_CAPTURE_DATA` (`0x00440014`) → **blocks (pended in manual WDF queue, cancellable!)** until:
       1. Signals FOD Overlay Service to show the white circle `(540, 2170, r=94)` + dim layer + optional HBM (`0x0FFE`).
       2. Waits for FT3680 FOD finger-down event (or GPIO 34 IRQ).
       3. Runs Goodix TA capture + match/enroll (`GF_CMD_SENSOR_CAPTURE_IMG` + `GF_CMD_ALGO_*`).
       4. Turns OFF HBM + hides FOD overlay.
       5. Completes IRP with `WINBIO_CAPTURE_DATA` containing a minimal vendor `WINBIO_BIR` carrying the **TA match/enroll result (`matched_fid`, `remaining_steps`, `quality`)**!
   - Optional vendor IOCTLs (`IOCTL_BIOMETRIC_VENDOR = CTL_CODE(0x44, 0x800+n, ...)`): used by our Engine/Storage adapters to invoke `ENUMERATE`, `REMOVE`, `BEGIN_ENROLL`, `COMMIT_ENROLL`, `SET_ACTIVE_GROUP` on the TA.
2. **Custom WBF Engine Adapter (`SpacewarEngineAdapter.dll`) + Storage Adapter (`SpacewarStorageAdapter.dll`) + Default `WinBioSensorAdapter` (or thin custom Sensor Adapter)**:
   - `WbioSrvc` loads adapters specified in the device's INF registry (`HKR, WinBio\Configurations\0`):
     ```ini
     HKR, WinBio\Configurations, DefaultConfiguration, 0x00010001, 0
     HKR, WinBio\Configurations\0, SensorMode,     0x00010001, 1          ; WINBIO_SENSOR_BASIC_MODE
     HKR, WinBio\Configurations\0, SystemSensor,   0x00010001, 1          ; Enables Windows Hello!
     HKR, WinBio\Configurations\0, AutoHold,       0x00010001, 1
     HKR, WinBio\Configurations\0, BiometricType,  0x00010001, 0x00000008 ; WINBIO_TYPE_FINGERPRINT
     HKR, WinBio\Configurations\0, SensorAdapterBinary,  0x00000000, "WinBioSensorAdapter.dll"
     HKR, WinBio\Configurations\0, EngineAdapterBinary,  0x00000000, "SpacewarEngineAdapter.dll"
     HKR, WinBio\Configurations\0, StorageAdapterBinary, 0x00000000, "SpacewarStorageAdapter.dll"
     HKR, WinBio\Configurations\0, DatabaseId,     0x00000000, "<NEW-GUID>"
     ```
   - **How Engine + Storage Adapters Bridge Goodix TA to Windows Hello**:
     - `EngineAdapterIdentifyFeatureSet`: parses `matched_fid` from the vendor BIR produced by `CAPTURE_DATA`, looks up the corresponding Windows `WINBIO_IDENTITY` (User SID) + `WINBIO_BIOMETRIC_SUBTYPE` in our Storage Adapter's SQLite/JSON mapping (`fid ↔ {SID, SubFactor}`), and returns `S_OK` + `Identity` + `SubFactor` to `WbioSrvc`!
     - `EngineAdapterUpdateEnrollment`: runs TA enroll step, returns `WINBIO_I_MORE_DATA` until `remaining == 0`, then `S_OK`.
     - `EngineAdapterCommitEnrollment`: saves template in TA (`GF_CMD_AUTH_SAVE_TEMPLATES`), records `{fid → SID, SubFactor}` in Storage Adapter.
     - `StorageAdapterDeleteRecord`: calls TA `GF_CMD_AUTH_REMOVE(gid, fid)` and removes the `{fid → SID}` mapping.

### 5.2 Windows Hello Signing, Test-Signing & VBS/ESS Constraints
- **Test Signing**: Spacewar WoA already runs with `testsigning = on` and a local self-signed test-signing certificate.
  - **KMDF/UMDF WBDI driver**: Loads cleanly under `testsigning = on` when signed with the local test-signing certificate (installed in `Trusted Root` + `Trusted Publishers`).
  - **WBF Adapter DLLs (`SpacewarEngineAdapter.dll`, `SpacewarStorageAdapter.dll`)**: Must be placed in `%SystemRoot%\System32\WinBioPlugIns\` AND **Authenticode-signed** with the trusted test certificate (Windows `WbioSrvc` verifies Authenticode signatures on plug-in DLLs; unsigned DLLs fail with `WINBIO_E_UNTRUSTED_COMPONENT` / Event ID 1108!).
- **VBS / Enhanced Sign-in Security (ESS)**:
  - Spacewar WoA runs **without Hyper-V / VBS / ESS** (`report_b726cd96.md` §3: no hypervisor present). Standard (non-ESS) Windows Hello Fingerprint works with `SystemSensor=1` + non-VBS WBF adapters without requiring Microsoft WHQL VBS enclave signing!
  - **Windows Hello Credential Prerequisite**: Windows Hello requires a **PIN** (NGC) configured on the local/Microsoft account first before Settings → Sign-in options allows enrolling a fingerprint.

---

## 6. Hard Blockers, Unknowns & Risk Matrix

| # | Blocker / Unknown | Severity | Why It Matters | How Stage 0/1 Resolves It |
|---|---|---|---|---|
| **B1** | Exact `QcTrEE.sys` `FunctionCode` & buffer layouts for `SecureAppService`, `PassThroughService`, and `MemShareService` | **RESOLVED (`PROVEN`)** | Needed to pack `TR_SERVICE_REQUEST` for `IOCTL_TR_EXECUTE_FUNCTION (0x00568004)`. | Verified by full ARM64 RE (`tier7-qctree-abi.md`) and live execution in `SpacewarFpBridge.sys v1.0.0.5` (`TR_SERVICE_REQUEST_RESPONSE = 16 B`, `innerPa` on separate 4 KiB page `+0x1000`). |
| **B2** | **SFS / FSListener & factory calibration (`persist/goodix/*.so`) loading** | **High** **`[IN PROGRESS]`** | `goodixfp64` uses `fs_backend_type = 2` (`fts_open` → `open()` + `qsee_fts_read_file()`) to load `/mnt/vendor/persist/goodix/{caliParamsInfo.so, BMatrix.so, ...}`. Without calibration loaded (`ALGO_INIT +0x24 = 0`), `ENROLL_IMAGE` returns `1060 (GF_ERROR_INVALID_BASE)`. | `FSListener=1` (listener `0x0A`) cold-boot verified cleanly on Spacewar; all 10 factory calibration `.so` files extracted read-only from UFS `Disk 0 part 1` (`persist` ext4) and staged in `\DriverData\QUALCOMM\{NFS,SFS}`. Active investigation: why `ALGO_INIT` produced zero HLOS listener callbacks in `QcTrEE.sys` WPP. |
| **B3** | **32-bit Physical Address (`< 4 GiB`) requirement in `tz_app_cmd_handler`** | **RESOLVED (`PROVEN`)** | TA loads `cmd_buf_phys_addr` as `uint32_t`. PA `>= 0x100000000` truncates. | Live-proven via `QcTrEE` `MemShareService::Alloc` (`PA = 0xFEC1D000 < 4 GiB`, non-cached, SHM-bridge registered). |
| **B4** | **HAT Validation on `GF_CMD_AUTH_ENROLL` (`1000, 3`)** | **RESOLVED (`PROVEN`)** | `gf_algo_enroll` normally requires Android Gatekeeper/Keymaster HAT. | `UNTRUST_ENROLL_EN (1003, 3, len=32, +0x1C=1)` live-proven `GF_SUCCESS (0)` — clears `require_hat = 0` inside TA (`0x01b9e0`), allowing `ENROLL_START` + `CAPTURE_IMAGE` + `ENROLL_IMAGE` without Keymaster. |
| **B5** | **Optical SNR at SDR Max (`0x0DBB`) vs. HBM (`0x0FFE`)** | **Medium** **`[PARTIALLY VERIFIED]`** | Without DSI `0x51 0x0F 0xFE`, max SDR white is ~480–672 nits vs. 1018 nits HBM. | `CAPTURE_IMAGE (1002, 3)` already returns `GF_SUCCESS (0)` live under SDR max `#FFFFFF` circle `(540, 2170, r=94)` (`spfp-fod-test.exe`); enroll/match SNR quality pending B2 (`base_ready = 1`). |
| **B6** | **Lock-Screen (`Winlogon` Secure Desktop) FOD Overlay** | **Medium** (`Stage 2`) | Normal user desktop windows cannot draw on the Windows Lock Screen (`WinSta0\Winlogon`)! | Run the FOD Overlay Helper as a **`SYSTEM` Windows Service** that spawns a tiny GDI/Direct2D topmost borderless window on **both** `WinSta0\Default` (for Settings/UAC) AND `WinSta0\Winlogon` (using `WTSGetActiveConsoleSessionId` + `CreateProcessAsUser` with `lpDesktop = "winsta0\\winlogon"`), triggered via named pipe/event from WBDI `CAPTURE_DATA`. |
| **B7** | **SPI14 Clock/Power State under Windows** | **RESOLVED (`PROVEN`)** | TZ calls `qsee_spi_open(14)` (`WAKEUP 1002, 9`), requiring `QUP1 SE6` clock (`VOTE0 bit 13`, `0x0011872C`). | Solved cleanly with zero direct GCC writes via `EpiI2cSpb v1.0.0.5` adding `clock("gcc_qupv3_wrap1_s6_clk", 1)` to `IC10` `AeoB` (`SE6 cbcr off=0`), plus mandatory `WAKEUP (1002, 9)` before `PRE_DETECT`/`DETECT_SENSOR` → GW9578 `chip_type=9, 224x192` live-proven! |

---

## 7. Implementation-Ready Architecture & Phased Bring-Up Roadmap

### 7.1 Proposed Repository / Module Layout (`spacewar-fingerprint/`)

```text
spacewar-fingerprint/
├── common/
│   ├── gf_wire.h                # Pure C: GF_QSEE_CMD_64, GF_CMD_HEADER, target/cmd enums, error codes
│   ├── gf_mbn_reassemble.py     # Builds 13,410,637 B goodixfp64.mbn from stock-rom/vx/firmware/goodixfp64.*
│   └── spacewar_fp_ioctl.h      # Shared IOCTLs between KMDF bridge, CLI, FOD overlay, and WBF adapters
├── kmdf_bridge/                 # SpacewarFpBridge.sys (KMDF 1.31, ARM64)
│   ├── Driver.c / Device.c      # Root-enumerated or ACPI\GF00 driver; \\.\SpacewarFpBridge
│   ├── GpioControl.c            # TLMM GPIO 2 (PWR), GPIO 61 (RST 11ms), GPIO 34 (IRQ rising-edge)
│   ├── QseeBridge.c             # Opens QcTrEE ({2A51AA84} or {AE865C08}+{EB3C7242}), <4GiB SHM buf, IOCTL_TR_EXECUTE_FUNCTION
│   └── SpacewarFpBridge.inf     # Signed with local test-signing cert
├── tools/
│   └── spfp-cli.c               # Stage 0/1 CLI: power, reset, irq-watch, ta-load, detect, version, capture, enroll, auth
├── fod_overlay/                 # SpacewarFodOverlay.exe (SYSTEM service + Winlogon/Default UI child)
│   ├── ServiceMain.cpp          # Listens for WBDI capture start/stop events; spawns overlay on active desktop
│   └── OverlayWindow.cpp        # Fullscreen dim + #FFFFFF circle (540, 2170, r=94) + optional DSI HBM 0x51 0x0FFE
├── wbdi_driver/                 # SpacewarFpWbdi.sys (UMDF2 or KMDF WBDI driver)
│   ├── WbdiDevice.c             # GUID_DEVINTERFACE_BIOMETRIC_READER + 5 mandatory IOCTL_BIOMETRIC_* + vendor IOCTLs
│   └── SpacewarFpWbdi.inf       # Installs WBDI + WinBio\Configurations\0 (SystemSensor=1)
└── wbf_adapters/                # Authenticode-signed DLLs installed to System32\WinBioPlugIns\
    ├── SpacewarEngineAdapter.cpp   # WINBIO_ENGINE_INTERFACE (dispatches TA capture/match/enroll via WBDI)
    └── SpacewarStorageAdapter.cpp  # WINBIO_STORAGE_INTERFACE (maps TA fid <-> Windows WINBIO_IDENTITY SID)
```

### 7.2 Phased Bring-Up Plan (Zero Boot-Risk Order)

#### Stage 0: Offline Prep + Safe Runtime TA & GPIO Probe — **`PROVEN` (2026-12-29)**
- `goodixfp64.mbn` (`13,410,637` B, 8 segments, `n=fingerprint=True`) losslessly reassembled via `spacewar-fingerprint/common/gf_mbn_reassemble.py`.
- `EpiI2cSpb v1.0.0.5` (`spacewar-qup`) added `clock("gcc_qupv3_wrap1_s6_clk", 1)` to `IC10` `AeoB` (zero direct GCC writes; `VOTE0 s6_b13=1`, `SE6 cbcr off=0`).
- `SpacewarFpBridge.sys v1.0.0.5` (Demand-Start KMDF 1.31 ARM64, maps only GPIO 2/34/61 individual 4 KiB pages, 0 FP arithmetic, 680/680 x64 ASan wire tests passing) live-proven on Nothing Phone (1):
  - GPIO 2 HIGH → GPIO 61 11 ms LOW→HIGH → **GPIO 34 IRQ `0 → 1`** (GW9578 POR live).
  - `TA_LOAD (0x32000101)` → `WAKEUP/SPI_OPEN (1002, 9)` → `PRE_DETECT (1002, 0)` → `DETECT_SENSOR (1002, 1)` → **`GF_SUCCESS (0)`: `chip_type=9` (GW9578 Shenzhen), `224×192`**!
  - `SENSOR_INIT (1002, 2)` → `ALGO_INIT (1001, 0)` → `GET_VERSION (1003, 7)` (`Shenzhen_v_2.00.40.06.14.57`, `Preprocess_v_1.01.02`, `CDFake_v_2.53.20.08.01`, `Shenzhen_MP_OLED_INNER_1.0.3.27.06B`) all `GF_SUCCESS (0)`.

#### Stage 1: Raw Optical Capture + Enroll + Match CLI — **`IN PROGRESS` (2026-12-29)**
- `UNTRUST_ENROLL_EN (1003, 3)`, `SET_ACTIVE_GROUP (1000, 0)`, `ENUMERATE (1000, 7)`, `ENROLL_START (1000, 3)`, `CAPTURE_IMAGE (1002, 3)`, and `CANCEL (1000, 8)` all live-proven `GF_SUCCESS (0)` with interactive `spfp-fod-test.exe` (`#FFFFFF` circle `(540, 2170, r=94)` at SDR max).
- `QcTrEE\Parameters\FSListener = 1` cold-boot verified cleanly; all 10 factory optical calibration files (`BMatrix.so`, `caliParamsInfo.so`, `HLBMatrix.so`, `cali_data.so`, etc.) extracted read-only from UFS `Disk 0 part 1` (`persist` ext4).
- Active blocker: resolving `ALGO_INIT +0x24 = 0` / `ENROLL_IMAGE -> 1060 (GF_ERROR_INVALID_BASE)` (zero HLOS listener callbacks during `ALGO_INIT`), then completing 10/10 CLI enroll & match.

#### Stage 2: Production FOD Overlay + `FT3680Touch` Hook + HBM (2–3 days)
1. Add lightweight FOD hit-test IOCTL / event notification to `spacewar-ft3680` (`\\.\FT3680Ctrl`, checking `(x-540)^2 + (y-2170)^2 <= 94^2` on active touch, plus optional suspend gesture `0xCF=0x02` + `0xE1` 9-byte read for screen-off FOD).
2. Build `SpacewarFodOverlay.exe` SYSTEM service capable of rendering the dimmed fullscreen + `#FFFFFF` `(540, 2170, r=94)` circle on both `WinSta0\Default` and `WinSta0\Winlogon`.
3. If Stage 1 showed SDR max insufficient, wire a 1-packet DSI DCS `0x51 0x0F 0xFE` HBM toggle IOCTL into `Akatsuki/Epinephrine` display driver.

#### Stage 3: WBF (`WBDI` + Engine/Storage Adapters) → Native Windows Hello (3–5 days)
1. Implement `SpacewarFpWbdi.sys` exposing `GUID_DEVINTERFACE_BIOMETRIC_READER` + 5 mandatory `IOCTL_BIOMETRIC_*` + vendor IOCTLs delegating to `SpacewarFpBridge.sys` + `SpacewarFodOverlay.exe`.
2. Implement and test-sign `SpacewarEngineAdapter.dll` and `SpacewarStorageAdapter.dll` → install to `%SystemRoot%\System32\WinBioPlugIns\`.
3. Install `SpacewarFpWbdi.inf` with `SystemSensor=1`, restart `WbioSrvc`, verify device appears in **Settings → Accounts → Sign-in options → Fingerprint recognition (Windows Hello)**, enroll a finger, and verify Lock Screen + UAC unlock!

---

## 8. Brief Linux (`fprintd` / `libfprint` / `qseecom`) Portability Comparison

If fingerprint support is also desired on **postmarketOS / mainline Linux** for `spacewar`:
- **Same Hardware Constraint**: Mainline `sm7325-nothing-spacewar.dts` reserves `gpio-reserved-ranges = <56 4>` because SPI14 (`0xA98000`) is TZ/XPU-locked. Path B (pure Linux `spidev` driver) is equally impossible on Linux.
- **Linux Path A is Actually Easier for Prototyping!**
  - Mainline Linux already has **`drivers/firmware/qcom/qcom_qseecom.c`** (and downstream `qseecom` / `qseecomd`), **`qcom_scm` SHMBridge (`0x02000c1c/1e`)**, and standard `gpiod` for GPIO 2/34/61!
  - However, upstream **`libfprint`** does NOT currently ship a QSEECom/Goodix-TZ backend (and mainline `qcom_qseecom` focuses on UEFI/keymaster clients, needing a small kernel module or `qseecom` ioctl wrapper to load `goodixfp64.mbn` + send `GF_QSEE_CMD_64`).
  - **Shared Asset**: The exact `gf_wire.h` protocol, `gf_mbn_reassemble.py`, GPIO 2/34/61 sequencing, and RM692E5 DCS `0x51 0x0F 0xFE` HBM logic documented in §§1–2 are **100% OS-agnostic** — a single C core library can power both **Windows WBF** and a **`libfprint` / `fprintd` driver** on postmarketOS!
