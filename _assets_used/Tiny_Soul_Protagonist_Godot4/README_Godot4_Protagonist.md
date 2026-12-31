# Tiny Soul — 主角完整流暢版 Godot 4 動作素材包（Phase 1 + Phase 2）

嚴格依據你提供的 `主角_小人繪圖.jpeg`（白髮紅瞳、銀邊黑破斗篷、右臂紅繃帶、左臂米繃帶）與《Tiny Soul 企劃書 v1》製作。

## 內容總覽
- **56 張核心手繪姿態**（7 組分類 × 8 張，`320×320` 透明 RGBA，腳底基準線對齊）
- **1 張冰凍狀態變體 (`frozen.png`)**
- **23 張清晰無殘影補幀**（呼吸、奔跑高低起伏、閃避旋轉、魔法/RTS 衝擊緩衝、反制震動）
- **共 80 幀獨立 PNG + 7 張 4×2 整合精靈圖 + 完整 `protagonist_frames.tres`（39 組動畫）**

## 快速匯入 Godot 4
1. 將 `assets/`、`scenes/`、`scripts/` 直接複製到專案根目錄（`res://`）。
2. 開啟 `res://scenes/protagonist_preview.tscn` 按 `F6` 執行測試。
3. 使用 `Space` / `→` / `←` 切換 39 組動畫，`R` 回到待機。
4. 角色預設朝右（`+X`），向左移動或瞄準時將 `AnimatedSprite3D.flip_h = true` 即可。

## 動畫清單
- **通用與狀態**：`idle`、`run`、`dodge`、`use_potion`、`hurt`、`stunned`、`frozen`、`death`
- **Phase 2 預留**：`magic_1`、`magic_2`、`magic_3`、`rts_command`
- **#0 武士刀**：`katana_combo`、`katana_foresight_cut`、`katana_swallow_slash`、`katana_iai_charge`、`katana_iai_slash`、`katana_big_spin`
- **#1 權杖+盾**：`scepter_light`、`scepter_guard`、`scepter_shockwave`、`scepter_holy_sweep`、`scepter_war_cry`、`scepter_prayer`
- **#2 長矛**：`spear_light`、`spear_butt_sweep`、`spear_counter_lunge`、`spear_waltz_retreat`、`spear_double_thrust`、`spear_finale`
- **#3 十字弓**：`xbow_throw_potion`、`xbow_reload`、`xbow_roll_reload`、`xbow_pierce_shot`、`xbow_switch_frost`、`xbow_switch_flame`
- **#4 細劍+盾槍**：`rapier_combo`、`rapier_parry`、`rapier_gun_blast`
