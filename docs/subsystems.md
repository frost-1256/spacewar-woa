English | [日本語](subsystems.ja.md)

# Subsystem Notes

Snapshot: **2026-12-27** — Nothing Phone (1) `A063` / `SM7325`, Windows 11 ARM64 22H2. See [STATUS.md](../STATUS.md) for the summary and [known-issues.md](known-issues.md) for crash history and recovery.

## 1. Touch (`spacewar-ft3680`)

- **Driver:** [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.4`).
- **Transport & IRQ:** Native **6 MHz QUP1 SE5 hardware SPB SPI** (`qcspi7325` `\_SB.SP14`, `IOCTL_SPB_FULL_DUPLEX`) + hardware **`GpioInt` IRQ** (GPIO81, `PASSIVE_LEVEL`), 50 ms release watchdog, and **`GUID_CONSOLE_DISPLAY_STATE` + D3/D0 sleep/wake** (`0xA5=0x03` on screen-off, ~225 ms resume).
- **DSDT & fallback:** Legacy `TSCP` / bit-bang GPIO resources were removed in DSDT `v36`; bit-bang remains only as automatic fallback.
- **HID descriptor note:** Omit Tip Pressure and keep the simple ID/Tip/InRange/X/Y layout with parser-side ghost filtering; verify tap, release, **and long press** on any reporting change.

## 2. Internal Audio (`spacewar-audio`)

- **Why stock `qcadcm7325.sys` is unused:** It speaks **GPR / AudioReach** (`adsp_apps`), whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) speaks **APR** (`apr_audio_svc`).
- **Architecture:** Independent open-source Windows **PortCls WaveRT** driver based on reverse engineering (`EpiAudio.sys`, `ROOT\EPIAUDIO`, zero DSDT edits):
  - **GLINK → Q6APR:** Shared ref-counted hub over `\Device\GLINK` (`SMEM/lpass/apr_audio_svc`) implementing `Q6Core`, `Q6AFE` (`PRIMARY_MI2S_RX` `0x1000` on `SD1` GPIO99, 48 kHz `S32_LE`, plus `TX_CDC_DMA_TX_3`), `Q6ASM` (`PA | (1<<32)` contiguous ring on APPS SMMU SID `0x1801` → CB22 bypass), and `Q6ADM`.
  - **Speakers (`PROVEN`):** Dual NXP/Goodix **TFA9873** (`0x34` Left/Top, `0x35` Right/Bottom, rev `0x0B73`, GPIO101 active-HIGH reset) over open-drain TLMM GPIO8/9 I2C (avoids `qci2c7325`), with 3-stage pure-integer dynamic speaker protection DSP (180 Hz HPF + thermal RMS ducking + stereo-linked peak limiter).
  - **Microphone & Full-Duplex (`PROVEN` on `AMIC5`):** **WCD9385** SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro verified live with simultaneous speaker + mic (`v1.1.0.0`).
  - **In progress / `PLANNED`:** `v1.1.0.1` (exact mono `PlanFrames` alignment, `AMIC5` default, `AMIC3` + `epiaudioprobe micscan`) is built and host-tested, pending phone verification; `AMIC1` silence is `OPEN`; USB-C analog headset (`FSA4480` + WCD938x RX) is `PLANNED`.

## 3. ADSP & Battery (`PROVEN`)

- **Battery & charging:** DSDT `v35+` adds `ADSP._DEP` on `{PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR}`, allowing ADSP (`QCOM0A1B`) to start cleanly at cold boot (`ConfigFlags=0`).
- **Firmware & config:** Uses Nothing's reassembled stock `spacewar_adsp.mbn` (`adsp.mdt` + `adsp.b00..b36` from stock `modem.img`) + `battmgr.jsn` (`charger_pd`) + `ADSP\Interfaces` `{PIL_TZ, GLINK}` for automatic `Win32_Battery` / taskbar reporting.
- **Note for older DSDTs (`≤ v34b`):** Keep ADSP boot-disabled (`ConfigFlags=1`) to avoid the start-order race documented in [known-issues.md §3](known-issues.md).

## 4. Wi-Fi

- **Two required start gates (`PROVEN`):**
  1. Set `WlanFWVer` to **`00816`** in UTF-16LE `qcwlan7325.inf` (donor pack expects `00228`).
  2. Apply the **`sarv2-allow`** binary patch ([patches/README.md](../patches/README.md)) so Nothing's stock `bdwlan.elf` (SAR v2) does not abort `SarInit`.
- Automated and verified via [tools/spacewar-kit/](../tools/spacewar-kit/README.md). Keep `GlobalDebugLogOutput=0` outside active debugging.

## 5. Bluetooth

- DSDT `v21+` sets Serial Bus descriptor `RevisionID` `2→1` on `BTH0` (UART) and `FTSX3680` (SPI), clearing Code 10 and enabling discovery, pairing, and Bluetooth headset audio.
- Source of truth: [Silicium-ACPI](https://github.com/frost-1256/Silicium-ACPI). Verify generated descriptor bytes rather than blindly recompiling disassembled ASL macros.

## 6. USB Gadget, Host & Power Delivery

- **Working:** USB gadget mode exposes Windows/ESP for offline servicing (shut down phone Windows first).
- **Not working:** USB host (`URS0` not enumerated) and USB-PD negotiation. Missing UCSI `_DEP` is the leading hypothesis (**unproven**).

## 7. Other Subsystems

UFS, physical buttons, charging, battery gauge, speakers, and `AMIC5` mic work. Multi-mic (`AMIC1`/`AMIC3`) tuning, USB-C analog headset, cellular modem, GNSS, NFC, cameras, sensors, and fingerprint remain unavailable or in progress (see [oss-roadmap.md](oss-roadmap.md)).
