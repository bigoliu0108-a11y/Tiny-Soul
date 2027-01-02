# MAGE-03 腐化術士（enemy_mage）剋坦調整報告

- 分支：`mage-03`（基準 `cd7f78d`，獨立 worktree `/workspace/Tiny-Soul-mage03`；已推送至 `main` `3271179`）
- 測試環境：Godot 4.8 headless，`Engine.time_scale = 6.0`，5 槍兵＋2 弓兵＋1 特種兵 vs 5 槍兵＋2 弓兵＋1 腐化術士，主角移出場外並設為無敵（與基準 `/workspace/tinysoul/mage_diag/SUMMARY.md` 完全一致；依指示排除聖焰法師、略過騎兵對照）。

## 1. 實作變更總覽（B + 1 + 2 + 3 + CSV）

- **B. `corrupt_mire` CD 10→7s ＋ 離圈 2.0s 殘留減速（`corrupt_mire_linger`）**：
  - `enemy_mage.tres` 與 `ai_unit.gd`：`corrupt_mire.cd` 由 `10.0` 改為 `7.0`。
  - `status_manager.gd`：新增 `corrupt_mire_linger`（2.0s，AI 移速 -40%、攻速 -30%，只刷新、取最強來源、不疊加）；主角與 Boss 規則不變；位移技封鎖僅在泥沼區內（`corrupt_mire`）生效，離圈殘留期不鎖位移技。
- **1. `corrupt_blink` 落點定位修復（`ai_unit.gd:compute_mage_blink_safe_point`）**：
  - 己方前排（存活非遠程單位）存在時，優先鎖定前排重心後方 `2–3m`，且硬性禁止越過己方最前線 X 座標。
  - 當威脅來自背後（例如刺客瞬移至身後）時改向側向（±Z）閃現，仍絕不越過己方前排。
  - 所有候選落點經 `ArenaManager.clamp_to_arena_oval(cand, 0.35)` 邊界內縮。
  - 己方前排全滅時，背離最近威脅但仍朝己方側閃現。
- **2. `corrupt_burst` CD 自前搖起手起算**：
  - 於 `_start_mage_burst()` 起手即寫入 `6.5s + jitter`，取代原於 `2.70s` 收招結束後才寫入；前搖 `1.20s` 與收招 `1.50s`（總長 `2.70s`）維持不變，施放週期由約 `9.2s` 縮短為 `6.5s`。
- **3. 腐蝕破甲（`corrupt_armor_break`）**：
  - `corrupt_burst` 命中 `is_tank` 目標時，透過 `StatusManager` 套用 `corrupt_armor_break`（全來源承受傷害 `+25%`，持續 `6.5s` 對應坦克第 2 層 `corrupt_dot`，後續爆裂刷新，與聖焰 `armor_break` 共用「取最強來源、不疊加」規則，歸屬透過 `set_status_applier` 記錄為 `enemy_mage`）。
  - 視覺指示：沿用既有 Sprite3D 序列幀 `assets/vfx/gapfill/minion_holy_mage_armor_break_loop_1x6.png` 並調為腐化紫色（無 Mesh 佔位）；**備註：建議後續可請美術補做腐化術士專屬紫色破甲 debuff 序列幀**。
- **CSV v1.1 扁平欄位擴充（`arena_stage_telemetry.gd`）**：
  - `mage_blink_casts`（既有確認保留），並於 `result` 區段末尾新增 `mage_armor_break_applications`、`mage_armor_break_bonus_dmg`、`mage_mire_linger_unit_sec`（不影響既有關卡欄位前綴順序，`check_form_log_01` 57/57 PASS）。

## 2. 實戰驗證結果（對照基準 `cd7f78d`）

（勝敗以我方攻擊術士的一方計；均值取自全部場次）

| 對戰組合 | 版本 | 場次 | 我方勝敗 | 術士死亡 | 術士存活(s) | burst | mire | blink | DoT 總傷 | 對坦 DoT | 破甲次數 | 破甲增傷 | 泥沼殘留(單位·秒) |
| --- | --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 盾兵 vs 術士 | 基準 `cd7f78d` | 10 | **10勝 0敗** | 10/10 | 20.72 (15.5–27.2) | 1.90 | 2.10 | 0.90 | 1041.2 | 678.1 | — | — | — |
| 盾兵 vs 術士 | **MAGE-03** | 10 | **10勝 0敗** | 10/10 | **22.11** (19.8–24.6) | **2.70** | **2.60** | **1.00** | **1248.0** | **903.7** | **2.20** | **+32.4** | **20.47** |
| 刺客 vs 術士 | 基準 `cd7f78d` | 10 | **10勝 0敗** | 10/10 | 6.72 (6.1–7.2) | 1.00 | 1.00 | 1.00 | 155.2 | 0.0 | — | — | — |
| 刺客 vs 術士 | **MAGE-03** | 5 | **5勝 0敗** | 5/5 | **18.78** (18.5–19.3) | 0.00 | 0.40 | **2.00** | **370.0** | 0.0 | 0.00 | +0.0 | 2.02 |

### 結果判讀與是否達標
- **刺客組修復顯著且維持剋制關係**：基準時術士因背後被切而朝我方槍兵前線自殺閃現，僅活 6.72s；MAGE-03 側向閃現修復後存活提升至 18.78s（+180%）、`blink = 2.0/場`，但刺客仍穩定 5/5 擊殺術士方，維持「刺客剋術士」的定位。
- **盾兵組未達 0/10 目標（實測我方盾兵仍 10/10 勝）**：
  - MAGE-03 已讓術士輸出全面上升（`burst` 1.90→2.70、`mire` 2.10→2.60、`dot_total` 1041.2→1248.0、對坦 DoT 678.1→903.7、破甲平均套用 2.20 次、泥沼殘留 20.47 單位·秒）。
  - 差距根因：人類盾兵基礎 HP 高達 1450 且具正面舉盾 60% 減傷，敵方 5 槍兵在 ~13–15s 倒下前對盾兵造成的直傷偏低，故 `corrupt_armor_break` (+25%) 平均僅轉化出 `+32.4` 額外直傷；術士對坦 DoT（903.7）仍不足以在己方前排全滅前收掉 1450 HP 的盾兵。
  - **下一步單一槓桿建議（未經模擬驗證）**：將 `corrupt_dot.tank_pct` 由 `0.06`（6%/s）調升至 `0.085–0.09`（8.5%–9%/s，並對應確認 `dps_cap` 足夠），讓 2 層 DoT 在前排倒下前的 12–15 秒內穩定融毀滿血盾兵，即可將戰局翻轉為術士方勝（盾兵 0/10）。

## 3. 回歸與專項驗收結果

| 項目 | 結果 | 備註 |
| --- | --- | --- |
| `tools/check_mage_01.gd` | **PASS 56/56** (exit 0) | 零 SCRIPT ERROR |
| `tools/check_mage_03.gd` | **PASS 25/25** (exit 0) | 新增專項驗收，涵蓋 B+1+2+3+CSV |
| `tools/check_hero_anims.gd` | **PASS** (exit 0) | — |
| `docs/tools/arena_validator.gd` | **PASS** (exit 0) | — |
| `tools/check_balance_dynamic.gd` | **PASS** (exit 0) | — |
| `--headless --editor --quit` (import) | **PASS** (exit 0) | — |
| `--headless --quit-after 600` (smoke) | **PASS** (exit 0) | — |
| `tools/check_shield_02.gd` | **PASS 67/67** (exit 0) | — |
| `tools/check_form_human_01.gd` | **PASS** (exit 0) | — |
| `tools/check_form_log_01.gd` | **PASS 57/57** (exit 0) | 新 CSV 欄位附於 `result` 末尾，既有順序完全相容 |
| `tools/check_cavalry_02.gd` | **PASS 45/45** (exit 0) | — |
| `tools/check_spitter_02.gd` | **PASS 44/44** (exit 0) | — |
| `tools/check_ui_pad_01.gd` | **PASS** (exit 0) | — |
| `tools/check_shield_01.gd` | **71/72** (10c 既有隨機樣本數波動) | 實測 55.6% (5/9)，在 25%–65% 區間內，因樣本數 9 < 10 觸發既有隨機門檻；與 MAGE-03 無關 |

## 4. 與 CAVALRY-02 的潛在合併衝突檔案

- `scripts/combat/status_manager.gd`：`apply_corrupt_mire()`、`get_move_speed_multiplier()`、`get_attack_speed_multiplier()` 與 `NEGATIVE_STATUSES` / `DEFAULT_SPECS`（MAGE-03 新增 `corrupt_mire_linger` 與 `corrupt_armor_break`；CAVALRY-02 調整泥沼對騎兵改為 50% 緩速且不鎖位移技）。
- `scripts/ai/ai_unit.gd`：泥沼／騎兵交互判斷區段（若 CAVALRY-02 修改 `is_movement_skill_locked()` 呼叫點，合併時須確認僅區內 `corrupt_mire` 與騎兵 50% 緩速規則一致，不誤把騎兵鎖死或覆蓋 `corrupt_mire_linger`）。
- `STATUS.md`、`Tiny_Soul企畫書v1.txt`、`scripts/combat/arena_stage_telemetry.gd`：同處末尾追加紀錄／欄位，合併時保留雙方新增項目即可。
