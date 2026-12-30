[English](README.md) | 日本語

# SM7325 / Nothing Phone (1) (`spacewar`) — ハードウェア＆プロトコル完全詳細仕様

最終更新：**2026-12-30** — 対象：**Nothing Phone (1)**（`A063` / `spacewar` / Qualcomm Snapdragon 778G+ `SM7325`）、**Windows 11 ARM64 (22H2)**。

本ディレクトリは、リバースエンジニアリングおよび静的解析に基づく独自 OSS Windows 11 ARM64 ドライバ群で検証・実装された仕様を網羅した詳細リファレンスです。Qualcomm バイナリ、ファームウェア、鍵、生ダンプ、私的な環境パスは**一切含みません**。

## 仕様書一覧

| 文書 | 対象範囲 | 主な状態 |
|---|---|---|
| **[display-gpu.ja.md](display-gpu.ja.md)** | 表示（`MDSS`/`MDP`/`DSI0`/`RM692E5`/`DSC`）、Adreno 642L GPU、GMU CM3、Adreno SMMU、ZAP PAS、WDDM 2.2 / Turnip / D3D11+D3D12 FL 12.0、GICv3 IRM=1 修正、`v20.0.2.209`（`W-7b-2`/`W-5a`） | **PROVEN**（実機稼働） |
| **[audio.ja.md](audio.ja.md)** | `\Device\GLINK` ABI（`0xC0` B）、Q6APR（`apr_audio_svc`）、APPS SMMU CB22（`PA \| 1<<32`）、デュアル TFA9873（`0x34`/`0x35`、GPIO101）、WCD9385 SoundWire TX＋Bolero TX マクロ（`AMIC3`/`AMIC5`）、`FSA4480` メモ | スピーカー・`AMIC3`/`AMIC5` **PROVEN**；`AMIC1` 無音（`OPEN`）；`FSA4480` `PLANNED` |
| **[glyph-haptics.ja.md](glyph-haptics.ja.md)** | Awinic AW21018（`0x20`、GPIO4/5/18、`LampArray` 15 ゾーン）、PM8350B HV Haptics（170 Hz LRA）SPMI PMIC Arbiter v5（`0x50020000`）、`DutyGuard`・二重ウォッチドッグ | **PROVEN**（実機稼働；FIFO／>3.6 V パルスは `OPEN`） |
| **[sensors.ja.md](sensors.ja.md)** | FastRPC GLINK（`fastrpcglink-apps-dsp`）、APPS SMMU SID `0x1803`–`0x1805` CB38–40、`adsp_default_listener` / `apps_std` RPC、`\\.\IPC` QMI / SSC protobuf、UMDF2 `SensorsCx0102` | **PROVEN**（5 センサー＋360° 自動回転） |
| **[power-usbc-thermal.ja.md](power-usbc-thermal.ja.md)** | PMIC GLINK（`EpiPmicGlink`）、`qcpmicglink7325.sys` IOCTL ＆罠、`spacewar_adsp.mbn` 電力符号反転、UCSI 1.x メールボックス、`UrsCx` OTG ロール切替、`STWLC38` Qi RX / 5 W 逆給電、TSENS v2.6（全 27 ch） | **PROVEN**（実機稼働、`EpiPmicGlink`・`STWLC38`・全 27 ch TSENS 含む） |
| **[platform-boot-buses.ja.md](platform-boot-buses.ja.md)** | 純正 `abl`/`xbl`/`xbl_config`、単体 Das U-Boot `boot_<slot>`、`qcpep`/`apps_rsc` DRV2/`cmd-db`/`qcabd`/`qcppx`、`qcglink`/`qcspmi`/`qcpil`/`qcsubsys`/`qci2c`、UFS 3.x、DSDT `v36` 未割当 42 ノード、Windows 固有注意点（`0x124`/`0x10E`/`COL01`/`0x10D`） | U-Boot/UFS/ADSP/`0x124` **PROVEN**；`qcpep`/XBL/ABL 内部 **STATIC** |
| **[touch-connectivity-camera.ja.md](touch-connectivity-camera.ja.md)** | `spacewar-ft3680`（`v24.0.0.8` 6 MHz `EpiSpi`＋`GpioInt`＋DT2W）、WCN6750 Wi-Fi ＆ BT (`BTH0`)、3 眼カメラ/CCI/CSIPHY/PM8350C フラッシュ（`spacewar-camera`）、NFC（`nq@28`）、Venus (`PAS 9`) | タッチ/Wi-Fi/BT/カメラ/フラッシュ **PROVEN**；NFC/Venus **STATIC** |
| **[planned/](planned/README.ja.md)** | Tier 1〜9 の独自 OSS ドライバ実装向け詳細設計書 12 本（ヘッドセット/Batt/Thermal、GPIO/SPMI、SMMU/USB/UCSI、IPC/PIL/QRTR、BT/NFC/GNSS、Venus/CDSP、UDFPS/`QcTrEE`、Wi-Fi `ath11k`、Modem/VoLTE、Akatsuki Tier 8、`EpiPep`） | **混在**（UDFPS・Akatsuki FL 12.0・Modem Stage 1C は **PROVEN**、残りは `PLANNED`/`STATIC`） |

## 根拠ステータスラベル

| ラベル | 意味 |
|---|---|
| **PROVEN** | Nothing Phone (1) 実機で検証済み（またはバイナリ／ダンプと実機動作の両方で確定） |
| **STATIC** | バイナリ逆アセンブル、純正 DTS/DSDT、純正ファーム、公開ヘッダから確認。Windows 実機未確認 |
| **INFERENCE** | 確認済み事実からの論理的推定（実機で直接観測されていない） |
| **OPEN** | 実機プローブ等で切り分けが必要な未解決項目 |
| **EXCLUDED** | 根拠により否定された仮説（再検討しない） |
| **PLANNED** | 未実装の今後対応予定項目 |

---

## 1. マスター物理 MMIO マップ

| サブシステム | ブロック | 物理ベース | サイズ / 範囲 | 備考 | 根拠 |
|---|---|---|---|---|---|
| クロック | `GCC` | `0x00100000` | — | 常時給電 GCC ルート。`0x00117004/008` QUP0 AHB、`0x0011726C/270` QUP0 S2、`0x00152000` GPU/QUP 投票 | STATIC / PROVEN (GPU) |
| QUP0 | `SE1` (`I2C2`) | `0x00984000` | `0x4000` | 共有バス（GPIO4/5）：`AW21018` `0x20`、`FSA4480` `0x42`、`RTC6226` `0x64`、`PM8008`。`qci2c7325` は使用禁止 | STATIC |
| QUP0 | `SE2` (`I2C3`) | `0x00988000` | `0x4000` | APPS 専有バス（GPIO8/9）：デュアル `TFA9873`（`0x34`/`0x35`）。IRQ SPI 603（`0x25B`）/ GSI 635（`0x27B`） | STATIC |
| LPASS | `RX macro` | `0x03200000` | `0x1000` | Bolero RX マクロ（ヘッドセット用） | STATIC |
| LPASS | `SWR RX master` | `0x03210000` | `0x2000` | SoundWire RX（ヘッドセット＋ハプティクススレーブ） | STATIC |
| LPASS | `TX macro` | `0x03220000` | `0x1000` | Bolero TX マクロ（ADSP HW 投票 3 & 4 必須） | PROVEN |
| LPASS | `SWR TX master` | `0x03230000` | `0x2000` | SoundWire TX v1.6（`0x01060000`）、CPU1 FIFO セット | PROVEN |
| LPASS | `SWR TX clk-gate` | `0x032A90A8` | `4` | bit 1 クリアで HW クロックゲーティング無効化 | PROVEN |
| LPASS | `VA macro` | `0x03370000` | `0x1000` | Bolero v2.0 ID（`+0xC0=0x01`, `+0xC4=0x0F`）＆ FS-gen | PROVEN |
| LPASS | `LPI TLMM` | `0x033C0000` | `0x20000` | ピンあたりストライド `0x1000` | PROVEN |
| LPASS | `LPI slew` | `0x0355A000` | `4` | RX/TX 共有スルーレジスタ（`TX \|= 0x55`） | PROVEN |
| GPU | `Adreno 642L` | `0x03D00000` | — | コアレジスタ領域（`GBIF` `+0xF000`、`GMU` TCM/ページ `0x03D7D000`..`0x03D8EFFF`） | PROVEN |
| GPU | `GMU Page C / A / B` | `0x03D7D000` / `0x03D7E000` / `0x03D8E000` | 各 `0x1000` | DWORD `0x1F400`、`0x1F800`、`0x23800` | PROVEN |
| GPU | `GPU_CC` | `0x03D90000` | `0x9000` | GPU クロックコントローラ | PROVEN |
| GPU | `Adreno SMMU` | `0x03DA0000` | `0x17000` | 専用 SMMUv2（`CB0` GPU、`CB1` GMU） | PROVEN |
| GPU | `GMU RSCC` | `0x03DE0000` | `0x2000` | RPMh サブシステムスリープ制御 | PROVEN |
| 表示 | `DP_PHY_REGS` | `0x088E0000` | `0x10000` | DP PHY（`spacewar` Type-C では未使用） | STATIC |
| 表示 | `MDP_REGS` (`MDSS`) | `0x0AE00000` | `0x200000` | `CTL_0` (`+0x16000`), `INTF_1` (`+0x36000`), `DSC_0` (`+0x81000`), `DSI0` (`+0x94000`), `DSI0_PHY` (`+0x94400`), `DSI0_PLL` (`+0x94900`) | PROVEN |
| 表示 | `DISP_CC` | `0x0AF00000` | `0x2000` | 表示クロックコントローラ（`PLL0`, `MDP_CFG`） | PROVEN |
| サーマル | `TSENS0` `SROT` / `TM` | `0x0C222000` / `0x0C263000` | — | `qcom,tsens26xx`、15 ch（`0..14`: AOSS, Little 0..3, Big 4..7） | STATIC |
| サーマル | `TSENS1` `SROT` / `TM` | `0x0C223000` / `0x0C265000` | — | `qcom,tsens26xx`、12 ch（`0..11`: AOSS, GPU, NPU, Video, DDR, Modem, Camera） | STATIC |
| SPMI | `cnfg` | `0x0C40A000` | `0x26000` | PMIC Arbiter v5 所有権（`+0x700 + 4*APID`） | PROVEN |
| SPMI | `core` | `0x0C440000` | `0x1100` | バージョン（`0x50020000`）＆ APID マップ（`+0x900 + 4*APID`、512 APID） | PROVEN |
| SPMI | `chnls` | `0x0C600000` | `0x2000000` | 書き込みチャネル（`+APID*0x10000`） | PROVEN |
| SPMI | `obsrvr` | `0x0E600000` | `0x100000` | 読み出しチャネル（`+EE*0x10000 + APID*0x80`） | PROVEN |
| SPMI | `intr` | `0x0E700000` | `0xA0000` | 割り込み領域（`EpiHaptics` はマップしない） | STATIC |
| GPIO | `TLMM` ピン | `0x0F100000` | `0x300000` | 親ブロック `0x0F000000`。ピンレジスタは **`0x0F100000 + 0x1000 * n`**（`CTL +0`, `IO +4`） | PROVEN |
| SMMU | `APPS SMMU` | `0x15000000` | `0x100000` | SMMUv2（`IDR0=0x4C017E4B`, `IDR1=0x6000003D`, 75 SMR, 61 CB, CB0=`+0x80000`） | PROVEN |
| RAM | UEFI POST FB | `0xE1000000` | `1080×2400×4` | `pitch=4320`、format `21` または `22`（64B 非整列ピッチ） | PROVEN |

> [!CAUTION]
> **LPASS クロックコントローラ** `0x03000000`、`0x03380000`、`0x03900000` には**絶対に触れないでください**（ADSP ファームウェア専有）。未給電の LPASS/QUP レジスタを読むと捕捉不能な `WHEA_UNCORRECTABLE_ERROR`（`0x124`）になります。

---

## 2. マスター SPMI PMIC Arbiter v5 リソースマップ

実機確認済みアービタバージョン：**`0x50020000`**（`qcom,ee = 0`, APPS）。

| Slave (SID) | PMIC | ペリフェラル | PPID | APID | 所有 EE | TYPE / SUBTYPE | Rev2.Rev1 | アクセス | 根拠 |
|---:|---|---|---|---:|---:|---|---|---|---|
| 1 | PM7325 | `L17` (1.8 V) | `0x1D1` (page `0xD100`) | — | — | `0x04` (LDO) | — | `qcspmi` 読取のみ（`0x85B5240C`）；実機 **OFF**（HPH 専用） | PROVEN |
| 1 | PM7325 | `L18` (1.8 V) | `0x1D2` (page `0xD200`) | — | — | `0x04` (LDO) | — | `qcspmi` 読取のみ；実機 **ON**（`EN_CTL=0x80`, 1800 mV） | PROVEN |
| 3 | PM8350B | `HAP_CFG` | `0x3F0` (`0xF000`) | `161` | **`0`** | `0x15` / `0x0A` | `2` | R/W（`EpiHaptics`） | PROVEN |
| 3 | PM8350B | `HAP_PTN` | `0x3F1` (`0xF100`) | `162` | **`0`** | `0x15` / `0x0B` | `2` | R/W（`EpiHaptics`） | PROVEN |
| 3 | PM8350B | `HAP_BOOST` | `0x3F2` (`0xF200`) | `40` | **`3`** | `0x31` / `0x01` | `0.1` | **読取専用**（`obsrvr`）；`HW_CTRL_FOLLOW=0xE0` | PROVEN |

> [!NOTE]
> 旧メモの `0x4000 + 0x100*(n-1)` は Type `0x09` の誤ページを指します。PM7325/PM8350C で実機確認済みのページ式は **`0xC100 + 0x100*(n-1)`**（`TYPE=0x04`）です。

---

## 3. マスター TLMM / LPI GPIO・バスマップ

### メイン TLMM（`0x0F100000 + 0x1000 * n`）

| GPIO | CTL 物理 | FUNC_SEL | 機能 | 電気設定 / 極性 | 所有者 / 備考 | 根拠 |
|---:|---|---:|---|---|---|---|
| 4 | `0x0F104000` | 0 (BB) / 1 (QUP) | `QUP0 SE1` I2C **SDA** | オープンドレイン, pull-up, 2 mA (`0x003` BB / `0x007` QUP) | `EpiGlyph`（所有権ガード付き；`FSA4480`/`RTC6226`/`PM8008` 共有） | PROVEN |
| 5 | `0x0F105000` | 0 (BB) / 1 (QUP) | `QUP0 SE1` I2C **SCL** | オープンドレイン, pull-up, 2 mA | `EpiGlyph` | PROVEN |
| 8 | `0x0F108000` | 0 (BB) / 1 (QUP) | `QUP0 SE2` I2C **SDA** | オープンドレイン, pull-up, 2 mA (`0x007` QUP) | `EpiAudio`（`TFA9873` `0x34`/`0x35`） | PROVEN |
| 9 | `0x0F109000` | 0 (BB) / 1 (QUP) | `QUP0 SE2` I2C **SCL** | オープンドレイン, pull-up, 2 mA | `EpiAudio` | PROVEN |
| 18 | `0x0F112000` | 0 | `AW21018` **EN** | プッシュプル, **Active-HIGH**, pull-up, 2 mA | `EpiGlyph`（DTS 上は `RTC6226` IRQ と共有のためガード） | PROVEN |
| 81 | `0x0F151000` | 0 | `FT3680` タッチ **IRQ** | `GpioInt`, `PASSIVE_LEVEL` | `spacewar-ft3680`（QUP1 SE5 `\_SB.SP14` 6 MHz SPI） | PROVEN |
| 83 | `0x0F153000` | 0 | `WCD9385` コーデック **RST** | **Active-LOW**, 16 mA, pull なし (`0x3C0`) | `EpiAudio`（起動時 `CTL=0x001`, `IO=0`） | PROVEN |
| 96 | `0x0F160000` | 1 | `pri_mi2s` MCLK | **未使用** | `TFA9873` は BCLK から PLL 生成 | STATIC |
| 97 | `0x0F161000` | 1 | `mi2s0_sck` (BCLK) | 8 mA, pull なし (`0x2C4` 動作 / `0x001` 待機) | `EpiAudio` (3.072 MHz) | PROVEN |
| 98 | `0x0F162000` | 1 | `mi2s0_data0` (**SD0**) | 8 mA, pull なし (`0x2C4` / `0x001`) | `EpiAudio`（アンプ → SoC 電流センス返却） | PROVEN |
| 99 | `0x0F163000` | 1 | `mi2s0_data1` (**SD1**) | 8 mA, pull なし (`0x2C4` / `0x001`) | `EpiAudio`（SoC → アンプ再生） | PROVEN |
| 100 | `0x0F164000` | 1 | `mi2s0_ws` (WS) | 8 mA, pull なし (`0x2C4` / `0x001`) | `EpiAudio`（48 kHz 内部 WS） | PROVEN |
| 101 | `0x0F165000` | 0 | `TFA9873` **RST** | **Active-HIGH**（GPIO83 と逆極性！） | `EpiAudio`（共有リセット；FUNC_SEL=1 禁止） | PROVEN |

### LPI TLMM（`0x033C0000 + 0x1000 * n`）

| LPI ピン | 物理 | 信号 | 動作時 | 待機時 | スルー設定 (`0x0355A000`) | 根拠 |
|---:|---|---|---|---|---|---|
| 0 | `0x033C0000` | SWR TX CLK | `0x004` | `0x005` | `[1:0] = 1` | PROVEN |
| 1 | `0x033C1000` | SWR TX DATA0 | `0x006` | `0x006` | `[3:2] = 1` | PROVEN |
| 2 | `0x033C2000` | SWR TX DATA1 | `0x006` | `0x005` | `[5:4] = 1` | PROVEN |
| 14 | `0x033CE000` | SWR TX DATA2 | `0x006` | `0x005` | `[7:6] = 1` | PROVEN |

### I2C デバイスアドレス

| バス | アドレス (7-bit) | デバイス | 備考 | 根拠 |
|---|---:|---|---|---|
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x20` | Awinic `AW21018` | ブロードキャスト `0x1C` も応答；チップ ID `0x02` | PROVEN |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x42` | `FSA4480` | USB-C アナログオーディオ切替（`PLANNED`） | STATIC |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x64` | `RTC6226` | FM レシーバ（未使用） | STATIC |
| QUP0 SE1 (`0x00984000`, GPIO4/5) | `0x08/09, 0x0C/0D` | `PM8008` | カメラ用レギュレータ（未使用） | STATIC |
| QUP0 SE2 (`0x00988000`, GPIO8/9) | `0x34` | `TFA9873` N1B0（左/上） | 受話口側、スロット 0、rev `0x0B73` | PROVEN |
| QUP0 SE2 (`0x00988000`, GPIO8/9) | `0x35` | `TFA9873` N1B0（右/下） | 下側スピーカー、スロット 1、rev `0x0B73` | PROVEN |
| SSC I2C 2（ADSP 管理） | `0x68` | `ICM4x6xx` | 加速度＋ジャイロ（IRQ 103） | PROVEN |
| SSC I2C 2（ADSP 管理） | `0x30` | `MMC56x3x` | 地磁気（ポーリング） | PROVEN |
| SSC I2C 2（ADSP 管理） | `0x48` | `STK32660` (`STK3A6x`) | 照度＋近接（IRQ 142, DRI=1） | PROVEN |

---

## 4. マスター SMMU Stream ID / Context Bank マップ

### APPS SMMU（`0x15000000`、`sCR0 = 0x00200402`、`USFCFG = 1` 未一致ストリームはフォールト）

| SID | SMR / S2CR | CB | CB 物理 | 名称 | `SCTLR.M` | アドレス規則 | 根拠 |
|---|---|---|---|---|---:|---|---|
| `0x1801` | `SMR[23]=0x80001801` / `S2CR[23]=0x16` | 22 | `0x15096000` | `S1_AUDIO_1` | 0 | `PA \| (1ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN（再生/録音） |
| `0x1803` | `SMR[39]=0x80001803` / `S2CR[39]=0x26` | 38 | `0x150A6000` | `S1_ADSP_2`（FastRPC） | 0 (`0x0C736302`) | `PA \| (3ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN |
| `0x1804` | `SMR[40]=0x80001804` / `S2CR[40]=0x27` | 39 | `0x150A7000` | `S1_ADSP_3`（FastRPC） | 0 (`0x36716708`) | `PA \| (4ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN（SMMU 検査） |
| `0x1805` | `SMR[41]=0x80001805` / `S2CR[41]=0x28` | 40 | `0x150A8000` | `S1_ADSP_4`（FastRPC） | 0 (`0x1BE30712`) | `PA \| (5ULL << 32)`, `PA+Size <= 4 GiB` | PROVEN（SMMU 検査） |
| `0x180F` | — | 24 (`0x18`) | — | USB Audio | 0 (INF) | — | STATIC |
| `0x1826` | — | 23 (`0x17`) | — | SLIMbus | 0 (INF) | — | STATIC |
| MDP | — | 4 | — | `VIG0` スキャンアウト | 0 (`0xE0`) | 物理バイパス（Segment 2 < 4 GiB） | PROVEN |

### Adreno SMMU（`0x03DA0000`、`Epinephrine` 専有、`IDR0=0x4C017E06`, `IDR1=0x30000007`, `sCR0=0x002C0406`）

| SMR スロット | Stream ID / Mask | CB | 所有 | 根拠 |
|---:|---|---|---|
| `SMR0` | `ID 5`, mask `0x400` | `CB1` (W-2b) | GMU CM3 | PROVEN |
| `SMR1` | `ID 0`, mask `0x400` | `CB0` | GPU 3D/CP（`TTBR0`＋`TTBR1` エイリアス） | PROVEN |
| `SMR2` | `ID 1`, mask `0x400` | `CB0` | GPU | PROVEN |

---

## 5. マスター GLINK チャネル＆オーナー（`SMEM` / `lpass`）

| チャネル名 | 対向 SS | 所有 / クライアント | プロトコル / 用途 | 根拠 |
|---|---|---|---|---|
| `apr_audio_svc` | `lpass` | `EpiAudio.sys`（共有ハブ） | Q6APR（`Q6Core`, `Q6AFE`, `Q6ADM`, `Q6ASM`）再生／録音 | PROVEN |
| `adsp_apps` | `lpass` | `qcadcm7325.sys`（未使用） | GPR / AudioReach — 純正 `spacewar` ADSP と**非互換** | STATIC |
| `fastrpcglink-apps-dsp` | `lpass` | `EpiSensorRpc.sys` | FastRPC 逆呼び出し（`adsp_default_listener` / `apps_std`） | PROVEN |
| `PMIC_RTR_ADSP_APPS` | `lpass` | `qcpmicglink7325.sys` | オーナー `0x800A` (BC), `0x800B` (UCSI), `0x800C` (USBC_PAN), `0x800D` (debug) | PROVEN |
| `PMIC_LOGS_ADSP_APPS` | `lpass` | `EpiPort.sys`（`WLS_PROBE`） | `0x800A`（`0x32/0x34/0x35`）＆ `0x800D`（`0x15`）用の空きチャネル | STATIC / 未検証 |
| `IPCRTR` | `mpss`/`lpass`/`dsps`/`cdsp`/`wpss` | `qcipcrouter7325.sys` | `\\.\IPC` の QMI IPC Router バックエンド（`SNS_CLIENT_SVC` `0x190`, `SERVREG_NOTIF` `0x42`） | PROVEN |

---

## 6. マスター Windows デバイスノード / インタフェース / GUID 一覧

| デバイス / ドライバ | HWID / パス | インタフェース / クラス GUID | 備考 |
|---|---|---|---|
| `qcglink7325.sys` | `\Device\GLINK` | Class `{f9d15453-8335-434c-aa72-fcd925f135f3}` / Query `{dc424aec-4d0f-4a41-8ea6-b33f4ccadf28}` | `GLINK_INTERFACE`（`0xC0` B） |
| `qcsmmu7325.sys` | `ACPI\QCOM0A09` (`MMU0`) | Class `{36079ae4-78e8-452d-af50-0cff78b2f1ca}` / Query `{c178bd17-15dc-4145-a907-61327ec6284d}` | `VCM` ページテーブル（OSS 音声/センサー未使用） |
| `qcpmicglink7325.sys` | `PMGK` | Battery `{f4116444-4837-49a5-b2c7-433fe501f2aa}` / UCSI `{bc8ef524-7dd5-4b44-8846-078f3f43febc}` | SYSTEM ＆ 管理者のみ |
| `qcbattminiclass7325.sys` | `ACPI\QCOM0A2A` | 通知 `{6c7ff145-be42-4ed4-adf1-2ecd06ef23b7}` | コード `0x800A0FA4` |
| `UrsCx` / `UrsSynopsys` | `ACPI\QCOM0A8B` (`URS0`) | ロール切替 `{5e837b9c-19ba-43fc-b8dd-849e6293e543}` | IOCTL `0x2A0008..0x2A0014` |
| `qcusbcucsi7325.sys` | `ACPI\QCOM0AA4` (`UCS0`) | `{86261f2e-b53a-4a26-8f26-327900331cf8}` / `{bc289d6f-6a67-4c83-b84f-68e05f68998a}` | UcmCx 非依存、`PNP0CA0` なし |
| `qcipcrouter7325.sys` | `ACPI\QCOM0A0D` / `\\.\IPC` | — | ACL：`LocalService`＋`Administrators` |
| `qcspmi7325.sys` | `ACPI\QCOM0A0B` / `\Device\Spmi\SUPERUSER` | — | 最大 3 オープン；読取 IOCTL `0x85B5240C` |
| `Epinephrine.sys` | `ACPI\AKAT0001` | WDDM 2.2 KMD | 連携：`epiumd.dll`, `epiumd_vk.dll`, `vulkan_freedreno.dll` |
| `spacewar-ft3680` | `ACPI\FTSX3680` / `\_SB.SP14` | HID タッチ | QUP1 SE5 6 MHz SPI＋GPIO81 IRQ |
| `EpiAudio.sys` | `ROOT\EPIAUDIO` | PortCls WaveRT | スピーカー＋`AMIC3`/`AMIC5` フルデュプレックス |
| `EpiGlyph.sys` | `ROOT\EPIGLYPH` / `\\.\EpiGlyph` | VHF `LampArray` | CTL ベース `0x8E61`、機能 `0x800..0x807` |
| `EpiSensorRpc.sys` | `ROOT\EPISENSORRPC` / `\\.\EpiSensorRpc` | — | KMDF 1.31、SYSTEM ＆ 管理者 |
| `EpiSensors.dll` | `ROOT\EPISENSORS` | UMDF 2.31 `SensorsCx0102` | `LocalService` 権限で稼働 |
| `EpiHaptics.sys` | `ROOT\EPIHAPTICS` / `\\.\EpiHaptics` | — | CTL ベース `0x8E63`、機能 `0x800..0x805` |
| `EpiPort.sys` | `ROOT\EPIPORT` / `\\.\EpiPort` | — | CTL ベース `0x8E64`、機能 `0x800..0x807` |
