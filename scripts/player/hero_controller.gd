extends CharacterBody3D
## 主角控制器（Phase 1 Step 3：移動／瞄準分離 + 生存系統 + 五大武器 + Shift 輪盤整合）
## 嚴格對齊企劃書 3.2 / 4.2～4.4 / 5.1～5.5 / 7.1～7.2 / 9.1～9.3 節定案數值。

enum HeroState {
	IDLE,
	MOVE,
	ACTION,
	DODGE,
	POTION,
	HURT,
	STUNNED,
	FROZEN,
	DEAD,
}

## 數學瞄準平面：英雄腰部高度 y = 0.9m（不佔用物理層，消除斜角鏡頭視差）
const AIM_PLANE: Plane = Plane(Vector3.UP, 0.9)

## 企劃書定案數值常數
const DODGE_DURATION: float = 0.55
const DODGE_DISTANCE: float = 3.5
const DODGE_IFRAME_DURATION: float = 0.30
const DODGE_STAMINA_COST: float = 12.5          # 全域耐力消耗 -50%（25 → 12.5）

const POTION_INSTANT_HEAL_RATIO: float = 0.15   # 135 HP (900 HP 基準)
const POTION_HOT_DURATION: float = 4.0          # 總計 8 跳 × 33.75 = 270 HP (30%)
const POTION_HOT_TICK_HEAL: float = 33.75
const POTION_STIFF_DURATION: float = 0.50

const HURT_STUN_DURATION: float = 0.20
const KNOCKBACK_DURATION: float = 0.20
const PLAYER_STUN_DURATION: float = 2.0         # 單位 4.0s / 玩家 2.0s
const SHIFT_WHEEL_HOLD_THRESHOLD: float = 0.18  # Shift 短按切上一把／長按展開輪盤門檻

## 物理實體層僅與環境牆壁硬碰撞；單位間推擠統一依物理碰撞等級（玩家 4 > 首領 3 > 特種兵 2 > 小兵 1）結算
const NORMAL_COLLISION_MASK: int = GameEvents.LAYER_ENVIRONMENT
const DODGE_COLLISION_MASK: int = GameEvents.LAYER_ENVIRONMENT

var collision_radius: float = 0.45
var collision_tier: int = ArenaManager.COLLISION_TIER_PLAYER

@export var move_speed: float = 4.8             # 基礎移速 4.8 m/s
@export var base_max_hp: float = 900.0          # 正式定案基礎生命值 900 HP（受玩家血量倍率調節）
@export var max_hp: float = 900.0               # 實際生效生命上限（預設 100% = 900 HP，暈眩門檻 20% = 180）
@export var base_attack: float = 25.0           # 基礎攻擊基準值 25
@export var max_stamina: float = 100.0          # 耐力上限 100
@export var stamina_regen_delay: float = 0.75   # 脫離耗耐動作 0.75s 後回復
@export var stamina_regen_rate: float = 20.0    # 每秒回復 20 點
@export var max_potions: int = 3                # 最多持有 3 瓶
@export var max_resonance: float = 100.0        # 共鳴上限 100.0
@export var resonance_regen_rate: float = 1.5   # 每秒自動回復 +1.5
@export var show_aim_debug_indicator: bool = true

## 嚴格分離之移動向量與瞄準向量（嚴禁合併為單一 facing_dir）
var move_dir: Vector3 = Vector3.ZERO
var aim_dir: Vector3 = Vector3.RIGHT
var aim_world_point: Vector3 = Vector3.RIGHT

## 核心生存數值
var current_hp: float = 900.0
var current_stamina: float = 100.0
var current_potions: int = 3
var current_resonance: float = 0.0

## 狀態機與計時器
var current_state: HeroState = HeroState.IDLE
var current_weapon_id: int = 0
var last_weapon_id: int = 1
var pending_weapon_id: int = -1

var weapons: Array[WeaponBase] = []
var active_weapon: WeaponBase = null

var _shift_holding: bool = false
var _shift_hold_timer: float = 0.0
var _shift_wheel_open: bool = false
var _shift_open_pos: Vector2 = Vector2.ZERO

var stamina_regen_delay_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_dir: Vector3 = Vector3.RIGHT
var potion_stiff_timer: float = 0.0
var hurt_timer: float = 0.0
var hurt_flash_timer: float = 0.0
var invincible_timer: float = 0.0               # 閃避無敵（隨 time_scale）
var realtime_invincible_timer: float = 0.0      # 精準格擋 1.0s 真實時間無敵

var knockback_timer: float = 0.0
var knockback_initial_speed: float = 0.0
var knockback_dir: Vector3 = Vector3.ZERO

@onready var visual_sprite: AnimatedSprite3D = $VisualSprite
@onready var hurtbox: Area3D = $Hurtbox
@onready var status_manager: StatusManager = $StatusManager
@onready var stun_component: StunComponent = $StunComponent
@onready var aim_reticle: MeshInstance3D = $AimReticle
@onready var aim_arrow: MeshInstance3D = $AimArrow


func _ready() -> void:
	collision_layer = GameEvents.LAYER_PLAYER_BODY
	collision_mask = NORMAL_COLLISION_MASK
	add_to_group("ally_units")
	add_to_group("player")

	if is_instance_valid(hurtbox):
		hurtbox.collision_layer = GameEvents.LAYER_ALLY_HURTBOX
		hurtbox.collision_mask = 0

	if is_instance_valid(visual_sprite):
		visual_sprite.pixel_size = 0.007
		visual_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		visual_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		visual_sprite.play(&"idle")

	if is_instance_valid(aim_reticle):
		aim_reticle.visible = show_aim_debug_indicator
		aim_reticle.top_level = true
	if is_instance_valid(aim_arrow):
		aim_arrow.visible = show_aim_debug_indicator

	_setup_combat_components()
	_setup_weapons()

	# 套用目前 ArenaManager 之玩家血量倍率
	apply_hp_multiplier(ArenaManager.player_hp_mult)

	GameEvents.battle_started.connect(_on_battle_reset_requested)
	GameEvents.battle_cleared.connect(_on_battle_cleared)

	ArenaManager.register_hero(self)
	_emit_all_telemetry()


## 即時隨玩家血量倍率調節棒更新 Max HP / 當前 HP 比例 / 20% 暈眩門檻
func apply_hp_multiplier(mult: float) -> void:
	var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
	max_hp = maxf(1.0, base_max_hp * mult)
	if current_state != HeroState.DEAD:
		current_hp = clampf(max_hp * ratio, 1.0 if current_hp > 0.0 else 0.0, max_hp)
	if is_instance_valid(stun_component):
		stun_component.update_max_hp(max_hp)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)


func _setup_combat_components() -> void:
	if is_instance_valid(status_manager):
		status_manager.is_ally_or_player = true
		status_manager.has_ice_cc_dr = true
		status_manager.empower_bonus = 0.20
		status_manager.status_applied.connect(_on_status_applied)
		status_manager.status_removed.connect(_on_status_removed)
		status_manager.dot_tick.connect(_on_dot_tick)
		status_manager.hot_tick.connect(_on_hot_tick)

	if is_instance_valid(stun_component):
		stun_component.configure(max_hp, PLAYER_STUN_DURATION)
		stun_component.stun_changed.connect(_on_stun_changed)
		stun_component.stun_triggered.connect(_on_stun_triggered)


func _setup_weapons() -> void:
	var weapon_root := Node.new()
	weapon_root.name = "Weapons"
	add_child(weapon_root)

	var instances: Array[WeaponBase] = [
		WeaponKatana.new(),
		WeaponScepterShield.new(),
		WeaponSpear.new(),
		WeaponCrossbow.new(),
		WeaponRapierBuckler.new(),
	]
	var res_paths: Array[String] = [
		"res://resources/weapons/katana.tres",
		"res://resources/weapons/scepter_shield.tres",
		"res://resources/weapons/spear.tres",
		"res://resources/weapons/crossbow.tres",
		"res://resources/weapons/rapier_buckler.tres",
	]

	weapons.clear()
	for i in range(instances.size()):
		var w: WeaponBase = instances[i]
		var wd: WeaponData = load(res_paths[i]) as WeaponData
		weapon_root.add_child(w)
		w.setup(self, wd)
		weapons.append(w)

	current_weapon_id = 0
	last_weapon_id = 1
	active_weapon = weapons[0]
	active_weapon.on_equip()
	GameEvents.weapon_switched.emit(current_weapon_id, active_weapon.data.weapon_name)


func _physics_process(delta: float) -> void:
	var unscaled_dt: float = delta / maxf(Engine.time_scale, 0.0001)
	_update_timers(delta, unscaled_dt)
	_update_aim_from_mouse()

	if current_state == HeroState.DEAD:
		_close_wheel_if_open()
		_update_visuals()
		return

	_handle_shift_weapon_wheel(unscaled_dt)
	_handle_survival_and_weapon_inputs(delta)

	if active_weapon != null:
		active_weapon.tick(delta)

	_process_state_movement(delta)
	_try_consume_pending_weapon_switch()
	_update_stamina_and_resonance(delta)
	_update_visuals()


func _update_timers(delta: float, unscaled_dt: float) -> void:
	if invincible_timer > 0.0:
		invincible_timer = maxf(0.0, invincible_timer - delta)
	if realtime_invincible_timer > 0.0:
		realtime_invincible_timer = maxf(0.0, realtime_invincible_timer - unscaled_dt)
	if hurt_flash_timer > 0.0:
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - delta)
	if knockback_timer > 0.0:
		knockback_timer = maxf(0.0, knockback_timer - delta)


## Shift 短按 (<0.18s) 切回上一把；長按 (>=0.18s) 展開 5 格圓形輪盤（動作中觸發僅暫存 pending_weapon_id）
func _handle_shift_weapon_wheel(unscaled_dt: float) -> void:
	if Input.is_action_just_pressed("switch_weapon"):
		_shift_holding = true
		_shift_hold_timer = 0.0
		_shift_wheel_open = false
		_shift_open_pos = get_viewport().get_mouse_position()

	if _shift_holding:
		_shift_hold_timer += unscaled_dt
		if not _shift_wheel_open and _shift_hold_timer >= SHIFT_WHEEL_HOLD_THRESHOLD:
			_shift_wheel_open = true
			GameEvents.weapon_wheel_toggled.emit(true, _shift_open_pos)

		if not Input.is_action_pressed("switch_weapon"):
			var was_wheel: bool = _shift_wheel_open
			var selected_id: int = -1
			if was_wheel:
				selected_id = _query_wheel_selected_sector()
				GameEvents.weapon_wheel_toggled.emit(false, Vector2.ZERO)
			else:
				selected_id = last_weapon_id

			_shift_holding = false
			_shift_hold_timer = 0.0
			_shift_wheel_open = false

			if selected_id >= 0 and selected_id < weapons.size():
				request_weapon_switch(selected_id)


func _close_wheel_if_open() -> void:
	if _shift_wheel_open:
		_shift_wheel_open = false
		_shift_holding = false
		GameEvents.weapon_wheel_toggled.emit(false, Vector2.ZERO)


func _query_wheel_selected_sector() -> int:
	var wheels: Array[Node] = get_tree().get_nodes_in_group("radial_weapon_wheel")
	for w in wheels:
		if w.has_method("compute_sector_at_mouse"):
			return int(w.call("compute_sector_at_mouse"))
	return -1


## 武器切換防呆：僅允許於 IDLE / MOVE 立即完成切換；動作期間暫存 pending_weapon_id
func request_weapon_switch(target_id: int) -> void:
	if target_id < 0 or target_id >= weapons.size():
		return
	if target_id == current_weapon_id:
		pending_weapon_id = -1
		return
	if can_switch_weapon_now():
		_apply_weapon_switch(target_id)
	else:
		pending_weapon_id = target_id


func _try_consume_pending_weapon_switch() -> void:
	if pending_weapon_id >= 0 and can_switch_weapon_now():
		var target_id: int = pending_weapon_id
		pending_weapon_id = -1
		if target_id != current_weapon_id:
			_apply_weapon_switch(target_id)


func _apply_weapon_switch(target_id: int) -> void:
	if active_weapon != null:
		active_weapon.on_unequip()
	last_weapon_id = current_weapon_id
	current_weapon_id = target_id
	active_weapon = weapons[current_weapon_id]
	active_weapon.on_equip()
	GameEvents.weapon_switched.emit(current_weapon_id, active_weapon.data.weapon_name)


func _handle_survival_and_weapon_inputs(delta: float) -> void:
	# 翻滾期間：通知武器（供十字弓 0.25s～0.50s 翻滾精準裝填判定）
	if current_state == HeroState.DODGE:
		if active_weapon != null:
			active_weapon.on_dodge_frame(DODGE_DURATION - dodge_timer)
		return

	# 硬控場／受擊／喝藥僵直中不接受其他動作指令
	if current_state in [HeroState.STUNNED, HeroState.FROZEN, HeroState.HURT, HeroState.POTION]:
		return

	# Q 恢復藥劑：允許在待機／移動狀態且不受耐力歸零影響
	if (active_weapon == null or not active_weapon.is_busy) and Input.is_action_just_pressed("use_potion"):
		try_use_potion()
		return

	# Space 閃避翻滾：待機／移動或非僵直狀態觸發（可取消普通移動）
	if (active_weapon == null or not active_weapon.is_busy) and Input.is_action_just_pressed("dodge"):
		try_dodge()
		return

	# 自走棋式單點放置模式：左鍵點草地生成 1 隻單位（不觸發主角攻擊）；右鍵／ESC 退出放置模式
	if ArenaManager.is_placement_mode_active():
		if Input.is_key_pressed(KEY_ESCAPE):
			ArenaManager.clear_placement_mode()
			return
		if not is_pointer_over_blocking_ui():
			if Input.is_action_just_pressed("attack_light"):
				ArenaManager.spawn_single_unit_at(ArenaManager.placement_unit_id, aim_world_point)
				return
			if Input.is_action_just_pressed("attack_heavy"):
				ArenaManager.clear_placement_mode()
				return
		return

	# 武器攻擊／格擋／招架／裝填輸入（輪盤展開或游標停於 MOUSE_FILTER_STOP UI 時不穿透觸發攻擊）
	if active_weapon != null and not _shift_wheel_open and not is_pointer_over_blocking_ui():
		active_weapon.handle_input(delta)


func is_pointer_over_blocking_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var curr: Node = hovered
	while curr != null and curr is Control:
		if (curr as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			return true
		curr = curr.get_parent()
	return false


func _process_state_movement(delta: float) -> void:
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	move_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized() if input_vec.length_squared() > 0.0001 else Vector3.ZERO

	var speed_mult: float = status_manager.get_move_speed_multiplier() if is_instance_valid(status_manager) else 1.0
	var kb_velocity: Vector3 = _compute_knockback_velocity()

	# 若正在執行武器動作（且未處於 DODGE / POTION / HURT / STUNNED / FROZEN）
	if current_state not in [HeroState.DODGE, HeroState.POTION, HeroState.HURT, HeroState.STUNNED, HeroState.FROZEN]:
		if active_weapon != null and active_weapon.is_busy:
			current_state = HeroState.ACTION
			collision_mask = DODGE_COLLISION_MASK if active_weapon.ignore_unit_bodies_during_action else NORMAL_COLLISION_MASK
			if active_weapon.is_action_blocking_movement():
				velocity = active_weapon.get_action_velocity() + kb_velocity
			else:
				var w_mult: float = active_weapon.get_move_speed_multiplier()
				velocity = move_dir * (move_speed * speed_mult * w_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			if not is_ignoring_unit_collision():
				ArenaManager.resolve_tier_push(self, velocity, active_weapon.ignore_unit_bodies_during_action)
			return
		elif current_state == HeroState.ACTION:
			collision_mask = NORMAL_COLLISION_MASK
			current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE

	match current_state:
		HeroState.DODGE:
			dodge_timer -= delta
			var dodge_speed: float = DODGE_DISTANCE / DODGE_DURATION
			velocity = dodge_dir * dodge_speed
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			if dodge_timer <= 0.0:
				_end_dodge()

		HeroState.POTION:
			potion_stiff_timer -= delta
			velocity = move_dir * (move_speed * speed_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)
			if potion_stiff_timer <= 0.0:
				current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE

		HeroState.HURT:
			hurt_timer -= delta
			velocity = kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)
			if hurt_timer <= 0.0:
				_return_from_interrupt()

		HeroState.STUNNED, HeroState.FROZEN:
			velocity = kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, Vector3.ZERO, false)

		_:
			current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE
			velocity = move_dir * (move_speed * speed_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)


func _update_stamina_and_resonance(delta: float) -> void:
	if stamina_regen_delay_timer > 0.0:
		stamina_regen_delay_timer = maxf(0.0, stamina_regen_delay_timer - delta)
	elif current_stamina < max_stamina:
		current_stamina = minf(max_stamina, current_stamina + stamina_regen_rate * delta)
		GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)

	if current_resonance < max_resonance:
		current_resonance = minf(max_resonance, current_resonance + resonance_regen_rate * delta)
		GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)


func can_spend_stamina(cost: float) -> bool:
	if cost <= 0.0:
		return true
	return current_stamina > 0.0


func spend_stamina(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if current_stamina <= 0.0:
		return false
	current_stamina = maxf(0.0, current_stamina - cost)
	stamina_regen_delay_timer = stamina_regen_delay
	GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)
	return true


func add_resonance(amount: float) -> void:
	if amount == 0.0:
		return
	current_resonance = clampf(current_resonance + amount, 0.0, max_resonance)
	GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)


func grant_realtime_invincibility(duration: float) -> void:
	realtime_invincible_timer = maxf(realtime_invincible_timer, duration)


func play_weapon_animation(anim_name: StringName) -> void:
	if is_instance_valid(visual_sprite) and visual_sprite.sprite_frames != null:
		if visual_sprite.sprite_frames.has_animation(anim_name):
			visual_sprite.play(anim_name)


func try_dodge() -> bool:
	if current_state not in [HeroState.IDLE, HeroState.MOVE]:
		return false
	if not spend_stamina(DODGE_STAMINA_COST):
		return false

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_vec.length_squared() > 0.0001:
		dodge_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized()
	else:
		dodge_dir = aim_dir if aim_dir.length_squared() > 0.0001 else Vector3.RIGHT

	if active_weapon != null:
		active_weapon.on_dodge_started()

	dodge_timer = DODGE_DURATION
	invincible_timer = maxf(invincible_timer, DODGE_IFRAME_DURATION)
	collision_mask = DODGE_COLLISION_MASK
	current_state = HeroState.DODGE
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"dodge")
	return true


func _end_dodge() -> void:
	dodge_timer = 0.0
	collision_mask = NORMAL_COLLISION_MASK
	if current_state == HeroState.DODGE:
		current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE


func try_use_potion() -> bool:
	if current_potions <= 0:
		return false
	if current_state not in [HeroState.IDLE, HeroState.MOVE]:
		return false

	current_potions -= 1
	GameEvents.hero_potion_changed.emit(current_potions, max_potions)

	heal(max_hp * POTION_INSTANT_HEAL_RATIO)
	if is_instance_valid(status_manager):
		# 4.0s 共 8 跳合計回復 30% Max HP（隨玩家血量倍率等比換算）
		var tick_heal: float = (max_hp * 0.30) / 8.0
		status_manager.apply_status("potion_hot", POTION_HOT_DURATION, tick_heal)

	potion_stiff_timer = POTION_STIFF_DURATION
	current_state = HeroState.POTION
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"use_potion")
	return true


func heal(amount: float) -> void:
	if amount <= 0.0 or current_state == HeroState.DEAD:
		return
	var prev_hp: float = current_hp
	current_hp = minf(max_hp, current_hp + amount)
	var actual_heal: float = current_hp - prev_hp
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if actual_heal > 0.01:
		GameEvents.damage_number_requested.emit(actual_heal, global_position + Vector3(0.0, 1.9, 0.0), "heal")


func is_invincible() -> bool:
	var weapon_inv: bool = active_weapon != null and active_weapon.is_invincible_action
	return invincible_timer > 0.0 or realtime_invincible_timer > 0.0 or weapon_inv


func is_ignoring_unit_collision() -> bool:
	if current_state == HeroState.DODGE:
		return true
	if active_weapon != null and (active_weapon.is_invincible_action or active_weapon.ignore_unit_bodies_during_action):
		return true
	return false


func receive_damage(packet: DamagePacket) -> float:
	if packet == null or current_state == HeroState.DEAD:
		return 0.0

	if is_invincible():
		return 0.0

	# 先交由當前武器判定看破／精準格擋／常規格擋／主動招架
	var guard_dmg_mult: float = 1.0
	var suppress_hitstun: bool = false
	if active_weapon != null:
		var intercept: Dictionary = active_weapon.try_intercept_incoming_attack(packet)
		if bool(intercept.get("handled", false)):
			guard_dmg_mult = float(intercept.get("damage_multiplier", 0.0))
			suppress_hitstun = bool(intercept.get("no_hitstun", true))
			if guard_dmg_mult <= 0.0:
				return 0.0

	var dmg_mult: float = status_manager.get_damage_taken_multiplier(packet.ignore_damage_reduction) if is_instance_valid(status_manager) else 1.0
	var final_guard_mult: float = 1.0 if packet.ignore_damage_reduction else guard_dmg_mult
	var actual_damage: float = maxf(0.0, packet.base_damage * dmg_mult * final_guard_mult)

	current_hp = maxf(0.0, current_hp - actual_damage)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if actual_damage > 0.0:
		GameEvents.damage_number_requested.emit(actual_damage, global_position + Vector3(0.0, 1.8, 0.0), packet.hit_style)

	if is_instance_valid(status_manager):
		for st in packet.statuses_to_apply:
			var sid: String = str(st.get("id", ""))
			if not sid.is_empty():
				status_manager.apply_status(
					sid,
					float(st.get("duration", -1.0)),
					float(st.get("tick_amount", -1.0)),
					float(st.get("intensity", 1.0)),
					false
				)

	if packet.knockback_dist > 0.0 and not suppress_hitstun:
		var dir: Vector3 = packet.compute_knockback_dir(global_position)
		if dir.length_squared() > 0.0001:
			knockback_dir = dir
			knockback_timer = KNOCKBACK_DURATION
			knockback_initial_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	if current_hp <= 0.0:
		_die()
		return actual_damage

	var triggered_stun: bool = false
	if is_instance_valid(stun_component):
		triggered_stun = stun_component.add_stun_from_damage(
			actual_damage,
			packet.get_effective_stun_multiplier(),
			packet.is_direct_hit,
			false,
			packet.allow_stun_accumulation
		)

	if not triggered_stun and not suppress_hitstun and packet.is_direct_hit and packet.causes_hitstun:
		if current_state not in [HeroState.STUNNED, HeroState.FROZEN]:
			if active_weapon != null and active_weapon.is_busy:
				active_weapon.on_interrupted()
			collision_mask = NORMAL_COLLISION_MASK
			potion_stiff_timer = 0.0
			dodge_timer = 0.0
			hurt_timer = HURT_STUN_DURATION
			hurt_flash_timer = 0.14
			current_state = HeroState.HURT
			if is_instance_valid(visual_sprite):
				visual_sprite.play(&"hurt")

	return actual_damage


func _die() -> void:
	if active_weapon != null:
		active_weapon.on_interrupted()
	_close_wheel_if_open()
	current_state = HeroState.DEAD
	dodge_timer = 0.0
	potion_stiff_timer = 0.0
	hurt_timer = 0.0
	collision_mask = GameEvents.LAYER_ENVIRONMENT
	if is_instance_valid(hurtbox):
		hurtbox.set_deferred("monitoring", false)
		hurtbox.set_deferred("monitorable", false)
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"death")
	ArenaManager.notify_hero_died()


func reset_for_battle() -> void:
	if active_weapon != null:
		active_weapon.on_interrupted()
	max_hp = maxf(1.0, base_max_hp * ArenaManager.player_hp_mult)
	current_hp = max_hp
	current_stamina = max_stamina
	current_potions = max_potions
	current_resonance = 0.0
	pending_weapon_id = -1
	stamina_regen_delay_timer = 0.0
	dodge_timer = 0.0
	potion_stiff_timer = 0.0
	hurt_timer = 0.0
	hurt_flash_timer = 0.0
	invincible_timer = 0.0
	realtime_invincible_timer = 0.0
	knockback_timer = 0.0
	current_state = HeroState.IDLE
	collision_mask = NORMAL_COLLISION_MASK
	if is_instance_valid(hurtbox):
		hurtbox.monitoring = true
		hurtbox.monitorable = true
	if is_instance_valid(status_manager):
		status_manager.clear_all()
	if is_instance_valid(stun_component):
		stun_component.configure(max_hp, PLAYER_STUN_DURATION)
	if is_instance_valid(visual_sprite):
		visual_sprite.modulate = Color.WHITE
		visual_sprite.play(&"idle")
	_emit_all_telemetry()


func _compute_knockback_velocity() -> Vector3:
	if knockback_timer <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(knockback_timer / KNOCKBACK_DURATION, 0.0, 1.0)
	return knockback_dir * (knockback_initial_speed * ratio)


func _update_aim_from_mouse() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return

	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var ray_origin: Vector3 = cam.project_ray_origin(mouse_pos)
	var ray_normal: Vector3 = cam.project_ray_normal(mouse_pos)
	var intersection: Variant = AIM_PLANE.intersects_ray(ray_origin, ray_normal)
	if intersection == null:
		return

	aim_world_point = intersection as Vector3
	var planar_delta := Vector3(
		aim_world_point.x - global_position.x,
		0.0,
		aim_world_point.z - global_position.z
	)
	if planar_delta.length_squared() > 0.0001:
		aim_dir = planar_delta.normalized()
		GameEvents.hero_aim_updated.emit(aim_world_point, aim_dir)


func _update_visuals() -> void:
	if is_instance_valid(visual_sprite):
		if current_state != HeroState.DEAD and current_state != HeroState.FROZEN:
			if aim_dir.x < -0.01:
				visual_sprite.flip_h = true
			elif aim_dir.x > 0.01:
				visual_sprite.flip_h = false

		var target_anim: StringName = _get_desired_animation()
		if visual_sprite.animation != target_anim or (not visual_sprite.is_playing() and target_anim in [&"idle", &"run", &"stunned"]):
			visual_sprite.play(target_anim)

		visual_sprite.modulate = _get_status_modulate()

	if show_aim_debug_indicator:
		if is_instance_valid(aim_reticle):
			aim_reticle.global_position = Vector3(aim_world_point.x, 0.05, aim_world_point.z)
			var mat: StandardMaterial3D = (aim_reticle.mesh as TorusMesh).material as StandardMaterial3D if aim_reticle.mesh is TorusMesh else null
			if mat != null:
				if ArenaManager.is_placement_mode_active():
					var ud: UnitData = ArenaManager.get_unit_data(ArenaManager.placement_unit_id)
					if ud != null and ud.is_boss:
						mat.albedo_color = Color(0.75, 0.30, 1.0, 0.95)
					elif ud != null and ud.faction == "enemy":
						mat.albedo_color = Color(1.0, 0.28, 0.28, 0.95)
					else:
						mat.albedo_color = Color(0.28, 0.72, 1.0, 0.95)
				else:
					mat.albedo_color = Color(1.0, 0.85, 0.25, 0.85)
		if is_instance_valid(aim_arrow):
			var arrow_offset: Vector3 = aim_dir * 0.95
			aim_arrow.position = Vector3(arrow_offset.x, 0.08, arrow_offset.z)
			aim_arrow.rotation = Vector3(PI * 0.5, atan2(aim_dir.x, aim_dir.z), 0.0)


func _get_desired_animation() -> StringName:
	match current_state:
		HeroState.DEAD:
			return &"death"
		HeroState.FROZEN:
			return &"frozen"
		HeroState.STUNNED:
			return &"stunned"
		HeroState.HURT:
			return &"hurt"
		HeroState.DODGE:
			return &"dodge"
		HeroState.POTION:
			return &"use_potion"
		HeroState.ACTION:
			if active_weapon != null and active_weapon.is_busy:
				return active_weapon.get_desired_animation()
			return &"idle"
		HeroState.MOVE:
			return &"run"
		_:
			return &"idle"


func _get_status_modulate() -> Color:
	if hurt_flash_timer > 0.0:
		return Color(2.0, 2.0, 2.0, 1.0)
	var base_tint: Color = (
		status_manager.get_temporary_modulate_tint()
		if is_instance_valid(status_manager)
		else Color.WHITE
	)
	if is_invincible():
		base_tint.a = 0.62
	return base_tint


func _return_from_interrupt() -> void:
	if is_instance_valid(status_manager):
		if status_manager.has_status("freeze"):
			current_state = HeroState.FROZEN
			return
		if status_manager.has_status("stun"):
			current_state = HeroState.STUNNED
			return
	current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE


func can_switch_weapon_now() -> bool:
	if current_state != HeroState.IDLE and current_state != HeroState.MOVE:
		return false
	if active_weapon != null and active_weapon.is_busy:
		return false
	return true


func get_active_weapon_status_text() -> String:
	var txt: String = active_weapon.get_weapon_status_text() if active_weapon != null else "None"
	if pending_weapon_id >= 0 and pending_weapon_id < weapons.size():
		txt += " [待切→%s]" % weapons[pending_weapon_id].data.weapon_name
	return txt


func _emit_all_telemetry() -> void:
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)
	if is_instance_valid(stun_component):
		GameEvents.hero_stun_changed.emit(stun_component.current_stun, stun_component.get_threshold())
	GameEvents.hero_potion_changed.emit(current_potions, max_potions)
	GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)


func _on_stun_changed(curr: float, max_val: float) -> void:
	GameEvents.hero_stun_changed.emit(curr, max_val)


func _on_stun_triggered(duration: float) -> void:
	if current_state == HeroState.DEAD:
		return
	if is_instance_valid(status_manager):
		status_manager.apply_status("stun", duration)


func _on_status_applied(status_id: String, _duration: float) -> void:
	if current_state == HeroState.DEAD:
		return
	if status_id == "freeze":
		if active_weapon != null:
			active_weapon.on_interrupted()
		_end_dodge()
		potion_stiff_timer = 0.0
		current_state = HeroState.FROZEN
	elif status_id == "stun":
		if is_instance_valid(stun_component):
			stun_component.set_stun_active(true)
		if active_weapon != null:
			active_weapon.on_interrupted()
		_end_dodge()
		potion_stiff_timer = 0.0
		if current_state != HeroState.FROZEN:
			current_state = HeroState.STUNNED


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
	if current_state == HeroState.DEAD:
		return
	if status_id == "freeze" or status_id == "stun":
		_return_from_interrupt()


func _on_dot_tick(_status_id: String, amount: float) -> void:
	if current_state == HeroState.DEAD or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	GameEvents.damage_number_requested.emit(amount, global_position + Vector3(0.0, 1.85, 0.0), "dot")
	if current_hp <= 0.0:
		_die()


func _on_hot_tick(_status_id: String, amount: float) -> void:
	heal(amount)


func _on_battle_reset_requested(_enemy_total: int) -> void:
	reset_for_battle()


func _on_battle_cleared() -> void:
	reset_for_battle()
