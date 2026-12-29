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
const BASE_DETECT_RANGE: float = 16.0
const ASSASSIN_STEALTH_BREAK_DIST: float = 3.5
const ASSASSIN_ISOLATED_DELAY: float = 1.5
const ASSASSIN_AMBUSH_ABORT_CD: float = 2.0

@export var data: UnitData
## 敵方小怪群追擊手感調校參數（僅套用於非首領敵軍，優化遠程拉打空間，全部乘算 Engine.time_scale）
@export var mob_chase_speed_mult: float = 0.86        # 小怪追擊移速倍率（約 -14%，降低無腦死貼黏人感）
@export var mob_post_attack_pause: float = 0.32       # 小怪攻擊收招後短暫停頓（秒）
@export var mob_attack_cd_jitter_max: float = 0.35    # 攻擊冷卻錯峰隨機延遲上限（秒）
@export var swarm_separation_radius: float = 1.45     # 同陣營小怪主動分離半徑（公尺）
@export var swarm_separation_strength: float = 2.60   # 同陣營小怪分離推力（m/s）
@export var swarm_max_close_attackers: int = 4        # 目標近身圍攻槽位上限（超過者於外圈待機錯峰）
@export var swarm_standoff_buffer: float = 1.15       # 外圈待機額外緩衝距離（公尺）

var collision_radius: float = 0.35
var collision_tier: int = 1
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
var forced_taunt_target: Variant = null         # H1 嘲諷白名單（供權杖聖盾近衛 Q 跳砸嘲諷使用）
var taunt_timer: float = 0.0                    # 乘算 Engine.time_scale（普通 2.5s / 首領 1.2s）
var _retarget_timer: float = 0.0
var _basic_cd_timer: float = 0.0
var _post_attack_pause_timer: float = 0.0
var _skill_cooldowns: Dictionary = {}

## 動作前搖／衝刺／特殊狀態
var _active_action_name: String = ""
var _action_timer: float = 0.0
var _action_windup: float = 0.50
var _action_total: float = 0.0
var _action_fired: bool = false
var _action_dir: Vector3 = Vector3.RIGHT
var _action_dash_speed: float = 0.0
var _is_directional_charge: bool = false
var _charge_hit_targets: Array = []
var _charge_dist_remaining: float = 0.0
var _charge_speed_damp: float = 1.0
var _charge_indicator: MeshInstance3D = null
var _multi_hit_remaining: int = 0

## 腐化盾兵小範圍腐化光環（預設 3/sec，不累暈，附暗紫色地面圈圈）
var _has_corrupt_aura: bool = false
var _corrupt_aura_dps: float = 3.0
var _corrupt_aura_radius: float = 2.6
var _corrupt_aura_tick: float = 0.5
var _corrupt_aura_acc: float = 0.0
var _corrupt_aura_time: float = 0.0
var _corrupt_aura_root: Node3D = null
var _corrupt_aura_disc_mat: StandardMaterial3D = null
var _multi_hit_interval: float = 0.0
var _multi_hit_mult: float = 0.5
var _multi_hit_stun: float = 1.0

var _shield_guard_timer: float = 0.0
var _shield_dr: float = 0.60
var _breakthrough_speed_timer: float = 0.0
## 我方刺客「偷襲部隊」潛行待命與突襲目標防呆狀態
var _is_stealth_standby: bool = false
var _isolated_stealth_timer: float = 0.0
var _ambush_flank_sign: float = 1.0
var _ambush_target: Variant = null
var _hurt_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _counter_stagger_timer: float = 0.0
var _knockback_timer: float = 0.0
var _knockback_duration: float = KNOCKBACK_DURATION
var _knockback_speed: float = 0.0
var _knockback_dir: Vector3 = Vector3.ZERO
## 長矛柄擊「保齡球碰撞效應」擊飛狀態（0.5s 內撞到其他同陣營單位造成 0.3x 傷＋0.6s 硬直＋40% 緩速）
var _bowling_timer: float = 0.0
var _bowling_attacker: Variant = null
var _bowling_damage: float = 0.0
var _bowling_stagger: float = 0.6
var _bowling_slow_duration: float = 2.0
var _bowling_hit_targets: Array = []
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
@onready var ground_facing_indicator: GroundFacingIndicator = $GroundFacingIndicator
@onready var overhead_root: Node3D = $OverheadUI
@onready var name_label: Label3D = $OverheadUI/NameLabel


func setup(unit_data: UnitData) -> void:
	data = unit_data


func _ready() -> void:
	if data == null:
		queue_free()
		return

	collision_radius = data.collision_radius
	collision_tier = data.collision_tier if data.collision_tier > 0 else ArenaManager.get_unit_collision_tier(self)
	var init_mult: float = ArenaManager.get_hp_multiplier_for_unit(data.unit_id)
	effective_max_hp = data.max_hp * init_mult
	current_hp = effective_max_hp
	_facing_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_hold_anchor = global_position

	# 物理層級（企劃書 7.1 節）：實體碰撞層僅對環境空氣牆，單位推擠交由物理碰撞等級系統結算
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

	_normal_collision_mask = GameEvents.LAYER_ENVIRONMENT
	collision_mask = _normal_collision_mask

	_configure_collision_shapes()
	_configure_navigation()
	_configure_combat_components()
	_build_visual_representation()
	_configure_ground_facing_indicator()
	_build_corrupt_aura_if_needed()
	_build_overhead_bars()
	_init_skill_cooldowns()
	if data.unit_id == "ally_assassin":
		_is_stealth_standby = true
		_isolated_stealth_timer = 0.0
		_ambush_flank_sign = 1.0 if (get_instance_id() % 2 == 0) else -1.0

	GameEvents.ground_aoe_spawned.connect(_on_ground_aoe_spawned)
	if data.is_boss:
		GameEvents.boss_registered.emit(self)


func _configure_ground_facing_indicator() -> void:
	if not is_instance_valid(ground_facing_indicator) or data == null:
		return
	var style: GroundFacingIndicator.FactionStyle
	if data.is_boss:
		style = GroundFacingIndicator.FactionStyle.BOSS
	elif data.faction == "ally":
		style = GroundFacingIndicator.FactionStyle.ALLY
	else:
		style = GroundFacingIndicator.FactionStyle.ENEMY
	ground_facing_indicator.configure(style, data.collision_radius, _facing_dir)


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
	# 依物理碰撞等級設定 RVO 避讓層級（高優先級無視低優先級避讓，同級／對高級維持避讓）
	var tier: int = clampi(collision_tier, 1, 4)
	nav_agent.avoidance_layers = 1 << (tier - 1)
	var av_mask: int = 0
	for bit_idx in range(tier - 1, 4):
		av_mask |= (1 << bit_idx)
	nav_agent.avoidance_mask = av_mask
	nav_agent.avoidance_priority = 0.25 if tier == 1 else (0.55 if tier == 2 else 0.85)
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
		stun_component.configure(effective_max_hp, 4.0)         # 非玩家單位暈眩 4.0s（門檻 = 20% effective_max_hp）
		stun_component.stun_triggered.connect(_on_stun_triggered)


## 即時套用血量倍率調節棒（按目前血量比例縮放 current_hp，同步更新 20% 暈眩門檻與首領 50% 狂暴線）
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
	if data != null and data.faction == "enemy" and not data.is_boss and mob_attack_cd_jitter_max > 0.0:
		_basic_cd_timer = randf_range(0.0, mob_attack_cd_jitter_max)
	for sk in data.skills.keys():
		# 刺客突襲開局即就緒以便開戰／遠程施法瞬間切入；其餘技能錯開 0.4s～1.2s
		if data.unit_id == "ally_assassin" and sk == "ambush":
			_skill_cooldowns[sk] = 0.0
		else:
			_skill_cooldowns[sk] = randf_range(0.4, 1.2)


func is_alive() -> bool:
	return not is_dead


func is_untargetable() -> bool:
	return is_dead


func is_low_aggro_stealth() -> bool:
	return _is_stealth_standby and not is_dead


func _break_assassin_stealth() -> void:
	if _is_stealth_standby:
		_is_stealth_standby = false
		_isolated_stealth_timer = 0.0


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
		if data.can_evade_or_kite and _evade_timer <= 0.0:
			_check_entered_active_ground_aoes()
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

	# 檢查是否走入或閃現進入已存在之敵方紅圈（每個 aoe_id 僅判定一次）
	if data.can_evade_or_kite and _evade_timer <= 0.0:
		_check_entered_active_ground_aoes()

	# 狀態優先權 3：EVADE_AOE（僅我方單次擲骰成功時）
	if _evade_timer > 0.0 and data.can_evade_or_kite:
		current_state = AIState.EVADE_AOE
		_tick_evade_aoe(delta)
		_update_visuals()
		return

	# 我方刺客「偷襲部隊」潛行待命階段：跟隨我方側後方 3.0m～4.0m 不主動開怪，直到觸發偷襲或破隱條件
	if data.unit_id == "ally_assassin" and _is_stealth_standby:
		if _tick_assassin_stealth_standby(delta):
			_update_visuals()
			return

	# 取得有效目標（先清除已釋放參照，避免傳入任何函式時報 previously freed）
	if current_target != null and not is_instance_valid(current_target):
		current_target = null
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and not (forced_taunt_target as Node).is_queued_for_deletion():
		current_target = forced_taunt_target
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
	if _post_attack_pause_timer > 0.0:
		_post_attack_pause_timer = maxf(0.0, _post_attack_pause_timer - delta)
	for sk in _skill_cooldowns.keys():
		if float(_skill_cooldowns[sk]) > 0.0:
			_skill_cooldowns[sk] = maxf(0.0, float(_skill_cooldowns[sk]) - delta)
	if rts_command_timer > 0.0:
		rts_command_timer = maxf(0.0, rts_command_timer - delta)
		if rts_command_timer <= 0.0:
			rts_command_type = "NONE"
	if _shield_guard_timer > 0.0:
		_shield_guard_timer = maxf(0.0, _shield_guard_timer - delta)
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
	if _bowling_timer > 0.0:
		_bowling_timer = maxf(0.0, _bowling_timer - delta)
		if not is_dead:
			_tick_bowling_collisions()
		if _bowling_timer <= 0.0:
			_bowling_hit_targets.clear()
	if _evade_timer > 0.0:
		_evade_timer = maxf(0.0, _evade_timer - delta)
	if taunt_timer > 0.0:
		taunt_timer = maxf(0.0, taunt_timer - delta)
		if taunt_timer <= 0.0 or forced_taunt_target == null or not is_instance_valid(forced_taunt_target) or (forced_taunt_target as Node).is_queued_for_deletion():
			forced_taunt_target = null
			taunt_timer = 0.0
	if _has_corrupt_aura and not is_dead:
		_tick_corrupt_aura(delta)


## 單次擲骰閃避地面紅圈（企劃書 6.2 節）
func _on_ground_aoe_spawned(aoe_id: int, center: Vector3, radius: float, source_faction: String) -> void:
	_evaluate_ground_aoe_evasion(aoe_id, center, radius, source_faction)


## 檢查移動／閃現後是否踏入尚未判定過之敵方紅圈（同一 aoe_id 嚴格僅判定一次，防每幀重擲）
func _check_entered_active_ground_aoes() -> void:
	if is_dead or not data.can_evade_or_kite:
		return
	for node in get_tree().get_nodes_in_group("active_ground_aoe"):
		if not (node is GroundAoeWarning) or not is_instance_valid(node):
			continue
		var warn: GroundAoeWarning = node as GroundAoeWarning
		if warn.source_faction == data.faction or rolled_aoe_ids.has(warn.aoe_id):
			continue
		_evaluate_ground_aoe_evasion(warn.aoe_id, warn.global_position, warn.radius, warn.source_faction)
		if _evade_timer > 0.0:
			return


func _evaluate_ground_aoe_evasion(aoe_id: int, center: Vector3, radius: float, source_faction: String) -> void:
	if is_dead or source_faction == data.faction:
		return
	if rolled_aoe_ids.has(aoe_id):
		return

	# 敵方腐化全系列（含首領）：can_evade_or_kite = false，直接短路不閃避
	if not data.can_evade_or_kite:
		rolled_aoe_ids[aoe_id] = true
		return

	# 僅在實際處於紅圈判定範圍內時才進行該 aoe_id 之唯一一次擲骰（避免圈外先鎖死、進圈後漏判）
	var dist: float = Vector2(global_position.x - center.x, global_position.z - center.z).length()
	if dist > radius + collision_radius + 0.45:
		return

	rolled_aoe_ids[aoe_id] = true

	var eff_chance: float = data.aoe_dodge_chance
	if rts_command_timer > 0.0:
		if rts_command_type == "EVADE_PRIORITY":
			eff_chance = 1.0
		elif rts_command_type == "ALL_OUT_ATTACK" or rts_command_type == "HOLD_POSITION":
			eff_chance = 0.0

	if randf() < eff_chance:
		_evade_target_pos = _compute_safe_aoe_escape(center, radius)
		_evade_timer = 1.2 if data.unit_id == "ally_assassin" else 1.5
		if data.unit_id == "ally_assassin":
			_spawn_shadow_blink_trail(global_position, global_position.lerp(_evade_target_pos, 0.35))
		_cancel_current_action()


## 計算紅圈圓心反方向、距離邊緣最近且符合 NavMesh 邊界的安全閃避點（貼牆時自動切角尋安全點）
func _compute_safe_aoe_escape(center: Vector3, radius: float) -> Vector3:
	var away := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)
	if away.length_squared() < 0.01:
		away = Vector3.LEFT if data.faction == "ally" else Vector3.RIGHT
	away = away.normalized()

	var safe_dist: float = radius + collision_radius + 0.55
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.75
	var nav_map: RID = get_world_3d().navigation_map if get_world_3d() != null else RID()
	var has_nav: bool = nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0

	var best_pos := Vector3(
		clampf(center.x + away.x * safe_dist, -lim, lim),
		0.0,
		clampf(center.z + away.z * safe_dist, -lim, lim)
	)
	var angles_deg: Array[float] = [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0]
	var min_safe_r: float = radius + collision_radius + 0.15
	var best_travel: float = INF

	for deg in angles_deg:
		var dir: Vector3 = away.rotated(Vector3.UP, deg_to_rad(deg))
		var cand := Vector3(
			clampf(center.x + dir.x * safe_dist, -lim, lim),
			0.0,
			clampf(center.z + dir.z * safe_dist, -lim, lim)
		)
		if has_nav:
			var projected: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, cand)
			cand = Vector3(clampf(projected.x, -lim, lim), 0.0, clampf(projected.z, -lim, lim))
		var dist_from_center: float = Vector2(cand.x - center.x, cand.z - center.z).length()
		if dist_from_center >= min_safe_r:
			var travel: float = Vector2(cand.x - global_position.x, cand.z - global_position.z).length()
			if deg == 0.0:
				return cand
			if travel < best_travel:
				best_travel = travel
				best_pos = cand

	return best_pos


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
	# 刺客閃避紅圈時採 1.6x 高速側步滑出，其餘單位 1.1x
	var evade_spd_mult: float = 1.6 if data.unit_id == "ally_assassin" else 1.1
	_navigate_toward(_evade_target_pos, evade_spd_mult)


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
	# 刺客破隱作戰中：若被近戰圍攻且突襲 CD 轉好，只要場上還有敵方遠程單位，直接瞬移轉火脫困
	if data.unit_id == "ally_assassin" and _skill_ready("ambush"):
		var ranged_escape: Node3D = _find_best_ranged_enemy_target(false)
		if ranged_escape != null and (not _is_ranged_enemy_target(current_target) or _compute_net_distance(ranged_escape) > data.attack_range):
			current_target = ranged_escape
			if _start_assassin_ambush(ranged_escape):
				return

	if not _is_valid_target(current_target):
		current_target = null
		_move_with_velocity(_compute_knockback_velocity())
		return

	var tgt: Node3D = current_target as Node3D
	_face_target(tgt)
	# 非首領敵軍攻擊收招後短暫停頓（乘算 Engine.time_scale），避免收刀瞬間立刻磁吸黏回玩家
	if _post_attack_pause_timer > 0.0:
		_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.45)
		return

	var net_dist: float = _compute_net_distance(tgt)
	var is_enemy_melee_mob: bool = data.faction == "enemy" and not data.is_boss and not data.is_ranged
	if net_dist <= data.attack_range:
		_move_with_velocity(_compute_knockback_velocity() + (_compute_swarm_separation_vector() * 0.55 if is_enemy_melee_mob else Vector3.ZERO))
		_try_attack_or_skill(tgt)
	else:
		# 圍攻錯峰／外圈待機：若近身已有足夠同陣營小怪貼身，外圍小怪保持緩衝距離緩慢游走待機，不疊團死貼
		if is_enemy_melee_mob and swarm_max_close_attackers > 0 and _count_closer_melee_peers(tgt, net_dist) >= swarm_max_close_attackers:
			var standoff_dist: float = data.attack_range + swarm_standoff_buffer
			if net_dist <= standoff_dist:
				var to_t: Vector3 = _dir_to(tgt)
				var tangent := Vector3(-to_t.z, 0.0, to_t.x) * _ambush_flank_sign
				var spd: float = _get_effective_move_speed() * 0.52
				var sep: Vector3 = _compute_swarm_separation_vector()
				var back_off: Vector3 = (-to_t * (spd * 0.45)) if net_dist < standoff_dist - 0.35 else Vector3.ZERO
				var wait_vel: Vector3 = tangent * spd + sep + back_off
				_move_with_velocity(wait_vel + _compute_knockback_velocity())
				return
			_navigate_toward(tgt.global_position, 0.85)
			return

		# 遠距衝鋒／撲擊類技能可在稍遠距離主動起手
		if _try_gap_closer_skill(tgt, net_dist):
			return
		_navigate_toward(tgt.global_position, 1.0)


func _try_gap_closer_skill(target: Node3D, net_dist: float) -> bool:
	match data.unit_id:
		"ally_assassin":
			var blink_rng: float = data.get_skill_float("ambush", "blink_range", BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult))
			if _skill_ready("ambush") and _is_ranged_enemy_target(target) and net_dist <= blink_rng:
				return _start_assassin_ambush(target)
		"ally_cavalry":
			if _skill_ready("charge") and net_dist >= 1.5 and net_dist <= 7.5:
				_start_directional_charge(
					"charge",
					target,
					data.get_skill_float("charge", "dash_speed", 12.0),
					data.get_skill_float("charge", "dash_dist", 6.5),
					data.get_skill_float("charge", "mult", 1.6),
					data.get_skill_float("charge", "stun_mult", 2.0),
					data.get_skill_float("charge", "kb", 1.5)
				)
				_set_skill_cd("charge")
				return true
		"enemy_shield":
			if _skill_ready("shield_slam") and net_dist >= 1.5 and net_dist <= 5.5:
				_start_directional_charge(
					"shield_slam",
					target,
					data.get_skill_float("shield_slam", "dash_speed", 9.5),
					data.get_skill_float("shield_slam", "dash_dist", 5.0),
					data.get_skill_float("shield_slam", "mult", 1.3),
					data.get_skill_float("shield_slam", "stun_mult", 1.5),
					data.get_skill_float("shield_slam", "kb", 1.5)
				)
				_set_skill_cd("shield_slam")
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
			if _skill_ready("charge"):
				_start_directional_charge(
					"charge",
					target,
					data.get_skill_float("charge", "dash_speed", 12.0),
					data.get_skill_float("charge", "dash_dist", 6.5),
					data.get_skill_float("charge", "mult", 1.6),
					data.get_skill_float("charge", "stun_mult", 2.0),
					data.get_skill_float("charge", "kb", 1.5)
				)
				_set_skill_cd("charge")
				return
			if _skill_ready("breakthrough"):
				_breakthrough_speed_timer = data.get_skill_float("breakthrough", "duration", 2.5)
				_start_melee_skill("breakthrough", target, 0.42, 1.0, 1.0, 1.5)
				_set_skill_cd("breakthrough")
				return

		"ally_assassin":
			if _skill_ready("ambush") and _is_ranged_enemy_target(target):
				if _start_assassin_ambush(target):
					return
			# 若目前目標為近戰但場上仍有敵方遠程且突襲就緒，直接瞬移轉火脫困
			if _skill_ready("ambush"):
				var ranged_tgt: Node3D = _find_best_ranged_enemy_target(false)
				if ranged_tgt != null:
					current_target = ranged_tgt
					if _start_assassin_ambush(ranged_tgt):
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
				_start_directional_charge(
					"shield_slam",
					target,
					data.get_skill_float("shield_slam", "dash_speed", 9.5),
					data.get_skill_float("shield_slam", "dash_dist", 5.0),
					data.get_skill_float("shield_slam", "mult", 1.3),
					data.get_skill_float("shield_slam", "stun_mult", 1.5),
					data.get_skill_float("shield_slam", "kb", 1.5)
				)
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

	# 2. 基礎普通攻擊（統一 1.0x；非首領敵軍附加輕微隨機錯峰冷卻，避免 12 隻整齊同步揮刀）
	if _basic_cd_timer <= 0.0:
		var atk_speed: float = status_manager.get_attack_speed_multiplier() if is_instance_valid(status_manager) else 1.0
		var cd_jitter: float = randf_range(0.0, mob_attack_cd_jitter_max) if (data.faction == "enemy" and not data.is_boss and mob_attack_cd_jitter_max > 0.0) else 0.0
		_basic_cd_timer = (data.basic_attack_cooldown + cd_jitter) / maxf(atk_speed, 0.3)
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


func _is_ranged_enemy_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var ud: Variant = target.get("data")
	return ud is UnitData and (ud as UnitData).is_ranged


## 我方刺客潛行待命狀態機：回傳 true 代表仍保持潛行待命（或已於本幀發動突襲）
func _tick_assassin_stealth_standby(delta: float) -> bool:
	var break_dist: float = data.get_skill_float("ambush", "stealth_break_dist", ASSASSIN_STEALTH_BREAK_DIST)
	var detect_dist: float = BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult)
	var iso_delay: float = data.get_skill_float("ambush", "isolated_delay", ASSASSIN_ISOLATED_DELAY)

	# 1. 破隱檢查：任何存活敵人靠近至 3.5m 以內立即解除潛行進入戰鬥
	var nearest_enemy: Node3D = null
	var nearest_enemy_dist: float = INF
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3: Node3D = node as Node3D
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d < nearest_enemy_dist:
			nearest_enemy_dist = d
			nearest_enemy = t3

	if nearest_enemy == null:
		# 場上無敵人：靜態跟隨我方側後方待命
		_isolated_stealth_timer = 0.0
		_follow_assassin_flank_anchor(null)
		return true

	if nearest_enemy_dist <= break_dist:
		_break_assassin_stealth()
		current_target = _acquire_target()
		return false

	# 2. 評估三大偷襲切入觸發條件：
	#    (a) 隊友或玩家已進入交戰
	#    (b) 1.3x 鎖敵範圍內有敵方遠程正在施法／攻擊
	#    (c) 刺客處於孤立狀態（無其他存活友軍／玩家）且潛行滿 1.5s
	var ally_anchor: Node3D = _find_assassin_escort_anchor()
	var is_isolated: bool = (ally_anchor == null)
	if is_isolated:
		_isolated_stealth_timer += delta
	else:
		_isolated_stealth_timer = 0.0

	var cond_ally_in_combat: bool = (not is_isolated) and _is_any_ally_or_hero_in_combat()
	var casting_ranged: Node3D = _find_best_ranged_enemy_target(true, detect_dist)
	var cond_ranged_casting: bool = (casting_ranged != null)
	var cond_isolated_ready: bool = is_isolated and (_isolated_stealth_timer >= iso_delay)

	if cond_ally_in_combat or cond_ranged_casting or cond_isolated_ready:
		_break_assassin_stealth()
		var ambush_tgt: Node3D = casting_ranged if casting_ranged != null else _find_best_ranged_enemy_target(false, detect_dist)
		if ambush_tgt == null:
			ambush_tgt = _find_best_ranged_enemy_target(false)
		if ambush_tgt != null and _skill_ready("ambush"):
			current_target = ambush_tgt
			if _start_assassin_ambush(ambush_tgt):
				return true
		current_target = _acquire_target()
		return false

	# 3. 尚未開戰：跟隨我方側後方 3.0m～4.0m 待命（孤立未滿 1.5s 則原地警戒待命）
	if ally_anchor != null:
		_follow_assassin_flank_anchor(ally_anchor, nearest_enemy)
	else:
		_face_target(nearest_enemy)
		_move_with_velocity(_compute_knockback_velocity())
	return true


func _find_assassin_escort_anchor() -> Node3D:
	var best: Node3D = null
	var best_d_sq: float = INF
	# 優先跟隨場上非潛行友軍（前排／中排／弓兵）
	for u in ArenaManager.active_allies:
		if u == null or u == self or not is_instance_valid(u) or not (u is Node3D):
			continue
		if u.has_method("is_alive") and not bool(u.call("is_alive")):
			continue
		if u.has_method("is_low_aggro_stealth") and bool(u.call("is_low_aggro_stealth")):
			continue
		var n3: Node3D = u as Node3D
		var d_sq: float = global_position.distance_squared_to(n3.global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = n3
	if best != null:
		return best
	# 次選跟隨存活玩家（若單點放置刺客於遠離玩家 14m 以外的孤立位置則視為孤立）
	var hero_node: Node3D = ArenaManager.hero
	if is_instance_valid(hero_node) and int(hero_node.get("current_state")) != 8:
		if global_position.distance_to(hero_node.global_position) <= 14.0:
			return hero_node
	return null


func _follow_assassin_flank_anchor(anchor: Node3D, threat: Node3D = null) -> void:
	if anchor == null or not is_instance_valid(anchor):
		_move_with_velocity(_compute_knockback_velocity())
		return
	var fwd := Vector3.RIGHT
	if threat != null and is_instance_valid(threat):
		var d := Vector3(threat.global_position.x - anchor.global_position.x, 0.0, threat.global_position.z - anchor.global_position.z)
		if d.length_squared() > 0.01:
			fwd = d.normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x) * _ambush_flank_sign
	# 側後方 3.0m～4.0m（後退 3.0m + 側移 1.8m ≈ 3.5m）
	var desired := anchor.global_position - fwd * 3.0 + side * 1.8
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	desired = Vector3(clampf(desired.x, -lim, lim), 0.0, clampf(desired.z, -lim, lim))
	if Vector2(desired.x - global_position.x, desired.z - global_position.z).length() > 0.70:
		_navigate_toward(desired, 0.95)
	else:
		if threat != null and is_instance_valid(threat):
			_face_target(threat)
		_move_with_velocity(_compute_knockback_velocity())


func _is_any_ally_or_hero_in_combat() -> bool:
	# 檢查友軍 AI 是否已開戰（出招／受擊／貼身接戰）
	for u in ArenaManager.active_allies:
		if u == null or u == self or not is_instance_valid(u) or not (u is AIUnit):
			continue
		var au: AIUnit = u as AIUnit
		if au.is_dead or au.is_low_aggro_stealth():
			continue
		if not au._active_action_name.is_empty() or au._hurt_timer > 0.0 or au._hurt_flash_timer > 0.0:
			return true
		if au._is_valid_target(au.current_target) and au._compute_net_distance(au.current_target) <= au.data.attack_range + 1.2:
			return true

	# 檢查玩家是否已開戰（正在施放武器動作／受擊／有敵人進 4.5m）
	var hero_node: Node3D = ArenaManager.hero
	if is_instance_valid(hero_node) and int(hero_node.get("current_state")) != 8:
		var h_state: int = int(hero_node.get("current_state"))
		if h_state in [2, 5, 6]:  # ACTION / HURT / STUNNED
			return true
		var aw: Variant = hero_node.get("active_weapon")
		if aw != null and bool(aw.get("is_busy")):
			return true
		for e in ArenaManager.active_enemies:
			if e != null and is_instance_valid(e) and e is Node3D:
				if e.has_method("is_alive") and not bool(e.call("is_alive")):
					continue
				if (e as Node3D).global_position.distance_to(hero_node.global_position) <= 4.5:
					return true
	return false


func _find_best_ranged_enemy_target(only_casting: bool = false, max_range: float = INF) -> Node3D:
	var best: Node3D = null
	var best_rank: int = 999
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var ud: Variant = node.get("data")
		if not (ud is UnitData) or not (ud as UnitData).is_ranged:
			continue
		if only_casting and node is AIUnit and (node as AIUnit)._active_action_name.is_empty():
			continue
		var t3: Node3D = node as Node3D
		var dist: float = global_position.distance_to(t3.global_position)
		if dist > max_range:
			continue
		var rank: int = 0 if (ud as UnitData).unit_id == "enemy_mage" else 1
		if rank < best_rank or (rank == best_rank and dist < best_dist):
			best_rank = rank
			best_dist = dist
			best = t3
	return best


## 計算刺客瞬移落點：優先目標正後方；若被牆壁／邊界卡住則自動改投射側面最近之可站立 NavMesh 位置
func _compute_assassin_ambush_pos(target: Node3D) -> Vector3:
	var t_face_v: Variant = target.get("_facing_dir")
	var t_face: Vector3 = (t_face_v as Vector3) if (t_face_v is Vector3 and (t_face_v as Vector3).length_squared() > 0.01) else (-_dir_to(target))
	t_face.y = 0.0
	t_face = t_face.normalized() if t_face.length_squared() > 0.001 else Vector3.LEFT
	var tr_v: Variant = target.get("collision_radius")
	var tr: float = float(tr_v) if tr_v != null else 0.35
	var desired_dist: float = collision_radius + tr + 0.55
	var min_clear_dist: float = collision_radius + tr + 0.20
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	var back_dir: Vector3 = -t_face

	var nav_map: RID = get_world_3d().navigation_map if get_world_3d() != null else RID()
	var has_nav: bool = nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0

	var ideal_raw: Vector3 = target.global_position + back_dir * desired_dist
	# 依序檢查：正後方 (0°) → 兩側 (±90°) → 斜後方 (±60°) → 斜前方 (±120°) → 正前方 (180°)
	var angles_deg: Array[float] = [0.0, 90.0, -90.0, 60.0, -60.0, 120.0, -120.0, 180.0]
	var fallback_pos: Vector3 = Vector3(clampf(ideal_raw.x, -lim, lim), 0.0, clampf(ideal_raw.z, -lim, lim))
	var best_side_pos: Vector3 = fallback_pos
	var best_side_score: float = INF

	for deg in angles_deg:
		var dir: Vector3 = back_dir.rotated(Vector3.UP, deg_to_rad(deg))
		var raw_cand: Vector3 = target.global_position + dir * desired_dist
		var out_of_bounds: bool = absf(raw_cand.x) > lim or absf(raw_cand.z) > lim
		var cand: Vector3 = Vector3(clampf(raw_cand.x, -lim, lim), 0.0, clampf(raw_cand.z, -lim, lim))
		var nav_shifted: bool = false
		if has_nav:
			var proj: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, cand)
			var proj_xz := Vector3(clampf(proj.x, -lim, lim), 0.0, clampf(proj.z, -lim, lim))
			if Vector2(proj_xz.x - cand.x, proj_xz.z - cand.z).length() > 0.35:
				nav_shifted = true
			cand = proj_xz
		var dist_to_tgt: float = Vector2(cand.x - target.global_position.x, cand.z - target.global_position.z).length()
		if not out_of_bounds and not nav_shifted and dist_to_tgt >= min_clear_dist:
			if deg == 0.0:
				return cand
			var score: float = Vector2(cand.x - ideal_raw.x, cand.z - ideal_raw.z).length()
			if score < best_side_score:
				best_side_score = score
				best_side_pos = cand

	return best_side_pos


## 我方刺客重製「突襲」：僅對敵方遠程單位施放；若目標當下已死則取消完整 CD（改 2.0s 緩衝）並重索敵
func _start_assassin_ambush(target: Variant) -> bool:
	var abort_cd: float = data.get_skill_float("ambush", "abort_cd", ASSASSIN_AMBUSH_ABORT_CD)
	if not _is_valid_target(target) or not _is_ranged_enemy_target(target):
		_skill_cooldowns["ambush"] = abort_cd
		_ambush_target = null
		current_target = _acquire_target()
		return false

	var tgt: Node3D = target as Node3D
	_break_assassin_stealth()
	var old_pos: Vector3 = global_position
	var blink_pos: Vector3 = _compute_assassin_ambush_pos(tgt)
	_spawn_shadow_blink_trail(old_pos, blink_pos)
	global_position = blink_pos
	_facing_dir = _dir_to(tgt)
	_ambush_target = tgt
	_set_skill_cd("ambush")
	_start_melee_skill(
		"ambush",
		tgt,
		0.36,
		data.get_skill_float("ambush", "mult", 1.5),
		data.get_skill_float("ambush", "stun_mult", 1.0),
		0.0
	)
	return true


func _spawn_shadow_blink_trail(from_pos: Vector3, to_pos: Vector3) -> void:
	if get_parent() == null:
		return
	var p0: Vector3 = Vector3(from_pos.x, 0.85, from_pos.z)
	var p1: Vector3 = Vector3(to_pos.x, 0.85, to_pos.z)
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.15:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.10, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.45, 0.90, 1.0, 0.75)
	box.material = mat
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.add_to_group("arena_transient_fx")
	mi.global_position = (p0 + p1) * 0.5
	mi.look_at(p1, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.tween_callback(mi.queue_free)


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
	_is_directional_charge = false
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	collision_mask = GameEvents.LAYER_ENVIRONMENT  # 衝鋒／撲擊暫時忽略單位實體層
	_play_sprite_anim(&"attack2")


## 指向衝鋒技（騎兵衝鋒／腐化盾兵盾衝）：鎖定固定方向衝刺，依物理碰撞等級決定撞開／輕微推擠／遇高階停下
func _start_directional_charge(act_name: String, target: Node3D, dash_speed: float, dash_dist: float, mult: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_dash_speed = maxf(4.0, dash_speed)
	_charge_dist_remaining = maxf(2.0, dash_dist)
	_charge_speed_damp = 1.0
	_is_directional_charge = true
	_charge_hit_targets.clear()
	_action_total = windup + (_charge_dist_remaining / _action_dash_speed) + 0.16
	_action_timer = 0.0
	_action_fired = false
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	collision_mask = GameEvents.LAYER_ENVIRONMENT
	_spawn_charge_indicator(_charge_dist_remaining)
	_play_sprite_anim(&"attack2")


func _spawn_charge_indicator(dist: float) -> void:
	_clear_charge_indicator()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.04, dist)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.32, 0.78, 1.0, 0.35) if data.faction == "ally" else Color(0.95, 0.26, 0.42, 0.38)
	box.material = mat
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = _action_dir * (dist * 0.5) + Vector3(0.0, 0.06, 0.0)
	mi.rotation.y = atan2(_action_dir.x, _action_dir.z)
	_charge_indicator = mi


func _clear_charge_indicator() -> void:
	if _charge_indicator != null and is_instance_valid(_charge_indicator):
		_charge_indicator.queue_free()
	_charge_indicator = null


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

	# 指向衝鋒技（騎兵／腐化盾兵）：前搖站定顯示路線，出手後高速固定方向衝刺並遵守物理碰撞等級
	if _is_directional_charge:
		if _action_timer < _action_windup:
			_move_with_velocity(_compute_knockback_velocity())
			return
		_action_fired = true
		_clear_charge_indicator()
		if _charge_dist_remaining > 0.0:
			_charge_speed_damp = minf(1.0, _charge_speed_damp + delta * 3.0)
			var spd: float = _action_dash_speed * _charge_speed_damp
			var prev_pos: Vector3 = global_position
			var push_res: Dictionary = _move_with_velocity(_action_dir * spd + _compute_knockback_velocity(), true)
			var moved_dist: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
			_charge_dist_remaining -= maxf(moved_dist, spd * delta * 0.5)
			var kb_val: float = float(get_meta("_act_kb", 0.0))
			_deliver_charge_path_hits(_multi_hit_mult, _multi_hit_stun, kb_val)

			# 撞到同等級（其他特種兵）：輕微阻擋減速但不強制中斷衝鋒
			var same_hits: Array = push_res.get("hit_same_tier", []) as Array
			if not same_hits.is_empty():
				_charge_speed_damp = minf(_charge_speed_damp, 0.72)

			# 撞到高等級（首領／玩家）：不可穿透，於對方前方停下結算傷害並結束衝刺
			var higher_hits: Array = push_res.get("blocked_by_higher", []) as Array
			if not higher_hits.is_empty():
				for blocker in higher_hits:
					_try_hit_charge_target(blocker, _multi_hit_mult, _multi_hit_stun, kb_val)
				_charge_dist_remaining = 0.0
				_finish_current_action()
				return

			# 撞到競技場邊界牆時停止衝鋒
			if is_on_wall() or moved_dist < 0.005:
				_charge_dist_remaining = 0.0
		else:
			_move_with_velocity(_compute_knockback_velocity())

		if _charge_dist_remaining <= 0.0 or _action_timer >= _action_total:
			_finish_current_action()
		return

	# 一般衝鋒／撲擊移動（前搖期站定蓄力提示，結束後向前突進）
	if _action_dash_speed > 0.0:
		var dash_vel: Vector3 = _action_dir * _action_dash_speed if (_action_timer >= _action_windup * 0.72 and _action_timer <= _action_total - 0.10) else Vector3.ZERO
		_move_with_velocity(dash_vel + _compute_knockback_velocity(), true)
		if not _action_fired and _action_timer >= _action_windup:
			_action_fired = true
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), data.attack_range + 0.85, 85.0)
		if _action_timer >= _action_total:
			_finish_current_action()
		return

	# 一般前搖命中（近戰／遠程／GROUND_AOE）
	# 刺客突襲目標死亡防呆：若目標於背刺命中前已死亡，取消完整 10s CD 改為 2.0s 緩衝並重新索敵
	if _active_action_name == "ambush" and not _action_fired and not _is_valid_target(_ambush_target):
		var abort_cd: float = data.get_skill_float("ambush", "abort_cd", ASSASSIN_AMBUSH_ABORT_CD)
		_skill_cooldowns["ambush"] = minf(float(_skill_cooldowns.get("ambush", abort_cd)), abort_cd)
		_ambush_target = null
		_cancel_current_action()
		current_target = _acquire_target()
		return

	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		if _active_action_name in ["vine_spike", "corrupt_burst", "ground_slam"]:
			var spec: Dictionary = get_meta("_aoe_spec", {})
			var total_dmg: float = _get_effective_damage() * float(spec.get("mult", 1.2))
			var direct_dmg: float = total_dmg
			var dot_total: float = 0.0
			var dot_dur: float = 0.0
			# 腐化術士傷害拆分：30% 直擊 ＋ 70% 轉為 4.0s 地面持續 DoT
			if _active_action_name == "corrupt_burst":
				var direct_ratio: float = data.get_skill_float("corrupt_burst", "direct_ratio", 0.30)
				var dot_ratio: float = data.get_skill_float("corrupt_burst", "dot_ratio", 0.70)
				dot_dur = data.get_skill_float("corrupt_burst", "dot_duration", 4.0)
				direct_dmg = total_dmg * direct_ratio
				dot_total = total_dmg * dot_ratio
			GroundAoeWarning.spawn(
				get_parent(),
				spec.get("pos", global_position) as Vector3,
				self,
				data.faction,
				float(spec.get("r", 2.2)),
				float(spec.get("t", 1.0)),
				direct_dmg,
				float(spec.get("stun", 1.0)),
				float(spec.get("kb", 0.0)),
				data.is_boss,
				dot_total,
				dot_dur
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
	var candidates: Array = get_tree().get_nodes_in_group(target_group)
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and not candidates.has(forced_taunt_target):
		candidates.append(forced_taunt_target)
	for node in candidates:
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


func _deliver_charge_path_hits(mult: float, stun_m: float, kb: float) -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or _charge_hit_targets.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		if _compute_net_distance(t3) <= 0.45:
			_try_hit_charge_target(t3, mult, stun_m, kb)


func _try_hit_charge_target(target: Variant, mult: float, stun_m: float, kb: float) -> void:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return
	var t3: Node3D = target as Node3D
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	if not t3.is_in_group(target_group) or _charge_hit_targets.has(t3):
		return
	if t3.has_method("is_alive") and not bool(t3.call("is_alive")):
		return
	_charge_hit_targets.append(t3)
	var dmg: float = _get_effective_damage() * mult
	var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
	pkt.set_source_position(global_position)
	if t3.has_method("receive_damage"):
		t3.call("receive_damage", pkt)


func _finish_current_action(apply_recovery_pause: bool = true) -> void:
	var had_action: bool = not _active_action_name.is_empty()
	_active_action_name = ""
	_action_timer = 0.0
	_action_total = 0.0
	_action_fired = false
	_action_dash_speed = 0.0
	_is_directional_charge = false
	_charge_hit_targets.clear()
	_charge_dist_remaining = 0.0
	_charge_speed_damp = 1.0
	_clear_charge_indicator()
	_ambush_target = null
	_multi_hit_remaining = 0
	collision_mask = _normal_collision_mask
	if apply_recovery_pause and had_action and data != null and data.faction == "enemy" and not data.is_boss and mob_post_attack_pause > 0.0:
		_post_attack_pause_timer = maxf(_post_attack_pause_timer, mob_post_attack_pause)


func _cancel_current_action() -> void:
	_finish_current_action(false)


## 英雄反制成功時強制中斷（含首領「腐化守將」）
func on_counter_interrupted(_counter_label: String) -> void:
	if is_dead:
		return
	_cancel_current_action()
	_counter_stagger_timer = 1.2


## 輕微硬直與強制中斷（供權杖精準格擋 360° 環形聖光波、長矛保齡球撞擊等使用；首領免疫波及中斷）
func apply_light_stagger(duration: float) -> void:
	if is_dead or (data != null and data.is_boss):
		return
	_cancel_current_action()
	_hurt_timer = maxf(_hurt_timer, duration)
	_hurt_flash_timer = maxf(_hurt_flash_timer, 0.16)


## 長矛右鍵柄擊微撤「保齡球碰撞效應」：進入 0.5s 擊飛／撞擊狀態（乘算 Engine.time_scale）
func start_bowling_knockback(
	attacker: Variant,
	dir: Vector3,
	knockback_dist: float,
	duration: float,
	collision_dmg: float,
	stagger_dur: float = 0.6,
	slow_dur: float = 2.0
) -> void:
	if is_dead or (data != null and data.is_boss):
		return
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() <= 0.0001:
		return
	var dur: float = maxf(0.10, duration)
	_cancel_current_action()
	_knockback_dir = flat_dir.normalized()
	_knockback_duration = dur
	_knockback_timer = dur
	_knockback_speed = (2.0 * maxf(0.5, knockback_dist)) / dur
	_hurt_timer = maxf(_hurt_timer, dur)
	_bowling_timer = dur
	_bowling_attacker = attacker
	_bowling_damage = maxf(0.0, collision_dmg)
	_bowling_stagger = stagger_dur
	_bowling_slow_duration = slow_dur
	_bowling_hit_targets.clear()
	_bowling_hit_targets.append(self)


func _tick_bowling_collisions() -> void:
	var group_name: String = "enemy_units" if (data != null and data.faction == "enemy") else "ally_units"
	var my_r: float = data.collision_radius if data != null else 0.35
	for node in get_tree().get_nodes_in_group(group_name):
		if node == self or not is_instance_valid(node) or not (node is Node3D) or _bowling_hit_targets.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var other: Node3D = node as Node3D
		var other_r: float = 0.35
		var od: Variant = other.get("data")
		if od is UnitData:
			other_r = (od as UnitData).collision_radius
		var dist: float = Vector2(other.global_position.x - global_position.x, other.global_position.z - global_position.z).length()
		if dist <= my_r + other_r + 0.55:
			_bowling_hit_targets.append(other)
			var pkt := DamagePacket.create(_bowling_attacker, "player", DamagePacket.AttackType.MELEE, _bowling_damage, 0.5, false, 1.4)
			pkt.causes_hitstun = false
			pkt.set_source_position(global_position)
			pkt.hit_style = "normal"
			pkt.statuses_to_apply.append({"id": "slow_40", "duration": _bowling_slow_duration, "intensity": 1.0})
			if other.has_method("receive_damage"):
				other.call("receive_damage", pkt)
			if other.has_method("apply_light_stagger"):
				other.call("apply_light_stagger", _bowling_stagger)
			GameEvents.counter_triggered.emit("撞擊!", other.global_position + Vector3(0.0, 1.9, 0.0))


## 統一受擊管線
func receive_damage(packet: DamagePacket) -> float:
	if packet == null or is_dead:
		return 0.0

	# 刺客潛行破隱：只要自身受擊即立刻解除潛行進入戰鬥
	if _is_stealth_standby and packet.base_damage > 0.0:
		_break_assassin_stealth()

	# 我方刺客被動「影步閃避」：30% 機率完全閃避（免疫該次傷害與暈眩，跳青白小字 DODGE）
	if packet.base_damage > 0.0 and data != null and data.skills.has("shadow_dodge"):
		var dodge_chance: float = data.get_skill_float("shadow_dodge", "chance", 0.30)
		if randf() < dodge_chance:
			GameEvents.damage_number_requested.emit(0.0, global_position + Vector3(0.0, data.collision_height + 0.35, 0.0), "dodge")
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
			_knockback_duration = KNOCKBACK_DURATION
			_knockback_timer = KNOCKBACK_DURATION
			_knockback_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	if current_hp <= 0.0:
		_die()
		return actual

	var triggered_stun: bool = false
	if is_instance_valid(stun_component):
		triggered_stun = stun_component.add_stun_from_damage(actual, packet.get_effective_stun_multiplier(), packet.is_direct_hit, false, packet.allow_stun_accumulation)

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
	_clear_charge_indicator()
	if _corrupt_aura_root != null and is_instance_valid(_corrupt_aura_root):
		_corrupt_aura_root.visible = false
	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.visible = false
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


## H1 嘲諷白名單接口（供權杖+盾 Q 聖盾近衛跳砸呼叫；對首領僅強制轉移目標不打斷首領紅圈）
func apply_taunt(taunter: Variant, duration: float) -> void:
	if is_dead or taunter == null or not is_instance_valid(taunter) or not (taunter is Node3D):
		return
	forced_taunt_target = taunter
	taunt_timer = maxf(taunt_timer, duration)
	current_target = taunter


func clear_taunt_if_matches(taunter: Variant) -> void:
	if forced_taunt_target == taunter:
		forced_taunt_target = null
		taunt_timer = 0.0
		if current_target == taunter:
			current_target = null


func _acquire_target() -> Node3D:
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and forced_taunt_target is Node3D:
		var tt: Node3D = forced_taunt_target as Node3D
		if not tt.is_queued_for_deletion():
			return tt
	var enemy_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var best: Node3D = null
	var best_rank: int = 999
	var best_score: float = INF
	var is_assassin: bool = data.unit_id == "ally_assassin"
	var max_detect_dist: float = BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult)
	var fallback_best: Node3D = null
	var fallback_score: float = INF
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
		# 細劍煙霧隱匿：玩家身處煙霧圈且未現形時，非首領敵方小怪無法索敵（首領除外）
		if data.faction == "enemy" and not data.is_boss and node == ArenaManager.hero:
			if node.has_method("is_smoke_hidden_from_mobs") and bool(node.call("is_smoke_hidden_from_mobs")):
				continue
		var t3 := node as Node3D
		var dist: float = global_position.distance_to(t3.global_position)
		# 低仇恨潛行待命中的刺客：敵人距離 > 3.5m 時忽略不主動索敵
		if t3.has_method("is_low_aggro_stealth") and bool(t3.call("is_low_aggro_stealth")) and dist > ASSASSIN_STEALTH_BREAK_DIST:
			continue
		if dist < fallback_score:
			fallback_score = dist
			fallback_best = t3
		if dist > max_detect_dist:
			continue
		if is_assassin:
			# 刺客嚴格分級優先（鎖敵範圍 1.3x）：敵方法師 (enemy_mage) 最高 > 其他敵方遠程 > 最近敵人
			var rank: int = 2
			var ud: Variant = t3.get("data")
			if ud is UnitData:
				var udata: UnitData = ud as UnitData
				if udata.unit_id == "enemy_mage":
					rank = 0
				elif udata.is_ranged:
					rank = 1
			if rank < best_rank or (rank == best_rank and dist < best_score):
				best_rank = rank
				best_score = dist
				best = t3
		else:
			var score: float = dist
			# 騎兵優先切後排（腐化術士、腐化植物）
			if data.prefer_backline:
				var ud: Variant = t3.get("data")
				if ud is UnitData and (ud as UnitData).formation_row == "back":
					score *= 0.45
			if score < best_score:
				best_score = score
				best = t3
	return best if best != null else fallback_best


func _is_valid_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not (target is Node3D):
		return false
	var t: Node3D = target as Node3D
	if t.is_queued_for_deletion():
		return false
	# H1 嘲諷白名單：被聖盾近衛嘲諷期間允許鎖定該無敵隨從
	if taunt_timer > 0.0 and t == forced_taunt_target:
		return true
	if t.has_method("is_untargetable") and bool(t.call("is_untargetable")):
		return false
	if t.has_method("is_alive") and not bool(t.call("is_alive")):
		return false
	if is_instance_valid(ArenaManager.hero) and t == ArenaManager.hero and int(t.get("current_state")) == 8:
		return false
	# 細劍煙霧隱匿：非首領小怪於玩家隱入煙霧時立刻失去索敵（首領不受影響）
	if data != null and data.faction == "enemy" and not data.is_boss and is_instance_valid(ArenaManager.hero) and t == ArenaManager.hero:
		if t.has_method("is_smoke_hidden_from_mobs") and bool(t.call("is_smoke_hidden_from_mobs")):
			return false
	return true


func _compute_swarm_separation_vector() -> Vector3:
	if data == null or data.faction != "enemy" or data.is_boss:
		return Vector3.ZERO
	if swarm_separation_radius <= 0.05 or swarm_separation_strength <= 0.01:
		return Vector3.ZERO
	var sep := Vector3.ZERO
	var count: int = 0
	var rad_sq: float = swarm_separation_radius * swarm_separation_radius
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if node == self or not is_instance_valid(node) or not (node is Node3D):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var other: Node3D = node as Node3D
		var diff := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
		var d_sq: float = diff.length_squared()
		if d_sq < rad_sq and d_sq > 0.0001:
			var d: float = sqrt(d_sq)
			var weight: float = (swarm_separation_radius - d) / swarm_separation_radius
			sep += (diff / d) * weight
			count += 1
		elif d_sq <= 0.0001:
			sep += Vector3(_ambush_flank_sign, 0.0, 0.35).normalized()
			count += 1
	if count == 0:
		return Vector3.ZERO
	var mag: float = minf(sep.length(), 1.35)
	return sep.normalized() * (mag * swarm_separation_strength)


func _count_closer_melee_peers(target: Node3D, my_net_dist: float) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var close_cap: float = data.attack_range + 0.70
	var count: int = 0
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if node == self or not is_instance_valid(node) or not (node is AIUnit):
			continue
		var other: AIUnit = node as AIUnit
		if other.is_dead or other.data == null or other.data.is_boss or other.data.is_ranged:
			continue
		if other.current_target != target:
			continue
		var other_dist: float = other._compute_net_distance(target)
		if other_dist <= close_cap and (other_dist < my_net_dist - 0.05 or (absf(other_dist - my_net_dist) <= 0.05 and other.get_instance_id() < get_instance_id())):
			count += 1
	return count


func _navigate_toward(dest: Vector3, speed_factor: float) -> void:
	var spd: float = _get_effective_move_speed() * speed_factor
	var sep_vec: Vector3 = _compute_swarm_separation_vector()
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
		var blended_desired: Vector3 = desired_vel + sep_vec
		if blended_desired.length() > spd * 1.15:
			blended_desired = blended_desired.normalized() * (spd * 1.15)
		nav_agent.set_velocity(blended_desired)
		var move_v: Vector3 = (_rvo_velocity + sep_vec * 0.55) if _has_rvo_velocity else blended_desired
		if move_v.length() > spd * 1.15:
			move_v = move_v.normalized() * (spd * 1.15)
		if move_v.length_squared() > 0.04:
			_facing_dir = Vector3(move_v.x, 0.0, move_v.z).normalized()
		_move_with_velocity(move_v + _compute_knockback_velocity())
	else:
		var to_d := Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
		if to_d.length_squared() > 0.01:
			desired_vel = to_d.normalized() * spd
			_facing_dir = to_d.normalized()
		var move_v: Vector3 = desired_vel + sep_vec
		if move_v.length() > spd * 1.15:
			move_v = move_v.normalized() * (spd * 1.15)
		_move_with_velocity(move_v + _compute_knockback_velocity())


func _on_rvo_velocity_computed(safe_velocity: Vector3) -> void:
	_rvo_velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	_has_rvo_velocity = true


func _move_with_velocity(vel: Vector3, is_charging: bool = false) -> Dictionary:
	velocity = Vector3(vel.x, 0.0, vel.z)
	move_and_slide()
	global_position.y = 0.0
	var push_res: Dictionary = ArenaManager.resolve_tier_push(self, vel, is_charging)
	global_position.x = clampf(global_position.x, -ArenaManager.ARENA_HALF_EXTENT + collision_radius, ArenaManager.ARENA_HALF_EXTENT - collision_radius)
	global_position.z = clampf(global_position.z, -ArenaManager.ARENA_HALF_EXTENT + collision_radius, ArenaManager.ARENA_HALF_EXTENT - collision_radius)
	return push_res


func _compute_knockback_velocity() -> Vector3:
	if _knockback_timer <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(_knockback_timer / maxf(0.05, _knockback_duration), 0.0, 1.0)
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
	if data != null and data.faction == "enemy" and not data.is_boss:
		mult *= mob_chase_speed_mult
	return data.move_speed * mult


func _get_effective_damage() -> float:
	var mult: float = status_manager.get_damage_dealt_multiplier() if is_instance_valid(status_manager) else 1.0
	return data.base_damage * mult


## 建立視覺外觀（Tiny Swords 3D AnimatedSprite3D + 差異化 Placeholder 自動降級）
func _build_visual_representation() -> void:
	if TinySwordsSpriteFactory.has_sprite_frames(data.visual_mode):
		_anim_sprite = AnimatedSprite3D.new()
		_anim_sprite.sprite_frames = TinySwordsSpriteFactory.get_sprite_frames(data.visual_mode)
		_anim_sprite.pixel_size = 0.0115
		_anim_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		# 依 192×192 精靈圖實際腳底像素高度貼齊 y=0，確保地面指示器圓心正對角色雙腳
		var foot_y: float = 0.74 if data.visual_mode == "blue_lancer" else 0.50
		_anim_sprite.position = Vector3(0.0, foot_y, 0.0)
		_anim_sprite.play(&"idle")
		visual_root.add_child(_anim_sprite)
		return

	var col: Color = data.placeholder_color
	var h: float = data.collision_height
	var r: float = data.collision_radius

	match data.placeholder_style:
		"spearman":
			# 圓頭盔長矛兵降級外觀（當 assets/units/blue_lancer/ 尚未匯入時顯示）
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.48, 0.0), Vector3(r * 1.75, h * 0.92, r * 1.75), col)
			var helm := SphereMesh.new()
			helm.radius = 0.28
			helm.height = 0.44
			_add_raw_mesh(helm, Vector3(0.0, h * 0.88, 0.0), Color(0.76, 0.84, 0.94, 1.0))
			_add_box_part(Vector3(0.08, 0.08, 1.95), Vector3(0.28, 0.88, 0.65), Color(0.62, 0.42, 0.24, 1.0))
			_add_box_part(Vector3(0.14, 0.10, 0.36), Vector3(0.28, 0.88, 1.72), Color(0.90, 0.95, 1.0, 1.0))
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


## 腐化盾兵小範圍腐化光環建置（暗紫色地面圈圈＋外環，每秒持續 3 點傷害不累暈）
func _build_corrupt_aura_if_needed() -> void:
	if data == null or not data.skills.has("corrupt_aura"):
		return
	_has_corrupt_aura = true
	_corrupt_aura_dps = data.get_skill_float("corrupt_aura", "dps", 3.0)
	_corrupt_aura_radius = data.get_skill_float("corrupt_aura", "radius", 2.6)
	_corrupt_aura_tick = maxf(0.2, data.get_skill_float("corrupt_aura", "tick", 0.5))
	_corrupt_aura_acc = 0.0
	_corrupt_aura_time = 0.0

	_corrupt_aura_root = Node3D.new()
	_corrupt_aura_root.position = Vector3(0.0, 0.04, 0.0)
	add_child(_corrupt_aura_root)

	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = _corrupt_aura_radius
	cyl.bottom_radius = _corrupt_aura_radius
	cyl.height = 0.02
	_corrupt_aura_disc_mat = StandardMaterial3D.new()
	_corrupt_aura_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_corrupt_aura_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_corrupt_aura_disc_mat.albedo_color = Color(0.36, 0.08, 0.48, 0.22)
	cyl.material = _corrupt_aura_disc_mat
	disc.mesh = cyl
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corrupt_aura_root.add_child(disc)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, _corrupt_aura_radius - 0.10)
	torus.outer_radius = _corrupt_aura_radius
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.66, 0.18, 0.86, 0.72)
	torus.material = rmat
	ring.mesh = torus
	ring.position.y = 0.02
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corrupt_aura_root.add_child(ring)


func _tick_corrupt_aura(delta: float) -> void:
	_corrupt_aura_time += delta
	_corrupt_aura_acc += delta
	if _corrupt_aura_disc_mat != null:
		var pulse: float = 0.17 + 0.08 * (0.5 + 0.5 * sin(_corrupt_aura_time * 4.5))
		_corrupt_aura_disc_mat.albedo_color = Color(0.36, 0.08, 0.48, pulse)

	var tick_dmg: float = _corrupt_aura_dps * _corrupt_aura_tick
	while _corrupt_aura_acc >= _corrupt_aura_tick:
		_corrupt_aura_acc -= _corrupt_aura_tick
		var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
		for node in get_tree().get_nodes_in_group(target_group):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.has_method("is_alive") and not bool(node.call("is_alive")):
				continue
			var t3 := node as Node3D
			var tr_val: Variant = t3.get("collision_radius")
			var target_r: float = float(tr_val) if tr_val != null else 0.45
			var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
			if dist <= _corrupt_aura_radius + target_r:
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.GROUND_AOE, tick_dmg, 0.0, false, 0.0)
				pkt.set_source_position(global_position)
				pkt.causes_hitstun = false
				pkt.hit_style = "dot"
				if t3.has_method("receive_damage"):
					t3.call("receive_damage", pkt)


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
	var alpha: float = 0.42 if _is_stealth_standby else 1.0

	# 蓄力微抬／膨脹提示，出手後復原
	visual_root.position.y = 0.12 if is_winding_up else 0.0
	visual_root.scale = Vector3(1.07, 1.08, 1.07) if is_winding_up else Vector3.ONE

	if is_instance_valid(name_label):
		if is_winding_up:
			name_label.text = "⚠ " + data.display_name + "!"
		elif _is_stealth_standby:
			name_label.text = "[潛行] " + data.display_name
		else:
			name_label.text = data.display_name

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

	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.visible = not is_dead
		if not is_dead:
			ground_facing_indicator.set_facing_dir(_facing_dir)
			ground_facing_indicator.set_opacity_multiplier(0.35 if _is_stealth_standby else 1.0)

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
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(true)
	if status_id == "stun" or status_id == "freeze":
		_cancel_current_action()


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
