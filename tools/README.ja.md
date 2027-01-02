[English](README.md) | 日本語

# ツール

## spacewar-kit/（推奨：再インストール＆事前診断）

Windows 11 22H2 ＆ 26H2 の再インストール時に必要な起動・Wi-Fi・電源・UFS 保護・各種ドライバ設定を、一括でバックアップ・適用（USB ガジェット経由のオフラインまたは端末ローカル）・事前診断する外部依存なしの PowerShell ツールキットです。日常の端末側管理は **Spacewar Manager** と併用します（詳細は [spacewar-kit/README.ja.md](spacewar-kit/README.ja.md)）。

## pmos-live/（postmarketOS RAM ライブブート生成・Nix 対応）

U-Boot Fastboot（`fastboot boot`）から UFS 無変更で完全 RAM 起動する **postmarketOS `v26.12`（Phosh GUI）** イメージを生成する Nix flake（`flake.nix`）とビルドスクリプト（`build-pmos-live.sh`）です。[pmos-live/README.ja.md](pmos-live/README.ja.md) を参照してください。

## dscprobe/

**DscProbe** のソースです。稼働中セッションでグラフィックスドライバの表示／DSC 状態を調べる読み取り専用カーネルプローブです。[dscprobe/README.ja.md](dscprobe/README.ja.md) を参照してください。

## phone/

電話側（`C:\`）に置いて管理者として実行する補助スクリプト：

| ファイル | 用途 |
|---|---|
| `gpu_now.bat` / `gpu_now.ps1` | 旧 GPU デバイスを手動で有効化し、状態を `C:\gpu_now.log` へ 5 分間ポーリング記録する。**後片付けはしない** — テスト後は自分で無効化し、再起動前に `ConfigFlags` が 1 に戻っていることを確認すること（[../STATUS.ja.md](../STATUS.ja.md) 参照）。 |
| `kd_on.bat` | カーネルデバッグを有効化（`bcdedit /debug on`）。WinDbg／KDNET セッション用。 |
| `kd_off.bat` | カーネルデバッグを無効化（既定）。オンのままホストがいないと、ブートが KD トランスポート待ちで止まる。 |

## 採取の流れと後片付け

旧 GPU を有効化する前に[既知の問題](../docs/known-issues.ja.md)を確認してください。`gpu_now` の 2 ファイルを `C:\` 直下に揃えて置くと、BAT ラッパーが管理者昇格で PowerShell スクリプトを起動し、10 秒間隔で 30 回の状態記録を行います。MMIO 採取や `DscProbe` の代替にはならないため、プローブは表示ドライバが MDSS に給電・クロック供給している状態で別途実行してください。

採取後は旧グラフィックスインスタンスを無効化し、再起動前に `ConfigFlags=1` を確認してください。後片付け前にフリーズした場合は、USB ガジェットモードから `SYSTEM` ハイブをオフラインで修復します。

ログ、署名済み `.sys`、ビルド中間生成物、証明書はリポジトリ外に保管し、診断出力を共有する際は端末・所有者識別情報を必ず除去してください。
