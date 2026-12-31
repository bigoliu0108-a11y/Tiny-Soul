extends Node
## 《Tiny Soul》玩家設定檔管理 (Autoload: SettingsManager)
## 讀寫 user://settings.cfg（主音量 / BGM / SFX 滑桿與視窗模式記憶）。

signal settings_changed()

const CONFIG_PATH: String = "user://settings.cfg"

var master_volume: float = 1.0
var bgm_volume: float = 0.8
var sfx_volume: float = 1.0
var window_mode: String = "windowed" # "windowed" / "fullscreen" / "borderless"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	call_deferred("apply_all")


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(CONFIG_PATH)
	if err != OK:
		return
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
	bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)
	var wm: String = str(cfg.get_value("display", "window_mode", "windowed"))
	if wm in ["windowed", "fullscreen", "borderless"]:
		window_mode = wm


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.save(CONFIG_PATH)


func apply_all() -> void:
	_apply_audio()
	_apply_window_mode()


func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_audio()
	save_settings()
	settings_changed.emit()


func set_bgm_volume(val: float) -> void:
	bgm_volume = clampf(val, 0.0, 1.0)
	_apply_audio()
	save_settings()
	settings_changed.emit()


func set_sfx_volume(val: float) -> void:
	sfx_volume = clampf(val, 0.0, 1.0)
	_apply_audio()
	save_settings()
	settings_changed.emit()


func set_window_mode(mode: String) -> void:
	if not (mode in ["windowed", "fullscreen", "borderless"]):
		return
	window_mode = mode
	_apply_window_mode()
	save_settings()
	settings_changed.emit()


func _apply_audio() -> void:
	var am: Node = get_tree().root.get_node_or_null("AudioManager")
	if am == null:
		return
	am.call("set_master_volume", master_volume)
	am.call("set_bgm_volume", bgm_volume)
	am.call("set_sfx_volume", sfx_volume)


func _apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
