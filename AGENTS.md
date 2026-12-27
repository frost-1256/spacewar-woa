English | [日本語](AGENTS.ja.md)

# AGENTS.md — working on spacewar-woa

Guidance for AI agents (and humans directing them) reading or modifying this
repository. This file is the fastest way to avoid re-deriving — or worse,
re-opening — two months of device investigation.

## What this repository is

Documentation, machine-readable binary **patch specifications**, a
hash-checking patch applicator, a read-only kernel probe source, and small
phone-side helper scripts for running **Windows 11 ARM64 (22H2)** on the
**Nothing Phone (1)** (A063, "spacewar", SM7325).

It contains **no driver binaries** (original or patched), no firmware, no
certificates or keys, and no Windows images. Companion repositories hold the
other layers: `frost-1256/Mu-Silicium` (UEFI firmware fork),
`frost-1256/Silicium-ACPI` (ACPI tables / DSDT), `frost-1256/spacewar-ft3680`
(touch driver source), `spacewar-audio` (independent reverse-engineered
PortCls WaveRT audio driver **TFA9873 Audio**), and `frost-1256/akatsuki` (open-source WDDM 2.2
display & Adreno 642L GPU driver **Epinephrine** + `epiumd_vk` + Turnip).

## Ground truth (snapshot 2026-12-27)

- **Working baseline (all 8 cores):** standalone multiboot via flashed Das
  U-Boot (Android LineageOS 24.0 + Windows 11 ARM64 both live-verified
  2026-12-27: `AGGRE1` `GCC_UFS_PHY_GDSC` handoff fix, QTEE Keymaster
  `os_version=0x220001AA` header match, and `slot_success` GPT Bit 54 command)
  or `fastboot boot` UEFI (`frost-1256/Mu-Silicium` `main` + verified
  `v36 RELEASE` silent BGRT UEFI, includes `200bed8` + DSDT `v36`),
  **display & Adreno 642L GPU via Akatsuki / Epinephrine** (`v20.0.2.194` on
  `ACPI\AKAT0001`: 60/90/120 Hz full-GPU DWM with `EpiDsiBoost=2`
  687 Mbps/lane DSI link & 120 Hz sleep/wake, GMU DVFS, W-5 GPU IRQ, `W-7a`
  warm restart/TDR, `W-7b-1` 0-nit OLED sleep/wake, 2 GB aperture,
  `epid3dtest` 38/38 FULL PASS), **touch** (`spacewar-ft3680 v24.0.0.4` over
  native 6 MHz SPB SPI + `GpioInt` IRQ + display-state sleep/wake),
  **internal stereo speakers + WCD9385 internal mic (`AMIC5`) full-duplex**
  (`spacewar-audio` / `EpiAudio.sys` independent OSS PortCls WaveRT based on
  reverse engineering over GLINK → Q6APR → dual TFA9873 + WCD9385 SoundWire
  TX; `v1.1.0.0` full-duplex verified live, `v1.1.0.1` mono `PlanFrames`/
  `micscan` built & pending live test), **battery gauge & charging**
  (DSDT `v35+` `ADSP._DEP` + stock `spacewar_adsp.mbn` + `battmgr.jsn`),
  Wi-Fi at normal speed (automated via `tools/spacewar-kit/`), Bluetooth
  (discovery, pairing, audio), USB gadget mode, physical buttons, UFS storage.
- **BugCheck 0x101 is PROVEN root-caused and cured (2026-12-25):** UEFI
  `QcomPkg/Library/ErrataPatchesLib/ShellCode.h` clobbered callee-saved `w21`
  on the GICv3 IRM broadcast path (`DAIF.I` leak). Fixed in `200bed8`
  (`x11/x12/w13` scratch rename); `numproc=4` is no longer needed.
- **Legacy proprietary GPU (`VEN_QCOM&DEV_0A36` / `qcdxkm7325`):** remains
  intentionally disabled at boot (`ConfigFlags=1`) and superseded by
  Akatsuki / Epinephrine on `ACPI\AKAT0001`. Its DSC noise investigation in
  `docs/display-investigation.md` is preserved as historical evidence; do not
  claim `qcdxkm7325` works.
- **ADSP (`QCOM0A1B`):** boot `0x0A` start-order crash is **PROVEN cured**
  on DSDT `v35+` via `ADSP._DEP`; ADSP now boots cleanly (`ConfigFlags=0`)
  for both cold-boot `Win32_Battery` and independent OSS `spacewar-audio`
  (`apr_audio_svc` Q6APR). Keep proprietary `qcadcm7325` unloaded (speaks
  GPR, incompatible with stock APR ADSP) and `qci2c7325` disabled
  (`Start=4`, WHEA `0x124` risk). Internal microphones, USB-C analog
  headset, modem, cameras, sensors, GNSS, NFC, fingerprint, and USB host/PD
  remain unavailable.

## Evidence discipline

Investigation text uses five labels: **PROVEN**, **EXCLUDED**, **INFERENCE**,
**OPEN**, **PLANNED**. Preserve them exactly.

- Never upgrade a claim beyond its evidence (a hypothesis stated in a source
  stays a hypothesis here — e.g. the FIFO-underflow group below, the URS0
  `_DEP` theory).
- A driver reaching "Started", a mode-set succeeding, a register matching, or
  a photograph of noise are each different evidence kinds. Do not merge them.
- Read-only snapshots are not wire traces. A register read of 0 after the
  fact is not proof an error never occurred (drivers read-and-clear status).
- When new results supersede old ones, say so explicitly; do not silently mix
  evidence from different dates or driver builds. State the build (`capw` /
  `dsc1` / `dsc2`) and the date with any measurement.

## Closed lines — do not re-investigate or re-propose

Register configuration as the cause of the display noise is **fully audited
and closed**. Specifically settled (evidence in
`docs/display-investigation.md`):

- PPS / encoder parameter mismatch (128-byte PPS, all 54 fields, agree
  host = panel = Linux; 32-register encoder evaluation matches).
- CTRL2 = 0 (fixed by `dsc2`; picture unchanged; live readback 540).
- Packetizer constants (vendor formulas reproduce the Windows values).
- Missing active DSC register writes (31/31 vendor writes have counterparts).
- CMN_MAIN_CNF reading as zero (writer proven; working mainline reads 0 too).
- DF_CTRL / initial_lines (Windows 0x095C0004 = vendor formula output;
  mainline's 0x095C0003 is a different derivation; panel accepts both).
- Topology / merge mismatch (working mainline is 1:1:1:1, same as Windows).
- INTF CONFIG2 + STREAM0_TOTAL pair (consistent tuple written and read back
  live; picture unchanged). CONFIG2 also varies between sessions on its own.
- HS timer difference (both stacks use fixed timeout constants).
- One slice per packet (v25: geometry changed, picture not fixed, stability
  worse) — do not re-run.
- Adding the compression-mode packet DT=0x07 via PCFG insertion, in both
  orders (v26/v27). The *faithful final-sequence* variant via a driver hook
  is a different, still-open experiment — do not conflate them.
- "Windows never reads DSI errors" (refuted by static audit).

## Open questions (where new work is useful)

1. **Akatsuki / Epinephrine Phase 4–5** (tracked in `frost-1256/akatsuki`
   `docs/ROADMAP.md`): persistent on-disk `VkPipelineCache` (post-sign-in
   `SlowPipeline`/`SlowSubmit`, see `docs/known-issues.md` §6), `W-7b-2`
   PEP0/PoFx F1 MDSS GDSC power collapse, Sparse VMA + FL 11_1, system-wide
   Vulkan WSI/ICD + `vkd3d-proton`, native D3D12 UMD.
2. **Independent OSS audio & peripherals** (`docs/oss-roadmap.md`): verify
   `spacewar-audio` `v1.1.0.1` (`PlanFrames` mono fix + `micscan` across
   `AMIC1`/`AMIC3`/`AMIC5`), investigate `AMIC1` silence, add USB-C analog
   headset, then SoC buses, IPC/PIL, OSS battery/UCSI, sensors, camera, and
   modem + VoLTE.
3. **USB host / PD** — URS0 not enumerated; `_DEP`-on-UCSI is a hypothesis.
4. **Legacy `qcdxkm7325` DSC framing / DSI FIFO underflow** — superseded
   operationally by Akatsuki / Epinephrine; kept in
   `docs/display-investigation.md` for historical reference only.

## Invariants — never break these

- `patches/patches.json` and every offset / byte / SHA-256 value in the
  patch tables are **machine-generated from real binary diffs and verified
  end-to-end** (a `dsc2` build reproduced byte-exact outside the signing
  region). Never retype, "correct", or regenerate them from prose sources.
  A real change requires re-diffing the actual binaries and re-verifying
  with `apply_patches.py`.
- Distinguish the three address kinds and never mix them: **file offsets**
  (patch tables), **RVAs** (disassembly references, relative to the pristine
  graphics image), **physical MMIO addresses** (register captures).
- Never commit binaries, certificates, keys, device images, logs, or
  generated probe output. The `.gitignore` protections stay.
- Never add personal or infrastructure information (addresses, hostnames,
  accounts, remote-access setup). These documents describe the device and
  the software only.
- English and Japanese documents are full equivalents. Update both, keep
  the language switcher line at the top, and bump snapshot dates when the
  facts change. Well-known abbreviations (PC, UEFI, USB, DSC after first
  expansion) stay as-is in Japanese text.

## Hardware safety rules (if tests on a real device are ever run)

- After **every** GPU enable: disable again and verify `ConfigFlags=1`
  **before any reboot**. `pnputil /enable-device` can leave `ConfigFlags=0`
  persistently; if a session crashes first, the GPU starts at the next boot
  and can freeze it.
- Keep enable sessions short — the noise state heats the device.
- Enable only in a quiet window (sign-in screen, before sign-in), never
  during a signed-in active session.
- Replace DriverStore files only offline via the gadget-exposed volume.
  Never overwrite a live DriverStore file from a running session.
- Kernel debugging stays OFF by default (`bcdedit /debug off`); with it on
  and no host attached, boot waits on the debug transport.
- Freeze-type crashes may leave **no dump at all**; absence of a new dump is
  not absence of a crash. Check timestamps before attributing an old dump.
- Do not bounce battery / PMIC-GLink devices with `pnputil /disable-device`
  (they refuse runtime stop) and do not perform live register writes to
  unclocked blocks.

## Document map

| File | Owns |
|---|---|
| `README.md` | Overview, repository boundaries, related projects |
| `STATUS.md` | Subsystem inventory with mechanisms / root causes |
| `docs/install.md` | Reproduction steps, signing, patch order, troubleshooting |
| `docs/display-investigation.md` | The display/DSC evidence record (flagship) |
| `docs/known-issues.md` | 0x101 freeze, ConfigFlags trap, ADSP crash, dump caveats |
| `docs/subsystems.md` | Touch / Wi-Fi / Bluetooth / ADSP / USB notes |
| `patches/` | Patch specifications + applicator (values are authoritative) |
| `tools/` | DscProbe source, phone-side helper scripts |

If a fact seems to be missing, check `docs/display-investigation.md` §10
(provenance) before assuming it is unknown — and if it is genuinely not in
the record, mark it OPEN rather than filling the gap from general knowledge.
