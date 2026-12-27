English | [日本語](audio.ja.md)

# Audio Hardware & Protocol Specification (`spacewar-audio`)

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`, stock ADSP `ADSP.HT.5.5-00961-LAHAINA-1`).

Independent open-source Windows **PortCls WaveRT** driver (`EpiAudio.sys`, `ROOT\EPIAUDIO`, `v1.1.0.1`) based on reverse engineering. Contains no Qualcomm code and requires zero DSDT edits.

> [!IMPORTANT]
> Stock **`qcadcm7325.sys` is incompatible** with Nothing's stock ADSP: it speaks **GPR / AudioReach** over channel `adsp_apps`, whereas `ADSP.HT.5.5-00961-LAHAINA-1` implements **APR** over channel **`apr_audio_svc`**.

---

## 1. `\Device\GLINK` Kernel Interface ABI (**PROVEN**)

- Device name: **`\Device\GLINK`**, device interface class: **`{f9d15453-8335-434c-aa72-fcd925f135f3}`**.
- Query interface GUID: **`{dc424aec-4d0f-4a41-8ea6-b33f4ccadf28}`** (`Size = 0xC0`; **`Version`, `Context`, `InterfaceReference`, `InterfaceDereference` are all `0`/NULL** — always check for NULL!).
- Audio channel: transport `"SMEM"`, remote subsystem `"lpass"`, name **`"apr_audio_svc"`** (max 31 chars). Both speaker and microphone **must share one reference-counted channel** (provider rejects duplicate channel names).

### 1.1 `GLINK_INTERFACE` Vtable (`0xC0` bytes)

| Offset | Function | Signature / Notes |
|---|---|---|
| `0x00`/`0x02` | `Size` / `Version` | `UINT16` (`0xC0` / `0`) |
| `0x08`/`0x10`/`0x18` | `Context` / `Ref` / `Deref` | NULL |
| `0x20` | `glink_register_link_state_cb` | `(link_id*, priv)` — fires synchronously under spinlock if up |
| `0x28` | `glink_deregister_link_state_cb` | `(link_handle)` |
| `0x30` | `glink_open` | `(open_config*, handle*)` |
| `0x38` | `glink_close` | `(handle)` — also required after `REMOTE_DISCONNECTED` |
| `0x40` | `glink_tx` | `(handle, pkt_priv, data, size, u32 options)` — `IRQL <= APC_LEVEL`; **pass `rx_intent_req_timeout_ms = 1000`** (`0` blocks forever!) |
| `0x48` | `glink_txv` | `(handle, pkt_priv, iovec, size, vprovider, pprovider, u32 options)` |
| `0x50` | `glink_queue_rx_intent` | `(handle, pkt_priv, size)` — spinlock-only, callback-safe |
| `0x58` | `glink_rx_done` | `(handle, ptr, u8 reuse)` — `TRUE` re-queues same buffer |
| `0x60`/`0x68`/`0x70` | `sigs_set` / `local_get` / `remote_get` | Signal bits |
| `0x78`–`0x90` | QoS slots | `latency`, `cancel`, `start`, `get_ramp_time` (unused) |
| `0x98`–`0xB8` | Tracer slots | `init`, `set_event_cfg`, `log_event`, `size`, `copy` (unused) |

**Status codes:** `0` OK, `-1` bad arg, `-3` OOM, `-4` no transport, `-5` no peer intent, `-6` not open on both sides, `-7` bad close state, `-8` unsupported, `-9` QoS fail, `-10` intent refused, `-12` intent timeout.  
**State events:** `0` `CONNECTED`, `1` `LOCAL_DISCONNECTED`, `2` `REMOTE_DISCONNECTED`.  
**`glink_open_config_type` (`0x90` B):** `0x00 transport`, `0x08 remote_ss`, `0x10 name`, `0x18 options`, `0x20 priv`, `0x28 notify_rx`, `0x30 notify_rx_tracer_pkt`, `0x38 notify_rxv`, `0x40 notify_tx_done`, `0x48 notify_state`, `0x50 notify_rx_intent_req`, `0x58 notify_rx_intent`, `0x60 notify_rx_sigs`, `0x68 notify_rx_abort`, `0x70 notify_tx_abort`, `0x78 rx_intent_req_timeout_ms`, `0x80/0x88 alloc/free`.  
**`glink_link_id_type` (`0x28` B):** `0x00 version=1`, `0x08 xport`, `0x10 remote_ss`, `0x18 link_notifier(link_info*, priv)`, `0x20 handle`. Defaults: 16 RX intents × 4096 B (+ up to 32 peer-requested).

---

## 2. Q6APR Protocol & Shared Memory

### 2.1 APR Header (20 bytes, little-endian, **PROVEN**)

| Offset | Field | Type | Notes |
|---|---|---|---|
| `0x00` | `hdr_field` | `u16` | Commands: **`0x0250`** (ver=0, hdr=5 words, type=2 `SEQ_CMD`; 0=event, 1=resp) |
| `0x02` | `pkt_size` | `u16` | Total wire bytes including 20-byte header |
| `0x04` | `src_svc` | `u8` | Service ID (`3` core, `4` AFE, `7` ASM, `8` ADM) |
| `0x05` | `src_domain` | `u8` | **`5`** = APPS (NOT 4!) |
| `0x06` | `src_port` | `u16` | ASM: `(session << 8) \| stream` (spk=1, mic=2); ADM: AFE port; else `0` |
| `0x08` | `dst_svc` | `u8` | Same as `src_svc` |
| `0x09` | `dst_domain` | `u8` | **`4`** = ADSP |
| `0x0A` | `dst_port` | `u16` | ADM close: COPP ID; else matches `src_port` |
| `0x0C` | `token` | `u32` | Engine cmds: bit 31 = 1; `WRITE_V2`/`READ_V2`: bit 31 = 0 |
| `0x10` | `opcode` | `u32` | Command/event opcode |

Expected `AVCS_CMD_GET_FWK_VERSION` (`0x1292C` → `0x1292D`) API versions: core `5`, AFE `10`, ASM **`2`**, ADM **`4`**.  
Basic response: `APR_BASIC_RSP_RESULT` **`0x000110E8`** `{opcode, status}`.

### 2.2 APPS SMMU SID `0x1801` / CB22 Shared Memory (**PROVEN** RX & TX)

- Live APPS SMMU (`0x15000000`): `sCR0=0x00200402` (`USFCFG=1`), `SMR[23]=0x80001801`, `S2CR[23]=0x00000016` → **CB22** (`0x15096000`), stage 1 off (`SCTLR.M = 0`).
- **Address formula:** **`DspAddr = PA | (1ULL << 32)`** (`lsw = PA[31:0]`, `msw = 1`). Never pass `msw = 0` (selects unmapped SID `0x1800` → fault).
- **Allocation:** `MmAllocateContiguousMemorySpecifyCache`, max PA `0xFFFFFFFF`, `MmWriteCombined` or `MmNonCached` (`IORT` Cache Coherency = `0`), 4 KiB aligned, multiple of 4 KiB, **`PA + Size <= 4 GiB`**. Issue full barrier before `WRITE_V2` and read barrier after `READ_DONE_V2`.
- **`ASM_CMD_SHARED_MEM_MAP_REGIONS` (`0x10D92` → `0x10D93`):** `mem_pool_id=3` (`u16`), `num_regions=n` (`u16`), `property_flag=0` (`u32`, physical), then `n × {shm_addr_lsw, shm_addr_msw, mem_size_bytes}`.

### 2.3 Key Opcodes & Packet Layouts

| Layer | Command | Opcode | Response / Event | Key Parameters |
|---|---|---|---|---|
| Core | `AVCS_CMD_GET_FWK_VERSION` / `GET_VERSIONS` | `0x1292C` / `0x12905` | `0x1292D` / `0x12906` | ADM=4, ASM=2 |
| AFE | `AFE_CMD_REMOTE_LPASS_CORE_HW_VOTE_REQUEST` | `0x000100F4` | `0x000100F5` (`ClientHandle`) | `BlockId=3` (`LPASS_HW_MACRO`), `BlockId=4` (`LPASS_HW_DCODEC`), `Client[8]`. Handle `0` = failure! |
| AFE | `AFE_CMD_REMOTE_LPASS_CORE_HW_DEVOTE_REQUEST` | `0x000100F6` | basic | `{BlockId, ClientHandle}` (release 4 then 3) |
| AFE | `AFE_SVC_CMD_SET_PARAM` (Clock) | `0x000100F3` | basic | Param `0x00010290` / mod `0x0001028F`: `PRI_MI2S_IBIT` `0x100` @ `3,072,000 Hz`; `TX_CORE_MCLK` `0x30C` @ `19,200,000 Hz`; `TX_CORE_NPL_MCLK` `0x30D` @ `19,200,000 Hz` |
| AFE | `AFE_PORT_CMD_SET_PARAM_V2` | `0x000100EF` | basic | I2S cfg: mod `0x0001020C`, param `0x0001020D` (`PRIMARY_MI2S_RX` **`0x1000`**, `SD1`=`0x2`, 48 kHz, `S32_LE`, 2ch, internal WS). Codec DMA cfg: mod `0x0001020C`, param **`0x000102B8`** (16 B, **`0xB037`**, `ActiveChannelsMask` bit `n` = `DECn`: DEC1=`0x2`, DEC1+2=`0x6`) |
| AFE | Port Start / Stop | `0x000100E5` / `0x000100E6` | basic | `0x1000` (spk), `0xB037` (mic) |
| ADM | `DEVICE_OPEN_V5` / `V8` | `0x10326` / `0x1036A` | `0x10329` / `0x1036B` (`{status, copp_id, rsv}`) | `Mode=1` playback, `2` live rec; `Endpoint2=Endpoint3=0xFFFF`, `TopologyId=0x00010312` |
| ADM | `MATRIX_MAP_ROUTINGS_V5` / Close | `0x10325` / `0x10327` | basic | `MatrixId=0` RX (spk), **`1`** TX (mic) |
| ASM | `OPEN_WRITE_V3` / `OPEN_READ_V3` | `0x10DB3` / `0x10DB4` | basic | `OPEN_READ_V3` (40 B): `ModeFlags=0`, `SrcEndpoint=0`, `PreprocTopo=0x10C68`, `EncCfgId=0x13222` (PCM V5), `BitsPerSample=16` |
| ASM | `MEDIA_FMT_UPDATE_V2` / `SET_ENCDEC_PARAM` | `0x10D98` / `0x10C10` | basic | `0x10C10` (84 B): `ParamId=0x10DA3`, `ParamSize=56`, `FramesPerBuf=0`, `EncCfgBlkSize=48`, `Channels`, `Bps`, `Rate`, `IsSigned=1`, `SampleWordSize=16`, `ChannelMap[32]` |
| ASM | `MAP_REGIONS` / `UNMAP` | `0x10D92` / `0x10D94` | `0x10D93` / basic | Pool 3, flag 0, `PA \| 1<<32` |
| ASM | `RUN_V2` / `CLOSE` | `0x10DAA` / `0x10BCD` | basic | Close directly without pause/flush for capture |
| ASM | `WRITE_V2` / `READ_V2` | `0x10DAB` / `0x10DAC` | `0x10D99` / **`0x10D9A`** | **`READ_DONE_V2` (44 B payload):** `Status` is **first** word (`+0x00`), then `AddrLsw/Msw`, `Handle`, `EncodedBytes`, `Offset`, `TimeLsw/Msw`, `Flags`, `NumFrames`, `SeqId` |

**`ADM_CMD_DEVICE_OPEN_V8` (`0x1036A`, wire size `0x2C + roundup4(ch)`):** `0x14 Flags(u16)`, `0x16 Mode(u16)`, `0x18 TopologyId(u32)`, `0x1C Endpoint1(u16)`, `0x1E Endpoint2(u16)`, `0x20 Endpoint3(u16)`, `0x22 CompressedDataType(u16)`, `0x24 Channels(u16)`, `0x26 BitWidth(u16)`, `0x28 SampleRate(u32)`, `0x2C ChannelMap[]`. Note: both **V5 and V8** are accepted by stock ADSP.

---

## 3. Dual TFA9873 Speaker Amplifiers (**PROVEN**)

### 3.1 Wiring & I2C Bus (`QUP0 SE2` Bit-Bang Open-Drain)

- **Chips:** Two NXP/Goodix **TFA9873 N1B0**, revision `0x03` = **`0x0B73`**.
  - **`0x34`**: Left / Top (earpiece), slot 0 (`TDMSPKS=0`, `TDMCSS=0`).
  - **`0x35`**: Right / Bottom speaker, slot 1 (`TDMSPKS=1`, `TDMCSS=1`).
- **Format:** Standard I2S, 48 kHz, `32-bit × 2 slots`, BCLK `64 fs = 3.072 MHz`, SoC master, playback on **SD1 (GPIO99)**, I-sense return on **SD0 (GPIO98)**. MCLK (GPIO96) unused.
- **I2C protocol:** 8-bit reg, **16-bit big-endian (MSB first)** value; open-drain TLMM GPIO8 (SDA) / GPIO9 (SCL). Do **not** enable `qci2c7325` (`Start=4`; caused WHEA `0x124`).
- **Reset:** **GPIO101, active-HIGH** (`High 10 ms → Low 10 ms → read 0x03`). Keep `FUNC_SEL = 0` (`1` is `mi2s2_sck`).

### 3.2 Startup, Power & Protection

1. Soft reset: `0x00 = 0x0002`, then `PWDN=1` (`0x00[0]`), `AMPE=0` (`0x00[3]`).
2. Unlock hidden regs: `0x0F = 0x5A6B`, `0xA0 = reg[0xFB] ^ 0x005A` (KEY1), `0x0F = 0x5A6B`, `0xA1 = 0x005A` (KEY2).
3. Rev `0x0B73` fixed values: `0x02=0x0628`, `0x61=0x0183`, `0x63=0x005A`, `0x6F=0x0082`, `0x70=0xA3EB`, `0x73=0x0187`, `0x83=0x071C`, `0x85=0x0380`, `0xD5=0x004D`; `FSSYNCEN` (`0x04[8]`) = `0`.
4. Common TDM/boost config (all 25 stock CNT fields): `TDMNBCK=2` (`0x20[15:12]`), `TDMSLLN=31` (`0x21[8:4]`), `TDMSSIZE=31` (`0x22[6:2]`), `TDMSLOTS=1` (`0x20[4:1]`), `TDMCSE=1` (`0x23[3]`), `TDMVSE=0` (`0x23[4]`), `TDMSPKS=0/1` (`0x26[3:0]`), `TDMDCS=1/0` (`0x26[7:4]`), `TDMCSS=0/1` (`0x26[15:12]`), `TDMVSS=1/0` (`0x27[3:0]`), `AUDFS=8` (`0x02[3:0]`), `TDMSPKG=6` (`0x5F[9:6]`), `DCTRIP=11` (`0x74[8:4]`), `DCTRIPT=16` (`0x75[12:8]`), `DCVOS=46` (`0x76[14:9]`), `DCMCC=10` (`0x70[3:0]`), `bst_slope=1` (`0x71[13:12]`), `ref_amp_irefdist=3` (`0x54[11:10]`), `ref_bst_irefdist=3` (`0x73[8:7]`), `mtp_pll_lut_sel=1` (`0xF9[1]`), `TDMSRCMAP=3`/`AS=1`/`BS=2` (`0x68`).
5. Speaker profile: `DCA=1` (`0x00[4]`, boost on), `FRACTDEL=49` (`0x02[10:5]`), `IPM=0`, `LNMODE=0`, `LPM1MODE=0`, `TROS=0`. Receiver profile disables boost (`DCA=0`, `INPLEV=1`, `PWMFREQ=0`, `TDMSPKG=15`, `LNMODE=3`).
6. Power-up (with BCLK/WS active): `MANSCONF=1` (`0x01[2]`) → `PWDN=0` (with `AMPE=0`!) → poll `CLKS` (`0x10[6] = 1`) → `AMPE=1` (`0x00[3]`).
7. **MTP guard:** Never write `0xA2..0xA8` or `0xF0..0xFF` (except `0xF9`). Note: reading `0x10` clears fault flags.
8. **Software speaker protection DSP:** Because ADSP excursion/thermal DSP is bypassed, `EpiAudio.sys` runs a pure-integer 3-stage protection DSP (180 Hz HPF + thermal RMS ducking + stereo-linked peak limiter).

---

## 4. WCD9385 Codec, SoundWire TX & Bolero TX Macro (**PROVEN**)

### 4.1 Blocks, Power & Reset

- **Variant confirmed live:** **WCD9385** (`0x3401..0x3404` = `00 00 0D 01` → `0x010D`; `0x34B0[4:1]` = `5` (`0x0A`)). SoundWire device 1, MIPI ID `0x01170223` / `0x000D`.
- **Rails:** PM7325 **L18** (1.8 V, page `0xD200`, `EN_CTL=0x80` **ON**); PM8350C **BOB** (3.296 V, MIC BIAS); PM7325 **L17** (page `0xD100`, **OFF** — headphone only).
- **Reset:** **GPIO83, active-LOW** (`0x0F153000`, `CTL=0x3C0`, 16 mA, pull none). Opposite polarity of GPIO101! Wait ≥20 µs Low, ≥20 µs High, 10 ms enumerate.
- **Prerequisites (mandatory order):** APR votes **`3`** (`LPASS_HW_MACRO`) & **`4`** (`LPASS_HW_DCODEC`) → clocks **`0x30C`** & **`0x30D`** @ `19.2 MHz` → check Bolero v2.0 (`VA+0xC0=0x01`, `VA+0xC4=0x0F`).
- **LPI pins & slew:** Pin 0 `0x004`, pins 1/2/14 `0x006`; `0x0355A000 |= 0x55` (read-modify-write; shared with RX!).

### 4.2 TX Macro Clocks & SoundWire TX Master (`0x03230000`, v1.6)

- **FS-gen & TX clocks:** `VA+0x000[01]=01`, `VA+0x004[03]=03→01`, `VA+0x080[02]=02`; `TX+0x090[01]=01` (9.6 MHz), `TX+0x000[01]=01`, `TX+0x004[01]=01`; `TX+0x008[02]=02`, `[01]=01`, `[02]=00`.
- **CPU1 FIFO set (used live, `S+0x100=0x03684080`):** write cmd **`0x31C`**, read cmd **`0x320`**, status **`0x328`**, read data **`0x334`**, int enable **`0x210`** (set `0` for polling). (CPU0 set is `0x300/304/30C/318` — do not mix!)
- **Command word:** `(data << 24) | (dev << 20) | (id << 16) | reg`. Dev `0xF` = broadcast; bank switch uses `id = 0xF` (`0x60 + 0x10*b = 0x0F`).
- **Frame register `S+0x101C + 0x40*b`:** `0x002F0008` (9.6 MHz, 50×2 idle), `0x0002010F` (4.8 MHz, 50×16 1-mic), **`0x0005000F`** (9.6 MHz, 50×16 dual-mic).

### 4.3 Microphone Routing (**PROVEN** `AMIC3` + `AMIC5`; `AMIC1` silent = `OPEN`)

| Mic | Status | Codec ADC / Mux | Bias | SWR Port / Lane | TX Macro / DEC | AFE `0xB037` Mask |
|---|---|---|---|---|---|---|
| **AMIC3** (primary live) | **PROVEN** | ADC2 (`TX1`), `0x3127` bit7=`1` (`INP3`), bit4=`0` | BIAS3 (`0x3025`) 2.75 V | DP1/Port 1, ch mask `0x2` (`TX1_CH2`) | `SWR_MIC1` (mux `2`), CFG0 bit7=`0` | — |
| **AMIC5** (secondary live) | **PROVEN** | ADC4 (`TX3`), `0x3127[20]=0` (`INP5`) | BIAS4 (`0x3026`) 2.75 V | DP2/Port 2, `(7,5,0,lane 0)` | `SWR_MIC5` (mux `6`), **DEC2** (CFG0 bit7=`1` per stock) | bit 2 (`0x0004`) |
| **AMIC1** | **OPEN** (silent on phone) | ADC1 (`TX0`), no mux | BIAS1 (`0x3022`) 2.75 V | DP1/Port 1, `(3,0,0,lane 1)` | `SWR_MIC0` (mux `1`), **DEC1** (CFG0 bit7=`0`) | bit 1 (`0x0002`) |
| AMIC2 (headset ref) | **PLANNED** | ADC2 (`INP2`) | BIAS2 2.70 V | `TX1_CH2` | `SWR_MIC1`, DEC0 | `0xB039` |

- Bias code = `(mV - 1000) / 50` → `2.75 V = 0x23`. ADC gain: 1.5 dB/step (handset `6`=9 dB, speaker `8`=12 dB). Digital volume `DECn+0x0C = 0x00` (0 dB).
- DECn HPF sequence: start at `150 Hz` (`+0x04[60]=40`), mute `+0x00[10]=10`, unmute after **100 ms**, switch to `4 Hz` after **300 ms**.
- Live `READ_DONE` cadence: every 8.6–12.1 ms (10 ms periods: 960 B mono / 1920 B stereo), zero SMMU faults.

---

## 5. USB-C Analog Headset (**PLANNED** — Static Only)

- **FSA4480 mux:** I2C **`0x42`** on shared **QUP0 SE1** (`0x00984000`, GPIO4/5). Headset: `0x04=0x80`, `0x05=0x00`, `0x04=0x9F`. USB: `0x04=0x80`, `0x05=0x18`, `0x04=0x98`.
- **Output:** `RX_CDC_DMA_RX_0` (`0xB030`) → RX macro `0x03200000` → SWR RX `0x03210000` (LPI pins 3/4/5) → WCD9385 HPHL/HPHR (slave ID `0x0D_01170224`). Clocks `0x30E`/`0x30F` @ `22,579,200 Hz`. **Requires PM7325 L17**.
- **Detection:** USB-C audio accessory event from Windows USB-C stack (`OPEN`). Note: haptic slave shares SWR RX bus.
