[English](audio.md) | 日本語

# オーディオ・ハードウェア＆プロトコル仕様（`spacewar-audio`）

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`、純正 ADSP `ADSP.HT.5.5-00961-LAHAINA-1`）。

リバースエンジニアリングに基づく独自 OSS の Windows **PortCls WaveRT** ドライバ（`EpiAudio.sys`、`ROOT\EPIAUDIO`、`v1.1.0.1`）。Qualcomm コード不含、DSDT 無変更。

> [!IMPORTANT]
> 純正 **`qcadcm7325.sys` は非互換**です。`qcadcm7325.sys` は `adsp_apps` 上で **GPR / AudioReach** を喋りますが、`ADSP.HT.5.5-00961-LAHAINA-1` は **`apr_audio_svc`** 上の **APR** のみ実装しています。

---

## 1. `\Device\GLINK` カーネルインタフェース ABI（**PROVEN**）

- デバイス名：**`\Device\GLINK`**、デバイスクラス：**`{f9d15453-8335-434c-aa72-fcd925f135f3}`**。
- クエリ GUID：**`{dc424aec-4d0f-4a41-8ea6-b33f4ccadf28}`**（`Size = 0xC0`。**`Version`, `Context`, `InterfaceReference`, `InterfaceDereference` はすべて `0`/NULL** — 必ず NULL チェックすること）。
- チャネル：transport `"SMEM"`、remote SS `"lpass"`、name **`"apr_audio_svc"`**（最大 31 文字）。スピーカーとマイクは**1 本の参照カウント共有チャネル**を使う（重複オープンは拒否される）。

### 1.1 `GLINK_INTERFACE` Vtable（`0xC0` B）

| オフセット | 関数 | シグネチャ / 備考 |
|---|---|---|
| `0x00`/`0x02` | `Size` / `Version` | `UINT16`（`0xC0` / `0`） |
| `0x08`/`0x10`/`0x18` | `Context` / `Ref` / `Deref` | NULL |
| `0x20` | `glink_register_link_state_cb` | `(link_id*, priv)` — 既に UP ならスピンロック保持下で同期発火 |
| `0x28` | `glink_deregister_link_state_cb` | `(link_handle)` |
| `0x30` | `glink_open` | `(open_config*, handle*)` |
| `0x38` | `glink_close` | `(handle)` — `REMOTE_DISCONNECTED` 後も必須 |
| `0x40` | `glink_tx` | `(handle, pkt_priv, data, size, u32 options)` — `IRQL <= APC_LEVEL`。**`rx_intent_req_timeout_ms = 1000` を渡す**（`0` は永久待機） |
| `0x48` | `glink_txv` | `(handle, pkt_priv, iovec, size, vprovider, pprovider, u32 options)` |
| `0x50` | `glink_queue_rx_intent` | `(handle, pkt_priv, size)` — コールバック内呼び出し可 |
| `0x58` | `glink_rx_done` | `(handle, ptr, u8 reuse)` — `TRUE` で同一バッファを再投入 |
| `0x60`/`0x68`/`0x70` | `sigs_set` / `local_get` / `remote_get` | シグナルビット |
| `0x78`–`0x90` | QoS スロット | `latency`, `cancel`, `start`, `get_ramp_time`（未使用） |
| `0x98`–`0xB8` | Tracer スロット | `init`, `set_event_cfg`, `log_event`, `size`, `copy`（未使用） |

**ステータス：** `0` 成功、`-1` 引数不正、`-3` OOM、`-4` link down、`-5` intent なし、`-6` 片側未オープン、`-7` close 状態不正、`-8` 非対応、`-9` QoS 失敗、`-10` intent 拒否、`-12` タイムアウト。  
**状態イベント：** `0` `CONNECTED`, `1` `LOCAL_DISCONNECTED`, `2` `REMOTE_DISCONNECTED`。  
**`glink_open_config_type`（`0x90` B）：** `0x00 transport`, `0x08 remote_ss`, `0x10 name`, `0x18 options`, `0x20 priv`, `0x28 notify_rx`, `0x30 notify_rx_tracer_pkt`, `0x38 notify_rxv`, `0x40 notify_tx_done`, `0x48 notify_state`, `0x50 notify_rx_intent_req`, `0x58 notify_rx_intent`, `0x60 notify_rx_sigs`, `0x68 notify_rx_abort`, `0x70 notify_tx_abort`, `0x78 rx_intent_req_timeout_ms`, `0x80/0x88 alloc/free`。  
**`glink_link_id_type`（`0x28` B）：** `0x00 version=1`, `0x08 xport`, `0x10 remote_ss`, `0x18 link_notifier`, `0x20 handle`。既定：16 RX intents × 4096 B（＋要求に応じ最大 +32）。

---

## 2. Q6APR プロトコルと共有メモリ

### 2.1 APR ヘッダ（20 B・リトルエンディアン・**PROVEN**）

| オフセット | フィールド | 型 | 備考 |
|---|---|---|---|
| `0x00` | `hdr_field` | `u16` | コマンド：**`0x0250`**（ver=0, hdr=5 words, type=2 `SEQ_CMD`; 0=event, 1=resp） |
| `0x02` | `pkt_size` | `u16` | 20 B ヘッダ込みの総バイト数 |
| `0x04` | `src_svc` | `u8` | サービス ID（`3` core, `4` AFE, `7` ASM, `8` ADM） |
| `0x05` | `src_domain` | `u8` | **`5`** = APPS（4 ではない） |
| `0x06` | `src_port` | `u16` | ASM: `(session << 8) \| stream`（spk=1, mic=2）；ADM: AFE ポート；他 `0` |
| `0x08` | `dst_svc` | `u8` | `src_svc` と同一 |
| `0x09` | `dst_domain` | `u8` | **`4`** = ADSP |
| `0x0A` | `dst_port` | `u16` | ADM close は COPP ID、他は `src_port` と同一 |
| `0x0C` | `token` | `u32` | エンジン系は bit 31 = 1、`WRITE_V2`/`READ_V2` は bit 31 = 0 |
| `0x10` | `opcode` | `u32` | オペコード |

期待される `AVCS_CMD_GET_FWK_VERSION`（`0x1292C` → `0x1292D`）API バージョン：core `5`, AFE `10`, ASM **`2`**, ADM **`4`**。基本応答：`APR_BASIC_RSP_RESULT` **`0x000110E8`** `{opcode, status}`。

### 2.2 APPS SMMU SID `0x1801` / CB22 共有メモリ（**PROVEN** 再生/録音）

- 実機 APPS SMMU（`0x15000000`）：`sCR0=0x00200402` (`USFCFG=1`)、`SMR[23]=0x80001801`、`S2CR[23]=0x00000016` → **CB22**（`0x15096000`）、stage 1 オフ（`SCTLR.M = 0`）。
- **アドレス式**：**`DspAddr = PA | (1ULL << 32)`**（`lsw = PA[31:0]`, `msw = 1`）。`msw = 0` は未マップ SID `0x1800` となりフォールト。
- **確保**：`MmAllocateContiguousMemorySpecifyCache`、上限 PA `0xFFFFFFFF`、`MmWriteCombined` / `MmNonCached`（`IORT` コヒーレンシ=`0`）、4 KiB 境界＆倍数、**`PA + Size <= 4 GiB`**。`WRITE_V2` 前にフルバリア、`READ_DONE_V2` 後にリードバリア。
- **`ASM_CMD_SHARED_MEM_MAP_REGIONS`（`0x10D92` → `0x10D93`）：** `mem_pool_id=3` (`u16`), `num_regions=n` (`u16`), `property_flag=0` (`u32`, physical), 続けて `n × {shm_addr_lsw, shm_addr_msw, mem_size_bytes}`。

### 2.3 主要オペコード＆パケット構造

| 層 | コマンド | オペコード | 応答 / イベント | 主要パラメータ |
|---|---|---|---|---|
| Core | `AVCS_CMD_GET_FWK_VERSION` / `GET_VERSIONS` | `0x1292C` / `0x12905` | `0x1292D` / `0x12906` | ADM=4, ASM=2 |
| AFE | `AFE_CMD_REMOTE_LPASS_CORE_HW_VOTE_REQUEST` | `0x000100F4` | `0x000100F5` (`ClientHandle`) | `BlockId=3` (`LPASS_HW_MACRO`), `BlockId=4` (`LPASS_HW_DCODEC`), `Client[8]`。Handle `0` = 失敗 |
| AFE | `AFE_CMD_REMOTE_LPASS_CORE_HW_DEVOTE_REQUEST` | `0x000100F6` | basic | `{BlockId, ClientHandle}`（4 → 3 の順で解放） |
| AFE | `AFE_SVC_CMD_SET_PARAM` (Clock) | `0x000100F3` | basic | Param `0x00010290` / mod `0x0001028F`: `PRI_MI2S_IBIT` `0x100` @ `3,072,000 Hz`; `TX_CORE_MCLK` `0x30C` @ `19.2 MHz`; `TX_CORE_NPL_MCLK` `0x30D` @ `19.2 MHz` |
| AFE | `AFE_PORT_CMD_SET_PARAM_V2` | `0x000100EF` | basic | I2S: mod `0x0001020C`, param `0x0001020D` (`PRIMARY_MI2S_RX` **`0x1000`**, `SD1`=`0x2`, 48 kHz, `S32_LE`, 2ch, 内部 WS)。Codec DMA: param **`0x000102B8`** (16 B, **`0xB037`**, マスク bit `n` = `DECn`: DEC1=`0x2`, DEC1+2=`0x6`) |
| AFE | ポート開始 / 停止 | `0x000100E5` / `0x000100E6` | basic | `0x1000` (spk), `0xB037` (mic) |
| ADM | `DEVICE_OPEN_V5` / `V8` | `0x10326` / `0x1036A` | `0x10329` / `0x1036B` (`{status, copp_id, rsv}`) | `Mode=1` 再生, `2` 録音; `Endpoint2=Endpoint3=0xFFFF`, `TopologyId=0x00010312` |
| ADM | `MATRIX_MAP_ROUTINGS_V5` / Close | `0x10325` / `0x10327` | basic | `MatrixId=0` RX (spk), **`1`** TX (mic) |
| ASM | `OPEN_WRITE_V3` / `OPEN_READ_V3` | `0x10DB3` / `0x10DB4` | basic | `OPEN_READ_V3` (40 B): `ModeFlags=0`, `SrcEndpoint=0`, `PreprocTopo=0x10C68`, `EncCfgId=0x13222` (PCM V5), `Bps=16` |
| ASM | `MEDIA_FMT_UPDATE_V2` / `SET_ENCDEC_PARAM` | `0x10D98` / `0x10C10` | basic | `0x10C10` (84 B): `ParamId=0x10DA3`, `ParamSize=56`, `FramesPerBuf=0`, `EncCfgBlkSize=48`, `Channels`, `Bps`, `Rate`, `IsSigned=1`, `SampleWordSize=16`, `ChannelMap[32]` |
| ASM | `MAP_REGIONS` / `UNMAP` | `0x10D92` / `0x10D94` | `0x10D93` / basic | Pool 3, flag 0, `PA \| 1<<32` |
| ASM | `RUN_V2` / `CLOSE` | `0x10DAA` / `0x10BCD` | basic | 録音は pause/flush なしで直接 close |
| ASM | `WRITE_V2` / `READ_V2` | `0x10DAB` / `0x10DAC` | `0x10D99` / **`0x10D9A`** | **`READ_DONE_V2`（payload 44 B）：** `Status` が**先頭** (`+0x00`)、`AddrLsw/Msw`, `Handle`, `EncodedBytes`, `Offset`, `TimeLsw/Msw`, `Flags`, `NumFrames`, `SeqId` |

**`ADM_CMD_DEVICE_OPEN_V8`（`0x1036A`、ワイヤ長 `0x2C + roundup4(ch)`）：** `0x14 Flags(u16)`, `0x16 Mode(u16)`, `0x18 TopologyId(u32)`, `0x1C Endpoint1(u16)`, `0x1E Endpoint2(u16)`, `0x20 Endpoint3(u16)`, `0x22 CompressedDataType(u16)`, `0x24 Channels(u16)`, `0x26 BitWidth(u16)`, `0x28 SampleRate(u32)`, `0x2C ChannelMap[]`。純正 ADSP は **V5 / V8 とも受理**。

---

## 3. デュアル TFA9873 スピーカーアンプ（**PROVEN**）

### 3.1 配線＆ I2C バス（`QUP0 SE2` オープンドレイン・ビットバンギング）

- **チップ：** NXP/Goodix **TFA9873 N1B0** ×2、revision `0x03` = **`0x0B73`**。
  - **`0x34`**：左 / 上（受話口側）、スロット 0（`TDMSPKS=0`, `TDMCSS=0`）。
  - **`0x35`**：右 / 下スピーカー、スロット 1（`TDMSPKS=1`, `TDMCSS=1`）。
- **音声形式：** 標準 I2S、48 kHz、`32-bit × 2 スロット`、BCLK `64 fs = 3.072 MHz`、SoC マスター。再生は **SD1 (GPIO99)**、電流センス返却は **SD0 (GPIO98)**。MCLK (GPIO96) 未使用。
- **I2C：** 8-bit アドレス、**16-bit ビッグエンディアン（MSB 先）**。TLMM GPIO8 (SDA) / GPIO9 (SCL) オープンドレイン。**`qci2c7325` は有効化禁止**（`Start=4`、WHEA `0x124` 実績あり）。
- **リセット：** **GPIO101、Active-HIGH**（`High 10 ms → Low 10 ms → reg 0x03`）。`FUNC_SEL = 0` 必須（`1` は `mi2s2_sck`）。

### 3.2 初期化・電源投入・保護

1. ソフトリセット：`0x00 = 0x0002`、続けて `PWDN=1` (`0x00[0]`)・`AMPE=0` (`0x00[3]`)。
2. 隠しレジスタ解放：`0x0F = 0x5A6B`, `0xA0 = reg[0xFB] ^ 0x005A` (KEY1), `0x0F = 0x5A6B`, `0xA1 = 0x005A` (KEY2)。
3. rev `0x0B73` 固定値：`0x02=0x0628`, `0x61=0x0183`, `0x63=0x005A`, `0x6F=0x0082`, `0x70=0xA3EB`, `0x73=0x0187`, `0x83=0x071C`, `0x85=0x0380`, `0xD5=0x004D`；`FSSYNCEN` (`0x04[8]`) = `0`。
4. 共通 TDM/ブースト設定（CNT 全 25 項目）：`TDMNBCK=2` (`0x20[15:12]`), `TDMSLLN=31` (`0x21[8:4]`), `TDMSSIZE=31` (`0x22[6:2]`), `TDMSLOTS=1` (`0x20[4:1]`), `TDMCSE=1` (`0x23[3]`), `TDMVSE=0` (`0x23[4]`), `TDMSPKS=0/1` (`0x26[3:0]`), `TDMDCS=1/0` (`0x26[7:4]`), `TDMCSS=0/1` (`0x26[15:12]`), `TDMVSS=1/0` (`0x27[3:0]`), `AUDFS=8` (`0x02[3:0]`), `TDMSPKG=6` (`0x5F[9:6]`), `DCTRIP=11` (`0x74[8:4]`), `DCTRIPT=16` (`0x75[12:8]`), `DCVOS=46` (`0x76[14:9]`), `DCMCC=10` (`0x70[3:0]`), `bst_slope=1` (`0x71[13:12]`), `ref_amp_irefdist=3` (`0x54[11:10]`), `ref_bst_irefdist=3` (`0x73[8:7]`), `mtp_pll_lut_sel=1` (`0xF9[1]`), `TDMSRCMAP=3`/`AS=1`/`BS=2` (`0x68`)。
5. `speaker` プロファイル：`DCA=1`（ブースト ON）、`FRACTDEL=49`、`IPM=0`, `LNMODE=0`, `LPM1MODE=0`, `TROS=0`。`receiver` は `DCA=0`, `INPLEV=1`, `PWMFREQ=0`, `TDMSPKG=15`, `LNMODE=3`。
6. 電源投入（BCLK/WS 稼働中）：`MANSCONF=1` (`0x01[2]`) → `PWDN=0`（同時に `AMPE=0` を書く）→ `CLKS` (`0x10[6] = 1`) 待機 → `AMPE=1` (`0x00[3]`)。
7. **MTP 保護：** `0xA2..0xA8`、`0xF0..0xFF`（`0xF9` 除く）への書き込み禁止。`0x10` の異常ビットは読むと消える。
8. **ソフトウェア保護 DSP：** ADSP 側の振幅/温度保護を通らないため、`EpiAudio.sys` 内に純整数 3 段 DSP（180 Hz HPF＋熱 RMS ダッキング＋ステレオリンクピークリミッタ）を実装。

---

## 4. WCD9385 コーデック・SoundWire TX・Bolero TX マクロ（**PROVEN**）

### 4.1 ブロック・電源・リセット

- **実機品種：** **WCD9385**（`0x3401..0x3404` = `00 00 0D 01` → `0x010D`、`0x34B0[4:1]` = `5` (`0x0A`)）。SoundWire device 1、MIPI ID `0x01170223` / `0x000D`。
- **電源：** PM7325 **L18**（1.8 V、page `0xD200`、`EN_CTL=0x80` **ON**）、PM8350C **BOB**（3.296 V、MIC BIAS）、PM7325 **L17**（page `0xD100`、**OFF**・ヘッドホンのみ）。
- **リセット：** **GPIO83、Active-LOW**（`0x0F153000`, `CTL=0x3C0`, 16 mA, pull なし）。GPIO101 と逆極性！Low ≥20 µs → High ≥20 µs → 10 ms 列挙待機。
- **前提順序：** APR 投票 **`3`** (`LPASS_HW_MACRO`) ＆ **`4`** (`LPASS_HW_DCODEC`) → クロック **`0x30C`** ＆ **`0x30D`** @ `19.2 MHz` → Bolero v2.0 確認（`VA+0xC0=0x01`, `VA+0xC4=0x0F`）。
- **LPI ピン＆スルー：** pin 0 `0x004`, pin 1/2/14 `0x006`；`0x0355A000 |= 0x55`（RX と共有のため RMW 必須）。

### 4.2 TX マクロクロック＆ SoundWire TX マスター（`0x03230000`, v1.6）

- **FS-gen ＆ TX クロック：** `VA+0x000[01]=01`, `VA+0x004[03]=03→01`, `VA+0x080[02]=02`；`TX+0x090[01]=01` (9.6 MHz), `TX+0x000[01]=01`, `TX+0x004[01]=01`；`TX+0x008[02]=02`, `[01]=01`, `[02]=00`。
- **CPU1 FIFO セット（実機稼働、`S+0x100=0x03684080`）：** write cmd **`0x31C`**, read cmd **`0x320`**, status **`0x328`**, read data **`0x334`**, int enable **`0x210`**（ポーリングのため `0`）。（CPU0 セット `0x300/304/30C/318` と混在禁止）
- **コマンドワード：** `(data << 24) | (dev << 20) | (id << 16) | reg`。dev `0xF` = ブロードキャスト、バンク切替は `id = 0xF` (`0x60 + 0x10*b = 0x0F`)。
- **フレームレジスタ `S+0x101C + 0x40*b`：** `0x002F0008`（9.6 MHz 50×2 待機）、`0x0002010F`（4.8 MHz 50×16 1 マイク）、**`0x0005000F`**（9.6 MHz 50×16 2 マイク）。

### 4.3 マイク経路（`AMIC3`＋`AMIC5` **PROVEN**；`AMIC1` 無音 = `OPEN`）

| マイク | 状態 | コーデック ADC / Mux | バイアス | SWR ポート / レーン | TX マクロ / DEC | AFE `0xB037` マスク |
|---|---|---|---|---|---|---|
| **AMIC3**（メイン） | **PROVEN** | ADC2 (`TX1`), `0x3127` bit7=`1` (`INP3`), bit4=`0` | BIAS3 (`0x3025`) 2.75 V | DP1/Port 1, ch mask `0x2` (`TX1_CH2`) | `SWR_MIC1` (mux `2`), CFG0 bit7=`0` | — |
| **AMIC5**（サブ） | **PROVEN** | ADC4 (`TX3`), `0x3127[20]=0` (`INP5`) | BIAS4 (`0x3026`) 2.75 V | DP2/Port 2, `(7,5,0,lane 0)` | `SWR_MIC5` (mux `6`), **DEC2**（純正準拠 CFG0 bit7=`1`） | bit 2 (`0x0004`) |
| **AMIC1** | **OPEN**（実機無音） | ADC1 (`TX0`), mux なし | BIAS1 (`0x3022`) 2.75 V | DP1/Port 1, `(3,0,0,lane 1)` | `SWR_MIC0` (mux `1`), **DEC1** (CFG0 bit7=`0`) | bit 1 (`0x0002`) |
| AMIC2（ヘッドセット参考） | **PLANNED** | ADC2 (`INP2`) | BIAS2 2.70 V | `TX1_CH2` | `SWR_MIC1`, DEC0 | `0xB039` |

- バイアス符号 = `(mV - 1000) / 50` → `2.75 V = 0x23`。ADC ゲイン：1.5 dB/段（handset `6`=9 dB, speaker `8`=12 dB）。デジタル音量 `DECn+0x0C = 0x00` (0 dB)。
- DECn HPF：起動時 `150 Hz` (`+0x04[60]=40`)・ミュート `+0x00[10]=10` → **100 ms** 後ミュート解除 → **300 ms** 後 `4 Hz` へ切替。
- 実機 `READ_DONE` 間隔：8.6–12.1 ms（10 ms 周期：モノ 960 B / ステレオ 1920 B）、SMMU フォールト 0 件。

---

## 5. USB-C アナログヘッドセット（**PLANNED**・静的解析のみ）

- **FSA4480：** 共有 **QUP0 SE1** (`0x00984000`, GPIO4/5) の I2C **`0x42`**。ヘッドセット：`0x04=0x80`, `0x05=0x00`, `0x04=0x9F`。USB：`0x04=0x80`, `0x05=0x18`, `0x04=0x98`。
- **出力：** `RX_CDC_DMA_RX_0` (`0xB030`) → RX マクロ `0x03200000` → SWR RX `0x03210000`（LPI ピン 3/4/5）→ WCD9385 HPHL/HPHR（slave ID `0x0D_01170224`）。クロック `0x30E`/`0x30F` @ `22,579,200 Hz`。**PM7325 L17 必須**。
- **検出：** Windows USB-C スタック側のオーディオアクセサリ通知が必要（`OPEN`）。SWR RX バスにはハプティクススレーブも同居する点に注意。
