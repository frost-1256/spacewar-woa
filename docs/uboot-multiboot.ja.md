[English](uboot-multiboot.md) | 日本語

# フル U-Boot 移植による単体マルチブート計画（PLANNED）

**ステータス：PLANNED（未着手・2026-12-26 計画メモ）**

Nothing Phone (1)（`spacewar` / SM7325）にメインライン **Das U-Boot**（`qcom_defconfig` / `mach-snapdragon` ベース）を移植し、PC を繋がずにスマホ単体の `simplefb`（`0xE1000000`）＋ボリュームキー選択メニューから以下を直接起動できるようにする計画：

1. **Windows 11 ARM64**（`Mu-Silicium` `main` UEFI ペイロードを `booti` でチェーンロード）
2. **Android（LineageOS）**（`boot` + `vendor_boot` + `dtbo` + ABL 由来 `bootargs`/FDT を引き継ぎ、`abootimg` / `bootm` で直接起動）
3. **Linux（postmarketOS / mainline）**（任意でトリプルブート）

## 段階的な検証ステップ（安全原則：まず `fastboot boot` RAM 起動のみ）

### Step 0: Root 済み Android からの一次情報採取
- `cat /proc/cmdline`（ABL が注入した全 `androidboot.*` 引数）
- `/sys/firmware/fdt`（ABL パッチ済み FDT：`memory`、`reserved-memory`、`chosen`、`simple-framebuffer` 等）
- `boot_a` / `vendor_boot_a` / `dtbo_a` のヘッダ仕様（Boot Image Header v3/v4、ramdisk オフセット、ロードアドレス）
- `gpio-keys`（Volume Up / Down / Power）および UFS（`1d84000.ufshc`）の DTS ノード

### Step 1: U-Boot 単体 RAM 起動（`fastboot boot u-boot-spacewar.img`）
- メインライン U-Boot（`qcom_defconfig` ＋ SM7325/SC7280 DTB）をビルドし、`u-boot-nodtb.bin` + DTB を Android boot image 化して **`fastboot boot`（RAM 起動・未フラッシュ）** で試験する。
- 確認目標：`simplefb` 画面出力・メニュー表示、ボリュームキー入力、UFS パーティション読み取り（ESP `FAT32` / `boot` / `vendor_boot`）、USB Gadget コンソール。

### Step 2: U-Boot → `Mu-Silicium`（Windows 11）直接チェーンロード
- ESP から `Mu-spacewar.img` のカーネルペイロードを読み込み、`booti` で起動する。
- 注意点：Mu-Silicium が前提とする ABL 直後の状態（MMU OFF、キャッシュ flush、UFS クリーン停止、`0xE1000000` FB 維持）と U-Boot の `cleanup_before_linux()` の整合を確認する。

### Step 3: U-Boot → Android（LineageOS）直接起動
- Step 0 で採取した `cmdline` および ABL から U-Boot へ渡された動的 `chosen/bootargs` を引き継ぎ、U-Boot の `abootimg`（Header v3/v4：`boot` + `vendor_boot` ramdisk 結合＋`dtbo` 適用）で Android カーネルを直接起動する。

### Step 4: 常駐化の検討（RAM 起動で完全安定後のみ）
- `fastboot boot` だけで Windows・Android 双方の起動が 100% 安定するまで `fastboot flash` は行わない。
- 常駐構成に進む場合も、Recovery / fastboot への復帰経路と元 `boot` パーティションの完全バックアップを前提とする。
