[English](known-issues.md) | 日本語

# 既知の不具合・安全上の注意点と復旧手順

2027-01-02 時点の `spacewar` / Windows 11 ARM64 22H2（`22621.4317`）＆ 26H2（`26300.10253`）ベースライン（`Mu-Silicium v38 RELEASE` ＋ DSDT `v36`）に適用されます。

---

## 現在の既知不具合・ハードウェア安全上の注意点

### 1. 低バッテリー時の S4 休止クラッシュ（`BugCheck 0x124`）＆ タッチキーボード非表示
- S4 休止状態（`BugCheck 0x124`）：残量極低時に S4（`SleepInProgress=5`）へ入ると `ntoskrnl` が TrustZone 保護メモリを走査し外部アボート（`ESR=0x96000010`）を起こす。休止状態を OFF（`powercfg /h off`, `HibernateEnabled=0`）にし、バッテリ切れ動作を AC/DC ともシャットダウンへ設定する（`spacewar-apply.ps1` で自動設定）。
- タッチキーボード非表示：標準 `ButtonConverter` が仮想 HID キーボード `HID\CONVERTEDDEVICE&COL01` を公開するため。`spacewar-apply.ps1 -DisableVirtualButtonKeyboard` で `COL01` のみ無効化し、音量（`COL02`）と電源（`COL03`）は維持する。

### 2. 携帯モデム（`spacewar-modem`）：起動時 `AMSS` とデュアルブート EFS 保護
- 生の UFS LUN 5（`modemst1`/`modemst2`/`fsg`/`fsc`）には一切書き込まない。`epirmtfs.exe` は `%ProgramData%\spacewar-modem\efs\active\` 上の Copy-on-Write のみで QMI `RMTFS (0x0E)` を処理し、Android 純正 EFS を保護する。
- 起動時は `AMSS`（`ACPI\QCOM0A1C`）の `ConfigFlags=1` を維持し、`EpiIpa`・`epirmtfs`・`epiipaqmi` 起動後に有効化する。

### 3. PMIC 昇圧の相互排他（バッテリーシェア vs USB-PD 充電／背面フラッシュ）
- 5 W 逆無線充電（`WLS_BOOST_EN=1`）稼働中に USB-PD 充電器接続や背面 LED フラッシュ点灯を行うと、PM8350B が即時ハードウェア電源断（`Event 41`、BSOD なし）を起こしうる。充電器接続前に必ずバッテリーシェアを OFF にする（`EpiPort v1.0.0.8` ⇔ `EpiFlash v1.0.0.3` と `Spacewar Manager` でもカーネル／UI 相互ロックを実施）。

### 4. 保守・ドライバ更新時の安全規則（22H2 ＆ 26H2）
- `HalExtQCWdogTimer7325.inf`（`HALs\WatchDog`）のオフライン注入禁止（画面初期化前の無表示 `BugCheck 0x124 / Param1=0x11`）：注入すると `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` が登録され（`CSRT.aml` `0x17C10000` に一致）、`HalInitSystem` で `HalExtQCWdogTimer.dll` が TZ 保護下の `APSS_WDOG_CTL`（`0x17C10008`）へ書き込む。`dism /Add-Driver` 前に `HALs\WatchDog` を除外するか、オフライン `SYSTEM` ハイブから `ControlSet001\Control\OSExtensionDatabase\VEN_QCOM&DEV_100B` を削除する（`spacewar-apply.ps1` で自動削除）。
- 26H2 `QcTrEE.inf` の `specialize` 上書き（約 10 秒スピン停止→PMIC `PS_HOLD` 電源断）：26H2 クリーン導入の初回 `specialize` が `QcTrEE\Parameters` を `FSListener=1`・`QseeLogBuffer=1`・禁止 `SecureServices` 5 種へ戻す。初回起動前は `spacewar-apply.ps1 -DeferQcTrEE`（`QcTrEE Start=4`）で `specialize`/OOBE を通過させ、完了後に `spacewar-apply.ps1 -Local` で `FSListener=0`・`QseeLogBuffer=0`・`RegisterShmBridge=1`・必須 3 種 `SecureServices`・`Start=3` を再適用する。
- 汎用 Kodiak `00816` ファームウェア混入による WPSS `Code 43`（`0xC000009E`）：汎用 `qcwlan7325`（`WlanFWVer=00816`）は Nothing 純正署名 `WlanFWVer=00228`（`wpss.mbn`/`bdwlan.elf`/`regdb.bin`）にランク勝ちし TZ/PIL 検証で拒否される。汎用 `qcwlan7325` パッケージを削除し、`sarv2-allow` パッチ済み `spacewar` `00228` パッケージをバインドする。
- ADSP/CDSP `Code 43`（`CM_PROB_FAILED_POST_START`）＆自動回転しない症状：`QCOM0A1B`/`QCOM0AB0` が `ConfigFlags=1` の状態で `qcsubsys_ext_{adsp,cdsp}7325.inf` を導入するとクラスキー（`Interfaces`・ADSP の `MANU`・`RPE_RestartingClientList`）が欠落する。上記キーに加え、`QCOM0A1B` の `WaitForVolStartupAppComplete=0`、`C:\Windows\System32\drivers\spacewar\{spacewar_adsp.mbn,spacewar_cdsp.mbn,battmgr.jsn}`、`Services\EpiSensorRpc\Parameters\AutoAttach=1` を確認する。
- 稼働中 `Epinephrine` のライブ更新禁止（`BugCheck 0x10E`）：DWM 稼働中に現役の表示ドライバへ `devcon update` を実行せず、DriverStore 登録＋参照切替（またはオフライン置換）後に再起動する。
- DriverStore 保護ファイル＆カーネルデバッグ：保護ファイルは電話側 Windows を停止した USB ガジェットモードでオフライン置換し、通常時は `bcdedit /debug off` を維持する。
- 未給電 MMIO ＆ `GCC VOTE2`：未給電 LPASS/QUP レジスタへのアクセスや `GCC` `VOTE2`（`0x00152008`、`qcpep7325` 排他管理）への書き込みは `BugCheck 0x124` を招くため厳禁。

---

## 復旧手順

### A. オフラインで `ConfigFlags=1` を復元する（`SYSTEM` ハイブ）

`pnputil /enable-device` は `ConfigFlags` を永続的に `0` へ変更するため、実験デバイス（旧公式 GPU `ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0` や `AMSS` 等）で起動凍結した場合は電話側 Windows を停止し、U-Boot/UEFI の USB ガジェットモードで Windows ボリューム（例：`W:`）を公開して管理者プロンプトから復元します：

```bat
copy W:\Windows\System32\config\SYSTEM W:\Windows\System32\config\SYSTEM.pre-recovery
reg load HKLM\PhoneSystem W:\Windows\System32\config\SYSTEM
reg query HKLM\PhoneSystem\Select
```

有効なコントロールセット（通常 `ControlSet001`）を確認し、`ConfigFlags=1` を設定・確認してアンロードします：

```bat
reg add "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags /t REG_DWORD /d 1 /f
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg unload HKLM\PhoneSystem
```

退避ハイブはリポジトリ外へ保管し、実験デバイス無効化後は再起動前に必ず `ConfigFlags = 0x1` を確認してください。

### B. 起動初期クラッシュのダンプ採取（`DedicatedDumpFile`）

ページファイル初期化前のバグチェックは既定でダンプを残しません。オフライン `SYSTEM` ハイブの `ControlSet001\Control\CrashControl` に以下を設定すると、クラッシュ後に `C:\DedicatedDump.sys` をオフライン回収できます：

```text
DedicatedDumpFile    (REG_SZ)    = C:\DedicatedDump.sys
DumpFileSize         (REG_DWORD) = 1024          ; MB
CrashDumpEnabled     (REG_DWORD) = 2             ; kernel dump
AlwaysKeepMemoryDump (REG_DWORD) = 1
```

---

## 解決済みの過去不具合（参照用）

1. `BugCheck 0x101`（`CLOCK_WATCHDOG_TIMEOUT`、`Mu-Silicium` `200bed8` 以降で解決）：GICv3 `IRM=1` エラッタスタブが callee-saved `x20–x22` を破壊し `DAIF.I=1` のまま返っていた不具合をスクラッチ `x11/x12/w13` へ修正（全 8 コア稼働、`numproc=4` 不要）。
2. ADSP / WPSS 起動時 `BugCheck 0x0A`（DSDT `v35+` で解決）：`SSDD`（`QCOM0A20`）初期化前に `qcsubsys7325.sys` が未初期化 QMI ミューテックスを待機していた競合を `_DEP` 順序付けと `spacewar_adsp.mbn`＋`battmgr.jsn` で解消（旧 DSDT `≤ v34b` では ADSP `ConfigFlags=1` 維持）。
3. サインイン直後の短時間 UI 停止（`SlowSubmit`、`Epinephrine v20.0.2.196` で解決）：GPU TLB フラッシュ時の同期 `ZwFlushKey` を撤廃し、永続 `VkPipelineCache` を導入。
4. カメラ静止画の緑変＆シャッター時ピントボケ（`EpiCamAvs v1.0.0.9` で解決）：静止画ピン切替時に 3A/AWB ゲイン初期化と `af_stop()` による無限遠戻りが起きていた問題を、`epc_stream_resume()` での収束済み 3A＋VCM DAC 引き継ぎと AF 収束シャッターゲートで解消。

安全な基準構成は [install.ja.md](install.ja.md)、終了済みの旧公式 `qcdxkm7325` 表示調査記録は [display-investigation.ja.md](display-investigation.ja.md) を参照してください。
