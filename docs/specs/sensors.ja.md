[English](sensors.md) | 日本語

# センサースタック仕様（`spacewar-sensors`：FastRPC・QMI/SSC・`SensorsCx`）

最終更新：**2026-12-28** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325`、ADSP `ADSP.HT.5.5-00961-LAHAINA-1`）。

Qualcomm の `qcSensors.dll` および未導入の `qcadsprpc7325.sys`（`ACPI\QCOM0A5C`, Problem 28）を置き換える、リバースエンジニアリングに基づく独自 OSS の 2 段 Windows スタックです。
1. **`EpiSensorRpc.sys`**（`ROOT\EPISENSORRPC`, KMDF 1.31）— `\Device\GLINK` 上の FastRPC `adsp_default_listener` / `apps_std` ファイルサーバ。
2. **`EpiSensors.dll`**（`ROOT\EPISENSORS`, UMDF 2.31 `SensorsCx0102`, `v1.0.0.1`）— `\\.\IPC` 上の QMI/protobuf SSC クライアント。

物理 5 センサーすべてと 360° 自動回転が Nothing Phone (1) 実機で **PROVEN** です。

---

## 1. 起動と保護ドメイン構造（**PROVEN**）

- ADSP ルートドメイン（`adsp.b10` @ `0xF0102000`）は起動テーブルから 4 つの静的保護ドメインを起動します：
  - `pd_audio` (`F027BDF0` / `F0117080`) → `audio_process`
  - `pd_sensors` (`F027BF00` / `F01170D0`) → **`sensor_process`**（`sensor_pd`, `adsp.b21` @ `0xB2100000`）
  - `battmngr_pd` (`F027B050` / `F01170F0`) → `charger_process`
- **名前不一致（重要）：** `qcadsprpc7325.sys` は `msm/adsp/sensors_pd` を待ちますが、純正ファームと `adsps.jsn` が公開するのは **`msm/adsp/sensor_pd`**（instance `74`）です。
- `sensor_pd` は自動起動して `SNS_CLIENT_SVC` (`0x190`) を登録しますが、FastRPC のデフォルトリスナが `/vendor/etc/sensors/*`・`/mnt/vendor/persist/sensors/*`・`/sys/devices/soc0/*` を返すまでは **SUID が空**（`REGISTRY_MISSING`）になります。
- `fopen` 再試行（`B217CB24`）：**10 回**。`errno = 67` (`0x43`, デフォルトリスナ未登録) のときは **2 秒間隔**、それ以外は `20 ms`。

### 1.1 実機公開センサー一覧（2026-12-27 検証）

| SSC 種別 | チップ / ベンダー | SSC I2C バス | モード | レート (Hz) | 実機読値例 |
|---|---|---|---|---|---|
| `accel` | **`icm4x6xx`** (TDK-Invensense) | I2C 2, `0x68`, IRQ 103 | streaming | `12.5, 25, 50, 100, 200, 500` | `(0.072, 0.058, 9.692)` m/s²（画面上） |
| `gyro` | **`icm4x6xx`** (TDK-Invensense) | I2C 2, `0x68`, IRQ 103 | streaming | `12.5, 25, 50, 100, 200, 500` | `(-0.013, -0.030, -0.017)` rad/s |
| `mag` | **`mmc56x3x`** (Memsic) | I2C 2, `0x30`, polled | streaming | `10, 20, 50, 100` | `(-499.8, 598.8, 395.8)` µT（**未校正**） |
| `ambient_light` | **`STK32660`** (`STK3A6x`, Sensortek) | I2C 2, `0x48`, IRQ 142, DRI=1 | on-change | `5, 10, 15` | `270` lux |
| `proximity` | **`STK32660`** (`STK3A6x`, Sensortek) | I2C 2, `0x48`, IRQ 142, DRI=1 | on-change | — | far, raw `2469` |

---

## 2. Part 1 — FastRPC ファイルサーバ（`EpiSensorRpc.sys`）

### 2.1 APPS SMMU 検証（`0x15000000`, **PROVEN**）

| SID | 実機 `SMR` / `S2CR` | CB | CB 物理 | 名称 | 実機 `SCTLR` (`M=0`) | 実機 `FSR` |
|---|---|---|---|---|---|---|
| `0x1803` | `SMR[39]=0x80001803` / `0x26` | 38 | `0x150A6000` | `S1_ADSP_2` | `0x0C736302` | `0x400`（正常） |
| `0x1804` | `SMR[40]=0x80001804` / `0x27` | 39 | `0x150A7000` | `S1_ADSP_3` | `0x36716708` | `0x400`（正常） |
| `0x1805` | `SMR[41]=0x80001805` / `0x28` | 40 | `0x150A8000` | `S1_ADSP_4` | `0x1BE30712` | `0x400`（正常） |

- デバイスアドレス式：**`PA | ((SID & 0xF) << 32)`**（`0x1803` → `PA | (3ULL << 32)`）。連続非キャッシュ `260 KiB`、**`< 4 GiB`** 必須。
- **読取専用ガード（`smmu_guard.hxx`）：** SMMU 有効、`IDR0`/`IDR1` 一致、`sGFSR=0`、SMR 単一完全一致、`S2CR` type=`0`、期待 CB、`SCTLR.M=0`、`FSR & 0x1FE = 0` を GLINK オープン前・attach 前後・全リクエスト後に検査。

### 2.2 GLINK ワイヤプロトコル（`fastrpcglink-apps-dsp` / `lpass`, **PROVEN**）

**呼び出しメッセージ（40 B, LE）：**

| オフセット | フィールド | 型 | 備考 |
|---|---|---|---|
| `0x00` | `pid` | `u32` | handle `1` 向けは `0`、他はクライアント番号 |
| `0x04` | `tid` | `u32` | 呼び出しスレッド ID |
| `0x08` | `ctx` | `u64` | `[1:0]` ドメイン（**`2` = sensors**）、`[13:6]` スロット、`[63:16]` カウンタ |
| `0x10` | `handle` | `u32` | 対象リモートハンドル |
| `0x14` | `sc` | `u32` | `(method << 24) \| (inbufs << 16) \| (outbufs << 8) \| handles` |
| `0x18` | `addr` | `u64` | 共有バッファのデバイスアドレス（ページ整列＋SID MSW） |
| `0x20` | `size` | `u64` | バッファサイズ |

**応答：** 12–16 B（`ctx u64`, `result i32`）または flags 付き 24 B（`1`/`2` 早期、`0`/`3` 最終）。  
**共有メモリ配置（引数 `n` 個）：** `n × {pv u64, len u64}`（`pv` に下位 32-bit デバイスアドレス格納）、`n × {num u32, pgidx u32}`、`n × {addr u64, size u64}`、メタデータ 484 B（16 desc, 64 CRC, 12 cnt, hint）、以降 128 B 整列引数データ。

### 2.3 必須 attach ＆ デフォルトリスナ手順（**PROVEN**）

| 順 | Handle | Method | 引数 | 順序が厳密な理由 |
|---:|---:|---:|---|---|
| 1 | `1` | `0` (`attach`) | in: client ID `u32` | 稼働中の `sensor_pd`（ドメイン `2`）へ接続 |
| 2 | `0` | `0` (`open`) | in: `"adsp_default_listener"`; out: `{handle, dlerror}` | `init2` 前ならライブラリ探索が即失敗しデッドロックしない |
| 3 | `3` | `3` (`init2`) | なし | 逆呼び出しリスナ初期化 |
| 4 | step 2 結果 | `0` (`register`) | なし (`sc = 0`) | `init2` 後。デフォルトクライアント（`B23113F8`）へ登録（2 番目は `0x8000040D`） |
| 5 | `3` | `4` (`next2`) | in: `{ctx, result, replyLen, room}`＋応答；out: `{ctx, handle, sc, needed}`＋要求 | ADSP 逆呼び出しサーバループ |
| — | `1` | `1` (`release`) | in: client ID | 切断時 |

### 2.4 `apps_std` メソッドとサンドボックス（**PROVEN**）

Handle `0` = `apps_remotectl`、`open("apps_std")` = handle `1`。他インタフェースは `AEE_EUNSUPPORTED`。メソッド 31 以降は `sc=31` で第 1 バッファ先頭ワードが実メソッド番号。

| メソッド | 操作 | メソッド | 操作 |
|---|---|---|---|
| `0` / `19` | `fopen` / `fopen_with_env` | `15` / `16` | `print_string` / `getenv`（常に未設定） |
| `2` / `23` | `fflush` / `fsync` | `22` / `24` | `fileExists` / `fremove` |
| `3` | `fclose` | `26` / `27` / `28` | `opendir` / `closedir` / `readdir` |
| `4` / `5` | `fread` / `fwrite` | `29` / `30` | `mkdir` / `rmdir` |
| `8` / `9` / `10` | `ftell` / `fseek` / `flen` | `31` | `stat` |
| `11`–`14` | `rewind` / `feof` / `ferror` / `clearerr` | `32` / `33` | `ftrunc` / `frename` |

**許可パス（`C:\ProgramData\spacewar-sensors`, `OBJ_DONT_REPARSE`）：**
- `/vendor/etc/sensors/sns_reg_config`, `/vendor/etc/sensors/config/*.json` → `vendor\`（読取専用）
- `/mnt/vendor/persist/sensors/**` → `persist\`（R/W コピー；生の `persist` パーティションへは書き戻さない）
- `/sys/devices/soc0/*` → 固定定数（`hw_platform="QRD"`, `soc_id="475"`, `platform_version="65536"`, `platform_subtype="QRD"`, `platform_subtype_id="0"`, `revision="1.0"`）
- **`.` / `..` 解決：** マッピング前に各ツリー内部で解決（`registry/registry/../sns_reg_version` や `../temp.json` に必要）。ツリールートより上への脱出は `errno = 13`。上限：オープン 32 個、1 ファイル 1 MiB、接続あたり書込 64 MiB。
- **起動 `AutoGuard`：** 初回 RPC 送信前にディスクへ `AutoGuard=1` を書き（最大 100 回 × 0.1 s 再試行）、1 分間正常稼働または正常終了で `0` にクリア。

---

## 3. Part 2 — QMI IPC Router（`\\.\IPC`）＆ SSC Protobuf（**PROVEN**）

### 3.1 `\\.\IPC` IOCTL 仕様（`qcipcrouter7325.sys`, `ACPI\QCOM0A0D`）

ACL：`D:P(A;;GA;;;LS)(A;;GA;;;BA)`（`LocalService`＋`Administrators`）。overlapped で `GENERIC_READ | GENERIC_WRITE` オープン。

| IOCTL | 方式 | In / Out | 内容 |
|---|---|---|---|
| `0x122000` | BUFFERED | `—` / `20 B` | 制御イベント 1 件取得 |
| `0x122008` | BUFFERED | `16 B` / `8 + 16n B` | サービス検索：`{service, instance, mask, n}`（出力長厳密一致）→ `{total, returned, {svc, inst, node, port}[n]}` |
| `0x12200C` / `0x122010` | BUFFERED | `8 B` / `—` | サーバ登録 / 削除 `{service, instance}` |
| `0x122017` | NEITHER | `—` / `—` | データグラム待機（返却長は 8 B `{node, port}` ヘッダ込み） |
| `0x12201B` | NEITHER | `—` / `—` | 制御イベント待機 |
| `0x12201F` / `0x122023` | NEITHER | `—` / `—` | ポート作成 / クローズ |

- 実機 ADSP ノード：**node `5`**。`SNS_CLIENT_SVC` **`0x190`** v1 @ port `14`（`RESTART_PD` 後 `15`）；`SERVREG_NOTIF` **`0x42`** v1 inst `74` @ port `3`。

### 3.2 QMI ヘッダ＆サービスメッセージ

ヘッダ（7 B LE）：`u8 type` (`0` req, `2` resp, `4` ind), `u16 txn`, `u16 msg_id`, `u16 length`。TLV：`u8 type`, `u16 len`, `val`。

| サービス / Msg | ID | TLV |
|---|---|---|
| `SNS_CLIENT_REQ` | `0x20` | Req：`0x01` (`u16 n`+protobuf, `n<=1000`), 任意 `0x10` (`use_jumbo`)。Resp：`0x02` (`result, error`), 任意 `0x10` (`client_id`), `0x11` (`sns_std_error`) |
| `SNS_CLIENT_REPORT_IND` | **`0x21`** | `0x01` (`u64 client_id`), `0x02` (`u16 n`+protobuf, `n<=1000`) |
| `SNS_CLIENT_JUMBO_REPORT_IND` | **`0x22`** | 同上、`n<=62000` |
| `SERVREG_NOTIF QUERY_STATE` | `0x21` | Req `0x01` ドメイン名；Resp `0x10` state (`0x1FFFFFFF` up, `0x0FFFFFFF` down, `0x2FFFFFFF` early down, `0x7FFFFFFF` uninit) |
| `SERVREG_NOTIF RESTART_PD` | `0x24` | 音声・充電に影響せず `msm/adsp/sensor_pd` をクリーン再起動 |

### 3.3 SSC Protobuf メッセージ ID

固定 SUID：`{low = 0xABABABABABABABAB, high = 0xABABABABABABABAB}`。`susp_config` (`{1: processor=1, 2: delivery=0}`) は `required` のため `0` でも必須送信。

| Msg ID | 意味 | Msg ID | 意味 |
|---:|---|---:|---|
| `1` / `128` | 属性要求 / イベント（`attr 16`=種別, `attr 6`=レート） | `514` | on-change 有効化（ボディなし） |
| `10` | 無効化 | `768` | SUID イベント / 物理構成 |
| `130` | エラーイベント | `769` / `1031` | 近接イベント / 定期 |
| `512` | SUID 要求 | `1025` | `sns_std_sensor_event`（m/s², rad/s, µT, `[lux, raw]`） |
| `513` | ストリーミング設定（`float sample_rate`） | `2500` | Nothing 独自近接イベント（フィールド 1–3 同一） |

---

## 4. Part 3 — Windows UMDF2 `SensorsCx0102`（`EpiSensors.dll`, **PROVEN**）

| Windows センサー | SSC 種別 | 変換 | 既定しきい値 | 最短間隔 |
|---|---|---|---|---|
| `Accelerometer3D` | `accel` | **`-value / 9.80665`** (g) | `0.1` / 軸 | `5 ms` |
| `Gyrometer3D` | `gyro` | `value × 180 / π` (deg/s) | `0.1` / 軸 | `5 ms` |
| `Magnetometer3D` | `mag` | µT（`15..100 µT` 外は unreliable 報告） | `5` / 軸 | `10 ms` |
| `AmbientLight` | `ambient_light` | `data[0]` lux × `LuxPercent / 100` | `25%` かつ `1 lux` | `67 ms` |
| `Proximity` | `proximity` | near / far（object センサー） | 全変化 | — |
| `SimpleDeviceOrientation` | `accel` | 任意（`ExposeOrientation=1`；既定 `0` は `SensorService` 任せ） | 全変化 | — |

- **軸符号マッピング（`AccelAxes`/`GyroAxes`/`MagAxes` 既定 `"x y z"`）：** Android SSC は上向き軸が **`+9.8 m/s²`**、Windows は **`-1 g`**（画面上：SSC `z=+9.8` → Win `z=-1`、縦持ち：SSC `y=+9.8` → Win `y=-1`、反時計回り 90°：SSC `x=+9.8` → Win `x=-1`）。ジャイロ・地磁気は符号維持。
- **自動回転（`SensorService.dll`）：** `SimpleDeviceOrientation` 未公開時は `Accelerometer3D` から直接計算（200 ms / 0.1 g、回転中 40 ms / 0.05 g、デバウンス 200 ms）。
- **レジストリ：** `HKLM\SYSTEM\CurrentControlSet\Enum\<instance>\Device Parameters`（`AccelAxes`, `GyroAxes`, `MagAxes`, `LuxPercent`, `ExposeOrientation`）。
- **ログ：** `%SystemRoot%\ServiceProfiles\LocalService\AppData\Local\EpiSensors.log`（上限 256 KiB）。
