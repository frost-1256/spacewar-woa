[English](STATUS.md) | 日本語


# 動作状況 — Windows 11 22H2 / spacewar

**2026-12-27 時点**の Nothing Phone (1) A063 / SM7325 と、[README](README.ja.md) に挙げた単体常駐 Das U-Boot マルチブート／Mu-Silicium（`main` ＋ `v36 RELEASE` サイレント BGRT UEFI）／Silicium-ACPI（`main`、`v36`）／Akatsuki（`Epinephrine Adreno 642L v20.0.2.194`）フォークの記録。「動作する」は現構成の実機で確認した機能を指し、スリープ復帰、長期安定性、認証、任意のドライバビルドとの互換性までは主張しない。

## 動作する基準構成

| 機能 | 証拠・必要な仕組み | 範囲と限界 |
|---|---|---|
| 単体マルチブート（Das U-Boot） | メインライン U-Boot を `boot_<slot>` に常駐（[docs/uboot-multiboot.ja.md](docs/uboot-multiboot.ja.md)）：2.5 秒で ESP `/EFI/spacewar/android-boot_<slot>.img` から **Android (LineageOS 24.0)** を自動起動、音量キーで 8 項目 Silica メニュー（**Windows 11 ARM64** / **Android Recovery** / **USB Serial** / 512 MiB USB ライブブート対応 **U-Boot Fastboot** / **ABL Fastboot**） | UFS ウォームアタッチ＋OS 別ハンドオフ（`Mu-Silicium` は `HCE=1`＋`DM_FLAG_LEAVE_PD_ON`、Android は `AGGRE1` QoS アボート回避のため `HCE=0` かつ `GCC_UFS_PHY_GDSC` ON 維持）、QTEE Keymaster `/data` FBE 用 `os_version=0x220001AA` ヘッダ一致、`slot_success` GPT Bit 54 コマンド。元 `boot_<slot>` バックアップで 2 秒復元可 |
| Windows 起動（8 コア安定） | `Mu-Silicium`（`200bed8` ＋ DSDT `v36`、`v36 RELEASE` サイレント起動＋Silicium ACPI BGRT ロゴ実機確認済み）を U-Boot メニューまたは `fastboot boot` で起動。**BugCheck 0x101 根治済み**・全 8 コア稼働 | PC なしでコールドブートから単体起動可能 |
| 表示・GPU（Akatsuki Epinephrine） | 100% OSS ドライバ [Akatsuki](https://github.com/frost-1256/akatsuki)（`v20.0.2.194`、`Epinephrine Adreno 642L`）が `ACPI\AKAT0001` へバインド：**OS 全体 60 / 90 / 120 Hz 動的リフレッシュレート・フル GPU DWM**（`EpiDsiBoost=2` 687 Mbps/lane DSI リンク・実測フレーム転送 `7.59 ms`・120 Hz スリープ復帰確認済み、`VkApps=*`、Edge/UWP/Terminal、ティアリング 0、`0x119`/`0x133` 根治）、**GMU DVFS（315↔550 MHz）**、**W-5 GPU IRQ 起床**（99.3% が 12 ms 未満）、**3 スロット非同期 UMD**、**`W-7a` ライブ温間 GPU 再起動・TDR 復帰**、**診断オフスクリーン化**（~1.72 秒・チラつき 0）、**OS 標準輝度調整**、**`W-7b-1` 真の 0 nit OLED 消灯・電源ボタンスリープ即復帰**（RM692E5 DCS `0x28`/`0x10` ↔ `0x11`/`0x51`/`0x29`、3/3 回実機検証）、**2 GB GPU アパーチャ**（単一 512 MB BO・同時 1152 MB ライブ GPU テスト全点ビット一致 PASS、`WddmApertureMb=2048`）、**D3D11 FL 11_0 フル準拠（`epid3dtest` 38/38 FULL PASS、`stream_output` 含む）** | Phase 4〜5 残件：`VkPipelineCache` 永続化（[既知の問題 §6](docs/known-issues.ja.md)）、`W-7b-2`（PoFx F1 / MDSS GDSC 完全遮断＋フル再初期化）、Sparse VMA＋FL 11_1、Vulkan WSI/ICD＋`vkd3d-proton`、ネイティブ D3D12 UMD。2 ストライク降格＋WARP 退避で安全保護 |
| タッチ | **PROVEN（2026-12-27）**：`spacewar-ft3680`（`v24.0.0.4`）を **6 MHz QUP1 SE5 ハードウェア SPB SPI（`qcspi7325` `\_SB.SP14` / `IOCTL_SPB_FULL_DUPLEX`）＋ ハードウェア `GpioInt` 割り込み（GPIO81 / `PASSIVE_LEVEL`）** ＋ 50 ms リリース監視 ＋ **`GUID_CONSOLE_DISPLAY_STATE` / D3・D0 スリープ連動**（画面消灯時 `0xA5=0x03`・復帰 **~225 ms**）へ移行。DSDT `v36` で旧 `TSCP` / ビットバンギング GPIO も削除済み | ビットバンギングは自動フォールバックのみ残存 |
| 内蔵ステレオスピーカー＆マイク | **PROVEN（2026-12-27）**：リバースエンジニアリングに基づく独自 OSS の **PortCls WaveRT** ドライバ（`spacewar-audio` / `EpiAudio.sys`、`ROOT\EPIAUDIO`）が稼働：GLINK（`\Device\GLINK` / `apr_audio_svc`）→ Q6APR（`Q6Core`/`Q6AFE`/`Q6ASM` SMMU CB22 bypass 上の `PA \| 1<<32` / `Q6ADM`）→ デュアル **TFA9873** ステレオスピーカー（`PRIMARY_MI2S_RX` `SD1` GPIO99、48 kHz S32_LE、TLMM GPIO8/9 オープンドレイン I2C＋GPIO101 リセット、純整数 3 段動的スピーカー保護 DSP 5.6 μs/period）に加え、**WCD9385 内蔵マイク（`AMIC5`）およびスピーカー＋マイク同時フルデュプレックス**を `v1.1.0.0` で実機確認（フォールト 0・オーバーラン／アンダーラン 0・DSDT 無変更） | `v1.1.0.1`（`0x8007001F` 対策のモノラル `PlanFrames` 厳密ページ整合、`AMIC5` 既定化、`AMIC3`＋`micscan` 診断）はビルド・ホストテスト完了（実機確認待ち）。`AMIC1` 無音は `OPEN`、USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は `PLANNED`。非互換 GPR の `qcadcm7325` は不使用 |
| Wi-Fi | `sarv2-allow` パッチ＋`fwVersion=00816`＋DSDT v32+（WPSS `_DEP`=SSDD）＋PILC/WPSS/QcTrEE 構成（`tools/spacewar-kit/` で再現可能） | Nothing 純正ファームウェアを使用。原本ハッシュが一致するドライバ専用 |
| Bluetooth | DSDT v21 の Serial Bus RevisionID 2→1 修正で開始・検出・ペアリング・ヘッドセット音声を確認 | 内蔵スピーカー／マイクの対応を意味しない |
| USB ガジェット | Windows／ESP を PC に公開しオフライン保守できる | USB ホストや USB Power Delivery とは別機能 |
| 充電・バッテリー残量 | **PROVEN（2026-12-27）**：DSDT `v35`（`ADSP._DEP` に `PEP0/PILC/GLNK/IPC0/RPEN/SSDD/TFTP/PDSR`）＋純正 `modem.img` から再結合した `spacewar_adsp.mbn`・`battmgr.jsn`（`charger_pd`）＋`ADSP\Interfaces` `{PIL_TZ, GLINK}` により、コールドブートから `Win32_Battery`（`5944465_NOTHING_UPI_4500MAH_AVERAGED_MASTERSLAVE_JUL5TH2022`）・残量 %・電圧・充電電力・タスクバー充電アイコンが自動表示 | Nothing 純正 ADSP ファーム＋Qualcomm PMIC Glink / Battery Miniclass を使用。長期目標として Akatsuki 流の完全 OSS 化は維持 |
| 物理ボタン | 基準構成で動作 | 全アプリの全キー割り当てを保証するものではない |
| UFS ストレージ | 内蔵ストレージに Windows を導入して起動 | 再パーティションは端末データを変更する |

再スキャン時のタッチ障害を「電源レールの崩壊」や「謎のピン毒化」とした旧説明は完全に解明された：GPIO52–55 を `mux=1`（`qup15`）へ戻していたのは `qcspi7325`（`\_SB.SP14`）自身であり、`spacewar-ft3680` を正規のハードウェア SPB＋`GpioInt` へ移行したことでビットバンギングと競合の双方が解消した。Wi-Fi とタッチは問題なく共存する。[サブシステム詳細](docs/subsystems.ja.md)を参照。

## 作業中

| 項目 | 確定していること | 未解決点・運用方針 |
|---|---|---|
| 表示／GPU（Akatsuki Phase 4〜5） | Phase 1〜3 ＋ Phase 4-1・`W-7a`・`W-7b-1`・2 GB アパーチャ・FL 11_0・60/90/120 Hz（`v20.0.2.194`）完了：OS 全体 60/90/120 Hz DWM（`687 Mbps/lane` DSI ブースト）、DVFS 315↔550 MHz、W-5 GPU IRQ 起床、3 スロット非同期 UMD、`W-7a` ライブ温間再起動・TDR、診断オフスクリーン化、`W-7b-1` 0 nit OLED 消灯/復帰、2 GB GPU アパーチャ、`epid3dtest` 38/38 FULL PASS | Phase 4〜5 残件：`VkPipelineCache` 永続化、`W-7b-2`（PEP0/PoFx F1 MDSS GDSC 完全遮断＋フル再初期化）、Sparse VMA＋FL 11_1、Vulkan WSI/ICD 常設＋`vkd3d-proton`、Phase 5 ネイティブ D3D12 UMD。旧 `qcdxkm7325` 記録は `display-investigation.ja.md` に保管 |
| オーディオ（`spacewar-audio` Stage A-4） | ステレオスピーカー（`TFA9873`）＋ WCD9385 内蔵マイク（`AMIC5`）＋同時フルデュプレックス実機確認済み（`v1.1.0.0`）。`v1.1.0.1` のモノラル `PlanFrames` 修正＋`AMIC3`/`micscan` はビルド＆ホストテスト完了（9/9 スイート・113/113 ミューテーション） | `v1.1.0.1` と `micscan` の実機確認待ち。`AMIC1` 無音は `OPEN`、USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は `PLANNED` |
| プラットフォーム安定性（0x101） | **PROVEN・根治済み（2026-12-25）**：UEFI `ErrataPatchesLib/ShellCode.h` の `w21` 破壊による `DAIF.I` リークを `x11/x12/w13` へ修正し、4 コア・8 コア実機とも 0x101 消滅 | `Mu-Silicium` `main`（`200bed8` 取り込み済み）を使用すること。旧 UEFI では再発する |

[表示調査の全文](docs/display-investigation.ja.md)には実レジスタ比較、除外済み仮説、最新の FIFO 観測、段階的な打ち手をまとめている。[既知の問題](docs/known-issues.ja.md)では別々のクラッシュ2系統と復旧を説明する。

## 動作しない機能・長期 OSS 独自実装目標

| 機能 | 現状・長期方針 |
|---|---|
| バッテリー残量（独自 OSS 化） | **純正 ADSP ＋ Qualcomm 鎖で実機動作済み（2026-12-27）**。長期目標（`PLANNED`）：Akatsuki 流の完全 OSS PMIC Glink / 残量ドライバ構築 |
| マルチマイク調整／USB-C ヘッドセット | **内蔵ステレオスピーカー＋WCD9385 内蔵マイク（`AMIC5`）フルデュプレックスは `spacewar-audio` で実機動作済み（2026-12-27）**。`v1.1.0.1` モノラル／`micscan` 実機検証待ち、`AMIC1` 無音は `OPEN`、USB-C アナログヘッドセット（`FSA4480`＋WCD938x RX）は `PLANNED` |
| 携帯モデム・VoLTE | 利用不可。長期目標（`PLANNED`）：GLINK / QRTR / QMI / IPA / MBIM から IMS / **VoLTE** まで網羅する Akatsuki 流の完全 OSS 独自モデムスタック構築 |
| GNSS | 利用不可。長期目標（`PLANNED`）：独自 OSS スタック化 |
| NFC | 利用不可。長期目標（`PLANNED`）：独自 OSS スタック化 |
| カメラ | 利用不可。長期目標（`PLANNED`）：独自 OSS CamX / CCI / CSID / IFE スタック化 |
| センサー | 利用不可（ADSP sensor domain 設定だけでは不十分）。長期目標（`PLANNED`）：独自 OSS SLPI/SSC センサースタック化 |
| USB ホスト／PD ネゴシエーション | URS0 未列挙（UCSI `_DEP` が最有力仮説）。長期目標（`PLANNED`）：独自 OSS UCSI / PMIC Glink PD 対応 |
| 指紋認証 | **対象外（技術的に不可）** — 光学センサー＋TrustZone / TEE 生体認証境界のため Windows 側での再現は不可 |

USB の依存関係説は仮説であり、ファームウェアやハードウェアの欠陥として確定したものではない。証拠のない修正を確定手順にしない。

## 運用上の基準

意図してデバッガを接続するとき以外はカーネルデバッグをオフにする。旧公式 GPU（`VEN_QCOM&DEV_0A36`）はブート時無効（`ConfigFlags=1`）を維持する。DSDT `v35`（`ADSP._DEP` 追加済み）では ADSP（`QCOM0A1B`）はバッテリー自動表示のためブート時有効（`ConfigFlags=0`）で安全に起動する（旧 DSDT `v34b` 以前では引き続き `ConfigFlags=1` を維持すること）。現行の表示・GPU は別ノード `ACPI\AKAT0001` 上の Akatsuki / Epinephrine（`EpiWddmMode=3`、2 ストライク自動降格＋WARP 自動退避付き）で運用する。歴史的再現のため旧公式 GPU を有効化した場合は、終了後に無効化して再起動前に `ConfigFlags=1` を確認すること。
