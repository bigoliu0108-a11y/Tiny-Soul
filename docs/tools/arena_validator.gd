extends SceneTree
## arena_validator.gd — Tiny Soul 競技場美術／物理規範檢查（參考實作）
##
## 這支腳本沒有掛進任何場景或 autoload，不會影響遊戲。
## 用法（在專案根目錄）：
##   godot --headless --path . --script res://docs/tools/arena_validator.gd
## 它會載入 res://scenes/arena.tscn，等場景建好後掃描，印出 WARN / ERROR。
## 有任何 ERROR 時結束碼為 1。
## 規格來源：res://docs/env_spec.json
##
## 也可以改成節點：把 _check_all() 的邏輯放進一個 Node 的腳本，
## 在 debug 版遊戲啟動時 add_child 後呼叫（見 docs/ANTIGRAVITY_RULES.md）。

const SPEC_PATH := "res://docs/env_spec.json"
const ARENA_PATH := "res://scenes/arena.tscn"
const WAIT_FRAMES := 8

var spec: Dictionary = {}
var errors: int = 0
var warns: int = 0
var solid_props: Array = []


func _initialize() -> void:
	spec = _load_spec()
	if spec.is_empty():
		printerr("[arena_validator] 無法讀取 ", SPEC_PATH)
		quit(2)
		return
	var packed: PackedScene = load(ARENA_PATH) as PackedScene
	if packed == null:
		printerr("[arena_validator] 無法載入 ", ARENA_PATH)
		quit(2)
		return
	var arena: Node = packed.instantiate()
	root.add_child(arena)
	for i in range(WAIT_FRAMES):
		await process_frame
	_check_all(arena)
	print("[arena_validator] ERROR=%d WARN=%d" % [errors, warns])
	quit(1 if errors > 0 else 0)


func _load_spec() -> Dictionary:
	if not FileAccess.file_exists(SPEC_PATH):
		return {}
	var txt: String = FileAccess.get_file_as_string(SPEC_PATH)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed as Dictionary


func _err(msg: String) -> void:
	errors += 1
	printerr("[ERROR] " + msg)


func _warn(msg: String) -> void:
	warns += 1
	print("[WARN] " + msg)


func _f(path: Array, fallback: float) -> float:
	var cur: Variant = spec
	for k in path:
		if typeof(cur) != TYPE_DICTIONARY or not (cur as Dictionary).has(k):
			return fallback
		cur = (cur as Dictionary)[k]
	if typeof(cur) == TYPE_FLOAT or typeof(cur) == TYPE_INT:
		return float(cur)
	return fallback


func _all_nodes(n: Node, out: Array) -> void:
	out.append(n)
	for c in n.get_children():
		_all_nodes(c, out)


func _tex(s: SpriteBase3D) -> Texture2D:
	if s is Sprite3D:
		return (s as Sprite3D).texture
	if s is AnimatedSprite3D:
		var a: AnimatedSprite3D = s as AnimatedSprite3D
		if a.sprite_frames != null and a.sprite_frames.has_animation(a.animation):
			if a.sprite_frames.get_frame_count(a.animation) > 0:
				return a.sprite_frames.get_frame_texture(a.animation, a.frame)
	return null


func _tex_path(s: SpriteBase3D) -> String:
	var t: Texture2D = _tex(s)
	if t == null:
		return ""
	return t.resource_path


func _label(s: Node) -> String:
	var nm: String = String(s.name)
	if nm.begins_with("@") and s is SpriteBase3D:
		var tp: String = _tex_path(s as SpriteBase3D)
		if tp != "":
			nm += "(" + tp.get_file() + ")"
	return nm


func _r_norm(p: Vector3) -> float:
	var a: float = _f(["arena", "ellipse_a_m"], 19.0)
	var b: float = _f(["arena", "ellipse_b_m"], 11.0)
	return sqrt(pow(p.x / a, 2.0) + pow(p.z / b, 2.0))


func _is_prop(s: SpriteBase3D) -> bool:
	var p: String = _tex_path(s)
	if s.name.begins_with("WallTorch"):
		return false
	return p.contains("/env/props/")


func _has_body_near(s: Node3D, bodies: Array) -> Node:
	for b in bodies:
		var body: StaticBody3D = b as StaticBody3D
		var d: Vector2 = Vector2(body.global_position.x - s.global_position.x, body.global_position.z - s.global_position.z)
		if d.length() <= 0.6 and not body.name.begins_with("OvalBoundary"):
			for c in body.get_children():
				if c is CollisionShape3D:
					return body
	return null


func _check_all(arena: Node) -> void:
	var nodes: Array = []
	_all_nodes(arena, nodes)
	var sprites: Array = []
	var bodies: Array = []
	var lights: Array = []
	var chars: Array = []
	var layers: Array = []
	for n in nodes:
		if n is SpriteBase3D:
			sprites.append(n)
		if n is StaticBody3D:
			bodies.append(n)
		if n is OmniLight3D:
			lights.append(n)
		if n is CharacterBody3D:
			chars.append(n)
		if n is CanvasLayer:
			layers.append(n)

	var wall_h: float = _f(["arena", "wall_back_height_m"], 2.8)
	var combat_r: float = 0.70
	var spacing: float = _f(["zones", "min_prop_spacing_m"], 2.5)
	var gate_clear: float = _f(["zones", "gate_clearance_m"], 4.0)
	var prop_px: float = _f(["world_scale", "classes", "prop_m", "pixel_size"], 0.0105)
	var px_tol: float = _f(["world_scale", "tolerance_pixel_size"], 0.0005)
	var a: float = _f(["arena", "ellipse_a_m"], 19.0)
	var b: float = _f(["arena", "ellipse_b_m"], 11.0)
	var gates: Array = [Vector3(0, 0, -(b + 0.75)), Vector3(-(a + 0.75), 0, 0), Vector3(a + 0.75, 0, 0)]

	# 舊草地地板
	for n in nodes:
		if n.name == "GroundVisual" and n is Node3D and (n as Node3D).visible:
			_err("舊草地地板 GroundVisual 仍然可見，應隱藏並顯示沙地")

	var props: Array = []
	for s0 in sprites:
		var s: SpriteBase3D = s0 as SpriteBase3D
		if not s.is_visible_in_tree():
			continue
		var tp: String = _tex_path(s)
		var gp: Vector3 = s.global_position
		if _tex(s) == null:
			continue

		if s.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR or s.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
			_warn("%s 貼圖過濾不是 Nearest" % _label(s))

		if _is_prop(s):
			props.append(s)
			if absf(s.pixel_size - prop_px) > px_tol:
				_err("%s pixel_size=%.4f，道具應為 %.4f" % [_label(s), s.pixel_size, prop_px])
			var rr: float = _r_norm(gp)
			if rr < combat_r:
				_err("%s 位於戰鬥區 r=%.2f (< %.2f)" % [_label(s), rr, combat_r])
			var body: Node = _has_body_near(s, bodies)
			if body == null:
				_err("%s 是實體道具但附近沒有 StaticBody3D + CollisionShape3D" % _label(s))
			else:
				var sb: StaticBody3D = body as StaticBody3D
				if (sb.collision_layer & 1) == 0:
					_err("%s 的碰撞體 %s 不在 Environment 層 (layer=%d)" % [_label(s), sb.name, sb.collision_layer])
				_check_shape(s, sb)
			# 接地：以貼圖 pivot 推算底邊。沒有 manifest 時，用「節點中心減半高」近似並只警告。
			var bottom: float = gp.y - float(_tex(s).get_height()) * 0.5 * s.pixel_size
			if tp.ends_with("_shadow.png"):
				# *_shadow 貼圖底邊在接地線下方；底邊對地代表 pivot 浮空。
				if absf(bottom) < 0.05:
					_warn("%s 以貼圖底邊對地，pivot 接地線可能浮空；請用 pivot 錨點" % _label(s))
			elif absf(bottom) > 0.05 and absf(gp.y) > 0.05:
				_warn("%s 底邊 y=%.2f，可能浮空或陷入地面" % [_label(s), bottom])
			if s.render_priority != 0:
				_warn("%s render_priority=%d，道具應為 0" % [_label(s), s.render_priority])
			if s.alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED:
				_warn("%s alpha_cut 為 DISABLED，實體道具應為 DISCARD" % _label(s))
			for g in gates:
				var gd: float = Vector2(gp.x - (g as Vector3).x, gp.z - (g as Vector3).z).length()
				if gd < gate_clear:
					_warn("%s 距城門 %.2fm (< %.1fm)" % [_label(s), gd, gate_clear])

		# 門與牆掛物頂端
		if tp.contains("/env/gate/") or tp.contains("banner_wall"):
			var top: float = gp.y + float(_tex(s).get_height()) * 0.5 * s.pixel_size
			var limit: float = wall_h
			if tp.contains("gate_boss"):
				limit = wall_h * 0.90
			elif tp.contains("gate_army"):
				limit = wall_h * 0.95
			if top > limit + 0.05:
				_err("%s 頂端 y=%.2f 超過上限 %.2f（牆高 %.2f）" % [_label(s), top, limit, wall_h])

		if tp.contains("royal_box"):
			var rtop: float = gp.y + float(_tex(s).get_height()) * 0.5 * s.pixel_size
			var cap: float = wall_h + 0.24 + _f(["world_scale", "classes", "royal_box_bg", "max_height_above_stands_m"], 2.2)
			if rtop > cap:
				_err("%s 頂端 y=%.2f 超過看台上限 %.2f" % [_label(s), rtop, cap])

		if tp.contains("crowd_row") or tp.contains("anim_crowd"):
			if gp.z < -(b + 1.6):
				_err("%s 在後牆外側 z=%.2f，觀眾應站在牆頂看台" % [_label(s), gp.z])

		if tp.contains("torch_glow_halo"):
			var dia: float = float(_tex(s).get_width()) * s.pixel_size
			var maxd: float = _f(["world_scale", "classes", "vfx_torch_halo", "max_diameter_m"], 1.6)
			if dia > maxd + 0.05:
				_err("%s 光暈直徑 %.2fm > %.2fm" % [_label(s), dia, maxd])
		if tp.contains("wall_light_splash"):
			var w: float = float(_tex(s).get_width()) * s.pixel_size
			var maxw: float = _f(["world_scale", "classes", "vfx_wall_splash", "max_width_m"], 4.0)
			if w > maxw + 0.05:
				_err("%s 光斑寬 %.2fm > %.2fm" % [_label(s), w, maxw])

		if tp.contains("/env/decals/"):
			if _r_norm(gp) < combat_r and s.modulate.a > 0.45 + 0.001:
				_warn("%s 在戰鬥區且 alpha=%.2f > 0.45" % [_label(s), s.modulate.a])
			if s.render_priority != -20:
				_warn("%s render_priority=%d，貼花應為 -20" % [_label(s), s.render_priority])

	# 道具間距
	for i in range(props.size()):
		for j in range(i + 1, props.size()):
			var p1: Vector3 = (props[i] as Node3D).global_position
			var p2: Vector3 = (props[j] as Node3D).global_position
			var d: float = Vector2(p1.x - p2.x, p1.z - p2.z).length()
			if d < spacing - 0.01:
				_warn("%s 與 %s 間距 %.2fm < %.2fm" % [_label(props[i] as Node), _label(props[j] as Node), d, spacing])

	# 接觸陰影：*_shadow 已烘焙；其他落地道具附近需有 shadow
	for p0 in props:
		var p: SpriteBase3D = p0 as SpriteBase3D
		if _tex_path(p).ends_with("_shadow.png"):
			continue
		var found: bool = false
		for s1 in sprites:
			var sp: SpriteBase3D = s1 as SpriteBase3D
			if _tex_path(sp).contains("/shadows/contact_shadow"):
				var dd: float = Vector2(sp.global_position.x - p.global_position.x, sp.global_position.z - p.global_position.z).length()
				if dd < 0.5:
					found = true
		if not found:
			_warn("%s 沒有接觸陰影" % _label(p))

	# 光源
	for l0 in lights:
		var l: OmniLight3D = l0 as OmniLight3D
		if l.light_energy > _f(["lighting", "torch_omni_energy_max"], 1.6) + 0.001:
			_err("%s energy=%.2f 超過上限" % [l.name, l.light_energy])
		if l.omni_range > _f(["lighting", "torch_omni_range_max"], 5.5) + 0.001:
			_err("%s range=%.2f 超過上限" % [l.name, l.omni_range])

	# 角色
	for c0 in chars:
		var c: CharacterBody3D = c0 as CharacterBody3D
		if c.motion_mode != CharacterBody3D.MOTION_MODE_FLOATING:
			_warn("%s CharacterBody3D motion_mode 不是 FLOATING" % c.name)

	# 前景 CanvasLayer
	var fg_layer: int = int(_f(["sorting", "foreground_canvas_layer"], 0.0))
	for l1 in layers:
		var cl: CanvasLayer = l1 as CanvasLayer
		if cl.name.to_lower().contains("foreground") or cl.name.to_lower().contains("parallax"):
			if cl.layer > fg_layer:
				_err("%s CanvasLayer layer=%d，前景必須 <= %d（低於 UI）" % [cl.name, cl.layer, fg_layer])

	# 沙地是否存在
	var sand_found: bool = false
	for n in nodes:
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			var mat: Material = mi.material_override
			if mat is BaseMaterial3D:
				var bm: BaseMaterial3D = mat as BaseMaterial3D
				if bm.albedo_texture != null and bm.albedo_texture.resource_path.contains("sand_macro"):
					sand_found = true
					if bm.cull_mode != BaseMaterial3D.CULL_DISABLED:
						_warn("%s 沙地材質未關閉背面剔除；若頂點順序不是順時針正面，從上方會看不到" % mi.name)
	if not sand_found:
		_warn("找不到使用 sand_macro 的地面")


func _check_shape(s: SpriteBase3D, body: StaticBody3D) -> void:
	for c in body.get_children():
		if c is CollisionShape3D:
			var cs: CollisionShape3D = c as CollisionShape3D
			if cs.shape is CylinderShape3D:
				var cyl: CylinderShape3D = cs.shape as CylinderShape3D
				var tol: float = _f(["physics", "shapes", "tolerance"], 0.20)
				if cyl.radius < 0.25 or cyl.radius > 1.10 * (1.0 + tol):
					_warn("%s 碰撞半徑 %.2f 超出 S/M/L 範圍" % [_label(s), cyl.radius])
			elif not (cs.shape is BoxShape3D):
				_warn("%s 碰撞形狀不是 Cylinder 或 Box" % _label(s))
