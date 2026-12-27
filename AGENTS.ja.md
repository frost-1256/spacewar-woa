[English](AGENTS.md) | 日本語

# AGENTS.md — spacewar-woa の歩き方

このリポジトリを読む・変更するAIエージェント（と、それを使う人間）のため
の案内。2か月分の実機調査を再導出したり、ましてや蒸し返したりしないため
の最短ルート。

## このリポジトリは何か

**Nothing Phone (1)**（A063、コードネーム spacewar、SM7325）で
**Windows 11 ARM64 (22H2)** を動かすための、ドキュメント、機械可読な
バイナリ**パッチ仕様**、ハッシュ検証付きパッチ適用スクリプト、読み取り
専用カーネルプローブのソース、電話側の小物スクリプト集。

**ドライバのバイナリ（元もパッチ済みも）、ファームウェア、証明書や鍵、
Windows イメージは含まない。** ほかの層は関連リポジトリ側にある：
`frost-1256/Mu-Silicium`（UEFI ファームウェアのフォーク）、
`frost-1256/Silicium-ACPI`（ACPI テーブル／DSDT）、
`frost-1256/spacewar-ft3680`（タッチドライバのソース）、
`spacewar-audio`（リバースエンジニアリングに基づく独自 OSS の PortCls WaveRT オーディオドライバ **TFA9873 Audio**）、
`frost-1256/akatsuki`（100% OSS の WDDM 2.2 表示・Adreno 642L GPU ドライバ **Epinephrine** ＋ `epiumd_vk` ＋ Turnip）。

## 現状（2026-12-27 時点のスナップショット）

- **動作する土台（8 コア全開）：** 常駐 Das U-Boot マルチブート
  （Android LineageOS 24.0 ＋ Windows 11 ARM64 双方 2026-12-27 実機確認：
  `AGGRE1` `GCC_UFS_PHY_GDSC` 修正・QTEE Keymaster `os_version=0x220001AA`
  一致・`slot_success` GPT Bit 54 コマンド）または `fastboot boot` による
  UEFI 起動（`frost-1256/Mu-Silicium` `main` ＋実機確認済み `v36 RELEASE`
  サイレント BGRT UEFI、`200bed8` ＋ DSDT `v36` 同梱）、**Akatsuki /
  Epinephrine による表示＆Adreno 642L GPU**（`v20.0.2.194`、`ACPI\AKAT0001`
  上で 60/90/120 Hz フル GPU DWM・`EpiDsiBoost=2` 687 Mbps/lane DSI・
  120 Hz スリープ復帰・GMU DVFS・W-5 GPU IRQ・`W-7a` 温間再起動/TDR・
  `W-7b-1` 0 nit OLED 消灯復帰・2 GB アパーチャ・`epid3dtest` 38/38 FULL
  PASS）、**タッチ**（`spacewar-ft3680 v24.0.0.4`、6 MHz ハードウェア SPB
  SPI ＋ `GpioInt` IRQ ＋ 画面連動スリープ復帰）、**内蔵ステレオスピーカー＋
  WCD9385 内蔵マイク（`AMIC5`）同時フルデュプレックス**（`spacewar-audio`
  / `EpiAudio.sys`、リバースエンジニアリングに基づく独自 OSS PortCls
  WaveRT、GLINK → Q6APR → デュアル TFA9873＋WCD9385 SoundWire TX、`v1.1.0.0`
  フルデュプレックス実機確認済み、`v1.1.0.1` モノラル `PlanFrames`/`micscan`
  ビルド済み・実機確認待ち）、**バッテリー残量＆充電表示**（DSDT `v35+`
  `ADSP._DEP` ＋ 純正 `spacewar_adsp.mbn` ＋ `battmgr.jsn`）、通常速度の
  Wi-Fi（`tools/spacewar-kit/` で自動化）、Bluetooth（検出・ペアリング・
  音声）、USB ガジェットモード、物理ボタン、UFS ストレージ。
- **BugCheck 0x101 は根治済み（PROVEN、2026-12-25）：** UEFI の
  `QcomPkg/Library/ErrataPatchesLib/ShellCode.h` が GICv3 IRM ブロード
  キャスト経路で callee-saved の `w21` を破壊（`DAIF.I` リーク）していた。
  `200bed8`（`x11/x12/w13` 退避修正）で根治済み、`numproc=4` は不要。
- **旧公式 GPU（`VEN_QCOM&DEV_0A36` / `qcdxkm7325`）：** ブート時無効
  （`ConfigFlags=1`）を維持し、運用上は `ACPI\AKAT0001` の Akatsuki /
  Epinephrine に置き換え済み。`docs/display-investigation.ja.md` の DSC
  ノイズ記録は歴史的証拠として保管しており、旧公式 `qcdxkm7325` が動作する
  と書いてはならない。
- **ADSP（`QCOM0A1B`）：** DSDT `v35+` の `ADSP._DEP` によりブート時 `0x0A`
  クラッシュは**根治済み（PROVEN）**。コールドブートから安全に起動
  （`ConfigFlags=0`）し、`Win32_Battery` と独自 OSS `spacewar-audio`
  （`apr_audio_svc` Q6APR）の両方を支えている。なお非互換の公式 GPR
  `qcadcm7325` は未ロード、WHEA `0x124` 要因の `qci2c7325` は `Start=4` を
  維持する。内蔵マイク、USB-C アナログヘッドセット、モデム、カメラ、
  センサー、GNSS、NFC、指紋認証、USB ホスト／PD は未動作。

## 証拠の規律

調査文では **実証済み（PROVEN）／除外済み（EXCLUDED）／推論
（INFERENCE）／未確定（OPEN）／計画（PLANNED）** の5ラベルを使う。
そのまま維持すること。

- 主張を証拠以上に格上げしない（出典で仮説のものはここでも仮説のまま。
  例：後述の FIFO underflow 群、URS0 の `_DEP` 説）。
- ドライバが「開始」すること、モード設定が成功すること、レジスタが一致
  すること、ノイズの写真は、それぞれ別種の証拠。混ぜない。
- 読み取り専用のスナップショットはワイヤのトレースではない。あとから
  読んで 0 だったことは、エラーが起きなかった証拠にはならない
  （ドライバは読み取りでステータスを消す）。
- 新しい結果が古い結果を置き換えるときは、その旨を明記する。日付や
  ドライバビルドの違う証拠を黙って混ぜない。測定には必ずビルド
  （`capw`／`dsc1`／`dsc2`）と日付を添える。

## 閉じた線 — 再調査・再提案をしない

表示ノイズの原因としての**レジスタ設定は、監査を最後まで終えて閉じて
いる**。決着済みの項目（証拠は `docs/display-investigation.ja.md`）：

- PPS／エンコーダのパラメータ不一致（128バイトの PPS、全54フィールドが
  ホスト＝パネル＝Linux で一致。32レジスタのエンコーダ評価も一致）。
- CTRL2=0（`dsc2` で修正済み。絵は不変。実機読み戻し 540）。
- パケタイザ定数（ベンダーの式が Windows の値を再現する）。
- アクティブな DSC レジスタ書き込みの欠落（ベンダーの31件全部に
  Windows 側の対応あり）。
- CMN_MAIN_CNF が 0 と読めること（書き手は実在。動作するメインライン
  でも 0 と読める）。
- DF_CTRL／initial_lines（Windows の 0x095C0004 はベンダー式の出力。
  メインラインの 0x095C0003 は導出方法の違い。パネルは両方受け付ける）。
- トポロジ／マージの不一致（動作するメインラインは 1:1:1:1 で
  Windows と同形）。
- INTF CONFIG2 と STREAM0_TOTAL の組（整合タプルを実機で書いて読み
  戻しても絵は不変。CONFIG2 はセッションごとに勝手に変わりもする）。
- HS タイマの差（両スタックとも固定のタイムアウト定数）。
- スライス毎パケット数を1にする案（v25：模様は変わったが直らず、
  安定性は悪化）— 再実行しない。
- 圧縮モードパケット DT=0x07 の PCFG 挿入（両順序とも v26/v27 で否定
  済み）。ドライバフックで最終形を再現する版は**別の未実施実験**なので
  混同しない。
- 「Windows は DSI エラーを一切読まない」（静的監査で否定済み）。

## 開いている問題（新しい作業が役に立つ場所）

1. **Akatsuki / Epinephrine Phase 4〜5**（正本は `frost-1256/akatsuki` の
   `docs/ROADMAP.md`）：ディスク永続化 `VkPipelineCache`（サインイン直後の
   `SlowPipeline`/`SlowSubmit`、`docs/known-issues.ja.md` §6）、`W-7b-2`
   PEP0/PoFx F1 MDSS GDSC 電源遮断、Sparse VMA＋FL 11_1、Vulkan WSI/ICD
   常設＋`vkd3d-proton`、ネイティブ D3D12 UMD。
2. **独自 OSS 音声＆周辺機器**（`docs/oss-roadmap.ja.md`）：`spacewar-audio`
   `v1.1.0.1`（モノラル `PlanFrames` 修正＋`AMIC1`/`AMIC3`/`AMIC5` 比較
   `micscan`）の実機検証、`AMIC1` 無音調査、USB-C アナログヘッドセット、
   以降の SoC バス・IPC/PIL・OSS バッテリー/UCSI・センサー・カメラ・モデム＋
   VoLTE。
3. **USB ホスト／PD** — URS0 が列挙されない。UCSI への `_DEP` 依存は仮説。
4. **旧公式 `qcdxkm7325` の DSC フレーミング／DSI FIFO underflow** —
   運用上は Akatsuki / Epinephrine により代替済み。歴史記録として
   `docs/display-investigation.ja.md` に保管。

## 不変条件 — 絶対に壊さない

- `patches/patches.json` と、パッチ表のオフセット／バイト列／SHA-256 の
  値はすべて、**実バイナリ同士の差分から機械生成し、最後まで検証済み**
  （`dsc2` は署名領域以外バイト一致を再現）。散文の出典から手で写したり
  「直したり」再生成したりしない。本当に変える場合は実バイナリを再び
  差分し、`apply_patches.py` で再検証すること。
- アドレスは3種類（**ファイルオフセット**＝パッチ表、**RVA**＝逆アセンブル
  参照で pristine グラフィックスイメージ基準、**物理 MMIO アドレス**＝
  レジスタ採取）を区別し、決して混ぜない。
- バイナリ、証明書、鍵、デバイスイメージ、ログ、生成済みプローブ出力を
  コミットしない。`.gitignore` の保護は維持する。
- 個人情報・インフラ情報（アドレス、ホスト名、アカウント、リモート
  アクセスの構成）を書かない。この文書群は端末とソフトウェアだけを
  扱う。
- 英語版と日本語版は常に対訳で揃える。先頭の言語切り替え行を維持し、
  事実が変わったらスナップショット日付も更新する。一般的な略語
  （PC、UEFI、USB、初出で展開した後の DSC など）は日本語文でもそのまま。

## 実機テスト時の安全ルール（実機で試す場合）

- **GPU を有効化したら毎回**、無効化して、**再起動前に `ConfigFlags=1`
  を確認する**。`pnputil /enable-device` は `ConfigFlags=0` を永続的に
  残しうる。セッションが先に落ちると次のブートで GPU が起きて凍結
  しうる。
- 有効化セッションは短く（ノイズ状態は端末が発熱する）。
- 有効化は静穏な窓（サインイン画面、サインイン前）でのみ。サインイン
  済みのアクティブセッション中には行わない。
- DriverStore のファイル差し替えは、ガジェットで公開したボリューム
  経由のオフラインでのみ。稼働中セッションから実ファイルを上書き
  しない。
- カーネルデバッグは既定オフ（`bcdedit /debug off`）。オンでホストが
  居ないとブートがデバッグトランスポート待ちで止まる。
- 凍結型の落下では**ダンプが一切残らない**ことがある。新しいダンプが
  無いことは落下が無かったことの証拠にならない。古いダンプの帰属は
  時刻で確認する。
- バッテリー／PMIC GLink デバイスを `pnputil /disable-device` で
  蹴らない（実行時停止を受け付けない）。クロックされていないブロック
  への実レジスタ書き込みもしない。

## ドキュメント地図

| ファイル | 担当 |
|---|---|
| `README.ja.md` | 概要、リポジトリの境界、関連プロジェクト |
| `STATUS.ja.md` | サブシステム一覧と機構・真因 |
| `docs/install.ja.md` | 再現手順、署名、パッチ適用順、トラブルシューティング |
| `docs/display-investigation.ja.md` | 表示／DSC の証拠記録（本丸） |
| `docs/known-issues.ja.md` | 0x101 凍結、ConfigFlags の罠、ADSP クラッシュ、ダンプの注意 |
| `docs/subsystems.ja.md` | タッチ／Wi-Fi／Bluetooth／ADSP／USB の個別ノート |
| `patches/` | パッチ仕様と適用スクリプト（数値が正） |
| `tools/` | DscProbe ソース、電話側補助スクリプト |

事実が見当たらないときは、まず `docs/display-investigation.ja.md` の
§10（出典）を確認すること。本当に記録に無いなら、一般知識で穴埋めせず
未確定（OPEN）と明記する。
