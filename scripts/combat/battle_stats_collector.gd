class_name BattleStatsCollector
extends Node
## M-D 戰後結算統計資料收集層（INF-09）
## - 監聽 GameEvents 並累計單場 DPS、主角承傷、反制成功次數、敲石數、擊殺數與通關時間
## - 本階段僅收集與匯出結構化統計字典（get_snapshot），暫不實作未定案之評級公式與結算 UI

const COUNTER_KEYWORDS: Array[String] = [
	"PARRY", "PERFECT GUARD", "PERFECT PARRY", "DEFLECT", "看破", "FORESIGHT",
]

var is_active: bool = false
var elapsed_sec: float = 0.0
var hero_total_damage: float = 0.0
var minion_total_damage: float = 0.0
var hero_damage_taken: float = 0.0
var counter_success_count: int = 0
var stones_broken_count: int = 0
var enemies_killed_count: int = 0
var outcome: String = "IDLE"
var last_snapshot: Dictionary = {}


func _ready() -> void:
	GameEvents.battle_started.connect(_on_battle_started)
	GameEvents.battle_cleared.connect(_on_battle_cleared)
	GameEvents.counter_triggered.connect(_on_counter_triggered)
	GameEvents.unit_died.connect(_on_unit_died)
	GameEvents.victory_triggered.connect(func() -> void: finalize("VICTORY"))
	GameEvents.defeat_triggered.connect(func() -> void: finalize("DEFEAT"))


func _process(delta: float) -> void:
	if is_active:
		elapsed_sec += delta


func _on_battle_started(_enemy_total: int) -> void:
	reset_run()
	is_active = true
	outcome = "IN_PROGRESS"


func _on_battle_cleared() -> void:
	is_active = false


func reset_run() -> void:
	elapsed_sec = 0.0
	hero_total_damage = 0.0
	minion_total_damage = 0.0
	hero_damage_taken = 0.0
	counter_success_count = 0
	stones_broken_count = 0
	enemies_killed_count = 0
	outcome = "IDLE"


func record_damage_dealt(amount: float, by_hero: bool) -> void:
	if not is_active or amount <= 0.0:
		return
	if by_hero:
		hero_total_damage += amount
	else:
		minion_total_damage += amount


func record_hero_damage_taken(amount: float) -> void:
	if not is_active or amount <= 0.0:
		return
	hero_damage_taken += amount


func record_stone_broken() -> void:
	if not is_active:
		return
	stones_broken_count += 1


func _on_counter_triggered(counter_type: String, _world_pos: Vector3) -> void:
	if not is_active:
		return
	var upper: String = counter_type.to_upper()
	for kw in COUNTER_KEYWORDS:
		if upper.contains(kw):
			counter_success_count += 1
			return


func _on_unit_died(_unit: Node3D, faction: String, _unit_id: String) -> void:
	if not is_active:
		return
	if faction == "enemy":
		enemies_killed_count += 1


func get_snapshot() -> Dictionary:
	var dur: float = maxf(elapsed_sec, 0.001)
	# 首領模式下直接對齊 boss_telemetry 的精準數值（單一資料來源）
	var h_dmg: float = hero_total_damage
	var m_dmg: float = minion_total_damage
	var h_taken: float = hero_damage_taken
	var stones: int = stones_broken_count
	if ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.boss_telemetry != null:
		var bt: BossModeTelemetry = ArenaManager.boss_telemetry
		if bt.hero_boss_damage > 0.0 or bt.minion_boss_damage > 0.0:
			h_dmg = maxf(h_dmg, bt.hero_boss_damage)
			m_dmg = maxf(m_dmg, bt.minion_boss_damage)
		h_taken = maxf(h_taken, bt.hero_damage_taken)
		stones = maxi(stones, bt.stones_broken_by_hero + bt.stones_broken_by_minion)
	return {
		"outcome": outcome,
		"elapsed_sec": snappedf(elapsed_sec, 0.01),
		"hero_total_damage": snappedf(h_dmg, 0.01),
		"minion_total_damage": snappedf(m_dmg, 0.01),
		"hero_dps": snappedf(h_dmg / dur, 0.01),
		"minion_dps": snappedf(m_dmg / dur, 0.01),
		"hero_damage_taken": snappedf(h_taken, 0.01),
		"counter_success_count": counter_success_count,
		"stones_broken_count": stones,
		"enemies_killed_count": enemies_killed_count,
	}


func finalize(p_outcome: String) -> Dictionary:
	if not is_active and outcome in ["VICTORY", "DEFEAT"]:
		return last_snapshot
	is_active = false
	outcome = p_outcome
	last_snapshot = get_snapshot()
	GameEvents.battle_stats_finalized.emit(last_snapshot)
	print("[BattleStats] outcome=%s time=%.2fs hero_dmg=%.1f(%.1f/s) minion_dmg=%.1f(%.1f/s) dmg_taken=%.1f counters=%d stones=%d kills=%d" % [
		str(last_snapshot["outcome"]),
		float(last_snapshot["elapsed_sec"]),
		float(last_snapshot["hero_total_damage"]),
		float(last_snapshot["hero_dps"]),
		float(last_snapshot["minion_total_damage"]),
		float(last_snapshot["minion_dps"]),
		float(last_snapshot["hero_damage_taken"]),
		int(last_snapshot["counter_success_count"]),
		int(last_snapshot["stones_broken_count"]),
		int(last_snapshot["enemies_killed_count"]),
	])
	return last_snapshot
