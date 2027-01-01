class_name FormationController
extends RefCounted
## UI-PAD-01 v2：陣列／週期出兵／首領共用啟動 API（由 3-Tab 選單與自動化驗收腳本共用）
## - 統一管理兵種清單、舊→新 unit_id 對應、忽略未知 unit_id
## - 透過 FormationController.start(lineup, options) 啟動戰鬥並快取最後一次配置供 F5 quick_start 使用

const MODE_FORMATION: String = "formation"
const MODE_PERIODIC: String = "periodic"
const MODE_BOSS: String = "boss"

const VALID_MODES: Array[String] = [MODE_FORMATION, MODE_PERIODIC, MODE_BOSS]

const ENEMY_HUMAN_UNIT_DEFS: Array[Dictionary] = [
	{"id": "enemy_human_spearman",  "label": "敵方 槍兵",     "short": "敵方槍兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_archer",    "label": "敵方 弓兵",     "short": "敵方弓兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_shield",    "label": "敵方 盾兵",     "short": "敵方盾兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_cavalry",   "label": "敵方 騎兵",     "short": "敵方騎兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_assassin",  "label": "敵方 刺客",     "short": "敵方刺客",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_holy_mage", "label": "敵方 聖焰法師", "short": "敵方聖焰法師", "faction": "enemy_human", "default": 0},
]

const ALL_UNIT_DEFS: Array[Dictionary] = [
	{"id": "ally_spearman",  "label": "我方 槍兵",     "short": "槍兵",     "faction": "ally",  "default": 2},
	{"id": "ally_archer",    "label": "我方 弓兵",     "short": "弓兵",     "faction": "ally",  "default": 1},
	{"id": "ally_shield",    "label": "我方 盾兵",     "short": "盾兵",     "faction": "ally",  "default": 1},
	{"id": "ally_cavalry",   "label": "我方 騎兵",     "short": "騎兵",     "faction": "ally",  "default": 0},
	{"id": "ally_assassin",  "label": "我方 刺客",     "short": "刺客",     "faction": "ally",  "default": 0},
	{"id": "ally_holy_mage", "label": "我方 聖焰法師", "short": "聖焰法師", "faction": "ally",  "default": 0},
	{"id": "enemy_villager", "label": "敵方 腐化村民", "short": "腐化村民", "faction": "enemy", "default": 2},
	{"id": "enemy_plant",    "label": "敵方 腐化植物", "short": "腐化植物", "faction": "enemy", "default": 1},
	{"id": "enemy_shield",   "label": "敵方 腐化盾兵", "short": "腐化盾兵", "faction": "enemy", "default": 0},
	{"id": "enemy_lancer",   "label": "敵方 腐化刺兵", "short": "腐化刺兵", "faction": "enemy", "default": 0},
	{"id": "enemy_mage",     "label": "敵方 腐化術士", "short": "腐化術士", "faction": "enemy", "default": 1},
	{"id": "enemy_wolf",     "label": "敵方 腐化狼",   "short": "腐化狼",   "faction": "enemy", "default": 0},
	{"id": "boss_warden",      "label": "首領 腐化守將", "short": "腐化守將", "faction": "boss",  "default": 1},
	{"id": "boss_stone_slime", "label": "首領 石怪巨人", "short": "石怪巨人", "faction": "boss",  "default": 0},
]

## 舊版或簡寫 unit_id → 現行 unit_id 對應表（存檔載入與 lineup 解析共用）
const LEGACY_UNIT_ID_MAP: Dictionary = {
	"spearman": "ally_spearman",
	"archer": "ally_archer",
	"shield": "ally_shield",
	"cavalry": "ally_cavalry",
	"assassin": "ally_assassin",
	"holy_mage": "ally_holy_mage",
	"villager": "enemy_villager",
	"plant": "enemy_plant",
	"lancer": "enemy_lancer",
	"spitter": "enemy_lancer",
	"enemy_spitter": "enemy_lancer",
	"corrupt_lancer": "enemy_lancer",
	"corrupt_spitter": "enemy_lancer",
	"corrupt_shield": "enemy_shield",
	"corrupt_mage": "enemy_mage",
	"corrupt_wolf": "enemy_wolf",
	"corrupt_villager": "enemy_villager",
	"corrupt_plant": "enemy_plant",
	"warden": "boss_warden",
	"stone_slime": "boss_stone_slime",
	"enemy_human_mage": "enemy_human_holy_mage",
}


static func get_all_unit_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in ALL_UNIT_DEFS:
		out.append(d)
	for d in ENEMY_HUMAN_UNIT_DEFS:
		out.append(d)
	return out


static func get_default_counts() -> Dictionary:
	var out: Dictionary = {}
	for d in get_all_unit_defs():
		out[str(d["id"])] = int(d.get("default", 0))
	return out


static func has_unit_def(uid: String) -> bool:
	for d in ALL_UNIT_DEFS:
		if str(d["id"]) == uid:
			return true
	for d in ENEMY_HUMAN_UNIT_DEFS:
		if str(d["id"]) == uid:
			return true
	return false


static func get_unit_faction_bucket(uid: String) -> String:
	for d in ALL_UNIT_DEFS:
		if str(d["id"]) == uid:
			return "ally" if str(d["faction"]) == "ally" else "enemy"
	for d in ENEMY_HUMAN_UNIT_DEFS:
		if str(d["id"]) == uid:
			return "enemy"
	return ""


## 舊→新 unit_id 轉譯；未知 key 回傳空字串（靜默忽略）
static func normalize_unit_id(raw_uid: String) -> String:
	var uid: String = raw_uid.strip_edges()
	if uid.is_empty():
		return ""
	if has_unit_def(uid):
		return uid
	if LEGACY_UNIT_ID_MAP.has(uid):
		var mapped: String = str(LEGACY_UNIT_ID_MAP[uid])
		if has_unit_def(mapped):
			return mapped
	return ""


## 將扁平或 {allies, enemies} 結構的 lineup 正規化為 {"allies": Dictionary, "enemies": Dictionary}
static func split_lineup(lineup: Dictionary) -> Dictionary:
	var allies: Dictionary = {}
	var enemies: Dictionary = {}

	if lineup.has("allies") or lineup.has("enemies"):
		var raw_a: Variant = lineup.get("allies", {})
		if raw_a is Dictionary:
			for k in (raw_a as Dictionary).keys():
				var uid: String = normalize_unit_id(str(k))
				if uid.is_empty():
					continue
				var cnt: int = int((raw_a as Dictionary)[k])
				if cnt > 0:
					allies[uid] = int(allies.get(uid, 0)) + cnt
		var raw_e: Variant = lineup.get("enemies", {})
		if raw_e is Dictionary:
			for k in (raw_e as Dictionary).keys():
				var uid: String = normalize_unit_id(str(k))
				if uid.is_empty():
					continue
				var cnt: int = int((raw_e as Dictionary)[k])
				if cnt > 0:
					enemies[uid] = int(enemies.get(uid, 0)) + cnt
		return {"allies": allies, "enemies": enemies}

	for k in lineup.keys():
		var uid: String = normalize_unit_id(str(k))
		if uid.is_empty():
			continue
		var cnt: int = int(lineup[k])
		if cnt <= 0:
			continue
		if get_unit_faction_bucket(uid) == "ally":
			allies[uid] = int(allies.get(uid, 0)) + cnt
		else:
			enemies[uid] = int(enemies.get(uid, 0)) + cnt
	return {"allies": allies, "enemies": enemies}


static func sanitize_mode(raw_mode: String) -> String:
	var m: String = raw_mode.strip_edges().to_lower()
	return m if VALID_MODES.has(m) else MODE_FORMATION


static func _get_arena_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("ArenaManager")
	return null


## 共用啟動入口：UI 與測試腳本皆走此函式
## lineup 可為扁平字典 {"ally_spearman": 2, "enemy_villager": 3} 或結構化字典
## {"allies": {...}, "enemies": {...}, "mode": "formation"|"periodic"|"boss", "preset_name": "...",
##  "wave_interval": 20.0, "wave_count": 3, "boss_scenario": "S4", "cheats": {"infinite_stamina": false, "no_cooldown": false}}
static func start(lineup: Dictionary, options: Dictionary = {}) -> Dictionary:
	var am: Node = _get_arena_manager()
	if am == null:
		return {"ok": false, "error": "ArenaManager missing"}

	var mode: String = sanitize_mode(str(options.get("mode", lineup.get("mode", MODE_FORMATION))))
	var preset_name: String = str(options.get("preset_name", lineup.get("preset_name", ""))).strip_edges()
	var wave_interval: float = clampf(float(options.get("wave_interval", lineup.get("wave_interval", 20.0))), 3.0, 120.0)
	var wave_count: int = clampi(int(options.get("wave_count", lineup.get("wave_count", 3))), 1, 20)
	var boss_scenario: String = str(options.get("boss_scenario", lineup.get("boss_scenario", am.get("current_boss_scenario")))).strip_edges()
	if boss_scenario.is_empty():
		boss_scenario = "S4"
	var abort_outcome: String = str(options.get("abort_outcome", "ABORT"))

	var cheats_dict: Dictionary = {}
	var raw_cheats: Variant = options.get("cheats", lineup.get("cheats", null))
	if raw_cheats is Dictionary:
		cheats_dict = (raw_cheats as Dictionary).duplicate(true)

	# 若呼叫端有指定 cheats，套用到主角；否則讀取主角當前作弊狀態
	var hero: Variant = am.get("hero")
	var inf_stam: bool = false
	var no_cd: bool = false
	if is_instance_valid(hero):
		if cheats_dict.has("infinite_stamina"):
			hero.set("debug_infinite_stamina", bool(cheats_dict["infinite_stamina"]))
		if cheats_dict.has("no_cooldown"):
			hero.set("debug_no_cooldown", bool(cheats_dict["no_cooldown"]))
		inf_stam = bool(hero.get("debug_infinite_stamina"))
		no_cd = bool(hero.get("debug_no_cooldown"))
	else:
		inf_stam = bool(cheats_dict.get("infinite_stamina", false))
		no_cd = bool(cheats_dict.get("no_cooldown", false))
	var cheats_on: bool = inf_stam or no_cd

	var split: Dictionary = split_lineup(lineup)
	var allies: Dictionary = split["allies"] as Dictionary
	var enemies: Dictionary = split["enemies"] as Dictionary

	# 快取最後一次啟動配置供 F5 / D-Pad Up quick_start 重啟
	am.set("last_formation_lineup", {"allies": allies.duplicate(true), "enemies": enemies.duplicate(true)})
	am.set("last_formation_options", {
		"mode": mode,
		"preset_name": preset_name,
		"wave_interval": wave_interval,
		"wave_count": wave_count,
		"boss_scenario": boss_scenario,
		"cheats": {"infinite_stamina": inf_stam, "no_cooldown": no_cd},
	})
	am.set("formation_mode", mode)
	am.set("formation_preset_name", preset_name)
	am.set("formation_cheats_enabled", cheats_on)
	am.set("formation_wave_interval", wave_interval)
	am.set("formation_wave_count", wave_count)

	if am.has_method("clear_placement_mode"):
		am.call("clear_placement_mode")

	if mode == MODE_BOSS:
		am.call("apply_boss_scenario", boss_scenario, false)
		am.call("set_test_mode", int(am.TestMode.BOSS))
		return {
			"ok": true,
			"mode": mode,
			"preset_name": preset_name,
			"boss_scenario": boss_scenario,
			"cheats": cheats_on,
		}

	# 陣列或週期出兵皆走 FORMATION 路徑（保留週期出兵波次程式碼）
	if int(am.get("test_mode")) != int(am.TestMode.FORMATION):
		am.call("set_test_mode", int(am.TestMode.FORMATION))

	am.call("start_battle", allies, enemies, abort_outcome)

	if mode == MODE_PERIODIC and wave_count > 1:
		am.call("configure_periodic_formation_waves", allies, enemies, wave_interval, wave_count)
	else:
		am.call("stop_periodic_formation_waves")

	return {
		"ok": true,
		"mode": mode,
		"preset_name": preset_name,
		"allies": allies,
		"enemies": enemies,
		"wave_interval": wave_interval,
		"wave_count": wave_count,
		"cheats": cheats_on,
	}


## F5 / D-Pad Up：以最後一次配置（或預設配置）快速開戰；戰鬥中重開寫出 outcome=ABORTED
static func quick_start() -> Dictionary:
	var am: Node = _get_arena_manager()
	if am == null:
		return {"ok": false, "error": "ArenaManager missing"}
	var last_lineup: Variant = am.get("last_formation_lineup")
	var last_opts: Variant = am.get("last_formation_options")
	var lineup: Dictionary = (last_lineup as Dictionary).duplicate(true) if (last_lineup is Dictionary and not (last_lineup as Dictionary).is_empty()) else get_default_counts()
	var opts: Dictionary = (last_opts as Dictionary).duplicate(true) if last_opts is Dictionary else {}
	opts["abort_outcome"] = "ABORTED"
	return start(lineup, opts)


## F6 / D-Pad Down 長按：快速清空場地與停止週期出兵
static func quick_clear() -> void:
	var am: Node = _get_arena_manager()
	if am == null:
		return
	if am.has_method("stop_periodic_formation_waves"):
		am.call("stop_periodic_formation_waves")
	if am.has_method("clear_arena"):
		am.call("clear_arena")
