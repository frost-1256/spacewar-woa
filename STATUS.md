English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-27** — Nothing Phone (1) `A063` / `SM7325`. “Working” means demonstrated on real hardware; it does not imply certification or long-term endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0) + Windows 11 + Recovery from `boot_<slot>` | Standalone boot without a PC; stock `boot_<slot>` restores cleanly ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores, silent `v36 RELEASE` UEFI with Silicium BGRT logo | Use `Mu-Silicium` `main` (`200bed8` or newer) |
| **Display & GPU** | Open-source **Akatsuki / Epinephrine** (`v20.0.2.195`): 60/90/120 Hz DWM, D3D11 FL 11_0, Vulkan 1.3 (Turnip), persistent `VkPipelineCache`, GMU DVFS, 2 GB aperture, TDR, brightness, 0-nit OLED sleep/wake | `SlowSubmit` stalls eliminated (`v20.0.2.195`, avg W-2b 0.19 ms); protected by automatic WARP / display-only fallback |
| **Touch** | `spacewar-ft3680 v24.0.0.4` over hardware SPI + `GpioInt` IRQ with display-state sleep/wake | Bit-bang kept as fallback; coexists cleanly with Wi-Fi |
| **Speakers & Mic** | Independent OSS `spacewar-audio` (`v1.1.0.1`): dual TFA9873 stereo speakers (with protection DSP) + WCD9385 dual-mic (`AMIC3` + `AMIC5`) mono/stereo & full-duplex | Exact mono exclusive 4096-frame & shared capture verified; `AMIC1` silent (`OPEN`, [details](docs/subsystems.md)) |
| **Battery & Charging** | Cold-boot battery %, voltage, charge rate, and taskbar icon | Uses stock ADSP + Qualcomm PMIC Glink (OSS replacement `PLANNED`) |
| **Wi-Fi** | Normal speed via `sarv2-allow` + `fwVersion=00816` + DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); tied to original driver hash |
| **Bluetooth** | Discovery, pairing, and headset audio | Separate from internal speaker/mic driver |
| **USB Gadget / UFS / Buttons** | Offline servicing via USB gadget, internal UFS boot, physical buttons | Separate from USB host / PD |

## In Progress

| Area | Current | Next |
|---|---|---|
| **Akatsuki GPU** | 60/90/120 Hz, FL 11_0, persistent `VkPipelineCache`, 2 GB aperture, TDR, OLED sleep | Deep MDSS GDSC standby (`W-7b-2`), FL 11_1 + Sparse VMA, Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 |
| **Audio (`spacewar-audio`)** | Speakers + `AMIC3`/`AMIC5` mono/stereo & full-duplex live (`v1.1.0.1`) | USB-C analog headset (`FSA4480` + WCD938x RX, `PLANNED`) |

## Not Working / Out of Scope

- **Not working (`PLANNED` as OSS):** USB-C analog headset, USB host / PD (`URS0`), cellular modem & VoLTE, GNSS, NFC, cameras, sensors ([oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope:** Under-display optical fingerprint (TrustZone/TEE biometric key boundary).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) outside active debugging.
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- On DSDT `v35+`, keep ADSP (`QCOM0A1B`) enabled (`ConfigFlags=0`); on older DSDTs (`≤ v34b`), keep it disabled.
- Keep `qci2c7325` disabled (`Start=4`) and `qcadcm7325` unloaded.
