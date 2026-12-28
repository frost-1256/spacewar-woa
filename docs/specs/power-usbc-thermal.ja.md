[English](power-usbc-thermal.md) | 日本語

# 電源・バッテリー・USB-C PD/OTG・ワイヤレス充電・TSENS サーマル仕様

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`、`spacewar_adsp.mbn`＋`EpiPmicGlink v1.0.0.1`＋`EpiPort v1.0.0.8`）。

リバースエンジニアリングに基づく独自 OSS リファレンス。`EpiPmicGlink`（`qcpmicglink7325` 互換置換）・バッテリー監視・充電上限・ハードウェアパススルー・mA 充電制限・USB-PD 契約・`UrsCx` OTG 自動切替・`STWLC38` Qi ワイヤレス受信＆5W 逆充電・全 27ch `TSENS` 温度・`EpiFlash 1.0.0.3` とのカーネル間昇圧相互保護はすべて実機 **PROVEN** です。

---

## 1. PMIC GLINK 構成とオーナー

```text
EpiPort.sys ──IOCTL──► qcpmicglink7325.sys ──GLINK PMIC_RTR_ADSP_APPS──► ADSP charger_pd ──► PM8350B
                           ▲          ▲
           qcbattminiclass ┘          └ qcfgbcl, qccamflash, QcPmicApps, qcsubsys
EpiPort.sys ──IOCTL──► UrsCx / UrsSynopsys ──► USBXHCI（ホスト）または Function（デバイス）
EpiPort.sys ──GLINK──► PMIC_LOGS_ADSP_APPS（WLS_PROBE、STATIC/未検証）
```

- **GLINK チャネル（`SMEM` / `lpass`）：**
  - `PMIC_RTR_ADSP_APPS`：`qcpmicglink7325.sys` 専有（サードパーティ向けパススルー・登録機能なし）。
  - `PMIC_LOGS_ADSP_APPS`：`spacewar.dts:4188` に定義あり、`qcpmicglink7325.sys` 未オープン。`EpiPort` `WLS_PROBE` が対象とする。
- **PMIC GLINK オーナー（`pmic_glink_hdr`, 12 B LE：`{u32 owner, u32 type, u32 opcode}`；`type=1` req/resp, `2` notify）：**
  - **`0x800A`** (`32778`)：Battery Charger (`BC`)
  - **`0x800B`**：UCSI（`ucsi_glink` — `0x800E` **ではない**）
  - **`0x800C`**：`USBC_PAN`（`altmode-glink` — `0x800F` **ではない**）
  - **`0x800D`**：Battery Debug（`qti_battery_debug`、opcode `0x15` `BD_GET_AGGREGATOR_INFO_REQ`）
- **制限：** `qcpmicglink7325.sys` が `0x800A` へ通すオペコードは `0, 1, 3, 4, 5, 6, 9, 0x20` のみ。**`0x30`–`0x36`**（`BC_BATTERY_STATUS_*`, `BC_USB_STATUS_*`, `BC_WLS_STATUS_*`, `BC_SHIP_MODE_REQ_SET`）は `qcpmicglink` 経由では**到達不可**。

### 1.1 デバイスインタフェース GUID（**PROVEN**）

| GUID | 所有者 | 用途 |
|---|---|---|
| `{f4116444-4837-49a5-b2c7-433fe501f2aa}` | `qcpmicglink7325.sys` | バッテリー管理 IOCTL（SYSTEM & 管理者のみ） |
| `{bc8ef524-7dd5-4b44-8846-078f3f43febc}` | `qcpmicglink7325.sys` | UCSI メールボックス IOCTL |
| `{5e837b9c-19ba-43fc-b8dd-849e6293e543}` | `UrsCx` | USB ロール切替 IOCTL |
| `{6c7ff145-be42-4ed4-adf1-2ecd06ef23b7}` | `qcbattminiclass7325.sys` | 通知用（`0x800A0FA4`、未使用） |
| `{86261f2e-b53a-4a26-8f26-327900331cf8}` | `qcusbcucsi7325.sys` | `qcdxkm` 向け（未使用） |
| `{bc289d6f-6a67-4c83-b84f-68e05f68998a}` | `qcusbcucsi7325.sys` | `QcXhciFilter`/`qcpep` 向け（未使用） |

---

## 2. `qcpmicglink7325.sys` IOCTL 互換表と罠（**PROVEN**）

`qcpmicglink7325.sys` は `0xD1C0`（サイズ表 `0x200C0`、**厳密一致**検査 `0x99B0`）でバッテリー **16 種**・UCSI **3 種**を処理します。検証済みコードのみ記載し、未解析コードは未使用／未検証とします。

| IOCTL | In | Out | 内容 | 罠 / 安全注意点 |
|---|---:|---:|---|---|
| **`0x80090FA4`** | `0` | `4` | バッテリータグ取得（`0` = なし） | 250 ms キャッシュ |
| **`0x80090FA8`** | `4` | `20` | `{tag}` → `{PowerState, Capacity mWh, Voltage mV, Rate mW, extra}` | **`spacewar_adsp.mbn` 電力符号反転**（§2.1）！リンク断でもキャッシュ値を返す（`0x88D0`） |
| **`0x80090FAC`** | `12` | `512` | `{tag, level, 0}` → `level=0`: `BATTERY_INFORMATION` (`Design` `+12`, `Full` `+16`, `Cycles` `+32`)；`level=2`: 温度 (`0.1 K`) | `deciC = raw - 2731` |
| **`0x80090FBC`** | `4` | `0` | `0`/`1` → opcode `3` | **使用禁止**（外部入力そのものを遮断する恐れ） |
| **`0x80090FC4`** | `8` | `0` | `{ULONG percent; UCHAR 0;}` → opcode `6` (`charge_perc`, `0..100`) | **充電上限＆バイパスの主制御**（§2.2） |
| **`0x80330FA0`** | `48` | `0` | UCSI 書込 → opcode `0x12` | 送信失敗でも常に成功返却（`0xA100`）；FW 応答隠蔽（`0xA2FC`） |
| **`0x80330FA4`** | **`4`** | `48` | UCSI 読出 → opcode `0x11` | **重大：** 4 B の `ULONG = 48` 入力**必須**！未検査参照（`0xA3B4`）のため欠落と BSOD |

### 2.1 `spacewar_adsp.mbn` 負値＝充電の仕様（**PROVEN**）

- 純正 ADSP は Windows 規約と逆に、充電中に**負の `RateMw`**（`-4433, -2396, -1469, -644 mW`）を返します。`qcpmicglink`/`qcbattminiclass` はどちらも補正しません。
- `EpiPort` は符号反転して正値＝充電として扱います（`Parameters\RatePositiveCharges=1` で標準動作）。不明値：`0x80000000`。

### 2.2 充電上限・パススルー給電の罠（**PROVEN**）

- `0x80090FC4 = 0` で 2 秒以内に電池電流が `554 mA` → **`1 mA`** へ落ち、充電器から直接動作（バイパス給電）。`100` で再開。
- **重複ドロップ（`0x9E8C`）：** 直前要求値と同じ値は送信前に破棄（失敗時も含む）。再送時は `99` 等を挟む。
- **`STATUS_TIMEOUT` (`0x102`) 罠（`0x5E30`）：** `NT_SUCCESS(0x102)` は真！必ず `== STATUS_SUCCESS` を確認。
- **安全フロア（`EpiPort`）：** **`15%` 未満または `3550 mV` 未満**（解除 `20%` / `3650 mV`）、3 回読出失敗（15 s）、停止指示 30 s 後も `0.3 W` 以上充電で `100%` 強制復帰。アンロード／スリープ／`IRP_MJ_SHUTDOWN` でも `100%` へ復元。

---

## 3. UCSI 1.x メールボックス＆コールドブート挙動（**PROVEN**）

48 B 構造：`0x00 VERSION (u16)`, `0x04 CCI (u32)`, `0x08 CONTROL (u64)`, `0x10 MESSAGE IN (16 B)`, `0x20 MESSAGE OUT (16 B)`。`spacewar` には `PNP0CA0` / `UcmCx` クライアントは不在。

- **CCI ビット：** `[7:1]` 変化、`[25]` 非対応、`[27]` リセット完了、`[28]` ビジー、`[29]` ACK 完了、`[30]` エラー、`[31]` コマンド完了。
- **初期化手順（Android 準拠、`START_UCSI`）：**
  1. `PPM_RESET` (`0x01`) — 1 回送信・`0.8 s` 待機（最大 1 回再試行；実機 `640 ms` で `CCI=0x08000000`）。
  2. `SET_NOTIFICATION_ENABLE` (`0x80010005`)。
  3. `GET_CAPABILITY` (`0x06`) → 実機 `46400000 01000000 00002001 00033001`（1 ポート, BC 1.2, PD 3.0, Type-C 1.3）。
  4. `GET_CONNECTOR_CAPABILITY` (`0x10007`) → 実機 `7F03`。
  5. `GET_CONNECTOR_STATUS` (`0x10012`) → 挿抜後実機 `445A0B20 2CB10413`（5 V / 3 A PD）。
  6. 外部電源あり＆パートナーなしなら `SET_NOTIFICATION_ENABLE` 全有効 (`0xDBE70005`)。
- **コールドブート挙動（**PROVEN**）：** 充電器を挿したまま Windows 起動すると、挿し直すまで UCSI は空を返します。`EpiPort` は `EPIPORT_FLAG_REPLUG` を立て、`auto` でも現在のロールを維持。
- **実測 VBUS / IBUS（`EpiPmicGlink` で **PROVEN**）：** UCSI 単体では取れませんが、`qcpmicglink7325.sys` を **`EpiPmicGlink.sys`** へ置換すると `BC_USB_STATUS_GET (0x32)` により実測 VBUS/IBUS（実機例：`4684 mV / 600 mA, 2.81 W, adapter 2`、`EPIPORT_VALID_VBUS`）を取得できます。
- **PD 契約デコード：** Fixed PDO (`pdo>>30==0`): `mV=((pdo>>10)&0x3FF)*50`, `mA=((rdo>>10)&0x3FF)*10`。SPR PPS APDO (`pdo>>28==0xC`): `mV=((rdo>>9)&0x7FF)*20`, `mA=(rdo&0x7F)*50`。

---

## 4. `UrsCx` USB-C OTG 自動ロール切替（**PROVEN**）

`URS0` (`ACPI\QCOM0A8B`) は `_CRS` に ID ピン割り込みを持たず、`qcusbcucsi` も `UcmCx` 非対応のため、`OsDefaultRoleSwitchMode = 6` ではロールが `"none"` のままになります。`EpiPort` は `{5e837b9c-19ba-43fc-b8dd-849e6293e543}` 経由で `UcmCx` の役割を代行します：

| IOCTL | 方向 | 値（`ULONG`） |
|---|---|---|
| **`0x2A0008`** | out | モード取得：`1` host, `2` function, `3` auto, `4` none |
| **`0x2A000C`** | in | モード設定（`1..6`、`5` = OEM 既定、`RoleSwitchMode` へ永続保存） |
| **`0x2A0010`** | out | 現在ロール：`0` none, `1` host, `2` device |
| **`0x2A0014`** | in | `URS_HARDWARE_EVENT` 注入：`1` detach, `2` ID ground, `3` ID float, `4` partner UFP (host), `5` self UFP (device) |

- **自動ポリシー（1 Hz 監視、2 回連続一致で切替、3 s 再試行）：** UFP／電源付きケーブル+UFP → `4` (host)、USB データビット付き DFP (PC) → `5` (device、`--no-device` 時は `1`)、充電器／なし／アクセサリ → `1`。
- **ハードウェア制約：** Nothing Phone (1) の USB-C は **USB 2.0 のみ**（DP Alt-Mode 非対応）。

---

## 5. `STWLC38` ワイヤレス RX・リバース給電 ＆ `EpiPmicGlink`（**PROVEN**）

`qti_battery_charger.c`（`CONFIG_STWLC38_FW`、オーナー **`0x800A`**）由来。実機プローブにより `PMIC_LOGS_ADSP_APPS` では `0x800D` のみ応答し、`0x800A` は `PMIC_RTR_ADSP_APPS` 専用と確定しました。`ACPI\QCOM0A8E` の `qcpmicglink7325.sys` を **`EpiPmicGlink.sys`**（`{5b0e0c8e-6d43-4c0b-9e0f-3a2d7c51e4b6}`）へ置換することで全 `0x30`/`0x31`/`0x32`/`0x34`/`0x35` プロパティが解放されます（全 19 IOCTL 詳細は `spacewar-port/src/PMIC_GLINK_SPEC.md`）：
- **Nothing Phone (1) 実機確認済み：** `BATT_CHG_CTRL_LIM_MAX = 6547 mA`、Qi ワイヤレス受信 **`9008 mV / 628 mA (type 3)`**、USB 実測入力 **`4684 mV / 600 mA (2.81 W)`**、mA 直指定制限（`1000 mA` / `max`）、および **5 W リバースワイヤレス充電（バッテリーシェア、`WLS_BOOST_EN=1`）**。
- **実機ハードウェア注意（**PROVEN**）：** `WLS_BOOST_EN=1`（5 V ブースト）ON のまま USB-PD 充電器を挿すと PM8350B の給電経路衝突により即座に電源断（`Event 41`、BSOD なし）が発生します。`EpiPort 1.0.0.7` は USB／Qi 給電中の逆充電を禁止して 1 Hz 監視し、`EpiPortStudio 1.0.0.4` は警告バーと Windows 11 トレイ通知で案内します。

### 5.1 PMIC GLINK オペコード（`0x800A`）

| Opcode | 名称 | 要求（24 B） | 応答（24 B） |
|---|---|---|---|
| `0x04` / `0x07` | `BC_SET_NOTIFY_REQ` / `BC_NOTIFY_IND` | 通知設定 | — |
| `0x30` / `0x31` | `BC_BATTERY_STATUS_GET` / `SET` | `{hdr(12), batt_id(0), prop_id, value}` | `{hdr(12), prop_id, value, ret_code}` |
| `0x32` / `0x33` | `BC_USB_STATUS_GET` / `SET` | 同上 | 同上 |
| **`0x34` / `0x35`** | **`BC_WLS_STATUS_GET` / `SET`** | 同上 | 同上 |
| `0x36` | `BC_SHIP_MODE_REQ_SET` | `{hdr(12), ship_mode_type}` | — |
| `0x40`–`0x44` | `BC_WLS_FW_*` | `CHECK_UPDATE`, `PUSH_BUF_REQ`, `UPDATE_STATUS_RESP`, `PUSH_BUF_RESP`, `GET_VERSION` | 128 B チャンク |

### 5.2 プロパティ Enum（`qti_battery_charger.c`）

- **`battery_property_id` (`0x30`/`0x31`)：** `0` `STATUS`, `1` `HEALTH`, `2` `PRESENT`, `3` `CHG_TYPE`, `4` `CAPACITY`, `5` `SOH`, `6` `VOLT_OCV`, `7` `VOLT_NOW`, `8` `VOLT_MAX`, `9` `CURR_NOW`, `10` `CHG_CTRL_LIM` (µA), `11` `CHG_CTRL_LIM_MAX`, `12` `TEMP`, `13` `TECHNOLOGY`, `14` `CHG_COUNTER`, `15` `CYCLE_COUNT`, `16` `CHG_FULL_DESIGN`, `17` `CHG_FULL`, `18` `MODEL_NAME`, `19` `TTF_AVG`, `20` `TTE_AVG`, `21` `RESISTANCE`, `22` `POWER_NOW`, `23` `POWER_AVG`。
- **`usb_property_id` (`0x32`/`0x33`)：** `0` `ONLINE`, `1` `VOLT_NOW`, `2` `VOLT_MAX`, `3` `CURR_NOW`, `4` `CURR_MAX`, `5` `INPUT_CURR_LIMIT`, `6` `TYPE`, `7` `ADAP_TYPE`, `8` `MOISTURE_DET_EN`, `9` `MOISTURE_DET_STS`, `10` `TEMP`, `11` `REAL_TYPE`, `12` `TYPEC_COMPLIANT`, `13` `SCOPE`, `14` `CONNECTOR_TYPE`, `15` `CHARGE_PUMP_ENABLE`, `16` `CC_ORIENTATION`, `17` `CHARGE_ENABLE`, `18` `SLOWCHARGE_ENABLE`, `19` `CHARGE_POWER`。
- **`wireless_property_id` (`0x34`/`0x35`, `CONFIG_STWLC38_FW`)：** `0` `WLS_ONLINE`, `1` `WLS_VOLT_NOW`, `2` `WLS_VOLT_MAX`, `3` `WLS_CURR_NOW`, `4` `WLS_CURR_MAX`, `5` `WLS_TYPE`, **`6` `WLS_BOOST_EN`**, `7` `WLS_VOLT_TX`, `8` `WLS_CURR_TX`, `9` `WLS_ST38_REG`, `10` `WLS_ST38_DATA`, **`11` `WLS_REVERSE_STATUS`**, `12` `WLS_REVERSE_FOD`, **`13` `WLS_ST38_EN`**。

**`EpiPort 1.0.0.8` 逆給電安全ガード（`PROVEN`）：**
- ON 許可は `>=25%` / `>=3650 mV`、自動停止は **`<20%` / `<3600 mV`**・バッテリー `>45.0 °C`・SoC `>85.0 °C`・USB 電力 (`VBUS >= 1000 mV`)・Qi 受信・スリープ。
- **PMIC 昇圧相互保護（`EpiPort 1.0.0.8` ⇔ `EpiFlash 1.0.0.3`）：** 5W 逆充電と背面ライト（最大 300 mA）を同時駆動すると PMIC 昇圧競合で瞬断リセット（`BugcheckCode = 0`）を起こすため、逆充電 ON 前後と監視タイマでロック外 `PASSIVE_LEVEL` から `\Device\EpiFlash` を任意照会し、ライト点灯中なら拒否・自動停止する（`EPIPORT_REVERSE_FLASH = 10`）。
- **物理ケーブル注意：** 逆充電 ON 中に USB-PD 充電器を物理挿入すると数 ms で PMIC 競合瞬断が起きるため、ケーブル接続前に OFF 必須（`Spacewar Manager` で赤帯警告＋UI/ワーカー二重ブロック）。

---

## 6. SM7325 SoC サーマルセンサー — TSENS v2.6（**PROVEN**）

`qcom,tsens26xx` ×2（`ver_major=2, ver_minor=6`、`EpiPort 1.0.0.5+` の読取専用 MMIO で**全 27 ch 実機取得確認済み**；実機 `TSENS0 CTRL=0x9D63FFF9 TRDY=0x09`、`TSENS1 CTRL=0x9D607FF9 TRDY=0x08`、アイドル時 `32.5–43.2 °C`）。

| コントローラ | `SROT` 物理 | `TM` 物理 | チャネル数 | 割り込み |
|---|---|---|---|---|
| **`TSENS0`** | `0x0C222000` | `0x0C263000` | **15** (`0..14`) | `upper-lower`, `critical`, `0C` |
| **`TSENS1`** | `0x0C223000` | `0x0C265000` | **12** (`0..11`) | `upper-lower`, `critical`, `0C` |

### 6.1 レジスタ配置とデコード（`tsens.h`, `tsens2xxx.c`）

| 領域 | オフセット | レジスタ | ビット / デコード |
|---|---|---|---|
| `SROT` | `+0x04` | `CTRL` | `[0]` `TSENS_EN`、`[18:3]` 有効ビットマップ (`bit (3+i)`) |
| `TM` | `+0x04` | `INT_EN` | `[2]` critical, `[1]` upper, `[0]` lower |
| `TM` | `+0x08/0C/10` | `UPPER_LOWER_INT_STATUS/CLEAR/MASK` | Upper `[31:16]`, Lower `[15:0]` |
| `TM` | `+0x14/18/1C` | `CRITICAL_INT_STATUS/CLEAR/MASK` | `[31]` WD bark, `[30]` cycle monitor, `[15:0]` sensors |
| `TM` | `+0x20 + 4*n` | `SN_UPPER_LOWER_THRESHOLD` | `[23:12]` upper, `[11:0]` lower |
| `TM` | `+0x60 + 4*n` | `SN_CRITICAL_THRESHOLD` | `[11:0]` critical |
| `TM` | **`+0xA0 + 4*n`** | **`SN_STATUS`** | **`[21]` `VALID`**、`[19]` crit, `[18]` upper, `[17]` lower、**`[11:0]` 符号付き 12-bit 温度（`0.1 °C`）**（bit 11 符号拡張；`0xFFFFFFFF`・`-40.0..+130.0 °C` 外は破棄；`!VALID` 時最大 3 回再読） |
| `TM` | `+0xE0` | `0C_INT_STATUS` | Zero-C 状態 |
| `TM` | **`+0xE4`** | **`TRDY`** | **`[3]` `FIRST_ROUND_COMPLETE`**（読出前に `1` 必須） |
| `TM` | `+0x13C` | `WATCHDOG_LOG` | （v2.3 のみ `+0x170`） |

### 6.2 全 27 チャネル割り当て（`spacewar.dts`）

| 通し # | Ctrl : Idx | DTS ゾーン (`-usr`) | 担当部位 |
|---:|---|---|---|
| 0 | `TSENS0:0` | `aoss-0-usr` | AOSS 0 |
| 1–4 | `TSENS0:1..4` | `cpu-0-0..3-usr` | Little コア CPU0–CPU3（DT 上 `110 °C` iso / `112 °C` HP） |
| 5–6 | `TSENS0:5..6` | `cpuss-0..1-usr` | Little クラスタ集約 0–1 |
| 7–8 | `TSENS0:7..8` | `cpu-1-0..1-usr` | Big コア CPU4（2 本ペア；DT 上 `108 °C` iso / `110 °C` HP） |
| 9–10 | `TSENS0:9..10` | `cpu-1-2..3-usr` | Big コア CPU5（2 本ペア） |
| 11–12 | `TSENS0:11..12` | `cpu-1-4..5-usr` | Big コア CPU6（2 本ペア） |
| 13–14 | `TSENS0:13..14` | `cpu-1-6..7-usr` | Big コア CPU7（2 本ペア） |
| 15 | `TSENS1:0` | `aoss-1-usr` | AOSS 1 |
| 16–17 | `TSENS1:1..2` | `gpuss-0..1-usr` | Adreno 642L GPU 0–1 |
| 18–19 | `TSENS1:3..4` | `nspss-0..1-usr` | NSP / CDSP 0–1 |
| 20 | `TSENS1:5` | `video-usr` | Video (Venus) |
| 21 | `TSENS1:6` | `ddr-usr` | DDR |
| 22–25 | `TSENS1:7..10` | `mdmss-0..3-usr` | Modem サブシステム 0–3（DT 上 `95/105/115 °C`） |
| 26 | `TSENS1:11` | `camera-0-usr` | Camera / ISP |

> [!WARNING]
> **Windows は `spacewar.dts` を読みません！** DT の 102 ゾーン（`50–55 °C` skin 制限、`36/40/43 °C` PPS 充電制限、`6.5 A → 0 A` テーブル）は Windows 上では動作せず、フォーク DSDT には `_TMP` **0 個**の PEP 委譲スタブ 29 個のみ存在します。実効制御は `qcpep`/PMIC ファーム（`95/115/145 °C`）依存です。

---

## 7. `\\.\EpiPort` IOCTL（`v7`, `CTL_CODE(0x8E64, 0x800 + fn, METHOD_BUFFERED, access)`）

`0` `PROBE`（読取専用）、`1` `STATUS`（`236 B`、`EPIPORT_REVERSE_FLASH = 10` 含む）、`2` `SET_CHARGE` (`NORMAL=0`, `LIMIT=1`, `BYPASS=2`, `MaxCurrentMa 500..6500`)、`3` `SET_ROLE` (`DEFAULT=0`, `AUTO=1`, `HOST=2`, `DEVICE=3`)、`4` `START_UCSI`、`5` `THERMAL`（TSENS 読取専用）、`6` `WLS_PROBE` (`PMIC_LOGS_ADSP_APPS`)、`7` `SET_REVERSE` (`ULONG 0/1`)。
