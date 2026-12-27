# Tiny Soul — 開發進度存檔（STATUS）

> 最後更新：2026-12-28

## 已完成並通過實機測試（Phase 1 Step 1～4）
- **Step 1（骨架與輸入層）**：標準目錄（`assets/`、`scenes/`、`scripts/`、`resources/`、`ui/`）、`project.godot`（Collision Layers 1～7、`InputMap`、`GameEvents`／`ArenaManager` Autoload）、`40m × 40m` 真 3D 競技場（草地、空氣牆、場內 `NavigationRegion3D`、牆外樹石 `hframes=8` + `BILLBOARD_FIXED_Y`）、50° 斜角跟隨鏡頭、主角骨架（`protagonist_frames.tres` 39 動畫、`move_dir` 與 `aim_dir` 嚴格分離）。
- **Step 2（核心戰鬥管線與主角生存）**：`DamagePacket`（擊退改依 `(受擊者 - 攻擊來源)` 水平向量）、`StatusManager`（統一 `0.5s` 週期、11+ 核心狀態、友軍冰解燃／敵方冰火共存、`8.0s` 冰控遞減、臨時 `modulate` 疊色＋待補 VFX 清單 `docs/vfx_todo.md`）、`StunComponent`（35% 門檻、5s 後衰減）、主角耐力負債、閃避翻滾無敵幀、`Q` 恢復藥劑、共鳴槽自然回復。
- **Step 3（五大武器系統與 Shift 輪盤＋實測手感重構）**：
  - `WeaponData`（5 份 `.tres`）、`WeaponBase`（60% 緩衝、0.8s 重置、`hit_targets` 去重、淨距計算、反制免耐追擊窗）、`RadialWeaponWheel`（72°×5、20px 死區、動作中暫存 `pending_weapon_id`）。
  - **實測調整已套用**：全域耐力消耗 -50%、攻擊節奏降速（約 `1.35x～1.45x`）、權杖+盾橫掃改前方扇形（±65°）與聖光祈禱可移（-50%）＋放開重擊後 `0.6s` 精準格擋、十字弓無屬性純物理貫穿引爆器＋**7 種鍊金反應**＋`3.0s` `alchemy_reaction_cooldown` 防無限引爆、細劍強化側滑小墊步（`1.85m`）與特殊彈改寬錐霰彈槍（±48°）。
- **Step 4（12 種 AI 單位、首領「腐化守將」與 `ArenaManager`）**：
  - 12 份單位 `.tres`（維持企劃書原始基礎血量）、3 種 Tiny Swords 3D `AnimatedSprite3D`（槍兵／弓兵／腐化村民）＋ 9 種差異化 Placeholder、`AIUnit` 狀態機優先權（`DISABLED > COMMANDED > EVADE_AOE/KITE > AUTO_ENGAGE`）、單次擲骰閃避紅圈、RVO 避讓、死亡 `0.5s` 清理、`ArenaManager` 東西三列陣型與勝負邊界、已修正 `previously freed` 目標參照紅字。

## 已實作程式碼、待下次 F5 實機測試確認項目
- **小怪紅圈開放反制**：已於 `damage_packet.gd` / `ground_aoe_warning.gd` 區分 `is_boss_aoe`，僅首領「腐化守將」紅圈不可反制，小兵／特種兵紅圈開放格擋、精準格擋、招架與看破。
- **全 AI 單位攻擊前搖提示**：已於 `ai_unit.gd` 加入 `0.45s～0.65s` 分級前搖、橘金脈動閃爍、微抬蓄力與 `⚠` 提示。
- **自走棋式單點放置模式**：已整合至 `arena_manager.gd`、`hero_controller.gd` 與 `battle_ui.gd`（選兵種點草地單獨生成 1 隻且不觸發左鍵攻擊，右鍵／ESC 退出）。
- **四類單位獨立 HP 倍率調節棒**：已整合至 `battle_ui.gd`（小兵／特種兵／首領／玩家，範圍 `25%～500%`，`step = 25`，預設 `100%`；即時等比縮放 Max HP、當前 HP、35% 暈眩門檻與首領 50% 狂暴線），待 F5 試調出最佳倍率後回報定案。
- **Step 5 正式 `BattleUI`（`ui/battle_ui.gd` + `ui/battle_ui.tscn`）**：已建立並掛載於 `scenes/arena.tscn` 取代臨時 Debug HUD，待 F5 實機驗收。

## 待排查與下一步目標
1. **待排查**：武士刀「**穿梭斬（輕→輕→重）**」判定與連段輸入緩衝排查。
2. **下次開工目標**：
   - 按 F5 實機驗收上述 4 項調整與正式 `BattleUI`，並回報最終滿意的四類 HP 倍率。
   - 修復武士刀「穿梭斬」判定／緩衝問題。
   - 完成 Phase 1 實機驗收檢查表（企劃書 8.3 節）正式結案，準備進入 Phase 2（RTS 模式與主動魔法）。
