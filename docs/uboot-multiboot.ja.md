[English](uboot-multiboot.md) | 日本語

# フル U-Boot 移植による単体マルチブート（実機検証・常駐済み）

**ステータス：実機検証・常駐完了（2026-12-27 — Android LineageOS 24.0 ＋ Windows 11 ARM64 の単体デュアルブート実機確認済み）**

Nothing Phone (1)（`spacewar` / SM7325）にメインライン **Das U-Boot**（`qcom_defconfig` / `mach-snapdragon` ベース）を移植し、`1080×2400` 向け Silica 風 `simplefb`（`0xE1000000`）起動画面＋ボリューム／電源キー操作のマルチブートメニューを実装・実機確認した記録です。

## 起動フローとメニュー構成

電源オン後、2.5 秒のプログレスバー付きカウントダウンでデフォルトの **Android（LineageOS）** を自動起動します。カウントダウン中に音量上／下を押すと 8 項目のブートメニューが開きます：

1. **Android (LineageOS)** — ESP の `/EFI/spacewar/android-boot_<slot>.img`（未配置時は UFS `boot_<slot>` へフォールバック）＋ UFS `vendor_boot_<slot>` ＋ 保存済み ABL 外部 FDT（`bootargs`・DTBO 適用済み DTB・`/memory`）から直接起動
2. **Windows 11 ARM64** — UFS ESP 上の `Mu-Silicium` UEFI（`/EFI/spacewar/Mu-spacewar.bin`、`v36 RELEASE` サイレント起動＋Silicium ACPI BGRT ロゴ）を `booti` でチェーンロード
3. **Android (Recovery)** — `/chosen/bootargs` から `androidboot.force_normal_boot=1` を除去して LineageOS Recovery を起動
4. **USB Serial Console** — CDC-ACM ガジェットコンソール（`PID 0xd00e`、`bDeviceClass = 0x02`、Fastboot の WinUSB `0xd00d` と競合しない構成）。`slot_success`・`andlog`・`android_debug_log` コマンドを搭載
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
  - **Android（LineageOS Linux）— `AGGRE1` QoS 同期外部アボート修正（2026-12-27）**：
    - `ufs_qcom_remove()` で `dev_power_domain_off()`（`0x00177004` の `GCC_UFS_PHY_GDSC` コラプス）や `GCC_UFS_PHY_BCR` パルスを実行すると、Linux 起動 `0.722 s` 時点で `16e0000.interconnect`（`yupik-aggre1_noc`）が `xm_ufs_mem` QoS（`0x016ea008`）を読んだ際に **同期外部アボート（`ESR 0x96000010`）** でパニックしていた（`ufshcd` が GDSC に投票する前に `aggre1_noc` がプローブし、`yupik.c` が `clk_bulk_prepare_enable()` の戻り値を検査せず QoS MMIO へ進むため）。
    - ドアベル完了待ち・リング停止・`IE = 0`・`HCE = 0` までで止め、**BCR パルスや GDSC コラプスを行わず `GCC_UFS_PHY_GDSC` ON（`DM_FLAG_LEAVE_PD_ON`）を維持**し、さらに Android 専用でデバイス remove 前後の GCC GDSC/CBCR 確認ガード（`UFS 0x177004/0x1770cc`、`USB 0x10f004/0x10f080`）を追加したことで完全解消。Linux 側の `ufs-qcom.c` は自身のプローブ時に安全にホスト／PHY リセットを実行する。

### 2. Android QTEE Keymaster `os_version` 一致要件（2026-12-27・重要）
- **`2.31 s` での `vold` / `keystore2` FBE 復号失敗（`7.32 s` に `reboot: Restarting system with command 'recovery'`）の根本原因**：
  - Qualcomm ABL は `boot_<slot>`（または `fastboot boot` RAM イメージ）へジャンプする直前に、Android Boot Image v3 ヘッダのオフセット `0x10`（32-bit `os_version` / `os_patch_level`）を読み取り、**TrustZone Keymaster TA（`KM_CMD_SET_BOOT_PARAMS`）** へ送信してそのブート中ずっと固定する。
  - 従来の `u-boot-spacewar.img` は `os_version = 0x00000000`（`0.0.0` / `2000-00`）のままパックされていたため、TrustZone Keymaster が `/data` のハードウェア鍵（FBE）復号を拒否し、`vold: read_key failed in mount_fstab` → `keystore2` クラッシュ → `cryptfs init_user0 Failed` → `recovery` へ正常再起動していた。
- **修正**：
  - `u-boot-spacewar.img` のパック時に **`--os-version 0x220001AA`**（LineageOS 24.0 `boot.img` と完全一致：Android `17.0.0`・パッチ `2026-10`、`build.sh` の `ANDROID_OS_VERSION` で指定可能）を付与。
  - **安全上の注意**：必ず導入済み Android `boot.img` と**厳密に同じ `os_version`** を指定すること（架空の未来日付を設定すると Keymaster が FBE 鍵ブロブを不可逆アップグレードする恐れがある）。将来の LineageOS アップデートで OS バージョンやセキュリティパッチが上がったら `ANDROID_OS_VERSION` も合わせて再パックする。Windows（`Mu-Silicium`）への悪影響はない。

### 3. メモリマップ・ABL FDT 完全保存・ARM64 ハンドオフ堅牢化
- `cont-splash@` への `PTE_TYPE_FAULT` 割り当てをスキップし、`0xE1000000` フレームバッファを維持。
- `external_fdt` の `/memory` を SMEM 生値より優先採用し、TZ/QSEE 予約領域（`0xb9700000..0xc0000000`）を保護。
- LMB / DM 初期化前の早期フックで ABL 生 `external_fdt` のスナップショットを検証保存し、Android のカーネル（`0xa0080000`）・FDT（`0xae000000`）・結合 initrd（`0xae83c000..0xafffec59`、予約領域 `0xb96ff000` を回避）を低位 DDR へ固定配置したうえで、597,877 バイトの ABL DT レイアウト（`/chosen/bootargs` と initrd 範囲のみ更新）を忠実に復元。
- EL1 での ARM64 起動契約違反（`DAIF=0x2c0` で SError `A` が未マスク）を `DAIFSet #15`＋`ISB` で修正、`qcom-rpmhpd.c` のゼロ長 `stub_desc` 境界外参照を修正、`qcom-hyp-smmu.c` の `S2CR`→バリア→`SMR` 順序と CB 上限検査を追加、`rpmh-rsc.c` のビジー TCS タイムアウト処理を堅牢化。
- USB シリアルコンソールからの任意診断機能：`setenv android_debug_log 1` で `/reserved-memory/ramoops/mem-type` を `0`（`Normal-NC`）化し `initcall_debug ignore_loglevel loglevel=8` を付与、ウォームリセット後の `andlog <bytes>` でカーネルパニックや初期ユーザー空間ログを確実に回収可能。

### 4. USB ガジェット修正（`dwc3-generic.c`, `phy-qcom-snps-femto-v2.c`, `dwc3/gadget.c`）
- フラット DT の `qcom,snps-dwc3` でも BCR リセットを実行し、ABL Fastboot 残留状態をクリア。
- `USB2_PHY_USB_PHY_REFCLK_CTRL` の `(mask, val)` 引数反転を修正し、10 us POR 待ちを追加。
- `g_dnl_bind_fixup()` で機能ごとに USB PID を分離（Fastboot `0xd00d` / ACM `0xd00e` / UMS `0xd00f`）し、`fastboot oem console` のログ溢れを防止。

## 常駐レイアウトと復旧手順

```text
電源 ON -> ABL (アクティブスロット) -> boot_<slot> [u-boot-spacewar.img (~644 KB, os_version=0x220001AA)]
                                        ├─ Android (既定・2.5秒) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                        ├─ Windows 11 ARM64      -> ESP:/EFI/spacewar/Mu-spacewar.bin (Mu-Silicium v36 RELEASE BGRT)
                                        └─ Android (Recovery)    -> ESP:/EFI/spacewar/android-boot_<slot>.img (force_normal_boot 除去)
```

- **導入手順**：
  1. アクティブ側の純正 `boot_<slot>`（96 MiB）を PC へバックアップし、ESP `/EFI/spacewar/android-boot_<slot>.img` にもコピー（3 箇所の SHA-256 一致を確認）。
  2. `u-boot-spacewar.img` の v3 ヘッダ `os_version` がアクティブ側 Android `boot_<slot>` と一致することを確認（LineageOS 24.0 / `2026-10` は `0x220001AA`）。
  3. まず `fastboot boot u-boot-spacewar.img`（RAM 起動）で Android 自動起動・Windows 11・Recovery を確認。
  4. 問題なければ `boot_<slot>` のみ書き込み：`fastboot flash boot_<slot> u-boot-spacewar.img`（`vendor_boot_<slot>`・`dtbo_<slot>`・非アクティブスロットは無変更）。
  5. 書き込み直後にスロットの `Successful` ビット（Bit 54）を立てる（Android を 1 回最後まで起動するか、U-Boot シリアルから `slot_success boot_<slot>` を実行）。
- **純正への復元**：音量下＋電源長押しで Qualcomm ABL Fastboot に入る（または U-Boot の **ABL Fastboot** を選択）→ `fastboot flash boot_<slot> boot_<slot>_orig.img` で即復元可能。
- **Android / KernelSU 更新時**：ESP 上の `/EFI/spacewar/android-boot_<slot>.img` を差し替え（OS バージョンやセキュリティパッチが変わった場合は新しい `ANDROID_OS_VERSION` で `u-boot-spacewar.img` も再パック）。LineageOS OTA で反対スロットへ切り替わった場合もそのまま純正起動するため安全です。

## A/B `slot-successful` ビットの注意点と `slot_success` コマンド

- `fastboot flash boot_<slot>` や `fastboot set_active <slot>` を実行すると、Qualcomm ABL は `boot_<slot>` の GPT パーティション属性（エントリオフセット `0x36`、Bit 48–55）を以下のように初期化します：
  - **Bit 48–49（Priority）**: `3`
  - **Bit 50（Active）**: `1`
  - **Bit 51–53（Tries Remaining）**: `7`
  - **Bit 54（Successful）**: `0`
  - **Bit 55（Unbootable）**: `0`
- Bit 54（`Successful`）が `0` の間は起動ごとに `Tries Remaining` が減算され、Windows のみ 7 回起動（または起動失敗）すると **Bit 55（`Unbootable = 1`）** が立って ABL Fastboot ループ（または反対スロットへのフォールバック）に入ります。
- **検証済みの対処法**：
  1. **U-Boot 内蔵の `slot_success` コマンド（UFS LUN 4 で実機確認済み、2026-12-27）**：Nothing Phone (1) の実 UFS LUN 4 GPT 構成（4096 バイトブロック・96 エントリ、`boot_b` は `scsi 4:35`）に対応し、Bit 54（`Successful = 1`）セット＆Bit 55（`Unbootable = 0`）クリアとプライマリ／バックアップ GPT CRC32 再計算を実行：
     ```text
     => slot_success check
     => slot_success boot_b
     ```
  2. **対象スロットで一度だけ Android を通常起動**し、`bootctrl` HAL / `update_verifier` に Bit 54 = `1` を立てさせる（ループ済みなら先に `fastboot set_active <slot>` で復旧）。
  3. **root 済み Android やリカバリから `sgdisk` で直接 Bit 54 を立てる**（プライマリ／バックアップ GPT の CRC32 も自動再計算される）：
     ```bash
     ls -l /dev/block/by-name/boot_b           # 対象 UFS LUN を確認（SM7325 では多くが /dev/block/sde）
     sgdisk --print /dev/block/sde             # boot_b のパーティション番号 N を確認
     sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
     ```
