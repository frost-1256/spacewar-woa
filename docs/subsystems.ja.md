[English](subsystems.md) | 日本語


# サブシステムの技術メモ

**2026-12-27 時点**の spacewar A063 / SM7325、Windows 11 ARM64 22H2、関連フォークを対象とする。一覧は[動作状況](../STATUS.ja.md)、復旧は[既知の問題](known-issues.ja.md)を参照。上流プロバイダが動いても下流機能がすべて動くとは限らない。

## 1. タッチ：FT3680（ハードウェア SPB SPI ＋ GpioInt 割り込み）

動作するドライバは [spacewar-ft3680](https://github.com/frost-1256/spacewar-ft3680)（`v24.0.0.4`）。

**PROVEN（2026-12-27）：** `spacewar-ft3680` は GPIO ビットバンギングと 10 ms ポーリングから脱却し、**6 MHz QUP1 SE5 ハードウェア SPB SPI（`qcspi7325` `\_SB.SP14` / `IOCTL_SPB_FULL_DUPLEX`）** と **ハードウェア `GpioInt` 割り込み（GPIO81 / `PASSIVE_LEVEL`）**、50 ms リリース監視、**`GUID_CONSOLE_DISPLAY_STATE`＋D3/D0 画面連動スリープ／復帰**（消灯時 `0xA5=0x03`・復帰 ~225 ms）へ移行済み。DSDT `v36` で旧 `TSCP` とビットバンギング用 GPIO も整理し、ビットバンギングは自動フォールバックのみ残存している。かつて PnP 再スキャン時の「謎のピン毒化」とみなしていた現象は、`qcspi7325` 自身が GPIO52–55 を正規に `mux=1`（`qup15`）へ切り替えていたものと判明した。

*（以下は 2026-11-05 時点の初期 bring-up 記録として保管：）* PnP 再スキャン後のタッチ不良は当初レール断とされたが、実測では GPIO52–55 が mux 0→1 になり、GPIO53–55 の output-enable が解除されていた。この再スキャン障害についてのレール崩壊説は撤回している。

統合済み v3 は**各通信の直前**、既存の **BusMutex** 内で該当 CTL を確認し、観測済みの mux／OE のずれだけを既知の正常値へ戻す。デバイスの無効化・再ロード、コントローラ reset、電源投票はせず、GPIO81/105、Resource State Coordinator（RSC）、System Power Management Interface（SPMI）も操作しない。電源ポリシー所有権は FALSE のまま。ピン割り当て修復のためにプラットフォーム電源管理と競合するのを避けた狭い設計になっている。

**PROVEN：** 再スキャン5回で復元10回すべて成功し、その後5分間は追加変更なし、タッチ復帰も目視確認した。修正はタッチの本線リポジトリへ統合済み。後の通常速度 Wi-Fi とタッチの共存も確認されている。一方、長期常用、スリープ復帰、他トリガー、書き換え元の同定は、この試験では確定しない。

### 入力・報告経路の基準

現基準の HID descriptor は Tip Pressure を含めず、小さい ID／Tip／InRange／X／Y 構成。以前の pressure 付き構成はシェルの反復障害と対応し、除去で安定した。報告は parser 側 ghost filter と単純な parse→report を維持する。重複抑制は長押し／右クリックを壊し、dedupe を切ったまま release debounce を組み合わせると触れたままになった。報告経路を変えるなら、移動だけでなくタップ、リリース、**長押し**を必ず検証する。

bring-up では GPIO81 を入力／pull-up にし、100 ms ポーリングと drain 読みを使った。過去の記録では割り込み Low を確認できていない。DSDT v21 で SPI 接続自体は正常に開くが、記録上の転送基準はまだ `UseBb=1`。リソースを開けたことをハードウェア SPI 転送への移行成功とは扱わない。

以前のブート中の生 RSC 再投票は現役の電源モデルと競合し、SOC_CRITICAL_DEVICE_REMOVED を起こした。再スキャンの mux 障害を直すために復活させない。過去の電源モデル上の疑問と、現在動いている mux 復元は別件。

## 2. Wi-Fi：独立した開始ゲート2つ

SM7325 ドナーパックの期待ファームウェア文字列は `00228`、Nothing は **00816** を返す。UTF-16LE の `qcwlan7325.inf` で `WlanFWVer` を `00816` にすると、`[fwVersion.reg]` が `fwVersion` として登録する。これはバージョン不一致を通すだけで、SAR 初期化は直らない。

Nothing 純正 `bdwlan.elf` は Specific Absorption Rate（SAR）**v2** を広告する。ドライバの `SarInit` v2 分岐が `0xC0000001` を返して WLAN 開始全体を中断していた。`sarv2-allow` はこの分岐を成功返却へ変える。1命令のバイト置換は既存の[パッチ表](../patches/README.ja.md)を正本とし、レジストリだけではこの分岐の失敗を回避できなかった。

**PROVEN：** バージョン変更と SAR パッチで通常速度の Wi-Fi とタッチ共存が成立した。端末固有の bring-up 回避策で、SAR／電力ポリシー全体や別ファームウェアとの組み合わせの認証ではない。適切な純正ボードファームウェアを保ち、ドナーのメタデータを理由に無作為に無線校正を差し替えない。

`GlobalDebugLogOutput=1` の大量ログはカーネルデバッグ転送を埋め、極端に遅くなることが観測された。意図したデバッグ以外は `0` とし、ログ由来の遅さを開始ゲートと混同しない。最近の基準ブートでは必要な TrEE チェーンが自動開始し、旧 `tree_start` 手動手順は不要。

## 3. Bluetooth：ACPI Serial Bus リビジョン

DSDT **v21** は FTSX3680 の SPI と BTH0 の UART の Serial Bus 記述子だけを **RevisionID 2→1** に変更し、I2C 10件は変えない。2026-10-31、Bluetooth UART Transport Driver が Code 10 を抜け、開始、検出、ペアリング、接続、ヘッドセット音声を確認した。

正本は [Silicium-ACPI フォーク](https://github.com/frost-1256/Silicium-ACPI)。逆コンパイラが RevisionID=1 でも V2 マクロ名を表示することがあり、テキストをそのまま再コンパイルすると修正が戻りうる。生成した記述子のバイトを確認し、UART／SPI リソース変更と WLAN のバイナリパッチは分けて考える。SPI 接続成功も、前述のタッチ転送経路の主張を変えない。

Bluetooth ヘッドセット音声に加え、内蔵ステレオスピーカーもリバースエンジニアリングに基づく独自 OSS ドライバ `spacewar-audio` により実機動作済み（下記 §5b 参照）。内蔵マイクと USB-C アナログヘッドセットは `PLANNED`。

## 4. ADSP：初期化の所有者とファームウェア経路

Audio DSP（ADSP）、Wireless Processor Subsystem（WPSS）などは `qcsubsys7325.sys` を共有するが、生成経路と設定が異なる。**Qualcomm Subsystem Dependency Device（SSDD）、QCOM0A20** が初回登録でグローバル QMI ミューテックス **image+0x76568** を初期化する。**Qualcomm Service Manager Device（QSM）、QCOM0A1E** は別の dispatch-table entry で、この初期化はしない。

クラッシュ位置 RVA **0x4B214** は埋め込みオブジェクトのアドレスで `KeWaitForSingleObject` を呼ぶ。対応する initializer は `KeInitializeMutex` を使い、有効なアドレスでも内部 wait-list が未初期化なら壊れる。反復したブート失敗とサインイン後の実行時成功で、判別条件は**開始順序**と分かった。共有 SYS のロード、QSM 有効化、SSDD の ConfigFlags=0 だけでは登録完了を示せない。

| パックの入力・経路 | ADSP | WPSS |
|---|---|---|
| 基本 hardware ID | ACPI\QCOM0A1B | ACPI\QCOM0AE2 |
| ファームウェア設定 | Audio 拡張 `ADSP\ImagePath=%13%\qcadsp7325.mbn` | main-image 動的取得、WLAN が `%13%\WPSS.MBN` を公開 |
| Binary resources | RADS.bin | RWPS.bin |
| 保護ドメイン | 2：`msm/adsp/audio_pd`、`msm/adsp/sensor_pd` | 調べた基準構成で0 |
| 必要なインターフェース | PIL_TZ, FASTRPC, GLINK | TFTP, PIL_TZ, GLINK |
| Volume-startup wait | WaitForVolStartupAppComplete=1 | WaitForVolStartupAppComplete=1 |

`%13%` は導入された**その拡張／パッケージ自身の DriverStore ディレクトリ**で、サブシステム SYS の隣の任意フォルダではない。Audio／PIL 拡張がボード ID に実際に一致する必要がある。hardware key の Resources／PDInfo、software key の ImagePath／interface list、service Parameters は別のスコープで、違う場所へコピーしてもパックの設定にはならない。

Windows パックは MBN を使い、`qcadsp7325.mbn` は存在する。PIL には open 失敗を検査する経路があり、loader status は `0xE0148204`。`.mdt`／`.bNN` 不足はこの QMI クラッシュの確立した説明ではない。ファイルの存在だけでは実導入、メモリ予約、セキュリティ受理、通信プロバイダまでは証明しないが、後の実行時開始成功は実際に通った開始経路を示す。

**2026-11-04 の PROVEN：** SSDD 開始済み → サインイン後に手動 ADSP 有効化 → Status=OK、問題コードなし、PIL のファームウェア開始成功。ブート時 ADSP → 同じ位置の0x0A。ADSP はブート無効を維持し、後で SSDD 準備後にだけ試す。全プロバイダの完全な順序や汎用のブート順修正は未実装。ADSP の保護ドメイン／service-registry 活動は WPSS より追加の QMI 経路を通る理由になるが、元クラッシュの全上位スタックは未取得。

## 5. バッテリー残量と早期 ADSP 起動（`PROVEN`、2026-12-27）

**PROVEN（2026-12-27）：** **DSDT `v35+`** で `ADSP._DEP` に `PEP0/PILC/GLNK/IPC0/RPEN/SSDD/TFTP/PDSR` を追加したことで、ブート時 `0x0A` QMI ミューテックス起動順競合が完全に解消した。Nothing 純正 `modem.img` から再結合した `spacewar_adsp.mbn` ＋ `battmgr.jsn`（`charger_pd`）および `ADSP\Interfaces` `{PIL_TZ, GLINK}` との組み合わせにより、コールドブートから `Win32_Battery`（`5944465_NOTHING_UPI_4500MAH_AVERAGED_MASTERSLAVE_JUL5TH2022`）・タスクバー残量 %・電圧・充電電力・充電アイコンが自動動作する。（旧 DSDT `v34b` 以前では 2026-11-05 記録どおり、後からの実行時 ADSP 開始では既存の PMIC GLink チェーンに再接続できない。）

## 5b. 内蔵ステレオスピーカー＆マイク：`spacewar-audio`（`PROVEN`、2026-12-27）

- **公式 Windows `qcadcm7325.sys` が動かない理由**：`qcadcm7325.sys` は `adsp_apps` を開いて **GPR / AudioReach** を喋る一方、Nothing 純正 ADSP（`ADSP.HT.5.5-00961-LAHAINA-1`）は **`apr_audio_svc`** 上の **APR** のみ実装している（`adsp_apps` 不在）。
- **リバースエンジニアリングに基づく独自 OSS 構成（`spacewar-audio` / `EpiAudio.sys`）**：
  - **GLINK → Q6APR（参照カウント共有ハブ）**：`qcglink7325.sys`（`\Device\GLINK`、`SMEM/lpass/apr_audio_svc`）に対する独自 WDM クライアント。`Q6Core`（`AVCS_CMD_GET_FWK_VERSION` `0x1292C`）、`Q6AFE`（`PRIMARY_MI2S_RX` `0x1000`、**`SD1` GPIO99** `channel_mode=2`、48 kHz `S32_LE` 2ch、BCLK 3.072 MHz。※`SD0` GPIO98 はスピーカー電流センス戻し。加えて WCD9385 マイク用 `TX_CDC_DMA_TX_3`）、`Q6ASM`（4 GiB 未満の連続 `MmWriteCombined` リングを APPS SMMU SID `0x1801` → CB22 Stage-1 bypass `SCTLR.M=0` 検査済みの上で **`PA | (1<<32)`** としてマップ）、`Q6ADM`（V5＋V8 フォールバック）を実装。
  - **デュアル TFA9873 スマートアンプ**：NXP/Goodix `TFA9873N1B0`（`rev 0x0B73`、`0x34` slot 0 左/上、`0x35` slot 1 右/下、GPIO101 active-HIGH リセット、プロプラ DSP ファーム不要）の独自 16-bit レジスタドライバ。WHEA `0x124` 要因の `qci2c7325` を避け、TLMM GPIO8/9 オープンドレイン I2C で DSDT 無変更のまま制御。
  - **WCD9385 内蔵マイク＆同時フルデュプレックス（`v1.1.0.0` 実機 `PROVEN`、2026-12-27）**：SoundWire TX（`0x03230000`・Reset GPIO83）＋ Bolero TX マクロの独自録音ドライバをスピーカーと同一 GLINK/APR ハブ上で同時稼働。実機で **`Speakers (Nothing Phone (1) Audio)`** と **`Microphone (Nothing Phone (1) Audio)`** の同時フルデュプレックスを確認（880 Hz 音響ループバックを `AMIC5` で鮮明収録、フォールト 0・オーバーラン／アンダーラン 0・バッファリーク 0）。
  - **Windows PortCls WaveRT**：`ROOT\EPIAUDIO`（および将来の `ACPI\AKAT0002`）にバインドし、48 kHz 16/32-bit 再生＆48 kHz 16-bit モノラル／ステレオ録音、Windows 音量・ミュート、停止／D3 スリープ時の自動電源オフ、純整数 3 段動的スピーカー保護 DSP（180 Hz HPF＋熱 RMS 自動ダッキング＋ステレオリンクピークリミッタ、SM7325 実機 5.6 μs / 10 ms period）を提供。
  - **進行中／`PLANNED`（Stage A-4）**：`v1.1.0.1`（`0x8007001F` を解消するモノラル `PlanFrames` 厳密ページ整合、`AMIC5` 既定化、`AMIC3`＋`epiaudioprobe micscan`）はビルド・ホストテスト完了（9/9 スイート・113/113 ミューテーション）で実機検証待ち。`AMIC1` 無音は `OPEN`、USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は `PLANNED`。

## 6. USB ガジェット、ホスト、Power Delivery

**動作するもの：** ガジェットモードで Windows／ESP を PC に公開でき、保護ドライバ、BCD、オフライン SYSTEM ハイブの保守・復旧に使う。電話の Windows を先に停止する。ストレージ公開は、稼働中にマウントしたファイルシステムの安全な共有とは別。

**動かないもの：** USB ホストと USB Power Delivery ネゴシエーション。URS0 が列挙されず、ドライバ導入に失敗した USB Type-C Connector System Software Interface（UCSI）デバイスへの ACPI `_DEP` が最有力説明。ただしこの依存関係説は**未確定**で、UCSI 導入だけでホスト／PD が直るとは示されていない。充電とガジェットストレージの成功も、この経路を検証しない。

## 7. その他の機能と範囲

UFS、ボタン、充電、バッテリー残量表示、内蔵ステレオスピーカー、WCD9385 内蔵マイク（`AMIC5`・フルデュプレックス）は実証済み。マルチマイク（`AMIC1`/`AMIC3`）調整、USB-C アナログヘッドセット、携帯モデム、Global Navigation Satellite System（GNSS）、NFC、カメラ、センサー、指紋は進行中または未動作（独自 OSS 置換計画は [oss-roadmap.ja.md](oss-roadmap.ja.md) を参照）。
