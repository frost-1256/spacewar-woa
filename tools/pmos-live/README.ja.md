[English](README.md) | 日本語

# postmarketOS RAM ライブブートイメージ生成（`nothing-spacewar`）

**U-Boot Fastboot**（`fastboot boot`）から完全 RAM 上で起動する **postmarketOS `v26.12`（Phosh GUI）** Android Boot Image v2 を生成します。内蔵 UFS（Android / Windows）には一切書き込みません。

- **既定ユーザー / PIN：** `user` / `147147`（USB ネットワーク `172.16.42.1` で SSH 可）

## Nix（NixOS / Linux）で生成

`x86_64-linux` の NixOS では、`configuration.nix` に以下を 1 行追加しておきます：

```nix
boot.binfmt.emulatedSystems = [ "aarch64-linux" ];
```

ビルド実行：

```bash
cd tools/pmos-live
nix develop --command sudo -E ./build-pmos-live.sh
```

出力：`out/pmos-spacewar-phosh-live.img`（git 管理外）。

環境変数でカスタマイズ可能：
- `PMOS_UI=postmarketos-ui-plasma-mobile`（既定：`postmarketos-ui-phosh`）
- `PMOS_BRANCH=v26.12` / `ALPINE_BRANCH=latest-stable`
- `LIVE_USER=user` / `LIVE_PIN=147147`
- `ZSTD_LEVEL=15`

## 実機での起動

`bootfb` ＋ 1 GiB Fastboot バッファ（`max-download-size = 0x40000000`）対応の `u-boot-spacewar` 上で実行します：

```bash
# 1. U-Boot メニューで「U-Boot Fastboot」を選択（または新 U-Boot を先に RAM 起動）
fastboot getvar max-download-size   # 0x40000000 を確認

# 2. RAM 上で postmarketOS を起動（UFS 無変更）
fastboot boot out/pmos-spacewar-phosh-live.img
```
