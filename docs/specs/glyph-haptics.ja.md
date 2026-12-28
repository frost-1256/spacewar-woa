[English](glyph-haptics.md) | 日本語

# Glyph LED（`AW21018`）＆ ハプティクス（`PM8350B`）仕様

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`）。

`spacewar-glyph`（`v1.0.0.3`）および `spacewar-haptics`（`v1.0.0.3`）はいずれもリバースエンジニアリングに基づく独自 OSS カーネルドライバであり、DSDT 変更不要で動作します。

---

# Part A — Glyph LED（`spacewar-glyph` / Awinic `AW21018`）

## A.1 ボード配線＆共有バス保護（**PROVEN**）

| 項目 | 値 | 備考 |
|---|---|---|
| チップ / アドレス | Awinic **AW21018** @ **`0x20`** | AD0=AD1=GND；ブロードキャスト `0x1C` 応答；チップ ID **`0x02`**（`RESET` `0x70` 読出） |
| I2C バス | `QUP0 SE1` (`0x00984000`) — **GPIO4 (SDA), GPIO5 (SCL)** | TLMM オープンドレイン駆動（`IO[1]` 常時 `0`、`CTL[9]` のみ切替）、≤100 kHz（`tHold=1µs`, `tSetup=4µs`, `tHigh=5µs`） |
| Enable ピン | **GPIO18** (`0x0F112000`) | Active-HIGH プッシュプル、pull-up、2 mA（出力許可前にラッチ）。**DTS 上は `RTC6226` IRQ と共有** |
| 同居デバイス | `FSA4480` (`0x42`), `RTC6226` (`0x64`), `PM8008` (`0x08/09, 0x0C/0D`) | 共有バス。`EpiGlyph` は他アドレスに触れない |

- **フェイルクローズ所有権ガード（`tlmm_i2c.hxx`）：** **全エッジ直前**に `IO` と `CTL`（`0x3FF` 管理ビット）を読み戻し、別マスターの横取りを検知したら即座に転送を打ち切り以降そのピンを触らない（`PinsLost = -8`）。`1` 出力中に SDA が Low なら即時解放（`ArbitrationLost = -9`）。
- **時間予算：** SCL ストレッチ予算 `3,000 µs`、リカバリクロック（最大 9 回）前の無通信待機 `1,000 µs`、フレーム期限 `100 ms`、開始期限 `500 ms`。

## A.2 `AW21018` レジスタマップ（**PROVEN**）

| アドレス | 名称 | ビット / 機能 | リセット |
|---|---|---|---|
| `0x20` | `GCR` | `[7]` `APSE`, `[6:4]` `CLKFRQ` (`0`=16 MHz), `[2:1]` `PWMRES` (`2`=12-bit / 4 kHz), `[0]` `CHIPEN`。動作値 = **`0x85`** | `0x00` |
| `0x21`–`0x44` | `BR00L/H`..`BR17L/H` | 12-bit PWM 輝度（`L`: 7:0, `H`: 11:8） | `0x00` |
| `0x45` | `UPDATE` | `0x00` 書込で `BR`/`SL` 反映（`BR00L`..`UPDATE` は連続 37 B 転送可） | WO |
| `0x46`–`0x57` | `SL00`–`SL17` | チャンネル別 DC 電流スケーリング | `0x00` |
| `0x58` | `GCCR` | 全体電流（**量産品 `0xA0`**；T0 試作機の `0x20` は暗すぎる） | `0x00` |
| `0x5A`–`0x5D` | `OSDCR` / `OSST0..2` | 開放/短絡検出（未使用） | `0x00` |
| `0x5E` | `OTCR` | 過熱保護（`[4]` `OTST`, `[3]` `OTPD`, `[2]` `OTDIS`） | `0x00` |
| `0x5F` | `SSCR` | `[7:5]` `DCPWM`, `[4]` `SSE` | `0x00` |
| `0x60` | `UVCR` | `[7:6]` `REXT_ST`, `[5]` `UVST`, `[4]` `PUST`, `[1]` `UVPD`, `[0]` `UVDIS`（`EpiGlyph` は `0x00` を書き保護を**有効維持**） | `0x00` |
| `0x61` | `GCR2` | `[4]` `BSDIS`, `[3:2]` `UDMD`, `[1]` `SBMD`, `[0]` `RGBMD` | `0x00` |
| `0x62` | `GCR3` | スルーレート | `0x00` |
| `0x70` | `RESET` | 書込 `0x00` = ソフトリセット、**読出 = チップ ID `0x02`** | `0x02` |

- **平均電流式：** `I_avg = (160 V / R_EXT) × (GCCR / 255) × (SL / 255) × (BR / 4096)`。
- **純正上限保護：** `GCCR` 上限 **`0xA0`**、全チャンネルで `GCCR × SL <= 0xA0 × 純正 SL` を書込途中も含め厳守。

### 量産品 `SL` テーブル（EVT/DVT/PVT）＆ 15 ゾーン `LampArray` 対応（**実機 `PROVEN`、`EpiGlyph v1.0.0.4` / `wiring=7`**）

| Lamp | GDK ゾーン | CLI | Ch | LED | (x, y) mm | 量産 `SL` | T0 `SL` |
|---:|---|---|---:|---:|---|---:|---:|
| 0 | A1 camera | `camera` | 6 | 7 | (13.7, 21.0) | **`0xE9`** | `0xB2` |
| 1 | B1 diagonal | `diagonal` | 0 | 1 | (58.0, 18.5) | **`0x50`** | `0x44` |
| 2 | C1 ring 右上 | `ring1` | **3** | **4** | (56.4, 42.0) | **`0xBF`** | `0xD6` |
| 3 | C2 ring 左上 | `ring2` | **4** | **5** | (18.2, 43.6) | **`0xBF`** | `0x3E` |
| 4 | C3 ring 左下 | `ring3` | **1** | **2** | (8.6, 103.2) | **`0xBD`** | `0x90` |
| 5 | C4 ring 右下 | `ring4` | **2** | **3** | (65.0, 107.3) | **`0xBD`** | `0x90` |
| 6 | E1 dot | `dot` | 15 | 16 | (37.9, 151.6) | **`0x07`** | `0x06` |
| 7..14 | D1_1 (下)..D1_8 (上) | `bar1`..`bar8` | **`7,14,13,9,11,8,10,12`** | **`8,15,14,10,12,9,11,13`** | x=37.9, y=145.7..129.5 | **`0x07`** | `0x06` |
| — | 赤色録画 LED | `red` | 16 | 17 | 斜線下部 | **`0x2A`** | `0x46` |
| — | 未実装 | `ch5`, `ch17` | 5, 17 | 6, 18 | — | **`0x00`** | `0x00` |

> [!NOTE]
> 白色マスク = `0x0FFDF`。リング C1–C4 とバー D1_1–D1_8 の物理対応は 2026-12-28 に実機ウォークテストで確定（`PROVEN`、`wiring=7`）。ハードウェアチャンネルごとの `SL` 上限（`ch1/2=0xBD`, `ch3/4=0xBF`）は物理チャンネル基準で維持されます。

## A.3 HID `LampArray` ＆ `\\.\EpiGlyph` IOCTL（**PROVEN**）

- **VHF HID LampArray：** HUT v1.5 §26、Kind = Chassis (`7`)、Purpose = Accent、最小間隔 `16 ms`、VID/PID `1209:0001`（pid.codes テスト ID）。Gamma 2.2 LUT：`luma = (54R + 183G + 19B) / 256`、`level = 4095 × (luma × intensity)^2.2`。
- **IOCTL ベース：** `CTL_CODE(0x8E61, 0x800 + fn, METHOD_BUFFERED, access)`。

| 機能番号 | IOCTL | アクセス | ペイロード |
|---:|---|---|---|
| 0 | `IOCTL_EPIGLYPH_STATUS` | READ | out: `EPIGLYPH_STATUS`（バス非アクセス） |
| 1 | `IOCTL_EPIGLYPH_PROBE` | READ | out: `EPIGLYPH_PROBE`（`0x71` レジスタ＋有効ビットマップ） |
| 2 | `IOCTL_EPIGLYPH_SET` | WRITE | in: `{ULONG Mask; USHORT Levels[18];}`（直接制御へ遷移） |
| 3 | `IOCTL_EPIGLYPH_RELEASE` | WRITE | HID `LampArray` へ制御返還 |
| 4 | `IOCTL_EPIGLYPH_SET_GLOBAL_CURRENT` | WRITE | in: `ULONG` `1..160` |
| 5 | `IOCTL_EPIGLYPH_SET_SCALING` | WRITE | in: `{ULONG Mask; UCHAR Scaling[18];}` |
| 6 | `IOCTL_EPIGLYPH_GET_CURRENTS` | READ | out: `EPIGLYPH_CURRENTS` |
| 7 | `IOCTL_EPIGLYPH_GET_DIAGNOSTICS` | READ | out: `EPIGLYPH_DIAGNOSTICS`（ピン CTL/IO・統計） |

---

# Part B — ハプティクス（`spacewar-haptics` / `PM8350B` HV Haptics）

## B.1 SPMI PMIC Arbiter v5（`0x50020000`, **PROVEN**）

| 領域 | 物理ベース | サイズ | オフセット式 / アクセス |
|---|---|---|---|
| `core` | `0x0C440000` | `0x1100` | Ver `+0x000` (`0x5xxxxxxx`)；APID マップ `+0x900 + 4*APID`（512 APID, PPID=`[19:8]`） |
| `cnfg` | `0x0C40A000` | `0x26000` | 所有 EE `+0x700 + 4*APID` (`[2:0]`; APPS = EE **`0`**) |
| `obsrvr` | `0x0E600000` | `0x100000` | 読出：`obsrvr + EE*0x10000 + APID*0x80`（opcode `1` Ext Read Long のみ） |
| `chnls` | `0x0C600000` | `0x2000000` | 書込：`chnls + APID*0x10000`（opcode `0` Ext Write Long） |
| `intr` | `0x0E700000` | `0xA0000` | マップ禁止 |

- チャネルレジスタ：`0x00 CMD` (`[31:27]` op, `[11:4]` reg, `[2:0]` bytes-1), `0x08 STATUS` (bit 0 `DONE`, 1 `FAIL`, 2 `DENIED`, 3 `DROPPED`), `0x10/14 WDATA0/1`, `0x18/1C RDATA0/1`。待機上限 `1,000 µs`。
- **実機 PM8350B (SID 3) 検出結果：** `HAP_CFG` `0x3F0` → **APID 161, EE 0** (`0x15/0x0A`, rev `2`)；`HAP_PTN` `0x3F1` → **APID 162, EE 0** (`0x15/0x0B`, rev `2`)；`HAP_BOOST` `0x3F2` → **APID 40, EE 3** (`0x31/0x01`, rev `0.1`, 読取専用, **`HW_CTRL_FOLLOW=0xE0`**)。
- `qcspmi` とチャネル非重複で共存。**`HWN1` (`QCOM0A69`) は同時有効化禁止。**

## B.2 レジスタマップ（`HAP_CFG` `0xF000`, `HAP_PTN` `0xF100`, `HAP_BOOST` `0xF200`）

| ブロック | オフセット | 名称 | ビット / 備考 |
|---|---|---|---|
| 共通 | `0x00/01/04/05` | `REV1/2`, `TYPE`, `SUBTYPE` | 全書込前にゲート検証 |
| `CFG` | `0x09/0A` | `STATUS_DATA` | FIFO 残量（`0x70=5`, `0x71=0x80` 後） |
| `CFG` | `0x0C` | `FAULT_STATUS` | `[2]` 短絡, `[1]` 自動共振, `[0]` 電源未準備 |
| `CFG` | `0x46` | `EN_CTL` | `[7]` モジュール有効（再生後 `0x80` 維持；短絡/WDT 時のみクリア） |
| `CFG` | `0x48` | `VMAX` | **`50 mV`/段**（切り捨て） |
| `CFG` | `0x49` | `DRV_WF_SEL` | `[1:0]` `1`=サイン波, `[4]` `0`=2 の補数 |
| `CFG` | `0x4A` | `AUTO_SHUTDOWN_CFG` | 読取専用（実機 `0x00`、ビット配置不明） |
| `CFG` | `0x4C` | `SPMI_PLAY` | `[7]` play, `[3]` brake, `[2:0]` src (`0` FIFO, `1` `DIRECT_PLAY`, `2` `PATTERN1`, `3` `PATTERN2`, `4` SWR) |
| `CFG` | `0x50` | `BRAKE_MODE_CFG` | `[7:6]` `1` クローズドループ, `[3:2]` ゲイン, `[1:0]` 波形 (`0x41`) |
| `CFG` | `0x5C/5D` | `TLRA_OL` | 12-bit, `5 µs`/段。`5880 µs` (170 Hz) → 自動校正時 **`1204` (`0x4B4`)** (`×1024/1000`)、非校正時 `1176` (`0x498`) |
| `CFG` | `0x63` | `AUTORES_CFG` | `[7]` 自動共振（`DIRECT_PLAY` 時 ON、パターン時 OFF） |
| `CFG` | `0x66` | `FAULT_CLR` | `0x07` 書込 |
| `CFG` | `0x68` | `VSET_CFG` | `[0]` 電源 ready 強制 |
| `CFG` | `0x72` | `CAL_EN` | `[3:2]` `1`=自動 RC 校正 (`0x04`) |
| `PTN` | `0x20..0x24, 0x2A` | FIFO (rev 2) | `DIN` (`0x20..23`, 640 サンプル, 4 B 単位), `RATE` (`0x24`), `EMPTY` (`0x2A`) |
| `PTN` | `0x26` | `DIRECT_PLAY` | 振幅 `0..255` |
| `PTN` | `0x30/31` | `PTRN1_TLRA` | パターン 1 周期 |
| `PTN` | `0x34..0x4B` | `PTRN1_CFG` | 8 サンプル × 3 B |
| `PTN` | `0x70..0x77` | `BRAKE_AMP` | 純正 `{0xFF, 0x3F, 0x1F, 0,0,0,0,0}` |
| `BOOST` | `0x0B / 0x41 / 0x46 / 0x70` | `STATUS4 / HW_FOLLOW / VREG_EN / CLAMP` | 読取専用；`HW_FOLLOW & 0x80` 必須 |

> [!NOTE]
> `spacewar` では PBS/SDAM（`sdam@9d00`）トリガは不要 — `HAP_BOOST` がハードウェアで `HAP_CFG` に追従します（`HW_CTRL_FOLLOW=0xE0`、実機 **PROVEN**）。

## B.3 安全上限・プリセット・`\\.\EpiHaptics` IOCTL

| モード | 電圧上限 | 最大時間 | 追加保護 |
|---|---|---|---|
| `DIRECT_PLAY` | **`1250 mV`** (code 25; 定格 `Vrms=1270 mV`) | `2000 ms` | 自動共振 ON、ブレーキ ON |
| プリセット / FIFO | **`3600 mV`** (`qcom,wf-vmax-mv`) | `500 ms` | 実機確認済：`tick` (2400 mV), `click`, `heavy`, `double`, `thud` |
| 高電圧パルス（明示指定） | **`9150 mV`** (`qcom,vmax-mv`) | **`50 ms`** | 直前にパルス長の `20×` 休止必須（**実機未検証 = `OPEN`**） |

- **`DutyGuard` 熱モデル（リーキーバケット）：** 容量 `9150² × 50,000` mV²·µs、放熱レート `1270²` mV²/µs（連続約 10 回/秒、バースト約 30 回/秒）。
- **二重ウォッチドッグ：** PASSIVE の `StopTimer`＋DISPATCH の `Backstop`（予定終了 `+400 ms`）。※`buzz` 中の OS クラッシュ時はソフトで停止不可。
- **IOCTL ベース：** `CTL_CODE(0x8E63, 0x800 + fn, METHOD_BUFFERED, access)`。機能：`0` `PROBE`, `1` `STATUS`, `2` `STOP`, `3` `PLAY_DIRECT`, `4` `PLAY_EFFECT` (`0..10`), `5` `PLAY_FIFO`（最大 `256` サンプル、レート `0=5880µs`, `1=2940µs`, `2=1470µs`, `3=735µs`, `8=8 kHz`）。
