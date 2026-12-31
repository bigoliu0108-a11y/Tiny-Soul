extends Node3D
## 橢圓皇家競技場主控制器（全面對接 TinySoul_Environment_Kit 126 張正式真透明素材）
## 嚴格對齊 docs/ANTIGRAVITY_ENV_GUIDE.md 第 1～14 節：
## - 地面：sand_macro_512_low_repeat.png（世界座標 / 16m 低重複）＋ 外圈石板過渡 ＋ 牆腳 AO 環 ＋ 7 張地面貼花
## - 牆體：以 wall_straight.png 磚面與牆頂裁切貼圖取代純色 BoxMesh（後牆 2.8m、前欄 0.8m、厚 1.15m）＋ 4 面低飽和掛牆旗
## - 三大城門：12 點鐘 gate_boss_corrupted、9 點鐘 gate_army_blue、3 點鐘 gate_army_red（pixel_size 0.0175）
## - 場邊道具：14 件烘焙陰影道具（*_shadow.png，嚴格避開 70% 戰鬥區與三入口 4m 淨空）
## - 三層視差：遠景 crowd_bg（0.85）＋ 中景（1.00）＋ 前景 CanvasLayer 剪影遮框（1.15，layer=5）
## - 光源與氛圍：6 支牆頂火把（火焰動畫＋加法光暈＋地面暖光＋閃爍 OmniLight3D＋火星粒子）＋ 全場漂浮灰塵粒子

const ENV_BASE: String = "res://assets/arena/env"
const WALL_BACK_HEIGHT: float = 2.8
const WALL_FRONT_HEIGHT: float = 0.80
const WALL_THICKNESS: float = 1.15
const WALL_SEGMENTS: int = 36

@onready var outer_scenery_root: Node3D = $OuterScenery
@onready var hero_node: Node3D = $Hero
@onready var arena_camera: Camera3D = $ArenaCamera

var _arena_anims: Array[Dictionary] = []
var _torch_lights: Array[Dictionary] = []
var _bg_parallax_root: Node3D = null
var _fg_parallax_root: Control = null
var _last_cam_pos: Vector3 = Vector3.ZERO
var _has_last_cam: bool = false
var _flicker_time: float = 0.0


func _ready() -> void:
	ArenaManager.register_arena(self)
	_build_oval_royal_arena()
	if is_instance_valid(hero_node):
		hero_node.global_position = ArenaManager.get_hero_spawn_position()
		if arena_camera != null and arena_camera.has_method("set_target"):
			arena_camera.call("set_target", hero_node, true)
			_last_cam_pos = arena_camera.global_position
			_has_last_cam = true


func _process(delta: float) -> void:
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)
	_flicker_time += real_dt

	# 1. 火把火焰序列幀動畫
	for entry in _arena_anims:
		var sp: Sprite3D = entry["sprite"] as Sprite3D
		if not is_instance_valid(sp):
			continue
		var frames: int = int(entry["frames"])
		var fps: float = float(entry["fps"])
		var acc: float = float(entry["acc"]) + real_dt * fps
		entry["acc"] = acc
		sp.frame = int(floor(acc)) % frames

	# 2. 火把 OmniLight3D 與光暈自然閃爍（§9 公式）
	for tl in _torch_lights:
		var phase: float = float(tl["phase"])
		var energy: float = 1.6 + 0.18 * sin(_flicker_time * 9.0 + phase) + 0.08 * sin(_flicker_time * 23.0 + phase * 1.7)
		var light: OmniLight3D = tl.get("light", null) as OmniLight3D
		if is_instance_valid(light):
			light.light_energy = energy
		var halo: Sprite3D = tl.get("halo", null) as Sprite3D
		if is_instance_valid(halo):
			var sc: float = 1.0 + 0.06 * sin(_flicker_time * 11.0 + phase)
			halo.scale = Vector3.ONE * sc

	# 3. 三層視差更新（遠景 0.85、前景 1.15，§6 規格）
	if is_instance_valid(arena_camera):
		if _has_last_cam:
			var cam_delta: Vector3 = arena_camera.global_position - _last_cam_pos
			if is_instance_valid(_bg_parallax_root):
				_bg_parallax_root.global_position.x += cam_delta.x * (1.0 - 0.85)
				_bg_parallax_root.global_position.z += cam_delta.z * (1.0 - 0.85)
			if is_instance_valid(_fg_parallax_root):
				_fg_parallax_root.position.x = clampf(-arena_camera.global_position.x * 4.5, -140.0, 140.0)
		_last_cam_pos = arena_camera.global_position
		_has_last_cam = true


func _build_oval_royal_arena() -> void:
	for legacy_name in ["Ground", "Floor", "GrassFloor", "ArenaFloor"]:
		var n: Node = get_node_or_null(legacy_name)
		if n is Node3D:
			(n as Node3D).visible = false

	var arena_vis := Node3D.new()
	arena_vis.name = "OvalRoyalArenaVisuals"
	add_child(arena_vis)

	var a: float = ArenaManager.ARENA_OVAL_A
	var b: float = ArenaManager.ARENA_OVAL_B

	_build_outer_backdrop_floor(arena_vis, a, b)
	_build_oval_sand_ground(arena_vis, a, b)
	_build_wall_ao_ring(arena_vis, a, b)
	_build_ground_decals(arena_vis)
	_build_textured_3d_oval_walls(arena_vis, a, b)
	_build_gates_and_wall_banners(arena_vis, a, b)
	_build_wall_torches_and_particles(arena_vis)
	_build_perimeter_props(arena_vis)
	_build_far_crowd_parallax(arena_vis, b)
	_build_foreground_silhouette_layer()
	_build_arena_dust_particles(arena_vis)
	_build_oval_collision_ring(a, b)


func _build_outer_backdrop_floor(parent: Node3D, a: float, b: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "OuterStoneBackdrop"
	var plane := PlaneMesh.new()
	plane.size = Vector2(a * 3.6, b * 4.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.22, 0.21, 0.19, 1.0)
	mat.render_priority = -32
	plane.material = mat
	mi.mesh = plane
	mi.position = Vector3(0.0, -0.05, -2.0)
	parent.add_child(mi)


func _build_oval_sand_ground(parent: Node3D, a: float, b: float) -> void:
	# 1. 低重複大圖 sand_macro_512_low_repeat.png（世界座標 / 16m 平鋪，§7）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 64
	var center := Vector3.ZERO
	for i in range(segs):
		var t0: float = (float(i) / float(segs)) * TAU
		var t1: float = (float(i + 1) / float(segs)) * TAU
		var p0 := Vector3(cos(t0) * (a + 0.40), 0.0, sin(t0) * (b + 0.40))
		var p1 := Vector3(cos(t1) * (a + 0.40), 0.0, sin(t1) * (b + 0.40))
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(center)
		st.set_uv(Vector2(p1.x / 16.0, p1.z / 16.0))
		st.add_vertex(p1)
		st.set_uv(Vector2(p0.x / 16.0, p0.z / 16.0))
		st.add_vertex(p0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.texture_repeat = true
	mat.render_priority = -24
	var sand_path: String = "%s/ground/sand_macro_512_low_repeat.png" % ENV_BASE
	if ResourceLoader.exists(sand_path):
		mat.albedo_texture = load(sand_path) as Texture2D
		mat.albedo_color = Color(0.98, 0.96, 0.92, 1.0)
	else:
		mat.albedo_color = Color(0.76, 0.65, 0.44, 1.0)

	var mi := MeshInstance3D.new()
	mi.name = "OvalSandGround"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	# 2. 外圈石板→沙地過渡環（stone_transition_a..d，§7）
	var trans_tex_path: String = "%s/ground/stone_transition_a_straight.png" % ENV_BASE
	if ResourceLoader.exists(trans_tex_path):
		var ring_st := SurfaceTool.new()
		ring_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(segs):
			var t0: float = (float(i) / float(segs)) * TAU
			var t1: float = (float(i + 1) / float(segs)) * TAU
			var u0: float = float(i) * 0.65
			var u1: float = float(i + 1) * 0.65
			var out0 := Vector3(cos(t0) * (a + 1.85), 0.0, sin(t0) * (b + 1.85))
			var out1 := Vector3(cos(t1) * (a + 1.85), 0.0, sin(t1) * (b + 1.85))
			var in0 := Vector3(cos(t0) * (a - 0.15), 0.0, sin(t0) * (b - 0.15))
			var in1 := Vector3(cos(t1) * (a - 0.15), 0.0, sin(t1) * (b - 0.15))
			ring_st.set_uv(Vector2(u0, 0.0)); ring_st.add_vertex(out0)
			ring_st.set_uv(Vector2(u1, 1.0)); ring_st.add_vertex(in1)
			ring_st.set_uv(Vector2(u0, 1.0)); ring_st.add_vertex(in0)
			ring_st.set_uv(Vector2(u0, 0.0)); ring_st.add_vertex(out0)
			ring_st.set_uv(Vector2(u1, 0.0)); ring_st.add_vertex(out1)
			ring_st.set_uv(Vector2(u1, 1.0)); ring_st.add_vertex(in1)
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		tmat.texture_repeat = true
		tmat.albedo_texture = load(trans_tex_path) as Texture2D
		tmat.render_priority = -23
		var tmi := MeshInstance3D.new()
		tmi.name = "StoneTransitionRing"
		tmi.mesh = ring_st.commit()
		tmi.material_override = tmat
		tmi.position.y = 0.002
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(tmi)


func _build_wall_ao_ring(parent: Node3D, a: float, b: float) -> void:
	# 使用正式 wall_base_ao_ring_texture.png（V=0 靠牆根、V=1 內縮 1.5m，render_priority = -22，§5）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 64
	for i in range(segs):
		var t0: float = (float(i) / float(segs)) * TAU
		var t1: float = (float(i + 1) / float(segs)) * TAU
		var u0: float = float(i) / float(segs) * 4.0
		var u1: float = float(i + 1) / float(segs) * 4.0
		var out0 := Vector3(cos(t0) * (a + 0.30), 0.0, sin(t0) * (b + 0.30))
		var out1 := Vector3(cos(t1) * (a + 0.30), 0.0, sin(t1) * (b + 0.30))
		var in0 := Vector3(cos(t0) * maxf(1.0, a - 1.55), 0.0, sin(t0) * maxf(1.0, b - 1.55))
		var in1 := Vector3(cos(t1) * maxf(1.0, a - 1.55), 0.0, sin(t1) * maxf(1.0, b - 1.55))
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(out0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(in1)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(in0)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(out0)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(out1)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(in1)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.texture_repeat = true
	mat.render_priority = -22
	var ao_path: String = "%s/walls/wall_base_ao_ring_texture.png" % ENV_BASE
	if ResourceLoader.exists(ao_path):
		mat.albedo_texture = load(ao_path) as Texture2D
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	else:
		mat.albedo_color = Color(0.05, 0.03, 0.02, 0.30)

	var mi := MeshInstance3D.new()
	mi.name = "WallBaseAORing"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position.y = 0.005
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_ground_decals(parent: Node3D) -> void:
	# 嚴格依 §13 mockup 座標擺放低對比貼花（render_priority = -20，alpha <= 0.68）
	var decal_specs: Array = [
		["decals/decal_crack_large.png", Vector3(-6.5, 0.008, 3.5), 0.012, 0.65, 18.0],
		["decals/decal_crack_medium.png", Vector3(7.0, 0.008, -2.0), 0.012, 0.62, -26.0],
		["decals/decal_scorch_a.png", Vector3(4.0, 0.008, 1.5), 0.012, 0.58, 12.0],
		["decals/decal_corrupted_ooze_a.png", Vector3(12.0, 0.008, -4.5), 0.012, 0.68, 8.0],
		["decals/decal_corrupted_ooze_b.png", Vector3(-13.5, 0.008, 2.0), 0.012, 0.64, -14.0],
		["decals/decal_footprints_a.png", Vector3(-8.0, 0.008, 6.0), 0.012, 0.55, 22.0],
		["decals/decal_footprints_b.png", Vector3(15.0, 0.008, 1.0), 0.012, 0.55, -10.0],
	]
	for d in decal_specs:
		var path: String = "%s/%s" % [ENV_BASE, str(d[0])]
		if not ResourceLoader.exists(path):
			continue
		var sp := Sprite3D.new()
		sp.texture = load(path) as Texture2D
		sp.pixel_size = float(d[2])
		sp.rotation_degrees = Vector3(-90.0, float(d[4]), 0.0)
		sp.position = d[1] as Vector3
		sp.shaded = false
		sp.transparent = true
		sp.modulate = Color(1.0, 1.0, 1.0, float(d[3]))
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = -20
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(sp)


func _build_textured_3d_oval_walls(parent: Node3D, a: float, b: float) -> void:
	# 以 wall_straight.png 裁切出的正式紅磚牆面／牆頂貼圖取代純色 BoxMesh（§2.1 + §13）
	var face_tex: Texture2D = load("%s/walls/wall_brick_face_tile.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/walls/wall_brick_face_tile.png" % ENV_BASE) else null
	var cap_tex: Texture2D = load("%s/walls/wall_brick_cap_tile.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/walls/wall_brick_cap_tile.png" % ENV_BASE) else null

	var back_mat := StandardMaterial3D.new()
	back_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	back_mat.texture_repeat = true
	back_mat.roughness = 0.88
	if face_tex != null:
		back_mat.albedo_texture = face_tex
		back_mat.albedo_color = Color(0.95, 0.92, 0.90, 1.0)
		back_mat.uv1_scale = Vector3(1.2, 1.4, 1.0)
	else:
		back_mat.albedo_color = Color(0.56, 0.25, 0.20, 1.0)

	var cap_mat := StandardMaterial3D.new()
	cap_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cap_mat.texture_repeat = true
	cap_mat.roughness = 0.82
	if cap_tex != null:
		cap_mat.albedo_texture = cap_tex
		cap_mat.albedo_color = Color(0.96, 0.94, 0.90, 1.0)
	else:
		cap_mat.albedo_color = Color(0.72, 0.64, 0.54, 1.0)

	var front_mat := StandardMaterial3D.new()
	front_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	front_mat.texture_repeat = true
	front_mat.roughness = 0.85
	if face_tex != null:
		front_mat.albedo_texture = face_tex
		front_mat.albedo_color = Color(0.86, 0.82, 0.78, 1.0)
		front_mat.uv1_scale = Vector3(1.2, 0.55, 1.0)
	else:
		front_mat.albedo_color = Color(0.52, 0.26, 0.22, 1.0)

	var walls_root := Node3D.new()
	walls_root.name = "TexturedOval3DWalls"
	parent.add_child(walls_root)

	var wall_a: float = a + 0.35 + WALL_THICKNESS * 0.5
	var wall_b: float = b + 0.35 + WALL_THICKNESS * 0.5
	for i in range(WALL_SEGMENTS):
		var t0: float = (float(i) / float(WALL_SEGMENTS)) * TAU
		var t1: float = (float(i + 1) / float(WALL_SEGMENTS)) * TAU
		var t_mid: float = (t0 + t1) * 0.5
		var p0 := Vector3(cos(t0) * wall_a, 0.0, sin(t0) * wall_b)
		var p1 := Vector3(cos(t1) * wall_a, 0.0, sin(t1) * wall_b)
		var mid: Vector3 = (p0 + p1) * 0.5
		var edge: Vector3 = p1 - p0
		var seg_len: float = edge.length() + 0.26
		var yaw: float = -atan2(edge.z, edge.x)

		# 城門缺口（§13：北側 |x| < 3.3、東西側 |z| < 2.8）
		var is_boss_gap: bool = absf(mid.x) < 3.3 and mid.z < -b * 0.82
		var is_west_gap: bool = mid.x < -a * 0.90 and absf(mid.z) < 2.8
		var is_east_gap: bool = mid.x > a * 0.90 and absf(mid.z) < 2.8
		if is_boss_gap or is_west_gap or is_east_gap:
			continue

		var is_back_arc: bool = sin(t_mid) <= 0.10
		var wall_h: float = WALL_BACK_HEIGHT if is_back_arc else WALL_FRONT_HEIGHT

		var seg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(seg_len, wall_h, WALL_THICKNESS)
		box.material = back_mat if is_back_arc else front_mat
		seg.mesh = box
		seg.position = Vector3(mid.x, wall_h * 0.5, mid.z)
		seg.rotation.y = yaw
		walls_root.add_child(seg)

		var cap := MeshInstance3D.new()
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(seg_len + 0.08, 0.24, WALL_THICKNESS + 0.16)
		cap_box.material = cap_mat
		cap.mesh = cap_box
		cap.position = Vector3(mid.x, wall_h + 0.12, mid.z)
		cap.rotation.y = yaw
		walls_root.add_child(cap)

		if is_back_arc and (i % 2 == 0):
			var merlon := MeshInstance3D.new()
			var mbox := BoxMesh.new()
			mbox.size = Vector3(seg_len * 0.48, 0.48, WALL_THICKNESS * 0.82)
			mbox.material = cap_mat
			merlon.mesh = mbox
			merlon.position = Vector3(mid.x, wall_h + 0.44, mid.z)
			merlon.rotation.y = yaw
			walls_root.add_child(merlon)


func _build_gates_and_wall_banners(parent: Node3D, a: float, b: float) -> void:
	# 1. 三座新版城門（§2.2 & §13：pixel_size = 0.0175）
	_add_upright_sprite(parent, "BossGate12", "%s/gate/gate_boss_corrupted.png" % ENV_BASE, Vector3(0.0, 0.0, -(b + 0.75)), 0.0175, 0)
	_add_upright_sprite(parent, "AllyGate9", "%s/gate/gate_army_blue.png" % ENV_BASE, Vector3(-(a + 0.75), 0.0, 0.0), 0.0175, 0)
	_add_upright_sprite(parent, "EnemyGate3", "%s/gate/gate_army_red.png" % ENV_BASE, Vector3(a + 0.75, 0.0, 0.0), 0.0175, 0)

	# 2. 城門兩側牆端柱收頭（wall_end_cap.png）
	_add_upright_sprite(parent, "GateCapNW", "%s/walls/wall_end_cap.png" % ENV_BASE, Vector3(-3.35, 0.0, -(b + 0.45)), 0.0155, 0)
	_add_upright_sprite(parent, "GateCapNE", "%s/walls/wall_end_cap.png" % ENV_BASE, Vector3(3.35, 0.0, -(b + 0.45)), 0.0155, 0)

	# 3. 四面低飽和掛牆旗（§13 精確座標，render_priority = 1，頂端掛於牆高 85%）
	var banners: Array = [
		["walls/banner_wall_curve_left.png", Vector3(-15.85, 0.45, -6.21), 0.0085],
		["walls/banner_wall_straight.png", Vector3(-7.77, 0.45, -10.14), 0.0085],
		["walls/banner_wall_straight.png", Vector3(7.77, 0.45, -10.14), 0.0085],
		["walls/banner_wall_curve_right.png", Vector3(15.85, 0.45, -6.21), 0.0085],
	]
	for bn in banners:
		_add_upright_sprite(parent, "WallBanner", "%s/%s" % [ENV_BASE, str(bn[0])], bn[1] as Vector3, float(bn[2]), 1)


func _build_wall_torches_and_particles(parent: Node3D) -> void:
	# 6 支牆頂火把（§9, §10, §13：torch_spent_a + flame 1x6 + additive halo + ground splash + OmniLight3D + ember particles）
	var torch_coords: Array = [
		Vector3(-18.32, WALL_BACK_HEIGHT, -4.05),
		Vector3(-11.92, WALL_BACK_HEIGHT, -9.17),
		Vector3(-2.69, WALL_BACK_HEIGHT, -11.44),
		Vector3(2.69, WALL_BACK_HEIGHT, -11.44),
		Vector3(11.92, WALL_BACK_HEIGHT, -9.17),
		Vector3(18.32, WALL_BACK_HEIGHT, -4.05),
	]
	var flame_tex: Texture2D = load("%s/vfx_light/torch_flame_strip_1x6.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/torch_flame_strip_1x6.png" % ENV_BASE) else null
	var halo_tex: Texture2D = load("%s/vfx_light/torch_glow_halo_a.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/torch_glow_halo_a.png" % ENV_BASE) else null
	var splash_tex: Texture2D = load("%s/vfx_light/wall_light_splash.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/wall_light_splash.png" % ENV_BASE) else null
	var ember_tex: Texture2D = load("%s/vfx_light/ember_03.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/ember_03.png" % ENV_BASE) else null

	for i in range(torch_coords.size()):
		var tpos: Vector3 = torch_coords[i] as Vector3
		var phase: float = float(i) * 1.15
		_add_upright_sprite(parent, "WallTorch_%d" % i, "%s/props/torch_spent_a.png" % ENV_BASE, tpos, 0.008, 1)
		var flame_pos: Vector3 = tpos + Vector3(0.0, 1.05, 0.05)

		var halo_sp: Sprite3D = null
		if halo_tex != null:
			halo_sp = Sprite3D.new()
			halo_sp.texture = halo_tex
			halo_sp.pixel_size = 0.015
			halo_sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			halo_sp.shaded = false
			halo_sp.transparent = true
			halo_sp.modulate = Color(1.0, 0.85, 0.55, 0.62)
			halo_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			halo_sp.render_priority = 2
			halo_sp.position = flame_pos + Vector3(0.0, 0.15, -0.05)
			parent.add_child(halo_sp)

		if flame_tex != null:
			var fsp := Sprite3D.new()
			fsp.texture = flame_tex
			fsp.hframes = 6
			fsp.vframes = 1
			fsp.frame = i % 6
			fsp.pixel_size = 0.012
			fsp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			fsp.shaded = false
			fsp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			fsp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			fsp.render_priority = 3
			fsp.position = flame_pos + Vector3(0.0, 0.28, 0.0)
			parent.add_child(fsp)
			_arena_anims.append({"sprite": fsp, "frames": 6, "fps": 10.0, "acc": float(i)})

		if splash_tex != null:
			var ssp := Sprite3D.new()
			ssp.texture = splash_tex
			ssp.pixel_size = 0.018
			ssp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var inward: Vector3 = (-Vector3(tpos.x, 0.0, tpos.z)).normalized() * 1.15
			ssp.position = Vector3(tpos.x + inward.x, 0.009, tpos.z + inward.z)
			ssp.shaded = false
			ssp.transparent = true
			ssp.modulate = Color(1.0, 0.82, 0.48, 0.55)
			ssp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			ssp.render_priority = -18
			ssp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(ssp)

		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.38)
		light.light_energy = 1.6
		light.omni_range = 5.5
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = flame_pos + Vector3(0.0, 0.30, 0.20)
		parent.add_child(light)
		_torch_lights.append({"light": light, "halo": halo_sp, "phase": phase})

		if ember_tex != null:
			var p := GPUParticles3D.new()
			p.amount = 8
			p.lifetime = 2.6
			p.preprocess = 1.5
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.45
			pm.direction = Vector3(0.0, 1.0, 0.0)
			pm.spread = 28.0
			pm.initial_velocity_min = 0.35
			pm.initial_velocity_max = 0.85
			pm.gravity = Vector3(0.0, 0.14, 0.0)
			pm.scale_min = 0.45
			pm.scale_max = 0.95
			p.process_material = pm
			var quad := QuadMesh.new()
			quad.size = Vector2(0.11, 0.11)
			var qmat := StandardMaterial3D.new()
			qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			qmat.albedo_texture = ember_tex
			quad.material = qmat
			p.draw_pass_1 = quad
			p.position = flame_pos + Vector3(0.0, 0.35, 0.0)
			parent.add_child(p)


func _build_perimeter_props(parent: Node3D) -> void:
	# 嚴格依 §13 座標表擺放 14 件帶烘焙接觸陰影的場邊物件（pixel_size = 0.0105）
	var props: Array = [
		["props/rock_large_mossy_shadow.png", Vector3(-16.21, 0.0, -3.83)],
		["props/barrel_upright_shadow.png", Vector3(-15.38, 0.0, -4.73)],
		["props/crate_wood_shadow.png", Vector3(-13.42, 0.0, -6.27)],
		["props/rubble_pile_a_shadow.png", Vector3(-5.63, 0.0, -9.18)],
		["props/pillar_broken_tall_shadow.png", Vector3(5.63, 0.0, -9.18)],
		["props/rock_cluster_shadow.png", Vector3(13.42, 0.0, -6.27)],
		["props/barrel_tipped_shadow.png", Vector3(15.53, 0.0, -4.58)],
		["props/crate_broken_shadow.png", Vector3(16.33, 0.0, -3.68)],
		["props/brazier_spent_a_shadow.png", Vector3(-15.53, 0.0, 4.58)],
		["props/planks_broken_shadow.png", Vector3(15.53, 0.0, 4.58)],
		["props/pillar_broken_short_shadow.png", Vector3(-9.63, 0.0, 8.11)],
		["props/rock_small_shadow.png", Vector3(9.09, 0.0, 8.29)],
		["props/rubble_pile_b_shadow.png", Vector3(4.72, 0.0, 9.34)],
		["props/torch_spent_b_shadow.png", Vector3(-3.17, 0.0, 9.54)],
	]
	for pr in props:
		_add_upright_sprite(parent, "EnvProp", "%s/%s" % [ENV_BASE, str(pr[0])], pr[1] as Vector3, 0.0105, 0)


func _build_far_crowd_parallax(parent: Node3D, b: float) -> void:
	# 遠景觀眾層（視差 0.85，低飽和，render_priority = -28，§6 & §13）
	_bg_parallax_root = Node3D.new()
	_bg_parallax_root.name = "FarCrowdParallax"
	parent.add_child(_bg_parallax_root)

	# 12 點鐘正上方皇家觀禮台（保留低飽和版本）
	if ResourceLoader.exists("res://assets/arena/arena_royal_box.png"):
		var rb := _add_upright_sprite(_bg_parallax_root, "RoyalBox12", "res://assets/arena/arena_royal_box.png", Vector3(0.0, 1.8, -(b + 3.8)), 0.0135, -26)
		if rb != null:
			rb.modulate = Color(0.84, 0.82, 0.82, 1.0)

	var crowd_items: Array = [
		["crowd_bg/crowd_row_audience.png", Vector3(-15.5, 0.8, -16.2), 0.0135],
		["crowd_bg/crowd_row_audience.png", Vector3(-8.0, 0.8, -16.2), 0.0135],
		["crowd_bg/crowd_row_audience.png", Vector3(8.0, 0.8, -16.2), 0.0135],
		["crowd_bg/crowd_row_audience.png", Vector3(15.5, 0.8, -16.2), 0.0135],
		["crowd_bg/crowd_bleacher_steps.png", Vector3(-19.5, 0.2, -15.6), 0.013],
		["crowd_bg/crowd_bleacher_steps.png", Vector3(19.5, 0.2, -15.6), 0.013],
		["crowd_bg/crowd_flag_dull_red.png", Vector3(-12.0, 1.6, -17.4), 0.014],
		["crowd_bg/crowd_flag_dull_ochre.png", Vector3(-4.2, 1.6, -17.4), 0.014],
		["crowd_bg/crowd_flag_dull_ochre.png", Vector3(4.2, 1.6, -17.4), 0.014],
		["crowd_bg/crowd_flag_dull_red.png", Vector3(12.0, 1.6, -17.4), 0.014],
		["crowd_bg/crowd_tent.png", Vector3(-22.5, 0.4, -14.2), 0.013],
		["crowd_bg/crowd_war_drum.png", Vector3(22.5, 0.4, -14.4), 0.013],
	]
	for ci in crowd_items:
		var sp := _add_upright_sprite(_bg_parallax_root, "CrowdBg", "%s/%s" % [ENV_BASE, str(ci[0])], ci[1] as Vector3, float(ci[2]), -28)
		if sp != null:
			sp.modulate = Color(0.88, 0.88, 0.88, 1.0)


func _build_foreground_silhouette_layer() -> void:
	# 前景遮框剪影（CanvasLayer layer=5，視差 1.15，只佔畫面下緣 <=15%，modulate.a=0.76，§6 & §13）
	var cl := CanvasLayer.new()
	cl.name = "ForegroundSilhouetteLayer"
	cl.layer = 5
	add_child(cl)

	_fg_parallax_root = Control.new()
	_fg_parallax_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fg_parallax_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fg_parallax_root)

	var fg_specs: Array = [
		["foreground/fg_pillar_silhouette.png", 0.03, 0.24, 0.76],
		["foreground/fg_grass_tuft_silhouette.png", 0.24, 0.16, 0.74],
		["foreground/fg_grass_tuft_silhouette.png", 0.70, 0.16, 0.74],
		["foreground/fg_flag_pole_silhouette.png", 0.90, 0.24, 0.76],
	]
	for fg in fg_specs:
		var path: String = "%s/%s" % [ENV_BASE, str(fg[0])]
		if not ResourceLoader.exists(path):
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			continue
		var tr := TextureRect.new()
		tr.texture = tex
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.modulate = Color(1.0, 1.0, 1.0, float(fg[3]))
		var x_ratio: float = float(fg[1])
		var h_ratio: float = float(fg[2])
		tr.anchor_left = x_ratio
		tr.anchor_right = x_ratio + 0.14
		tr.anchor_top = 1.0 - h_ratio
		tr.anchor_bottom = 1.02
		tr.offset_left = -40.0
		tr.offset_right = 40.0
		tr.offset_top = 0.0
		tr.offset_bottom = 0.0
		_fg_parallax_root.add_child(tr)


func _build_arena_dust_particles(parent: Node3D) -> void:
	var dust_path: String = "%s/vfx_light/dust_mote_03.png" % ENV_BASE
	if not ResourceLoader.exists(dust_path):
		return
	var p := GPUParticles3D.new()
	p.name = "ArenaDustMotes"
	p.amount = 30
	p.lifetime = 6.0
	p.preprocess = 3.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16.0, 2.5, 9.5)
	pm.direction = Vector3(0.4, 0.25, 0.1)
	pm.spread = 45.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.15
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = load(dust_path) as Texture2D
	mat.albedo_color = Color(1.0, 0.96, 0.88, 0.35)
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = Vector3(0.0, 2.2, 0.0)
	parent.add_child(p)


func _add_upright_sprite(parent: Node3D, node_name: String, tex_path: String, ground_pos: Vector3, px_size: float, priority: int) -> Sprite3D:
	if not ResourceLoader.exists(tex_path):
		return null
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return null
	var sp := Sprite3D.new()
	sp.name = node_name
	sp.texture = tex
	sp.pixel_size = px_size
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.render_priority = priority
	var half_h: float = float(tex.get_height()) * 0.5 * px_size
	sp.position = Vector3(ground_pos.x, ground_pos.y + half_h, ground_pos.z)
	parent.add_child(sp)
	return sp


func _build_oval_collision_ring(a: float, b: float) -> void:
	var body := StaticBody3D.new()
	body.name = "OvalBoundaryWall"
	body.collision_layer = GameEvents.LAYER_ENVIRONMENT
	body.collision_mask = 0
	add_child(body)

	for i in range(WALL_SEGMENTS):
		var t0: float = (float(i) / float(WALL_SEGMENTS)) * TAU
		var t1: float = (float(i + 1) / float(WALL_SEGMENTS)) * TAU
		var p0 := Vector3(cos(t0) * a, 0.0, sin(t0) * b)
		var p1 := Vector3(cos(t1) * a, 0.0, sin(t1) * b)
		var mid: Vector3 = (p0 + p1) * 0.5
		var edge: Vector3 = p1 - p0
		var seg_len: float = edge.length()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg_len + 0.35, 4.5, 0.85)
		cs.shape = box
		cs.position = Vector3(mid.x, 2.25, mid.z)
		cs.rotation.y = -atan2(edge.z, edge.x)
		body.add_child(cs)
