extends Node
## 全域事件匯流排 (Autoload: GameEvents)
## 負責解耦競技場、英雄、武器、狀態系統、RTS 指揮、AI 與 BattleUI 之間的通訊。

## 3D 物理層級位元常數（對齊企劃書 7.1 節與 project.godot）
const LAYER_ENVIRONMENT: int = 1 << 0        # Layer 1: Environment
const LAYER_PLAYER_BODY: int = 1 << 1        # Layer 2: Player_Body
const LAYER_ALLY_BODY: int = 1 << 2          # Layer 3: Ally_Body
const LAYER_ENEMY_BODY: int = 1 << 3         # Layer 4: Enemy_Body
const LAYER_ALLY_HURTBOX: int = 1 << 4       # Layer 5: Ally_Hurtbox
const LAYER_ENEMY_HURTBOX: int = 1 << 5      # Layer 6: Enemy_Hurtbox
const LAYER_HITBOX_PROJECTILE: int = 1 << 6  # Layer 7: Hitbox_Projectile

## 競技場生命週期事件
signal battle_started(enemy_total: int)
signal battle_cleared()
signal victory_triggered()
signal defeat_triggered()

## 雙模式（ARPG / RTS 子彈時間）事件
signal mode_changed(is_rts: bool, time_scale: float)

## 英雄狀態與資源事件
signal hero_registered(hero: Node3D)
signal hero_hp_changed(current_hp: float, max_hp: float)
signal hero_stamina_changed(current_stamina: float, max_stamina: float)
signal hero_stun_changed(current_stun: float, max_stun: float)
signal hero_potion_changed(current_count: int, max_count: int)
signal hero_resonance_changed(current_resonance: float, max_resonance: float)
signal hero_aim_updated(world_aim_point: Vector3, aim_dir: Vector3)

## 武器、技能冷卻與轉盤回饋事件
signal weapon_switched(weapon_id: int, weapon_name: String)
signal weapon_wheel_toggled(is_open: bool, screen_pos: Vector2)
signal radial_wheel_toggled(is_open: bool, screen_pos: Vector2, wheel_mode: String, context: Dictionary)
signal skill_cooldowns_updated(weapon_id: int, slots: Array)
signal weapon_resource_updated(weapon_id: int, resource_id: String, current_val: float, max_val: float, extra: Dictionary)
signal counter_triggered(counter_type: String, world_pos: Vector3)
signal damage_number_requested(amount: float, world_pos: Vector3, style: String)

## 單位、紅圈預警與首領事件
signal ground_aoe_spawned(aoe_id: int, center: Vector3, radius: float, source_faction: String)
signal unit_spawned(unit: Node3D, faction: String, unit_id: String)
signal unit_died(unit: Node3D, faction: String, unit_id: String)
signal boss_registered(boss: Node3D)

## Phase 2/3 RTS 指揮與共鳴策略事件
signal rts_command_issued(command_type: String, origin: Vector3, radius: float, duration: float)
signal rts_command_preview_changed(active: bool, origin: Vector3, radius: float)
signal rts_resonance_selected(unit_id: String, cost: float)
signal rts_resonance_executed(unit_id: String, target_pos: Vector3, responder_count: int)
signal rts_resonance_targeting_changed(active: bool, info: Dictionary)
signal rts_focus_target_issued(target_node: Node3D, world_pos: Vector3, affected_count: int)
signal rts_magic_slot_pressed(slot_index: int)

## 輸入裝置無縫切換事件（鍵鼠 ↔ 手把）
signal input_device_changed(is_gamepad: bool, device_type: String)

## M-D 戰後結算統計資料收集完成事件（供後續結算 UI／存檔掛接）
signal battle_stats_finalized(stats: Dictionary)
