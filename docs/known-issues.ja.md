[English](known-issues.md) | 日本語

# 既知の不具合・安全上の注意点と復旧手順

**2027-01-02** 時点の `spacewar` / Windows 11 **22H2 ＆ 26H2（`26300.10253`）** ベースライン（`Mu-Silicium` `v38` ＋ DSDT `v36`）に適用されます。

---

## 現在の既知不具合・ハードウェア安全上の注意点

### 1. カメラ（`spacewar-camera`）：静止画撮影の緑変＆シャッター時ピントボケ（`EpiCamAvs v1.0.0.9` で `RESOLVED`、2026-12-31）
- **原因：** 静止画ピン切替（`Launch()` → `Drain()`）でストリーム停止時に `af_stop()` が VCM レンズを無限遠へ戻し、AWB ゲインも `4096/4096/4096`（1.0 倍）へリセットされていたうえ、シャッター直前の `FOCUSMODE=AUTO` が収束済みフォーカスを `Position=0` から再スイープしていた。
- **修正：** `EpiCamAvs v1.0.0.9` で `af_stop()` 直前の VCM DAC と収束済み 3A を退避して全 3 眼へ `epc_stream_resume()` 引き継ぎ、同一シーンでの `AUTO`/`LOCK` 維持、解像度切替時のスコア再基準化（`Rebase`）、および AF 収束待ちシャッターゲートを実装し実機完治を確認。

### 2. 低バッテリー時の S4 休止クラッシュ（`BugCheck 0x124`）＆ タッチキーボード非表示
- **S4 休止状態（`PROVEN`、2026-12-28）：** 休止状態が有効なまま残量が極低（約 2%）に達すると S4（`SleepInProgress=5`）へ移行し、`ntoskrnl` が TrustZone 保護メモリをスキャンして ARM64 外部アボート（`ESR=0x96000010`）を起こす。
  - **対処：** 休止状態を OFF（`powercfg /h off`, `HibernateEnabled=0`）にし、バッテリ切れ動作を AC/DC とも**シャットダウン**に設定する（`spacewar-apply.ps1` で自動適用）。
- **タッチキーボードが自動で出ない：** Windows 標準 `ButtonConverter` が `COL01`（仮想 Windows キー HID キーボード）・`COL02`（音量）・`COL03`（電源）を公開するため。**`HID\CONVERTEDDEVICE&COL01` のみ無効化**（`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`）すると音量・電源を維持したまま自動表示が復活する。

### 3. 携帯モデム（`spacewar-modem`）：起動時 `AMSS` とデュアルブート EFS 保護
- **生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には絶対に書き込まない：** `epirmtfs.exe` は `%ProgramData%\spacewar-modem\efs\active\` に対してのみ Copy-on-Write で QMI `RMTFS (0x0E)` を応答し、Android 純正 EFS を一切変更しない。
- **起動時は `AMSS`（`ACPI\QCOM0A1C`）の `ConfigFlags=1` を維持**し、`EpiIpa`＋`epirmtfs`＋`epiipaqmi` が立ち上がってから有効化する。

### 4. PMIC 昇圧の相互排他（バッテリーシェア vs USB-PD 充電／背面フラッシュ）
- 5 W 逆無線充電（`WLS_BOOST_EN=1`）稼働中に USB-PD 充電器を挿したり背面 LED フラッシュを点灯すると、PM8350B が即座にハードウェア電源断（`Event 41`・BSOD なし）を起こしうる。
- 充電器を挿す前に必ずバッテリーシェアを OFF にすること（`EpiPort v1.0.0.8` ⇔ `EpiFlash v1.0.0.3` と `Spacewar Manager` でもカーネル／UI 相互ロックを実施）。

### 5. 保守・ドライバ更新時の安全規則（22H2 ＆ 26H2）
- **`HalExtQCWdogTimer7325.inf`（`HALs\WatchDog`）は絶対にオフライン注入しない（`PROVEN`、`BugCheck 0x124 / Param1=0x11`）：** Kodiak パックの `HalExtQCWdogTimer7325.inf` を `dism /Add-Driver` で導入すると、`SYSTEM\ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` が登録され、`Kodiak/CSRT.aml`（`0x17C10000`）に一致して `winload.efi` が `HalExtQCWdogTimer.dll` をロードする。起動直後の `HalInitSystem` で `HalExtQCWdogTimer.dll+0x1140` が `APSS_WDOG_CTL`（物理 `0x17C10008`）へ `0` を書き込んだ瞬間、Nothing Phone (1) の TZ/XPU 保護により同期外部アボート（SEA、`DFSC=0x10`）→ 画面初期化前の無表示 `WHEA_UNCORRECTABLE_ERROR`（`0x124`, `Param1=0x11` `WheaErrSrcTypeSea`）で停止する。
  - **予防・復旧：** オフライン注入前に `HALs\WatchDog` を除外する。すでに注入した場合はオフライン `SYSTEM` ハイブから `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` を削除する（`spacewar` の `DSDT` には `QCOM0A04` が無いため再生成されない；`spacewar-apply.ps1` でも自動削除）。
- **26H2 `QcTrEE.inf` の `specialize` 上書き（約 10 秒スピン停止→PMIC `PS_HOLD` 電源断、`PROVEN`）：** 26H2 クリーン導入時の初回 `specialize` が `QcTrEE.inf` を再適用し、オフライン設定した `QcTrEE\Parameters` を `FSListener=1`・`QseeLogBuffer=1`・禁止 `SecureServices` 5 種へ戻してしまう。初回起動前は `spacewar-apply.ps1 -DeferQcTrEE` で `QcTrEE Start=4` のまま `specialize` を通過させ、通過後に安全な `QcTrEE\Parameters`（`FSListener=0`, `QseeLogBuffer=0`, `RegisterShmBridge=1`, 必須 3 種のみ）と `Start=3` を再適用する。
- **汎用 Kodiak `00816` ファームウェア混入による WPSS `Code 43`（`0xC000009E`）＆ WCN6750 消失（`PROVEN`）：** 汎用 Kodiak `qcwlan7325`（`WlanFWVer=00816`・汎用 `wpss.mbn`/`bdwlan.elf`/`regdb.bin`）は Nothing Phone (1) 純正 `WlanFWVer=00228` パッケージにランク勝ちし、TZ/PIL 署名検証に失敗する。汎用 `qcwlan7325` パッケージを削除し、`sarv2-allow` パッチ済みの `spacewar` `00228` パッケージをバインドする。
- **26H2 での ADSP/CDSP `Code 43`（`CM_PROB_FAILED_POST_START`）＆自動回転しない症状（`PROVEN`）：** `QCOM0A1B`/`QCOM0AB0` が無効（`ConfigFlags=1`）な状態で `qcsubsys_ext_{adsp,cdsp}7325.inf` を導入すると、クラスキーの `Interfaces`・`MANU`（ADSP）・`RPE_RestartingClientList` が欠落する。あわせて `QCOM0A1B` の `WaitForVolStartupAppComplete=0`、`C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}`、および `Services\EpiSensorRpc\Parameters\AutoAttach=1`（加速度・自動回転・照度に必須）を設定する。
- **稼働中 `Epinephrine` のライブ更新（`BugCheck 0x10E`）：** DWM 稼働中に現役の表示ドライバへ `devcon update` をかけると `VIDEO_MEMORY_MANAGEMENT_INTERNAL`（`0x10E`）になりうる。新パッケージを DriverStore へ配置し、参照切替またはオフライン適用後に再起動すること。
- **DriverStore 保護ファイル：** 電話側 Windows を停止した USB ガジェットモードでオフライン置換する。通常運用時は `bcdedit /debug off` を維持。
- **未給電 MMIO / `GCC VOTE2`：** 未給電の LPASS/QUP レジスタへのアクセスや `GCC` `VOTE2`（`0x00152008`、`qcpep7325` が排他管理）への書き込みは `WHEA_UNCORRECTABLE_ERROR`（`0x124`）になるため禁止。

---

## 復旧手順

### A. オフラインで `ConfigFlags=1` を復元する（`SYSTEM` ハイブ）

`pnputil /enable-device` は `ConfigFlags` を永続的に `0` へ書き換えるため、実験デバイス（旧公式 `qcdxkm7325` `ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0` や `AMSS` 等）を有効にしたままクラッシュすると次回起動でも再発する。電話側 Windows を停止し、U-Boot/UEFI の USB ガジェットモードで Windows ボリューム（例：`W:`）を公開して管理者プロンプトから復元する：

```bat
copy W:\Windows\System32\config\SYSTEM W:\Windows\System32\config\SYSTEM.pre-recovery
reg load HKLM\PhoneSystem W:\Windows\System32\config\SYSTEM
reg query HKLM\PhoneSystem\Select
```

`Select\Default` で有効なコントロールセット（通常 `ControlSet001`）を確認し、`ConfigFlags=1` を書き戻してアンロード後、念のため再ロードして反映を検証する：

```bat
reg add "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags /t REG_DWORD /d 1 /f
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg unload HKLM\PhoneSystem
```

退避したハイブはリポジトリ外へ保管すること。稼働中の端末でも、実験デバイスを無効化した後は再起動前に必ず `ConfigFlags = 0x1` を確認する。

### B. 起動初期クラッシュのダンプ採取（`DedicatedDumpFile`）

ページファイル初期化前のバグチェックは既定ではダンプが残らない。オフラインの `SYSTEM` ハイブ `ControlSet001\Control\CrashControl` に以下を設定すると、クラッシュ後に `C:\DedicatedDump.sys` をオフライン（または SYSTEM 権限コピー）で回収できる：

```text
DedicatedDumpFile    (REG_SZ)    = C:\DedicatedDump.sys
DumpFileSize         (REG_DWORD) = 1024          ; MB
CrashDumpEnabled     (REG_DWORD) = 2             ; kernel dump
AlwaysKeepMemoryDump (REG_DWORD) = 1
```

---

## 解決済みの過去クラッシュ（参照用）

1. **`BugCheck 0x101`（`CLOCK_WATCHDOG_TIMEOUT` — 2026-12-25 完治）：**
   - **原因（`PROVEN`）：** `Mu-Silicium` の GICv3 `IRM=1` エラッタスタブ（`ShellCode.h`、`nt!HalpGic3RequestInterrupt+0xEC` へのパッチ）が callee-saved の `x20/x21/x22` を破壊し `w21 = 0` で返っていたため、`nt!HalpInterruptSendIpi` が `msr daifclr, #2` を飛ばして `DAIF.I = 1` のまま戻り、`KeFlushProcessWriteBuffers` 競合で永久デッドロックしていた。
   - **修正：** `Mu-Silicium` `main`（`200bed8` 以降）でスタブ 18 ワードをスクラッチ `x11/x12/w13` へ変更。全 8 コア完走（`numproc=4` 不要）。
2. **ADSP / WPSS 起動時 `BugCheck 0x0A`（`IRQL_NOT_LESS_OR_EQUAL` — 2026-11-07 / 2026-12-27 解決）：**
   - **原因（`PROVEN`）：** `qcsubsys7325.sys` の RVA `0x4B214` が、`SSDD`（`QCOM0A20`）登録時の初期化（`0x48210`）より前に未初期化 QMI ミューテックス（`image+0x76568`）を待機していた。
   - **修正：** `Silicium-ACPI` DSDT `v35+` で `WPSS`・`ADSP` に `SSDD` 等への `_DEP` を追加し、純正再結合 `spacewar_adsp.mbn`＋`battmgr.jsn` と組み合わせて解消。*（旧 DSDT `≤ v34b` では ADSP `ConfigFlags=1` を維持。）*
3. **サインイン直後の短時間 UI フリーズ（`SlowSubmit` — `Epinephrine v20.0.2.196` で解決）：**
   - **原因と修正：** GPU オーナースレッド上の TLB フラッシュ毎の同期 `ZwFlushKey` 5 回を撤廃し、`VkPipelineCache` 永続化と GX/ISR 処理を堅牢化（発生 0 件）。

安全な基準構成は [install.ja.md](install.ja.md)、終了済みの旧公式 `qcdxkm7325` 表示調査記録は [display-investigation.ja.md](display-investigation.ja.md) を参照してください。
