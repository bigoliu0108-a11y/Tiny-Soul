# FIX_PLACEMENT — Tiny Soul 競技場環境擺放問題與修正

- 版本：1.0.0（2026-12-31）
- 基準 commit：`aa828dd`「feat: apply 37-entry hit_frame_pack, split boss leap, and rebuild 2.5D arena with TinySoul_Environment_Kit」
- 主要檔案：`scripts/arena/arena_controller.gd`（場景 `scenes/arena.tscn`）
- 規範：`docs/ENGINE_ART_SPEC.md`、`docs/env_spec.json`；規則：`docs/ANTIGRAVITY_RULES.md`
- 本文件只描述修正。**本 commit 沒有改任何遊戲程式**；`docs/patches/placement_fix.patch` 只是參考，未套用。
- 對照圖：`docs/images/before_after.png`（上：目前；下：修正預覽。預覽是在暫存副本上做的視覺示意，不是 repo 變更）

座標系：x 向右、z 向下（畫面下方為正 z），單位公尺。橢圓 a=19、b=11，正規化半徑 `r = sqrt((x/19)^2 + (z/11)^2)`。

---

## 0. 問題總覽（依優先序）

| # | 問題 | 量測 | 根因（程式位置） |
|---|---|---|---|
| 1 | 觀眾席與藍色方塊浮在後牆外面、牆的上方 | 觀眾列 z=-16.2，牆外側約 z=-12.5；列的腳底 y≈2.46 | `_build_far_crowd_parallax()` 把 4 張 `crowd_row_audience` 放在牆後 z=-16.2，並掛在 0.85 視差根節點 |
| 2 | 牆後觀眾稀疏、靜態 | 只有 4 張靜態列，相鄰間距 7.5m，但每張內容寬約 16.05m（互相重疊），其餘是空隙 | 沒有使用動畫歡呼條；aa828dd 刪除了 `anim_crowd_cheer(_b)_1x6` |
| 3 | 後牆中央附近的岩石沒有碰撞、沒有遮擋 | 14 件道具全部沒有 StaticBody3D；`*_shadow` 以貼圖底邊對地，浮空 0.24–0.61m | `_build_oval_royal_arena()` 道具迴圈只建 Sprite3D；`_add_upright_sprite()` 忽略 manifest pivot |
| 4 | 左牆邊的木箱與木桶同樣問題 | 同上；rock_large–barrel 間距 1.22m、barrel_tipped–crate_broken 1.20m（規則 ≥2.5m） | 同上，且座標照抄指南表但成團 |
| 5 | 地面不是我們的沙地貼圖，仍是亮黃綠草地加橘色塊 | 畫面地面平均色是 `grass_tile.png` 的黃綠；隱藏草地後是深色背景 [56,53,48] | ① 舊地板節點名是 `GroundVisual`，不在隱藏清單 `["Ground","Floor","GrassFloor","ArenaFloor"]`；② `_build_oval_sand_ground()` 扇形頂點順序 center→p1→p0 是逆時針，從上方看被背面剔除 |
| 6 | 火把橘色光暈巨大 | 光暈 257px × 0.015 ≈ 3.86m，alpha 0.62，非加法混合 | `_build_wall_torches()` |
| 7 | 牆腳橘色光斑拖成一片 | 光斑 755×257px × 0.018 ≈ 13.59m × 4.63m，alpha 0.55 | 同上 |
| 8 | 場中央貼花太多、太暗 | 7 張，alpha 0.55–0.68；scorch_a 寬約 5.0m，位於 r=0.251 戰鬥區 | `_build_ground_decals()` |
| 9 | BOSS 城門高過城牆 | 門內容高 359px × 0.0175 ≈ 6.28m，底邊留白 0.89m，頂端 ≈7.18m；後牆 2.8m＋牆帽 0.24m = 3.04m（牆垛頂 ≈3.52m） | 城門用 pixel_size 0.0175，且 `_add_upright_sprite` 以貼圖底邊對地，門又被抬高 0.89m |
| 10 | 城門後方的王座包廂過大、高過城牆 | `arena_royal_box.png` 623×768，px 0.0135，高約 10.2m，放在 (0, 1.8, -14.8)，頂端約 y≈12.1m | `_build_far_crowd_parallax()` |
| 11 | 兩側城門也高過城牆 | 藍門頂 ≈4.50m、紅門頂 ≈4.04m（px 0.0175） | 同上 |
| 12 | 旗幟沒有掛在牆面上 | 旗桿頂 y≈3.63m，高過牆頂；旗面底 y≈0.82m | 旗幟是 top anchor，卻用底邊公式放在 ground y=0.45 |
| 13 | 右下角前景草叢與旗桿蓋在 UI 上 | 前景 CanvasLayer layer=5，BattleUI 是 layer 1 | `_build_foreground_parallax()` |
| 14 | 火把放在牆頂 | 火把底部在 y=WALL_BACK_HEIGHT=2.8 | 應掛在牆面，火焰中心約 0.55×牆高 |

---

## 1. 觀眾席浮在牆外（最高優先）

**現況**：`crowd_row_audience.png` ×4，位置 x = -15.5 / -8 / 8 / 15.5，y=0.8，z=-16.2，pixel_size 0.0135。貼圖 1435×391，內容底邊在 y=268px，所以腳底 = 0.8 + (391-268)×0.0135 ≈ 2.46m。z=-16.2 在後牆外側（牆外側約 z=-12.5）之後，從 50° 俯角看，腳底投影落在牆頂之上，看起來像浮在牆外天空。另有看台 `crowd_bleacher_steps` 在 (±19.5, 0.2, -15.6)、旗子在 z=-17.4。

**修正**：
1. 刪除（或隱藏）4 張 `crowd_row_audience`、2 個 bleacher、背景旗。
2. 觀眾改站在**後牆牆頂看台**：腳底 y = 牆帽頂 = `WALL_BACK_HEIGHT + 0.24`。牆高 2.8m，腳底 y = 3.04。
3. 位置沿後弧橢圓：中心線橢圓 20.35 × 12.35（牆中心線 a+0.925、b+0.925 再往外 0.4m），角度 200°–340°（標準數學角，180° 為左、270° 為正後方）。
4. 錨點用 pivot：`node.y = feet_y + (pivot_y - tex_h/2) * pixel_size`。歡呼條單格 320×136，腳底約在 y=127，所以 `node.y = feet_y + (127 - 68) * 0.0105 = feet_y + 0.62`。
5. 觀眾根節點不要套 0.85 視差（parallax = 1.0），否則鏡頭移動時觀眾會相對牆滑動。

## 2. 觀眾要是滿滿的動畫歡呼人群

**修正**：
1. 從 `cef7211` 取回動畫條：
   `git show cef7211:assets/arena/anim/anim_crowd_cheer_1x6.png > assets/arena/anim/anim_crowd_cheer_1x6.png`
   `git show cef7211:assets/arena/anim/anim_crowd_cheer_b_1x6.png > assets/arena/anim/anim_crowd_cheer_b_1x6.png`
   （1920×136，6 格，每格 320×136，有透明。）這是新增素材檔，不是改遊戲邏輯；若不想新增二進位檔，可用 `crowd_row_audience` 當靜態底層，但仍需補密度。
2. 用 `AnimatedSprite3D`，`hframes = 6`，`sprite_frames` 或手動切格，fps 6，`BILLBOARD_FIXED_Y`，pixel_size 0.0105，render_priority -28。
3. 密度：每公尺約 0.9 個觀眾群，後弧長約 40m，兩排（前後排深度差 0.9m，後排抬高 0.35m），合計約 22–36 個。
4. 每個實例用固定種子 `20261231` 隨機起始格（`frame = rng.randi_range(0, 5)`）與隨機選 a/b 條，並可水平翻轉。
5. 降飽和：原條平均飽和度約 0.66，modulate `(0.80, 0.78, 0.76)`，使 HSV S ≤ 0.45。
6. BOSS 門後方 |x| < 3.6 不放觀眾，留給城門與（若保留）縮小的包廂。
7. 預覽限制：示意圖中觀眾仍有部分被牆垛遮住、略成分散群。實作時請確認腳底貼齊牆帽頂、群與群之間重疊約 15%，形成連續一排。

## 3–4. 岩石、木箱、木桶沒有碰撞與遮擋

**現況**：14 件道具都是 `Sprite3D`，沒有任何碰撞體。英雄 `collision_mask` 執行時只有 Environment（layer 1），所以英雄直接穿過岩石與木箱。道具 `alpha_cut = DISCARD`，英雄 Sprite `alpha_cut = DISABLED`。在暫存副本的對照渲染中，英雄明確站在 `rubble_pile_a` 後方時，身體大部分被石頭遮住；使用者看到「畫在石頭上面」，主因是沒有碰撞，英雄可以站進道具的占地範圍，此時 billboard 的前後關係就變得模糊。另外道具以貼圖底邊對地，pivot 在貼圖底邊之上，所以浮空 0.24–0.61m（例如 `rock_large_mossy` 0.556m、`planks_broken` 0.609m）。

**修正**：
1. 每件實體道具建立 `StaticBody3D`（名稱 `PropBody_<name>`），`collision_layer = 1`（Environment），`collision_mask = 0`，位置 = 道具 (x, 0, z)。
2. 子節點 `CollisionShape3D` 用 `CylinderShape3D`，半徑見下表，`shape.position.y = 高度/2`。
3. 可選 `NavigationObstacle3D`，半徑 = 碰撞半徑 + 0.12（與 `DestructibleStone` 一致）。
4. 錨點改用 manifest pivot：`node.y = (pivot_y - tex_h/2) * pixel_size`（下表「節點 y」）。
5. 道具與單位都維持 `alpha_cut = ALPHA_CUT_DISCARD`（或 OPAQUE_PREPASS）、`render_priority = 0`、深度測試開啟，讓深度決定前後。建議英雄 VisualSprite 也改為 DISCARD，前後關係才一致。
6. 若不加碰撞，就必須把該道具移到可行走區外（r > 1.0，牆外）；本修正採加碰撞。

## 5. 地面沒有套用沙地貼圖

**根因（兩個同時存在）**：
1. `scenes/arena.tscn` 的地板節點叫 `GroundVisual`（PlaneMesh 72×72，`grass_tile.png`，uv1_scale 36）。`arena_controller.gd` 第 82 行附近的隱藏清單是 `["Ground", "Floor", "GrassFloor", "ArenaFloor"]`，沒有 `GroundVisual`，所以草地一直顯示。
2. `_build_oval_sand_ground()` 產生的 `OvalSandGround` 雖然載入了 `sand_macro_512_low_repeat.png`（UV = 世界座標/16），但三角形頂點順序是 center → p1 → p0。Godot 正面是順時針，這個順序從上方看是逆時針，整片沙地被背面剔除。驗證：暫存副本隱藏 `GroundVisual` 後只看到深色背景 [56,53,48]；再把沙地材質設 `cull_mode = CULL_DISABLED` 後出現沙色 [229,202,142]。

**修正**：
1. 隱藏清單加入 `"GroundVisual"`（或在場景中移除該節點；移除屬於場景修改，建議只隱藏）。
2. 沙地材質加 `mat.cull_mode = BaseMaterial3D.CULL_DISABLED`，或把頂點順序改成 center → p0 → p1。
3. `sand_tile_a_plain / b_ripple / c_pebbles / d_mottle` 目前已匯入但未使用。可選：以 4m 格子混入 35–45% 變化，每格用種子隨機旋轉 0/90/180/270°，波紋格不超過 15%。
4. 外圈過渡 `stone_transition_*` 目前只用 a，可輪替 a–d。

## 6–7. 火把光暈與牆腳橘色光斑

| 項目 | 目前 | 修正 |
|---|---|---|
| `torch_glow_halo_a` | 257px × 0.015 ≈ 3.86m，alpha 0.62，一般混合，priority 2 | pixel_size 0.0062（≈1.6m），alpha ≤ 0.45，`BLEND_MODE_ADD` |
| `wall_light_splash` | 755×257px × 0.018 ≈ 13.59m × 4.63m，alpha 0.55 | pixel_size 0.0052（寬 ≈3.9m），alpha ≤ 0.35，加法混合，priority -18 |
| OmniLight3D | energy 1.6，range 5.5 | 上限 energy 1.6、range 5.5；建議 1.2 / 4.5 |
| 火把位置 | 底部在牆頂 y=2.8 | 掛在牆面，火焰中心 y ≈ 0.55 × 牆高（2.8m 牆為 1.54m） |

## 8. 場中央貼花

目前 7 張，pixel_size 0.012，y=0.008，priority -20：

| 貼花 | 目前 (x, z) | alpha | r | 修正 (x, z) | 修正 alpha |
|---|---|---|---|---|---|
| crack_large | (-6.5, 3.5) | 0.65 | 0.47 | (-9.5, 5.6) | 0.40 |
| crack_medium | (7, -2) | 0.62 | 0.41 | (9.8, -5.6) | 0.38 |
| scorch_a | (4, 1.5) | 0.58 | 0.25 | (5.5, -7.6) | 0.32 |
| ooze_a | (12, -4.5) | 0.68 | 0.75 | (12, -5.2) | 0.45 |
| ooze_b | (-13.5, 2) | 0.64 | 0.73 | 不變 | 0.42 |
| footprints_a | (-8, 6) | 0.55 | 0.69 | (-10.5, 6.8) | 0.35 |
| footprints_b | (15, 1) | 0.55 | 0.80 | 不變 | 0.35 |

規則：戰鬥區 r < 0.70 內最多 4 張淺色貼花，alpha ≤ 0.45；深色焦痕移到邊緣帶。

## 9–11. BOSS 城門、兩側城門、王座包廂

**BOSS 門**：`gate_boss_corrupted.png` 498×461，內容 bbox [51,51,447,410]，pivot [249,410]，內容高 359px。目前 px 0.0175 → 內容高 6.28m，底邊留白 51px × 0.0175 = 0.89m，頂端 ≈7.18m，是牆（2.8m，含帽 3.04m）的 2.4 倍以上。

**修正**：
1. 門頂 ≤ 0.90 × 後牆高，目標 0.85 × 2.8m = 2.38m → `pixel_size = 2.38 / 359 = 0.0066`。
2. 用 pivot 錨點：`node.y = (410 - 461/2) * pixel_size`，門底才會落在地面。
3. 門放在開口內，z = -(b + 0.75) 可維持，但要確認門在牆體開口中，牆帽／牆垛在門上方或兩側延續。
4. **需要新素材**：等比縮小後門寬只有約 396px × 0.0066 ≈ 2.6m，但開口寬約 6.6m，門兩側會留下大空隙（預覽圖可見）。請美術出一版**低矮寬幅**的 BOSS 門：內容寬高比 ≥ 2.5（目前約 1.10），內容寬約 6.4–6.6m、高約 2.38m，例如內容 640×238px 在 pixel_size 0.010 下。
5. 門柱端帽 `wall_end_cap` pixel_size 由 0.0155 改 0.0175，與牆一致。

**兩側門**：藍門內容高 222px，px 0.0175 → 頂端 ≈4.50m；紅門內容高 199px → ≈4.04m。修正：頂端 ≤ 0.95 × 2.8m = 2.66m → 藍門 pixel_size 0.0120、紅門 0.0134。同樣可能需要較寬的低矮版本才能填滿 5.6m 開口。

**王座包廂**：`arena_royal_box.png` 在 (0, 1.8, -14.8)，px 0.0135，高約 10.2m，頂端約 12.1m，藍色布幔與尖塔高聳在門後。修正：移除；或改為背景看台元素，放在觀眾層之後（z ≈ -15.5），pixel_size 0.0062（高約 4.7m），底邊在看台地面，頂端 ≤ 看台地面 + 2.2m，modulate (0.80, 0.78, 0.76)，render_priority -29。預覽圖採移除。

## 12. 旗幟

旗幟是 top anchor（`banner_wall_straight` pivot y=43）。目前以底邊公式放在 ground y=0.45，旗桿頂到 y≈3.63m，高過牆頂。修正：頂端錨在 0.92 × 牆高（2.8m 牆為 2.58m）：`node.y = 2.58 + (pivot_y - tex_h/2) * pixel_size`，pixel_size 0.0062，旗面高度 ≤ 0.70 × 牆高。建議位置：(-11.82, -8.94)、(-4.64, -10.97)、(4.64, -10.97)、(11.82, -8.94)，貼在牆內側面，priority 1。

## 13. 前景

前景 `CanvasLayer.layer` 由 5 改為 0（低於 BattleUI 的 1）。中間的草叢隱藏或只留畫面底部兩角，alpha 0.55–0.75，高度 ≤ 畫面 15%。

---

## 14. 修正後道具擺放表（決定性，無隨機）

全部 pixel_size 0.0105、FIXED_Y、alpha_cut DISCARD、render_priority 0。相鄰最小間距 2.50m，距側門 ≥ 4.42m，r 0.905–0.916（邊緣帶，貼牆）。

| # | 物件 | 目前 (x, z) | 修正 (x, z) | r | 級別 | pixel_size | 節點 y（pivot 錨點） | 碰撞半徑 m | 碰撞高 m | layer/mask | render_priority |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `rock_large_mossy_shadow` | (-16.21, -3.83) | (-16.55, -3.05) | 0.914 | L | 0.0105 | 0.635 | 0.85 | 1.6 | 1 / 0 | 0 |
| 2 | `barrel_upright_shadow` | (-15.38, -4.73) | (-15.05, -5.05) | 0.916 | M | 0.0105 | 0.63 | 0.5 | 1.2 | 1 / 0 | 0 |
| 3 | `crate_wood_shadow` | (-13.42, -6.27) | (-12.98, -6.53) | 0.905 | M | 0.0105 | 0.599 | 0.64 | 1.2 | 1 / 0 | 0 |
| 4 | `rubble_pile_a_shadow` | (-5.63, -9.18) | (-7.81, -8.87) | 0.905 | M | 0.0105 | 0.604 | 0.83 | 1.2 | 1 / 0 | 0 |
| 5 | `pillar_broken_tall_shadow` | (5.63, -9.18) | (7.81, -8.87) | 0.905 | M | 0.0105 | 0.903 | 0.5 | 1.2 | 1 / 0 | 0 |
| 6 | `rock_cluster_shadow` | (13.42, -6.27) | (12.98, -6.53) | 0.905 | M | 0.0105 | 0.473 | 0.7 | 1.2 | 1 / 0 | 0 |
| 7 | `barrel_tipped_shadow` | (15.53, -4.58) | (15.05, -5.05) | 0.916 | M | 0.0105 | 0.467 | 0.61 | 1.2 | 1 / 0 | 0 |
| 8 | `crate_broken_shadow` | (16.33, -3.68) | (16.55, -3.05) | 0.914 | M | 0.0105 | 0.551 | 0.68 | 1.2 | 1 / 0 | 0 |
| 9 | `brazier_spent_a_shadow` | (-15.53, 4.58) | (-16.25, 3.42) | 0.91 | S | 0.0105 | 0.588 | 0.5 | 0.8 | 1 / 0 | 0 |
| 10 | `planks_broken_shadow` | (15.53, 4.58) | (16.25, 3.42) | 0.91 | M | 0.0105 | 0.431 | 0.94 | 1.2 | 1 / 0 | 0 |
| 11 | `pillar_broken_short_shadow` | (-9.63, 8.11) | (-10.64, 7.89) | 0.91 | S | 0.0105 | 0.599 | 0.44 | 0.8 | 1 / 0 | 0 |
| 12 | `rubble_pile_b_shadow` | (4.72, 9.34) | (10.64, 7.89) | 0.91 | M | 0.0105 | 0.478 | 0.73 | 1.2 | 1 / 0 | 0 |
| 13 | `torch_spent_b_shadow` | (-3.17, 9.54) | (4.77, 9.62) | 0.91 | S | 0.0105 | 0.824 | 0.36 | 0.8 | 1 / 0 | 0 |
| 14 | `rock_small_shadow` | (9.09, 8.29) | (-4.77, 9.62) | 0.91 | S | 0.0105 | 0.289 | 0.38 | 0.8 | 1 / 0 | 0 |

碰撞體：`StaticBody3D` + `CylinderShape3D`，collision_layer 1、mask 0。`*_shadow` 已含烘焙接觸陰影，不需另加陰影；若改用不含陰影的版本，需加 `contact_shadow_*` 平面，priority -16。

其他元素：

| 元素 | 位置 | pixel_size | 錨點 / y | priority |
|---|---|---|---|---|
| BOSS 門 | (0, *, -11.75) | 0.0066（待低矮寬幅新圖） | bottom pivot，底 = 0 | 0 |
| 9 點門 | (-19.75, *, 0) | 0.0128 | bottom pivot | 0 |
| 3 點門 | (19.75, *, 0) | 0.0143 | bottom pivot | 0 |
| 旗幟 ×4 | 見 §12 | 0.0062 | top pivot，頂 = 2.58 | 1 |
| 牆面火把 ×8 | 沿後弧牆面，火焰中心 y=1.54 | 0.008 | 掛牆面 | 1 |
| 觀眾 | 後弧牆頂，腳底 y=3.24 | 0.0105 | bottom pivot | -28 |
| 沙地 | 橢圓 | — | y=0 | -24 |

---

## 15. 數值規則摘要

- 戰鬥區 r < 0.70：0 件實體道具；淺色貼花 ≤ 4 張，alpha ≤ 0.45。
- 邊緣帶 0.70 ≤ r ≤ 0.97：道具中心 r 0.88–0.93，相鄰 ≥ 2.5m，同一處最多 2 件且不同種類，距三座門 ≥ 4m。
- 實體道具必須有 StaticBody3D（layer 1），底邊貼地（誤差 ≤ 0.05m）。
- 背景（觀眾、包廂、帳篷）HSV S ≤ 0.45。
- 城門頂 ≤ 0.90 × 後牆高（側門 ≤ 0.95）；牆掛物頂端不得超過牆頂。
- 火把光暈直徑 ≤ 1.6m、alpha ≤ 0.45；牆面光斑寬 ≤ 4.0m、alpha ≤ 0.35。
- 前景 CanvasLayer < UI layer。

## 16. 驗收

1. 依 `docs/ANTIGRAVITY_RULES.md` 執行 `docs/tools/arena_validator.gd`，0 個錯誤。
2. 截 RTS 與 ARPG 兩個鏡頭畫面，與 `docs/images/before_after.png` 下半部比對：沙地、觀眾在牆頂、門低於牆、道具不浮空。
3. 英雄走向岩石、木箱、木桶會被擋住；站在道具後方時被道具遮住。
