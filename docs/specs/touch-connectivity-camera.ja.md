[English](touch-connectivity-camera.md) | 日本語

# タッチ（`FT3680`）・Wi-Fi/BT（`WCN6750`）・カメラ・NFC・動画コーデック仕様

最終更新：**2026-12-30** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`）。

実機 **PROVEN** の Windows サブシステム（`spacewar-ft3680` タッチ、`WCN6750` Wi-Fi＋Bluetooth、`spacewar-camera` 3 眼カメラ＆PM8350C フラッシュ）および `spacewar.dts` 由来の **STATIC** ハードウェア情報（NFC、Venus 動画コーデック）を網羅します。

---

## 1. タッチスクリーン — FocalTech `FT3680` / `_FT3658U`（`spacewar-ft3680`, **PROVEN**）

ドライバ：**`v24.0.0.8`**（`ACPI\FTSX3680`, `UpperFilters = mshidkmdf`、10 点マルチタッチ＋DT2W＋`EpiSensors` 近接ポケット保護）。

| 項目 | 値 / 詳細 |
|---|---|
| バス | **`QUP1 SE5` SPI (`\_SB.SP14`, `0x00A94000`, `6 MHz`, Mode 0)**、独自 OSS **`EpiGpi 1.0.0.5`＋`EpiSpi 1.0.0.6`**（`spacewar-qup`、`IOCTL_SPB_FULL_DUPLEX`、`IOCTL_SPB_EXECUTE_SEQUENCE` 退避あり） |
| ピン（TLMM） | MOSI **GPIO52**, MISO **GPIO53**, CLK **GPIO54**, CS **GPIO55**（SPB 時は mux=1 `qup15`；`Gpio.c` にビットバンギング退避 `BB_HALF_US=1` ≈ 250–300 kHz, CS-high `150 µs` 保持） |
| 割り込み | **GPIO81**、`GpioInt` **`PASSIVE_LEVEL`**（`PassiveHandling = TRUE` + `WDF_NO_OBJECT_ATTRIBUTES` で `0xC020020F` 解消）。純正 DT フラグ `0x2008`（`IRQF_TRIGGER_LOW \| IRQF_ONESHOT`）。10 ms ポーリング退避＋50 ms リリース監視 |
| リセット | **GPIO105**（DTBO entry 53 `reset-gpios`） |
| 電源レール | PM8350C **`LDO3_C` (2.8 V, `vdd`)**＋**`LDO8_C` (1.8 V, `iovdd`)**（UEFI で事前投票） |
| 解像度 / 点数 | `1080 × 2400`、最大 **10 点**、`62 B` レポート（`reg 0x01`: `10 × 6 + 2`）、SPI V2 ヘッダ `7 B`＋CRC-16/Kermit |
| レジスタ / ID | 座標 `0x01`、Chip ID **`0xA3`**（動作中 `0x56`）、電源 **`0xA5`**（**`0x03` = sleep**）、開始 `0x55`/`0xAA` (`12 ms`)、Read ID `0x90`、ROM ID **`0x56 0x62`**、PB ID **`0x56 0xE2`** |
| ホスト FW | 揮発性 PRAM へ `C:\ft3680_fw.bin` (V27) を 4 KiB 単位転送（ECC 検証）。ウォーム復帰 ~**`225 ms`**（`A3=0x56, D0=0x00` で再ロード省略）、6 MHz コールド転送 ~`810 ms`（ビットバンギング時 `9.5–25 s`） |
| 消灯連動 | `GUID_CONSOLE_DISPLAY_STATE`＋D3/D0：消灯時に全タッチ解放＆`0xA5 = 0x03` 送信 |
| HID 注意点 | **Tip Pressure は絶対に追加しない**（`combase.dll` fail-fast クラッシュ）。`IOCTL_HID_GET_STRING` 必須。ゴースト除去は圧力・面積ゼロが **4 フレーム連続**で解除 |

---

## 2. Wi-Fi ＆ Bluetooth — Qualcomm `WCN6750`（**PROVEN**）

### 2.1 Wi-Fi（`qcwlan7325.sys`＋`WPSS`）

Kodiak ドライバパックに対して必須の 2 ゲート：
1. **`qcwlan7325.inf`（UTF-16LE）：** `WlanFWVer` を `00228` → **`00816`**。
2. **`sarv2-allow` バイナリパッチ（`patches/patches.json`）：**
   - 対象 `qcwlan7325.sys` SHA-256：`09dd99c2ec0bac3f544ce8a468c66f92815e4c2d0369c7c3e25a85caa9d87f99`
   - 箇所 `sarinit-v2-success`：file offset **`0x12C4E8`**, RVA **`0x12D0E8`**, 4 B：
     - 元：`f30b0232` (`orr w19, wzr, #0xc0000001`)
     - 後：**`f3031f2a`** (`mov w19, wzr` — 純正 `bdwlan.elf` の SAR v2 を `SarInit` で成功扱い)
   - 適用後にテスト署名が必要。
- **必須依存チェーン：** `PILC` (`QCOM06E0`+`qcpilEXT7325.inf`) ＋ `WPSS` (`QCOM0AE2`+`qcwlan_ext_wpss7325.inf`+`DSDT` `_DEP = {\_SB.SSDD}`) ＋ `SSDD` (`QCOM0A20`) ＋ `RPEN` (`QCOM06E1`) ＋ `GLNK` (`QCOM0A84`)。通常運用は `GlobalDebugLogOutput=0`。

### 2.2 Bluetooth（`BTH0`, `QCOM0A6B`）

- バス：**`QUP0 SE7` 4-wire UART (`UAR8`, `0x0099C000`)**、IRQ SPI 608 (`0x260`) / GSI 640 (`0x280`)、GPIO28–31。
- **DSDT `v21+` 修正：** `BTH0`（および `FTSX3680`）の Serial Bus 記述子 **`RevisionID` を `2 → 1`** に変更し Code 10 解消。

---

## 3. 3 眼カメラ＆ PM8350C フラッシュ（**`EpiFlash 1.0.0.3` / `EpiCam 1.0.1.0` / `EpiCamAvs 1.0.0.7` 実機 `PROVEN`**）

> [!NOTE]
> `spacewar.dts`、純正センサーモジュールバイナリ（`com.qti.sensormodule.abra_*.bin` 4 本）、`camcc-yupik.ko`、`camera.ko`、`camera.qcom.so`、`com.qti.eeprom.*imx766*.so`、UEFI `v36` DSDT/IORT、および Windows 11 実機検証（[spacewar-camera](https://github.com/frost-1256/spacewar-camera)：`EpiFlash 1.0.0.3`・`EpiCam 1.0.1.0`・`EpiCamAvs 1.0.0.7`）により、**PM8350C フラッシュ／トーチ（`EpiPort` 逆充電とのカーネル間昇圧相互保護付）・全 3 眼・全 14 モード（4K 60fps / 120.23 fps / 50 MP 含む）・AK7377 / DW9800W AF（EEPROM `0x92`/`0x94`）・IMX766 工場出荷 QSC（EEPROM `0x1E30` 3,072B → `0xC800`）・Windows 11 標準カメラ 3眼 AVStream** まで実機 **PROVEN** 済みです。

### 3.1 カメラセンサー・I2C プローブ・電源シーケンス・実測 Bayer 配列（**PROVEN**）

| 役割 | センサー / スロット | CCI.master (SDA/SCL) | MCLK (19.2 MHz) | CSIPHY (`v1.2.1`) | 7-bit I2C / WHOAMI (実測 10/10) | 実測 Bayer / ストライド | 電源・リセット GPIO (`VIO` 共通 GPIO49) | AF / EEPROM |
|---|---|---|---|---|---|---|---|---|
| **背面広角** | **Sony `IMX766`** (50 MP, slot `0`, QTech) | `cci1.1` (GPIO75/76) | MCLK3 (GPIO67) | `CSIPHY3` (`0xACE6000`) | **`0x10`** / `0x0016 → 0x0766` | **`BGGR`** / `2560 B/line` (`2048×1152`) | `X1` 72, `VANA` 79, `VDIG` 108, `RST` 78 | `AK7377` (VAF GPIO96) / `P24C128E` |
| **背面超広角** | **Samsung `S5KJN1`** (50 MP, slot `2`, QTech) | `cci1.0` (GPIO73/74) | MCLK2 (GPIO66) | `CSIPHY2` (`0xACE4000`) | **`0x2D`** / `0x0000 → 0x38E1` | **`GBRG`** / **`2544 B/line`** (16B パディング, `2032×1536`) | `VANA` 68, `VDIG` 50, `RST` 77 | `DW9800W` (VAF GPIO71) / `P24C128E` |
| **前面** | **Sony `IMX471`** (16 MP, slot `1`, QTech / Truly) | `cci0.0` (GPIO69/70) | MCLK0 (GPIO64) | `CSIPHY0` (`0xACE0000`) | **`0x1A`** / `0x0016 → 0x0471` | **`BGGR`** / `2880 B/line` (`2304×1728`) | `X2` 43, `VDIG` 35, `RST` 20 | なし / `P24C64F` |

- **電源投入 / 遮断シーケンス**（`+`/`−` はアサート/デアサート、`()` は後置待機 ms、`M` = 19.2 MHz MCLK、実機確認済み）：
  - **前面 (`IMX471`)**：投入 `X2+ D+ I+(1) M+ R+(1)` ／ 遮断 `M− R−(1) I− D− X2−`
  - **背面広角 (`IMX766`)**：投入 `X1+ A+ D+ I+(1) R+ M+(2)` ／ 遮断 `R− M− I− D− A− X1−`
  - **背面超広角 (`S5KJN1`)**：投入 `R−(1) I+ D+(1) A+(1) R+(1) M+(10)` ／ 遮断 `M−(1) R−(1) A−(1) D−(1) I−`（VAF GPIO71 なしで WHOAMI・実写ともに成功）
- **物理実装向き (`R/P/Y`)**：背面広角・超広角 **`90 / 0 / 180`**、前面 **`270 / 0 / 0`**（スマホ縦持ち時は生フレームが横向きになるため、AVStream で `_PLD` 回転または 90°/270° 回転補正を行う）。未使用 PHY：`CSIPHY1` (`0xACE2000`), `CSIPHY4` (`0xACE8000`)。
- **DT ラベル不整合**：`cam-sensor0` は GPIO67 を `CAMIF_MCLK0` と表記（実ピンは `mclk3`）；`eeprom0` と `cam-sensor0` で GPIO108/72 のラベルが逆転；`actuator0` の `rgltr-load-current` が電圧値 `0x1B7740` と同値。

### 3.2 解像度・フレームレートモード一覧（純正 `.bin` バイナリ解析）

すべて 10-bit RAW（`RAW10`, VC0 DT `0x2B`）、ストリーム開始 `0x0100 ← 0x0103`（16-bit）、停止 `0x0100 ← 0x00`（8-bit）。

| センサー | モード | 解像度 | FPS | ビニング | CSI リンク / レーン配置 | Pixel Clock | 備考 |
|---|---:|---|---:|---|---|---:|---|
| **前面 `IMX471`** | 0 | `4608 × 3456` (16 MP 4:3) | **24.00** | 1×1 | 4L D-PHY (`3210`) | 512.5 MHz | フル解像度静止画（QTech/Truly 共通） |
| | **1** | **`2304 × 1728` (4 MP 4:3)** | **30.00** | 2×2 | 4L D-PHY (`3210`) | 129.5 MHz | **初号キャプチャ推奨**（settle `21`, 1 stream） |
| | 2 | `2304 × 1296` (16:9) | **30.02** | 2×2 | 4L D-PHY (`3210`) | 98.3 MHz | 16:9 動画 / Webカメラ |
| **背面広角 `IMX766`** | 0 | `8192 × 6144` (50 MP 4:3) | **24.00** | 1×1 | 3L C-PHY (`0210`) | 1352.8 MHz | フル 50 MP 静止画 |
| | 1 | `4096 × 3072` (12.5 MP 4:3) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 676.3 MHz | 通常写真（2 streams） |
| | 2 / 8 | `4096 × 2304` (16:9) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 579.5 MHz | 4K+ 30 fps（2 streams） |
| | **4** | **`4096 × 2304` (16:9)** | **60.20** | 2×2 | 3L C-PHY (`0210`) | 1352.7 MHz | **4K+ 60 fps 動画**（2 streams） |
| | 5 | `3840 × 2160` (4K UHD) | **30.10** | 2×2 | 3L C-PHY (`0210`) | 380.9 MHz | 4K UHD 30 fps（2 streams） |
| | **3 / 7** | **`2048 × 1152` (16:9)** | **30.02** | 4×4 | 3L C-PHY (`0210`) | 211.8 MHz | 軽量プレビュー（settle `26`, 2/3 streams） |
| | **6** | **`2048 × 1152` (16:9)** | **120.00** | 4×4 | 3L C-PHY (`0210`) | 1388.8 MHz | **120 fps ハイスピード**（2 streams） |
| **背面超広角 `S5KJN1`** | 0 | `8160 × 6144` (50 MP 4:3) | **15.00** | 1×1 | 4L D-PHY (`3210`) | 558.4 MHz | フル 50 MP 静止画 |
| | 1 | `4080 × 3072` (12.5 MP 4:3) | **30.00** | 2×2 | 4L D-PHY (`3210`) | 542.7 MHz | 通常写真（2 streams） |
| | 2 | `4080 × 2296` (16:9) | **30.00** | 2×2 | 4L D-PHY (`3210`) | 491.5 MHz | 16:9 30 fps（2 streams） |
| | **3** | **`3840 × 2160` (4K UHD)** | **60.01** | 2×2 | 4L D-PHY (`3210`) | 696.3 MHz | **4K 60 fps 動画**（2 streams） |
| | **4** | **`2032 × 1536` (3.1 MP 4:3)** | **30.07** | 4×4 | 4L D-PHY (`3210`) | 322.6 MHz | 軽量プレビュー（settle `27`, 2 streams） |

### 3.3 クロック・電源ドメイン・受信パイプライン・SMMU (`CB19`) 実機確定事項（**PROVEN**）

- **GCC (`0x00100000`)**：`camera_ahb` `+0x26004`（`HW_CTL` bit1=1 のためアイドル時は `0x8000000B` で正常）、`camera_hf_axi` `+0x26010`、`camera_sf_axi` `+0x2601C`、`camera_xo` `+0x26028`。
- **SMMU TBU 電源＆クロック（GCC `+0x7D0xx`）**：GDS `tbu_hf0` `0x0017D050` / `tbu_hf1` `0x0017D058` / `tcu` `0x0017D068`、クロック CBCR `mmu_tbu_hf0_clk` `0x0017D018` / `mmu_tbu_hf1_clk` `0x0017D01C` / `mmu_tcu_clk` `0x0017D02C`（`(val & 0xD0000000) == 0` で稼働）。
- **CAMCC (`0x0AD00000`)**：
  - **`cam_cc_titan_top_gdsc` (`0x0AD0C194`)** は起動時既に通電済み (`0xF822F000`)、`gdsc_clk` `+0xC1BC` (`CLK_IS_CRITICAL`)。`ife_0_gdsc` (`0x0AD0A004`) はオフ (`0x0022F001`) のため有効化 (`0xF822F000`)。
  - `PLL0`（Lucid `+0x0000`, 1200/600/400 MHz, 10 µs ロック）→ `CCI0/1` `37.5 MHz`、`slow_ahb` `80 MHz`、`camnoc_axi` `150 MHz`、`csid`/`cphy_rx`/`csi*phytimer` `300 MHz`、`ife_lite_0` `400 MHz`（`PLL0_OUT_ODD / 1`）。
  - `PLL2`（Zonda `+0x2000`, 1440 MHz, 20 µs ロック）→ `MCLK0/2/3` `19.2 MHz`（`/1 × 1/75`）。
- **CCI / CPAS / CSID / VFE（実測バージョン）**：`CPAS` `0x0AC40000` (`camera 0x00010605`, `CPAS 0x10000000`)、`CCI0/1` `0x0AC4A000`/`0x0AC4B000` (`0x10070000`)、`Lite0 VFE` `0x0ACC4000` (`0x10060000`, `Bus 0x00020000`)、`Lite0 CSID` `0x0ACC8000` (`0x20000004`)、`refgen` `0x088E7000` (`+0x80 = 0x01010101` 既に通電済み)。
- **重要：`WM0` フレームヘッダ書き込み (`0x220C`)**：`Lite0 VFE WM0` は毎フレーム先頭で `HEADER_ADDRESS (0x220C)` へ **16 バイト** を書き込む。`0x220C = 0` のまま物理アドレス DMA を行うと物理 `0x0` への書き込みで即ハードリセットする。専用の 64 KiB ヘッダページ（例：IOVA `0x00100000`）を割り当て、`VcmCreate(0x00100000, ...)` で IOVA `0x0` を未マップに保つこと。
- **APPS SMMU (`0x15000000`) ＆ `qcsmmu7325.sys` `MMUI` 連携**：IFE 全 16 SID（`0x800..0x8E0`, `0xC00..0xCE0`）は `SMR19 = 0x84E00800 → CB19`。クラス GUID `{36079AE4-78E8-452D-AF50-0CFF78B2F1CA}` へ `IRP_MN_QUERY_INTERFACE` (`{B7DDB2A6-7C10-4129-81CC-4BC52B48ED95}`, size `0x190`, tag `0x49554D4D`) を発行し、`GetContextBankConfig`（`0x128` バイト応答）→ `VcmCreate` → `Assoc(CB19)` → `SetState(TRUE)` → `Activate` → `Reserve` → `Back` → `GetDevAddr` で Stage-1 変換 (`SCTLR 0x00200069 M=1`) を利用可能。

### 3.4 PM8350C フラッシュ LED（`qcom,flash_led@ee00`, `EpiFlash 1.0.0.3` **PROVEN**）

- **実測 SPMI 情報**：PMIC Arbiter v5 (`0x50020000`)、PPID **`0x2EE`**、**APID `152`**、**owner `EE0`**（`1 mapped, 1 owned`）、`REVISION1/2 = 0x01/0x00`、`PERPH_TYPE = 0x18`、`PERPH_SUBTYPE = 0x07`、`TORCH_CLAMP = 0x27` (`500 mA`)。
- **基板配線（実測確定）**：Nothing Phone (1) は単色フラッシュ 1 灯のため **LED 0 = ch 0 + ch 3（`CHANNEL_ENABLE = 0x09`）のみ実装**。ch 1 + ch 2 (`0x06`) は未実装オープン回路のため、有効化すると即座に `STATUS1 = 0x28`（ch 1/2 オープンフォルト）が立つ。
- **実機確認済み動作**：トーチ `10 / 50 / 150 mA`（上限 `300 mA`・10 分制限・画面消灯時自動消灯）およびストロボ `100 mA 50 ms` / `300 mA 100 ms`（ハードウェア安全タイマー正常終了、上限 `1000 mA / 500 ms`）ともフォルト 0・SPMI エラー 0 で点灯確認済み。
- **PMIC 昇圧相互保護（`EpiFlash 1.0.0.3` ⇔ `EpiPort 1.0.0.8`）**：トーチ／フラッシュ点灯の前後およびトーチ監視タイマでロック外 `PASSIVE_LEVEL` から `\Device\EpiPort` の `IOCTL_EPIPORT_STATUS` を任意照会し、5W バッテリーシェア稼働中なら点灯を拒否・自動消灯（`EPIFLASH_BLOCK_REVERSE = 0x0400`、`STATUS_INVALID_DEVICE_STATE`）して同時昇圧による PMIC 瞬断を防止する。

---

## 4. NFC ＆ Venus 動画コーデック（**STATIC / 未検証**）

### 4.1 NFC（`QUP1 SE1` / `IC10`, `0x00A84000`, GPIO36/37）

| ノード | アドレス | `spacewar.dts` 状態 | ピン / 電源 |
|---|---:|---|---|
| **`nq@28`** (`qcom,sn-nci`) | **`0x28`** | **`okay`**（実機採用） | IRQ **GPIO41** (`0x29`), VEN **GPIO38** (`0x26`), FW **GPIO40** (`0x28`), CLKREQ **GPIO39** (`0x27`), `1.8 V` (`0x1B7740`, `0x26548` µA) |
| `st21nfc@08` (`st,st21nfc`) | `0x08` | `disabled` | IRQ GPIO41, RST GPIO38, CLKREQ GPIO39, `nfc_ref_clk` |

- DSDT `IC10`（`QUP_1_SE_1`, GSI `0x182` = SPI `0x162 + 32`）の子 `NFCD`（`NXP1001`, addr `0x28`）は現在 **`_STA = 0`**。

### 4.2 動画コーデック — `qcom,venus@aab0000`（**STATIC**）

- ノード：`qcom,venus@aab0000`（`qcom,pil-tz-generic`, reg `0x0AAB0000`, size `0x2000`）。
- **PAS ID：** **`9`** (`qcom,pas-id = 0x09`)、ファーム名 `"venus"`、core/AHB `200 MHz` (`0x0BEBC200`)、proxy timeout `100 ms`。
- 予約メモリ：`venus_ns`, `venus_sec_non_pixel`, `venus_sec_bitstream`, `venus_sec_pixel`。インターコネクト：`pil-venus`, `venus-cnoc`, `venus-ddr`。
