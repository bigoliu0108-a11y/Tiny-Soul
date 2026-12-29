class_name GroundFacingIndicator
extends Node3D
## 純 3D 輕量地面面向指示器（Ground Facing Indicator / Directional Front Arc）
## - 圓心嚴格對齊單位碰撞圈中心 (0, y, 0)，半徑貼合 1.05x～1.15x 碰撞半徑。
## - 參考首領風格統一為加粗弧線＋尖端造型，加附微弱深色底襯描邊拉高亮草地對比度。
## - 依陣營套用 4 種專屬色彩與渲染優先權（玩家永遠置頂不被混戰壓蓋）：
##   · PLAYER：亮金橘 (#FF9800 / #FFA726) 雙層外弧＋金色底暈（y=0.042, priority 20..24 置頂）
##   · BOSS：耀眼亮紫 (#BA68C8 ↔ #9C27B0) 最粗雙層弧＋呼吸脈動發光（y=0.035, priority 10..14）
##   · ALLY：青藍 / 天藍 (#29B6F6 / #03A9F4) 加粗單弧＋清晰尖端（y=0.031, priority 5..7）
##   · ENEMY：戰鬥紅 (#EF5350 / #E53935) 加粗單弧＋清晰尖端（y=0.028, priority 1..3）

enum FactionStyle {
	PLAYER,
	ALLY,
	ENEMY,
	BOSS,
}

const ARC_SEGMENTS: int = 24
const BASE_RING_SEGMENTS: int = 32

var faction_style: FactionStyle = FactionStyle.ALLY
var base_radius: float = 0.39

var _target_yaw: float = 0.0
var _initialized_yaw: bool = false
var _pulse_time: float = 0.0
var _opacity_mult: float = 1.0

var _main_arc_mesh: MeshInstance3D = null
var _main_arc_mat: StandardMaterial3D = null
var _outer_arc_mesh: MeshInstance3D = null
var _outer_arc_mat: StandardMaterial3D = null
var _glow_arc_mesh: MeshInstance3D = null
var _glow_arc_mat: StandardMaterial3D = null
var _backing_arc_mesh: MeshInstance3D = null
var _backing_arc_mat: StandardMaterial3D = null
var _base_ring_mesh: MeshInstance3D = null
var _base_ring_mat: StandardMaterial3D = null
var _base_ring_backing_mat: StandardMaterial3D = null

var _main_base_alpha: float = 0.94
var _outer_base_alpha: float = 0.88
var _glow_base_alpha: float = 0.34
var _backing_base_alpha: float = 0.62
var _ring_base_alpha: float = 0.44
var _ring_backing_alpha: float = 0.42


func configure(style: FactionStyle, collision_radius: float, initial_dir: Vector3 = Vector3.RIGHT) -> void:
	faction_style = style
	# 嚴格貼合 1.05x～1.15x 碰撞半徑，圓心對齊 (0, y, 0)
	var radius_scale: float = 1.14 if style == FactionStyle.PLAYER else (1.12 if style == FactionStyle.BOSS else 1.10)
	base_radius = maxf(0.32, collision_radius * radius_scale)
	var y_layer: float = 0.028
	match style:
		FactionStyle.PLAYER:
			y_layer = 0.042   # 玩家置頂（高於其他單位，仍低於 0.05 聖域 / 0.06 化身 / 0.09 節拍弧）
		FactionStyle.BOSS:
			y_layer = 0.035
		FactionStyle.ALLY:
			y_layer = 0.031
		FactionStyle.ENEMY:
			y_layer = 0.028
	position = Vector3(0.0, y_layer, 0.0)
	_rebuild_meshes()
	snap_facing_dir(initial_dir)


func snap_facing_dir(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() <= 0.0001:
		return
	_target_yaw = atan2(flat.x, flat.z)
	rotation.y = _target_yaw
	_initialized_yaw = true


func set_facing_dir(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() <= 0.0001:
		return
	_target_yaw = atan2(flat.x, flat.z)
	if not _initialized_yaw:
		rotation.y = _target_yaw
		_initialized_yaw = true


func set_opacity_multiplier(mult: float) -> void:
	var clamped: float = clampf(mult, 0.0, 1.0)
	if absf(clamped - _opacity_mult) < 0.01:
		return
	_opacity_mult = clamped
	_apply_alpha_scale(1.0)


func _process(delta: float) -> void:
	if not visible:
		return
	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.001), 0.0, 0.05)
	if _initialized_yaw:
		rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(18.0 * real_dt, 0.0, 1.0))

	if faction_style == FactionStyle.BOSS or faction_style == FactionStyle.PLAYER:
		_pulse_time += real_dt
		var pulse: float = 0.5 + 0.5 * sin(_pulse_time * (3.6 if faction_style == FactionStyle.BOSS else 4.4))
		if faction_style == FactionStyle.BOSS:
			var sc: float = 1.0 + 0.045 * pulse
			scale = Vector3(sc, 1.0, sc)
			if _main_arc_mat != null:
				_main_arc_mat.albedo_color = Color("#9C27B0").lerp(Color("#DE7CF5"), 0.38 + 0.62 * pulse)
			_apply_alpha_scale(0.88 + 0.16 * pulse)
		else:
			if _glow_arc_mat != null:
				_glow_arc_mat.albedo_color.a = _glow_base_alpha * (0.75 + 0.45 * pulse) * _opacity_mult
			if _outer_arc_mat != null:
				_outer_arc_mat.albedo_color.a = clampf(_outer_base_alpha * (0.88 + 0.15 * pulse) * _opacity_mult, 0.0, 1.0)


func _apply_alpha_scale(pulse_factor: float) -> void:
	if _main_arc_mat != null:
		_main_arc_mat.albedo_color.a = clampf(_main_base_alpha * pulse_factor * _opacity_mult, 0.0, 1.0)
	if _outer_arc_mat != null:
		_outer_arc_mat.albedo_color.a = clampf(_outer_base_alpha * pulse_factor * _opacity_mult, 0.0, 1.0)
	if _glow_arc_mat != null:
		_glow_arc_mat.albedo_color.a = clampf(_glow_base_alpha * pulse_factor * _opacity_mult, 0.0, 1.0)
	if _backing_arc_mat != null:
		_backing_arc_mat.albedo_color.a = clampf(_backing_base_alpha * _opacity_mult, 0.0, 1.0)
	if _base_ring_mat != null:
		_base_ring_mat.albedo_color.a = clampf(_ring_base_alpha * _opacity_mult, 0.0, 1.0)
	if _base_ring_backing_mat != null:
		_base_ring_backing_mat.albedo_color.a = clampf(_ring_backing_alpha * _opacity_mult, 0.0, 1.0)


func _rebuild_meshes() -> void:
	for child in get_children():
		child.queue_free()
	_main_arc_mesh = null
	_outer_arc_mesh = null
	_glow_arc_mesh = null
	_backing_arc_mesh = null
	_base_ring_mesh = null
	_main_arc_mat = null
	_outer_arc_mat = null
	_glow_arc_mat = null
	_backing_arc_mat = null
	_base_ring_mat = null
	_base_ring_backing_mat = null
	scale = Vector3.ONE

	var main_color: Color
	var outer_color: Color
	var glow_color: Color
	var arc_half_deg: float = 62.0
	var thickness: float = 0.115
	var tip_len: float = 0.21
	var tip_half_w: float = 0.15
	var has_outer_arc: bool = false
	var has_glow_arc: bool = false
	var base_prio: int = 1

	match faction_style:
		FactionStyle.PLAYER:
			main_color = Color("#FF9800")
			outer_color = Color("#FFA726")
			glow_color = Color("#FFB74D")
			arc_half_deg = 66.0
			thickness = 0.130
			tip_len = 0.24
			tip_half_w = 0.175
			_main_base_alpha = 0.96
			_outer_base_alpha = 0.90
			_glow_base_alpha = 0.34
			_backing_base_alpha = 0.66
			_ring_base_alpha = 0.50
			_ring_backing_alpha = 0.45
			has_outer_arc = true
			has_glow_arc = true
			base_prio = 20   # 玩家最高渲染層級，混戰絕不被我軍/敵軍壓住
		FactionStyle.ALLY:
			main_color = Color("#29B6F6")
			outer_color = Color("#03A9F4")
			glow_color = Color("#4FC3F7")
			arc_half_deg = 62.0
			thickness = 0.115
			tip_len = 0.20
			tip_half_w = 0.15
			_main_base_alpha = 0.92
			_backing_base_alpha = 0.60
			_ring_base_alpha = 0.42
			_ring_backing_alpha = 0.40
			base_prio = 5
		FactionStyle.ENEMY:
			main_color = Color("#EF5350")
			outer_color = Color("#E53935")
			glow_color = Color("#FF5252")
			arc_half_deg = 62.0
			thickness = 0.115
			tip_len = 0.20
			tip_half_w = 0.15
			_main_base_alpha = 0.92
			_backing_base_alpha = 0.60
			_ring_base_alpha = 0.42
			_ring_backing_alpha = 0.40
			base_prio = 1
		FactionStyle.BOSS:
			main_color = Color("#BA68C8")
			outer_color = Color("#9C27B0")
			glow_color = Color("#D54CE8")
			arc_half_deg = 66.0
			thickness = 0.175
			tip_len = 0.35
			tip_half_w = 0.25
			_main_base_alpha = 0.96
			_outer_base_alpha = 0.88
			_glow_base_alpha = 0.38
			_backing_base_alpha = 0.68
			_ring_base_alpha = 0.52
			_ring_backing_alpha = 0.46
			has_outer_arc = true
			has_glow_arc = true
			base_prio = 10

	var dark_outline_col := Color(0.04, 0.06, 0.08, _backing_base_alpha)

	# 1. 足底完整圓環＋深色底襯（牢牢釘住腳底圓心，在亮黃綠草地上不發飄）
	var ring_thick: float = thickness * 0.40
	_base_ring_backing_mat = _make_unshaded_mat(Color(0.04, 0.06, 0.08, _ring_backing_alpha), base_prio)
	_add_mesh_layer(
		"BaseRingBacking",
		_build_arc_ribbon_mesh(base_radius - ring_thick - 0.025, base_radius + 0.025, deg_to_rad(180.0), BASE_RING_SEGMENTS, false, 0.0, 0.0),
		_base_ring_backing_mat,
		-0.004
	)
	_base_ring_mat = _make_unshaded_mat(Color(main_color.r, main_color.g, main_color.b, _ring_base_alpha), base_prio + 1)
	_base_ring_mesh = _add_mesh_layer(
		"BaseRing",
		_build_arc_ribbon_mesh(base_radius - ring_thick, base_radius, deg_to_rad(180.0), BASE_RING_SEGMENTS, false, 0.0, 0.0),
		_base_ring_mat,
		-0.003
	)

	# 2. 主弧與正面箭頭之深色描邊底襯（顯著拉高亮草地對比度）
	var pad: float = 0.032 if faction_style != FactionStyle.BOSS else 0.044
	_backing_arc_mat = _make_unshaded_mat(dark_outline_col, base_prio + 1)
	_backing_arc_mesh = _add_mesh_layer(
		"BackingArc",
		_build_arc_ribbon_mesh(
			base_radius - thickness - pad,
			base_radius + pad,
			deg_to_rad(arc_half_deg + 2.5),
			ARC_SEGMENTS,
			true,
			tip_len + pad * 1.45,
			tip_half_w + pad * 1.25
		),
		_backing_arc_mat,
		-0.002
	)

	# 3. 柔光底暈（主角金暈 / 首領紫暈）
	if has_glow_arc:
		_glow_arc_mat = _make_unshaded_mat(Color(glow_color.r, glow_color.g, glow_color.b, _glow_base_alpha), base_prio + 2)
		_glow_arc_mesh = _add_mesh_layer(
			"GlowArc",
			_build_arc_ribbon_mesh(base_radius - thickness * 1.05, base_radius + thickness * 0.90, deg_to_rad(arc_half_deg + 6.0), ARC_SEGMENTS, true, tip_len * 1.15, tip_half_w * 1.25),
			_glow_arc_mat,
			-0.001
		)

	# 4. 加粗核心定向前方弧線 ＋ 清晰正面箭頭尖端（高透明度 0.92~0.96）
	_main_arc_mat = _make_unshaded_mat(Color(main_color.r, main_color.g, main_color.b, _main_base_alpha), base_prio + 3)
	_main_arc_mesh = _add_mesh_layer(
		"MainArc",
		_build_arc_ribbon_mesh(base_radius - thickness, base_radius, deg_to_rad(arc_half_deg), ARC_SEGMENTS, true, tip_len, tip_half_w),
		_main_arc_mat,
		0.0
	)

	# 5. 雙層外弧（玩家亮金橘雙弧 / 首領最粗亮紫雙弧，同樣帶微弱深底襯）
	if has_outer_arc:
		var out_inner: float = base_radius + (0.065 if faction_style == FactionStyle.PLAYER else 0.105)
		var out_thick: float = 0.060 if faction_style == FactionStyle.PLAYER else 0.088
		_add_mesh_layer(
			"OuterArcBacking",
			_build_arc_ribbon_mesh(out_inner - 0.022, out_inner + out_thick + 0.022, deg_to_rad(arc_half_deg - 6.0), ARC_SEGMENTS, false, 0.0, 0.0),
			_backing_arc_mat,
			0.001
		)
		_outer_arc_mat = _make_unshaded_mat(Color(outer_color.r, outer_color.g, outer_color.b, _outer_base_alpha), base_prio + 4)
		_outer_arc_mesh = _add_mesh_layer(
			"OuterArc",
			_build_arc_ribbon_mesh(out_inner, out_inner + out_thick, deg_to_rad(arc_half_deg - 8.0), ARC_SEGMENTS, false, 0.0, 0.0),
			_outer_arc_mat,
			0.002
		)


func _make_unshaded_mat(col: Color, render_prio: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	mat.render_priority = render_prio
	return mat


func _add_mesh_layer(node_name: String, mesh: ArrayMesh, mat: StandardMaterial3D, y_offset: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, y_offset, 0.0)
	add_child(mi)
	return mi


## 在 XZ 平面建立以 +Z 為正前方的平滑弧帶＋箭頭 ArrayMesh（純 3D 零 2D 殘留）
func _build_arc_ribbon_mesh(
	inner_r: float,
	outer_r: float,
	half_angle_rad: float,
	segments: int,
	add_chevron: bool,
	tip_len: float,
	tip_half_w: float
) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()

	var r_in: float = maxf(0.05, inner_r)
	var r_out: float = maxf(r_in + 0.015, outer_r)
	var segs: int = maxi(4, segments)

	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(-half_angle_rad, half_angle_rad, t)
		var sx: float = sin(ang)
		var cz: float = cos(ang)
		verts.append(Vector3(sx * r_in, 0.0, cz * r_in))
		normals.append(Vector3.UP)
		verts.append(Vector3(sx * r_out, 0.0, cz * r_out))
		normals.append(Vector3.UP)

	for i in range(segs):
		var b: int = i * 2
		indices.append(b)
		indices.append(b + 1)
		indices.append(b + 3)
		indices.append(b)
		indices.append(b + 3)
		indices.append(b + 2)

	# 正前方三角箭頭尖端（指向 +Z）
	if add_chevron and tip_len > 0.01 and tip_half_w > 0.01:
		var base_idx: int = verts.size()
		var base_z: float = r_out - 0.020
		verts.append(Vector3(-tip_half_w, 0.0, base_z))
		normals.append(Vector3.UP)
		verts.append(Vector3(tip_half_w, 0.0, base_z))
		normals.append(Vector3.UP)
		verts.append(Vector3(0.0, 0.0, r_out + tip_len))
		normals.append(Vector3.UP)
		indices.append(base_idx)
		indices.append(base_idx + 2)
		indices.append(base_idx + 1)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
