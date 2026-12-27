English | [日本語](README.ja.md)

# postmarketOS RAM Live-Boot Builder (`nothing-spacewar`)

Builds a self-contained **postmarketOS `v26.12` (Phosh GUI)** Android Boot Image v2 that boots entirely in RAM via **U-Boot Fastboot** (`fastboot boot`), leaving internal Android & Windows UFS partitions untouched.

- **Default user / PIN:** `user` / `147147` (SSH on USB network `172.16.42.1`)

## Build with Nix (NixOS / Linux)

```bash
cd tools/pmos-live
nix develop --command sudo -E ./build-pmos-live.sh
```

On `x86_64-linux`, the script automatically registers a temporary `binfmt_misc` `aarch64` handler (using `pkgsStatic.qemu-user`) and cleans it up on exit, so no `configuration.nix` change is required. Output is written to `out/pmos-spacewar-phosh-live.img` (kept out of git).

Optional environment variables:
- `PMOS_UI=postmarketos-ui-plasma-mobile` (default: `postmarketos-ui-phosh`)
- `PMOS_BRANCH=v26.12` / `ALPINE_BRANCH=latest-stable`
- `LIVE_USER=user` / `LIVE_PIN=147147`
- `ZSTD_LEVEL=15`

## Boot on Nothing Phone (1)

Requires `u-boot-spacewar` with `bootfb` and 1 GiB Fastboot buffer (`max-download-size = 0x40000000`):

```bash
# 1. Select "U-Boot Fastboot" in U-Boot menu (or RAM-boot the updated U-Boot first)
fastboot getvar max-download-size   # expect 0x40000000

# 2. Boot postmarketOS in RAM (zero UFS writes)
fastboot boot out/pmos-spacewar-phosh-live.img
```
