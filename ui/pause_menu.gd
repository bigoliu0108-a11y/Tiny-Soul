class_name PauseMenu
extends Control
## ESC 暫停選單與 QoL 設定骨架（process_mode = ALWAYS，MOUSE_FILTER_STOP 阻斷滑鼠穿透）
## - 支援：繼續戰鬥、一鍵重開競技場、主音量 / BGM / SFX 滑桿（寫入 user://settings.cfg）、視窗模式記憶、離開遊戲。
## - 不改動任何戰鬥邏輯與數值。

var _is_open: bool = false
var _syncing: bool = false

var _master_slider: HSlider = null
var _master_label: Label = null
var _bgm_slider: HSlider = null
var _bgm_label: Label = null
var _sfx_slider: HSlider = null
var _sfx_label: Label = null
var _window_opt: OptionButton = null
var _audio_status_label: Label = null


func _ready() -> void:
	name = "PauseMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_sync_from_settings()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_ESCAPE:
			toggle_pause()
			get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	if _is_open:
		close_menu()
	else:
		open_menu()


func open_menu() -> void:
	_is_open = true
	visible = true
	_sync_from_settings()
	get_tree().paused = true


func close_menu() -> void:
	_is_open = false
	visible = false
	get_tree().paused = false


func _on_restart_pressed() -> void:
	close_menu()
	ArenaManager.restart_current_arena()


func _on_quit_pressed() -> void:
	get_tree().paused = false
	get_tree().quit()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.06, 0.68)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.13, 0.96)
	sb.border_color = Color(0.92, 0.80, 0.36, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "遊戲暫停 [ESC]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = Color(1.0, 0.92, 0.55, 1.0)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	# --- 動作按鈕 ---
	var resume_btn := _make_action_btn("▶ 繼續戰鬥 [ESC]", Color(0.55, 1.0, 0.72, 1.0))
	resume_btn.pressed.connect(close_menu)
	vbox.add_child(resume_btn)

	var restart_btn := _make_action_btn("↻ 一鍵重開競技場", Color(0.65, 0.90, 1.0, 1.0))
	restart_btn.pressed.connect(_on_restart_pressed)
	vbox.add_child(restart_btn)

	vbox.add_child(HSeparator.new())

	# --- 音訊與顯示設定（寫入 user://settings.cfg） ---
	var sec_set := Label.new()
	sec_set.text = "【音訊與顯示設定（自動存檔至 settings.cfg）】"
	sec_set.add_theme_font_size_override("font_size", 11)
	sec_set.modulate = Color(0.85, 0.90, 1.0, 0.92)
	vbox.add_child(sec_set)

	var m_pack: Array = _make_volume_row("主音量", func(v: float) -> void:
		if not _syncing and get_tree().root.has_node("SettingsManager"):
			get_tree().root.get_node("SettingsManager").call("set_master_volume", v)
			_master_label.text = "%d%%" % int(round(v * 100.0))
	)
	vbox.add_child(m_pack[0] as Control)
	_master_slider = m_pack[1] as HSlider
	_master_label = m_pack[2] as Label

	var b_pack: Array = _make_volume_row("BGM 音量", func(v: float) -> void:
		if not _syncing and get_tree().root.has_node("SettingsManager"):
			get_tree().root.get_node("SettingsManager").call("set_bgm_volume", v)
			_bgm_label.text = "%d%%" % int(round(v * 100.0))
	)
	vbox.add_child(b_pack[0] as Control)
	_bgm_slider = b_pack[1] as HSlider
	_bgm_label = b_pack[2] as Label

	var s_pack: Array = _make_volume_row("SFX 音量", func(v: float) -> void:
		if not _syncing and get_tree().root.has_node("SettingsManager"):
			get_tree().root.get_node("SettingsManager").call("set_sfx_volume", v)
			_sfx_label.text = "%d%%" % int(round(v * 100.0))
	)
	vbox.add_child(s_pack[0] as Control)
	_sfx_slider = s_pack[1] as HSlider
	_sfx_label = s_pack[2] as Label

	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 8)
	win_row.mouse_filter = Control.MOUSE_FILTER_STOP
	vbox.add_child(win_row)

	var win_lbl := Label.new()
	win_lbl.text = "視窗模式"
	win_lbl.custom_minimum_size = Vector2(72.0, 0.0)
	win_lbl.add_theme_font_size_override("font_size", 12)
	win_row.add_child(win_lbl)

	_window_opt = OptionButton.new()
	_window_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window_opt.focus_mode = Control.FOCUS_NONE
	_window_opt.mouse_filter = Control.MOUSE_FILTER_STOP
	_window_opt.add_item("視窗 (Windowed)", 0)
	_window_opt.add_item("全螢幕 (Fullscreen)", 1)
	_window_opt.add_item("無邊框全螢幕 (Borderless)", 2)
	_window_opt.item_selected.connect(_on_window_mode_selected)
	win_row.add_child(_window_opt)

	_audio_status_label = Label.new()
	_audio_status_label.text = "BGM: arena | RTS 低通濾波: 關閉"
	_audio_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_audio_status_label.add_theme_font_size_override("font_size", 10)
	_audio_status_label.modulate = Color(0.72, 0.80, 0.90, 0.85)
	vbox.add_child(_audio_status_label)

	vbox.add_child(HSeparator.new())

	var quit_btn := _make_action_btn("✕ 離開遊戲", Color(1.0, 0.52, 0.52, 1.0))
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)


func _make_action_btn(txt: String, tint: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0.0, 34.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.modulate = tint
	btn.add_theme_font_size_override("font_size", 13)
	return btn


func _make_volume_row(label_text: String, on_change: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_STOP

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(72.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.value_changed.connect(on_change)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.text = "100%"
	val_lbl.custom_minimum_size = Vector2(42.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 11)
	row.add_child(val_lbl)

	return [row, slider, val_lbl]


func _on_window_mode_selected(index: int) -> void:
	if _syncing or not get_tree().root.has_node("SettingsManager"):
		return
	var modes: Array[String] = ["windowed", "fullscreen", "borderless"]
	var m: String = modes[clampi(index, 0, modes.size() - 1)]
	get_tree().root.get_node("SettingsManager").call("set_window_mode", m)


func _sync_from_settings() -> void:
	_syncing = true
	var sm: Node = get_tree().root.get_node_or_null("SettingsManager")
	if sm != null:
		var mv: float = float(sm.get("master_volume"))
		var bv: float = float(sm.get("bgm_volume"))
		var sv: float = float(sm.get("sfx_volume"))
		var wm: String = str(sm.get("window_mode"))
		if _master_slider != null:
			_master_slider.value = mv
			_master_label.text = "%d%%" % int(round(mv * 100.0))
		if _bgm_slider != null:
			_bgm_slider.value = bv
			_bgm_label.text = "%d%%" % int(round(bv * 100.0))
		if _sfx_slider != null:
			_sfx_slider.value = sv
			_sfx_label.text = "%d%%" % int(round(sv * 100.0))
		if _window_opt != null:
			var idx: int = 1 if wm == "fullscreen" else (2 if wm == "borderless" else 0)
			_window_opt.selected = idx
	var am: Node = get_tree().root.get_node_or_null("AudioManager")
	if am != null and _audio_status_label != null:
		var bgm_s: String = str(am.get("current_bgm_state"))
		var rts_f: bool = am.get("is_rts_filter_active") == true
		_audio_status_label.text = "BGM 狀態: %s | RTS 低通濾波: %s" % [bgm_s, "開啟 (780Hz)" if rts_f else "關閉"]
	_syncing = false
