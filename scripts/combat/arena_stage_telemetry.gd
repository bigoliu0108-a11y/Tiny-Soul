class_name ArenaStageTelemetry
extends RefCounted
## 競技場 Demo 10 關測試闖關模式 CSV Telemetry v1.1
## - 輸出路徑：user://arena_logs/stage<關卡>_<weapon_id>_<YYYYMMDD_HHMMSS>.csv
## - 傷害口徑：排除 overkill，護盾吸收量計入傷害；dot 獨立計入 dot、other 涵蓋反制／環境／未分類。
## - hero_uptime_pct 沿用 BossModeTelemetry 算法（距最近敵人 <= 3m 或過去 1.5s 內曾造成傷害之時間比例）。

const HERO_SOURCES: Array[String] = ["basic", "right_click", "Q", "E", "R", "dot", "other"]
const SPECIAL_AND_BOSS_IDS: Array[String] = [
	"ally_shield", "ally_cavalry", "ally_assassin", "ally_holy_mage",
	"enemy_shield", "enemy_lancer", "enemy_mage", "enemy_wolf",
	"boss_warden", "boss_stone_slime"
]

var active: bool = false
var stage_num: int = 1
## FORM-LOG-01：陣列模式為 true，檔名改為 formation_<weapon>_<ts>.csv、meta,stage 寫 "formation"
var is_formation: bool = false
var weapon_id: String = "katana"
var game_version: String = "unknown"

## Config snapshot
var ally_lineup_str: String = ""
var ally_points: int = 0
var enemy_lineup_str: String = ""
var enemy_wave_interval: float = 0.0
var ally_wave_interval: float = 0.0
var ally_unit_cap: int = 0
var is_custom_lineup: bool = false
var ignore_hero_death: bool = false
var p2_reinforce_delay_sec: float = 0.0
var preset_name: String = ""
var mode_name: String = ""
var cheats_enabled: bool = false

## Result counters
var elapsed_sec: float = 0.0
var hero_damage_taken: float = 0.0
var hero_potions_used: int = 0
var hero_dead: bool = false
var hero_dead_sec: float = -1.0
var hero_dmg_dealt: float = 0.0
var ally_dmg_dealt: float = 0.0
var env_dmg_dealt: float = 0.0
var enemy_total_hp: float = 0.0
var total_ally_spawned: int = 0
var total_ally_died: int = 0
var wolf_pounce_casts: int = 0
var wolf_pounce_hits: int = 0
var bleed_dmg_total: float = 0.0
var wolf_lifesteal_heal: float = 0.0
var shield_m1_casts: int = 0
var shield_m2_casts: int = 0
var shield_m3_casts: int = 0
var shield_m2_parried: int = 0
var shield_raise_casts: int = 0
var shield_wave_hits: int = 0
var shield_wave_dmg_total: float = 0.0
var shield_guard_breaks: int = 0
var corrupt_shield_m1_casts: int = 0
var corrupt_shield_m2_casts: int = 0
var corrupt_shield_m3_casts: int = 0
var corrupt_shield_raise_casts: int = 0
var corrupt_shield_guard_breaks: int = 0
var corrupt_shield_slam_casts: int = 0
var corrupt_shield_slam_wave_hits: int = 0
var corrupt_shield_aura_dmg_total: float = 0.0
var mage_bolt_casts: int = 0
var mage_burst_casts: int = 0
var mage_blink_casts: int = 0
var mage_mire_casts: int = 0
var mage_dot_dmg_total: float = 0.0
var mage_dot_tank_dmg: float = 0.0
var mage_armor_break_applications: int = 0
var mage_armor_break_bonus_dmg: float = 0.0
var mage_mire_linger_unit_sec: float = 0.0
var cavalry_charge_casts: int = 0
var cavalry_charge_parried: int = 0
var cavalry_breakthrough_casts: int = 0
var cavalry_charge_dmg_total: float = 0.0
var cavalry_kb_units: int = 0
var cavalry_backline_hits: int = 0
var cavalry_interrupts: int = 0
var spitter_pierce_casts: int = 0
var spitter_pierce_parried: int = 0
var spitter_kb_units: int = 0
var spitter_interrupts: int = 0
var spitter_retreat_casts: int = 0
var spitter_isolations: int = 0
var spitter_pin_kills: int = 0
## PARRY-PROJ-01：黃色投射物被主角 PARRY 碎裂消失數量
var parry_projectile_shattered: int = 0
## MAGE-04：索命咒 death_curse 遙測 5 欄
var mage_curse_casts: int = 0
var mage_curse_interrupted: int = 0
var mage_curse_interrupted_by: Array[String] = []
var mage_curse_dmg_total: float = 0.0
var _mage_first_cursed_tank_id: int = -1
var _mage_first_cursed_start_sec: float = -1.0
var mage_tank_melt_sec: float = -1.0
## SP-REWORK-v3.4：新增 6 欄 CSV Telemetry
var root_applied_total: int = 0
var true_dmg_total: float = 0.0
var shield_throw_hits: int = 0
var shield_leap_hits: int = 0
var blade_bounce_casts: int = 0
var holy_beacon_absorb_total: float = 0.0

## hero_uptime_pct (matches BossModeTelemetry)
var _hero_uptime_sec: float = 0.0
var _hero_recent_dmg_timer: float = 0.0

## 5 Detail tables
# key: "ally|unit_id" or "enemy|unit_id"
var unit_stats: Dictionary = {}
# unit_instance_id -> {side, unit_id, spawn_sec, wave_key, is_special}
var _unit_meta: Dictionary = {}
# Array of {side, unit_id, spawn_sec, death_sec, alive_sec, killed_by}
var special_kills: Array[Dictionary] = []
# source -> {damage, hits}
var hero_dmg_by_source: Dictionary = {}
# source_unit -> {damage, hits}
var hero_dmg_taken_by_source: Dictionary = {}
# wave_key ("ally:1", "ally:P2", "enemy:1"...) -> {side, wave_num, spawn_sec, spawned, last_death_sec, alive_left}
var waves: Dictionary = {}
var _wave_order: Array[String] = []


func start_stage(cfg: Dictionary) -> void:
	active = true
	is_formation = str(cfg.get("stage", "")) == "formation"
	stage_num = 0 if is_formation else int(cfg.get("stage", 1))
	weapon_id = str(cfg.get("weapon", "katana"))
	game_version = _resolve_game_version()

	ally_lineup_str = str(cfg.get("ally_lineup", ""))
	ally_points = int(cfg.get("ally_points", 0))
	enemy_lineup_str = str(cfg.get("enemy_lineup", ""))
	enemy_wave_interval = float(cfg.get("enemy_wave_interval", 0.0))
	ally_wave_interval = float(cfg.get("ally_wave_interval", 0.0))
	ally_unit_cap = int(cfg.get("ally_unit_cap", 0))
	is_custom_lineup = bool(cfg.get("is_custom_lineup", false))
	ignore_hero_death = bool(cfg.get("ignore_hero_death", false))
	p2_reinforce_delay_sec = float(cfg.get("p2_reinforce_delay_sec", 0.0))
	preset_name = str(cfg.get("preset_name", "")).strip_edges()
	mode_name = str(cfg.get("mode", "")).strip_edges()
	cheats_enabled = bool(cfg.get("cheats", false))

	elapsed_sec = 0.0
	hero_damage_taken = 0.0
	hero_potions_used = 0
	hero_dead = false
	hero_dead_sec = -1.0
	hero_dmg_dealt = 0.0
	ally_dmg_dealt = 0.0
	env_dmg_dealt = 0.0
	enemy_total_hp = 0.0
	total_ally_spawned = 0
	total_ally_died = 0
	wolf_pounce_casts = 0
	wolf_pounce_hits = 0
	bleed_dmg_total = 0.0
	wolf_lifesteal_heal = 0.0
	shield_m1_casts = 0
	shield_m2_casts = 0
	shield_m3_casts = 0
	shield_m2_parried = 0
	shield_raise_casts = 0
	shield_wave_hits = 0
	shield_wave_dmg_total = 0.0
	shield_guard_breaks = 0
	corrupt_shield_m1_casts = 0
	corrupt_shield_m2_casts = 0
	corrupt_shield_m3_casts = 0
	corrupt_shield_raise_casts = 0
	corrupt_shield_guard_breaks = 0
	corrupt_shield_slam_casts = 0
	corrupt_shield_slam_wave_hits = 0
	corrupt_shield_aura_dmg_total = 0.0
	mage_bolt_casts = 0
	mage_burst_casts = 0
	mage_blink_casts = 0
	mage_mire_casts = 0
	mage_dot_dmg_total = 0.0
	mage_dot_tank_dmg = 0.0
	mage_armor_break_applications = 0
	mage_armor_break_bonus_dmg = 0.0
	mage_mire_linger_unit_sec = 0.0
	cavalry_charge_casts = 0
	cavalry_charge_parried = 0
	cavalry_breakthrough_casts = 0
	cavalry_charge_dmg_total = 0.0
	cavalry_kb_units = 0
	cavalry_backline_hits = 0
	cavalry_interrupts = 0
	spitter_pierce_casts = 0
	spitter_pierce_parried = 0
	spitter_kb_units = 0
	spitter_interrupts = 0
	spitter_retreat_casts = 0
	spitter_isolations = 0
	spitter_pin_kills = 0
	parry_projectile_shattered = 0
	mage_curse_casts = 0
	mage_curse_interrupted = 0
	mage_curse_interrupted_by.clear()
	mage_curse_dmg_total = 0.0
	_mage_first_cursed_tank_id = -1
	_mage_first_cursed_start_sec = -1.0
	mage_tank_melt_sec = -1.0
	root_applied_total = 0
	true_dmg_total = 0.0
	shield_throw_hits = 0
	shield_leap_hits = 0
	blade_bounce_casts = 0
	holy_beacon_absorb_total = 0.0
	_hero_uptime_sec = 0.0
	_hero_recent_dmg_timer = 0.0

	unit_stats.clear()
	_unit_meta.clear()
	special_kills.clear()
	hero_dmg_by_source.clear()
	for src in HERO_SOURCES:
		hero_dmg_by_source[src] = {"damage": 0.0, "hits": 0}
	hero_dmg_taken_by_source.clear()
	waves.clear()
	_wave_order.clear()


func record_wolf_pounce_cast() -> void:
	if not active:
		return
	wolf_pounce_casts += 1


func record_wolf_pounce_hit() -> void:
	if not active:
		return
	wolf_pounce_hits += 1


func record_bleed_damage(effective_dmg: float) -> void:
	if not active or effective_dmg <= 0.0:
		return
	bleed_dmg_total += effective_dmg


func record_wolf_lifesteal_heal(actual_heal: float) -> void:
	if not active or actual_heal <= 0.0:
		return
	wolf_lifesteal_heal += actual_heal


func record_shield_m1_cast() -> void:
	if not active:
		return
	shield_m1_casts += 1


func record_shield_m2_cast() -> void:
	if not active:
		return
	shield_m2_casts += 1


func record_shield_m3_cast() -> void:
	if not active:
		return
	shield_m3_casts += 1


func record_shield_m2_parried() -> void:
	if not active:
		return
	shield_m2_parried += 1


func record_shield_raise_cast() -> void:
	if not active:
		return
	shield_raise_casts += 1


func record_shield_wave_hit(actual_dmg: float) -> void:
	if not active:
		return
	shield_wave_hits += 1
	shield_wave_dmg_total += maxf(0.0, actual_dmg)


func record_shield_guard_break() -> void:
	if not active:
		return
	shield_guard_breaks += 1


func record_corrupt_shield_m1_cast() -> void:
	if not active:
		return
	corrupt_shield_m1_casts += 1


func record_corrupt_shield_m2_cast() -> void:
	if not active:
		return
	corrupt_shield_m2_casts += 1


func record_corrupt_shield_m3_cast() -> void:
	if not active:
		return
	corrupt_shield_m3_casts += 1


func record_corrupt_shield_raise_cast() -> void:
	if not active:
		return
	corrupt_shield_raise_casts += 1


func record_corrupt_shield_guard_break() -> void:
	if not active:
		return
	corrupt_shield_guard_breaks += 1


func record_corrupt_shield_slam_cast() -> void:
	if not active:
		return
	corrupt_shield_slam_casts += 1


func record_corrupt_shield_slam_wave_hit() -> void:
	if not active:
		return
	corrupt_shield_slam_wave_hits += 1


func record_mage_bolt_cast() -> void:
	if active:
		mage_bolt_casts += 1


func record_mage_burst_cast() -> void:
	if active:
		mage_burst_casts += 1


func record_mage_blink_cast() -> void:
	if active:
		mage_blink_casts += 1


func record_mage_mire_cast() -> void:
	if active:
		mage_mire_casts += 1


func record_mage_dot_damage(amount: float, target_is_tank: bool = false) -> void:
	if active and amount > 0.0:
		mage_dot_dmg_total += amount
		if target_is_tank:
			mage_dot_tank_dmg += amount


func record_mage_armor_break_application() -> void:
	if active:
		mage_armor_break_applications += 1


func record_mage_armor_break_bonus_damage(amount: float) -> void:
	if active and amount > 0.0:
		mage_armor_break_bonus_dmg += amount


func record_mage_mire_linger_unit_sec(sec: float) -> void:
	if active and sec > 0.0:
		mage_mire_linger_unit_sec += sec


func record_cavalry_charge_cast() -> void:
	if active:
		cavalry_charge_casts += 1


func record_cavalry_charge_parried() -> void:
	if active:
		cavalry_charge_parried += 1


func record_cavalry_breakthrough_cast() -> void:
	if active:
		cavalry_breakthrough_casts += 1


func record_cavalry_charge_damage(amount: float) -> void:
	if active and amount > 0.0:
		cavalry_charge_dmg_total += amount


func record_cavalry_kb_unit() -> void:
	if active:
		cavalry_kb_units += 1


func record_cavalry_backline_hit() -> void:
	if active:
		cavalry_backline_hits += 1


func record_cavalry_interrupt() -> void:
	if active:
		cavalry_interrupts += 1


func record_spitter_pierce_cast() -> void:
	if active:
		spitter_pierce_casts += 1


func record_spitter_pierce_parried() -> void:
	if active:
		spitter_pierce_parried += 1


func record_spitter_kb_unit() -> void:
	if active:
		spitter_kb_units += 1


func record_spitter_interrupt() -> void:
	if active:
		spitter_interrupts += 1


func record_spitter_retreat_cast() -> void:
	if active:
		spitter_retreat_casts += 1


func record_spitter_isolation() -> void:
	if active:
		spitter_isolations += 1


func record_spitter_pin_kill() -> void:
	if active:
		spitter_pin_kills += 1


func record_parry_projectile_shattered() -> void:
	if active:
		parry_projectile_shattered += 1


func record_root_applied() -> void:
	if active:
		root_applied_total += 1


func record_true_damage(amount: float) -> void:
	if active and amount > 0.0:
		true_dmg_total += amount


func record_shield_throw_hit() -> void:
	if active:
		shield_throw_hits += 1


func record_shield_leap_hit() -> void:
	if active:
		shield_leap_hits += 1


func record_blade_bounce_cast() -> void:
	if active:
		blade_bounce_casts += 1


func record_holy_beacon_absorb(amount: float) -> void:
	if active and amount > 0.0:
		holy_beacon_absorb_total += amount


func record_mage_curse_cast(target_node: Node) -> void:
	if not active:
		return
	mage_curse_casts += 1
	if _mage_first_cursed_tank_id < 0 and target_node != null and is_instance_valid(target_node):
		_mage_first_cursed_tank_id = target_node.get_instance_id()
		_mage_first_cursed_start_sec = elapsed_sec


func record_mage_curse_interrupted(by_source: String) -> void:
	if not active:
		return
	mage_curse_interrupted += 1
	var src: String = by_source if not by_source.is_empty() else "unknown"
	mage_curse_interrupted_by.append(src)


func record_mage_curse_damage(amount: float) -> void:
	if not active or amount <= 0.0:
		return
	mage_curse_dmg_total += amount


func notify_mage_curse_tank_died(unit_node: Node) -> void:
	if not active or _mage_first_cursed_tank_id < 0 or mage_tank_melt_sec >= 0.0:
		return
	if unit_node != null and unit_node.get_instance_id() == _mage_first_cursed_tank_id:
		mage_tank_melt_sec = maxf(0.0, elapsed_sec - _mage_first_cursed_start_sec)


## MAGE-02：敵方單位對主角造成之 DoT 同步計入該單位 [unit_stats].dmg_dealt（不動 hero_dmg_dealt / ally_dmg_dealt，不影響 hero_dmg_share_pct 分母）
func record_unit_dmg_dealt_only(attacker_side: String, attacker_unit_id: String, amount: float) -> void:
	if not active or amount <= 0.0 or attacker_side.is_empty() or attacker_unit_id.is_empty():
		return
	var arow: Dictionary = _ensure_unit_stat("%s|%s" % [attacker_side, attacker_unit_id], attacker_side, attacker_unit_id)
	arow["dmg_dealt"] = float(arow["dmg_dealt"]) + amount


func record_corrupt_shield_aura_damage(actual_dmg: float) -> void:
	if not active or actual_dmg <= 0.0:
		return
	corrupt_shield_aura_dmg_total += actual_dmg


func tick(delta: float, hero_within_3m: bool) -> void:
	if not active:
		return
	elapsed_sec += delta
	if _hero_recent_dmg_timer > 0.0:
		_hero_recent_dmg_timer = maxf(0.0, _hero_recent_dmg_timer - delta)
	if not hero_dead and (hero_within_3m or _hero_recent_dmg_timer > 0.0):
		_hero_uptime_sec += delta


func record_wave_spawned(side: String, wave_label: String, count: int) -> void:
	if not active or count <= 0:
		return
	var wkey: String = "%s:%s" % [side, wave_label]
	waves[wkey] = {
		"side": side,
		"wave_num": wave_label,
		"spawn_sec": elapsed_sec,
		"spawned": count,
		"last_death_sec": -1.0,
		"alive_left": count,
	}
	if not _wave_order.has(wkey):
		_wave_order.append(wkey)


func record_unit_spawned(unit_node: Node, side: String, unit_id: String, max_hp: float, wave_label: String = "1") -> void:
	if not active or unit_node == null:
		return
	var key: String = "%s|%s" % [side, unit_id]
	var row: Dictionary = _ensure_unit_stat(key, side, unit_id)
	row["spawned"] = int(row["spawned"]) + 1
	if side == "ally":
		total_ally_spawned += 1
	else:
		enemy_total_hp += maxf(0.0, max_hp)
	var is_spec: bool = unit_id in SPECIAL_AND_BOSS_IDS
	_unit_meta[unit_node.get_instance_id()] = {
		"side": side,
		"unit_id": unit_id,
		"spawn_sec": elapsed_sec,
		"wave_key": "%s:%s" % [side, wave_label],
		"is_special": is_spec,
	}


func record_unit_damage(
	victim_side: String,
	victim_unit_id: String,
	effective_dmg: float,
	from_hero: bool,
	hero_source: String,
	attacker_side: String,
	attacker_unit_id: String
) -> void:
	if not active or effective_dmg <= 0.0:
		return
	var vrow: Dictionary = _ensure_unit_stat("%s|%s" % [victim_side, victim_unit_id], victim_side, victim_unit_id)
	vrow["dmg_taken"] = float(vrow["dmg_taken"]) + effective_dmg

	if victim_side == "enemy":
		if from_hero:
			hero_dmg_dealt += effective_dmg
			_hero_recent_dmg_timer = 1.5
			var s_key: String = _normalize_hero_source(hero_source)
			var sr: Dictionary = hero_dmg_by_source[s_key] as Dictionary
			sr["damage"] = float(sr["damage"]) + effective_dmg
			sr["hits"] = int(sr["hits"]) + 1
		elif not attacker_unit_id.is_empty():
			ally_dmg_dealt += effective_dmg
			var arow: Dictionary = _ensure_unit_stat("%s|%s" % [attacker_side, attacker_unit_id], attacker_side, attacker_unit_id)
			arow["dmg_dealt"] = float(arow["dmg_dealt"]) + effective_dmg
		else:
			# 友軍陣亡後殘留投射物／爆石／環境傷獨立計入 env_dmg_dealt，確保總帳對齊 enemy_total_hp
			env_dmg_dealt += effective_dmg
	elif not attacker_unit_id.is_empty():
		var arow2: Dictionary = _ensure_unit_stat("%s|%s" % [attacker_side, attacker_unit_id], attacker_side, attacker_unit_id)
		arow2["dmg_dealt"] = float(arow2["dmg_dealt"]) + effective_dmg


func record_hero_damage_taken(source_unit: String, effective_dmg: float) -> void:
	if not active or effective_dmg <= 0.0:
		return
	hero_damage_taken += effective_dmg
	var key: String = source_unit if not source_unit.is_empty() else "other"
	if not hero_dmg_taken_by_source.has(key):
		hero_dmg_taken_by_source[key] = {"damage": 0.0, "hits": 0}
	var r: Dictionary = hero_dmg_taken_by_source[key] as Dictionary
	r["damage"] = float(r["damage"]) + effective_dmg
	r["hits"] = int(r["hits"]) + 1


func record_hero_potion_used() -> void:
	if not active:
		return
	hero_potions_used += 1


func record_hero_died() -> void:
	if not active or hero_dead:
		return
	hero_dead = true
	hero_dead_sec = elapsed_sec


func record_unit_died(unit_node: Node, side: String, unit_id: String, killer_id: String, killer_side: String) -> void:
	if not active:
		return
	var row: Dictionary = _ensure_unit_stat("%s|%s" % [side, unit_id], side, unit_id)
	row["died"] = int(row["died"]) + 1
	if float(row["first_death_sec"]) < 0.0:
		row["first_death_sec"] = elapsed_sec
	if side == "ally":
		total_ally_died += 1

	# Credit kill to killer unit_stats if killer is an AI unit
	if not killer_id.is_empty() and killer_id not in ["hero", "dot", "env", "other"] and not killer_side.is_empty():
		var krow: Dictionary = _ensure_unit_stat("%s|%s" % [killer_side, killer_id], killer_side, killer_id)
		krow["kills"] = int(krow["kills"]) + 1

	var iid: int = unit_node.get_instance_id() if unit_node != null else -1
	var meta: Dictionary = _unit_meta.get(iid, {}) as Dictionary
	var spawn_sec: float = float(meta.get("spawn_sec", 0.0))
	var wkey: String = str(meta.get("wave_key", ""))
	if waves.has(wkey):
		var w: Dictionary = waves[wkey] as Dictionary
		w["last_death_sec"] = elapsed_sec
		w["alive_left"] = maxi(0, int(w["alive_left"]) - 1)
	if bool(meta.get("is_special", unit_id in SPECIAL_AND_BOSS_IDS)):
		special_kills.append({
			"side": side,
			"unit_id": unit_id,
			"spawn_sec": spawn_sec,
			"death_sec": elapsed_sec,
			"alive_sec": maxf(0.0, elapsed_sec - spawn_sec),
			"killed_by": killer_id if not killer_id.is_empty() else "other",
		})


func finalize_and_write(outcome: String, ally_alive_end: int, enemy_alive_end: int) -> String:
	if not active:
		return ""
	active = false

	var dir_path: String = "user://arena_logs"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d%02d%02d_%02d%02d%02d" % [
		int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0))
	]
	var safe_w: String = weapon_id.replace(" ", "_").replace("/", "_")
	var file_path: String = dir_path.path_join("stage%d_%s_%s.csv" % [stage_num, safe_w, stamp])
	if is_formation:
		file_path = dir_path.path_join("formation_%s_%s.csv" % [safe_w, stamp])
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return ""

	var total_player_side_dmg: float = hero_dmg_dealt + ally_dmg_dealt
	var hero_share_str: String = "N/A" if total_player_side_dmg <= 0.001 else ("%.1f" % (hero_dmg_dealt / total_player_side_dmg * 100.0))
	var uptime_pct: float = (_hero_uptime_sec / maxf(0.001, elapsed_sec)) * 100.0
	var ally_loss_str: String = "N/A" if total_ally_spawned <= 0 else ("%.1f" % (float(total_ally_died) / float(total_ally_spawned) * 100.0))
	var hero_dead_sec_str: String = "N/A" if not hero_dead else ("%.2f" % hero_dead_sec)

	f.store_line("section,key,value")
	f.store_line("meta,stage,%s" % ("formation" if is_formation else str(stage_num)))
	f.store_line("meta,weapon,%s" % safe_w)
	f.store_line("meta,game_version,%s" % game_version)

	f.store_line("config,ally_lineup,%s" % ally_lineup_str)
	f.store_line("config,ally_points,%d" % ally_points)
	f.store_line("config,enemy_lineup,%s" % enemy_lineup_str)
	f.store_line("config,enemy_wave_interval,%.1f" % enemy_wave_interval)
	f.store_line("config,ally_wave_interval,%.1f" % ally_wave_interval)
	f.store_line("config,ally_unit_cap,%d" % ally_unit_cap)
	f.store_line("config,is_custom_lineup,%s" % ("true" if is_custom_lineup else "false"))
	f.store_line("config,ignore_hero_death,%s" % ("true" if ignore_hero_death else "false"))
	f.store_line("config,p2_reinforce_delay_sec,%.2f" % p2_reinforce_delay_sec)
	if not preset_name.is_empty():
		f.store_line("config,preset_name,%s" % preset_name)
	if not mode_name.is_empty():
		f.store_line("config,mode,%s" % mode_name)
	if cheats_enabled:
		f.store_line("config,cheats,1")

	f.store_line("result,outcome,%s" % outcome)
	f.store_line("result,total_duration_sec,%.2f" % elapsed_sec)
	f.store_line("result,hero_damage_taken,%.1f" % hero_damage_taken)
	f.store_line("result,hero_potions_used,%d" % hero_potions_used)
	f.store_line("result,hero_dead,%s" % ("true" if hero_dead else "false"))
	f.store_line("result,hero_dead_sec,%s" % hero_dead_sec_str)
	f.store_line("result,hero_dmg_dealt,%.1f" % hero_dmg_dealt)
	f.store_line("result,ally_dmg_dealt,%.1f" % ally_dmg_dealt)
	f.store_line("result,env_dmg_dealt,%.1f" % env_dmg_dealt)
	f.store_line("result,enemy_total_hp,%.1f" % enemy_total_hp)
	f.store_line("result,hero_dmg_share_pct,%s" % hero_share_str)
	f.store_line("result,hero_uptime_pct,%.1f" % clampf(uptime_pct, 0.0, 100.0))
	f.store_line("result,ally_alive_end,%d" % ally_alive_end)
	f.store_line("result,ally_loss_pct,%s" % ally_loss_str)
	f.store_line("result,enemy_alive_end,%d" % enemy_alive_end)
	f.store_line("result,wolf_pounce_casts,%d" % wolf_pounce_casts)
	f.store_line("result,wolf_pounce_hits,%d" % wolf_pounce_hits)
	f.store_line("result,bleed_dmg_total,%.1f" % bleed_dmg_total)
	f.store_line("result,wolf_lifesteal_heal,%.1f" % wolf_lifesteal_heal)
	f.store_line("result,shield_m1_casts,%d" % shield_m1_casts)
	f.store_line("result,shield_m2_casts,%d" % shield_m2_casts)
	f.store_line("result,shield_m3_casts,%d" % shield_m3_casts)
	f.store_line("result,shield_m2_parried,%d" % shield_m2_parried)
	f.store_line("result,shield_raise_casts,%d" % shield_raise_casts)
	f.store_line("result,shield_wave_hits,%d" % shield_wave_hits)
	f.store_line("result,shield_wave_dmg_total,%.1f" % shield_wave_dmg_total)
	f.store_line("result,shield_guard_breaks,%d" % shield_guard_breaks)
	f.store_line("result,corrupt_shield_m1_casts,%d" % corrupt_shield_m1_casts)
	f.store_line("result,corrupt_shield_m2_casts,%d" % corrupt_shield_m2_casts)
	f.store_line("result,corrupt_shield_m3_casts,%d" % corrupt_shield_m3_casts)
	f.store_line("result,corrupt_shield_raise_casts,%d" % corrupt_shield_raise_casts)
	f.store_line("result,corrupt_shield_guard_breaks,%d" % corrupt_shield_guard_breaks)
	f.store_line("result,corrupt_shield_slam_casts,%d" % corrupt_shield_slam_casts)
	f.store_line("result,corrupt_shield_slam_wave_hits,%d" % corrupt_shield_slam_wave_hits)
	f.store_line("result,corrupt_shield_aura_dmg_total,%.1f" % corrupt_shield_aura_dmg_total)
	f.store_line("result,mage_bolt_casts,%d" % mage_bolt_casts)
	f.store_line("result,mage_burst_casts,%d" % mage_burst_casts)
	f.store_line("result,mage_blink_casts,%d" % mage_blink_casts)
	f.store_line("result,mage_mire_casts,%d" % mage_mire_casts)
	f.store_line("result,mage_dot_dmg_total,%.1f" % mage_dot_dmg_total)
	f.store_line("result,mage_dot_tank_dmg,%.1f" % mage_dot_tank_dmg)
	f.store_line("result,cavalry_charge_casts,%d" % cavalry_charge_casts)
	f.store_line("result,cavalry_charge_parried,%d" % cavalry_charge_parried)
	f.store_line("result,cavalry_breakthrough_casts,%d" % cavalry_breakthrough_casts)
	f.store_line("result,cavalry_charge_dmg_total,%.1f" % cavalry_charge_dmg_total)
	f.store_line("result,cavalry_kb_units,%d" % cavalry_kb_units)
	f.store_line("result,cavalry_backline_hits,%d" % cavalry_backline_hits)
	f.store_line("result,cavalry_interrupts,%d" % cavalry_interrupts)
	f.store_line("result,spitter_pierce_casts,%d" % spitter_pierce_casts)
	f.store_line("result,spitter_pierce_parried,%d" % spitter_pierce_parried)
	f.store_line("result,spitter_kb_units,%d" % spitter_kb_units)
	f.store_line("result,spitter_interrupts,%d" % spitter_interrupts)
	f.store_line("result,spitter_retreat_casts,%d" % spitter_retreat_casts)
	f.store_line("result,spitter_isolations,%d" % spitter_isolations)
	f.store_line("result,spitter_pin_kills,%d" % spitter_pin_kills)
	f.store_line("result,mage_armor_break_applications,%d" % mage_armor_break_applications)
	f.store_line("result,mage_armor_break_bonus_dmg,%.1f" % mage_armor_break_bonus_dmg)
	f.store_line("result,mage_mire_linger_unit_sec,%.2f" % mage_mire_linger_unit_sec)
	f.store_line("result,parry_projectile_shattered,%d" % parry_projectile_shattered)
	f.store_line("result,mage_curse_casts,%d" % mage_curse_casts)
	f.store_line("result,mage_curse_interrupted,%d" % mage_curse_interrupted)
	var int_by_str: String = "N/A" if mage_curse_interrupted_by.is_empty() else ";".join(mage_curse_interrupted_by)
	f.store_line("result,mage_curse_interrupted_by,%s" % int_by_str)
	f.store_line("result,mage_curse_dmg_total,%.1f" % mage_curse_dmg_total)
	var melt_str: String = "N/A" if mage_tank_melt_sec < 0.0 else ("%.2f" % mage_tank_melt_sec)
	f.store_line("result,mage_tank_melt_sec,%s" % melt_str)
	f.store_line("result,root_applied_total,%d" % root_applied_total)
	f.store_line("result,true_dmg_total,%.1f" % true_dmg_total)
	f.store_line("result,shield_throw_hits,%d" % shield_throw_hits)
	f.store_line("result,shield_leap_hits,%d" % shield_leap_hits)
	f.store_line("result,blade_bounce_casts,%d" % blade_bounce_casts)
	f.store_line("result,holy_beacon_absorb_total,%.1f" % holy_beacon_absorb_total)
	f.store_line("")

	f.store_line("[unit_stats]")
	f.store_line("side,unit_id,spawned,died,dmg_dealt,dmg_taken,first_death_sec,kills")
	var ukeys: Array = unit_stats.keys()
	ukeys.sort()
	for k in ukeys:
		var r: Dictionary = unit_stats[k] as Dictionary
		var fd: float = float(r["first_death_sec"])
		var fd_str: String = "N/A" if fd < 0.0 else ("%.2f" % fd)
		f.store_line("%s,%s,%d,%d,%.1f,%.1f,%s,%d" % [
			str(r["side"]), str(r["unit_id"]), int(r["spawned"]), int(r["died"]),
			float(r["dmg_dealt"]), float(r["dmg_taken"]), fd_str, int(r["kills"])
		])
	f.store_line("")

	f.store_line("[special_kill]")
	f.store_line("side,unit_id,spawn_sec,death_sec,alive_sec,killed_by")
	for sk in special_kills:
		f.store_line("%s,%s,%.2f,%.2f,%.2f,%s" % [
			str(sk["side"]), str(sk["unit_id"]), float(sk["spawn_sec"]),
			float(sk["death_sec"]), float(sk["alive_sec"]), str(sk["killed_by"])
		])
	f.store_line("")

	f.store_line("[hero_dmg_by_source]")
	f.store_line("source,damage,hits")
	for src in HERO_SOURCES:
		var sr: Dictionary = hero_dmg_by_source[src] as Dictionary
		f.store_line("%s,%.1f,%d" % [src, float(sr["damage"]), int(sr["hits"])])
	f.store_line("")

	f.store_line("[hero_dmg_taken_by_source]")
	f.store_line("source_unit,damage,hits")
	var tkeys: Array = hero_dmg_taken_by_source.keys()
	tkeys.sort()
	for tk in tkeys:
		var tr: Dictionary = hero_dmg_taken_by_source[tk] as Dictionary
		f.store_line("%s,%.1f,%d" % [str(tk), float(tr["damage"]), int(tr["hits"])])
	f.store_line("")

	f.store_line("[waves]")
	f.store_line("side,wave_num,spawn_sec,spawned,last_death_sec,survival_sec")
	for wk in _wave_order:
		var w: Dictionary = waves[wk] as Dictionary
		var sp_s: float = float(w["spawn_sec"])
		var ld_s: float = float(w["last_death_sec"])
		var ld_str: String = "N/A" if ld_s < 0.0 else ("%.2f" % ld_s)
		var surv: float = maxf(0.0, (ld_s if ld_s >= 0.0 else elapsed_sec) - sp_s)
		f.store_line("%s,%s,%.2f,%d,%s,%.2f" % [
			str(w["side"]), str(w["wave_num"]), sp_s, int(w["spawned"]), ld_str, surv
		])

	f.close()
	return ProjectSettings.globalize_path(file_path)


func _normalize_hero_source(raw: String) -> String:
	match raw:
		"basic", "right_click", "Q", "E", "R", "dot", "other":
			return raw
		"rmb":
			return "right_click"
		"q":
			return "Q"
		"e":
			return "E"
		"r":
			return "R"
		_:
			return "other"


func _ensure_unit_stat(key: String, side: String, unit_id: String) -> Dictionary:
	if not unit_stats.has(key):
		unit_stats[key] = {
			"side": side,
			"unit_id": unit_id,
			"spawned": 0,
			"died": 0,
			"dmg_dealt": 0.0,
			"dmg_taken": 0.0,
			"first_death_sec": -1.0,
			"kills": 0,
		}
	return unit_stats[key] as Dictionary


func _resolve_game_version() -> String:
	if OS.has_feature("standalone"):
		return "unknown"
	var out: Array = []
	var code: int = OS.execute("git", ["rev-parse", "--short", "HEAD"], out, false)
	if code == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	return "unknown"

