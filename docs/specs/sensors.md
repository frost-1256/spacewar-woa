English | [日本語](sensors.ja.md)

# Sensors Stack Specification (`spacewar-sensors`: FastRPC, QMI/SSC & `SensorsCx`)

Last updated: **2026-12-28** — Target: **Nothing Phone (1)** (`spacewar` / `SM7325`, ADSP `ADSP.HT.5.5-00961-LAHAINA-1`).

Independent open-source two-driver Windows stack based on reverse engineering, replacing Qualcomm's `qcSensors.dll` and uninstalled `qcadsprpc7325.sys` (`ACPI\QCOM0A5C`, Problem 28):
1. **`EpiSensorRpc.sys`** (`ROOT\EPISENSORRPC`, KMDF 1.31) — FastRPC `adsp_default_listener` / `apps_std` file server over `\Device\GLINK`.
2. **`EpiSensors.dll`** (`ROOT\EPISENSORS`, UMDF 2.31 `SensorsCx0102`, `v1.0.0.1`) — QMI/protobuf SSC client over `\\.\IPC`.

All 5 physical sensors and 360° Windows auto-rotation are **PROVEN** live on Nothing Phone (1).

---

## 1. Boot & Domain Architecture (**PROVEN**)

- The ADSP root domain (`adsp.b10` @ `0xF0102000`) spawns four static protection domains from its boot table:
  - `pd_audio` (`F027BDF0` / `F0117080`) → `audio_process`
  - `pd_sensors` (`F027BF00` / `F01170D0`) → **`sensor_process`** (`sensor_pd`, `adsp.b21` @ `0xB2100000`)
  - `battmngr_pd` (`F027B050` / `F01170F0`) → `charger_process`
- **Important name mismatch:** `qcadsprpc7325.sys` waits for `msm/adsp/sensors_pd`, whereas Nothing's firmware & `adsps.jsn` expose **`msm/adsp/sensor_pd`** (instance `74`).
- `sensor_pd` boots automatically and registers `SNS_CLIENT_SVC` (`0x190`), **but publishes zero SUIDs** (`REGISTRY_MISSING`) until a FastRPC default listener serves `/vendor/etc/sensors/*`, `/mnt/vendor/persist/sensors/*`, and `/sys/devices/soc0/*`.
- `fopen` retry behavior (`B217CB24`): **10 retries**, **`2 s` pause** when `errno = 67` (`0x43`, no default listener registered), else `20 ms`.

### 1.1 Published Physical Sensors (Live, 2026-12-27)

| SSC Type | Chip / Vendor | SSC I2C Bus | Mode | Rates (Hz) | Sample Live Reading |
|---|---|---|---|---|---|
| `accel` | **`icm4x6xx`** (TDK-Invensense) | I2C 2, `0x68`, IRQ 103 | streaming | `12.5, 25, 50, 100, 200, 500` | `(0.072, 0.058, 9.692)` m/s² face up |
| `gyro` | **`icm4x6xx`** (TDK-Invensense) | I2C 2, `0x68`, IRQ 103 | streaming | `12.5, 25, 50, 100, 200, 500` | `(-0.013, -0.030, -0.017)` rad/s |
| `mag` | **`mmc56x3x`** (Memsic) | I2C 2, `0x30`, polled | streaming | `10, 20, 50, 100` | `(-499.8, 598.8, 395.8)` µT (**uncalibrated**) |
| `ambient_light` | **`STK32660`** (`STK3A6x`, Sensortek) | I2C 2, `0x48`, IRQ 142, DRI=1 | on-change | `5, 10, 15` | `270` lux |
| `proximity` | **`STK32660`** (`STK3A6x`, Sensortek) | I2C 2, `0x48`, IRQ 142, DRI=1 | on-change | — | far, raw `2469` |

---

## 2. Part 1 — FastRPC File Server (`EpiSensorRpc.sys`)

### 2.1 APPS SMMU Verification (`0x15000000`, **PROVEN**)

| SID | Live `SMR` / `S2CR` | CB | CB Phys | Name | Live `SCTLR` (`M=0`) | Live `FSR` |
|---|---|---|---|---|---|---|
| `0x1803` | `SMR[39]=0x80001803` / `0x26` | 38 | `0x150A6000` | `S1_ADSP_2` | `0x0C736302` | `0x400` (no fault) |
| `0x1804` | `SMR[40]=0x80001804` / `0x27` | 39 | `0x150A7000` | `S1_ADSP_3` | `0x36716708` | `0x400` (no fault) |
| `0x1805` | `SMR[41]=0x80001805` / `0x28` | 40 | `0x150A8000` | `S1_ADSP_4` | `0x1BE30712` | `0x400` (no fault) |

- Device address formula: **`PA | ((SID & 0xF) << 32)`** (`0x1803` → `PA | (3ULL << 32)`). Memory must be contiguous, uncached (`260 KiB`), and **`< 4 GiB`**.
- **Read-only guard (`smmu_guard.hxx`):** Refuses unless SMMU is enabled, `IDR0`/`IDR1` match, `sGFSR = 0`, single exact SMR hit, `S2CR` type = `0` (translation), expected CB, `SCTLR.M = 0`, and `FSR & 0x1FE = 0`. Runs before GLINK open, before/after attach, and after every ADSP request.

### 2.2 GLINK Wire Protocol (`fastrpcglink-apps-dsp` on `lpass`, **PROVEN**)

**Call message (40 bytes, LE):**

| Offset | Field | Type | Notes |
|---|---|---|---|
| `0x00` | `pid` | `u32` | `0` for calls to handle `1`, else client ID |
| `0x04` | `tid` | `u32` | Caller thread ID |
| `0x08` | `ctx` | `u64` | `[1:0]` domain (**`2` = sensors**), `[13:6]` slot, `[63:16]` counter |
| `0x10` | `handle` | `u32` | Target remote handle |
| `0x14` | `sc` | `u32` | `(method << 24) \| (inbufs << 16) \| (outbufs << 8) \| inhandles/outhandles` |
| `0x18` | `addr` | `u64` | Shared buffer device address (page-aligned, with SID MSW) |
| `0x20` | `size` | `u64` | Buffer size |

**Response:** 12–16 B (`ctx u64`, `result i32`) or 24 B with flags (`1`/`2` early, `0`/`3` final).  
**Shared memory layout (for `n` args):** `n × {pv u64, len u64}` (stores low 32-bit device addr in `pv`), `n × {num u32, pgidx u32}`, `n × {addr u64, size u64}`, 484-byte metadata area (16 descriptors, 64 CRCs, 12 counters, hint), then 128B-aligned argument data.

### 2.3 Mandatory Attach & Default Listener Sequence (**PROVEN**)

| Step | Handle | Method | Arguments | Why Order Is Strict |
|---:|---:|---:|---|---|
| 1 | `1` | `0` (`attach`) | in: client ID `u32` | Attaches to running `sensor_pd` (domain `2`) |
| 2 | `0` | `0` (`open`) | in: `"adsp_default_listener"`; out: `{handle, dlerror}` | Before `init2` so any dlopen fails fast without deadlock |
| 3 | `3` | `3` (`init2`) | none | Initializes reverse-call listener |
| 4 | from step 2 | `0` (`register`) | none (`sc = 0`) | After `init2`; registers as default client (`B23113F8`). Second registrant gets `0x8000040D` |
| 5 | `3` | `4` (`next2`) | in: `{ctx, result, replyLen, room}` + reply; out: `{ctx, handle, sc, needed}` + req | Loop forever serving ADSP reverse calls |
| — | `1` | `1` (`release`) | in: client ID | Teardown |

### 2.4 `apps_std` Reverse-RPC Methods & Sandbox (**PROVEN**)

Handle `0` = `apps_remotectl` (`open`/`close`). `open("apps_std")` returns handle `1`. All other interfaces return `AEE_EUNSUPPORTED`. From method 31 onward, `sc` encodes `31` and the first word of the first buffer holds the real method number.

| Methods | Operations | Methods | Operations |
|---|---|---|---|
| `0` / `19` | `fopen` / `fopen_with_env` | `15` / `16` | `print_string` / `getenv` (always unset) |
| `2` / `23` | `fflush` / `fsync` | `22` / `24` | `fileExists` / `fremove` |
| `3` | `fclose` | `26` / `27` / `28` | `opendir` / `closedir` / `readdir` |
| `4` / `5` | `fread` / `fwrite` | `29` / `30` | `mkdir` / `rmdir` |
| `8` / `9` / `10` | `ftell` / `fseek` / `flen` | `31` | `stat` |
| `11`–`14` | `rewind` / `feof` / `ferror` / `clearerr` | `32` / `33` | `ftrunc` / `frename` |

**Path allowlist (`C:\ProgramData\spacewar-sensors`, `OBJ_DONT_REPARSE`):**
- `/vendor/etc/sensors/sns_reg_config`, `/vendor/etc/sensors/config/*.json` → `vendor\` (read-only)
- `/mnt/vendor/persist/sensors/**` → `persist\` (R/W copy; never writes to raw `persist` partition!)
- `/sys/devices/soc0/*` → synthesized constants (`hw_platform="QRD"`, `soc_id="475"`, `platform_version="65536"`, `platform_subtype="QRD"`, `platform_subtype_id="0"`, `revision="1.0"`)
- **`.` and `..` resolution:** Resolved lexically **inside** each tree before mapping (firmware requests `registry/registry/../sns_reg_version` and `../temp.json`). Escaping above a tree root returns `errno = 13`. Limits: 32 open files, 1 MiB/file, 64 MiB written/connection.
- **Boot `AutoGuard`:** Written (`AutoGuard=1`) before the first RPC message (retried up to 100×0.1 s after system hive becomes writable), cleared after 1 min of healthy listening or orderly shutdown. If Windows crashes/reboots within that minute, next boot skips auto-attach.

---

## 3. Part 2 — QMI IPC Router (`\\.\IPC`) & SSC Protobuf (**PROVEN**)

### 3.1 `\\.\IPC` IOCTL Contract (`qcipcrouter7325.sys`, `ACPI\QCOM0A0D`)

ACL: `D:P(A;;GA;;;LS)(A;;GA;;;BA)` (`LocalService` + `Administrators`). Open overlapped with `GENERIC_READ | GENERIC_WRITE`.

| IOCTL | Method | In / Out | Purpose |
|---|---|---|---|
| `0x122000` | BUFFERED | `—` / `20 B` | Dequeue one control event (server add/remove, client remove, TX resume) |
| `0x122008` | BUFFERED | `16 B` / `8 + 16n B` | Find services: in `{service, instance, mask, n}` (exact output size!); out `{total, returned, {svc, inst, node, port}[n]}` |
| `0x12200C` / `0x122010` | BUFFERED | `8 B` / `—` | Register / remove server `{service, instance}` |
| `0x122017` | NEITHER | `—` / `—` | Wait for datagram (returned bytes = full size including 8 B `{node, port}` header) |
| `0x12201B` | NEITHER | `—` / `—` | Wait for control event |
| `0x12201F` / `0x122023` | NEITHER | `—` / `—` | Create / close port on handle |

- `ReadFile` / `WriteFile` carry `{u32 node, u32 port}` + QMI packet. `ERROR_BUSY` (170) indicates flow control.
- Live ADSP node: **node `5`**. `SNS_CLIENT_SVC` **`0x190`** v1 @ port `14` (moves to `15` after `RESTART_PD`); `SERVREG_NOTIF` **`0x42`** v1 inst `74` @ port `3`.

### 3.2 QMI Header & Service Messages

Header (7 B LE): `u8 type` (`0` req, `2` resp, `4` ind), `u16 txn`, `u16 msg_id`, `u16 length`. TLVs: `u8 type`, `u16 len`, `val`.

| Service / Msg | ID | TLVs |
|---|---|---|
| `SNS_CLIENT_REQ` | `0x20` | Req: `0x01` (`u16 n` + protobuf, `n<=1000`), opt `0x10` (`u8 use_jumbo`). Resp: `0x02` (`result, error`), opt `0x10` (`u64 client_id`), `0x11` (`u32 sns_std_error`) |
| `SNS_CLIENT_REPORT_IND` | **`0x21`** | `0x01` (`u64 client_id`), `0x02` (`u16 n` + protobuf, `n<=1000`) |
| `SNS_CLIENT_JUMBO_REPORT_IND` | **`0x22`** | Same, `n<=62000` (sent when `use_jumbo_report` set) |
| `SERVREG_NOTIF QUERY_STATE` | `0x21` | Req `0x01` domain path (no NUL); Resp `0x10` state (`0x1FFFFFFF` up, `0x0FFFFFFF` down, `0x2FFFFFFF` early down, `0x7FFFFFFF` uninit) |
| `SERVREG_NOTIF RESTART_PD` | `0x24` | Cleanly restarts `msm/adsp/sensor_pd` without disturbing audio/charging |

### 3.3 SSC Protobuf Message IDs

Well-known SUID: `{low = 0xABABABABABABABAB, high = 0xABABABABABABABAB}`. `susp_config` (`{1: processor=1 (APSS), 2: delivery=0 (WAKEUP)}`) is `required` — always encode even when `delivery=0`.

| Msg ID | Meaning | Msg ID | Meaning |
|---:|---|---:|---|
| `1` / `128` | Attribute req / event (`attr 16`=stream type, `attr 6`=rates) | `514` | Enable on-change sensor (no body) |
| `10` | Disable | `768` | SUID event / physical config |
| `130` | Error event | `769` / `1031` | Proximity event / recurrent |
| `512` | SUID request (`data_type`, `register_updates`, `default_only`) | `1025` | `sns_std_sensor_event` (accel m/s², gyro rad/s, mag µT, ALS `[lux, raw]`) |
| `513` | Streaming config (`float sample_rate`) | `2500` | Nothing custom proximity event (same fields 1–3) |

---

## 4. Part 3 — Windows UMDF2 `SensorsCx0102` (`EpiSensors.dll`, **PROVEN**)

| Windows Sensor | SSC Type | Conversion | Default Threshold | Min Interval |
|---|---|---|---|---|
| `Accelerometer3D` | `accel` | **`-value / 9.80665`** (g) | `0.1` / axis | `5 ms` |
| `Gyrometer3D` | `gyro` | `value × 180 / π` (deg/s) | `0.1` / axis | `5 ms` |
| `Magnetometer3D` | `mag` | µT (reported "unreliable" outside `15..100 µT`) | `5` / axis | `10 ms` |
| `AmbientLight` | `ambient_light` | `data[0]` lux × `LuxPercent / 100` | `25%` and `1 lux` | `67 ms` |
| `Proximity` | `proximity` | near / far ("object" sensor) | every change | — |
| `SimpleDeviceOrientation` | `accel` | optional (`ExposeOrientation=1`; default `0` uses `SensorService`) | every change | — |

- **Axis sign mapping (`AccelAxes`/`GyroAxes`/`MagAxes` default `"x y z"`):** Android SSC reports **`+9.8 m/s²`** on the upward axis; Windows expects **`-1 g`** on the upward axis (face up: SSC `z=+9.8` → Win `z=-1`; upright: SSC `y=+9.8` → Win `y=-1`; rotated 90° CCW: SSC `x=+9.8` → Win `x=-1`). Gyro and Mag keep their signs.
- **Auto-rotation (`SensorService.dll`):** When no `SimpleDeviceOrientation` is exposed, Windows computes rotation directly from `Accelerometer3D` (200 ms / 0.1 g, 40 ms / 0.05 g while turning, 200 ms debounce).
- **Registry config:** `HKLM\SYSTEM\CurrentControlSet\Enum\<instance>\Device Parameters` (`AccelAxes`, `GyroAxes`, `MagAxes`, `LuxPercent`, `ExposeOrientation`).
- **Log:** `%SystemRoot%\ServiceProfiles\LocalService\AppData\Local\EpiSensors.log` (max 256 KiB).
