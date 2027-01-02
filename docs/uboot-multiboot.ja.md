[English](uboot-multiboot.md) | 日本語

# Das U-Boot による単体マルチブート（実機検証・常駐済み）

**ステータス：実機検証・常駐完了（2027-01-02）** — Nothing Phone (1)（`spacewar` / SM7325）の `boot_<slot>` にメインライン **Das U-Boot**（`qcom_defconfig` / `mach-snapdragon`）を常駐させ、PC なしで **Android（LineageOS 24.0）** と **Windows 11 ARM64（22H2 ＆ 26H2）** の単体デュアルブートを確認済みです。

## 起動フローとメニュー

電源オンで `1080×2400` Silica 風 `simplefb`（`0xE1000000`）起動画面と 2.5 秒カウントダウンを表示し、既定で **Android（LineageOS）** を自動起動します。カウントダウン中に音量上／下で 8 項目メニューが開きます：

1. **Android (LineageOS)** — ESP `/EFI/spacewar/android-boot_<slot>.img`（フォールバック：UFS `boot_<slot>`）＋ UFS `vendor_boot_<slot>` ＋ 保存済み ABL FDT
2. **Windows 11 ARM64** — ESP `/EFI/spacewar/Mu-spacewar.bin`（`Mu-Silicium v38 RELEASE`・`a8ca635`：**26H2 `10.0.26100.10248`＋22H2 両対応 KEP**＆`UfsGuardDxe` `fPowerOnWPEn=1` 付サイレント BGRT UEFI）を `booti` 起動
3. **Android (Recovery)** — `androidboot.force_normal_boot=1` を除いて LineageOS Recovery を起動
4. **USB Serial Console** — CDC-ACM シェル（`PID 0xd00e`、`slot_success` / `andlog` / `android_debug_log` 搭載）
5. **U-Boot Fastboot** — `PID 0xd00d`、`oem run`/`oem console`、512 MiB USB ライブブート対応（postmarketOS 等）
6. **ABL Fastboot** — PMK8350 SDAM_2（`0x7148`）へ `mode-bootloader`（`0x02 << 1`）を書き込んで Qualcomm ABL Fastboot へ復帰
7. **Restart** / 8. **Power off**

## 導入・更新・復旧

```text
電源 ON -> ABL (アクティブスロット) -> boot_<slot> [u-boot-spacewar.img (~644 KB, os_version=0x220001AA)]
                                        ├─ Android (既定・2.5 秒) -> ESP:/EFI/spacewar/android-boot_<slot>.img + UFS vendor_boot_<slot>
                                        ├─ Windows 11 ARM64       -> ESP:/EFI/spacewar/Mu-spacewar.bin
                                        └─ Android (Recovery)     -> ESP:/EFI/spacewar/android-boot_<slot>.img (force_normal_boot 除去)
```

- **導入手順：**
  1. アクティブ側純正 `boot_<slot>`（96 MiB）を PC へ退避し、ESP `/EFI/spacewar/android-boot_<slot>.img` にもコピー（SHA-256 一致を確認）。
  2. `u-boot-spacewar.img` の v3 ヘッダ `os_version` がアクティブ側 `boot_<slot>` と一致することを確認（LineageOS 24.0 / `2026-10` は `0x220001AA`）。
  3. まず `fastboot boot u-boot-spacewar.img`（RAM 起動）で Android・Windows 11・Recovery を確認。
  4. `boot_<slot>` のみ書き込み：`fastboot flash boot_<slot> u-boot-spacewar.img`。
  5. 書き込み直後にスロットの `Successful` ビット（Bit 54）を立てる（下記参照）。
- **純正への復元：** Qualcomm ABL Fastboot（音量下＋電源、またはメニュー **ABL Fastboot**）→ `fastboot flash boot_<slot> boot_<slot>_orig.img`。
- **Android / KernelSU 更新時：** ESP の `/EFI/spacewar/android-boot_<slot>.img` を差し替え。OS バージョンやセキュリティパッチが変わった場合は、同じ値の `ANDROID_OS_VERSION` で `u-boot-spacewar.img` を再パック（必ず厳密一致・未来日付は不可）。

## A/B `slot-successful` 保護（`slot_success`）

`fastboot flash boot_<slot>` / `set_active` 後は GPT 属性（オフセット `0x36`、Bit 48–55）が `Priority=3, Active=1, Tries=7, Successful=0, Unbootable=0` に初期化されます。Bit 54（`Successful=1`）が立たないまま Windows のみ 7 回起動すると `Tries` が尽きて Bit 55（`Unbootable=1`）になり起動不可へ落ちます。

書き込み後、以下のいずれか 1 つを実行してください：
1. **U-Boot `slot_success`（UFS LUN 4 実機確認済み：4096 B ブロック・96 エントリ、`boot_b = scsi 4:35`；Windows UEFI `UfsGuardDxe` の `fPowerOnWPEn=1` 適用前に実行されるため正常動作）** — Bit 54 セット・Bit 55 クリア＋プライマリ／バックアップ GPT CRC32 更新：
   ```text
   => slot_success check
   => slot_success boot_b
   ```
2. **Android を 1 回起動する** — Android の `bootctrl` HAL が自動で Bit 54 をセット。
3. **root 済み Android / リカバリから `sgdisk`：**
   ```bash
   ls -l /dev/block/by-name/boot_b           # 通常 /dev/block/sde
   sgdisk --print /dev/block/sde             # パーティション番号 N を確認
   sgdisk --attributes=N:set:54 --attributes=N:clear:55 /dev/block/sde
   ```

## 主な技術的修正まとめ

| 領域 | 解決した原因 | 修正内容 |
|---|---|---|
| **UFS ウォームアタッチ（`Mu-Silicium`）** | `UFSDxe.efi`（`skip_init=1`）は ABL の HS-Gear4 / 300 MHz・`HCE=1`・`GCC_UFS_PHY_GDSC` ON を前提とし、通常 U-Boot 初期化は Gear3/150 MHz 降格＆GDSC 断を起こした | `HCE&1 && (HCS&0xf)==0xf` でウォームアタッチ、`vcc`/`vccq` 再有効化＋WLUN `0xD0` へ SCSI `START STOP UNIT` (ACTIVE)。Windows 遷移時は `HCE=1`・`DM_FLAG_LEAVE_PD_ON`・ABL リング復元＋自前 SMMU SMR/CB 解放 |
| **Android `AGGRE1` QoS アボート（`0.722 s`）** | `ufs_qcom_remove()` の `GCC_UFS_PHY_GDSC`（`0x177004`）断により、`ufshcd` より先に起動する `16e0000.interconnect`（`yupik-aggre1_noc`）が `xm_ufs_mem` QoS（`0x016ea008`）読込みで同期外部アボート `ESR 0x96000010` | BCR パルスと `dev_power_domain_off()` を廃止し DMA／リング停止（`IE=0`, `HCE=0`）のみ実施。`GCC_UFS_PHY_GDSC` ON 維持＋Android 専用 remove 前後 GCC ガード（`UFS 0x177004/0x1770cc`, `USB 0x10f004/0x10f080`） |
| **Android Keymaster FBE 失敗（`2.31 s`）** | ABL は `boot.img` ヘッダ `os_version`（`0x10`）を TrustZone Keymaster（`KM_CMD_SET_BOOT_PARAMS`）へ固定送信する。U-Boot が `0x00000000` だったため `/data` FBE 鍵復号が拒否され（`vold: read_key failed` → `keystore2` 落下）、`7.32 s` に `reboot recovery` | `u-boot-spacewar.img` に LineageOS 24.0 と完全一致する `--os-version 0x220001AA`（`17.0.0` / パッチ `2026-10`、`build.sh` の `ANDROID_OS_VERSION`）を付与。Windows には無影響 |
| **メモリマップ・FDT・EL1 ハンドオフ** | 高位 DDR 配置が予約領域 `0xb96ff000` と衝突、EL1 遷移で SError 未マスク（`DAIF=0x2c0`）、`qcom-rpmhpd` のゼロ長 `stub_desc` 境界外参照 | LMB 前に ABL FDT を検証退避し、`0xa0080000`（カーネル）・`0xae000000`（597,877 B 完全再現 ABL FDT）・`0xae83c000..0xafffec59`（initrd）へ固定。`DAIFSet #15`＋`ISB`、`qcom-rpmhpd`/`qcom-hyp-smmu`（`S2CR`→`SMR`）/`rpmh-rsc` 堅牢化、`cont-splash@` 保護 |
| **USB ガジェット＆診断** | ABL USB 残留状態、`REFCLK_SEL` 引数反転、Fastboot/ACM の PID 競合、WB キャッシュ `ramoops` のウォッチドッグ消失 | `qcom,snps-dwc3` BCR リセット、`REFCLK_SEL` 修正＋10 us POR 待ち、PID 分離（`0xd00d`/`0xd00e`/`0xd00f`）、任意 `android_debug_log=1`（`ramoops` Normal-NC `mem-type=0`＋`initcall_debug`）＆`andlog <bytes>` |
