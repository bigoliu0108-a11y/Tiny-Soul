class_name GroundAoeWarning
extends Node3D
## 3D 地面紅圈預警與引爆（對齊企劃書 6.2 / 7.1 節）
## - 每個實例分配唯一 aoe_id，生成瞬間發送一次 GameEvents.ground_aoe_spawned 供 AI 單次擲骰閃避。
## - 引爆時結算 AttackType.GROUND_AOE（一律不可格擋、不可看破、不可招架）。

static var _next_aoe_id: int = 1

var aoe_id: int = 0
var attacker: Variant = null
var attacker_tier: int = 0
var source_faction: String = "enemy"
var radius: float = 2.2
var telegraph_duration: float = 1.0
var damage: float = 30.0
var stun_multiplier: float = 1.0
var knockback_dist: float = 0.0
var is_boss_aoe: bool = false
var dot_total_damage: float = 0.0
var dot_duration: float = 0.0
var dot_tick_interval: float = 0.5

var _elapsed: float = 0.0
var _detonated: bool = false
var _in_dot_phase: bool = false
var _dot_elapsed: float = 0.0
var _dot_tick_acc: float = 0.0
var _fill_mesh: MeshInstance3D = null
var _ring_mesh: MeshInstance3D = null


static func spawn(
	parent: Node,
	p_center: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_radius: float,
	p_telegraph: float,
	p_damage: float,
	p_stun_mult: float = 1.0,
	p_kb: float = 0.0,
	p_is_boss_aoe: bool = false,
	p_dot_total_damage: float = 0.0,
	p_dot_duration: float = 0.0
) -> GroundAoeWarning:
	var warn := GroundAoeWarning.new()
	warn.aoe_id = _next_aoe_id
	_next_aoe_id += 1
	warn.attacker = p_attacker
	warn.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	warn.source_faction = p_faction
	warn.radius = p_radius
	warn.telegraph_duration = maxf(0.2, p_telegraph)
	warn.damage = p_damage
	warn.stun_multiplier = p_stun_mult
	warn.knockback_dist = p_kb
	warn.is_boss_aoe = p_is_boss_aoe
	warn.dot_total_damage = maxf(0.0, p_dot_total_damage)
	warn.dot_duration = maxf(0.0, p_dot_duration)
	parent.add_child(warn)
	warn.global_position = Vector3(p_center.x, 0.0, p_center.z)
	warn.add_to_group("arena_transient_fx")
	warn.add_to_group("active_ground_aoe")
	warn._build_visuals()
	# 生成瞬間廣播唯一 aoe_id，供場上我方 AI 僅擲骰一次（防邊緣抖動）
	GameEvents.ground_aoe_spawned.emit(warn.aoe_id, warn.global_position, warn.radius, warn.source_faction)
	return warn


func _build_visuals() -> void:
	# 外框亮紅預警環
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - 0.14)
	torus.outer_radius = radius
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.85, 0.08, 0.45, 0.92) if is_boss_aoe else Color(1.0, 0.30, 0.14, 0.85)
	torus.material = rmat
	_ring_mesh.mesh = torus
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mesh.position.y = 0.05
	add_child(_ring_mesh)

	# 內部擴張填充圓（進度滿時引爆）
	_fill_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.03
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(0.75, 0.06, 0.35, 0.32) if is_boss_aoe else Color(1.0, 0.24, 0.12, 0.26)
	cyl.material = fmat
	_fill_mesh.mesh = cyl
	_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill_mesh.position.y = 0.03
	_fill_mesh.scale = Vector3(0.05, 1.0, 0.05)
	add_child(_fill_mesh)


func _process(delta: float) -> void:
	if _in_dot_phase:
		_tick_dot_zone(delta)
		return
	if _detonated:
		return
	_elapsed += delta
	var t: float = clampf(_elapsed / telegraph_duration, 0.0, 1.0)
	if is_instance_valid(_fill_mesh):
		var s: float = lerpf(0.08, 1.0, t)
		_fill_mesh.scale = Vector3(s, 1.0, s)
	if _elapsed >= telegraph_duration:
		_detonate()


func _detonate() -> void:
	_detonated = true
	var target_group: String = "ally_units" if source_faction == "enemy" else "enemy_units"
	var hit_targets: Array[Node] = []

	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or hit_targets.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		var tr_val: Variant = t3.get("collision_radius")
		var target_r: float = float(tr_val) if tr_val != null else 0.45
		var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if dist <= radius + target_r:
			hit_targets.append(t3)
			var pkt := DamagePacket.create(
				attacker if is_instance_valid(attacker) else null,
				source_faction,
				DamagePacket.AttackType.GROUND_AOE,
				damage,
				stun_multiplier,
				true,
				knockback_dist,
				Vector3.ZERO,
				aoe_id
			)
			pkt.set_source_position(global_position)
			pkt.is_boss_aoe = is_boss_aoe
			if attacker_tier > 0:
				pkt.attacker_tier = attacker_tier
			if t3.has_method("receive_damage"):
				t3.call("receive_damage", pkt)

	# 若帶有持續地面 DoT（如腐化術士 30% 直擊 + 70% 4.0s 地面腐化池），轉為 DoT 區域
	if dot_total_damage > 0.0 and dot_duration > 0.0:
		_in_dot_phase = true
		_dot_elapsed = 0.0
		_dot_tick_acc = 0.0
		if is_instance_valid(_fill_mesh):
			_fill_mesh.scale = Vector3.ONE
			var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
			if fmat != null:
				fmat.albedo_color = Color(0.55, 0.12, 0.72, 0.34)
		if is_instance_valid(_ring_mesh):
			var rmat: StandardMaterial3D = (_ring_mesh.mesh as TorusMesh).material as StandardMaterial3D
			if rmat != null:
				rmat.albedo_color = Color(0.82, 0.25, 1.0, 0.85)
		return

	# 短暫引爆閃光後自動清理
	remove_from_group("active_ground_aoe")
	if is_instance_valid(_fill_mesh):
		var mat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(1.0, 0.45, 0.20, 0.72)
	var tw := create_tween()
	tw.tween_interval(0.16)
	tw.tween_callback(queue_free)


func _tick_dot_zone(delta: float) -> void:
	_dot_elapsed += delta
	_dot_tick_acc += delta

	if is_instance_valid(_fill_mesh):
		var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
		if fmat != null:
			var pulse: float = 0.26 + 0.10 * (0.5 + 0.5 * sin(_dot_elapsed * 6.0))
			fmat.albedo_color = Color(0.55, 0.12, 0.72, pulse)

	var ticks_total: float = maxf(1.0, dot_duration / dot_tick_interval)
	var tick_dmg: float = dot_total_damage / ticks_total
	while _dot_tick_acc >= dot_tick_interval:
		_dot_tick_acc -= dot_tick_interval
		_apply_dot_tick(tick_dmg)

	if _dot_elapsed >= dot_duration:
		_in_dot_phase = false
		remove_from_group("active_ground_aoe")
		var tw := create_tween()
		if is_instance_valid(_fill_mesh):
			var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
			if fmat != null:
				tw.tween_property(fmat, "albedo_color:a", 0.0, 0.18)
		else:
			tw.tween_interval(0.12)
		tw.tween_callback(queue_free)


func _apply_dot_tick(tick_dmg: float) -> void:
	if tick_dmg <= 0.0:
		return
	var target_group: String = "ally_units" if source_faction == "enemy" else "enemy_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		var tr_val: Variant = t3.get("collision_radius")
		var target_r: float = float(tr_val) if tr_val != null else 0.45
		var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if dist <= radius + target_r:
			var pkt := DamagePacket.create(
				attacker if is_instance_valid(attacker) else null,
				source_faction,
				DamagePacket.AttackType.GROUND_AOE,
				tick_dmg,
				0.0,
				false,
				0.0,
				Vector3.ZERO,
				aoe_id
			)
			pkt.set_source_position(global_position)
			pkt.causes_hitstun = false
			pkt.hit_style = "dot"
			pkt.is_boss_aoe = is_boss_aoe
			if t3.has_method("receive_damage"):
				t3.call("receive_damage", pkt)
