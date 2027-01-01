extends Node
## 全域輸入裝置偵測與動態鍵帽管理（Autoload: InputDeviceManager）
## - 依最後一次有效輸入自動無縫切換鍵鼠（KBM）↔ 手把（Gamepad）
## - 嚴格忽略搖桿微小飄移（deadzone = 0.20）
## - 提供 UI 鍵帽動態查詢（支援 Xbox / PlayStation / Switch / KBM）

const STICK_DEADZONE: float = 0.20
const MOUSE_MOVE_THRESHOLD: float = 4.0

var is_gamepad: bool = false
var device_type: String = "kbm" # "kbm" / "xbox" / "playstation" / "switch"
var active_joy_device: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		active_joy_device = device
	elif is_gamepad and Input.get_connected_joypads().is_empty():
		_set_device(false, "kbm")


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			active_joy_device = jb.device
			_set_device(true, _detect_gamepad_family(jb.device))
	elif event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event as InputEventJoypadMotion
		if absf(jm.axis_value) >= STICK_DEADZONE:
			active_joy_device = jm.device
			_set_device(true, _detect_gamepad_family(jm.device))
	elif event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo:
			_set_device(false, "kbm")
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			_set_device(false, "kbm")
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.relative.length() >= MOUSE_MOVE_THRESHOLD:
			_set_device(false, "kbm")


func _detect_gamepad_family(device_id: int) -> String:
	var jname: String = Input.get_joy_name(device_id).to_lower()
	if jname.contains("playstation") or jname.contains("dualsense") or jname.contains("dualshock") or jname.contains("ps4") or jname.contains("ps5"):
		return "playstation"
	if jname.contains("nintendo") or jname.contains("switch") or jname.contains("pro controller"):
		return "switch"
	return "xbox"


func _set_device(use_gamepad: bool, dtype: String) -> void:
	if is_gamepad == use_gamepad and device_type == dtype:
		return
	is_gamepad = use_gamepad
	device_type = dtype
	GameEvents.input_device_changed.emit(is_gamepad, device_type)


## 供自動化測試或除錯強制切換裝置類型
func force_set_device(use_gamepad: bool, dtype: String = "xbox") -> void:
	_set_device(use_gamepad, dtype if use_gamepad else "kbm")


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
			"pause": return "ESC"
			_: return action_name

	match device_type:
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
				"pause": return "Options"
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
				"pause": return "+"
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
				"pause": return "Menu"
	return action_name
