class_name AIUnit
extends CharacterBody3D
## 全陣營 12 種 AI 單位共用控制器（對齊企劃書 6.1 / 6.2 / 7.1 / 7.2 / 8.2 / 9.1 B 節）
## 狀態優先權：DISABLED > COMMANDED > EVADE_AOE / KITE > AUTO_ENGAGE

enum AIState {
	AUTO_ENGAGE,
	EVADE_AOE,
	KITE,
	COMMANDED,
	DISABLED,
}

const KNOCKBACK_DURATION: float = 0.20
const DEATH_CLEANUP_DURATION: float = 0.50
const HURT_STUN_DURATION: float = 0.20

@export var data: UnitData

var collision_radius: float = 0.35
var effective_max_hp: float = 100.0
var current_hp: float = 100.0
var is_dead: bool = false
var current_state: AIState = AIState.AUTO_ENGAGE

## Phase 2 絕對命令接口（Phase 1 預設 "NONE"）
var rts_command_type: String = "NONE"          # "NONE" / "EVADE_PRIORITY" / "HOLD_POSITION" / "ALL_OUT_ATTACK"
var rts_command_timer: float = 0.0
var _hold_anchor: Vector3 = Vector3.ZERO

## 地面紅圈單次擲骰記錄（aoe_id -> true，防邊緣抖動）
var rolled_aoe_ids: Dictionary = {}
var _evade_target_pos: Vector3 = Vector3.ZERO
var _evade_timer: float = 0.0

## 目標與戰鬥計時器（使用 Variant 避免目標 queue_free 後觸發強型別 previously freed 錯誤）
var current_target: Variant = null
var _retarget_timer: float = 0.0
var _basic_cd_timer: float = 0.0
var _skill_cooldowns: Dictionary = {}

## 動作前搖／衝刺／特殊狀態
var _active_action_name: String = ""
var _action_timer: float = 0.0
var _action_windup: float = 0.50
var _action_total: float = 0.0
var _action_fired: bool = false
var _action_dir: Vector3 = Vector3.RIGHT
var _action_dash_speed: float = 0.0
var _multi_hit_remaining: int = 0
var _multi_hit_interval: float = 0.0
var _multi_hit_mult: float = 0.5
var _multi_hit_stun: float = 1.0

var _shield_guard_timer: float = 0.0
var _shield_dr: float = 0.60
var _smoke_stealth_timer: float = 0.0
var _breakthrough_speed_timer: float = 0.0
var _hurt_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _counter_stagger_timer: float = 0.0
var _knockback_timer: float = 0.0
var _knockback_speed: float = 0.0
var _knockback_dir: Vector3 = Vector3.ZERO
var _facing_dir: Vector3 = Vector3.RIGHT
var _normal_collision_mask: int = 1

## 視覺節點參照
var _anim_sprite: AnimatedSprite3D = null
var _placeholder_mats: Array[StandardMaterial3D] = []
var _placeholder_base_colors: Array[Color] = []
var _hp_bar_fill: MeshInstance3D = null
var _stun_bar_fill: MeshInstance3D = null
var _rvo_velocity: Vector3 = Vector3.ZERO
var _has_rvo_velocity: bool = false

@onready var body_col: CollisionShape3D = $CollisionShape3D
@onready var hurtbox: Area3D = $Hurtbox
@onready var hurtbox_col: CollisionShape3D = $Hurtbox/CollisionShape3D
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var status_manager: StatusManager = $StatusManager
@onready var stun_component: StunComponent = $StunComponent
@onready var visual_root: Node3D = $VisualRoot
@onready var overhead_root: Node3D = $OverheadUI
@onready var name_label: Label3D = $OverheadUI/NameLabel


func setup(unit_data: UnitData) -> void:
	data = unit_data


func _ready() -> void:
	if data == null:
		queue_free()
		return

	collision_radius = data.collision_radius
	var init_mult: float = ArenaManager.get_hp_multiplier_for_unit(data.unit_id)
	effective_max_hp = data.max_hp * init_mult
	current_hp = effective_max_hp
	_facing_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_hold_anchor = global_position

	# 物理層級（企劃書 7.1 節）
	if data.faction == "ally":
		collision_layer = GameEvents.LAYER_ALLY_BODY
		add_to_group("ally_units")
		if is_instance_valid(hurtbox):
			hurtbox.collision_layer = GameEvents.LAYER_ALLY_HURTBOX
			hurtbox.collision_mask = 0
	else:
		collision_layer = GameEvents.LAYER_ENEMY_BODY
		add_to_group("enemy_units")
		if is_instance_valid(hurtbox):
			hurtbox.collision_layer = GameEvents.LAYER_ENEMY_HURTBOX
			hurtbox.collision_mask = 0

	_normal_collision_mask = (
		GameEvents.LAYER_ENVIRONMENT
		| GameEvents.LAYER_PLAYER_BODY
		| GameEvents.LAYER_ALLY_BODY
		| GameEvents.LAYER_ENEMY_BODY
	)
	collision_mask = _normal_collision_mask

	_configure_collision_shapes()
	_configure_navigation()
	_configure_combat_components()
	_build_visual_representation()
	_build_overhead_bars()
	_init_skill_cooldowns()

	GameEvents.ground_aoe_spawned.connect(_on_ground_aoe_spawned)
	if data.is_boss:
		GameEvents.boss_registered.emit(self)


func _configure_collision_shapes() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = data.collision_radius
	cap.height = data.collision_height
	if is_instance_valid(body_col):
		body_col.shape = cap
		body_col.position.y = data.collision_height * 0.5
	if is_instance_valid(hurtbox_col):
		hurtbox_col.shape = cap.duplicate()
		hurtbox_col.position.y = data.collision_height * 0.5


func _configure_navigation() -> void:
	if not is_instance_valid(nav_agent):
		return
	nav_agent.radius = data.collision_radius + 0.1
	nav_agent.max_speed = data.move_speed
	nav_agent.avoidance_enabled = true
	nav_agent.neighbor_distance = 3.5
	nav_agent.max_neighbors = 10
	nav_agent.time_horizon_agents = 0.6
	nav_agent.velocity_computed.connect(_on_rvo_velocity_computed)


func _configure_combat_components() -> void:
	if is_instance_valid(status_manager):
		status_manager.is_ally_or_player = (data.faction == "ally")
		status_manager.has_ice_cc_dr = data.is_boss        # 僅首領與玩家啟用 8.0s 冰控遞減
		status_manager.empower_bonus = 0.20 if data.faction == "ally" else 0.25
		status_manager.dot_tick.connect(_on_dot_tick)
		status_manager.hot_tick.connect(_on_hot_tick)
		status_manager.status_applied.connect(_on_status_applied)
		status_manager.status_removed.connect(_on_status_removed)

	if is_instance_valid(stun_component):
		stun_component.configure(effective_max_hp, 4.0)         # 非玩家單位暈眩 4.0s（門檻 = 35% effective_max_hp）
		stun_component.stun_triggered.connect(_on_stun_triggered)


## 即時套用血量倍率調節棒（按目前血量比例縮放 current_hp，同步更新 35% 暈眩門檻與首領 50% 狂暴線）
func apply_hp_multiplier(mult: float) -> void:
	if data == null or is_dead:
		return
	var ratio: float = clampf(current_hp / maxf(1.0, effective_max_hp), 0.0, 1.0)
	effective_max_hp = maxf(1.0, data.max_hp * mult)
	current_hp = clampf(effective_max_hp * ratio, 1.0 if current_hp > 0.0 else 0.0, effective_max_hp)
	if is_instance_valid(stun_component):
		stun_component.update_max_hp(effective_max_hp)


func _init_skill_cooldowns() -> void:
	_skill_cooldowns.clear()
	for sk in data.skills.keys():
		# 開場給些微錯開（0.4s～1.2s），避免整排單位同一幀齊放技能
		_skill_cooldowns[sk] = randf_range(0.4, 1.2)


func is_alive() -> bool:
	return not is_dead


func is_untargetable() -> bool:
	return is_dead or _smoke_stealth_timer > 0.0


## Phase 2 絕對命令覆寫接口（企劃書 2.2 / 6.2 節）
func apply_rts_command(command_type: String, duration: float = 8.0) -> void:
	if is_dead or data.faction != "ally":
		return
	rts_command_type = command_type
	rts_command_timer = duration
	_hold_anchor = global_position
	if command_type == "HOLD_POSITION" and data.unit_id == "ally_shield":
		_shield_guard_timer = maxf(_shield_guard_timer, minf(duration, 3.0))


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	_tick_timers(delta)

	# 狀態優先權 1：DISABLED（暈眩／冰凍／反制斷招／一般直擊硬直）
	var hard_cc: bool = (is_instance_valid(status_manager) and status_manager.is_hard_cc_locked()) or _counter_stagger_timer > 0.0 or _hurt_timer > 0.0
	if hard_cc:
		current_state = AIState.DISABLED
		_cancel_current_action()
		_move_with_velocity(_compute_knockback_velocity())
		_update_visuals()
		return

	# 執行進行中的攻擊／技能動作（前搖／衝刺／多段刺擊）
	if not _active_action_name.is_empty():
		_tick_active_action(delta)
		_update_visuals()
		return

	# 狀態優先權 2：COMMANDED（Phase 2 RTS 絕對命令）
	if rts_command_timer > 0.0 and rts_command_type != "NONE":
		current_state = AIState.COMMANDED
		_tick_commanded_behavior(delta)
		_update_visuals()
		return

	# 狀態優先權 3：EVADE_AOE（僅我方單次擲骰成功時）
	if _evade_timer > 0.0 and data.can_evade_or_kite:
		current_state = AIState.EVADE_AOE
		_tick_evade_aoe(delta)
		_update_visuals()
		return

	# 取得有效目標（先清除已釋放參照，避免傳入任何函式時報 previously freed）
	if current_target != null and not is_instance_valid(current_target):
		current_target = null
	_retarget_timer -= delta
	if _retarget_timer <= 0.0 or not _is_valid_target(current_target):
		current_target = _acquire_target()
		_retarget_timer = 0.35

	# 狀態優先權 3b：KITE（僅我方弓兵 3.0m 內後撤風箏）
	if data.can_evade_or_kite and data.kite_range > 0.0 and _is_valid_target(current_target):
		var nd: float = _compute_net_distance(current_target)
		if nd < data.kite_range:
			current_state = AIState.KITE
			_tick_kite(delta, current_target as Node3D)
			_update_visuals()
			return

	# 狀態優先權 4：AUTO_ENGAGE（預設自主接戰）
	current_state = AIState.AUTO_ENGAGE
	_tick_auto_engage(delta)
	_update_visuals()


func _tick_timers(delta: float) -> void:
	if _basic_cd_timer > 0.0:
		_basic_cd_timer = maxf(0.0, _basic_cd_timer - delta)
	for sk in _skill_cooldowns.keys():
		if float(_skill_cooldowns[sk]) > 0.0:
			_skill_cooldowns[sk] = maxf(0.0, float(_skill_cooldowns[sk]) - delta)
	if rts_command_timer > 0.0:
		rts_command_timer = maxf(0.0, rts_command_timer - delta)
		if rts_command_timer <= 0.0:
			rts_command_type = "NONE"
	if _shield_guard_timer > 0.0:
		_shield_guard_timer = maxf(0.0, _shield_guard_timer - delta)
	if _smoke_stealth_timer > 0.0:
		_smoke_stealth_timer = maxf(0.0, _smoke_stealth_timer - delta)
	if _breakthrough_speed_timer > 0.0:
		_breakthrough_speed_timer = maxf(0.0, _breakthrough_speed_timer - delta)
	if _hurt_timer > 0.0:
		_hurt_timer = maxf(0.0, _hurt_timer - delta)
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if _counter_stagger_timer > 0.0:
		_counter_stagger_timer = maxf(0.0, _counter_stagger_timer - delta)
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
	if _evade_timer > 0.0:
		_evade_timer = maxf(0.0, _evade_timer - delta)


## 單次擲骰閃避地面紅圈（企劃書 6.2 節）
func _on_ground_aoe_spawned(aoe_id: int, center: Vector3, radius: float, source_faction: String) -> void:
	if is_dead or source_faction == data.faction:
		return
	if rolled_aoe_ids.has(aoe_id):
		return
	rolled_aoe_ids[aoe_id] = true

	# 敵方腐化全系列（含首領）：can_evade_or_kite = false，直接短路不閃避
	if not data.can_evade_or_kite:
		return

	var dist: float = Vector2(global_position.x - center.x, global_position.z - center.z).length()
	if dist > radius + collision_radius + 0.65:
		return

	var eff_chance: float = data.aoe_dodge_chance
	if rts_command_timer > 0.0:
		if rts_command_type == "EVADE_PRIORITY":
			eff_chance = 1.0
		elif rts_command_type == "ALL_OUT_ATTACK" or rts_command_type == "HOLD_POSITION":
			eff_chance = 0.0

	if randf() < eff_chance:
		var away := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)
		if away.length_squared() < 0.01:
			away = Vector3.LEFT if data.faction == "ally" else Vector3.RIGHT
		away = away.normalized()
		var escape := center + away * (radius + 0.55 + collision_radius)
		escape.x = clampf(escape.x, -ArenaManager.ARENA_HALF_EXTENT + 0.7, ArenaManager.ARENA_HALF_EXTENT - 0.7)
		escape.z = clampf(escape.z, -ArenaManager.ARENA_HALF_EXTENT + 0.7, ArenaManager.ARENA_HALF_EXTENT - 0.7)
		escape.y = 0.0
		_evade_target_pos = escape
		_evade_timer = 1.5
		_cancel_current_action()


func _tick_commanded_behavior(delta: float) -> void:
	match rts_command_type:
		"EVADE_PRIORITY":
			if _evade_timer > 0.0:
				_tick_evade_aoe(delta)
			else:
				var threat: Node3D = _acquire_target()
				if is_instance_valid(threat):
					var away := Vector3(global_position.x - threat.global_position.x, 0.0, global_position.z - threat.global_position.z).normalized()
					var dest: Vector3 = global_position + away * 3.0
					dest.x = clampf(dest.x, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
					dest.z = clampf(dest.z, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
					_navigate_toward(dest, 1.0)
				else:
					_move_with_velocity(_compute_knockback_velocity())

		"HOLD_POSITION":
			var target: Node3D = _acquire_target()
			if is_instance_valid(target) and _compute_net_distance(target) <= data.attack_range:
				_face_target(target)
				_try_attack_or_skill(target)
				_move_with_velocity(_compute_knockback_velocity())
			elif global_position.distance_to(_hold_anchor) > 0.6:
				_navigate_toward(_hold_anchor, 1.0)
			else:
				_move_with_velocity(_compute_knockback_velocity())

		"ALL_OUT_ATTACK":
			_evade_timer = 0.0
			_tick_auto_engage(delta)


func _tick_evade_aoe(_delta: float) -> void:
	var dist_sq: float = Vector2(global_position.x - _evade_target_pos.x, global_position.z - _evade_target_pos.z).length_squared()
	if dist_sq <= 0.25:
		_evade_timer = 0.0
		_move_with_velocity(_compute_knockback_velocity())
		return
	_navigate_toward(_evade_target_pos, 1.1)


func _tick_kite(_delta: float, threat: Node3D) -> void:
	var away := Vector3(global_position.x - threat.global_position.x, 0.0, global_position.z - threat.global_position.z)
	if away.length_squared() < 0.01:
		away = Vector3.LEFT
	var dest: Vector3 = global_position + away.normalized() * 3.5
	dest.x = clampf(dest.x, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
	dest.z = clampf(dest.z, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
	_navigate_toward(dest, 1.0)
	if _basic_cd_timer <= 0.0:
		_face_target(threat)
		_try_attack_or_skill(threat)


func _tick_auto_engage(_delta: float) -> void:
	if not _is_valid_target(current_target):
		current_target = null
		_move_with_velocity(_compute_knockback_velocity())
		return

	var tgt: Node3D = current_target as Node3D
	_face_target(tgt)
	var net_dist: float = _compute_net_distance(tgt)
	if net_dist <= data.attack_range:
		_move_with_velocity(_compute_knockback_velocity())
		_try_attack_or_skill(tgt)
	else:
		# 遠距衝鋒／撲擊類技能可在稍遠距離主動起手
		if _try_gap_closer_skill(tgt, net_dist):
			return
		_navigate_toward(tgt.global_position, 1.0)


func _try_gap_closer_skill(target: Node3D, net_dist: float) -> bool:
	match data.unit_id:
		"ally_cavalry":
			if _skill_ready("charge") and net_dist >= 2.2 and net_dist <= 6.5:
				_start_dash_attack("charge", target, 0.55, 11.5, data.get_skill_float("charge", "mult", 1.6), data.get_skill_float("charge", "stun_mult", 2.0), 1.5)
				_set_skill_cd("charge")
				return true
		"enemy_villager", "enemy_wolf":
			if _skill_ready("pounce") and net_dist >= 1.8 and net_dist <= 4.5:
				_start_dash_attack("pounce", target, 0.55, 9.5, data.get_skill_float("pounce", "mult", 1.3), 1.0, 0.0)
				_set_skill_cd("pounce")
				return true
		"enemy_lancer":
			if _skill_ready("lunge_stab") and net_dist >= 2.0 and net_dist <= 4.8:
				_start_dash_attack("lunge_stab", target, 0.48, 10.0, data.get_skill_float("lunge_stab", "mult", 1.4), 1.0, 0.0)
				_set_skill_cd("lunge_stab")
				return true
		"boss_warden":
			if _skill_ready("shield_charge") and net_dist >= 2.8 and net_dist <= 7.5:
				_start_dash_attack("shield_charge", target, 0.72, 10.5, data.get_skill_float("shield_charge", "mult", 1.5), 1.5, 3.0)
				_set_skill_cd("shield_charge")
				return true
	return false


func _try_attack_or_skill(target: Node3D) -> void:
	# 1. 各兵種專屬技能（依企劃書 6.1 節全數值與冷卻）
	match data.unit_id:
		"ally_spearman":
			if _skill_ready("triple_thrust"):
				_start_multi_hit_skill("triple_thrust", target, 3, 0.16, 0.5, 1.0)
				_set_skill_cd("triple_thrust")
				return

		"ally_archer":
			if _skill_ready("fire_arrow"):
				_start_ranged_attack("fire_arrow", target, 0.45, 1.0, true)
				_set_skill_cd("fire_arrow")
				return

		"ally_shield":
			if _skill_ready("raise_shield") and _shield_guard_timer <= 0.0:
				_shield_guard_timer = data.get_skill_float("raise_shield", "duration", 3.0)
				_shield_dr = data.get_skill_float("raise_shield", "dr", 0.60)
				_set_skill_cd("raise_shield")
				return
			if _skill_ready("shield_bash"):
				_start_melee_skill("shield_bash", target, 0.48, 1.2, 1.5, 1.5)
				_set_skill_cd("shield_bash")
				return

		"ally_cavalry":
			if _skill_ready("breakthrough"):
				_breakthrough_speed_timer = data.get_skill_float("breakthrough", "duration", 2.5)
				_start_melee_skill("breakthrough", target, 0.42, 1.0, 1.0, 1.5)
				_set_skill_cd("breakthrough")
				return

		"ally_assassin":
			if _skill_ready("smoke") and current_hp < effective_max_hp * 0.75:
				_smoke_stealth_timer = data.get_skill_float("smoke", "duration", 3.0)
				_set_skill_cd("smoke")
				return
			if _skill_ready("ambush"):
				_start_melee_skill("ambush", target, 0.36, 1.5, 1.0, 0.0)
				_set_skill_cd("ambush")
				return

		"enemy_plant":
			if _skill_ready("vine_spike"):
				_start_aoe_skill("vine_spike", target, 0.40, 1.2, 2.0, 0.95, 1.0, 0.0)
				_set_skill_cd("vine_spike")
				return

		"enemy_shield":
			if _skill_ready("raise_shield") and _shield_guard_timer <= 0.0:
				_shield_guard_timer = data.get_skill_float("raise_shield", "duration", 3.0)
				_shield_dr = data.get_skill_float("raise_shield", "dr", 0.60)
				_set_skill_cd("raise_shield")
				return
			if _skill_ready("shield_slam"):
				_start_melee_skill("shield_slam", target, 0.50, 1.3, 1.5, 1.5)
				_set_skill_cd("shield_slam")
				return

		"enemy_lancer":
			if _skill_ready("flurry_stab"):
				_start_multi_hit_skill("flurry_stab", target, 3, 0.16, 0.6, 1.0)
				_set_skill_cd("flurry_stab")
				return

		"enemy_mage":
			if _skill_ready("corrupt_empower"):
				_cast_aoe_buff("empower", 6.0, 5.0)
				_set_skill_cd("corrupt_empower")
				return
			if _skill_ready("corrupt_burst"):
				_start_aoe_skill("corrupt_burst", target, 0.45, 1.4, 2.4, 1.05, 1.0, 0.0)
				_set_skill_cd("corrupt_burst")
				return

		"enemy_wolf":
			if _skill_ready("corrupt_howl"):
				_cast_aoe_buff("haste", 6.5, 5.0)
				_set_skill_cd("corrupt_howl")
				return

		"boss_warden":
			if _skill_ready("corrupt_command"):
				_cast_aoe_buff("empower", 12.0, 5.0)
				_set_skill_cd("corrupt_command")
				return
			if _skill_ready("ground_slam"):
				_start_aoe_skill("ground_slam", target, 0.55, 1.8, 3.4, 1.1, 1.5, 3.0)
				_set_skill_cd("ground_slam")
				return
			if _skill_ready("heavy_cleave"):
				_start_melee_skill("heavy_cleave", target, 0.65, 1.4, 1.5, 3.0)
				_set_skill_cd("heavy_cleave")
				return

	# 2. 基礎普通攻擊（統一 1.0x）
	if _basic_cd_timer <= 0.0:
		var atk_speed: float = status_manager.get_attack_speed_multiplier() if is_instance_valid(status_manager) else 1.0
		_basic_cd_timer = data.basic_attack_cooldown / maxf(atk_speed, 0.3)
		if data.is_ranged:
			_start_ranged_attack("basic_ranged", target, 0.45, 1.0, false)
		else:
			_start_melee_skill("basic_melee", target, 0.48, 1.0, data.basic_attack_stun_mult, 0.0)


func _skill_ready(skill_name: String) -> bool:
	return _skill_cooldowns.has(skill_name) and float(_skill_cooldowns[skill_name]) <= 0.0


func _set_skill_cd(skill_name: String) -> void:
	var base_cd: float = data.get_skill_float(skill_name, "cd", 4.0)
	# 首領「腐化守將」HP <= 50% effective_max_hp 時全技能冷卻 ×0.65（隨血量倍率同步縮放）
	if data.is_boss and current_hp <= effective_max_hp * 0.5:
		base_cd *= 0.65
	_skill_cooldowns[skill_name] = base_cd


## 依兵種分級回傳清楚可讀之攻擊前搖（0.45s～0.65s），提供足夠反制反應窗口
func _get_unit_windup_duration() -> float:
	if data == null:
		return 0.50
	if data.is_boss:
		return 0.65
	match data.unit_id:
		"ally_assassin", "enemy_wolf", "enemy_villager":
			return 0.45
		"ally_shield", "enemy_shield", "enemy_plant", "enemy_mage":
			return 0.60
		_:
			return 0.52


func _start_melee_skill(act_name: String, target: Node3D, dur: float, mult: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.30)
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	_play_sprite_anim(&"attack")


func _start_dash_attack(act_name: String, target: Node3D, dur: float, speed_val: float, mult: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.36)
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = speed_val
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	collision_mask = GameEvents.LAYER_ENVIRONMENT  # 衝鋒／撲擊暫時忽略單位實體層
	_play_sprite_anim(&"attack2")


func _start_multi_hit_skill(act_name: String, target: Node3D, hits: int, interval: float, mult: float, stun_m: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = windup + float(hits) * interval + 0.25
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_multi_hit_remaining = hits
	_multi_hit_interval = interval
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(0.0)
	_action_dir = _dir_to(target)
	_play_sprite_anim(&"attack")


func _start_ranged_attack(act_name: String, target: Node3D, dur: float, mult: float, is_fire: bool) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.28)
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_multi_hit_mult = mult
	set_meta("_ranged_fire", is_fire)
	_action_dir = _dir_to(target)
	_play_sprite_anim(&"attack")


func _start_aoe_skill(act_name: String, target: Node3D, dur: float, mult: float, radius: float, telegraph: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.30)
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_action_dir = _dir_to(target)
	var aoe_pos: Vector3 = global_position if act_name == "ground_slam" else target.global_position
	set_meta("_aoe_spec", {"pos": aoe_pos, "mult": mult, "r": radius, "t": telegraph, "stun": stun_m, "kb": kb})
	_play_sprite_anim(&"attack")


func _set_meta_kb(kb: float) -> void:
	set_meta("_act_kb", kb)


func _tick_active_action(delta: float) -> void:
	_action_timer += delta

	# 多段連刺技能（槍兵三連刺 / 腐化刺兵連續刺擊）
	if _multi_hit_remaining > 0:
		var next_hit_t: float = _action_windup + float(3 - _multi_hit_remaining) * _multi_hit_interval
		if _action_timer >= next_hit_t:
			_action_fired = true
			_multi_hit_remaining -= 1
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, 0.0, data.attack_range + 0.4, 65.0)
		_move_with_velocity(_compute_knockback_velocity())
		if _action_timer >= _action_total:
			_finish_current_action()
		return

	# 衝鋒／撲擊移動（前搖期站定蓄力提示，結束後向前突進）
	if _action_dash_speed > 0.0:
		var dash_vel: Vector3 = _action_dir * _action_dash_speed if (_action_timer >= _action_windup * 0.72 and _action_timer <= _action_total - 0.10) else Vector3.ZERO
		_move_with_velocity(dash_vel + _compute_knockback_velocity())
		if not _action_fired and _action_timer >= _action_windup:
			_action_fired = true
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), data.attack_range + 0.85, 85.0)
		if _action_timer >= _action_total:
			_finish_current_action()
		return

	# 一般前搖命中（近戰／遠程／GROUND_AOE）
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		if _active_action_name in ["vine_spike", "corrupt_burst", "ground_slam"]:
			var spec: Dictionary = get_meta("_aoe_spec", {})
			var dmg: float = _get_effective_damage() * float(spec.get("mult", 1.2))
			GroundAoeWarning.spawn(
				get_parent(),
				spec.get("pos", global_position) as Vector3,
				self,
				data.faction,
				float(spec.get("r", 2.2)),
				float(spec.get("t", 1.0)),
				dmg,
				float(spec.get("stun", 1.0)),
				float(spec.get("kb", 0.0)),
				data.is_boss
			)
		elif _active_action_name in ["basic_ranged", "fire_arrow"]:
			var dmg: float = _get_effective_damage() * _multi_hit_mult
			if data.unit_id == "ally_archer":
				AiProjectile.spawn_arrow(get_parent(), global_position, _action_dir, self, data.faction, dmg, bool(get_meta("_ranged_fire", false)))
			else:
				AiProjectile.spawn_magic_orb(get_parent(), global_position, _action_dir, self, data.faction, dmg)
		else:
			var angle: float = 130.0 if _active_action_name == "heavy_cleave" else 75.0
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), data.attack_range + 0.45, angle)

	if _action_timer >= _action_total:
		_finish_current_action()


func _deliver_melee_strike(mult: float, stun_m: float, kb: float, reach: float, half_angle_deg: float) -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var dmg: float = _get_effective_damage() * mult
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	var hit_once: Array[Node] = []
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or hit_once.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		if _compute_net_distance(t3) > reach:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if half_angle_deg < 179.0 and to_t.length_squared() > 0.01 and _action_dir.dot(to_t.normalized()) < cos_lim:
			continue
		hit_once.append(t3)
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
		pkt.set_source_position(global_position)
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)


func _cast_aoe_buff(status_id: String, radius: float, duration: float) -> void:
	var my_group: String = "ally_units" if data.faction == "ally" else "enemy_units"
	var r_sq: float = radius * radius
	for node in get_tree().get_nodes_in_group(my_group):
		if node is Node3D and is_instance_valid(node):
			if (node as Node3D).global_position.distance_squared_to(global_position) <= r_sq:
				var sm: StatusManager = node.get_node_or_null("StatusManager") as StatusManager
				if sm != null:
					sm.apply_status(status_id, duration)


func _finish_current_action() -> void:
	_active_action_name = ""
	_action_timer = 0.0
	_action_total = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_multi_hit_remaining = 0
	collision_mask = _normal_collision_mask


func _cancel_current_action() -> void:
	_finish_current_action()


## 英雄反制成功時強制中斷（含首領「腐化守將」）
func on_counter_interrupted(_counter_label: String) -> void:
	if is_dead:
		return
	_cancel_current_action()
	_counter_stagger_timer = 1.2


## 統一受擊管線
func receive_damage(packet: DamagePacket) -> float:
	if packet == null or is_dead:
		return 0.0

	var guard_mult: float = 1.0
	# 盾兵／腐化盾兵正面 ±75° 架盾減傷 60%（GROUND_AOE 不可格擋）
	if _shield_guard_timer > 0.0 and packet.is_counterable() and not packet.ignore_damage_reduction:
		var to_src := -packet.compute_knockback_dir(global_position)
		if to_src.length_squared() < 0.01 or _facing_dir.dot(to_src) >= cos(deg_to_rad(75.0)):
			guard_mult = 1.0 - _shield_dr

	var dmg_mult: float = status_manager.get_damage_taken_multiplier(packet.ignore_damage_reduction) if is_instance_valid(status_manager) else 1.0
	var actual: float = maxf(0.0, packet.base_damage * dmg_mult * guard_mult)

	current_hp = maxf(0.0, current_hp - actual)
	_hurt_flash_timer = 0.12
	if actual > 0.0:
		GameEvents.damage_number_requested.emit(actual, global_position + Vector3(0.0, data.collision_height + 0.3, 0.0), packet.hit_style)

	if is_instance_valid(status_manager):
		for st in packet.statuses_to_apply:
			var sid: String = str(st.get("id", ""))
			if not sid.is_empty():
				status_manager.apply_status(sid, float(st.get("duration", -1.0)), float(st.get("tick_amount", -1.0)), float(st.get("intensity", 1.0)), false)

	# 擊退：首領「腐化守將」免疫所有位移（企劃書 7.1 節）
	if packet.knockback_dist > 0.0 and not data.is_boss:
		var dir: Vector3 = packet.compute_knockback_dir(global_position)
		if dir.length_squared() > 0.0001:
			_knockback_dir = dir
			_knockback_timer = KNOCKBACK_DURATION
			_knockback_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	if current_hp <= 0.0:
		_die()
		return actual

	var triggered_stun: bool = false
	if is_instance_valid(stun_component):
		triggered_stun = stun_component.add_stun_from_damage(actual, packet.stun_multiplier, packet.is_direct_hit, false, packet.allow_stun_accumulation)

	# 一般直擊硬直 0.2s（首領免疫一般硬直，僅反制與滿暈眩可斷招）
	if not triggered_stun and not data.is_boss and packet.is_direct_hit and packet.causes_hitstun and guard_mult >= 0.99:
		_cancel_current_action()
		_hurt_timer = HURT_STUN_DURATION

	return actual


## 死亡瞬間立即關閉 Hurtbox、Hitbox 與實體層碰撞，播 0.5s 表現後 queue_free()（企劃書 6.2 節）
func _die() -> void:
	if is_dead:
		return
	is_dead = true
	current_state = AIState.DISABLED
	_cancel_current_action()
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(hurtbox):
		hurtbox.set_deferred("monitoring", false)
		hurtbox.set_deferred("monitorable", false)
	if is_instance_valid(nav_agent):
		nav_agent.avoidance_enabled = false
	if is_instance_valid(overhead_root):
		overhead_root.visible = false

	ArenaManager.notify_unit_died(self, data.faction, data.unit_id)

	var tw := create_tween()
	tw.tween_property(visual_root, "scale", Vector3(1.15, 0.12, 1.15), DEATH_CLEANUP_DURATION)
	tw.tween_callback(queue_free)


func _acquire_target() -> Node3D:
	var enemy_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var best: Node3D = null
	var best_score: float = INF
	for node in get_tree().get_nodes_in_group(enemy_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_untargetable") and bool(node.call("is_untargetable")):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		# 英雄死亡時不列為有效目標
		if node == ArenaManager.hero and int(node.get("current_state")) == 8:
			continue
		var t3 := node as Node3D
		var dist: float = global_position.distance_to(t3.global_position)
		var score: float = dist
		# 刺客與騎兵優先切後排（腐化術士、腐化植物）
		if data.prefer_backline:
			var ud: Variant = t3.get("data")
			if ud is UnitData and (ud as UnitData).formation_row == "back":
				score *= 0.45
		if score < best_score:
			best_score = score
			best = t3
	return best


func _is_valid_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not (target is Node3D):
		return false
	var t: Node3D = target as Node3D
	if t.is_queued_for_deletion():
		return false
	if t.has_method("is_untargetable") and bool(t.call("is_untargetable")):
		return false
	if t.has_method("is_alive") and not bool(t.call("is_alive")):
		return false
	if is_instance_valid(ArenaManager.hero) and t == ArenaManager.hero and int(t.get("current_state")) == 8:
		return false
	return true


func _navigate_toward(dest: Vector3, speed_factor: float) -> void:
	var spd: float = _get_effective_move_speed() * speed_factor
	var desired_vel: Vector3 = Vector3.ZERO
	if is_instance_valid(nav_agent):
		nav_agent.max_speed = spd
		nav_agent.target_position = dest
		var next_pt: Vector3 = nav_agent.get_next_path_position()
		var to_next := Vector3(next_pt.x - global_position.x, 0.0, next_pt.z - global_position.z)
		if to_next.length_squared() < 0.02:
			to_next = Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
		if to_next.length_squared() > 0.01:
			desired_vel = to_next.normalized() * spd
		nav_agent.set_velocity(desired_vel)
		var move_v: Vector3 = _rvo_velocity if _has_rvo_velocity else desired_vel
		if move_v.length_squared() > 0.04:
			_facing_dir = Vector3(move_v.x, 0.0, move_v.z).normalized()
		_move_with_velocity(move_v + _compute_knockback_velocity())
	else:
		var to_d := Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
		if to_d.length_squared() > 0.01:
			desired_vel = to_d.normalized() * spd
			_facing_dir = to_d.normalized()
		_move_with_velocity(desired_vel + _compute_knockback_velocity())


func _on_rvo_velocity_computed(safe_velocity: Vector3) -> void:
	_rvo_velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	_has_rvo_velocity = true


func _move_with_velocity(vel: Vector3) -> void:
	velocity = Vector3(vel.x, 0.0, vel.z)
	move_and_slide()
	global_position.y = 0.0
	global_position.x = clampf(global_position.x, -ArenaManager.ARENA_HALF_EXTENT + collision_radius, ArenaManager.ARENA_HALF_EXTENT - collision_radius)
	global_position.z = clampf(global_position.z, -ArenaManager.ARENA_HALF_EXTENT + collision_radius, ArenaManager.ARENA_HALF_EXTENT - collision_radius)


func _compute_knockback_velocity() -> Vector3:
	if _knockback_timer <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(_knockback_timer / KNOCKBACK_DURATION, 0.0, 1.0)
	return _knockback_dir * (_knockback_speed * ratio)


func _compute_net_distance(target: Variant) -> float:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return 999.0
	var t3: Node3D = target as Node3D
	var tr_val: Variant = t3.get("collision_radius")
	var tr: float = float(tr_val) if tr_val != null else 0.45
	var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
	return maxf(0.0, dist - collision_radius - tr)


func _dir_to(target: Variant) -> Vector3:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return _facing_dir
	var t3: Node3D = target as Node3D
	var d := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
	return d.normalized() if d.length_squared() > 0.0001 else _facing_dir


func _face_target(target: Variant) -> void:
	if target == null or not is_instance_valid(target):
		return
	_facing_dir = _dir_to(target)


func _get_effective_move_speed() -> float:
	var mult: float = status_manager.get_move_speed_multiplier() if is_instance_valid(status_manager) else 1.0
	if _breakthrough_speed_timer > 0.0:
		mult *= 1.40
	if _shield_guard_timer > 0.0:
		mult *= 0.65
	return data.move_speed * mult


func _get_effective_damage() -> float:
	var mult: float = status_manager.get_damage_dealt_multiplier() if is_instance_valid(status_manager) else 1.0
	return data.base_damage * mult


## 建立視覺外觀（3 種 Tiny Swords 3D AnimatedSprite3D + 9 種差異化 Placeholder）
func _build_visual_representation() -> void:
	if data.visual_mode in ["blue_warrior", "blue_archer", "red_warrior"]:
		_anim_sprite = AnimatedSprite3D.new()
		_anim_sprite.sprite_frames = TinySwordsSpriteFactory.get_sprite_frames(data.visual_mode)
		_anim_sprite.pixel_size = 0.0115
		_anim_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		_anim_sprite.position = Vector3(0.0, 0.90, 0.0)
		_anim_sprite.play(&"idle")
		visual_root.add_child(_anim_sprite)
		return

	var col: Color = data.placeholder_color
	var h: float = data.collision_height
	var r: float = data.collision_radius

	match data.placeholder_style:
		"shield", "corrupted_shield":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 2.2, h, r * 2.2), col)
			_add_box_part(Vector3(0.55, 0.95, 0.16), Vector3(0.0, h * 0.48, 0.42), col.lightened(0.22))
		"cavalry":
			_add_box_part(Vector3(0.65, 0.65, 1.35), Vector3(0.0, 0.42, 0.0), col.darkened(0.18))
			_add_part(CapsuleMesh.new(), Vector3(0.0, 1.15, 0.05), Vector3(0.55, 0.95, 0.55), col.lightened(0.15))
		"assassin":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.45, h * 1.08, r * 1.45), col)
		"plant":
			var cyl := CylinderMesh.new()
			cyl.top_radius = r * 1.15
			cyl.bottom_radius = r * 1.3
			cyl.height = 0.85
			_add_raw_mesh(cyl, Vector3(0.0, 0.425, 0.0), col)
			_add_box_part(Vector3(0.85, 0.22, 0.85), Vector3(0.0, 0.92, 0.0), Color(0.22, 0.55, 0.28, 1.0))
		"lancer":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.65, h, r * 1.65), col)
			_add_box_part(Vector3(0.10, 0.10, 1.45), Vector3(0.22, 0.85, 0.55), Color(0.95, 0.82, 0.82, 1.0))
		"mage":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.85, h, r * 1.85), col)
			var sph := SphereMesh.new()
			sph.radius = 0.22
			sph.height = 0.44
			_add_raw_mesh(sph, Vector3(0.0, h + 0.18, 0.0), Color(0.95, 0.35, 1.0, 1.0))
		"wolf":
			_add_box_part(Vector3(0.52, 0.50, 1.18), Vector3(0.0, 0.35, 0.0), col)
		"boss_warden":
			var bcap := CapsuleMesh.new()
			bcap.radius = r
			bcap.height = h
			_add_raw_mesh(bcap, Vector3(0.0, h * 0.5, 0.0), col)
			_add_box_part(Vector3(1.15, 1.45, 0.28), Vector3(-0.65, h * 0.50, 0.72), Color(0.25, 0.08, 0.38, 1.0))
			_add_box_part(Vector3(0.28, 1.75, 0.42), Vector3(0.85, h * 0.58, 0.45), Color(0.82, 0.25, 0.38, 1.0))
		_:
			var dcap := CapsuleMesh.new()
			dcap.radius = r
			dcap.height = h
			_add_raw_mesh(dcap, Vector3(0.0, h * 0.5, 0.0), col)


func _add_part(mesh: CapsuleMesh, pos: Vector3, scale_v: Vector3, col: Color) -> void:
	mesh.radius = 0.5
	mesh.height = 1.0
	var mi := _add_raw_mesh(mesh, pos, col)
	mi.scale = scale_v


func _add_box_part(size_v: Vector3, pos: Vector3, col: Color) -> void:
	var box := BoxMesh.new()
	box.size = size_v
	_add_raw_mesh(box, pos, col)


func _add_raw_mesh(mesh: Mesh, pos: Vector3, col: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	visual_root.add_child(mi)
	_placeholder_mats.append(mat)
	_placeholder_base_colors.append(col)
	return mi


func _build_overhead_bars() -> void:
	if not is_instance_valid(overhead_root):
		return
	overhead_root.position = Vector3(0.0, data.collision_height + 0.35, 0.0)
	if is_instance_valid(name_label):
		name_label.text = data.display_name
		name_label.modulate = Color(0.55, 0.85, 1.0, 1.0) if data.faction == "ally" else (Color(0.95, 0.55, 1.0, 1.0) if data.is_boss else Color(1.0, 0.55, 0.55, 1.0))
		name_label.position = Vector3(0.0, 0.34, 0.0)

	var bar_w: float = 1.5 if data.is_boss else 0.95
	# HP 背景與前景
	_create_bar_quad(Vector3(bar_w, 0.11, 0.01), Vector3(0.0, 0.14, 0.0), Color(0.1, 0.1, 0.12, 0.85))
	var hp_col: Color = Color(0.22, 0.72, 1.0, 1.0) if data.faction == "ally" else Color(0.95, 0.24, 0.24, 1.0)
	_hp_bar_fill = _create_bar_quad(Vector3(bar_w - 0.04, 0.08, 0.01), Vector3(0.0, 0.14, 0.01), hp_col)

	# 黃色暈眩條背景與前景
	_create_bar_quad(Vector3(bar_w, 0.07, 0.01), Vector3(0.0, 0.03, 0.0), Color(0.1, 0.1, 0.12, 0.85))
	_stun_bar_fill = _create_bar_quad(Vector3(bar_w - 0.04, 0.05, 0.01), Vector3(0.0, 0.03, 0.01), Color(1.0, 0.85, 0.18, 1.0))


func _create_bar_quad(size_v: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size_v.x, size_v.y)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.albedo_color = col
	quad.material = mat
	mi.mesh = quad
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overhead_root.add_child(mi)
	return mi


func _play_sprite_anim(anim_name: StringName) -> void:
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null:
		if _anim_sprite.sprite_frames.has_animation(anim_name):
			_anim_sprite.play(anim_name)
		elif _anim_sprite.sprite_frames.has_animation(&"attack"):
			_anim_sprite.play(&"attack")


func _update_visuals() -> void:
	var is_winding_up: bool = (not _active_action_name.is_empty()) and (not _action_fired)
	var tint: Color = status_manager.get_temporary_modulate_tint() if is_instance_valid(status_manager) else Color.WHITE
	if _hurt_flash_timer > 0.0:
		tint = Color(1.9, 1.9, 1.9, 1.0)
	elif is_winding_up:
		# 攻擊前搖明顯橘紅閃爍與蓄力舉起提示（方便玩家觀察反制時機）
		var pulse: float = 0.5 + 0.5 * sin(_action_timer * 24.0)
		tint = Color(1.75 + 0.35 * pulse, 0.72 + 0.25 * pulse, 0.22, 1.0)
	var alpha: float = 0.35 if _smoke_stealth_timer > 0.0 else 1.0

	# 蓄力微抬／膨脹提示，出手後復原
	visual_root.position.y = 0.12 if is_winding_up else 0.0
	visual_root.scale = Vector3(1.07, 1.08, 1.07) if is_winding_up else Vector3.ONE

	if is_instance_valid(name_label):
		name_label.text = ("⚠ " + data.display_name + "!") if is_winding_up else data.display_name

	if is_instance_valid(_anim_sprite):
		_anim_sprite.flip_h = _facing_dir.x < -0.01
		var base_mod: Color = Color(0.88, 0.68, 0.72, 1.0) if data.unit_id == "enemy_villager" else Color.WHITE
		var final_mod: Color = base_mod * tint
		final_mod.a = alpha
		_anim_sprite.modulate = final_mod
		if _active_action_name.is_empty():
			var anim: StringName = &"run" if velocity.length_squared() > 0.09 else &"idle"
			if _anim_sprite.animation != anim or not _anim_sprite.is_playing():
				_anim_sprite.play(anim)
	else:
		if _facing_dir.length_squared() > 0.01:
			visual_root.rotation.y = atan2(_facing_dir.x, _facing_dir.z)
		for i in range(_placeholder_mats.size()):
			var c: Color = _placeholder_base_colors[i] * tint
			c.a = alpha
			_placeholder_mats[i].albedo_color = c

	# 更新頭頂迷你 HP / 暈眩條
	if is_instance_valid(_hp_bar_fill):
		var hp_ratio: float = clampf(current_hp / maxf(1.0, effective_max_hp), 0.0, 1.0)
		_hp_bar_fill.scale.x = maxf(0.001, hp_ratio)
	if is_instance_valid(_stun_bar_fill) and is_instance_valid(stun_component):
		var stun_ratio: float = clampf(stun_component.current_stun / maxf(1.0, stun_component.get_threshold()), 0.0, 1.0)
		_stun_bar_fill.scale.x = maxf(0.001, stun_ratio)
		_stun_bar_fill.visible = stun_ratio > 0.01


func _on_dot_tick(_status_id: String, amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	GameEvents.damage_number_requested.emit(amount, global_position + Vector3(0.0, data.collision_height + 0.25, 0.0), "dot")
	if current_hp <= 0.0:
		_die()


func _on_hot_tick(_status_id: String, amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var prev: float = current_hp
	current_hp = minf(effective_max_hp, current_hp + amount)
	if current_hp - prev > 0.01:
		GameEvents.damage_number_requested.emit(current_hp - prev, global_position + Vector3(0.0, data.collision_height + 0.25, 0.0), "heal")


func _on_stun_triggered(duration: float) -> void:
	if is_dead:
		return
	_cancel_current_action()
	if is_instance_valid(status_manager):
		status_manager.apply_status("stun", duration)


func _on_status_applied(status_id: String, _duration: float) -> void:
	if status_id == "stun" or status_id == "freeze":
		_cancel_current_action()


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
