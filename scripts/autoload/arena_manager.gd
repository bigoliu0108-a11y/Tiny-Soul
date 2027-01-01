extends Node
## 競技場管理單例 (Autoload: ArenaManager)
## 負責三種測試模式（陣列配置 / 木頭人 / MOBA 自動出兵）、12 兵種三列陣型生成、
## 特種兵空投（豁免 MOBA 上限）、13 單位獨立 HP/ATK 調整閥、全域時間閥與勝負判定。

enum ArenaState {
	IDLE,
	EMPTY_PRACTICE,
	IN_BATTLE,
	VICTORY,
	DEFEAT,
}

enum TestMode {
	FORMATION,  # 陣列配置模式（保留原有 12 兵種三列配置 + 自走棋單點放置）
	DUMMY,      # 木頭人模式（敵方原地站樁不移動、不反擊，血量歸零自動回滿）
	MOBA,       # MOBA 模式（每 20s 雙方自動出兵推進交戰，單邊常規兵上限 50 隻，特種空投豁免）
	BOSS,       # 首領模式（WL6-1：開場石怪首領，僅我方定時刷兵，敵方不出小兵）
	GAUNTLET,   # Demo 10 關測試闖關模式（1～10 關＋敵方人類軍＋CSV Telemetry v1.1）
}

signal placement_mode_changed(unit_id: String)
signal hp_multipliers_changed()
signal unit_multipliers_changed()
signal test_mode_changed(mode: int)
signal debug_time_scale_changed(scale: float)
signal moba_wave_updated(wave_num: int, countdown: float, ally_reg: int, ally_spec: int, enemy_reg: int, enemy_spec: int)
signal boss_mode_wave_updated(wave_num: int, countdown: float, ally_alive: int, alive_cap: int)
signal boss_mode_summary_ready(summary_text: String, csv_path: String)
signal boss_mode_config_changed()
signal csv_battle_log_toggled(enabled: bool)
signal csv_battle_log_written(path: String)
signal gauntlet_stage_updated(stage_num: int, status_text: String)
signal gauntlet_csv_written(csv_path: String)
signal formation_csv_written(csv_path: String)

## 10 關測試闖關模式點數規則：槍／弓 1 點；盾／騎／刺／聖焰法師 3 點
const GAUNTLET_UNIT_POINTS: Dictionary = {
	"ally_spearman": 1,
	"ally_archer": 1,
	"ally_shield": 3,
	"ally_cavalry": 3,
	"ally_assassin": 3,
	"ally_holy_mage": 3,
}

## 10 關預設配置（嚴格對齊 Demo 10 關定案表）
const GAUNTLET_STAGES: Array[Dictionary] = [
	{
		"stage": 1, "title": "第 1 關｜孤身熱身", "enemy_is_human": false,
		"enemy_waves": [{"enemy_villager": 6, "enemy_plant": 2}], "enemy_wave_interval": 0.0,
		"ally": {}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 2, "title": "第 2 關｜基礎協同", "enemy_is_human": false,
		"enemy_waves": [{"enemy_villager": 8, "enemy_plant": 2}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 4, "ally_archer": 2}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 3, "title": "第 3 關｜破盾初試", "enemy_is_human": false,
		"enemy_waves": [{"enemy_villager": 6, "enemy_shield": 1}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 4, "ally_archer": 2}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 4, "title": "第 4 關｜人類鏡像", "enemy_is_human": true,
		"enemy_waves": [{"ally_spearman": 4, "ally_archer": 2, "ally_cavalry": 1}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 4, "ally_archer": 2, "ally_cavalry": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 5, "title": "第 5 關｜貫穿與破坦", "enemy_is_human": false,
		"enemy_waves": [{"enemy_villager": 6, "enemy_lancer": 1, "enemy_mage": 1}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 3, "ally_archer": 2, "ally_shield": 1, "ally_assassin": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 6, "title": "第 6 關｜狼群突襲", "enemy_is_human": false,
		"enemy_waves": [{"enemy_villager": 8, "enemy_plant": 3, "enemy_wolf": 2, "enemy_mage": 1}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 5, "ally_archer": 3, "ally_shield": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 7, "title": "第 7 關｜人類精銳陣", "enemy_is_human": true,
		"enemy_waves": [{"ally_shield": 1, "ally_holy_mage": 1, "ally_assassin": 1, "ally_archer": 4}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 4, "ally_archer": 2, "ally_shield": 1, "ally_cavalry": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 8, "title": "第 8 關｜腐化守將", "enemy_is_human": false,
		"enemy_waves": [{"boss_warden": 1, "enemy_villager": 6}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 6, "ally_archer": 2, "ally_shield": 1, "ally_holy_mage": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 9, "title": "第 9 關｜人類三波攻堅", "enemy_is_human": true,
		"enemy_waves": [
			{"ally_spearman": 6, "ally_archer": 2, "ally_shield": 1},
			{"ally_spearman": 6, "ally_archer": 2, "ally_cavalry": 1},
			{"ally_spearman": 6, "ally_archer": 2, "ally_holy_mage": 1},
		],
		"enemy_wave_interval": 30.0,
		"ally": {"ally_spearman": 3, "ally_archer": 2, "ally_shield": 1}, "ally_wave_interval": 0.0, "ally_unit_cap": 0,
	},
	{
		"stage": 10, "title": "第 10 關｜石泥巨人決戰", "enemy_is_human": false,
		"enemy_waves": [{"boss_stone_slime": 1}], "enemy_wave_interval": 0.0,
		"ally": {"ally_spearman": 3, "ally_archer": 2}, "ally_wave_interval": 25.0, "ally_unit_cap": 10,
	},
]

const MINION_UNIT_IDS: Array[String] = ["ally_spearman", "ally_archer", "enemy_villager", "enemy_plant"]
const SPECIAL_UNIT_IDS: Array[String] = ["ally_shield", "ally_cavalry", "ally_assassin", "ally_holy_mage", "enemy_shield", "enemy_lancer", "enemy_mage", "enemy_wolf"]
const BOSS_UNIT_IDS: Array[String] = ["boss_warden", "boss_stone_slime"]

const ALL_TUNABLE_UNIT_IDS: Array[String] = [
	"player",
	"ally_spearman",
	"ally_archer",
	"ally_shield",
	"ally_cavalry",
	"ally_assassin",
	"ally_holy_mage",
	"enemy_villager",
	"enemy_plant",
	"enemy_shield",
	"enemy_lancer",
	"enemy_mage",
	"enemy_wolf",
	"boss_warden",
	"boss_stone_slime",
]

## 物理碰撞等級：玩家 (4) > 首領 (3) > 特種兵 (2) > 小兵 (1)
const COLLISION_TIER_MINION: int = 1
const COLLISION_TIER_SPECIAL: int = 2
const COLLISION_TIER_BOSS: int = 3
const COLLISION_TIER_PLAYER: int = 4

const ARENA_SIZE: float = 40.0
const ARENA_HALF_EXTENT: float = 20.0
## 橢圓皇家競技場長短半軸（數學邊界：(x/a)^2 + (z/b)^2 <= 1）
const ARENA_OVAL_A: float = 19.0   # 東西長半軸（總寬 38.0m）
const ARENA_OVAL_B: float = 11.0   # 南北短半軸（總深 22.0m）
## 三大入口出生點（含充分緩衝距離，確保任何單位與 4.0x 首領絕不踩牆或卡門楣）
const BOSS_GATE_SPAWN: Vector3 = Vector3(0.0, 0.0, -7.8)     # 12 點鐘首領大閘門（距北牆 3.2m 緩衝）
const ALLY_GATE_SPAWN: Vector3 = Vector3(-16.0, 0.0, 0.0)    # 9 點鐘我方出口（距西牆 3.0m 緩衝）
const ENEMY_GATE_SPAWN: Vector3 = Vector3(16.0, 0.0, 0.0)    # 3 點鐘敵方出口（距東牆 3.0m 緩衝）
const WEST_SPAWN_X: float = -10.5  # 英雄出生點（西側出口前方）
const EAST_SPAWN_X: float = 10.0   # 敵側基準
const UNIT_SPACING: float = 1.5    # 同列間隔 1.5m
const ENEMY_HUMAN_PREFIX: String = "enemy_human_"  # FORM-HUMAN-01 陣列模式敵方人類軍 key 前綴

const UNIT_SCENE_PATH: String = "res://scenes/ai/ai_unit.tscn"
const UNIT_RESOURCE_PATHS: Dictionary = {
	"ally_spearman":  "res://resources/units/ally_spearman.tres",
	"ally_archer":    "res://resources/units/ally_archer.tres",
	"ally_shield":    "res://resources/units/ally_shield.tres",
	"ally_cavalry":   "res://resources/units/ally_cavalry.tres",
	"ally_assassin":  "res://resources/units/ally_assassin.tres",
	"ally_holy_mage": "res://resources/units/ally_holy_mage.tres",
	"enemy_villager": "res://resources/units/enemy_villager.tres",
	"enemy_plant":    "res://resources/units/enemy_plant.tres",
	"enemy_shield":   "res://resources/units/enemy_shield.tres",
	"enemy_lancer":   "res://resources/units/enemy_lancer.tres",
	"enemy_mage":     "res://resources/units/enemy_mage.tres",
	"enemy_wolf":       "res://resources/units/enemy_wolf.tres",
	"boss_warden":      "res://resources/units/boss_warden.tres",
	"boss_stone_slime": "res://resources/units/boss_stone_slime.tres",
}

## Debug Window 特種兵空投預設（手動生成之特種兵標記 is_special_unit = true，不計入 MOBA 50 隻上限）
const SPECIAL_DROP_PRESETS: Dictionary = {
	"drop_ally_heavy_shield": {
		"preset_id": "drop_ally_heavy_shield",
		"template_id": "ally_shield",
		"display_name": "藍甲重盾衛",
		"faction": "ally",
		"hp_scale": 1.40,
		"atk_scale": 1.05,
		"visual_scale": 1.22,
		"tint": Color(0.50, 0.78, 1.32, 1.0),
		"collision_tier": 2,
		"is_healer": false,
	},
	"drop_ally_elite_lancer": {
		"preset_id": "drop_ally_elite_lancer",
		"template_id": "ally_spearman",
		"display_name": "精銳長槍兵",
		"faction": "ally",
		"hp_scale": 1.50,
		"atk_scale": 1.55,
		"visual_scale": 1.20,
		"tint": Color(0.75, 1.18, 1.35, 1.0),
		"collision_tier": 2,
		"is_healer": false,
	},
	"drop_ally_priest": {
		"preset_id": "drop_ally_priest",
		"template_id": "ally_archer",
		"display_name": "治療牧師",
		"faction": "ally",
		"hp_scale": 1.35,
		"atk_scale": 1.00,
		"visual_scale": 1.15,
		"tint": Color(0.65, 1.35, 0.85, 1.0),
		"collision_tier": 2,
		"is_healer": true,
	},
	"drop_ally_holy_mage": {
		"preset_id": "drop_ally_holy_mage",
		"template_id": "ally_holy_mage",
		"display_name": "聖焰法師",
		"faction": "ally",
		"hp_scale": 1.00,
		"atk_scale": 1.00,
		"visual_scale": 1.08,
		"tint": Color(1.0, 1.0, 1.0, 1.0),
		"collision_tier": 2,
		"is_healer": false,
	},
	"drop_enemy_heavy_axe": {
		"preset_id": "drop_enemy_heavy_axe",
		"template_id": "enemy_lancer",
		"display_name": "腐化重斧兵",
		"faction": "enemy",
		"hp_scale": 1.45,
		"atk_scale": 1.45,
		"visual_scale": 1.28,
		"tint": Color(1.38, 0.44, 0.44, 1.0),
		"collision_tier": 2,
		"is_healer": false,
	},
	"drop_enemy_thrower": {
		"preset_id": "drop_enemy_thrower",
		"template_id": "enemy_mage",
		"display_name": "腐化投手",
		"faction": "enemy",
		"hp_scale": 1.25,
		"atk_scale": 1.25,
		"visual_scale": 1.20,
		"tint": Color(1.08, 0.56, 1.38, 1.0),
		"collision_tier": 2,
		"is_healer": false,
	},
	"drop_enemy_boss": {
		"preset_id": "drop_enemy_boss",
		"template_id": "boss_warden",
		"display_name": "腐化巨獸首領",
		"faction": "enemy",
		"hp_scale": 1.00,
		"atk_scale": 1.00,
		"visual_scale": 1.06,
		"tint": Color(1.04, 0.92, 1.12, 1.0),
		"collision_tier": 3,
		"is_healer": false,
	},
	"drop_enemy_stone_slime": {
		"preset_id": "drop_enemy_stone_slime",
		"template_id": "boss_stone_slime",
		"display_name": "石怪／黏液巨人",
		"faction": "enemy",
		"hp_scale": 1.00,
		"atk_scale": 1.00,
		"visual_scale": 1.00,
		"tint": Color(1.0, 1.0, 1.0, 1.0),
		"collision_tier": 3,
		"is_healer": false,
	},
}

## MOBA 自動出兵設定（@export 可調；每 20s 我方 5 槍 + 1 弓 vs 敵方 8 村 + 1 植，單邊常規兵上限 50 隻）
@export var moba_wave_interval: float = 20.0
@export var max_moba_units_per_team: int = 50

## === WL6 首領模式可開關／可調參數（全部 @export，不影響 MOBA 模式）===
@export_group("Boss Mode (WL6-1~WL6-5)")
@export var boss_wave_enabled: bool = true
@export var boss_wave_interval: float = 25.0
@export var boss_wave_composition: Dictionary = {"ally_spearman": 3, "ally_archer": 2}
@export var boss_wave_first_delay: float = 0.0
@export var boss_wave_alive_cap: int = 10
@export var boss_wave_on_phase_change: bool = true

@export var boss_hero_focus: bool = true
@export var boss_swarm_radius: float = 4.0
@export var boss_swarm_threshold: int = 4
@export var boss_swarm_switch_min_duration: float = 3.0

@export var ally_target_stones: bool = true
@export var ally_archer_stone_range: float = 9.5
@export var ally_spearman_stone_range: float = 2.5

@export var ally_spread_vs_boss: bool = true
@export var ally_boss_aoe_dodge: float = 0.5  # < 0 代表使用各單位原始 aoe_dodge_chance

@export var ally_ooc_regen: bool = false
@export var ally_ooc_regen_delay: float = 3.0
@export var ally_ooc_regen_rate: float = 0.015
@export var boss_aoe_vs_minion_mult: float = 1.0

var boss_wave_timer: float = 0.0
var boss_wave_number: int = 0
var boss_wave_first_spawned: bool = false
var boss_mode_paused: bool = false
var current_boss_scenario: String = "S4"
var boss_telemetry: BossModeTelemetry = BossModeTelemetry.new()
var last_boss_summary_text: String = ""
var last_boss_csv_path: String = ""
var _boss_hud_emit_accum: float = 0.0

## 一般戰鬥 CSV 日誌匯出開關（預設關閉，勾選後於場次結束寫入 user://battle_logs/battle_history.csv）
@export var csv_battle_log_enabled: bool = false
var last_general_csv_path: String = ""
var _gen_log_active: bool = false
var _gen_log_elapsed: float = 0.0
var _gen_log_damage_dealt: float = 0.0
var _gen_log_damage_taken: float = 0.0
var _gen_log_prev_hero_hp: float = -1.0

var state: ArenaState = ArenaState.IDLE
var test_mode: TestMode = TestMode.FORMATION
var arena_root: Node3D = null
var hero: Node3D = null
var active_boss: Variant = null
var active_allies: Array = []
var active_enemies: Array = []
var initial_enemy_count: int = 0

## MOBA 模式波次運行狀態（計時乘算 Engine.time_scale）
var moba_wave_timer: float = 0.0
var moba_wave_number: int = 0
var moba_paused: bool = false

## 木頭人模式開關（預設 true：原地站樁不移動、不反擊）
var dummy_passive_enabled: bool = true

## 全域時間閥（10% ~ 200%，step 10%，預設 70% = 0.7x；退出 RTS 0.1x 時還原至此值而非寫死 1.0）
const DEFAULT_TIME_SCALE: float = 0.7
var debug_time_scale: float = DEFAULT_TIME_SCALE

## 13 單位獨立血量／傷害／移動速度倍率（25% ~ 300%，step 25%，由基準值單次乘算不覆蓋）
var unit_hp_multipliers: Dictionary = {}
var unit_atk_multipliers: Dictionary = {}
var unit_spd_multipliers: Dictionary = {}

## 保留舊版 4 類欄位供相容查詢（隨 player 同步）
var minion_hp_mult: float = 1.0
var special_hp_mult: float = 1.0
var boss_hp_mult: float = 1.0
var player_hp_mult: float = 1.0

## 自走棋式單點放置模式（非空字串代表正處於點擊草地生成單隻單位模式）
var placement_unit_id: String = ""
## UI-PAD-01 v2：FormationController 狀態與週期出兵波次執行器
var formation_mode: String = "formation"
var formation_preset_name: String = ""
var formation_cheats_enabled: bool = false
var formation_wave_interval: float = 20.0
var formation_wave_count: int = 3
var last_formation_lineup: Dictionary = {}
var last_formation_options: Dictionary = {}
var _periodic_waves_remaining: int = 0
var _periodic_wave_timer: float = 0.0
var _periodic_ally_counts: Dictionary = {}
var _periodic_enemy_counts: Dictionary = {}

## Demo 10 關測試闖關模式設定與運行狀態
@export var p2_reinforce_delay_sec: float = 0.0
var ignore_hero_death: bool = false
var current_gauntlet_stage: int = 1
var gauntlet_custom_ally_counts: Dictionary = {}
var gauntlet_is_custom_lineup: bool = false
const STAGE_TELEMETRY_SCRIPT: Script = preload("res://scripts/combat/arena_stage_telemetry.gd")
var stage_telemetry = STAGE_TELEMETRY_SCRIPT.new()
## FORM-LOG-01：陣列模式遙測輸出路徑（寫出後供 UI 顯示）
var last_formation_csv_path: String = ""
var last_gauntlet_csv_path: String = ""
var _gauntlet_enemy_waves_spawned: int = 0
var _gauntlet_enemy_wave_timer: float = 0.0
var _gauntlet_ally_wave_num: int = 0
var _gauntlet_ally_wave_timer: float = 0.0
var _gauntlet_p2_triggered: bool = false
var _gauntlet_p2_pending: bool = false
var _gauntlet_p2_delay_timer: float = 0.0
var _gauntlet_hero_dead: bool = false
var _gauntlet_hud_accum: float = 0.0

const BATTLE_STATS_SCRIPT: Script = preload("res://scripts/combat/battle_stats_collector.gd")
var battle_stats: Node = null
var _unit_scene: PackedScene = null
var _unit_data_cache: Dictionary = {}
var _moba_hud_emit_accum: float = 0.0


func _ready() -> void:
	_init_unit_multipliers()
	_preload_unit_catalog()
	battle_stats = BATTLE_STATS_SCRIPT.new() as Node
	battle_stats.name = "BattleStatsCollector"
	add_child(battle_stats)
	Engine.time_scale = debug_time_scale
	GameEvents.damage_number_requested.connect(_on_general_damage_number)
	GameEvents.hero_hp_changed.connect(_on_general_hero_hp_changed)


func _init_unit_multipliers() -> void:
	unit_hp_multipliers.clear()
	unit_atk_multipliers.clear()
	unit_spd_multipliers.clear()
	for uid in ALL_TUNABLE_UNIT_IDS:
		unit_hp_multipliers[uid] = 1.0
		unit_atk_multipliers[uid] = 1.0
		unit_spd_multipliers[uid] = 1.0


func _preload_unit_catalog() -> void:
	_unit_scene = load(UNIT_SCENE_PATH) as PackedScene
	_unit_data_cache.clear()
	for uid in UNIT_RESOURCE_PATHS.keys():
		var res: UnitData = load(UNIT_RESOURCE_PATHS[uid] as String) as UnitData
		if res != null:
			_unit_data_cache[uid] = res


func _process(delta: float) -> void:
	if state != ArenaState.IN_BATTLE:
		return
	if _gen_log_active:
		_gen_log_elapsed += delta
	if test_mode == TestMode.MOBA:
		# MOBA 波次間隔乘算 Engine.time_scale（Godot _process 的 delta 已乘算 time_scale）
		if not moba_paused:
			moba_wave_timer -= delta
			if moba_wave_timer <= 0.0:
				_spawn_moba_wave()
				moba_wave_timer = moba_wave_interval

		_moba_hud_emit_accum += delta
		if _moba_hud_emit_accum >= 0.10 or moba_paused:
			_moba_hud_emit_accum = 0.0
			_emit_moba_status()
	elif test_mode == TestMode.BOSS:
		_process_boss_mode(delta)
	elif test_mode == TestMode.GAUNTLET:
		_process_gauntlet_mode(delta)
	elif test_mode == TestMode.FORMATION:
		if _formation_telemetry_running():
			stage_telemetry.tick(delta, _is_hero_within_3m_of_enemy())
		if _periodic_waves_remaining > 0 and state == ArenaState.IN_BATTLE:
			_periodic_wave_timer -= delta
			if _periodic_wave_timer <= 0.0:
				_periodic_waves_remaining -= 1
				_periodic_wave_timer = formation_wave_interval
				_spawn_faction_formation("ally", _periodic_ally_counts)
				var extra_e: int = _spawn_faction_formation("enemy", _periodic_enemy_counts)
				initial_enemy_count += extra_e


func _process_boss_mode(delta: float) -> void:
	# 記錄首領目標佔比與主角在首領 3m 內之輸出時間比（WL6-6 / WL6-7）
	var boss_has_tgt: bool = false
	var boss_tgt_hero: bool = false
	var hero_within_3m: bool = false
	if active_boss != null and is_instance_valid(active_boss) and not active_boss.get("is_dead"):
		boss_telemetry.update_boss_current_hp(float(active_boss.get("current_hp")))
		var bt: Variant = active_boss.get("current_target")
		if bt != null and is_instance_valid(bt):
			boss_has_tgt = true
			boss_tgt_hero = (bt == hero)
		if is_instance_valid(hero) and int(hero.get("current_state")) != 8:
			var bpos: Vector3 = (active_boss as Node3D).global_position
			var hpos: Vector3 = hero.global_position
			var br: float = float(active_boss.get("collision_radius")) if active_boss.get("collision_radius") != null else 1.45
			var hr: float = float(hero.get("collision_radius")) if hero.get("collision_radius") != null else 0.45
			var net_d: float = maxf(0.0, Vector2(hpos.x - bpos.x, hpos.z - bpos.z).length() - br - hr)
			hero_within_3m = net_d <= 3.0
	boss_telemetry.tick(delta, boss_tgt_hero, boss_has_tgt, hero_within_3m)

	# 僅在首領與主角皆存活且啟用定時刷兵時推進波次計時
	var boss_alive: bool = active_boss != null and is_instance_valid(active_boss) and not active_boss.get("is_dead")
	var hero_alive: bool = is_instance_valid(hero) and int(hero.get("current_state")) != 8
	if boss_alive and hero_alive and not boss_mode_paused and boss_wave_enabled:
		if not boss_wave_first_spawned:
			boss_wave_timer -= delta
			if boss_wave_timer <= 0.0:
				boss_wave_first_spawned = true
				_spawn_boss_mode_wave(false)
				boss_wave_timer = boss_wave_interval
		else:
			boss_wave_timer -= delta
			if boss_wave_timer <= 0.0:
				_spawn_boss_mode_wave(false)
				boss_wave_timer = boss_wave_interval

	_boss_hud_emit_accum += delta
	if _boss_hud_emit_accum >= 0.10 or boss_mode_paused:
		_boss_hud_emit_accum = 0.0
		_emit_boss_mode_status()


func register_arena(root: Node3D) -> void:
	arena_root = root
	state = ArenaState.IDLE
	test_mode = TestMode.FORMATION
	initial_enemy_count = 0
	moba_wave_timer = 0.0
	moba_wave_number = 0
	moba_paused = false
	active_boss = null
	active_allies.clear()
	active_enemies.clear()


func register_hero(hero_node: Node3D) -> void:
	hero = hero_node
	GameEvents.hero_registered.emit(hero_node)


func get_hero_spawn_position() -> Vector3:
	return clamp_to_arena_oval(Vector3(WEST_SPAWN_X, 0.0, 0.0), 1.0)


## 共用可行走邊界內縮常數（供 MAGE-01 閃現、CAVALRY-01 v2 衝鋒／擊退、SPITTER-01 v2 擊退共用）
const UNIT_WALL_INSET: float = 0.35

## 共用邊界夾制函式（內縮 0.35m，防高速位移與擊退出界穿牆）
func clamp_to_walkable_oval(pos: Vector3, inset: float = UNIT_WALL_INSET) -> Vector3:
	return clamp_to_arena_oval(pos, inset)

## 數學橢圓邊界約束：(x / (a - margin))^2 + (z / (b - margin))^2 <= 1.0
func clamp_to_arena_oval(pos: Vector3, margin: float = 0.8) -> Vector3:
	var ea: float = maxf(2.0, ARENA_OVAL_A - margin)
	var eb: float = maxf(2.0, ARENA_OVAL_B - margin)
	var nx: float = pos.x / ea
	var nz: float = pos.z / eb
	var r2: float = nx * nx + nz * nz
	if r2 <= 1.0:
		return Vector3(pos.x, 0.0, pos.z)
	var inv_r: float = 1.0 / sqrt(r2)
	return Vector3(pos.x * inv_r, 0.0, pos.z * inv_r)


func is_inside_arena_oval(pos: Vector3, margin: float = 0.0) -> bool:
	var ea: float = maxf(2.0, ARENA_OVAL_A - margin)
	var eb: float = maxf(2.0, ARENA_OVAL_B - margin)
	var nx: float = pos.x / ea
	var nz: float = pos.z / eb
	return (nx * nx + nz * nz) <= 1.0


func get_unit_data(unit_id: String) -> UnitData:
	return _unit_data_cache.get(unit_id, null) as UnitData


func get_unit_hp_category(unit_id: String) -> String:
	if unit_id == "player":
		return "player"
	if unit_id in BOSS_UNIT_IDS:
		return "boss"
	if unit_id in MINION_UNIT_IDS:
		return "minion"
	return "special"


func get_hp_multiplier_for_unit(unit_id: String) -> float:
	return float(unit_hp_multipliers.get(unit_id, 1.0))


func get_atk_multiplier_for_unit(unit_id: String) -> float:
	return float(unit_atk_multipliers.get(unit_id, 1.0))


func get_spd_multiplier_for_unit(unit_id: String) -> float:
	return float(unit_spd_multipliers.get(unit_id, 1.0))


## 全域時間閥設定（10% ~ 200%，固定 5% 一格；不影響 RTS 0.1x 覆寫與 Unscaled 真實時間視窗）
func set_debug_time_scale(scale: float) -> void:
	var step_idx: int = int(round(clampf(scale, 0.10, 2.00) * 20.0))
	debug_time_scale = clampf(float(step_idx) * 0.05, 0.10, 2.00)
	var in_rts: bool = is_instance_valid(hero) and hero.get("is_rts_mode") == true
	if not in_rts:
		Engine.time_scale = debug_time_scale
	debug_time_scale_changed.emit(debug_time_scale)


## 五種測試模式切換（乾淨重置所有單位、暫態特效、波次與英雄狀態避免殘留）
func set_test_mode(mode: int) -> void:
	if test_mode == TestMode.GAUNTLET and state == ArenaState.IN_BATTLE and stage_telemetry.active:
		_finalize_gauntlet_telemetry("ABORT")
	_finalize_formation_telemetry("ABORT")
	_cancel_gauntlet_p2_pending()
	clear_placement_mode()
	_clear_units_and_fx()
	test_mode = clampi(mode, 0, 4) as TestMode
	moba_wave_number = 0
	moba_wave_timer = 0.0
	moba_paused = false
	boss_wave_number = 0
	boss_wave_timer = 0.0
	boss_wave_first_spawned = false
	boss_mode_paused = false
	boss_telemetry.active = false

	if is_instance_valid(hero):
		if test_mode != TestMode.DUMMY:
			hero.set("debug_infinite_stamina", false)
			hero.set("debug_no_cooldown", false)
		hero.global_position = get_hero_spawn_position()
		if hero.has_method("reset_for_battle"):
			hero.call("reset_for_battle")

	GameEvents.battle_cleared.emit()

	match test_mode:
		TestMode.DUMMY:
			state = ArenaState.EMPTY_PRACTICE
			spawn_default_dummy_pack()
		TestMode.MOBA:
			state = ArenaState.IN_BATTLE
			_spawn_moba_wave()
			moba_wave_timer = moba_wave_interval
			_emit_moba_status()
			GameEvents.battle_started.emit(0)
		TestMode.BOSS:
			_start_boss_mode_battle()
		TestMode.GAUNTLET:
			start_gauntlet_stage(current_gauntlet_stage, gauntlet_custom_ally_counts, gauntlet_is_custom_lineup)
		TestMode.FORMATION:
			state = ArenaState.IDLE

	test_mode_changed.emit(int(test_mode))


func get_test_mode_name(mode: int = -1) -> String:
	var m: int = int(test_mode) if mode < 0 else mode
	match m:
		TestMode.DUMMY:
			return "木頭人模式"
		TestMode.MOBA:
			return "MOBA 模式"
		TestMode.BOSS:
			return "首領模式 (%s)" % current_boss_scenario
		TestMode.GAUNTLET:
			return "Demo 闖關 (第 %d 關)" % current_gauntlet_stage
		_:
			return "陣列配置"


## 木頭人模式：開關原地站樁（不移動、不反擊）與自動滿血重置
func set_dummy_passive(passive: bool) -> void:
	dummy_passive_enabled = passive
	for unit in active_enemies:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.has_method("set_dummy_mode"):
			unit.call("set_dummy_mode", passive, test_mode == TestMode.DUMMY)


## 生成木頭人預設陣列（1 首領木樁 + 3 聚怪小兵木樁 + 1 菁英盾兵木樁）
func spawn_default_dummy_pack() -> void:
	if arena_root == null or _unit_scene == null:
		return
	var hero_pos: Vector3 = hero.global_position if is_instance_valid(hero) else get_hero_spawn_position()
	var base_x: float = clampf(hero_pos.x + 6.5, -14.0, 12.0)
	_spawn_dummy_unit("boss_warden", Vector3(base_x + 2.0, 0.0, 0.0))
	_spawn_dummy_unit("enemy_villager", Vector3(base_x - 0.5, 0.0, -3.6))
	_spawn_dummy_unit("enemy_villager", Vector3(base_x + 0.8, 0.0, -2.8))
	_spawn_dummy_unit("enemy_villager", Vector3(base_x - 0.4, 0.0, -1.9))
	_spawn_dummy_unit("enemy_shield", Vector3(base_x + 0.6, 0.0, 3.2))


func spawn_dummy_unit_near_hero(unit_id: String, count: int = 1) -> void:
	if arena_root == null or _unit_scene == null or not _unit_data_cache.has(unit_id):
		return
	var hero_pos: Vector3 = hero.global_position if is_instance_valid(hero) else Vector3.ZERO
	var start_z: float = -float(count - 1) * 0.75
	for i in range(maxi(1, count)):
		var pos := Vector3(
			clampf(hero_pos.x + 5.5 + randf_range(-0.6, 0.8), -ARENA_HALF_EXTENT + 1.5, ARENA_HALF_EXTENT - 1.5),
			0.0,
			clampf(hero_pos.z + start_z + float(i) * 1.5, -ARENA_HALF_EXTENT + 1.5, ARENA_HALF_EXTENT - 1.5)
		)
		_spawn_dummy_unit(unit_id, pos)


func _spawn_dummy_unit(unit_id: String, pos: Vector3) -> Node3D:
	if arena_root == null or _unit_scene == null or not _unit_data_cache.has(unit_id):
		return null
	var ud: UnitData = _unit_data_cache[unit_id] as UnitData
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if inst.has_method("setup"):
		inst.call("setup", ud)
	if inst.has_method("set_dummy_mode"):
		inst.call("set_dummy_mode", dummy_passive_enabled, true)
	arena_root.add_child(inst)
	inst.global_position = _clamp_to_arena(pos, ud.collision_radius + 0.5)
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst
	return inst


## MOBA 模式：手動觸發下一波／暫停／清場並重置波次
func set_moba_paused(paused: bool) -> void:
	moba_paused = paused
	_emit_moba_status()


func force_next_moba_wave() -> void:
	if test_mode != TestMode.MOBA:
		return
	if state != ArenaState.IN_BATTLE:
		state = ArenaState.IN_BATTLE
	_spawn_moba_wave()
	moba_wave_timer = moba_wave_interval
	_emit_moba_status()


## 一鍵清場／重置波次（依當前模式乾淨重建）
func clear_units_and_reset_waves() -> void:
	_finalize_formation_telemetry("ABORT")
	clear_placement_mode()
	_clear_units_and_fx()
	moba_wave_number = 0
	moba_wave_timer = 0.0
	if is_instance_valid(hero):
		hero.global_position = get_hero_spawn_position()
		if hero.has_method("reset_for_battle"):
			hero.call("reset_for_battle")
	GameEvents.battle_cleared.emit()

	match test_mode:
		TestMode.MOBA:
			state = ArenaState.IN_BATTLE
			_spawn_moba_wave()
			moba_wave_timer = moba_wave_interval
			_emit_moba_status()
		TestMode.DUMMY:
			state = ArenaState.EMPTY_PRACTICE
			spawn_default_dummy_pack()
		TestMode.FORMATION:
			state = ArenaState.IDLE


## 統計單邊常規兵數量（嚴格排除手動空投之特種兵 is_special_unit == true）
func get_moba_regular_count(faction: String) -> int:
	var arr: Array = active_allies if faction == "ally" else active_enemies
	var count: int = 0
	for unit in arr:
		if unit == null or not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		if unit.has_method("is_alive") and unit.call("is_alive") != true:
			continue
		if unit.get("is_special_unit") == true:
			continue
		count += 1
	return count


func get_special_drop_count(faction: String) -> int:
	var arr: Array = active_allies if faction == "ally" else active_enemies
	var count: int = 0
	for unit in arr:
		if unit == null or not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		if unit.has_method("is_alive") and unit.call("is_alive") != true:
			continue
		if unit.get("is_special_unit") == true:
			count += 1
	return count


func _spawn_moba_wave() -> void:
	if arena_root == null or _unit_scene == null:
		return
	moba_wave_number += 1

	# 我方波次：5 名長槍兵 + 1 名弓箭手（若常規兵達上限 50 則暫緩我方出兵）
	var ally_reg: int = get_moba_regular_count("ally")
	var ally_budget: int = maxi(0, max_moba_units_per_team - ally_reg)
	if ally_budget > 0:
		var ally_queue: Array[String] = [
			"ally_spearman", "ally_spearman", "ally_spearman", "ally_spearman", "ally_spearman",
			"ally_archer",
		]
		var to_spawn: int = mini(ally_budget, ally_queue.size())
		for i in range(to_spawn):
			var uid: String = ally_queue[i]
			var ud: UnitData = get_unit_data(uid)
			if ud == null:
				continue
			var is_back: bool = (uid == "ally_archer")
			var sx: float = ALLY_GATE_SPAWN.x - 0.8 if is_back else (ALLY_GATE_SPAWN.x + 1.0)
			var sz: float = 0.0 if is_back else (-2.4 + float(i) * 1.2)
			_spawn_single_unit(ud, clamp_to_arena_oval(Vector3(sx, 0.0, sz), 1.1))

	# 敵方波次：8 名腐化村民 + 1 名腐化植物（從 3 點鐘敵方拱門湧出）
	var enemy_reg: int = get_moba_regular_count("enemy")
	var enemy_budget: int = maxi(0, max_moba_units_per_team - enemy_reg)
	if enemy_budget > 0:
		var enemy_queue: Array[String] = [
			"enemy_villager", "enemy_villager", "enemy_villager", "enemy_villager",
			"enemy_villager", "enemy_villager", "enemy_villager", "enemy_villager",
			"enemy_plant",
		]
		var to_spawn: int = mini(enemy_budget, enemy_queue.size())
		for i in range(to_spawn):
			var uid: String = enemy_queue[i]
			var ud: UnitData = get_unit_data(uid)
			if ud == null:
				continue
			var is_back: bool = (uid == "enemy_plant")
			var row: int = i / 4
			var col: int = i % 4
			var sx: float = ENEMY_GATE_SPAWN.x + 0.6 if is_back else (ENEMY_GATE_SPAWN.x - 1.2 + float(row) * 1.1)
			var sz: float = 0.0 if is_back else (-2.1 + float(col) * 1.4)
			_spawn_single_unit(ud, clamp_to_arena_oval(Vector3(sx, 0.0, sz), 1.1))

	_emit_moba_status()


func _emit_moba_status() -> void:
	moba_wave_updated.emit(
		moba_wave_number,
		maxf(0.0, moba_wave_timer),
		get_moba_regular_count("ally"),
		get_special_drop_count("ally"),
		get_moba_regular_count("enemy"),
		get_special_drop_count("enemy")
	)


## === WL6-1 首領模式：啟動、場景預設、我方定時刷兵、P2 援軍與 Telemetry ===
func apply_boss_scenario(scenario_id: String, restart_if_in_boss_mode: bool = false) -> void:
	current_boss_scenario = scenario_id
	boss_wave_interval = 25.0
	boss_wave_composition = {"ally_spearman": 3, "ally_archer": 2}
	boss_wave_first_delay = 0.0
	boss_wave_alive_cap = 10
	boss_swarm_radius = 4.0
	boss_swarm_threshold = 4
	boss_swarm_switch_min_duration = 3.0
	ally_ooc_regen = false
	boss_aoe_vs_minion_mult = 1.0

	match scenario_id:
		"S0":
			boss_wave_enabled = false
			boss_wave_on_phase_change = false
			boss_hero_focus = false
			ally_target_stones = false
			ally_spread_vs_boss = false
			ally_boss_aoe_dodge = -1.0
		"S1":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = false
			ally_target_stones = false
			ally_spread_vs_boss = false
			ally_boss_aoe_dodge = -1.0
		"S2":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = false
			ally_spread_vs_boss = false
			ally_boss_aoe_dodge = -1.0
		"S3":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = false
			ally_boss_aoe_dodge = -1.0
		"S5":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = true
			ally_boss_aoe_dodge = 0.5
			ally_ooc_regen = true
		"S6":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = true
			ally_boss_aoe_dodge = 0.5
			boss_aoe_vs_minion_mult = 0.5
		"S7_20s":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = true
			ally_boss_aoe_dodge = 0.5
			boss_wave_interval = 20.0
		"S7_30s":
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = true
			ally_boss_aoe_dodge = 0.5
			boss_wave_interval = 30.0
		_:
			current_boss_scenario = "S4"
			boss_wave_enabled = true
			boss_wave_on_phase_change = true
			boss_hero_focus = true
			ally_target_stones = true
			ally_spread_vs_boss = true
			ally_boss_aoe_dodge = 0.5

	boss_mode_config_changed.emit()
	if restart_if_in_boss_mode and test_mode == TestMode.BOSS:
		set_test_mode(TestMode.BOSS)


func get_boss_mode_config_snapshot() -> Dictionary:
	return {
		"boss_wave_enabled": boss_wave_enabled,
		"boss_wave_interval": boss_wave_interval,
		"boss_wave_first_delay": boss_wave_first_delay,
		"boss_wave_alive_cap": boss_wave_alive_cap,
		"boss_wave_on_phase_change": boss_wave_on_phase_change,
		"boss_hero_focus": boss_hero_focus,
		"boss_swarm_radius": boss_swarm_radius,
		"boss_swarm_threshold": boss_swarm_threshold,
		"ally_target_stones": ally_target_stones,
		"ally_spread_vs_boss": ally_spread_vs_boss,
		"ally_boss_aoe_dodge": ally_boss_aoe_dodge,
		"ally_ooc_regen": ally_ooc_regen,
		"boss_aoe_vs_minion_mult": boss_aoe_vs_minion_mult,
	}


func _start_boss_mode_battle() -> void:
	if arena_root == null or _unit_scene == null:
		return
	state = ArenaState.IN_BATTLE
	boss_wave_number = 0
	boss_wave_first_spawned = false
	boss_mode_paused = false
	initial_enemy_count = 1

	var wname: String = "unknown"
	if is_instance_valid(hero):
		var aw: Variant = hero.get("active_weapon")
		if aw != null and aw.get("data") != null:
			wname = str(aw.get("data").get("weapon_name"))
	boss_telemetry.reset(current_boss_scenario, wname, get_boss_mode_config_snapshot())

	# 1. 開場在 BOSS_GATE_SPAWN 生成 boss_stone_slime
	var boss_ud: UnitData = get_unit_data("boss_stone_slime")
	if boss_ud != null:
		_spawn_single_unit(boss_ud, clamp_to_arena_oval(BOSS_GATE_SPAWN, 1.8))
		if active_boss != null and is_instance_valid(active_boss):
			boss_telemetry.set_boss_max_hp(float(active_boss.get("effective_max_hp")))

	# 2. 我方初始波次：S0 對照組為開場 5 槍 + 1 弓（不刷新）；其餘場景依 boss_wave_first_delay 刷第一波
	if not boss_wave_enabled:
		_spawn_boss_mode_wave_custom({"ally_spearman": 5, "ally_archer": 1}, false)
		boss_wave_first_spawned = true
		boss_wave_timer = 0.0
	elif boss_wave_first_delay <= 0.0:
		boss_wave_first_spawned = true
		_spawn_boss_mode_wave(false)
		boss_wave_timer = boss_wave_interval
	else:
		boss_wave_timer = boss_wave_first_delay

	_emit_boss_mode_status()
	GameEvents.battle_started.emit(1)


func _spawn_boss_mode_wave(is_p2_reinforce: bool = false) -> void:
	_spawn_boss_mode_wave_custom(boss_wave_composition, is_p2_reinforce)


func _spawn_boss_mode_wave_custom(comp: Dictionary, is_p2_reinforce: bool = false) -> void:
	if arena_root == null or _unit_scene == null:
		return
	var ally_reg: int = get_moba_regular_count("ally")
	var budget: int = maxi(0, boss_wave_alive_cap - ally_reg)
	if not is_p2_reinforce and budget <= 0:
		_emit_boss_mode_status()
		return

	var queue: Array[String] = []
	for uid_k in comp.keys():
		var uid: String = str(uid_k)
		var cnt: int = int(comp[uid_k])
		for _i in range(maxi(0, cnt)):
			queue.append(uid)
	if queue.is_empty():
		return

	var to_spawn: int = queue.size() if is_p2_reinforce else mini(budget, queue.size())
	if to_spawn <= 0:
		_emit_boss_mode_status()
		return

	boss_wave_number += 1
	var spawned_count: int = 0
	var melee_idx: int = 0
	var ranged_idx: int = 0
	for i in range(to_spawn):
		var uid: String = queue[i]
		var ud: UnitData = get_unit_data(uid)
		if ud == null:
			continue
		var is_back: bool = ud.is_ranged
		var sx: float = ALLY_GATE_SPAWN.x - 0.8 if is_back else (ALLY_GATE_SPAWN.x + 1.0)
		var sz: float = (-1.2 + float(ranged_idx) * 2.4) if is_back else (-2.0 + float(melee_idx) * 1.4)
		if is_back:
			ranged_idx += 1
		else:
			melee_idx += 1
		var inst: Node3D = _spawn_single_unit_returning(ud, clamp_to_arena_oval(Vector3(sx, 0.0, sz), 1.1))
		if inst != null:
			inst.set("boss_wave_id", boss_wave_number)
			spawned_count += 1

	boss_telemetry.register_wave(boss_wave_number, spawned_count, is_p2_reinforce)
	_emit_boss_mode_status()


func notify_boss_phase2_entered() -> void:
	if state != ArenaState.IN_BATTLE:
		return
	if test_mode == TestMode.GAUNTLET and current_gauntlet_stage == 10:
		if _gauntlet_p2_triggered:
			return
		_gauntlet_p2_triggered = true
		if p2_reinforce_delay_sec <= 0.0:
			_spawn_gauntlet_stage10_p2_reinforce()
		else:
			_gauntlet_p2_pending = true
			_gauntlet_p2_delay_timer = p2_reinforce_delay_sec
		return
	if test_mode != TestMode.BOSS:
		return
	var alive_before: int = get_moba_regular_count("ally")
	boss_telemetry.record_boss_phase2(alive_before)
	# WL6-1：首領轉階段時立刻額外刷一波 P2 援軍，不重置原本 boss_wave_timer
	if boss_wave_on_phase_change:
		_spawn_boss_mode_wave(true)


func set_boss_mode_paused(paused: bool) -> void:
	boss_mode_paused = paused
	_emit_boss_mode_status()


func _emit_boss_mode_status() -> void:
	boss_mode_wave_updated.emit(
		boss_wave_number,
		maxf(0.0, boss_wave_timer) if boss_wave_enabled else -1.0,
		get_moba_regular_count("ally"),
		boss_wave_alive_cap
	)


func finalize_boss_mode_telemetry(p_outcome: String) -> Dictionary:
	if test_mode != TestMode.BOSS or not boss_telemetry.active:
		return {}
	var res: Dictionary = boss_telemetry.finalize_and_export(p_outcome)
	last_boss_summary_text = str(res.get("summary", ""))
	last_boss_csv_path = str(res.get("csv_path", ""))
	boss_mode_summary_ready.emit(last_boss_summary_text, last_boss_csv_path)
	return res


## 手動空投特種兵（標記 is_special_unit = true，嚴格不計入 MOBA 50 隻上限）
func spawn_special_drop(preset_id: String, near_hero: bool = true) -> Node3D:
	if arena_root == null or _unit_scene == null or not SPECIAL_DROP_PRESETS.has(preset_id):
		return null
	var preset: Dictionary = SPECIAL_DROP_PRESETS[preset_id] as Dictionary
	var template_id: String = str(preset.get("template_id", ""))
	var ud: UnitData = get_unit_data(template_id)
	if ud == null:
		return null

	var faction: String = str(preset.get("faction", ud.faction))
	var spawn_pos: Vector3
	if ud.is_boss:
		# 雙階段首領固定由 12 點鐘大閘門登場（含 2.7m 進場緩衝，防卡門）
		spawn_pos = clamp_to_arena_oval(BOSS_GATE_SPAWN, 1.8)
	elif near_hero and is_instance_valid(hero):
		var offset_x: float = -2.6 if faction == "ally" else 5.2
		spawn_pos = clamp_to_arena_oval(Vector3(
			hero.global_position.x + offset_x + randf_range(-0.7, 0.7),
			0.0,
			hero.global_position.z + randf_range(-2.2, 2.2)
		), 1.2)
	else:
		var gate: Vector3 = ALLY_GATE_SPAWN if faction == "ally" else ENEMY_GATE_SPAWN
		spawn_pos = clamp_to_arena_oval(gate + Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-2.4, 2.4)), 1.2)

	spawn_pos = _clamp_to_arena(spawn_pos, ud.collision_radius + 0.6)

	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if inst.has_method("setup"):
		inst.call("setup", ud)
	if inst.has_method("configure_special_preset"):
		inst.call("configure_special_preset", preset)
	if test_mode == TestMode.DUMMY and faction == "enemy" and inst.has_method("set_dummy_mode"):
		inst.call("set_dummy_mode", dummy_passive_enabled, true)

	arena_root.add_child(inst)
	inst.global_position = spawn_pos
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst

	if test_mode == TestMode.FORMATION:
		if faction == "enemy":
			initial_enemy_count += 1
			if state == ArenaState.IDLE or state == ArenaState.EMPTY_PRACTICE or state == ArenaState.VICTORY:
				state = ArenaState.IN_BATTLE
		elif state == ArenaState.IDLE:
			state = ArenaState.EMPTY_PRACTICE
	elif test_mode == TestMode.MOBA:
		_emit_moba_status()

	GameEvents.counter_triggered.emit("空投：%s" % str(preset.get("display_name", ud.display_name)), spawn_pos + Vector3(0.0, 2.4, 0.0))
	return inst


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
		if other.has_method("is_alive") and other.call("is_alive") != true:
			continue
		if other == hero and int(other.get("current_state")) == 8:
			continue
		if other == hero and (int(other.get("current_state")) == 3 or (other.has_method("is_ignoring_unit_collision") and other.call("is_ignoring_unit_collision") == true)):
			continue
		# 木頭人站樁模式不推擠移位
		if other.get("is_dummy_passive") == true:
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
			mover.global_position = _clamp_to_arena(mover.global_position - n_dir * (overlap + 0.02), mover_r)
			(result["blocked_by_higher"] as Array).append(other)

	# 可破壞石頭作為軟障礙物（阻礙移動但不完全擋死，主角閃避／無敵突進期間可穿過）
	var mover_ignore_stones: bool = mover == hero and (int(mover.get("current_state")) == 3 or (mover.has_method("is_ignoring_unit_collision") and mover.call("is_ignoring_unit_collision") == true))
	if not mover_ignore_stones and arena_root != null and arena_root.get_tree() != null:
		for stone_var in arena_root.get_tree().get_nodes_in_group("destructible_stones"):
			if not (stone_var is Node3D) or not is_instance_valid(stone_var) or (stone_var as Node).is_queued_for_deletion():
				continue
			var s3: Node3D = stone_var as Node3D
			if s3.has_method("is_untargetable") and s3.call("is_untargetable") == true:
				continue
			var sr_v: Variant = s3.get("collision_radius")
			var sr: float = float(sr_v) if sr_v != null else 0.35
			var s_min: float = mover_r + sr
			var s_diff := Vector3(mover.global_position.x - s3.global_position.x, 0.0, mover.global_position.z - s3.global_position.z)
			var s_dsq: float = s_diff.length_squared()
			if s_dsq < s_min * s_min:
				var s_d: float = sqrt(s_dsq)
				var s_n: Vector3 = (s_diff / s_d) if s_d > 0.001 else Vector3.RIGHT
				mover.global_position = _clamp_to_arena(mover.global_position + s_n * (s_min - s_d), mover_r)

	mover.global_position = _clamp_to_arena(mover.global_position, mover_r)
	return result


func _clamp_to_arena(pos: Vector3, radius: float) -> Vector3:
	var lim: float = ARENA_HALF_EXTENT - maxf(0.35, radius)
	return Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))


## 13 單位獨立血量倍率（25% ~ 300%，step 5%；由不可變基準值單次乘算，即時縮放場上單位）
func set_unit_hp_multiplier(unit_id: String, mult: float) -> void:
	if not unit_hp_multipliers.has(unit_id):
		return
	var step_idx: int = int(round(clampf(mult, 0.25, 3.00) * 20.0))
	var clamped: float = clampf(float(step_idx) * 0.05, 0.25, 3.00)
	unit_hp_multipliers[unit_id] = clamped

	if unit_id == "player":
		player_hp_mult = clamped
		if is_instance_valid(hero) and hero.has_method("apply_hp_multiplier"):
			hero.call("apply_hp_multiplier", clamped)
	else:
		for unit in active_allies + active_enemies:
			if unit == null or not is_instance_valid(unit):
				continue
			var ud: Variant = unit.get("data")
			if ud is UnitData and (ud as UnitData).unit_id == unit_id:
				if unit.has_method("apply_hp_multiplier"):
					unit.call("apply_hp_multiplier", clamped)

	hp_multipliers_changed.emit()
	unit_multipliers_changed.emit()


## 13 單位獨立傷害倍率（25% ~ 300%，step 5%；由不可變基準值單次乘算，即時生效）
func set_unit_atk_multiplier(unit_id: String, mult: float) -> void:
	if not unit_atk_multipliers.has(unit_id):
		return
	var step_idx: int = int(round(clampf(mult, 0.25, 3.00) * 20.0))
	var clamped: float = clampf(float(step_idx) * 0.05, 0.25, 3.00)
	unit_atk_multipliers[unit_id] = clamped

	if unit_id == "player":
		if is_instance_valid(hero) and hero.has_method("apply_attack_multiplier"):
			hero.call("apply_attack_multiplier", clamped)
	else:
		for unit in active_allies + active_enemies:
			if unit == null or not is_instance_valid(unit):
				continue
			var ud: Variant = unit.get("data")
			if ud is UnitData and (ud as UnitData).unit_id == unit_id:
				if unit.has_method("apply_atk_multiplier"):
					unit.call("apply_atk_multiplier", clamped)

	unit_multipliers_changed.emit()


## 13 單位獨立移動速度倍率（25% ~ 300%，step 5%；由不可變基準值單次乘算，即時生效於場上與新生成單位）
func set_unit_spd_multiplier(unit_id: String, mult: float) -> void:
	if not unit_spd_multipliers.has(unit_id):
		return
	var step_idx: int = int(round(clampf(mult, 0.25, 3.00) * 20.0))
	var clamped: float = clampf(float(step_idx) * 0.05, 0.25, 3.00)
	unit_spd_multipliers[unit_id] = clamped

	if unit_id == "player":
		if is_instance_valid(hero) and hero.has_method("apply_speed_multiplier"):
			hero.call("apply_speed_multiplier", clamped)
	else:
		for unit in active_allies + active_enemies:
			if unit == null or not is_instance_valid(unit):
				continue
			var ud: Variant = unit.get("data")
			if ud is UnitData and (ud as UnitData).unit_id == unit_id:
				if unit.has_method("apply_spd_multiplier"):
					unit.call("apply_spd_multiplier", clamped)

	unit_multipliers_changed.emit()


func reset_all_unit_multipliers() -> void:
	for uid in ALL_TUNABLE_UNIT_IDS:
		unit_hp_multipliers[uid] = 1.0
		unit_atk_multipliers[uid] = 1.0
		unit_spd_multipliers[uid] = 1.0
	minion_hp_mult = 1.0
	special_hp_mult = 1.0
	boss_hp_mult = 1.0
	player_hp_mult = 1.0

	if is_instance_valid(hero):
		if hero.has_method("apply_hp_multiplier"):
			hero.call("apply_hp_multiplier", 1.0)
		if hero.has_method("apply_attack_multiplier"):
			hero.call("apply_attack_multiplier", 1.0)
		if hero.has_method("apply_speed_multiplier"):
			hero.call("apply_speed_multiplier", 1.0)

	for unit in active_allies + active_enemies:
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.has_method("apply_hp_multiplier"):
			unit.call("apply_hp_multiplier", 1.0)
		if unit.has_method("apply_atk_multiplier"):
			unit.call("apply_atk_multiplier", 1.0)
		if unit.has_method("apply_spd_multiplier"):
			unit.call("apply_spd_multiplier", 1.0)

	hp_multipliers_changed.emit()
	unit_multipliers_changed.emit()


## 陣營批量調幅（faction: "ally" / "enemy"；stat_kind: "hp" / "atk" / "spd"；delta_mult: ±0.25）
func adjust_faction_multipliers(faction: String, stat_kind: String, delta_mult: float) -> void:
	var targets: Array[String] = []
	for uid in ALL_TUNABLE_UNIT_IDS:
		if uid == "player":
			continue
		if faction == "ally" and uid.begins_with("ally_"):
			targets.append(uid)
		elif faction == "enemy" and (uid.begins_with("enemy_") or uid in BOSS_UNIT_IDS):
			targets.append(uid)

	for uid in targets:
		if stat_kind == "hp":
			var cur: float = float(unit_hp_multipliers.get(uid, 1.0))
			set_unit_hp_multiplier(uid, cur + delta_mult)
		elif stat_kind == "spd":
			var cur: float = float(unit_spd_multipliers.get(uid, 1.0))
			set_unit_spd_multiplier(uid, cur + delta_mult)
		else:
			var cur: float = float(unit_atk_multipliers.get(uid, 1.0))
			set_unit_atk_multiplier(uid, cur + delta_mult)


## 保留舊版四類介面供向後相容
func set_hp_multiplier(category: String, mult: float) -> void:
	var step_idx: int = int(round(clampf(mult, 0.25, 3.00) * 20.0))
	var clamped: float = clampf(float(step_idx) * 0.05, 0.25, 3.00)
	match category:
		"minion":
			minion_hp_mult = clamped
			for uid in MINION_UNIT_IDS:
				set_unit_hp_multiplier(uid, clamped)
		"special":
			special_hp_mult = clamped
			for uid in SPECIAL_UNIT_IDS:
				set_unit_hp_multiplier(uid, clamped)
		"boss":
			boss_hp_mult = clamped
			for uid in BOSS_UNIT_IDS:
				set_unit_hp_multiplier(uid, clamped)
		"player":
			set_unit_hp_multiplier("player", clamped)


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


## 點擊草地任意位置單獨生成 1 隻指定單位（直接套用目前血量與傷害倍率）
func spawn_single_unit_at(unit_id: String, world_pos: Vector3) -> Node3D:
	if arena_root == null or _unit_scene == null or not _unit_data_cache.has(unit_id):
		return null
	var ud: UnitData = _unit_data_cache[unit_id] as UnitData
	var clamped_pos: Vector3 = clamp_to_arena_oval(world_pos, 1.8 if ud.is_boss else 1.0)
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if inst.has_method("setup"):
		inst.call("setup", ud)
	if test_mode == TestMode.DUMMY and ud.faction == "enemy" and inst.has_method("set_dummy_mode"):
		inst.call("set_dummy_mode", dummy_passive_enabled, true)
	arena_root.add_child(inst)
	inst.global_position = clamped_pos
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst
	if test_mode == TestMode.FORMATION:
		if ud.faction == "enemy":
			initial_enemy_count += 1
			if state == ArenaState.IDLE or state == ArenaState.EMPTY_PRACTICE or state == ArenaState.VICTORY:
				state = ArenaState.IN_BATTLE
		elif state == ArenaState.IDLE:
			state = ArenaState.EMPTY_PRACTICE
	return inst


func is_in_combat() -> bool:
	return state == ArenaState.IN_BATTLE or state == ArenaState.EMPTY_PRACTICE


## 一鍵開始（陣列配置模式）：清空殘留物 → 重置主角滿血/滿耐/3瓶藥並歸位 → 依三列陣型生成雙方部隊
func start_battle(ally_counts: Dictionary = {}, enemy_counts: Dictionary = {}, abort_outcome: String = "ABORT") -> void:
	# FORM-LOG-01 / UI-PAD-01 v2：上一場陣列遙測仍在進行 → 結算（F5 中途重開傳入 ABORTED）
	_finalize_formation_telemetry(abort_outcome)
	stop_periodic_formation_waves()
	_clear_units_and_fx()

	if is_instance_valid(hero):
		hero.global_position = get_hero_spawn_position()
		if hero.has_method("reset_for_battle"):
			hero.call("reset_for_battle")

	# FORM-LOG-01：陣列模式於生成雙方部隊前啟動遙測（與 10 關闖關同格式 CSV v1.1）
	if test_mode == TestMode.FORMATION:
		_start_formation_telemetry(ally_counts, enemy_counts)

	var spawned_ally: int = _spawn_faction_formation("ally", ally_counts)
	var spawned_enemy: int = _spawn_faction_formation("enemy", enemy_counts)
	# SIDE-BIAS-01：隨機打散雙方 AI 單位於場景樹之子節點順序，消除固定由 ally 先 tick／先手結算之順序偏差
	_shuffle_combat_unit_tree_order()
	if _formation_telemetry_running():
		stage_telemetry.record_wave_spawned("ally", "1", spawned_ally)
		stage_telemetry.record_wave_spawned("enemy", "1", spawned_enemy)

	initial_enemy_count = active_enemies.size()
	if initial_enemy_count > 0:
		state = ArenaState.IN_BATTLE
		_begin_general_battle_log()
	else:
		state = ArenaState.EMPTY_PRACTICE
		_gen_log_active = false

	GameEvents.battle_started.emit(initial_enemy_count)


## 一鍵重開競技場（供 ESC 暫停選單呼叫；依目前測試模式乾淨重置，不改動戰鬥邏輯）
func restart_current_arena() -> void:
	match test_mode:
		TestMode.GAUNTLET:
			retry_gauntlet_stage()
		TestMode.BOSS:
			apply_boss_scenario(current_boss_scenario, true)
		TestMode.MOBA:
			set_test_mode(TestMode.MOBA)
		TestMode.DUMMY:
			set_test_mode(TestMode.DUMMY)
		_:
			clear_arena()
			if is_instance_valid(hero) and hero.has_method("reset_for_battle"):
				hero.call("reset_for_battle")


func set_csv_battle_log_enabled(enabled: bool) -> void:
	if csv_battle_log_enabled == enabled:
		return
	csv_battle_log_enabled = enabled
	csv_battle_log_toggled.emit(csv_battle_log_enabled)


func _begin_general_battle_log() -> void:
	_gen_log_active = true
	_gen_log_elapsed = 0.0
	_gen_log_damage_dealt = 0.0
	_gen_log_damage_taken = 0.0
	_gen_log_prev_hero_hp = float(hero.get("current_hp")) if is_instance_valid(hero) else -1.0


func _on_general_damage_number(amount: float, _world_pos: Vector3, style: String) -> void:
	if not _gen_log_active or amount <= 0.0:
		return
	if style == "heal" or style == "shield":
		return
	_gen_log_damage_dealt += amount


func _on_general_hero_hp_changed(cur_hp: float, _max_hp: float) -> void:
	if not _gen_log_active:
		_gen_log_prev_hero_hp = cur_hp
		return
	if _gen_log_prev_hero_hp >= 0.0 and cur_hp < _gen_log_prev_hero_hp:
		_gen_log_damage_taken += (_gen_log_prev_hero_hp - cur_hp)
	_gen_log_prev_hero_hp = cur_hp


func _finalize_general_battle_log(outcome: String) -> void:
	if not _gen_log_active:
		return
	_gen_log_active = false
	if not csv_battle_log_enabled:
		return
	var dir_path: String = "user://battle_logs"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var file_path: String = dir_path.path_join("battle_history.csv")
	var need_header: bool = not FileAccess.file_exists(file_path)
	var existing: String = FileAccess.get_file_as_string(file_path) if not need_header else ""
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return
	if need_header:
		f.store_line("timestamp,mode,outcome,duration_sec,total_damage_dealt,total_damage_taken,allies_alive,enemies_alive,weapon")
	else:
		f.store_string(existing)
	var wname: String = ""
	if is_instance_valid(hero):
		var aw: Variant = hero.get("active_weapon")
		if aw != null and is_instance_valid(aw) and aw.get("data") != null:
			wname = str(aw.get("data").get("weapon_name"))
	var ts: String = Time.get_datetime_string_from_system(false, true)
	var line: String = "%s,%s,%s,%.2f,%.1f,%.1f,%d,%d,%s" % [
		ts,
		get_test_mode_name(),
		outcome,
		_gen_log_elapsed,
		_gen_log_damage_dealt,
		_gen_log_damage_taken,
		get_alive_ally_count(),
		get_alive_enemy_count(),
		wname.replace(",", " "),
	]
	f.store_line(line)
	f.close()
	last_general_csv_path = ProjectSettings.globalize_path(file_path)
	csv_battle_log_written.emit(last_general_csv_path)


## 一鍵清除：清除全部 AI 單位與殘留投射物／紅圈，重置主角狀態（3/3 藥劑）
func configure_periodic_formation_waves(ally_counts: Dictionary, enemy_counts: Dictionary, interval_sec: float, total_waves: int) -> void:
	_periodic_ally_counts = ally_counts.duplicate(true)
	_periodic_enemy_counts = enemy_counts.duplicate(true)
	formation_wave_interval = clampf(interval_sec, 3.0, 120.0)
	formation_wave_count = clampi(total_waves, 1, 20)
	_periodic_waves_remaining = maxi(0, formation_wave_count - 1)
	_periodic_wave_timer = formation_wave_interval


func stop_periodic_formation_waves() -> void:
	_periodic_waves_remaining = 0
	_periodic_wave_timer = 0.0
	_periodic_ally_counts.clear()
	_periodic_enemy_counts.clear()


func clear_arena() -> void:
	stop_periodic_formation_waves()
	_finalize_formation_telemetry("ABORT")
	_clear_units_and_fx()
	moba_wave_number = 0
	moba_wave_timer = 0.0
	if is_instance_valid(hero):
		hero.global_position = get_hero_spawn_position()
	state = ArenaState.IDLE
	GameEvents.battle_cleared.emit()
	if test_mode == TestMode.MOBA:
		_emit_moba_status()


func _shuffle_combat_unit_tree_order() -> void:
	if arena_root == null:
		return
	var units: Array = []
	for u in active_allies:
		if is_instance_valid(u) and u.get_parent() == arena_root:
			units.append(u)
	for u in active_enemies:
		if is_instance_valid(u) and u.get_parent() == arena_root:
			units.append(u)
	if units.size() <= 1:
		return
	units.shuffle()
	for u in units:
		arena_root.move_child(u, arena_root.get_child_count() - 1)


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
		# 額外清掃任何未登錄在 active_allies/active_enemies 之孤兒 AI 單位（嚴格排除主角與權杖雙隨從）
		for grp in ["ally_units", "enemy_units"]:
			for node in arena_root.get_tree().get_nodes_in_group(grp):
				if node == hero or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
					continue
				if node.get("is_destructible_stone") == true:
					node.queue_free()
				elif node is CharacterBody3D:
					node.queue_free()
		for fx in arena_root.get_tree().get_nodes_in_group("arena_transient_fx"):
			if is_instance_valid(fx):
				fx.queue_free()


## 依「前排 → 中排 → 後排」分三列生成（東西前排間距 20m，同列間隔 1.5m）
func _spawn_faction_formation(faction: String, counts: Dictionary) -> int:
	if arena_root == null or _unit_scene == null:
		return 0
	var spawned_total: int = 0

	var rows: Dictionary = {"front": [], "mid": [], "back": []}
	var enemy_human_rows: Dictionary = {"front": [], "mid": [], "back": []}
	for uid in counts.keys():
		var n: int = maxi(0, int(counts[uid]))
		if n <= 0:
			continue
		# FORM-HUMAN-01：敵方人類軍 enemy_human_<兵種> → ally_<兵種>，沿用對應 ally_* 的列位（近戰前／中排、遠程後排）
		var is_enemy_human: bool = faction == "enemy" and str(uid).begins_with(ENEMY_HUMAN_PREFIX)
		var data_id: String = ("ally_" + str(uid).trim_prefix(ENEMY_HUMAN_PREFIX)) if is_enemy_human else str(uid)
		if not _unit_data_cache.has(data_id):
			continue
		var ud: UnitData = _unit_data_cache[data_id] as UnitData
		if is_enemy_human:
			if ud.faction != "ally":
				continue
		elif ud.faction != faction:
			continue
		var row_key: String = ud.formation_row if rows.has(ud.formation_row) else "front"
		for _i in range(n):
			if is_enemy_human:
				(enemy_human_rows[row_key] as Array).append(ud)
			else:
				(rows[row_key] as Array).append(ud)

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
			var spawn_pos: Vector3 = clamp_to_arena_oval(
				BOSS_GATE_SPAWN if ud.is_boss else Vector3(base_x, 0.0, start_z + float(idx) * spacing),
				1.8 if ud.is_boss else 1.2
			)
			var sp_inst: Node3D = _spawn_single_unit_returning(ud, spawn_pos)
			if sp_inst != null:
				spawned_total += 1
				if _formation_telemetry_running():
					stage_telemetry.record_unit_spawned(sp_inst, faction, ud.unit_id, float(sp_inst.get("effective_max_hp")), "1")

	# FORM-HUMAN-01：敵方人類軍接在同列怪物之後，沿用該列 x 座標，複用 GAUNTLET 反轉陣營生成
	if faction == "enemy":
		for row_key in ["front", "mid", "back"]:
			var eh_list: Array = enemy_human_rows[row_key] as Array
			if eh_list.is_empty():
				continue
			var eh_base_x: float = float(row_x[row_key])
			# 該列沒有怪物：敵方人類軍自行置中；該列已有怪物：接在怪物最後一個站位之後，不移動既有怪物
			var eh_existing: Array = rows[row_key] as Array
			var eh_first_z: float = -float(eh_list.size() - 1) * UNIT_SPACING * 0.5
			if not eh_existing.is_empty():
				var eh_has_boss: bool = false
				for e_ud in eh_existing:
					if (e_ud as UnitData).is_boss:
						eh_has_boss = true
						break
				var eh_spacing: float = 2.2 if eh_has_boss else UNIT_SPACING
				var eh_exist_start: float = -float(eh_existing.size() - 1) * eh_spacing * 0.5
				eh_first_z = eh_exist_start + float(eh_existing.size()) * eh_spacing
			for idx in range(eh_list.size()):
				var eh_ud: UnitData = eh_list[idx] as UnitData
				var eh_pos: Vector3 = clamp_to_arena_oval(
					Vector3(eh_base_x, 0.0, eh_first_z + float(idx) * UNIT_SPACING), 1.2
				)
				var eh_inst: Node3D = _spawn_gauntlet_enemy_unit(eh_ud.unit_id, eh_pos, true)
				if eh_inst != null:
					spawned_total += 1
					# 統計 key 與闖關敵方人類軍一致：side=enemy + unit_id=ally_*（unit_stats 以 "side|unit_id" 為 key，不會與我方同兵種混在一起）
					if _formation_telemetry_running():
						stage_telemetry.record_unit_spawned(eh_inst, "enemy", eh_ud.unit_id, float(eh_inst.get("effective_max_hp")), "1")

	return spawned_total


func _spawn_single_unit(ud: UnitData, pos: Vector3) -> void:
	_spawn_single_unit_returning(ud, pos)


func _spawn_single_unit_returning(ud: UnitData, pos: Vector3) -> Node3D:
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if inst.has_method("setup"):
		inst.call("setup", ud)
	arena_root.add_child(inst)
	inst.global_position = pos
	register_unit(inst, ud.faction, ud.unit_id)
	if ud.is_boss:
		active_boss = inst
	return inst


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
		if test_mode == TestMode.BOSS and boss_telemetry.active:
			var wid: int = int(unit.get("boss_wave_id")) if unit.get("boss_wave_id") != null else 0
			var cause: String = str(unit.get("last_damage_cause")) if unit.get("last_damage_cause") != null else "other"
			boss_telemetry.record_ally_minion_died(wid, cause)
	elif faction == "enemy":
		active_enemies.erase(unit)
	if unit == active_boss:
		active_boss = null
	if is_stage_telemetry_active():
		var k_id: String = str(unit.get("last_killer_id")) if unit.get("last_killer_id") != null else "other"
		var k_side: String = str(unit.get("last_killer_side")) if unit.get("last_killer_side") != null else ""
		stage_telemetry.record_unit_died(unit, faction, unit_id, k_id, k_side)
	GameEvents.unit_died.emit(unit, faction, unit_id)
	if test_mode == TestMode.MOBA:
		_emit_moba_status()
	elif test_mode == TestMode.BOSS:
		_emit_boss_mode_status()
	elif test_mode == TestMode.GAUNTLET:
		_emit_gauntlet_status()
	check_battle_outcome()


func notify_hero_died() -> void:
	if state == ArenaState.DEFEAT or state == ArenaState.VICTORY:
		return
	if test_mode == TestMode.GAUNTLET:
		_gauntlet_hero_dead = true
		stage_telemetry.record_hero_died()
		# 預設立刻判敗；開啟 ignore_hero_death 時繼續直到一方全滅（但第 1 關 0 隻兵直接判 DEFEAT）
		if ignore_hero_death and get_alive_ally_count() > 0:
			_emit_gauntlet_status()
			return
		_cancel_gauntlet_p2_pending()
		state = ArenaState.DEFEAT
		_finalize_gauntlet_telemetry("DEFEAT")
		GameEvents.defeat_triggered.emit()
		return
	state = ArenaState.DEFEAT
	if _formation_telemetry_running():
		stage_telemetry.record_hero_died()
		_finalize_formation_telemetry("DEFEAT")
	_finalize_general_battle_log("DEFEAT")
	if test_mode == TestMode.BOSS:
		finalize_boss_mode_telemetry("DEFEAT")
	GameEvents.defeat_triggered.emit()


func check_battle_outcome() -> void:
	if state != ArenaState.IN_BATTLE:
		return
	# MOBA 與木頭人模式不因單波清空誤跳 VICTORY
	if test_mode == TestMode.MOBA or test_mode == TestMode.DUMMY:
		return
	if test_mode == TestMode.GAUNTLET:
		var st_def: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage)
		var total_ew: int = (st_def.get("enemy_waves", []) as Array).size()
		if _gauntlet_enemy_waves_spawned >= total_ew and get_alive_enemy_count() == 0:
			_cancel_gauntlet_p2_pending()
			state = ArenaState.VICTORY
			_finalize_gauntlet_telemetry("VICTORY")
			GameEvents.victory_triggered.emit()
			return
		if ignore_hero_death and _gauntlet_hero_dead and get_alive_ally_count() == 0:
			_cancel_gauntlet_p2_pending()
			state = ArenaState.DEFEAT
			_finalize_gauntlet_telemetry("DEFEAT")
			GameEvents.defeat_triggered.emit()
		return
	if test_mode == TestMode.BOSS:
		if active_boss == null or not is_instance_valid(active_boss):
			state = ArenaState.VICTORY
			_finalize_general_battle_log("VICTORY")
			finalize_boss_mode_telemetry("VICTORY")
			GameEvents.victory_triggered.emit()
		return
	if initial_enemy_count > 0 and get_alive_enemy_count() == 0:
		state = ArenaState.VICTORY
		_finalize_formation_telemetry("VICTORY")
		_finalize_general_battle_log("VICTORY")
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
		if unit == null or not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		if unit == hero or unit.is_in_group("weapon_minions"):
			continue
		if unit.has_method("is_alive") and unit.call("is_alive") != true:
			continue
		count += 1
	return count


# ==============================================================================
# Demo 10 關測試闖關模式（GAUNTLET）＋ CSV Telemetry v1.1
# ==============================================================================

func get_gauntlet_stage_def(stage_num: int) -> Dictionary:
	var idx: int = clampi(stage_num - 1, 0, GAUNTLET_STAGES.size() - 1)
	return GAUNTLET_STAGES[idx]


func compute_gauntlet_points(ally_counts: Dictionary) -> int:
	var pts: int = 0
	for uid in ally_counts.keys():
		var cnt: int = maxi(0, int(ally_counts[uid]))
		pts += cnt * int(GAUNTLET_UNIT_POINTS.get(uid, 0))
	return pts


func set_ignore_hero_death(enabled: bool) -> void:
	ignore_hero_death = enabled
	if stage_telemetry.active:
		stage_telemetry.ignore_hero_death = enabled


func set_p2_reinforce_delay(sec: float) -> void:
	p2_reinforce_delay_sec = clampf(sec, 0.0, 30.0)
	if stage_telemetry.active:
		stage_telemetry.p2_reinforce_delay_sec = p2_reinforce_delay_sec


func set_gauntlet_custom_ally_counts(counts: Dictionary) -> void:
	gauntlet_custom_ally_counts = counts.duplicate()
	var def_ally: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage).get("ally", {}) as Dictionary
	gauntlet_is_custom_lineup = not _dict_counts_equal(gauntlet_custom_ally_counts, def_ally)


func reset_gauntlet_default_lineup() -> void:
	var def_ally: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage).get("ally", {}) as Dictionary
	gauntlet_custom_ally_counts = def_ally.duplicate()
	gauntlet_is_custom_lineup = false


func _dict_counts_equal(a: Dictionary, b: Dictionary) -> bool:
	for k in GAUNTLET_UNIT_POINTS.keys():
		if maxi(0, int(a.get(k, 0))) != maxi(0, int(b.get(k, 0))):
			return false
	return true


func _format_counts_str(counts: Dictionary) -> String:
	var keys: Array = counts.keys()
	keys.sort()
	var parts: Array[String] = []
	for k in keys:
		var n: int = int(counts[k])
		if n > 0:
			parts.append("%s:%d" % [str(k), n])
	return ";".join(parts) if not parts.is_empty() else "none"


func _format_enemy_waves_str(waves_arr: Array) -> String:
	if waves_arr.size() <= 1:
		return _format_counts_str(waves_arr[0] as Dictionary) if not waves_arr.is_empty() else "none"
	var wparts: Array[String] = []
	for i in range(waves_arr.size()):
		wparts.append("wave%d:%s" % [i + 1, _format_counts_str(waves_arr[i] as Dictionary)])
	return "|".join(wparts)


func _cancel_gauntlet_p2_pending() -> void:
	_gauntlet_p2_pending = false
	_gauntlet_p2_delay_timer = 0.0


func retry_gauntlet_stage() -> void:
	start_gauntlet_stage(current_gauntlet_stage, gauntlet_custom_ally_counts, gauntlet_is_custom_lineup)


func start_gauntlet_stage(stage_num: int, custom_ally: Dictionary = {}, is_custom: bool = false) -> void:
	# 若上一場仍在進行，先結算為 ABORT 並取消任何殘留的 P2 延遲援軍計時器
	if test_mode == TestMode.GAUNTLET and state == ArenaState.IN_BATTLE and stage_telemetry.active:
		_finalize_gauntlet_telemetry("ABORT")
	_finalize_formation_telemetry("ABORT")
	_cancel_gauntlet_p2_pending()
	clear_placement_mode()
	_clear_units_and_fx()

	test_mode = TestMode.GAUNTLET
	current_gauntlet_stage = clampi(stage_num, 1, GAUNTLET_STAGES.size())
	var st_def: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage)
	var def_ally: Dictionary = st_def.get("ally", {}) as Dictionary
	var use_ally: Dictionary = custom_ally.duplicate() if (is_custom and not custom_ally.is_empty()) else (custom_ally.duplicate() if is_custom else def_ally.duplicate())
	gauntlet_custom_ally_counts = use_ally.duplicate()
	gauntlet_is_custom_lineup = is_custom and (not _dict_counts_equal(use_ally, def_ally))

	_gauntlet_enemy_waves_spawned = 0
	_gauntlet_enemy_wave_timer = float(st_def.get("enemy_wave_interval", 0.0))
	_gauntlet_ally_wave_num = 0
	_gauntlet_ally_wave_timer = float(st_def.get("ally_wave_interval", 0.0))
	_gauntlet_p2_triggered = false
	_gauntlet_p2_pending = false
	_gauntlet_p2_delay_timer = 0.0
	_gauntlet_hero_dead = false
	_gauntlet_hud_accum = 0.0

	if is_instance_valid(hero):
		if hero.get("is_rts_mode") == true and hero.has_method("set_rts_mode"):
			hero.call("set_rts_mode", false)
		hero.set("debug_infinite_stamina", false)
		hero.set("debug_no_cooldown", false)
		hero.global_position = get_hero_spawn_position()
		if hero.has_method("reset_for_battle"):
			hero.call("reset_for_battle")
		var rts_ctrl: Variant = hero.get("_rts_controller")
		if rts_ctrl != null and is_instance_valid(rts_ctrl) and rts_ctrl.has_method("_clear_persistent_resonance_fx"):
			rts_ctrl.call("_clear_persistent_resonance_fx")

	var wid_str: String = "katana"
	if is_instance_valid(hero):
		var aw: Variant = hero.get("active_weapon")
		if aw != null and aw.get("data") != null:
			# CSV 檔名需全 ASCII：優先取武器 .tres 檔名（katana / spear ...），避免寫成數字 id 或中文名
			var wres: Resource = aw.get("data") as Resource
			wid_str = wres.resource_path.get_file().get_basename() if wres != null and not wres.resource_path.is_empty() else ""
			if wid_str.is_empty():
				wid_str = str(aw.get("data").get("weapon_id"))

	var enemy_waves: Array = st_def.get("enemy_waves", []) as Array
	stage_telemetry.start_stage({
		"stage": current_gauntlet_stage,
		"weapon": wid_str,
		"ally_lineup": _format_counts_str(use_ally),
		"ally_points": compute_gauntlet_points(use_ally),
		"enemy_lineup": _format_enemy_waves_str(enemy_waves),
		"enemy_wave_interval": float(st_def.get("enemy_wave_interval", 0.0)),
		"ally_wave_interval": float(st_def.get("ally_wave_interval", 0.0)),
		"ally_unit_cap": int(st_def.get("ally_unit_cap", 0)),
		"is_custom_lineup": gauntlet_is_custom_lineup,
		"ignore_hero_death": ignore_hero_death,
		"p2_reinforce_delay_sec": p2_reinforce_delay_sec,
	})

	state = ArenaState.IN_BATTLE
	GameEvents.battle_cleared.emit()

	# 部署我方初始陣容（從我方大門出場：近戰在前、遠程在後、盾兵前排中央、騎/刺側翼、聖焰法師後排）
	if not use_ally.is_empty():
		_gauntlet_ally_wave_num = 1
		var spawned_a: int = _spawn_gauntlet_ally_gate_formation(use_ally, "1")
		if spawned_a > 0:
			stage_telemetry.record_wave_spawned("ally", "1", spawned_a)

	# 部署敵方第 1 波
	if not enemy_waves.is_empty():
		_spawn_gauntlet_enemy_wave(0, bool(st_def.get("enemy_is_human", false)))

	initial_enemy_count = active_enemies.size()
	GameEvents.battle_started.emit(initial_enemy_count)
	_emit_gauntlet_status()


func _spawn_gauntlet_ally_gate_formation(counts: Dictionary, wave_label: String) -> int:
	if arena_root == null or _unit_scene == null:
		return 0
	var positions: Array[Dictionary] = []
	var shields: int = maxi(0, int(counts.get("ally_shield", 0)))
	var spears: int = maxi(0, int(counts.get("ally_spearman", 0)))
	var cavs: int = maxi(0, int(counts.get("ally_cavalry", 0)))
	var assns: int = maxi(0, int(counts.get("ally_assassin", 0)))
	var archers: int = maxi(0, int(counts.get("ally_archer", 0)))
	var mages: int = maxi(0, int(counts.get("ally_holy_mage", 0)))

	# 前排中央：盾兵；前排兩翼：槍兵
	for i in range(shields):
		var z: float = (float(i) - float(shields - 1) * 0.5) * 1.4
		positions.append({"uid": "ally_shield", "pos": Vector3(-11.2, 0.0, z)})
	var spear_z_off: float = float(shields) * 0.8 + 1.1
	for i in range(spears):
		var side_s: float = -1.0 if (i % 2 == 0) else 1.0
		var ring: int = i / 2
		var z: float = side_s * (spear_z_off + float(ring) * 1.35)
		positions.append({"uid": "ally_spearman", "pos": Vector3(-12.0, 0.0, z)})
	# 側翼：騎兵與刺客
	var flank_idx: int = 0
	for _i in range(cavs):
		var sgn: float = -1.0 if (flank_idx % 2 == 0) else 1.0
		positions.append({"uid": "ally_cavalry", "pos": Vector3(-12.6, 0.0, sgn * (4.8 + float(flank_idx / 2) * 1.5))})
		flank_idx += 1
	for _i in range(assns):
		var sgn: float = -1.0 if (flank_idx % 2 == 0) else 1.0
		positions.append({"uid": "ally_assassin", "pos": Vector3(-13.4, 0.0, sgn * (5.2 + float(flank_idx / 2) * 1.4))})
		flank_idx += 1
	# 後排：弓兵與聖焰法師
	var back_list: Array[String] = []
	for _i in range(mages):
		back_list.append("ally_holy_mage")
	for _i in range(archers):
		back_list.append("ally_archer")
	for i in range(back_list.size()):
		var z: float = (float(i) - float(back_list.size() - 1) * 0.5) * 1.45
		positions.append({"uid": back_list[i], "pos": Vector3(-14.4, 0.0, z)})

	var spawned: int = 0
	for item in positions:
		var uid: String = str(item["uid"])
		var ud: UnitData = get_unit_data(uid)
		if ud == null:
			continue
		var pos: Vector3 = clamp_to_arena_oval(item["pos"] as Vector3, 1.1)
		var inst: Node3D = _spawn_single_unit_returning(ud, pos)
		if inst != null:
			spawned += 1
			stage_telemetry.record_unit_spawned(inst, "ally", uid, float(inst.get("effective_max_hp")), wave_label)
	return spawned


func _spawn_gauntlet_enemy_wave(wave_idx: int, is_human: bool) -> int:
	if arena_root == null or _unit_scene == null:
		return 0
	var st_def: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage)
	var enemy_waves: Array = st_def.get("enemy_waves", []) as Array
	if wave_idx < 0 or wave_idx >= enemy_waves.size():
		return 0
	var counts: Dictionary = enemy_waves[wave_idx] as Dictionary
	var wave_label: String = str(wave_idx + 1)
	var spawned: int = 0

	var front_list: Array[String] = []
	var back_list: Array[String] = []
	var boss_list: Array[String] = []
	for uid in counts.keys():
		var n: int = maxi(0, int(counts[uid]))
		var base_ud: UnitData = get_unit_data(str(uid))
		if n <= 0 or base_ud == null:
			continue
		for _i in range(n):
			if base_ud.is_boss:
				boss_list.append(str(uid))
			elif base_ud.is_ranged or base_ud.formation_row == "back":
				back_list.append(str(uid))
			else:
				front_list.append(str(uid))

	for b_uid in boss_list:
		var bud: UnitData = get_unit_data(b_uid)
		var b_inst: Node3D = _spawn_single_unit_returning(bud, clamp_to_arena_oval(BOSS_GATE_SPAWN, 1.8))
		if b_inst != null:
			spawned += 1
			stage_telemetry.record_unit_spawned(b_inst, "enemy", b_uid, float(b_inst.get("effective_max_hp")), wave_label)

	for i in range(front_list.size()):
		var f_uid: String = front_list[i]
		var z: float = (float(i) - float(front_list.size() - 1) * 0.5) * 1.45
		var pos: Vector3 = clamp_to_arena_oval(Vector3(11.8, 0.0, z), 1.1)
		var inst: Node3D = _spawn_gauntlet_enemy_unit(f_uid, pos, is_human)
		if inst != null:
			spawned += 1
			stage_telemetry.record_unit_spawned(inst, "enemy", f_uid, float(inst.get("effective_max_hp")), wave_label)

	for i in range(back_list.size()):
		var r_uid: String = back_list[i]
		var z: float = (float(i) - float(back_list.size() - 1) * 0.5) * 1.55
		var pos: Vector3 = clamp_to_arena_oval(Vector3(14.5, 0.0, z), 1.1)
		var inst: Node3D = _spawn_gauntlet_enemy_unit(r_uid, pos, is_human)
		if inst != null:
			spawned += 1
			stage_telemetry.record_unit_spawned(inst, "enemy", r_uid, float(inst.get("effective_max_hp")), wave_label)

	_gauntlet_enemy_waves_spawned = maxi(_gauntlet_enemy_waves_spawned, wave_idx + 1)
	if spawned > 0:
		stage_telemetry.record_wave_spawned("enemy", wave_label, spawned)
	return spawned


## 生成敵方單位（第 4/7/9 關敵方人類軍：複用 ally_* .tres 但反轉 faction="enemy"、碰撞層、尋敵群組＋暗紫紅視覺描邊）
func _spawn_gauntlet_enemy_unit(unit_id: String, pos: Vector3, is_human: bool) -> Node3D:
	var base_ud: UnitData = get_unit_data(unit_id)
	if base_ud == null:
		return null
	var ud: UnitData = base_ud
	var inst: Node3D = _unit_scene.instantiate() as Node3D
	if inst == null:
		return null
	if is_human and base_ud.faction == "ally":
		ud = base_ud.duplicate() as UnitData
		ud.faction = "enemy"
		inst.set("is_enemy_human_override", true)
	if inst.has_method("setup"):
		inst.call("setup", ud)
	arena_root.add_child(inst)
	inst.global_position = pos
	register_unit(inst, "enemy", ud.unit_id)
	if ud.is_boss:
		active_boss = inst
	return inst


## 第 10 關常規 25s 波次（3 槍 + 2 弓，遇快滿 10 隻截斷補滿至 10 隻：先槍後弓；滿則跳過）
func _spawn_gauntlet_stage10_regular_wave() -> void:
	var cap: int = 10
	var cur_alive: int = get_alive_ally_count()
	var room: int = cap - cur_alive
	if room <= 0:
		return
	var sp_n: int = mini(3, room)
	var ar_n: int = mini(2, maxi(0, room - sp_n))
	if sp_n + ar_n <= 0:
		return
	_gauntlet_ally_wave_num += 1
	var wlabel: String = str(_gauntlet_ally_wave_num)
	var spawned: int = _spawn_gauntlet_ally_gate_formation({"ally_spearman": sp_n, "ally_archer": ar_n}, wlabel)
	if spawned > 0:
		stage_telemetry.record_wave_spawned("ally", wlabel, spawned)


## 第 10 關 P2 援軍（僅觸發一次，固定 3 槍 + 2 弓，豁免 10 隻上限，不重置 25s 計時器）
func _spawn_gauntlet_stage10_p2_reinforce() -> void:
	if state != ArenaState.IN_BATTLE or test_mode != TestMode.GAUNTLET or current_gauntlet_stage != 10:
		return
	var spawned: int = _spawn_gauntlet_ally_gate_formation({"ally_spearman": 3, "ally_archer": 2}, "P2")
	if spawned > 0:
		stage_telemetry.record_wave_spawned("ally", "P2", spawned)
		GameEvents.counter_triggered.emit("★ P2 援軍抵達（3槍+2弓）", ALLY_GATE_SPAWN + Vector3(2.0, 2.2, 0.0))


func _process_gauntlet_mode(delta: float) -> void:
	var hero_within_3m: bool = false
	if is_instance_valid(hero) and int(hero.get("current_state")) != 8:
		var hpos: Vector3 = hero.global_position
		var hr: float = float(hero.get("collision_radius")) if hero.get("collision_radius") != null else 0.45
		for e in active_enemies:
			if e == null or not is_instance_valid(e) or not (e is Node3D):
				continue
			if e.has_method("is_alive") and e.call("is_alive") != true:
				continue
			var e3: Node3D = e as Node3D
			var er: float = float(e3.get("collision_radius")) if e3.get("collision_radius") != null else 0.5
			if maxf(0.0, Vector2(hpos.x - e3.global_position.x, hpos.z - e3.global_position.z).length() - hr - er) <= 3.0:
				hero_within_3m = true
				break
	stage_telemetry.tick(delta, hero_within_3m)

	var st_def: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage)
	var enemy_waves: Array = st_def.get("enemy_waves", []) as Array
	var ew_interval: float = float(st_def.get("enemy_wave_interval", 0.0))
	if ew_interval > 0.0 and _gauntlet_enemy_waves_spawned < enemy_waves.size():
		_gauntlet_enemy_wave_timer -= delta
		if _gauntlet_enemy_wave_timer <= 0.0:
			_spawn_gauntlet_enemy_wave(_gauntlet_enemy_waves_spawned, bool(st_def.get("enemy_is_human", false)))
			_gauntlet_enemy_wave_timer = ew_interval

	# 第 10 關：25s 常規波次 ＋ P2 延遲援軍計時器（皆乘算 Engine.time_scale）
	if current_gauntlet_stage == 10:
		var aw_interval: float = float(st_def.get("ally_wave_interval", 25.0))
		if aw_interval > 0.0:
			_gauntlet_ally_wave_timer -= delta
			if _gauntlet_ally_wave_timer <= 0.0:
				_spawn_gauntlet_stage10_regular_wave()
				_gauntlet_ally_wave_timer = aw_interval
		if _gauntlet_p2_pending:
			_gauntlet_p2_delay_timer -= delta
			if _gauntlet_p2_delay_timer <= 0.0:
				_gauntlet_p2_pending = false
				_gauntlet_p2_delay_timer = 0.0
				_spawn_gauntlet_stage10_p2_reinforce()

	_gauntlet_hud_accum += delta
	if _gauntlet_hud_accum >= 0.15:
		_gauntlet_hud_accum = 0.0
		_emit_gauntlet_status()


## FORM-LOG-01：遙測統一啟用條件（10 關闖關與陣列模式共用；stage_telemetry.active 只在這兩種模式的戰鬥期間為 true）
func is_stage_telemetry_active() -> bool:
	return stage_telemetry != null and stage_telemetry.active


func _formation_telemetry_running() -> bool:
	return test_mode == TestMode.FORMATION and is_stage_telemetry_active()


func _current_weapon_ascii_id() -> String:
	var wid_str: String = "katana"
	if is_instance_valid(hero):
		var aw: Variant = hero.get("active_weapon")
		if aw != null and aw.get("data") != null:
			var wres: Resource = aw.get("data") as Resource
			wid_str = wres.resource_path.get_file().get_basename() if wres != null and not wres.resource_path.is_empty() else ""
			if wid_str.is_empty():
				wid_str = str(aw.get("data").get("weapon_id"))
	return wid_str


func _start_formation_telemetry(ally_counts: Dictionary, enemy_counts: Dictionary) -> void:
	var cheats_now: bool = formation_cheats_enabled
	if is_instance_valid(hero):
		cheats_now = cheats_now or bool(hero.get("debug_infinite_stamina")) or bool(hero.get("debug_no_cooldown"))
	stage_telemetry.start_stage({
		"stage": "formation",
		"weapon": _current_weapon_ascii_id(),
		"ally_lineup": _format_counts_str(ally_counts),
		"ally_points": compute_gauntlet_points(ally_counts),
		"enemy_lineup": _format_counts_str(enemy_counts),
		"enemy_wave_interval": formation_wave_interval if formation_mode == "periodic" else 0.0,
		"ally_wave_interval": formation_wave_interval if formation_mode == "periodic" else 0.0,
		"preset_name": formation_preset_name,
		"mode": formation_mode if not formation_mode.is_empty() else "formation",
		"cheats": cheats_now,
	})


## 陣列模式遙測結算；finalize_and_write 會把 active 設為 false，因此同一場只會寫一次；未啟動時不寫檔
func _finalize_formation_telemetry(outcome: String) -> String:
	if not _formation_telemetry_running():
		return ""
	var csv_path: String = stage_telemetry.finalize_and_write(outcome, get_alive_ally_count(), get_alive_enemy_count())
	if not csv_path.is_empty():
		last_formation_csv_path = csv_path
		print("[FORM-LOG-01] 陣列模式遙測 CSV 已寫出（%s）：%s" % [outcome, csv_path])
		formation_csv_written.emit(csv_path)
	return csv_path


func _is_hero_within_3m_of_enemy() -> bool:
	if not is_instance_valid(hero) or int(hero.get("current_state")) == 8:
		return false
	var hpos: Vector3 = hero.global_position
	var hr: float = float(hero.get("collision_radius")) if hero.get("collision_radius") != null else 0.45
	for e in active_enemies:
		if e == null or not is_instance_valid(e) or not (e is Node3D):
			continue
		if e.has_method("is_alive") and e.call("is_alive") != true:
			continue
		var e3: Node3D = e as Node3D
		var er: float = float(e3.get("collision_radius")) if e3.get("collision_radius") != null else 0.5
		if maxf(0.0, Vector2(hpos.x - e3.global_position.x, hpos.z - e3.global_position.z).length() - hr - er) <= 3.0:
			return true
	return false


func _finalize_gauntlet_telemetry(outcome: String) -> String:
	if not stage_telemetry.active:
		return ""
	var csv_path: String = stage_telemetry.finalize_and_write(outcome, get_alive_ally_count(), get_alive_enemy_count())
	if not csv_path.is_empty():
		last_gauntlet_csv_path = csv_path
		gauntlet_csv_written.emit(csv_path)
	return csv_path


func _emit_gauntlet_status() -> void:
	var st_def: Dictionary = get_gauntlet_stage_def(current_gauntlet_stage)
	var total_ew: int = (st_def.get("enemy_waves", []) as Array).size()
	var txt: String = "%s | 敵:%d (波%d/%d) | 我:%d" % [
		str(st_def.get("title", "第%d關" % current_gauntlet_stage)),
		get_alive_enemy_count(),
		_gauntlet_enemy_waves_spawned,
		total_ew,
		get_alive_ally_count(),
	]
	if current_gauntlet_stage == 10:
		txt += " | 下波:%.1fs" % maxf(0.0, _gauntlet_ally_wave_timer)
		if _gauntlet_p2_pending:
			txt += " | P2援軍:%.1fs" % maxf(0.0, _gauntlet_p2_delay_timer)
	gauntlet_stage_updated.emit(current_gauntlet_stage, txt)
