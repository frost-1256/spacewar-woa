[English](display-gpu.md) | 日本語

# 表示・Adreno 642L GPU・GICv3 エラッタ仕様（`Akatsuki / Epinephrine`）

最終更新：**2026-12-30** — 対象：**Nothing Phone (1)**（`spacewar` / `SM7325` / Adreno 642L / Visionox Raydium RM692E5）。

本仕様は、OSS の **Akatsuki / Epinephrine** WDDM 2.2 表示／GPU ドライバ群（`ACPI\AKAT0001`、現行ベースライン **`v20.0.2.209`＋D3D11/D3D12 FL 12.0 UMD**）、SM7325 の MDSS/DSI0/DSC パイプライン、Adreno 642L GMU/SMMU/ZAP パラメータ、および `Mu-Silicium` の GICv3 `IRM=1` エラッタ修正を網羅します。

---

## 1. ソフトウェアスタック構成（**PROVEN**）

```text
Windows 11 アプリ / DWM / Edge / WinUI 3 / D3D11
  │
  ▼  (Direct3D 11 / DXGI)
epiumd.dll              WDDM 2.0 UMD ルーター
  ├─ 通常経路 ──► epiumd_vk.dll        D3D11 → dxbc-spirv → Vulkan 1.3
  │                    │                  （ゼロコピー VkImportEpinephrineGpuVaInfoEPI）
  │                    ▼
  │                 vulkan_freedreno.dll  Mesa Turnip Vulkan 1.3（SPIR-V → NIR → ir3 → PM4）
  │                                       WDDM バックエンド：tu_knl_epinephrine.cc
  └─ 非常退避 ──► d3d10warp.dll         WARP 自動フォールバック
                       │
                       ▼  (D3DKMT* / WDDM 2.2 DDI)
Epinephrine.sys         WDDM 2.2 KMD（ACPI\AKAT0001）
  ├─ VidPn / パネル / VSync / 輝度        bdd*.cxx, epi_dsi.cxx, epi_vsync.cxx, epi_panel.cxx
  ├─ VidMm / ページング / フェンス        epi_wddm.cxx, wddm/*.inc
  ├─ W-4b 非同期ゼロコピー MDP Flip       epi_w4b.inc, wddm/scanout_worker.inc
  ├─ W-5 保護モード PM4 実行              epi_w5*.inc, runtime/session.inc
  └─ Adreno 642L GMU / SMMU / ZAP         epi_gmu.cxx, epi_smmu.cxx, epi_zap.cxx
```

- ネイティブ Vulkan / DXVK / `vkd3d-proton`：`vulkan-1.dll` → `vulkan_freedreno.dll`（`tu_knl_epinephrine.cc` + Win32 WSI）→ `Epinephrine.sys`。
- 実行時読み込みの Qualcomm 署名ファーム（`C:\Epinephrine\fw\`）：**`a660_gmu.bin`**、**`a660_sqe.fw`**（`40,496` B；コード部はオフセット `4` から `40,492` B）、**`a660_zap.elf`**。
- **WDDM 2.2 報告の理由**：`SetVidPnSourceAddressWithMultiPlaneOverlay3` 未実装で WDDM 2.3 を報告すると、DWM 再起動時の `DisableMPOPlanes` で NULL 呼び出し（`BugCheck 0x3B`）になるため。

---

## 2. メモリセグメント分離とピッチ整列（**PROVEN**）

| セグメント | サイズ | 属性 | 用途 |
|---|---|---|---|
| **Segment 2**（VidMem） | `128 MiB` 連続 | `MmWriteCombined`・`< 4 GiB` 優先 | MDP `VIG0` が APPS SMMU CB4（`SCTLR=0xE0`, `M=0`, 物理バイパス）で直接スキャンアウトするプライマリサーフェス |
| **Aperture セグメント** | 最大 `2 GiB` 動的 PFN テーブル（退避 `1 GiB` / `256 MiB`） | 非キャッシュ WC・単一 BO 最大 `2 GiB` | Mesa Turnip の一般 BO（テクスチャ／バッファ／CS）。プライマリ用連続 VidMem 枯渇を防止 |

- **4320B 非整列ピッチ**：`1080 × 2400 × 4` B の `pitch = 4320` は Adreno の 64B 整列に合わない。Turnip のインターリーブ整列コピー（16-bit MRT 境界内）＋ 64 KiB `CP_INDIRECT_BUFFER_CHAIN` 分割、および `epiumd_vk` の 64B 整列ステージングリングで回避。
- **W-4b 非同期 MDP Flip**：VSync ISR に同期して `VIG0_SSPP_SRC0_ADDR`＋`CTL_0_FLUSH` を非ブロッキング発行し、次フレーム完了割り込みで通知（コマンドモード OLED で 57–59 Hz 維持）。

---

## 3. 表示パイプライン：MDSS / MDP / DSI0 / RM692E5 / DSC

### 3.1 パネル＆タイミング（**PROVEN**）

| 項目 | 値 |
|---|---|
| パネル / DDIC | Visionox OLED / Raydium **RM692E5** |
| 解像度 / モード | `1080 × 2400`、DSI コマンドモード、60 / 90 / 120 Hz |
| 圧縮 | DSC 1.1、SCR rev 0；2 スライス/IF、スライス幅 `540`、圧縮 8 bpp |
| トポロジ | `LM_0` → `PP_0` → `CTL_0` → `DSC_0` → `INTF_1` (`DSI-1`)、1:1:1:1 |
| UEFI POST FB | 物理 **`0xE1000000`**、`1080 × 2400`、`pitch = 4320`、format `21` / `22` |
| Mainline 120 Hz 参考値 | H: `1080/1106/1145/1181`, V: `2400/2416/2437/2453`, 公称 clk `347,639 kHz`, bit clk `687,035,888 Hz`, byte clk `85,879,486 Hz`, INTF pclk `114,505,982 Hz`, escape `19.2 MHz`, MDP core `380 MHz` |

### 3.2 物理レジスタベース（**PROVEN**）

| ブロック | 物理ベース | サイズ | `MDP_REGS` からの相対 |
|---|---|---|---|
| `MDP_REGS` (`MDSS`) | `0x0AE00000` | `0x200000` | `0x00000` |
| `CTL_0` | `0x0AE16000` | — | `+0x16000` |
| `INTF_1` | `0x0AE36000` | `0x300` | `+0x36000` |
| `DSC_0` | `0x0AE81000` | — | `+0x81000` |
| `DSI0` | `0x0AE94000` | `0x400` | `+0x94000` |
| `DSI0_PHY` (v4.1) | `0x0AE94400` | `0x780` | `+0x94400` |
| `DSI0_PLL` (5 nm) | `0x0AE94900` | — | `+0x94900` (`PHY + 0x500`) |
| `DISP_CC` | `0x0AF00000` | `0x2000` | 別ブロック（`clock-controller@af00000`） |
| `DP_PHY_REGS` | `0x088E0000` | `0x10000` | 別ブロック（未使用） |

### 3.3 主な `DSI0` / `DSI0_PHY` / `PLL` / `INTF1` / `DISP_CC` レジスタ（**PROVEN**）

| ブロック | オフセット | 名称 | ビットフィールド / 定数 |
|---|---|---|---|
| `DSI0` | `0x004` | `DSI_CTRL` | bit 0 `ENABLE`, bit 2 `CMD_MODE_EN`, mask `0x07` |
| `DSI0` | `0x008` | `DSI_STATUS0` | bit 0 `ENGINE_BUSY`, bit 1 `DMA_BUSY`, bit 2 `MDP_BUSY` |
| `DSI0` | `0x00C` | `DSI_FIFO_STATUS` | `0xCCCC4489` = 全オーバーフロー／アンダーフロービット |
| `DSI0` | `0x048` / `0x04C` | `DSI_DMA_BASE` / `LEN` | コマンド DMA |
| `DSI0` | `0x058` | `DSI_STREAM0_CTRL` | `(1081 << 16) \| 0x39 = 0x04390039` |
| `DSI0` | `0x05C` | `DSI_STREAM0_TOTAL` | Wide bus: `0x096000B4`; Narrow: `0x09600168` |
| `DSI0` | `0x084` / `0x090` | `DSI_TRIG_CTRL` / `DMA` | `DSI_TRIGGER_SW = 4`, mask `0x7` |
| `DSI0` | `0x0A8` / `0x0AC` | `DSI_LANE_STATUS` / `CTRL` | `0x1F` = データ 4＋クロック 1 レーン停止 |
| `DSI0` | `0x0C4` / `0x110` / `0x118` | `CLKOUT_TIMING` / `INTR_CTRL` / `SOFT_RESET` | `CMD_DMA_DONE = 1`, `MASK_BITS = 0x02220202` |
| `DSI0` | `0x11C` / `0x120` | `DSI_CLK_CTRL` / `STATUS` | `FORCE_ON = 0x00200B3F`, `PLL_UNLOCKED = 0x10000` (W1C) |
| `PHY` | `0x010` / `0x014` | `CLK_CFG0` / `CLK_CFG1` | `CFG0`: `[3:0]` bit div, `[7:4]` pclk div; `CFG1`: bit 5 `CLKS_ON` (`0x20`) |
| `PHY` | `0x01C` / `0x020` / `0x024` / `0x030` / `0x03C` | `RBUF` / `VREG0` / `CTRL0` / `CTRL3` / `PLL_CNTRL` | `PLL_CNTRL` bit 0 で PLL 開始 |
| `PHY` | `0x0A0` / `0x0B4..` | `LANE_CTRL0` / `TIMING_CTRL_0..13` | `12 = T_CLK_PRE`, `13 = T_CLK_POST` |
| `PLL` | `0x0E0` / `0x0E4..0x0EC` / `0x154` / `0x1B0` | `DEC` / `FRAC_L/M/H` / `OUTDIV` / `STATUS` | `OUTDIV[1:0]` で VCO を `2^n` 分周；`STATUS & 1` = ロック |
| `INTF1` | `0x0AC` / `0x288` / `0x2B0` / `0x2B4` | `FRAMES` / `TE_CONFIG` / `WR_LINE` / `AUTOREFRESH` | `TE_EXTERNAL = 0x00100000`, `AUTOREFRESH_ON = 0x80000000` |
| `DISP_CC` | `0x0000` / `0x0004` / `0x0040` / `0x1094` | `PLL0_MODE` / `L` / `ALPHA` / `MDP_CFG` | `MODE` bit 31 = ロック；`MDP_CFG`: `[10:8]` src (`0`=XO `19.2M`, `1`=PLL0, `4`=GPLL0 `600M`), `[4:0]` div `(div+1)/2` |

### 3.4 DSI0 リンク倍速化（`343.5 → 687 Mbit/s/lane`, **PROVEN**）

UEFI は 687.0 MHz VCO を 2 分周（`343.5 Mbit/s`）で起動する。`OUTDIV` を 1 分周に変えると `DISP_CC` は無変更のままバイトクロック（`42.9 → 85.9 MHz`）とピクセルクロック（`57.3 → 114.5 MHz`）が倍になる。687 Mbit/s 時の 1 ライン `3.17 µs`・5% ブランキング前提の最低 MDP コアクロックは **`358 MHz`**（`1050 * 1080 * Lines / TransferUs` kHz）。

| モード | `TIMING_CTRL_0..13` |
|---|---|
| UEFI `343.5 Mbit/s` | `00 0E 03 03 1E 1D 04 04 02 02 04 00 0E 14` |
| Boost `687.0 Mbit/s` | `00 18 06 06 21 20 06 06 04 02 04 00 16 16` |

### 3.5 `DSC_0` アクティブエンコーダレジスタ（`0x0AE81000`, **STATIC** — 31/31 監査済）

| オフセット | レジスタ | 値 | オフセット | レジスタ | 値 |
|---|---|---|---|---|---|
| `+0x000` | `CMN_MAIN_CNF` | `0x00000100` | `+0x168` | `RC_BUF_THRESH_0` | `0x382A1C0E` |
| `+0x100` | `ENC_DF_CTRL` | `0x095C0004` (Win) / `0x095C0003` (ML) | `+0x16C` | `RC_BUF_THRESH_1` | `0x69625446` |
| `+0x130` | `MAIN_CONF` | `0x101202DA` | `+0x170` | `RC_BUF_THRESH_2` | `0x7B797770` |
| `+0x134` | `PICTURE_SIZE` | `0x09600438` | `+0x174` | `RC_BUF_THRESH_3` | `0x00007E7D` |
| `+0x138` | `SLICE_SIZE` | `0x0014021C` | `+0x178` | `RC_MIN_QP_0` | `0x00729480` |
| `+0x13C` | `MISC_SIZE` | `0x0000021C` | `+0x17C` | `RC_MIN_QP_1` | `0x00739CE7` |
| `+0x140` | `HRD_DELAYS` | `0x020E0200` | `+0x180` | `RC_MIN_QP_2` | `0x0115A529` |
| `+0x144` | `RC_SCALE` | `0x00000020` | `+0x184` | `RC_MAX_QP_0` | `0x00B52504` |
| `+0x148` | `RC_SCALE_INC_DEC` | `0x000701E8` | `+0x188` | `RC_MAX_QP_1` | `0x00E6B16B` |
| `+0x14C` | `RC_OFFSETS_1` | `0x0000000C` | `+0x18C` | `RC_MAX_QP_2` | `0x0138C60F` |
| `+0x150` | `RC_OFFSETS_2` | `0x0516050E` | `+0x190` | `RC_RANGE_BPG_OFFSETS_0` | `0x3CF80002` |
| `+0x154` | `RC_OFFSETS_3` | `0x10F01800` | `+0x194` | `RC_RANGE_BPG_OFFSETS_1` | `0x36E38E3A` |
| `+0x158` | `RC_OFFSETS_4` | `0x00000000` | `+0x198` | `RC_RANGE_BPG_OFFSETS_2` | `0x34D34D36` |
| `+0x15C` | `FLATNESS_QP` | `0x00002207` | `+0xF00` | `DSC_CTL` (PP0 mux) | `0x00000000` |
| `+0x160` | `RC_MODEL_SIZE` | `0x00002000` | `+0xF04` | `DSC_CFG` | `0x00020001` |
| `+0x164` | `RC_CONFIG` | `0x0331EF06` | `+0xF08` | `DATA_IN_SWAP` | `0x0002C688`（Win のみ） |

> [!NOTE]
> 旧公式 `qcdxkm7325`（`VEN_QCOM&DEV_0A36`）の表示ノイズ・レジスタ監査は **EXCLUDED / 終了済み**。起動時は必ず無効（`ConfigFlags=1`）を維持すること。
>
> **RM692E5 パネル XML / `qcdxkm7325` 参考情報（**STATIC**）：** `_ROM`（4 KiB 分割取得→32 KiB キャッシュ；レジストリ上書き `Miniport\DISPLAY\Config\_ROM`）の主要値：`DSILanes=4`, `DSIColorFormat=36` (24 bpp), `DSITrafficMode=1`, `DSIRefreshRate=0x3C0000` (60 Hz Q16.16), `DSIDSCProfileID=8`, `SliceWidth=540`, `SliceHeight=20`, `SlicesPerPacket=2`, ポーチ H `26/36/39` / V `16/16/21`, 初期化シーケンス `106` パケット（DCS `0x11`, `0x29`, `15 51 0D BB`）, リセット **GPIO44**（DT）。補助ドライバ `paneldriver.sys` / `bridgedriver.sys` / `qcdispproxy.sys` はパック非同梱。

---

## 4. Adreno 642L / GMU CM3 / Adreno SMMU / ZAP（**PROVEN**）

### 4.1 GMU CM3 レジスタ（ベース `0x03D00000`、DWORD オフセット）

| 物理 / DWORD | 名称 | 値 / 役割 |
|---|---|---|
| `0x03D0F000` | `GBIF` | CX 側バスインタフェース（`+0xF000`） |
| `0x03D6D000` (`0x1B400*4`) | `ITCM` | `0x4000` B、GMU IOVA `0x00000000` |
| `0x03D71000` (`0x1C400*4`) | `DTCM` | `0x4000` B、GMU IOVA `0x10004000`（`+0x3FE0` が `CORE_FW_VERSION`） |
| `0x03D7D000` (`0x1F400`) | Page C | `ICACHE_CONFIG` (`0x1F400`), `DCACHE_CONFIG` (`0x1F401`), `SYS_BUS_CONFIG` (`0x1F40F`) |
| `0x03D7E000` (`0x1F800`) | Page A | `CM3_SYSRESET` (`0x1F800`), `BOOT_CONFIG` (`0x1F801`), `FW_BUSY` (`0x1F81A`), `FW_INIT_RESULT` (`0x1F81C`, done `0x100`/mask `0x1FF`), `CM3_CFG` (`0x1F82D = 0x4052`), `IFRAME_CTRL` (`0x1F8C0 = 0x09C40400`), `RPMH_CTRL` (`0x1F8E8 = 0xF11`), `RPMH_POWER_STATE` (`0x1F8EC`), `HFI_CTRL_STATUS` (`0x1F980`), `HFI_SFR_ADDR` (`0x1F982`), `HFI_QTBL_INFO/ADDR` (`0x1F984/85`), `HFI_CTRL_INIT` (`0x1F986`), `GMU2HOST_INTR_CLR/INFO` (`0x1F991/92`), `HOST2GMU_INTR_SET` (`0x1F994`) |
| `0x03D8E000` (`0x23800`) | Page B | `AO_HOST_INTR` (`0x23B05`), `AHB_FENCE_RANGE_0` (`0x23B11 = 0x80000000 \| (0x0A<<18) \| 0xA0`) |
| `0x03D90000` | `GPU_CC` | サイズ `0x9000` |
| `0x03DE0000` | `RSCC` | サイズ `0x2000`（TCS3 ステータスまでカバー） |
| `0x00152000` | `GCC` 投票 | bit 16 のみ GMU クロック投票で使用 |
| Chip ID | `V_GMU_CHIPID` | `0x06035000`（a660 ファミリ / A635 パッキング） |

**固定 GMU IOVA**：Dummy `0x60000000` (`0x4000`)、Log `0x60004000` (`0x4000`)、HFI `0x60008000` (`0x4000`)、Debug `0x60400000` (`0x7000`)。  
**固定 CP IOVA**：SQE `0x70000000` (`0xA000` RO)、Ring `0x70010000` (`0x8000` RW)、RPTR `0x70020000` (`0x1000` 特権 RW)。  
**クロック**：GMU `200 MHz`、hub `150 MHz`。

### 4.2 Adreno SMMU（`0x03DA0000`、サイズ `0x17000`、**PROVEN**）

専有前提（DSDT `v34+`、`qcsmmu` に `MMU1` を持たせない）。

- 事前検査期待値：`IDR0 = 0x4C017E06`, `IDR1 = 0x30000007`, `IDR2 = 0x5511`, `IDR7 = 0x24`, `sCR0 = 0x002C0406`。
- `FSR` フォールトマスク：`0xC00001FE`（`FORMAT[10:9]` の `0x400` は正常）。
- W-2b ストリーム：`SMR0`（`ID 5`, mask `0x400` → `CB1` GMU）、`SMR1`（`ID 0`, mask `0x400` → `CB0` GPU）、`SMR2`（`ID 1`, mask `0x400` → `CB0` GPU）。
- `CB0`：36-bit `TTBR0`（`ASID 1`）、ブートテーブル上位 32-bit `TTBR1` エイリアス、NC ウォーク（`MAIR0 = 0x44`）。
- リーフ PTE 属性：`3 | (1ULL<<11) | (1ULL<<10) | (2ULL<<8) | (1ULL<<5)`（Normal NC、outer-shareable、`nG`、GMU 実行可）。

### 4.3 ZAP シェーダ（`a660_zap.elf`、**PROVEN**）

- ELF32、`e_machine = 164` (`EM_QDSP6`)、エントリ `0x5000`、プログラムヘッダ 3 個（`0x94` ヘッダ、`0x19A0`/`0x2000` メタ `@0x6000`、`0x7B8` ロード可能 `@0x5000`）。
- ブートあたり 1 回のみ TrustZone PAS SCM（`EpiSmcInvoke`）で認証。揮発性キー `EpiDiag\ZapOnce\ZapAuthenticated` で重複実行を防止。

---

## 5. GICv3 `IRM=1` エラッタ修正 — `BugCheck 0x101`（**PROVEN**・解決済）

- **根本原因**：`Mu-Silicium`（`KodiakPkg.dsc.inc`: `HAS_GIC_V3_WITHOUT_IRM_FLAG_SUPPORT_ERRATA = 1`）が `ShellCode.h` で `nt!HalpGic3RequestInterrupt+0xEC` にパッチする際、`x29/x30` のみ退避して callee-saved の **`x20/x21/x22`** を破壊し **`w21 = 0`** で戻っていた。呼び出し元 `nt!HalpInterruptSendIpi` は IRQ 解除フラグを `w21` に持つため、全ブロードキャスト IPI（`IRM=1`）で `msr daifclr, #2` がスキップされ `DAIF.I = 1` で復帰。2 コアが同時に `KeFlushProcessWriteBuffers` に入ると永久デッドロック（`BugCheck 0x101`）。
- **修正（`Mu-Silicium` `main`、`200bed8` 以降）**：スタブ 18 ワード（x10/x8 両変種）のレジスタを `x22/x20/w21` → スクラッチ **`x11/x12/w13`** に変更。Unicorn、QEMU 11.2（165,359 回）、実機 8 コア（W-4a 表示＋2.34 GiB ページング＋800 MiB `Lock2`、フリーズ 0 回）で検証完了。`numproc=4` は不要。

---

## 6. フェイルセーフと `v20.0.2.196`〜`v20.0.2.209` 堅牢化（**PROVEN**）

- **2 ストライク自動降格**：`EpiWddmMode=3` 起動後 15 秒正常稼働できなければカウントを増やし、2 回連続失敗で表示専用（`WddmMode=0`）へ降格。
- **UMD 自動 WARP 退避**：起動時に実 GPU ジョブを 1 回プローブし、失敗／`VK_ERROR_DEVICE_LOST` 時は `d3d10warp.dll` へ退避。
- **`W-7b-2` ディープスタンバイ＆`W-5a` CB0 自動復旧（`v20.0.2.208`〜`v20.0.2.209`）**：6 コンポーネント PEP0 整合 PoFx（`EpiDeepStandby=3`＋`EpiDeepStandbyDelaySec`）で MDSS GDSC 電源断→R1〜R7 コールド復帰＋残留 SMMU FSR W1C クリア＋GPU/W-4b 自動復帰を実現。`W-5a` により CB0 フォールト時の自動 Warm Restart（3 回/60 秒上限）と Turnip 遅延ゾンビ BO キューを実装。
- **ネイティブ D3D11＋D3D12 Feature Level 12.0**：`epiumd_vk.dll`＋`epiumd12_vk.dll`（`D3d12Apps=*`、`dxil-spirv`）、Turnip Sparse VMA＋SMMU HW PRR（`prr=1`）による Tiled Resources Tier 2、exe 別永続 `VkPipelineCache`、`SlowSubmit` 0 件。
- **ライブ更新の罠（`BugCheck 0x10E`）**：DWM 稼働中にアクティブな `Epinephrine` へ `devcon update` を実行すると **`VIDEO_MEMORY_MANAGEMENT_INTERNAL` (`0x10E`)** が起きうる。オフライン適用または参照差し替え後に再起動すること。
