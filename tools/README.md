English | [日本語](README.ja.md)

# Tools

## spacewar-kit/ (recommended: reinstall & diagnostics)

Zero-dependency PowerShell toolkit to back up, apply (offline in USB gadget mode or locally), and verify all Windows 11 22H2 & 26H2 boot, Wi-Fi, power, UFS protection, and driver settings across reinstalls. Pairs with **Spacewar Manager** for day-to-day on-device control; see [spacewar-kit/README.md](spacewar-kit/README.md).

## pmos-live/ (postmarketOS RAM live-boot builder)

Nix flake (`flake.nix`) and standalone shell script (`build-pmos-live.sh`) to build a self-contained **postmarketOS `v26.12` (Phosh GUI)** Android Boot Image v2 booted over USB via U-Boot Fastboot (`fastboot boot`) without modifying UFS storage. See [pmos-live/README.md](pmos-live/README.md).

## dscprobe/

Source of **DscProbe**, the read-only kernel probe used to inspect the display/DSC state of the graphics driver on a live session. See [dscprobe/README.md](dscprobe/README.md).

## phone/

Helpers that live on the phone (in `C:\`), run as administrator:

| File | Purpose |
|---|---|
| `gpu_now.bat` / `gpu_now.ps1` | Manually enable the legacy GPU device and poll its status into `C:\gpu_now.log` for 5 minutes. Does **not** disable it afterwards — disable it yourself after the test and verify `ConfigFlags` is back to 1 before rebooting (see [../STATUS.md](../STATUS.md)). |
| `kd_on.bat` | Enable kernel debugging (`bcdedit /debug on`) for a WinDbg/KDNET session. |
| `kd_off.bat` | Disable kernel debugging (the default). With debug on and no host attached, boot blocks waiting for the KD transport. |

## Capture workflow and cleanup

Read [known issues](../docs/known-issues.md) before testing the legacy GPU. Place both `gpu_now` files together in `C:\` so the BAT wrapper can launch the PowerShell script with elevation and log 30 status samples at 10-second intervals. It does not collect MMIO or replace `DscProbe`; run `DscProbe` separately while an active display driver has powered and clocked MDSS.

After collecting evidence, disable the legacy graphics instance and verify `ConfigFlags=1` before rebooting. If the session freezes before cleanup, repair the phone `SYSTEM` hive offline through USB gadget mode.

Keep logs, signed `.sys` files, build intermediates, and certificates outside the repository, and scrub machine or owner identifiers before sharing any diagnostic output.
