class_name BossModeTelemetry
extends RefCounted
## WL6-6 / WL6-7 首領模式戰鬥紀錄（Telemetry）收集與 CSV 匯出器
## - 每場首領模式結束時輸出 CSV 至 user://boss_mode_logs/<時間>.csv 並產生摘要文字。
## - HUD 摘要（build_summary_text）與 CSV（_build_csv_text）嚴格共用同一份欄位與計算函式，確保數值 100% 一致。

const DEATH_CAUSE_KEYS: Array[String] = [
	"boss_melee",
	"leap_crush",
	"boulder_throw",
	"stone_explode",
	"slime_pool",
	"dot",
	"other",
]

const HERO_SOURCE_KEYS: Array[String] = [
	"basic",
	"rmb",
	"q",
	"e",
	"r",
	"dot",
	"other",
]

const HERO_UPTIME_DAMAGE_WINDOW_SEC: float = 1.0

var active: bool = false
var finalized: bool = false

var scenario_id: String = "S4"
var weapon_name: String = ""
var config_snapshot: Dictionary = {}

var elapsed_time: float = 0.0
var p1_duration: float = -1.0
var p2_entered: bool = false
var p2_ally_alive_before_reinforce: int = 0
var outcome: String = "IN_PROGRESS"

var boss_max_hp: float = 0.0
var boss_remaining_hp: float = 0.0
var boss_heal_total: float = 0.0

var hero_damage_taken: float = 0.0
var hero_potions_used: int = 0

var boss_target_hero_time: float = 0.0
var boss_target_minion_time: float = 0.0
var hero_uptime_sec: float = 0.0
var _hero_recent_dmg_timer: float = 0.0

var total_boss_damage: float = 0.0
var minion_boss_damage: float = 0.0
var hero_boss_damage: float = 0.0

## WL6-7：分階段傷害統計（P1: HP > 50% / P2: 進入二階段後）
var p1_hero_dmg: float = 0.0
var p1_minion_dmg: float = 0.0
var p2_hero_dmg: float = 0.0
var p2_minion_dmg: float = 0.0

## WL6-7：主角傷害依來源細分（source -> {"damage": float, "hits": int}）
var hero_dmg_by_source: Dictionary = {}

## WL6-7：小兵傷害依兵種細分（unit_id -> {"damage": float, "hits": int}）
var minion_dmg_by_unit: Dictionary = {}

var small_stones_spawned: int = 0
var stones_broken_by_minion: int = 0
var stones_broken_by_hero: int = 0

var death_causes: Dictionary = {}
var waves: Dictionary = {} # wave_id (int) -> Dictionary


func reset(p_scenario: String, p_weapon: String, p_config: Dictionary) -> void:
	active = true
	finalized = false
	scenario_id = p_scenario
	weapon_name = p_weapon
	config_snapshot = p_config.duplicate(true)

	elapsed_time = 0.0
	p1_duration = -1.0
	p2_entered = false
	p2_ally_alive_before_reinforce = 0
	outcome = "IN_PROGRESS"

	boss_max_hp = 0.0
	boss_remaining_hp = 0.0
	boss_heal_total = 0.0

	hero_damage_taken = 0.0
	hero_potions_used = 0

	boss_target_hero_time = 0.0
	boss_target_minion_time = 0.0
	hero_uptime_sec = 0.0
	_hero_recent_dmg_timer = 0.0

	total_boss_damage = 0.0
	minion_boss_damage = 0.0
	hero_boss_damage = 0.0

	p1_hero_dmg = 0.0
	p1_minion_dmg = 0.0
	p2_hero_dmg = 0.0
	p2_minion_dmg = 0.0

	hero_dmg_by_source.clear()
	for sk in HERO_SOURCE_KEYS:
		hero_dmg_by_source[sk] = {"damage": 0.0, "hits": 0}
	minion_dmg_by_unit.clear()

	small_stones_spawned = 0
	stones_broken_by_minion = 0
	stones_broken_by_hero = 0

	death_causes.clear()
	for k in DEATH_CAUSE_KEYS:
		death_causes[k] = 0
	waves.clear()


func set_boss_max_hp(p_max_hp: float) -> void:
	if p_max_hp > 0.0:
		boss_max_hp = p_max_hp
		boss_remaining_hp = p_max_hp


func update_boss_current_hp(p_cur_hp: float) -> void:
	boss_remaining_hp = maxf(0.0, p_cur_hp)


func tick(delta: float, boss_target_is_hero: bool, boss_has_target: bool, hero_within_3m: bool = false) -> void:
	if not active or finalized:
		return
	elapsed_time += delta
	if _hero_recent_dmg_timer > 0.0:
		_hero_recent_dmg_timer = maxf(0.0, _hero_recent_dmg_timer - delta)
	if hero_within_3m or _hero_recent_dmg_timer > 0.0:
		hero_uptime_sec += delta
	if boss_has_target:
		if boss_target_is_hero:
			boss_target_hero_time += delta
		else:
			boss_target_minion_time += delta


func register_wave(wave_num: int, unit_count: int, is_p2_reinforce: bool = false) -> void:
	if not active:
		return
	if not waves.has(wave_num):
		waves[wave_num] = {
			"wave_num": wave_num,
			"spawn_time": elapsed_time,
			"spawned": unit_count,
			"alive": unit_count,
			"last_death_time": -1.0,
			"boss_damage": 0.0,
			"stones_broken": 0,
			"is_p2_reinforce": is_p2_reinforce,
		}
	else:
		var w: Dictionary = waves[wave_num]
		w["spawned"] = int(w["spawned"]) + unit_count
		w["alive"] = int(w["alive"]) + unit_count


func record_boss_phase2(ally_alive_before_reinforce: int) -> void:
	if not active or p2_entered:
		return
	p2_entered = true
	p1_duration = elapsed_time
	p2_ally_alive_before_reinforce = ally_alive_before_reinforce


func record_boss_heal(amount: float) -> void:
	if not active or finalized or amount <= 0.0:
		return
	boss_heal_total += amount


func record_hero_damage(amount: float) -> void:
	if not active or finalized or amount <= 0.0:
		return
	hero_damage_taken += amount


func record_hero_potion() -> void:
	if not active or finalized:
		return
	hero_potions_used += 1


## 依 DamagePacket 與主角目前武器狀態，將主角傷害歸類為 basic / rmb / q / e / r / dot / other
static func classify_hero_damage_source(packet: DamagePacket, hero_node: Node) -> String:
	if packet == null:
		return "other"
	if packet.hit_style == "dot" or packet.damage_cause == "dot":
		return "dot"
	var cause: String = packet.damage_cause.to_lower()
	if not cause.is_empty():
		var from_cause: String = _map_move_name_to_source(cause)
		if from_cause != "other":
			return from_cause
	if hero_node != null and is_instance_valid(hero_node):
		var aw: Variant = hero_node.get("active_weapon")
		if aw != null and is_instance_valid(aw):
			var move_id: String = str(aw.get("current_move_id")).to_lower()
			if not move_id.is_empty():
				var from_move: String = _map_move_name_to_source(move_id)
				if from_move != "other":
					return from_move
	if packet.attack_type == DamagePacket.AttackType.PROJECTILE:
		return "basic"
	if packet.attack_type == DamagePacket.AttackType.MELEE and packet.is_direct_hit:
		return "basic"
	return "other"


static func _map_move_name_to_source(tag: String) -> String:
	if tag.begins_with("light") or tag.contains("combo") or tag == "pierce_shot" or tag == "shotgun_blast" or tag == "detonator_shot":
		return "basic"
	if tag.begins_with("rmb") or tag.contains("foresight") or tag.contains("parry") or tag.contains("guard") or tag.contains("butt") or tag.contains("throw_potion"):
		return "rmb"
	if tag.begins_with("q_") or tag.contains("swallow") or tag.contains("assault") or tag.contains("flurry") or tag.contains("smoke"):
		return "q"
	if tag.begins_with("e_") or tag.contains("shuttle") or tag.contains("sanctuary") or tag.contains("dragon") or tag.contains("snap"):
		return "e"
	if tag.begins_with("r_") or tag.contains("iai") or tag.contains("judgment") or tag.contains("whirlwind") or tag.contains("waltz"):
		return "r"
	if tag.contains("dot") or tag.contains("burn") or tag.contains("poison"):
		return "dot"
	return "other"


func record_boss_damage(
	amount: float,
	from_hero: bool,
	wave_id: int,
	hero_source: String = "other",
	minion_unit_id: String = "",
	is_phase2: bool = false
) -> void:
	if not active or finalized or amount <= 0.0:
		return
	var in_p2: bool = is_phase2 or p2_entered
	total_boss_damage += amount
	if from_hero:
		hero_boss_damage += amount
		_hero_recent_dmg_timer = HERO_UPTIME_DAMAGE_WINDOW_SEC
		if in_p2:
			p2_hero_dmg += amount
		else:
			p1_hero_dmg += amount
		var src_key: String = hero_source if hero_dmg_by_source.has(hero_source) else "other"
		var se: Dictionary = hero_dmg_by_source[src_key]
		se["damage"] = float(se["damage"]) + amount
		se["hits"] = int(se["hits"]) + 1
	else:
		minion_boss_damage += amount
		if in_p2:
			p2_minion_dmg += amount
		else:
			p1_minion_dmg += amount
		var uid_key: String = minion_unit_id if not minion_unit_id.is_empty() else "unknown_minion"
		if not minion_dmg_by_unit.has(uid_key):
			minion_dmg_by_unit[uid_key] = {"damage": 0.0, "hits": 0}
		var me: Dictionary = minion_dmg_by_unit[uid_key]
		me["damage"] = float(me["damage"]) + amount
		me["hits"] = int(me["hits"]) + 1
		if wave_id > 0 and waves.has(wave_id):
			var w: Dictionary = waves[wave_id]
			w["boss_damage"] = float(w["boss_damage"]) + amount


func record_small_stone_spawned() -> void:
	if not active or finalized:
		return
	small_stones_spawned += 1


func record_stone_broken(by_hero: bool, wave_id: int) -> void:
	if not active or finalized:
		return
	if by_hero:
		stones_broken_by_hero += 1
	else:
		stones_broken_by_minion += 1
		if wave_id > 0 and waves.has(wave_id):
			var w: Dictionary = waves[wave_id]
			w["stones_broken"] = int(w["stones_broken"]) + 1


func record_ally_minion_died(wave_id: int, raw_cause: String) -> void:
	if not active or finalized:
		return
	var cause: String = raw_cause if death_causes.has(raw_cause) else "other"
	death_causes[cause] = int(death_causes[cause]) + 1
	if wave_id > 0 and waves.has(wave_id):
		var w: Dictionary = waves[wave_id]
		w["alive"] = maxi(0, int(w["alive"]) - 1)
		if int(w["alive"]) == 0:
			w["last_death_time"] = elapsed_time


func get_p2_duration() -> float:
	if not p2_entered or p1_duration < 0.0:
		return 0.0
	return maxf(0.0, elapsed_time - p1_duration)


func get_hero_dps() -> float:
	if elapsed_time <= 0.001:
		return 0.0
	return hero_boss_damage / elapsed_time


func get_minion_dps() -> float:
	if elapsed_time <= 0.001:
		return 0.0
	return minion_boss_damage / elapsed_time


func get_hero_uptime_pct() -> float:
	if elapsed_time <= 0.001:
		return 0.0
	return clampf(hero_uptime_sec / elapsed_time, 0.0, 1.0) * 100.0


func get_damage_mismatch_diff() -> float:
	if boss_max_hp <= 0.0:
		return 0.0
	var expected: float = (boss_max_hp + boss_heal_total) if outcome == "VICTORY" else (maxf(0.0, boss_max_hp - boss_remaining_hp) + boss_heal_total)
	return total_boss_damage - expected


func has_damage_mismatch() -> bool:
	if boss_max_hp <= 0.0:
		return false
	var expected: float = (boss_max_hp + boss_heal_total) if outcome == "VICTORY" else (maxf(0.0, boss_max_hp - boss_remaining_hp) + boss_heal_total)
	if expected <= 1.0:
		return false
	return absf(total_boss_damage - expected) > expected * 0.10


func get_avg_wave_survival() -> float:
	if waves.is_empty():
		return 0.0
	var total_surv: float = 0.0
	var count: int = 0
	for wk in waves.keys():
		var w: Dictionary = waves[wk]
		var spawn_t: float = float(w["spawn_time"])
		var death_t: float = float(w["last_death_time"])
		var end_t: float = death_t if death_t >= 0.0 else elapsed_time
		total_surv += maxf(0.0, end_t - spawn_t)
		count += 1
	return total_surv / float(maxi(1, count))


func get_boss_target_hero_ratio() -> float:
	var tot: float = boss_target_hero_time + boss_target_minion_time
	if tot <= 0.001:
		return 0.0
	return boss_target_hero_time / tot


func get_minion_damage_share() -> float:
	if total_boss_damage <= 0.001:
		return 0.0
	return minion_boss_damage / total_boss_damage


func get_minion_stone_ratio() -> float:
	var tot_broken: int = stones_broken_by_minion + stones_broken_by_hero
	if tot_broken <= 0:
		return 0.0
	return float(stones_broken_by_minion) / float(tot_broken)


func finalize_and_export(p_outcome: String) -> Dictionary:
	if not active or finalized:
		return {"csv_path": "", "summary": build_summary_text()}
	finalized = true
	outcome = p_outcome
	if outcome == "VICTORY":
		boss_remaining_hp = 0.0
	var dir_path: String = "user://boss_mode_logs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var ts: String = "%04d%02d%02d_%02d%02d%02d_%03d" % [
		int(dt.get("year", 2026)), int(dt.get("month", 12)), int(dt.get("day", 31)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0)),
		Time.get_ticks_msec() % 1000
	]
	var csv_path: String = "%s/%s_%s.csv" % [dir_path, ts, scenario_id]
	var csv_text: String = _build_csv_text()
	var f := FileAccess.open(csv_path, FileAccess.WRITE)
	if f != null:
		f.store_string(csv_text)
		f.close()
	return {"csv_path": csv_path, "summary": build_summary_text()}


## HUD 摘要與 CSV 共用同一組數值（主角傷／小兵傷／DPS／在場輸出比／分階段時長完全一致）
func build_summary_text() -> String:
	var p1_str: String = "%.1fs" % p1_duration if p2_entered else "未進P2"
	var p2_str: String = "%.1fs" % get_p2_duration() if p2_entered else "-"
	var hero_ratio: float = get_boss_target_hero_ratio() * 100.0
	var dmg_share: float = get_minion_damage_share() * 100.0
	var avg_surv: float = get_avg_wave_survival()
	return "[%s | %s] %s %.1fs (P1:%s / P2:%s) | 主傷:%.0f(%.1f/s,在場%.0f%%) | 兵傷:%.0f(%.1f/s,佔%.1f%%) | 波均存活:%.1fs | 破石(兵/主):%d/%d | 鎖主:%.1f%% | P2兵:%d | 死因(近%d/跳%d/巨%d/爆%d/池%d/DoT%d/他%d)" % [
		scenario_id, weapon_name, outcome, elapsed_time, p1_str, p2_str,
		hero_boss_damage, get_hero_dps(), get_hero_uptime_pct(),
		minion_boss_damage, get_minion_dps(), dmg_share,
		avg_surv,
		stones_broken_by_minion, stones_broken_by_hero, hero_ratio, p2_ally_alive_before_reinforce,
		int(death_causes.get("boss_melee", 0)),
		int(death_causes.get("leap_crush", 0)),
		int(death_causes.get("boulder_throw", 0)),
		int(death_causes.get("stone_explode", 0)),
		int(death_causes.get("slime_pool", 0)),
		int(death_causes.get("dot", 0)),
		int(death_causes.get("other", 0)),
	]


func _build_csv_text() -> String:
	var lines: Array[String] = []
	lines.append("section,key,value")
	lines.append("meta,scenario,%s" % scenario_id)
	lines.append("meta,weapon,%s" % weapon_name)
	for ck in config_snapshot.keys():
		lines.append("config,%s,%s" % [str(ck), str(config_snapshot[ck])])
	lines.append("result,outcome,%s" % outcome)
	lines.append("result,total_duration_sec,%.2f" % elapsed_time)
	lines.append("result,p1_duration_sec,%.2f" % (p1_duration if p2_entered else -1.0))
	lines.append("result,p2_duration_sec,%.2f" % get_p2_duration())
	lines.append("result,boss_max_hp,%.2f" % boss_max_hp)
	lines.append("result,boss_heal_total,%.2f" % boss_heal_total)
	lines.append("result,hero_damage_taken,%.2f" % hero_damage_taken)
	lines.append("result,hero_potions_used,%d" % hero_potions_used)
	lines.append("result,p2_ally_alive,%d" % p2_ally_alive_before_reinforce)
	lines.append("result,avg_wave_survival_sec,%.2f" % get_avg_wave_survival())
	lines.append("result,total_boss_damage,%.2f" % total_boss_damage)
	lines.append("result,minion_boss_damage,%.2f" % minion_boss_damage)
	lines.append("result,hero_boss_damage,%.2f" % hero_boss_damage)
	lines.append("result,p1_hero_dmg,%.2f" % p1_hero_dmg)
	lines.append("result,p1_minion_dmg,%.2f" % p1_minion_dmg)
	lines.append("result,p2_hero_dmg,%.2f" % p2_hero_dmg)
	lines.append("result,p2_minion_dmg,%.2f" % p2_minion_dmg)
	lines.append("result,hero_dps,%.2f" % get_hero_dps())
	lines.append("result,minion_dps,%.2f" % get_minion_dps())
	lines.append("result,hero_uptime_pct,%.2f" % get_hero_uptime_pct())
	lines.append("result,minion_damage_share_pct,%.2f" % (get_minion_damage_share() * 100.0))
	lines.append("result,boss_target_hero_sec,%.2f" % boss_target_hero_time)
	lines.append("result,boss_target_minion_sec,%.2f" % boss_target_minion_time)
	lines.append("result,boss_target_hero_pct,%.2f" % (get_boss_target_hero_ratio() * 100.0))
	lines.append("result,small_stones_spawned,%d" % small_stones_spawned)
	lines.append("result,stones_broken_by_minion,%d" % stones_broken_by_minion)
	lines.append("result,stones_broken_by_hero,%d" % stones_broken_by_hero)
	if has_damage_mismatch():
		lines.append("warn,damage_mismatch,%.2f" % get_damage_mismatch_diff())
	for dk in DEATH_CAUSE_KEYS:
		lines.append("death_cause,%s,%d" % [dk, int(death_causes.get(dk, 0))])

	# WL6-7：主角傷害來源細分
	lines.append("")
	lines.append("hero_dmg_by_source")
	lines.append("source,damage,hits")
	for sk in HERO_SOURCE_KEYS:
		var se: Dictionary = hero_dmg_by_source.get(sk, {"damage": 0.0, "hits": 0})
		lines.append("%s,%.2f,%d" % [sk, float(se.get("damage", 0.0)), int(se.get("hits", 0))])

	# WL6-7：小兵傷害依兵種細分
	lines.append("")
	lines.append("minion_dmg_by_unit")
	lines.append("unit_id,damage,hits")
	var ukeys: Array = minion_dmg_by_unit.keys()
	ukeys.sort()
	for uk in ukeys:
		var me: Dictionary = minion_dmg_by_unit[uk]
		lines.append("%s,%.2f,%d" % [str(uk), float(me.get("damage", 0.0)), int(me.get("hits", 0))])

	lines.append("")
	lines.append("wave_num,is_p2_reinforce,spawn_time_sec,last_death_time_sec,survival_sec,spawned,alive_at_end,boss_damage,stones_broken")
	var wkeys: Array = waves.keys()
	wkeys.sort()
	for wk in wkeys:
		var w: Dictionary = waves[wk]
		var st: float = float(w["spawn_time"])
		var dt: float = float(w["last_death_time"])
		var surv: float = (dt - st) if dt >= 0.0 else (elapsed_time - st)
		lines.append("%d,%s,%.2f,%.2f,%.2f,%d,%d,%.2f,%d" % [
			int(w["wave_num"]),
			str(w["is_p2_reinforce"]),
			st, dt, maxf(0.0, surv),
			int(w["spawned"]), int(w["alive"]),
			float(w["boss_damage"]), int(w["stones_broken"])
		])
	return "\n".join(lines) + "\n"
