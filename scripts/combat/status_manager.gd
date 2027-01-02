class_name StatusManager
extends Node
## 統一狀態系統（對齊企劃書 4.3 / 7.2 節）
## - 全狀態共用 0.5 秒週期結算（delta 自動跟隨 Engine.time_scale）。
## - 同 ID 狀態僅刷新時間並取較高傷害／治療基準，不疊加跳數。
## - 友軍寒冰護甲／友軍寒冰解燃燒；敵方允許燃燒與冰緩／冰凍共存。
## - 首領與玩家專屬 8.0 秒冰緩／冰凍遞減（100% → 50%［含冰緩倍率減半］→ 免疫）。

signal status_applied(status_id: String, duration: float)
signal status_removed(status_id: String)
signal dot_tick(status_id: String, amount: float)
signal hot_tick(status_id: String, amount: float)
signal statuses_changed()

const TICK_INTERVAL: float = 0.5
const CORRUPT_MIRE_LINGER_DURATION: float = 2.0
const CORRUPT_DOT_TICK_DAMAGE: float = 4.5
const CORRUPT_DOT_DAMAGE_MULT: float = 1.0
const CORRUPT_DOT_MAX_STACKS: int = 2
const ICE_DR_WINDOW: float = 8.0
const DEFAULT_ALCHEMY_REACTION_COOLDOWN: float = 3.0
const INDEPENDENT_STACK_MAX: int = 5
const INDEPENDENT_STACK_DURATION: float = 2.0
const STONE_BREAK_HOT_PCT_PER_TICK: float = 0.01     # 每層 +2% Max HP / s => 每 0.5s 跳 +1.0% Max HP
const STONE_EXPLODE_DOT_PCT_PER_TICK: float = 0.005  # 每層 -1% Max HP / s => 每 0.5s 跳 -0.5% Max HP

## 負面狀態清單（invincible_timer > 0 時一律免疫）
const NEGATIVE_STATUSES: Array[String] = [
	"burn", "poison", "poison_weaken", "ember", "corrupt_lingering", "holy_flame_dot", "bleed", "armor_break", "corrupt_armor_break",
	"alchemy_vulnerable", "brittle", "black_powder", "pierce_mark", "chill", "slow_30", "slow_40", "corrupt_aura_dot", "corrupt_aura_slow", "corrupt_dot", "corrupt_mire", "corrupt_mire_linger", "death_curse_slow", "death_curse_dot", "slime_snare",
	"stone_explode_dot", "freeze", "stun", "time_stasis", "root", "flame_blast_slow"
]

## 核心狀態基準預設值（對齊企劃書 5.4 / 5.5 / 7.2 節與破坦法師 DoT 規範）
const DEFAULT_SPECS: Dictionary = {
	"burn":               {"duration": 12.0, "tick_damage": 3.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"poison":             {"duration": 12.0, "tick_damage": 2.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"poison_weaken":      {"duration": 12.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"ember":              {"duration": 2.5,  "tick_damage": 2.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"corrupt_lingering":  {"duration": 2.0,  "tick_damage": 10.0,  "tick_heal": 0.0,   "tick_interval": 1.0, "is_negative": true},
	"holy_flame_dot":     {"duration": 2.0,  "tick_damage": 10.0,  "tick_heal": 0.0,   "tick_interval": 1.0, "is_negative": true},
	"armor_break":        {"duration": 5.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"corrupt_armor_break": {"duration": 6.5, "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"alchemy_vulnerable": {"duration": 4.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"brittle":            {"duration": 4.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"black_powder":       {"duration": 6.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"pierce_mark":        {"duration": 8.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"chill":              {"duration": 4.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"slow_30":            {"duration": 2.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"slow_40":            {"duration": 2.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"corrupt_aura_dot":   {"duration": 0.65, "tick_damage": 2.0,   "tick_heal": 0.0,   "is_negative": true},
	"corrupt_aura_slow":  {"duration": 0.50, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"corrupt_mire_linger": {"duration": 2.0, "tick_damage": 0.0, "tick_heal": 0.0, "is_negative": true},
	"corrupt_mire":       {"duration": 0.25, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"death_curse_slow":   {"duration": 15.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"death_curse_dot":    {"duration": 1.0,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"slime_snare":        {"duration": 1.2,  "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"freeze":             {"duration": 4.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"stun":               {"duration": 4.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"time_stasis":        {"duration": 3.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"root":               {"duration": 2.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"flame_blast_slow":   {"duration": 2.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "tick_interval": 0.5, "is_negative": true},
	"battle_frenzy":      {"duration": 6.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"healing_spring":     {"duration": 4.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"potion_hot":         {"duration": 4.0, "tick_damage": 0.0,   "tick_heal": 11.25, "is_negative": false},
	"regen_aura":         {"duration": 5.0, "tick_damage": 0.0,   "tick_heal": 4.0,   "is_negative": false},
	"antidote_hot":       {"duration": 6.0, "tick_damage": 0.0,   "tick_heal": 2.5,   "is_negative": false},
	"frost_armor":        {"duration": 4.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"cleric_shield":      {"duration": 3.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"sanctuary_guard":    {"duration": 5.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"haste":              {"duration": 5.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"cavalry_haste":      {"duration": 2.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"spitter_retreat_haste": {"duration": 1.8, "tick_damage": 0.0, "tick_heal": 0.0,   "is_negative": false},
	"slow_immune":        {"duration": 1.5, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
	"special_parry_vuln": {"duration": 1.8, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": true},
	"empower":            {"duration": 5.0, "tick_damage": 0.0,   "tick_heal": 0.0,   "is_negative": false},
}

## 是否為友軍／玩家（true：寒冰護甲解除燃燒；false：敵方允許冰火共存）
@export var is_ally_or_player: bool = true
## 是否啟用 8.0s 冰緩／冰凍遞減（僅玩家與首領「腐化守將」設為 true）
@export var has_ice_cc_dr: bool = false
## 是否完全免疫暈眩狀態（基礎小兵設為 true，徹底關閉暈眩與頭頂暈眩狀態）
@export var immune_to_stun: bool = false
## 增幅攻擊加成（友軍 +20%，敵方腐化 +25%）
@export var empower_bonus: float = 0.20

## 進行中狀態：status_id -> Dictionary{remaining, duration, tick_damage, tick_heal, intensity, is_negative}
var active_statuses: Dictionary = {}

## 獨立計時疊層狀態（石怪／黏液巨人專屬）：status_id -> Array[float]（各層剩餘秒數獨立倒數，上限 5 層，滿層覆蓋最短剩餘時間層）
var independent_stacks: Dictionary = {
	"stone_break_hot": [],
	"stone_explode_dot": [],
}

## 腐化狼流血獨立計時疊層（上限 2 層，每層獨立計時 3.0s，第 3 層覆蓋剩餘時間最短的最舊層）
var _bleed_stacks: Array[Dictionary] = []
var _bleed_current_applier: Dictionary = {"from_hero": false, "side": "enemy", "unit_id": "enemy_wolf", "applier_node": null}

## MAGE-01/02 腐化 DoT（上限 2 層、按陣營共用、跳傷相位不重置；第 1 層 4.0s，第 2 層坦克 6.5s / 非坦 4.0s）
var _corrupt_dot_pools: Dictionary = {}
var _corrupt_dot_current_applier: Dictionary = {"from_hero": false, "side": "enemy", "unit_id": "enemy_mage"}

## 冰控 8.0s 遞減追蹤
var ice_dr_count: int = 0
var ice_dr_timer: float = 0.0

## 十字弓鍊金反應防無限引爆冷卻（預設 3.0s，跟隨 Engine.time_scale）
var alchemy_reaction_cooldown: float = 0.0

var _tick_accumulator: float = 0.0
var _indep_tick_accumulator: float = 0.0


func _process(delta: float) -> void:
	# delta 已受 Engine.time_scale 縮放，滿足 Phase 2 子彈時間計時器規範
	if ice_dr_timer > 0.0:
		ice_dr_timer = maxf(0.0, ice_dr_timer - delta)
		if ice_dr_timer <= 0.0:
			ice_dr_count = 0
			statuses_changed.emit()

	if alchemy_reaction_cooldown > 0.0:
		alchemy_reaction_cooldown = maxf(0.0, alchemy_reaction_cooldown - delta)

	# 獨立計時 5 層狀態（破石 HoT / 爆石 DoT）即使 active_statuses 為空亦須正常倒數與 0.5s 結算
	_tick_independent_stacks(delta)
	_tick_corrupt_dot(delta)

	if active_statuses.is_empty():
		_tick_accumulator = 0.0
		return

	# 統一 0.5 秒週期 DoT / HoT 結算
	_tick_accumulator += delta
	while _tick_accumulator >= TICK_INTERVAL:
		_tick_accumulator -= TICK_INTERVAL
		_process_periodic_ticks()

	# 遞減所有狀態剩餘時間
	var expired: Array[String] = []
	for status_id in active_statuses.keys():
		var entry: Dictionary = active_statuses[status_id]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			expired.append(status_id as String)

	for status_id in expired:
		remove_status(status_id)


## 套用或刷新狀態；回傳 true 表示成功生效，false 表示被無敵或遞減免疫擋下
func apply_status(
	status_id: String,
	duration_override: float = -1.0,
	tick_amount_override: float = -1.0,
	intensity: float = 1.0,
	target_invincible: bool = false
) -> bool:
	var spec: Dictionary = DEFAULT_SPECS.get(status_id, {
		"duration": 4.0,
		"tick_damage": 0.0,
		"tick_heal": 0.0,
		"is_negative": status_id in NEGATIVE_STATUSES,
	})
	var is_neg: bool = bool(spec.get("is_negative", status_id in NEGATIVE_STATUSES))

	# invincible_timer > 0 免疫所有新增負面狀態（企劃書 7.2 節）
	if target_invincible and is_neg:
		return false

	# 基礎小兵徹底免疫暈眩狀態
	if immune_to_stun and status_id == "stun":
		return false

	# v3.4：首領免疫 root 定身（仍吃 30% 真傷）
	if status_id == "root":
		var p_node: Node = get_parent()
		if p_node != null and is_instance_valid(p_node):
			var p_ud: Variant = p_node.get("data")
			if p_ud is UnitData and (p_ud as UnitData).is_boss:
				return false

	var base_dur: float = duration_override if duration_override > 0.0 else float(spec["duration"])
	var final_dur: float = base_dur
	var final_intensity: float = intensity

	# 玩家與首領專屬：8.0s 冰緩／冰凍遞減（第 1 次 100%、第 2 次 50% 含冰緩倍率減半、第 3 次免疫）
	if has_ice_cc_dr and (status_id == "chill" or status_id == "freeze"):
		if ice_dr_count >= 2:
			return false
		elif ice_dr_count == 1:
			final_dur = base_dur * 0.5
			final_intensity *= 0.5
		ice_dr_count += 1
		ice_dr_timer = ICE_DR_WINDOW

	# 友軍寒冰護甲解除燃燒；敵方則允許燃燒與冰緩／冰凍共存
	if is_ally_or_player and status_id == "frost_armor" and active_statuses.has("burn"):
		remove_status("burn")

	var tick_dmg: float = float(spec["tick_damage"])
	var tick_heal: float = float(spec["tick_heal"])
	if tick_amount_override >= 0.0:
		if tick_dmg > 0.0 or is_neg:
			tick_dmg = tick_amount_override
		else:
			tick_heal = tick_amount_override

	var tick_interval: float = float(spec.get("tick_interval", TICK_INTERVAL))
	if active_statuses.has(status_id):
		# 同 ID 狀態不疊加：僅刷新時間並取較高傷害／治療基準
		var existing: Dictionary = active_statuses[status_id]
		existing["remaining"] = maxf(float(existing["remaining"]), final_dur)
		if status_id == "potion_hot" or status_id == "regen_aura" or status_id == "corrupt_lingering" or status_id == "holy_flame_dot":
			existing["remaining"] = final_dur
		existing["duration"] = maxf(float(existing["duration"]), final_dur)
		existing["tick_damage"] = maxf(float(existing["tick_damage"]), tick_dmg)
		existing["tick_heal"] = maxf(float(existing["tick_heal"]), tick_heal)
		existing["intensity"] = maxf(float(existing["intensity"]), final_intensity)
	else:
		active_statuses[status_id] = {
			"remaining": final_dur,
			"duration": final_dur,
			"tick_damage": tick_dmg,
			"tick_heal": tick_heal,
			"tick_interval": tick_interval,
			"tick_acc": maxf(0.0, tick_interval - TICK_INTERVAL),
			"intensity": final_intensity,
			"is_negative": is_neg,
		}

	status_applied.emit(status_id, final_dur)
	statuses_changed.emit()
	return true


func remove_status(status_id: String) -> void:
	if not active_statuses.has(status_id):
		return
	active_statuses.erase(status_id)
	status_removed.emit(status_id)
	statuses_changed.emit()


func clear_all() -> void:
	var ids: Array = active_statuses.keys()
	if not _corrupt_dot_pools.is_empty():
		ids.append("corrupt_dot")
	_corrupt_dot_pools.clear()
	active_statuses.clear()
	for k in independent_stacks.keys():
		(independent_stacks[k] as Array).clear()
	ice_dr_count = 0
	ice_dr_timer = 0.0
	alchemy_reaction_cooldown = 0.0
	_tick_accumulator = 0.0
	_indep_tick_accumulator = 0.0
	for id in ids:
		status_removed.emit(id as String)
	statuses_changed.emit()


## 新增一層獨立計時狀態（stone_break_hot / stone_explode_dot）：
## - 嚴禁重置既有任何一層之剩餘時間。
## - 達 max_stacks (5) 上限時，統一覆蓋剩餘時間最短的那一層。
func add_independent_stack(
	status_id: String,
	duration: float = INDEPENDENT_STACK_DURATION,
	max_stacks: int = INDEPENDENT_STACK_MAX,
	target_invincible: bool = false
) -> int:
	var is_neg: bool = status_id in NEGATIVE_STATUSES
	if target_invincible and is_neg:
		return get_independent_stack_count(status_id)
	if not independent_stacks.has(status_id):
		independent_stacks[status_id] = []
	var arr: Array = independent_stacks[status_id] as Array
	var dur: float = maxf(0.1, duration)
	if arr.size() < max_stacks:
		arr.append(dur)
	else:
		var min_idx: int = 0
		var min_rem: float = float(arr[0])
		for i in range(1, arr.size()):
			var rem_i: float = float(arr[i])
			if rem_i < min_rem:
				min_rem = rem_i
				min_idx = i
		arr[min_idx] = dur
	status_applied.emit(status_id, dur)
	statuses_changed.emit()
	return arr.size()


func get_independent_stack_count(status_id: String) -> int:
	if not independent_stacks.has(status_id):
		return 0
	return (independent_stacks[status_id] as Array).size()


func get_independent_stack_timers(status_id: String) -> Array[float]:
	var res: Array[float] = []
	if independent_stacks.has(status_id):
		for v in (independent_stacks[status_id] as Array):
			res.append(float(v))
	return res


## 新增一層流血 DoT（上限 2 層各自獨立計時，滿層覆蓋剩餘時間最短的最舊層）
func add_bleed_stack(
	duration: float,
	tick_damage: float,
	max_stacks: int = 2,
	from_hero: bool = false,
	att_side: String = "enemy",
	att_uid: String = "enemy_wolf",
	target_invincible: bool = false,
	applier_node: Variant = null
) -> int:
	if target_invincible or tick_damage <= 0.0:
		return _bleed_stacks.size()
	var dur: float = maxf(0.1, duration)
	var cap: int = maxi(1, max_stacks)
	var entry: Dictionary = {
		"remaining": dur,
		"tick_damage": tick_damage,
		"from_hero": from_hero,
		"side": att_side,
		"unit_id": att_uid,
		"applier_node": applier_node,
	}
	if _bleed_stacks.size() < cap:
		_bleed_stacks.append(entry)
	else:
		var min_idx: int = 0
		var min_rem: float = float(_bleed_stacks[0].get("remaining", 0.0))
		for i in range(1, _bleed_stacks.size()):
			var rem_i: float = float(_bleed_stacks[i].get("remaining", 0.0))
			if rem_i < min_rem:
				min_rem = rem_i
				min_idx = i
		_bleed_stacks[min_idx] = entry
	_bleed_current_applier = {"from_hero": from_hero, "side": att_side, "unit_id": att_uid, "applier_node": applier_node}
	status_applied.emit("bleed", dur)
	statuses_changed.emit()
	return _bleed_stacks.size()


func get_bleed_stack_count() -> int:
	return _bleed_stacks.size()


func get_bleed_stack_timers() -> Array[float]:
	var res: Array[float] = []
	for e in _bleed_stacks:
		res.append(float(e.get("remaining", 0.0)))
	return res


func _tick_independent_stacks(delta: float) -> void:
	var hot_arr: Array = independent_stacks.get("stone_break_hot", []) as Array
	var dot_arr: Array = independent_stacks.get("stone_explode_dot", []) as Array
	if hot_arr.is_empty() and dot_arr.is_empty() and _bleed_stacks.is_empty():
		_indep_tick_accumulator = 0.0
		return

	# 1. 對齊 0.5s 週期結算（乘算 Engine.time_scale，RTS 0.1x 同步）
	_indep_tick_accumulator += delta
	while _indep_tick_accumulator >= TICK_INTERVAL:
		_indep_tick_accumulator -= TICK_INTERVAL
		var owner_max_hp: float = _resolve_owner_max_hp()
		if not hot_arr.is_empty():
			var heal_amt: float = owner_max_hp * STONE_BREAK_HOT_PCT_PER_TICK * float(hot_arr.size())
			if heal_amt > 0.0:
				hot_tick.emit("stone_break_hot", heal_amt)
		if not dot_arr.is_empty():
			var dmg_amt: float = owner_max_hp * STONE_EXPLODE_DOT_PCT_PER_TICK * float(dot_arr.size())
			if dmg_amt > 0.0:
				dot_tick.emit("stone_explode_dot", dmg_amt)
		if not _bleed_stacks.is_empty():
			for b_entry in _bleed_stacks:
				var b_dmg: float = float(b_entry.get("tick_damage", 0.0))
				if b_dmg > 0.0:
					_bleed_current_applier = {
						"from_hero": bool(b_entry.get("from_hero", false)),
						"side": str(b_entry.get("side", "enemy")),
						"unit_id": str(b_entry.get("unit_id", "enemy_wolf")),
						"applier_node": b_entry.get("applier_node", null),
					}
					dot_tick.emit("bleed", b_dmg)

	# 2. 各層獨立倒數並移除過期層
	var changed: bool = false
	for sid in ["stone_break_hot", "stone_explode_dot"]:
		var arr: Array = independent_stacks.get(sid, []) as Array
		for i in range(arr.size() - 1, -1, -1):
			var next_rem: float = float(arr[i]) - delta
			if next_rem <= 0.0:
				arr.remove_at(i)
				changed = true
				if arr.is_empty():
					status_removed.emit(sid)
			else:
				arr[i] = next_rem
	for i in range(_bleed_stacks.size() - 1, -1, -1):
		var next_b_rem: float = float(_bleed_stacks[i].get("remaining", 0.0)) - delta
		if next_b_rem <= 0.0:
			_bleed_stacks.remove_at(i)
			changed = true
			if _bleed_stacks.is_empty():
				status_removed.emit("bleed")
		else:
			_bleed_stacks[i]["remaining"] = next_b_rem
	if changed:
		statuses_changed.emit()


func _resolve_owner_max_hp() -> float:
	var p: Node = get_parent()
	if p == null or not is_instance_valid(p):
		return 100.0
	var eff: Variant = p.get("effective_max_hp")
	if eff != null and float(eff) > 0.0:
		return float(eff)
	var mhp: Variant = p.get("max_hp")
	if mhp != null and float(mhp) > 0.0:
		return float(mhp)
	return 100.0


func can_trigger_alchemy_reaction() -> bool:
	return alchemy_reaction_cooldown <= 0.0


func start_alchemy_reaction_cooldown(duration: float = DEFAULT_ALCHEMY_REACTION_COOLDOWN) -> void:
	alchemy_reaction_cooldown = maxf(alchemy_reaction_cooldown, duration)
	statuses_changed.emit()


## 刷新已存在之指定狀態時間（供十字弓無屬性貫穿弩箭穿透友軍使用）
func refresh_existing_status(status_id: String, min_duration: float = -1.0) -> bool:
	if not active_statuses.has(status_id):
		return false
	var entry: Dictionary = active_statuses[status_id]
	var target_dur: float = min_duration if min_duration > 0.0 else float(entry["duration"])
	entry["remaining"] = maxf(float(entry["remaining"]), target_dur)
	statuses_changed.emit()
	return true


func has_status(status_id: String) -> bool:
	if status_id == "corrupt_dot":
		return get_corrupt_dot_stack_count() > 0
	return active_statuses.has(status_id)


## 記錄 DoT／狀態施加者歸屬（供 Telemetry 精準區分 hero / 友軍兵種 / env，避免誤歸入主角傷害）
func set_status_applier(status_id: String, from_hero: bool, att_side: String, att_uid: String) -> void:
	if status_id == "corrupt_dot":
		_corrupt_dot_current_applier = {"from_hero": from_hero, "side": att_side, "unit_id": att_uid}
		return
	if not active_statuses.has(status_id):
		return
	var entry: Dictionary = active_statuses[status_id]
	entry["applier_from_hero"] = from_hero
	entry["applier_side"] = att_side
	entry["applier_unit_id"] = att_uid


func get_status_applier(status_id: String) -> Dictionary:
	if status_id == "bleed":
		return _bleed_current_applier.duplicate()
	if status_id == "corrupt_dot":
		return _corrupt_dot_current_applier.duplicate()
	if not active_statuses.has(status_id):
		return {"from_hero": false, "side": "", "unit_id": ""}
	var entry: Dictionary = active_statuses[status_id]
	return {
		"from_hero": bool(entry.get("applier_from_hero", false)),
		"side": str(entry.get("applier_side", "")),
		"unit_id": str(entry.get("applier_unit_id", "")),
	}


## 疊層型狀態支援（供細劍+盾槍弱點穿刺 pierce_mark 上限 6 層 / 8.0s 刷新使用）
func add_stacking_status(
	status_id: String,
	add_stacks: int,
	max_stacks: int,
	duration_override: float = -1.0,
	target_invincible: bool = false
) -> int:
	if add_stacks <= 0 or max_stacks <= 0:
		return get_status_stacks(status_id)
	var prev_stacks: int = get_status_stacks(status_id)
	if not apply_status(status_id, duration_override, -1.0, 1.0, target_invincible):
		return prev_stacks
	var entry: Dictionary = active_statuses[status_id]
	var new_stacks: int = mini(max_stacks, prev_stacks + add_stacks)
	entry["stacks"] = new_stacks
	if duration_override > 0.0:
		entry["remaining"] = duration_override
		entry["duration"] = duration_override
	statuses_changed.emit()
	return new_stacks


func get_status_stacks(status_id: String) -> int:
	if not active_statuses.has(status_id):
		return 0
	return int(active_statuses[status_id].get("stacks", 1))


func consume_status_stacks(status_id: String) -> int:
	var stacks: int = get_status_stacks(status_id)
	if stacks > 0:
		remove_status(status_id)
	return stacks


func get_remaining(status_id: String) -> float:
	if not active_statuses.has(status_id):
		return 0.0
	return float(active_statuses[status_id]["remaining"])


func is_hard_cc_locked() -> bool:
	return active_statuses.has("stun") or active_statuses.has("freeze") or active_statuses.has("time_stasis") or active_statuses.has("root")


## v3.4：引導期間靜默刷新 root（max(rem, min_dur)，不重觸發 status_applied 硬控中斷與鎖鏈重建）
func refresh_root_silent(min_dur: float = 1.0) -> void:
	var p_node: Node = get_parent()
	if p_node != null and is_instance_valid(p_node):
		var p_ud: Variant = p_node.get("data")
		if p_ud is UnitData and (p_ud as UnitData).is_boss:
			return
	if active_statuses.has("root"):
		var entry: Dictionary = active_statuses["root"]
		entry["remaining"] = maxf(float(entry.get("remaining", 0.0)), min_dur)
		entry["duration"] = maxf(float(entry.get("duration", 0.0)), min_dur)
	else:
		apply_status("root", min_dur, 0.0, 1.0, false)


func has_death_prevention() -> bool:
	return active_statuses.has("battle_frenzy")


## 移速倍率：冰緩 -35%（遞減半效時 -17.5%）、物理緩速 slow_40 -40%、黏液池 slime_snare -55%、加速 +25%、戰場號令 +25%
func _owner_is_cavalry() -> bool:
	var p: Node = get_parent()
	if p == null or not is_instance_valid(p):
		return false
	var d: Variant = p.get("data")
	return d is UnitData and (d as UnitData).unit_id == "ally_cavalry"


func get_move_speed_multiplier() -> float:
	var slow_mult: float = 1.0
	if active_statuses.has("chill"):
		var chill_scale: float = float(active_statuses["chill"]["intensity"])
		slow_mult *= (1.0 - 0.35 * chill_scale)
	if active_statuses.has("slow_30"):
		slow_mult *= 0.70
	if active_statuses.has("slow_40"):
		var slow_scale: float = clampf(float(active_statuses["slow_40"]["intensity"]), 0.1, 1.5)
		slow_mult *= maxf(0.2, 1.0 - 0.40 * slow_scale)
	if active_statuses.has("slime_snare"):
		slow_mult *= 0.45
	# SHIELD-02：腐化光環 -15% 緩速與其他腐化盾兵／其他緩速皆不疊加，取最強
	if active_statuses.has("corrupt_aura_slow"):
		var ca_scale: float = clampf(float(active_statuses["corrupt_aura_slow"].get("intensity", 1.0)), 0.1, 1.0)
		slow_mult = minf(slow_mult, 1.0 - 0.15 * ca_scale)
	# MAGE-01：腐化泥沼緩速（AI -40% / 主角 -20%），取最強來源不疊加
	if active_statuses.has("corrupt_mire"):
		var mire_slow: float = clampf(float(active_statuses["corrupt_mire"].get("intensity", 0.40)), 0.05, 0.90)
		slow_mult = minf(slow_mult, 1.0 - mire_slow)
	if active_statuses.has("corrupt_mire_linger"):
		var linger_slow: float = clampf(float(active_statuses["corrupt_mire_linger"].get("intensity", 0.40)), 0.05, 0.90)
		slow_mult = minf(slow_mult, 1.0 - linger_slow)
	# MAGE-04：索命咒緩速（預設 80%），取最強來源不疊加
	if active_statuses.has("death_curse_slow"):
		var dc_slow: float = clampf(float(active_statuses["death_curse_slow"].get("intensity", 0.80)), 0.05, 0.95)
		slow_mult = minf(slow_mult, 1.0 - dc_slow)
	# v3.4：聖焰法師 flame_blast 緩速（80% → 0% 線性遞減，取最強不疊加）
	if active_statuses.has("flame_blast_slow"):
		var fb_e: Dictionary = active_statuses["flame_blast_slow"]
		var fb_dur: float = maxf(0.01, float(fb_e.get("duration", 2.0)))
		var fb_rem: float = maxf(0.0, float(fb_e.get("remaining", 0.0)))
		var fb_start: float = clampf(float(fb_e.get("intensity", 0.80)), 0.0, 0.95)
		var fb_cur: float = fb_start * clampf(fb_rem / fb_dur, 0.0, 1.0)
		slow_mult = minf(slow_mult, 1.0 - fb_cur)
	# CAVALRY-01 v2：slow_immune 僅豁免移速減緩，絕不解除 corrupt_mire 的 is_movement_skill_locked()
	if active_statuses.has("slow_immune"):
		slow_mult = 1.0
	# CAVALRY-02：騎兵在泥沼中不再被封鎖，改為 50% 移速緩速（突圍 slow_immune 亦不免除）
	if active_statuses.has("corrupt_mire") and _owner_is_cavalry():
		slow_mult = minf(slow_mult, 0.5)
	var mult: float = slow_mult
	if active_statuses.has("haste"):
		mult *= 1.25
	if active_statuses.has("cavalry_haste"):
		var ch_bonus: float = clampf(float(active_statuses["cavalry_haste"].get("intensity", 0.50)), 0.05, 1.50)
		mult *= (1.0 + ch_bonus)
	if active_statuses.has("spitter_retreat_haste"):
		var sr_bonus: float = clampf(float(active_statuses["spitter_retreat_haste"].get("intensity", 0.40)), 0.05, 1.50)
		mult *= (1.0 + sr_bonus)
	if active_statuses.has("battle_frenzy"):
		mult *= 1.25
	return maxf(0.2, mult)


## SHIELD-02 腐化光環 DoT（不疊加、同目標僅取當下最強 final_dps，同施加者層數變動可即時更新）
func apply_corrupt_aura_dot(
	tick_dmg: float,
	duration: float,
	applier_node: Node,
	applier_unit_id: String,
	applier_faction: String,
	target_invincible: bool = false
) -> bool:
	if target_invincible or tick_dmg <= 0.0:
		return false
	var dur: float = maxf(0.2, duration)
	if active_statuses.has("corrupt_aura_dot"):
		var existing: Dictionary = active_statuses["corrupt_aura_dot"]
		var prev_node: Variant = existing.get("applier_node", null)
		var prev_alive: bool = (prev_node != null and is_instance_valid(prev_node) and (not prev_node.has_method("is_alive") or prev_node.call("is_alive") == true))
		var same_applier: bool = (prev_node == applier_node)
		var prev_dmg: float = float(existing.get("tick_damage", 0.0))
		if (not prev_alive) or same_applier or tick_dmg >= prev_dmg:
			existing["tick_damage"] = tick_dmg
			existing["remaining"] = dur
			existing["duration"] = dur
			existing["applier_node"] = applier_node
			set_status_applier("corrupt_aura_dot", false, applier_faction, applier_unit_id)
			return true
		return false
	active_statuses["corrupt_aura_dot"] = {
		"remaining": dur,
		"duration": dur,
		"tick_damage": tick_dmg,
		"tick_heal": 0.0,
		"tick_interval": TICK_INTERVAL,
		"tick_acc": 0.0,
		"intensity": 1.0,
		"is_negative": true,
		"applier_node": applier_node,
	}
	set_status_applier("corrupt_aura_dot", false, applier_faction, applier_unit_id)
	status_applied.emit("corrupt_aura_dot", dur)
	return true




## MAGE-01：解析目標是否為坦克與基準 Max HP（主角不算坦且不受 F1 血量滑桿影響；Boss 吃非坦比率）
func _resolve_corrupt_dot_ref() -> Dictionary:
	var p: Node = get_parent()
	if p == null or not is_instance_valid(p):
		return {"max_hp": 100.0, "is_tank": false}
	var ud: Variant = p.get("data")
	if ud is UnitData:
		var udata: UnitData = ud as UnitData
		var is_t: bool = (not udata.is_boss) and bool(udata.is_tank)
		var eff: Variant = p.get("effective_max_hp")
		var ref_hp: float = float(eff) if (eff != null and float(eff) > 0.0) else float(udata.max_hp)
		return {"max_hp": maxf(1.0, ref_hp), "is_tank": is_t}
	# 主角（HeroController）：不算坦，且以 base_max_hp（900）為準，不受 F1 HP 滑桿影響
	var base_hp_v: Variant = p.get("base_max_hp")
	if base_hp_v != null and float(base_hp_v) > 0.0:
		return {"max_hp": float(base_hp_v), "is_tank": false}
	return {"max_hp": _resolve_owner_max_hp(), "is_tank": false}


## MAGE-04：將指定狀態剩餘時間限制在上限內（供索命咒結束時將破甲收斂為 <= 2.0s，不影響更短的狀態）
func cap_status_remaining(status_id: String, max_rem: float) -> void:
	if not active_statuses.has(status_id):
		return
	var entry: Dictionary = active_statuses[status_id]
	var cur: float = float(entry.get("remaining", 0.0))
	if cur > max_rem:
		entry["remaining"] = maxf(0.0, max_rem)
		statuses_changed.emit()


## MAGE-04：計算固定值腐化 DoT 每秒傷害（每層 4.5 × damage_mult / 0.5s = 9 DPS；2 層 18 DPS，全目標一致）
func compute_corrupt_dot_dps(stacks: int, tick_damage: float = CORRUPT_DOT_TICK_DAMAGE, damage_mult: float = CORRUPT_DOT_DAMAGE_MULT) -> float:
	if stacks <= 0:
		return 0.0
	var clamped_st: int = mini(stacks, CORRUPT_DOT_MAX_STACKS)
	return float(clamped_st) * (tick_damage * damage_mult / TICK_INTERVAL)


## MAGE-04 corrupt_dot 統一疊層邏輯（bolt / burst 共用）：每層固定 4.5 × damage_mult / 0.5s、最多 2 層、再命中層數 +1 且持續時間重置為 4.0s（不延長）、不重置 0.5s 跳傷相位
func _apply_corrupt_dot_fixed(
	applier_faction: String,
	applier_unit_id: String,
	applier_node: Variant,
	target_invincible: bool,
	duration: float,
	tick_damage: float,
	damage_mult: float
) -> int:
	if target_invincible:
		return get_corrupt_dot_stack_count(applier_faction)
	var dur: float = maxf(0.1, duration)
	var key: String = applier_faction if not applier_faction.is_empty() else "enemy"
	if not _corrupt_dot_pools.has(key):
		_corrupt_dot_pools[key] = {
			"stacks": [dur],
			"tick_acc": 0.0,
			"tick_damage": tick_damage,
			"damage_mult": damage_mult,
			"applier_faction": key,
			"applier_unit_id": applier_unit_id,
			"applier_node": applier_node,
		}
		set_status_applier("corrupt_dot", false, key, applier_unit_id)
		status_applied.emit("corrupt_dot", dur)
		statuses_changed.emit()
		return 1
	var pool: Dictionary = _corrupt_dot_pools[key]
	var arr: Array = pool["stacks"] as Array
	if arr.is_empty():
		arr.append(dur)
		pool["tick_acc"] = 0.0
	else:
		if arr.size() < CORRUPT_DOT_MAX_STACKS:
			arr.append(dur)
		# 重置現有層持續時間為 dur（不延長、不重置 tick_acc）
		for idx in range(arr.size()):
			arr[idx] = dur
	pool["tick_damage"] = tick_damage
	pool["damage_mult"] = damage_mult
	pool["applier_unit_id"] = applier_unit_id
	pool["applier_node"] = applier_node
	set_status_applier("corrupt_dot", false, key, applier_unit_id)
	statuses_changed.emit()
	return arr.size()


## MAGE-04 corrupt_bolt：疊加／刷新固定值腐化 DoT
func apply_corrupt_dot_bolt(
	applier_faction: String,
	applier_unit_id: String,
	applier_node: Variant = null,
	target_invincible: bool = false,
	duration: float = 4.0,
	tick_damage: float = CORRUPT_DOT_TICK_DAMAGE,
	damage_mult: float = CORRUPT_DOT_DAMAGE_MULT
) -> int:
	return _apply_corrupt_dot_fixed(applier_faction, applier_unit_id, applier_node, target_invincible, duration, tick_damage, damage_mult)


## MAGE-04 corrupt_burst：疊加／刷新固定值腐化 DoT
func apply_corrupt_dot_burst(
	applier_faction: String,
	applier_unit_id: String,
	applier_node: Variant = null,
	target_invincible: bool = false,
	duration: float = 4.0,
	tick_damage: float = CORRUPT_DOT_TICK_DAMAGE,
	damage_mult: float = CORRUPT_DOT_DAMAGE_MULT
) -> int:
	return _apply_corrupt_dot_fixed(applier_faction, applier_unit_id, applier_node, target_invincible, duration, tick_damage, damage_mult)


func get_corrupt_dot_stack_count(faction_filter: String = "") -> int:
	if not faction_filter.is_empty():
		if not _corrupt_dot_pools.has(faction_filter):
			return 0
		var pool: Dictionary = _corrupt_dot_pools[faction_filter]
		return (pool["stacks"] as Array).size()
	var total: int = 0
	for k in _corrupt_dot_pools.keys():
		var pool: Dictionary = _corrupt_dot_pools[k]
		total = maxi(total, (pool["stacks"] as Array).size())
	return total


func get_corrupt_dot_timers(faction_filter: String = "") -> Array[float]:
	var out: Array[float] = []
	var key: String = faction_filter
	if key.is_empty():
		for k in _corrupt_dot_pools.keys():
			key = str(k)
			break
	if key.is_empty() or not _corrupt_dot_pools.has(key):
		return out
	var pool: Dictionary = _corrupt_dot_pools[key]
	for t in (pool["stacks"] as Array):
		out.append(float(t))
	return out


func get_corrupt_dot_tick_acc(faction_filter: String = "") -> float:
	var key: String = faction_filter
	if key.is_empty():
		for k in _corrupt_dot_pools.keys():
			key = str(k)
			break
	if key.is_empty() or not _corrupt_dot_pools.has(key):
		return 0.0
	return float((_corrupt_dot_pools[key] as Dictionary).get("tick_acc", 0.0))


func _tick_corrupt_dot(delta: float) -> void:
	if _corrupt_dot_pools.is_empty():
		return
	var expired_keys: Array[String] = []
	var changed: bool = false
	for k in _corrupt_dot_pools.keys():
		var pool: Dictionary = _corrupt_dot_pools[k]
		var arr: Array = pool["stacks"] as Array
		if arr.is_empty():
			expired_keys.append(str(k))
			continue
		var acc: float = float(pool.get("tick_acc", 0.0)) + delta
		while acc >= TICK_INTERVAL:
			acc -= TICK_INTERVAL
			var st_cnt: int = arr.size()
			if st_cnt > 0:
				var p_td: float = float(pool.get("tick_damage", CORRUPT_DOT_TICK_DAMAGE))
				var p_dm: float = float(pool.get("damage_mult", CORRUPT_DOT_DAMAGE_MULT))
				var tick_dmg: float = compute_corrupt_dot_dps(st_cnt, p_td, p_dm) * TICK_INTERVAL
				if tick_dmg > 0.0:
					# 施法者死後 DoT 仍持續，透過 is_instance_valid 安全處理歸屬
					var a_node: Variant = pool.get("applier_node", null)
					if a_node != null and not is_instance_valid(a_node):
						pool["applier_node"] = null
					set_status_applier("corrupt_dot", false, str(pool.get("applier_faction", k)), str(pool.get("applier_unit_id", "enemy_mage")))
					dot_tick.emit("corrupt_dot", tick_dmg)
		pool["tick_acc"] = acc
		# 遞減各層計時；過期移除（若 slot 0 過期則 slot 1 自動遞補成第 1 層）
		var i: int = arr.size() - 1
		while i >= 0:
			var rem: float = float(arr[i]) - delta
			if rem <= 0.0:
				arr.remove_at(i)
				changed = true
			else:
				arr[i] = rem
			i -= 1
		if arr.is_empty():
			expired_keys.append(str(k))
	for ek in expired_keys:
		_corrupt_dot_pools.erase(ek)
		changed = true
	if changed:
		if _corrupt_dot_pools.is_empty():
			status_removed.emit("corrupt_dot")
		statuses_changed.emit()


## MAGE-01/02 腐化泥沼：AI -40% 移速、-30% 攻速且封鎖新起位移技；主角 -20% 移速、不吃減攻速且可翻滾；Boss 免疫
func apply_corrupt_mire(duration: float = 0.25, is_hero: bool = false, is_boss: bool = false, target_invincible: bool = false, ai_atk_slow: float = 0.30, linger_duration: float = CORRUPT_MIRE_LINGER_DURATION) -> bool:
	if is_boss or target_invincible:
		return false
	var slow_val: float = 0.20 if is_hero else 0.40
	var applied: bool = apply_status("corrupt_mire", maxf(0.15, duration), 0.0, slow_val, target_invincible)
	if active_statuses.has("corrupt_mire"):
		var entry: Dictionary = active_statuses["corrupt_mire"]
		var atk_slow_val: float = 0.0 if is_hero else clampf(ai_atk_slow, 0.0, 0.90)
		entry["atk_slow"] = maxf(float(entry.get("atk_slow", 0.0)), atk_slow_val)
		# AI 離開泥沼或泥沼消失後，移速與攻速減緩持續 linger_duration 秒；只刷新、取最強、不疊加。
		# 主角沿用原本規則；位移技鎖定只由區內的 corrupt_mire 提供。
		if not is_hero and linger_duration > 0.0:
			if apply_status("corrupt_mire_linger", linger_duration, 0.0, float(entry.get("intensity", slow_val)), target_invincible):
				var linger: Dictionary = active_statuses["corrupt_mire_linger"]
				linger["atk_slow"] = maxf(float(linger.get("atk_slow", 0.0)), float(entry.get("atk_slow", 0.0)))
	return applied


## v3.4：corrupt_mire 全域移除「禁止位移技／起跳」限制，一律回傳 false
func is_movement_skill_locked() -> bool:
	return false


## 白絲黏液池壓制閃避（供 HeroController.try_dodge 查詢）
func is_dodge_suppressed() -> bool:
	return active_statuses.has("slime_snare")


## 攻速倍率：冰緩 -25%（遞減半效時 -12.5%）、腐化泥沼 AI -30%（取最強來源不疊加）、加速 +25%、戰場號令 +25%
func get_attack_speed_multiplier() -> float:
	var slow_mult: float = 1.0
	if active_statuses.has("chill"):
		var chill_scale: float = float(active_statuses["chill"]["intensity"])
		slow_mult = minf(slow_mult, 1.0 - 0.25 * chill_scale)
	for mire_id in ["corrupt_mire", "corrupt_mire_linger"]:
		if active_statuses.has(mire_id):
			var mire_atk_slow: float = clampf(float(active_statuses[mire_id].get("atk_slow", 0.0)), 0.0, 0.90)
			if mire_atk_slow > 0.0:
				slow_mult = minf(slow_mult, 1.0 - mire_atk_slow)
	var mult: float = slow_mult
	if active_statuses.has("haste"):
		mult *= 1.25
	if active_statuses.has("battle_frenzy"):
		mult *= 1.25
	return maxf(0.25, mult)


## 輸出傷害倍率：增幅（友軍 +20% / 腐化 +25%）、毒弱化（降攻 -15%）
func get_damage_dealt_multiplier() -> float:
	var mult: float = 1.0
	if active_statuses.has("empower"):
		mult *= (1.0 + empower_bonus)
	if active_statuses.has("poison_weaken"):
		mult *= 0.85
	return mult


## 承受傷害易傷倍率：燃燒易傷 +15%、毒弱化降防 +15%、脆化 +15%、鍊金脆弱 +20%、聖焰破甲 +25%
func get_vulnerability_multiplier() -> float:
	var mult: float = 1.0
	if active_statuses.has("burn"):
		mult *= 1.15
	if active_statuses.has("poison_weaken"):
		mult *= 1.15
	if active_statuses.has("brittle"):
		mult *= 1.15
	if active_statuses.has("alchemy_vulnerable"):
		mult *= 1.20
	# 破甲易傷（聖焰破甲 armor_break 與 腐化破甲 corrupt_armor_break）：取最強來源，不疊加
	var ab_bonus: float = 0.0
	if active_statuses.has("armor_break"):
		ab_bonus = maxf(ab_bonus, 0.25)
	if active_statuses.has("corrupt_armor_break"):
		var cab_val: float = clampf(float(active_statuses["corrupt_armor_break"].get("intensity", 0.25)), 0.0, 2.0)
		ab_bonus = maxf(ab_bonus, cab_val)
	if ab_bonus > 0.0:
		mult *= (1.0 + ab_bonus)
	if active_statuses.has("special_parry_vuln"):
		var pv_bonus: float = clampf(float(active_statuses["special_parry_vuln"].get("intensity", 0.30)), 0.0, 2.0)
		mult *= (1.0 + pv_bonus)
	return mult


## 承受傷害減傷倍率：冰霜護甲 30%、教士減傷罩 30%、聖域減傷 25%（孤軍 37.5%）
func get_reduction_multiplier() -> float:
	var mult: float = 1.0
	if active_statuses.has("frost_armor"):
		mult *= 0.70
	if active_statuses.has("cleric_shield"):
		var c_int: float = clampf(float(active_statuses["cleric_shield"]["intensity"]), 0.1, 2.0)
		mult *= maxf(0.2, 1.0 - 0.30 * c_int)
	if active_statuses.has("sanctuary_guard"):
		var s_int: float = clampf(float(active_statuses["sanctuary_guard"]["intensity"]), 0.1, 2.0)
		mult *= maxf(0.2, 1.0 - 0.25 * s_int)
	return mult


## 承受傷害總倍率：ignore_reduction = true（真實衝擊傷，如煉獄崩解 3.2x）時忽略減傷，保留易傷增幅
## MAGE-03：若目標受 corrupt_armor_break 破甲且未被同級或更高 armor_break 覆蓋，回傳其實際易傷加成（預設 0.25）
func get_corrupt_armor_break_bonus() -> float:
	if not active_statuses.has("corrupt_armor_break"):
		return 0.0
	var cab_val: float = clampf(float(active_statuses["corrupt_armor_break"].get("intensity", 0.25)), 0.0, 2.0)
	if active_statuses.has("armor_break") and cab_val <= 0.25:
		return 0.0
	return cab_val


func get_damage_taken_multiplier(ignore_reduction: bool = false) -> float:
	var vuln: float = get_vulnerability_multiplier()
	if ignore_reduction:
		return vuln
	return vuln * get_reduction_multiplier()


func has_anti_light_knockback() -> bool:
	return active_statuses.has("sanctuary_guard")


func get_active_status_summary() -> String:
	var parts: Array[String] = []
	for status_id in active_statuses.keys():
		var entry: Dictionary = active_statuses[status_id]
		var rem: float = float(entry["remaining"])
		var st_cnt: int = int(entry.get("stacks", 0))
		if st_cnt > 0:
			parts.append("%s×%d(%.1fs)" % [status_id, st_cnt, rem])
		else:
			parts.append("%s(%.1fs)" % [status_id, rem])
	for sid in ["stone_break_hot", "stone_explode_dot"]:
		var arr: Array = independent_stacks.get(sid, []) as Array
		if not arr.is_empty():
			var max_rem: float = 0.0
			for v in arr:
				max_rem = maxf(max_rem, float(v))
			var label: String = "破石HoT" if sid == "stone_break_hot" else "爆石DoT"
			parts.append("%s×%d(%.1fs)" % [label, arr.size(), max_rem])
	if alchemy_reaction_cooldown > 0.0:
		parts.append("鍊金CD(%.1fs)" % alchemy_reaction_cooldown)
	return "None" if parts.is_empty() else ", ".join(parts)


## 臨時狀態疊色提示（供主角與所有 AI 單位共用，不覆寫原始立繪材質；待 docs/vfx_todo.md 補齊正式特效後可替換）
## 無任何狀態時回傳 Color.WHITE 自動還原。
func get_temporary_modulate_tint() -> Color:
	var has_indep_hot: bool = get_independent_stack_count("stone_break_hot") > 0
	var has_indep_dot: bool = get_independent_stack_count("stone_explode_dot") > 0
	if active_statuses.is_empty() and not has_indep_hot and not has_indep_dot:
		return Color.WHITE
	# 優先權：硬控場（冰凍／暈眩） > 持續負面（燃燒／中毒／冰緩） > 增益（冰霜護甲／恢復／加速／增幅）
	if active_statuses.has("freeze"):
		return Color(0.55, 0.85, 1.30, 1.0)
	if active_statuses.has("stun"):
		return Color(1.20, 1.12, 0.68, 1.0)
	if active_statuses.has("burn") and active_statuses.has("chill"):
		# 敵方允許冰火共存時取柔和橘紫混合色
		return Color(1.12, 0.78, 0.92, 1.0)
	if active_statuses.has("burn") or active_statuses.has("ember"):
		return Color(1.28, 0.72, 0.55, 1.0)
	if active_statuses.has("corrupt_lingering"):
		return Color(0.92, 0.52, 1.26, 1.0)
	if active_statuses.has("holy_flame_dot") or active_statuses.has("armor_break"):
		return Color(1.26, 1.14, 0.64, 1.0)
	if active_statuses.has("alchemy_vulnerable"):
		return Color(1.26, 0.62, 0.92, 1.0)
	if active_statuses.has("brittle"):
		return Color(1.18, 0.70, 1.18, 1.0)
	if active_statuses.has("poison") or active_statuses.has("poison_weaken"):
		return Color(0.88, 0.65, 1.20, 1.0)
	if active_statuses.has("chill"):
		return Color(0.72, 0.90, 1.22, 1.0)
	if active_statuses.has("slow_40"):
		return Color(0.78, 0.86, 1.12, 1.0)
	if active_statuses.has("black_powder"):
		return Color(0.68, 0.62, 0.56, 1.0)
	if active_statuses.has("pierce_mark"):
		var pm_stacks: int = get_status_stacks("pierce_mark")
		return Color(1.32, 0.68, 0.84, 1.0) if pm_stacks >= 3 else Color(1.16, 0.82, 0.96, 1.0)
	if active_statuses.has("frost_armor"):
		return Color(0.82, 1.06, 1.25, 1.0)
	if active_statuses.has("cleric_shield") or active_statuses.has("sanctuary_guard"):
		return Color(1.16, 1.12, 0.86, 1.0)
	if active_statuses.has("regen_aura") or active_statuses.has("potion_hot") or active_statuses.has("antidote_hot"):
		return Color(0.82, 1.18, 0.85, 1.0)
	if active_statuses.has("haste"):
		return Color(1.18, 1.15, 0.82, 1.0)
	if active_statuses.has("slime_snare"):
		return Color(0.92, 0.96, 1.05, 1.0)
	if has_indep_dot:
		return Color(1.26, 0.62, 0.62, 1.0)
	if has_indep_hot:
		return Color(0.78, 1.24, 0.88, 1.0)
	if active_statuses.has("empower"):
		return Color(1.22, 0.88, 0.75, 1.0)
	return Color.WHITE


func _process_periodic_ticks() -> void:
	# 複製鍵值避免回呼中移除狀態導致迭代異常
	for status_id in active_statuses.keys():
		if not active_statuses.has(status_id):
			continue
		var entry: Dictionary = active_statuses[status_id]
		var t_int: float = float(entry.get("tick_interval", TICK_INTERVAL))
		if t_int > TICK_INTERVAL + 0.01:
			var acc: float = float(entry.get("tick_acc", 0.0)) + TICK_INTERVAL
			if acc + 0.001 < t_int:
				entry["tick_acc"] = acc
				continue
			entry["tick_acc"] = maxf(0.0, acc - t_int)
		var dmg: float = float(entry["tick_damage"])
		var heal: float = float(entry["tick_heal"])
		if dmg > 0.0:
			dot_tick.emit(status_id as String, dmg)
		if heal > 0.0:
			hot_tick.emit(status_id as String, heal)
