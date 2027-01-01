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
const WALL_CAP_TOP_TILE_M: float = 2.4   # ENV-01：頂視石板一張（256px）對應的世界尺寸（m），對齊牆面像素密度
const WALL_CAP_SIDE_TILE_M: float = 3.3  # ENV-01：牆帽側邊橫條一張對應的世界長度（m）
const BOSS_GATE_PX: float = 0.0104   # 240px * 0.0104 = 2.50m <= 0.90 * 2.8m
const SIDE_GATE_PX: float = 0.0069   # 384px * 0.0069 = 2.65m <= 0.95 * 2.8m
const CROWD_STRIP_PX: float = 0.011
const CROWD_STAND_OFFSET: float = 1.50     # 觀眾橫條所在橢圓相對 a/b 的外擴（m）
const CROWD_BLEACHER_OFFSET: float = 1.62   # 空看台緊貼觀眾橫條後方
const CROWD_STAND_BOTTOM_Y: float = 2.05    # 觀眾橫條底端高度（藏在後牆後）
const CROWD_BLEACHER_BOTTOM_Y: float = 2.75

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
	# ENV-01：牆面改用灰石磚（去除原貼圖內的紅磚），舊 wall_brick_face_tile.png 保留但不再引用
	var face_tex: Texture2D = load("%s/walls/wall_brick_face_tile_gray.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/walls/wall_brick_face_tile_gray.png" % ENV_BASE) else null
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

	# ENV-01：牆帽頂面改用頂視石板 wall_cap_top_tile.png（世界座標 UV，像素密度對齊牆面，不再被拉伸）；
	# 牆帽側面（0.24m 厚的側邊）沿用舊側邊橫條 wall_brick_cap_tile.png。
	var cap_top_path: String = "%s/walls/wall_cap_top_tile.png" % ENV_BASE
	var cap_top_mat := StandardMaterial3D.new()
	cap_top_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cap_top_mat.texture_repeat = true
	cap_top_mat.roughness = 0.82
	if ResourceLoader.exists(cap_top_path):
		cap_top_mat.albedo_texture = load(cap_top_path) as Texture2D
		cap_top_mat.albedo_color = Color(0.96, 0.94, 0.90, 1.0)
	else:
		cap_top_mat = cap_mat

	var walls_root := Node3D.new()
	walls_root.name = "TexturedOval3DWalls"
	parent.add_child(walls_root)

	var wall_a: float = a + 0.35 + WALL_THICKNESS * 0.5
	var wall_b: float = b + 0.35 + WALL_THICKNESS * 0.5
	var seg_info: Array[Dictionary] = []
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
		seg_info.append({"i": i, "p0": p0, "p1": p1, "gap": is_boss_gap or is_west_gap or is_east_gap, "back": sin(t_mid) <= 0.10, "len": edge.length(), "dir": edge.normalized()})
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
		var cap_size := Vector3(seg_len + 0.08, WALL_CAP_THICKNESS, WALL_THICKNESS + 0.16)
		cap.mesh = _make_wall_cap_mesh(cap_size, mid, yaw, cap_top_mat, cap_mat)
		cap.position = Vector3(mid.x, wall_h + WALL_CAP_THICKNESS * 0.5, mid.z)
		cap.rotation.y = yaw
		walls_root.add_child(cap)

		if is_back_arc and (i % 2 == 0):
			var merlon := MeshInstance3D.new()
			var mbox := BoxMesh.new()
			mbox.size = Vector3(seg_len * 0.48, 0.48, WALL_THICKNESS * 0.82)
			merlon.mesh = _make_wall_cap_mesh(mbox.size, mid, yaw, cap_top_mat, cap_mat)
			merlon.position = Vector3(mid.x, wall_h + WALL_CAP_THICKNESS + 0.24, mid.z)
			merlon.rotation.y = yaw
			walls_root.add_child(merlon)

	_build_wall_end_pillars(parent, seg_info)


func _build_gates_and_wall_banners(parent: Node3D, a: float, b: float) -> void:
	# 1. 三座新版城門（嚴格低於牆高：BOSS <= 0.90*牆高 2.52m、側門 <= 0.95*牆高 2.66m，使用 bottom pivot 錨點）
	# ENV-01：改用寬幅 BOSS 門 gate_boss_wide.png（640x240），門頂 <= 0.90 * 2.8m；舊 gate_boss_corrupted.png 保留不引用
	var wall_a: float = a + 0.35 + WALL_THICKNESS * 0.5
	_add_fixed_south_sprite(parent, "BossGate12", "%s/gate/gate_boss_wide.png" % ENV_BASE, Vector3(0.0, 0.0, -(b + 0.75)), BOSS_GATE_PX, 237.0, 0)
	# ENV-01：東西側門改用側門專用圖（已是南向 50° 投影），朝南固定、不繞 Y 轉 90°；西側藍旗、東側紅旗維持不變
	# 側門圖的縱軸是開口沿 Z 的寬度（北柱在上、南柱在下），所以直立朝南擺放時，貼圖高度對應開口的南北跨距。
	_add_fixed_south_sprite(parent, "AllyGate9", "%s/gate/gate_side_blue.png" % ENV_BASE, Vector3(-(wall_a - 0.55), 0.0, 0.0), SIDE_GATE_PX, 372.0, 0)
	_add_fixed_south_sprite(parent, "EnemyGate3", "%s/gate/gate_side_red.png" % ENV_BASE, Vector3(wall_a - 0.55, 0.0, 0.0), SIDE_GATE_PX, 372.0, 0)
	# 2. 城門兩側牆端柱收頭改由 _build_wall_end_pillars()（wall_pillar_end.png）統一處理

	# 3. 四面掛牆旗（FIX_PLACEMENT §12：top-anchored 於 0.92 * 牆高 = 2.58m，pixel_size = 0.0062，嚴格在牆面內）
	var banners: Array = [
		# ENV-01：弧牆旗幟一律改用直式 banner_wall_straight.png（舊 curve_left/right 保留不引用）
		["walls/banner_wall_straight.png", Vector3(-11.82, 0.0, -8.94)],
		["walls/banner_wall_straight.png", Vector3(-4.64, 0.0, -10.97)],
		["walls/banner_wall_straight.png", Vector3(4.64, 0.0, -10.97)],
		["walls/banner_wall_straight.png", Vector3(11.82, 0.0, -8.94)],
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
		# ENV-01：關閉 billboard，旗面轉到該處牆面切線方向，並往牆內推 0.03m 避免 z-fighting
		sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.shaded = false
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.render_priority = 1
		var ia: float = ArenaManager.ARENA_OVAL_A + 0.35
		var ib: float = ArenaManager.ARENA_OVAL_B + 0.35
		var t_near: float = atan2(gp.z / ib, gp.x / ia)
		var tang := Vector2(-ia * sin(t_near), ib * cos(t_near)).normalized()
		var n_in := Vector2(cos(t_near) / ia, sin(t_near) / ib).normalized()  # 指向場內
		sp.rotation.y = atan2(-tang.y, tang.x)
		var outward: Vector2 = n_in * -0.03
		# 整張貼圖頂端鎖在 2.58m（0.92 * 2.8m），絕不超過牆頂
		sp.position = Vector3(gp.x + outward.x, 2.58 - float(tex.get_height()) * 0.5 * px, gp.z + outward.y)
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
	# ENV-01：地面光斑改用柔邊暖黃 wall_light_splash_warm.png（加法混合、alpha 0.2）
	var splash_tex: Texture2D = load("%s/vfx_light/wall_light_splash_warm.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/vfx_light/wall_light_splash_warm.png" % ENV_BASE) else null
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
			ssp.pixel_size = 0.0074  # 512 * 0.0074 = 3.79m <= 4.00m
			ssp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var inward: Vector3 = (-Vector3(xz.x, 0.0, xz.y)).normalized() * 0.95
			ssp.position = Vector3(xz.x + inward.x, 0.009, xz.y + inward.z)
			ssp.shaded = false
			ssp.transparent = true
			ssp.modulate = Color(1.0, 1.0, 1.0, 0.20)
			var splash_mat := StandardMaterial3D.new()
			splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			splash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			splash_mat.albedo_texture = splash_tex
			splash_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			splash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			splash_mat.render_priority = -18
			ssp.material_override = splash_mat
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
	# ENV-01：後牆後方連續看台。空看台 bleacher_tier_strip 在後（較高、較外側），
	# 觀眾橫條 crowd_stand_strip_1x6（6 格歡呼動畫）在前；依弧長等距排列，左右無縫相接。
	# 橫條底部藏在後牆後面，由牆遮住，不會浮空。舊橢圓觀眾 anim_crowd_cheer_* 保留但不引用。
	var crowd_tex: Texture2D = load("%s/crowd_bg/crowd_stand_strip_1x6.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/crowd_bg/crowd_stand_strip_1x6.png" % ENV_BASE) else null
	var bleacher_tex: Texture2D = load("%s/crowd_bg/bleacher_tier_strip.png" % ENV_BASE) as Texture2D if ResourceLoader.exists("%s/crowd_bg/bleacher_tier_strip.png" % ENV_BASE) else null
	if crowd_tex == null and bleacher_tex == null:
		return

	var crowd_root := Node3D.new()
	crowd_root.name = "BackBleacherCrowd"
	parent.add_child(crowd_root)

	var px: float = CROWD_STRIP_PX
	var strip_w: float = 384.0 * px
	# 兩段弧：西側 202°..BOSS 門西側、東側 BOSS 門東側..338°
	var arcs: Array = [[202.0, 250.0], [290.0, 338.0]]
	var tiers: Array = [
		{"tex": bleacher_tex, "frames": 1, "off": CROWD_BLEACHER_OFFSET, "bottom": CROWD_BLEACHER_BOTTOM_Y, "name": "Bleacher"},
		{"tex": crowd_tex, "frames": 6, "off": CROWD_STAND_OFFSET, "bottom": CROWD_STAND_BOTTOM_Y, "name": "CrowdStand"},
	]
	for arc_i in range(arcs.size()):
		var d0: float = float(arcs[arc_i][0])
		var d1: float = float(arcs[arc_i][1])
		for tier in tiers:
			var td: Dictionary = tier as Dictionary
			var tex: Texture2D = td["tex"] as Texture2D
			if tex == null:
				continue
			var off: float = float(td["off"])
			var ea: float = a + off
			var eb: float = b + off
			# 弧長取樣表
			var steps: int = 400
			var cum: Array[float] = [0.0]
			var prev := Vector2(cos(deg_to_rad(d0)) * ea, sin(deg_to_rad(d0)) * eb)
			for k in range(1, steps + 1):
				var dg: float = lerpf(d0, d1, float(k) / float(steps))
				var pt := Vector2(cos(deg_to_rad(dg)) * ea, sin(deg_to_rad(dg)) * eb)
				cum.append(cum[k - 1] + prev.distance_to(pt))
				prev = pt
			var total: float = cum[steps]
			var cnt: int = maxi(1, int(round(total / strip_w)))
			var spacing: float = total / float(cnt)
			var fit: float = spacing / strip_w  # 微調寬度讓整段剛好無縫填滿
			for j in range(cnt):
				var target: float = (float(j) + 0.5) * spacing
				var kk: int = 1
				while kk < steps and cum[kk] < target:
					kk += 1
				var frac: float = float(kk - 1) + (target - cum[kk - 1]) / maxf(0.0001, cum[kk] - cum[kk - 1])
				var deg: float = lerpf(d0, d1, frac / float(steps))
				var rad: float = deg_to_rad(deg)
				var sp := Sprite3D.new()
				sp.name = "%s_%d_%d" % [str(td["name"]), arc_i, j]
				sp.texture = tex
				sp.hframes = int(td["frames"])
				sp.vframes = 1
				sp.frame = 0
				sp.pixel_size = px
				sp.scale = Vector3(fit, 1.0, 1.0)
				sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
				sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				sp.shaded = false
				sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
				sp.render_priority = -28 if int(td["frames"]) == 6 else -29
				var h: float = float(tex.get_height())
				sp.position = Vector3(cos(rad) * ea, float(td["bottom"]) + h * 0.5 * px, sin(rad) * eb)
				crowd_root.add_child(sp)
				if int(td["frames"]) > 1:
					_arena_anims.append({"sprite": sp, "frames": int(td["frames"]), "fps": 6.0, "acc": 0.0})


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

## ENV-01：牆帽／牆垛網格。頂面與底面用頂視石板（世界座標 XZ 投影 UV），四個側面用側邊橫條。
## 以世界座標取 UV，相鄰牆段的頂面紋理連續，且不會因牆段長度不同而被拉伸。
func _make_wall_cap_mesh(size: Vector3, mid: Vector3, yaw: float, top_mat: Material, side_mat: Material) -> ArrayMesh:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var c: float = cos(yaw)
	var sn: float = sin(yaw)
	var mesh := ArrayMesh.new()

	# 頂面（+Y）與底面（-Y）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tb: Array = [
		[Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3.UP],
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3.DOWN],
	]
	for f in tb:
		var q: Array = f as Array
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[idx] as Vector3
			var wx: float = mid.x + v.x * c + v.z * sn
			var wz: float = mid.z - v.x * sn + v.z * c
			st.set_normal(q[4] as Vector3)
			st.set_uv(Vector2(wx, wz) / WALL_CAP_TOP_TILE_M)
			st.add_vertex(v)
	st.commit(mesh)
	mesh.surface_set_material(0, top_mat)

	# 側面：u 沿牆長、v 沿高度
	var ss := SurfaceTool.new()
	ss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: Array = [
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3(0, 0, 1)],
		[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(0, 0, -1)],
		[Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(1, 0, 0)],
		[Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), Vector3(-1, 0, 0)],
	]
	for f2 in faces:
		var q2: Array = f2 as Array
		var uvs: Array = [Vector2(0, 1), Vector2(size.x / WALL_CAP_SIDE_TILE_M, 1), Vector2(size.x / WALL_CAP_SIDE_TILE_M, 0), Vector2(0, 0)]
		for idx2 in [0, 1, 2, 0, 2, 3]:
			ss.set_normal(q2[4] as Vector3)
			ss.set_uv(uvs[idx2] as Vector2)
			ss.add_vertex(q2[idx2] as Vector3)
	ss.commit(mesh)
	mesh.surface_set_material(1, side_mat)
	return mesh


## ENV-01：門口牆端與高低牆交界補端柱，避免牆以平切斷面收尾。
## 端柱用有厚度的 3D 方柱（牆面灰磚 + 頂視石板），尺寸與牆同高、略寬於牆厚。
## wall_pillar_end.png 是正面圖，直立擺在側向牆端時只看得到頂蓋、變成一塊平板，所以保留素材但不引用。
func _build_wall_end_pillars(parent: Node3D, seg_info: Array[Dictionary]) -> void:
	if seg_info.size() != WALL_SEGMENTS:
		return
	var face_path: String = "%s/walls/wall_brick_face_tile_gray.png" % ENV_BASE
	var top_path: String = "%s/walls/wall_cap_top_tile.png" % ENV_BASE
	var face_mat := StandardMaterial3D.new()
	face_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	face_mat.texture_repeat = true
	face_mat.roughness = 0.88
	if ResourceLoader.exists(face_path):
		face_mat.albedo_texture = load(face_path) as Texture2D
		face_mat.albedo_color = Color(0.95, 0.92, 0.90, 1.0)
		face_mat.uv1_scale = Vector3(0.45, 1.4, 1.0)
	var top_mat := StandardMaterial3D.new()
	top_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	top_mat.texture_repeat = true
	top_mat.roughness = 0.82
	if ResourceLoader.exists(top_path):
		top_mat.albedo_texture = load(top_path) as Texture2D
		top_mat.albedo_color = Color(0.96, 0.94, 0.90, 1.0)
	var root := Node3D.new()
	root.name = "WallEndPillars"
	parent.add_child(root)
	var n: int = seg_info.size()
	var count: int = 0
	for k in range(n):
		var cur: Dictionary = seg_info[k]
		var nxt: Dictionary = seg_info[(k + 1) % n]
		var cur_gap: bool = bool(cur["gap"])
		var nxt_gap: bool = bool(nxt["gap"])
		var cur_back: bool = bool(cur["back"])
		var nxt_back: bool = bool(nxt["back"])
		var at_gap_edge: bool = cur_gap != nxt_gap
		var at_height_step: bool = (not cur_gap) and (not nxt_gap) and (cur_back != nxt_back)
		if not at_gap_edge and not at_height_step:
			continue
		var kept: Dictionary = cur if not cur_gap else nxt
		var kept_h: float = WALL_BACK_HEIGHT if bool(kept["back"]) else WALL_FRONT_HEIGHT
		var joint: Vector3 = cur["p1"] as Vector3
		var d: Vector3 = (kept["dir"] as Vector3).normalized()
		# 方柱沿牆方向的長度
		var along: float = 0.72
		var shift := Vector3.ZERO
		if at_gap_edge:
			# 往開口內推半個柱寬，讓柱身蓋住端面
			shift = (d if not cur_gap else -d) * (along * 0.35)
		var yaw: float = -atan2(d.z, d.x)
		var body_h: float = kept_h + WALL_CAP_THICKNESS + 0.10
		var body := MeshInstance3D.new()
		body.name = "WallEndPillar_%d" % count
		var box := BoxMesh.new()
		box.size = Vector3(along, body_h, WALL_THICKNESS + 0.30)
		box.material = face_mat
		body.mesh = box
		body.position = Vector3(joint.x + shift.x, body_h * 0.5, joint.z + shift.z)
		body.rotation.y = yaw
		root.add_child(body)
		var cap := MeshInstance3D.new()
		cap.name = "WallEndPillarCap_%d" % count
		var cap_size := Vector3(along + 0.18, 0.20, WALL_THICKNESS + 0.48)
		cap.mesh = _make_wall_cap_mesh(cap_size, Vector3(joint.x + shift.x, 0.0, joint.z + shift.z), yaw, top_mat, face_mat)
		cap.position = Vector3(joint.x + shift.x, body_h + 0.10, joint.z + shift.z)
		cap.rotation.y = yaw
		root.add_child(cap)
		count += 1


## ENV-01：朝南固定方向的直立 Sprite3D（不 billboard、不繞 Y 旋轉）。bottom_px 為貼圖內容底端所在列，對齊 ground_pos.y。
func _add_fixed_south_sprite(parent: Node3D, node_name: String, tex_path: String, ground_pos: Vector3, px_size: float, bottom_px: float, priority: int) -> Sprite3D:
	if not ResourceLoader.exists(tex_path):
		return null
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return null
	var sp := Sprite3D.new()
	sp.name = node_name
	sp.texture = tex
	sp.pixel_size = px_size
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sp.render_priority = priority
	sp.position = Vector3(ground_pos.x, ground_pos.y + (bottom_px - float(tex.get_height()) * 0.5) * px_size, ground_pos.z)
	parent.add_child(sp)
	return sp
