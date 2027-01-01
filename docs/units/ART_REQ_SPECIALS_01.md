# 特種兵大改美術需求清單（ART_REQ_SPECIALS_01）

- 日期：2027-01-01（Grok）
- 基準：`origin/main` `c12f25e`
- 狀態：**待辦**，交美術先做。對應擬案：`docs/units/SPECIALS_REWORK_PLAN.md`。擬案招式尚未定案，標「若採用」的項目等擁有者決定後再做。
- 盾兵兩種與狼只補美術缺口，不重新設計招式。場景素材（觀眾背影等）不在本清單內。

## 1. 滑順度標準（以 LOL 等級為主）

| 類別 | 目標幀數 | 建議 fps | 說明 |
| :--- | :--- | :--- | :--- |
| 待機 idle | 8～12 幀 | 9～10 | 循環要有呼吸與重心變化 |
| 跑步 run | 8～10 幀 | 11～14 | 現有 Run 8 幀已達標 |
| 普攻 | 8～12 幀 | 18～24 | 前搖、出手（含 smear 拖影）、收招 |
| 蓄力技／大招 | 12～18 幀，拆前搖、出手、收招三段 | 16～20 | 前搖要有明顯預備動作（後拉、下沉、舉高），出手要有 smear，收招要有 follow-through |
| 受擊 hit | 3～4 幀 | 12～16 | 現有 3 幀在下限 |
| 死亡 die | 8～12 幀 | 12～14 | 倒地後可停留在最後一幀 |
| 特效 | 8～16 幀 | 16～24 | 分 anticipation、impact、dissipate 三段 |
| 預警圈／直線 | 8～12 幀 | 16～20 | 分出現、循環、爆發三段 |

- **現有 4～6 幀的動作與特效一律標「需重製（補幀）」。**
- 調整理由：專案 Phase 4 已以「LoL 級多幀動作集」為目標，但實際匯入的單位動作仍是 idle 6、attack 6、hit 3、die 6、技能 6 幀；特效多為 4～6 幀。因此以補幀為主，不改單格尺寸與 pivot。

## 2. 素材規範（對齊 `docs/ENGINE_ART_SPEC.md` 與企畫書第九章）

- **單位動作**：沿用小兵現行寬幅規格，單格 **512×320**，偏左 Pivot（x=160）、腳底基準 y=288，1×N 橫條，透明底。企畫書第九章的 320×320 是主角舊版規格，單位現行不是這個尺寸。
- **朝向**：一律面朝右 **+X**，向左由 `flip_h` 處理。
- **特效**：**#FF00FF 去背**、朝 +X、**1×N 橫條**；單格多為 256×256（沿用 `assets/vfx/gapfill/` 現行尺寸），地面光環可用 512×512。
- **顏色**：敵方可格擋招式用黃色系；不可格擋用紅色系；我方特效用藍或金色系；腐化陣營用紫色系。預警顏色依可格擋與否決定。
- **禁止**純色幾何 Mesh、圓盤、方塊暫代。
- 匯入：Lossless、mipmaps 關、fix_alpha_border 開。

## 3. 現有素材盤點

### 3.1 單位動作（`assets/units/<unit>/`，由 `scripts/ai/tiny_swords_sprite_factory.gd` 組裝）

| 單位 | Idle | Run | Attack | Hit | Die | 技能動作 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| ally_shield | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_shield_bash 6f、skill_shield_raise 6f |
| ally_cavalry | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_charge 6f、skill_breakout 6f |
| ally_assassin | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_ambush 6f、skill_shadowstep 6f |
| ally_holy_mage | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_beam_cast 6f |
| enemy_shield | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_corrupt_guard 6f、skill_shield_slam 6f |
| enemy_lancer | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_stab_spike_burst 6f |
| enemy_mage | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_corrupt_burst 6f、skill_empower 6f |
| enemy_wolf | 6f @9 | 8f @11 | 6f @11 | 3f @12 | 6f @10 | skill_shuttle_slash 6f（撲擊沿用） |

- 尺寸：Idle／Attack／Die／技能 3072×320（6 格 × 512×320）；Run 4096×320（8 格）；Hit 1536×320（3 格）。
- `tools/check_hero_anims.gd` 只檢查主角動畫名稱，不涵蓋單位；單位動作沒有自動幀數檢查。

### 3.2 特效（依 `docs/VFX_TRACKING.md`）
- 已接線但幀數不足：盾兵 M1 金色弧 4 幀、黃色揮砍 4 幀、黃色時機圈 6 幀、盾擊波 6 幀、護罩 6 幀、紅圈 8 幀。
- 已有素材但未接線：騎兵塵土 8 幀、騎兵撞擊 5 幀、突圍加速 6 幀、刺客煙霧 6 幀、交叉斬 5 幀、影步 4 幀、聖焰光束 4 條、腐化光環 6 幀、術士增幅光環 6 幀。
- 仍是純色 Mesh 暫代：騎兵與腐化盾兵衝鋒路線、刺客瞬移軌跡、聖焰光束本體、聖焰法師普攻球、術士法球、腐化池、腐化光環。

## 4. 需求清單

| 需求 ID | 單位 | 動作或特效名稱（對應招式 key） | 類型 | 幀數與 fps | 尺寸 | 建議檔名與路徑 | 對應 VFX_TRACKING ID | 優先級 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| ART-SP-01 | 共用 | 黃色時機圈（可格擋蓄力預警） | 特效 | 10 幀／20fps，出現 3＋循環 4＋爆發 3 | 256×256 | assets/vfx/specials/vfx_timing_ring_yellow_3phase_1x10.png | vfx_enemy_timing_ring_yellow_1x6（6 幀，需補幀） | P0 | 現有 6 幀未分三段；盾兵 M2、各兵種 M2 共用 |
| ART-SP-02 | 共用 | 紅圈預警（不可格擋 AOE） | 特效 | 12 幀／20fps，出現 3＋循環 5＋爆發 4 | 256×256 | assets/vfx/specials/vfx_telegraph_circle_red_3phase_1x12.png | vfx_telegraph_circle_red_1x8（8 幀） | P1 | 現有 8 幀可用，補三段表現 |
| ART-SP-03 | 共用 | 紅色直線預警 | 特效 | 10 幀／20fps，三段 | 256×256 | assets/vfx/specials/vfx_telegraph_line_red_3phase_1x10.png | vfx_telegraph_line_red_1x6（6 幀） | P0 | 刺兵 M3、術士 M3 用 |
| ART-SP-04 | 共用 | 失衡暈眩星環 | 特效 | 8 幀／12fps 循環 | 256×256 | assets/vfx/gapfill/vfx_stun_stars_loop_1x6.png | vfx_stun_stars_loop_1x6（6 幀） | P2 | 破盾、被 PARRY 失衡共用 |
| ART-SP-05 | 人類盾兵 ally_shield | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/ally_shield/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-06 | 人類盾兵 ally_shield | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/ally_shield/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-07 | 人類盾兵 ally_shield | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/ally_shield/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-08 | 人類盾兵 ally_shield | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/ally_shield/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-09 | 人類盾兵 ally_shield | M1 快揮 shield_quick_swing | 動作 | 8 幀／20fps（前搖 3＋出手 2 含 smear＋收招 3） | 512×320／格 | assets/units/ally_shield/skill_quick_swing_1x8.png | — | P1 | 目前借用 attack |
| ART-SP-10 | 人類盾兵 ally_shield | M2 270° 順劈三連擊 shield_cleave_270 | 動作 | 18 幀／18fps（首段蓄力 6＋第 1 段 3＋第 2 段 3＋第 3 段 3＋收招 3） | 512×320／格 | assets/units/ally_shield/skill_cleave_270_1x18.png | — | P0 | 目前借用 attack，三段揮擊沒有專屬動作 |
| ART-SP-11 | 人類盾兵 ally_shield | M3 重擊 shield_heavy_slam | 動作 | 14 幀／16fps（舉盾過頂蓄力 6＋砸下 3 含 smear＋收招 5） | 512×320／格 | assets/units/ally_shield/skill_heavy_slam_1x14.png | — | P0 | 目前借用舊 skill_shield_bash（6 幀） |
| ART-SP-12 | 人類盾兵 ally_shield | 舉盾 raise_shield_v2（舉起＋維持循環＋放下） | 動作 | 舉起 6＋循環 6＋放下 4 幀／12fps | 512×320／格 | assets/units/ally_shield/skill_raise_shield_v2_1x16.png | — | P1 | 現有 skill_shield_raise 6 幀 |
| ART-SP-13 | 人類盾兵 ally_shield | 破盾失衡 | 動作 | 8 幀／14fps | 512×320／格 | assets/units/ally_shield/guard_break_1x8.png | — | P1 | 目前無專屬動作 |
| ART-SP-14 | 人類盾兵 ally_shield | 盾擊波 | 動作 | 8 幀／18fps | 512×320／格 | assets/units/ally_shield/skill_shield_wave_1x8.png | — | P2 | 可併入舉盾放下段 |
| ART-SP-15 | 人類盾兵 ally_shield | M1 揮砍弧 vfx_shield_swing_fast | 特效 | 8 幀／24fps，anticipation＋impact＋dissipate | 256×256／格 | assets/vfx/specials/vfx_shield_swing_fast_gold_1x8.png | vfx_shield_swing_fast → vfx_smear_slash_arc_gold_1x4（4 幀） | P1 | 金色系 |
| ART-SP-16 | 人類盾兵 ally_shield | M2 三段揮砍弧 | 特效 | 10 幀／24fps | 256×256／格 | assets/vfx/specials/vfx_shield_cleave_arc_gold_1x10.png | 沿用 vfx_enemy_slash_yellow_1x4（4 幀） | P1 | 270° 大弧 |
| ART-SP-17 | 人類盾兵 ally_shield | 舉盾護罩 | 特效 | 8 幀／12fps 循環 | 256×256 | assets/vfx/specials/minion_ally_shield_guard_barrier_loop_1x8.png | minion_ally_shield_guard_barrier_loop_1x6（6 幀） | P2 | 補幀 |
| ART-SP-18 | 人類盾兵 ally_shield | 盾擊波衝擊 | 特效 | 10 幀／20fps | 256×256／格 | assets/vfx/specials/vfx_shield_bash_impact_1x10.png | vfx_shield_bash_impact_1x6（6 幀） | P1 | 補幀 |
| ART-SP-19 | 人類盾兵 ally_shield | M3 重擊落地衝擊 | 特效 | 12 幀／20fps | 256×256／格 | assets/vfx/specials/vfx_shield_slam_ground_impact_gold_1x12.png | 沿用 vfx_shield_bash_impact_1x6 | P1 | 需地面裂紋 |
| ART-SP-20 | 人類盾兵 ally_shield | 破盾碎裂 | 特效 | 10 幀／20fps | 256×256／格 | assets/vfx/specials/vfx_guard_break_shatter_1x10.png | 新登記 | P1 | 破盾瞬間回饋 |
| ART-SP-21 | 人類盾兵 ally_shield | 嘲諷標記 | 特效 | 6 幀／12fps 循環 | 128×128 | assets/vfx/specials/vfx_taunt_mark_loop_gold_1x6.png | minion_guardian_taunt_mark_loop_1x4（4 幀，可改色沿用） | P2 | 顯示被嘲諷的單位 |
| ART-SP-22 | 騎兵 ally_cavalry | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/ally_cavalry/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-23 | 騎兵 ally_cavalry | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/ally_cavalry/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-24 | 騎兵 ally_cavalry | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/ally_cavalry/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-25 | 騎兵 ally_cavalry | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/ally_cavalry/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-26 | 騎兵 ally_cavalry | M1 騎槍突刺 cavalry_lance_thrust | 動作 | 8 幀／20fps | 512×320／格 | assets/units/ally_cavalry/skill_lance_thrust_1x8.png | — | P0 | 新招式 |
| ART-SP-27 | 騎兵 ally_cavalry | M2 迴旋橫掃 cavalry_sweep | 動作 | 12 幀／18fps（蓄力 5＋出手 3 含 smear＋收招 4） | 512×320／格 | assets/units/ally_cavalry/skill_sweep_1x12.png | — | P0 | 新招式 |
| ART-SP-28 | 騎兵 ally_cavalry | M3 踏地 cavalry_trample（若採用） | 動作 | 12 幀／16fps（人立 5＋踏下 3＋收招 4） | 512×320／格 | assets/units/ally_cavalry/skill_trample_1x12.png | — | P1 | 視開放問題決定是否製作 |
| ART-SP-29 | 騎兵 ally_cavalry | 招牌 騎槍衝鋒 charge（前搖＋衝刺循環＋收勢） | 動作 | 前搖 5＋衝刺循環 6＋收勢 4 幀／18fps | 512×320／格 | assets/units/ally_cavalry/skill_charge_v2_1x15.png | — | P0 | 現有 skill_charge 6 幀，且非幀驅動 |
| ART-SP-30 | 騎兵 ally_cavalry | 突圍 breakthrough | 動作 | 8 幀／18fps | 512×320／格 | assets/units/ally_cavalry/skill_breakout_1x8.png | — | P2 | 現有 skill_breakout 6 幀 |
| ART-SP-31 | 騎兵 ally_cavalry | 衝鋒被盾擋停 | 動作 | 6 幀／16fps | 512×320／格 | assets/units/ally_cavalry/charge_blocked_1x6.png | — | P2 | 視開放問題 |
| ART-SP-32 | 騎兵 ally_cavalry | 衝鋒路線預警（直線） | 特效 | 10 幀／20fps，三段 | 256×256 | assets/vfx/specials/vfx_cavalry_charge_lane_blue_1x10.png | 新登記 | P0 | 取代純色藍色 BoxMesh 路線 |
| ART-SP-33 | 騎兵 ally_cavalry | 衝鋒塵土 | 特效 | 10 幀／20fps | 256×256 | assets/vfx/specials/vfx_cavalry_charge_dust_trail_1x10.png | vfx_cavalry_charge_dust_trail_1x8（8 幀，未接線） | P1 | 已有 8 幀，可先接線 |
| ART-SP-34 | 騎兵 ally_cavalry | 衝鋒撞擊 | 特效 | 10 幀／22fps | 256×256／格 | assets/vfx/specials/minion_cavalry_charge_impact_1x10.png | minion_cavalry_charge_impact_1x5（5 幀，未接線） | P0 | 補幀 |
| ART-SP-35 | 騎兵 ally_cavalry | M1 突刺芒 | 特效 | 8 幀／24fps | 256×256／格 | assets/vfx/specials/vfx_cavalry_thrust_gold_1x8.png | 新登記 | P1 | 金色系 |
| ART-SP-36 | 騎兵 ally_cavalry | M2 橫掃弧 | 特效 | 10 幀／24fps | 256×256／格 | assets/vfx/specials/vfx_cavalry_sweep_arc_gold_1x10.png | 新登記 | P0 | 300° 大弧 |
| ART-SP-37 | 騎兵 ally_cavalry | 突圍加速 loop | 特效 | 8 幀／14fps 循環 | 256×256 | assets/vfx/specials/minion_cavalry_breakthrough_speed_loop_1x8.png | minion_cavalry_breakthrough_speed_loop_1x6（6 幀，未接線） | P2 | 補幀 |
| ART-SP-38 | 刺客 ally_assassin | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/ally_assassin/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-39 | 刺客 ally_assassin | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/ally_assassin/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-40 | 刺客 ally_assassin | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/ally_assassin/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-41 | 刺客 ally_assassin | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/ally_assassin/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-42 | 刺客 ally_assassin | 潛行待機（半透明由程式處理） | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/ally_assassin/stealth_idle_1x10.png | — | P1 | 目前潛行沿用 idle |
| ART-SP-43 | 刺客 ally_assassin | M1 雙刃快斬 assassin_twin_slash | 動作 | 10 幀／22fps（兩段出手各含 smear） | 512×320／格 | assets/units/ally_assassin/skill_twin_slash_1x10.png | — | P0 | 新招式 |
| ART-SP-44 | 刺客 ally_assassin | M2 旋身交叉斬 assassin_cross_slash | 動作 | 12 幀／20fps（蓄力 4＋旋轉 4 含 smear＋收招 4） | 512×320／格 | assets/units/ally_assassin/skill_cross_slash_1x12.png | — | P0 | 新招式 |
| ART-SP-45 | 刺客 ally_assassin | 招牌 影襲背刺 ambush（起跳下沉＋落點背刺） | 動作 | 12 幀／20fps | 512×320／格 | assets/units/ally_assassin/skill_ambush_1x12.png | — | P0 | 現有 skill_ambush 6 幀 |
| ART-SP-46 | 刺客 ally_assassin | 影遁 assassin_vanish | 動作 | 8 幀／20fps | 512×320／格 | assets/units/ally_assassin/skill_vanish_1x8.png | — | P1 | 新招式 |
| ART-SP-47 | 刺客 ally_assassin | 影步閃避 shadow_dodge | 動作 | 6 幀／20fps | 512×320／格 | assets/units/ally_assassin/skill_shadowstep_1x6.png | — | P1 | 現有 skill_shadowstep 6 幀，程式未播放 |
| ART-SP-48 | 刺客 ally_assassin | 瞬移煙霧（起點＋落點） | 特效 | 10 幀／22fps | 256×256／格 | assets/vfx/specials/vfx_assassin_shadowstep_puff_1x10.png | vfx_assassin_shadowstep_puff_1x6（6 幀，未接線） | P0 | 補幀 |
| ART-SP-49 | 刺客 ally_assassin | 瞬移軌跡殘影 | 特效 | 8 幀／20fps | 256×256 | assets/vfx/specials/vfx_assassin_blink_trail_1x8.png | 新登記 | P0 | 取代純色青白 BoxMesh 軌跡 |
| ART-SP-50 | 刺客 ally_assassin | 背刺交叉斬 | 特效 | 10 幀／24fps | 256×256／格 | assets/vfx/specials/minion_assassin_ambush_cross_slash_1x10.png | minion_assassin_ambush_cross_slash_1x5（5 幀，未接線） | P0 | 補幀 |
| ART-SP-51 | 刺客 ally_assassin | M2 旋身斬環 | 特效 | 10 幀／24fps | 256×256／格 | assets/vfx/specials/vfx_assassin_spin_ring_gold_1x10.png | 新登記 | P0 | 360° |
| ART-SP-52 | 刺客 ally_assassin | 影步殘影 | 特效 | 8 幀／20fps | 256×256／格 | assets/vfx/specials/minion_assassin_shadow_dodge_1x8.png | minion_assassin_shadow_dodge_1x4（4 幀，未接線） | P1 | 補幀 |
| ART-SP-53 | 聖焰法師 ally_holy_mage | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/ally_holy_mage/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-54 | 聖焰法師 ally_holy_mage | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/ally_holy_mage/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-55 | 聖焰法師 ally_holy_mage | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/ally_holy_mage/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-56 | 聖焰法師 ally_holy_mage | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/ally_holy_mage/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-57 | 聖焰法師 ally_holy_mage | 招牌 聖焰光束引導 skill_beam_cast（聚焰＋引導循環＋收招） | 動作 | 聚焰 5＋循環 6＋收招 4 幀／14fps | 512×320／格 | assets/units/ally_holy_mage/skill_beam_cast_1x15.png | — | P0 | 現有 skill_beam_cast 6 幀 |
| ART-SP-58 | 聖焰法師 ally_holy_mage | M3 聖焰審判 holy_judgment_fall（若採用） | 動作 | 12 幀／16fps | 512×320／格 | assets/units/ally_holy_mage/skill_judgment_1x12.png | — | P1 | 視開放問題 |
| ART-SP-59 | 聖焰法師 ally_holy_mage | M1 聖光彈飛行 | 特效 | 8 幀／16fps 循環 | 128×128 | assets/vfx/specials/minion_holy_mage_orb_fly_1x8.png | minion_holy_mage_orb_fly_1x4（4 幀，未接線；目前程式球體） | P0 | 補幀 |
| ART-SP-60 | 聖焰法師 ally_holy_mage | M1 聖光彈命中 | 特效 | 8 幀／20fps | 256×256／格 | assets/vfx/specials/minion_holy_mage_orb_impact_1x8.png | minion_holy_mage_orb_impact_1x4（4 幀） | P1 | 補幀 |
| ART-SP-61 | 聖焰法師 ally_holy_mage | 光束本體 loop | 特效 | 10 幀／16fps 循環 | 256×256 | assets/vfx/specials/minion_holy_mage_flame_beam_loop_1x10.png | minion_holy_mage_flame_beam_loop_1x6（6 幀，未接線；目前純色 BoxMesh） | P0 | 取代 BoxMesh，藍金系 |
| ART-SP-62 | 聖焰法師 ally_holy_mage | 光束噴口 loop | 特效 | 8 幀／16fps 循環 | 256×256 | assets/vfx/specials/minion_holy_mage_flame_beam_muzzle_loop_1x8.png | minion_holy_mage_flame_beam_muzzle_loop_1x4（4 幀，未接線） | P1 | 補幀 |
| ART-SP-63 | 聖焰法師 ally_holy_mage | 光束每跳命中 | 特效 | 8 幀／20fps | 256×256／格 | assets/vfx/specials/minion_holy_mage_flame_beam_hit_1x8.png | minion_holy_mage_flame_beam_hit_1x4（4 幀，未接線） | P1 | 補幀 |
| ART-SP-64 | 聖焰法師 ally_holy_mage | 破甲標記 loop | 特效 | 8 幀／12fps 循環 | 128×128 | assets/vfx/specials/minion_holy_mage_armor_break_loop_1x8.png | minion_holy_mage_armor_break_loop_1x6（6 幀，未接線） | P1 | 補幀 |
| ART-SP-65 | 聖焰法師 ally_holy_mage | 光束直線預警 | 特效 | 8 幀／16fps | 256×256 | assets/vfx/specials/vfx_holy_beam_telegraph_line_1x8.png | 新登記 | P1 | 藍金直線，引導前 0.6s |
| ART-SP-66 | 聖焰法師 ally_holy_mage | M3 光柱落下（若採用） | 特效 | 12 幀／20fps | 256×512 | assets/vfx/specials/vfx_holy_judgment_pillar_1x12.png | vfx_holy_judgment_1x8（8 幀，可評估沿用） | P1 | 視開放問題 |
| ART-SP-67 | 腐化盾兵 enemy_shield | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/enemy_shield/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-68 | 腐化盾兵 enemy_shield | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/enemy_shield/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-69 | 腐化盾兵 enemy_shield | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/enemy_shield/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-70 | 腐化盾兵 enemy_shield | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/enemy_shield/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-71 | 腐化盾兵 enemy_shield | M1 快揮 shield_quick_swing | 動作 | 8 幀／20fps | 512×320／格 | assets/units/enemy_shield/skill_quick_swing_1x8.png | — | P1 | 目前 attack 6 幀 |
| ART-SP-72 | 腐化盾兵 enemy_shield | M2 順劈三連擊 shield_cleave_270 | 動作 | 18 幀／18fps | 512×320／格 | assets/units/enemy_shield/skill_cleave_270_1x18.png | — | P0 | 缺專屬動作；紫色系 |
| ART-SP-73 | 腐化盾兵 enemy_shield | M3 重擊 shield_heavy_slam | 動作 | 14 幀／16fps | 512×320／格 | assets/units/enemy_shield/skill_heavy_slam_1x14.png | — | P0 | 缺專屬動作 |
| ART-SP-74 | 腐化盾兵 enemy_shield | 腐化舉盾 raise_shield（舉起＋維持＋放下） | 動作 | 6＋6＋4 幀／12fps | 512×320／格 | assets/units/enemy_shield/skill_corrupt_guard_1x16.png | — | P1 | 現有 skill_corrupt_guard 6 幀 |
| ART-SP-75 | 腐化盾兵 enemy_shield | 腐化衝鋒 shield_slam（短前搖＋衝刺＋撞擊） | 動作 | 前搖 4＋衝刺循環 6＋撞擊 4 幀／18fps | 512×320／格 | assets/units/enemy_shield/skill_shield_slam_1x14.png | — | P0 | 現有 skill_shield_slam 6 幀 |
| ART-SP-76 | 腐化盾兵 enemy_shield | 破盾失衡 | 動作 | 8 幀／14fps | 512×320／格 | assets/units/enemy_shield/guard_break_1x8.png | — | P1 | 缺專屬動作 |
| ART-SP-77 | 腐化盾兵 enemy_shield | 腐化光環地面 loop | 特效 | 10 幀／12fps 循環 | 512×512 | assets/vfx/specials/vfx_corrupt_aura_ground_loop_1x10.png | vfx_corrupt_aura_ground_loop_1x6（6 幀，未接線；目前程式 Cylinder＋Torus） | P0 | 紫色系，取代程式幾何 |
| ART-SP-78 | 腐化盾兵 enemy_shield | 光環強化疊層表現（1～5 層） | 特效 | 每層 6 幀循環或 5 階強度差分 | 256×256 | assets/vfx/specials/vfx_corrupt_aura_stack_1x6.png | 新登記 | P1 | 層數只加光環傷害，需看得出層數 |
| ART-SP-79 | 腐化盾兵 enemy_shield | 腐化舉盾護罩 | 特效 | 8 幀／12fps 循環 | 256×256 | assets/vfx/specials/minion_enemy_shield_guard_barrier_loop_1x8.png | minion_enemy_shield_guard_barrier_loop_1x6（6 幀） | P1 | 補幀 |
| ART-SP-80 | 腐化盾兵 enemy_shield | 衝鋒震擊波（210°／3.2m） | 特效 | 10 幀／20fps | 256×256／格 | assets/vfx/specials/vfx_corrupt_shield_slam_wave_1x10.png | 沿用 vfx_shield_bash_impact_1x6（SHIELD-02 定案） | P0 | 紫色系；震擊波可格擋，是否改黃色調需確認 |
| ART-SP-81 | 腐化盾兵 enemy_shield | 衝鋒路線預警 | 特效 | 8 幀／18fps | 256×256 | assets/vfx/specials/vfx_corrupt_charge_lane_1x8.png | 新登記 | P1 | 取代純色紅條路線 |
| ART-SP-82 | 腐化刺兵 enemy_lancer | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/enemy_lancer/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-83 | 腐化刺兵 enemy_lancer | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/enemy_lancer/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-84 | 腐化刺兵 enemy_lancer | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/enemy_lancer/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-85 | 腐化刺兵 enemy_lancer | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/enemy_lancer/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-86 | 腐化刺兵 enemy_lancer | M1 長刺突刺 lancer_thrust | 動作 | 8 幀／20fps | 512×320／格 | assets/units/enemy_lancer/skill_thrust_1x8.png | — | P1 | 目前 attack 6 幀 |
| ART-SP-87 | 腐化刺兵 enemy_lancer | M2 貫穿尖刺 pierce_spike | 動作 | 12 幀／18fps（蓄力 5＋突刺 3 含 smear＋收招 4） | 512×320／格 | assets/units/enemy_lancer/skill_stab_spike_burst_1x12.png | — | P0 | 現有 skill_stab_spike_burst 6 幀 |
| ART-SP-88 | 腐化刺兵 enemy_lancer | M3 地裂骨刺 lancer_ground_spikes | 動作 | 12 幀／16fps（舉刺蓄力 5＋插地 3＋收招 4） | 512×320／格 | assets/units/enemy_lancer/skill_ground_spikes_1x12.png | — | P0 | 新招式 |
| ART-SP-89 | 腐化刺兵 enemy_lancer | 招牌 後跳拉距 lancer_backstep | 動作 | 8 幀／18fps | 512×320／格 | assets/units/enemy_lancer/skill_backstep_1x8.png | — | P1 | 新招式 |
| ART-SP-90 | 腐化刺兵 enemy_lancer | 主目標突刺命中 | 特效 | 8 幀／22fps | 256×256／格 | assets/vfx/specials/minion_enemy_lancer_primary_stab_1x8.png | minion_enemy_lancer_primary_stab_1x4（4 幀） | P1 | 補幀 |
| ART-SP-91 | 腐化刺兵 enemy_lancer | 背後出口扇形爆裂 | 特效 | 10 幀／22fps | 256×256／格 | assets/vfx/specials/minion_enemy_lancer_rear_fan_burst_1x10.png | minion_enemy_lancer_rear_fan_burst_1x5（5 幀） | P0 | 補幀 |
| ART-SP-92 | 腐化刺兵 enemy_lancer | 骨刺飛行 | 特效 | 6 幀／16fps 循環 | 256×128 | assets/vfx/specials/minion_enemy_lancer_bone_spike_fly_1x6.png | minion_enemy_lancer_bone_spike_fly_1x4（4 幀） | P1 | 補幀，紫色系 |
| ART-SP-93 | 腐化刺兵 enemy_lancer | 骨刺命中 | 特效 | 8 幀／20fps | 256×256／格 | assets/vfx/specials/minion_enemy_lancer_bone_spike_impact_1x8.png | minion_enemy_lancer_bone_spike_impact_1x4（4 幀） | P1 | 補幀 |
| ART-SP-94 | 腐化刺兵 enemy_lancer | M3 地面骨刺冒出 | 特效 | 12 幀／20fps（預警後破土＋停留＋碎裂） | 256×256 | assets/vfx/specials/vfx_lancer_ground_spike_erupt_1x12.png | 新登記 | P0 | 紅色系不可格擋 |
| ART-SP-95 | 腐化術士 enemy_mage | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/enemy_mage/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-96 | 腐化術士 enemy_mage | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/enemy_mage/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-97 | 腐化術士 enemy_mage | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/enemy_mage/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-98 | 腐化術士 enemy_mage | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/enemy_mage/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-99 | 腐化術士 enemy_mage | M2 腐化爆裂施法 corrupt_burst | 動作 | 10 幀／16fps | 512×320／格 | assets/units/enemy_mage/skill_corrupt_burst_1x10.png | — | P1 | 現有 skill_corrupt_burst 6 幀 |
| ART-SP-100 | 腐化術士 enemy_mage | M3 腐化射線 corrupt_beam（若採用） | 動作 | 12 幀／16fps | 512×320／格 | assets/units/enemy_mage/skill_corrupt_beam_1x12.png | — | P1 | 視開放問題 |
| ART-SP-101 | 腐化術士 enemy_mage | 招牌 腐化增幅 corrupt_empower | 動作 | 10 幀／14fps（舉杖 4＋施放 3＋收招 3） | 512×320／格 | assets/units/enemy_mage/skill_empower_1x10.png | — | P0 | 現有 skill_empower 6 幀，程式未播放 |
| ART-SP-102 | 腐化術士 enemy_mage | M1 法球飛行 | 特效 | 8 幀／16fps 循環 | 128×128 | assets/vfx/specials/vfx_proj_corrupt_orb_1x8.png | vfx_proj_corrupt_orb_1x4（4 幀；目前程式紫色球體） | P0 | 補幀 |
| ART-SP-103 | 腐化術士 enemy_mage | M1 法球命中 | 特效 | 8 幀／20fps | 256×256／格 | assets/vfx/specials/minion_enemy_mage_basic_orb_impact_1x8.png | minion_enemy_mage_basic_orb_impact_1x4（4 幀） | P1 | 補幀 |
| ART-SP-104 | 腐化術士 enemy_mage | M2 爆裂球飛行 | 特效 | 8 幀／16fps 循環 | 128×128 | assets/vfx/specials/minion_enemy_mage_corrupt_burst_orb_fly_1x8.png | minion_enemy_mage_corrupt_burst_orb_fly_1x4（4 幀；目前程式紫紅球體） | P1 | 補幀 |
| ART-SP-105 | 腐化術士 enemy_mage | M2 落地爆散 | 特效 | 10 幀／20fps | 256×256／格 | assets/vfx/specials/minion_enemy_mage_corrupt_burst_impact_1x10.png | minion_enemy_mage_corrupt_burst_impact_1x6（6 幀） | P1 | 補幀 |
| ART-SP-106 | 腐化術士 enemy_mage | 腐化池 loop | 特效 | 10 幀／12fps 循環 | 512×512 | assets/vfx/specials/vfx_corrupt_pool_loop_1x10.png | vfx_corrupt_pool_loop_1x6（6 幀；池目前為程式圓盤） | P0 | 紫色系 |
| ART-SP-107 | 腐化術士 enemy_mage | 增幅光環 loop | 特效 | 8 幀／12fps 循環 | 256×256 | assets/vfx/specials/vfx_corrupt_empower_aura_loop_1x8.png | vfx_corrupt_empower_aura_loop_1x6（6 幀，未接線） | P1 | 補幀 |
| ART-SP-108 | 腐化術士 enemy_mage | M3 腐化射線（若採用） | 特效 | 12 幀／20fps | 256×256 | assets/vfx/specials/vfx_corrupt_beam_1x12.png | 新登記 | P1 | 紅色系不可格擋 |
| ART-SP-109 | 腐化狼 enemy_wolf | 待機 idle | 動作 | 10 幀／10fps 循環 | 512×320／格 | assets/units/enemy_wolf/idle_1x10.png | — | P1 | 現有 Idle.png 6 幀 @9fps，需重製（補幀） |
| ART-SP-110 | 腐化狼 enemy_wolf | 普攻 attack | 動作 | 10 幀／20fps | 512×320／格 | assets/units/enemy_wolf/attack_1x10.png | — | P1 | 現有 Attack.png 6 幀 @11fps，需重製（補幀） |
| ART-SP-111 | 腐化狼 enemy_wolf | 受擊 hit | 動作 | 4 幀／16fps | 512×320／格 | assets/units/enemy_wolf/hit_1x4.png | — | P2 | 現有 Hit.png 3 幀 @12fps，在標準下限，建議補 1 幀 |
| ART-SP-112 | 腐化狼 enemy_wolf | 死亡 die | 動作 | 10 幀／14fps | 512×320／格 | assets/units/enemy_wolf/die_1x10.png | — | P1 | 現有 Die.png 6 幀 @10fps，需重製（補幀） |
| ART-SP-113 | 腐化狼 enemy_wolf | 跑步 run | 動作 | 10 幀／14fps 循環 | 512×320／格 | assets/units/enemy_wolf/run_1x10.png | — | P2 | 現有 Run 8 幀 @11fps 達標；狼移速 5.25，建議加快節奏 |
| ART-SP-114 | 腐化狼 enemy_wolf | 普攻爪擊 basic_claw（含 1.2m 短突進） | 動作 | 8 幀／22fps | 512×320／格 | assets/units/enemy_wolf/attack_claw_1x8.png | — | P1 | 現有 Attack 6 幀 |
| ART-SP-115 | 腐化狼 enemy_wolf | 指定飛撲 wolf_pounce 前搖（壓低蓄力） | 動作 | 6 幀／14fps | 512×320／格 | assets/units/enemy_wolf/skill_pounce_windup_1x6.png | — | P0 | 目前播舊 skill_shuttle_slash（6 幀） |
| ART-SP-116 | 腐化狼 enemy_wolf | 指定飛撲 wolf_pounce 滯空 | 動作 | 4 幀／16fps 循環 | 512×320／格 | assets/units/enemy_wolf/skill_pounce_air_1x4.png | — | P0 | 缺 |
| ART-SP-117 | 腐化狼 enemy_wolf | 指定飛撲 wolf_pounce 落地撲咬 | 動作 | 8 幀／20fps | 512×320／格 | assets/units/enemy_wolf/skill_pounce_land_1x8.png | — | P0 | 缺 |
| ART-SP-118 | 腐化狼 enemy_wolf | 爪擊弧 | 特效 | 8 幀／24fps | 256×256／格 | assets/vfx/specials/vfx_enemy_slash_yellow_1x8.png | vfx_enemy_slash_yellow_1x4（4 幀） | P1 | 黃色系 |
| ART-SP-119 | 腐化狼 enemy_wolf | 撲擊落地衝擊 | 特效 | 10 幀／20fps | 384×384 | assets/vfx/specials/vfx_wolf_pounce_land_impact_yellow_1x10.png | vfx_boss_slam_arc_yellow_1x5（5 幀） | P1 | 黃色系 |
| ART-SP-120 | 腐化狼 enemy_wolf | 流血狀態 loop | 特效 | 8 幀／12fps 循環 | 128×128 | assets/vfx/specials/vfx_bleed_loop_1x8.png | 新登記 | P1 | 狀態特效 |
| ART-SP-121 | 腐化狼 enemy_wolf | 吸血回復 | 特效 | 8 幀／16fps | 128×128 | assets/vfx/specials/vfx_wolf_lifesteal_1x8.png | 新登記 | P2 | 紫色系 |

**合計 121 項：P0 35、P1 69、P2 17。**

## 5. 建議製作順序
1. P0：各兵種新招式或招牌技的專屬動作與必要特效，以及取代純色 Mesh 的特效。
2. P1：基礎動作補幀（idle、attack、die）與既有特效補幀。
3. P2：受擊補幀、錦上添花的狀態特效。

## 6. 交付方式
- 單位動作放 `assets/units/<unit_id>/`，特效放 `assets/vfx/specials/`（新資料夾，避免覆蓋現有 gapfill 素材；接線時再由開發端決定是否取代舊檔）。
- 全部打包成一個 zip（建議檔名 `specials_art_01.zip`），保留上述資料夾結構。
- zip 內附 `preview.png`：每個動作與特效一列，逐幀排列並標註需求 ID、幀數與 fps。
- 另附 `manifest.csv`：需求 ID、檔名、幀數、fps、單格尺寸、pivot。
- 美術完成後先交擁有者確認，再由開發端接線；接線屬後續工作，不在本次範圍。
