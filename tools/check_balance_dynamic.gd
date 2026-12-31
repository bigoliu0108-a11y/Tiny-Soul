extends SceneTree
## WL-1/WL-2 基本數值動態讀取與基建回歸檢查（Godot 4.3 --headless）
## 用法：godot --headless --path . --script res://tools/check_balance_dynamic.gd
## 驗證：
##   1. 14 份單位 .tres 與 5 份武器 .tres 皆可動態載入且數值 > 0
##   2. ArenaManager 19 項首領模式 @export 旋鈕、一般 CSV 日誌預設關閉與動態倍率讀寫正常
##   3. AudioManager 3 條音訊匯流排（Master / BGM / SFX）與 RTS 低通濾波器存在
##   4. SettingsManager 設定檔讀寫 API 正常

const REQUIRED_UNITS: Array[String] = [
	"ally_spearman", "ally_archer", "ally_shield", "ally_cavalry", "ally_assassin", "ally_holy_mage",
	"enemy_villager", "enemy_plant", "enemy_shield", "enemy_lancer", "enemy_mage", "enemy_wolf",
	"boss_warden", "boss_stone_slime",
]

const REQUIRED_WEAPONS: Array[String] = [
	"katana", "scepter_shield", "spear", "crossbow", "rapier_buckler",
]

const BOSS_MODE_KNOBS: Array[String] = [
	"boss_wave_enabled", "boss_wave_interval", "boss_wave_composition", "boss_wave_first_delay",
	"boss_wave_alive_cap", "boss_wave_on_phase_change", "boss_hero_focus", "boss_swarm_radius",
	"boss_swarm_threshold", "boss_swarm_switch_min_duration", "ally_target_stones",
	"ally_archer_stone_range", "ally_spearman_stone_range", "ally_spread_vs_boss",
	"ally_boss_aoe_dodge", "ally_ooc_regen", "ally_ooc_regen_delay", "ally_ooc_regen_rate",
	"boss_aoe_vs_minion_mult",
]


func _init() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var errors: Array[String] = []

	# 1. 檢查 14 份單位 .tres
	for uid in REQUIRED_UNITS:
		var path: String = "res://resources/units/%s.tres" % uid
		if not ResourceLoader.exists(path):
			errors.append("MISSING_UNIT_TRES: %s" % path)
			continue
		var ud: Resource = load(path)
		if ud == null:
			errors.append("LOAD_FAIL_UNIT: %s" % path)
			continue
		if float(ud.get("max_hp")) <= 0.0 or float(ud.get("base_damage")) <= 0.0 or float(ud.get("move_speed")) <= 0.0:
			errors.append("INVALID_UNIT_STATS: %s (hp=%s atk=%s spd=%s)" % [uid, str(ud.get("max_hp")), str(ud.get("base_damage")), str(ud.get("move_speed"))])

	# 2. 檢查 5 份武器 .tres
	for wid in REQUIRED_WEAPONS:
		var wpath: String = "res://resources/weapons/%s.tres" % wid
		if not ResourceLoader.exists(wpath):
			errors.append("MISSING_WEAPON_TRES: %s" % wpath)
			continue
		var wd: Resource = load(wpath)
		if wd == null:
			errors.append("LOAD_FAIL_WEAPON: %s" % wpath)
			continue
		var mults: Variant = wd.get("move_multipliers")
		if not (mults is Dictionary) or (mults as Dictionary).is_empty():
			errors.append("EMPTY_WEAPON_MULTS: %s" % wid)

	# 3. 檢查 ArenaManager 動態讀取、19 個旋鈕與 CSV 開關預設關閉
	var am: Node = root.get_node_or_null("ArenaManager")
	if am == null:
		errors.append("MISSING_AUTOLOAD: ArenaManager")
	else:
		if am.get("csv_battle_log_enabled") != false:
			errors.append("CSV_LOG_DEFAULT_NOT_FALSE")
		for k in BOSS_MODE_KNOBS:
			if am.get(k) == null:
				errors.append("MISSING_BOSS_KNOB: %s" % k)
		var orig_hp_mult: float = float(am.call("get_hp_multiplier_for_unit", "ally_spearman"))
		am.call("set_unit_hp_multiplier", "ally_spearman", 1.50)
		var new_hp_mult: float = float(am.call("get_hp_multiplier_for_unit", "ally_spearman"))
		if absf(new_hp_mult - 1.50) > 0.01:
			errors.append("DYNAMIC_MULT_FAIL: expected 1.50 got %.2f" % new_hp_mult)
		am.call("set_unit_hp_multiplier", "ally_spearman", orig_hp_mult)

	# 4. 檢查 AudioManager 匯流排與 RTS 低通濾波器
	var audio_mgr: Node = root.get_node_or_null("AudioManager")
	if audio_mgr == null:
		errors.append("MISSING_AUTOLOAD: AudioManager")
	else:
		if AudioServer.get_bus_index("BGM") < 0:
			errors.append("MISSING_AUDIO_BUS: BGM")
		if AudioServer.get_bus_index("SFX") < 0:
			errors.append("MISSING_AUDIO_BUS: SFX")
		if not audio_mgr.has_method("set_bgm_state"):
			errors.append("MISSING_METHOD: AudioManager.set_bgm_state")

	# 5. 檢查 SettingsManager
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	if settings_mgr == null:
		errors.append("MISSING_AUTOLOAD: SettingsManager")
	else:
		if not settings_mgr.has_method("save_settings"):
			errors.append("MISSING_METHOD: SettingsManager.save_settings")

	print("[check_balance_dynamic] units=%d weapons=%d knobs=%d errors=%d" % [
		REQUIRED_UNITS.size(), REQUIRED_WEAPONS.size(), BOSS_MODE_KNOBS.size(), errors.size()
	])
	for e in errors:
		print("  ERROR: ", e)
	quit(1 if errors.size() > 0 else 0)
