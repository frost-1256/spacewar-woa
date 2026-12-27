[English](touch-connectivity-camera.md) | 日本語

# タッチ（`FT3680`）・Wi-Fi/BT（`WCN6750`）・カメラ・NFC・動画コーデック仕様

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`）。

実機 **PROVEN** の Windows サブシステム（`spacewar-ft3680` タッチ、`WCN6750` Wi-Fi＋Bluetooth）および `spacewar.dts` 由来の **STATIC / 未検証** ハードウェア情報（3 眼カメラ、CCI/CSIPHY/CSID、PM8350C フラッシュ、NFC、Venus 動画コーデック）を網羅します。

---

## 1. タッチスクリーン — FocalTech `FT3680` / `_FT3658U`（`spacewar-ft3680`, **PROVEN**）

ドライバ：**`v24.0.0.4`**（`ACPI\FTSX3680`, `UpperFilters = mshidkmdf`）。

| 項目 | 値 / 詳細 |
|---|---|
| バス | **`QUP1 SE5` SPI (`\_SB.SP14`, `0x00A94000`, `6 MHz`, Mode 0)**、`qcspi7325.sys` 経由（`IOCTL_SPB_FULL_DUPLEX`、`IOCTL_SPB_EXECUTE_SEQUENCE` 退避あり） |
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

## 3. 3 眼カメラ＆ PM8350C フラッシュ（**STATIC / 未検証**）

> [!NOTE]
> `spacewar.dts`（`review-camera-spec/report_camera.md`）の一次情報のみ記載。センサー型番・画素数・CSI レーン数・I2C アドレス・OIS 有無は DT に存在せず（Android CAMX 側に分離）、すべて **STATIC / 未検証** です。

### 3.1 カメラセンサー・クロック・GPIO

| 役割 | DT ノード (`cell-index`) | CSIPHY (`v1.2.1`) | MCLK (19.2 MHz) | CCI / Master | RST | VANA | VDIG | VIO (共通) | AF (VCM) / Flash | 向き (R/P/Y) |
|---|---|---|---|---|---|---|---|---|---|---|
| **背面広角** | `cci1/cam-sensor0` (`0`) | `CSIPHY3` (`0xACE6000`) | MCLK3 (GPIO67) | `cci1` / m1 (GPIO75/76) | GPIO78 | GPIO79 | GPIO108 | GPIO49 | `actuator0` (1.8 V, EN GPIO96) / `flash@0` | `90 / 0 / 180` |
| **背面超広角** | `cci1/cam-sensor2` (`2`) | `CSIPHY2` (`0xACE4000`) | MCLK2 (GPIO66) | `cci1` / m0 (GPIO73/74) | GPIO77 | GPIO68 | GPIO50 | GPIO49 | `actuator2` (1.8 V, EN GPIO71) / `flash@2` | `90 / 0 / 180` |
| **前面** | `cci0/cam-sensor1` (`1`) | `CSIPHY0` (`0xACE0000`) | MCLK0 (GPIO64) | `cci0` / m0 (GPIO69/70) | GPIO20 | GPIO40 (`eeprom1` 経由) | GPIO35 | GPIO49 | なし / なし | `270 / 0 / 0` |

- カスタムピン：広角 `GPIO72`、前面 `GPIO43`。未使用 PHY：`CSIPHY1` (`0xACE2000`), `CSIPHY4` (`0xACE8000`)。
- **CSID / VFE：** フル 3 系統（`csid0..2`+`vfe0..2`, `qcom,csid165_204`/`vfe165_160`）＋ Lite 2 系統（`csid-lite0..1`+`vfe-lite0..1`）。電源ドメイン：`cam_cc_titan_top_gdsc`。
- **EEPROM：** `eeprom0`（広角）, `eeprom2`（超広角）, `eeprom1`（前面）。
- **DT ラベル不整合：** `cam-sensor0` は GPIO67 を `CAMIF_MCLK0` と表記（pinctrl は `mclk3`）；`eeprom0` と `cam-sensor0` で GPIO108/72 のラベルが逆転；`actuator0` の `rgltr-load-current` が電圧値 `0x1B7740` と同値。

### 3.2 PM8350C フラッシュ LED（`qcom,flash_led@ee00`, **STATIC**）

- ノード：`/soc/qcom,pm8350c@2/qcom,flash_led@ee00`（SID 2, reg `0xEE00`）。
- 広角・超広角共有：`flash_0`/`flash_1`（最大 **`1500 mA`**, **`1280 ms`**）、`torch_0`/`torch_1`（最大 **`500 mA`**）、`led:switch_2`（`led-mask=0x0F`）、HW strobe `PM8350C GPIO1`。（`flash_2/3`, `torch_2/3` 未使用。）
- 別系統の `qcom,tri-led`（PM8350C `0xEF00`）はカメラ・Glyph とも無関係。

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
