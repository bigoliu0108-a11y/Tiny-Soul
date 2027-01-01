class_name TrainingDummy
extends CharacterBody3D
## Phase 1 Step 3 臨時測試木樁（敵方陣營，可受擊、顯示狀態／距離分段、可切換定時 MELEE 揮擊供實測反制）

const KNOCKBACK_DURATION: float = 0.20

@export var dummy_name: String = "測試木樁 A"
@export var max_hp: float = 500.0
@export var collision_radius: float = 0.45
@export var is_boss_scale: bool = false
@export var auto_melee_enabled: bool = false
@export var melee_interval: float = 3.0
@export var melee_windup: float = 0.65
@export var melee_range: float = 3.2
@export var melee_damage: float = 30.0

var current_hp: float = 500.0
var last_hit_note: String = "待機（可受擊測試）"
var _attack_cooldown: float = 1.5
var _windup_timer: float = 0.0
var _yellow_flash_fired: bool = false
var yellow_flash_count: int = 0
var _stagger_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _knockback_timer: float = 0.0
var _knockback_speed: float = 0.0
var _knockback_dir: Vector3 = Vector3.ZERO
var _base_color: Color = Color(0.82, 0.28, 0.28, 1.0)
var _mesh_mat: StandardMaterial3D = null

@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var info_label: Label3D = $InfoLabel
@onready var status_manager: StatusManager = $StatusManager
@onready var stun_component: StunComponent = $StunComponent
@onready var col_shape: CollisionShape3D = $CollisionShape3D
@onready var hurtbox: Area3D = $Hurtbox
@onready var hurtbox_shape: CollisionShape3D = $Hurtbox/CollisionShape3D


func _ready() -> void:
	collision_layer = GameEvents.LAYER_ENEMY_BODY
	collision_mask = GameEvents.LAYER_ENVIRONMENT
	add_to_group("enemy_units")
	add_to_group("training_dummies")

	if is_instance_valid(hurtbox):
		hurtbox.collision_layer = GameEvents.LAYER_ENEMY_HURTBOX
		hurtbox.collision_mask = 0

	current_hp = max_hp
	_base_color = Color(0.45, 0.20, 0.65, 1.0) if is_boss_scale else Color(0.82, 0.28, 0.28, 1.0)
	_apply_scale_geometry()

	if is_instance_valid(status_manager):
		status_manager.is_ally_or_player = false   # 敵方允許冰火共存
		status_manager.has_ice_cc_dr = is_boss_scale
		status_manager.dot_tick.connect(_on_dot_tick)
		status_manager.status_removed.connect(_on_status_removed)

	if is_instance_valid(stun_component):
		stun_component.configure(max_hp, 4.0)
		stun_component.stun_triggered.connect(_on_stun_triggered)


func _apply_scale_geometry() -> void:
	var h: float = 2.4 if is_boss_scale else 1.7
	if is_instance_valid(col_shape) and col_shape.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = (col_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
		cap.radius = collision_radius
		cap.height = h
		col_shape.shape = cap
		col_shape.position.y = h * 0.5
	if is_instance_valid(hurtbox_shape) and hurtbox_shape.shape is CapsuleShape3D:
		var hcap: CapsuleShape3D = (hurtbox_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
		hcap.radius = collision_radius
		hcap.height = h
		hurtbox_shape.shape = hcap
		hurtbox_shape.position.y = h * 0.5
	if is_instance_valid(body_mesh):
		var m := CapsuleMesh.new()
		m.radius = collision_radius
		m.height = h
		_mesh_mat = StandardMaterial3D.new()
		_mesh_mat.albedo_color = _base_color
		m.material = _mesh_mat
		body_mesh.mesh = m
		body_mesh.position.y = h * 0.5
	if is_instance_valid(info_label):
		info_label.position.y = h + 0.65


func is_alive() -> bool:
	return true


func set_auto_melee(enabled: bool) -> void:
	auto_melee_enabled = enabled
	_windup_timer = 0.0
	_attack_cooldown = 1.2
	last_hit_note = "定時揮擊：開啟" if enabled else "定時揮擊：關閉"


func set_last_hit_note(note: String) -> void:
	last_hit_note = note


func on_counter_interrupted(counter_label: String) -> void:
	_windup_timer = 0.0
	_attack_cooldown = melee_interval
	_stagger_timer = 1.5
	last_hit_note = "遭 %s 強制斷招！(1.5s)" % counter_label


func receive_damage(packet: DamagePacket) -> float:
	if packet == null:
		return 0.0
	var dmg_mult: float = status_manager.get_damage_taken_multiplier(packet.ignore_damage_reduction) if is_instance_valid(status_manager) else 1.0
	var actual: float = maxf(0.0, packet.base_damage * dmg_mult)
	current_hp = maxf(0.0, current_hp - actual)
	_hurt_flash_timer = 0.12

	if actual > 0.0:
		GameEvents.damage_number_requested.emit(actual, global_position + Vector3(0.0, 2.0, 0.0), packet.hit_style)

	if is_instance_valid(status_manager):
		for st in packet.statuses_to_apply:
			var sid: String = str(st.get("id", ""))
			if not sid.is_empty():
				status_manager.apply_status(sid, float(st.get("duration", -1.0)), float(st.get("tick_amount", -1.0)), float(st.get("intensity", 1.0)), false)

	if is_instance_valid(stun_component):
		stun_component.add_stun_from_damage(actual, packet.stun_multiplier, packet.is_direct_hit, false, packet.allow_stun_accumulation)

	# 首領尺規木樁免疫擊退位移（驗證企劃書 7.1 節首領規則）
	if packet.knockback_dist > 0.0 and not is_boss_scale:
		var dir: Vector3 = packet.compute_knockback_dir(global_position)
		if dir.length_squared() > 0.0001:
			_knockback_dir = dir
			_knockback_timer = KNOCKBACK_DURATION
			_knockback_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	# 木樁 HP 歸零自動補滿，方便持續練招
	if current_hp <= 0.0:
		current_hp = max_hp
		last_hit_note = "HP 歸零已自動補滿!"
	return actual


func _physics_process(delta: float) -> void:
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)
	if _stagger_timer > 0.0:
		_stagger_timer = maxf(0.0, _stagger_timer - delta)

	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
		var ratio: float = clampf(_knockback_timer / KNOCKBACK_DURATION, 0.0, 1.0)
		velocity = _knockback_dir * (_knockback_speed * ratio)
	else:
		velocity = Vector3.ZERO
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	_tick_auto_melee(delta)
	_update_visuals()


func _tick_auto_melee(delta: float) -> void:
	if not auto_melee_enabled:
		return
	var locked: bool = _stagger_timer > 0.0 or (is_instance_valid(status_manager) and status_manager.is_hard_cc_locked())
	if locked:
		_windup_timer = 0.0
		_yellow_flash_fired = false
		return

	if _windup_timer > 0.0:
		_windup_timer -= delta
		# UI-PAD-01 v2：3.0s 反擊前最後 0.30s 觸發既有精靈圖序列黃閃＋PARRY 時機圈（純精靈圖 VFX，無幾何體）
		if not _yellow_flash_fired and _windup_timer <= 0.30:
			_yellow_flash_fired = true
			yellow_flash_count += 1
			var dir: Vector3 = Vector3.FORWARD
			var hero: Node3D = ArenaManager.hero
			if is_instance_valid(hero):
				var d: Vector3 = hero.global_position - global_position
				d.y = 0.0
				if d.length_squared() > 0.001:
					dir = d.normalized()
			var glint_pos: Vector3 = global_position + dir * (collision_radius + 0.25) + Vector3(0.0, 1.35, 0.0)
			CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, dir)
			CombatJuice.spawn_parry_timing_ring(glint_pos, 0.30, Color(1.0, 0.90, 0.22, 1.0), 1.25)
		if _windup_timer <= 0.0:
			_yellow_flash_fired = false
			_perform_melee_swing()
			_attack_cooldown = melee_interval
	else:
		_attack_cooldown -= delta
		if _attack_cooldown <= 0.0:
			_windup_timer = melee_windup
			_yellow_flash_fired = false
			last_hit_note = "⚠ MELEE 揮擊前搖中（黃閃可 PARRY／格擋／看破）!"


func _perform_melee_swing() -> void:
	var hero: Node3D = ArenaManager.hero
	if not is_instance_valid(hero):
		return
	var dist: float = Vector2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z).length()
	var net_dist: float = maxf(0.0, dist - collision_radius - 0.45)
	if net_dist <= melee_range:
		var pkt := DamagePacket.create(self, "enemy", DamagePacket.AttackType.MELEE, melee_damage, 1.0, true, 1.5)
		pkt.set_source_position(global_position)
		if hero.has_method("receive_damage"):
			hero.call("receive_damage", pkt)
		last_hit_note = "揮擊命中（淨距 %.2fm）" % net_dist
	else:
		last_hit_note = "揮擊落空（英雄距離 %.2fm > %.1fm）" % [net_dist, melee_range]


func _update_visuals() -> void:
	if _mesh_mat != null:
		if _hurt_flash_timer > 0.0:
			_mesh_mat.albedo_color = Color(1.8, 1.8, 1.8, 1.0)
		elif _windup_timer > 0.0:
			_mesh_mat.albedo_color = Color(1.0, 0.55, 0.12, 1.0)
		elif is_instance_valid(status_manager):
			var tint: Color = status_manager.get_temporary_modulate_tint()
			_mesh_mat.albedo_color = _base_color * tint
		else:
			_mesh_mat.albedo_color = _base_color

	if is_instance_valid(info_label):
		var net_str: String = ""
		if is_instance_valid(ArenaManager.hero):
			var d: float = Vector2(ArenaManager.hero.global_position.x - global_position.x, ArenaManager.hero.global_position.z - global_position.z).length()
			var nd: float = maxf(0.0, d - collision_radius - 0.45)
			net_str = " | 淨距: %.2fm" % nd
		var st_str: String = status_manager.get_active_status_summary() if is_instance_valid(status_manager) else "None"
		var stun_val: float = stun_component.current_stun if is_instance_valid(stun_component) else 0.0
		var stun_max: float = stun_component.get_threshold() if is_instance_valid(stun_component) else 175.0
		info_label.text = "%s (R=%.2fm)%s\nHP: %.0f/%.0f | Stun: %.0f/%.0f\n狀態: %s\n%s" % [
			dummy_name, collision_radius, net_str, current_hp, max_hp, stun_val, stun_max, st_str, last_hit_note
		]


func _on_dot_tick(_status_id: String, amount: float) -> void:
	current_hp = maxf(0.0, current_hp - amount)
	GameEvents.damage_number_requested.emit(amount, global_position + Vector3(0.0, 2.05, 0.0), "dot")
	if current_hp <= 0.0:
		current_hp = max_hp


func _on_stun_triggered(duration: float) -> void:
	_windup_timer = 0.0
	if is_instance_valid(status_manager):
		status_manager.apply_status("stun", duration)
	last_hit_note = "暈眩 %.1fs!" % duration


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
