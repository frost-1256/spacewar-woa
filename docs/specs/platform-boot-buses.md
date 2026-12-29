English | [日本語](platform-boot-buses.ja.md)

# Platform Boot Chain, Buses, Firmware RE & Windows Quirks Specification

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325` / Kodiak, Nothing OS 3.2 firmware + Windows 11 ARM64 22H2).

Exhaustive synthesis of reverse engineering across the stock boot chain (`abl.img`, `xbl.img`, `xbl_config.img`), standalone **Das U-Boot** multiboot, `Mu-Silicium` UEFI / `Silicium-ACPI` DSDT `v36`, `qcpep7325.sys` / RPMh / RSC TCS / cmd-db / `qcabd.sys` / `qcppx7280.sys`, `qcglink7325.sys` / `qcspmi7325.sys`, `qcpil.sys` / `qcsubsys7325.sys`, `qci2c7325.sys`, UFS storage (`storufs.sys`), and Windows platform quirks.

---

## 1. Stock Boot Chain & Standalone Das U-Boot Multiboot

### 1.1 Stock `abl.img` & `xbl.img` / `xbl_config.img` (**STATIC / PROVEN**)

| Image | Size (bytes) | Build / Key Facts |
|---|---:|---|
| **`abl.img`** | `274,432` (`0x43000`) | 32-bit ELF `ET_EXEC` container (entry `0x9FA00000`, `ABOOT FV` `0x200000`) wrapping LZMA-compressed AArch64 `LinuxLoader.efi` (`495,616` B). **Contains zero ACPI tables/producers.** |
| **`xbl.img`** | `3,690,496` (`0x385000`) | ELF64 AArch64 (`BOOT.MXF.1.0-01002-LAHAINA-2`, `KodiakLAA`). Outer FFSv2 FV at `0x9FC00000` (offset `0x92000`, len `0x272000`) with `Sec` (TE), `uefiplat.cfg`, gzipped **FV-A** (52 PE32), gzipped **FV-B** (43 PE32), plus raw `XBLRamDump.dll` at `0x8072F000`. **Contains zero OS ACPI tables/producers** (`EnableACPIFallback = 0x0`). `DALSys.efi` holds an internal 3,949 B, 23-node IORT template consumed by `HALIOMMU`. |
| **`xbl_config.img`** | `229,376` (`0x38000`) | `CFGL` container holding `/pmic_settings.bin` (PSI2 8-byte register-write stream, `94,172` B) and four LPDDR5 DCB training files (`/6018_{8,7}_0100_{0,1}_dcb.bin`). |

- **Where ACPI tables actually come from:** Custom **`Mu-Silicium`** UEFI (`AcpiTableDxe` + `AcpiPlatformDxe` + `Silicium-ACPI` `DSDT.aml`, `SSDT.aml`, `APIC`, `CSRT`, `DBG2`, `FACP`, `GTDT`, `IORT`, `PPTT`, `SPCR`).
- **XBL display LDO init (`XBLRamDump.dll`, STATIC):** Directly configures & enables 5 rails in order: **`PM8350C LDO8` (1.8 V)** → **`PM7325 LDO6` (1.2 V)** → **`PM8350C LDO10` (0.88 V)** (mislabeled "LDO5" in log) → **`PM8350C LDO12` (1.8 V)** → **`PM8350C LDO13` (3.0 V)**.
- **Touch 2.8 V rail (`PM8350C LDO3_C`):** Zero references in `xbl.img`, `xbl_config.img`, or `pmic_settings.bin` (`0x4240/41/45/46` occur **0 times** while `LDO8_C` is initialized in full — proving the PSI2 decoder). Pre-Windows `LDO3_C` power comes from PMIC OTP/PBS or AOP defaults (**STATIC**).
- **Key `uefiplat.cfg` memory regions:** `PIL Reserved` `0x85800000–0x9C700000`; `ABOOT FV` `0x9FA00000–0x9FBFFFFF`; `UEFI FV` `0x9FC00000–0x9FE71FFF`; `HYP RESERVED` `0xB0000000–0xC0000000`; `TZApps Reserved` `0xC1800000–0xC50FFFFF` (no TGCM entry).
- **Stock DTBO (`dtbo.img`, `25,165,824` B):** 69 entries; Spacewar touch overlay is **entry 53** (offset `0x8E9615`, size `0x2F245`, `focaltech,ic-type = 0x3658D488` / `_FT3658U`).

### 1.2 Standalone Das U-Boot Multiboot (`boot_<slot>`, **PROVEN**)

- `u-boot-spacewar.img` (~644 KiB) flashed to `boot_<slot>`, auto-booting **Android (LineageOS 24.0)** after 2.5 s countdown (`simplefb` `0xE1000000`, `1080×2400`).
- **8-item menu:** Android (ESP `/EFI/spacewar/android-boot_<slot>.img`), Windows 11 (`/EFI/spacewar/Mu-spacewar.bin`), Recovery (strips `androidboot.force_normal_boot=1`), USB Serial Console (PID `0xd00e`, `slot_success` / `andlog`), U-Boot Fastboot (PID `0xd00d`), ABL Fastboot (writes `0x02 << 1` to PMK8350 `SDAM_2` **`0x7148`** and resets), Restart, Power off.
- **Keymaster FBE rule:** Pack v3 header `os_version` (offset `0x10`) with exact match to installed Android `boot.img` (**`0x220001AA`** for LineageOS 24.0 / `17.0.0` / `2026-10`). Wrong value causes TrustZone Keymaster to reject `/data` FBE unwrap.
- **A/B `slot_success`:** UFS LUN 4 (`4096 B` blocks, 96 entries; `boot_b = scsi 4:35`). Sets GPT attribute Bit 54 (`Successful=1`), clears Bit 55 (`Unbootable=0`), updates primary+backup CRC32 — prevents 7 Windows-only boots from decrementing `Tries` to `0`.
- **UFS warm-attach & `AGGRE1` QoS fix:** Warm-attach when `HCE&1 && (HCS&0xF)==0xF`; keep `GCC_UFS_PHY_GDSC` (**`0x177004`**) ON (`DM_FLAG_LEAVE_PD_ON`) across handoff so `16e0000.interconnect` never hits `ESR 0x96000010` reading `xm_ufs_mem` QoS (`0x016EA008`). Android pinned: kernel `0xA0080000`, preserved FDT `0xAE000000` (`597,877` B), initrd `0xAE83C000..0xAFFFEC59`, `DAIFSet #15` + `ISB`.

---

## 2. `qcpep7325.sys`, `qcabd.sys`, `qcppx7280.sys` & RPMh / RSC Architecture (**STATIC / PROVEN**)

### 2.1 `qcpep7325.sys` (`ACPI\QCOM0A17` / `PNP0D80`, base `0x140000000`)

- **Registers only DPM & PPM — NOT ACPI:** `PoFxRegisterPluginEx` (`0x25D480..0x25D558`) sets `AcceptDeviceNotification = 0x765F0` (41-entry table `0x1BE9E0`), `AcceptProcessorNotification = 0x89060` (`0x1BECA0`), and leaves **`AcceptAcpiNotification = NULL`**.
- **Closed 12-name `Resources` registry table (`0x203C8`):** Reads `HKLM\...\Enum\ACPI\QCOM0A17\<inst>\Device Parameters\Resources\ResourceList` (`0x24D8E0`). Only known names (`NSTC`, `DSGP`, `SRDL`, `CSRL`, `GBDL`, `UDDN`, `CCGP`, `VRDL`, `MTPS`, `DMPP`, etc.) are parsed — arbitrary keys like `"TSC1"` are silently ignored. **`DMPP`** is the generic host for `DEVICE`/`COMPONENT`/`DSTATE` AeoB records.
- **D-state executor (`0x0C1828`):** Checks `comp->+0x18 == DVAL` (`0xFFF` = unset). Repeated identical D-state calls early-out as no-ops; packet path passes `run_exit = 0`. Calls action dispatcher `0x0B3368` (class tag `5` = `PMICVREGVOTE` → `0x0AD1E8`).
- **PPP shadow / dedupe table (`G = 0x140204978`, `VoteForPppResource` `0x1582D0`):** 3-level index `[drv_id < 0x11][set < 2][res_id < 0x16E]`. Stores per-client vote + last-applied `0x60`-byte aggregate. **Suppresses MMIO transmission** when per-client vote OR re-aggregated request is unchanged! Default `cmd+0x58 = 2` (`PPP_DRV_HLOS`). Reset only by `ReinitializePppFramework` (`0x157810`, via D0Entry `0x04D140`).
- **WPP logging:** 71 distinct WPP modules; autologger session GUID **`{2C89C855-6301-41F9-BF56-63416DFE9CA9}`** (note: `LogFileMode=0x400` is RAM-only buffering — use file mode + `FlushTimer=1` to capture ETLs). Three primary RPMh library GUIDs: `G1 {4e3aeace-0120-3f12-a3b8-b0f231c22453}` (`0x1B67F0`), `G2 {b844d345-3584-316e-f5dd-a946e820b3eb}` (`0x1B6810`).

### 2.2 `apps_rsc` DRV2 & AOP `cmd-db` (**STATIC**, verified from `qcpep7325.sys`)

Hard-coded in `.data` table `0x1401C0AE8 → 0x1401D1030` (mapped `RW|NOCACHE` at `0x1526B0`):
- **RSC DRV2 base:** **`0x18220000`**, len `0x20000` (`apps_rsc` @ `0x18200000`). **8 TCS**, **16 cmd slots/TCS**, TCS stride **`0x2A0`**, slot stride **`0x14`**. Active set uses **TCS 0 & 1** (picks highest free); sleep/wake use **TCS 2–7**.
- **GIC distributor map (`0x152578`):** `0x17A00000`, len `0x170000` (masks/unmasks **`INTID 37`** = SPI 5, DRV2 completion IRQ).
- **AOP `cmd-db` lookup (`0x156750`):** Read `base = *(u32*)0x0C3F000C`, `size = *(u32*)0x0C3F0010` (mapped via `0x0C300000`, len `0x100000`). Header magic **`0x0C0330DB`**, version `1`. Entries (stride `0x18`): `{u64 name_le, u32 prio[2], u32 addr, u16 len, u16 off}`. LDO names: `"ldoc3"`, `"ldoc8"`, etc.

| Offset (from `0x18220000`) | Register | Use in `qcpep` |
|---|---|---|
| `0xD00` / `0xD04` / `0xD08` | `IRQ_ENABLE` / `STATUS` / `CLEAR` | Low 4 bits; write `1<<T` to clear |
| `0xD10 + T*0x2A0` | `CMD_WAIT_FOR_CMPL` | Completion mask |
| `0xD14 + T*0x2A0` | `CONTROL` | bit 16 `AMC_EN`, bit 24 `TRIGGER` |
| `0xD18 + T*0x2A0` | `STATUS` | bit 0 = idle (asserted before write) |
| `0xD1C + T*0x2A0` | `CMD_ENABLE` | Active slot bitmask |
| `0xD30 + T*0x2A0 + i*0x14` | `CMD_MSGID` | `0x10008 \| (resp_req << 8)` |
| `0xD34` / `0xD38` / `0xD40` | `CMD_ADDR` / `DATA` / `RESP_DATA` | LDO vote = up to 3 writes: `X+4` enable (`0/1`), `X+0` **mV** (`µV/1000`), `X+8` mode |

- **Watchdog:** `10 s` at `19.2 MHz` (`0xB71B000` ticks).
- **Wedge hypothesis verdict (`report_ppp_wedge.md`):** Premature send-tail retirement at `0x155108` is **EXCLUDED / REFUTED** (`0x155108` sleeps on `KeWaitForSingleObject`, it never clears/orphans the request). Conditional lost-completion stall remains **OPEN** (if `IRQ_STATUS` bit `T` or `GIC` INTID 37 callback never drains).

### 2.3 `qcabd.sys` (`ACPI\QCOM0427`) & `qcppx7280.sys` (`ACPI\QCOM0A96`)

- **`qcabd.sys`:** Pure SPB-to-IOCTL shim (`\Device\RESOURCE_HUB`, `IOCTL_SPB_EXECUTE_SEQUENCE` `0x41808`, 10-slot client registry at `0x06480`, interface `{2b0fde10-ded1-40c1-af2e-031836a066a8}`). Client register IOCTL `0xC3502FA4`, unregister `0xC3502FA8`. `qcpep` registers slave **`1`** (`PEP0.GEPT=1`) with read `0x9C414000` / write `0x9C414004` to receive 21-byte AML `DBUF` packets (`DVAL` + ANSI `DEID`). `WdfDeviceSetStaticStopRemove(FALSE)`; surprise removal bugchecks **`0x14E`** (`SOC_CRITICAL_DEVICE_REMOVED`).
  - *Latent bugs:* Leaks `FILE_OBJECT` ref on client arrival; removal scan loop (`0x28B0`) skips already-bound slots before checking event type.
- **`qcppx7280.sys`:** Boot-start ACPI-only PEP (`PoFxRegisterPlugin`, `AcceptAcpiNotification=0x54D0`, provider GUID `{11BB6DA3-32F8-443D-886F-2811CD201BB7}`). Claims **only 5 names**: `\_SB`, `\_SB.PCI1`, `\_SB.PCI1.RP1`, `\_SB.P1RR`, `\_SB.R1RR`. Rejects `\_SB.TSC1`; does not call `PoFxRegisterDevice`.

---

## 3. `qcglink`, `qcspmi`, `qcpil`, `qcsubsys` & `qci2c`

### 3.1 `qcglink7325.sys` (`ACPI\QCOM0A84`) & `qcspmi7325.sys` (`ACPI\QCOM0A0B`)

- **GLINK SSR & ring buffer:** `glink_ssr` descriptors (`0x21250`, stride `0x90`) for `mpss`, `lpass`, `cdsp`, `wpss`. Always-on in-memory log ring at **`B + 0x30210`**, len `0x6000` (512 × `0x30` B entries; next index `u32` at `B + 0x36D18`).
- **`qcspmi7325.sys` (`\Device\Spmi\SUPERUSER`, max 3 concurrent opens, 2 held by `qcpmic`/`qcpmicgpio`):**
  - Read IOCTL **`0x85B5240C`** (`METHOD_BUFFERED`, `in {ULONG prio=0; ULONG (SID<<16)\|Addr16; ULONG count;}`, `out count B`). Wraps within 256-byte peripheral page!
  - **Do NOT send** `0x85B52410` (write), `0x85B52414` (RMW), or `0x85B52418` (PPID table update).
  - Direct-call interface GUID `{72c96e71-eb2d-48e3-99ac-9894a59f9c4c}` (`0x70` B, bound via internal IOCTL `0x85B52223`). Device class GUID `{a44da282-4b15-4271-82c3-a69a08119097}`.
  - PMIC SIDs (`spacewar.dts`): `0` `PMK8350`, `1` `PM7325`, `2` `PM8350C`, `3` `PM8350B`, `4` `PMR735A`.

### 3.2 `qcpil.sys` (`ACPI\QCOM06E0`) & `qcsubsys7325.sys` (`ADSP`/`WPSS`)

- **`qcpil.sys` (`\Device\PIL`, `GUID_DEVINTERFACE_PIL_TZ = {E2EB84C1-4068-4994-A48F-F3AC0D38DC29}`):** Fails `EvtDeviceAdd` with `0xC0000001` if `Device Parameters\SubsystemLoad` is missing (must be inside `Device Parameters`, not a sibling of it! Created by `qcpilEXT7325.inf`). DMF helper `0x52088` never returns NULL.
- **`qcsubsys7325.sys`:** WPSS (`QCOM0AE2`) requires `HKR\Mappings` from `qcwlan_ext_wpss7325.inf` (else `0xC0000225` `STATUS_NOT_FOUND` at `0x1E1B0`), `PIL\SubsystemLoad\WPSS` (`0x9AE00000`, size `0x01900000`, align `0x100000`), and `PDSR\json\wpssr\path`.
- **Resolved `BugCheck 0x0A` QMI mutex race (**PROVEN**):** Call RVA **`0x4B214`** waits on uninitialized QMI mutex at `image + 0x76568` (initialized only on SSDD `QCOM0A20` registration `0xB3C50 → 0x4B6C8 → 0x48210`).
  - **Fix (DSDT `v35+`):** `WPSS._DEP = { \_SB.SSDD }`; `ADSP._DEP = { PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR }` (omit uninstalled `ARPC`). Paired with Nothing's stock reassembled **`spacewar_adsp.mbn`** (`adsp.mdt` + `adsp.b00..b36` from stock `modem.img`), `battmgr.jsn` (`charger_pd`), and `ADSP\Interfaces = {PIL_TZ, GLINK}` → cold-boot battery works cleanly!

### 3.3 QUPv3 GENI Buses (`qci2c`, `qcspi`, `qcuart`, `qcGPI`) & TZ/Firmware Permissions (**STATIC / PROVEN**)

- **Active Spacewar QUPv3 Serial Engines** (QUP0 wrapper `0x009C0000` / GPI `0x00900000`, QUP1 wrapper `0x00AC0000` / GPI `0x00A00000`, SE stride `0x4000`; `QUP1 SE6` `0x00A98000` is Goodix fingerprint — do not touch):

| Wrapper.SE | SE MMIO | SPI → GSI | GCC ID | GPIOs (`FUNC=1`) | ACPI / Driver (`Status` live) | Peripherals & Notes |
|---|---|---|---|---|---|---|
| `0.1` (SE 1) | `0x00984000` | `602 → 634` | `0x46` | 4, 5 | `QCOM0A10\2` `I2C2` (**`EpiI2cSpb 1.0.0.4` `OK`**) | **AW21018** (`0x20`, Glyph), **FSA4480** (`0x42`, DP-AUX), PM8008, RTC6226 (**PROVEN** SpbCx + GIC 634 + `AeoB`/`PoFx` wrapper lease, coexisting with root `EpiI2c 1.0.0.7` via `BusLock`) |
| `0.2` (SE 2) | `0x00988000` | `603 → 635` | `0x48` | 8, 9 | Absent in DSDT (`ROOT\SYSTEM\0005` **`EpiI2c 1.0.0.7` `OK`**) | **TFA9873** (`0x34`/`0x35`, stereo amps, reset GPIO101; **PROVEN** 400 kHz GENI I²C via `I2C2` Audio `s2_clk` + QUP0 lease) |
| `1.1` (SE 9) | `0x00A84000` | `354 → 386` | `0x58` | 36, 37 | `QCOM0A10\A` `IC10` (**`EpiI2cSpb 1.0.0.4` `OK`**) | **sn-nci** (`0x28`, NFC `NFCD`; **PROVEN** SpbCx + GIC 386 `408 µs` + QUP1 lease provider) |
| `1.5` (SE 13) | `0x00A94000` | `358 → 390` | `0x60` | 52–55 | `QCOM0A0E\E` `SP14` + `QCOM0A88\1` `QGP1` (**`EpiGpi 1.0.0.4` + `EpiSpi 1.0.0.6` `OK`**) | **FT3680** Touch SPI (**PROVEN** 6 MHz GPI-DMA full-duplex, `PoFx` 48 MHz `perf_idx=2`, `CONFIG0.D2=0x00020008` DFS Lv2 `0x25`, `~605–643 µs` avg, 0 errors across cold boot) |
| `0.5` (SE 5) | `0x00994000` | `606 → 638` | `0x4E` | 22, 23 | `QCOM0A16\6` `UARD` (**`EpiUart 1.0.0.9` `OK`**) | Debug UART (2-wire; **PROVEN** all 8 live gates up to `3.0 Mbps` 64 KiB + `clock-cycle` + `PoFx` P-states `0..7`) |
| `0.7` (SE 7) | `0x0099C000` | `608 → 640` | `0x52` | 28–31 | `QCOM0A16\8` `UAR8` (**`EpiUart 1.0.0.9` `OK`**) | **WCN6750 Bluetooth HCI UART** (`BTH0` = `QCOM0A6B` child, 4-wire, **PROVEN** FW download + BLE HID enumeration) |

- **GCC Clock Vote Bank (`0x00152008` = `GCC + 0x52008`, LIVE-PROVEN 2026-12-28):** All 6 active SEs and their wrapper `m-ahb` / `s-ahb` / `core` / `core-2x` branches share APCS vote register **`0x00152008`** (Goodix `1.6` is separate at `0x00152000` bit 13). Conservative combined vote masks at `0x00152008`: `0.1 = 0x0BC0`, `0.2 = 0x13C0`, `1.1 = 0xBC0000`, `1.5 = 0x083C0000`, `0.5 = 0x83C0`, `0.7 = 0x203C0`. Live Stage 0A/0B (`EpiQupProbe`) proved:
  - At idle, `0x00152008 = 0x00000000` (all 6 SEs dynamically clock-gated; BT `0.7` votes `0x000203C0` when active). `s-ahb` has `HWCG=1` (`0x8000000A`).
  - APPS directly voting `0x00152008` wakes `core`, `core-2x`, `SE_CBCR` (`CLK_OFF=0`), and `CMD` (`ROOT_OFF=0`) in `<50 µs` with **zero TZ/XPU faults**!
  - Pre-configured hardware DFS/MND clocks: **`0.1`/`0.2`/`1.1` I²C = `19.200 MHz`** (`DFS en=1, lvl=0`); **`1.5` SPI = `48.000 MHz`** (`DFS en=1, lvl=2`, `0x2601 M=4 N=0xFFEA`); **`0.5` UART = `7.3728 MHz` MND**; **`0.7` BT UART = `48 MHz` MND**.
- **Live Silicon Stage 0B (`+0x68` / `+0x64` / FIFO vs GPI, PROVEN 2026-12-28):** Zero TrustZone/XPU blocks on all 6 target SEs! Directly correlates with OTA `devcfg` `qupv3_perms` (`0x9DAC`) 3rd word (`0` = FIFO/SE-DMA, `2` = GPI-DMA ONLY):
  - **`0.1` (`0x00984000`, Glyph/FSA4480):** `FW=0x0303` (I²C 0.3), **`+0x64 = 0x0` (FIFO ENABLED!)**, TX `16×32`, RX `16×32`.
  - **`0.2` (`0x00988000`, TFA9873):** `FW=0x0303` (I²C 0.3), **`+0x64 = 0x0` (FIFO ENABLED!)**, TX `16×32`, RX `16×32`.
  - **`1.1` (`0x00A84000`, NFC):** `FW=0x0303` (I²C 0.3), **`+0x64 = 0x0` (FIFO ENABLED!)**, TX `16×32`, RX `16×32`.
  - **`1.5` (`0x00A94000`, FT3680 Touch):** `FW=0x0102` (SPI 0.2), **`+0x64 = 0x1` (FIFO DISABLED → GPI-DMA ONLY!)**.
  - **`0.5` (`0x00994000`, Debug UART):** `FW=0x0204` (UART 0.4), **`+0x64 = 0x0` (FIFO ENABLED!)**, TX `16×32`, RX `16×32`.
  - **`0.7` (`0x0099C000`, BT UART):** `FW=0x0204` (UART 0.4), **`+0x64 = 0x0` (FIFO ENABLED!)**, TX `16×32`, **RX `32×32`**.
  - Live phone confirms `QCOM0A88\0..1` (`qcGPI`, GUID `{8574a19c-c3c0-4818-9c71-175657a5a9bc}`) are both `Status=OK`.
- **Zero `VOTE2` (`0x00152008`) Writes Law (**PROVEN** 2026-12-29):** `qcpep7325.sys` owns 29 clocks in `0x00152008` (including all 7 PCIe0/Wi-Fi `qcwlan7325` clocks on bits `0..5, 28`) using non-atomic RMW under its private lock. Writing `0x00152008` from any other driver causes intermittent async Arm SError `0x124/0x12`. Stage 2E + 3C (`spacewar-qup`) maps `0x00152000` strictly `PAGE_READONLY | PAGE_NOCACHE` across all 6 binaries and drives all clocks/BUSARB through clean-room `AeoB` + KMDF `PoFx` + `PowerLease`. Stock `qci2c7325`, `qcuart7325`, `qcgpi7325`, and `qcspi7325` are completely deleted from the Driver Store.
- **Bluetooth Private `qcuart` IOCTLs (**PROVEN** in `EpiUart 1.0.0.9`):** `qcbtfmuart_hsp7325.sys` issues non-standard IOCTLs directly to the UART driver beyond `ntddser.h`: **`0x001B00CC`** (func 51, `UART_CLOCKS OFF`, state `8`) and **`0x001B00D0`** (func 52, `UART_CLOCKS ON`, state `1`), plus `0x001B00C8` (func 50). `qcpep7325` S5/S7 clock table supports `0..7` up to `100 MHz` (`3.0 Mbps`; requesting `102.4 MHz` / `3.2 Mbps` triggers `BugCheck 0x14E`). **`EpiUart 1.0.0.9`** (`spacewar-qup`) replaces `qcuart7325.sys` live on both `COM1` (`0.5`) and Bluetooth `COM2` (`0.7`) using independent `AeoB` + `PoFx` with zero `VOTE2` writes.
- **`qci2c7325.sys` (`ACPI\QCOM0A10`, Keep `Start=4`!):** Dispatches `BSRC_I2CR.bin` / `BSRC_ICRS.bin` by 1-based `_UID` (`2, 4, 9, 10, 11`; note `I2C4`/`I2C9`/`IC11` = `0.3`/`1.0`/`1.2` are disabled in DTS). In `PrepareHardware` (`0x38A0`), unconditionally reads `GENI_IF_FIFO_DISABLE_RO` (`+0x64`), uses a `2000 ms` S0-idle D3 timeout that tears down clocks/BUSARB, and picks the **first** GPI interface without QUP filtering — enabling it triggers `WHEA 0x124`. Hardware GENI I²C cuts an AW21018 16–18ch burst from 10–40 ms CPU busy-wait down to **`765–877.5 µs` @ 400 kHz**.

---

## 4. Internal UFS 3.x Storage (**PROVEN**)

| Property | Value | Source |
|---|---|---|
| Controller / DSDT | `qcom,ufshc` @ **`0x01D84000`** (`0x3000` mem, `0x1D88000` ICE `0x8000`, `0x1D90000` HWKM `0x9000`); DSDT `UFS0` (`QCOM24A5`, `0x1C000`, GSI `0x129` = SPI `0x109 + 32`, `_CCA=1`) | DTS / DSDT |
| PHY | `qcom,ufs-phy-qmp-v4-yupik` @ `0x01D87000` (`0xE00`), **2 lanes/dir**, up to **HS-G4 Rate B 2-lane** | DTS |
| Capacity / Sector | `29,644,800 LBA × 4096 B` = **`121.43 GB`** (`113.09 GiB`, 128 GB class; chip ID runtime-only) | GPT live |
| Clocks / Reset | `core`/`unipro`/`ice` `75–300 MHz`; device reset **GPIO175** (`0xAF`, active-LOW); `GCC_UFS_PHY_GDSC` `0x177004` | DTS |
| Rails | VCC **`pm7325_l7`** (`2.952 V`, 800 mA), VCCQ **`pm7325_l9`** (`1.2 V`, 900 mA, no VCCQ2), `VDDA_PHY` **`pm8350c_l10`** (`0.88 V`), `VDDA_PLL` **`pm7325_l6`** (`1.2 V`) | DTS |
| Windows Driver | Inbox **`storufs.sys`** (`STOR=1`, `PUS3=1` via `PcdStorageIsUfs3=TRUE`). `SDC2` (`0x08804000`, microSD) disabled in both DTS & DSDT (`_STA=0`) | PROVEN |

---

## 5. DSDT `v36` Unbound Device Manager Nodes (42 Entries, Live 2026-12-28)

| Group | Count | Key ACPI IDs (DSDT name) | Disposition |
|---|---:|---|---|
| Cellular modem & diag | 24 | `QCOM0A1C` (`AMSS`), `QCOM04B4..04BF`/`06D4` (12 modem thermal), `0A6A` (`IPA`), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` | Unused until modem bring-up (`_STA=0` safe) |
| Replaced by OSS / disabled | 9 | `QCOM0A10`×5 (`qci2c`), `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | Superseded by OSS drivers |
| Debug / stubs | 6 | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | Safe to hide (`_STA=0`) |
| Pending features | 3 | `QCOM0A6C` (`GPS`/GNSS), `QCOM0AB0` (`NSP0`/CDSP), `QCOM06E5` (`SBTD`/ThermalMgr) | Future bring-up targets |

---

## 6. Windows Platform Quirks & Safety Rules

- **S4 Hibernate `BugCheck 0x124` (**PROVEN**, 2026-12-28):** Critical-battery (~2%) S4 hibernate (`SleepInProgress=5`) scans TrustZone-protected memory, triggering ARM64 external abort **`ESR = 0x96000010`**. **Fix:** `powercfg /h off` (`HibernateEnabled=0`) and Critical Battery Action = **Shutdown** (AC & DC).
- **Live `Epinephrine` update `BugCheck 0x10E`:** Do not run `devcon update` while DWM holds the active display driver; stage and reboot cleanly.
- **`ButtonConverter` virtual keyboard suppression:** `COL01` registers as a physical keyboard, hiding the touch keyboard. Disable **`HID\CONVERTEDDEVICE&COL01` only** (`ConfigFlags=1`); keep `COL02` (Volume) and `COL03` (Power).
- **Operational invariants:** Keep `bcdedit /debug off`, legacy `qcdxkm7325` `ConfigFlags=1`, `qci2c7325` `Start=4`, and `qcadcm7325` unloaded. Never live-overwrite DriverStore files (service offline via USB gadget).
- **PoFx / `HIDCLASS` trap (`0x10D/0xD` & `0xA0/0x600`):** `hidclass.sys` unconditionally forwards `SET_POWER` and registers the HID PDO with PoFx itself; a non-PPO KMDF FDO (`WdfDeviceInitSetPowerPolicyOwnership(FALSE)`) bugchecks **`0x10D/0xD`** in `FxPkgFdo::DispatchDeviceSetPower+0x124` if idled, and calling `PoFxRegisterDevice` from a minidriver causes duplicate-registration **`0xA0/0x600`**.
- **Dedicated early-boot crash dump:** Set `DedicatedDumpFile = C:\DedicatedDump.sys`, `DumpFileSize = 1024`, `CrashDumpEnabled = 2`, `AlwaysKeepMemoryDump = 1` under `Control\CrashControl` (offline SYSTEM hive) to capture pre-pagefile crashes.
