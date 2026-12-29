class_name FloatingTextLayer
extends Control
## 傷害與反制跳字圖層（對齊企劃書 8.2 節跳字配色規則）
## - 一般直擊：白；高倍率爆擊（矛尖／貼胸／引爆）：金黃放大；內圈／遠距衰減：灰小字
## - DoT：橘紅小字；治療：綠字；反制：FORESIGHT / PERFECT GUARD / PARRY 金色橫幅

var _entries: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameEvents.damage_number_requested.connect(_on_damage_number)
	GameEvents.counter_triggered.connect(_on_counter_triggered)


func _on_damage_number(amount: float, world_pos: Vector3, style: String) -> void:
	if style == "dodge":
		_spawn_entry("DODGE", world_pos + Vector3(randf_range(-0.25, 0.25), 0.15, randf_range(-0.15, 0.15)), Color(0.76, 0.97, 1.0, 1.0), 15, 0.80)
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

	_spawn_entry(txt, world_pos + Vector3(randf_range(-0.35, 0.35), 0.1, randf_range(-0.2, 0.2)), col, size, 0.85)


func _on_counter_triggered(counter_type: String, world_pos: Vector3) -> void:
	var col: Color = Color(1.0, 0.90, 0.25, 1.0)
	if counter_type == "PARRY":
		col = Color(0.45, 0.92, 1.0, 1.0)
	elif counter_type == "GUARD BREAK":
		col = Color(1.0, 0.35, 0.35, 1.0)
	_spawn_entry(counter_type, world_pos, col, 24, 1.05)


func _spawn_entry(txt: String, world_pos: Vector3, col: Color, font_size: int, lifetime: float) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	add_child(lbl)
	_entries.append({
		"label": lbl,
		"world_pos": world_pos,
		"elapsed": 0.0,
		"lifetime": lifetime,
	})


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	for i in range(_entries.size() - 1, -1, -1):
		var e: Dictionary = _entries[i]
		e["elapsed"] = float(e["elapsed"]) + delta
		var t: float = float(e["elapsed"]) / float(e["lifetime"])
		var lbl: Label = e["label"] as Label
		if t >= 1.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_entries.remove_at(i)
			continue

		var wp: Vector3 = (e["world_pos"] as Vector3) + Vector3(0.0, t * 1.15, 0.0)
		if cam != null and not cam.is_position_behind(wp):
			lbl.visible = true
			var sp: Vector2 = cam.unproject_position(wp)
			lbl.position = sp - lbl.size * 0.5
			lbl.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.55) / 0.45), 0.0, 1.0)
		else:
			lbl.visible = false
