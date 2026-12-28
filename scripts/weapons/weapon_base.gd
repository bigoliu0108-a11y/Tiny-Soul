class_name WeaponBase
extends Node
## 五大武器共用基底（對齊企劃書 3.2 / 4.2 / 5.0 / 7.1 / 9.3 節）
## 統一管理：
## - 60% 連段輸入緩衝、0.8s 連段歸零、0.1s 輕+重同時輸入緩衝
## - 單段攻擊 hit_targets 多幀去重
## - 扣除雙方碰撞半徑之淨距計算（淨距 = 中心距 - R_英雄 - R_目標）
## - 反制成功後 0 耐力派生追擊窗（支援真實時間或縮放時間）
## - 共用扇形／直線命中檢測與臨時視覺斬擊／衝擊回饋

const COMBO_BUFFER_RATIO: float = 0.60
const COMBO_RESET_TIME: float = 0.80
const CHORD_WINDOW: float = 0.10
const HERO_COLLISION_RADIUS: float = 0.45

var hero: CharacterBody3D = null
var data: WeaponData = null

## 動作與連段狀態
var is_busy: bool = false
var current_move_id: String = ""
var current_anim: StringName = &"idle"
var action_elapsed: float = 0.0
var action_duration: float = 0.0
var combo_step: int = 0
var combo_reset_timer: float = 0.0
var buffered_input: String = ""

## 0.1s 輕+重同時按緩衝
var _recent_light_timer: float = 0.0
var _recent_heavy_timer: float = 0.0

## 多幀去重（每段攻擊開始時清空；使用無型別 Array 避免已釋放目標觸發型別檢查）
var hit_targets: Array = []

## 反制成功後免費（0 耐力）派生追擊窗
var counter_followup_timer: float = 0.0
var counter_followup_realtime: bool = true
var counter_followup_tag: String = ""

## 動作期間位移速度（由子類別依招式更新，走 hero.move_and_slide）
var action_velocity: Vector3 = Vector3.ZERO
var ignore_unit_bodies_during_action: bool = false
var is_invincible_action: bool = false


func setup(p_hero: CharacterBody3D, p_data: WeaponData) -> void:
	hero = p_hero
	data = p_data


func on_equip() -> void:
	_reset_transient_state()


func on_unequip() -> void:
	_reset_transient_state()


func on_interrupted() -> void:
	_reset_transient_state()


func on_dodge_started() -> void:
	_reset_transient_state()


func on_dodge_frame(_dodge_elapsed: float) -> void:
	pass


func _reset_transient_state() -> void:
	is_busy = false
	current_move_id = ""
	current_anim = &"idle"
	action_elapsed = 0.0
	action_duration = 0.0
	combo_step = 0
	combo_reset_timer = 0.0
	buffered_input = ""
	_recent_light_timer = 0.0
	_recent_heavy_timer = 0.0
	hit_targets.clear()
	counter_followup_timer = 0.0
	counter_followup_tag = ""
	action_velocity = Vector3.ZERO
	ignore_unit_bodies_during_action = false
	is_invincible_action = false


func tick(delta: float) -> void:
	var unscaled_dt: float = delta / maxf(Engine.time_scale, 0.0001)

	if _recent_light_timer > 0.0:
		_recent_light_timer = maxf(0.0, _recent_light_timer - unscaled_dt)
	if _recent_heavy_timer > 0.0:
		_recent_heavy_timer = maxf(0.0, _recent_heavy_timer - unscaled_dt)

	if counter_followup_timer > 0.0:
		var dt_win: float = unscaled_dt if counter_followup_realtime else delta
		counter_followup_timer = maxf(0.0, counter_followup_timer - dt_win)
		if counter_followup_timer <= 0.0:
			counter_followup_tag = ""

	if not is_busy and combo_step > 0:
		combo_reset_timer -= delta
		if combo_reset_timer <= 0.0:
			combo_step = 0
			combo_reset_timer = 0.0

	_tick_weapon(delta, unscaled_dt)


func _tick_weapon(_delta: float, _unscaled_dt: float) -> void:
	pass


func handle_input(_delta: float) -> void:
	pass


## 通用輸入讀取輔助：偵測 0.1s 輕+重同時按
func poll_chord_input() -> String:
	var lp: bool = Input.is_action_just_pressed("attack_light")
	var hp: bool = Input.is_action_just_pressed("attack_heavy")
	if lp and hp:
		_recent_light_timer = 0.0
		_recent_heavy_timer = 0.0
		return "light_heavy"
	if lp:
		if _recent_heavy_timer > 0.0:
			_recent_heavy_timer = 0.0
			return "light_heavy"
		_recent_light_timer = CHORD_WINDOW
		return "light"
	if hp:
		if _recent_light_timer > 0.0:
			_recent_light_timer = 0.0
			return "light_heavy"
		_recent_heavy_timer = CHORD_WINDOW
		return "heavy"
	return ""


func is_buffer_window_open() -> bool:
	if not is_busy or action_duration <= 0.0:
		return false
	return action_elapsed >= action_duration * COMBO_BUFFER_RATIO


func start_action(move_id: String, anim_name: StringName, duration: float, ignore_units: bool = false) -> void:
	var atk_speed: float = _get_attack_speed_multiplier()
	is_busy = true
	current_move_id = move_id
	current_anim = anim_name
	action_elapsed = 0.0
	action_duration = maxf(0.05, duration / maxf(atk_speed, 0.25))
	buffered_input = ""
	hit_targets.clear()
	action_velocity = Vector3.ZERO
	ignore_unit_bodies_during_action = ignore_units
	if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
		hero.call("play_weapon_animation", anim_name)


func finish_action() -> void:
	var next_buf: String = buffered_input
	is_busy = false
	current_move_id = ""
	action_elapsed = 0.0
	action_duration = 0.0
	buffered_input = ""
	action_velocity = Vector3.ZERO
	ignore_unit_bodies_during_action = false
	is_invincible_action = false
	hit_targets.clear()
	combo_reset_timer = COMBO_RESET_TIME
	if not next_buf.is_empty():
		_consume_buffered_input(next_buf)


func _consume_buffered_input(_input_type: String) -> void:
	pass


func open_counter_followup(tag: String, duration: float, use_realtime: bool = true) -> void:
	counter_followup_tag = tag
	counter_followup_timer = duration
	counter_followup_realtime = use_realtime


func has_counter_followup(tag: String = "") -> bool:
	if counter_followup_timer <= 0.0:
		return false
	if tag.is_empty():
		return not counter_followup_tag.is_empty()
	return counter_followup_tag == tag


func clear_counter_followup() -> void:
	counter_followup_timer = 0.0
	counter_followup_tag = ""


## 受擊前攔截接口：由 hero_controller.receive_damage 呼叫（回傳 handled / damage_multiplier / no_hitstun）
func try_intercept_incoming_attack(_packet: DamagePacket) -> Dictionary:
	return {"handled": false}


func is_action_blocking_movement() -> bool:
	return is_busy


func get_move_speed_multiplier() -> float:
	return 1.0


func get_action_velocity() -> Vector3:
	return action_velocity


func get_desired_animation() -> StringName:
	return current_anim


func get_weapon_status_text() -> String:
	return data.weapon_name if data != null else "Unknown"


func get_hero_aim_dir() -> Vector3:
	if not is_instance_valid(hero):
		return Vector3.RIGHT
	var d: Vector3 = hero.get("aim_dir") as Vector3
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.RIGHT


func get_hero_move_dir() -> Vector3:
	if not is_instance_valid(hero):
		return Vector3.ZERO
	var d: Vector3 = hero.get("move_dir") as Vector3
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.ZERO


func get_hero_base_attack() -> float:
	var base_atk: float = float(hero.get("base_attack")) if is_instance_valid(hero) else 25.0
	var sm: StatusManager = hero.get_node_or_null("StatusManager") as StatusManager if is_instance_valid(hero) else null
	var mult: float = sm.get_damage_dealt_multiplier() if sm != null else 1.0
	return base_atk * mult


func _get_attack_speed_multiplier() -> float:
	var sm: StatusManager = hero.get_node_or_null("StatusManager") as StatusManager if is_instance_valid(hero) else null
	return sm.get_attack_speed_multiplier() if sm != null else 1.0


## 扣除雙方碰撞體半徑後的淨距（淨距 = 水平中心距 - R_英雄 - R_目標，企劃書第五章）
func compute_net_distance(target: Variant) -> float:
	if not is_instance_valid(hero) or target == null or not is_instance_valid(target) or not (target is Node3D):
		return 999.0
	var t3: Node3D = target as Node3D
	var a := Vector2(hero.global_position.x, hero.global_position.z)
	var b := Vector2(t3.global_position.x, t3.global_position.z)
	var center_dist: float = a.distance_to(b)
	var target_r: float = get_target_radius(t3)
	return maxf(0.0, center_dist - HERO_COLLISION_RADIUS - target_r)


func get_target_radius(target: Variant) -> float:
	if target == null or not is_instance_valid(target):
		return 0.35
	var val: Variant = target.get("collision_radius")
	if val != null:
		return float(val)
	return 0.35


## 取得場上所有存活敵對單位（包含 Step 3 測試木樁與 Step 4 敵軍／首領）
func get_enemy_targets() -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not is_instance_valid(hero):
		return result
	for node in hero.get_tree().get_nodes_in_group("enemy_units"):
		if node is Node3D and is_instance_valid(node) and not node.is_queued_for_deletion():
			if node.has_method("is_alive") and not bool(node.call("is_alive")):
				continue
			result.append(node as Node3D)
	return result


## 取得場上所有存活友方單位（含主角本身與 Step 4 我方 AI）
func get_ally_targets(include_hero: bool = true) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not is_instance_valid(hero):
		return result
	if include_hero:
		result.append(hero)
	for node in hero.get_tree().get_nodes_in_group("ally_units"):
		if node is Node3D and is_instance_valid(node) and node != hero and not node.is_queued_for_deletion():
			if node.has_method("is_alive") and not bool(node.call("is_alive")):
				continue
			result.append(node as Node3D)
	return result


## 查詢扇形內尚未命中的敵人（支援淨距判定與多幀 hit_targets 去重）
func query_enemies_in_sector(
	origin: Vector3,
	forward: Vector3,
	max_net_range: float,
	half_angle_deg: float,
	check_dedup: bool = true
) -> Array[Node3D]:
	var hits: Array[Node3D] = []
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	var cos_limit: float = cos(deg_to_rad(half_angle_deg))
	for target in get_enemy_targets():
		if check_dedup and hit_targets.has(target):
			continue
		var net_dist: float = compute_net_distance(target)
		if net_dist > max_net_range:
			continue
		var to_t := Vector3(target.global_position.x - origin.x, 0.0, target.global_position.z - origin.z)
		if half_angle_deg >= 179.0 or to_t.length_squared() < 0.01:
			hits.append(target)
		else:
			if fwd.dot(to_t.normalized()) >= cos_limit:
				hits.append(target)
	return hits


## 結算命中並記錄去重
func deliver_hit(target: Variant, packet: DamagePacket, extra_label: String = "") -> float:
	if target == null or not is_instance_valid(target) or hit_targets.has(target):
		return 0.0
	hit_targets.append(target)
	if target.has_method("receive_damage"):
		var dealt: float = float(target.call("receive_damage", packet))
		if not extra_label.is_empty() and target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", extra_label)
		return dealt
	return 0.0


## 強制中斷攻擊者（看破／精準格擋／精準招架成功時使用，含首領）
func interrupt_attacker(attacker: Variant, counter_label: String) -> void:
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("on_counter_interrupted"):
		attacker.call("on_counter_interrupted", counter_label)
	if is_instance_valid(hero):
		GameEvents.counter_triggered.emit(counter_label, hero.global_position + Vector3(0.0, 2.1, 0.0))


## 產生短暫 3D 扇形視覺回饋（供橫掃聖擊、斬擊與霰彈槍錐形擴散使用）
func spawn_temp_vfx_sector(
	origin: Vector3,
	forward: Vector3,
	radius: float,
	half_angle_deg: float,
	color: Color,
	lifetime: float = 0.22
) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var fwd := Vector3(forward.x, 0.0, forward.z).normalized()
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.RIGHT
	var base_angle: float = atan2(fwd.z, fwd.x)
	var half_rad: float = deg_to_rad(half_angle_deg)
	var segments: int = 16

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center_v := Vector3(0.0, 0.08, 0.0)
	for i in range(segments):
		var a0: float = base_angle - half_rad + (2.0 * half_rad) * (float(i) / float(segments))
		var a1: float = base_angle - half_rad + (2.0 * half_rad) * (float(i + 1) / float(segments))
		var p0 := Vector3(cos(a0) * radius, 0.08, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0.08, sin(a1) * radius)
		st.add_vertex(center_v)
		st.add_vertex(p1)
		st.add_vertex(p0)

	var arr_mesh: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	arr_mesh.surface_set_material(0, mat)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = arr_mesh
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(mesh_inst)
	mesh_inst.global_position = Vector3(origin.x, 0.0, origin.z)
	var tw := mesh_inst.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tw.tween_callback(mesh_inst.queue_free)


## 產生短暫 3D 視覺回饋（斬擊扇形／衝擊圈／煙霧，絕不干擾物理層）
func spawn_temp_vfx_disc(pos: Vector3, radius: float, color: Color, lifetime: float = 0.18) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	cyl.material = mat
	mesh_inst.mesh = cyl
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(mesh_inst)
	mesh_inst.global_position = Vector3(pos.x, 0.08, pos.z)
	var tw := mesh_inst.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tw.tween_callback(mesh_inst.queue_free)


func spawn_temp_vfx_beam(start_pos: Vector3, end_pos: Vector3, width: float, color: Color, lifetime: float = 0.16) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var diff := end_pos - start_pos
	var length: float = diff.length()
	if length < 0.05:
		return
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.08, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	box.material = mat
	mesh_inst.mesh = box
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(mesh_inst)
	mesh_inst.global_position = (start_pos + end_pos) * 0.5
	mesh_inst.look_at(end_pos, Vector3.UP)
	var tw := mesh_inst.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tw.tween_callback(mesh_inst.queue_free)
