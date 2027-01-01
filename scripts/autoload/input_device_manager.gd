extends Node
## 全域輸入裝置偵測、Xbox ↔ Switch 手把設定檔與動態鍵帽管理（Autoload: InputDeviceManager）
## - 依最後一次有效輸入自動無縫切換鍵鼠（KBM）↔ 手把（Gamepad）
## - 支援 gamepad_profile = AUTO / XBOX / SWITCH（AUTO 依 Input.get_joy_name 偵測）
## - 支援 confirm_position = AUTO / SOUTH / EAST 獨立設定（預設跟隨 profile，可手動覆蓋）
## - 所有選單／快捷按鍵皆透過 InputMap 管理，時間紀錄統一採用 Time.get_ticks_msec()

const STICK_DEADZONE: float = 0.20
const MOUSE_MOVE_THRESHOLD: float = 4.0

const PROFILE_AUTO: String = "AUTO"
const PROFILE_XBOX: String = "XBOX"
const PROFILE_SWITCH: String = "SWITCH"

const CONFIRM_AUTO: String = "AUTO"
const CONFIRM_SOUTH: String = "SOUTH" # 下方按鍵（Xbox A / Switch B）
const CONFIRM_EAST: String = "EAST"   # 右側按鍵（Switch A / Xbox B）

signal profile_changed(resolved_profile: String, resolved_confirm_pos: String)

var is_gamepad: bool = false
var device_type: String = "kbm" # "kbm" / "xbox" / "playstation" / "switch"
var active_joy_device: int = 0
var last_input_msec: int = 0

var gamepad_profile: String = PROFILE_AUTO
var confirm_position: String = CONFIRM_AUTO
var _auto_detected_profile: String = PROFILE_XBOX
var _simulated_joy_name: String = "" # 僅供自動化測試覆蓋 joy_name


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	last_input_msec = Time.get_ticks_msec()
	_ensure_ui_pad_input_actions()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	# 啟動時載入 user://formation_presets.json 中的手把設定
	var saved: Dictionary = FormationPresetStore.load_all()
	var s: Dictionary = saved.get("settings", {}) as Dictionary
	gamepad_profile = str(s.get("gamepad_profile", PROFILE_AUTO))
	confirm_position = str(s.get("confirm_position", CONFIRM_AUTO))
	_refresh_auto_detected_profile()
	_apply_confirm_cancel_bindings()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		active_joy_device = device
		_refresh_auto_detected_profile()
		_apply_confirm_cancel_bindings()
		profile_changed.emit(get_resolved_profile(), get_resolved_confirm_position())
	elif is_gamepad and Input.get_connected_joypads().is_empty():
		_set_device(false, "kbm")


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			last_input_msec = Time.get_ticks_msec()
			active_joy_device = jb.device
			_refresh_auto_detected_profile()
			_apply_confirm_cancel_bindings()
			_set_device(true, _detect_gamepad_family(jb.device))
	elif event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event as InputEventJoypadMotion
		if absf(jm.axis_value) >= STICK_DEADZONE:
			last_input_msec = Time.get_ticks_msec()
			active_joy_device = jm.device
			_refresh_auto_detected_profile()
			_set_device(true, _detect_gamepad_family(jm.device))
	elif event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo:
			last_input_msec = Time.get_ticks_msec()
			_set_device(false, "kbm")
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			last_input_msec = Time.get_ticks_msec()
			_set_device(false, "kbm")
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.relative.length() >= MOUSE_MOVE_THRESHOLD:
			last_input_msec = Time.get_ticks_msec()
			_set_device(false, "kbm")


## 依手把名稱字串偵測 XBOX / SWITCH（AUTO 模式使用）
static func detect_profile_from_joy_name(raw_name: String) -> String:
	var jname: String = raw_name.to_lower()
	if jname.contains("nintendo") or jname.contains("switch") or jname.contains("pro controller") or jname.contains("joy-con") or jname.contains("joycon"):
		return PROFILE_SWITCH
	return PROFILE_XBOX


func get_active_joy_name() -> String:
	if not _simulated_joy_name.is_empty():
		return _simulated_joy_name
	return Input.get_joy_name(active_joy_device)


func set_simulated_joy_name(jname: String) -> void:
	_simulated_joy_name = jname
	_refresh_auto_detected_profile()
	_apply_confirm_cancel_bindings()
	profile_changed.emit(get_resolved_profile(), get_resolved_confirm_position())


func _refresh_auto_detected_profile() -> void:
	_auto_detected_profile = detect_profile_from_joy_name(get_active_joy_name())


func _detect_gamepad_family(device_id: int) -> String:
	var resolved: String = get_resolved_profile()
	if gamepad_profile == PROFILE_SWITCH:
		return "switch"
	if gamepad_profile == PROFILE_XBOX:
		return "xbox"
	var jname: String = (_simulated_joy_name if not _simulated_joy_name.is_empty() else Input.get_joy_name(device_id)).to_lower()
	if jname.contains("playstation") or jname.contains("dualsense") or jname.contains("dualshock") or jname.contains("ps4") or jname.contains("ps5"):
		return "playstation"
	if resolved == PROFILE_SWITCH:
		return "switch"
	return "xbox"


func get_resolved_profile() -> String:
	if gamepad_profile == PROFILE_XBOX or gamepad_profile == PROFILE_SWITCH:
		return gamepad_profile
	return _auto_detected_profile


func get_resolved_confirm_position() -> String:
	if confirm_position == CONFIRM_SOUTH or confirm_position == CONFIRM_EAST:
		return confirm_position
	return CONFIRM_EAST if get_resolved_profile() == PROFILE_SWITCH else CONFIRM_SOUTH


func set_gamepad_profile(profile: String, persist: bool = false) -> void:
	var p: String = profile.strip_edges().to_upper()
	if p not in [PROFILE_AUTO, PROFILE_XBOX, PROFILE_SWITCH]:
		p = PROFILE_AUTO
	gamepad_profile = p
	_refresh_auto_detected_profile()
	_apply_confirm_cancel_bindings()
	if is_gamepad:
		_set_device(true, _detect_gamepad_family(active_joy_device))
	if persist:
		FormationPresetStore.save_settings(gamepad_profile, confirm_position)
	profile_changed.emit(get_resolved_profile(), get_resolved_confirm_position())


func set_confirm_position(pos: String, persist: bool = false) -> void:
	var c: String = pos.strip_edges().to_upper()
	if c not in [CONFIRM_AUTO, CONFIRM_SOUTH, CONFIRM_EAST]:
		c = CONFIRM_AUTO
	confirm_position = c
	_apply_confirm_cancel_bindings()
	if persist:
		FormationPresetStore.save_settings(gamepad_profile, confirm_position)
	profile_changed.emit(get_resolved_profile(), get_resolved_confirm_position())


func _ensure_ui_pad_input_actions() -> void:
	_ensure_action("menu_toggle", [
		_make_key(KEY_ESCAPE),
		_make_joy_btn(JOY_BUTTON_START),
	])
	_ensure_action("menu_up", [
		_make_key(KEY_UP),
		_make_key(KEY_W),
		_make_joy_btn(JOY_BUTTON_DPAD_UP),
	])
	_ensure_action("menu_down", [
		_make_key(KEY_DOWN),
		_make_key(KEY_S),
		_make_joy_btn(JOY_BUTTON_DPAD_DOWN),
	])
	_ensure_action("menu_left", [
		_make_key(KEY_LEFT),
		_make_key(KEY_A),
		_make_joy_btn(JOY_BUTTON_DPAD_LEFT),
	])
	_ensure_action("menu_right", [
		_make_key(KEY_RIGHT),
		_make_key(KEY_D),
		_make_joy_btn(JOY_BUTTON_DPAD_RIGHT),
	])
	_ensure_action("menu_tab_prev", [
		_make_key(KEY_Q),
		_make_key(KEY_BRACKETLEFT),
		_make_joy_btn(JOY_BUTTON_LEFT_SHOULDER),
	])
	_ensure_action("menu_tab_next", [
		_make_key(KEY_E),
		_make_key(KEY_BRACKETRIGHT),
		_make_joy_btn(JOY_BUTTON_RIGHT_SHOULDER),
	])
	_ensure_action("quick_start", [
		_make_key(KEY_F5),
		_make_joy_btn(JOY_BUTTON_DPAD_UP),
	])
	_ensure_action("quick_clear", [
		_make_key(KEY_F6),
		_make_joy_btn(JOY_BUTTON_DPAD_DOWN),
	])
	if not InputMap.has_action("menu_confirm"):
		InputMap.add_action("menu_confirm")
	if not InputMap.has_action("menu_cancel"):
		InputMap.add_action("menu_cancel")
	_apply_confirm_cancel_bindings()


func _apply_confirm_cancel_bindings() -> void:
	if not InputMap.has_action("menu_confirm"):
		InputMap.add_action("menu_confirm")
	if not InputMap.has_action("menu_cancel"):
		InputMap.add_action("menu_cancel")

	InputMap.action_erase_events("menu_confirm")
	InputMap.action_erase_events("menu_cancel")

	var confirm_pos: String = get_resolved_confirm_position()
	var confirm_btn: JoyButton = JOY_BUTTON_B if confirm_pos == CONFIRM_EAST else JOY_BUTTON_A
	var cancel_btn: JoyButton = JOY_BUTTON_A if confirm_pos == CONFIRM_EAST else JOY_BUTTON_B

	InputMap.action_add_event("menu_confirm", _make_key(KEY_ENTER))
	InputMap.action_add_event("menu_confirm", _make_key(KEY_KP_ENTER))
	InputMap.action_add_event("menu_confirm", _make_key(KEY_SPACE))
	InputMap.action_add_event("menu_confirm", _make_joy_btn(confirm_btn))

	InputMap.action_add_event("menu_cancel", _make_key(KEY_BACKSPACE))
	InputMap.action_add_event("menu_cancel", _make_joy_btn(cancel_btn))


static func _ensure_action(action_name: String, events: Array[InputEvent]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	if InputMap.action_get_events(action_name).is_empty():
		for ev in events:
			InputMap.action_add_event(action_name, ev)


static func _make_key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	return ev


static func _make_joy_btn(btn: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	return ev


func _set_device(use_gamepad: bool, dtype: String) -> void:
	if is_gamepad == use_gamepad and device_type == dtype:
		return
	is_gamepad = use_gamepad
	device_type = dtype
	GameEvents.input_device_changed.emit(is_gamepad, device_type)


## 供自動化測試或除錯強制切換裝置類型
func force_set_device(use_gamepad: bool, dtype: String = "xbox") -> void:
	_set_device(use_gamepad, dtype if use_gamepad else "kbm")


func get_menu_confirm_label() -> String:
	if not is_gamepad:
		return "Enter"
	var prof: String = get_resolved_profile()
	var pos: String = get_resolved_confirm_position()
	if prof == PROFILE_SWITCH:
		return "A (右)" if pos == CONFIRM_EAST else "B (下)"
	return "B (右)" if pos == CONFIRM_EAST else "A (下)"


func get_menu_cancel_label() -> String:
	if not is_gamepad:
		return "Backspace"
	var prof: String = get_resolved_profile()
	var pos: String = get_resolved_confirm_position()
	if prof == PROFILE_SWITCH:
		return "B (下)" if pos == CONFIRM_EAST else "A (右)"
	return "A (下)" if pos == CONFIRM_EAST else "B (右)"


func get_menu_toggle_label() -> String:
	if not is_gamepad:
		return "ESC"
	return "+" if get_resolved_profile() == PROFILE_SWITCH else "Menu"


## 依目前輸入裝置回傳動作對應鍵帽文字（對齊企劃書 3.2 節 Xbox v1.1 定案）
func get_action_hint(action_name: String) -> String:
	if not is_gamepad:
		match action_name:
			"skill_1", "magic_1": return "Q"
			"skill_2", "magic_2": return "E"
			"skill_3", "magic_3": return "R"
			"switch_wheel": return "F"
			"support_action": return "C"
			"toggle_rts": return "Shift"
			"dodge": return "Space"
			"attack_light": return "左鍵"
			"attack_heavy": return "右鍵"
			"rts_confirm": return "左鍵"
			"rts_cancel": return "右鍵"
			"lock_target": return "鎖定"
			"pause", "menu_toggle": return "ESC"
			"menu_confirm": return "Enter"
			"menu_cancel": return "Backspace"
			"quick_start": return "F5"
			"quick_clear": return "F6"
			_: return action_name

	var eff_family: String = "switch" if get_resolved_profile() == PROFILE_SWITCH else device_type
	match eff_family:
		"playstation":
			match action_name:
				"skill_1", "magic_1": return "△"
				"skill_2", "magic_2": return "✕"
				"skill_3", "magic_3": return "○"
				"switch_wheel": return "R1"
				"support_action": return "L1"
				"toggle_rts": return "Share"
				"dodge": return "L2"
				"attack_light": return "□"
				"attack_heavy": return "R2"
				"rts_confirm": return "□"
				"rts_cancel": return "R2"
				"lock_target": return "R3"
				"pause", "menu_toggle": return "Options"
				"menu_confirm": return get_menu_confirm_label()
				"menu_cancel": return get_menu_cancel_label()
				"quick_start": return "D-Pad ↑"
				"quick_clear": return "D-Pad ↓ 長按"
		"switch":
			match action_name:
				"skill_1", "magic_1": return "X"
				"skill_2", "magic_2": return "B"
				"skill_3", "magic_3": return "A"
				"switch_wheel": return "R"
				"support_action": return "L"
				"toggle_rts": return "-"
				"dodge": return "ZL"
				"attack_light": return "Y"
				"attack_heavy": return "ZR"
				"rts_confirm": return "Y"
				"rts_cancel": return "ZR"
				"lock_target": return "R3"
				"pause", "menu_toggle": return "+"
				"menu_confirm": return get_menu_confirm_label()
				"menu_cancel": return get_menu_cancel_label()
				"quick_start": return "D-Pad ↑"
				"quick_clear": return "D-Pad ↓ 長按"
		_:
			match action_name:
				"skill_1", "magic_1": return "Y"
				"skill_2", "magic_2": return "A"
				"skill_3", "magic_3": return "B"
				"switch_wheel": return "RB"
				"support_action": return "LB"
				"toggle_rts": return "View"
				"dodge": return "LT"
				"attack_light": return "X"
				"attack_heavy": return "RT"
				"rts_confirm": return "X"
				"rts_cancel": return "RT"
				"lock_target": return "R3"
				"pause", "menu_toggle": return "Menu"
				"menu_confirm": return get_menu_confirm_label()
				"menu_cancel": return get_menu_cancel_label()
				"quick_start": return "D-Pad ↑"
				"quick_clear": return "D-Pad ↓ 長按"
	return action_name
