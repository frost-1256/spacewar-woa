English | [日本語](subsystems.ja.md)


# Subsystem engineering notes

Device/software snapshot: **2026-12-27**, spacewar A063 / SM7325, Windows 11 ARM64 22H2 and the linked forks. See [status](../STATUS.md) for the concise inventory and [known issues](known-issues.md) for recovery. A functioning upstream provider does not prove all downstream consumers work.

## 1. Touch: FT3680 (Hardware SPB SPI + GpioInt IRQ)

The working driver is [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680) (`v24.0.0.4`).

**PROVEN (2026-12-27):** `spacewar-ft3680` migrated off GPIO bit-banging and 10 ms polling to **native 6 MHz QUP1 SE5 hardware SPB SPI (`qcspi7325` `\_SB.SP14`, `IOCTL_SPB_FULL_DUPLEX`)** and **native hardware `GpioInt` IRQ (GPIO81 at `PASSIVE_LEVEL`)**, with a 50 ms release watchdog and **`GUID_CONSOLE_DISPLAY_STATE` + D3/D0 sleep/wake** (0xA5=0x03 on screen-off, ~225 ms instant resume on wake). Legacy `TSCP` and bit-bang GPIO resources were cleaned from DSDT `v36`. Bit-bang mode remains only as an automatic fallback. The earlier "pin-mux poison" on PnP re-scan turned out to be `qcspi7325` legitimately re-muxing GPIO52–55 to `mux=1` (`qup15`).

*(Historical 2026-11-05 bring-up record retained below for context:)* Earlier touch failures after PnP re-scan were attributed to rail loss; direct measurement instead found GPIO52–55 remapped from mux 0 to mux 1, with output-enable cleared on GPIO53–55. The rail-collapse explanation was withdrawn.

The integrated v3 self-restore checks those CTL fields **before each communication**, within the existing **BusMutex**. It restores only observed mux/OE deviations to their known good values. It does not disable/reload the device, reset the controller, vote power, or manipulate GPIO81/105, Resource State Coordinator (RSC) or System Power Management Interface (SPMI). Power-policy ownership remains FALSE. That narrow scope avoids racing platform power management merely to repair a pin assignment.

**PROVEN:** five re-scans triggered ten restores, all successful; a further five-minute observation saw no additional change, and touch recovery was visibly confirmed. The fix was integrated in the main touch repository. Later normal-speed Wi-Fi/touch coexistence is demonstrated. Long endurance, sleep/resume, other triggers and the identity of the remapping writer are not established by those tests.

### Input/reporting baseline

The working baseline omits Tip Pressure from the HID descriptor and uses the small ID/Tip/InRange/X/Y layout. An earlier descriptor with pressure correlated with repeated shell failures; removing it stabilized input. Reporting remains simple parse→report, with a parser-side ghost filter. Duplicate suppression previously broke long press/right-click; release debounce combined with dedupe disabled produced stuck touches. Any reporting change must verify tap, release **and long press**, not just pointer movement.

Bring-up included GPIO81 configured as input/pull-up, 100 ms polling and drain reads; interrupt-low observation was not established in the historical record. DSDT v21 lets the SPI connection open successfully, but the documented transfer baseline still uses `UseBb=1`; successful resource opening is not proof of migration to the hardware SPI transfer path.

Earlier raw boot-time RSC re-voting collided with the active platform power model and caused SOC_CRITICAL_DEVICE_REMOVED. Do not revive that experiment as the fix for rescan remapping. Older power-model questions and the now-working mux restoration are different issues.

## 2. Wi-Fi: two separate start gates

The SM7325 donor pack's expected firmware string is `00228`, while Nothing firmware reports **00816**. Edit the UTF-16LE `qcwlan7325.inf` string `WlanFWVer` to `00816`; `[fwVersion.reg]` writes it as `fwVersion`. This bypasses the version mismatch only; it does not repair SAR initialization.

Nothing's stock `bdwlan.elf` advertises Specific Absorption Rate (SAR) **v2**. The driver's `SarInit` v2 branch returned `0xC0000001`, aborting WLAN start. `sarv2-allow` changes that branch to return success. The existing [patch table](../patches/README.md) is the authority for its one-instruction byte replacement; a registry-only workaround did not solve this branch failure.

**PROVEN:** the version edit plus SAR patch permits normal-speed Wi-Fi with touch coexistence. This is a device-specific bring-up workaround, not certification of all SAR/power-policy behavior or other firmware combinations. Keep stock board firmware appropriate to this device; donor metadata is not a reason to replace its radio calibration arbitrarily.

Excessive `GlobalDebugLogOutput=1` logging was observed to flood kernel-debug transport and make operation extremely slow; use `0` outside deliberate debugging. Such logging-induced slowdown should not be confused with the startup gates. Recent baseline boots start the needed TrEE chain automatically; the old manual `tree_start` step is no longer required.

## 3. Bluetooth: ACPI Serial Bus revision

DSDT **v21** changes exactly the SPI and UART Serial Bus descriptor **RevisionID 2→1** for FTSX3680 and BTH0 respectively; the ten I2C descriptors are unchanged. Bluetooth UART Transport Driver then passed Code 10 and demonstrated startup, discovery, pairing, connection and headset audio on 2026-10-31.

The source of truth is the [Silicium-ACPI fork](https://github.com/frost-1256/Silicium-ACPI). A disassembly tool may print V2 macro names even when descriptor RevisionID is 1; blindly recompiling its textual output can undo the fix. Verify generated descriptor bytes and keep the UART/SPI resource changes separate from WLAN binary patches. The SPI opening success noted above does not change the touch transfer-path claim.

Bluetooth headset audio is working; internal stereo speakers now also work independently via `spacewar-audio` (see §5b below), while internal microphones and USB-C analog headset remain `PLANNED`.

## 4. ADSP: initialization ownership and firmware path

Audio DSP (ADSP) and Wireless Processor Subsystem (WPSS) share `qcsubsys7325.sys` with other subsystem devices, but have different creation paths and configuration. The **Qualcomm Subsystem Dependency Device (SSDD), QCOM0A20**, owns first-registration initialization of the global QMI mutex at **image+0x76568**. The **Qualcomm Service Manager Device (QSM), QCOM0A1E**, is a separate dispatch-table entry and does not perform that initialization.

The crash site calls `KeWaitForSingleObject` on the embedded object's address at RVA **0x4B214**. The matching initializer uses `KeInitializeMutex`; a valid object address can still contain uninitialized wait-list links. Repeated boot failures and successful post-sign-in runtime enable establish **start order** as the discriminator. Merely loading the common SYS, enabling QSM, or observing SSDD ConfigFlags=0 is insufficient to establish completed registration.

| Pack input / path | ADSP | WPSS |
|---|---|---|
| Base hardware ID | ACPI\QCOM0A1B | ACPI\QCOM0AE2 |
| Firmware configuration | Audio extension `ADSP\ImagePath=%13%\qcadsp7325.mbn` | Dynamically obtained main-image mode, WLAN publishes `%13%\WPSS.MBN` |
| Binary resources | RADS.bin | RWPS.bin |
| Protection domains | 2: `msm/adsp/audio_pd`, `msm/adsp/sensor_pd` | 0 in the reviewed baseline |
| Required interfaces | PIL_TZ, FASTRPC, GLINK | TFTP, PIL_TZ, GLINK |
| Volume-startup wait | WaitForVolStartupAppComplete=1 | WaitForVolStartupAppComplete=1 |

`%13%` means the installed **extension/package's own DriverStore directory**, not an arbitrary folder beside the subsystem SYS. Audio and PIL extension matching must actually apply to the board IDs. Hardware-key Resources/PDInfo values, software-key ImagePath/interface lists and service Parameters are distinct registry scopes; copying values into the wrong scope does not implement the pack's configuration.

The Windows pack uses MBN images: `qcadsp7325.mbn` exists in the pack, and the PIL loader has checked open-failure handling (loader status `0xE0148204`). Missing `.mdt`/`.bNN` segments are not the established explanation for this QMI crash. Firmware availability does not itself prove correct live installation, memory reservation, security acceptance or communication providers; the later successful runtime enable demonstrates the exercised startup path.

**PROVEN 2026-11-04:** SSDD already started → manual ADSP enable after sign-in → Status=OK, no problem code, PIL firmware start succeeds. Boot-time ADSP → same 0x0A call site. Keep ADSP disabled at boot and only test later after SSDD readiness. No full provider total order or general-purpose boot-order repair is implemented here. ADSP's protection-domain/service-registry work explains a plausible extra QMI path compared with WPSS, but the original complete upper crash stack is not available.

## 5. Battery & early ADSP boot (`PROVEN`, 2026-12-27)

**PROVEN (2026-12-27):** Adding `ADSP._DEP` on `PEP0/PILC/GLNK/IPC0/RPEN/SSDD/TFTP/PDSR` in **DSDT `v35+`** eliminated the boot-time `0x0A` QMI mutex start-order race completely. Paired with the reassembled Nothing stock `spacewar_adsp.mbn` + `battmgr.jsn` (`charger_pd`) and `ADSP\Interfaces` `{PIL_TZ, GLINK}`, `Win32_Battery` (`5944465_NOTHING_UPI_4500MAH_AVERAGED_MASTERSLAVE_JUL5TH2022`), taskbar percentage, voltage, charge rate, and charging icon now work automatically from cold boot. (The historical 2026-11-05 finding that late runtime ADSP start could not re-bind the already-started PMIC GLink chain remains accurate for older DSDTs ≤ `v34b`.)

## 5b. Internal Stereo Speakers & Microphone: `spacewar-audio` (`PROVEN`, 2026-12-27)

- **Why stock Windows `qcadcm7325.sys` cannot work:** `qcadcm7325.sys` opens `adsp_apps` and speaks **GPR/AudioReach**, whereas Nothing's stock ADSP (`ADSP.HT.5.5-00961-LAHAINA-1`) speaks **APR** on **`apr_audio_svc`** (no `adsp_apps`).
- **Independent OSS architecture based on reverse engineering (`spacewar-audio` / `EpiAudio.sys`):**
  - **GLINK → Q6APR (shared ref-counted hub):** Independent WDM client for `qcglink7325.sys` (`\Device\GLINK`, `SMEM/lpass/apr_audio_svc`), implementing `Q6Core` (`AVCS_CMD_GET_FWK_VERSION` `0x1292C`), `Q6AFE` (`PRIMARY_MI2S_RX` `0x1000`, **`SD1` GPIO99** `channel_mode=2`, 48 kHz `S32_LE`, 2ch stereo, BCLK 3.072 MHz; note `SD0` GPIO98 is speaker current-sense return; plus `TX_CDC_DMA_TX_3` for WCD9385 mic capture), `Q6ASM` (48 kHz contiguous `MmWriteCombined` ring `< 4 GiB`, mapped at **`PA | (1<<32)`** via APPS SMMU SID `0x1801` → CB22 Stage-1 bypass `SCTLR.M=0` with live pre-map SMMU guard), and `Q6ADM` (V5 with V8 fallback).
  - **Dual TFA9873 smart amplifiers:** Independent 16-bit register driver for NXP/Goodix `TFA9873N1B0` (`rev 0x0B73`, `0x34` slot 0 Left/Top, `0x35` slot 1 Right/Bottom, GPIO101 active-HIGH reset, no proprietary DSP firmware needed) over open-drain TLMM GPIO8/9 I2C (avoids `qci2c7325` WHEA `0x124`, requires zero DSDT edits).
  - **WCD9385 internal microphone & full-duplex (`v1.1.0.0` `PROVEN` live, 2026-12-27):** Independent SoundWire TX (`0x03230000`, Reset GPIO83) + Bolero TX macro capture driver sharing the GLINK/APR hub with speaker playback. Live silicon tests confirmed both **`Speakers (Nothing Phone (1) Audio)`** and **`Microphone (Nothing Phone (1) Audio)`** active simultaneously in full-duplex (880 Hz acoustic loopback recorded cleanly on `AMIC5`, 0 faults, 0 overruns/underruns, 0 leaked buffers).
  - **Windows PortCls WaveRT:** Binds to `ROOT\EPIAUDIO` (and future `ACPI\AKAT0002`), exposing 48 kHz 16/32-bit playback & 48 kHz 16-bit mono/stereo capture, Windows volume & mute, lazy hardware activation/power-down on stop & D3 sleep, and 3-stage pure-integer dynamic speaker protection DSP (180 Hz HPF + thermal RMS auto-ducking + stereo-linked peak limiter; 5.6 us per 10 ms period on SM7325).
  - **In progress / `PLANNED` (Stage A-4):** `v1.1.0.1` (exact page-aligned mono `PlanFrames` fixing `0x8007001F`, `AMIC5` default, `AMIC3` + `epiaudioprobe micscan`) is built & host-tested (9/9 suites, 113/113 mutations) and pending live phone verification; `AMIC1` silence remains `OPEN`; USB-C analog headset (`FSA4480` + WCD938x RX) remains `PLANNED`.

## 6. USB gadget, host and Power Delivery

**Working:** gadget mode exposes Windows/ESP to a PC and is the servicing/recovery route for protected driver replacement, BCD and offline SYSTEM-hive changes. Shut down phone Windows first; exposing storage is different from sharing a live mounted filesystem safely.

**Not working:** USB host and USB Power Delivery negotiation. URS0 is not enumerated. The leading explanation is an ACPI `_DEP` dependency on the USB Type-C Connector System Software Interface (UCSI) device whose driver installation failed. That dependency explanation is **unproven**; the record does not establish that installing UCSI alone makes host mode or PD work. Charging success and gadget storage do not validate those paths.

## 7. Other functions and boundaries

UFS, buttons, charging, battery gauge, internal stereo speakers, and WCD9385 internal microphone (`AMIC5`, full-duplex) are demonstrated. Multi-mic (`AMIC1`/`AMIC3`) tuning, USB-C analog headset, cellular modem, Global Navigation Satellite System (GNSS), NFC, cameras, sensors, and fingerprint remain unavailable or in progress (see [oss-roadmap.md](oss-roadmap.md) for the independent OSS replacement plan).
