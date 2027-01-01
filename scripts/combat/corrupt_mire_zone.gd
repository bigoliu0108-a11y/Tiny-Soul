class_name CorruptMireZone
extends Node3D
## MAGE-01 腐化泥沼地面區域（純 Sprite3D 序列幀：appear 16fps → loop 10fps 持續 4s → dissipate 16fps）
## - 僅影響敵對陣營（零友傷）：AI 小兵 -40% 緩速＋封鎖新起位移技；主角 -20% 緩速（可翻滾）；Boss 免疫。

const TEX_APPEAR: String = "res://assets/vfx/specials/vfx_corrupt_mire_appear_1x8.png"
const TEX_LOOP: String = "res://assets/vfx/specials/vfx_corrupt_mire_loop_1x8.png"
const TEX_DISSIPATE: String = "res://assets/vfx/specials/vfx_corrupt_mire_dissipate_1x8.png"

var source_faction: String = "enemy"
var radius: float = 2.8
var active_duration: float = 4.0
var ai_atk_slow: float = 0.30

var _phase: String = "appear"   # "appear" / "loop" / "dissipate"
var _phase_elapsed: float = 0.0
var _active_elapsed: float = 0.0
var _sprite: Sprite3D = null
var _tex_appear: Texture2D = null
var _tex_loop: Texture2D = null
var _tex_dissipate: Texture2D = null


static func spawn(
	parent: Node,
	world_pos: Vector3,
	p_faction: String,
	p_radius: float = 2.8,
	p_duration: float = 4.0,
	p_ai_atk_slow: float = 0.30
) -> CorruptMireZone:
	var zone := CorruptMireZone.new()
	zone.name = "CorruptMireZone"
	zone.source_faction = p_faction
	zone.radius = p_radius
	zone.active_duration = p_duration
	zone.ai_atk_slow = p_ai_atk_slow
	zone.add_to_group("arena_transient_fx")
	zone.add_to_group("corrupt_mire_zones")
	parent.add_child(zone)
	zone.global_position = Vector3(world_pos.x, 0.05, world_pos.z)
	zone._build_visual()
	return zone


func _build_visual() -> void:
	_tex_appear = load(TEX_APPEAR) as Texture2D
	_tex_loop = load(TEX_LOOP) as Texture2D
	_tex_dissipate = load(TEX_DISSIPATE) as Texture2D
	var sp := Sprite3D.new()
	sp.name = "MireSprite"
	sp.texture = _tex_appear if _tex_appear != null else _tex_loop
	sp.hframes = 8
	sp.vframes = 1
	sp.frame = 0
	var fw: float = 512.0
	if sp.texture != null:
		fw = maxf(1.0, float(sp.texture.get_width()) / 8.0)
	sp.pixel_size = (radius * 2.0) / fw
	sp.axis = Vector3.AXIS_Y
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = -5
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.modulate = Color(1.0, 1.0, 1.0, 0.92)
	add_child(sp)
	_sprite = sp


func _physics_process(delta: float) -> void:
	_phase_elapsed += delta
	if _phase == "appear" or _phase == "loop":
		_active_elapsed += delta
		_apply_mire_to_hostiles()

	if _phase == "appear":
		var f: int = int(_phase_elapsed * 16.0)
		if f >= 8:
			_phase = "loop"
			_phase_elapsed = 0.0
			if is_instance_valid(_sprite) and _tex_loop != null:
				_sprite.texture = _tex_loop
				_sprite.frame = 0
		elif is_instance_valid(_sprite):
			_sprite.frame = clampi(f, 0, 7)
	elif _phase == "loop":
		if is_instance_valid(_sprite):
			_sprite.frame = int(_phase_elapsed * 10.0) % 8
		if _active_elapsed >= active_duration:
			_phase = "dissipate"
			_phase_elapsed = 0.0
			if is_instance_valid(_sprite) and _tex_dissipate != null:
				_sprite.texture = _tex_dissipate
				_sprite.frame = 0
	elif _phase == "dissipate":
		var f: int = int(_phase_elapsed * 16.0)
		if f >= 8:
			queue_free()
			return
		if is_instance_valid(_sprite):
			_sprite.frame = clampi(f, 0, 7)


func _apply_mire_to_hostiles() -> void:
	if get_tree() == null:
		return
	var target_group: String = "enemy_units" if source_faction == "ally" else "ally_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3: Node3D = node as Node3D
		var d_xz: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d_xz > radius:
			continue
		var sm: Variant = t3.get("status_manager")
		if sm == null or not is_instance_valid(sm) or not sm.has_method("apply_corrupt_mire"):
			continue
		var is_hero: bool = t3.is_in_group("player")
		var is_boss: bool = false
		var ud: Variant = t3.get("data")
		if ud is UnitData:
			is_boss = bool((ud as UnitData).is_boss)
		var is_inv: bool = (t3.get("invincible_timer") != null and float(t3.get("invincible_timer")) > 0.0) or (t3.get("realtime_invincible_timer") != null and float(t3.get("realtime_invincible_timer")) > 0.0)
		sm.call("apply_corrupt_mire", 0.25, is_hero, is_boss, is_inv, ai_atk_slow)
