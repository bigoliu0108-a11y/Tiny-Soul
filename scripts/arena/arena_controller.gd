extends Node3D
## 橢圓皇家競技場主控制器（2.5D 立體圍牆＋牆根接觸陰影＋明確圖層排序）
## - 可移動區：橢圓沙土地面 (x / 19.0)^2 + (z / 11.0)^2 <= 1.0，並建立 36 段橢圓實體碰撞牆。
## - 圖層順序（Render Priority + 真 3D 深度）：
##   1. 看台與皇家觀禮台背景（render_priority = -30 / -26）
##   2. 橢圓沙土地面（render_priority = -24）＋牆根接觸陰影環（render_priority = -22）
##   3. 上半弧立體紅磚後牆（高 3.0m，含垛口）與 3/9/12 點鐘直立拱門（真 3D 網格＋直立貼圖）
##   4. 地面預警紅圈（render_priority = 12～16，no_depth_test = true，絕不被前牆遮擋）
##   5. 場內單位與石頭（真 3D Z 軸深度排序）
##   6. 下半弧低矮立體前石欄（高 0.62m，半透明低視線不擋角色與紅圈）
##   7. VFX 命中／彈刀／完美機制特效（render_priority = 45～60，最前層置頂）

const WALL_BACK_HEIGHT: float = 3.0
const WALL_BACK_THICKNESS: float = 1.15
const WALL_FRONT_HEIGHT: float = 0.62
const WALL_FRONT_THICKNESS: float = 0.72
const WALL_SEGMENTS: int = 36

@onready var outer_scenery_root: Node3D = $OuterScenery
@onready var hero_node: Node3D = $Hero
@onready var arena_camera: Camera3D = $ArenaCamera

var _arena_anims: Array[Dictionary] = []


func _ready() -> void:
	ArenaManager.register_arena(self)
	_build_oval_royal_arena()
	if is_instance_valid(hero_node):
		hero_node.global_position = ArenaManager.get_hero_spawn_position()
		if arena_camera != null and arena_camera.has_method("set_target"):
			arena_camera.call("set_target", hero_node, true)


func _process(delta: float) -> void:
	if _arena_anims.is_empty():
		return
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)
	for entry in _arena_anims:
		var sp: Sprite3D = entry["sprite"] as Sprite3D
		if not is_instance_valid(sp):
			continue
		var frames: int = int(entry["frames"])
		var fps: float = float(entry["fps"])
		var acc: float = float(entry["acc"]) + real_dt * fps
		entry["acc"] = acc
		sp.frame = int(floor(acc)) % frames


func _build_oval_royal_arena() -> void:
	# 隱藏舊方形草地網格與舊方形外圍樹石
	for legacy_name in ["Ground", "Floor", "GrassFloor", "ArenaFloor"]:
		var n: Node = get_node_or_null(legacy_name)
		if n is Node3D:
			(n as Node3D).visible = false

	var arena_vis := Node3D.new()
	arena_vis.name = "OvalRoyalArenaVisuals"
	add_child(arena_vis)

	var a: float = ArenaManager.ARENA_OVAL_A
	var b: float = ArenaManager.ARENA_OVAL_B

	# 1. 外圍深草／看台底地（比橢圓沙地更大，托底防穿幫）
	_build_outer_backdrop_floor(arena_vis, a, b)

	# 2. 橢圓黃沙地面（精準貼合 (x/a)^2 + (z/b)^2 <= 1）
	_build_oval_sand_mesh(arena_vis, a, b)

	# 3. 牆根接觸陰影環（Contact Shadow：沿內圈柔暗漸層，拉出圍牆與沙地的高低立體落差）
	_build_wall_contact_shadow_ring(arena_vis, a, b)

	# 4. 立體紅磚圍牆（上半弧 3.0m 高牆＋垛口；下半弧 0.62m 低矮半透明石欄不擋紅圈）
	_build_3d_oval_walls(arena_vis, a, b)

	# 5. 北側觀眾看台背景、12 點鐘皇家觀禮台與 3/9/12 點鐘直立拱門
	_build_stands_and_gates(arena_vis, a, b)

	# 6. 動態火把、火盆、藍紅戰旗與歡呼觀眾（直立掛於牆頂與看台，錯峰 phase_offset）
	_build_wall_animated_overlays(arena_vis, a, b)

	# 7. 邊緣裝飾道具（刻意置於圍牆外緣或角落，絕不阻擋主推線與 3/9/12 入口）
	_build_perimeter_props(arena_vis, a, b)

	# 8. 36 段橢圓實體物理碰撞牆（LAYER_ENVIRONMENT）
	_build_oval_collision_ring(a, b)


func _build_outer_backdrop_floor(parent: Node3D, a: float, b: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "OuterBackdrop"
	var plane := PlaneMesh.new()
	plane.size = Vector2(a * 3.4, b * 3.8)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.18, 0.28, 0.16, 1.0)
	mat.render_priority = -32
	plane.material = mat
	mi.mesh = plane
	mi.position = Vector3(0.0, -0.04, -1.5)
	parent.add_child(mi)


func _build_oval_sand_mesh(parent: Node3D, a: float, b: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 64
	var center := Vector3(0.0, 0.0, 0.0)
	for i in range(segs):
		var t0: float = (float(i) / float(segs)) * TAU
		var t1: float = (float(i + 1) / float(segs)) * TAU
		var p0 := Vector3(cos(t0) * (a + 0.35), 0.0, sin(t0) * (b + 0.35))
		var p1 := Vector3(cos(t1) * (a + 0.35), 0.0, sin(t1) * (b + 0.35))
		var uv0 := Vector2(0.5 + cos(t0) * 0.44, 0.5 + sin(t0) * 0.44)
		var uv1 := Vector2(0.5 + cos(t1) * 0.44, 0.5 + sin(t1) * 0.44)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(center)
		st.set_uv(uv1)
		st.add_vertex(p1)
		st.set_uv(uv0)
		st.add_vertex(p0)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.render_priority = -24
	if ResourceLoader.exists("res://assets/arena/arena_ground_oval.png"):
		mat.albedo_texture = load("res://assets/arena/arena_ground_oval.png") as Texture2D
		mat.albedo_color = Color(0.96, 0.93, 0.86, 1.0)
	else:
		mat.albedo_color = Color(0.76, 0.65, 0.44, 1.0)

	var mi := MeshInstance3D.new()
	mi.name = "OvalSandGround"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_wall_contact_shadow_ring(parent: Node3D, a: float, b: float) -> void:
	# 兩層柔暗漸層陰影帶，緊貼圍牆內根部（拉出立體高度與厚重落地感）
	var bands: Array = [
		{"inset": 0.95, "alpha": 0.36, "y": 0.005, "prio": -22},
		{"inset": 1.85, "alpha": 0.16, "y": 0.004, "prio": -23},
	]
	for band in bands:
		var inset: float = float(band["inset"])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs: int = 64
		for i in range(segs):
			var t0: float = (float(i) / float(segs)) * TAU
			var t1: float = (float(i + 1) / float(segs)) * TAU
			var out0 := Vector3(cos(t0) * (a + 0.15), 0.0, sin(t0) * (b + 0.15))
			var out1 := Vector3(cos(t1) * (a + 0.15), 0.0, sin(t1) * (b + 0.15))
			var in0 := Vector3(cos(t0) * maxf(1.0, a - inset), 0.0, sin(t0) * maxf(1.0, b - inset))
			var in1 := Vector3(cos(t1) * maxf(1.0, a - inset), 0.0, sin(t1) * maxf(1.0, b - inset))
			st.add_vertex(out0)
			st.add_vertex(in1)
			st.add_vertex(in0)
			st.add_vertex(out0)
			st.add_vertex(out1)
			st.add_vertex(in1)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.06, 0.04, 0.03, float(band["alpha"]))
		mat.render_priority = int(band["prio"])
		var mi := MeshInstance3D.new()
		mi.name = "WallContactShadow"
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.position.y = float(band["y"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


func _build_3d_oval_walls(parent: Node3D, a: float, b: float) -> void:
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = Color(0.56, 0.25, 0.20, 1.0)  # 暖紅磚立體後牆
	back_mat.roughness = 0.88

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.72, 0.64, 0.54, 1.0)  # 石質牆頂壓條與垛口
	cap_mat.roughness = 0.82

	var front_mat := StandardMaterial3D.new()
	front_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	front_mat.albedo_color = Color(0.52, 0.26, 0.22, 0.72)  # 下半弧低矮微透前石欄（不擋角色與紅圈）
	front_mat.roughness = 0.85

	var walls_root := Node3D.new()
	walls_root.name = "Oval3DWalls"
	parent.add_child(walls_root)

	for i in range(WALL_SEGMENTS):
		var t0: float = (float(i) / float(WALL_SEGMENTS)) * TAU
		var t1: float = (float(i + 1) / float(WALL_SEGMENTS)) * TAU
		var t_mid: float = (t0 + t1) * 0.5
		var p0 := Vector3(cos(t0) * (a + 0.45), 0.0, sin(t0) * (b + 0.45))
		var p1 := Vector3(cos(t1) * (a + 0.45), 0.0, sin(t1) * (b + 0.45))
		var mid: Vector3 = (p0 + p1) * 0.5
		var edge: Vector3 = p1 - p0
		var seg_len: float = edge.length() + 0.24
		var yaw: float = -atan2(edge.z, edge.x)

		# 預留 3/9/12 點鐘拱門淨空缺口，讓拱門本體無重疊穿插
		var is_boss_gap: bool = absf(mid.x) < 2.5 and mid.z < -b * 0.85
		var is_west_gap: bool = mid.x < -a * 0.92 and absf(mid.z) < 2.2
		var is_east_gap: bool = mid.x > a * 0.92 and absf(mid.z) < 2.2
		if is_boss_gap or is_west_gap or is_east_gap:
			continue

		var is_back_arc: bool = sin(t_mid) <= 0.12  # 上半弧（含左右側上半段）採 3.0m 高立體紅磚牆
		var wall_h: float = WALL_BACK_HEIGHT if is_back_arc else WALL_FRONT_HEIGHT
		var wall_t: float = WALL_BACK_THICKNESS if is_back_arc else WALL_FRONT_THICKNESS

		var seg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(seg_len, wall_h, wall_t)
		box.material = back_mat if is_back_arc else front_mat
		seg.mesh = box
		seg.position = Vector3(mid.x, wall_h * 0.5, mid.z)
		seg.rotation.y = yaw
		walls_root.add_child(seg)

		# 牆頂石質壓條與垛口（強化 2.5D 厚度輪廓）
		var cap := MeshInstance3D.new()
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(seg_len + 0.08, 0.24, wall_t + 0.16)
		cap_box.material = cap_mat if is_back_arc else front_mat
		cap.mesh = cap_box
		cap.position = Vector3(mid.x, wall_h + 0.12, mid.z)
		cap.rotation.y = yaw
		walls_root.add_child(cap)

		if is_back_arc and (i % 2 == 0):
			var merlon := MeshInstance3D.new()
			var mbox := BoxMesh.new()
			mbox.size = Vector3(seg_len * 0.48, 0.52, wall_t * 0.85)
			mbox.material = cap_mat
			merlon.mesh = mbox
			merlon.position = Vector3(mid.x, wall_h + 0.46, mid.z)
			merlon.rotation.y = yaw
			walls_root.add_child(merlon)


func _build_stands_and_gates(parent: Node3D, a: float, b: float) -> void:
	# 北側綠色觀眾看台背景（斜立於後牆後方，形成真正的 2.5D 環形看台層次）
	if ResourceLoader.exists("res://assets/arena/arena_stands_crowd.png"):
		var stands_sp := Sprite3D.new()
		stands_sp.name = "NorthStandsBackdrop"
		stands_sp.texture = load("res://assets/arena/arena_stands_crowd.png") as Texture2D
		stands_sp.pixel_size = 0.022
		stands_sp.rotation_degrees = Vector3(-34.0, 0.0, 0.0)
		stands_sp.position = Vector3(0.0, 4.8, -(b + 5.6))
		stands_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		stands_sp.shaded = false
		stands_sp.render_priority = -28
		parent.add_child(stands_sp)

	# 12 點鐘正上方：深藍金邊「皇家觀禮台」
	_add_upright_asset(parent, "RoyalBox12", "res://assets/arena/arena_royal_box.png", Vector3(0.0, 2.2, -(b + 2.4)), 0.0145, -20)

	# 三大直立拱門（12 點鐘首領大閘門、9 點鐘我方出口、3 點鐘敵方出口）
	_add_upright_asset(parent, "BossGate12", "res://assets/arena/gate_boss_open.png", Vector3(0.0, 0.0, -(b + 0.45)), 0.0125, -14)
	_add_upright_asset(parent, "AllyGate9", "res://assets/arena/gate_army_left.png", Vector3(-(a + 0.65), 0.0, 0.0), 0.0125, -14)
	_add_upright_asset(parent, "EnemyGate3", "res://assets/arena/gate_army_right.png", Vector3(a + 0.65, 0.0, 0.0), 0.0125, -14)


func _build_wall_animated_overlays(parent: Node3D, a: float, b: float) -> void:
	# 依橢圓立體牆頂與看台位置擺放直立動態火把、火盆、藍／紅戰旗與歡呼觀眾（錯峰 phase_offset）
	var anim_specs: Array = [
		# 後牆火把（沿上半弧立體牆頂）
		["anim_torch_flame_1x6.png", 6, 10.0, 0, Vector3(-12.5, WALL_BACK_HEIGHT + 0.4, -b * 0.76), 0.018],
		["anim_torch_flame_1x6.png", 6, 10.0, 2, Vector3(-6.2, WALL_BACK_HEIGHT + 0.4, -b * 0.95), 0.018],
		["anim_torch_flame_1x6.png", 6, 10.0, 4, Vector3(6.2, WALL_BACK_HEIGHT + 0.4, -b * 0.95), 0.018],
		["anim_torch_flame_1x6.png", 6, 10.0, 1, Vector3(12.5, WALL_BACK_HEIGHT + 0.4, -b * 0.76), 0.018],
		# 皇家觀禮台兩側火盆
		["anim_brazier_flame_1x6.png", 6, 10.0, 2, Vector3(-4.2, WALL_BACK_HEIGHT + 1.2, -(b + 1.8)), 0.017],
		["anim_brazier_flame_1x6.png", 6, 10.0, 5, Vector3(4.2, WALL_BACK_HEIGHT + 1.2, -(b + 1.8)), 0.017],
		# 左右兩軍藍／紅戰旗（直立插於 9 點鐘／3 點鐘後牆側翼）
		["anim_banner_blue_1x6.png", 6, 8.0, 0, Vector3(-15.8, WALL_BACK_HEIGHT + 0.1, -b * 0.56), 0.018],
		["anim_banner_blue_1x6.png", 6, 8.0, 3, Vector3(-18.2, WALL_BACK_HEIGHT + 0.1, -b * 0.28), 0.018],
		["anim_banner_red_1x6.png", 6, 8.0, 1, Vector3(15.8, WALL_BACK_HEIGHT + 0.1, -b * 0.56), 0.018],
		["anim_banner_red_1x6.png", 6, 8.0, 4, Vector3(18.2, WALL_BACK_HEIGHT + 0.1, -b * 0.28), 0.018],
		# 觀眾看台歡呼動態群眾
		["anim_crowd_cheer_1x6.png", 6, 6.0, 0, Vector3(-10.5, WALL_BACK_HEIGHT + 1.5, -(b + 2.3)), 0.022],
		["anim_crowd_cheer_b_1x6.png", 6, 6.0, 2, Vector3(10.5, WALL_BACK_HEIGHT + 1.5, -(b + 2.3)), 0.022],
	]
	for spec in anim_specs:
		var tex_path: String = "res://assets/arena/anim/" + str(spec[0])
		if not ResourceLoader.exists(tex_path):
			continue
		var tex: Texture2D = load(tex_path) as Texture2D
		if tex == null:
			continue
		var frames: int = int(spec[1])
		var fps: float = float(spec[2])
		var phase_off: float = float(spec[3])
		var base_pos: Vector3 = spec[4] as Vector3
		var px_size: float = float(spec[5])
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.hframes = frames
		sp.vframes = 1
		sp.frame = int(phase_off) % frames
		sp.pixel_size = px_size
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.shaded = false
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.render_priority = -12
		var half_h: float = float(tex.get_height()) * 0.5 * px_size
		sp.position = Vector3(base_pos.x, base_pos.y + half_h, base_pos.z)
		parent.add_child(sp)
		_arena_anims.append({
			"sprite": sp,
			"frames": frames,
			"fps": fps,
			"acc": phase_off,
		})


func _build_perimeter_props(parent: Node3D, a: float, b: float) -> void:
	# 放置在橢圓圍牆外側角落，絕不佔用可移動沙地或 3/9/12 入口通道
	var prop_spots: Array = [
		["res://assets/arena/props/prop_war_drum.png", Vector3(-a * 0.84, 0.0, -b * 0.72), 0.0095],
		["res://assets/arena/props/prop_weapon_rack.png", Vector3(a * 0.84, 0.0, -b * 0.72), 0.0095],
		["res://assets/arena/props/prop_broken_chariot.png", Vector3(-a * 0.78, 0.0, b * 0.88), 0.0095],
		["res://assets/arena/props/prop_wooden_barricade.png", Vector3(a * 0.78, 0.0, b * 0.88), 0.0095],
	]
	for p in prop_spots:
		_add_upright_asset(parent, "PerimeterProp", str(p[0]), p[1] as Vector3, float(p[2]), -12)


func _add_upright_asset(parent: Node3D, node_name: String, tex_path: String, ground_pos: Vector3, px_size: float, priority: int) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return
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
