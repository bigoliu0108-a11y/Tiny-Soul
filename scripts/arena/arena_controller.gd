extends Node3D
## 橢圓皇家競技場主控制器（嚴格遵守 docs/ENGINE_ART_SPEC.md、docs/env_spec.json 與 docs/FIX_PLACEMENT.md）
## - 地面：隱藏舊草地 GroundVisual；OvalSandGround 關閉背面剔除顯示 sand_macro_512_low_repeat ＋ 石圈過渡 ＋ 牆腳 AO ＋ 7 張低對比貼花。
## - 牆與門：36 段紅磚貼圖 3D 環牆（後 2.8m / 前 0.8m / 厚 1.15m）；三座城門與 4 面掛牆旗嚴格低於牆高並使用 pivot 錨點。
## - 14 件邊緣實體道具：依 FIX_PLACEMENT §14 固定座標＋pivot 錨點接地＋StaticBody3D (CylinderShape3D, layer 1)＋NavigationObstacle3D。
## - 牆頂看台觀眾：2 排共 28 組動畫歡呼人群站在後牆帽頂（y=3.04），無 0.85 視差防滑動，降飽和 modulate (0.80,0.78,0.76)。
## - 牆面火把：6 支掛於牆面（火焰中心 y=1.54m），光暈 <=1.6m (alpha 0.42)、光斑 <=4.0m (alpha 0.32)、OmniLight energy 1.2±0.24 (<=1.6)。
## - 前景遮框：CanvasLayer layer=0（低於 BattleUI layer=1），僅置於畫面底部兩角 <=15% 高度。

const ENV_BASE: String = "res://assets/arena/env"
const WALL_BACK_HEIGHT: float = 2.8
const WALL_CAP_THICKNESS: float = 0.24
const WALL_FRONT_HEIGHT: float = 0.80
const WALL_THICKNESS: float = 1.15
const WALL_SEGMENTS: int = 36

@onready var outer_scenery_root: Node3D = $OuterScenery
@onready var hero_node: Node3D = $Hero
@onready var arena_camera: Camera3D = $ArenaCamera

var _arena_anims: Array[Dictionary] = []
var _torch_lights: Array[Dictionary] = []
var _fg_parallax_root: Control = null
var _flicker_time: float = 0.0


func _ready() -> void:
	ArenaManager.register_arena(self)
	_build_oval_royal_arena()
	if is_instance_valid(hero_node):
		hero_node.global_position = ArenaManager.get_hero_spawn_position()
		if arena_camera != null and arena_camera.has_method("set_target"):
			arena_camera.call("set_target", hero_node, true)


func _process(delta: float) -> void:
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)
	_flicker_time += real_dt

	# 1. 火把火焰與牆頂觀眾歡呼動畫（全 Unscaled 或跟隨渲染幀率平順播放）
	for entry in _arena_anims:
		var sp: Sprite3D = entry["sprite"] as Sprite3D
		if not is_instance_valid(sp):
			continue
		var frames: int = int(entry["frames"])
		var fps: float = float(entry["fps"])
		var acc: float = float(entry["acc"]) + real_dt * fps
		entry["acc"] = acc
		sp.frame = int(floor(acc)) % frames

	# 2. 牆面火把 OmniLight3D 與光暈自然閃爍（上限嚴格 <= 1.6）
	for tl in _torch_lights:
		var phase: float = float(tl["phase"])
		var energy: float = clampf(1.20 + 0.16 * sin(_flicker_time * 9.0 + phase) + 0.08 * sin(_flicker_time * 23.0 + phase * 1.7), 0.85, 1.55)
		var light: OmniLight3D = tl.get("light", null) as OmniLight3D
		if is_instance_valid(light):
			light.light_energy = energy
		var halo: Sprite3D = tl.get("halo", null) as Sprite3D
		if is_instance_valid(halo):
			var sc: float = 1.0 + 0.05 * sin(_flicker_time * 11.0 + phase)
			halo.scale = Vector3.ONE * sc

	# 3. 前景遮框微視差（CanvasLayer layer=0，絕不蓋住 UI）
	if is_instance_valid(arena_camera) and is_instance_valid(_fg_parallax_root):
		_fg_parallax_root.position.x = clampf(-arena_camera.global_position.x * 4.0, -110.0, 110.0)


func _build_oval_royal_arena() -> void:
	# 隱藏舊版方形草地地板（含 GroundVisual）
	for legacy_name in ["Ground", "Floor", "GrassFloor", "ArenaFloor", "GroundVisual"]:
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
	_build_wall_top_animated_crowd(arena_vis, a, b)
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
	# 低重複沙地 sand_macro_512_low_repeat.png（關閉背面剔除確保從上方俯視必顯示）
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
		st.set_uv(Vector2(p0.x / 16.0, p0.z / 16.0))
		st.add_vertex(p0)
		st.set_uv(Vector2(p1.x / 16.0, p1.z / 16.0))
		st.add_vertex(p1)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.texture_repeat = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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

	# 外圈石板→沙地過渡環（stone_transition_a_straight.png）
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
			ring_st.set_uv(Vector2(u0, 1.0)); ring_st.add_vertex(in0)
			ring_st.set_uv(Vector2(u1, 1.0)); ring_st.add_vertex(in1)
			ring_st.set_uv(Vector2(u0, 0.0)); ring_st.add_vertex(out0)
			ring_st.set_uv(Vector2(u1, 1.0)); ring_st.add_vertex(in1)
			ring_st.set_uv(Vector2(u1, 0.0)); ring_st.add_vertex(out1)
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		tmat.texture_repeat = true
		tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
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
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(in0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(in1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(out0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(in1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(out1)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.texture_repeat = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -22
	var ao_path: String = "%s/walls/wall_base_ao_ring_texture.png" % ENV_BASE
	if ResourceLoader.exists(ao_path):
		mat.albedo_texture = load(ao_path) as Texture2D
		mat.albedo_color = Color(1.0, 1.0, 1.0, 0.82)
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
	# 依 FIX_PLACEMENT §8 修正座標與低 alpha（<= 0.45，深色焦痕移至邊緣帶）
	var decal_specs: Array = [
		["decals/decal_crack_large.png", Vector3(-9.5, 0.008, 5.6), 0.012, 0.40, 18.0],
		["decals/decal_crack_medium.png", Vector3(9.8, 0.008, -5.6), 0.012, 0.38, -26.0],
		["decals/decal_scorch_a.png", Vector3(5.5, 0.008, -7.6), 0.012, 0.32, 12.0],
		["decals/decal_corrupted_ooze_a.png", Vector3(12.0, 0.008, -5.2), 0.012, 0.45, 8.0],
		["decals/decal_corrupted_ooze_b.png", Vector3(-13.5, 0.008, 2.0), 0.012, 0.42, -14.0],
		["decals/decal_footprints_a.png", Vector3(-10.5, 0.008, 6.8), 0.012, 0.35, 22.0],
		["decals/decal_footprints_b.png", Vector3(15.0, 0.008, 1.0), 0.012, 0.35, -10.0],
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
		cap_box.size = Vector3(seg_len + 0.08, WALL_CAP_THICKNESS, WALL_THICKNESS + 0.16)
		cap_box.material = cap_mat
		cap.mesh = cap_box
		cap.position = Vector3(mid.x, wall_h + WALL_CAP_THICKNESS * 0.5, mid.z)
		cap.rotation.y = yaw
		walls_root.add_child(cap)

		if is_back_arc and (i % 2 == 0):
			var merlon := MeshInstance3D.new()
			var mbox := BoxMesh.new()
			mbox.size = Vector3(seg_len * 0.48, 0.48, WALL_THICKNESS * 0.82)
			mbox.material = cap_mat
			merlon.mesh = mbox
			merlon.position = Vector3(mid.x, wall_h + WALL_CAP_THICKNESS + 0.24, mid.z)
			merlon.rotation.y = yaw
			walls_root.add_child(merlon)


func _build_gates_and_wall_banners(parent: Node3D, a: float, b: float) -> void:
	# 1. 三座新版城門（嚴格低於牆高：BOSS <= 0.90*牆高 2.52m、側門 <= 0.95*牆高 2.66m，使用 bottom pivot 錨點）
	_add_upright_sprite_pivot(parent, "BossGate12", "%s/gate/gate_boss_corrupted.png" % ENV_BASE, Vector3(0.0, 0.0, -(b + 0.75)), 0.0060, 410.0, 0)
	_add_upright_sprite_pivot(parent, "AllyGate9", "%s/gate/gate_army_blue.png" % ENV_BASE, Vector3(-(a + 0.75), 0.0, 0.0), 0.0096, 256.0, 0)
	_add_upright_sprite_pivot(parent, "EnemyGate3", "%s/gate/gate_army_red.png" % ENV_BASE, Vector3(a + 0.75, 0.0, 0.0), 0.0106, 230.0, 0)

	# 2. 城門兩側牆端柱收頭（wall_end_cap.png，pixel_size = 0.0175 對齊牆體）
	_add_upright_sprite(parent, "GateCapNW", "%s/walls/wall_end_cap.png" % ENV_BASE, Vector3(-3.35, 0.0, -(b + 0.45)), 0.0175, 0)
	_add_upright_sprite(parent, "GateCapNE", "%s/walls/wall_end_cap.png" % ENV_BASE, Vector3(3.35, 0.0, -(b + 0.45)), 0.0175, 0)

	# 3. 四面掛牆旗（FIX_PLACEMENT §12：top-anchored 於 0.92 * 牆高 = 2.58m，pixel_size = 0.0062，嚴格在牆面內）
	var banners: Array = [
		["walls/banner_wall_curve_left.png", Vector3(-11.82, 0.0, -8.94)],
		["walls/banner_wall_straight.png", Vector3(-4.64, 0.0, -10.97)],
		["walls/banner_wall_straight.png", Vector3(4.64, 0.0, -10.97)],
		["walls/banner_wall_curve_right.png", Vector3(11.82, 0.0, -8.94)],
	]
	for bn in banners:
		var path: String = "%s/%s" % [ENV_BASE, str(bn[0])]
		if not ResourceLoader.exists(path):
			continue
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			continue
		var px: float = 0.0062
		var gp: Vector3 = bn[1] as Vector3
		var sp := Sprite3D.new()
		sp.name = "WallBanner"
		sp.texture = tex
		sp.pixel_size = px
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.shaded = false
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.render_priority = 1
		# 整張貼圖頂端鎖在 2.58m（0.92 * 2.8m），絕不超過牆頂
		sp.position = Vector3(gp.x, 2.58 - float(tex.get_height()) * 0.5 * px, gp.z)
		parent.add_child(sp)


func _build_wall_torches_and_particles(parent: Node3D) -> void:
	# 6 支牆面火把（FIX_PLACEMENT §6-7：掛在牆面、火焰中心 y = 0.55 * 2.8 = 1.54m；光暈 <= 1.6m / alpha 0.42；光斑 <= 4.0m / alpha 0.32）
	var torch_xz: Array = [
		Vector2(-18.32, -4.05),
		Vector2(-11.92, -9.17),
		Vector2(-2.69, -11.44),
		Vector2(2.69, -11.44),
		Vector2(11.92, -9.17),
		Vector2(18.32, -4.05),
	]
	var flame_tex: Texture2D = load("%s/vfx_light/torch_flame_strip_1x6.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/torch_flame_strip_1x6.png" % ENV_BASE) else null
	var halo_tex: Texture2D = load("%s/vfx_light/torch_glow_halo_a.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/torch_glow_halo_a.png" % ENV_BASE) else null
	var splash_tex: Texture2D = load("%s/vfx_light/wall_light_splash.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/wall_light_splash.png" % ENV_BASE) else null
	var ember_tex: Texture2D = load("%s/vfx_light/ember_03.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/ember_03.png" % ENV_BASE) else null

	for i in range(torch_xz.size()):
		var xz: Vector2 = torch_xz[i] as Vector2
		var phase: float = float(i) * 1.15
		var flame_center := Vector3(xz.x, WALL_BACK_HEIGHT * 0.55, xz.y)  # y = 1.54m
		var torch_base := Vector3(xz.x, flame_center.y - 0.85, xz.y)
		_add_upright_sprite(parent, "WallTorch_%d" % i, "%s/props/torch_spent_a.png" % ENV_BASE, torch_base, 0.008, 1)

		var halo_sp: Sprite3D = null
		if halo_tex != null:
			halo_sp = Sprite3D.new()
			halo_sp.texture = halo_tex
			halo_sp.pixel_size = 0.0060  # 257 * 0.0060 = 1.54m <= 1.60m
			halo_sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			halo_sp.shaded = false
			halo_sp.transparent = true
			halo_sp.modulate = Color(1.0, 0.82, 0.48, 0.42)
			halo_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			halo_sp.render_priority = 2
			halo_sp.position = flame_center + Vector3(0.0, 0.05, 0.05)
			parent.add_child(halo_sp)

		if flame_tex != null:
			var fsp := Sprite3D.new()
			fsp.texture = flame_tex
			fsp.hframes = 6
			fsp.vframes = 1
			fsp.frame = i % 6
			fsp.pixel_size = 0.011
			fsp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			fsp.shaded = false
			fsp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			fsp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			fsp.render_priority = 3
			fsp.position = flame_center + Vector3(0.0, 0.12, 0.08)
			parent.add_child(fsp)
			_arena_anims.append({"sprite": fsp, "frames": 6, "fps": 10.0, "acc": float(i)})

		if splash_tex != null:
			var ssp := Sprite3D.new()
			ssp.texture = splash_tex
			ssp.pixel_size = 0.0050  # 755 * 0.0050 = 3.775m <= 4.00m
			ssp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var inward: Vector3 = (-Vector3(xz.x, 0.0, xz.y)).normalized() * 0.95
			ssp.position = Vector3(xz.x + inward.x, 0.009, xz.y + inward.z)
			ssp.shaded = false
			ssp.transparent = true
			ssp.modulate = Color(1.0, 0.82, 0.48, 0.32)
			ssp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			ssp.render_priority = -18
			ssp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(ssp)

		var light := OmniLight3D.new()
		light.name = "TorchLight_%d" % i
		light.light_color = Color(1.0, 0.72, 0.38)
		light.light_energy = 1.20
		light.omni_range = 4.5
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.position = flame_center + Vector3(0.0, 0.25, 0.25)
		parent.add_child(light)
		_torch_lights.append({"light": light, "halo": halo_sp, "phase": phase})

		if ember_tex != null:
			var p := GPUParticles3D.new()
			p.amount = 8
			p.lifetime = 2.6
			p.preprocess = 1.5
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.42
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
			p.position = flame_center + Vector3(0.0, 0.25, 0.0)
			parent.add_child(p)


func _build_perimeter_props(parent: Node3D) -> void:
	# 嚴格依 FIX_PLACEMENT §14 固定座標、pivot 錨點 y 與 StaticBody3D (CylinderShape3D, layer=1) ＋ NavigationObstacle3D
	var props: Array = [
		["props/rock_large_mossy_shadow.png", Vector3(-16.55, 0.0, -3.05), 0.635, 0.85, 1.6],
		["props/barrel_upright_shadow.png", Vector3(-15.05, 0.0, -5.05), 0.630, 0.50, 1.2],
		["props/crate_wood_shadow.png", Vector3(-12.98, 0.0, -6.53), 0.599, 0.64, 1.2],
		["props/rubble_pile_a_shadow.png", Vector3(-7.81, 0.0, -8.87), 0.604, 0.83, 1.2],
		["props/pillar_broken_tall_shadow.png", Vector3(7.81, 0.0, -8.87), 0.903, 0.50, 1.2],
		["props/rock_cluster_shadow.png", Vector3(12.98, 0.0, -6.53), 0.473, 0.70, 1.2],
		["props/barrel_tipped_shadow.png", Vector3(15.05, 0.0, -5.05), 0.467, 0.61, 1.2],
		["props/crate_broken_shadow.png", Vector3(16.55, 0.0, -3.05), 0.551, 0.68, 1.2],
		["props/brazier_spent_a_shadow.png", Vector3(-16.25, 0.0, 3.42), 0.588, 0.50, 0.8],
		["props/planks_broken_shadow.png", Vector3(16.25, 0.0, 3.42), 0.431, 0.94, 1.2],
		["props/pillar_broken_short_shadow.png", Vector3(-10.64, 0.0, 7.89), 0.599, 0.44, 0.8],
		["props/rock_small_shadow.png", Vector3(-4.77, 0.0, 9.62), 0.289, 0.38, 0.8],
		["props/rubble_pile_b_shadow.png", Vector3(10.64, 0.0, 7.89), 0.478, 0.73, 1.2],
		["props/torch_spent_b_shadow.png", Vector3(4.77, 0.0, 9.62), 0.824, 0.36, 0.8],
	]
	for idx in range(props.size()):
		var pr: Array = props[idx] as Array
		var gp: Vector3 = pr[1] as Vector3
		var psp := _add_upright_sprite(parent, "EnvProp_%d" % idx, "%s/%s" % [ENV_BASE, str(pr[0])], gp, 0.0105, 0)
		if psp != null:
			psp.position.y = float(pr[2])

		var body := StaticBody3D.new()
		body.name = "PropBody_%d" % idx
		body.collision_layer = GameEvents.LAYER_ENVIRONMENT
		body.collision_mask = 0
		body.position = gp
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = float(pr[3])
		cyl.height = float(pr[4])
		cs.shape = cyl
		cs.position.y = cyl.height * 0.5
		body.add_child(cs)
		parent.add_child(body)

		var obs := NavigationObstacle3D.new()
		obs.radius = cyl.radius + 0.12
		obs.position = gp
		parent.add_child(obs)


func _build_wall_top_animated_crowd(parent: Node3D, a: float, b: float) -> void:
	# FIX_PLACEMENT §1-2：觀眾站於後牆帽頂看台（feet_y = WALL_BACK_HEIGHT + 0.24 = 3.04m），2 排密集動畫歡呼條，parallax = 1.0
	var tex_a: Texture2D = load("res://assets/arena/anim/anim_crowd_cheer_1x6.png") as Texture2D if ResourceLoader.exists("res://assets/arena/anim/anim_crowd_cheer_1x6.png") else null
	var tex_b: Texture2D = load("res://assets/arena/anim/anim_crowd_cheer_b_1x6.png") as Texture2D if ResourceLoader.exists("res://assets/arena/anim/anim_crowd_cheer_b_1x6.png") else null
	if tex_a == null and tex_b == null:
		return

	var crowd_root := Node3D.new()
	crowd_root.name = "WallTopAnimatedCrowd"
	parent.add_child(crowd_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231
	var feet_base_y: float = WALL_BACK_HEIGHT + WALL_CAP_THICKNESS  # 3.04m
	var px: float = 0.0105
	var pivot_offset_y: float = (127.0 - 68.0) * px  # +0.6195m（單格 320x136，腳底 y=127）

	# 兩排沿後弧 200°..340° 排佈，皆嚴格維持 z >= -(b + 1.55) 站在牆頂看台上
	var row_specs: Array = [
		{"a": a + 0.95, "b": b + 0.95, "y_add": 0.00, "count": 15},
		{"a": a + 1.45, "b": b + 1.45, "y_add": 0.35, "count": 15},
	]
	for r_idx in range(row_specs.size()):
		var rs: Dictionary = row_specs[r_idx] as Dictionary
		var ra: float = float(rs["a"])
		var rb: float = float(rs["b"])
		var y_add: float = float(rs["y_add"])
		var cnt: int = int(rs["count"])
		for i in range(cnt):
			var deg: float = lerpf(202.0, 338.0, float(i) / float(maxi(1, cnt - 1)))
			var rad: float = deg_to_rad(deg)
			var cx: float = cos(rad) * ra
			var cz: float = sin(rad) * rb
			if absf(cx) < 3.6:
				continue  # 避開 12 點鐘 BOSS 城門正後方

			var use_b: bool = (tex_b != null) and (tex_a == null or rng.randi() % 2 == 1)
			var tex: Texture2D = tex_b if use_b else tex_a
			var start_frame: int = rng.randi_range(0, 5)
			var sp := Sprite3D.new()
			sp.name = "CrowdCheer_r%d_%d" % [r_idx, i]
			sp.texture = tex
			sp.hframes = 6
			sp.vframes = 1
			sp.frame = start_frame
			sp.flip_h = (rng.randi() % 2 == 1)
			sp.pixel_size = px
			sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.shaded = false
			sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			sp.modulate = Color(0.80, 0.78, 0.76, 1.0)  # 降飽和至 HSV S <= 0.45
			sp.render_priority = -28
			sp.position = Vector3(cx, feet_base_y + y_add + pivot_offset_y, cz)
			crowd_root.add_child(sp)
			_arena_anims.append({"sprite": sp, "frames": 6, "fps": 6.0, "acc": float(start_frame)})


func _build_foreground_silhouette_layer() -> void:
	# FIX_PLACEMENT §13：前景 CanvasLayer layer = 0（嚴格低於 BattleUI layer = 1），僅保留底部兩角 <= 15% 高度
	var cl := CanvasLayer.new()
	cl.name = "ForegroundSilhouetteLayer"
	cl.layer = 0
	add_child(cl)

	_fg_parallax_root = Control.new()
	_fg_parallax_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fg_parallax_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_fg_parallax_root)

	var fg_specs: Array = [
		["foreground/fg_pillar_silhouette.png", 0.01, 0.15, 0.65],
		["foreground/fg_flag_pole_silhouette.png", 0.88, 0.15, 0.65],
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
		tr.anchor_right = x_ratio + 0.11
		tr.anchor_top = 1.0 - h_ratio
		tr.anchor_bottom = 1.02
		tr.offset_left = -24.0
		tr.offset_right = 24.0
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


func _add_upright_sprite_pivot(parent: Node3D, node_name: String, tex_path: String, ground_pos: Vector3, px_size: float, pivot_y_px: float, priority: int) -> Sprite3D:
	var sp := _add_upright_sprite(parent, node_name, tex_path, ground_pos, px_size, priority)
	if sp != null and sp.texture != null:
		sp.position.y = ground_pos.y + (pivot_y_px - float(sp.texture.get_height()) * 0.5) * px_size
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
