# Tier 5 Technical Specification: Bluetooth (`EpiBt`), NFC (`EpiNfc`), and GNSS (`EpiGnss`) for Nothing Phone (1) (`spacewar` / SM7325) on Windows 11 ARM64

**Status:** Read-only architectural & implementation specification  
**Target Platform:** Nothing Phone (1) (`spacewar`, Qualcomm SM7325 / Snapdragon 778G+ / Kodiak) on Windows 11 ARM64  
**Scope:** Independent open-source replacements for Qualcomm proprietary drivers:
- **Part A (`EpiBt`):** WCN6750 (`Moselle`) HCI UART Transport Bus Driver (`ACPI\QCOM0A6B` → `BthMini`) over proven OSS `EpiUart` (`COM2` / QUP0 SE7), replacing `qcbtfmuart_hsp7325.sys`.
- **Part B (`EpiNfc`):** NXP PN557/SNxxx I²C NCI 2.0 UMDF2 `NfcCx` Client Driver (`ACPI\NXP1001`) over proven OSS `EpiI2cSpb` (`IC10` / QUP1 SE1 `1.1`, 7-bit `0x28`).
- **Part C (`EpiGnss`):** QMI `LOC` (`0x10`, v02) UMDF2 GNSS Driver (`ACPI\QCOM0A6C` → `GUID_DEVINTERFACE_GNSS`) over `\\.\IPC` (`ACPI\QCOM0A0D` / QRTR), replacing `qcgnss.dll`.

> **Evidence Rule:** Every hardware address, GPIO, PMIC rail, ACPI method, firmware header, QMI message/TLV ID, and Windows DDI constant below is grounded in local artifacts from local workspace artifacts and EWDK `10.0.28000.0`. Any detail requiring live-silicon measurement is explicitly tagged **`[UNVERIFIED ON LIVE HW]`**.

---

## 0. Local Evidence Inventory

| Domain | Verified Local Sources |
|---|---|
| **ACPI / DSDT** | `silicium/Silicium-ACPI-fork/Platforms/Nothing/spacewar/Decompiled/DSDT.dsl` (`BTH0` L21373, `UAR8` L12751, `IC10` L12819, `NFCD` L17811, `GPS` L17701, `AMSS` L13245, `SSDD` L13272, `WPSS` L13318) |
| **Device Tree** | `silicium/Mu-Silicium/Resources/DTBs/spacewar.dts` (`qcom,wcn6750` L1373, `bt_wcn6750` L1415, `qupv3_se7_4uart` L13313/L19977, `i2c@a84000` / `nq@28` L20064–20100, `nfc` pinctrl L13509, `mpss@8b800000` L143, `qcom,mss@4080000` L8237) |
| **OSS QUP Drivers** | `spacewar-qup/src/uart/driver.cxx`, `spacewar-qup/src/core/geni_uart.hxx`, `spacewar-qup/src/core/pep_aeob.hxx`, `spacewar-qup/src/epiuart_ioctl.h`, `spacewar-qup/src/i2c_spb/driver.cxx`, `spacewar-qup/src/core/geni_i2c_irq.hxx`, `spacewar-qup/src/core/qup_geni_core.hxx` |
| **OSS IPC / QMI** | `spacewar-sensors/src/ipcr/ipcr_abi.hxx`, `spacewar-sensors/src/ADSP_SSC_SPEC.md` |
| **Stock ROM Blobs** | `stock-rom/parts/bluetooth.img` (FAT16: `msbtfw11.tlv`, `msbtfw11.mbn`, `msbtfw11.ver`, `msnv11.bin`), `stock-rom/parts/modem.img` (FAT16: `modem.mdt`/`b00..b28`, `modemr.jsn`), `stock-rom/vx/etc/libnfc-nxp.conf`, `stock-rom/vx/libnfc-nxp_RF.conf`, `stock-rom/vx/etc/libnfc-nci.conf`, `stock-rom/vx/lib/modules/5.4-gki/nfc_i2c.ko`, `stock-rom/vx/lib64/nfc_nci_nxp_snxxx.so`, `stock-rom/vx/etc/gps.conf`, `stock-rom/vx/etc/gnss_antenna_info.conf`, `stock-rom/vx/build.prop` |
| **Qualcomm WoA Reference** | `silicium/woa-kodiak/Drivers/Bluetooth/BTFMUART_HSP/{qcbtfmuart_hsp7325.inf,qcbtfmuart_hsp7325.sys,BSRC_BT.bin,msbtfw11.tlv,msnv11.bin}`, `Drivers/Bluetooth/AddVSCRegistry/qcbtaddvscregistry7325.inf`, `Extensions/Bluetooth/BTFMUART_HSP/qcbtfmuart_ext7325.inf`, `Drivers/GPS/{qcgnss7325.inf,qcgnss.dll}`, `Extensions/Subsystems/Modem/{qcsubsys_ext_mpss7325.inf,modemr.jsn}` |
| **Windows WDK (`10.0.28000.0`)** | `<EWDK>\km\bthxddi.h`, `<EWDK>\um\nfc\1.0\nfccx.h`, `<EWDK>\um\arm64\nfc\1.0\nfccxstub.lib`, `<WDK>\10.0.26100.0\shared\gnssdriver.h` |

---

# Part A — WCN6750 Bluetooth (`EpiBt`: `btqca` / HCI UART → Windows `BthMini`)

## A.1 Spacewar Hardware Map & Existing OSS UART Foundation

Nothing Phone (1) uses the **Qualcomm WCN6750 (`Moselle`)** Wi-Fi 6E / Bluetooth 5.2 combo SoC (`product_id = 0x0015`, `rom_build = 0x0101`). Bluetooth communicates with the AP over a dedicated 4-wire hardware-flow-controlled QUPv3 GENI UART, already proven live with our open-source **`EpiUart.sys` (`v1.0.0.5+`)** replacing `qcuart7325.sys`.

### A.1.1 Bus, ACPI, and Pin Assignment

| Resource | Value | Source |
|---|---|---|
| **BT ACPI Node** | `\_SB.BTH0`, `_HID = "QCOM0A6B"`, `_SUB = IDP07325` (via `Alias(\_SB.PSUB, _SUB)`), `_STA = 0x0F` | `DSDT.dsl:21373` |
| **BT Dependencies (`_DEP`)** | `\_SB.PEP0`, `\_SB.PMIC`, `\_SB.UAR8` | `DSDT.dsl:21377` |
| **UART Controller** | `\_SB.UAR8`, `_HID = "QCOM0A16"`, `_UID = 8`, `_STR = "QUP_0_SE_7,4W,BT"`, `COM2` (`\DosDevices\COM2`) | `DSDT.dsl:12751`, `EpiUart` |
| **UART MMIO & IRQ** | `0x0099C000` (size `0x4000`, QUP0 SE7 / slot `0.7`), GIC SPI `0x260` (608) → **ACPI GSI `640` (`0x280`)** | `spacewar.dts:19977`, `DSDT.dsl:12767` |
| **UART GENI Geometry** | FIFO mode (`+0x64 = 0`), FW `0x0204` (UART), TX FIFO 16×32-bit, **RX FIFO 32×32-bit** | `qup_geni_core.hxx`, `geni_uart.hxx:164` |
| **UART TLMM Pins (`qup07`)** | **GPIO 28** = CTS, **GPIO 29** = RTS (RFR), **GPIO 30** = TX, **GPIO 31** = RX | `spacewar.dts:13313–13395` |
| **BT Host-Wake IRQ** | **TLMM GPIO 31 (`0x1F`)** (UART RX line muxed/shared as `GpioInt(Edge, ActiveLow, Exclusive, PullDown)` on `\_SB.UAR8`) — **already wired in `EpiUart` (`gpioWake` → `wakeWork`)** | `DSDT.dsl:12774`, `uart/driver.cxx:529` |
| **BT Power/Reset (`BT_EN`)** | **TLMM GPIO 85 (`0x55`)** — declared in `BTH0._CRS` as `GpioIo(Exclusive, PullDown, IoRestrictionNone, "\_SB.GIO0", {0x0055})`; `bt_en_sleep` = output-low, pull-down | `DSDT.dsl:21401`, `spacewar.dts:1419,13995` |
| **BT SW Control / WLAN EN** | `qcom,bt-sw-ctrl-gpio` = **TLMM GPIO 86 (`0x56`)** (status input for SoC boot/crash state), `qcom,wl-reset-gpio` = **TLMM GPIO 84 (`0x54`)** (owned by Wi-Fi / WPSS; **do not touch**) | `spacewar.dts:1420–1421` |
| **ACPI SerialBus Quirk** | `BTH0._CRS` deliberately uses V1 macro **`UartSerialBus(115200, 8N1, FlowControlHardware, "\\_SB.UAR8")`** (`RevisionID = 1`) — keep V1 so both `qcuart7325` fallback and Resource Hub (`rhproxy` / `IOCTL_RH_QUERY_CONNECTION_PROPERTIES`) remain compatible | `DSDT.dsl:21393` |

### A.1.2 PMIC Power Rails & PEP Resource Descriptor (`BSRC_BT.bin`)

Cross-referencing `spacewar.dts` (`bt_wcn6750`, L1422–1440) with the decoded Qualcomm PEP AEOB binary `silicium/woa-kodiak/Drivers/Bluetooth/BTFMUART_HSP/BSRC_BT.bin` (1,282 bytes, magic `0x426F6541` `AeoB`, device `\_SB.BTH0`) yields the exact D0/D3 power rail set:

| WCN6750 Supply (DTS) | PMIC Regulator | RPMh Resource | `BSRC_BT.bin` PEP ID | D0 Voltage / Mode | D3 State |
|---|---|---|---|---|---|
| `vdd-aon`, `vdd-dig`, `vdd-rfacmn`, `vdd-rfa-0p8` | `pm7325_s7` | `smpb7` | `PPP_RESOURCE_ID_SMPS7_B` | `952 mV` (`0xE86C0`), en=1, mode=6 | `0`, en=0, mode=4 |
| `vdd-rfa1` (1.8-XO) | `pm7325_s1` | `smpb1` | `PPP_RESOURCE_ID_SMPS1_B` | `1900 mV` (`0x1CFDE0`), en=1, mode=6 | `0`, en=0, mode=4 |
| `vdd-rfa2` (1.3-RFA) | `pm7325_s8` | `smpb8` | `PPP_RESOURCE_ID_SMPS8_B` | `1256 mV` (`0x132A40`), en=1, mode=6 | `0`, en=0, mode=4 |
| `vdd-asd` (Antenna Switch) | `pm8350c_l11` | `ldoc11` | `PPP_RESOURCE_ID_LDO11_C` | `2800 mV` (`0x2AB980`), en=1, mode=6 | `0`, en=0, mode=4 |
| `vdd-ipa-2p2` | `pm8350c_s1` | `smpc1` | `PPP_RESOURCE_ID_SMPS1_C` | `2200 mV` (`0x2191C0`), en=1, mode=6 | `0`, en=0, mode=4 |
| `vdd-io` (1.8V I/O) | `pm7325_l19` | `ldob19` | *(omitted — always-on 1.8V VDDIO)* | `1800 mV` (`init-voltage`) | Always-on |

**Critical Integration Fact:** `EpiBt` MUST register `\_SB.BTH0` with `qcpep` via **PoFx** (`PoFxRegisterDevice` / `WdfDeviceAssignS0IdleSettings` + `HKR, Resources, BinaryPath` or an embedded AEOB buffer matching `BSRC_BT.bin`, identical to `spacewar-qup/src/core/pep_aeob.hxx` + `pep_client.hxx`!) so that `D0Entry` / `D0Exit` votes these five rails cleanly through PEP without violating the no-raw-RPMh-vote rule. Note that `qcom,wcn6750` (Wi-Fi) shares `smpb7`/`smpb1`/`smpb8`, so PEP reference-counting is mandatory for Wi-Fi + BT coexistence.

---

## A.2 WCN6750 Firmware Inventory & Binary Audit

Parsing `stock-rom/parts/bluetooth.img` (FAT16, 4096 B/sector) and comparing against `woa-kodiak/Drivers/Bluetooth/BTFMUART_HSP/` reveals both **TLV** and **ELF (`.mbn`)** firmware formats:

| File | Source | Size (B) | Format / Metadata | Key Notes |
|---|---|---|---|---|
| `/image/msbtfw11.tlv` | **Stock Spacewar** (`bluetooth.img`) | `141,016` | TLV Type `0x01`, `prod_id=0x0015`, `rom_build=0x0101`, `patch_ver=0x45B7`, `sign_ver=1` | Matches `msbtfw11.ver`: `BTFW.MOSELLE.1.1.0-00426-MSL_PATCHZ-1` |
| `/image/msbtfw11.mbn` | **Stock Spacewar** (`bluetooth.img`) | `163,960` | Signed ELF32 (`7F 45 4C 46`) | Used by Linux mainline `btqca.c` (`qca/msbtfw11.mbn` ELF loader) |
| `/image/msnv11.bin` | **Stock Spacewar** (`bluetooth.img`) | `5,827` | TLV Type `0x02`, **60 NVM tags** | TAG 1: `BTFW.MOSELLE.1.1.0-00456-MSL_PATCHZ-1`; **Spacewar-calibrated TAG 174 (158 B)** |
| `/image/msbtfw10.tlv` & `msnv10.bin` | Stock Spacewar (`bluetooth.img`) | `58,732` / `4,878` | `rom_build=0x0100` (v1.0 silicon) | Fallback only if SoC reports `rom_ver == 0x0100` |
| `msbtfw11.tlv` | `woa-kodiak` | `172,400` | TLV Type `0x01`, `prod_id=0x0015`, `rom_build=0x0101`, `patch_ver=0x688B` | Newer Windows Kodiak patch (already proven on Spacewar with `qcbtfmuart` + `EpiUart`) |
| `msnv11.bin` | `woa-kodiak` | `6,213` | TLV Type `0x02`, **64 NVM tags** | TAG 1: `BTFW.MOSELLE_C.1.1.0-00437`; generic TAG 174 (82 B) |

### Key Parsed NVM Tags (`msnv11.bin`)
- **TAG `0x02` (len 6):** Default placeholder BD_ADDR `AD 5A 00 00 90 64` (LE → `64:90:00:00:5A:AD`). Must be overridden at load time with either a device-unique address read from persist/registry or a deterministic locally-administered address (`(b[5] & 0xFC) | 0x02`).
- **TAG `0x11` (17, len 6):** `15 11 22 00 2E 00` — HCI UART transport / IBS / baud configuration (byte 0 bit 4 = IBS enabled; byte 2 = operational baud index, **must be patched in RAM before upload to match the negotiated UART baud rate `3.0 Mbps` (`0x0E`)** — `btqca_tlv_check_data()` in Linux `btqca.c` explicitly patches `NVM_TAG_NUM_17`!).
- **TAG `0x1B` (27, len 11):** `01 01 0A 28 00 00 00 FF FF 00 00` — Sleep / IBS parameters (byte 0 bit 0 = Deep Sleep / IBS enabled; idle timeout parameters).
- **TAG `0x23` (35, 120 B), `0x24` (36, 32 B), `0x53` (83, 8 B), `0x57` (87, 80 B), `0xAE` (174, 158 B stock vs 82 B kodiak):** RF TX power tables, SAR, and coexistence calibration. **Recommendation:** Support standard TLV format (`.tlv` + `.bin`) so `EpiBt` works with **either** Spacewar stock `bluetooth.img` (`msbtfw11.tlv` + `msnv11.bin`, preferred for Spacewar RF calibration `[UNVERIFIED ON LIVE HW]` for Windows stack compatibility) or proven `woa-kodiak` (`msbtfw11.tlv` + `msnv11.bin`) via `%SystemRoot%\System32\drivers\EpiBt\` or INF `CopyFiles`.

---

## A.3 Exact WCN6750 HCI UART Bring-Up & IBS Protocol

### A.3.1 UART Clock & Baud Rate Constraint (`EpiUart` Coupling)

A critical verified constraint in `spacewar-qup/src/core/geni_uart.hxx` (L25) and `pep_aeob.hxx` (L19–30):
- `pep::uartIndex()` publishes SM7325 `qcpep` RCG2 roots: `{7.3728, 14.7456, 29.4912, 32, 48, 64, 80, 96} MHz`. **`51.2 MHz` (required for `3.2 Mbps`) is NOT in `qcpep`'s table** (requesting an unsupported rate bugchecks PEP!).
- `EpiUart` enforces `110 <= baud <= 3,000,000` (`48 MHz` root ÷ 16 = **`3,000,000 bps`** exact, `M/N` from 300 MHz GPLL0-even).
- Notice `qcbtfmuart_hsp7325.sys` explicitly logs `"Uart un-support 3.2M "` and falls back to **`3,000,000 bps`**.
- **Therefore `EpiBt` MUST target `3,000,000 bps` (`48 MHz`, QCA baud code `0x0E`) directly** — zero changes required in `EpiUart`!

### A.3.2 Step-by-Step Bring-Up Sequence (`hci_qca.c` + `btqca.c`)

All HCI frames over UART use **H4 framing** (`0x01` Command, `0x02` ACL, `0x03` SCO, `0x04` Event) plus **QCA IBS** 1-byte sleep/wake tokens (`0xFC`, `0xFD`, `0xFE`).

| Step | Action / Wire Bytes | Expected Response / Timing |
|---|---|---|
| **1. Power & Reset** | PEP D0 votes 5 PMIC rails (`BSRC_BT.bin`). Open `BT_EN` GPIO (`0x55` / GPIO 85) via `IOCTL_GPIO_WRITE_PINS`: drive **LOW** (`0`), sleep **50 ms**; drive **HIGH** (`1`), sleep **150 ms** (WCN6750 cold-boot ROM ready). | WCN6750 ROM bootloader listens at `115200 8N1`, hardware RTS/CTS. |
| **2. Open & Configure `EpiUart`** | Open `\_SB.UAR8` via Resource Hub (`\\.\RESOURCE_HUB\<ConnectionId>`) or `\DosDevices\COM2`. Call `EPIUART_ON` (`0x001B00D0`), `IOCTL_SERIAL_SET_BAUD_RATE(115200)`, `8N1`, `IOCTL_SERIAL_SET_HANDFLOW` (`SERIAL_CTS_HANDSHAKE` + `SERIAL_RTS_HANDSHAKE`), `IOCTL_SERIAL_PURGE(0x0F)`. | Verify `CTS` asserted via `IOCTL_SERIAL_GET_MODEMSTATUS`. |
| **3. Read SoC Version (`QCA_READ_SOC_VERSION`)** | Send HCI VS cmd `0xFC00` (`EDL_PATCH_CMD_OPCODE`), sub-cmd `0x19` (`EDL_PATCH_VER_REQ_CMD`):<br>`01 00 FC 01 19` | Expect `HCI_EV_VENDOR` (`0x04 FF <len> 00 <product_id:4> <patch_ver:2> <rom_ver:2> <soc_id:4>`) followed by `HCI_EV_CMD_COMPLETE` (`0x04 0E 04 01 00 FC 00`). Verify WCN6750 (`rom_ver` high/low bytes → `0x11` for `msbtfw11` / `msnv11`). |
| **4. Switch to 3.0 Mbps (`qca_set_baudrate`)** | 1. Deassert host RTS (`IOCTL_SERIAL_CLR_RTS`)? *(No — keep flow control active until TX completes; flush TX first)*.<br>2. Send `EDL_SET_BAUDRATE_CMD_OCF` (`0xFC48`), baud code **`0x0E`** (`3,000,000 bps`):<br>`01 48 FC 01 0E`<br>3. Wait for TX drain + **10 ms** (or receive `0x04 FF 01 00` vendor event at old/new baud).<br>4. Call `IOCTL_SERIAL_SET_BAUD_RATE(3000000)` on `EpiUart`.<br>5. **WCN6750 Quirk:** Wait up to **50 ms** and **drop** the stray `HCI_EV_VENDOR` (`0x04 FF 01 00` / `0x04 0E ...`) confirmation emitted by WCN6750 on baud change (`hci_qca.c` `drop_ev_comp`)! | `EpiUart` switches `UAR8` RCG2 to `48 MHz`, `ser_m/s_clk` div=1 (`3.0 Mbps`). Verify with `EDL_PATCH_VER_REQ_CMD` (`01 00 FC 01 19`) at `3.0 Mbps`. |
| **5. Download Rampatch (`msbtfw11.tlv`)** | Parse 4-byte TLV header (`type = 0x01`, `tlv_len = le24`), skip 40-byte patch header (total 44-byte file header — wait: **`EDL_PATCH_TLV_REQ_CMD` (`0x1E`) transmits the ENTIRE file starting at byte 0** in chunks of up to **`MAX_SIZE_PER_TLV_SEGMENT = 243` bytes** (`0xF3`), NOT skipping the header!).<br>Each segment cmd (`0xFC00`):<br>`01 00 FC <len+2> 1E <len> <chunk[0..len-1]>`<br>Check `sign_ver` / `download_mode` (`tlv_patch.reserved1` / `config`): if `EDL_PATCH_CONFIG_CMD` (`0x28`) needed (skip-event bit), wait for `HCI_EV_VENDOR` (`0x04 FF 02 00 00` or `0x04 0E`) per chunk unless `skip_evt` is negotiated. | All `ceil(141016 / 243) = 581` chunks ACKed (`status == 0x00`). *(At 3.0 Mbps, ~141 KB transfers in < 600 ms.)* |
| **6. Patch & Download NVM (`msnv11.bin`)** | Parse `msnv11.bin` (`type = 0x02`, `tlv_len = le24`, followed by 60/64 `{u16 tag_id, u16 tag_len, u8 rsvd[8], u8 val[tag_len]}` records).<br>Before sending:<br>- **TAG `17` (`0x11`):** set `val[0] |= 0x10` (IBS enable) and `val[2] = 0x0E` (`3.0 Mbps`).<br>- **TAG `27` (`0x1B`):** set `val[0] |= 0x01` (IBS deep sleep) if IBS enabled, or `val[0] &= ~0x01` for Stage 1 no-IBS bring-up!<br>- **TAG `2` (`0x02`):** substitute provisioned 6-byte LE BD_ADDR.<br>Send via **`EDL_PATCH_TLV_REQ_CMD` (`0xFC00`, sub `0x1E`)** in ≤243-byte segments (same streaming TLV framing as rampatch!) OR per-tag via **`EDL_NVM_ACCESS_OPCODE` (`0xFC0B`, sub `0x01` `SET_REQ`: `01 0B FC <tag_len+3> 01 <tag_id_lo> <tag_len> <val...>`)** — note `EDL_PATCH_TLV_REQ_CMD` (`0x1E`) handles both 8-bit and >255 tags identically to Linux `btqca.c`! | Wait for final NVM TLV ACK + **100 ms** for patch commit. |
| **7. `HCI_Reset` & Build Info** | Send standard `HCI_Reset` (`01 03 0C 00`). Expect `04 0E 04 01 03 0C 00`. Optionally query `EDL_GET_BUILD_INFO` (`01 00 FC 01 20`) to log `BTFW.MOSELLE.1.1...`. | Controller is now running patched Bluetooth 5.2 firmware at `3.0 Mbps`! |
| **8. Set BD_ADDR (if not patched in TAG 2)** | Send `EDL_NVM_ACCESS_OPCODE` (`0xFC0B`), sub `0x01`, tag `0x02`, len `0x06`: `01 0B FC 09 01 02 06 <bd0..bd5>` (or `QCA_SET_BDADDR` `01 14 FC 06 <bd0..bd5>`). | Verify via `HCI_Read_BD_ADDR` (`01 09 10 00`). |

> **QCA Baud Rate Index Table (`0xFC48` / NVM TAG 17 `val[2]`):** `0x00` = 115200, `0x01` = 57600, `0x02` = 38400, `0x03` = 19200, `0x04` = 9600, `0x07` = 230400, `0x08` = 460800, `0x09` = 921600, `0x0A` = 1000000, `0x0B` = 1500000, `0x0C` = 2000000, **`0x0E` = 3000000**, `0x0F` = 3200000, `0x10` = 4000000.

### A.3.3 QCA In-Band Sleep (IBS) & `EpiUart` Clock-Gating Contract

When IBS is enabled (Stage 2; **disabled in Stage 1 via TAG 27 bit 0 = 0** for clean initial bring-up):
- **Single-byte out-of-band-framed tokens** inserted between H4 packets (never mid-packet):
  - **`0xFD`** = `HCI_IBS_WAKE_IND` (assert wake request)
  - **`0xFC`** = `HCI_IBS_WAKE_ACK` (acknowledge wake; peer UART is clocked & ready)
  - **`0xFE`** = `HCI_IBS_SLEEP_IND` (sender entering UART sleep)
- **Dual State Machine (`tx_ibs` + `rx_ibs`):**
  - **Host TX Wake (`ASLEEP → WAKING → AWAKE`):**
    1. Call **`EPIUART_ON` (`0x001B00D0`)** synchronously if UART clocks are off.
    2. Write single byte `0xFD` (`WAKE_IND`) and start 100 ms retransmit timer (up to 3 retries).
    3. On receiving `0xFC` (`WAKE_ACK`), transition `tx_ibs = AWAKE`, flush queued HCI CMD/ACL packets, start TX idle timer (e.g. `1000 ms`).
    4. On TX idle timeout: send `0xFE` (`SLEEP_IND`), set `tx_ibs = ASLEEP`; if `rx_ibs == ASLEEP`, call **`EPIUART_OFF` (`0x001B00CC`)**!
  - **Controller RX Wake (`ASLEEP → AWAKE`):**
    1. While UART clocks are off (`EPIUART_OFF`), `EpiUart` (`driver.cxx:515–544`) automatically arms **TLMM GPIO 31 (`0x1F`) ActiveLow Edge IRQ** (`wakeArmed = 1`).
    2. When WCN6750 starts transmitting `0xFD`, the RX start bit pulls GPIO 31 low → `EpiUart::gpioWake()` → `wakeWork()` → **`switchPort(d, 1)` turns UART clocks back ON automatically**!
    3. `EpiBt`'s continuous read pump receives `0xFD` (or notices wake) → ensures `EPIUART_ON` (`0x001B00D0`) refcount is held, replies `0xFC` (`WAKE_ACK`), sets `rx_ibs = AWAKE`.
    4. On receiving `0xFE` (`SLEEP_IND`), sets `rx_ibs = ASLEEP`; if `tx_ibs == ASLEEP`, calls **`EPIUART_OFF` (`0x001B00CC`)**!
  - **Important `[UNVERIFIED ON LIVE HW]` Check:** When `EpiUart` turns off clocks (`state = 8`) and relies on GPIO 31 edge wake, the very first `0xFD` byte's start bit triggers wake while the GENI RX sequencer is stopped, so that first `0xFD` byte may be lost before `rxStart()` completes. WCN6750's IBS firmware retransmits `0xFD` after ~100 ms until `0xFC` is returned (standard Qualcomm IBS behavior), which `EpiBt`'s RX parser handles cleanly. Confirm exact wake latency and whether `ExplicitRtsWakeup` (pulsing RTS via `IOCTL_SERIAL_SET_RTS` before `0xFD`) is needed on live WCN6750 silicon.

---

## A.4 Windows Bluetooth Extensible Transport Bus Driver (`EpiBt.sys` → `BthMini`)

### A.4.1 Two-Layer PnP Architecture (Replacing `qcbtfmuart_hsp7325.sys`)

Windows' inbox Bluetooth stack (`BthMini.sys` + `BthPort.sys`) does **not** bind directly to `ACPI\QCOM0A6B`. Instead, `EpiBt.sys` acts as a **KMDF 1.31 Bus Driver**:
1. **FDO (`ACPI\QCOM0A6B`, `EpiBt.inf`):**
   - Owns PEP PoFx power voting (`\_SB.BTH0`, 5 rails from `BSRC_BT.bin`), `BT_EN` GPIO (`0x55`), `EpiUart` (`\_SB.UAR8`) I/O target, WCN6750 firmware download, H4 packet framing/re-assembly, and IBS power management.
   - Enumerates a single static child PDO with Hardware ID **`EPI_BT\UART_H4`** (or compatible ID `QCA_SHB\UART_H4`).
2. **Child PDO (`EPI_BT\UART_H4`, `EpiBtRadio.inf` — or second section in `EpiBt.inf`):**
   - Uses inbox **`bth.inf`**:
     ```ini
     [EpiBtRadio.NT]
     Include = bth.inf
     Needs   = BthMini.NT

     [EpiBtRadio.NT.HW]
     Include = bth.inf
     Needs   = BthMini.NT.HW
     Needs   = BthLEExtendedAdvertisingOptIn.HW
     AddReg  = EpiBtRadio.HW.AddReg

     [EpiBtRadio.NT.Services]
     Include = bth.inf
     Needs   = BthMini.NT.Services

     [EpiBtRadio.HW.AddReg]
     HKR,, "VsMsftOpCode", 0x00010001, 0xFD70
     ```
   - `VsMsftOpCode = 0xFD70` enables Microsoft Bluetooth HCI Vendor Extensions (BLE advertising monitor, RSSI offload, etc.) supported by WCN6750 firmware (`qcbtaddvscregistry7325.inf:49`).

### A.4.2 Exact `bthxddi.h` IOCTL Contract (`<EWDK>\10.0.28000.0\km\bthxddi.h`)

All five BthX IOCTLs are **kernel-mode internal or standard `IRP_MJ_DEVICE_CONTROL`** requests using **`FILE_DEVICE_BLUETOOTH` (`0x41`)**, **`METHOD_NEITHER` (`3`)**, **`FILE_ANY_ACCESS` (`0`)**!
> **CRITICAL KMDF IMPLEMENTATION TRAP:** Because all five `IOCTL_BTHX_*` codes use **`METHOD_NEITHER`**, `WdfRequestRetrieveInputBuffer()` / `OutputBuffer()` will **FAIL**! You MUST register an **`EvtIoInCallerContext`** callback (or read `WdfRequestWdmGetIrp(req)->Parameters.DeviceIoControl.Type3InputBuffer` and `Irp->UserBuffer` — since `BthMini.sys` is a kernel-mode caller in `KernelMode`, those pointers are kernel system-space addresses!). Verify `WdfRequestGetRequestorMode(req) == KernelMode` and reject user-mode callers with `STATUS_ACCESS_DENIED`.

| IOCTL | Exact Hex (`CTL_CODE`) | Input Buffer (`Type3InputBuffer`) | Output Buffer (`UserBuffer`) | Behavior |
|---|---|---|---|---|
| `IOCTL_BTHX_GET_VERSION` | **`0x00410403`** | None | `BTHX_VERSION` (`{ ULONG Version = 1; }`, 4 B) | Return `BTHX_DDI_VERSION_1` (`0x00000001`). Complete synchronously. |
| `IOCTL_BTHX_SET_VERSION` | **`0x00410407`** | `BTHX_VERSION` (4 B) | None | Validate `Version == BTHX_DDI_VERSION_1`; else `STATUS_INVALID_PARAMETER`. |
| `IOCTL_BTHX_QUERY_CAPABILITIES` | **`0x0041040B`** | None | `BTHX_CAPABILITIES` (20 B) | Return: `MaxAclTransferInSize = 1021` (or `1024`), `ScoSupport = ScoSupportNone` (`0`) in Stage 1 (`ScoSupportHCIBypass = 2` for HFP/eSCO offload later), `MaxScoChannels = 0` (Stage 1) / `1` (Stage 2), `IsDeviceIdleCapable = TRUE`, `IsDeviceWakeCapable = TRUE`. |
| `IOCTL_BTHX_WRITE_HCI` | **`0x0041040F`** | `BTHX_HCI_READ_WRITE_CONTEXT` (`#pragma pack(1)`: `ULONG DataLen; UCHAR Type; UCHAR Data[DataLen];`) | `ULONG` (bytes written, 4 B, optional) | `Type` is `HciPacketCommand` (`0x01`) or `HciPacketAclData` (`0x02`). Prepend `Type` byte (already adjacent at `ctx->Type`!) and write `1 + DataLen` bytes to `EpiUart` (waking IBS first). Complete after UART TX completes (return `DataLen` in output `ULONG` if supplied). |
| `IOCTL_BTHX_READ_HCI` | **`0x00410413`** | `BTHX_HCI_READ_WRITE_CONTEXT` (only `Type` field inspected: `0x04` Event or `0x02` ACL — `BthMini` posts separate persistent read IRPs for Events and ACL!) | `BTHX_HCI_READ_WRITE_CONTEXT` (same buffer or `UserBuffer`; fill `DataLen`, `Type`, `Data[]`) | Park pending IRPs in **two manual WDF queues**: `evtReadQueue` (`Type == 0x04`) and `aclReadQueue` (`Type == 0x02`). When the UART RX state machine finishes reassembling a complete H4 packet (`0x04`: 2-byte hdr + `hdr[1]` payload; `0x02`: 4-byte hdr + `le16(hdr[2..3])` payload), pop a pending IRP from the matching queue, copy payload into `ctx->Data`, set `ctx->DataLen` & `ctx->Type`, and complete with `Information = FIELD_OFFSET(BTHX_HCI_READ_WRITE_CONTEXT, Data) + DataLen`! |

> **Note on `IOCTL_BTHX_GET_NEXT_HCI_PACKET` / `DEVICE_OPERATION`:** Verified directly against `<EWDK>\10.0.28000.0\km\bthxddi.h` (lines 1–117): **Windows `BthMini` DDI v1 defines ONLY the 5 IOCTLs above (`0x100`..`0x104`)**! There is no `IOCTL_BTHX_GET_NEXT_HCI_PACKET` or `IOCTL_BTHX_DEVICE_OPERATION` in `bthxddi.h`. (Those names appear in some older third-party docs for WinCE/custom wrappers, not Windows 8/10/11 `BthMini`.)

### A.4.3 H4 Stream Reassembly & Power / Surprise-Removal Rules
- **H4 RX Parser State Machine:**
  - `IDLE`: read 1 byte:
    - `0xFC` / `0xFD` / `0xFE` → dispatch immediately to IBS handler (never forwarded to `BthMini`).
    - `0x04` (`HCI_EVENT`) → need 2-byte header (`evt_code`, `param_len`), then `param_len` bytes (max 257 B total).
    - `0x02` (`HCI_ACL`) → need 4-byte header (`handle_flags[2]`, `len_lo`, `len_hi`), then `le16(len)` bytes (max 1028 B).
    - `0x03` (`HCI_SCO`) → need 3-byte header (`handle[2]`, `len`), then `len` bytes (drop if `ScoSupportNone`).
    - Any unknown byte → increment framing-error counter and resync (or trigger SSR reset if persistent).
- **Zero-FP Kernel Policy:** Match `spacewar-qup` — pure integer C++17 KMDF, verified by `check_no_fp.py`.
- **HCI Reset Interception:** When `BthMini` sends `HCI_Reset` (`0x0C03`) during stack start, pass it through to the already-patched WCN6750 (do NOT re-trigger cold `BT_EN` reset unless recovery/SSR is needed, because `HCI_Reset` preserves RAM patch & NVM on WCN6750).

---

# Part B — NFC (`EpiNfc`: NXP PN557/SNxxx I²C NCI 2.0 on `1.1` `IC10` → Windows `NfcCx`)

## B.1 Exact Spacewar NFC Hardware Identity & Evidence Reconciliation

Inspecting `stock-rom/vx` and `spacewar.dts` clarifies an important subtlety in Nothing Phone (1)'s vendor tree:
- **`spacewar.dts` (`i2c@a84000`, L20082–20099):** Active node is `nq@28` (`compatible = "qcom,sn-nci"`, `reg = <0x28>`, `status = "okay"`), while `st21nfc@08` is `status = "disabled"`.
- **`stock-rom/vx/build.prop`:** `ro.hardware.nfc_nci=SNxxx`, serviced by `android.hardware.nfc_snxxx@1.2-service` → `nfc_nci_nxp_snxxx.so` + kernel module `nfc_i2c.ko`.
- **Active Spacewar config (`stock-rom/vx/etc/libnfc-nxp.conf` + `stock-rom/vx/libnfc-nxp_RF.conf`):**
  - `NXP_NFC_CHIP=0x09` (**NXP PN557**, NXP NCI 2.0 generation!)
  - `NXP_FW_NAME="libpn557_fw.so"` (36,224 B in `stock-rom/vx/lib64/libpn557_fw.so`)
  - `libnfc-nxp_RF.conf` header: `NXP RF Eval1_SLALM_CFG2_EFM_40x20 configuration settings for FW Version = 12.01.12`
  - `NXP_SYS_CLK_SRC_SEL=0x02` (**PLL**), `NXP_SYS_CLK_FREQ_SEL=0x02` (**19.2 MHz**), `NXP_EXT_TVDD_CFG=0x01`
- **Why `SN100` files also exist in `stock-rom/vx`:** Qualcomm's QTI Yupik reference vendor tree bundles `libnfc-mtp-SN100.conf`, `libnfc-qrd-SN100.conf`, and `libsn100u_fw.so` alongside NXP's unified `SNxxx` HAL (`nfc_nci_nxp_snxxx.so`), which dynamically detects chip type (`PN557` vs `SN100U` vs `SN220U`) from the **NCI 2.0 `CORE_RESET_NTF` manufacturer-specific bytes**!
- **`[UNVERIFIED ON LIVE HW]`:** Exact silicon revision (`PN557` FW `12.01.xx` vs `SN100T/SN110T`) will be confirmed definitively on first Stage 0 `CORE_RESET_CMD` (`20 00 01 00`) readback of `CORE_RESET_NTF` (`60 00 ...`, byte 9 = HW/ROM version, bytes 10–12 = FW version)! **Crucially, both PN557 and SN100T/SN110T share the EXACT same I²C address (`0x28`), GPIO pinout, VEN reset sequence, and NCI 2.0 wire protocol!**

## B.2 Pinout, I²C Bus (`IC10` `1.1`), PMIC Rail, Clock & DSDT Map

| Resource | Value | Source |
|---|---|---|
| **I²C Controller** | `\_SB.IC10`, `ACPI\QCOM0A10\A` (`QUP1 SE1`, slot `1.1`, MMIO `0x00A84000`, GSI `386` / SPI `0x162`), **already proven with OSS `EpiI2cSpb.sys`** | `DSDT.dsl:12819`, `qup_geni_core.hxx:116` |
| **I²C Pins & Speed** | **GPIO 36** = SDA, **GPIO 37** = SCL (`qup11`, pull-up, 2 mA); DSDT `_CRS` = **400 kHz** (`0x61A80`), DTS `qcom,clk-freq-out` = **1000 kHz** (`0xF4240`). `EpiI2cSpb` allows both `400` and `1000` kHz on bus 2 (`0x28` allowlisted in `geni_i2c.hxx:15`!). | `spacewar.dts:13478,20079`, `DSDT.dsl:17817` |
| **I²C 7-bit Address** | **`0x28`** | `spacewar.dts:20084`, `DSDT.dsl:17817` |
| **NFC `VEN` (Power Enable)** | **TLMM GPIO 38 (`0x26`)** — active HIGH; DSDT `NFCP` / `\_SB.GIO0.MGPE` | `spacewar.dts:20086`, `DSDT.dsl:17835,18022` |
| **NFC `CLK_REQ`** | **TLMM GPIO 39 (`0x27`)** — input from NFCC requesting 19.2 MHz ref clock; DSDT `NFCS` | `spacewar.dts:20088`, `DSDT.dsl:17828` |
| **NFC `DWL_REQ` (FW Download)** | **TLMM GPIO 40 (`0x28`)** — **must be LOW (`0`) for normal NCI mode**, HIGH (`1`) at `VEN` rising edge for FW flash mode; DSDT `NFCF` / `\_SB.GIO0.MGFE` | `spacewar.dts:20087`, `DSDT.dsl:17853,18024` |
| **NFC `IRQ`** | **TLMM GPIO 41 (`0x29`)** — **Level, ActiveHigh**, pull-down (`nfc_int_active`), asserted HIGH by NFCC whenever an NCI packet is ready to read | `spacewar.dts:13515,20085`, `DSDT.dsl:17821` |
| **VDDIO 1.8V Rail** | **`pm7325_l18` (`ldob18`)**, `1.8V` (`1,800,000 µV`), `157 mA` (`0x26548`), `init-voltage = 1.8V`, `init-mode = 4` (NPM) | `spacewar.dts:2559–2566,20089` |
| **19.2 MHz Reference Clock** | `NXP_SYS_CLK_SRC_SEL = 0x02` (PLL), `NXP_SYS_CLK_FREQ_SEL = 0x02` (**19.2 MHz**). Notice `nq@28` in `spacewar.dts` has **no `clocks` property** (unlike disabled `st21nfc@08` which referenced `rpmhclk 0x04` = `ln_bb_clk2`). On SM7325/PM7325, `LN_BB_CLK2` (19.2 MHz) is hardware pin-controlled directly by PMIC `CLK_REQ` or left enabled by RPMh. **`[UNVERIFIED ON LIVE HW]`:** Verify whether `pm7325_l18` (`ldob18`) and `LN_BB_CLK2` are already live under Windows or require a `PEP` AEOB vote (`PPP_RESOURCE_ID_LDO18_B` + `ln_bb_clk2`) for `\_SB.NFCD`! | `libnfc-nxp.conf:38–52`, `spacewar.dts:20082–20110` |
| **DSDT `Device (NFCD)` Status** | **`Method (_STA) { Return (Zero) }` — CURRENTLY DISABLED IN DSDT!** Also defines `_HID = "NXP1001"`, `_CID = "ACPINXP1001"`, `_DSM` UUID `a2e7f6c4-9638-4485-9f12-6b4e20b60d63` (fn 0=Query, 1=SETFWMODE, 2=SETPOWERMODE, 3=EEPROM Config), `_PS0`/`_PS3` → `\_SB.PEP0.FLD0`, and `Scope (\_SB.GIO0)` `OperationRegion(NFPO)` for `MGPE` (GPIO 38) / `MGFE` (GPIO 40). | `DSDT.dsl:17811–18026` |

### Why `EpiI2cSpb selftest 1.1` Saw NACK at `0x28`
1. `Device (NFCD)` has `_STA = 0`, so Windows never runs `_PS0` or `_DSM(SETPOWERMODE, 1)`.
2. Therefore **TLMM GPIO 38 (`VEN`) is LOW** (and `pm7325_l18` `ldob18` may also be off `[UNVERIFIED ON LIVE HW]`), leaving the PN557/SNxxx powered down and unable to ACK `0x28`!
3. Also note `DSDT.dsl:17817` uses **`I2cSerialBusV2`** (`RevisionID = 2`), whereas `EpiI2cSpb`'s `spbfifo::parse()` (`geni_i2c_irq.hxx:16–24`) checks `p[0] == 0x8E && p[5] == 1` (I2C protocol type = 1) and does **NOT** reject `RevisionID == 2`! Thus `EpiI2cSpb` already accepts `NFCD._CRS` as-is (only `_STA` needs changing from `0` to `0x0F`, and `_DEP` should list `\_SB.IC10`, `\_SB.GIO0`, `\_SB.PEP0`).

## B.3 Power-On Sequence, I²C Framing & Critical `EpiI2cSpb` 256-Byte Catch

### B.3.1 Exact Power-On Sequence (Disassembled from Stock `nfc_i2c.ko`)
From `gpio_set_ven` and `nfcc_hw_check` in `stock-rom/vx/lib/modules/5.4-gki/nfc_i2c.ko`:
1. Ensure **`pm7325_l18` (`ldob18`) = 1.8V** is enabled (via PEP D0 AEOB vote for `\_SB.NFCD` if not already always-on `[UNVERIFIED ON LIVE HW]`).
2. Drive **`DWL_REQ` (GPIO 40) = LOW (`0`)** (normal NCI mode — NEVER drive HIGH unless intentionally flashing firmware!).
3. Hard-reset **`VEN` (GPIO 38)** with `10 ms` (`usleep_range(10000, 10100)`) holds:
   - `VEN = HIGH (1)` → wait **10 ms**
   - `VEN = LOW (0)` → wait **10 ms**
   - `VEN = HIGH (1)` → wait **10 ms**
   *(Note: DSDT `_DSM` fn 2 uses `Sleep(0x14)` = **20 ms**, which is safely above the 10 ms minimum.)*
4. At this point the PN557/SNxxx exits reset and **ACKs I²C address `0x28`**. If the chip enters standby between commands, `nfc_i2c.ko` retries I²C writes up to 3–5 times with **`1 ms`** (`usleep_range(1000, 1100)`) delay — the first I²C START wakes the IC from standby!

### B.3.2 I²C NCI Framing & **`EpiI2cSpb` 256-Byte Limit Bug (MUST FIX)**
- **NCI 2.0 Packet Format:** `[Byte 0: MT[7:5] | PBF[4] | GID/ConnID[3:0]] [Byte 1: OID[5:0]] [Byte 2: PayloadLen (0..255)] [Bytes 3..3+Len-1: Payload]` → **Max NCI 2.0 packet size = `3 + 255 = 258 bytes`**!
- **RX Framing (NXP PN557/SNxxx I²C):**
  1. Wait for **`IRQ` (GPIO 41) = HIGH** (Level-triggered interrupt; disable/mask IRQ during read, re-enable after).
  2. Issue **I²C READ of 3 bytes** (`hdr[3]`) from `0x28` (NXP keeps `IRQ` HIGH until all payload bytes are read!).
  3. Let `payload_len = hdr[2]`. If `payload_len > 0`, issue a **second I²C READ of `payload_len` bytes** (≤ 255 B) from `0x28`.
  4. Concatenate `hdr[3] || payload[payload_len]` → deliver to `NfcCxNciReadNotification()`.
  *(Splitting RX into `3 B` + `≤255 B` keeps every RX transfer ≤ 255 B, matching `nfc_i2c.ko` + Android NXP TML.)*
- **TX Framing (`EpiI2cSpb` BLOCKER):**
  - An NCI write MUST be sent as a **single I²C WRITE** of `3 + payload_len` bytes (up to **258 bytes** for NCI 2.0, or up to **554 bytes** if NXP firmware download is ever added).
  - **VERIFIED BLOCKER in `spacewar-qup`:** `spacewar-qup/src/i2c_spb/driver.cxx` (`uint8_t data[256]`, L31 & `x.TransferLength > 256`, L198) and `geni_i2c_irq.hxx` (`s.length > 256`, L102) currently reject any SPB transfer **> 256 bytes** with `STATUS_INVALID_PARAMETER`!
  - **Fix (trivial 3-line bump in `EpiI2cSpb`):** Increase `Controller::data[]` and the length guard in `i2c_spb/driver.cxx` and `geni_i2c_irq.hxx` from `256` to **`560`** (GENI `I2C_TX_TRANS_LEN` / `RX_TRANS_LEN` is 24-bit and FIFO refills handle arbitrary multi-chunk lengths already!).

### B.3.3 NCI 2.0 Bring-Up Packet Sequence

| Step | Direction | Hex Bytes | Meaning / Verification |
|---|---|---|---|
| **1. `CORE_RESET_CMD`** | Host → NFCC | `20 00 01 00` | Reset Type `0x00` = Keep Configuration (`0x01` = Reset Config) |
| **2. `CORE_RESET_RSP`** | NFCC → Host | `40 00 01 00` | NCI 2.0 response: `Status = 0x00` (`STATUS_OK`) *(NCI 1.x returns 3-byte payload `[00, 1x, 00]`)* |
| **3. `CORE_RESET_NTF`** | NFCC → Host | `60 00 09 02 00 20 02 04 <hw> <rom> <fw_maj> <fw_min>` | NCI 2.0 mandatory reset NTF: `Trigger=0x02` (Host cmd), `CfgStatus=0x00`, `NciVer=0x20` (NCI 2.0), `MfgId=0x02` (NXP), `MfgInfo` identifies **PN557 vs SN100T** + FW version (`12.01.12`)! |
| **4. `CORE_INIT_CMD` (NCI 2.0)** | Host → NFCC | `20 01 02 00 00` | Feature Enable = `0x0000` *(NCI 1.x uses `20 01 00`)* |
| **5. `CORE_INIT_RSP`** | NFCC → Host | `40 01 <len> 00 <features[4]> ...` | Reports max routing table size, max control/data packet payload (`255`), supported RF interfaces (`Frame`, `ISO-DEP`, `NFC-DEP`). |
| **6. NXP Proprietary Enable** | Host → NFCC | `2F 02 00` | `NXP_ACT_PROP_EXTN` (`libnfc-nxp.conf:58`) — unlocks NXP `A0 xx` `CORE_SET_CONFIG` parameters! Expect `4F 02 05 00 ...`. |
| **7. NXP Core / TVDD / RF Config** | Host → NFCC | `20 02 ...` | Apply `NXP_EXT_TVDD_CFG_1` (`A0 0E`), `NXP_CORE_CONF`, and Spacewar antenna-tuned `NXP_RF_CONF_BLK_1..3` from `stock-rom/vx/libnfc-nxp_RF.conf` (required for optimal read range & card emulation on Nothing Phone (1)'s 40×20 antenna `[UNVERIFIED ON LIVE HW]`). |
| **8. `RF_DISCOVER_MAP_CMD`** | Host → NFCC | `21 00 0A 03 01 01 01 02 01 01 04 01 02` | Map T1T/T2T/ISO-DEP protocols to Frame/ISO-DEP interfaces (managed automatically by `NfcCx` in Stage 2!). |
| **9. `RF_DISCOVER_CMD`** | Host → NFCC | `21 03 09 04 00 01 01 01 02 01 06 01` | Poll NFC-A (`0x00`), NFC-B (`0x01`), NFC-F (`0x02`), NFC-V (`0x06`) (managed automatically by `NfcCx` in Stage 2!). |

---

## B.4 Windows NFC Class Extension (`NfcCx` 1.0) Driver Architecture (`EpiNfc.dll`)

Verified directly from **`<EWDK>\Include\10.0.28000.0\um\nfc\1.0\nfccx.h`** and **`<EWDK>\Lib\10.0.28000.0\um\arm64\nfc\1.0\nfccxstub.lib`**:
- **`NfcCx` is strictly UMDF 2.x** (no KMDF header/stub exists). Using `NfcCx` gives us **full native Windows NFC stack integration for free**:
  - Windows **NFP / Proximity** (`GUID_DEVINTERFACE_NFP`, NDEF tag read/write, URI launch)
  - Windows **PC/SC SmartCard** (`SCardSvr`, ISO 14443-4 / APDU / YubiKey / FIDO2 NFC tap!)
  - Windows **Radio Management** (`nfcradiodev.h`, Quick Settings NFC toggle & Airplane Mode)
  - Complete NCI 1.0 / 2.0 RF discovery, ISO-DEP, T2T/T3T/T4T/T5T, LLCP, and HCE state machine!

### B.4.1 `EpiNfc.dll` (UMDF 2.x) Lifecycle & Callbacks

1. **INF (`EpiNfc.inf`, `Class = Proximity`, `ClassGuid = {5630831c-06c9-4856-b327-f5d32586e060}`):**
   - Matches `ACPI\NXP1001` (or `ACPI\VEN_NXP&DEV_1001`).
   - `WUDFRd.sys` host, `UmdfLibraryVersion = 2.15` (or `2.31`), `UmdfDirectHardwareAccess = AllowDirectHardwareAccess`, `UmdfFileObjectPolicy = AllowNullAndUnknownFileObjects`, `UmdfFsContextUsePolicy = CanUseFsContext2`.
   - Links `nfccxstub.lib` (`NfcCx` 1.0 extension in `NfcCx.dll` inbox on Windows 11 ARM64).
2. **`EvtDriverDeviceAdd`:**
   - Initialize `NFC_CX_CLIENT_CONFIG` via `NFC_CX_CLIENT_CONFIG_INIT(&cfg, NFC_CX_TRANSPORT_I2C)`.
   - Set `cfg.EvtNfcCxWriteNciPacket = EpiNfcWriteNciPacket`, `cfg.EvtNfcCxDeviceIoControl = EpiNfcDeviceIoControl`.
   - Set `cfg.DriverFlags = NFC_CX_DRIVER_DISABLE_NFCEE_DISCOVERY | NFC_CX_DRIVER_ISODEP_RNAK_PRESENCE_CHK_SUPPORTED` (Stage 1: skip eSE/UICC NFCEE complexity until basic tag/smartcard tap works!).
   - Call `NfcCxDeviceInitConfig(DeviceInit, &cfg)` → `WdfDeviceCreate(...)` → `NfcCxDeviceInitialize(Device)`.
   - Register custom vendor sequence hooks via `NfcCxRegisterSequenceHandler(Device, ...)`:
     - **`SequencePreInit`**: Assert `VEN` reset (`_DSM` fn 2 or GPIO 38) + verify `DWL_REQ` LOW.
     - **`SequenceInitComplete`**: Send `NXP_ACT_PROP_EXTN` (`2F 02 00`) + `NXP_EXT_TVDD_CFG_1` + Spacewar `NXP_RF_CONF_BLK_1..3` (`CORE_SET_CONFIG_CMD`) before `NfcCx` starts RF discovery!
     - **`SequencePreShutdown`**: Drive `VEN` LOW after `NfcCx` finishes NCI reset/shutdown.
3. **`EvtDevicePrepareHardware`:**
   - Parse CM resources from `ACPI\NXP1001`:
     - `CmResourceTypeConnection` (`Class = SERIAL_BUS`, `SubClass = I2C`) → open `WDFIOTARGET` to `\\.\RESOURCE_HUB\<id>` (routes directly to our OSS **`EpiI2cSpb.sys`** on `IC10`!).
     - `CmResourceTypeInterrupt` (`GPIO 41`, Level ActiveHigh) → `WdfInterruptCreate` (`PassiveHandling = TRUE`, UMDF2 passive-level ISR!).
   - Power/VEN control: invoke ACPI **`_DSM`** (`a2e7f6c4-9638-4485-9f12-6b4e20b60d63`, fn 2 `SETPOWERMODE`) via `IOCTL_ACPI_EVAL_METHOD` on PDO (which already toggles `\_SB.GIO0.MGPE` = GPIO 38!) — OR expose `NFCP`/`NFCF` as explicit `GpioIo` resources in `NFCD._CRS` and toggle via `IOCTL_GPIO_WRITE_PINS` (explicit `GpioIo` in `_CRS` is cleaner and avoids ACPICA `GeneralPurposeIo` OperationRegion quirks!).
4. **`EvtDeviceD0Entry` / `EvtDeviceD0Exit`:**
   - `D0Entry`: Power-on `VEN`, enable IRQ, call `NfcCxHardwareEvent(Device, &{ STATUS_SUCCESS, HostActionStart })`.
   - `D0Exit`: Call `NfcCxHardwareEvent(Device, &{ STATUS_SUCCESS, HostActionStop })`, disable IRQ, drive `VEN` LOW.
5. **RX Interrupt Path (`EvtInterruptIsr` at `PASSIVE_LEVEL` in UMDF2):**
   - While `IRQ` is asserted: read 3-byte header via `WdfIoTargetSendReadSynchronously` on SPB target → read `hdr[2]` payload bytes → wrap combined buffer in `WDFMEMORY` → call **`NfcCxNciReadNotification(Device, memory)`**.
6. **TX Path (`EvtNfcCxWriteNciPacket`):**
   - Extract NCI packet bytes from `WDFREQUEST` → send via `WdfIoTargetSendWriteSynchronously` on SPB target (with 3× retry + 1 ms backoff if NACK due to NFCC standby) → complete `WDFREQUEST`.

---

# Part C — GNSS / GPS (`EpiGnss`: QRTR QMI `LOC` `0x10` → Windows `GUID_DEVINTERFACE_GNSS`)

## C.1 Spacewar SM7325 GNSS Architecture & Hard MPSS Dependency

Local binary evidence from `stock-rom/parts/modem.img`, `woa-kodiak`, `spacewar.dts`, and `DSDT.dsl` proves unambiguously how GNSS works on SM7325:

1. **GNSS runs inside the Modem Subsystem (`MPSS` / `msm/modem/root_pd`):**
   - `modemr.jsn` (both `woa-kodiak` and `stock-rom/parts/modem.img`) explicitly declares `"sr_service": [ { "provider": "gps", "service": "gps_service" } ]` inside domain **`msm/modem/root_pd`** (`qmi_instance_id = 180`).
   - There is **NO standalone GNSS chip** and **NO ADSP-hosted GNSS engine** on SM7325.
   - **HARD BLOCKER (Tier 7 #2 dependency):** **`MPSS` (`qcom,mss@4080000`, PAS ID `0x04`) MUST be booted first** before QMI `LOC` (`service_id = 0x10`) appears on `\\.\IPC`!
2. **MPSS Hardware Map (`spacewar.dts` + `DSDT.dsl` + `qcsubsys_ext_mpss7325.inf`):**
   - **Reserved DRAM:** `mpss@8b800000`, size **`0x0F600000` (246 MiB)**, alignment `0x400000` (`no-map`). Matches `qcsubsys_ext_mpss7325.inf` (`MemoryAddress=0x8B800000`, `MemoryReservation=0xF600000`)!
   - **PIL / TZ PAS:** `qcom,mss@4080000`, `qcom,pas-id = 0x04`, `qcom,smem-id = 0x1A5`, `qcom,ssctl-instance-id = 0x12`, proxy rails `vdd_cx` (`pm8350c_s2_level`, `0x180`) + `vdd_mss` (`pm8350c_s5_level`, `mss.lvl`, `0x180`), proxy clock `xo` (`rpmhclk 0`), GIC WDOG SPI `0x108` → **ACPI GSI `296` (`0x128`)** (`DSDT.dsl:13254`).
   - **DSDT Defect Found (`DSDT.dsl:13245`):** `Device (AMSS)` (`_HID = "QCOM0A1C"`) is **missing `Alias (\_SB.PSUB, _SUB)`**, whereas `qcsubsys_ext_mpss7325.inf` matches `ACPI\VEN_QCOM&DEV_0A1C&SUBSYS_IDP07325`! (Our OSS MPSS loader can match `ACPI\QCOM0A1C` directly, or add `_SUB` to DSDT if testing stock `qcsubsys`.)
   - **GNSS ACPI Device (`DSDT.dsl:17701`):** `Device (GPS)`, `_HID = "QCOM0A6C"`, `_SUB = IDP07325`, `_DEP = { \_SB.GLNK }`, `_STA = 0x0F` (unless `SKUV == 4`). No MMIO or GPIO resources — purely software over QMI/QRTR!
3. **RF / Constellation / Antenna Dependencies (`stock-rom/vx/etc/gps.conf` + `gnss_antenna_info.conf`):**
   - `gps.conf` confirms multi-constellation, dual-frequency capable modem firmware: **GPS (L1 + L5)**, **GLONASS**, **BeiDou (B1 + B2a)**, **Galileo (E1 + E5)**, **NavIC** (`RF_LOSS_* = 0`, `MODEM_TYPE = 1`, `CAPABILITIES = 0x17`, `LPP_PROFILE = 2`).
   - **Antenna / RF Front-End Note (`[UNVERIFIED ON LIVE HW]`):** On SM7325, GNSS RF front-end (LNA / external bias / WTR/SDR735 RFIC) is controlled directly by **MPSS firmware** via RFFE/PMIC once MPSS boots with Spacewar's stock `modem.mdt` + `modem.b00..b28` + `mcfg_hw.mbn` + `EFS`/NV items (stored on `modemst1`/`modemst2`/`fsg` partitions served via **RMTFS / TFTP**!).
   - **CRITICAL MPSS SUB-DEPENDENCY (`[UNVERIFIED ON LIVE HW]`):** Even after MPSS boots via TZ PAS, verify whether `qmi_loc` starts cleanly without cellular SIM/RMTFS (`modemst1`/`modemst2` calibration!) or requires `rmtfs` / `tftp` EFS server so MPSS loads RF/GNSS NV calibration instead of crashing or returning `RF_ERR` / zero C/N0! (In `qcsubsys_ext_mpss7325.inf:67`, `AMSS` explicitly declares `GUID_TFTP_INTERFACE`!)

## C.2 Exact QMI `LOC` (`0x10`, v02) Wire Protocol over `\\.\IPC`

We **already proved** user-mode QMI over `\\.\IPC` (`ACPI\QCOM0A0D`, `qcipcrouter7325.sys`, ACL allows `LocalService` + `Administrators` — UMDF2 runs as `LocalService`!) in `spacewar-sensors/src/ipcr/ipcr_abi.hxx` and `ADSP_SSC_SPEC.md` §3!
- **Transport:** Open `\\.\IPC` (`GENERIC_READ | GENERIC_WRITE`, overlapped) → `0x12201F` (`CreatePort`) → `0x122008` (`FindServices`, `service = 0x00000010`, `instance = 0x02` [low byte = IDL version 2]) → returns `{node, port}` of MPSS `LOC` service!
- **QMI Framing:** `{ u32 node, u32 port }` (8-byte IPCR header) + `{ u8 ctrl_flags (0=REQ, 2=RESP, 4=IND), u16 txn_id, u16 msg_id, u16 tlv_bytes_len }` (7-byte QMI header) + `{ u8 tag, u16 len, u8 val[len] }*`.
- **Two-Stage QMI `LOC` Pattern (Verified in `qcgnss.dll` IDL table at `0x8D830`):**
  - `REG_EVENTS` (`0x0021`), `START` (`0x0022`), `STOP` (`0x0023`): synchronous **REQ → RESP** (RESP contains `TLV 0x02` = `{ u16 qmi_result, u16 qmi_error }`).
  - Configuration & injection requests (`0x0038` `INJECT_UTC_TIME`, `0x0039` `INJECT_POSITION`, `0x004A` `SET_OPERATION_MODE`, `0x0053` `DELETE_ASSIST_DATA`): **REQ → RESP (`TLV 0x02` transport ACK) → IND (same `msg_id`, `TLV 0x01` = `u32 qmiLocStatusEnumT_v02`, `0 = SUCCESS`)**!

### C.2.1 Exact Binary-Verified Message & TLV Table (Extracted from `qcgnss.dll` `0x8D830`)

| Message | ID | Dir | Exact Wire TLVs (Tag, Type, Meaning) |
|---|---|---|---|
| `QMI_LOC_REG_EVENTS_REQ_V02` | `0x0021` | REQ | **`0x01`** (mandatory, `u64`): `eventRegMask`:<br>• `0x00000001` = `POSITION_REPORT` (`0x0024`)<br>• `0x00000002` = `GNSS_SV_INFO` (`0x0025`)<br>• `0x00000004` = `NMEA` (`0x0026`)<br>• `0x00000040` = `INJECT_TIME_REQ` (`0x002A`)<br>• `0x00000080` = `INJECT_PREDICTED_ORBITS_REQ`<br>• `0x00000200` = `ENGINE_STATE` (`0x002B`)<br>• `0x00000400` = `FIX_SESSION_STATE` (`0x002C`)<br>Stage 1 recommended mask: **`0x00000007`** (Position + SV + NMEA) or `0x00000647`. |
| `QMI_LOC_SET_OPERATION_MODE_REQ_V02` | `0x004A` | REQ→IND | **`0x01`** (mandatory, `u32`): `operationMode`: `1`=DEFAULT, `2`=MSB, `3`=MSA, **`4`=STANDALONE** (recommended for Stage 1 offline fix!), `5`=CELL_ID. Wait for RESP `0x004A` + IND `0x004A` (`TLV 0x01 == 0`). |
| `QMI_LOC_INJECT_UTC_TIME_REQ_V02` | `0x0038` | REQ→IND | **`0x01`** (mandatory, `u64`): `timeUtc` (ms since `1970-01-01T00:00:00Z`); **`0x02`** (mandatory, `u32`): `timeUnc` (ms, e.g. `1000`). Dramatically speeds up cold-start TTFF! |
| `QMI_LOC_INJECT_POSITION_REQ_V02` | `0x0039` | REQ→IND | Optional TLVs: `0x10` `latitude` (`double`), `0x11` `longitude` (`double`), `0x12` `horUncCircular` (`float`), `0x13` `horConfidence` (`u8`), `0x15` `altitudeWrtEllipsoid` (`float`), `0x1A` `timestampUtc` (`u64`), `0x1C` `rawHorUncCircular`. |
| `QMI_LOC_START_REQ_V02` | `0x0022` | REQ | **`0x01`** (mandatory, `u8`): `sessionId` (`1..255`); **`0x10`** (`u32`): `fixRecurrence` (`1`=PERIODIC, `2`=SINGLE); **`0x11`** (`u32`): `horizontalAccuracyLevel` (`1`=LOW, `2`=MED, `3`=HIGH); **`0x12`** (`u32`): `intermediateReportState` (`1`=ON, `2`=OFF); **`0x13`** (`u32`): `minInterval` (ms, e.g. `1000`). |
| `QMI_LOC_STOP_REQ_V02` | `0x0023` | REQ | **`0x01`** (mandatory, `u8`): `sessionId`. |
| `QMI_LOC_EVENT_POSITION_REPORT_IND_V02` | `0x0024` | IND | **`0x01`** (`u32`): `sessionStatus` (`0`=SUCCESS [final], `1`=IN_PROGRESS [intermediate], `2`=FAILURE, `3`=TIMEOUT, `4`=USER_END); **`0x02`** (`u8`): `sessionId`; **`0x10`** (`double`): `latitude` (deg); **`0x11`** (`double`): `longitude` (deg); **`0x12`** (`float`): `horUncCircular` (m); **`0x13`** (`float`): `horUncEllipseSemiMinor`; **`0x14`** (`float`): `horUncEllipseSemiMajor`; **`0x15`** (`float`): `horUncEllipseOrientAzimuth`; **`0x16`** (`u8`): `horConfidence` (%); **`0x18`** (`float`): `speedHorizontal` (m/s); **`0x19`** (`float`): `speedUnc` (m/s); **`0x1A`** (`float`): `altitudeWrtEllipsoid` (m); **`0x1B`** (`float`): `altitudeWrtMeanSeaLevel` (m); **`0x1C`** (`float`): `vertUnc` (m); **`0x1D`** (`u8`): `vertConfidence` (%); **`0x20`** (`float`): `heading` (deg); **`0x21`** (`float`): `headingUnc` (deg); **`0x23`** (`u32`): `technologyMask`; **`0x24`** (`float[3]`): `{PDOP, HDOP, VDOP}`; **`0x25`** (`u64`): `timestampUtc` (ms since Unix epoch); **`0x2C`** (`u8 cnt` + `u16[cnt]`): `gnssSvUsedList`. |
| `QMI_LOC_EVENT_GNSS_SV_INFO_IND_V02` | `0x0025` | IND | **`0x01`** (`u8`): `altitudeAssumed`; **`0x10`** (`u8 count` + `svList[count]`): each entry has `{ u32 validMask, u32 system (1=GPS, 2=GLO, 3=GAL, 4=BDS, 5=QZSS, 6=NAVIC), u16 gnssSvId, u8 healthStatus, u32 svStatus (1=IDLE, 2=SEARCH, 3=TRACK), u8 svInfoMask (bit0=ephem, bit1=alm), float elevation, float azimuth, float snr (C/N0 dB-Hz) }`. |
| `QMI_LOC_EVENT_NMEA_IND_V02` | `0x0026` | IND | **`0x01`** (mandatory, ASCII string, max 200 B): raw NMEA-0183 sentence (`$GPGGA`, `$GPRMC`, `$GPGSV`, etc.). |
| `QMI_LOC_DELETE_ASSIST_DATA_REQ_V02` | `0x0053` | REQ→IND | **`0x01`** (mandatory, `u8`): `deleteAllFlag` (`1` = cold reset all ephemeris/almanac/time/pos). |

*(Note on `PDS` and `SAP`: Legacy QMI `PDS` (`0x06`) is superseded by `LOC` (`0x10`) on SM7325 — `qcgnss.dll` contains ONLY service object `0x10`. `SAP` (Sensor-Assisted Positioning via ADSP SSC accel/gyro) is optional dead-reckoning configured in `qcgnss7325.inf` with `SAP=0` disabled by default; leave disabled in `EpiGnss` Stage 1–2.)*

---

## C.3 Windows Driver Interface: `GUID_DEVINTERFACE_GNSS` vs `SensorsCx` Location Sensor

### Architectural Decision: Use **`GUID_DEVINTERFACE_GNSS` (`gnssdriver.h`)** — NOT `SensorsCx`!

| Criterion | `GUID_DEVINTERFACE_GNSS` (`gnssdriver.h`) | `SensorsCx` Location Sensor (`SENSOR_TYPE_LOCATION_GPS`) |
|---|---|---|
| **Windows 10/11 Native Stack** | **Primary native Windows Location (`lfsvc` GNSS Adapter) interface!** Automatically drives Windows Maps, `Windows.Devices.Geolocation`, Settings → Location, and synthesizes legacy Sensor API too. | Legacy / secondary path; lacks native single-shot vs tracking session semantics, AGNSS time/pos/XTRA injection, NMEA passthrough, and chipset capability negotiation. |
| **Shipping Qualcomm Driver** | **`qcgnss.dll` implements `GUID_DEVINTERFACE_GNSS` (`{3336e5e4-018a-4669-84c5-bd05f3bd368b}`)** directly in UMDF 2.0 (`Class = Sensor`, `ACPI\QCOM0A6C`) — verified in binary! | Not used by `qcgnss.dll`. |
| **Implementation Complexity** | Clean single UMDF 2.x DLL with ~10 `METHOD_BUFFERED` IOCTLs (`gnssdriver.h` already in local SDK `10.0.26100.0` / `10.0.28000.0`) + zero COM/SensorsCx boilerplate. | Requires `SensorsCx` property keys, dynamic sensor list, custom interval management. |

### C.3.1 Required `IOCTL_GNSS_*` Implementation Contract (`gnssdriver.h`, Target: `GNSS_DRIVER_VERSION_3` or `_6`)

Register device interface **`GUID_DEVINTERFACE_GNSS`** (`{3336e5e4-018a-4669-84c5-bd05f3bd368b}`) on `ACPI\QCOM0A6C` (UMDF 2.x, `Class = Sensor`, `ClassGuid = {5175d334-c371-4806-b3ba-71fd53c9258d}`, `WUDFRd.sys`, `FILE_DEVICE_SECURE_OPEN`).

| IOCTL (`FILE_DEVICE_UNKNOWN`, `METHOD_BUFFERED`) | Code | Handler Specification |
|---|---|---|
| `IOCTL_GNSS_SEND_PLATFORM_CAPABILITY` | `0x001` | Store `GNSS_PLATFORM_CAPABILITY` (`SupportAgnssInjection`, `AgnssFormatSupported`). Return `STATUS_SUCCESS`. |
| `IOCTL_GNSS_GET_DEVICE_CAPABILITY` | `0x002` | Return `GNSS_DEVICE_CAPABILITY`: `Version = GNSS_DRIVER_VERSION_3` (or `6` for `GNSS_FIXDATA_2`), `SupportMultipleFixSessions = FALSE` (Stage 1), `RequireAGnssInjection = TRUE` (lets Windows inject UTC time & coarse Wi-Fi pos automatically!), `AgnssFormatSupported = 0` (Stage 1; no XTRA blob yet, Time+Pos injection only), `SupportContinuousTracking = TRUE`, `SupportDistanceTracking = FALSE`, `GeofencingSupport = 0`, `SupportCpLocation/SuplV1/SuplV2 = FALSE`, `GnssBreadCrumbPayloadVersion = BREADCRUMBING_UNSUPPORTED`. |
| `IOCTL_GNSS_GET_CHIPSETINFO` | `0x046` | Return `GNSS_CHIPSETINFO`: `ManufacturerID = L"Qualcomm"`, `HardwareID = L"SM7325-MPSS"`, `FirmwareVersion = L"QMI-LOC-v02"`. |
| `IOCTL_GNSS_SEND_DRIVERCOMMAND` | `0x003` | Handle `GNSS_SetLocationServiceEnabled` (open/close QMI LOC client), `GNSS_ForceOperationMode` → `QMI_LOC_SET_OPERATION_MODE` (`0x004A`), `GNSS_ClearAgnssData` / `GNSS_ResetEngine` → `QMI_LOC_DELETE_ASSIST_DATA` (`0x0053`), `GNSS_SetNMEALogging` → toggle `0x00000004` bit in `QMI_LOC_REG_EVENTS` (`0x0021`). Return `STATUS_SUCCESS` for benign SUPL config commands. |
| `IOCTL_GNSS_START_FIXSESSION` | `0x010` | Parse `GNSS_FIXSESSION_PARAM` (`FixSessionID`, `SessionType`: `SingleShot` → `fixRecurrence=2`, `ContinuousTracking` → `fixRecurrence=1`, `minInterval = max(PreferredInterval, 1000)`). Map `HorizontalAccuracy` (`<=10m` → HIGH `3`, `<=100m` → MED `2`, else LOW `1`). Send `QMI_LOC_SET_OPERATION_MODE(STANDALONE)` + `QMI_LOC_START_REQ` (`0x0022`). |
| `IOCTL_GNSS_MODIFY_FIXSESSION` | `0x011` | Stop + restart QMI session with updated `minInterval` / accuracy. |
| `IOCTL_GNSS_STOP_FIXSESSION` | `0x012` | Send `QMI_LOC_STOP_REQ` (`0x0023`), cancel any pending `IOCTL_GNSS_GET_FIXDATA` for that `FixSessionID`. |
| `IOCTL_GNSS_GET_FIXDATA` | `0x013` | **Inverted-call async queue!** `lfsvc` keeps an overlapped `IOCTL_GNSS_GET_FIXDATA` pending. When `QMI_LOC_EVENT_POSITION_REPORT_IND` (`0x0024`) arrives (with `sessionStatus == 0` SUCCESS or `1` IN_PROGRESS + valid `lat`/`lon`), populate `GNSS_EVENT` (`EventType = GNSS_Event_FixAvailable`, `FixData`) and complete the pending IRP! |
| `IOCTL_GNSS_LISTEN_AGNSS` | `0x030` | Inverted-call async queue. When MPSS sends `INJECT_TIME_REQ` (`0x002A`) — or once on first `START_FIXSESSION` — complete with `GNSS_EVENT` (`EventType = GNSS_Event_RequireAgnss`, `RequestType = GNSS_AGNSS_TimeInjection` / `PositionInjection`). |
| `IOCTL_GNSS_INJECT_AGNSS` | `0x020` | On `GNSS_AGNSS_TimeInjection`: convert Windows `FILETIME` → Unix ms `(ft / 10000ULL) - 11644473600000ULL`, send `QMI_LOC_INJECT_UTC_TIME` (`0x0038`). On `GNSS_AGNSS_PositionInjection`: send `QMI_LOC_INJECT_POSITION` (`0x0039`). |
| `IOCTL_GNSS_LISTEN_ERROR` / `LISTEN_NMEA` / `LISTEN_DRIVER_REQUEST` | `0x031`, `0x047`, `0x060` | Inverted-call async queues; complete `LISTEN_NMEA` on `0x0026`, `LISTEN_ERROR` on MPSS SSR/IPC disconnect (`IsRecoverable = TRUE`). |

### C.3.2 QMI `LOC` → `GNSS_FIXDATA` Exact Field Conversion
- **Timestamp:** `FILETIME = (timestampUtc_ms + 11644473600000ULL) * 10000ULL` (100 ns ticks since 1601-01-01).
- **`GNSS_FIXDATA_BASIC`:** `Latitude`, `Longitude` (direct `double`), `Altitude = altitudeWrtMeanSeaLevel` (fallback `altitudeWrtEllipsoid`), `Speed = speedHorizontal`, `Heading = heading`.
- **`GNSS_FIXDATA_ACCURACY`:** `HorizontalAccuracy = (ULONG)round(horUncCircular)`, `HorizontalErrorMajorAxis/MinorAxis/Angle`, `AltitudeAccuracy = (ULONG)round(vertUnc)`, `SpeedAccuracy = (ULONG)round(speedUnc)`, `HeadingAccuracy = (ULONG)round(headingUnc)`, `HorizontalConfidence = horConfidence` (default `68`), `Position/Horizontal/VerticalDilutionOfPrecision = DOP[0..2]`.
- **`GNSS_FIXDATA_SATELLITE`:** Cache latest `QMI_LOC_EVENT_GNSS_SV_INFO_IND` (`0x0025`) array (up to `GNSS_MAXSATELLITE = 64`), mark `UsedInPositiong = TRUE` for SV IDs present in `POS_RPT_IND` TLV `0x2C` (`gnssSvUsedList`), and attach when `FixLevelOfDetails & GNSS_FIXDETAIL_SATELLITE`.
- **`IsFinalFix`:** `TRUE` when `sessionStatus == 0` (`SUCCESS`); `FALSE` when `sessionStatus == 1` (`IN_PROGRESS`).

---

# Part D — Implementation-Ready Module Blueprints & Staged Roadmaps

All three repos follow the proven **`spacewar-qup` / `spacewar-sensors`** engineering standard:
- Pure C++17, zero external deps, built via EWDK (`10.0.28000.0`), ARM64 + x64 ASan host unit tests with fake hardware/protocol simulators.
- KMDF drivers (`EpiBt.sys`) enforce **zero floating-point instructions** (`check_no_fp.py`) and zero mutable globals.
- Test-signed with `spacewar test` cert (`%CERT%`), validated with `infverif /w /v` + `inf2cat /os:10_CO_ARM64,10_NI_ARM64,10_GE_ARM64`.

## D.1 Cross-Tier Dependency Matrix

| Module | Hard Prerequisites | DSDT / Existing Driver Edits Needed | Can Start Immediately? |
|---|---|---|---|
| **Part A: `EpiBt`** | **`EpiUart.sys` (`COM2` / `0.7`)** — **ALREADY PROVEN LIVE!** | **None!** `DSDT` `BTH0` (`QCOM0A6B`, V1 `UartSerialBus`, GPIO 85) is already live & shipping. | **YES — READY NOW (0 blockers!)** |
| **Part B: `EpiNfc`** | **`EpiI2cSpb.sys` (`IC10` / `1.1`)** — **ALREADY PROVEN LIVE!** | 1. **`EpiI2cSpb`**: bump max transfer length `256 → 560 B` (`i2c_spb/driver.cxx`, `geni_i2c_irq.hxx`).<br>2. **DSDT (`NFCD`)**: change `_STA` from `0` → `0x0F`, add `_DEP { \_SB.IC10, \_SB.GIO0, \_SB.PEP0 }`, optionally add `NFCP`/`NFCF` to `_CRS`.<br>3. Verify `pm7325_l18` (`ldob18`) + `19.2 MHz` clock state via PEP AEOB if needed. | **YES — Stage 0 probe ready after `ldob18` + VEN check** |
| **Part C: `EpiGnss`** | **Tier 7 #2: MPSS PIL Boot (`qcom,mss@4080000`, PAS `0x04`)** + **`\\.\IPC` (`QCOM0A0D`, ALREADY PROVEN!)** + RMTFS/TFTP EFS check | 1. **MPSS must be booted** so `QMI_LOC` (`0x10` v2) registers on `\\.\IPC`.<br>2. If using stock `qcsubsys_ext_mpss7325.inf`, add `Alias(\_SB.PSUB, _SUB)` to `DSDT` `Device (AMSS)`. (`Device (GPS)` `QCOM0A6C` already has `_STA = 0x0F`!) | **Stage 0 host/wire tests YES; live HW BLOCKED on Tier 7 #2 (MPSS boot)** |

---

## D.2 Blueprint & Staged Roadmap — Part A: `spacewar-bt` (`EpiBt`)

### Proposed Layout
```text
spacewar-bt/
  src/
    core/
      btqca_proto.hxx      # Header-only: EDL cmds (0xFC00/0xFC0B/0xFC48), TLV/NVM parser + TAG 2/17/27 patcher
      h4_framer.hxx        # Header-only: H4 packet reassembler + QCA IBS (0xFC/0xFD/0xFE) dual state machine
      bthx_contract.hxx    # Header-only: bthxddi.h IOCTL validation & queue dispatch logic (host-testable)
      bt_pep_aeob.hxx      # Independent AEOB encoder for \_SB.BTH0 (5 PMIC rails matching BSRC_BT.bin)
    probe/
      epibt_probe.cxx      # Stage 0 user-mode CLI over \\.\COM2 (115.2k -> 3M -> TLV/NVM -> HCI_Reset -> Read_BD_ADDR)
    driver/
      driver.cxx           # Stage 1/2 KMDF 1.31 bus driver (FDO ACPI\QCOM0A6B + PDO EPI_BT\UART_H4)
      EpiBt.inf            # FDO INF (ACPI\QCOM0A6B, copies msbtfw11.tlv + msnv11.bin)
      EpiBtRadio.inf       # Child PDO INF (EPI_BT\UART_H4 -> Include=bth.inf Needs=BthMini.NT + VsMsftOpCode=0xFD70)
      build_epibt.cmd
  tests/
    btqca_test.cxx         # x64 ASan host tests with fake WCN6750 ROM + fake EpiUart + fake BthMini
```

### Staged Plan (`EpiBt`)
- **Stage 0 — Offline Validation & Live User-Mode Probe (`epibt-probe.exe`):**
  1. Build header-only `btqca_proto.hxx` + `h4_framer.hxx` with x64 ASan host tests feeding real stock `msbtfw11.tlv` / `msnv11.bin` and simulated WCN6750 baud-switch stray-event quirk.
  2. With `qcbtfmuart_hsp7325` disabled (and `BT_EN` powered via temporary probe/D0), run `epibt-probe` against `\\.\COM2` (`EpiUart`): `115.2k` `QCA_READ_SOC_VERSION` → `0xFC48(0x0E)` switch to `3.0 Mbps` → download `msbtfw11.tlv` + `msnv11.bin` (IBS off) → `HCI_Reset` → `HCI_Read_Local_Version` + `HCI_Read_BD_ADDR` + `HCI_LE_Set_Scan_Enable` passive scan!
  - **Exit Gate:** Real BLE advertisements printed from `epibt-probe` at `3.0 Mbps` with 0 UART errors.
- **Stage 1 — `EpiBt.sys` KMDF Bus Driver (`BthMini`, IBS Disabled):**
  1. Implement FDO (`ACPI\QCOM0A6B`) with `bt_pep_aeob.hxx` PoFx rail voting, GPIO 85 `BT_EN` sequence, `EpiUart` I/O target, WCN6750 download on `D0Entry`, and static child PDO `EPI_BT\UART_H4`.
  2. Implement `EvtIoInCallerContext` + all 5 `IOCTL_BTHX_*` (`METHOD_NEITHER`) handlers with separate `evtReadQueue` and `aclReadQueue`.
  3. Install `EpiBt.inf` + `EpiBtRadio.inf` (`bth.inf` `BthMini` + `VsMsftOpCode = 0xFD70`).
  - **Exit Gate:** `BthMini` / `BthPort` starts with Status OK (no Code 10), Windows Bluetooth discovers devices, pairs & connects BLE HID (`HHKB-Hybrid_2`, `ELECOM shellpha`) and A2DP audio (`Anker Soundcore`) with Wi-Fi active concurrently.
- **Stage 2 — QCA IBS Power Management, BD_ADDR Persistence & SSR:**
  1. Enable IBS (`TAG 17 |= 0x10`, `TAG 27 |= 0x01`) + `EPIUART_OFF` (`0x001B00CC`) / `EPIUART_ON` (`0x001B00D0`) + GPIO 31 wake stress test (1000+ idle/wake cycles while BLE HID stays connected).
  2. Persist unique BD_ADDR (read from `persist` / registry fallback, avoiding duplicate `64:90:00:00:5A:AD`).
  3. Add SubSystem Restart (SSR) recovery on HCI command timeout / framing desync (`BT_EN` cycle + re-download + PDO surprise-remove/re-enumerate) and verify Modern Standby / S0ix resume.

---

## D.3 Blueprint & Staged Roadmap — Part B: `spacewar-nfc` (`EpiNfc`)

### Proposed Layout
```text
spacewar-nfc/
  src/
    core/
      nci_proto.hxx        # Header-only: NCI 2.0 packet builder/parser (CORE_RESET, CORE_INIT, NXP prop, RF_DISCOVER)
      nxp_spacewar_cfg.hxx # Spacewar PN557 RF/TVDD/Core config blobs extracted from stock-rom/vx/libnfc-nxp*.conf
    probe/
      epinfc_probe.cxx     # Stage 0 CLI: verify ldob18/VEN/DWL_REQ, ACK 0x28, read CORE_RESET_NTF chip ID & FW ver
    driver/
      driver.cxx           # Stage 1/2 UMDF 2.x NfcCx 1.0 client driver (ACPI\NXP1001) over EpiI2cSpb 1.1
      EpiNfc.inf           # Proximity class UMDF2 INF linking NfcCx 1.0
      build_epinfc.cmd
  tests/
    nci_test.cxx           # x64 ASan host tests with fake PN557/SN100 I2C NCI 2.0 responder
```

### Staged Plan (`EpiNfc`)
- **Stage 0 — Hardware Bring-Up Gate (Power, Clock, `0x28` ACK, Chip ID):**
  1. Bump `EpiI2cSpb` max transfer length from `256` → **`560` bytes** (`i2c_spb/driver.cxx` + `geni_i2c_irq.hxx`, host-tested).
  2. Verify live state of **`pm7325_l18` (`ldob18`, 1.8V)** and **19.2 MHz `LN_BB_CLK2` / `CLK_REQ` (GPIO 39)**; add PEP AEOB for `\_SB.NFCD` if `ldob18` is off at boot.
  3. Drive `DWL_REQ` (GPIO 40) LOW, pulse `VEN` (GPIO 38) `1 (10ms) → 0 (10ms) → 1 (10ms)`, run `EpiI2cSpb selftest 1.1` → confirm **`0x28` ACKs**!
  4. Send `CORE_RESET_CMD` (`20 00 01 00`), wait for `IRQ` (GPIO 41) HIGH, read `CORE_RESET_RSP` + `CORE_RESET_NTF` + `CORE_INIT_CMD` (`20 01 02 00 00`) → lock down exact silicon ID (**PN557 vs SN100T**) and firmware version!
  - **Exit Gate:** `0x28` ACKs deterministically, `CORE_RESET_NTF` & `CORE_INIT_RSP` decoded with 0 I²C errors.
- **Stage 1 — `EpiNfc.dll` UMDF 2.x `NfcCx` Client Driver (Tag & SmartCard Read):**
  1. Enable `Device (NFCD)` in `DSDT.dsl` (`_STA = 0x0F`, `_DEP { \_SB.IC10, \_SB.GIO0, \_SB.PEP0 }`, rebuild & commit `DSDT.aml`).
  2. Implement `EpiNfc.dll` linked against `nfccxstub.lib` (`NfcCxDeviceInitConfig`, `NfcCxDeviceInitialize`, `NfcCxHardwareEvent`, `EvtNfcCxWriteNciPacket`, passive-level GPIO 41 ISR → 3-byte hdr + N-byte payload SPB read → `NfcCxNciReadNotification`).
  3. Implement `SequencePreInit` (VEN reset) and `SequenceInitComplete` (`NXP_ACT_PROP_EXTN` `2F 02 00` + `NXP_EXT_TVDD_CFG_1` + Spacewar `NXP_RF_CONF_BLK_1..3` from `libnfc-nxp_RF.conf`).
  - **Exit Gate:** Device Manager shows `Proximity` NFC device with Status OK; tapping an NDEF Type-2/Type-4 NFC tag triggers Windows Proximity notification, and tapping a smartcard/FIDO2 key enumerates cleanly under `SCardSvr` (`certutil -scinfo`).
- **Stage 2 — Power Management, Standby Recovery & Radio Toggle:**
  1. Enable `NfcCx` S0 idle (`PowerIdleTimeout = 1000 ms`, `DriverManagedIdleTimeout`) + clean D0/D3 `VEN` shutdown/re-init.
  2. Verify Windows Quick Settings NFC radio on/off (`nfcradiodev.h` handled automatically by `NfcCx`) and standby I²C wake retries (`1 ms` × 3).
  3. *(Optional)* Add NXP FW download mode (`DWL_REQ` HIGH + `VEN` reset) ONLY if live `CORE_RESET_NTF` shows stale/corrupt flash.

---

## D.4 Blueprint & Staged Roadmap — Part C: `spacewar-gnss` (`EpiGnss`)

### Proposed Layout
```text
spacewar-gnss/
  src/
    core/
      qmi_loc_wire.hxx     # Header-only: QMI LOC (0x10, v02) encoder/decoder (0x21..0x26, 0x38, 0x39, 0x4A, 0x53)
      gnss_convert.hxx     # Header-only: QMI LOC POS/SV/NMEA <-> GNSS_FIXDATA / GNSS_EVENT / FILETIME mapper
    probe/
      epignss_probe.cxx    # Stage 0 CLI over \\.\IPC (reusing spacewar-sensors ipcr_abi.hxx): find 0x10 v2, start fix, print lat/lon/SVs
    driver/
      driver.cxx           # Stage 1/2 UMDF 2.x GNSS driver (ACPI\QCOM0A6C -> GUID_DEVINTERFACE_GNSS)
      EpiGnss.inf          # Sensor class UMDF2 INF matching ACPI\QCOM0A6C
      build_epignss.cmd
  tests/
    qmi_loc_test.cxx       # x64 ASan host tests with golden QMI LOC v02 vectors + fake MPSS LOC responder
```

### Staged Plan (`EpiGnss`)
- **Stage 0 — Host Unit Tests + Live QMI `LOC` Probe (`epignss-probe.exe`, Blocked on Tier 7 #2 MPSS Boot):**
  1. *(Can execute immediately, before MPSS boot!)* Implement header-only `qmi_loc_wire.hxx` and `gnss_convert.hxx` with x64 ASan host tests covering all TLVs verified from `qcgnss.dll` (`0x8D830`).
  2. *(Once Tier 7 #2 boots MPSS)* Run `epignss-probe check`: query `\\.\IPC` `FindServices(0x10, 2)` and `SERVREG_NOTIF(0x42, 180)` for `msm/modem/root_pd`.
  3. Run `epignss-probe fix`: `REG_EVENTS(0x0007)` → `SET_OPERATION_MODE(STANDALONE)` → `INJECT_UTC_TIME(now)` → `START(sessionId=1, PERIODIC, HIGH, 1000ms)` → log incoming `SV_INFO` (`0x0025`, verify C/N0 > 0 proving GNSS RF/LNA works!) and `POSITION_REPORT` (`0x0024`, lat/lon/alt/DOP) → `STOP(1)`.
  - **Exit Gate:** Non-zero satellite C/N0 and valid WGS-84 fix acquired outdoors via `epignss-probe`.
- **Stage 1 — `EpiGnss.dll` UMDF 2.x Native Windows GNSS Driver (`GUID_DEVINTERFACE_GNSS`):**
  1. Bind `ACPI\QCOM0A6C` (`Class = Sensor`, `WUDFRd.sys`), publish `GUID_DEVINTERFACE_GNSS`.
  2. Implement the core `IOCTL_GNSS_*` set (`SEND_PLATFORM_CAPABILITY`, `GET_DEVICE_CAPABILITY`, `GET_CHIPSETINFO`, `SEND_DRIVERCOMMAND`, `START/MODIFY/STOP_FIXSESSION`, `GET_FIXDATA`, `LISTEN_AGNSS`, `INJECT_AGNSS`, `LISTEN_ERROR`, `LISTEN_NMEA`) over a dedicated QMI `LOC` reader thread on `\\.\IPC`.
  - **Exit Gate:** Windows Location Service (`lfsvc`) opens `EpiGnss`, Windows Maps & `Windows.Devices.Geolocation` report live GPS coordinates, accuracy circle, and altitude natively!
- **Stage 2 — AGNSS Injection, Recovery & Multi-Session Polish:**
  1. Hook `LISTEN_AGNSS` (`TimeInjection` + `PositionInjection`) so Windows automatically injects NTP UTC time & Wi-Fi coarse position on session start (cutting cold TTFF from ~35 s to < 5 s).
  2. Upgrade to `GNSS_DRIVER_VERSION_6` (`GNSS_FIXDATA_2` with `AltitudeEllipsoid`, double-precision accuracy & GDOP/TDOP).
  3. Handle MPSS SSR / `\\.\IPC` server-removed control events (`0x122000`) by reporting recoverable `GNSS_Event_Error` and re-discovering `0x10` v2 automatically.

---

## D.5 Consolidated `[UNVERIFIED ON LIVE HW]` Verification Checklist

| # | Subsystem | Unknown to Verify on Live Spacewar Hardware | How Stage 0 Resolves It |
|---|---|---|---|
| 1 | **BT (`EpiBt`)** | Whether `EpiUart` GPIO 31 RX edge wake drops the first `0xFD` IBS byte cleanly (WCN6750 retries) and whether `ExplicitRtsWakeup` is needed | Stage 2 IBS 1000-cycle idle/wake test on `COM2` |
| 2 | **BT (`EpiBt`)** | Whether stock Spacewar `msbtfw11.tlv` (`0x45B7`) + `msnv11.bin` (158 B TAG 174) supports Windows `VsMsftOpCode = 0xFD70` identically to `woa-kodiak` `msbtfw11.tlv` (`0x688B`) | Stage 0/1 A/B test of stock vs kodiak firmware blobs |
| 3 | **NFC (`EpiNfc`)** | Exact silicon identity & FW version on `0x28` (**PN557** `12.01.12` per `libnfc-nxp.conf` vs **SN100T/SN110T**) | Stage 0 `CORE_RESET_NTF` (`60 00 ...`) readback |
| 4 | **NFC (`EpiNfc`)** | Whether **`pm7325_l18` (`ldob18`, 1.8V)** and **19.2 MHz `LN_BB_CLK2`** are already active under Windows or require a `PEP` AEOB vote (`PPP_RESOURCE_ID_LDO18_B`) on `\_SB.NFCD` | Stage 0 `VEN` pulse + `EpiI2cSpb selftest 1.1` ACK check |
| 5 | **NFC (`EpiNfc`)** | Whether Spacewar's 40×20 antenna requires `NXP_RF_CONF_BLK_1..3` from `libnfc-nxp_RF.conf` for reliable tag/card read range or works with NVM defaults | Stage 1 tag-tap distance test before/after RF config |
| 6 | **GNSS (`EpiGnss`)** | Whether MPSS boots `gps_service` & enables GNSS RF/LNA cleanly without RMTFS/TFTP EFS (`modemst1`/`modemst2`) or requires TFTP EFS service first | Stage 0 `epignss-probe check` & `fix` C/N0 check (post Tier 7 #2) |
| 7 | **GNSS (`EpiGnss`)** | Exact QMI `LOC` node number and port on Windows `\\.\IPC` once MPSS is running | Stage 0 `FindServices(0x10, 2)` output |
