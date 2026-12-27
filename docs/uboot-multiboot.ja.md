[English](uboot-multiboot.md) | 日本語

# フル U-Boot 移植による単体マルチブート（実機検証・常駐済み）

**ステータス：実機検証・常駐完了（2026-12-26 — `boot_<slot>` にフラッシュし、PC なしでスタンドアロン起動確認済み）**

Nothing Phone (1)（`spacewar` / SM7325）にメインライン **Das U-Boot**（`qcom_defconfig` / `mach-snapdragon` ベース）を移植し、`1080×2400` 向け Silica 風 `simplefb`（`0xE1000000`）起動画面＋ボリューム／電源キー操作のマルチブートメニューを実装・実機確認した記録です。

## 起動フローとメニュー構成

電源オン後、2.5 秒のプログレスバー付きカウントダウンでデフォルトの **Android（LineageOS）** を自動起動します。カウントダウン中に音量上／下を押すと 8 項目のブートメニューが開きます：

1. **Android (LineageOS)** — ESP の `/EFI/spacewar/android-boot_<slot>.img`（未配置時は UFS `boot_<slot>` へフォールバック）＋ UFS `vendor_boot_<slot>` ＋ 保存済み ABL 外部 FDT（`bootargs`・DTBO 適用済み DTB・`/memory`）から直接起動
2. **Windows 11 ARM64** — UFS ESP 上の `Mu-Silicium` UEFI（`/EFI/spacewar/Mu-spacewar.bin`）を `booti` でチェーンロード
3. **Android (Recovery)** — `/chosen/bootargs` から `androidboot.force_normal_boot=1` を除去して LineageOS Recovery を起動
4. **USB Serial Console** — CDC-ACM ガジェットコンソール（`PID 0xd00e`、`bDeviceClass = 0x02`、Fastboot の WinUSB `0xd00d` と競合しない構成）
5. **U-Boot Fastboot** — `PID 0xd00d`、`fastboot oem run` / `fastboot oem console`、さらに postmarketOS 等の USB ライブブート用 512 MiB `fastboot_bootcmd` バッファ対応
6. **ABL Fastboot** — PMK8350 SDAM_2（`0x7148`）へ `mode-bootloader`（`0x02 << 1`）を書き込んでリセットし、Qualcomm ABL Fastboot へ直接復帰
7. **Restart**
8. **Power off**

## 主な技術的知見と修正点

### 1. UFS ウォームアタッチと OS 別ハンドオフ（`ufs-uclass.c`, `ufs-qcom.c`）
- **通常 U-Boot UFS 初期化で `Mu-Silicium`（`UFSDxe.efi`）がクラッシュした根本原因**：
  - `UFSDxe.efi` は実機で `skip_init = 1` となり、コントローラ初期化・クロック設定・QMP PHY 初期化・リンク起動をすべてスキップし、ABL が立ち上げた **HS-Gear4 / 300 MHz・`HCE = 1`・`GCC_UFS_PHY_GDSC` ON** の状態を前提として直接動作する。
  - U-Boot の通常（コールド）UFS 初期化は `GCC_UFS_PHY_UNIPRO_CORE_CLK` を 150 MHz へ、QMP PHY を HS-Gear3 へ落とし `REG_UFS_CFG2` CGC を有効化してしまう。さらに `DM_FLAG_LEAVE_PD_ON` が無いと `OS_PREPARE` 時に `device-remove.c` が `GCC_UFS_PHY_GDSC` を落としてしまい、`UFSDxe.efi` が最初の `HCS`（`0x01d84030`）リードで同期例外を起こす。
- **ウォームアタッチ実装**：
  - `HCE & 1` かつ `(HCS & 0x0f) == 0x0f` のとき、クロック・QMP PHY・`REG_UFS_CFG2`・TLMM GPIO 175・BCR リセットに触れず ABL の HS-Gear4 / 300 MHz リンクへそのままウォームアタッチする。
  - ABL は終了時に UFS デバイスを Sleep へ落とし `vcc-supply`（`vreg_l7b_2p96`）を切るため（`UFSDxe.efi` も `skip_init = 1` 直前に `ufs_bsp_volt_set(0, ON)` を実行）、RPMh レギュレータで `vcc-supply` / `vccq-supply` を再有効化した上で UFS Device WLUN（`0xD0`）へ SCSI `START STOP UNIT`（`CDB 1B 00 00 00 10 00`, Power Condition = `1` ACTIVE）を送信して全 LUN を起こす（併せてゼロ長 DMA キャッシュ操作の NULL 例外防止とタイムアウト時の `UTRLCLR` クリアを追加）。
- **OS 別 `OS_PREPARE` ハンドオフ（`ufs_cold_handoff`）**：
  - **Windows 11（`Mu-Silicium`）**：ABL 元の `UTRLBA/U`・`UTMRLBA/U`・`UTRLRSR`・`UTMRLRSR` を復元し、`IE = 0`・`HCE = 1`・`GCC_UFS_PHY_GDSC` ON（`DM_FLAG_LEAVE_PD_ON`）を維持、U-Boot が新規確保した SMMU SMR/CB を復元。
  - **Android（LineageOS Linux）**：UFS をクリーン停止（`IE = 0`・リング停止・`HCE = 0`・20 us `GCC_UFS_PHY_BCR` リセット・`dev_power_domain_off()` による GDSC オフ）し、SMMU は上流通り Linux 任せの no-op を維持。

### 2. メモリマップ・FDT 保存（`arch/arm/mach-snapdragon/board.c`, `mem_map.c`）
- `cont-splash@` への `PTE_TYPE_FAULT` 割り当てをスキップし、`0xE1000000` フレームバッファを維持。
- `external_fdt` の `/memory` を SMEM 生値より優先採用し、Android 起動時に TZ/QSEE 予約領域（`0xb9700000..0xc0000000`）が上書きされないように修正。
- `qcom_late_init()` で ABL 外部 FDT 一式（`vendor_boot` DTB + `dtbo` オーバーレイ + `/chosen/bootargs`）を LMB 領域へ退避。

### 3. USB ガジェット修正（`dwc3-generic.c`, `phy-qcom-snps-femto-v2.c`, `dwc3/gadget.c`）
- フラット DT の `qcom,snps-dwc3` でも BCR リセットを実行し、ABL Fastboot 残留状態をクリア。
- `USB2_PHY_USB_PHY_REFCLK_CTRL` の `(mask, val)` 引数反転を修正し、10 us POR 待ちを追加。
- `g_dnl_bind_fixup()` で機能ごとに USB PID を分離（Fastboot `0xd00d` / ACM `0xd00e` / UMS `0xd00f`）し、`fastboot oem console` のログ溢れを防止。

## 常駐レイアウトと復旧手順

```text
電源 ON -> ABL (アクティブスロット) -> boot_<slot> [u-boot-spacewar.img (640 KB)]
                                        ├─ Android (既定・2.5秒) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                        ├─ Windows 11 ARM64      -> ESP:/EFI/spacewar/Mu-spacewar.bin
                                        └─ Android (Recovery)    -> ESP:/EFI/spacewar/android-boot_<slot>.img (force_normal_boot 除去)
```

- **導入手順**：
  1. アクティブ側の純正 `boot_<slot>`（96 MiB）を PC へバックアップし、ESP `/EFI/spacewar/android-boot_<slot>.img` にもコピー（3 箇所の SHA-256 一致を確認）。
  2. まず `fastboot boot u-boot-spacewar.img`（RAM 起動）で Android 自動起動・Windows 11・Recovery を確認。
  3. 問題なければ `boot_<slot>` のみ書き込み：`fastboot flash boot_<slot> u-boot-spacewar.img`（`vendor_boot_<slot>`・`dtbo_<slot>`・非アクティブスロットは無変更）。
- **純正への復元**：音量下＋電源長押しで Qualcomm ABL Fastboot に入る（または U-Boot の **ABL Fastboot** を選択）→ `fastboot flash boot_<slot> boot_<slot>_orig.img` で即復元可能。
- **Android / KernelSU 更新時**：ESP 上の `/EFI/spacewar/android-boot_<slot>.img` を差し替えるだけで反映されます。LineageOS OTA で反対スロットへ切り替わった場合もそのまま純正起動するため安全です。

## A/B `slot-successful` ビットの注意点（重要）

- `fastboot flash boot_<slot>` や `fastboot set_active <slot>` を実行すると、Qualcomm ABL は `boot_<slot>` の GPT パーティション属性（エントリオフセット `0x36`、Bit 48–55）を以下のように初期化します：
  - **Bit 48–49（Priority）**: `3`
  - **Bit 50（Active）**: `1`
  - **Bit 51–53（Tries Remaining）**: `7`
  - **Bit 54（Successful）**: `0`
  - **Bit 55（Unbootable）**: `0`
- Bit 54（`Successful`）が `0` の間は起動ごとに `Tries Remaining` が減算され、Windows のみ 7 回起動（または起動失敗）すると **Bit 55（`Unbootable = 1`）** が立って ABL Fastboot ループ（または反対スロットへのフォールバック）に入ります。
- **現状の対処法**：
  1. **対象スロットで一度だけ Android を通常起動**し、`bootctrl` HAL / `update_verifier` に Bit 54 = `1` を立てさせる（ループ済みなら先に `fastboot set_active <slot>` で復旧）。
  2. **root 済み Android やリカバリから `sgdisk` で直接 Bit 54 を立てる**（プライマリ／バックアップ GPT の CRC32 も自動再計算される）：
     ```bash
     ls -l /dev/block/by-name/boot_b           # 対象 UFS LUN を確認（SM7325 では多くが /dev/block/sde）
     sgdisk --print /dev/block/sde             # boot_b のパーティション番号 N を確認
     sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
     ```
     *（`dd` 等でオフセット `0x36` を直接編集する場合は、`0x40` を OR・`0x80` をクリアしたうえでパーティション配列とプライマリ／バックアップ両 GPT ヘッダの CRC32 を再計算しないと ABL に GPT 破損扱いされる。）*
- **今後の改善予定（`u-boot-spacewar`）**：U-Boot 側（または Windows 側ツール）から GPT 属性の Bit 54（`Successful`）セット＆Bit 55 クリア（プライマリ／バックアップ CRC32 再計算込み）を自動実行できるようにし、Android を起動しなくても `slot-retry-count` 切れが起きないようにする。
