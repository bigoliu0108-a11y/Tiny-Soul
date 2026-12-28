extends Node
## 競技場管理單例 (Autoload: ArenaManager)
## 負責 12 兵種三列陣型生成（前排 → 中排 → 後排，東西間距 20m、同列間隔 1.5m）、
## 一鍵開始／一鍵清除、空場練招防呆與勝負判定（對齊企劃書 3.1 / 6.1 / 6.2 / 8.1 節）。

enum ArenaState {
	IDLE,
	EMPTY_PRACTICE,
	IN_BATTLE,
	VICTORY,
	DEFEAT,
}

signal placement_mode_changed(unit_id: String)
signal hp_multipliers_changed()

const MINION_UNIT_IDS: Array[String] = ["ally_spearman", "ally_archer", "enemy_villager", "enemy_plant"]
const SPECIAL_UNIT_IDS: Array[String] = ["ally_shield", "ally_cavalry", "ally_assassin", "enemy_shield", "enemy_lancer", "enemy_mage", "enemy_wolf"]
const BOSS_UNIT_IDS: Array[String] = ["boss_warden"]

## 物理碰撞等級：玩家 (4) > 首領 (3) > 特種兵 (2) > 小兵 (1)
const COLLISION_TIER_MINION: int = 1
const COLLISION_TIER_SPECIAL: int = 2
const COLLISION_TIER_BOSS: int = 3
const COLLISION_TIER_PLAYER: int = 4

const ARENA_SIZE: float = 40.0
const ARENA_HALF_EXTENT: float = 20.0
const WEST_SPAWN_X: float = -10.0  # 英雄出生點（西側）
const EAST_SPAWN_X: float = 10.0   # 敵側基準（東西前排實距 20.0m，符合 18m～22m 規範）
const UNIT_SPACING: float = 1.5    # 同列間隔 1.5m

const UNIT_SCENE_PATH: String = "res://scenes/ai/ai_unit.tscn"
const UNIT_RESOURCE_PATHS: Dictionary = {
	"ally_spearman":  "res://resources/units/ally_spearman.tres",
	"ally_archer":    "res://resources/units/ally_archer.tres",
	"ally_shield":    "res://resources/units/ally_shield.tres",
	"ally_cavalry":   "res://resources/units/ally_cavalry.tres",
	"ally_assassin":  "res://resources/units/ally_assassin.tres",
	"enemy_villager": "res://resources/units/enemy_villager.tres",
	"enemy_plant":    "res://resources/units/enemy_plant.tres",
	"enemy_shield":   "res://resources/units/enemy_shield.tres",
	"enemy_lancer":   "res://resources/units/enemy_lancer.tres",
	"enemy_mage":     "res://resources/units/enemy_mage.tres",
	"enemy_wolf":     "res://resources/units/enemy_wolf.tres",
	"boss_warden":    "res://resources/units/boss_warden.tres",
}

var state: ArenaState = ArenaState.IDLE
var arena_root: Node3D = null
var hero: Node3D = null
var active_boss: Variant = null
var active_allies: Array = []
var active_enemies: Array = []
var initial_enemy_count: int = 0

## 四類單位獨立血量倍率（預設 1.0 = 100%，由測試面板 25%～500% 拉桿即時調整）
var minion_hp_mult: float = 1.0
var special_hp_mult: float = 1.0
var boss_hp_mult: float = 1.0
var player_hp_mult: float = 1.0

## 自走棋式單點放置模式（非空字串代表正處於點擊草地生成單隻單位模式）
var placement_unit_id: String = ""

var _unit_scene: PackedScene = null
var _unit_data_cache: Dictionary = {}


func _ready() -> void:
	_preload_unit_catalog()


func _preload_unit_catalog() -> void:
	_unit_scene = load(UNIT_SCENE_PATH) as PackedScene
	_unit_data_cache.clear()
	for uid in UNIT_RESOURCE_PATHS.keys():
		var res: UnitData = load(UNIT_RESOURCE_PATHS[uid] as String) as UnitData
		if res != null:
			_unit_data_cache[uid] = res


func register_arena(root: Node3D) -> void:
	arena_root = root
	state = ArenaState.IDLE
	initial_enemy_count = 0
	active_boss = null
	active_allies.clear()
	active_enemies.clear()


func register_hero(hero_node: Node3D) -> void:
	hero = hero_node
	GameEvents.hero_registered.emit(hero_node)


func get_hero_spawn_position() -> Vector3:
	return Vector3(WEST_SPAWN_X, 0.0, 0.0)


func get_unit_data(unit_id: String) -> UnitData:
	return _unit_data_cache.get(unit_id, null) as UnitData


func get_unit_hp_category(unit_id: String) -> String:
	if unit_id in BOSS_UNIT_IDS:
		return "boss"
	if unit_id in MINION_UNIT_IDS:
		return "minion"
	return "special"


func get_hp_multiplier_for_unit(unit_id: String) -> float:
	match get_unit_hp_category(unit_id):
		"minion":
			return minion_hp_mult
		"boss":
			return boss_hp_mult
		_:
			return special_hp_mult


## 取得單位之物理碰撞等級（玩家 4 > 首領 3 > 特種兵 2 > 小兵 1）
func get_unit_collision_tier(unit: Variant) -> int:
	if unit == null or not is_instance_valid(unit):
		return COLLISION_TIER_MINION
	if unit == hero:
		return COLLISION_TIER_PLAYER
	var tier_prop: Variant = unit.get("collision_tier")
	if tier_prop != null and int(tier_prop) > 0:
		return int(tier_prop)
	var ud: Variant = unit.get("data")
	if ud is UnitData:
		var udata: UnitData = ud as UnitData
		if udata.collision_tier > 0:
			return udata.collision_tier
		match get_unit_hp_category(udata.unit_id):
			"boss":
				return COLLISION_TIER_BOSS
			"minion":
				return COLLISION_TIER_MINION
			_:
				return COLLISION_TIER_SPECIAL
	return COLLISION_TIER_MINION


## 依物理碰撞等級結算推擠與擠開（高壓低擠開至兩側、同級實體互相碰撞推開、低撞高不可穿透）
## 回傳 {"pushed_lower": Array, "hit_same_tier": Array, "blocked_by_higher": Array}
func resolve_tier_push(
	mover: CharacterBody3D,
	move_dir_hint: Vector3 = Vector3.ZERO,
	is_charging: bool = false
) -> Dictionary:
	var result: Dictionary = {
		"pushed_lower": [],
		"hit_same_tier": [],
		"blocked_by_higher": [],
	}
	if mover == null or not is_instance_valid(mover) or mover.is_queued_for_deletion():
		return result

	var mover_tier: int = get_unit_collision_tier(mover)
	var mover_r_v: Variant = mover.get("collision_radius")
	var mover_r: float = float(mover_r_v) if mover_r_v != null else (0.45 if mover == hero else 0.35)
	var fwd := Vector3(move_dir_hint.x, 0.0, move_dir_hint.z)
	var has_fwd: bool = fwd.length_squared() > 0.0025
	if has_fwd:
		fwd = fwd.normalized()

	var candidates: Array = []
	if is_instance_valid(hero) and hero != mover:
		candidates.append(hero)
	for u in active_allies:
		if u != null and u != mover and is_instance_valid(u):
			candidates.append(u)
	for u in active_enemies:
		if u != null and u != mover and is_instance_valid(u):
			candidates.append(u)

	for other_var in candidates:
		if not (other_var is Node3D):
			continue
		var other: Node3D = other_var as Node3D
		if other.is_queued_for_deletion():
			continue
		if other.has_method("is_alive") and not bool(other.call("is_alive")):
			continue
		if other == hero and int(other.get("current_state")) == 8:
			continue
		# 主角閃避翻滾或無敵突進斬期間不與其他單位互擠
		if other == hero and (int(other.get("current_state")) == 3 or (other.has_method("is_ignoring_unit_collision") and bool(other.call("is_ignoring_unit_collision")))):
			continue

		var other_r_v: Variant = other.get("collision_radius")
		var other_r: float = float(other_r_v) if other_r_v != null else (0.45 if other == hero else 0.35)
		var min_dist: float = mover_r + other_r
		var diff := Vector3(other.global_position.x - mover.global_position.x, 0.0, other.global_position.z - mover.global_position.z)
		var dist_sq: float = diff.length_squared()
		if dist_sq >= min_dist * min_dist:
			continue

		var dist: float = sqrt(dist_sq)
		var overlap: float = min_dist - dist
		var n_dir: Vector3
		if dist > 0.001:
			n_dir = diff / dist
		else:
			var ang: float = float((mover.get_instance_id() ^ other.get_instance_id()) % 360) * PI / 180.0
			n_dir = Vector3(cos(ang), 0.0, sin(ang))

		var other_tier: int = get_unit_collision_tier(other)

		if mover_tier > other_tier:
			# 高優先級擠過／往兩側推開低優先級單位（自身不受阻擋）
			var push_dir: Vector3 = n_dir
			if has_fwd:
				var perp := Vector3(-fwd.z, 0.0, fwd.x)
				var side_dot: float = diff.dot(perp)
				var side: float = 1.0 if side_dot > 0.02 else (-1.0 if side_dot < -0.02 else (1.0 if (other.get_instance_id() % 2 == 0) else -1.0))
				push_dir = (perp * side * 0.78 + n_dir * 0.22).normalized()
			var push_amt: float = overlap + (0.08 if is_charging else 0.04)
			other.global_position = _clamp_to_arena(other.global_position + push_dir * push_amt, other_r)
			(result["pushed_lower"] as Array).append(other)
		elif mover_tier == other_tier:
			# 同等級：維持實體碰撞（衝鋒中給予些微慣性推擠且不強制中斷）
			if is_charging:
				var push_dir: Vector3 = n_dir
				if has_fwd:
					var perp := Vector3(-fwd.z, 0.0, fwd.x)
					var side: float = 1.0 if diff.dot(perp) >= 0.0 else -1.0
					push_dir = (perp * side * 0.55 + n_dir * 0.45).normalized()
				other.global_position = _clamp_to_arena(other.global_position + push_dir * (overlap * 0.75), other_r)
				mover.global_position = _clamp_to_arena(mover.global_position - n_dir * (overlap * 0.25), mover_r)
			else:
				other.global_position = _clamp_to_arena(other.global_position + n_dir * (overlap * 0.50), other_r)
				mover.global_position = _clamp_to_arena(mover.global_position - n_dir * (overlap * 0.50), mover_r)
			(result["hit_same_tier"] as Array).append(other)
		else:
			# 低撞高：不可穿透，將移動者推離高等級單位前方
			mover.global_position = _clamp_to_arena(mover.global_position - n_dir * (overlap + 0.02), mover_r)
			(result["blocked_by_higher"] as Array).append(other)

	mover.global_position = _clamp_to_arena(mover.global_position, mover_r)
	return result


func _clamp_to_arena(pos: Vector3, radius: float) -> Vector3:
	var lim: float = ARENA_HALF_EXTENT - maxf(0.35, radius)
	return Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))


## 即時更新指定類別之血量倍率，並同步縮放場上已存在單位（或玩家）的 Max HP / 當前 HP / 20% 暈眩門檻
func set_hp_multiplier(category: String, mult: float) -> void:
	var clamped: float = clampf(mult, 0.25, 5.0)
	match category:
		"minion":
			minion_hp_mult = clamped
		"special":
			special_hp_mult = clamped
		"boss":
			boss_hp_mult = clamped
		"player":
			player_hp_mult = clamped
			if is_instance_valid(hero) and hero.has_method("apply_hp_multiplier"):
				hero.call("apply_hp_multiplier", clamped)
			hp_multipliers_changed.emit()
			return

	for unit in active_allies + active_enemies:
		if unit == null or not is_instance_valid(unit):
			continue
		var ud: Variant = unit.get("data")
		if ud is UnitData and get_unit_hp_category((ud as UnitData).unit_id) == category:
			if unit.has_method("apply_hp_multiplier"):
				unit.call("apply_hp_multiplier", clamped)
	hp_multipliers_changed.emit()


## 自走棋式單點放置模式控制
func set_placement_unit(unit_id: String) -> void:
	if unit_id.is_empty() or not _unit_data_cache.has(unit_id):
		placement_unit_id = ""
	else:
		placement_unit_id = unit_id
	placement_mode_changed.emit(placement_unit_id)


func clear_placement_mode() -> void:
	if not placement_unit_id.is_empty():
		placement_unit_id = ""
		placement_mode_changed.emit("")


func is_placement_mode_active() -> bool:
	return not placement_unit_id.is_empty()


## 點擊草地任意位置單獨生成 1 隻指定單位（直接套用目前血量倍率）
func spawn_single_unit_at(unit_id: String, world_pos: Vector3) -> Node3D:
	if arena_root == null or _unit_scene == null or not _unit_data_cache.has(unit_id):
		return null
	var ud: UnitData = _unit_data_cache[unit_id] as UnitData
	var clamped_pos := Vector3(
		clampf(world_pos.x, -ARENA_HALF_EXTENT + 1.0, ARENA_HALF_EXTENT - 1.0),
		0.0,
		clampf(world_pos.z, -ARENA_HALF_EXTENT + 1.0, ARENA_HALF_EXTENT - 1.0)
	)
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if inst.has_method("setup"):
		inst.call("setup", ud)
	arena_root.add_child(inst)
	inst.global_position = clamped_pos
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst
	# 單點放置敵人時自動進入戰鬥判定狀態；僅放置我方則維持空場練招不誤跳勝利
	if ud.faction == "enemy":
		initial_enemy_count += 1
		if state == ArenaState.IDLE or state == ArenaState.EMPTY_PRACTICE or state == ArenaState.VICTORY:
			state = ArenaState.IN_BATTLE
	elif state == ArenaState.IDLE:
		state = ArenaState.EMPTY_PRACTICE
	return inst


func is_in_combat() -> bool:
	return state == ArenaState.IN_BATTLE or state == ArenaState.EMPTY_PRACTICE


## 一鍵開始：清空殘留物 → 重置主角滿血/滿耐/3瓶藥並歸位 → 依三列陣型生成雙方部隊
func start_battle(ally_counts: Dictionary = {}, enemy_counts: Dictionary = {}) -> void:
	_clear_units_and_fx()

	if is_instance_valid(hero):
		hero.global_position = get_hero_spawn_position()
		if hero.has_method("reset_for_battle"):
			hero.call("reset_for_battle")

	_spawn_faction_formation("ally", ally_counts)
	_spawn_faction_formation("enemy", enemy_counts)

	initial_enemy_count = active_enemies.size()
	if initial_enemy_count > 0:
		state = ArenaState.IN_BATTLE
	else:
		# 空場練招模式：敵方總數 == 0 時絕不誤跳勝利（企劃書 8.1 節）
		state = ArenaState.EMPTY_PRACTICE

	GameEvents.battle_started.emit(initial_enemy_count)


## 一鍵清除：清除全部 AI 單位與殘留投射物／紅圈，重置主角狀態（3/3 藥劑）
func clear_arena() -> void:
	_clear_units_and_fx()
	if is_instance_valid(hero):
		hero.global_position = get_hero_spawn_position()
	state = ArenaState.IDLE
	GameEvents.battle_cleared.emit()


func _clear_units_and_fx() -> void:
	for unit in active_allies:
		if is_instance_valid(unit):
			unit.queue_free()
	for unit in active_enemies:
		if is_instance_valid(unit):
			unit.queue_free()
	active_allies.clear()
	active_enemies.clear()
	active_boss = null
	initial_enemy_count = 0

	if arena_root != null and arena_root.get_tree() != null:
		for fx in arena_root.get_tree().get_nodes_in_group("arena_transient_fx"):
			if is_instance_valid(fx):
				fx.queue_free()


## 依「前排 → 中排 → 後排」分三列生成（東西前排間距 20m，同列間隔 1.5m）
func _spawn_faction_formation(faction: String, counts: Dictionary) -> void:
	if arena_root == null or _unit_scene == null:
		return

	var rows: Dictionary = {"front": [], "mid": [], "back": []}
	for uid in counts.keys():
		var n: int = maxi(0, int(counts[uid]))
		if n <= 0 or not _unit_data_cache.has(uid):
			continue
		var ud: UnitData = _unit_data_cache[uid] as UnitData
		if ud.faction != faction:
			continue
		var row_key: String = ud.formation_row if rows.has(ud.formation_row) else "front"
		for _i in range(n):
			(rows[row_key] as Array).append(ud)

	# 西側我方：前 -8.5 / 中 -10.5 / 後 -12.5；東側敵方：前 +11.5 / 中 +13.5 / 後 +15.5（前排相距 20.0m）
	var row_x: Dictionary = (
		{"front": -8.5, "mid": -10.5, "back": -12.5}
		if faction == "ally"
		else {"front": 11.5, "mid": 13.5, "back": 15.5}
	)

	for row_key in ["front", "mid", "back"]:
		var list: Array = rows[row_key] as Array
		if list.is_empty():
			continue
		var base_x: float = float(row_x[row_key])
		var has_boss: bool = false
		for ud in list:
			if (ud as UnitData).is_boss:
				has_boss = true
				break
		var spacing: float = 2.2 if has_boss else UNIT_SPACING
		var total_span: float = float(list.size() - 1) * spacing
		var start_z: float = -total_span * 0.5

		for idx in range(list.size()):
			var ud: UnitData = list[idx] as UnitData
			var spawn_pos := Vector3(
				clampf(base_x, -ARENA_HALF_EXTENT + 1.2, ARENA_HALF_EXTENT - 1.2),
				0.0,
				clampf(start_z + float(idx) * spacing, -ARENA_HALF_EXTENT + 1.2, ARENA_HALF_EXTENT - 1.2)
			)
			_spawn_single_unit(ud, spawn_pos)


func _spawn_single_unit(ud: UnitData, pos: Vector3) -> void:
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return
	if inst.has_method("setup"):
		inst.call("setup", ud)
	arena_root.add_child(inst)
	inst.global_position = pos
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst


func register_unit(unit: Node3D, faction: String, unit_id: String) -> void:
	if faction == "ally":
		if not active_allies.has(unit):
			active_allies.append(unit)
	elif faction == "enemy":
		if not active_enemies.has(unit):
			active_enemies.append(unit)
	GameEvents.unit_spawned.emit(unit, faction, unit_id)


func notify_unit_died(unit: Node3D, faction: String, unit_id: String) -> void:
	if faction == "ally":
		active_allies.erase(unit)
	elif faction == "enemy":
		active_enemies.erase(unit)
	if unit == active_boss:
		active_boss = null
	GameEvents.unit_died.emit(unit, faction, unit_id)
	check_battle_outcome()


func notify_hero_died() -> void:
	if state == ArenaState.DEFEAT or state == ArenaState.VICTORY:
		return
	state = ArenaState.DEFEAT
	GameEvents.defeat_triggered.emit()


func check_battle_outcome() -> void:
	if state != ArenaState.IN_BATTLE:
		return
	# 勝利條件：開戰時敵方配置總數 > 0 且場上敵軍全滅（空場練招不誤跳勝利）
	if initial_enemy_count > 0 and get_alive_enemy_count() == 0:
		state = ArenaState.VICTORY
		GameEvents.victory_triggered.emit()


func get_alive_ally_count() -> int:
	return _count_alive(active_allies)


func get_alive_enemy_count() -> int:
	return _count_alive(active_enemies)


## Phase 2 絕對命令廣播接口（對齊企劃書 2.2 / 6.2 節）
func apply_rts_command_to_allies(
	command_type: String,
	origin: Vector3,
	radius: float,
	duration: float = 8.0
) -> void:
	var radius_sq: float = radius * radius
	for ally in active_allies:
		if not is_instance_valid(ally):
			continue
		if ally.global_position.distance_squared_to(origin) <= radius_sq:
			if ally.has_method("apply_rts_command"):
				ally.call("apply_rts_command", command_type, duration)
	GameEvents.rts_command_issued.emit(command_type, origin, radius, duration)


func _count_alive(units: Array) -> int:
	var count: int = 0
	for unit in units:
		if unit != null and is_instance_valid(unit) and not unit.is_queued_for_deletion():
			if unit.has_method("is_alive") and not bool(unit.call("is_alive")):
				continue
			count += 1
	return count
