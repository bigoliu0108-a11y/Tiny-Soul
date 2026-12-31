# Tiny Soul — 單位攻擊／技能特效追蹤表（VFX Tracking）

> 給 antigravity 的合併用文件：以下「〇、原 docs/vfx_todo.md 全文」完整保留現有內容與所有未完成項目，其後新增「一～六」章節。建議直接把「一」之後的章節附加到 docs/vfx_todo.md 末尾。基準版本：repo HEAD 809975d（Godot 4.3）。本文件由美術端產出，未修改 repo。

> **決策（大歐 2026-12-31 17:11）：特效統一用 sprite。** 地面貼花、刀光、投射物、預警圈、狀態特效全部改用美術交付的 sprite 序列幀（#FF00FF 去背、朝 +X、1×N 橫條），不再用程式生成的純色 Mesh、圓盤、扇形或光束暫代。`docs/animation_request_list.md` 第五節「由程式生成、不需美術繪製」的說法作廢，請 antigravity 一併修改。程式只負責生成位置、縮放、旋轉和播放時機（依 hit_frame）。

## 狀態圖例與判定規則

- ✅ 已接線：正式 sprite 特效已由程式生成。
- 🟡 素材已有但未接線：正式素材已交付（多半已匯入 repo），程式目前沒有顯示任何特效。
- 🔴 素材缺少：美術包與 repo 都沒有對應素材。
- ⚠️ 暫代或用錯素材：程式目前以純色 Mesh／圓盤／扇形／光束或 modulate 疊色暫代（素材可能已交付但未接），或身體動畫播錯／借用其他動作。
- 可格擋顏色規則：🟡 黃＝可格擋／招架／看破；🔴 紅＝不可格擋（必閃）。依 DamagePacket.is_counterable()：非直擊不可反制；首領 GROUND_AOE 不可反制；其餘直擊可反制。
- ATTACK_FRAME_TABLE 的 hit_frame 為 0-based；skill_vfx_pairing.json／combo_timing.json 的格數為 1-based。
- 重要現況：assets/vfx/gapfill/ 已匯入 91 條特效，但 scripts/ 內沒有任何引用；enemy_attack_vfx/（敵方黃／紅揮砍、時機圈、首領捶地）尚未匯入 repo。目前唯一接上的 sprite 特效是 assets/vfx/juice/（命中火花、格擋火花、敵方前搖閃星、我方金色揮砍弧、敵方白青揮砍弧）。
- 衝突提醒：docs/animation_request_list.md 第五節寫「地面貼花、動態刀光、投射物／範圍粒子由 Godot 程式生成，不需美術繪製」，與後來交付的 sprite 特效包不一致；本表以 sprite 素材為準追蹤，是否改用 sprite 請使用者決定。

## 一、各狀態統計

| 狀態 | 數量 |
| :--- | ---: |
| ✅ | 10 |
| 🟡 | 11 |
| 🔴 | 8 |
| ⚠️ | 97 |
| 合計 | 126 |

| 分類 | ✅ | 🟡 | 🔴 | ⚠️ | 小計 |
| :--- | ---: | ---: | ---: | ---: | ---: |
| 主角 #0 武士刀 katana | 1 | 2 | 0 | 10 | 13 |
| 主角 #1 權杖+盾 scepter_shield | 1 | 1 | 0 | 7 | 9 |
| 主角 #2 長矛 spear | 1 | 0 | 0 | 7 | 8 |
| 主角 #3 十字弓 crossbow | 1 | 0 | 1 | 13 | 15 |
| 主角 #4 細劍+盾槍 rapier_buckler | 1 | 0 | 0 | 6 | 7 |
| 主角 通用動作 | 1 | 2 | 0 | 4 | 7 |
| 權杖隨從 scepter_guardian / scepter_cleric | 0 | 0 | 0 | 6 | 6 |
| 我方單位 allies | 4 | 3 | 0 | 7 | 14 |
| 敵方單位 enemies | 0 | 0 | 0 | 14 | 14 |
| 首領 boss_stone_slime（雙階段石怪／黏液巨人） | 0 | 0 | 1 | 8 | 9 |
| 投射物與場上物件 summons / projectiles | 0 | 1 | 0 | 10 | 11 |
| 狀態與延伸回饋 VFX（沿用 docs/vfx_todo.md 既有項目） | 0 | 2 | 6 | 5 | 13 |

## 二、逐單位追蹤表

### 主角 #0 武士刀 katana

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V001 | hero/katana | LMB 普攻第 1 段（light_1） | LMB 連按，4 段循環 | katana_attack → hero_katana_attack_1x6.png 6f @10fps；命中 0.10s | swing trail（橫斬弧）＋ hit spark | juice_vfx/vfx_smear_slash_arc_gold_1x4.png; anim/hero/hero_katana_attack_1x6.png; juice_vfx/vfx_hit_spark_light_1x4.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png; assets/vfx/juice/vfx_hit_spark_light_1x4.png | 已切回第 1 段 katana_attack；命中火花 ✅ | ✅ | — | 已完成接線第 5 項（依段數切 attack1/2/3）。 |
| V002 | hero/katana | LMB 普攻第 2 段（light_2） | LMB | katana_attack2 → hero_katana_attack2_1x6.png | swing trail ＋ hit spark | juice_vfx/vfx_smear_slash_arc_gold_1x4.png; anim/hero_combo/hero_katana_attack2_1x6.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png; assets/protagonist/wide/hero_katana_attack2_1x6.png | 已切回第 2 段 katana_attack2 ✅ | ✅ | — | 已完成接線第 5 項。 |
| V003 | hero/katana | LMB 普攻第 3 段（light_3） | LMB | katana_combo → hero_katana_attack3_1x8.png 8f @12fps | swing trail ＋ hit spark | juice_vfx/vfx_smear_slash_arc_gold_1x4.png; anim/hero_combo/hero_katana_attack3_1x8.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png; assets/protagonist/wide/hero_katana_attack3_1x8.png | 同上 | 🟡 | — | 本段動畫正確；缺正式揮砍弧貼圖。 |
| V004 | hero/katana | LMB 普攻第 4 段（light_4，收尾上挑） | LMB | katana_combo → attack3（重複第 3 段） | swing trail（較大、金色）＋ heavy hit spark | juice_vfx/vfx_smear_slash_arc_gold_1x4.png; juice_vfx/vfx_hit_spark_heavy_1x6.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png; assets/vfx/juice/vfx_hit_spark_heavy_1x6.png | 同上；第 4 段扇形顏色改金橘 | ⚠️ | — | ⚠️ 沒有第 4 段專屬動作（combo_timing.json 只定義 attack1~3）。 |
| V005 | hero/katana | RMB 劍切（foresight_cut） | RMB（3 充能） | katana_foresight_cut → hero_katana_skill_foresight_cut_1x6.png 6f @12fps；命中 0.12s | dash dust ＋ swing trail ＋（可選）氣刃環繞 | gapfill/strips/vfx_dust_dash_1x6.png; anim/hero_skills/hero_katana_skill_foresight_cut_1x6.png; gapfill/strips/vfx_katana_qi_blade_orbit_loop_1x6.png | assets/vfx/gapfill/vfx_dust_dash_1x6.png; assets/protagonist/wide/hero_katana_skill_foresight_cut_1x6.png; assets/vfx/gapfill/vfx_katana_qi_blade_orbit_loop_1x6.png | 純色扇形；突進無塵土 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 skill_vfx_pairing：VFX 生成於第 3 格（1-based），塵土錨在腳後。 |
| V006 | hero/katana | 看破成功 FORESIGHT（RMB 劍切／R 居合前 0.35s） | 被可反制攻擊命中時自動 | — | perfect-mechanic flash ＋ 金色圓盤 | juice_vfx/vfx_parry_spark_1x6.png | assets/vfx/juice/vfx_parry_spark_1x6.png | try_intercept_incoming_attack() → interrupt_attacker("FORESIGHT") → CombatJuice.trigger_perfect_mechanic("FORESIGHT")（parry_spark 2x 染色＋Torus 環）✅ | ✅ | — | 另有純色金盤 spawn_temp_vfx_disc。 |
| V007 | hero/katana | 看破自動三段斬（foresight_counter_chain） | 看破成功後自動 | 依序 katana_combo → katana_foresight_cut → katana_big_spin(=iai)；0.12/0.40/0.68s | 三段 swing trail ＋ heavy hit spark | juice_vfx/vfx_smear_slash_arc_gold_1x4.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png | 純色扇形／圓盤（金色） | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V008 | hero/katana | Q 飛燕斬（swallow_slash） | Q | katana_swallow_slash → hero_katana_skill_swallow_slash_1x6.png 6f @12fps；0.08s 起每 0.08s 發一道 | projectile（飛行半月氣刃） | gapfill/strips/vfx_katana_flying_slash_1x4.png; anim/hero_skills/hero_katana_skill_swallow_slash_1x6.png | assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png; assets/protagonist/wide/hero_katana_skill_swallow_slash_1x6.png | _spawn_swallow_wave() 以程式產生半月 ArrayMesh | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 氣刃層數 +1 道；pairing 建議第 3 格從刀身發出、朝 +X。 |
| V009 | hero/katana | E 飛梭斬蓄力（shuttle_charge） | 按住 E 0～2.0s | katana_iai_charge → alias shuttle_slash 第 2–3 格循環 @6fps | 地面指向箭頭（3～10m）＋蓄力氣刃光 | gapfill/strips/vfx_katana_qi_blade_orbit_loop_1x6.png | assets/vfx/gapfill/vfx_katana_qi_blade_orbit_loop_1x6.png | _ensure_shuttle_arrow() 程式 BoxMesh＋三角箭頭 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 蓄力專屬 loop 動作列在 hero_wide_frame_request #1（P1）。 |
| V010 | hero/katana | E 飛梭斬突進＋連鎖斬（shuttle_dash / chain） | 放開 E | katana_shuttle_slash → hero_katana_skill_shuttle_slash_1x6.png | dash dust ＋ 連鎖斬痕 ＋ dash trail | gapfill/strips/vfx_dust_dash_1x6.png; gapfill/strips/vfx_katana_flying_slash_1x4.png; anim/hero_skills/hero_katana_skill_shuttle_slash_1x6.png | assets/vfx/gapfill/vfx_dust_dash_1x6.png; assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png; assets/protagonist/wide/hero_katana_skill_shuttle_slash_1x6.png | 已改播 katana_shuttle_slash ✅ | ✅ | — | 已完成接線第 7 項。 |
| V011 | hero/katana | R 居合單體斬（iai_slash） | R | katana_iai_slash → hero_katana_skill_iai_1x6.png 6f @12fps；命中 0.22s | iai flash（目標身上） | gapfill/strips/vfx_katana_iai_flash_1x6.png; anim/hero_skills/hero_katana_skill_iai_1x6.png | assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png; assets/protagonist/wide/hero_katana_skill_iai_1x6.png | 純色紅色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 pairing：拔刀第 3 格，閃光置於前方目標。 |
| V012 | hero/katana | R 看破歸鞘斬（iai_return_slash） | R 居合 0.35s 內看破成功後自動 | katana_big_spin → iai 橫條 | iai flash ＋ 金色圓盤 | gapfill/strips/vfx_katana_iai_flash_1x6.png | assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png | 純色金色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V013 | hero/katana | 氣刃層數顯示（qi_blade 0～3） | 被動累積 | — | buff aura（繞身氣刃） | gapfill/strips/vfx_katana_qi_blade_orbit_loop_1x6.png | assets/vfx/gapfill/vfx_katana_qi_blade_orbit_loop_1x6.png | 無（只在 HUD） | 🟡 | — |  |

### 主角 #1 權杖+盾 scepter_shield

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V014 | hero/scepter | LMB 聖槌 3 段（light_1~3） | LMB | scepter_attack / scepter_attack2 / scepter_attack3 | swing trail ＋ hit spark | anim/hero_combo/hero_scepter_attack2_1x6.png; anim/hero_combo/hero_scepter_attack3_1x8.png; juice_vfx/vfx_hit_spark_light_1x4.png | assets/protagonist/wide/hero_scepter_attack2_1x6.png; assets/protagonist/wide/hero_scepter_attack3_1x8.png; assets/vfx/juice/vfx_hit_spark_light_1x4.png | 已依段數切 scepter_attack / attack2 / attack3；命中火花 ✅ | ✅ | — | 已完成接線第 6 項。 |
| V015 | hero/scepter | RMB 舉盾（guard） | 按住 RMB | scepter_guard → hero_scepter_skill_guard_1x6.png 6f @10fps | buff aura（前方聖光護罩） | gapfill/strips/vfx_holy_barrier_loop_1x6.png; anim/hero_skills/hero_scepter_skill_guard_1x6.png | assets/vfx/gapfill/vfx_holy_barrier_loop_1x6.png; assets/protagonist/wide/hero_scepter_skill_guard_1x6.png | 無護罩特效 | 🟡 | — | pairing：第 3 格盾舉滿時出現，護罩置中於英雄。 |
| V016 | hero/scepter | 精準格擋 PERFECT GUARD | 舉盾前 0.5s 內被擊 | scepter_guard | perfect-mechanic flash ＋ 3.2m 聖光擊退波 | juice_vfx/vfx_parry_spark_1x6.png; gapfill/strips/vfx_holy_ring_wave_1x6.png | assets/vfx/juice/vfx_parry_spark_1x6.png; assets/vfx/gapfill/vfx_holy_ring_wave_1x6.png | interrupt_attacker("PERFECT GUARD") → trigger_perfect_mechanic("PARRY") ✅；_fire_perfect_guard_holy_wave() 純色 disc＋Torus | ✅ | — | 擊退波本體仍是純色圓環，建議換 vfx_holy_ring_wave_1x6。 |
| V017 | hero/scepter | 常規格擋 GUARD | 舉盾 0.5s 後被擊 | scepter_guard | hit spark（盾面） | gapfill/strips/vfx_shield_guard_barrier_loop_1x6.png | assets/vfx/gapfill/vfx_shield_guard_barrier_loop_1x6.png | 純色淡藍 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V018 | hero/scepter | Q 近衛突襲（q_assault） | Q | scepter_war_cry → alias skill_judgment 第 1–4 格；近衛 leap_slam | 號令光 ＋ 近衛跳砸落地 ＋ 嘲諷標記 ＋ 教士減傷罩 | gapfill/strips/minion_guardian_leap_slam_1x6.png; gapfill/strips/minion_guardian_taunt_mark_loop_1x4.png; gapfill/strips/vfx_holy_barrier_loop_1x6.png | assets/vfx/gapfill/minion_guardian_leap_slam_1x6.png; assets/vfx/gapfill/minion_guardian_taunt_mark_loop_1x4.png; assets/vfx/gapfill/vfx_holy_barrier_loop_1x6.png | 純色 disc（英雄腳下、落點） | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 ⚠️ 近衛 leap_slam 動畫：get_minion_sprite_frames() 沒有載入 leap_slam，會退回 attack（散圖 leap_slam_01~05.png 只在舊 tres 內）。hero_wide_frame_request #5 列為 P0 補 scepter_war_cry。 |
| V019 | hero/scepter | E 雙子聖域／孤軍聖域（e_sanctuary） | E | scepter_sanctuary → skill_judgment 整條 | buff aura（雙 4.5m 地面聖域） | gapfill/strips/minion_cleric_sanctuary_loop_1x6.png | assets/vfx/gapfill/minion_cleric_sanctuary_loop_1x6.png | scepter_minion.set_sanctuary_ring_visible() 純色 Torus | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 教士 cast_aura 同樣未載入新版橫條，退回 attack。 |
| V020 | hero/scepter | R 天降審判導引（r_channel） | 按住 R 最長 1.5s | scepter_prayer → alias skill_judgment 第 3–4 格循環 | AoE telegraph（3.5m 鎖定圈） | gapfill/strips/vfx_holy_judgment_1x8.png | assets/vfx/gapfill/vfx_holy_judgment_1x8.png | _ensure_r_preview_ring() 程式圓環 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V021 | hero/scepter | R 天降審判落地（r_judgment） | 放開 R | scepter_shockwave → skill_judgment 第 4–6 格；命中 0.16s | impact（金色光柱＋衝擊圈） | gapfill/strips/vfx_holy_judgment_1x8.png; anim/hero_skills/hero_scepter_skill_judgment_1x6.png | assets/vfx/gapfill/vfx_holy_judgment_1x8.png; assets/protagonist/wide/hero_scepter_skill_judgment_1x6.png | 純色 disc＋_spawn_judgment_pillar() 程式光柱 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 pairing：第 5 格砸地。 |
| V022 | hero/scepter | 聖光化身（holy_avatar 10s） | 聖光滿 100 後 Q/E/R 或精準格擋 | — | buff aura（全身金光＋4.5m 恢復光環） | gapfill/strips/vfx_holy_avatar_aura_loop_1x6.png | assets/vfx/gapfill/vfx_holy_avatar_aura_loop_1x6.png | _build_avatar_vfx() 程式 Mesh | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |

### 主角 #2 長矛 spear

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V023 | hero/spear | LMB 華爾滋第 1 拍快刺（light_1） | LMB | spear_light → hero_spear_attack_1x8.png 8f @10fps；命中 0.09s | thrust trail ＋ tip spark | gapfill/strips/vfx_spear_beat_spark_1x4.png; anim/hero/hero_spear_attack_1x8.png | assets/vfx/gapfill/vfx_spear_beat_spark_1x4.png | _fire_spear_thrust() 純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V024 | hero/spear | LMB 華爾滋第 2 拍半月橫掃（light_2） | LMB | spear_butt_sweep → alias hero_spear_attack2_1x6.png 6f @9.5fps；命中 0.14s | swing trail（180° 半月） | juice_vfx/vfx_smear_slash_arc_gold_1x4.png; anim/hero_combo/hero_spear_attack2_1x6.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png; assets/protagonist/wide/hero_spear_attack2_1x6.png | 純色扇形 ×2 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V025 | hero/spear | LMB 華爾滋第 3 拍終結長突（light_3） | LMB | spear_finale → alias hero_spear_attack3_1x8.png 8f @9.5fps；命中 0.16s | thrust trail ＋ tip spark | gapfill/strips/vfx_spear_beat_spark_1x4.png; anim/hero_combo/hero_spear_attack3_1x8.png | assets/vfx/gapfill/vfx_spear_beat_spark_1x4.png; assets/protagonist/wide/hero_spear_attack3_1x8.png | 純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V026 | hero/spear | 第 3 拍精準踩拍 STRONG_BEAT | 第 2 拍後精準時機按 LMB | 同 light_3 | perfect-mechanic flash ＋ 矛尖火花 | juice_vfx/vfx_parry_spark_1x6.png; gapfill/strips/vfx_spear_beat_spark_1x4.png | assets/vfx/juice/vfx_parry_spark_1x6.png; assets/vfx/gapfill/vfx_spear_beat_spark_1x4.png | trigger_perfect_mechanic("STRONG_BEAT") ✅；_spawn_beat3_perfect_sparks() 純色 | ✅ | — |  |
| V027 | hero/spear | RMB 柄擊微撤（rmb_sweep）＋強拍補刺 | RMB | spear_butt_sweep（與第 2 拍共用） | swing trail ＋ 擊退衝擊 | gapfill/strips/vfx_shield_bash_impact_1x6.png; anim/hero_combo/hero_spear_attack2_1x6.png | assets/vfx/gapfill/vfx_shield_bash_impact_1x6.png; assets/protagonist/wide/hero_spear_attack2_1x6.png | 純色扇形 | ⚠️ | — | ⚠️ 與第 2 拍共用動作；hero_wide_frame_request #9 P0 要求 RMB 專用 hero_spear_skill_butt_strike_1x6.png。 |
| V028 | hero/spear | Q 疾風三連突（q_flurry）＋強拍裂空矛氣 | Q | spear_double_thrust → alias hero_spear_skill_waltz_1x6.png 6f @11fps；0.10/0.25/0.40s（強拍 +0.54s 矛氣） | thrust trail ×3 ＋ projectile（裂空矛氣） | gapfill/strips/vfx_spear_beat_spark_1x4.png; gapfill/strips/vfx_spear_air_lance_1x6.png | assets/vfx/gapfill/vfx_spear_beat_spark_1x4.png; assets/vfx/gapfill/vfx_spear_air_lance_1x6.png | 純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V029 | hero/spear | E 遊龍突進（e_dash，2～3 段） | E | spear_counter_lunge → hero_spear_skill_dragon_dash_1x6.png 6f @12fps | dash trail ＋ air lance ＋ dust | gapfill/strips/vfx_spear_air_lance_1x6.png; gapfill/strips/vfx_dust_dash_1x6.png; anim/hero_skills/hero_spear_skill_dragon_dash_1x6.png | assets/vfx/gapfill/vfx_spear_air_lance_1x6.png; assets/vfx/gapfill/vfx_dust_dash_1x6.png; assets/protagonist/wide/hero_spear_skill_dragon_dash_1x6.png | 純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V030 | hero/spear | R 旋風大風車（r_whirlwind 3.0s） | R | spear_whirlwind → hero_spear_skill_windmill_loop_1x6.png 6f @14fps loop | buff/AoE（繞身旋風） | gapfill/strips/vfx_spear_whirlwind_loop_1x6.png; anim/hero_skills/hero_spear_skill_windmill_loop_1x6.png | assets/vfx/gapfill/vfx_spear_whirlwind_loop_1x6.png; assets/protagonist/wide/hero_spear_skill_windmill_loop_1x6.png | _fire_r_whirlwind_tick() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |

### 主角 #3 十字弓 crossbow

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V031 | hero/crossbow | LMB 點按 貫穿彈快射（pierce_shot） | LMB 點按 ≤0.25s | xbow_pierce_shot → alias hero_crossbow_attack_1x6.png 6f @10fps | muzzle flash ＋ projectile（弩箭）＋ impact | gapfill/strips/vfx_proj_bolt_1x2.png; anim/hero/hero_crossbow_attack_1x6.png | assets/vfx/gapfill/vfx_proj_bolt_1x2.png | 弩箭為程式 BoxMesh；槍口純色小 disc；命中直接 receive_damage，無命中火花 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 弩箭命中不經 deliver_hit()，所以沒有 hit spark。 |
| V032 | hero/crossbow | LMB 點按 霰彈（shotgun_blast） | LMB 點按（霰彈模式） | xbow_shotgun_blast → hero_crossbow_attack3_1x8.png 8f @12fps | muzzle blast（寬錐白煙） | gapfill/strips/vfx_shotgun_blast_1x4.png; anim/hero_combo/hero_crossbow_attack3_1x8.png | assets/vfx/gapfill/vfx_shotgun_blast_1x4.png; assets/protagonist/wide/hero_crossbow_attack3_1x8.png | 純色扇形 ×2 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V033 | hero/crossbow | LMB 長按瞄準引爆彈（aim_detonator → detonator_shot） | LMB 長按 >0.25s 後放開 | xbow_pierce_shot（瞄準期間停在此動作） | 瞄準線 ＋ 引爆彈 ＋ 鍊金反應爆破 | gapfill/strips/vfx_proj_bolt_1x2.png | assets/vfx/gapfill/vfx_proj_bolt_1x2.png | _ensure_aim_sight() 程式線 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 瞄準 loop 動作列在 hero_wide_frame_request #13（P1）。 |
| V034 | hero/crossbow | 引爆彈鍊金反應：毒＋冰＋火 煉獄崩解 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_chaos_1x8.png | assets/vfx/gapfill/vfx_alchemy_chaos_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V035 | hero/crossbow | 引爆彈鍊金反應：冰＋火 熱脹碎裂 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_frost_fire_1x8.png | assets/vfx/gapfill/vfx_alchemy_frost_fire_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V036 | hero/crossbow | 引爆彈鍊金反應：毒＋火 瘴氣爆燃 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE；之後接 vfx_fire_ground_loop_1x6（餘燼 2.5s） | gapfill/strips/vfx_alchemy_poison_fire_1x8.png; gapfill/strips/vfx_fire_ground_loop_1x6.png | assets/vfx/gapfill/vfx_alchemy_poison_fire_1x8.png; assets/vfx/gapfill/vfx_fire_ground_loop_1x6.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V037 | hero/crossbow | 引爆彈鍊金反應：毒＋冰 凝霜毒結晶 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_poison_frost_1x8.png | assets/vfx/gapfill/vfx_alchemy_poison_frost_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V038 | hero/crossbow | 引爆彈鍊金反應：火 燃燒爆破 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_fire_1x8.png | assets/vfx/gapfill/vfx_alchemy_fire_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V039 | hero/crossbow | 引爆彈鍊金反應：冰 深度凍結 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_frost_1x8.png | assets/vfx/gapfill/vfx_alchemy_frost_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V040 | hero/crossbow | 引爆彈鍊金反應：毒 毒爆＋脆化 | 引爆彈命中帶對應 Debuff 的敵人 | — | impact / AoE | gapfill/strips/vfx_alchemy_poison_1x8.png | assets/vfx/gapfill/vfx_alchemy_poison_1x8.png | _try_trigger_alchemy_reaction() 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V041 | hero/crossbow | RMB 拋投藥瓶（throw_potion 火/毒/冰） | RMB | xbow_throw_potion → hero_crossbow_skill_potion_throw_1x6.png 6f @12fps | projectile（拋物線藥瓶）＋落地爆散 | gapfill/strips/vfx_potion_fly_fire_1x4.png; gapfill/strips/vfx_potion_fly_frost_1x4.png; gapfill/strips/vfx_potion_fly_poison_1x4.png; gapfill/strips/vfx_potion_burst_fire_1x6.png; gapfill/strips/vfx_potion_burst_frost_1x6.png; gapfill/strips/vfx_potion_burst_poison_1x6.png | assets/vfx/gapfill/vfx_potion_fly_fire_1x4.png; assets/vfx/gapfill/vfx_potion_fly_frost_1x4.png; assets/vfx/gapfill/vfx_potion_fly_poison_1x4.png; assets/vfx/gapfill/vfx_potion_burst_fire_1x6.png; assets/vfx/gapfill/vfx_potion_burst_frost_1x6.png; assets/vfx/gapfill/vfx_potion_burst_poison_1x6.png | 藥瓶為程式 SphereMesh；落地純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 pairing：第 3 格離手。 |
| V042 | hero/crossbow | Q / E 切換彈種（貫穿／霰彈） | Q / E | 無專屬動作 | HUD 提示 | — | 否 | 只有文字提示 | 🔴 | — | 非攻擊，僅 UI 回饋；可視需要補小火花。 |
| V043 | hero/crossbow | R 點按 火↔毒／長按 切冰 | R | xbow_switch_flame / xbow_switch_frost → alias skill_reload 第 1–3 格 | 切換小特效（屬性色） | gapfill/strips/vfx_potion_fly_fire_1x4.png | assets/vfx/gapfill/vfx_potion_fly_fire_1x4.png | 只有文字提示 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V044 | hero/crossbow | 手動換彈（manual_reload 2.0s） | 彈匣打空 | xbow_reload → hero_crossbow_skill_reload_1x6.png 6f @10fps loop | 無（pairing 註明無專屬 VFX） | anim/hero_skills/hero_crossbow_skill_reload_1x6.png | assets/protagonist/wide/hero_crossbow_skill_reload_1x6.png | — | ✅ | — |  |
| V045 | hero/crossbow | 翻滾補彈 PERFECT_RELOAD | 翻滾 0.25～0.50s 內按 LMB | xbow_roll_reload → alias hero_dodge_1x6.png | perfect-mechanic flash | juice_vfx/vfx_parry_spark_1x6.png | assets/vfx/juice/vfx_parry_spark_1x6.png | trigger_perfect_mechanic("PERFECT_RELOAD") ✅ | ⚠️ | — | ⚠️ 動作借用翻滾；hero_wide_frame_request #14 P1。 |

### 主角 #4 細劍+盾槍 rapier_buckler

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V046 | hero/rapier | LMB 單點前刺（light_tap_thrust） | LMB 點按 | rapier_combo → hero_rapier_attack_1x6.png 6f @10.5fps | thrust trail ＋ hit spark | gapfill/strips/vfx_spear_beat_spark_1x4.png | assets/vfx/gapfill/vfx_spear_beat_spark_1x4.png | 純色 disc＋純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V047 | hero/rapier | LMB 長按穿身繞背（light_pierce_dash） | LMB 長按 ≥0.24s | rapier_feint_step → hero_rapier_attack2_1x6.png 6f @12fps | dash trail ＋ 背刺斬痕 | gapfill/strips/vfx_dust_dash_1x6.png; gapfill/strips/vfx_shadow_slash_1x4.png | assets/vfx/gapfill/vfx_dust_dash_1x6.png; assets/vfx/gapfill/vfx_shadow_slash_1x4.png | 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V048 | hero/rapier | RMB 精準招架（rmb_parry） | RMB | rapier_parry → alias hero_guard_stance_1x4.png 4f @14fps | 招架架勢光 | juice_vfx/hero_parry_success_1x6.png | assets/protagonist/wide/hero_parry_success_1x6.png | 純色 disc | ⚠️ | — | ⚠️ 借用武士刀架勢；hero_wide_frame_request #19 P0 要求 hero_rapier_skill_parry_1x4.png。 |
| V049 | hero/rapier | 精準招架成功 PARRY＋繞背滑步 | 招架窗 0.5s 內被擊 | 成功後 rmb_parry_slide → rapier_feint_step | perfect-mechanic flash ＋ 迷你黑煙 | juice_vfx/vfx_parry_spark_1x6.png; gapfill/strips/vfx_smoke_cloud_loop_1x6.png | assets/vfx/juice/vfx_parry_spark_1x6.png; assets/vfx/gapfill/vfx_smoke_cloud_loop_1x6.png | interrupt_attacker("PARRY +20耐") → trigger_perfect_mechanic("PARRY") ✅；煙霧為程式 Cylinder＋Torus | ✅ | — |  |
| V050 | hero/rapier | Q 黑火藥煙霧彈（q_smoke） | Q（2 充能） | rapier_powder_scatter → hero_rapier_skill_smoke_1x6.png 6f @12fps | 拋擲軌跡 ＋ 煙霧圈 loop（3.2m、4.0s） | gapfill/strips/vfx_smoke_cloud_loop_1x6.png; anim/hero_skills/hero_rapier_skill_smoke_1x6.png | assets/vfx/gapfill/vfx_smoke_cloud_loop_1x6.png; assets/protagonist/wide/hero_rapier_skill_smoke_1x6.png | _spawn_smoke_zone() 程式 Cylinder＋Torus＋球 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 pairing：第 4 格離手。 |
| V051 | hero/rapier | E 原地響指・連鎖爆破（e_snap） | E | rapier_gun_blast → hero_rapier_skill_snap_1x6.png 6f @12fps | impact（目標身上爆破）＋連鎖導線 | gapfill/strips/vfx_snap_blast_1x6.png; anim/hero_skills/hero_rapier_skill_snap_1x6.png | assets/vfx/gapfill/vfx_snap_blast_1x6.png; assets/protagonist/wide/hero_rapier_skill_snap_1x6.png | 純色 disc／beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 pairing：第 3 格響指，爆破置於被標記目標。 |
| V052 | hero/rapier | R 暗影圓舞曲（r_shadow_waltz） | R | rapier_shadow_waltz → hero_rapier_skill_shadow_waltz_1x6.png | 殘影 ＋ 暗影斬痕 ＋ 起手環 | gapfill/strips/vfx_shadow_slash_1x4.png; anim/hero_skills/hero_rapier_skill_shadow_waltz_1x6.png | assets/vfx/gapfill/vfx_shadow_slash_1x4.png; assets/protagonist/wide/hero_rapier_skill_shadow_waltz_1x6.png | 已改播 rapier_shadow_waltz ✅ | ✅ | — | 已完成接線第 8 項。 |

### 主角 通用動作

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V053 | hero | 通用精準格擋 PARRY | 任意武器按 RMB 後 0.2s 內被擊 | — | perfect-mechanic flash | juice_vfx/vfx_parry_spark_1x6.png; juice_vfx/hero_parry_success_1x6.png | assets/vfx/juice/vfx_parry_spark_1x6.png; assets/protagonist/wide/hero_parry_success_1x6.png | hero_controller.receive_damage() → trigger_perfect_mechanic("PARRY") ✅ | ✅ | — | hero_parry_success / parry_counter 動作已載入，但沒有程式播放。 |
| V054 | hero | 翻滾 dodge | Space | dodge → hero_dodge_1x6.png | dust | gapfill/strips/vfx_dust_dash_1x6.png | assets/vfx/gapfill/vfx_dust_dash_1x6.png | 無 | 🟡 | — |  |
| V055 | hero | 喝藥 use_potion | 藥水鍵 | use_potion → hero_use_potion_1x6.png | buff（腳底綠光） | gapfill/strips/vfx_heal_potion_sparkle_1x6.png | assets/vfx/gapfill/vfx_heal_potion_sparkle_1x6.png | 無 | 🟡 | — |  |
| V056 | hero | 受擊 hurt | 被擊中 | hurt → hero_hurt_1x3.png | hit flash | gapfill/strips/vfx_hit_flash_white_1x4.png | assets/vfx/gapfill/vfx_hit_flash_white_1x4.png | 程式 modulate 閃白 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V057 | hero | 暈眩 stunned | 暈眩值滿 | stunned → hero_stunned_loop_1x4.png | 頭頂星星 | gapfill/strips/vfx_stun_stars_loop_1x6.png | assets/vfx/gapfill/vfx_stun_stars_loop_1x6.png | modulate 疊色 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 同 docs/vfx_todo.md stun。 |
| V058 | hero | 冰凍 frozen | 冰凍狀態 | frozen → hero_frozen_1x3.png | 冰塊外殼 ＋ 解除碎裂 | gapfill/strips/vfx_freeze_block_loop_1x4.png; gapfill/strips/vfx_ice_shatter_1x6.png | assets/vfx/gapfill/vfx_freeze_block_loop_1x4.png; assets/vfx/gapfill/vfx_ice_shatter_1x6.png | modulate 疊色 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 同 docs/vfx_todo.md freeze。 |
| V059 | hero | RTS 絕對命令 rts_command | RTS 按住 C | rts_command → alias hero_guard_stance_1x4.png | 地面標記 | gapfill/strips/vfx_rts_command_marker_1x4.png | assets/vfx/gapfill/vfx_rts_command_marker_1x4.png | 程式預覽圈 | ⚠️ | — | ⚠️ hero_wide_frame_request #21 P0。 |

### 權杖隨從 scepter_guardian / scepter_cleric

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V060 | scepter_guardian | 普攻敲擊 | AI | attack → assets/minions/scepter_guardian/Attack.png 6f @11fps；表 scepter_guardian__attack hit_frame 2 | hit spark | juice_vfx/vfx_hit_spark_light_1x4.png | assets/vfx/juice/vfx_hit_spark_light_1x4.png | 純色 disc；隨從傷害不經 deliver_hit()，無火花 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 隨從不走 ATTACK_FRAME_TABLE 幀驅動。 |
| V061 | scepter_guardian | Q 跳砸嘲諷（leap_slam） | 英雄 Q | leap_slam（未載入 → 退回 attack） | impact ＋ 嘲諷標記 loop | gapfill/strips/minion_guardian_leap_slam_1x6.png; gapfill/strips/minion_guardian_taunt_mark_loop_1x4.png; assets/minions/scepter_guardian/leap_slam_01.png | assets/vfx/gapfill/minion_guardian_leap_slam_1x6.png; assets/vfx/gapfill/minion_guardian_taunt_mark_loop_1x4.png; assets/minions/scepter_guardian/leap_slam_01.png | 純色 disc | ⚠️ | — | ⚠️ leap_slam 未加入 get_minion_sprite_frames()；散圖存在於 repo。 |
| V062 | scepter_guardian | 化身期普攻附 1.8m 震波 | 聖光化身中普攻 | attack | AoE 震波 | gapfill/strips/minion_cleric_shockwave_1x5.png | assets/vfx/gapfill/minion_cleric_shockwave_1x5.png | 純色 disc | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V063 | scepter_cleric | 普攻震波 | AI | attack → assets/minions/scepter_cleric/Attack.png 6f @11fps；表 hit_frame 2 | shockwave ＋ 光束 | gapfill/strips/minion_cleric_shockwave_1x5.png | assets/vfx/gapfill/minion_cleric_shockwave_1x5.png | 純色 beam | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V064 | scepter_cleric | Q 減傷罩（cleric_shield 3s） | 英雄 Q | cast_aura（未載入 → 退回 attack） | buff aura（護罩） | gapfill/strips/vfx_holy_barrier_loop_1x6.png | assets/vfx/gapfill/vfx_holy_barrier_loop_1x6.png | 無（只有狀態） | ⚠️ | — | ⚠️ cast_aura 未載入；散圖 cast_aura_01~04.png 與 skill_heal.png 在 repo。 |
| V065 | scepter_cleric | E 雙子聖域 | 英雄 E | cast_aura（未載入） | 地面聖域 loop | gapfill/strips/minion_cleric_sanctuary_loop_1x6.png | assets/vfx/gapfill/minion_cleric_sanctuary_loop_1x6.png | 純色 Torus | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |

### 我方單位 allies

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V066 | ally_spearman | 普攻突刺 | AI | attack → assets/units/ally_spearman/Attack.png 6f @11fps；hit_frame 2；vfx_type slash | thrust trail ＋ hit spark | gapfill/strips/minion_spearman_basic_thrust_1x4.png; juice_vfx/vfx_smear_slash_arc_gold_1x4.png | assets/vfx/gapfill/minion_spearman_basic_thrust_1x4.png; assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png | hit_frame 時 spawn_vfx_slot(vfx_smear_gold) ✅（通用金色弧，非專屬槍芒） | ✅ | — | 專屬 minion_spearman_basic_thrust_1x4 在 repo 未接；AI 命中沒有 hit spark。 |
| V067 | ally_archer | 普攻射箭 | AI | attack 6f @11fps；hit_frame 2（生成箭） | projectile（箭）＋ impact | gapfill/strips/vfx_proj_arrow_1x2.png; gapfill/strips/minion_archer_arrow_impact_1x4.png | assets/vfx/gapfill/vfx_proj_arrow_1x2.png; assets/vfx/gapfill/minion_archer_arrow_impact_1x4.png | AiProjectile.spawn_arrow() 用 assets/units/blue_archer/Arrow.png；無命中特效 | 🟡 | — |  |
| V068 | ally_archer | 治療牧師治療脈衝（drop_ally_priest，弓兵模板） | 每 2.0s | — | heal ring 4.8m | gapfill/strips/vfx_holy_ring_wave_1x6.png | assets/vfx/gapfill/vfx_holy_ring_wave_1x6.png | _spawn_healer_pulse_vfx() 純色 Torus | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 牧師沿用弓兵外觀。 |
| V069 | ally_shield | 普攻揮劍 | AI | attack 6f @11fps；hit_frame 2；slash | swing trail | juice_vfx/vfx_smear_slash_arc_gold_1x4.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png | spawn_vfx_slot(vfx_smear_gold) ✅ | ✅ | — |  |
| V070 | ally_shield | 舉盾（raise_shield 2.8s） | AI | 無（_resolve_attack_anim_name 有對應 skill_shield_raise，但舉盾不進動作流程） | 前方護罩 loop | gapfill/strips/minion_ally_shield_guard_barrier_loop_1x6.png; assets/units/ally_shield/skill_shield_raise.png | assets/vfx/gapfill/minion_ally_shield_guard_barrier_loop_1x6.png; assets/units/ally_shield/skill_shield_raise.png | 無視覺 | ⚠️ | — | ⚠️ skill_shield_raise.png 在 repo 但沒有播放。 |
| V071 | ally_shield | 盾擊（shield_bash） | AI | skill_shield_bash 6f @11fps；hit_frame 2 | impact | gapfill/strips/vfx_shield_bash_impact_1x6.png; assets/units/ally_shield/skill_shield_bash.png | assets/vfx/gapfill/vfx_shield_bash_impact_1x6.png; assets/units/ally_shield/skill_shield_bash.png | hit_frame 金色 smear ✅（非盾擊衝擊） | 🟡 | — |  |
| V072 | ally_assassin | 普攻雙刀 | AI | attack 6f @11fps；hit_frame 2 | swing trail | juice_vfx/vfx_smear_slash_arc_gold_1x4.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png | spawn_vfx_slot(vfx_smear_gold) ✅ | ✅ | — |  |
| V073 | ally_assassin | 偷襲突襲（ambush） | AI（目標為遠程） | skill_ambush 6f @11fps；hit_frame 3 | 瞬移軌跡 ＋ 落點交叉斬 | gapfill/strips/vfx_assassin_shadowstep_puff_1x6.png; gapfill/strips/minion_assassin_ambush_cross_slash_1x5.png; assets/units/ally_assassin/skill_ambush.png | assets/vfx/gapfill/vfx_assassin_shadowstep_puff_1x6.png; assets/vfx/gapfill/minion_assassin_ambush_cross_slash_1x5.png; assets/units/ally_assassin/skill_ambush.png | _spawn_shadow_blink_trail() 純色青白 BoxMesh；落點金色 smear | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V074 | ally_assassin | 被動影步閃避（shadow_dodge 30%） | 被擊中時擲骰 | skill_shadowstep（未播放） | 閃避殘影 | gapfill/strips/minion_assassin_shadow_dodge_1x4.png; assets/units/ally_assassin/skill_shadowstep.png | assets/vfx/gapfill/minion_assassin_shadow_dodge_1x4.png; assets/units/ally_assassin/skill_shadowstep.png | 只跳 DODGE 小字 | ⚠️ | — | ⚠️ 閃避動作未播放。 |
| V075 | ally_cavalry | 普攻 | AI | attack 6f @11fps；hit_frame 3 | swing trail | juice_vfx/vfx_smear_slash_arc_gold_1x4.png | assets/vfx/juice/vfx_smear_slash_arc_gold_1x4.png | spawn_vfx_slot(vfx_smear_gold) ✅ | ✅ | — |  |
| V076 | ally_cavalry | 衝鋒（charge） | AI（距離 1.5～7.5m） | skill_charge 6f @11fps（非幀驅動） | 路線預警 ＋ 衝鋒塵土 ＋ 撞擊 | gapfill/strips/vfx_cavalry_charge_dust_trail_1x8.png; gapfill/strips/minion_cavalry_charge_impact_1x5.png; assets/units/ally_cavalry/skill_charge.png | assets/vfx/gapfill/vfx_cavalry_charge_dust_trail_1x8.png; assets/vfx/gapfill/minion_cavalry_charge_impact_1x5.png; assets/units/ally_cavalry/skill_charge.png | _spawn_charge_indicator() 純色藍條；無塵土、無撞擊特效 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V077 | ally_cavalry | 突圍（breakthrough） | AI | skill_breakout 6f @11fps；hit_frame 2 | swing trail ＋ 加速 loop | gapfill/strips/minion_cavalry_breakthrough_speed_loop_1x6.png; assets/units/ally_cavalry/skill_breakout.png | assets/vfx/gapfill/minion_cavalry_breakthrough_speed_loop_1x6.png; assets/units/ally_cavalry/skill_breakout.png | 金色 smear ✅；加速無特效 | 🟡 | — |  |
| V078 | ally_holy_mage | 普攻聖光彈 | AI | attack 6f @11fps；hit_frame 2 | projectile（青色聖光彈）＋ impact | gapfill/strips/minion_holy_mage_orb_fly_1x4.png; gapfill/strips/minion_holy_mage_orb_impact_1x4.png | assets/vfx/gapfill/minion_holy_mage_orb_fly_1x4.png; assets/vfx/gapfill/minion_holy_mage_orb_impact_1x4.png | spawn_magic_orb() 程式球體（青色）；無命中特效 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V079 | ally_holy_mage | 聖焰光束（holy_flame_beam 4.0s） | AI | skill_beam_cast 6f @11fps loop | beam 段 ＋ 噴口 ＋ 每跳命中 ＋ 破甲標記 | gapfill/strips/minion_holy_mage_flame_beam_loop_1x6.png; gapfill/strips/minion_holy_mage_flame_beam_muzzle_loop_1x4.png; gapfill/strips/minion_holy_mage_flame_beam_hit_1x4.png; gapfill/strips/minion_holy_mage_armor_break_loop_1x6.png | assets/vfx/gapfill/minion_holy_mage_flame_beam_loop_1x6.png; assets/vfx/gapfill/minion_holy_mage_flame_beam_muzzle_loop_1x4.png; assets/vfx/gapfill/minion_holy_mage_flame_beam_hit_1x4.png; assets/vfx/gapfill/minion_holy_mage_armor_break_loop_1x6.png | _build_holy_flame_beam_vfx() 程式 BoxMesh（青外金芯） | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |

### 敵方單位 enemies

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V080 | enemy_villager | 普攻 | AI | attack 6f @11fps；hit_frame 2；slash | swing trail（黃）＋ 前搖閃星 | enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png; juice_vfx/vfx_enemy_glint_white_1x4.png | assets/vfx/juice/vfx_enemy_glint_white_1x4.png | hit_frame 時 vfx_smear_cyan（白青弧）；停格時黃色 glint＋時機圈 | ⚠️ | 🟡 黃（可格擋） | ⚠️ 敵方揮砍用白青色 smear，不符合黃＝可格擋規則；黃色揮砍條未進 repo。 |
| V081 | enemy_villager | 撲擊（pounce） | AI（距離 1.8～4.5m） | attack2（不存在 → 退回 attack）；非幀驅動，前搖 0.45～0.5s | 撲擊殘線（黃） | enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png; gapfill/strips/minion_enemy_villager_pounce_1x5.png | assets/vfx/gapfill/minion_enemy_villager_pounce_1x5.png | 前搖黃色 glint；撲擊本身無軌跡 | ⚠️ | 🟡 黃（可格擋） | ⚠️ _start_dash_attack() 播不存在的 attack2。 |
| V082 | enemy_plant | 普攻紫色法球 | AI | attack 6f @11fps；hit_frame 2 | projectile ＋ impact ＋ 前搖倒數環 | gapfill/strips/vfx_proj_corrupt_orb_1x4.png; gapfill/strips/minion_enemy_plant_orb_impact_1x4.png; enemy_attack_vfx/vfx_enemy_timing_ring_yellow_1x6.png | assets/vfx/gapfill/vfx_proj_corrupt_orb_1x4.png; assets/vfx/gapfill/minion_enemy_plant_orb_impact_1x4.png | 程式紫色球體；黃色 glint＋時機圈（程式 Torus） | ⚠️ | 🟡 黃（可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 藤鞭 vfx_enemy_plant_whip_yellow_1x5 目前程式無對應近戰招式。 |
| V083 | enemy_shield | 普攻盾推 | AI | attack 6f @11fps；hit_frame 2；slash | swing trail（黃） | enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png | 否 | vfx_smear_cyan | ⚠️ | 🟡 黃（可格擋） |  |
| V084 | enemy_shield | 舉盾（raise_shield） | AI | 無（skill_corrupt_guard 未播放） | 前方護罩 loop | gapfill/strips/minion_enemy_shield_guard_barrier_loop_1x6.png; assets/units/enemy_shield/skill_corrupt_guard.png | assets/vfx/gapfill/minion_enemy_shield_guard_barrier_loop_1x6.png; assets/units/enemy_shield/skill_corrupt_guard.png | 無視覺 | ⚠️ | — | ⚠️ 舉盾動作未播放。 |
| V085 | enemy_shield | 盾衝（shield_slam） | AI（距離 1.5～5.5m） | skill_shield_slam 6f @11fps（非幀驅動） | 路線預警 ＋ 撞擊（表列 counterable=true） | gapfill/strips/minion_enemy_shield_slam_impact_1x6.png; enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png; assets/units/enemy_shield/skill_shield_slam.png | assets/vfx/gapfill/minion_enemy_shield_slam_impact_1x6.png; assets/units/enemy_shield/skill_shield_slam.png | 純色紅條路線；前搖黃色 glint | ⚠️ | 🟡 黃（可格擋）（ATTACK_FRAME_TABLE counterable=true） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 enemy_attack_vfx README 原建議紅色，但表內 counterable=true，依規則應為黃。 |
| V086 | enemy_shield | 腐化光環（corrupt_aura 2.6m） | 被動常駐 | — | 地面光環 loop | gapfill/strips/vfx_corrupt_aura_ground_loop_1x6.png | assets/vfx/gapfill/vfx_corrupt_aura_ground_loop_1x6.png | _build_corrupt_aura_if_needed() 程式 Cylinder＋Torus | ⚠️ | 🔴 紅（不可格擋）（DoT 不可反制） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V087 | enemy_lancer | 普攻突刺 | AI | attack 6f @11fps；hit_frame 2；slash | thrust trail（黃） | enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png; gapfill/strips/minion_enemy_lancer_primary_stab_1x4.png | assets/vfx/gapfill/minion_enemy_lancer_primary_stab_1x4.png | vfx_smear_cyan | ⚠️ | 🟡 黃（可格擋） |  |
| V088 | enemy_lancer | 貫穿尖刺（pierce_spike） | AI | skill_stab_spike_burst 6f @11fps；hit_frame 1 | 主目標命中 ＋ 背後出口扇形爆裂 ＋ 骨刺飛行 ×4 ＋ 骨刺命中 | gapfill/strips/minion_enemy_lancer_primary_stab_1x4.png; gapfill/strips/minion_enemy_lancer_rear_fan_burst_1x5.png; gapfill/strips/minion_enemy_lancer_bone_spike_fly_1x4.png; gapfill/strips/minion_enemy_lancer_bone_spike_impact_1x4.png | assets/vfx/gapfill/minion_enemy_lancer_primary_stab_1x4.png; assets/vfx/gapfill/minion_enemy_lancer_rear_fan_burst_1x5.png; assets/vfx/gapfill/minion_enemy_lancer_bone_spike_fly_1x4.png; assets/vfx/gapfill/minion_enemy_lancer_bone_spike_impact_1x4.png | hit_frame 青色 smear；_spawn_pierce_exit_burst_vfx() 純色綠環；骨刺為程式 Mesh | ⚠️ | 🟡 黃（可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V089 | enemy_mage | 普攻法球（basic_orb 0.28x） | AI | attack 6f @11fps；hit_frame 2 | projectile ＋ impact | gapfill/strips/vfx_proj_corrupt_orb_1x4.png; gapfill/strips/minion_enemy_mage_basic_orb_impact_1x4.png | assets/vfx/gapfill/vfx_proj_corrupt_orb_1x4.png; assets/vfx/gapfill/minion_enemy_mage_basic_orb_impact_1x4.png | 程式紫色球體 | ⚠️ | 🟡 黃（可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V090 | enemy_mage | 腐化爆裂球（corrupt_burst_proj） | AI | skill_corrupt_burst 6f @11fps；hit_frame 2 | projectile ＋ 命中爆散 ＋ 腐化池 loop | gapfill/strips/minion_enemy_mage_corrupt_burst_orb_fly_1x4.png; gapfill/strips/minion_enemy_mage_corrupt_burst_impact_1x6.png; gapfill/strips/vfx_corrupt_pool_loop_1x6.png | assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_orb_fly_1x4.png; assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_impact_1x6.png; assets/vfx/gapfill/vfx_corrupt_pool_loop_1x6.png | 程式紫紅球體；池為 GroundAoeWarning 程式圓盤 | ⚠️ | 🟡 黃（可格擋）（直擊投射物）／池 DoT 不可反制 | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V091 | enemy_mage | 腐化增幅（corrupt_empower） | AI | 無（對應 empower 才會播 skill_empower，實際 act 名未進入動作） | buff aura | gapfill/strips/vfx_corrupt_empower_aura_loop_1x6.png; assets/units/enemy_mage/skill_empower.png | assets/vfx/gapfill/vfx_corrupt_empower_aura_loop_1x6.png; assets/units/enemy_mage/skill_empower.png | _cast_aoe_buff() 無視覺、無動作 | ⚠️ | — | ⚠️ skill_empower.png 在 repo 但未播放。 |
| V092 | enemy_wolf | 普攻順劈（basic_claw） | AI | attack 6f @11fps；hit_frame 2；slash | 爪擊弧（黃） | gapfill/strips/minion_enemy_wolf_claw_cleave_1x5.png; enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png | assets/vfx/gapfill/minion_enemy_wolf_claw_cleave_1x5.png | _spawn_wolf_cleave_vfx() 程式 7 段橘紅方塊＋青色 smear | ⚠️ | 🟡 黃（可格擋） |  |
| V093 | enemy_wolf | 武士穿梭斬（wolf_shuttle_slash） | AI（距離 1.2～7.0m） | skill_shuttle_slash 6f @11fps（非幀驅動） | 路線預警 ＋ 穿梭斬痕 | gapfill/strips/minion_enemy_wolf_shuttle_slash_1x6.png; enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png; assets/units/enemy_wolf/skill_shuttle_slash.png | assets/vfx/gapfill/minion_enemy_wolf_shuttle_slash_1x6.png; assets/units/enemy_wolf/skill_shuttle_slash.png | 純色紅條路線；前搖黃色 glint | ⚠️ | 🟡 黃（可格擋）（直擊近戰，可反制） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 README 原建議紅色；依程式 is_counterable() 直擊可反制，故列黃。 |

### 首領 boss_stone_slime（雙階段石怪／黏液巨人）

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V094 | boss_stone_slime | P1/P2 普攻 | AI | P1 attack→p1_slam 6f @10fps；P2 p2_attack 6f @11fps；hit_frame 3 / 2 | 揮擊弧 | enemy_attack_vfx/vfx_boss_slam_arc_yellow_1x5.png; enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png | 否 | hit_frame 青色 smear；黃色 glint＋時機圈 | ⚠️ | 🟡 黃（可格擋）（P1）／P2 表列 counterable=false → 應為紅 | ⚠️ P2 普攻 counterable=false 但揮砍仍是青色，且沒有紅色版本可區分。 |
| V095 | boss_stone_slime | 技能 1：135° 捶地噴石（stone_slam_spray） | AI，≤5.8m | p1_slam 6f @10fps；hit_frame 3 | 黃色扇形預警 ＋ 拳風弧 ＋ 捶地衝擊 ＋ 噴石 | enemy_attack_vfx/vfx_boss_slam_arc_yellow_1x5.png; gapfill/strips/vfx_telegraph_cone_red_1x6.png; gapfill/strips/vfx_dust_landing_1x6.png | assets/vfx/gapfill/vfx_telegraph_cone_red_1x6.png; assets/vfx/gapfill/vfx_dust_landing_1x6.png | 程式扇形預警（黃）；_spawn_burst_ring() 純色環 | ⚠️ | 🟡 黃（可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 docs/vfx_todo BOSS-VFX-02。 |
| V096 | boss_stone_slime | 技能 2：巨石投擲（boulder_throw） | AI，鎖定最遠我方 | p1_throw 6f @10fps；hit_frame 3（脫手） | 紅色落點預警 ＋ 巨石飛行 ＋ 落地塵爆 | gapfill/strips/vfx_telegraph_circle_red_1x8.png; gapfill/strips/vfx_dust_landing_1x6.png | assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png; assets/vfx/gapfill/vfx_dust_landing_1x6.png | 程式圓形預警；巨石為 DestructibleStone；落地純色環 | ⚠️ | 🔴 紅（不可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-03。 |
| V097 | boss_stone_slime | 技能 3：跳躍重壓（leap_crush） | AI，2.2～11.5m | p1_leap 6f @10fps；第 2 格起跳、hit_frame 4 落地 | 紅色落點預警 ＋ 落地重砸 | enemy_attack_vfx/vfx_boss_slam_heavy_red_1x6.png; gapfill/strips/vfx_telegraph_circle_red_1x8.png | assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png | 程式紅色預警圈；落地純色紅環 | ⚠️ | 🔴 紅（不可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-04。 |
| V098 | boss_stone_slime | 技能 4：吼叫引爆（roar_detonate） | AI，18m 內 ≥2 顆石頭 | p1_roar 6f @10fps；hit_frame 2 | 18m 聲波環 ＋ 石頭倒數警示 | gapfill/strips/vfx_rock_warning_pulse_1x6.png | assets/vfx/gapfill/vfx_rock_warning_pulse_1x6.png | 純色橘紅環；石頭 modulate 閃爍 | ⚠️ | 🔴 紅（不可格擋）（引爆為 GROUND_AOE 首領） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-05。 |
| V099 | boss_stone_slime | 技能 5：白絲黏液牽引（slime_spray，P2） | AI，≤9.5m | p2_slime_spray 6f @10fps；hit_frame 2 | 扇形預警 ＋ 黏液噴射 ＋ 落地濺射 ＋ 黏液池 | gapfill/strips/vfx_slime_glob_fly_1x4.png; gapfill/strips/vfx_slime_splat_1x6.png | assets/vfx/gapfill/vfx_slime_glob_fly_1x4.png; assets/vfx/gapfill/vfx_slime_splat_1x6.png | 程式白色扇形預警；SlimePool 程式 Cylinder＋Torus | ⚠️ | 🔴 紅（不可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-06。 |
| V100 | boss_stone_slime | 技能 6：黏液吞噬（slime_devour，P2） | AI，16m 內有石頭 | p2_devour 6f @8fps loop | 白絲牽引光束 ＋ 完成爆裂 | gapfill/strips/vfx_slime_splat_1x6.png | assets/vfx/gapfill/vfx_slime_splat_1x6.png | _update_devour_beams() 純色白方條；完成純色環 | ⚠️ | 🔴 紅（不可格擋） | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-07。 |
| V101 | boss_stone_slime | P1→P2 階段轉換 | HP ≤ 50% | phase2_shatter 6f @9fps | 石殼崩解 ＋ 黏液爆發 | gapfill/strips/vfx_slime_splat_1x6.png | assets/vfx/gapfill/vfx_slime_splat_1x6.png | 純色白環＋文字 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 BOSS-VFX-01；外觀異常另列。 |
| V102 | boss_warden | 腐化守將（placeholder 首領）普攻／heavy_cleave／shield_charge／ground_slam／corrupt_command | AI／除錯投放 | 無 sprite（visual_mode = placeholder，3D 膠囊暫代） | 全部 | — | 否 | 程式暫代模型 | 🔴 | ground_slam 紅（首領 GROUND_AOE 不可反制）；其餘黃 | Phase 5 前的舊首領，仍可從除錯面板投放；沒有任何正式美術。 |

### 投射物與場上物件 summons / projectiles

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V103 | proj_arrow | 弓兵箭矢 | ally_archer 普攻 | — | projectile ＋ impact | gapfill/strips/vfx_proj_arrow_1x2.png; gapfill/strips/minion_archer_arrow_impact_1x4.png | assets/vfx/gapfill/vfx_proj_arrow_1x2.png; assets/vfx/gapfill/minion_archer_arrow_impact_1x4.png | 已接線 vfx_proj_arrow_1x2 ＋ minion_archer_arrow_impact_1x4 ✅ | ✅ | — | 已完成接線第 14 項。 |
| V104 | proj_orb | 法球（聖焰法師／腐化植物／腐化術士） | 普攻 | — | projectile ＋ impact | gapfill/strips/minion_holy_mage_orb_fly_1x4.png; gapfill/strips/vfx_proj_corrupt_orb_1x4.png | assets/vfx/gapfill/minion_holy_mage_orb_fly_1x4.png; assets/vfx/gapfill/vfx_proj_corrupt_orb_1x4.png | 已接線聖光／腐化法球與命中 sprite ✅ | ✅ | — | 已完成接線第 14 項。 |
| V105 | proj_bone_spike | 腐化刺兵骨刺 | pierce_spike | — | projectile ＋ impact | gapfill/strips/minion_enemy_lancer_bone_spike_fly_1x4.png; gapfill/strips/minion_enemy_lancer_bone_spike_impact_1x4.png | assets/vfx/gapfill/minion_enemy_lancer_bone_spike_fly_1x4.png; assets/vfx/gapfill/minion_enemy_lancer_bone_spike_impact_1x4.png | 已接線骨刺飛行與命中 sprite ✅ | ✅ | 🟡 黃（可格擋） | 已完成接線第 14 項。 |
| V106 | proj_corrupt_burst | 腐化爆裂球 | enemy_mage corrupt_burst | — | projectile ＋ impact ＋ 池 | gapfill/strips/minion_enemy_mage_corrupt_burst_orb_fly_1x4.png; gapfill/strips/minion_enemy_mage_corrupt_burst_impact_1x6.png | assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_orb_fly_1x4.png; assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_impact_1x6.png | 已接線爆裂球與爆散 sprite ✅ | ✅ | — | 已完成接線第 14 項。 |
| V107 | proj_crossbow_bolt | 十字弓弩箭／引爆彈 | 主角 | — | projectile | gapfill/strips/vfx_proj_bolt_1x2.png | assets/vfx/gapfill/vfx_proj_bolt_1x2.png | 程式 BoxMesh | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V108 | proj_flask | 十字弓藥瓶 | 主角 RMB | — | projectile ＋ 落地爆散 | gapfill/strips/vfx_potion_fly_fire_1x4.png; gapfill/strips/vfx_potion_burst_fire_1x6.png | assets/vfx/gapfill/vfx_potion_fly_fire_1x4.png; assets/vfx/gapfill/vfx_potion_burst_fire_1x6.png | 程式 SphereMesh | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V109 | proj_swallow_wave | 武士刀飛燕斬氣刃 | 主角 Q | — | projectile | gapfill/strips/vfx_katana_flying_slash_1x4.png | assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png | 程式半月 Mesh | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V110 | destructible_stone | 可破壞石頭：落地／我方破石 HoT／吼叫引爆 | 首領技能 | 3 態貼圖 prop_stone_*_states.png | 落地塵 ＋ 破石碎裂＋綠光 ＋ 警示脈衝 ＋ 爆炸 | gapfill/strips/vfx_dust_landing_1x6.png; gapfill/strips/vfx_rock_warning_pulse_1x6.png; enemy_attack_vfx/vfx_boss_slam_heavy_red_1x6.png | assets/vfx/gapfill/vfx_dust_landing_1x6.png; assets/vfx/gapfill/vfx_rock_warning_pulse_1x6.png | 已接線落地塵與警示脈衝 sprite ✅ | ✅ | 🔴 紅（不可格擋）（引爆／巨石落地） | 已完成接線第 15 項。 |
| V111 | slime_pool | 白絲黏液池（SlimePool） | 技能 5／爆石 | — | 地面冒泡黏液 loop | gapfill/strips/vfx_slime_splat_1x6.png | assets/vfx/gapfill/vfx_slime_splat_1x6.png | 已改用 vfx_slime_splat_1x6 Sprite3D 循環 ✅ | ✅ | 🔴 紅（不可格擋）（slime_snare） | 已完成接線第 15 項。 |
| V112 | ground_aoe_warning | 地面預警圈（GroundAoeWarning） | boss_warden ground_slam 等 | — | 預警圈 | gapfill/strips/vfx_telegraph_circle_red_1x8.png | assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png | 程式圓環 | ⚠️ | 首領紅／其他黃 | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |
| V113 | smoke_zone | 細劍煙霧圈 | 主角 Q／招架 | — | 煙霧 loop | gapfill/strips/vfx_smoke_cloud_loop_1x6.png | assets/vfx/gapfill/vfx_smoke_cloud_loop_1x6.png | 程式 Cylinder＋Torus＋球 | ⚠️ | — | ⚠️ 目前以程式暫代顯示；正式素材已交付但未接線。 |

### 狀態與延伸回饋 VFX（沿用 docs/vfx_todo.md 既有項目）

| # | unit_id | 攻擊／技能 | 觸發 | 身體動畫（檔案、格數、fps、hit_frame） | 需要的 VFX | 已交付素材（美術包） | repo 內？ | 程式接線？ | 狀態 | 可格擋顏色 | 備註 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| V114 | status/burn | 燃燒 burn | 狀態施加 | — | 周身火焰 loop | — | 否 | StatusManager.get_temporary_modulate_tint() 微橘紅疊色 | 🔴 | — | docs/vfx_todo 狀態表，[ ] 待補。 |
| V115 | status/poison | 中毒 poison | 狀態施加 | — | 上升毒霧泡泡 | — | 否 | 微紫疊色 | 🔴 | — | docs/vfx_todo 狀態表，[ ] 待補。 |
| V116 | status/chill | 冰緩 chill | 狀態施加 | — | 腳底寒氣霜霧 | — | 否 | 微藍疊色 | 🔴 | — | docs/vfx_todo 狀態表，[ ] 待補。 |
| V117 | status/freeze | 冰凍 freeze | 狀態施加 | — | 冰塊外殼＋解除碎裂 | gapfill/strips/vfx_freeze_block_loop_1x4.png; gapfill/strips/vfx_ice_shatter_1x6.png | assets/vfx/gapfill/vfx_freeze_block_loop_1x4.png; assets/vfx/gapfill/vfx_ice_shatter_1x6.png | 冰藍疊色＋frozen 靜止幀 | ⚠️ | — | docs/vfx_todo 狀態表；素材已在 repo 未接。 |
| V118 | status/stun | 暈眩 stun | 狀態施加 | — | 頭頂旋轉金星 | gapfill/strips/vfx_stun_stars_loop_1x6.png | assets/vfx/gapfill/vfx_stun_stars_loop_1x6.png | 微金黃疊色＋stunned 動畫 | 🟡 | — | docs/vfx_todo 狀態表；素材已在 repo 未接。 |
| V119 | status/regen_aura | 恢復光環 regen_aura | 狀態施加 | — | 地面 4~5m 聖光恢復貼花 | gapfill/strips/vfx_holy_ring_wave_1x6.png | assets/vfx/gapfill/vfx_holy_ring_wave_1x6.png | 微綠疊色 | ⚠️ | — | docs/vfx_todo 狀態表；可用聖光環波代替，正式持續貼花未做。 |
| V120 | status/haste | 加速 haste | 狀態施加 | — | 地面疾風貼花＋殘影 | — | 否 | 微亮金疊色 | 🔴 | — | docs/vfx_todo 狀態表，[ ] 待補。 |
| V121 | status/frost_armor | 冰霜護甲 frost_armor | 狀態施加 | — | 淡青冰盾環繞 | — | 否 | 淡冰青疊色 | 🔴 | — | 延伸戰鬥回饋。 |
| V122 | status/potion_hot | 藥劑回復／解毒 potion_hot / antidote_hot | 狀態施加 | — | 腳底柔和綠光 | gapfill/strips/vfx_heal_potion_sparkle_1x6.png | assets/vfx/gapfill/vfx_heal_potion_sparkle_1x6.png | 微綠疊色 | ⚠️ | — | 延伸戰鬥回饋；素材已在 repo 未接。 |
| V123 | status/empower | 增幅 empower | 狀態施加 | — | 肩部紅金氣焰 | gapfill/strips/vfx_corrupt_empower_aura_loop_1x6.png | assets/vfx/gapfill/vfx_corrupt_empower_aura_loop_1x6.png | 微暖紅金疊色 | ⚠️ | — | 延伸戰鬥回饋；素材已在 repo 未接。 |
| V124 | ally_assassin | 我方刺客煙霧彈 smoke bomb（Future Skill Backlog） | 狀態施加 | — | 3.0s 煙霧範圍 | gapfill/strips/vfx_smoke_cloud_loop_1x6.png | assets/vfx/gapfill/vfx_smoke_cloud_loop_1x6.png | 未實裝 | 🟡 | — | 保留至後續版本；可沿用細劍煙霧圈。 |
| V125 | boss_stone_slime | BOSS-VFX-09 首領專屬狀態回饋 stone_break_hot / stone_explode_dot / slime_snare | 狀態施加 | — | 回血綠光／灼傷／腳底白絲纏繞 | — | 否 | 僅 modulate 疊色 | 🔴 | — | docs/vfx_todo BOSS-VFX-09。 |
| V126 | boss_stone_slime | A. 首領本體建模／外觀異常 | 狀態施加 | — | P1↔P2 外觀過渡 | — | assets/units/boss_stone_slime/ | 現有 sprite | ⚠️ | — | docs/vfx_todo A 節；需使用者確認外觀問題。 |

## 三、🔴 缺少素材優先清單（美術端製作）

共同規格：背景 #FF00FF（匯入時轉 alpha）、朝向 +X（向左用 flip_h）、1×N 橫條、NEAREST 放大。

| 優先 | 項目 | 建議檔名 | 尺寸 | 錨點 | 說明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| P0 | status/burn 燃燒 | vfx_status_burn_loop_1x6 | 256×256 ×6 loop | 單位中心 | 跟隨單位的周身火焰 |
| P0 | status/poison 中毒 | vfx_status_poison_loop_1x6 | 256×256 ×6 loop | 單位中心 | 上升紫綠毒泡 |
| P0 | status/chill 冰緩 | vfx_status_chill_loop_1x6 | 256×256 ×6 loop | 腳底中心 | 腳底霜霧 |
| P0 | status/haste 加速 | vfx_status_haste_loop_1x6 | 256×256 ×6 loop | 腳底中心 | 疾風貼花＋氣流線 |
| P0 | status/frost_armor 冰霜護甲 | vfx_frost_armor_loop_1x6 | 256×256 ×6 loop | 單位中心 | 淡青冰盾環繞 |
| P0 | BOSS-VFX-09 slime_snare | vfx_slime_snare_loop_1x6 | 256×256 ×6 loop | 腳底中心 | 白絲纏繞腳部 |
| P1 | BOSS-VFX-09 stone_break_hot / stone_explode_dot | vfx_stone_break_hot_loop_1x6、vfx_stone_explode_dot_loop_1x6 | 256×256 ×6 loop | 單位中心 | 綠光回血／灼傷 |
| P1 | BOSS-VFX-05 吼叫聲波 | vfx_boss_roar_wave_1x8 | 512×512 ×8 | 中心 | 18m 擴散聲波環（可先用 vfx_rock_warning_pulse 放大暫代） |
| P1 | BOSS-VFX-07 吞噬白絲光束 | vfx_slime_devour_beam_loop_1x6 | 256×64 ×6 loop（橫向可拉伸） | 左端 | 脈動白絲 |
| P1 | BOSS-VFX-01 階段轉換 | vfx_boss_phase_shatter_1x8 | 512×512 ×8 | 中心 | 石殼崩解＋黏液爆發 |
| P2 | 武士刀普攻第 4 段動作 | hero_katana_attack4_1x8 | 512×320 ×8，錨點 x=160、腳底 y=288 | x=160,y=288 | 收尾上挑，身體動畫 |
| P2 | 十字弓 Q/E 切換彈種回饋 | vfx_xbow_ammo_switch_1x4 | 128×128 ×4 | 中心 | UI 小火花，可選 |
| P3 | boss_warden 腐化守將全套 | 待 Phase 5 決定是否保留 | — | — | 目前 3D 膠囊暫代；若保留才需要 |

註：🟡／⚠️ 項目的素材大多已交付，不需重做；需要的是 antigravity 接線（見第四節）。敵方黃色／紅色揮砍條已在 enemy_attack_vfx/，只需匯入。

## 四、🟡／⚠️ 待 antigravity 接線清單

| # | 項目 | 檔案／函式 |
| ---: | :--- | :--- |
| 1 | 匯入 enemy_attack_vfx 包 | enemy_attack_vfx/vfx_enemy_slash_yellow_1x4.png、vfx_enemy_slash_red_1x4.png、vfx_enemy_timing_ring_yellow_1x6.png、vfx_boss_slam_arc_yellow_1x5.png、vfx_boss_slam_heavy_red_1x6.png、vfx_enemy_plant_whip_yellow_1x5.png → assets/vfx/enemy_attack/ |
| 2 | 敵方揮砍顏色改為黃／紅 | scripts/ai/ai_unit.gd _on_sprite_frame_changed()：敵方 vfx_type=="slash" 目前固定 spawn_vfx_slot(vfx_smear_cyan)；改依 ATTACK_FRAME_TABLE counterable 選黃或紅揮砍條。 |
| 3 | 首領 P2 普攻 | boss_stone_slime__p2_attack counterable=false，應顯示紅色揮砍；stone_slime_boss_behavior.gd 的 glint 已依 counterable 分色，揮砍弧需同步。 |
| 4 | 主角技能特效 | scripts/weapons/weapon_base.gd spawn_temp_vfx_sector / spawn_temp_vfx_disc / spawn_temp_vfx_beam 的呼叫點，改生成 gapfill sprite；生成格依 assets/protagonist/wide/skill_vfx_pairing.json。 |
| 5 | 武士刀連段 | tiny_swords_sprite_factory.gd：katana_combo 目前固定 attack3；weapon_katana.gd 依段數改播 katana_attack / attack2 / attack3。 |
| 6 | 權杖連段 | scepter_light 三段共用 attack；依段數切 scepter attack2 / attack3。 |
| 7 | 武士刀飛梭突進 | weapon_katana.gd 突進段改播 katana_shuttle_slash。 |
| 8 | 細劍 R 暗影圓舞曲 | weapon_rapier.gd R 改播 rapier_shadow_waltz（目前 rapier_parry = guard_stance）。 |
| 9 | 隨從技能動畫 | tiny_swords_sprite_factory.gd get_minion_sprite_frames() 補載 leap_slam、cast_aura。 |
| 10 | 村民撲擊／守將衝鋒 | ai_unit.gd _start_dash_attack() 播不存在的 attack2；改播 attack 或專屬撲擊。 |
| 11 | 舉盾 | ai_unit.gd _try_attack_or_skill()：ally_shield / enemy_shield raise_shield 播放 skill_shield_raise / skill_corrupt_guard，並生成護罩 loop。 |
| 12 | 腐化增幅 | ai_unit.gd corrupt_empower 分支播放 skill_empower 並生成增幅光環。 |
| 13 | 刺客影步閃避 | ai_unit.gd shadow_dodge 成功時播放 skill_shadowstep＋minion_assassin_shadow_dodge_1x4。 |
| 14 | 投射物與命中 | scripts/ai/ai_projectile.gd：箭、法球、骨刺、爆裂球改用 sprite，命中時生成 impact；十字弓弩箭命中補 hit spark。 |
| 15 | 首領特效 | stone_slime_boss_behavior.gd、destructible_stone.gd、slime_pool.gd、ground_aoe_warning.gd 的程式圓環／方條改用 gapfill 與 enemy_attack_vfx sprite。 |
| 16 | 狀態特效 | StatusManager 狀態改變時，在單位上掛 freeze／stun／heal 等已交付 sprite。 |

## 五、影片實測問題

來源：大歐 2026-12-31 17:01 提供的 31 秒實機影片（HEAD `809975d`，首領石巨人 P1→P2）。

| # | 時間 | 問題 | 類型 | 對應列 | 負責 | 建議處理 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| F01 | 全程 | 首領身上整場罩著淡藍色半透明的十字形方塊群（P1 和 P2 都有） | 破圖 | V094、V126 | antigravity | ✅ 已修正：`ai_unit.gd` 的 `_add_unit_contact_shadow()` 誤插入於 `match data.placeholder_style:` 之前導致所有單位額外生成 3D Placeholder BoxMesh（含首領白十字條），已移回函式外徹底消除 |
| F02 | 0:05、0:24 | 同一組方塊在黃色準心出現時、PARRY 後變成實心白色閃約 1 秒 | 破圖 | V053、V125 | antigravity | ✅ 已修正：與 F01 同源（誤生成的 `_placeholder_mats` 受擊閃白），修正後徹底消除 |
| F03 | 0:14 | 主角橘色月牙斬出現在首領中心，和主角身體脫離 | 破圖 | V001–V004 | antigravity | 檢查揮砍弧生成位置和錨點，應掛在主角前方 +X、跟隨面向 |
| F04 | 全程 | 主角普攻只有僵硬單一姿勢，刀光自己播 | 缺動畫 | V001–V004 | 兩邊 | 先修連段動畫對應（接線第 5 項）；第 4 段缺圖由美術補（第三節） |
| F05 | 全程 | 藍色長槍敵兵沒有走路動畫，靜止圖在滑 | 缺動畫 | V087 | antigravity | 移動時播 walk／run；缺圖再回報美術 |
| F06 | 全程 | 我方小隻單位滑行，沒有移動和攻擊動作 | 缺動畫 | V066–V079 | antigravity | 同 F05；確認 AnimatedSprite 在移動和攻擊時切換動畫 |
| F07 | 0:22、0:27 | 敵兵死亡直接消失 | 缺動畫＋特效 | V087（全敵方） | 兩邊 | 播 death 動畫後再移除；補死亡煙霧或碎片特效（美術可補通用 `vfx_death_puff`） |
| F08 | 0:09、0:18 | 首領砸地是扁平紅圈直接蹦出來，沒有預警和蓄力 | 缺特效 | V095、V097、V112 | antigravity | 接 `enemy_attack_vfx` 時機圈和 gapfill 預警圈；hold_frame 期間顯示 |
| F09 | 0:27 | P1→P2 瞬間換圖 | 缺動畫＋特效 | V101 | 兩邊 | 播 `phase2_shatter` 並生成轉場特效；轉場爆發特效為 🔴 缺素材，美術補 |
| F10 | 全程 | 打中首領沒有命中火花 | 缺特效 | V094–V101 | antigravity | ✅ 已修正：`ai_unit.gd` `receive_damage()` 首領受直擊必觸發 `vfx_hit_spark_light` / `vfx_hit_spark_heavy` |
| F11 | 0:24 | 「PARRY!」是沒有樣式的白色純文字 | UI | V053 | 兩邊 | ✅ 已強化：`floating_text_layer.gd` 改為 `34pt` 亮金高對比＋加粗描邊彈跳（美術後續補字樣 sprite 可直換） |
| F12 | 全程 | 敵方揮砍沒有黃／紅可格擋提示色 | 規則 | V080–V093 | antigravity | ✅ 已修正：`combat_juice.gd` 新增 `vfx_enemy_slash_yellow`／`vfx_enemy_slash_red`，`ai_unit.gd` 依 `ATTACK_FRAME_TABLE["counterable"]` 分色（Glint＋時機圈＋揮砍弧同步） |


---

## 〇、原 docs/vfx_todo.md 全文（原樣保留）


# Tiny Soul — 狀態視覺特效待補清單（Post-Phase 1 VFX Backlog）

> **說明**：Phase 1 原型開發期間為優先驗證戰鬥手感與數值管線，下列狀態目前僅以 `StatusManager.get_temporary_modulate_tint()` 提供最簡臨時 `modulate` 疊色（絕不覆蓋原始立繪材質，狀態結束自動還原為 `Color.WHITE`）。待 Phase 1 實機驗收完成後，依本清單逐項補齊正式粒子／貼圖／Shader 特效。

## 狀態視覺特效待補項目

| 狀態 ID | 中文名稱 | 目前臨時表現（Phase 1） | 正式版待補 VFX 規格 | 狀態 |
| :--- | :--- | :--- | :--- | :---: |
| `burn` | **燃燒** | 微橘紅 `modulate` 疊色 | 角色周身火焰粒子（`GPUParticles3D`）＋每 `0.5s` 跳傷火星閃爍 | `[ ]` 待補 |
| `poison` | **中毒** | 微紫 `modulate` 疊色 | 角色上升紫綠色毒霧泡泡粒子＋毒液滴落特效 | `[ ]` 待補 |
| `chill` | **冰緩** | 微藍 `modulate` 疊色 | 腳底寒氣霜霧貼花／微弱飄雪粒子 | `[ ]` 待補 |
| `freeze` | **冰凍** | 冰藍 `modulate` ＋ `frozen` 靜止幀 | 半透明冰塊外殼包覆模型／冰晶碎裂解除特效 | `[ ]` 待補 |
| `stun` | **暈眩** | 微金黃 `modulate` ＋ `stunned` 動畫 | 頭頂旋轉金星／暈眩光環粒子 | `[ ]` 待補 |
| `regen_aura` | **恢復光環** | 微綠 `modulate` 疊色 | 地面 `4.0m～5.0m` 圓形聖光恢復貼花（跟隨英雄移動）＋友軍上升綠光粒子 | `[ ]` 待補 |
| `haste` | **加速光環／加速** | 微亮金 `modulate` 疊色 | 地面 `4.0m～5.0m` 圓形疾風加速貼花＋腳底殘影／氣流線粒子 | `[ ]` 待補 |

## 延伸戰鬥回饋 VFX（後續一併評估）
* `frost_armor`（冰霜護甲）：周身淡青冰盾環繞貼圖／解除燃燒瞬間白霧特效（目前暫用淡冰青 `modulate`）。
* `potion_hot` / `antidote_hot`（藥劑回復／解毒）：腳底柔和綠光粒子（目前暫用微綠 `modulate`）。
* `empower`（增幅／腐化增幅）：肩部或武器紅金氣焰粒子（目前暫用微暖紅金 `modulate`）。
* 反制瞬間（`FORESIGHT` / `PERFECT GUARD` / `PARRY`）：金光閃爆與短暫衝擊波。

## 未來技能與擴充待辦（Future Skill Backlog）
* **我方刺客「煙霧彈（Smoke Bomb）」**：原設計為持續 `3.0s` 煙霧範圍與排除鎖定隱身，Phase 1 平衡重構時暫由被動「影步閃避（30%）」與遠程限定閃現背刺「突襲」取代，保留至後續版本搭配正式煙霧粒子特效評估實裝。

---

## 首領《雙階段石怪／黏液巨人》（`P12-11`）待修外觀與缺少特效清單

> **驗收狀態（2026-12-31）**：6 招技能邏輯、可破壞石頭雙向結算與 5 層獨立計時 F5 驗證**沒問題**；下列為視覺建模待修與缺件特效清單（`stone_slime_boss_behavior.gd`、`destructible_stone.gd`、`slime_pool.gd` 目前皆以程式生成 `MeshInstance3D` 暫代）。

### A. 建模／外觀異常（待修）
* `[ ]` **首領本體建模／外觀異常**：`boss_stone_slime` 實際顯示與造型需後續修正外觀／模型比例與視覺問題（含 P1 灰岩巨人 ↔ P2 白絲黏液巨人外觀過渡）。

### B. 缺少專屬特效素材（目前為純色 `MeshInstance3D` 圓環／方塊暫代）
| 編號 | 對應招式／物件 | 目前暫代表現 | 待補特效規格 | 狀態 |
| :--- | :--- | :--- | :--- | :---: |
| `BOSS-VFX-01` | P1→P2 階段轉換 | 僅切換動畫與文字提示 | 石殼崩解碎石噴散＋白絲黏液爆發特效 | `[ ]` 待補 |
| `BOSS-VFX-02` | 技能 1：135° 捶地噴石 | 地面扇形預警＋無落地煙塵 | 捶地裂紋衝擊波＋噴石揚塵粒子 | `[ ]` 待補 |
| `BOSS-VFX-03` | 技能 2：巨石投擲落地 | `_spawn_ring_vfx` 純色平環 | 巨石重砸塵爆＋碎石飛濺特效 | `[ ]` 待補 |
| `BOSS-VFX-04` | 技能 3：跳躍重壓落地 | 地面紅圈＋無震地特效 | 跳砸震地裂縫＋向外擴散衝擊塵浪 | `[ ]` 待補 |
| `BOSS-VFX-05` | 技能 4：吼叫引爆 | 無全場聲波特效 | 首領中心 18m 擴散聲波震盪環 | `[ ]` 待補 |
| `BOSS-VFX-06` | 技能 5：白絲黏液牽引／`SlimePool` | `CylinderMesh`＋`TorusMesh` 純色圓盤 | 黏液噴射軌跡、落地濺射與地面冒泡黏液池貼圖（註：`assets/vfx/gapfill/` 已有 `vfx_slime_glob_fly_1x4.png`、`vfx_slime_splat_1x6.png` 尚未接線） | `[ ]` 待補／接線 |
| `BOSS-VFX-07` | 技能 6：黏液吞噬連線 | `_devour_beams` 純色方條 `MeshInstance3D` | 脈動白絲牽引光束貼圖＋吸收完成回血／強化爆裂特效 | `[ ]` 待補 |
| `BOSS-VFX-08` | 可破壞石頭（`DestructibleStone`） | 3 態切換＋`_spawn_ring_vfx` 純色圓環 | 破石碎裂石塊粒子、破石 HoT 4.0m 綠光擴散波、引爆紅火爆炸特效（註：`assets/vfx/gapfill/vfx_rock_warning_pulse_1x6.png` 已有貼圖尚未接線） | `[ ]` 待補／接線 |
| `BOSS-VFX-09` | 首領專屬狀態回饋 | 僅 `modulate` 疊色 | `stone_break_hot`（回血綠光）、`stone_explode_dot`（爆石灼傷）、`slime_snare`（腳底白絲纏繞＋禁閃避提示） | `[ ]` 待補 |
