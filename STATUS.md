English | [日本語](STATUS.ja.md)

# Device Status — Windows 11 22H2 / spacewar

Snapshot: **2026-12-27** — Nothing Phone (1) `A063` / `SM7325`. “Working” means demonstrated on real hardware; it does not imply certification or long-term endurance guarantees.

## Working

| Subsystem | State | Notes / Limits |
|---|---|---|
| **Multiboot (Das U-Boot)** | Android (LineageOS 24.0) + Windows 11 + Recovery from `boot_<slot>` | Standalone boot without a PC; stock `boot_<slot>` restores cleanly ([guide](docs/uboot-multiboot.md)) |
| **UEFI / CPU** | All 8 cores, silent `v36 RELEASE` UEFI with Silicium BGRT logo | Use `Mu-Silicium` `main` (`200bed8` or newer) |
| **Display & GPU** | Open-source **Akatsuki / Epinephrine** (`v20.0.2.194`): 60/90/120 Hz DWM, D3D11 FL 11_0, Vulkan 1.3 (Turnip), GMU DVFS, 2 GB aperture, TDR, brightness, 0-nit OLED sleep/wake | Brief post-sign-in UI stall while shaders compile ([known issues §6](docs/known-issues.md)); protected by automatic WARP / display-only fallback |
| **Touch** | `spacewar-ft3680 v24.0.0.4` over hardware SPI + `GpioInt` IRQ with display-state sleep/wake | Bit-bang kept as fallback; coexists cleanly with Wi-Fi |
| **Speakers & Mic** | Independent OSS `spacewar-audio`: dual TFA9873 stereo speakers (with speaker protection DSP) + WCD9385 mic (`AMIC5`) full-duplex | `v1.1.0.1` mono & multi-mic (`micscan`) build pending live test; `AMIC1` silence `OPEN` ([details](docs/subsystems.md)) |
| **Battery & Charging** | Cold-boot battery %, voltage, charge rate, and taskbar icon | Uses stock ADSP + Qualcomm PMIC Glink (OSS replacement `PLANNED`) |
| **Wi-Fi** | Normal speed via `sarv2-allow` + `fwVersion=00816` + DSDT `v32+` | Automated via [spacewar-kit](tools/spacewar-kit/README.md); tied to original driver hash |
| **Bluetooth** | Discovery, pairing, and headset audio | Separate from internal speaker/mic driver |
| **USB Gadget / UFS / Buttons** | Offline servicing via USB gadget, internal UFS boot, physical buttons | Separate from USB host / PD |

## In Progress

| Area | Current | Next |
|---|---|---|
| **Akatsuki GPU** | 60/90/120 Hz, FL 11_0, 2 GB aperture, TDR, OLED sleep | Persistent `VkPipelineCache`, deep MDSS GDSC standby, FL 11_1 + Sparse VMA, Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 |
| **Audio (`spacewar-audio`)** | Speakers + `AMIC5` mic full-duplex live; `v1.1.0.1` host-tested | Live-test `v1.1.0.1` mono & `micscan`; investigate `AMIC1` silence; USB-C analog headset (`PLANNED`) |

## Not Working / Out of Scope

- **Not working (`PLANNED` as OSS):** USB-C analog headset, USB host / PD (`URS0`), cellular modem & VoLTE, GNSS, NFC, cameras, sensors ([oss-roadmap.md](docs/oss-roadmap.md)).
- **Out of scope:** Under-display optical fingerprint (TrustZone/TEE biometric key boundary).

## Operational Baseline

- Keep kernel debugging **OFF** (`bcdedit /debug off`) outside active debugging.
- Keep legacy `qcdxkm7325` (`VEN_QCOM&DEV_0A36`) disabled (`ConfigFlags=1`) at boot; active display uses `ACPI\AKAT0001`.
- On DSDT `v35+`, keep ADSP (`QCOM0A1B`) enabled (`ConfigFlags=0`); on older DSDTs (`≤ v34b`), keep it disabled.
- Keep `qci2c7325` disabled (`Start=4`) and `qcadcm7325` unloaded.
