class_name FloatingTextLayer
extends Control
## 傷害與反制跳字圖層（支援 Easing 彈跳、同幀事件合併、垂直防重疊偏移與 5 武器完美機制專屬配色）
## - 同類橫幅（如多顆石頭同時觸發「爆石! 全場DoT」）在 0.22s 內自動合併為「爆石 DoT ×N」。
## - 鄰近同時生成的跳字自動套用垂直錯開偏移（Vertical Stack Offset），徹底消除文字重疊成團。

const COALESCE_WINDOW_SEC: float = 0.22
const STACK_PROXIMITY_X: float = 96.0
const STACK_PROXIMITY_Y: float = 34.0
const STACK_STEP_Y: float = 30.0
const MAX_LABEL_POOL: int = 96

var _entries: Array[Dictionary] = []
var _label_pool: Array[Label] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameEvents.damage_number_requested.connect(_on_damage_number)
	GameEvents.counter_triggered.connect(_on_counter_triggered)


func _on_damage_number(amount: float, world_pos: Vector3, style: String) -> void:
	if style == "dodge":
		_spawn_entry("DODGE", world_pos + Vector3(randf_range(-0.25, 0.25), 0.15, randf_range(-0.15, 0.15)), Color(0.76, 0.97, 1.0, 1.0), 15, 0.80, false, "")
		return

	var txt: String = "+%.0f" % amount if style == "heal" else "%.0f" % amount
	if amount < 10.0 and amount > 0.0:
		txt = "+%.1f" % amount if style == "heal" else "%.1f" % amount

	var col: Color = Color.WHITE
	var size: int = 18
	match style:
		"crit":
			col = Color(1.0, 0.86, 0.22, 1.0)
			size = 24
			txt += "!"
		"weak":
			col = Color(0.68, 0.70, 0.74, 1.0)
			size = 14
		"dot":
			col = Color(1.0, 0.48, 0.25, 1.0)
			size = 14
		"heal":
			col = Color(0.35, 1.0, 0.48, 1.0)
			size = 16
		"shield":
			col = Color(0.68, 0.94, 1.0, 1.0)
			size = 16
			txt = "盾 -%s" % txt

	_spawn_entry(txt, world_pos + Vector3(randf_range(-0.35, 0.35), 0.1, randf_range(-0.2, 0.2)), col, size, 0.85, style == "crit", "")


func _on_counter_triggered(counter_type: String, world_pos: Vector3) -> void:
	# 1. 同幀／短時間相同事件合併顯示（如多顆石頭同爆 -> 爆石 DoT ×4）
	var coalesce_key: String = ""
	var display_base: String = counter_type
	if counter_type.contains("爆石"):
		coalesce_key = "stone_dot_blast"
		display_base = "爆石 DoT"
	elif counter_type.begins_with("空投："):
		coalesce_key = "drop:" + counter_type

	if not coalesce_key.is_empty():
		for e in _entries:
			if str(e.get("coalesce_key", "")) == coalesce_key and float(e.get("elapsed", 99.0)) <= COALESCE_WINDOW_SEC:
				var cnt: int = int(e.get("coalesce_count", 1)) + 1
				e["coalesce_count"] = cnt
				e["elapsed"] = 0.0
				var lbl: Label = e["label"] as Label
				if is_instance_valid(lbl):
					lbl.text = "%s ×%d" % [display_base, cnt]
				return

	# 2. 五大武器完美機制與反制專屬配色（放大加粗描邊，強化 PARRY / FORESIGHT 辨識度）
	var col: Color = Color(1.0, 0.90, 0.25, 1.0)
	var font_sz: int = 24
	match counter_type:
		"PARRY!", "PERFECT GUARD", "PERFECT PARRY":
			col = Color(1.0, 0.92, 0.35, 1.0)  # 亮金高對比
			font_sz = 34
		"DEFLECT!", "PARRY":
			col = Color(0.42, 0.95, 1.0, 1.0)  # 冰青色
			font_sz = 34
		"看破!", "FORESIGHT":
			col = Color(1.0, 0.28, 0.68, 1.0)  # 紫紅色
			font_sz = 34
		"PERFECT RELOAD!":
			col = Color(1.0, 0.72, 0.18, 1.0)  # 亮橘金
			font_sz = 26
		"PERFECT BEAT!":
			col = Color(0.92, 0.36, 1.0, 1.0)  # 霓虹粉紫
			font_sz = 26
		"GUARD BREAK":
			col = Color(1.0, 0.35, 0.35, 1.0)
		_:
			if counter_type.contains("爆石"):
				col = Color(1.0, 0.45, 0.22, 1.0)
				font_sz = 22

	_spawn_entry(counter_type, world_pos, col, font_sz, 1.08, true, coalesce_key)


func _compute_stack_offset_y(world_pos: Vector3) -> float:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos):
		return 0.0
	var sp: Vector2 = cam.unproject_position(world_pos)
	var offset_y: float = 0.0
	for _pass in range(6):
		var collided: bool = false
		var test_y: float = sp.y - offset_y
		for e in _entries:
			var lbl: Label = e["label"] as Label
			if not is_instance_valid(lbl) or not lbl.visible:
				continue
			var other_pos: Vector2 = lbl.position + lbl.size * 0.5
			if absf(other_pos.x - sp.x) < STACK_PROXIMITY_X and absf(other_pos.y - test_y) < STACK_PROXIMITY_Y:
				offset_y += STACK_STEP_Y
				collided = true
				break
		if not collided:
			break
	return offset_y


func _acquire_label() -> Label:
	while not _label_pool.is_empty():
		var cached: Label = _label_pool.pop_back() as Label
		if is_instance_valid(cached):
			cached.visible = true
			cached.scale = Vector2.ONE
			cached.modulate = Color.WHITE
			return cached
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lbl)
	return lbl


func _release_label(lbl: Label) -> void:
	if not is_instance_valid(lbl):
		return
	if _label_pool.size() < MAX_LABEL_POOL:
		lbl.visible = false
		_label_pool.append(lbl)
	else:
		lbl.queue_free()


func _spawn_entry(
	txt: String,
	world_pos: Vector3,
	col: Color,
	font_size: int,
	lifetime: float,
	is_emphasis: bool = false,
	coalesce_key: String = ""
) -> void:
	var lbl: Label = _acquire_label()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	lbl.add_theme_constant_override("outline_size", 5 if is_emphasis else 4)
	var stack_y: float = _compute_stack_offset_y(world_pos)
	_entries.append({
		"label": lbl,
		"world_pos": world_pos,
		"elapsed": 0.0,
		"lifetime": lifetime,
		"peak_scale": 1.52 if is_emphasis else 1.28,
		"drift_x": randf_range(-0.18, 0.18),
		"stack_y": stack_y,
		"coalesce_key": coalesce_key,
		"coalesce_count": 1,
	})


func _process(delta: float) -> void:
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)
	var cam: Camera3D = get_viewport().get_camera_3d()
	for i in range(_entries.size() - 1, -1, -1):
		var e: Dictionary = _entries[i]
		e["elapsed"] = float(e["elapsed"]) + real_dt
		var t: float = float(e["elapsed"]) / float(e["lifetime"])
		var lbl: Label = e["label"] as Label
		if t >= 1.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				_release_label(lbl)
			_entries.remove_at(i)
			continue

		# 放大彈出 → 縮小回穩 → 緩動上飄 Easing 曲線
		var ease_out_y: float = 1.0 - pow(1.0 - t, 3.0)
		var peak_s: float = float(e.get("peak_scale", 1.28))
		var sc: float = 1.0
		if t < 0.14:
			var pop_t: float = t / 0.14
			sc = lerpf(0.45, peak_s, 1.0 - pow(1.0 - pop_t, 2.0))
		elif t < 0.34:
			var settle_t: float = (t - 0.14) / 0.20
			sc = lerpf(peak_s, 1.0, settle_t * settle_t * (3.0 - 2.0 * settle_t))
		else:
			var shrink_t: float = (t - 0.34) / 0.66
			sc = lerpf(1.0, 0.84, shrink_t)

		var wp: Vector3 = (e["world_pos"] as Vector3) + Vector3(float(e.get("drift_x", 0.0)) * ease_out_y, ease_out_y * 1.30, 0.0)
		if cam != null and not cam.is_position_behind(wp):
			lbl.visible = true
			var sp: Vector2 = cam.unproject_position(wp)
			lbl.pivot_offset = lbl.size * 0.5
			lbl.scale = Vector2(sc, sc)
			lbl.position = Vector2(sp.x, sp.y - float(e.get("stack_y", 0.0))) - lbl.size * 0.5
			lbl.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.55) / 0.45), 0.0, 1.0)
		else:
			lbl.visible = false
