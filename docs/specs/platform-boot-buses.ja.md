[English](platform-boot-buses.md) | 日本語

# プラットフォームブート・バス・ファームウェア RE・Windows 固有仕様

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325` / Kodiak、Nothing OS 3.2 ファーム＋Windows 11 ARM64 22H2）。

純正ブートチェーン（`abl.img` / `xbl.img` / `xbl_config.img`）、単体 **Das U-Boot** マルチブート、`Mu-Silicium` UEFI / `Silicium-ACPI` DSDT `v36`、`qcpep7325.sys` / RPMh / RSC TCS / cmd-db / `qcabd.sys` / `qcppx7280.sys`、`qcglink7325.sys` / `qcspmi7325.sys`、`qcpil.sys` / `qcsubsys7325.sys`、`qci2c7325.sys`、UFS ストレージ（`storufs.sys`）、および Windows 固有の回避策を網羅した詳細仕様書です。

---

## 1. 純正ブートチェーンと単体 Das U-Boot マルチブート

### 1.1 純正 `abl.img` / `xbl.img` / `xbl_config.img`（**STATIC / PROVEN**）

| イメージ | サイズ (B) | ビルド / 重要事実 |
|---|---:|---|
| **`abl.img`** | `274,432` (`0x43000`) | 32-bit ELF `ET_EXEC` コンテナ（entry `0x9FA00000`, `ABOOT FV` `0x200000`）。LZMA 圧縮 AArch64 `LinuxLoader.efi`（`495,616` B）のみ内蔵。**ACPI テーブル・生成コードともに 0 件。** |
| **`xbl.img`** | `3,690,496` (`0x385000`) | ELF64 AArch64 (`BOOT.MXF.1.0-01002-LAHAINA-2`, `KodiakLAA`)。`0x9FC00000` に FFSv2 FV（offset `0x92000`, len `0x272000`：`Sec` TE, `uefiplat.cfg`, gzip **FV-A** 52 PE32, gzip **FV-B** 43 PE32）＋ `0x8072F000` に生 `XBLRamDump.dll`。**OS 向け ACPI テーブル 0 件**（`EnableACPIFallback = 0x0`）。`DALSys.efi` 内に `HALIOMMU` 用の内部 IORT テンプレート（3,949 B, 23 ノード）。 |
| **`xbl_config.img`** | `229,376` (`0x38000`) | `CFGL` コンテナ：`/pmic_settings.bin`（PSI2 8 B レジスタ書込ストリーム、`94,172` B）と LPDDR5 DCB 学習データ 4 本（`/6018_{8,7}_0100_{0,1}_dcb.bin`）。 |

- **ACPI テーブルの供給元：** カスタム **`Mu-Silicium`** UEFI（`AcpiTableDxe`＋`AcpiPlatformDxe`＋`Silicium-ACPI` `DSDT.aml`, `SSDT.aml`, `APIC`, `CSRT`, `DBG2`, `FACP`, `GTDT`, `IORT`, `PPTT`, `SPCR`）。
- **XBL 表示用 LDO 初期化（`XBLRamDump.dll`, STATIC）：** **`PM8350C LDO8` (1.8 V)** → **`PM7325 LDO6` (1.2 V)** → **`PM8350C LDO10` (0.88 V)**（ログ誤記 "LDO5"）→ **`PM8350C LDO12` (1.8 V)** → **`PM8350C LDO13` (3.0 V)** の順。
- **タッチ 2.8 V（`PM8350C LDO3_C`）：** `xbl.img` / `xbl_config.img` / `pmic_settings.bin` のいずれにも参照 **0 件**（`0x4240/41/45/46` は 0 回；対照群 `LDO8_C` はページ全体が初期化される）。Windows 以前の給電は PMIC OTP/PBS または AOP 既定値（**STATIC**）。
- **主要 `uefiplat.cfg` メモリ領域：** `PIL Reserved` `0x85800000–0x9C700000`、`ABOOT FV` `0x9FA00000–0x9FBFFFFF`、`UEFI FV` `0x9FC00000–0x9FE71FFF`、`HYP RESERVED` `0xB0000000–0xC0000000`、`TZApps Reserved` `0xC1800000–0xC50FFFFF`（TGCM なし）。
- **純正 DTBO（`dtbo.img`, `25,165,824` B）：** 69 エントリ；Spacewar タッチオーバーレイは **entry 53**（`0x8E9615`, `0x2F245` B、`focaltech,ic-type = 0x3658D488` / `_FT3658U`）。

### 1.2 単体 Das U-Boot マルチブート（`boot_<slot>`, **PROVEN**）

- `u-boot-spacewar.img`（~644 KiB）を `boot_<slot>` へ書き込み、2.5 秒カウントダウン後に **Android (LineageOS 24.0)** を既定起動（`simplefb` `0xE1000000`, `1080×2400`）。
- **8 項目メニュー：** Android（ESP `/EFI/spacewar/android-boot_<slot>.img`）、Windows 11（`/EFI/spacewar/Mu-spacewar.bin`）、Recovery、USB Serial Console（PID `0xd00e`, `slot_success` / `andlog`）、U-Boot Fastboot（PID `0xd00d`）、ABL Fastboot（PMK8350 `SDAM_2` **`0x7148`** へ `0x02 << 1` 書込リセット）、再起動、電源断。
- **Keymaster FBE 必須条件：** v3 ヘッダ `os_version`（offset `0x10`）を稼働中 Android `boot.img` と完全一致（LineageOS 24.0 / `17.0.0` / `2026-10` は **`0x220001AA`**）。不一致だと TrustZone Keymaster が `/data` 復号を拒否。
- **A/B `slot_success`：** UFS LUN 4（`4096 B` ブロック、96 エントリ、`boot_b = scsi 4:35`）。GPT 属性 Bit 54 (`Successful=1`) セット・Bit 55 (`Unbootable=0`) クリア・正副 CRC32 再計算（Windows 連続 7 回起動による起動不能化を防止）。
- **UFS ウォームアタッチ＆ `AGGRE1` QoS 修正：** `HCE&1 && (HCS&0xF)==0xF` ならウォームアタッチ。引渡時に **`GCC_UFS_PHY_GDSC` (`0x177004`)** を ON 維持（`DM_FLAG_LEAVE_PD_ON`）し、`16e0000.interconnect` の `xm_ufs_mem` QoS (`0x016EA008`) 読出アボート（`ESR 0x96000010`）を回避。Android 配置：kernel `0xA0080000`、ABL FDT `0xAE000000`（`597,877` B）、initrd `0xAE83C000..0xAFFFEC59`、`DAIFSet #15`＋`ISB`。

---

## 2. `qcpep7325.sys` / `qcabd.sys` / `qcppx7280.sys` / RPMh・RSC 構造（**STATIC / PROVEN**）

### 2.1 `qcpep7325.sys`（`ACPI\QCOM0A17` / `PNP0D80`, ベース `0x140000000`）

- **DPM / PPM のみ登録（ACPI は NULL）：** `PoFxRegisterPluginEx`（`0x25D480..0x25D558`）で `AcceptDeviceNotification = 0x765F0`（41 項目表 `0x1BE9E0`）、`AcceptProcessorNotification = 0x89060` (`0x1BECA0`)、**`AcceptAcpiNotification = NULL`**。
- **固定 12 名 `Resources` テーブル（`0x203C8`）：** `Device Parameters\Resources\ResourceList`（`0x24D8E0`）から `NSTC`, `DSGP`, `SRDL`, `CSRL`, `GBDL`, `UDDN`, `CCGP`, `VRDL`, `MTPS`, `DMPP` 等のみ受理。`"TSC1"` のような独自名は黙って無視される。汎用ホストは **`DMPP`**。
- **D-state 実行器（`0x0C1828`）：** `comp->+0x18 == DVAL`（初期値 `0xFFF`）なら何もしない。パケット経路は `run_exit = 0`。アクション振分 `0x0B3368`（タグ `5` = `PMICVREGVOTE` → `0x0AD1E8`）。
- **PPP シャドウ / 重複抑止表（`G = 0x140204978`, `VoteForPppResource` `0x1582D0`）：** `[drv_id < 0x11][set < 2][res_id < 0x16E]` の 3 段表。同一投票または再集約値が直前送信値と一致すると **MMIO 送信を完全に抑止**。既定 `cmd+0x58 = 2` (`PPP_DRV_HLOS`)。初期化は `ReinitializePppFramework` (`0x157810`, D0Entry `0x04D140`) のみ。
- **WPP：** 71 モジュール；セッション GUID **`{2C89C855-6301-41F9-BF56-63416DFE9CA9}`**（`LogFileMode=0x400` はメモリ保持のみのためファイル出力には `FlushTimer=1`＋ファイルモードが必要）。主要 RPMh GUID：`G1 {4e3aeace-0120-3f12-a3b8-b0f231c22453}` (`0x1B67F0`)、`G2 {b844d345-3584-316e-f5dd-a946e820b3eb}` (`0x1B6810`)。

### 2.2 `apps_rsc` DRV2 ＆ AOP `cmd-db`（**STATIC**, `qcpep7325.sys` より）

`.data` テーブル `0x1401C0AE8 → 0x1401D1030` にハードコード（`0x1526B0` で `RW|NOCACHE` マップ）：
- **RSC DRV2 ベース：** **`0x18220000`**、len `0x20000`（`apps_rsc` @ `0x18200000`）。**8 TCS × 16 スロット**、TCS ストライド **`0x2A0`**、スロット **`0x14`**。Active は **TCS 0・1**（空き高位優先）、sleep/wake は **TCS 2–7**。
- **GIC 分配器マップ（`0x152578`）：** `0x17A00000`、len `0x170000`（**`INTID 37`** = SPI 5 完了割り込み制御）。
- **AOP `cmd-db`（`0x156750`）：** `0x0C300000` (len `0x100000`) 経由で `base = *(u32*)0x0C3F000C`, `size = *(u32*)0x0C3F0010` を読む。マジック **`0x0C0330DB`**、ver `1`。エントリ `0x18` B：`{u64 name_le, u32 prio[2], u32 addr, u16 len, u16 off}`（例 `"ldoc3"`, `"ldoc8"`）。

| オフセット (`0x18220000` 基点) | レジスタ | `qcpep` での用途 |
|---|---|---|
| `0xD00` / `0xD04` / `0xD08` | `IRQ_ENABLE` / `STATUS` / `CLEAR` | 下位 4 bit；`1<<T` 書込クリア |
| `0xD10 + T*0x2A0` | `CMD_WAIT_FOR_CMPL` | 完了待機マスク |
| `0xD14 + T*0x2A0` | `CONTROL` | bit 16 `AMC_EN`, bit 24 `TRIGGER` |
| `0xD18 + T*0x2A0` | `STATUS` | bit 0 = アイドル |
| `0xD1C + T*0x2A0` | `CMD_ENABLE` | 有効スロットビットマスク |
| `0xD30 + T*0x2A0 + i*0x14` | `CMD_MSGID` | `0x10008 \| (resp_req << 8)` |
| `0xD34` / `0xD38` / `0xD40` | `CMD_ADDR` / `DATA` / `RESP_DATA` | LDO 投票：`X+4` enable (`0/1`), `X+0` **mV** (`µV/1000`), `X+8` mode |

- **ウォッチドッグ：** `19.2 MHz` で **`10 s`**（`0xB71B000` ticks）。
- **ウェッジ仮説結論（`report_ppp_wedge.md`）：** `0x155108` の早期リタイア説は **EXCLUDED / 否定済み**（`KeWaitForSingleObject` 待機であり、マークを孤立化させない）。完了割り込み喪失による条件付きストールは **OPEN**。

### 2.3 `qcabd.sys`（`ACPI\QCOM0427`）＆ `qcppx7280.sys`（`ACPI\QCOM0A96`）

- **`qcabd.sys`：** SPB→IOCTL シム（`\Device\RESOURCE_HUB`, `IOCTL_SPB_EXECUTE_SEQUENCE` `0x41808`, 10 スロット登録表 `0x06480`, GUID `{2b0fde10-ded1-40c1-af2e-031836a066a8}`）。登録 `0xC3502FA4` / 解除 `0xC3502FA8`。`qcpep` は slave **`1`** (`PEP0.GEPT=1`, read `0x9C414000` / write `0x9C414004`) で 21 B AML `DBUF` を受信。`SurpriseRemoval` は **`0x14E`** (`SOC_CRITICAL_DEVICE_REMOVED`)。
  - *潜在バグ：* `FILE_OBJECT` 参照リーク、解除走査 (`0x28B0`) がイベント種別判定前に bound スロットをスキップ。
- **`qcppx7280.sys`：** ACPI 専用ブート開始 PEP（`PoFxRegisterPlugin`, `AcceptAcpiNotification=0x54D0`, GUID `{11BB6DA3-32F8-443D-886F-2811CD201BB7}`）。受理対象は `\_SB`, `\_SB.PCI1`, `\_SB.PCI1.RP1`, `\_SB.P1RR`, `\_SB.R1RR` の 5 つのみ。`\_SB.TSC1` は拒否し `PoFxRegisterDevice` も呼ばない。

---

## 3. `qcglink` / `qcspmi` / `qcpil` / `qcsubsys` / `qci2c`

### 3.1 `qcglink7325.sys`（`ACPI\QCOM0A84`）＆ `qcspmi7325.sys`（`ACPI\QCOM0A0B`）

- **GLINK SSR ＆ リングバッファ：** `glink_ssr` 記述子 (`0x21250`, stride `0x90`, `mpss`/`lpass`/`cdsp`/`wpss`)。常時記録リングは **`B + 0x30210`**, len `0x6000`（512 × `0x30` B；次インデックス `u32` @ `B + 0x36D18`）。
- **`qcspmi7325.sys`（`\Device\Spmi\SUPERUSER`、同時オープン上限 3、2 本は `qcpmic`/`qcpmicgpio` 占有）：**
  - 読出 IOCTL **`0x85B5240C`**（`METHOD_BUFFERED`, in `{ULONG prio=0; ULONG (SID<<16)\|Addr16; ULONG count;}`）。256 B ペリフェラル境界で折り返す。
  - **送信禁止：** `0x85B52410` (write), `0x85B52414` (RMW), `0x85B52418` (PPID table)。
  - 直接呼出 GUID `{72c96e71-eb2d-48e3-99ac-9894a59f9c4c}`（`0x70` B, 内部 IOCTL `0x85B52223`）。PMIC SID：`0` `PMK8350`, `1` `PM7325`, `2` `PM8350C`, `3` `PM8350B`, `4` `PMR735A`。

### 3.2 `qcpil.sys`（`ACPI\QCOM06E0`）＆ `qcsubsys7325.sys`（`ADSP`/`WPSS`）

- **`qcpil.sys`（`\Device\PIL`, `GUID_DEVINTERFACE_PIL_TZ = {E2EB84C1-4068-4994-A48F-F3AC0D38DC29}`）：** `Device Parameters\SubsystemLoad` 不在時に `EvtDeviceAdd` が `0xC0000001` を返す（`Device Parameters` の兄弟ではなく**配下**が正；`qcpilEXT7325.inf` が作成）。
- **`qcsubsys7325.sys`：** WPSS (`QCOM0AE2`) は `qcwlan_ext_wpss7325.inf` の `HKR\Mappings` 必須（欠落と `0x1E1B0` で `0xC0000225`）、PIL `SubsystemLoad\WPSS` (`0x9AE00000`, `0x01900000`, align `0x100000`)、PDSR `json\wpssr\path`。
- **解決済 `BugCheck 0x0A` QMI mutex 競合（**PROVEN**）：** RVA **`0x4B214`** が未初期化 QMI mutex (`image + 0x76568`, SSDD `QCOM0A20` 登録 `0xB3C50 → 0x4B6C8 → 0x48210` で初期化) で待機。
  - **修正（DSDT `v35+`）：** `WPSS._DEP = { \_SB.SSDD }`、`ADSP._DEP = { PEP0, PILC, GLNK, IPC0, RPEN, SSDD, TFTP, PDSR }`（未導入 `ARPC` 除外）。純正再結合 **`spacewar_adsp.mbn`**＋`battmgr.jsn` (`charger_pd`)＋`ADSP\Interfaces = {PIL_TZ, GLINK}` でコールドブート充電表示完了。

### 3.3 QUPv3 GENI バス（`qci2c` / `qcspi` / `qcuart` / `qcGPI`）と TZ・ファームウェア権限（**STATIC / PROVEN**）

- **Spacewar の有効 QUPv3 Serial Engine 一覧**（QUP0 wrapper `0x009C0000` / GPI `0x00900000`、QUP1 wrapper `0x00AC0000` / GPI `0x00A00000`、SE ストライド `0x4000`；`QUP1 SE6` `0x00A98000` は Goodix 指紋のため対象外）：

| Wrapper.SE | SE MMIO | SPI → GSI | GCC ID | GPIO (`FUNC=1`) | ACPI / ドライバ（実機状態） | 接続デバイス・備考 |
|---|---|---|---|---|---|---|
| `0.1` (SE 1) | `0x00984000` | `602 → 634` | `0x46` | 4, 5 | `QCOM0A10\2` `I2C2` (**`EpiI2cSpb 1.0.0.4` `OK`**) | **AW21018** (`0x20`, Glyph), **FSA4480** (`0x42`, DP-AUX), PM8008, RTC6226（SpbCx＋GIC 634＋`AeoB`/`PoFx` ラッパーリース **PROVEN**、ルート `EpiI2c 1.0.0.7` と `BusLock` 共存） |
| `0.2` (SE 2) | `0x00988000` | `603 → 635` | `0x48` | 8, 9 | DSDT 非記載（`ROOT\SYSTEM\0005` **`EpiI2c 1.0.0.7` `OK`**） | **TFA9873** (`0x34`/`0x35`, ステレオアンプ, reset GPIO101；`I2C2` Audio `s2_clk`＋QUP0 リース 400 kHz GENI I²C **PROVEN**） |
| `1.1` (SE 9) | `0x00A84000` | `354 → 386` | `0x58` | 36, 37 | `QCOM0A10\A` `IC10` (**`EpiI2cSpb 1.0.0.4` `OK`**) | **sn-nci** (`0x28`, NFC `NFCD`；SpbCx＋GIC 386 `408 µs`＋QUP1 リース提供 **PROVEN**） |
| `1.5` (SE 13) | `0x00A94000` | `358 → 390` | `0x60` | 52–55 | `QCOM0A0E\E` `SP14`＋`QCOM0A88\1` `QGP1` (**`EpiGpi 1.0.0.4`＋`EpiSpi 1.0.0.6` `OK`**) | **FT3680** タッチ SPI（**PROVEN** 6 MHz GPI-DMA フルデュプレックス、`PoFx` 48 MHz `perf_idx=2`、`CONFIG0.D2=0x00020008` DFS Lv2 `0x25`、平均 `~605–643 µs`・コールドブートエラー 0） |
| `0.5` (SE 5) | `0x00994000` | `606 → 638` | `0x4E` | 22, 23 | `QCOM0A16\6` `UARD` (**`EpiUart 1.0.0.9` `OK`**) | Debug UART（2-wire；最大 `3.0 Mbps` 64 KiB 全 8 ゲート＋`clock-cycle`＋`PoFx` P-state `0..7` **PROVEN**） |
| `0.7` (SE 7) | `0x0099C000` | `608 → 640` | `0x52` | 28–31 | `QCOM0A16\8` `UAR8` (**`EpiUart 1.0.0.9` `OK`**) | **WCN6750 Bluetooth HCI UART**（`BTH0` = `QCOM0A6B` 子デバイス、4-wire、FW ロード＋BLE HID 列挙 **PROVEN**） |

- **GCC クロック投票バンク（`0x00152008` = `GCC + 0x52008`、2026-12-28 実機確定）：** 対象 6 SE と wrapper の `m-ahb`/`s-ahb`/`core`/`core-2x` が単一 APCS 投票レジスタ **`0x00152008`** に集約（Goodix `1.6` のみ `0x00152000` bit 13）。保守的合成マスク：`0.1 = 0x0BC0`、`0.2 = 0x13C0`、`1.1 = 0xBC0000`、`1.5 = 0x083C0000`、`0.5 = 0x83C0`、`0.7 = 0x203C0`。実機 Stage 0A/0B（`EpiQupProbe`）で以下を確定：
  - アイドル時は `0x00152008 = 0x00000000`（全 6 SE 動的クロック停止；BT `0.7` 通信中のみ `0x000203C0` 点灯）。`s-ahb` は `HWCG=1`（`0x8000000A`）。
  - APPS からの `0x00152008` 直接投票で **`<50 µs` 以内に `core` / `core-2x` / `SE_CBCR` (`CLK_OFF=0`)・`CMD` (`ROOT_OFF=0`) が起動、TZ/XPU フォルトなし**。
  - ハードウェア既定 DFS/MND 周波数：**`0.1`/`0.2`/`1.1` I²C = `19.200 MHz`**（`DFS en=1, lvl=0`）、**`1.5` SPI = `48.000 MHz`**（`DFS en=1, lvl=2`, `0x2601 M=4 N=0xFFEA`）、**`0.5` UART = `7.3728 MHz` MND**、**`0.7` BT UART = `48 MHz` MND**。
- **実機 Stage 0B（`+0x68` / `+0x64` / FIFO vs GPI 判定、2026-12-28 `PROVEN`）：** 全 6 SE とも TrustZone/XPU ブロックなし！OTA `devcfg` `qupv3_perms`（`0x9DAC`）第 3 ワードと完全一致（`0` = FIFO/SE-DMA、`2` = GPI-DMA 専用）：
  - **`0.1`（`0x00984000`, Glyph/FSA4480）：** `FW=0x0303`（I²C 0.3）、**`+0x64 = 0x0`（FIFO 有効！）**、TX `16×32` / RX `16×32`。
  - **`0.2`（`0x00988000`, TFA9873）：** `FW=0x0303`（I²C 0.3）、**`+0x64 = 0x0`（FIFO 有効！）**、TX `16×32` / RX `16×32`。
  - **`1.1`（`0x00A84000`, NFC）：** `FW=0x0303`（I²C 0.3）、**`+0x64 = 0x0`（FIFO 有効！）**、TX `16×32` / RX `16×32`。
  - **`1.5`（`0x00A94000`, FT3680 タッチ）：** `FW=0x0102`（SPI 0.2）、**`+0x64 = 0x1`（FIFO 無効 → GPI-DMA 専用！）**。
  - **`0.5`（`0x00994000`, Debug UART）：** `FW=0x0204`（UART 0.4）、**`+0x64 = 0x0`（FIFO 有効！）**、TX `16×32` / RX `16×32`。
  - **`0.7`（`0x0099C000`, BT UART）：** `FW=0x0204`（UART 0.4）、**`+0x64 = 0x0`（FIFO 有効！）**、TX `16×32` / **RX `32×32`**。
  - 実機では `QCOM0A88\0..1`（`qcGPI`, GUID `{8574a19c-c3c0-4818-9c71-175657a5a9bc}`）が両方 `Status=OK` 稼働中。
- **`VOTE2`（`0x00152008`）書込厳禁ルール（2026-12-29 **PROVEN**）：** `qcpep7325.sys` は `0x00152008` 上の 29 クロック（PCIe0/Wi-Fi `qcwlan7325` 用 7 クロック含む）を非アトミック RMW で管理しているため、他ドライバから `0x00152008` へ書き込むと非同期 Arm SError `0x124/0x12` の原因になる。Stage 2E＋3C（`spacewar-qup`）では全 6 ドライバが `0x00152000` を `PAGE_READONLY | PAGE_NOCACHE` でマップし、独自 `AeoB`＋KMDF `PoFx`＋`PowerLease` 経由のみでクロック／BUSARB を駆動する。純正 `qci2c7325` / `qcuart7325` / `qcgpi7325` / `qcspi7325` は Driver Store から完全削除済み。
- **Bluetooth 独自 `qcuart` IOCTL（`EpiUart 1.0.0.9` で実機 **PROVEN**）：** `qcbtfmuart_hsp7325.sys` は `ntddser.h` 外のプライベート IOCTL **`0x001B00CC`**（func 51, `UART_CLOCKS OFF`, 状態 `8`）と **`0x001B00D0`**（func 52, `UART_CLOCKS ON`, 状態 `1`）および `0x001B00C8`（func 50）を直接発行する。`qcpep7325` の S5/S7 テーブルは `0..7`（最大 `100 MHz` / `3.0 Mbps`）のみ対応（`102.4 MHz` / `3.2 Mbps` 要求は `BugCheck 0x14E`）。独自 OSS **`EpiUart 1.0.0.9`**（`spacewar-qup`）は独自 `AeoB`＋`PoFx`・`VOTE2` 書込ゼロで `COM1`（`0.5`）と Bluetooth `COM2`（`0.7`）の両方を置換。
- **`qci2c7325.sys`（`ACPI\QCOM0A10`, `Start=4` 維持必須）：** 1 始まり `_UID`（`2, 4, 9, 10, 11`；うち `I2C4`/`I2C9`/`IC11` = `0.3`/`1.0`/`1.2` は DTS 無効）で `BSRC_I2CR/ICRS.bin` を選択。`PrepareHardware` (`0x38A0`) が無条件に `+0x64` を読み、2000 ms S0 アイドル D3 でクロック/BUSARB を落とし、QUP 番号フィルタなしで先頭 GPI を開くため有効化すると `WHEA 0x124`。ハードウェア GENI I²C 化により AW21018 の 16〜18ch 更新は 10〜40 ms ビジーウェイトから **`765–877.5 µs`（400 kHz）** に短縮見込み。

---

## 4. 内蔵 UFS 3.x ストレージ（**PROVEN**）

| 項目 | 値 | 出典 |
|---|---|---|
| コントローラ / DSDT | `qcom,ufshc` @ **`0x01D84000`** (`0x3000`, ICE `0x1D88000`, HWKM `0x1D90000`)；DSDT `UFS0` (`QCOM24A5`, `0x1C000`, GSI `0x129` = SPI `0x109 + 32`, `_CCA=1`) | DTS / DSDT |
| PHY | `qcom,ufs-phy-qmp-v4-yupik` @ `0x01D87000` (`0xE00`)、**2 lane/dir**、最大 **HS-G4 Rate B 2-lane** | DTS |
| 容量 / セクタ | `29,644,800 LBA × 4096 B` = **`121.43 GB`** (`113.09 GiB`, 128 GB クラス；型番は実行時取得のみ) | GPT 実測 |
| クロック / リセット | `core`/`unipro`/`ice` `75–300 MHz`；デバイスリセット **GPIO175** (`0xAF`, Active-LOW)；`GCC_UFS_PHY_GDSC` `0x177004` | DTS |
| 電源 | VCC **`pm7325_l7`** (`2.952 V`, 800 mA), VCCQ **`pm7325_l9`** (`1.2 V`, 900 mA, VCCQ2 なし), `VDDA_PHY` **`pm8350c_l10`** (`0.88 V`), `VDDA_PLL` **`pm7325_l6`** (`1.2 V`) | DTS |
| Windows ドライバ | inbox **`storufs.sys`** (`STOR=1`, `PUS3=1`)。`SDC2` (`0x08804000`, microSD) は DTS/DSDT とも無効 (`_STA=0`) | PROVEN |

---

## 5. DSDT `v36` 未割当デバイスマネージャノード整理（42 件, 実機 2026-12-28）

| グループ | 件数 | 主な ACPI ID（DSDT 名） | 扱い |
|---|---:|---|---|
| モデム＆診断 | 24 | `QCOM0A1C` (`AMSS`), `QCOM04B4..04BF`/`06D4` (熱 12), `0A6A` (`IPA`), `0A95` (`RMNT`), `0AA2` (`CCID`), `0AD6` (`NRCX`), `0A07/0A08/0A15/0A70`, `06DE/0A12/0A13` | モデム未着手（`_STA=0` 可） |
| OSS 置換済／無効 | 9 | `QCOM0A10`×5 (`qci2c`), `ADSP\0A0F` (`qcslimbus`), `ADSP\0A22` (`qcadcm`), `QCOM0A5C` (`ARPC`), `QCOM0A1E` (`QSM`) | 独自 OSS 化済み |
| デバッグ／スタブ | 6 | `QCOM0A56` (`QDSS`), `QCOM0A79` (`QWPP`), `QCOM1120..1122` (`PRT0..2`), `ACPI\SSDE` | `_STA=0` 非表示可 |
| 未着手機能 | 3 | `QCOM0A6C` (`GPS`/GNSS), `QCOM0AB0` (`NSP0`/CDSP), `QCOM06E5` (`SBTD`/ThermalMgr) | 今後の検証対象 |

---

## 6. Windows プラットフォーム固有の注意点・安全則

- **S4 休止状態 `BugCheck 0x124`（**PROVEN**, 2026-12-28）：** 電池 ~2% での S4 移行（`SleepInProgress=5`）時に TrustZone 保護メモリを走査し ARM64 外部アボート **`ESR = 0x96000010`**。**対策：** `powercfg /h off`（`HibernateEnabled=0`）＋低残量アクションを**シャットダウン**（AC/DC 両方）。
- **ライブ `Epinephrine` 更新 `BugCheck 0x10E`：** DWM 稼働中の `devcon update` は避け、配置後にクリーン再起動する。
- **`ButtonConverter` 仮想キーボード抑止：** `COL01` が物理キーボード扱いになりタッチキーボードが出ない。**`HID\CONVERTEDDEVICE&COL01` のみ** `ConfigFlags=1` で無効化し、`COL02`（音量）／`COL03`（電源）は維持する。
- **運用不変条件：** `bcdedit /debug off`、旧 `qcdxkm7325` `ConfigFlags=1`、`qci2c7325` `Start=4`、`qcadcm7325` 非ロード。DriverStore のライブ上書き禁止（USB ガジェットでオフライン保守）。
- **PoFx / `HIDCLASS` の罠（`0x10D/0xD`・`0xA0/0x600`）：** `hidclass.sys` は無条件に `SET_POWER` を転送し自身で HID PDO を PoFx 登録するため、非 PPO KMDF FDO はアイドル時 **`0x10D/0xD`** (`FxPkgFdo::DispatchDeviceSetPower+0x124`)、ミニドライバからの `PoFxRegisterDevice` は **`0xA0/0x600`** を起こす。
- **初期ブート専用ダンプ：** オフライン SYSTEM ハイブ `Control\CrashControl` に `DedicatedDumpFile = C:\DedicatedDump.sys`, `DumpFileSize = 1024`, `CrashDumpEnabled = 2`, `AlwaysKeepMemoryDump = 1`。
