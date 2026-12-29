[English](known-issues.md) | 日本語


# 既知の問題、クラッシュの仕組み、復旧

**2026-12-29 時点**の spacewar / Windows 11 22H2 基準構成を対象にする。プラットフォームの **0x101** フリーズと ADSP の **0x0A** 開始順クラッシュは別の障害（いずれも現行 UEFI / DSDT で解消済み）。ノイズ表示、ドライバ開始失敗、システム無応答も別の観測として、何が起きたかを記録する。

## 1. BugCheck 0x101：プロセッサ間の相互ランデブー（**2026-12-25 根本原因特定・根治済み**）

**PROVEN 根本原因（2026-12-25 解明）：** `Mu-Silicium`（`KodiakPkg.dsc.inc` の `HAS_GIC_V3_WITHOUT_IRM_FLAG_SUPPORT_ERRATA = 1`）が Windows カーネルの `nt!HalpGic3RequestInterrupt+0xEC` へ注入する GICv3 IRM=1 エミュレーションスタブ（`Silicon/Qualcomm/QcomPkg/Library/ErrataPatchesLib/ShellCode.h`）が、`x29/x30` しか退避せずに callee-saved レジスタ `x20/x21/x22` を破壊し、`w21 = 0` で戻っていた。呼び出し元 `nt!HalpInterruptSendIpi` は IRQ 解除フラグを `w21` に保持しているため、全他コア向けブロードキャスト IPI（IRM=1）のたびに `cbz w21` で `msr daifclr, #2` がスキップされ、**`DAIF.I = 1`（割り込み禁止）のまま返るバグ**だった。2 CPU が同時に `KeFlushProcessWriteBuffers` 等へ入ると相互に IPI を受け取れず必ずデッドロックする。

**PROVEN 根治（`Mu-Silicium` `main`、`200bed8` 取り込み済み）：** `ShellCode.h`（x10/x8 両変種 18 ワード）の作業レジスタを `x22/x20/w21` → スクラッチ `x11/x12/w13` へ変更。Unicorn 実メモリエミュレーション・QEMU 11.2 GICv3 ベアメタル再現（最大 165,359 回の重複送信を通過）のうえ、実機で従来の 100% 0x101 再現条件（`epiprobe --stress` `Lock2`/`delay=0`）を 4 コア（1.31 GiB）および **8 コア全開（W-4a スキャンアウト＋2.34 GiB GPU Paging＋800 MiB Lock2 往復照合）** で 0x101 発生 0 回を確認した。`numproc=4` 制限は不要。旧 UEFI イメージを使うと再発するため、必ず `Mu-Silicium` `main`（`200bed8` 以降）の `Mu-spacewar.img` を使うこと。

### 旧 UEFI 利用時の歴史的緩和策（参考）

1. GPU はブート時無効とし、自動有効化・自動再試行タスクを避ける。
2. 目的を決めた短い実験だけ手動有効化し、できればサインイン画面の静かな時間を選ぶ。サインイン後に試すなら背後の活動を減らすが、どちらも根治ではない。
3. 必要な証拠を速やかに採取して無効化する。ノイズ状態のパイプラインを回し続けると発熱する。
4. 有効化後の再起動前には毎回 ConfigFlags=1 を確認し、後片付け未完なら次の Windows 起動前にオフライン修復する。
5. 実験設計では不要な flush のバーストや有効化の往復を減らす。ただし確定した修正とは説明しない。

これはタッチ・Wi-Fi・Bluetooth の基準構成を守り、障害に遭遇する機会を減らす対策。今後フリーズしない証明にも、DSI FIFO underflow が CPU デッドロックを起こす証拠にもならない。

## 2. ConfigFlags の罠：実行時有効化が次のブートにも残る

`pnputil /enable-device` はグラフィックスの無効フラグを永続的に解除し、**ConfigFlags=0** にしうる。実行時有効化はブート設定を変えないという旧理解は、オフラインハイブの実測で否定された。無効化前にクラッシュすると次のブートでも GPU が開始する。連続ブート凍結は新しいパッチの退行ではなく、前回有効化の残存状態かもしれない。

現行の `gpu_now` は有効化して5分間状態を記録するだけで、無効化、ConfigFlags 復元、クラッシュ復旧を行わない。最後に “survived” と記録されても、次のブートが安全とは限らない。

### 正常な動作中セッションで毎回確認する

管理者プロンプトでデバイスを無効化してから照会する。コマンドの戻り値だけで永続化を推測しない。

```bat
pnputil /disable-device "ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0"
reg query "HKLM\SYSTEM\CurrentControlSet\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
```

期待値は **REG_DWORD 0x1** とデバイスの無効状態。1でなければ安全な設定と思い込んで再起動しない。不安定なライブセッションを繰り返さず、必要ならオフライン復旧を使う。

### オフライン復旧例

電話の Windows を停止し、ガジェットモードでボリュームを公開する。例の `W:` は照合済みの電話 Windows ボリュームだけを指す。保守環境の管理者プロンプトで実行し、バックアップは非公開でリポジトリ外に保管する。

```bat
copy W:\Windows\System32\config\SYSTEM W:\Windows\System32\config\SYSTEM.pre-recovery
reg load HKLM\PhoneSystem W:\Windows\System32\config\SYSTEM
reg query HKLM\PhoneSystem\Select
```

`Select\Default` を使って次回通常起動のコントロールセットを特定し、`Current`／`LastKnownGood` と比較する。実証済み構成は **ControlSet001**。以下はその選択を確認済みの場合の例で、違うなら実際のセットに置換する。編集前にも値を照会する。

```bat
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg add "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags /t REG_DWORD /d 1 /f
reg query "HKLM\PhoneSystem\ControlSet001\Enum\ACPI\VEN_QCOM&DEV_0A36&SUBSYS_IDP07325&REV_0118\0" /v ConfigFlags
reg unload HKLM\PhoneSystem
```

各操作の成功を確認し、同じハイブを再ロードして同じ値をもう一度照会し、アンロードしてから安全に取り外す。2回目の読み取りはアンロード後の永続状態の確認で、flush 前のレジストリエディタ表示だけでは足りない。以前の復旧バックアップを上書きしたり、別端末・別構成の SYSTEM ハイブを丸ごとコピーしたりしない。ここでの基準値は厳密に1。別環境で他の構成ビットがあるなら、元値をバックアップに残して確認する。

ADSP のブート開始も有効にした場合は、実際に列挙された ADSP インスタンスを特定し、同じ確認済みセットで無効の基準へ戻す。グラフィックスのパスを代用したり、ADSP のインスタンス末尾を創作したりしない。

## 3. ADSP ブートクラッシュ：BugCheck 0x0A

**PROVEN な静的所有関係：** `qcsubsys7325.sys` は呼び出し RVA **0x4B214**（戻り **0x4B218**）で、埋め込み Qualcomm MSM Interface（QMI）ミューテックス **image+0x76568** を待つ。渡しているのはオブジェクトのアドレスで、NULL ではない。静的領域は initializer RVA **0x48210** 実行までゼロのまま。初期化連鎖は SSDD 登録 callback **0xB3C50 → 0x4B6C8 → 0x48210** で、最初の登録時に初期化する。SSDD は **Qualcomm Subsystem Dependency Device / QCOM0A20**。QSM は別の **Qualcomm Service Manager Device / QCOM0A1E** で、このミューテックスを初期化しない。

未初期化 dispatcher object の待機は、オブジェクト自体のアドレスが有効でも内部 wait-list の NULL リンクを参照しうる。静的報告だけでは戻りアドレスから故障したカーネル内フィールドを確定できなかったが、その後の実行時／ブート対照試験で開始順序の結論が補強された。NULL のミューテックスポインタ、ファームウェア探索失敗、QSM を有効にすればよいという話へ置き換えない。

**2026-11-04 の PROVEN な実験：** SSDD が既に開始した通常ブートの後、サインイン後に ADSP を手動有効化すると Status=OK、問題コードなしで Peripheral Image Loader（PIL）経由のファームウェア開始まで通る。一方ブート中の開始では**バイト同一の呼び出し位置で 0x0A** を再現した。判別条件は開始**順序**であり、SSDD の ConfigFlags=0 だけでは不十分。運用上は ADSP をブート無効にし、必要なら SSDD 準備後に実行時有効化する。

パックには `qcadsp7325.mbn` があり、Audio 拡張が自身の DriverStore へ導入して `ADSP\ImagePath` を設定する。本当にイメージがなければ検査付きのローダー失敗経路となり、この未初期化 QMI ミューテックスとは別。Wi-Fi 用 WPSS が動いても ADSP 全経路の準備完了は示せない。ADSP は audio／sensor の保護ドメインと追加の service-registry／QMI 活動を持ち、調べた WPSS 構成の保護ドメインは0。元のクラッシュの上位呼び出し元全体は復元できていないので、その差は根拠のある説明であって完全な復元スタックではない。

**2026-11-07 の PROVEN：同じ競合は WPSS でも起き、ACPI の依存関係で解消する。** RPEN／GLNK／SSDD の鎖が揃った新規インストールで、ブートがときどき 0x0A（Arg1=0、Arg2=2）になり、**同じ qcsubsys の呼び出し位置 0x4B214** で image+0x76568 を待っていた。専用ダンプ（§4）では、WDF ワークアイテムから WPSS（QCOM0AE2）の `INITIALIZE_QMI_SERVICES` 状態ハンドラを通るスタックだった。DSDT の WPSS には SSDD への `_DEP` が無く、SSDD がミューテックスを登録・初期化する前に WPSS が QMI 初期化へ進みえた。`Device (WPSS)` に `Name (_DEP, Package (One) { \_SB.SSDD })` を加えると、繰り返しブートでクラッシュが消え、Wi-Fi・タッチ・Bluetooth も動いた。RPEN ドライバ（`qcrpen`、QCOM06E1）が無ければこのクラッシュは出ないが、GLNK（`_DEP` は IPCC と RPEN）が列挙されず、SSDD も現れず、Wi-Fi アダプタは出ない。GLNK の `_DEP` から RPEN を外すと SSDD は開始したが、アダプタは出なかった（代替策としては **EXCLUDED**）。

**PROVEN・解決済み（2026-12-27、DSDT `v35`）：** `Silicium-ACPI` `main`（`v35`）で `Device (ADSP)` に `Name (_DEP, Package (0x08) { \_SB.PEP0, \_SB.PILC, \_SB.GLNK, \_SB.IPC0, \_SB.RPEN, \_SB.SSDD, \_SB.TFTP, \_SB.PDSR })`（未導入の `ARPC` は除外）を追加したことで、ADSP のブート時 `0x0A` クラッシュは解消した。さらに他社署名のドナー `qcadsp7325.mbn` ではなく Nothing Phone (1) 純正 `modem.img` の `adsp.mdt`＋`adsp.b00..b36` を再結合した `spacewar_adsp.mbn` と `battmgr.jsn`（`msm/adsp/charger_pd`、PDSR 登録）を配置し、`ADSP\Interfaces` から未導入の `FASTRPC` 待ちを外して `{PIL_TZ, GLINK}` のみにしたところ、コールドブートから ADSP が正常起動し、`Win32_Battery`／`BatteryStatus`／タスクバーのバッテリー残量％・充電アイコン（`5944465_NOTHING_UPI_4500MAH_AVERAGED_MASTERSLAVE_JUL5TH2022`）が自動表示されることを実機確認した。旧 DSDT（`v34b` 以前）を使う場合は引き続き ADSP をブート無効（`ConfigFlags=1`）に保つこと。[サブシステム詳細](subsystems.ja.md)を参照。

## 4. ダンプと証拠の保存

watchdog や強いフリーズでは通常の bugcheck dump なしで Android に戻ることがあり、その後のダンプ書き出し用ブートも凍結しうる。v3.8 採取セッションと後の書き出し試行では新しいダンプが残らず、以前の ADSP 0x0A ダンプが残った。クラッシュコードを結びつける前に、必ず時刻と実セッションを照合する。

**起動初期のクラッシュと専用ダンプファイル（2026-11-07、PROVEN）。** ページファイルが使えるようになる前の起動初期の bugcheck は、既定の設定ではダンプが残らず、カーネルデバッガも間に合わないことがある。オフラインの SYSTEM ハイブに専用ダンプファイルを設定すると、そうしたクラッシュを捕獲できた：

```text
HKLM\SYSTEM\ControlSet001\Control\CrashControl
  DedicatedDumpFile    (REG_SZ)    = C:\DedicatedDump.sys
  DumpFileSize         (REG_DWORD) = 1024          ; MB
  CrashDumpEnabled     (REG_DWORD) = 2             ; カーネルダンプ
  AlwaysKeepMemoryDump (REG_DWORD) = 1
```

クラッシュ後、ガジェットモードからファイルをオフラインで読む。先頭は `PAGEDU64` で、そのままデバッガで開ける。所有者が SYSTEM なので、SYSTEM 権限のタスクでコピーする。

次の採取で上書きする前に、残ったプローブ結果とログを保存する。DscProbe は段階的に flush するが、in-progress は途中の結果で、完成ファイルも前回ブートのものかもしれない。最後の操作が enable／採取／disable／reboot のどれか、ConfigFlags の後片付けが済んだか、表示が黒／ノイズ／画像のどれかを記録する。共有前に所有者識別情報を取り除き、生ダンプとログはリポジトリに入れない。

## 5. その他の復旧上の境界

- 通常ブートは KD オフ。設定済みデバッグトランスポートがホスト不在で待つ問題は 0x101 とは別。
- DriverStore 保護ファイルをライブ上書きしない。デバイス無効化でも安全にはならず、整合する再署名ファイルと検証済みパッケージでオフライン／ガジェット保守する。
- ブート中のタッチ用生電源投票を追加しない。過去に現役の電源管理と競合し SOC_CRITICAL_DEVICE_REMOVED になった。確立した mux 自動復元を使う。
- Android の `/dev/mem` から表示 MMIO を総当たりしない。サイレントリセット2回で中止済み。アドレスがマップ済みでも給電・クロック有効とは限らない。
- GPU の無効化／再有効化がパネル全電源断を行うとは未証明。コントローラ／FIFO reset、PHY 準備、パネル init／PPS、物理 reset／電源は別範囲で、skip flag と callback にも依存する。

## 6. サインイン直後の一時的な UI 引っかかり（Epinephrine / `epiumd_vk` — `v20.0.2.195` / `v20.0.2.196` で解消）

- **原因と修正（2026-12-27、`v20.0.2.195`–`v20.0.2.196`）**：KMD の単一 GPU オーナースレッドが W-2b（TLB フラッシュ）ごとに `ZwFlushKey` を 5 回呼んで SYSTEM ハイブを同期フラッシュしていた点と、`epiumd_vk.dll` の `VkPipelineCache` 未永続化が主因だった。ジョブごとのレジストリ書き込み廃止・exe 別 `VkPipelineCache` 永続化・`v20.0.2.196` の GX レディネス／ISR フォルト処理強化により、`SlowSubmit` **0 件**を達成した。
- **安全な更新規則**：DWM 稼働中に現役の `Epinephrine` へライブで `devcon update` すると **`BugCheck 0x10E`（`VIDEO_MEMORY_MANAGEMENT_INTERNAL`）** になりうる。新パッケージを DriverStore へ配置し、サービス／クラス参照切替（またはオフライン置換）後に再起動して適用すること。

## 7. 低バッテリー時の休止状態クラッシュ（`BugCheck 0x124`）とタッチキーボード非表示

- **休止状態（S4）`BugCheck 0x124`（2026-12-28 実測解明）**：休止状態が有効なままバッテリーが極低（約 2%）になると Windows が S4（`SleepInProgress=5`）へ移行し、`ntoskrnl` が TrustZone 保護メモリを走査して ARM64 外部アボート（`ESR=0x96000010`）を起こす。**対策**：休止状態を無効化（`powercfg /h off`、`HibernateEnabled=0`）し、バッテリ切れ動作を AC/DC とも **シャットダウン** にする（`spacewar-apply.ps1` で自動設定）。
- **ソフトウェアタッチキーボードが自動で出ない問題**：Windows 標準の `ButtonConverter` が `COL01`（仮想 Windows キー用 HID キーボード）・`COL02`（音量）・`COL03`（電源）の 3 つを列挙するため、`COL01` が物理キーボードと誤認されてタッチキーボードが抑制されることがある。**`HID\CONVERTEDDEVICE&COL01` のみ** 無効化（`ConfigFlags=1`、`spacewar-apply.ps1 -DisableVirtualButtonKeyboard`）すると、音量（`COL02`）と電源（`COL03`）を保ったまま自動表示が復活する。

## 8. カメラ（`spacewar-camera`）：撮影した写真が緑色になる（`OPEN`・調査中）

- **現象（2026-12-29 報告）**：カメラ（`EpiCamAvs` / Windows カメラ）で撮影した写真が緑色になる事象が報告されている。
- **調査観点メモ**：静止画撮影（Photo Pin / 50 MP モード切替）時の Bayer パターン（RGGB / BGGR / GRBG / GBRG）オフセット、UV（NV12 / YUY2）のゼロ埋め・符号・ストライド不整合、または静止画直前の AWB ゲイン／フレーム破棄（warmup）周りを確認する予定。

[導入ガイド](install.ja.md)に安全な基準構成を、[表示調査](display-investigation.ja.md)にデコーダ全復旧と FIFO 因果関係が未確定な理由を記す。
