# 主角寬幅圖組（512×320）待補幀需求單

> 建立：2026-12-31｜對應程式：`scripts/ai/tiny_swords_sprite_factory.gd` → `HERO_CH9_ALIASES`
> 硬檢查：`godot --headless --path . --script res://tools/check_hero_anims.gd`（缺名 exit 1）

## 背景
主角啟動時以寬幅圖組 `res://assets/protagonist/wide/` 取代 `protagonist_frames.tres`。第九章 9.2 有部分正式動畫名稱在寬幅圖組沒有專屬動作，原本會**無聲退回成 `<武器>_attack` 或 `idle`**。
現在這些名稱都改成**以正式名稱明確 alias 到語意最接近的寬幅橫條（或其中幾格）**，缺名時也會 `push_warning`。下表列出的動作，日後補上專屬圖後，只要把對應那一列改成新檔名即可。

## 規格（沿用 `_assets_used/TinySoul_Master/02_hero/hero_skills/README.txt`）
- 單格 `512×320`，身體中心 `x=160`，腳底基準線 `y=288`，面向 `+X`，`1×N` 橫條，背景 `#FFFFFF`（或透明）
- 檔名：`hero_<武器>_<動作>_1xN.png`，放到 `assets/protagonist/wide/`
- 用到的格號一律是 1-based（跟 `skill_vfx_pairing.json` 一致）

## 待補清單

優先級：**P0** = 目前的 alias 語意差距大或有共用；**P1** = 語意相近但沒有專屬動作；**OK** = alias 已經是正確的動作，不必補

| # | 正式名稱 | 用途（觸發） | 目前 alias（來源／格） | 建議新檔 | 建議幀數／loop | 優先 |
|---|---|---|---|---|---|---|
| 1 | `katana_iai_charge` | 武士刀 E 飛梭斬長按蓄力（最長 99s） | `shuttle_slash` 第 2–3 格循環 | `hero_katana_skill_shuttle_charge_loop_1x4.png` | 4 格，loop | P1 |
| 2 | `katana_iai_slash` | 武士刀 R 居合拔刀 | `skill_iai` 整條 | —（已是居合專屬） | — | OK |
| 3 | `scepter_light` | 權杖 LMB 輕擊（多段共用同一名稱） | `scepter_attack` 整條 | 可選：照段數拆成 `light1/2/3` | 6/6/8 | OK |
| 4 | `scepter_holy_sweep` | 第九章名稱（目前沒有腳本呼叫） | `scepter_attack2` 整條 | — | — | OK |
| 5 | `scepter_war_cry` | 權杖 Q 號令突擊（0.48s） | `skill_judgment` 第 1–4 格（舉杖） | `hero_scepter_skill_war_cry_1x6.png` | 6 格 | **P0** |
| 6 | `scepter_prayer` | 權杖 R 引導蓄力（最長 99s） | `skill_judgment` 第 3–4 格循環 | `hero_scepter_skill_prayer_loop_1x4.png` | 4 格，loop | P1 |
| 7 | `scepter_shockwave` | 權杖 R 審判落地 | `skill_judgment` 第 4–6 格（第 5 格砸地） | — | — | OK |
| 8 | `spear_light` | 長矛華爾滋第 1 拍 | `spear_attack` 整條（8 格） | — | — | OK |
| 9 | `spear_butt_sweep` | 第 2 拍半月橫掃＋RMB 柄擊微撤（**兩處共用**） | `spear_attack2` 整條 | `hero_spear_skill_butt_strike_1x6.png`（給 RMB 柄擊後撤專用） | 6 格 | **P0** |
| 10 | `spear_finale` | 第 3 拍超長貫穿突 | `spear_attack3` 整條 | — | — | OK |
| 11 | `spear_double_thrust` | 長矛 Q 連刺 | `skill_waltz` 整條 | `hero_spear_skill_double_thrust_1x6.png` | 6 格 | P1 |
| 12 | `spear_waltz_retreat` | 第九章名稱（目前沒有腳本呼叫） | `spear_recover_to_idle` 整條 | `hero_spear_waltz_retreat_1x4.png` | 4 格 | P1 |
| 13 | `xbow_pierce_shot` | 十字弓貫穿彈＋瞄準長按（99s）＋引爆彈 | `crossbow_attack` 整條 | `hero_crossbow_aim_hold_loop_1x4.png`（瞄準長按專用） | 4 格，loop | P1 |
| 14 | `xbow_roll_reload` | 翻滾補彈 | `hero_dodge` 整條 | `hero_crossbow_roll_reload_1x6.png`（翻滾中上弦） | 6 格 | P1 |
| 15 | `xbow_switch_flame` | 藥瓶切換：火 | `skill_reload` 第 1–3 格 | `hero_crossbow_switch_potion_1x4.png`（火、冰共用＋VFX 區分） | 4 格 | P1 |
| 16 | `xbow_switch_frost` | 藥瓶切換：冰 | `skill_reload` 第 1–3 格 | 同上 | 4 格 | P1 |
| 17 | `xbow_throw_potion` | RMB 拋瓶 | `skill_potion_throw` 整條 | — | — | OK |
| 18 | `rapier_combo` | 細劍 LMB 單點前刺＋長按蓄勢 | `rapier_attack` 整條 | — | — | OK |
| 19 | `rapier_parry` | 細劍 RMB 精準招架＋**R 暗影圓舞曲共用** | `hero_guard_stance`（武士刀架勢）第 1–4 格 | `hero_rapier_skill_parry_1x4.png`（細劍＋小盾招架） | 4 格 | **P0** |
| 20 | `rapier_gun_blast` | 細劍 E 響指連鎖爆破 | `skill_snap` 整條 | — | — | OK |
| 21 | `rts_command` | RTS 按住 C 下絕對命令 | `hero_guard_stance` 第 1–4 格 | `hero_rts_command_1x6.png`（舉手指揮，不拿特定武器） | 6 格 | **P0** |
| 22 | `magic_1` | RTS Q 魔法（**預留，本版不實裝**） | `hero_guard_stance` 第 1–4 格 | `hero_magic_1_1x6.png` | 6 格 | 預留 |
| 23 | `magic_2` | RTS E 魔法（**預留**） | 同上 | `hero_magic_2_1x6.png` | 6 格 | 預留 |
| 24 | `magic_3` | RTS R 魔法（**預留**） | 同上 | `hero_magic_3_1x6.png` | 6 格 | 預留 |

## 補圖統計
- **P0（4 條）**：`scepter_war_cry`、`spear_butt_sweep`（RMB 專用）、`rapier_parry`、`rts_command`
- **P1（8 條）**：`katana_iai_charge`、`scepter_prayer`、`spear_double_thrust`、`spear_waltz_retreat`、`xbow_pierce_shot`（瞄準 loop）、`xbow_roll_reload`、`xbow_switch_*`（共用 1 條）
- **預留（3 條）**：`magic_1/2/3`，等 RTS 魔法效果定案後再補
- **OK（10 條）**：alias 已經是正確動作，不必補

## 補圖後的接線步驟
1. 把新 PNG 放進 `assets/protagonist/wide/`
2. 在 `HERO_CH9_ALIASES` 把該列改成新檔名、總幀數，起迄格改成 `0, N-1`，視需要調整 fps 和 loop
3. 執行 `tools/check_hero_anims.gd`，確認 `missing=0`
4. F5 用 0.25x 檢查腳底基準線（`x=160` Pivot）有沒有瞬移
