class_name SlimePool
extends Node3D
## 白絲黏液池（雙階段石怪／黏液巨人 P2 技能 5 與白絲裹附石頭引爆產物）
## - 所有計時器乘算 Engine.time_scale（RTS 0.1x 下完全同步）。
## - 對範圍內我方單位（含英雄，排除權杖雙隨從）施加 slime_snare（大幅緩速 -55% ＋ 壓制主角閃避）。
## - 自動將範圍內存活之 DestructibleStone 裹上白絲（態 2），使其後續引爆額外於原地留池。

var radius: float = 2.6
var duration: float = 6.0

var _elapsed: float = 0.0
var _tick_acc: float = 0.0
var _splat_sprite: Sprite3D = null
var _fill_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null


static func spawn(
	parent: Node,
	center: Vector3,
	p_radius: float = 2.6,
	p_duration: float = 6.0
) -> SlimePool:
	if parent == null or not is_instance_valid(parent):
		return null
	var pool := SlimePool.new()
	pool.radius = maxf(0.8, p_radius)
	pool.duration = maxf(1.0, p_duration)
	parent.add_child(pool)
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.8
	pool.global_position = Vector3(clampf(center.x, -lim, lim), 0.0, clampf(center.z, -lim, lim))
	pool.add_to_group("arena_transient_fx")
	pool.add_to_group("slime_pools")
	pool._build_visuals()
	pool._apply_pool_effects()
	return pool


func _build_visuals() -> void:
	var splat_path: String = "res://assets/vfx/gapfill/vfx_slime_splat_1x6.png"
	if ResourceLoader.exists(splat_path):
		var tex: Texture2D = load(splat_path) as Texture2D
		if tex != null:
			_splat_sprite = Sprite3D.new()
			_splat_sprite.texture = tex
			_splat_sprite.hframes = 6
			_splat_sprite.vframes = 1
			_splat_sprite.frame = 0
			_splat_sprite.rotation_degrees.x = -90.0
			_splat_sprite.position.y = 0.045
			_splat_sprite.shaded = false
			_splat_sprite.transparent = true
			_splat_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			_splat_sprite.render_priority = 10
			var cell_w: float = maxf(1.0, float(tex.get_width()) / 6.0)
			_splat_sprite.pixel_size = (radius * 2.15) / cell_w
			_splat_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_splat_sprite)
			return

	# 保底回退（僅當貼圖缺檔）
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.03
	cyl.height = 0.04
	_fill_mat = StandardMaterial3D.new()
	_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.42)
	cyl.material = _fill_mat
	disc.mesh = cyl
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position.y = 0.035
	add_child(disc)

	# 發光白絲外緣環
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, radius - 0.14)
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 10
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.98, 1.0, 1.0, 0.84)
	torus.material = _ring_mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.055
	add_child(ring)


func _process(delta: float) -> void:
	_elapsed += delta
	_tick_acc += delta

	if is_instance_valid(_splat_sprite):
		# 生成時 12fps 播一次 frame 0→5 攤開動畫，播完停在最後一格；消失前 0.3s 淡出 modulate.a
		_splat_sprite.frame = mini(5, int(_elapsed * 12.0))
		var fade_s: float = clampf((duration - _elapsed) / 0.3, 0.0, 1.0)
		_splat_sprite.modulate = Color(1.0, 1.0, 1.0, 0.92 * fade_s)
	if _fill_mat != null:
		var pulse: float = 0.34 + 0.10 * (0.5 + 0.5 * sin(_elapsed * 5.0))
		var fade: float = clampf((duration - _elapsed) / 0.5, 0.0, 1.0)
		_fill_mat.albedo_color.a = pulse * fade
	if _ring_mat != null:
		var fade_r: float = clampf((duration - _elapsed) / 0.5, 0.0, 1.0)
		_ring_mat.albedo_color.a = 0.84 * fade_r

	while _tick_acc >= 0.25:
		_tick_acc -= 0.25
		_apply_pool_effects()

	if _elapsed >= duration:
		queue_free()


func _apply_pool_effects() -> void:
	if get_tree() == null:
		return
	# 1. 對範圍內我方單位（含英雄，排除權杖雙隨從）施加白絲黏液緩速與閃避壓制
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var tr_v: Variant = n3.get("collision_radius")
		var tr: float = float(tr_v) if tr_v != null else 0.45
		var dist: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
		if dist <= radius + tr:
			var sm: StatusManager = n3.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				var inv: bool = n3.has_method("is_invincible") and n3.call("is_invincible") == true
				sm.apply_status("slime_snare", 0.70, -1.0, 1.0, inv)

	# 2. 範圍內存活石頭自動裹上白絲（態 2）
	for stone in get_tree().get_nodes_in_group("destructible_stones"):
		if not (stone is Node3D) or not is_instance_valid(stone) or stone.is_queued_for_deletion():
			continue
		if stone.has_method("is_alive") and stone.call("is_alive") != true:
			continue
		var s3: Node3D = stone as Node3D
		var sr_v: Variant = s3.get("collision_radius")
		var sr: float = float(sr_v) if sr_v != null else 0.35
		var dist: float = Vector2(s3.global_position.x - global_position.x, s3.global_position.z - global_position.z).length()
		if dist <= radius + sr:
			if s3.has_method("apply_slime_coat"):
				s3.call("apply_slime_coat")
