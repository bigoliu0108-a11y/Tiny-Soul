class_name GroundAoeWarning
extends Node3D
## 3D 地面預警圈與引爆／持續破坦 DoT 區域（對齊企劃書 6.2 / 7.1 節）
## - 每個實例分配唯一 aoe_id，生成瞬間發送一次 GameEvents.ground_aoe_spawned 供 AI 單次擲骰閃避。
## - 支援三種主題：一般紅圈 ("default")、腐化術士紫圈 ("corrupt")、聖焰法師金白／青藍法陣 ("holy_flame")。
## - 支援破坦百分比 DoT（基礎傷害 + 目標 Max HP × %，具單跳傷害上限 max_dot_tick_damage）與離開後殘留 DoT 狀態。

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

## 破坦百分比 DoT 與殘留狀態設定（供腐化術士／聖焰法師使用）
var visual_theme: String = "default"        # "default" / "corrupt" / "holy_flame"
var dot_status_id: String = ""              # "corrupt_lingering" / "holy_flame_dot"
var dot_base_tick: float = 0.0              # 基礎單跳傷害
var dot_max_hp_pct: float = 0.0             # 目標最大生命百分比（如 0.06 = 6%）
var dot_max_tick_damage: float = 30.0       # 單跳傷害上限（保護 2400 HP 首領上限 60 DPS）
var dot_linger_duration: float = 2.0        # 離開範圍後殘留跳傷秒數
var extra_status_id: String = ""            # 附加狀態（如聖焰法師 "armor_break" 易傷 +25%）
var extra_status_duration: float = 0.0

var _elapsed: float = 0.0
var _detonated: bool = false
var _in_dot_phase: bool = false
var _dot_elapsed: float = 0.0
var _dot_tick_acc: float = 0.0
var _fill_mesh: MeshInstance3D = null
var _ring_mesh: MeshInstance3D = null
var _orb_mesh: MeshInstance3D = null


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
	GameEvents.ground_aoe_spawned.emit(warn.aoe_id, warn.global_position, warn.radius, warn.source_faction)
	return warn


## 投射物命中後即時爆開之持續傷害地面池（無紅圈前搖，直接進入破坦百分比 DoT 階段）
static func spawn_instant_dot_pool(
	parent: Node,
	p_center: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_radius: float,
	p_theme: String,
	p_status_id: String,
	p_base_tick: float,
	p_max_hp_pct: float,
	p_max_tick_damage: float,
	p_linger_duration: float,
	p_zone_duration: float,
	p_extra_status_id: String = "",
	p_extra_status_duration: float = 0.0
) -> GroundAoeWarning:
	var warn := GroundAoeWarning.new()
	warn.aoe_id = _next_aoe_id
	_next_aoe_id += 1
	warn.attacker = p_attacker
	warn.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	warn.source_faction = p_faction
	warn.radius = p_radius
	warn.telegraph_duration = 0.01
	warn.damage = 0.0
	warn._detonated = true
	warn._in_dot_phase = true
	warn._dot_elapsed = 0.0
	warn._dot_tick_acc = 0.0
	parent.add_child(warn)
	warn.global_position = Vector3(p_center.x, 0.0, p_center.z)
	warn.add_to_group("arena_transient_fx")
	warn.add_to_group("active_ground_aoe")
	warn._build_visuals()
	warn.configure_percent_dot_zone(
		p_theme,
		p_status_id,
		p_base_tick,
		p_max_hp_pct,
		p_max_tick_damage,
		p_linger_duration,
		p_zone_duration,
		p_extra_status_id,
		p_extra_status_duration
	)
	if is_instance_valid(warn._fill_mesh):
		warn._fill_mesh.scale = Vector3.ONE
		var fmat: StandardMaterial3D = (warn._fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
		if fmat != null:
			fmat.albedo_color = Color(0.28, 0.82, 1.0, 0.34) if p_theme == "holy_flame" else Color(0.55, 0.12, 0.72, 0.34)
	if is_instance_valid(warn._ring_mesh):
		var rmat: StandardMaterial3D = (warn._ring_mesh.mesh as TorusMesh).material as StandardMaterial3D
		if rmat != null:
			rmat.albedo_color = Color(1.0, 0.92, 0.48, 0.92) if p_theme == "holy_flame" else Color(0.82, 0.25, 1.0, 0.85)
	warn._refresh_zone_lingering_targets()
	GameEvents.ground_aoe_spawned.emit(warn.aoe_id, warn.global_position, warn.radius, warn.source_faction)
	return warn


## 設定破坦百分比 DoT 區域（腐化術士紫圈 / 聖焰法師金白青藍光球法陣）
func configure_percent_dot_zone(
	p_theme: String,
	p_dot_status_id: String,
	p_base_tick: float,
	p_max_hp_pct: float,
	p_max_tick_dmg: float,
	p_linger_dur: float,
	p_zone_dur: float,
	p_extra_status_id: String = "",
	p_extra_status_dur: float = 0.0
) -> void:
	visual_theme = p_theme
	dot_status_id = p_dot_status_id
	dot_base_tick = maxf(0.0, p_base_tick)
	dot_max_hp_pct = maxf(0.0, p_max_hp_pct)
	dot_max_tick_damage = maxf(1.0, p_max_tick_dmg)
	dot_linger_duration = maxf(0.5, p_linger_dur)
	dot_duration = maxf(0.5, p_zone_dur)
	extra_status_id = p_extra_status_id
	extra_status_duration = maxf(0.0, p_extra_status_dur)
	_apply_theme_telegraph_visuals()


func _build_visuals() -> void:
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - 0.14)
	torus.outer_radius = radius
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 色碼化預警（限制在橢圓場內且繪製於圍牆下方：render_priority = -14，維持深度測試不蓋牆）
	var oval_shader: Shader = load("res://scripts/ai/oval_aoe_clip.gdshader") as Shader
	var ring_col: Color = Color(1.0, 0.22, 0.18, 0.72) if is_boss_aoe else Color(1.0, 0.88, 0.22, 0.74)
	var fill_col: Color = Color(1.0, 0.18, 0.14, 0.10) if is_boss_aoe else Color(1.0, 0.86, 0.20, 0.10)
	if oval_shader != null:
		var rsh := ShaderMaterial.new()
		rsh.shader = oval_shader
		rsh.set_shader_parameter("tint_color", ring_col)
		rsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		rsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		rsh.render_priority = -14
		torus.material = rsh
	else:
		rmat.albedo_color = ring_col
		rmat.render_priority = -14
		torus.material = rmat
	_ring_mesh.mesh = torus
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mesh.position.y = 0.05
	add_child(_ring_mesh)

	_fill_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.03
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if oval_shader != null:
		var fsh := ShaderMaterial.new()
		fsh.shader = oval_shader
		fsh.set_shader_parameter("tint_color", fill_col)
		fsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		fsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		fsh.render_priority = -15
		cyl.material = fsh
	else:
		fmat.albedo_color = fill_col
		fmat.render_priority = -15
		cyl.material = fmat
	_fill_mesh.mesh = cyl
	_fill_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill_mesh.position.y = 0.03
	_fill_mesh.scale = Vector3(0.05, 1.0, 0.05)
	add_child(_fill_mesh)


func _apply_theme_telegraph_visuals() -> void:
	if visual_theme == "holy_flame":
		if is_instance_valid(_ring_mesh):
			var rmat: StandardMaterial3D = (_ring_mesh.mesh as TorusMesh).material as StandardMaterial3D
			if rmat != null:
				rmat.albedo_color = Color(1.0, 0.92, 0.48, 0.94)
		if is_instance_valid(_fill_mesh):
			var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
			if fmat != null:
				fmat.albedo_color = Color(0.32, 0.86, 1.0, 0.30)
		# 延遲引爆之金白／青藍降落光球
		if _orb_mesh == null:
			_orb_mesh = MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.34
			sph.height = 0.68
			var omat := StandardMaterial3D.new()
			omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			omat.albedo_color = Color(0.95, 0.98, 0.68, 0.95)
			sph.material = omat
			_orb_mesh.mesh = sph
			_orb_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_orb_mesh.position = Vector3(0.0, 3.8, 0.0)
			add_child(_orb_mesh)
	elif visual_theme == "corrupt":
		if is_instance_valid(_ring_mesh):
			var rmat: StandardMaterial3D = (_ring_mesh.mesh as TorusMesh).material as StandardMaterial3D
			if rmat != null:
				rmat.albedo_color = Color(0.92, 0.22, 0.72, 0.90)
		if is_instance_valid(_fill_mesh):
			var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
			if fmat != null:
				fmat.albedo_color = Color(0.76, 0.16, 0.56, 0.28)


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
	if is_instance_valid(_orb_mesh):
		_orb_mesh.position.y = lerpf(3.8, 0.45, t * t)
		var os: float = lerpf(0.85, 1.35, t)
		_orb_mesh.scale = Vector3.ONE * os
	if _elapsed >= telegraph_duration:
		_detonate()


func _detonate() -> void:
	_detonated = true
	if is_instance_valid(_orb_mesh):
		_orb_mesh.queue_free()
		_orb_mesh = null

	var target_group: String = "ally_units" if source_faction == "enemy" else "enemy_units"
	var hit_targets: Array[Node] = []

	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or hit_targets.has(node):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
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
			if not dot_status_id.is_empty():
				_apply_percent_dot_and_debuff(t3)

	# 進入持續地面 DoT 階段（破坦百分比 DoT 狀態刷新 或 舊式固定總傷池）
	var has_dot_zone: bool = (not dot_status_id.is_empty() or dot_total_damage > 0.0) and dot_duration > 0.0
	if has_dot_zone:
		_in_dot_phase = true
		_dot_elapsed = 0.0
		_dot_tick_acc = 0.0
		if is_instance_valid(_fill_mesh):
			_fill_mesh.scale = Vector3.ONE
			var fmat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
			if fmat != null:
				fmat.albedo_color = Color(0.28, 0.82, 1.0, 0.34) if visual_theme == "holy_flame" else Color(0.55, 0.12, 0.72, 0.34)
		if is_instance_valid(_ring_mesh):
			var rmat: StandardMaterial3D = (_ring_mesh.mesh as TorusMesh).material as StandardMaterial3D
			if rmat != null:
				rmat.albedo_color = Color(1.0, 0.92, 0.48, 0.92) if visual_theme == "holy_flame" else Color(0.82, 0.25, 1.0, 0.85)
		return

	# 短暫引爆閃光後自動清理
	remove_from_group("active_ground_aoe")
	if is_instance_valid(_fill_mesh):
		var mat: StandardMaterial3D = (_fill_mesh.mesh as CylinderMesh).material as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(1.0, 0.92, 0.55, 0.78) if visual_theme == "holy_flame" else Color(1.0, 0.45, 0.20, 0.72)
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
			fmat.albedo_color = Color(0.28, 0.82, 1.0, pulse) if visual_theme == "holy_flame" else Color(0.55, 0.12, 0.72, pulse)

	if not dot_status_id.is_empty():
		# 破坦百分比 DoT 區域：每 0.5s 刷新圈內目標之殘留 DoT（離開後仍持續 dot_linger_duration = 2.0s / 4 跳）
		while _dot_tick_acc >= 0.50:
			_dot_tick_acc -= 0.50
			_refresh_zone_lingering_targets()
	else:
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


func _refresh_zone_lingering_targets() -> void:
	var target_group: String = "ally_units" if source_faction == "enemy" else "enemy_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3 := node as Node3D
		var tr_val: Variant = t3.get("collision_radius")
		var target_r: float = float(tr_val) if tr_val != null else 0.45
		var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if dist <= radius + target_r:
			_apply_percent_dot_and_debuff(t3)


func _apply_percent_dot_and_debuff(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null:
		return
	var target_inv: bool = target.has_method("is_invincible") and target.call("is_invincible") == true
	var max_hp_val: float = _get_target_max_hp(target)
	var tick_dmg: float = minf(dot_base_tick + max_hp_val * dot_max_hp_pct, dot_max_tick_damage)
	if sm.apply_status(dot_status_id, dot_linger_duration, tick_dmg, 1.0, target_inv):
		_tag_dot_applier(sm, dot_status_id)
	if not extra_status_id.is_empty() and extra_status_duration > 0.0:
		sm.apply_status(extra_status_id, extra_status_duration, -1.0, 1.0, target_inv)


func _tag_dot_applier(sm: StatusManager, sid: String) -> void:
	# DoT 施放者歸屬（hero / 友軍兵種 / 無施放者 → env），供 ArenaStageTelemetry 正確分帳
	var hero_node: Variant = ArenaManager.hero
	if attacker != null and is_instance_valid(attacker):
		if (is_instance_valid(hero_node) and attacker == hero_node) or attacker.is_in_group("weapon_minions"):
			sm.set_status_applier(sid, true, "ally", "")
			return
		var ad: Variant = attacker.get("data")
		if ad != null and ad.get("unit_id") != null:
			sm.set_status_applier(sid, false, str(ad.get("faction")), str(ad.get("unit_id")))
			return
	if source_faction == "player":
		sm.set_status_applier(sid, true, "ally", "")


func _get_target_max_hp(target: Node3D) -> float:
	var eff: Variant = target.get("effective_max_hp")
	if eff != null and float(eff) > 0.0:
		return float(eff)
	var mhp: Variant = target.get("max_hp")
	if mhp != null and float(mhp) > 0.0:
		return float(mhp)
	return 100.0


func _apply_dot_tick(tick_dmg: float) -> void:
	if tick_dmg <= 0.0:
		return
	var target_group: String = "ally_units" if source_faction == "enemy" else "enemy_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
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
