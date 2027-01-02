class_name AIUnit
extends CharacterBody3D
## 全陣營 12 種 AI 單位共用控制器（對齊企劃書 6.1 / 6.2 / 7.1 / 7.2 / 8.2 / 9.1 B 節）
## 狀態優先權：DISABLED > COMMANDED > EVADE_AOE / KITE > AUTO_ENGAGE

enum AIState {
	AUTO_ENGAGE,
	EVADE_AOE,
	KITE,
	COMMANDED,
	DISABLED,
}

const KNOCKBACK_DURATION: float = 0.20
const DEATH_CLEANUP_DURATION: float = 0.50
const HURT_STUN_DURATION: float = 0.20
const BASE_DETECT_RANGE: float = 16.0
const ASSASSIN_STEALTH_BREAK_DIST: float = 3.5
const ASSASSIN_ISOLATED_DELAY: float = 1.5
const ASSASSIN_AMBUSH_ABORT_CD: float = 2.0

@export var data: UnitData
## 敵方小怪群追擊手感調校參數（移速預設 1.0 與我方基準 3.5 m/s 對齊，全部乘算 Engine.time_scale）
@export var mob_chase_speed_mult: float = 1.0         # 小怪追擊移速倍率（1.0 = 與所有單位統一基準 3.5 m/s）
@export var mob_post_attack_pause: float = 0.32       # 小怪攻擊收招後短暫停頓（秒）
@export var mob_attack_cd_jitter_max: float = 0.35    # 攻擊冷卻錯峰隨機延遲上限（秒）
@export var swarm_separation_radius: float = 1.45     # 同陣營小怪主動分離半徑（公尺）
@export var swarm_separation_strength: float = 2.60   # 同陣營小怪分離推力（m/s）
@export var swarm_max_close_attackers: int = 0        # 目標近身圍攻槽位上限（超過者於外圈待機錯峰）
@export var swarm_standoff_buffer: float = 1.15       # 外圈待機額外緩衝距離（公尺）
## 破坦法師（腐化術士／聖焰法師）百分比 DoT 單跳傷害上限（預設 30.0，每 0.5s 結算 = 首領上限 60 DPS）
@export var max_dot_tick_damage: float = 30.0
## 盾兵／腐化盾兵「反圍毆被動」：每有 1 名敵方近戰貼身，受到基礎小兵傷害額外減免 10%（上限 40%，DoT 不適用）
@export var shield_anti_swarm_dr_per_melee: float = 0.10
@export var shield_anti_swarm_dr_cap: float = 0.40

var collision_radius: float = 0.35
var collision_tier: int = 1
var effective_max_hp: float = 100.0
var effective_atk_mult: float = 1.0
var effective_spd_mult: float = 1.0
var current_hp: float = 100.0
var is_dead: bool = false
var boss_wave_id: int = 0
var last_damage_cause: String = "other"
var _ooc_timer: float = 0.0
var _boss_swarm_target: Node3D = null
var _boss_swarm_lock_timer: float = 0.0
var current_state: AIState = AIState.AUTO_ENGAGE

## 木頭人測試模式（原地站樁不移動、不反擊，血量歸零或脫戰 3.5s 自動回滿）
var is_dummy_passive: bool = false
var is_dummy_immortal: bool = false
var _dummy_idle_regen_timer: float = 0.0

## Debug Window 手動空投特種兵屬性（is_special_unit = true 時不計入 MOBA 50 隻上限）
var is_special_unit: bool = false
var special_preset_id: String = ""
var special_display_name: String = ""
var special_hp_scale: float = 1.0
var special_atk_scale: float = 1.0
var special_visual_scale: float = 1.0
var special_tint: Color = Color.WHITE
var is_healer_special: bool = false
var is_enemy_human_override: bool = false
var last_killer_id: String = "other"
var last_killer_side: String = ""
var _special_tier_override: int = 0
var _healer_pulse_timer: float = 1.2
var _base_visual_scale: Vector3 = Vector3.ONE

## Phase 2 絕對命令接口（Phase 1 預設 "NONE"）
var rts_command_type: String = "NONE"          # "NONE" / "EVADE_PRIORITY" / "HOLD_POSITION" / "ALL_OUT_ATTACK"
var rts_command_timer: float = 0.0
var rts_focus_target: Node3D = null
var rts_focus_timer: float = 0.0
var _rts_aura_ring: MeshInstance3D = null
var _rts_aura_mat: StandardMaterial3D = null
var _hold_anchor: Vector3 = Vector3.ZERO

## 地面紅圈單次擲骰記錄（aoe_id -> true，防邊緣抖動）
var rolled_aoe_ids: Dictionary = {}
var _evade_target_pos: Vector3 = Vector3.ZERO
var _evade_timer: float = 0.0

## 目標與戰鬥計時器（使用 Variant 避免目標 queue_free 後觸發強型別 previously freed 錯誤）
var current_target: Variant = null
var forced_taunt_target: Variant = null         # H1 嘲諷白名單（供權杖聖盾近衛 Q 跳砸嘲諷使用）
var taunt_timer: float = 0.0                    # 乘算 Engine.time_scale（普通 2.5s / 首領 1.2s）
var _retarget_timer: float = 0.0
var _basic_cd_timer: float = 0.0
var _post_attack_pause_timer: float = 0.0
var _skill_cooldowns: Dictionary = {}

## MAGE-01 腐化術士狀態
var _mage_burst_center: Vector3 = Vector3.ZERO
var _mage_burst_aoe_id: int = 0
var _mage_burst_telegraph_sprite: Sprite3D = null
var _mage_blink_dest: Vector3 = Vector3.ZERO
var _mage_mire_center: Vector3 = Vector3.ZERO
var _mage_mire_recover_timer: float = 0.0
var _mage_v2_last_burst_hit_time: float = -1.0
var _corrupt_dot_vfx_sprite: Sprite3D = null
var _corrupt_dot_vfx_stacks: int = 0
var _corrupt_dot_vfx_elapsed: float = 0.0
var _corrupt_armor_break_vfx_sprite: Sprite3D = null
var _corrupt_armor_break_vfx_elapsed: float = 0.0
## MAGE-04 索命咒 death_curse 引導狀態
var _death_curse_target: Node3D = null
var _death_curse_elapsed: float = 0.0
var _death_curse_tick_acc: float = 0.0
var _death_curse_hero_basic_dmg: float = 0.0
var _death_curse_anim_elapsed: float = 0.0
var _death_curse_start_done: bool = false
var _pending_curse_interrupt_source: String = ""
var _death_curse_tether_tiles: Array[Sprite3D] = []
var _death_curse_cap_mage: Sprite3D = null
var _death_curse_cap_target: Sprite3D = null
var _death_curse_mark_sprite: Sprite3D = null
var _death_curse_vfx_elapsed: float = 0.0
## SP-REWORK-v3.4：holy_beacon 獨立護盾槽、root 定身腳底 Sprite3D、新技能狀態
var holy_beacon_shield: float = 0.0
var holy_beacon_timer: float = 0.0
var _root_vfx_sprite: Sprite3D = null
var _root_vfx_elapsed: float = 0.0
var _holy_beacon_bubble_sprite: Sprite3D = null
var _holy_beacon_bubble_elapsed: float = 0.0
var _flame_blast_pending_timer: float = -1.0
var _flame_blast_pending_origin: Vector3 = Vector3.ZERO
var _shield_leap_phase: String = ""
var _shield_leap_start: Vector3 = Vector3.ZERO
var _shield_leap_target_pos: Vector3 = Vector3.ZERO
var _shield_leap_elapsed: float = 0.0
var _shield_leap_dur: float = 0.30
var _shield_leap_arc: float = 2.2
var _shield_leap_cancelled_by_parry: bool = false
var _ambush_dash_target: Node3D = null
var _ambush_dash_start: Vector3 = Vector3.ZERO
var _ambush_dash_end: Vector3 = Vector3.ZERO
var _ambush_dash_elapsed: float = 0.0
var _ambush_dash_dur: float = 0.25
var _ambush_is_fallback: bool = false
var _blade_bounce_target: Node3D = null
var _holy_beam_target: Node3D = null
var _holy_beam_elapsed: float = 0.0
var _holy_beam_tick_acc: float = 0.0
var _holy_beam_hero_basic_dmg: float = 0.0
var _last_hit_from_cav_or_spitter: bool = false

## 動作前搖／衝刺／特殊狀態
var _active_action_name: String = ""
var _action_timer: float = 0.0
var _action_windup: float = 0.50
var _action_total: float = 0.0
var _action_fired: bool = false
var _action_glint_fired: bool = false
var _use_frame_driven_attack: bool = false
var _attack_frame_spec: Dictionary = {}
var _hold_started: bool = false
var _hold_remaining: float = 0.0
var _hitbox_active: bool = false
var _in_recovery: bool = false
var _action_dir: Vector3 = Vector3.RIGHT
var _action_dash_speed: float = 0.0
var _is_directional_charge: bool = false
var _charge_hit_targets: Array = []
var _charge_dist_remaining: float = 0.0
var _charge_speed_damp: float = 1.0
var _charge_max_hits: int = -1
var _charge_indicator: Node3D = null
var _charge_indicator_sprite: Sprite3D = null
## CAVALRY-01 v2：二連折返破陣衝鋒狀態機與近戰受擊追蹤
var _cav_charge_phase: String = ""            # "" / "windup1" / "leg1" / "turn" / "leg2" / "recovery"
var _cav_phase_timer: float = 0.0
var _cav_out_dir: Vector3 = Vector3.RIGHT
var _cav_return_dir: Vector3 = Vector3.LEFT
var _cav_turn_glint_fired: bool = false
var _cav_turn_flipped: bool = false
var _cav_last_melee_dmg_age: float = 999.0
## SPITTER-01 v2：腐化刺兵貫穿主刺與撤退狀態
var _spitter_pierce_target: Variant = null
var _spitter_pierce_glint_fired: bool = false
var _spitter_retreat_dir: Vector3 = Vector3.ZERO
var _spitter_retreat_timer: float = 0.0
var _charge_indicator_t: float = 0.0
var _multi_hit_remaining: int = 0

## 腐化狼專屬「指定飛撲（wolf_pounce）」狀態（前搖霸體＋起跳鎖點＋跨排躍撲＋2.0m AOE＋流血/僵直/緩速）
var _pounce_phase: String = ""                 # "" / "windup" / "leap"
var _pounce_target: Variant = null
var _pounce_timer: float = 0.0
var _pounce_windup: float = 0.50
var _pounce_start_pos: Vector3 = Vector3.ZERO
var _pounce_landing_pos: Vector3 = Vector3.ZERO
var _pounce_dir: Vector3 = Vector3.LEFT
var _pounce_total_dist: float = 0.0
var _pounce_dist_remaining: float = 0.0
var _pounce_leap_speed: float = 18.0
var _pounce_cancelled_by_parry: bool = false
var _pounce_telegraph_sprite: Sprite3D = null

## 腐化狼 basic_claw 鎖定短突進狀態（0.0～0.16s 微調朝向；0.16～0.32s 等速 7.5 m/s 突進上限 1.2m）
var _wolf_claw_active: bool = false
var _wolf_claw_target: Variant = null
var _wolf_claw_elapsed: float = 0.0
var _wolf_claw_dir_locked: bool = false
var _wolf_claw_lunge_dist: float = 0.0
var _wolf_claw_lunge_stopped: bool = false

## 聖焰法師引導型火焰噴槍狀態（4.0s 持續追蹤＋直線貫穿破坦 DoT）
var _beam_channel_active: bool = false
var _beam_elapsed: float = 0.0
var _beam_duration: float = 4.0
var _beam_tick_acc: float = 0.0
var _beam_range: float = 11.0
var _beam_half_width: float = 0.95
var _beam_tick_interval: float = 0.40
var _beam_target: Variant = null
var _beam_dir: Vector3 = Vector3.RIGHT
var _beam_root: Node3D = null
var _beam_sprites: Array[Sprite3D] = []

## 腐化盾兵小範圍腐化光環（預設 3/sec，不累暈，附暗紫色地面圈圈）
var _has_corrupt_aura: bool = false
var _corrupt_aura_dps: float = 3.0
var _corrupt_aura_radius: float = 2.6
var _corrupt_aura_tick: float = 0.5
var _corrupt_aura_acc: float = 0.0
var _corrupt_aura_time: float = 0.0
var _corrupt_aura_root: Node3D = null
var _corrupt_aura_disc_mat: StandardMaterial3D = null
var _multi_hit_interval: float = 0.0
var _multi_hit_mult: float = 0.5
var _multi_hit_stun: float = 1.0

var _shield_guard_timer: float = 0.0
var _shield_dr: float = 0.60
## SHIELD-01（ally_shield 專用，enemy_shield 不啟用）：MH 情境權重 AI、三招時間軸、raise_shield_v2 舉盾與破盾／盾擊波
var _shield_shared_lock_timer: float = 0.0
var _shield_vuln_timer: float = 0.0
var _shield_vuln_bonus: float = 0.0
var _shield_v2_guard_active: bool = false
var _shield_v2_guard_timer: float = 0.0
var _shield_v2_raw_taken: float = 0.0
var _shield_v2_back_dmg: float = 0.0
var _shield_v2_front_dmg: float = 0.0
var _shield_v2_taunted_units: Array[Node] = []
var _shield_v2_barrier_sprite: Sprite3D = null
var _shield_v2_barrier_anim_t: float = 0.0
var _s2_phase: String = ""
var _s2_flash_fired: bool = false
var _s2_hit_mask: int = 0
var _s2_lunge_dir: Vector3 = Vector3.RIGHT
var _s2_lunge_dist_moved: float = 0.0
var _s2_lunge_stopped: bool = false
var _s3_center: Vector3 = Vector3.ZERO
var _s3_aoe_id: int = -1
var _s3_telegraph_sprite: Sprite3D = null
var _s2_pending_action: String = ""
var _s2_turn_timer: float = 0.0
var shield_v2_record_decisions: bool = false
var _shield_v2_decision_log: Array[String] = []
var _shield_v2_m2_avail_decisions: int = 0
var _shield_v2_m2_picked_when_avail: int = 0
var _shield_v2_last_hit_times: Dictionary = {}
# SHIELD-02：腐化盾兵（enemy_shield）舉盾累積破盾、光環強化層數與獨立衝鋒狀態
var _cs_guard_active: bool = false
var _cs_guard_timer: float = 0.0
var _cs_guard_raw_cumul: float = 0.0
var _cs_taunted_units: Array[Node] = []
var _cs_aura_stacks: int = 0
var _cs_aura_stack_timer: float = 0.0
var _cs_barrier_sprite: Sprite3D = null
var _cs_barrier_anim_t: float = 0.0
var _cs_aura_sprite: Sprite3D = null
var _cs_aura_anim_t: float = 0.0
var _cs_slam_phase: String = ""
var _cs_slam_traveled: float = 0.0
var _rts_shield_wall_dr: float = 0.0
var _rts_shield_wall_dr_timer: float = 0.0
## RTS 主動魔法 E「治癒之泉」獨立護盾與 8 跳 HoT 計時（與他招護盾完全隔離）
var magic_spring_shield: float = 0.0
var _magic_spring_ticks_left: int = 0
var _magic_spring_tick_timer: float = 0.0
var _breakthrough_speed_timer: float = 0.0
## 我方刺客「偷襲部隊」潛行待命與突襲目標防呆狀態
var _is_stealth_standby: bool = false
var _isolated_stealth_timer: float = 0.0
var _ambush_flank_sign: float = 1.0
var _ambush_target: Variant = null
var _hurt_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
var _counter_stagger_timer: float = 0.0
var _knockback_timer: float = 0.0
var _knockback_duration: float = KNOCKBACK_DURATION
var _knockback_speed: float = 0.0
var _knockback_dir: Vector3 = Vector3.ZERO
## 長矛柄擊「保齡球碰撞效應」擊飛狀態（0.5s 內撞到其他同陣營單位造成 0.3x 傷＋0.6s 硬直＋40% 緩速）
var _bowling_timer: float = 0.0
var _bowling_attacker: Variant = null
var _bowling_damage: float = 0.0
var _bowling_stagger: float = 0.6
var _bowling_slow_duration: float = 2.0
var _bowling_hit_targets: Array = []
var _facing_dir: Vector3 = Vector3.RIGHT
var _normal_collision_mask: int = 1

## 視覺節點參照
var _anim_sprite: AnimatedSprite3D = null
var _sprite_is_wide: bool = false
var _sprite_offset_x: float = 0.0
var _sprite_offset_y: float = 0.0
var _placeholder_mats: Array[StandardMaterial3D] = []
var _placeholder_base_colors: Array[Color] = []
var _hp_bar_fill: MeshInstance3D = null
var _stun_bar_fill: MeshInstance3D = null
var _rvo_velocity: Vector3 = Vector3.ZERO
var _has_rvo_velocity: bool = false
var _prev_visual_pos: Vector3 = Vector3.ZERO
var _stone_slime_behavior: StoneSlimeBossBehavior = null

@onready var body_col: CollisionShape3D = $CollisionShape3D
@onready var hurtbox: Area3D = $Hurtbox
@onready var hurtbox_col: CollisionShape3D = $Hurtbox/CollisionShape3D
@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var status_manager: StatusManager = $StatusManager
@onready var stun_component: StunComponent = $StunComponent
@onready var visual_root: Node3D = $VisualRoot
@onready var ground_facing_indicator: GroundFacingIndicator = $GroundFacingIndicator
@onready var overhead_root: Node3D = $OverheadUI
@onready var name_label: Label3D = $OverheadUI/NameLabel


func setup(unit_data: UnitData) -> void:
	data = unit_data


func set_dummy_mode(passive: bool, immortal: bool = true) -> void:
	is_dummy_passive = passive
	is_dummy_immortal = immortal
	if passive:
		_cancel_current_action()
		current_target = null
		velocity = Vector3.ZERO


func configure_special_preset(preset: Dictionary) -> void:
	is_special_unit = true
	special_preset_id = str(preset.get("preset_id", ""))
	special_display_name = str(preset.get("display_name", ""))
	special_hp_scale = maxf(0.25, float(preset.get("hp_scale", 1.0)))
	special_atk_scale = maxf(0.25, float(preset.get("atk_scale", 1.0)))
	special_visual_scale = maxf(0.6, float(preset.get("visual_scale", 1.0)))
	var tint_val: Variant = preset.get("tint", Color.WHITE)
	if tint_val is Color:
		special_tint = tint_val as Color
	is_healer_special = bool(preset.get("is_healer", false))
	_special_tier_override = int(preset.get("collision_tier", 0))


## 判定是否為基礎小兵（我方槍兵/弓兵、敵方腐化村民/腐化植物；排除手動空投特種兵）
## 方案 A：基礎小兵攻擊不累積暈眩、不觸發打斷硬直，僅保留純受擊視覺與扣血回饋
func _is_basic_minion() -> bool:
	return data != null and not is_special_unit and data.unit_id in ArenaManager.MINION_UNIT_IDS


func _get_display_name() -> String:
	var base_name: String = special_display_name if not special_display_name.is_empty() else (data.display_name if data != null else "")
	if is_dummy_passive:
		return "[木樁] " + base_name
	return base_name


func _ready() -> void:
	if data == null:
		queue_free()
		return
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	collision_radius = data.collision_radius * (1.0 + maxf(0.0, special_visual_scale - 1.0) * 0.5)
	if _special_tier_override > 0:
		collision_tier = _special_tier_override
	else:
		collision_tier = data.collision_tier if data.collision_tier > 0 else ArenaManager.get_unit_collision_tier(self)
	if is_special_unit:
		add_to_group("special_drop_units")
	var init_mult: float = ArenaManager.get_hp_multiplier_for_unit(data.unit_id)
	effective_max_hp = maxf(1.0, data.max_hp * special_hp_scale * init_mult)
	effective_atk_mult = ArenaManager.get_atk_multiplier_for_unit(data.unit_id)
	effective_spd_mult = ArenaManager.get_spd_multiplier_for_unit(data.unit_id)
	current_hp = effective_max_hp
	_base_visual_scale = Vector3.ONE * special_visual_scale
	_facing_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_hold_anchor = global_position
	_prev_visual_pos = global_position

	# 物理層級（企劃書 7.1 節）：實體碰撞層僅對環境空氣牆，單位推擠交由物理碰撞等級系統結算
	if data.faction == "ally":
		collision_layer = GameEvents.LAYER_ALLY_BODY
		add_to_group("ally_units")
		if is_instance_valid(hurtbox):
			hurtbox.collision_layer = GameEvents.LAYER_ALLY_HURTBOX
			hurtbox.collision_mask = 0
	else:
		collision_layer = GameEvents.LAYER_ENEMY_BODY
		add_to_group("enemy_units")
		if is_instance_valid(hurtbox):
			hurtbox.collision_layer = GameEvents.LAYER_ENEMY_HURTBOX
			hurtbox.collision_mask = 0

	_normal_collision_mask = GameEvents.LAYER_ENVIRONMENT
	collision_mask = _normal_collision_mask

	_configure_collision_shapes()
	_configure_navigation()
	_configure_combat_components()
	_build_visual_representation()
	if is_enemy_human_override:
		_apply_enemy_human_visual_distinction()
	_configure_ground_facing_indicator()
	_build_corrupt_aura_if_needed()
	_build_overhead_bars()
	_init_skill_cooldowns()
	if data.unit_id == "ally_assassin":
		_is_stealth_standby = true
		_isolated_stealth_timer = 0.0
		_ambush_flank_sign = 1.0 if (get_instance_id() % 2 == 0) else -1.0
	if data.unit_id == "boss_stone_slime":
		_stone_slime_behavior = StoneSlimeBossBehavior.new()
		add_child(_stone_slime_behavior)
		_stone_slime_behavior.setup(self)

	GameEvents.ground_aoe_spawned.connect(_on_ground_aoe_spawned)
	if data.is_boss:
		GameEvents.boss_registered.emit(self)


func _configure_ground_facing_indicator() -> void:
	if not is_instance_valid(ground_facing_indicator) or data == null:
		return
	var style: GroundFacingIndicator.FactionStyle
	if data.is_boss:
		style = GroundFacingIndicator.FactionStyle.BOSS
	elif data.faction == "ally":
		style = GroundFacingIndicator.FactionStyle.ALLY
	else:
		style = GroundFacingIndicator.FactionStyle.ENEMY
	ground_facing_indicator.configure(style, data.collision_radius, _facing_dir)


func _configure_collision_shapes() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = data.collision_radius
	cap.height = data.collision_height
	if is_instance_valid(body_col):
		body_col.shape = cap
		body_col.position.y = data.collision_height * 0.5
	if is_instance_valid(hurtbox_col):
		hurtbox_col.shape = cap.duplicate()
		hurtbox_col.position.y = data.collision_height * 0.5


func _configure_navigation() -> void:
	if not is_instance_valid(nav_agent):
		return
	nav_agent.radius = data.collision_radius + 0.04
	nav_agent.max_speed = data.move_speed * effective_spd_mult
	nav_agent.avoidance_enabled = true
	nav_agent.neighbor_distance = 2.6
	nav_agent.max_neighbors = 10
	nav_agent.time_horizon_agents = 0.45
	# 依物理碰撞等級設定 RVO 避讓層級（高優先級無視低優先級避讓，同級／對高級維持避讓）
	var tier: int = clampi(collision_tier, 1, 4)
	nav_agent.avoidance_layers = 1 << (tier - 1)
	var av_mask: int = 0
	for bit_idx in range(tier - 1, 4):
		av_mask |= (1 << bit_idx)
	nav_agent.avoidance_mask = av_mask
	nav_agent.avoidance_priority = 0.25 if tier == 1 else (0.55 if tier == 2 else 0.85)
	nav_agent.velocity_computed.connect(_on_rvo_velocity_computed)


func _configure_combat_components() -> void:
	var basic_minion: bool = _is_basic_minion()
	if is_instance_valid(status_manager):
		status_manager.is_ally_or_player = (data.faction == "ally")
		status_manager.has_ice_cc_dr = data.is_boss        # 僅首領與玩家啟用 8.0s 冰控遞減
		status_manager.immune_to_stun = basic_minion       # 基礎小兵徹底關閉暈眩狀態
		status_manager.empower_bonus = 0.20 if data.faction == "ally" else 0.25
		status_manager.dot_tick.connect(_on_dot_tick)
		status_manager.hot_tick.connect(_on_hot_tick)
		status_manager.status_applied.connect(_on_status_applied)
		status_manager.status_removed.connect(_on_status_removed)

	if is_instance_valid(stun_component):
		stun_component.enabled = not basic_minion
		if basic_minion:
			stun_component.reset()
		else:
			stun_component.configure(effective_max_hp, 4.0)         # 非玩家單位暈眩 4.0s（門檻 = 20% effective_max_hp）
			stun_component.stun_triggered.connect(_on_stun_triggered)


## 即時套用血量倍率調節棒（由不可變基準值單次乘算，按目前血量比例縮放 current_hp，同步更新 20% 暈眩門檻）
func apply_hp_multiplier(mult: float) -> void:
	if data == null or is_dead:
		return
	var ratio: float = clampf(current_hp / maxf(1.0, effective_max_hp), 0.0, 1.0)
	effective_max_hp = maxf(1.0, data.max_hp * special_hp_scale * mult)
	current_hp = clampf(effective_max_hp * ratio, 1.0 if current_hp > 0.0 else 0.0, effective_max_hp)
	if is_instance_valid(stun_component):
		stun_component.update_max_hp(effective_max_hp)


## 即時套用傷害倍率調節棒（由不可變基準值單次乘算，不疊乘舊值）
func apply_atk_multiplier(mult: float) -> void:
	effective_atk_mult = clampf(mult, 0.25, 3.00)


## 即時套用移動速度倍率調節棒（由不可變基準值單次乘算，同步更新 NavigationAgent3D.max_speed）
func apply_spd_multiplier(mult: float) -> void:
	effective_spd_mult = clampf(mult, 0.25, 3.00)
	if is_instance_valid(nav_agent) and data != null:
		nav_agent.max_speed = _get_effective_move_speed()


func _init_skill_cooldowns() -> void:
	_skill_cooldowns.clear()
	if data != null and not data.is_boss and data.unit_id != "enemy_wolf" and mob_attack_cd_jitter_max > 0.0:
		_basic_cd_timer = randf_range(0.0, mob_attack_cd_jitter_max)
	for sk in data.skills.keys():
		# 刺客突襲開局即就緒以便開戰／遠程施法瞬間切入；其餘技能錯開 0.4s～1.2s
		if data.unit_id == "ally_assassin" and sk == "ambush":
			_skill_cooldowns[sk] = 0.0
		else:
			_skill_cooldowns[sk] = randf_range(0.4, 1.2)


func is_alive() -> bool:
	return not is_dead


func is_untargetable() -> bool:
	return is_dead


func is_low_aggro_stealth() -> bool:
	return _is_stealth_standby and not is_dead


## RTS 共鳴策略 v5.1：排除死亡、DISABLED 與權杖隨從
func is_rts_eligible() -> bool:
	if is_dead or data == null or data.faction != "ally" or is_in_group("weapon_minions"):
		return false
	if current_state == AIState.DISABLED:
		return false
	if is_instance_valid(status_manager) and status_manager.is_hard_cc_locked():
		return false
	return true


## RTS 共鳴策略 v5.1：套用盾兵盾陣減傷光環（合併所有減傷後硬上限 60%）
func apply_rts_shield_wall_dr(dr: float, duration: float) -> void:
	if is_dead or data == null or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	_rts_shield_wall_dr = maxf(_rts_shield_wall_dr, clampf(dr, 0.0, 0.35))
	_rts_shield_wall_dr_timer = maxf(_rts_shield_wall_dr_timer, duration)


## RTS 主動魔法 Q「戰場號令」：移速/攻速 +25%、鎖血最低 1 HP（6.0s 刷新，絕不作用於英雄／權杖隨從）
func apply_rts_battle_frenzy(duration: float = 6.0) -> void:
	if is_dead or data == null or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	if is_instance_valid(status_manager):
		status_manager.apply_status("battle_frenzy", duration)


## RTS 主動魔法 E「治癒之泉」：立即覆寫 20% Max HP 專屬護盾＋8 跳 × 0.5s (+3.75% Max HP)；第 8 跳先補血再清護盾
func apply_rts_healing_spring() -> void:
	if is_dead or data == null or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	magic_spring_shield = effective_max_hp * 0.20
	_magic_spring_ticks_left = 8
	_magic_spring_tick_timer = 0.5
	if is_instance_valid(status_manager):
		status_manager.apply_status("healing_spring", 4.0)


## RTS 主動魔法 R「時間凝滯」：獨立 time_stasis（不吃 8s 冰控遞減），立刻中斷動作並清除衝鋒殘速與進行中 Hitbox
func apply_rts_time_stasis(duration: float) -> void:
	if is_dead or data == null or data.faction != "enemy":
		return
	_cancel_current_action()
	_knockback_timer = 0.0
	_knockback_speed = 0.0
	_action_dash_speed = 0.0
	_is_directional_charge = false
	_hitbox_active = false
	velocity = Vector3.ZERO
	if is_instance_valid(status_manager):
		status_manager.apply_status("time_stasis", duration)


func _break_assassin_stealth() -> void:
	if _is_stealth_standby:
		_is_stealth_standby = false
		_isolated_stealth_timer = 0.0


## Phase 2/3 絕對命令覆寫接口（企劃書 2.2 / 6.2 節）
func apply_rts_command(command_type: String, duration: float = 8.0) -> void:
	if is_dead or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	rts_command_type = command_type
	rts_command_timer = duration
	_hold_anchor = global_position
	if command_type == "HOLD_POSITION" and data.unit_id == "ally_shield":
		_shield_guard_timer = maxf(_shield_guard_timer, minf(duration, 3.0))
	_update_rts_aura_visual()


## Phase 3 RTS 指定集火目標（支援敵方單位與場上可破壞石頭 DestructibleStone）
func apply_rts_focus_target(target_node: Node3D, duration: float = 8.0) -> void:
	if is_dead or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	if not is_instance_valid(target_node):
		return
	rts_focus_target = target_node
	rts_focus_timer = duration
	rts_command_type = "ALL_OUT_ATTACK"
	rts_command_timer = maxf(rts_command_timer, duration)
	_update_rts_aura_visual()


## Phase 3 RTS 點地移動駐守
func apply_rts_hold_point(world_pos: Vector3, duration: float = 8.0) -> void:
	if is_dead or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	rts_focus_target = null
	rts_focus_timer = 0.0
	rts_command_type = "HOLD_POSITION"
	rts_command_timer = duration
	_hold_anchor = ArenaManager.clamp_to_arena_oval(Vector3(world_pos.x, 0.0, world_pos.z), 0.7)
	_update_rts_aura_visual()


## RTS 共鳴策略 v5.1：6 兵種定案執行（固定總輸出 100%~140% 封頂並單隻均分，嚴禁二次方膨脹）
func execute_rts_resonance_v51(strategy_id: String, spec: Dictionary, slot_index: int, total_responders: int) -> void:
	if not is_rts_eligible():
		return
	var n_alive: int = maxi(1, int(spec.get("n_alive", total_responders)))
	var k: int = mini(maxi(int(spec.get("k", mini(maxi(n_alive - 1, 0), 4))), 0), 4)
	var dmg_scale: float = float(spec.get("dmg_scale", 1.0 + 0.1 * float(k)))
	var base_atk: float = data.base_damage * special_atk_scale * effective_atk_mult
	var p1_in: Vector3 = spec.get("p1", global_position) as Vector3
	var p1: Vector3 = ArenaManager.clamp_to_arena_oval(Vector3(p1_in.x, 0.0, p1_in.z), 0.7)
	var p2_in: Vector3 = spec.get("p2", Vector3.ZERO) as Vector3
	var target_node: Node3D = spec.get("target_node", null) as Node3D
	var angle: float = (TAU * float(slot_index)) / float(n_alive)

	match strategy_id:
		"ally_spearman":
			# ① 槍兵｜30｜◎ 指定目標｜總傷 3.0x × (1+0.1k) 均分、暈眩 2.0x × (1+0.05k)、圍 1.6m 安全點三連刺、支援石頭
			var center: Vector3 = Vector3(target_node.global_position.x, 0.0, target_node.global_position.z) if is_instance_valid(target_node) else p1
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(center + Vector3(cos(angle), 0.0, sin(angle)) * 1.6, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = (center - global_position).normalized() if global_position.distance_squared_to(center) > 0.01 else Vector3.RIGHT
			_play_sprite_anim(&"attack")
			var per_dmg: float = (base_atk * 3.0 * dmg_scale) / float(n_alive)
			var stun_mult: float = 2.0 * (1.0 + 0.05 * float(k))
			var kb: float = 1.0 if slot_index == 0 else 0.0
			if is_instance_valid(target_node):
				apply_rts_focus_target(target_node, 5.0)
				if target_node.has_method("receive_damage"):
					var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, per_dmg, stun_mult, true, kb)
					pkt.set_source_position(global_position)
					target_node.call("receive_damage", pkt)
		"ally_archer":
			# ② 弓兵｜30｜◯ 指定區塊 (r=4.0m)｜總直傷 2.0x × (1+0.1k) 均分＋燃燒 DoT 5.0s + floor(k/2)*0.5s (上限 6.0s)
			var retreat_dir: Vector3 = Vector3(global_position.x - p1.x, 0.0, global_position.z - p1.z)
			retreat_dir = retreat_dir.normalized() if retreat_dir.length_squared() > 0.01 else Vector3.LEFT
			var side_dir := Vector3(-retreat_dir.z, 0.0, retreat_dir.x)
			var spread: float = (float(slot_index) - float(n_alive - 1) * 0.5) * 0.95
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(p1 + retreat_dir * 6.0 + side_dir * spread, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = (p1 - global_position).normalized() if global_position.distance_squared_to(p1) > 0.01 else Vector3.RIGHT
			_play_sprite_anim(&"attack")
			var per_dmg: float = (base_atk * 2.0 * dmg_scale) / float(n_alive)
			var burn_dur: float = 5.0 + float(k / 2) * 0.5
			for hit_n in _collect_enemies_and_stones_in_radius(p1, 4.0):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.PROJECTILE, per_dmg, 0.8, true, 0.0)
				pkt.set_source_position(global_position)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
				var sm: Variant = hit_n.get("status_manager")
				if sm != null and sm.has_method("apply_status"):
					if sm.call("apply_status", "burn", burn_dur, 12.0) and sm.has_method("set_status_applier"):
						sm.call("set_status_applier", "burn", false, data.faction, data.unit_id)
		"ally_holy_mage":
			# ③ 聖焰法師｜45｜◯ 指定區塊 (r=4.0m)｜面向區塊詠唱（噴柱由 RtsTacticalController 維持 4.0~5.0s）
			var dur: float = 4.0 + float(k / 2) * 0.5
			var to_z := Vector3(p1.x - global_position.x, 0.0, p1.z - global_position.z)
			if to_z.length_squared() > 0.01:
				_facing_dir = to_z.normalized()
			_play_sprite_anim(&"skill_beam_cast")
			apply_rts_hold_point(global_position, dur)
		"ally_shield":
			# ④ 盾兵｜45｜⟶ 指定路徑 (2-step)｜p1 中心、p1→p2 法線朝向、垂直 6.0m 盾牆、持續 5.0+0.5k (上限 7.0s)
			var normal_v := Vector3(p2_in.x - p1.x, 0.0, p2_in.z - p1.z)
			normal_v = normal_v.normalized() if normal_v.length_squared() > 0.0001 else Vector3.RIGHT
			var perp := Vector3(-normal_v.z, 0.0, normal_v.x)
			var span: float = minf(6.0, float(maxi(0, n_alive - 1)) * 1.2)
			var t_frac: float = 0.0 if n_alive <= 1 else (float(slot_index) / float(n_alive - 1) - 0.5)
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(p1 + perp * (t_frac * span), 0.7)
			var dur: float = 5.0 + 0.5 * float(k)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = normal_v
			_shield_guard_timer = maxf(_shield_guard_timer, dur)
			_play_sprite_anim(&"skill_shield_raise")
			apply_rts_hold_point(dest, dur)
		"ally_cavalry":
			# ⑤ 騎兵｜45｜⟶ 指定路徑 (2-step)｜p1→p2 (寬 3.2m, 1~3m 自動延伸至 3m, 上限 12m, 橢圓裁剪)、總傷 2.5x 均分、KB 2.5m、暈眩 2.0x*(1+0.1k)
			var raw_v := Vector3(p2_in.x - p1.x, 0.0, p2_in.z - p1.z)
			var fwd: Vector3 = raw_v.normalized() if raw_v.length_squared() > 0.0001 else Vector3.RIGHT
			var clamped_len: float = clampf(raw_v.length(), 3.0, 12.0)
			var end_pt: Vector3 = ArenaManager.clamp_to_arena_oval(p1 + fwd * clamped_len, 0.7)
			var perp := Vector3(-fwd.z, 0.0, fwd.x)
			var wedge: float = (float(slot_index) - float(n_alive - 1) * 0.5) * 0.9
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(end_pt + perp * wedge, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = fwd
			_play_sprite_anim(&"skill_charge")
			apply_rts_command("ALL_OUT_ATTACK", 5.0)
			var per_dmg: float = (base_atk * 2.5 * dmg_scale) / float(n_alive)
			var stun_mult: float = 2.0 * (1.0 + 0.1 * float(k))
			var kb: float = 2.5 if slot_index == 0 else 0.0
			for hit_n in _collect_enemies_and_stones_in_segment(p1, end_pt, 1.6):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, per_dmg, stun_mult, true, kb)
				pkt.set_source_position(p1 - fwd * 1.0)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
		"ally_assassin":
			# ⑥ 刺客｜45｜◎ 指定目標｜瞬移背刺鎖定目標（總傷 3.2x × (1+0.1k) 均分；目標提前死亡改打 3.0m 內最近敵人；支援石頭不吃背刺加成）
			var prey: Node3D = target_node
			var prey_alive: bool = is_instance_valid(prey) and (not prey.has_method("is_alive") or prey.call("is_alive") == true)
			if not prey_alive:
				prey = _find_nearest_enemy_in_radius(p1, 3.0)
			if is_instance_valid(prey):
				var p_pos := Vector3(prey.global_position.x, 0.0, prey.global_position.z)
				var behind_off := Vector3(cos(angle), 0.0, sin(angle)) * 1.1
				var pf: Variant = prey.get("_facing_dir")
				if pf is Vector3 and (pf as Vector3).length_squared() > 0.01 and not prey.is_in_group("destructible_stones"):
					var back_dir: Vector3 = -(pf as Vector3).normalized()
					var side_v := Vector3(-back_dir.z, 0.0, back_dir.x)
					var fan: float = (float(slot_index) - float(n_alive - 1) * 0.5) * 0.55
					behind_off = back_dir * 1.15 + side_v * fan
				var dest: Vector3 = ArenaManager.clamp_to_arena_oval(p_pos + behind_off, 0.7)
				global_position = Vector3(dest.x, 0.0, dest.z)
				_facing_dir = (p_pos - global_position).normalized() if global_position.distance_squared_to(p_pos) > 0.01 else Vector3.RIGHT
				_play_sprite_anim(&"skill_ambush")
				var per_dmg: float = (base_atk * 3.2 * dmg_scale) / float(n_alive)
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, per_dmg, 1.4, true, 0.0)
				pkt.set_source_position(global_position)
				if prey.has_method("receive_damage"):
					prey.call("receive_damage", pkt)
				apply_rts_focus_target(prey, 5.0)
	_update_rts_aura_visual()


func _collect_enemies_and_stones_in_radius(center: Vector3, radius: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen: Dictionary = {}
	for grp in ["enemy_units", "destructible_stones"]:
		for node in get_tree().get_nodes_in_group(grp):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if seen.has(node.get_instance_id()):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var tr_v: Variant = n3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.45
			if Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length() <= radius + tr:
				seen[node.get_instance_id()] = true
				out.append(n3)
	return out


func _collect_enemies_and_stones_in_segment(seg_a: Vector3, seg_b: Vector3, half_width: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen: Dictionary = {}
	var a2 := Vector2(seg_a.x, seg_a.z)
	var b2 := Vector2(seg_b.x, seg_b.z)
	var ab := b2 - a2
	var ab_len_sq: float = maxf(0.0001, ab.length_squared())
	for grp in ["enemy_units", "destructible_stones"]:
		for node in get_tree().get_nodes_in_group(grp):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if seen.has(node.get_instance_id()):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var p2 := Vector2(n3.global_position.x, n3.global_position.z)
			var t: float = clampf((p2 - a2).dot(ab) / ab_len_sq, 0.0, 1.0)
			var closest: Vector2 = a2 + ab * t
			var tr_v: Variant = n3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.45
			if p2.distance_to(closest) <= half_width + tr:
				seen[node.get_instance_id()] = true
				out.append(n3)
	return out


func _find_nearest_enemy_in_radius(center: Vector3, radius: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = radius
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length()
		if d <= best_d:
			best_d = d
			best = n3
	return best


## Phase 3 RTS F 鍵 5 兵種共鳴策略實戰執行（舊介面保留相容）
func execute_rts_resonance_action(strategy_id: String, target_pos: Vector3, target_node: Node3D, slot_index: int, total_responders: int) -> void:
	if is_dead or data == null or data.faction != "ally" or is_in_group("weapon_minions"):
		return
	var base_atk: float = data.base_damage * special_atk_scale * effective_atk_mult
	var clamped_target: Vector3 = ArenaManager.clamp_to_arena_oval(Vector3(target_pos.x, 0.0, target_pos.z), 0.9)
	var angle: float = (TAU * float(slot_index)) / float(maxi(1, total_responders))
	match strategy_id:
		"ally_spearman":
			# 槍兵共鳴（40，上限 8）：跳至目標周圍並對目標／鄰近敵發動三連刺
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(clamped_target + Vector3(cos(angle), 0.0, sin(angle)) * 1.65, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = (clamped_target - global_position).normalized() if global_position.distance_squared_to(clamped_target) > 0.01 else Vector3.RIGHT
			_play_sprite_anim(&"attack")
			if is_instance_valid(target_node):
				apply_rts_focus_target(target_node, 5.0)
			for hit_n in _collect_enemies_in_radius(clamped_target, 2.8):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, base_atk * 2.4, 1.4, true, 1.2)
				pkt.set_source_position(global_position)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
		"ally_archer":
			# 弓兵共鳴（40，上限 8）：跳至目標點後方齊射火箭雨＋留 5s 火焰地面 DoT
			var retreat_dir: Vector3 = (global_position - clamped_target)
			retreat_dir.y = 0.0
			retreat_dir = retreat_dir.normalized() if retreat_dir.length_squared() > 0.01 else Vector3.LEFT
			var side_dir := Vector3(-retreat_dir.z, 0.0, retreat_dir.x)
			var spread: float = (float(slot_index) - float(total_responders - 1) * 0.5) * 1.0
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(clamped_target + retreat_dir * 6.0 + side_dir * spread, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = (clamped_target - global_position).normalized()
			_play_sprite_anim(&"attack")
			if is_instance_valid(target_node):
				apply_rts_focus_target(target_node, 5.0)
			for hit_n in _collect_enemies_in_radius(clamped_target, 3.2):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.PROJECTILE, base_atk * 1.4, 0.8, true, 0.0)
				pkt.set_source_position(global_position)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
				var sm: Variant = hit_n.get("status_manager")
				if sm != null and sm.has_method("apply_status"):
					sm.call("apply_status", "burn", 5.0, 12.0)
		"ally_shield":
			# 盾兵共鳴（60，上限 5）：排成一排架盾 5s 並擊退周圍近敵
			var line_offset: float = (float(slot_index) - float(total_responders - 1) * 0.5) * 1.35
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(clamped_target + Vector3(0.0, 0.0, line_offset), 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_shield_guard_timer = maxf(_shield_guard_timer, 5.0)
			apply_rts_hold_point(dest, 5.0)
			for hit_n in _collect_enemies_in_radius(dest, 2.8):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, base_atk * 1.2, 1.5, true, 3.0)
				pkt.set_source_position(global_position)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
		"ally_cavalry":
			# 騎兵共鳴（60，上限 5）：排成箭頭長距離穿透衝鋒並大量累暈
			var charge_dir: Vector3 = (clamped_target - global_position)
			charge_dir.y = 0.0
			charge_dir = charge_dir.normalized() if charge_dir.length_squared() > 0.01 else Vector3.RIGHT
			var side_dir := Vector3(-charge_dir.z, 0.0, charge_dir.x)
			var wedge: float = (float(slot_index) - float(total_responders - 1) * 0.5) * 1.25
			var dest: Vector3 = ArenaManager.clamp_to_arena_oval(clamped_target + charge_dir * 2.5 + side_dir * wedge, 0.7)
			global_position = Vector3(dest.x, 0.0, dest.z)
			_facing_dir = charge_dir
			_play_sprite_anim(&"skill_charge")
			apply_rts_command("ALL_OUT_ATTACK", 5.0)
			for hit_n in _collect_enemies_in_radius(clamped_target, 3.6):
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, base_atk * 2.0, 2.5, true, 2.5)
				pkt.set_source_position(global_position - charge_dir * 2.0)
				if hit_n.has_method("receive_damage"):
					hit_n.call("receive_damage", pkt)
		"ally_assassin":
			# 刺客共鳴（60，上限 5）：優先暗殺敵方遠程（小兵即死、特種 50% Max HP、首領 15% 封頂）
			var prey: Node3D = _find_resonance_assassin_target(clamped_target, target_node)
			if is_instance_valid(prey):
				var behind: Vector3 = ArenaManager.clamp_to_arena_oval(prey.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 1.1, 0.7)
				global_position = Vector3(behind.x, 0.0, behind.z)
				_facing_dir = (prey.global_position - global_position).normalized()
				_play_sprite_anim(&"skill_ambush")
				var prey_data: Variant = prey.get("data")
				var prey_max: float = float(prey.get("effective_max_hp")) if prey.get("effective_max_hp") != null else 100.0
				var dmg: float = base_atk * 2.5
				if prey_data != null:
					if bool(prey_data.get("is_boss")):
						dmg = minf(prey_max * 0.15, 220.0)
					elif int(prey_data.get("unit_tier")) >= 2:
						dmg = prey_max * 0.50
					else:
						dmg = prey_max * 1.50
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, 1.5, true, 0.0)
				pkt.set_source_position(global_position)
				if prey.has_method("receive_damage"):
					prey.call("receive_damage", pkt)
				apply_rts_focus_target(prey, 5.0)
	_update_rts_aura_visual()


func _collect_enemies_in_radius(center: Vector3, radius: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		if Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length() <= radius:
			out.append(n3)
	return out


func _find_resonance_assassin_target(center: Vector3, preferred: Node3D) -> Node3D:
	var best_ranged: Node3D = null
	var best_ranged_d: float = INF
	var best_any: Node3D = null
	var best_any_d: float = INF
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length()
		var ud: Variant = n3.get("data")
		var is_ranged: bool = (ud != null and float(ud.get("attack_range")) >= 5.0)
		if is_ranged and d < best_ranged_d:
			best_ranged_d = d
			best_ranged = n3
		if d < best_any_d:
			best_any_d = d
			best_any = n3
	if best_ranged != null:
		return best_ranged
	if is_instance_valid(preferred):
		return preferred
	return best_any


func _update_rts_aura_visual() -> void:
	if is_dead or (rts_command_timer <= 0.0 and rts_focus_timer <= 0.0):
		if is_instance_valid(_rts_aura_ring):
			_rts_aura_ring.visible = false
		return
	if not is_instance_valid(_rts_aura_ring):
		_rts_aura_ring = MeshInstance3D.new()
		_rts_aura_ring.name = "RtsSelectionAura"
		var torus := TorusMesh.new()
		var r_base: float = maxf(0.45, collision_radius + 0.16)
		torus.inner_radius = r_base - 0.06
		torus.outer_radius = r_base + 0.06
		_rts_aura_mat = StandardMaterial3D.new()
		_rts_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rts_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rts_aura_mat.no_depth_test = true
		_rts_aura_mat.render_priority = 16
		torus.material = _rts_aura_mat
		_rts_aura_ring.mesh = torus
		_rts_aura_ring.position = Vector3(0.0, 0.055, 0.0)
		_rts_aura_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_rts_aura_ring)
	_rts_aura_ring.visible = true
	if rts_focus_timer > 0.0 and is_instance_valid(rts_focus_target) and rts_focus_target.is_in_group("destructible_stones"):
		_rts_aura_mat.albedo_color = Color(0.32, 1.0, 0.55, 0.90)
	elif rts_command_type == "EVADE_PRIORITY":
		_rts_aura_mat.albedo_color = Color(0.35, 0.88, 1.0, 0.88)
	elif rts_command_type == "HOLD_POSITION":
		_rts_aura_mat.albedo_color = Color(1.0, 0.84, 0.25, 0.88)
	else:
		_rts_aura_mat.albedo_color = Color(1.0, 0.36, 0.28, 0.88)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	# 受擊閃白改由 Unscaled 真實時間倒數（0.08s，不受 Engine.time_scale 與 Hitstop 影響）
	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - CombatJuice.get_unscaled_dt(delta))

	# Unscaled Hitstop 頓幀期間凍結本單位物理與 AI 行為推進
	if CombatJuice.is_node_frozen(self):
		_update_visuals()
		return

	_tick_timers(delta)

	# 木頭人站樁模式：原地站立不移動、不索敵、不反擊；受擊狀態／穿刺印記／DoT 皆正常結算
	if is_dummy_passive:
		current_state = AIState.AUTO_ENGAGE
		_cancel_current_action()
		velocity = Vector3.ZERO
		if _dummy_idle_regen_timer > 0.0:
			_dummy_idle_regen_timer = maxf(0.0, _dummy_idle_regen_timer - delta)
			if _dummy_idle_regen_timer <= 0.0 and current_hp < effective_max_hp:
				current_hp = effective_max_hp
		_update_visuals()
		return

	# 狀態優先權 1：DISABLED（暈眩／冰凍／反制斷招／一般直擊硬直）
	var hard_cc: bool = (is_instance_valid(status_manager) and status_manager.is_hard_cc_locked()) or _counter_stagger_timer > 0.0 or _hurt_timer > 0.0
	if hard_cc:
		current_state = AIState.DISABLED
		# CAVALRY-02：去程霸體期間，僅由一般硬直（_hurt_timer）造成的停頓不取消衝鋒；硬控與 PARRY 失衡照常取消
		var cav_hurt_only: bool = _hurt_timer > 0.0 and _counter_stagger_timer <= 0.0 and not (is_instance_valid(status_manager) and status_manager.is_hard_cc_locked()) and _is_cavalry_out_leg_super_armor()
		if not cav_hurt_only:
			_cancel_current_action()
		if _stone_slime_behavior != null:
			_stone_slime_behavior.on_interrupted()
		_move_with_velocity(_compute_knockback_velocity())
		_update_visuals()
		return

	# 雙階段石怪／黏液巨人專屬技能狀態驅動（保留技能 1～4 並於 HP <= 50% 解鎖 5、6）
	if _stone_slime_behavior != null:
		_stone_slime_behavior.tick(delta)
		if _stone_slime_behavior.is_busy:
			_update_visuals()
			return

	# 執行進行中的攻擊／技能動作（前搖／衝刺／多段刺擊）
	if not _active_action_name.is_empty():
		if data.can_evade_or_kite and _evade_timer <= 0.0:
			_check_entered_active_ground_aoes()
		if not _active_action_name.is_empty():
			_tick_active_action(delta)
			_update_visuals()
			return

	# 狀態優先權 2：COMMANDED（Phase 2 RTS 絕對命令）
	if rts_command_timer > 0.0 and rts_command_type != "NONE":
		current_state = AIState.COMMANDED
		_tick_commanded_behavior(delta)
		_update_visuals()
		return

	# 檢查是否走入或閃現進入已存在之敵方紅圈（每個 aoe_id 僅判定一次）
	if data.can_evade_or_kite and _evade_timer <= 0.0:
		_check_entered_active_ground_aoes()

	# 狀態優先權 3：EVADE_AOE（僅我方單次擲骰成功時）
	if _evade_timer > 0.0 and data.can_evade_or_kite:
		current_state = AIState.EVADE_AOE
		_tick_evade_aoe(delta)
		_update_visuals()
		return

	# 我方刺客「偷襲部隊」潛行待命階段：跟隨我方側後方 3.0m～4.0m 不主動開怪，直到觸發偷襲或破隱條件
	if data.unit_id == "ally_assassin" and _is_stealth_standby:
		if _tick_assassin_stealth_standby(delta):
			_update_visuals()
			return

	# 取得有效目標（先清除已釋放參照，避免傳入任何函式時報 previously freed）
	if current_target != null and not is_instance_valid(current_target):
		current_target = null
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and not (forced_taunt_target as Node).is_queued_for_deletion():
		current_target = forced_taunt_target
	_retarget_timer -= delta
	if _retarget_timer <= 0.0 or not _is_valid_target(current_target):
		current_target = _acquire_target()
		_retarget_timer = 0.35

	# 狀態優先權 3b：KITE（僅我方弓兵 3.0m 內後撤風箏）
	if data.can_evade_or_kite and data.kite_range > 0.0 and _is_valid_target(current_target):
		var nd: float = _compute_net_distance(current_target)
		if nd < data.kite_range:
			current_state = AIState.KITE
			_tick_kite(delta, current_target as Node3D)
			_update_visuals()
			return

	# SPITTER-01 v2：撤退移動期沿安全脫離方向以 +40% 移速拉開距離（不穿牆）
	if _spitter_retreat_timer > 0.0 and _active_action_name.is_empty() and data != null and data.unit_id == "enemy_lancer":
		var retreat_spd: float = data.move_speed * (status_manager.get_move_speed_multiplier() if is_instance_valid(status_manager) else 1.0)
		_facing_dir = _spitter_retreat_dir
		_move_with_velocity(_spitter_retreat_dir * retreat_spd + _compute_knockback_velocity())
		_update_visuals()
		return
	# 狀態優先權 4：AUTO_ENGAGE（預設自主接戰）
	current_state = AIState.AUTO_ENGAGE
	_tick_auto_engage(delta)
	_update_visuals()


func _tick_timers(delta: float) -> void:
	if _basic_cd_timer > 0.0:
		_basic_cd_timer = maxf(0.0, _basic_cd_timer - delta)
	if _boss_swarm_lock_timer > 0.0:
		_boss_swarm_lock_timer = maxf(0.0, _boss_swarm_lock_timer - delta)
	if data != null and data.faction == "ally" and not is_dead and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.ally_ooc_regen:
		_ooc_timer += delta
		if _ooc_timer >= ArenaManager.ally_ooc_regen_delay and current_hp < effective_max_hp:
			current_hp = minf(effective_max_hp, current_hp + effective_max_hp * ArenaManager.ally_ooc_regen_rate * delta)
	if _post_attack_pause_timer > 0.0:
		_post_attack_pause_timer = maxf(0.0, _post_attack_pause_timer - delta)
	_update_unit_corrupt_dot_vfx(delta)
	_update_unit_corrupt_armor_break_vfx(delta)
	if not is_dead and is_instance_valid(status_manager) and status_manager.has_status("corrupt_mire_linger") and not status_manager.has_status("corrupt_mire"):
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_mage_mire_linger_unit_sec(delta)
	if _mage_mire_recover_timer > 0.0:
		_mage_mire_recover_timer = maxf(0.0, _mage_mire_recover_timer - delta)
		if is_instance_valid(_anim_sprite):
			var t_rec: float = 1.0 - (_mage_mire_recover_timer / 0.18)
			_anim_sprite.scale.y = lerpf(0.93, 1.0, clampf(t_rec, 0.0, 1.0))
	for sk in _skill_cooldowns.keys():
		if float(_skill_cooldowns[sk]) > 0.0:
			_skill_cooldowns[sk] = maxf(0.0, float(_skill_cooldowns[sk]) - delta)
	if rts_command_timer > 0.0:
		rts_command_timer = maxf(0.0, rts_command_timer - delta)
		if rts_command_timer <= 0.0:
			rts_command_type = "NONE"
			_update_rts_aura_visual()
	if rts_focus_timer > 0.0:
		rts_focus_timer = maxf(0.0, rts_focus_timer - delta)
		if rts_focus_timer <= 0.0 or not is_instance_valid(rts_focus_target) or (rts_focus_target.has_method("is_alive") and rts_focus_target.call("is_alive") != true):
			rts_focus_timer = 0.0
			rts_focus_target = null
			_update_rts_aura_visual()
	if _shield_guard_timer > 0.0:
		_shield_guard_timer = maxf(0.0, _shield_guard_timer - delta)
	if _shield_shared_lock_timer > 0.0:
		_shield_shared_lock_timer = maxf(0.0, _shield_shared_lock_timer - delta)
	if _shield_vuln_timer > 0.0:
		_shield_vuln_timer = maxf(0.0, _shield_vuln_timer - delta)
		if _shield_vuln_timer <= 0.0:
			_shield_vuln_bonus = 0.0
	if _shield_v2_guard_active and not is_dead:
		_tick_shield_v2_guard(delta)
	if _cs_guard_active and not is_dead:
		_tick_corrupt_shield_guard(delta)
	if _cs_aura_stack_timer > 0.0:
		_cs_aura_stack_timer = maxf(0.0, _cs_aura_stack_timer - delta)
		if _cs_aura_stack_timer <= 0.0:
			_cs_aura_stacks = 0
	if _rts_shield_wall_dr_timer > 0.0:
		_rts_shield_wall_dr_timer = maxf(0.0, _rts_shield_wall_dr_timer - delta)
		if _rts_shield_wall_dr_timer <= 0.0:
			_rts_shield_wall_dr = 0.0
	# SP-REWORK-v3.4：holy_beacon 獨立護盾倒數＋泡泡 Sprite3D＋root 腳底紫金環＋flame_blast hit 幀延遲結算
	if holy_beacon_timer > 0.0:
		holy_beacon_timer = maxf(0.0, holy_beacon_timer - delta)
		if holy_beacon_timer <= 0.0:
			holy_beacon_shield = 0.0
	_update_holy_beacon_bubble_vfx(delta)
	_update_root_vfx(delta)
	if _flame_blast_pending_timer >= 0.0:
		_flame_blast_pending_timer -= delta
		if _flame_blast_pending_timer <= 0.0:
			_flame_blast_pending_timer = -1.0
			_deliver_holy_mage_flame_blast_hit(_flame_blast_pending_origin)

	if _magic_spring_ticks_left > 0 and not is_dead:
		_magic_spring_tick_timer -= delta
		while _magic_spring_tick_timer <= 0.0 and _magic_spring_ticks_left > 0:
			_magic_spring_tick_timer += 0.5
			var heal_amt: float = effective_max_hp * 0.0375
			var prev_hp: float = current_hp
			current_hp = minf(effective_max_hp, current_hp + heal_amt)
			if current_hp - prev_hp > 0.01:
				GameEvents.damage_number_requested.emit(current_hp - prev_hp, global_position + Vector3(0.0, data.collision_height + 0.25, 0.0), "heal")
			_magic_spring_ticks_left -= 1
			# 第 8 跳先結算 HoT，再清零剩餘專屬護盾（絕不誤清他招護盾）
			if _magic_spring_ticks_left <= 0:
				magic_spring_shield = 0.0
				_magic_spring_tick_timer = 0.0
	if _breakthrough_speed_timer > 0.0:
		_breakthrough_speed_timer = maxf(0.0, _breakthrough_speed_timer - delta)
	_cav_last_melee_dmg_age = minf(999.0, _cav_last_melee_dmg_age + delta)
	if _spitter_retreat_timer > 0.0:
		_spitter_retreat_timer = maxf(0.0, _spitter_retreat_timer - delta)
	if _hurt_timer > 0.0:
		_hurt_timer = maxf(0.0, _hurt_timer - delta)
	if _counter_stagger_timer > 0.0:
		_counter_stagger_timer = maxf(0.0, _counter_stagger_timer - delta)
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
	if _bowling_timer > 0.0:
		_bowling_timer = maxf(0.0, _bowling_timer - delta)
		if not is_dead:
			_tick_bowling_collisions()
		if _bowling_timer <= 0.0:
			_bowling_hit_targets.clear()
	if _evade_timer > 0.0:
		_evade_timer = maxf(0.0, _evade_timer - delta)
	if taunt_timer > 0.0:
		taunt_timer = maxf(0.0, taunt_timer - delta)
		if taunt_timer <= 0.0 or forced_taunt_target == null or not is_instance_valid(forced_taunt_target) or (forced_taunt_target as Node).is_queued_for_deletion():
			forced_taunt_target = null
			taunt_timer = 0.0
	if _has_corrupt_aura and not is_dead:
		_tick_corrupt_aura(delta)
	if is_healer_special and not is_dead and not is_dummy_passive:
		_tick_special_healer_pulse(delta)


## 治療牧師（特種空投輔助）每 2.0s 施放 4.8m 翡翠治療脈衝（乘算 Engine.time_scale，排除權杖雙隨從）
func _tick_special_healer_pulse(delta: float) -> void:
	_healer_pulse_timer -= delta
	if _healer_pulse_timer > 0.0:
		return
	_healer_pulse_timer = 2.0
	var heal_radius: float = 4.8
	var heal_amt: float = 28.0 * effective_atk_mult
	var healed_any: bool = false
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		var n3: Node3D = node as Node3D
		if Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length() > heal_radius:
			continue
		if n3 == ArenaManager.hero:
			if int(n3.get("current_state")) != 8 and n3.has_method("heal"):
				n3.call("heal", heal_amt)
				healed_any = true
		elif n3 is AIUnit:
			var au: AIUnit = n3 as AIUnit
			if not au.is_dead and au.current_hp < au.effective_max_hp:
				var prev: float = au.current_hp
				au.current_hp = minf(au.effective_max_hp, au.current_hp + heal_amt)
				if au.current_hp - prev > 0.1:
					GameEvents.damage_number_requested.emit(au.current_hp - prev, au.global_position + Vector3(0.0, au.data.collision_height + 0.25, 0.0), "heal")
					healed_any = true
	if healed_any:
		_spawn_healer_pulse_vfx(heal_radius)


func _spawn_healer_pulse_vfx(radius: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var ring := MeshInstance3D.new()
	ring.add_to_group("arena_transient_fx")
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, radius - 0.16)
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 10
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.32, 0.96, 0.56, 0.65)
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(ring)
	ring.global_position = Vector3(global_position.x, 0.09, global_position.z)
	ring.scale = Vector3(0.25, 1.0, 0.25)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE, 0.42)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(ring.queue_free)


## 單次擲骰閃避地面紅圈（企劃書 6.2 節）
func _on_ground_aoe_spawned(aoe_id: int, center: Vector3, radius: float, source_faction: String) -> void:
	_evaluate_ground_aoe_evasion(aoe_id, center, radius, source_faction)


## 檢查移動／閃現後是否踏入尚未判定過之敵方紅圈（同一 aoe_id 嚴格僅判定一次，防每幀重擲）
func _check_entered_active_ground_aoes() -> void:
	if is_dead or not data.can_evade_or_kite:
		return
	for node in get_tree().get_nodes_in_group("active_ground_aoe"):
		if not (node is GroundAoeWarning) or not is_instance_valid(node):
			continue
		var warn: GroundAoeWarning = node as GroundAoeWarning
		if warn.source_faction == data.faction or rolled_aoe_ids.has(warn.aoe_id):
			continue
		_evaluate_ground_aoe_evasion(warn.aoe_id, warn.global_position, warn.radius, warn.source_faction)
		if _evade_timer > 0.0:
			return


func _evaluate_ground_aoe_evasion(aoe_id: int, center: Vector3, radius: float, source_faction: String) -> void:
	if is_dead or source_faction == data.faction:
		return
	if rolled_aoe_ids.has(aoe_id):
		return

	# 敵方腐化全系列（含首領）：can_evade_or_kite = false，直接短路不閃避
	if not data.can_evade_or_kite:
		rolled_aoe_ids[aoe_id] = true
		return

	# 僅在實際處於紅圈判定範圍內時才進行該 aoe_id 之唯一一次擲骰（避免圈外先鎖死、進圈後漏判）
	var dist: float = Vector2(global_position.x - center.x, global_position.z - center.z).length()
	if dist > radius + collision_radius + 0.45:
		return

	rolled_aoe_ids[aoe_id] = true

	var eff_chance: float = data.aoe_dodge_chance
	if data.faction == "ally" and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.ally_boss_aoe_dodge >= 0.0:
		eff_chance = ArenaManager.ally_boss_aoe_dodge
	if rts_command_timer > 0.0:
		if rts_command_type == "EVADE_PRIORITY":
			eff_chance = 1.0
		elif rts_command_type == "ALL_OUT_ATTACK" or rts_command_type == "HOLD_POSITION":
			eff_chance = 0.0

	if randf() < eff_chance:
		_evade_target_pos = _compute_safe_aoe_escape(center, radius)
		_evade_timer = 1.2 if data.unit_id == "ally_assassin" else 1.5
		if data.unit_id == "ally_assassin":
			_spawn_shadow_blink_trail(global_position, global_position.lerp(_evade_target_pos, 0.35))
		_cancel_current_action()


## 計算紅圈圓心反方向、距離邊緣最近且符合 NavMesh 邊界的安全閃避點（貼牆時自動切角尋安全點）
func _compute_safe_aoe_escape(center: Vector3, radius: float) -> Vector3:
	var away := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)
	if away.length_squared() < 0.01:
		away = Vector3.LEFT if data.faction == "ally" else Vector3.RIGHT
	away = away.normalized()

	var safe_dist: float = radius + collision_radius + 0.55
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.75
	var nav_map: RID = get_world_3d().navigation_map if get_world_3d() != null else RID()
	var has_nav: bool = nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0

	var best_pos := Vector3(
		clampf(center.x + away.x * safe_dist, -lim, lim),
		0.0,
		clampf(center.z + away.z * safe_dist, -lim, lim)
	)
	var angles_deg: Array[float] = [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0]
	var min_safe_r: float = radius + collision_radius + 0.15
	var best_travel: float = INF

	for deg in angles_deg:
		var dir: Vector3 = away.rotated(Vector3.UP, deg_to_rad(deg))
		var cand := Vector3(
			clampf(center.x + dir.x * safe_dist, -lim, lim),
			0.0,
			clampf(center.z + dir.z * safe_dist, -lim, lim)
		)
		if has_nav:
			var projected: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, cand)
			cand = Vector3(clampf(projected.x, -lim, lim), 0.0, clampf(projected.z, -lim, lim))
		var dist_from_center: float = Vector2(cand.x - center.x, cand.z - center.z).length()
		if dist_from_center >= min_safe_r:
			var travel: float = Vector2(cand.x - global_position.x, cand.z - global_position.z).length()
			if deg == 0.0:
				return cand
			if travel < best_travel:
				best_travel = travel
				best_pos = cand

	return best_pos


func _tick_commanded_behavior(delta: float) -> void:
	match rts_command_type:
		"EVADE_PRIORITY":
			if _evade_timer > 0.0:
				_tick_evade_aoe(delta)
			else:
				var threat: Node3D = _acquire_target()
				if is_instance_valid(threat):
					var away := Vector3(global_position.x - threat.global_position.x, 0.0, global_position.z - threat.global_position.z).normalized()
					var dest: Vector3 = global_position + away * 3.0
					dest.x = clampf(dest.x, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
					dest.z = clampf(dest.z, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
					_navigate_toward(dest, 1.0)
				else:
					_move_with_velocity(_compute_knockback_velocity())

		"HOLD_POSITION":
			var target: Node3D = _acquire_target()
			if is_instance_valid(target) and _compute_net_distance(target) <= data.attack_range:
				_face_target(target)
				_try_attack_or_skill(target)
				_move_with_velocity(_compute_knockback_velocity())
			elif global_position.distance_to(_hold_anchor) > 0.6:
				_navigate_toward(_hold_anchor, 1.0)
			else:
				_move_with_velocity(_compute_knockback_velocity())

		"ALL_OUT_ATTACK":
			_evade_timer = 0.0
			_tick_auto_engage(delta)


func _tick_evade_aoe(_delta: float) -> void:
	var dist_sq: float = Vector2(global_position.x - _evade_target_pos.x, global_position.z - _evade_target_pos.z).length_squared()
	if dist_sq <= 0.25:
		_evade_timer = 0.0
		_move_with_velocity(_compute_knockback_velocity())
		return
	# 刺客閃避紅圈時採 1.6x 高速側步滑出，其餘單位 1.1x
	var evade_spd_mult: float = 1.6 if data.unit_id == "ally_assassin" else 1.1
	_navigate_toward(_evade_target_pos, evade_spd_mult)


func _tick_kite(_delta: float, threat: Node3D) -> void:
	var away := Vector3(global_position.x - threat.global_position.x, 0.0, global_position.z - threat.global_position.z)
	if away.length_squared() < 0.01:
		away = Vector3.LEFT
	var dest: Vector3 = global_position + away.normalized() * 3.5
	dest.x = clampf(dest.x, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
	dest.z = clampf(dest.z, -ArenaManager.ARENA_HALF_EXTENT + 0.8, ArenaManager.ARENA_HALF_EXTENT - 0.8)
	_navigate_toward(dest, 1.0)
	if _basic_cd_timer <= 0.0:
		_face_target(threat)
		_try_attack_or_skill(threat)


func _tick_auto_engage(_delta: float) -> void:
	# 刺客破隱作戰中：若被近戰圍攻且突襲 CD 轉好，只要場上還有敵方遠程單位，直接瞬移轉火脫困
	if data.unit_id == "ally_assassin" and _skill_ready("ambush"):
		var ranged_escape: Node3D = _find_best_ranged_enemy_target(false)
		if ranged_escape != null and (not _is_ranged_enemy_target(current_target) or _compute_net_distance(ranged_escape) > data.attack_range):
			current_target = ranged_escape
			if _start_assassin_ambush(ranged_escape):
				return

	if not _is_valid_target(current_target):
		current_target = null
		# MOBA 模式：若目前無接戰目標，沿兵線往敵方基地方向自動推進
		if ArenaManager.test_mode == ArenaManager.TestMode.MOBA:
			var lane_x: float = 15.5 if data.faction == "ally" else -15.5
			var lane_z: float = clampf(global_position.z, -4.5, 4.5)
			var lane_dest := Vector3(lane_x, 0.0, lane_z)
			if Vector2(lane_dest.x - global_position.x, lane_dest.z - global_position.z).length() > 1.2:
				_navigate_toward(lane_dest, 1.0)
				return
		_move_with_velocity(_compute_knockback_velocity())
		return

	var tgt: Node3D = current_target as Node3D
	if _is_shield_v2():
		_tick_shield_v2_ai(get_physics_process_delta_time(), tgt)
		return
	if _is_corrupt_shield_v2():
		_tick_corrupt_shield_ai(get_physics_process_delta_time(), tgt)
		return
	if _is_mage_v2():
		_tick_mage_v2_ai(get_physics_process_delta_time(), tgt)
		return
	_face_target(tgt)
	# 非首領敵軍攻擊收招後短暫停頓（乘算 Engine.time_scale），避免收刀瞬間立刻磁吸黏回玩家
	if _post_attack_pause_timer > 0.0:
		_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.45)
		return

	var net_dist: float = _compute_net_distance(tgt)
	var is_non_boss_melee: bool = (not data.is_boss) and (not data.is_ranged)
	if net_dist <= data.attack_range:
		var sep_scale: float = 0.48 if is_non_boss_melee else (0.35 if data.is_ranged else 0.0)
		_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * sep_scale)
		_try_attack_or_skill(tgt)
	else:
		# 雙陣營近戰繞行展開：若目標近身已有足夠同陣營近戰佔位，側翼近戰主動沿切線繞行找缺口，避免原地疊團卡死
		if is_non_boss_melee and swarm_max_close_attackers > 0 and _count_closer_melee_peers(tgt, net_dist) >= swarm_max_close_attackers:
			var standoff_dist: float = data.attack_range + swarm_standoff_buffer
			if net_dist <= standoff_dist:
				var to_t: Vector3 = _dir_to(tgt)
				var tangent := Vector3(-to_t.z, 0.0, to_t.x) * _ambush_flank_sign
				var spd: float = _get_effective_move_speed() * 0.66
				var sep: Vector3 = _compute_swarm_separation_vector()
				var back_off: Vector3 = (-to_t * (spd * 0.35)) if net_dist < standoff_dist - 0.35 else Vector3.ZERO
				var wait_vel: Vector3 = tangent * spd + sep + back_off
				_move_with_velocity(wait_vel + _compute_knockback_velocity())
				return
			_navigate_toward(tgt.global_position, 0.92)
			return

		# 遠距衝鋒／撲擊／穿梭斬類技能可在稍遠距離主動起手
		if _try_gap_closer_skill(tgt, net_dist):
			return
		var nav_dest: Vector3 = tgt.global_position
		if is_non_boss_melee and data.faction == "ally" and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.ally_spread_vs_boss and tgt == ArenaManager.active_boss:
			nav_dest = _compute_boss_spread_slot(tgt)
		_navigate_toward(nav_dest, 1.0)


func _try_gap_closer_skill(target: Node3D, net_dist: float) -> bool:
	match data.unit_id:
		"ally_assassin":
			var blink_rng: float = data.get_skill_float("ambush", "blink_range", BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult))
			if _skill_ready("ambush") and _is_ranged_enemy_target(target) and net_dist <= blink_rng:
				return _start_assassin_ambush(target)
		"ally_cavalry":
			if _can_cast_cavalry_breakthrough():
				_start_cavalry_v2_breakthrough()
				return true
			if (not _is_mire_locked()) and _skill_ready("charge") and net_dist >= 1.5 and net_dist <= 8.0:
				_start_cavalry_v2_charge(target)
				return true
		"enemy_lancer":
			if _can_cast_spitter_retreat():
				_start_spitter_v2_retreat()
				return true
			if _skill_ready("pierce_spike") and net_dist <= data.get_skill_float("pierce_spike", "range", 6.5):
				_start_spitter_v2_pierce(target)
				return true
		"enemy_shield":
			if _skill_ready("shield_slam") and net_dist >= 1.5 and net_dist <= 5.5:
				_start_directional_charge(
					"shield_slam",
					target,
					data.get_skill_float("shield_slam", "dash_speed", 9.5),
					data.get_skill_float("shield_slam", "dash_dist", 5.0),
					data.get_skill_float("shield_slam", "mult", 1.3),
					data.get_skill_float("shield_slam", "stun_mult", 1.5),
					data.get_skill_float("shield_slam", "kb", 1.5)
				)
				_set_skill_cd("shield_slam")
				return true
		"enemy_villager":
			var pounce_max: float = data.get_skill_float("pounce", "max_range", 4.5)
			if _skill_ready("pounce") and net_dist >= 1.8 and net_dist <= pounce_max:
				_start_dash_attack("pounce", target, 0.55, 9.5, data.get_skill_float("pounce", "mult", 1.3), 1.0, 0.0)
				_set_skill_cd("pounce")
				return true
		"enemy_wolf":
			if _skill_ready("wolf_pounce"):
				var p_min: float = data.get_skill_float("wolf_pounce", "min_range", 2.0)
				var p_max: float = data.get_skill_float("wolf_pounce", "max_range", 7.0)
				var pounce_tgt: Node3D = _find_wolf_pounce_target(p_min, p_max)
				if pounce_tgt != null and not _is_mire_locked():
					_start_wolf_pounce(pounce_tgt)
					return true
		"boss_warden":
			if _skill_ready("shield_charge") and net_dist >= 2.8 and net_dist <= 7.5:
				_start_dash_attack("shield_charge", target, 0.72, 10.5, data.get_skill_float("shield_charge", "mult", 1.5), 1.5, 3.0)
				_set_skill_cd("shield_charge")
				return true
		"boss_stone_slime":
			if _stone_slime_behavior != null and _stone_slime_behavior.try_cast_skill(target, net_dist):
				return true
	return false


func _try_attack_or_skill(target: Node3D) -> void:
	# 1. 各兵種專屬技能（長槍兵／弓箭手／腐化植物已移除主動技能，僅保留基礎攻擊）
	match data.unit_id:
		"ally_shield":
			# SHIELD-01：ally_shield 由 _tick_shield_v2_ai() 驅動；此處僅留相容保險不走舊版 shield_bash
			return

		"ally_cavalry":
			if _can_cast_cavalry_breakthrough():
				_start_cavalry_v2_breakthrough()
				return
			if (not _is_mire_locked()) and _skill_ready("charge"):
				_start_cavalry_v2_charge(target)
				return

		"ally_assassin":
			# v3.4：ambush (is_caster > is_ranged) > blade_bounce > 普攻
			if _skill_ready("ambush"):
				var amb_pick: Dictionary = _pick_assassin_ambush_v34_target()
				if amb_pick.get("target") != null:
					var amb_t: Node3D = amb_pick["target"] as Node3D
					current_target = amb_t
					_start_assassin_ambush_v34(amb_t, bool(amb_pick.get("is_fallback", false)))
					return
			if _skill_ready("blade_bounce") and _compute_net_distance(target) <= data.get_skill_float("blade_bounce", "cast_range", 1.8):
				_start_assassin_blade_bounce(target)
				return

		"ally_holy_mage":
			# v3.4：holy_flame_beam_v34 > flame_blast (2.0m 內有非免疫敵) > holy_beacon
			if _skill_ready("holy_flame_beam"):
				var hb_tgt: Node3D = _pick_mage_death_curse_target()
				if hb_tgt != null:
					_start_holy_flame_beam_v34(hb_tgt)
					return
			if _skill_ready("flame_blast") and _has_flame_blast_valid_target():
				_cast_holy_mage_flame_blast()
				return
			if _skill_ready("holy_beacon"):
				_cast_holy_mage_holy_beacon()
				return

		"enemy_shield":
			if _skill_ready("raise_shield") and _shield_guard_timer <= 0.0:
				_shield_guard_timer = data.get_skill_float("raise_shield", "duration", 3.0)
				_shield_dr = data.get_skill_float("raise_shield", "dr", 0.60)
				_set_skill_cd("raise_shield")
				return
			if _skill_ready("shield_slam"):
				_start_directional_charge(
					"shield_slam",
					target,
					data.get_skill_float("shield_slam", "dash_speed", 9.5),
					data.get_skill_float("shield_slam", "dash_dist", 5.0),
					data.get_skill_float("shield_slam", "mult", 1.3),
					data.get_skill_float("shield_slam", "stun_mult", 1.5),
					data.get_skill_float("shield_slam", "kb", 1.5)
				)
				_set_skill_cd("shield_slam")
				return

		"enemy_lancer":
			if _can_cast_spitter_retreat():
				_start_spitter_v2_retreat()
				return
			if _skill_ready("pierce_spike"):
				_start_spitter_v2_pierce(target)
				return

		"enemy_mage":
			if _skill_ready("corrupt_empower"):
				_cast_aoe_buff("empower", 6.0, 5.0)
				_set_skill_cd("corrupt_empower")
				return
			if _skill_ready("corrupt_burst"):
				var c_mult: float = data.get_skill_float("corrupt_burst", "mult", 1.2)
				_start_ranged_attack("corrupt_burst_proj", target, 0.34, c_mult, false)
				_set_skill_cd("corrupt_burst")
				return

		"enemy_wolf":
			if _skill_ready("wolf_pounce"):
				var p_min: float = data.get_skill_float("wolf_pounce", "min_range", 2.0)
				var p_max: float = data.get_skill_float("wolf_pounce", "max_range", 7.0)
				var pounce_tgt: Node3D = _find_wolf_pounce_target(p_min, p_max)
				if pounce_tgt != null:
					_start_wolf_pounce(pounce_tgt)
					return

		"boss_warden":
			if _skill_ready("corrupt_command"):
				_cast_aoe_buff("empower", 12.0, 5.0)
				_set_skill_cd("corrupt_command")
				return
			if _skill_ready("ground_slam"):
				_start_aoe_skill("ground_slam", target, 0.55, 1.8, 3.4, 1.1, 1.5, 3.0)
				_set_skill_cd("ground_slam")
				return
			if _skill_ready("heavy_cleave"):
				_start_melee_skill("heavy_cleave", target, 0.65, 1.4, 1.5, 3.0)
				_set_skill_cd("heavy_cleave")
				return

		"boss_stone_slime":
			if _stone_slime_behavior != null and _stone_slime_behavior.try_cast_skill(target, _compute_net_distance(target)):
				return

	# 2. 基礎普通攻擊（一般 1.0x；腐化狼 2.0x 攻速 / 0.6x 基礎傷害倍率；非首領敵軍附加錯峰）
	if _basic_cd_timer <= 0.0:
		var atk_speed: float = status_manager.get_attack_speed_multiplier() if is_instance_valid(status_manager) else 1.0
		var cd_jitter: float = randf_range(0.0, mob_attack_cd_jitter_max) if (not data.is_boss and data.unit_id != "enemy_wolf" and mob_attack_cd_jitter_max > 0.0) else 0.0
		_basic_cd_timer = (data.basic_attack_cooldown + cd_jitter) / maxf(atk_speed, 0.3)
		if data.is_ranged:
			var r_mult: float = data.get_skill_float("basic_orb", "mult", 1.0) if data.unit_id == "enemy_mage" else 1.0
			_start_ranged_attack("basic_ranged", target, 0.45, r_mult, false)
		elif data.unit_id == "enemy_wolf":
			var wolf_mult: float = data.get_skill_float("basic_claw", "mult", 0.6)
			# v3.4：雙模式攻擊（1.2m 內 >=2 敵時 Mode 1 basic_claw / Mode 2 wolf_cleave 50/50 選招）
			var cl_r: float = data.get_skill_float("wolf_cleave", "radius", 1.2)
			if _count_hostiles_within(global_position, cl_r) >= 2 and randf() < 0.5:
				_execute_wolf_cleave(target)
			else:
				_start_wolf_claw_attack(target, wolf_mult, data.basic_attack_stun_mult)
		else:
			_start_melee_skill("basic_melee", target, 0.48, 1.0, data.basic_attack_stun_mult, 0.0)


func _skill_ready(skill_name: String) -> bool:
	return _skill_cooldowns.has(skill_name) and float(_skill_cooldowns[skill_name]) <= 0.0


func _set_skill_cd(skill_name: String) -> void:
	var base_cd: float = data.get_skill_float(skill_name, "cd", 4.0)
	# 雙階段石怪／黏液巨人：統一套用集中常數 BOSS_CD_MULTIPLIER（預設 2.0x）
	if data.unit_id == "boss_stone_slime":
		base_cd *= StoneSlimeBossBehavior.BOSS_CD_MULTIPLIER
	# 首領 HP <= 50% effective_max_hp 時全技能冷卻 ×0.65（隨血量倍率同步縮放）
	if data.is_boss and current_hp <= effective_max_hp * 0.5:
		base_cd *= 0.65
	_skill_cooldowns[skill_name] = base_cd


## 依兵種分級回傳清楚可讀之攻擊前搖（0.45s～0.65s），提供足夠反制反應窗口
func _get_unit_windup_duration() -> float:
	if data == null:
		return 0.50
	if data.is_boss:
		return 0.65
	match data.unit_id:
		"enemy_wolf":
			return 0.24
		"ally_assassin", "enemy_villager":
			return 0.45
		"ally_shield", "enemy_shield", "enemy_mage":
			return 0.60
		_:
			return 0.52


func _is_ranged_enemy_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var ud: Variant = target.get("data")
	return ud is UnitData and (ud as UnitData).is_ranged


## 我方刺客潛行待命狀態機：回傳 true 代表仍保持潛行待命（或已於本幀發動突襲）
func _tick_assassin_stealth_standby(delta: float) -> bool:
	var break_dist: float = data.get_skill_float("ambush", "stealth_break_dist", ASSASSIN_STEALTH_BREAK_DIST)
	var detect_dist: float = BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult)
	var iso_delay: float = data.get_skill_float("ambush", "isolated_delay", ASSASSIN_ISOLATED_DELAY)

	# 1. 破隱檢查：任何存活敵人靠近至 3.5m 以內立即解除潛行進入戰鬥（雙陣營對稱）
	var hostile_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var nearest_enemy: Node3D = null
	var nearest_enemy_dist: float = INF
	for node in get_tree().get_nodes_in_group(hostile_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3: Node3D = node as Node3D
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d < nearest_enemy_dist:
			nearest_enemy_dist = d
			nearest_enemy = t3

	if nearest_enemy == null:
		# 場上無敵人：靜態跟隨我方側後方待命
		_isolated_stealth_timer = 0.0
		_follow_assassin_flank_anchor(null)
		return true

	if nearest_enemy_dist <= break_dist:
		_break_assassin_stealth()
		current_target = _acquire_target()
		return false

	# 2. 評估三大偷襲切入觸發條件：
	#    (a) 隊友或玩家已進入交戰
	#    (b) 1.3x 鎖敵範圍內有敵方遠程正在施法／攻擊
	#    (c) 刺客處於孤立狀態（無其他存活友軍／玩家）且潛行滿 1.5s
	var ally_anchor: Node3D = _find_assassin_escort_anchor()
	var is_isolated: bool = (ally_anchor == null)
	if is_isolated:
		_isolated_stealth_timer += delta
	else:
		_isolated_stealth_timer = 0.0

	var cond_ally_in_combat: bool = (not is_isolated) and _is_any_ally_or_hero_in_combat()
	var casting_ranged: Node3D = _find_best_ranged_enemy_target(true, detect_dist)
	var cond_ranged_casting: bool = (casting_ranged != null)
	var cond_isolated_ready: bool = is_isolated and (_isolated_stealth_timer >= iso_delay)

	if cond_ally_in_combat or cond_ranged_casting or cond_isolated_ready:
		_break_assassin_stealth()
		var ambush_tgt: Node3D = casting_ranged if casting_ranged != null else _find_best_ranged_enemy_target(false, detect_dist)
		if ambush_tgt == null:
			ambush_tgt = _find_best_ranged_enemy_target(false)
		if ambush_tgt != null and _skill_ready("ambush"):
			current_target = ambush_tgt
			if _start_assassin_ambush(ambush_tgt):
				return true
		current_target = _acquire_target()
		return false

	# 3. 尚未開戰：跟隨我方側後方 3.0m～4.0m 待命（孤立未滿 1.5s 則原地警戒待命）
	if ally_anchor != null:
		_follow_assassin_flank_anchor(ally_anchor, nearest_enemy)
	else:
		_face_target(nearest_enemy)
		_move_with_velocity(_compute_knockback_velocity())
	return true


func _find_assassin_escort_anchor() -> Node3D:
	var best: Node3D = null
	var best_d_sq: float = INF
	# 優先跟隨場上非潛行友軍（前排／中排／弓兵）
	var team_list: Array = ArenaManager.active_allies if data.faction == "ally" else ArenaManager.active_enemies
	for u in team_list:
		if u == null or u == self or not is_instance_valid(u) or not (u is Node3D):
			continue
		if u.has_method("is_alive") and not bool(u.call("is_alive")):
			continue
		if u.has_method("is_low_aggro_stealth") and bool(u.call("is_low_aggro_stealth")):
			continue
		var n3: Node3D = u as Node3D
		var d_sq: float = global_position.distance_squared_to(n3.global_position)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best = n3
	if best != null:
		return best
	# 次選跟隨存活玩家（僅限我方刺客）
	if data.faction == "ally":
		var hero_node: Node3D = ArenaManager.hero
		if is_instance_valid(hero_node) and int(hero_node.get("current_state")) != 8:
			if global_position.distance_to(hero_node.global_position) <= 14.0:
				return hero_node
	return null


func _follow_assassin_flank_anchor(anchor: Node3D, threat: Node3D = null) -> void:
	if anchor == null or not is_instance_valid(anchor):
		_move_with_velocity(_compute_knockback_velocity())
		return
	var fwd := Vector3.RIGHT
	if threat != null and is_instance_valid(threat):
		var d := Vector3(threat.global_position.x - anchor.global_position.x, 0.0, threat.global_position.z - anchor.global_position.z)
		if d.length_squared() > 0.01:
			fwd = d.normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x) * _ambush_flank_sign
	# 側後方 3.0m～4.0m（後退 3.0m + 側移 1.8m ≈ 3.5m）
	var desired := anchor.global_position - fwd * 3.0 + side * 1.8
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	desired = Vector3(clampf(desired.x, -lim, lim), 0.0, clampf(desired.z, -lim, lim))
	if Vector2(desired.x - global_position.x, desired.z - global_position.z).length() > 0.70:
		_navigate_toward(desired, 0.95)
	else:
		if threat != null and is_instance_valid(threat):
			_face_target(threat)
		_move_with_velocity(_compute_knockback_velocity())


func _is_any_ally_or_hero_in_combat() -> bool:
	# 檢查同陣營 AI 是否已開戰（出招／受擊／貼身接戰；雙陣營對稱）
	var team_list: Array = ArenaManager.active_allies if data.faction == "ally" else ArenaManager.active_enemies
	for u in team_list:
		if u == null or u == self or not is_instance_valid(u) or not (u is AIUnit):
			continue
		var au: AIUnit = u as AIUnit
		if au.is_dead or au.is_low_aggro_stealth():
			continue
		if not au._active_action_name.is_empty() or au._hurt_timer > 0.0 or au._hurt_flash_timer > 0.0:
			return true
		if au._is_valid_target(au.current_target) and au._compute_net_distance(au.current_target) <= au.data.attack_range + 1.2:
			return true

	# 檢查玩家是否已開戰（僅限我方刺客）
	var hero_node: Node3D = ArenaManager.hero if data.faction == "ally" else null
	if is_instance_valid(hero_node) and int(hero_node.get("current_state")) != 8:
		var h_state: int = int(hero_node.get("current_state"))
		if h_state in [2, 5, 6]:  # ACTION / HURT / STUNNED
			return true
		var aw: Variant = hero_node.get("active_weapon")
		if aw != null and aw.get("is_busy") == true:
			return true
		for e in ArenaManager.active_enemies:
			if e != null and is_instance_valid(e) and e is Node3D:
				if e.has_method("is_alive") and not bool(e.call("is_alive")):
					continue
				if (e as Node3D).global_position.distance_to(hero_node.global_position) <= 4.5:
					return true
	return false


func _find_best_ranged_enemy_target(only_casting: bool = false, max_range: float = INF) -> Node3D:
	var hostile_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var best: Node3D = null
	var best_rank: int = 999
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group(hostile_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var ud: Variant = node.get("data")
		if not (ud is UnitData) or not (ud as UnitData).is_ranged:
			continue
		if only_casting and node is AIUnit and (node as AIUnit)._active_action_name.is_empty():
			continue
		var t3: Node3D = node as Node3D
		var dist: float = global_position.distance_to(t3.global_position)
		if dist > max_range:
			continue
		var rank: int = 0 if _is_target_mage_role(t3) else 1
		if rank < best_rank or (rank == best_rank and dist < best_dist):
			best_rank = rank
			best_dist = dist
			best = t3
	return best


## 計算刺客瞬移落點：優先目標正後方；若被牆壁／邊界卡住則自動改投射側面最近之可站立 NavMesh 位置
func _compute_assassin_ambush_pos(target: Node3D) -> Vector3:
	var t_face_v: Variant = target.get("_facing_dir")
	var t_face: Vector3 = (t_face_v as Vector3) if (t_face_v is Vector3 and (t_face_v as Vector3).length_squared() > 0.01) else (-_dir_to(target))
	t_face.y = 0.0
	t_face = t_face.normalized() if t_face.length_squared() > 0.001 else Vector3.LEFT
	var tr_v: Variant = target.get("collision_radius")
	var tr: float = float(tr_v) if tr_v != null else 0.35
	var desired_dist: float = collision_radius + tr + 0.55
	var min_clear_dist: float = collision_radius + tr + 0.20
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	var back_dir: Vector3 = -t_face

	var nav_map: RID = get_world_3d().navigation_map if get_world_3d() != null else RID()
	var has_nav: bool = nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0

	var ideal_raw: Vector3 = target.global_position + back_dir * desired_dist
	# 依序檢查：正後方 (0°) → 兩側 (±90°) → 斜後方 (±60°) → 斜前方 (±120°) → 正前方 (180°)
	var angles_deg: Array[float] = [0.0, 90.0, -90.0, 60.0, -60.0, 120.0, -120.0, 180.0]
	var fallback_pos: Vector3 = Vector3(clampf(ideal_raw.x, -lim, lim), 0.0, clampf(ideal_raw.z, -lim, lim))
	var best_side_pos: Vector3 = fallback_pos
	var best_side_score: float = INF

	for deg in angles_deg:
		var dir: Vector3 = back_dir.rotated(Vector3.UP, deg_to_rad(deg))
		var raw_cand: Vector3 = target.global_position + dir * desired_dist
		var out_of_bounds: bool = absf(raw_cand.x) > lim or absf(raw_cand.z) > lim
		var cand: Vector3 = Vector3(clampf(raw_cand.x, -lim, lim), 0.0, clampf(raw_cand.z, -lim, lim))
		var nav_shifted: bool = false
		if has_nav:
			var proj: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, cand)
			var proj_xz := Vector3(clampf(proj.x, -lim, lim), 0.0, clampf(proj.z, -lim, lim))
			if Vector2(proj_xz.x - cand.x, proj_xz.z - cand.z).length() > 0.35:
				nav_shifted = true
			cand = proj_xz
		var dist_to_tgt: float = Vector2(cand.x - target.global_position.x, cand.z - target.global_position.z).length()
		if not out_of_bounds and not nav_shifted and dist_to_tgt >= min_clear_dist:
			if deg == 0.0:
				return cand
			var score: float = Vector2(cand.x - ideal_raw.x, cand.z - ideal_raw.z).length()
			if score < best_side_score:
				best_side_score = score
				best_side_pos = cand

	return best_side_pos


## 我方刺客重製「突襲」：僅對敵方遠程單位施放；若目標當下已死則取消完整 CD（改 2.0s 緩衝）並重索敵
func _start_assassin_ambush(target: Variant) -> bool:
	var abort_cd: float = data.get_skill_float("ambush", "abort_cd", ASSASSIN_AMBUSH_ABORT_CD)
	if not _is_valid_target(target) or not _is_ranged_enemy_target(target):
		_skill_cooldowns["ambush"] = abort_cd
		_ambush_target = null
		current_target = _acquire_target()
		return false

	var tgt: Node3D = target as Node3D
	_break_assassin_stealth()
	var old_pos: Vector3 = global_position
	var blink_pos: Vector3 = _compute_assassin_ambush_pos(tgt)
	_spawn_shadow_blink_trail(old_pos, blink_pos)
	global_position = blink_pos
	_facing_dir = _dir_to(tgt)
	_ambush_target = tgt
	_set_skill_cd("ambush")
	_start_melee_skill(
		"ambush",
		tgt,
		0.36,
		data.get_skill_float("ambush", "mult", 1.5),
		data.get_skill_float("ambush", "stun_mult", 1.0),
		0.0
	)
	return true


func _spawn_shadow_blink_trail(from_pos: Vector3, to_pos: Vector3) -> void:
	if get_parent() == null:
		return
	var p0: Vector3 = Vector3(from_pos.x, 0.75, from_pos.z)
	var p1: Vector3 = Vector3(to_pos.x, 0.75, to_pos.z)
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	var dir: Vector3 = diff.normalized() if length > 0.01 else _facing_dir
	# ART-SP-48：刺客瞬移起點與落點煙霧（256px, 10f @ 22fps）
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_assassin_shadowstep_puff_1x10.png", p0, 10, 22.0, 0.0095, dir)
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_assassin_shadowstep_puff_1x10.png", p1, 10, 22.0, 0.0095, dir)
	if length < 0.15:
		return
	# ART-SP-49：刺客瞬移軌跡殘影 Sprite（256px, 8f @ 20fps，取代純色 BoxMesh）
	var tex: Texture2D = load("res://assets/vfx/specials/vfx_assassin_blink_trail_1x8.png") as Texture2D
	if tex == null:
		return
	var holder := Node3D.new()
	holder.add_to_group("arena_transient_fx")
	get_parent().add_child(holder)
	holder.global_position = (p0 + p1) * 0.5
	holder.rotation.y = atan2(dir.x, dir.z)
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.hframes = 8
	sp.vframes = 1
	sp.frame = 0
	sp.axis = Vector3.AXIS_Y
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = 42
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fw: float = maxf(1.0, float(tex.get_width()) / 8.0)
	sp.pixel_size = 1.0 / fw
	# 貼圖朝 +X，旋轉 -90° 對齊 holder +Z，並沿 X 軸拉長至 length
	sp.rotation.y = -PI * 0.5
	sp.scale = Vector3(length, 1.0, 1.15)
	holder.add_child(sp)
	var tw := holder.create_tween()
	tw.tween_method(func(f: float) -> void:
		if is_instance_valid(sp):
			sp.frame = clampi(int(f), 0, 7)
	, 0.0, 7.99, 0.40)
	tw.tween_callback(holder.queue_free)


func _start_melee_skill(act_name: String, target: Node3D, dur: float, mult: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.30)
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_action_dash_speed = 0.0
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	var anim_nm: StringName = _resolve_attack_anim_name(act_name)
	_play_sprite_anim(anim_nm)
	_begin_frame_driven_attack(false, String(anim_nm))


func _start_dash_attack(act_name: String, target: Node3D, dur: float, speed_val: float, mult: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.36)
	_action_timer = 0.0
	_action_fired = false
	_action_dash_speed = speed_val
	_is_directional_charge = false
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	collision_mask = GameEvents.LAYER_ENVIRONMENT  # 衝鋒／撲擊暫時忽略單位實體層
	_play_sprite_anim(&"attack")


## 指向衝鋒（騎兵衝鋒／腐化盾兵盾衝）：鎖定固定方向衝刺
func _start_directional_charge(act_name: String, target: Node3D, dash_speed: float, dash_dist: float, mult: float, stun_m: float, kb: float, max_hits: int = -1) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_dash_speed = maxf(4.0, dash_speed)
	_charge_dist_remaining = maxf(2.0, dash_dist)
	_charge_speed_damp = 1.0
	_charge_max_hits = max_hits
	_is_directional_charge = true
	_charge_hit_targets.clear()
	_action_total = windup + (_charge_dist_remaining / _action_dash_speed) + 0.14
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(kb)
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	collision_mask = GameEvents.LAYER_ENVIRONMENT
	_spawn_charge_indicator(_charge_dist_remaining)
	_play_sprite_anim(_resolve_attack_anim_name(act_name))


## 聖焰法師專屬「引導型追蹤火焰噴槍」（持續 4.0s，直線 AOE 貫穿＋持續追蹤目標＋破坦百分比 DoT）
func _start_holy_flame_beam(target: Node3D) -> void:
	_clear_holy_flame_beam()
	_active_action_name = "holy_flame_beam"
	_beam_channel_active = true
	_beam_elapsed = 0.0
	_beam_duration = data.get_skill_float("holy_flame_beam", "duration", 4.0)
	_beam_range = data.get_skill_float("holy_flame_beam", "range", 11.0)
	_beam_half_width = data.get_skill_float("holy_flame_beam", "half_width", 0.95)
	_beam_tick_interval = maxf(0.15, data.get_skill_float("holy_flame_beam", "tick_interval", 0.50))
	_beam_tick_acc = _beam_tick_interval
	_beam_target = target
	_beam_dir = _dir_to(target)
	_facing_dir = _beam_dir
	_action_dir = _beam_dir
	_action_windup = 0.15
	_action_total = _beam_duration + 0.15
	_action_timer = 0.0
	_action_fired = true
	_build_holy_flame_beam_vfx()
	_play_sprite_anim(_resolve_attack_anim_name("holy_flame_beam"))


func _build_holy_flame_beam_vfx() -> void:
	if _beam_root != null and is_instance_valid(_beam_root):
		_beam_root.queue_free()
	_beam_sprites.clear()
	_beam_root = Node3D.new()
	_beam_root.position = Vector3(0.0, 0.52, 0.0)
	add_child(_beam_root)

	# ART-SP-61：聖焰法師光束本體 Sprite 序列幀（256px, 10f @ 16fps 循環，取代純色 BoxMesh）
	var tex: Texture2D = load("res://assets/vfx/specials/minion_holy_mage_flame_beam_loop_1x10.png") as Texture2D
	if tex != null:
		var fw: float = maxf(1.0, float(tex.get_width()) / 10.0)
		var start_z: float = 0.70
		var usable_len: float = maxf(1.0, _beam_range - start_z)
		var seg_count: int = maxi(1, int(ceil(usable_len / 2.2)))
		var seg_len: float = usable_len / float(seg_count)
		var beam_w: float = maxf(1.2, _beam_half_width * 2.1)
		for i in range(seg_count):
			var sp := Sprite3D.new()
			sp.texture = tex
			sp.hframes = 10
			sp.vframes = 1
			sp.frame = i % 10
			sp.axis = Vector3.AXIS_Y
			sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			sp.shaded = false
			sp.transparent = true
			sp.double_sided = true
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.render_priority = 40
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sp.pixel_size = 1.0 / fw
			sp.rotation.y = -PI * 0.5
			sp.scale = Vector3(seg_len * 1.12, 1.0, beam_w)
			sp.position = Vector3(0.0, 0.0, start_z + (float(i) + 0.5) * seg_len)
			_beam_root.add_child(sp)
			_beam_sprites.append(sp)

	_beam_root.rotation.y = atan2(_beam_dir.x, _beam_dir.z)


func _clear_holy_flame_beam() -> void:
	_beam_channel_active = false
	_beam_target = null
	_beam_sprites.clear()
	if _beam_root != null and is_instance_valid(_beam_root):
		_beam_root.queue_free()
	_beam_root = null


func _tick_holy_flame_beam(delta: float) -> void:
	_beam_elapsed += delta
	_beam_tick_acc += delta
	_move_with_velocity(_compute_knockback_velocity())

	if not _is_valid_target(_beam_target):
		_beam_target = _acquire_target()
		current_target = _beam_target

	if _is_valid_target(_beam_target):
		var desired_dir: Vector3 = _dir_to(_beam_target)
		var cur_yaw: float = atan2(_beam_dir.x, _beam_dir.z)
		var tgt_yaw: float = atan2(desired_dir.x, desired_dir.z)
		var diff: float = wrapf(tgt_yaw - cur_yaw, -PI, PI)
		var max_step: float = 6.5 * delta
		var new_yaw: float = cur_yaw + clampf(diff, -max_step, max_step)
		_beam_dir = Vector3(sin(new_yaw), 0.0, cos(new_yaw)).normalized()
		_facing_dir = _beam_dir
		_action_dir = _beam_dir

	if _beam_root != null and is_instance_valid(_beam_root):
		_beam_root.rotation.y = atan2(_beam_dir.x, _beam_dir.z)
		var base_f: int = int(_beam_elapsed * 16.0) % 10
		for i in range(_beam_sprites.size()):
			var bsp: Sprite3D = _beam_sprites[i]
			if is_instance_valid(bsp):
				bsp.frame = (base_f + i) % 10
	# ART-SP-57：skill_beam_cast 15f 三段控制（聚焰 f0-4 → 引導循環 f5-10 → 最後 0.30s 收招 f11-14）
	if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_beam_cast":
		if _beam_elapsed < _beam_duration - 0.30 and _anim_sprite.frame >= 11:
			_anim_sprite.frame = 5

	while _beam_tick_acc >= _beam_tick_interval:
		_beam_tick_acc -= _beam_tick_interval
		_apply_holy_flame_beam_hits()

	if _beam_elapsed >= _beam_duration:
		_finish_current_action()


func _apply_holy_flame_beam_hits() -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var atk_scale: float = special_atk_scale * effective_atk_mult
	var beam_direct_mult: float = data.get_skill_float("holy_flame_beam", "beam_tick_mult", 0.34)
	var direct_tick_dmg: float = _get_effective_damage() * beam_direct_mult
	var base_tick: float = data.get_skill_float("holy_flame_beam", "base_dot_tick", 2.5) * atk_scale
	var hp_pct: float = data.get_skill_float("holy_flame_beam", "max_hp_pct", 0.025)
	var cap_tick: float = minf(max_dot_tick_damage, data.get_skill_float("holy_flame_beam", "max_dot_tick_damage", max_dot_tick_damage))
	var linger_dur: float = data.get_skill_float("holy_flame_beam", "linger_duration", 2.0)
	var ab_dur: float = data.get_skill_float("holy_flame_beam", "armor_break_duration", 5.0)
	var fwd: Vector3 = _beam_dir.normalized() if _beam_dir.length_squared() > 0.001 else Vector3.RIGHT

	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3: Node3D = node as Node3D
		var rel := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		var along: float = rel.dot(fwd)
		if along < -0.25 or along > _beam_range:
			continue
		var perp_vec: Vector3 = rel - fwd * along
		var perp_dist: float = Vector2(perp_vec.x, perp_vec.z).length()
		var tr_v: Variant = t3.get("collision_radius")
		var tr: float = float(tr_v) if tr_v != null else 0.45
		if perp_dist <= _beam_half_width + tr:
			if direct_tick_dmg > 0.0 and t3.has_method("receive_damage"):
				var bpkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.GROUND_AOE, direct_tick_dmg, 0.0, false, 0.0)
				bpkt.set_source_position(global_position)
				bpkt.causes_hitstun = false
				bpkt.hit_style = "dot"
				t3.call("receive_damage", bpkt)
			var sm: StatusManager = t3.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				var target_inv: bool = t3.has_method("is_invincible") and t3.call("is_invincible") == true
				var eff_hp_v: Variant = t3.get("effective_max_hp")
				var max_hp_v: float = float(eff_hp_v) if (eff_hp_v != null and float(eff_hp_v) > 0.0) else float(t3.get("max_hp") if t3.get("max_hp") != null else 100.0)
				var tick_dmg: float = minf(base_tick + max_hp_v * hp_pct, cap_tick)
				if sm.apply_status("holy_flame_dot", linger_dur, tick_dmg, 1.0, target_inv):
					sm.set_status_applier("holy_flame_dot", false, data.faction, data.unit_id)
				if ab_dur > 0.0:
					sm.apply_status("armor_break", ab_dur, -1.0, 1.0, target_inv)


func _spawn_charge_indicator(dist: float, dir_override: Vector3 = Vector3.ZERO) -> void:
	_clear_charge_indicator()
	var lane_dir: Vector3 = dir_override if dir_override.length_squared() > 0.0001 else _action_dir
	lane_dir = Vector3(lane_dir.x, 0.0, lane_dir.z).normalized() if lane_dir.length_squared() > 0.0001 else Vector3.RIGHT
	# 我方用 ART-SP-32 藍線、敵方用 ART-SP-03 紅直線預警（均為 10f Sprite 序列幀）
	var tex_path: String = "res://assets/vfx/specials/vfx_cavalry_charge_lane_blue_1x10.png" if data.faction == "ally" else "res://assets/vfx/specials/vfx_telegraph_line_red_3phase_1x10.png"
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return
	var holder := Node3D.new()
	add_child(holder)
	holder.position = lane_dir * (dist * 0.5) + Vector3(0.0, 0.07, 0.0)
	holder.rotation.y = atan2(lane_dir.x, lane_dir.z)
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.hframes = 10
	sp.vframes = 1
	sp.frame = 0
	sp.axis = Vector3.AXIS_Y
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = -3
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fw: float = maxf(1.0, float(tex.get_width()) / 10.0)
	sp.pixel_size = 1.0 / fw
	sp.rotation.y = -PI * 0.5
	sp.scale = Vector3(dist, 1.0, 1.35)
	holder.add_child(sp)
	_charge_indicator = holder
	_charge_indicator_sprite = sp
	_charge_indicator_t = 0.0


func _clear_charge_indicator() -> void:
	if _charge_indicator != null and is_instance_valid(_charge_indicator):
		_charge_indicator.queue_free()
	_charge_indicator = null
	_charge_indicator_sprite = null
	_charge_indicator_t = 0.0


func _start_multi_hit_skill(act_name: String, target: Node3D, hits: int, interval: float, mult: float, stun_m: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = windup + float(hits) * interval + 0.25
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_action_dash_speed = 0.0
	_multi_hit_remaining = hits
	_multi_hit_interval = interval
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(0.0)
	_action_dir = _dir_to(target)
	_play_sprite_anim(&"attack")


func _start_ranged_attack(act_name: String, target: Node3D, dur: float, mult: float, is_fire: bool) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.28)
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_action_dash_speed = 0.0
	_multi_hit_mult = mult
	set_meta("_ranged_fire", is_fire)
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	var anim_nm: StringName = _resolve_attack_anim_name(act_name)
	_play_sprite_anim(anim_nm)
	_begin_frame_driven_attack(true, String(anim_nm))


## 依單位與招式名稱對應至專用技能動畫（自動啟用 ATTACK_FRAME_TABLE 內 "<unit_id>__<anim>" 逐格表）
func _resolve_attack_anim_name(act_name: String) -> StringName:
	if data == null:
		return &"attack"
	var uid: String = data.unit_id
	var desired: StringName = &"attack"
	match uid:
		"enemy_lancer":
			if act_name == "pierce_spike":
				desired = &"skill_stab_spike_burst"
			elif act_name == "spike_retreat":
				desired = &"skill_ground_spikes"
		"enemy_mage":
			if act_name == "corrupt_bolt":
				desired = &"skill_corrupt_bolt"
			elif act_name in ["corrupt_burst_proj", "corrupt_burst"]:
				desired = &"skill_corrupt_burst_charge"
			elif act_name == "corrupt_blink":
				desired = &"skill_corrupt_blink"
			elif act_name == "corrupt_mire":
				desired = &"skill_corrupt_mire"
			elif act_name == "empower":
				desired = &"skill_empower"
		"enemy_shield":
			if act_name == "shield_slam":
				desired = &"skill_shield_slam"
			elif act_name == "shield_cleave_270":
				desired = &"skill_cleave_270"
			elif act_name == "shield_heavy_slam":
				desired = &"skill_heavy_slam"
			elif act_name == "raise_shield":
				desired = &"skill_corrupt_guard"
		"enemy_wolf":
			if act_name == "wolf_pounce":
				desired = &"skill_pounce_windup"
		"ally_shield":
			if act_name == "shield_heavy_slam":
				desired = &"skill_heavy_slam"
			elif act_name == "shield_bash":
				desired = &"skill_shield_bash"
			elif act_name in ["raise_shield", "raise_shield_v2"]:
				desired = &"skill_shield_raise"
			elif act_name == "shield_cleave_270":
				desired = &"skill_cleave_270"
			elif act_name == "shield_quick_swing":
				desired = &"attack"
		"ally_assassin":
			if act_name == "ambush":
				desired = &"skill_ambush"
			elif act_name == "shadow_dodge":
				desired = &"skill_shadowstep"
		"ally_cavalry":
			if act_name == "breakthrough":
				desired = &"skill_sweep"
			elif act_name == "charge":
				desired = &"skill_charge"
			elif act_name == "basic" or act_name == "attack":
				desired = &"skill_lance_thrust"
		"ally_holy_mage":
			if act_name == "holy_flame_beam":
				desired = &"skill_beam_cast"
		"boss_stone_slime":
			if _stone_slime_behavior != null and _stone_slime_behavior.phase >= 2:
				return _phase_anim(&"attack")
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null and _anim_sprite.sprite_frames.has_animation(desired):
		return desired
	return &"attack"


func _begin_frame_driven_attack(is_ranged_act: bool, anim_name: String = "") -> void:
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null:
		_use_frame_driven_attack = true
		var resolved_anim: String = anim_name if not anim_name.is_empty() else str(_anim_sprite.animation)
		_attack_frame_spec = CombatJuice.get_attack_frame_spec(data.unit_id if data != null else "", is_ranged_act, resolved_anim)
		_anim_sprite.speed_scale = 1.0
		_anim_sprite.frame = 0
		_anim_sprite.play()
		_action_total = 2.2
		# 若該招 hold_frame == 0，立即觸發第 0 格停格與閃星（因 frame=0 不會主動觸發 frame_changed）
		if int(_attack_frame_spec.get("hold_frame", 1)) == 0:
			_on_sprite_frame_changed()
	else:
		_use_frame_driven_attack = false


func _on_sprite_frame_changed() -> void:
	if is_dead or _active_action_name.is_empty() or not _use_frame_driven_attack or not is_instance_valid(_anim_sprite):
		return
	var f: int = _anim_sprite.frame
	var hold_f: int = int(_attack_frame_spec.get("hold_frame", 1))
	var hit_f: int = int(_attack_frame_spec.get("hit_frame", 2))
	var act_frames: Array = _attack_frame_spec.get("active_frames", [2, 3]) as Array
	var max_act_f: int = int(act_frames.back()) if not act_frames.is_empty() else hit_f

	# 1. 蓄力舉手頂點 Anticipation Hold（慢蓄停格 0.30～0.45s，僅此瞬間依可格擋性閃黃／紅 Glint＋同步時機圈）
	if f == hold_f and not _hold_started:
		_hold_started = true
		_hold_remaining = float(_attack_frame_spec.get("hold_sec", 0.34))
		_anim_sprite.pause()
		if data != null and data.faction == "enemy" and not _action_glint_fired:
			_action_glint_fired = true
			var is_counterable: bool = bool(_attack_frame_spec.get("counterable", true))
			var snap_spd: float = float(_attack_frame_spec.get("snap_speed", 1.25))
			var anim_fps: float = maxf(1.0, _anim_sprite.sprite_frames.get_animation_speed(_anim_sprite.animation))
			var snap_to_hit_sec: float = float(maxi(1, hit_f - hold_f)) / (anim_fps * snap_spd)
			var total_lead_sec: float = _hold_remaining + snap_to_hit_sec
			var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.38) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
			var glint_slot: String = CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW if is_counterable else CombatJuice.VFX_SLOT_ENEMY_GLINT
			var ring_col: Color = Color(1.0, 0.90, 0.20, 0.96) if is_counterable else Color(1.0, 0.22, 0.22, 0.96)
			CombatJuice.spawn_vfx_slot(glint_slot, glint_pos, _facing_dir)
			CombatJuice.spawn_parry_timing_ring(glint_pos, total_lead_sec, ring_col, 1.35)
		return

	# 2. 進入 active_frames 判定窗（hit_frame 同步觸發傷害＋攻擊軌跡 VFX：我方金／敵方可格擋黃／不可格擋紅）
	if f >= hit_f and f <= max_act_f:
		_hitbox_active = true
		if not _action_fired:
			_action_fired = true
			var anim_name_str: String = str(_anim_sprite.animation)
			CombatJuice.log_hit_frame(data.unit_id if data != null else name, anim_name_str, f, act_frames, _active_action_name)
			var vfx_type: String = str(_attack_frame_spec.get("vfx_type", "slash"))
			if vfx_type == "slash":
				var slash_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.65) + Vector3(0.0, data.collision_height * special_visual_scale * 0.55, 0.0)
				if data.faction == "ally":
					CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_SMEAR_GOLD, slash_pos, _facing_dir)
				else:
					var can_counter: bool = bool(_attack_frame_spec.get("counterable", true))
					var enemy_slash_slot: String = CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW if can_counter else CombatJuice.VFX_SLOT_ENEMY_SLASH_RED
					if data.unit_id == "enemy_plant":
						enemy_slash_slot = CombatJuice.VFX_SLOT_PLANT_WHIP_YELLOW
					elif data.is_boss:
						enemy_slash_slot = CombatJuice.VFX_SLOT_BOSS_SLAM_ARC_YELLOW if can_counter else CombatJuice.VFX_SLOT_BOSS_SLAM_HEAVY_RED
					CombatJuice.spawn_vfx_slot(enemy_slash_slot, slash_pos, _facing_dir)
			elif vfx_type == "projectile" and data != null and data.unit_id == "enemy_plant":
				var whip_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.75) + Vector3(0.0, data.collision_height * special_visual_scale * 0.55, 0.0)
				CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_PLANT_WHIP_YELLOW, whip_pos, _facing_dir)
			_execute_standard_action_hit()
		return

	# 3. 離開 active_frames 進入後搖（Recovery）：嚴禁觸發傷害或格擋
	if f > max_act_f:
		_hitbox_active = false
		_in_recovery = true


func _start_aoe_skill(act_name: String, target: Node3D, dur: float, mult: float, radius: float, telegraph: float, stun_m: float, kb: float) -> void:
	var windup: float = _get_unit_windup_duration()
	_active_action_name = act_name
	_action_windup = windup
	_action_total = maxf(dur, windup + 0.30)
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_action_dash_speed = 0.0
	_action_dir = _dir_to(target)
	var aoe_pos: Vector3 = global_position if act_name == "ground_slam" else target.global_position
	set_meta("_aoe_spec", {"pos": aoe_pos, "mult": mult, "r": radius, "t": telegraph, "stun": stun_m, "kb": kb})
	_play_sprite_anim(&"attack")


func _set_meta_kb(kb: float) -> void:
	set_meta("_act_kb", kb)


func _tick_active_action(delta: float) -> void:
	_action_timer += delta

	# 動畫判定幀驅動模式（慢蓄 Anticipation Hold → 快速揮下進 hit_frame → 後搖絕不判傷）
	if _use_frame_driven_attack:
		if _active_action_name == "ambush" and not _action_fired and not _is_valid_target(_ambush_target):
			var abort_cd: float = data.get_skill_float("ambush", "abort_cd", ASSASSIN_AMBUSH_ABORT_CD)
			_skill_cooldowns["ambush"] = minf(float(_skill_cooldowns.get("ambush", abort_cd)), abort_cd)
			_ambush_target = null
			_cancel_current_action()
			current_target = _acquire_target()
			return
		_move_with_velocity(_compute_knockback_velocity())
		if _hold_remaining > 0.0:
			_hold_remaining -= delta
			if _hold_remaining <= 0.0 and is_instance_valid(_anim_sprite):
				_anim_sprite.speed_scale = float(_attack_frame_spec.get("snap_speed", 1.25))
				_anim_sprite.play()
			return
		var anim_done: bool = (not is_instance_valid(_anim_sprite)) or (not _anim_sprite.is_playing())
		if (anim_done and _action_fired) or _action_timer >= _action_total:
			_finish_current_action()
		return

	# 前搖預警閃星（僅供非動畫幀驅動之特殊衝鋒／多段技使用）
	if data != null and data.faction == "enemy" and not _action_fired and not _action_glint_fired and _action_windup > 0.0:
		var rem_to_hit: float = _action_windup - _action_timer
		if rem_to_hit <= 0.30 and rem_to_hit >= 0.0:
			_action_glint_fired = true
			var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.38) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
			CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _facing_dir)

	# 聖焰法師引導型追蹤火焰噴槍（4.0s 持續追蹤＋直線貫穿破坦 DoT）
	if _beam_channel_active:
		_tick_holy_flame_beam(delta)
		return

	# 多段連刺技能（槍兵三連刺 / 腐化刺兵連續刺擊）
	if _multi_hit_remaining > 0:
		var next_hit_t: float = _action_windup + float(3 - _multi_hit_remaining) * _multi_hit_interval
		if _action_timer >= next_hit_t:
			_action_fired = true
			_multi_hit_remaining -= 1
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, 0.0, data.attack_range + 0.4, 65.0)
		_move_with_velocity(_compute_knockback_velocity())
		if _action_timer >= _action_total:
			_finish_current_action()
		return

	# SHIELD-01：人類盾兵三招獨立時間軸
	if _active_action_name == "shield_quick_swing":
		_tick_shield_v2_m1(delta)
		return
	if _active_action_name == "shield_cleave_270":
		_tick_shield_v2_m2(delta)
		return
	if _active_action_name == "shield_heavy_slam":
		_tick_shield_v2_m3(delta)
		return
	if _active_action_name == "shield_slam" and _is_corrupt_shield_v2():
		_tick_corrupt_shield_slam(delta)
		return
	if _active_action_name == "corrupt_bolt" and _is_mage_v2():
		_tick_mage_bolt(delta)
		return
	if _active_action_name == "corrupt_burst" and _is_mage_v2():
		_tick_mage_burst(delta)
		return
	if _active_action_name == "corrupt_blink" and _is_mage_v2():
		_tick_mage_blink(delta)
		return
	if _active_action_name == "corrupt_mire" and _is_mage_v2():
		_tick_mage_mire(delta)
		return
	if _active_action_name == "death_curse" and _is_mage_v2():
		_tick_mage_death_curse(delta)
		return
	if _active_action_name == "shield_throw" and _is_shield_v2():
		_tick_shield_throw_action(delta)
		return
	if _active_action_name == "shield_leap" and _is_corrupt_shield_v2():
		_tick_shield_leap_action(delta)
		return
	if _active_action_name == "ambush_v34" and data != null and data.unit_id == "ally_assassin":
		_tick_assassin_ambush_v34(delta)
		return
	if _active_action_name == "blade_bounce" and data != null and data.unit_id == "ally_assassin":
		_tick_assassin_blade_bounce(delta)
		return
	if _active_action_name == "holy_flame_beam_v34" and data != null and data.unit_id == "ally_holy_mage":
		_tick_holy_flame_beam_v34(delta)
		return
	if _active_action_name == "charge" and not _cav_charge_phase.is_empty():
		_tick_cavalry_v2_charge(delta)
		return
	if _active_action_name == "breakthrough" and data != null and data.unit_id == "ally_cavalry":
		_tick_cavalry_v2_breakthrough(delta)
		return
	if _active_action_name == "pierce_spike" and data != null and data.unit_id == "enemy_lancer":
		_tick_spitter_v2_pierce(delta)
		return
	if _active_action_name == "spike_retreat" and data != null and data.unit_id == "enemy_lancer":
		_tick_spitter_v2_retreat(delta)
		return

	# 腐化狼指定飛撲（前搖霸體＋起跳鎖點＋跨排躍撲＋2.0m AOE）
	if not _pounce_phase.is_empty():
		_tick_wolf_pounce(delta)
		return

	# 腐化狼 basic_claw 鎖定短突進（0.0～0.16s 瞄準；0.16～0.32s 等速 7.5 m/s 突進上限 1.2m；無霸體）
	if _wolf_claw_active:
		_tick_wolf_claw(delta)
		return

	# 指向衝鋒技（騎兵／腐化盾兵）：前搖站定顯示路線，出手後高速固定方向衝刺並遵守物理碰撞等級
	if _is_directional_charge:
		if _action_timer < _action_windup:
			_move_with_velocity(_compute_knockback_velocity())
			return
		_action_fired = true
		_clear_charge_indicator()
		if _charge_dist_remaining > 0.0:
			_charge_speed_damp = minf(1.0, _charge_speed_damp + delta * 3.0)
			var spd: float = _action_dash_speed * _charge_speed_damp
			var prev_pos: Vector3 = global_position
			var push_res: Dictionary = _move_with_velocity(_action_dir * spd + _compute_knockback_velocity(), true)
			var moved_dist: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
			_charge_dist_remaining -= maxf(moved_dist, spd * delta * 0.5)
			var kb_val: float = float(get_meta("_act_kb", 0.0))
			_deliver_charge_path_hits(_multi_hit_mult, _multi_hit_stun, kb_val)

			# 撞到同等級（其他特種兵）：輕微阻擋減速但不強制中斷衝鋒
			var same_hits: Array = push_res.get("hit_same_tier", []) as Array
			if not same_hits.is_empty():
				_charge_speed_damp = minf(_charge_speed_damp, 0.72)

			# 撞到高等級（首領／玩家）：不可穿透，於對方前方停下結算傷害並結束衝刺
			var higher_hits: Array = push_res.get("blocked_by_higher", []) as Array
			if not higher_hits.is_empty():
				for blocker in higher_hits:
					_try_hit_charge_target(blocker, _multi_hit_mult, _multi_hit_stun, kb_val)
				_charge_dist_remaining = 0.0
				_finish_current_action()
				return

			# 撞到競技場邊界牆時停止衝鋒（MOTION_MODE_FLOATING 下地板也會觸發 is_on_wall，僅判水平牆面）
			if _is_hitting_horizontal_wall(_action_dir) or moved_dist < 0.005:
				_charge_dist_remaining = 0.0
		else:
			_move_with_velocity(_compute_knockback_velocity())

		if _charge_dist_remaining <= 0.0 or _action_timer >= _action_total:
			_finish_current_action()
		return

	# 一般衝鋒／撲擊移動（前搖期站定蓄力提示，結束後向前突進）
	if _action_dash_speed > 0.0:
		var dash_vel: Vector3 = _action_dir * _action_dash_speed if (_action_timer >= _action_windup * 0.72 and _action_timer <= _action_total - 0.10) else Vector3.ZERO
		_move_with_velocity(dash_vel + _compute_knockback_velocity(), true)
		if not _action_fired and _action_timer >= _action_windup:
			_action_fired = true
			_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), data.attack_range + 0.85, 85.0)
		if _action_timer >= _action_total:
			_finish_current_action()
		return

	# 一般前搖命中（近戰／遠程／GROUND_AOE）
	# 刺客突襲目標死亡防呆：若目標於背刺命中前已死亡，取消完整 10s CD 改為 2.0s 緩衝並重新索敵
	if _active_action_name == "ambush" and not _action_fired and not _is_valid_target(_ambush_target):
		var abort_cd: float = data.get_skill_float("ambush", "abort_cd", ASSASSIN_AMBUSH_ABORT_CD)
		_skill_cooldowns["ambush"] = minf(float(_skill_cooldowns.get("ambush", abort_cd)), abort_cd)
		_ambush_target = null
		_cancel_current_action()
		current_target = _acquire_target()
		return

	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		_execute_standard_action_hit()

	if _action_timer >= _action_total:
		_finish_current_action()


func _execute_standard_action_hit() -> void:
	if _active_action_name in ["vine_spike", "corrupt_burst", "holy_flame_orb", "ground_slam"]:
		var spec: Dictionary = get_meta("_aoe_spec", {})
		var total_dmg: float = _get_effective_damage() * float(spec.get("mult", 1.2))
		var direct_dmg: float = total_dmg
		var dot_total: float = 0.0
		var dot_dur: float = 0.0
		if _active_action_name == "corrupt_burst":
			var direct_ratio: float = data.get_skill_float("corrupt_burst", "direct_ratio", 0.35)
			direct_dmg = total_dmg * direct_ratio
			dot_dur = data.get_skill_float("corrupt_burst", "dot_duration", 4.0)
		elif _active_action_name == "holy_flame_orb":
			var direct_ratio: float = data.get_skill_float("holy_flame_orb", "direct_ratio", 0.35)
			direct_dmg = total_dmg * direct_ratio
			dot_dur = data.get_skill_float("holy_flame_orb", "dot_duration", 4.0)

		var warn: GroundAoeWarning = GroundAoeWarning.spawn(
			get_parent(),
			spec.get("pos", global_position) as Vector3,
			self,
			data.faction,
			float(spec.get("r", 2.2)),
			float(spec.get("t", 1.0)),
			direct_dmg,
			float(spec.get("stun", 1.0)),
			float(spec.get("kb", 0.0)),
			data.is_boss,
			dot_total,
			dot_dur
		)
		if warn != null and _active_action_name == "corrupt_burst":
			var atk_scale: float = special_atk_scale * effective_atk_mult
			var base_tick: float = data.get_skill_float("corrupt_burst", "base_dot_tick", 10.0) * atk_scale
			var hp_pct: float = data.get_skill_float("corrupt_burst", "max_hp_pct", 0.06)
			var cap_tick: float = minf(max_dot_tick_damage, data.get_skill_float("corrupt_burst", "max_dot_tick_damage", max_dot_tick_damage))
			var linger_dur: float = data.get_skill_float("corrupt_burst", "linger_duration", 2.0)
			warn.configure_percent_dot_zone("corrupt", "corrupt_lingering", base_tick, hp_pct, cap_tick, linger_dur, dot_dur)
		elif warn != null and _active_action_name == "holy_flame_orb":
			var atk_scale: float = special_atk_scale * effective_atk_mult
			var base_tick: float = data.get_skill_float("holy_flame_orb", "base_dot_tick", 10.0) * atk_scale
			var hp_pct: float = data.get_skill_float("holy_flame_orb", "max_hp_pct", 0.06)
			var cap_tick: float = minf(max_dot_tick_damage, data.get_skill_float("holy_flame_orb", "max_dot_tick_damage", max_dot_tick_damage))
			var linger_dur: float = data.get_skill_float("holy_flame_orb", "linger_duration", 2.0)
			var ab_dur: float = data.get_skill_float("holy_flame_orb", "armor_break_duration", 5.0)
			warn.configure_percent_dot_zone("holy_flame", "holy_flame_dot", base_tick, hp_pct, cap_tick, linger_dur, dot_dur, "armor_break", ab_dur)
	elif _active_action_name == "corrupt_burst_proj":
		# 腐化術士投射物技能：直擊 0.55x ＋ 落點生成 4.0s 腐化池（每 0.5s min(2.5 + 2.5% MaxHP, 30.0)，離圈 2.0s 殘留）
		var direct_mult: float = data.get_skill_float("corrupt_burst", "direct_mult", 0.55)
		var direct_dmg: float = _get_effective_damage() * direct_mult
		var atk_scale: float = special_atk_scale * effective_atk_mult
		var pool_spec: Dictionary = {
			"radius": data.get_skill_float("corrupt_burst", "radius", 2.4),
			"theme": "corrupt",
			"status_id": "corrupt_lingering",
			"base_tick": data.get_skill_float("corrupt_burst", "base_dot_tick", 2.5) * atk_scale,
			"max_hp_pct": data.get_skill_float("corrupt_burst", "max_hp_pct", 0.025),
			"max_tick_damage": minf(max_dot_tick_damage, data.get_skill_float("corrupt_burst", "max_dot_tick_damage", max_dot_tick_damage)),
			"linger_duration": data.get_skill_float("corrupt_burst", "linger_duration", 2.0),
			"zone_duration": data.get_skill_float("corrupt_burst", "dot_duration", 4.0),
		}
		var proj_spd: float = data.get_skill_float("corrupt_burst", "proj_speed", 17.5)
		var proj_rng: float = data.get_skill_float("corrupt_burst", "proj_range", 12.0)
		AiProjectile.spawn_corrupt_pool_orb(get_parent(), global_position, _action_dir, self, data.faction, direct_dmg, pool_spec, proj_spd, proj_rng)
	elif _active_action_name in ["basic_ranged", "fire_arrow"]:
		var dmg: float = _get_effective_damage() * _multi_hit_mult
		var is_basic_minion_shot: bool = _is_basic_minion()
		var proj: AiProjectile = null
		if data.unit_id == "ally_archer":
			proj = AiProjectile.spawn_arrow(get_parent(), global_position, _action_dir, self, data.faction, dmg, bool(get_meta("_ranged_fire", false)))
		elif data.unit_id == "ally_holy_mage":
			proj = AiProjectile.spawn_magic_orb(get_parent(), global_position, _action_dir, self, data.faction, dmg, Color(0.45, 0.92, 1.0, 1.0))
			if proj != null:
				proj.speed = 18.0
				proj.max_range = 12.5
		else:
			proj = AiProjectile.spawn_magic_orb(get_parent(), global_position, _action_dir, self, data.faction, dmg)
			# 腐化植物基礎射擊彈道速度與最大射程比照我方弓箭手
			if data.unit_id == "enemy_plant" and proj != null:
				proj.speed = 18.0
				proj.max_range = 12.0
		if is_basic_minion_shot and proj != null:
			proj.stun_multiplier = 0.0
			proj.causes_hitstun = false
			proj.allow_stun_accumulation = false
	elif _active_action_name == "pierce_spike":
		_deliver_pierce_spike()
	elif data.unit_id == "enemy_wolf":
		# 腐化狼普攻 basic_claw：單體近戰普攻（無扇形順劈 AOE），使用黃色敵方揮砍 sprite
		var reach: float = data.attack_range + 0.45
		var slash_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.55) + Vector3(0.0, data.collision_height * 0.48, 0.0)
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW, slash_pos, _action_dir)
		_deliver_single_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), reach, 75.0)
	else:
		if _active_action_name == "ambush":
			# ART-SP-50：刺客背刺交叉斬特效（256px, 10f @ 24fps）
			var slash_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.65) + Vector3(0.0, data.collision_height * special_visual_scale * 0.55, 0.0)
			CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/minion_assassin_ambush_cross_slash_1x10.png", slash_pos, 10, 24.0, 0.0110, _action_dir)
		var angle: float = 130.0 if _active_action_name == "heavy_cleave" else 75.0
		var reach: float = data.attack_range + 0.45
		CombatJuice.spawn_debug_hitbox_sector(global_position, _action_dir, reach, angle * 2.0, Color(0.20, 1.0, 0.42, 0.42), 0.16)
		_deliver_melee_strike(_multi_hit_mult, _multi_hit_stun, float(get_meta("_act_kb", 0.0)), reach, angle)


func _deliver_melee_strike(mult: float, stun_m: float, kb: float, reach: float, half_angle_deg: float) -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var dmg: float = _get_effective_damage() * mult
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	var hit_once: Array[Node] = []
	var candidates: Array = get_tree().get_nodes_in_group(target_group)
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and not candidates.has(forced_taunt_target):
		candidates.append(forced_taunt_target)
	for node in candidates:
		if not (node is Node3D) or not is_instance_valid(node) or hit_once.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		if _compute_net_distance(t3) > reach:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if half_angle_deg < 179.0 and to_t.length_squared() > 0.01 and _action_dir.dot(to_t.normalized()) < cos_lim:
			continue
		hit_once.append(t3)
		var eff_stun: float = 0.0 if _is_basic_minion() else stun_m
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, eff_stun, true, kb)
		pkt.set_source_position(global_position)
		if _is_basic_minion():
			pkt.causes_hitstun = false
			pkt.allow_stun_accumulation = false
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)


## 腐化刺兵專屬「隔山打牛・背後扇形散射 4 發骨刺投射物」：
## - 命中前排主目標（特別是我方盾兵）造成 primary_mult (預設 1.2x) 近戰傷害。
## - 從主目標「背後（攻擊延伸側）」生成 4 發獨立飛行骨刺／毒綠投射物，朝攻擊延伸方向呈 54° 扇形散射
##   （優先鎖定後方扇形內最多 4 名遠程／後排目標，不足則補齊均分扇形角度）。
## - 單發投射物傷害倍率 pierce_mult (預設 1.4x) 與冷卻 cd (預設 1.8s) 均可於 resources/units/enemy_lancer.tres 微調。
func _deliver_pierce_spike() -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var primary_mult: float = data.get_skill_float("pierce_spike", "primary_mult", 1.2)
	var pierce_mult: float = data.get_skill_float("pierce_spike", "pierce_mult", 1.4)
	var proj_count: int = maxi(1, int(data.get_skill_float("pierce_spike", "projectile_count", 4.0)))
	var fan_angle_deg: float = data.get_skill_float("pierce_spike", "fan_angle_deg", 54.0)
	var proj_speed: float = data.get_skill_float("pierce_spike", "proj_speed", 16.5)
	var proj_range: float = data.get_skill_float("pierce_spike", "proj_range", 9.5)
	var stun_m: float = data.get_skill_float("pierce_spike", "stun_mult", 1.0)
	var melee_reach: float = data.attack_range + 0.75

	var candidates: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		candidates.append(node as Node3D)
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and forced_taunt_target is Node3D:
		var ft: Node3D = forced_taunt_target as Node3D
		if not candidates.has(ft):
			candidates.append(ft)

	# 1. 鎖定前排主目標（優先 current_target 若在射程內，否則取前方最近敵人）
	var primary: Node3D = null
	if current_target != null and is_instance_valid(current_target) and current_target is Node3D:
		var ct: Node3D = current_target as Node3D
		if candidates.has(ct) and _compute_net_distance(ct) <= melee_reach:
			primary = ct
	if primary == null:
		var best_d: float = INF
		var cos_lim: float = cos(deg_to_rad(80.0))
		for c in candidates:
			var nd: float = _compute_net_distance(c)
			if nd > melee_reach:
				continue
			var to_c := Vector3(c.global_position.x - global_position.x, 0.0, c.global_position.z - global_position.z)
			if to_c.length_squared() > 0.01 and _action_dir.dot(to_c.normalized()) < cos_lim:
				continue
			if nd < best_d:
				best_d = nd
				primary = c

	if primary == null:
		return

	var spike_dir: Vector3 = _action_dir.normalized() if _action_dir.length_squared() > 0.001 else Vector3.LEFT
	var to_p := Vector3(primary.global_position.x - global_position.x, 0.0, primary.global_position.z - global_position.z)
	if to_p.length_squared() > 0.01:
		spike_dir = to_p.normalized()

	# 主目標（如我方盾兵）承受主攻擊傷害
	var p_pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, _get_effective_damage() * primary_mult, stun_m, true, 0.0)
	p_pkt.set_source_position(global_position)
	if primary.has_method("receive_damage"):
		primary.call("receive_damage", p_pkt)

	# 2. 計算主目標「背後（攻擊延伸側）」的投射物生成起點
	var p_rad_v: Variant = primary.get("collision_radius")
	var p_rad: float = float(p_rad_v) if p_rad_v != null else 0.45
	var exit_origin: Vector3 = primary.global_position + spike_dir * (p_rad + 0.30)

	# 3. 掃描主目標背後扇形區域內的後排單位（優先弓兵／遠程單位），最多鎖定 4 發方向
	var rear_candidates: Array[Dictionary] = []
	var detect_cos: float = cos(deg_to_rad(maxf(35.0, fan_angle_deg * 0.72)))
	for c in candidates:
		if c == primary:
			continue
		var rel := Vector3(c.global_position.x - exit_origin.x, 0.0, c.global_position.z - exit_origin.z)
		var dist: float = rel.length()
		if dist < 0.25 or dist > proj_range:
			continue
		var rdir: Vector3 = rel / dist
		if spike_dir.dot(rdir) < detect_cos:
			continue
		var is_ranged_tgt: bool = false
		var c_data: Variant = c.get("data")
		if c_data is UnitData:
			var cud: UnitData = c_data as UnitData
			is_ranged_tgt = (cud.faction != data.faction) and cud.is_ranged
		rear_candidates.append({
			"dir": rdir,
			"ranged_priority": 0 if is_ranged_tgt else 1,
			"dist": dist,
		})

	rear_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ranged_priority"]) != int(b["ranged_priority"]):
			return int(a["ranged_priority"]) < int(b["ranged_priority"])
		return float(a["dist"]) < float(b["dist"])
	)

	var launch_dirs: Array[Vector3] = []
	for rc in rear_candidates:
		if launch_dirs.size() >= proj_count:
			break
		launch_dirs.append(rc["dir"] as Vector3)

	# 若後方目標不足 4 名，剩餘發數依固定扇形角度均分補齊
	var half_fan: float = fan_angle_deg * 0.5
	var default_slots: Array[Vector3] = []
	for i in range(proj_count):
		var frac: float = 0.0 if proj_count <= 1 else (float(i) / float(proj_count - 1)) * 2.0 - 1.0
		default_slots.append(spike_dir.rotated(Vector3.UP, deg_to_rad(frac * half_fan)).normalized())

	for d_dir in default_slots:
		if launch_dirs.size() >= proj_count:
			break
		var too_close: bool = false
		for existing in launch_dirs:
			if existing.dot(d_dir) > 0.992:
				too_close = true
				break
		if not too_close:
			launch_dirs.append(d_dir)
	while launch_dirs.size() < proj_count:
		launch_dirs.append(default_slots[launch_dirs.size() % default_slots.size()])

	# 4. 生成 4 發獨立飛行骨刺／毒綠投射物（排除主目標防止二次受擊）
	var proj_dmg: float = _get_effective_damage() * pierce_mult
	var parent_node: Node = get_parent()
	if parent_node != null:
		for ldir in launch_dirs:
			AiProjectile.spawn_bone_spike(
				parent_node,
				exit_origin,
				ldir,
				self,
				data.faction,
				proj_dmg,
				stun_m,
				primary,
				proj_speed,
				proj_range
			)

	_spawn_pierce_exit_burst_vfx(exit_origin, spike_dir)


## 腐化刺兵貫穿背後噴發起點特效（移除舊版全場光條，僅在受擊目標背後留短促爆裂環與飛散閃光）
func _spawn_pierce_exit_burst_vfx(exit_pos: Vector3, dir: Vector3) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	# ART-SP-91：腐化刺兵背後出口扇形爆裂（256px, 10f @ 22fps，取代純色綠環 TorusMesh）
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/specials/minion_enemy_lancer_rear_fan_burst_1x10.png",
		Vector3(exit_pos.x, 0.85, exit_pos.z),
		10,
		22.0,
		0.0120,
		dir
	)


## 判斷目標是否為敵對 AI 遠程單位（不含主角，支援反轉陣營）
func _is_hostile_ai_ranged(target: Variant) -> bool:
	if data == null or target == null or not is_instance_valid(target):
		return false
	if target == ArenaManager.hero:
		return false
	if target is AIUnit:
		var other: AIUnit = target as AIUnit
		# v3.4：覆蓋 is_caster + is_ranged（兩標籤重疊僅算一次 ×1.8，不疊乘）
		return other.data != null and other.data.faction != data.faction and (other.data.is_ranged or other.data.is_caster)
	return false


## 腐化狼噬血續航回血（依 effective_max_hp 計算並封頂，已死／無效狼不回血，記錄不含溢補之實回量）
func apply_wolf_lifesteal_heal(ratio: float) -> float:
	if is_dead or current_hp <= 0.0 or not is_instance_valid(self) or is_queued_for_deletion():
		return 0.0
	if data == null or data.unit_id != "enemy_wolf" or ratio <= 0.0:
		return 0.0
	var prev: float = current_hp
	current_hp = minf(effective_max_hp, current_hp + effective_max_hp * ratio)
	var actual_heal: float = maxf(0.0, current_hp - prev)
	if actual_heal > 0.0 and ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_wolf_lifesteal_heal(actual_heal)
	return actual_heal


## 腐化狼 basic_claw 鎖定短突進起手（0.32s 前搖、無霸體、維持正常物理碰撞層）
func _start_wolf_claw_attack(target: Node3D, mult: float, stun_m: float) -> void:
	_active_action_name = "basic_melee"
	_wolf_claw_active = true
	_wolf_claw_target = target
	_wolf_claw_elapsed = 0.0
	_wolf_claw_dir_locked = false
	_wolf_claw_lunge_dist = 0.0
	_wolf_claw_lunge_stopped = false
	_action_windup = 0.32
	_action_total = 0.48
	_action_timer = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	_is_directional_charge = false
	_action_dash_speed = 0.0
	_multi_hit_remaining = 0
	_multi_hit_mult = mult
	_multi_hit_stun = stun_m
	_set_meta_kb(0.0)
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	collision_mask = _normal_collision_mask
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_play_sprite_anim(&"attack")


func _is_wolf_claw_blocked_by_any_unit() -> bool:
	if get_tree() == null:
		return false
	var check_nodes: Array = []
	for grp in ["ally_units", "enemy_units"]:
		for n in get_tree().get_nodes_in_group(grp):
			check_nodes.append(n)
	if is_instance_valid(ArenaManager.hero) and not check_nodes.has(ArenaManager.hero):
		check_nodes.append(ArenaManager.hero)
	for node in check_nodes:
		if node == self or not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node == ArenaManager.hero and int(node.get("current_state")) == 8:
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var other: Node3D = node as Node3D
		var or_v: Variant = other.get("collision_radius")
		var other_r: float = float(or_v) if or_v != null else (0.45 if other == ArenaManager.hero else 0.35)
		var threshold: float = collision_radius + other_r + 0.15
		var diff := Vector3(other.global_position.x - global_position.x, 0.0, other.global_position.z - global_position.z)
		var dist: float = diff.length()
		if dist <= threshold:
			if other == _wolf_claw_target or dist <= 0.01 or diff.dot(_action_dir) > 0.0:
				return true
	return false


func _tick_wolf_claw(delta: float) -> void:
	_wolf_claw_elapsed += delta
	var tgt_valid: bool = _is_valid_target(_wolf_claw_target)

	# 1. 0.0～0.16s：微調朝向目標；目標死亡／無效則直接取消普攻不滑行
	if not _wolf_claw_dir_locked:
		if not tgt_valid:
			_cancel_current_action()
			return
		_action_dir = _dir_to(_wolf_claw_target)
		_facing_dir = _action_dir
		if _wolf_claw_elapsed >= 0.16:
			_wolf_claw_dir_locked = true
			# 起手已達撞停閾值則位移 0m 直接揮爪
			if _is_wolf_claw_blocked_by_any_unit():
				_wolf_claw_lunge_stopped = true
		else:
			_move_with_velocity(_compute_knockback_velocity())
			return

	# 2. 0.16～0.32s：鎖定方向等速 7.5 m/s 向前突進（不受移速／緩速縮放），上限 1.2m
	if not _action_fired and not _wolf_claw_lunge_stopped:
		if not tgt_valid:
			# 突進途中目標死亡／無效：立即清零突進速度不補追
			_wolf_claw_lunge_stopped = true
			_move_with_velocity(_compute_knockback_velocity())
		elif _wolf_claw_lunge_dist >= 1.2 or _is_wolf_claw_blocked_by_any_unit():
			_wolf_claw_lunge_stopped = true
			_move_with_velocity(_compute_knockback_velocity())
		else:
			var rem: float = maxf(0.0, 1.2 - _wolf_claw_lunge_dist)
			var step_d: float = minf(7.5 * delta, rem)
			var eff_spd: float = step_d / maxf(delta, 0.0001)
			var prev_pos: Vector3 = global_position
			velocity = Vector3(_action_dir.x * eff_spd, 0.0, _action_dir.z * eff_spd) + _compute_knockback_velocity()
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)
			global_position = ArenaManager.clamp_to_arena_oval(global_position, collision_radius + 0.25)
			var moved: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
			_wolf_claw_lunge_dist += moved
			# 條件 (b)：遍歷 slide collision，任一碰撞法線 normal.dot(lunge_dir) < -0.5 立即停下（平行貼牆不誤停）
			for i in range(get_slide_collision_count()):
				var col: KinematicCollision3D = get_slide_collision(i)
				if col != null and col.get_normal().dot(_action_dir) < -0.5:
					_wolf_claw_lunge_stopped = true
					break
			# 條件 (a)/(c)：達 1.2m 上限或撞上任一存活單位即停
			if not _wolf_claw_lunge_stopped and (_wolf_claw_lunge_dist >= 1.2 or _is_wolf_claw_blocked_by_any_unit()):
				_wolf_claw_lunge_stopped = true
	else:
		_move_with_velocity(_compute_knockback_velocity())

	# 3. 0.32s 揮爪結算單體普攻
	if not _action_fired and _wolf_claw_elapsed >= 0.32:
		_action_fired = true
		_wolf_claw_lunge_stopped = true
		var reach: float = data.attack_range + 0.45
		var slash_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.55) + Vector3(0.0, data.collision_height * 0.48, 0.0)
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW, slash_pos, _action_dir)
		_deliver_single_melee_strike(_multi_hit_mult, _multi_hit_stun, 0.0, reach, 75.0)

	if _wolf_claw_elapsed >= _action_total:
		_finish_current_action()


## 單體近戰普攻（供腐化狼 basic_claw 使用：只命中 1 名目標，優先命中 current_target，否則最近目標）
func _deliver_single_melee_strike(mult: float, stun_m: float, kb: float, reach: float, half_angle_deg: float) -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var dmg: float = _get_effective_damage() * mult
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	var candidates: Array = get_tree().get_nodes_in_group(target_group)
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and not candidates.has(forced_taunt_target):
		candidates.append(forced_taunt_target)
	var chosen: Node3D = null
	var best_dist: float = INF
	for node in candidates:
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		var net_d: float = _compute_net_distance(t3)
		if net_d > reach:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if half_angle_deg < 179.0 and to_t.length_squared() > 0.01 and _action_dir.dot(to_t.normalized()) < cos_lim:
			continue
		if t3 == current_target:
			chosen = t3
			break
		if net_d < best_dist:
			best_dist = net_d
			chosen = t3
	if chosen == null:
		return
	var is_wolf_unit: bool = data != null and data.unit_id == "enemy_wolf"
	var is_ranged_prey: bool = is_wolf_unit and _is_hostile_ai_ranged(chosen)
	if is_ranged_prey:
		dmg *= 1.8
	var was_alive: bool = (not chosen.has_method("is_alive") or bool(chosen.call("is_alive"))) and (chosen != ArenaManager.hero or int(chosen.get("current_state")) != 8)
	var prev_hp: float = float(chosen.get("current_hp")) if chosen.get("current_hp") != null else 0.0
	var eff_stun: float = 0.0 if _is_basic_minion() else stun_m
	var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, eff_stun, true, kb)
	pkt.set_source_position(global_position)
	if _is_basic_minion():
		pkt.causes_hitstun = false
		pkt.allow_stun_accumulation = false
	if chosen.has_method("receive_damage"):
		chosen.call("receive_damage", pkt)
	if is_wolf_unit and was_alive:
		var new_hp: float = float(chosen.get("current_hp")) if (is_instance_valid(chosen) and chosen.get("current_hp") != null) else 0.0
		var hp_lost: float = maxf(0.0, prev_hp - new_hp)
		var is_now_dead: bool = (not is_instance_valid(chosen)) or (chosen.has_method("is_alive") and not bool(chosen.call("is_alive"))) or (chosen == ArenaManager.hero and int(chosen.get("current_state")) == 8) or new_hp <= 0.0
		if hp_lost > 0.0 and is_ranged_prey:
			apply_wolf_lifesteal_heal(0.03)
		if is_now_dead and is_ranged_prey:
			apply_wolf_lifesteal_heal(0.20)


## 腐化狼指定飛撲索敵：優先指定射程內敵對 AI 遠程單位（弓手、聖焰法師，不含主角）；場上無 AI 遠程時退回最近目標
func _find_wolf_pounce_target(min_range: float, max_range: float) -> Node3D:
	if data == null or get_tree() == null:
		return null
	var enemy_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var best_ranged: Node3D = null
	var best_ranged_dist: float = INF
	var has_any_ai_ranged_on_field: bool = false
	var best_fallback: Node3D = null
	var best_fallback_dist: float = INF

	for node in get_tree().get_nodes_in_group(enemy_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_untargetable") and bool(node.call("is_untargetable")):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		if node == ArenaManager.hero:
			if int(node.get("current_state")) == 8:
				continue
			if data.faction == "enemy" and node.has_method("is_smoke_hidden_from_mobs") and bool(node.call("is_smoke_hidden_from_mobs")):
				continue
		var t3 := node as Node3D
		var net_d: float = _compute_net_distance(t3)
		var is_ai_ranged: bool = (t3 != ArenaManager.hero) and (t3 is AIUnit) and (t3 as AIUnit).data != null and (t3 as AIUnit).data.is_ranged
		if is_ai_ranged:
			has_any_ai_ranged_on_field = true
			if net_d >= min_range and net_d <= max_range and net_d < best_ranged_dist:
				best_ranged_dist = net_d
				best_ranged = t3
		if net_d >= min_range and net_d <= max_range and net_d < best_fallback_dist:
			best_fallback_dist = net_d
			best_fallback = t3

	if best_ranged != null:
		return best_ranged
	if not has_any_ai_ranged_on_field:
		return best_fallback
	return null


func _is_wolf_pounce_super_armor() -> bool:
	return _active_action_name == "wolf_pounce" and (_pounce_phase == "windup" or _pounce_phase == "leap")


func _start_wolf_pounce(target: Node3D) -> void:
	if _is_mire_locked():
		return
	_active_action_name = "wolf_pounce"
	_pounce_phase = "windup"
	_pounce_target = target
	_pounce_timer = 0.0
	_pounce_windup = data.get_skill_float("wolf_pounce", "windup", 0.50)
	_pounce_leap_speed = maxf(6.0, data.get_skill_float("wolf_pounce", "leap_speed", 18.0))
	_pounce_cancelled_by_parry = false
	_action_timer = 0.0
	_action_windup = _pounce_windup
	_action_total = _pounce_windup + 1.5
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	_is_directional_charge = false
	_action_dash_speed = 0.0
	_action_dir = _dir_to(target)
	_facing_dir = _action_dir
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_wolf_pounce_cast()
	# 黃色前搖時機圈＋黃色閃星＋黃色小圓落點預警 sprite（嚴禁純色 Mesh）
	var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
	CombatJuice.spawn_parry_timing_ring(glint_pos, _pounce_windup, Color(1.0, 0.90, 0.22, 1.0))
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _facing_dir)
	_spawn_pounce_telegraph_vfx(target.global_position)
	_play_sprite_anim(_resolve_attack_anim_name("wolf_pounce"))


func _spawn_pounce_telegraph_vfx(world_pos: Vector3) -> void:
	_clear_pounce_telegraph_vfx()
	if get_tree() == null or get_tree().current_scene == null:
		return
	var tex: Texture2D = load("res://assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.name = "WolfPounceTelegraph"
	sp.texture = tex
	sp.hframes = 8
	sp.vframes = 1
	sp.frame = 0
	var aoe_r: float = data.get_skill_float("wolf_pounce", "aoe_radius", 2.0)
	var fw: float = maxf(1.0, float(tex.get_width()) / 8.0)
	sp.pixel_size = (aoe_r * 2.0) / fw
	sp.axis = Vector3.AXIS_Y
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = 42
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.modulate = Color(1.35, 1.15, 0.25, 0.80)
	sp.add_to_group("arena_transient_fx")
	get_tree().current_scene.add_child(sp)
	sp.global_position = Vector3(world_pos.x, 0.06, world_pos.z)
	_pounce_telegraph_sprite = sp


func _clear_pounce_telegraph_vfx() -> void:
	if _pounce_telegraph_sprite != null and is_instance_valid(_pounce_telegraph_sprite):
		_pounce_telegraph_sprite.queue_free()
	_pounce_telegraph_sprite = null


func _tick_wolf_pounce(delta: float) -> void:
	if _pounce_phase == "windup":
		_pounce_timer += delta
		var tgt_valid: bool = _is_valid_target(_pounce_target)
		if tgt_valid:
			var t3: Node3D = _pounce_target as Node3D
			_action_dir = _dir_to(t3)
			_facing_dir = _action_dir
			if is_instance_valid(_pounce_telegraph_sprite):
				_pounce_telegraph_sprite.global_position = Vector3(t3.global_position.x, 0.06, t3.global_position.z)
				_pounce_telegraph_sprite.frame = clampi(int((_pounce_timer / maxf(0.05, _pounce_windup)) * 7.0), 0, 7)
		_move_with_velocity(_compute_knockback_velocity())
		if _pounce_timer >= _pounce_windup:
			if not tgt_valid:
				# 目標死亡／消失：取消飛撲並設 CD 1.0s
				_skill_cooldowns["wolf_pounce"] = data.get_skill_float("wolf_pounce", "cancel_cd", 1.0)
				_finish_current_action(false)
				return
			# 起跳瞬間鎖定目標當下位置（飛行途中不追蹤），位移上限 8.0m
			var t3_takeoff: Node3D = _pounce_target as Node3D
			var raw_vec := Vector3(t3_takeoff.global_position.x - global_position.x, 0.0, t3_takeoff.global_position.z - global_position.z)
			var max_leap: float = data.get_skill_float("wolf_pounce", "max_leap_dist", 8.0)
			var dist: float = minf(raw_vec.length(), max_leap)
			var dir: Vector3 = raw_vec.normalized() if raw_vec.length_squared() > 0.0001 else _facing_dir
			_pounce_start_pos = global_position
			_pounce_dir = dir
			_action_dir = dir
			_facing_dir = dir
			_pounce_landing_pos = ArenaManager.clamp_to_arena_oval(_pounce_start_pos + dir * dist, collision_radius + 0.25)
			_pounce_total_dist = maxf(0.1, Vector2(_pounce_landing_pos.x - _pounce_start_pos.x, _pounce_landing_pos.z - _pounce_start_pos.z).length())
			_pounce_dist_remaining = _pounce_total_dist
			_pounce_phase = "leap"
			_action_fired = true
			_play_sprite_anim(&"skill_pounce_air")
			collision_mask = GameEvents.LAYER_ENVIRONMENT  # 跨過前排單位阻擋
			_skill_cooldowns["wolf_pounce"] = data.get_skill_float("wolf_pounce", "cd", 6.0)
			if is_instance_valid(_pounce_telegraph_sprite):
				_pounce_telegraph_sprite.global_position = Vector3(_pounce_landing_pos.x, 0.06, _pounce_landing_pos.z)
				_pounce_telegraph_sprite.frame = 7
		return

	if _pounce_phase == "leap":
		var step_dist: float = _pounce_leap_speed * delta
		var eff_spd: float = _pounce_leap_speed if step_dist <= _pounce_dist_remaining else (_pounce_dist_remaining / maxf(delta, 0.001))
		var prev_pos: Vector3 = global_position
		velocity = Vector3(_pounce_dir.x * eff_spd, 0.0, _pounce_dir.z * eff_spd)
		move_and_slide()
		global_position.y = 0.0
		global_position = ArenaManager.clamp_to_arena_oval(global_position, collision_radius + 0.25)
		var moved: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
		_pounce_dist_remaining = maxf(0.0, _pounce_dist_remaining - maxf(moved, step_dist * 0.5))

		# 拋物線視覺高度
		var progress: float = clampf(1.0 - (_pounce_dist_remaining / maxf(0.1, _pounce_total_dist)), 0.0, 1.0)
		if is_instance_valid(visual_root):
			visual_root.position.y = sin(progress * PI) * 1.45

		var hit_wall: bool = _is_hitting_horizontal_wall(_pounce_dir) or (step_dist > 0.02 and moved < 0.005)
		if hit_wall or _pounce_dist_remaining <= 0.0:
			if is_instance_valid(visual_root):
				visual_root.position.y = 0.0
			_execute_wolf_pounce_landing()
			_finish_current_action()


func _execute_wolf_pounce_landing() -> void:
	_clear_pounce_telegraph_vfx()
	_play_sprite_anim(&"skill_pounce_land")
	collision_mask = _normal_collision_mask
	# 落地恢復碰撞若與單位重疊，沿最近安全方向推開避免卡模
	ArenaManager.resolve_tier_push(self, _pounce_dir, false)
	_separate_from_overlapping_units_on_landing()

	var aoe_r: float = data.get_skill_float("wolf_pounce", "aoe_radius", 2.0)
	var dmg_mult: float = data.get_skill_float("wolf_pounce", "mult", 2.2)
	var stun_m: float = data.get_skill_float("wolf_pounce", "stun_mult", 1.0)
	var bleed_mult: float = data.get_skill_float("wolf_pounce", "bleed_mult", 1.2)
	var bleed_dur: float = data.get_skill_float("wolf_pounce", "bleed_duration", 3.0)
	var bleed_max: int = int(data.get_skill_float("wolf_pounce", "bleed_max_stacks", 2.0))
	var stagger_dur: float = data.get_skill_float("wolf_pounce", "stagger_duration", 0.4)
	var slow_dur: float = data.get_skill_float("wolf_pounce", "slow_duration", 2.0)

	var base_eff: float = _get_effective_damage()
	var aoe_dmg: float = base_eff * dmg_mult
	var bleed_ticks: float = maxf(1.0, bleed_dur / StatusManager.TICK_INTERVAL)
	var bleed_tick_dmg: float = (base_eff * bleed_mult) / bleed_ticks

	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var candidates: Array = get_tree().get_nodes_in_group(target_group)
	var hero_node: Node3D = ArenaManager.hero if is_instance_valid(ArenaManager.hero) else null

	# 1. 先結算主角（若主角於 2.0m 範圍內成功 PARRY／看破，直接取消整次落地 AOE 與全目標異常）
	var lifesteal_hit_count: int = 0
	if data.faction == "enemy" and hero_node != null and int(hero_node.get("current_state")) != 8:
		var hd: float = Vector2(hero_node.global_position.x - global_position.x, hero_node.global_position.z - global_position.z).length()
		if hd <= aoe_r:
			var hero_inv: bool = hero_node.has_method("is_invincible") and bool(hero_node.call("is_invincible"))
			var hpkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, aoe_dmg, stun_m, true, 0.8)
			hpkt.set_source_position(global_position)
			hpkt.hit_style = "crit"
			if hero_node.has_method("receive_damage"):
				hero_node.call("receive_damage", hpkt)
			if _pounce_cancelled_by_parry:
				return
			if not hero_inv:
				if ArenaManager.is_stage_telemetry_active():
					ArenaManager.stage_telemetry.record_wolf_pounce_hit()
				var hsm: StatusManager = hero_node.get_node_or_null("StatusManager") as StatusManager
				if is_instance_valid(hsm):
					hsm.add_bleed_stack(bleed_dur, bleed_tick_dmg, bleed_max, false, data.faction, data.unit_id, false, self)

	# 2. 落地衝擊 sprite（嚴禁純色 Mesh／圓盤）
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_BOSS_SLAM_ARC_YELLOW, global_position + Vector3(0.0, 0.35, 0.0), _pounce_dir)

	# 3. 結算範圍內所有非玩家目標（AOE 傷害［對敵對 AI 遠程 ×1.8］+ 噬血回血 + 流血 + 0.4s 僵直 + 30% 緩速 2.0s）
	for node in candidates:
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node == hero_node:
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		var td: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if td > aoe_r:
			continue
		# v3.4：狼飛撲命中 is_caster → 先扣直傷前當前生命 30% 真傷 + 2.0s root 定身
		var t_ud_v: Variant = t3.get("data")
		var is_caster_prey: bool = (t_ud_v is UnitData) and (t_ud_v as UnitData).is_caster and (t_ud_v as UnitData).faction != data.faction
		if is_caster_prey and t3.has_method("apply_true_damage"):
			var caster_hp0: float = float(t3.get("current_hp")) if t3.get("current_hp") != null else 0.0
			var td_pct: float = data.get_skill_float("wolf_pounce", "caster_true_dmg_pct", 0.30)
			var r_dur: float = data.get_skill_float("wolf_pounce", "caster_root_duration", 2.0)
			t3.call("apply_true_damage", maxf(0.0, caster_hp0 * td_pct), self, data.faction, "wolf_pounce")
			var c_sm: StatusManager = t3.get_node_or_null("StatusManager") as StatusManager
			if c_sm != null and is_instance_valid(t3) and (not t3.has_method("is_alive") or bool(t3.call("is_alive"))):
				if c_sm.apply_status("root", r_dur, 0.0, 1.0, false) and ArenaManager.is_stage_telemetry_active():
					ArenaManager.stage_telemetry.record_root_applied()
		var is_ranged_prey: bool = _is_hostile_ai_ranged(t3)
		var hit_dmg: float = aoe_dmg * 1.8 if is_ranged_prey else aoe_dmg
		var prev_hp: float = float(t3.get("current_hp")) if t3.get("current_hp") != null else 0.0
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, hit_dmg, stun_m, true, 0.8)
		pkt.set_source_position(global_position)
		pkt.hit_style = "crit"
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_wolf_pounce_hit()
		var new_hp: float = float(t3.get("current_hp")) if (is_instance_valid(t3) and t3.get("current_hp") != null) else 0.0
		var hp_lost: float = maxf(0.0, prev_hp - new_hp)
		var is_now_dead: bool = (not is_instance_valid(t3)) or (t3.has_method("is_alive") and not bool(t3.call("is_alive"))) or new_hp <= 0.0
		if hp_lost > 0.0 and is_ranged_prey and lifesteal_hit_count < 3:
			lifesteal_hit_count += 1
			apply_wolf_lifesteal_heal(0.03)
		if is_now_dead and is_ranged_prey:
			apply_wolf_lifesteal_heal(0.20)
		if is_now_dead:
			continue
		var sm: StatusManager = t3.get_node_or_null("StatusManager") as StatusManager
		if is_instance_valid(sm):
			sm.add_bleed_stack(bleed_dur, bleed_tick_dmg, bleed_max, false, data.faction, data.unit_id, false, self)
			sm.apply_status("slow_30", slow_dur, 0.0, 1.0, false)
		if t3.has_method("apply_light_stagger"):
			t3.call("apply_light_stagger", stagger_dur)


func _separate_from_overlapping_units_on_landing() -> void:
	if get_tree() == null:
		return
	for grp in ["ally_units", "enemy_units"]:
		for node in get_tree().get_nodes_in_group(grp):
			if node == self or not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			var other: Node3D = node as Node3D
			var or_v: Variant = other.get("collision_radius")
			var min_d: float = collision_radius + (float(or_v) if or_v != null else 0.35)
			var diff := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
			var d: float = diff.length()
			if d < min_d:
				var push_dir: Vector3 = diff / d if d > 0.001 else (-_pounce_dir)
				global_position = ArenaManager.clamp_to_arena_oval(global_position + push_dir * (min_d - d + 0.05), collision_radius + 0.25)


func _cast_aoe_buff(status_id: String, radius: float, duration: float) -> void:
	var my_group: String = "ally_units" if data.faction == "ally" else "enemy_units"
	var r_sq: float = radius * radius
	for node in get_tree().get_nodes_in_group(my_group):
		if node is Node3D and is_instance_valid(node):
			if (node as Node3D).global_position.distance_squared_to(global_position) <= r_sq:
				var sm: StatusManager = node.get_node_or_null("StatusManager") as StatusManager
				if sm != null:
					sm.apply_status(status_id, duration)


func _deliver_charge_path_hits(mult: float, stun_m: float, kb: float) -> void:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or _charge_hit_targets.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3 := node as Node3D
		if _compute_net_distance(t3) <= 0.45:
			_try_hit_charge_target(t3, mult, stun_m, kb)


func _try_hit_charge_target(target: Variant, mult: float, stun_m: float, kb: float) -> void:
	if _charge_max_hits > 0 and _charge_hit_targets.size() >= _charge_max_hits:
		return
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return
	var t3: Node3D = target as Node3D
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	if not t3.is_in_group(target_group) or _charge_hit_targets.has(t3):
		return
	if t3.has_method("is_alive") and not bool(t3.call("is_alive")):
		return
	_charge_hit_targets.append(t3)
	if data != null and data.unit_id == "ally_cavalry" and _active_action_name == "charge":
		# ART-SP-34：騎兵衝鋒撞擊特效（256px, 10f @ 22fps）
		var imp_pos: Vector3 = Vector3(t3.global_position.x, 0.85, t3.global_position.z)
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/minion_cavalry_charge_impact_1x10.png", imp_pos, 10, 22.0, 0.0110, _action_dir)
	var dmg: float = _get_effective_damage() * mult
	var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
	pkt.set_source_position(global_position)
	if t3.has_method("receive_damage"):
		t3.call("receive_damage", pkt)


func _finish_current_action(apply_recovery_pause: bool = true) -> void:
	var had_action: bool = not _active_action_name.is_empty()
	_active_action_name = ""
	_action_timer = 0.0
	_action_total = 0.0
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_hold_started = false
	_hold_remaining = 0.0
	_hitbox_active = false
	_in_recovery = false
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.0
	_action_dash_speed = 0.0
	_is_directional_charge = false
	_cav_charge_phase = ""
	_cav_phase_timer = 0.0
	_cav_turn_glint_fired = false
	_cav_turn_flipped = false
	_clear_charge_indicator()
	_charge_hit_targets.clear()
	_charge_dist_remaining = 0.0
	_charge_speed_damp = 1.0
	_charge_max_hits = -1
	_pounce_phase = ""
	_pounce_target = null
	_pounce_timer = 0.0
	_pounce_dist_remaining = 0.0
	_wolf_claw_active = false
	_wolf_claw_target = null
	_wolf_claw_elapsed = 0.0
	_wolf_claw_dir_locked = false
	_wolf_claw_lunge_dist = 0.0
	_wolf_claw_lunge_stopped = false
	_clear_pounce_telegraph_vfx()
	_clear_shield_v2_m3_telegraph()
	_clear_shield_m2_cleave_telegraph()
	_clear_mage_burst_telegraph()
	_s2_phase = ""
	_s2_flash_fired = false
	_s2_hit_mask = 0
	_s2_lunge_dist_moved = 0.0
	_s2_lunge_stopped = false
	_cs_slam_phase = ""
	_cs_slam_traveled = 0.0
	if is_instance_valid(visual_root) and (_stone_slime_behavior == null or not _stone_slime_behavior.is_leaping()):
		visual_root.position.y = 0.0
	_clear_charge_indicator()
	_clear_holy_flame_beam()
	_ambush_target = null
	_multi_hit_remaining = 0
	collision_mask = _normal_collision_mask
	if apply_recovery_pause and had_action and data != null and not data.is_boss and data.unit_id != "enemy_wolf" and mob_post_attack_pause > 0.0:
		_post_attack_pause_timer = maxf(_post_attack_pause_timer, mob_post_attack_pause)


func _cancel_current_action() -> void:
	# SHIELD-01：M2／M3 被硬控或 PARRY 打斷時，從當下起算獨立 CD 與 2.5s 共用鎖（M3 不觸發判定）
	if _active_action_name == "shield_cleave_270" and data != null:
		_skill_cooldowns["shield_cleave_270"] = data.get_skill_float("shield_cleave_270", "cd", 6.0)
		_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_cleave_270", "shared_lock", 2.5))
	elif _active_action_name == "shield_heavy_slam" and data != null:
		_clear_shield_v2_m3_telegraph()
		_skill_cooldowns["shield_heavy_slam"] = data.get_skill_float("shield_heavy_slam", "cd", 7.0)
		_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_heavy_slam", "shared_lock", 2.5))
	elif _active_action_name == "shield_slam" and _is_corrupt_shield_v2():
		_skill_cooldowns["shield_slam"] = data.get_skill_float("shield_slam", "cd", 12.0)
		_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_slam", "shared_lock", 2.5))
	elif _active_action_name == "corrupt_burst" and _is_mage_v2():
		_clear_mage_burst_telegraph()
		_skill_cooldowns["corrupt_burst"] = data.get_skill_float("corrupt_burst", "cd", 6.5)
	elif _active_action_name == "corrupt_blink" and _is_mage_v2() and not _action_fired:
		_skill_cooldowns["corrupt_blink"] = data.get_skill_float("corrupt_blink", "cd", 11.0)
	elif _active_action_name == "death_curse" and _is_mage_v2():
		var src_lbl: String = _pending_curse_interrupt_source if not _pending_curse_interrupt_source.is_empty() else "interrupt"
		_pending_curse_interrupt_source = ""
		_end_death_curse(true, src_lbl)
		return
	elif _active_action_name == "holy_flame_beam_v34":
		var src_lbl2: String = _pending_curse_interrupt_source if not _pending_curse_interrupt_source.is_empty() else "interrupt"
		_pending_curse_interrupt_source = ""
		_end_holy_flame_beam_v34(true, src_lbl2)
		return
	elif _active_action_name == "charge" and not _cav_charge_phase.is_empty() and data != null:
		_clear_charge_indicator()
		_skill_cooldowns["charge"] = data.get_skill_float("charge", "cd", 7.0) + randf_range(0.0, mob_attack_cd_jitter_max)
	_s2_pending_action = ""
	_s2_turn_timer = 0.0
	# 腐化狼指定飛撲打斷 CD 分流：前搖被打斷設 CD 1.0s；滯空被打斷設 CD 6.0s 且不觸發落地 AOE
	if _active_action_name == "wolf_pounce" and data != null:
		if _pounce_phase == "windup":
			_skill_cooldowns["wolf_pounce"] = data.get_skill_float("wolf_pounce", "cancel_cd", 1.0)
		elif _pounce_phase == "leap":
			_skill_cooldowns["wolf_pounce"] = data.get_skill_float("wolf_pounce", "cd", 6.0)
	_finish_current_action(false)
	if _stone_slime_behavior != null:
		_stone_slime_behavior.on_interrupted()


## 英雄反制成功時強制中斷（含首領；失衡秒數預設讀取 CombatJuice.PARRY_STAGGER_SEC）
func on_counter_interrupted(_counter_label: String, stagger_sec: float = -1.0) -> void:
	if is_dead:
		return
	var was_shield_m2: bool = (_active_action_name == "shield_cleave_270")
	var was_cs_slam: bool = (_active_action_name == "shield_slam" and _is_corrupt_shield_v2())
	var was_cav_charge: bool = (_active_action_name == "charge" and not _cav_charge_phase.is_empty())
	var was_spitter_pierce: bool = (_active_action_name == "pierce_spike" and data != null and data.unit_id == "enemy_lancer")
	if _active_action_name == "wolf_pounce":
		_pounce_cancelled_by_parry = true
	_cancel_current_action()
	if was_cav_charge and data != null:
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_cavalry_charge_parried()
		special_parry_override(
			"charge",
			data.get_skill_float("charge", "parry_stagger", 1.8),
			data.get_skill_float("charge", "parry_vuln", 0.30),
			data.get_skill_float("charge", "cd", 7.0)
		)
		return
	if was_spitter_pierce and data != null:
		on_spitter_main_spike_parried()
		return
	if was_shield_m2 and data != null:
		if ArenaManager.is_stage_telemetry_active() and _is_shield_v2():
			ArenaManager.stage_telemetry.record_shield_m2_parried()
		var p_stag: float = data.get_skill_float("shield_cleave_270", "parry_stagger", 1.2)
		var p_vuln: float = data.get_skill_float("shield_cleave_270", "parry_vuln", 0.20)
		_counter_stagger_timer = maxf(_counter_stagger_timer, p_stag)
		_shield_vuln_timer = maxf(_shield_vuln_timer, p_stag)
		_shield_vuln_bonus = maxf(_shield_vuln_bonus, p_vuln)
		return
	if was_cs_slam and data != null:
		var s_stag: float = data.get_skill_float("shield_slam", "parry_stagger", 1.2)
		_counter_stagger_timer = maxf(_counter_stagger_timer, s_stag)
		return
	var dur: float = stagger_sec if stagger_sec > 0.0 else CombatJuice.PARRY_STAGGER_SEC
	_counter_stagger_timer = maxf(_counter_stagger_timer, dur)


## 輕微硬直與強制中斷（供權杖精準格擋 360° 環形聖光波、長矛保齡球撞擊等使用；首領免疫波及中斷）
func apply_light_stagger(duration: float) -> void:
	if is_dead or (data != null and data.is_boss):
		return
	if _is_cavalry_out_leg_super_armor():
		# CAVALRY-02：去程霸體期間輕硬直（如盾兵 M3 stagger_non_player）不打斷，仍照常受傷
		_hurt_flash_timer = maxf(_hurt_flash_timer, 0.16)
		return
	_cancel_current_action()
	_hurt_timer = maxf(_hurt_timer, duration)
	_hurt_flash_timer = maxf(_hurt_flash_timer, 0.16)


## 長矛右鍵柄擊微撤「保齡球碰撞效應」：進入 0.5s 擊飛／撞擊狀態（乘算 Engine.time_scale）
func start_bowling_knockback(
	attacker: Variant,
	dir: Vector3,
	knockback_dist: float,
	duration: float,
	collision_dmg: float,
	stagger_dur: float = 0.6,
	slow_dur: float = 2.0
) -> void:
	if is_dead or (data != null and data.is_boss):
		return
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() <= 0.0001:
		return
	var dur: float = maxf(0.10, duration)
	_cancel_current_action()
	_knockback_dir = flat_dir.normalized()
	_knockback_duration = dur
	_knockback_timer = dur
	_knockback_speed = (2.0 * maxf(0.5, knockback_dist)) / dur
	_hurt_timer = maxf(_hurt_timer, dur)
	_bowling_timer = dur
	_bowling_attacker = attacker
	_bowling_damage = maxf(0.0, collision_dmg)
	_bowling_stagger = stagger_dur
	_bowling_slow_duration = slow_dur
	_bowling_hit_targets.clear()
	_bowling_hit_targets.append(self)


func _tick_bowling_collisions() -> void:
	var group_name: String = "enemy_units" if (data != null and data.faction == "enemy") else "ally_units"
	var my_r: float = data.collision_radius if data != null else 0.35
	for node in get_tree().get_nodes_in_group(group_name):
		if node == self or not is_instance_valid(node) or not (node is Node3D) or _bowling_hit_targets.has(node):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var other: Node3D = node as Node3D
		var other_r: float = 0.35
		var od: Variant = other.get("data")
		if od is UnitData:
			other_r = (od as UnitData).collision_radius
		var dist: float = Vector2(other.global_position.x - global_position.x, other.global_position.z - global_position.z).length()
		if dist <= my_r + other_r + 0.55:
			_bowling_hit_targets.append(other)
			var pkt := DamagePacket.create(_bowling_attacker, "player", DamagePacket.AttackType.MELEE, _bowling_damage, 0.5, false, 1.4)
			pkt.causes_hitstun = false
			pkt.set_source_position(global_position)
			pkt.hit_style = "normal"
			pkt.statuses_to_apply.append({"id": "slow_40", "duration": _bowling_slow_duration, "intensity": 1.0})
			if other.has_method("receive_damage"):
				other.call("receive_damage", pkt)
			if other.has_method("apply_light_stagger"):
				other.call("apply_light_stagger", _bowling_stagger)
			GameEvents.counter_triggered.emit("撞擊!", other.global_position + Vector3(0.0, 1.9, 0.0))


## 統一受擊管線
func receive_damage(packet: DamagePacket) -> float:
	if packet == null or is_dead:
		return 0.0

	# 刺客潛行破隱：只要自身受擊即立刻解除潛行進入戰鬥
	if _is_stealth_standby and packet.base_damage > 0.0:
		_break_assassin_stealth()

	# v3.4：shield_throw / shield_leap 不可被 shadow_dodge 閃避
	var bypass_shadow_dodge: bool = packet.damage_cause in ["shield_throw", "shield_leap"]
	if not bypass_shadow_dodge and packet.base_damage > 0.0 and data != null and data.skills.has("shadow_dodge"):
		var dodge_chance: float = data.get_skill_float("shadow_dodge", "chance", 0.30)
		if randf() < dodge_chance:
			GameEvents.damage_number_requested.emit(0.0, global_position + Vector3(0.0, data.collision_height + 0.35, 0.0), "dodge")
			return 0.0

	var guard_mult: float = 1.0
	var was_v2_guarding: bool = _shield_v2_guard_active
	var v2_is_front: bool = true
	var v2_bypass_guard: bool = (not packet.is_direct_hit) or packet.ignore_damage_reduction or (not packet.is_counterable())
	var to_attacker_xz := Vector3.ZERO
	if packet.attacker != null and is_instance_valid(packet.attacker) and packet.attacker is Node3D:
		to_attacker_xz = (packet.attacker as Node3D).global_position - global_position
	elif packet.has_source_position:
		to_attacker_xz = packet.source_position - global_position
	else:
		to_attacker_xz = -packet.compute_knockback_dir(global_position)
	to_attacker_xz.y = 0.0
	if was_v2_guarding:
		var half_deg: float = data.get_skill_float("raise_shield_v2", "front_half_angle_deg", 105.0)
		v2_is_front = (to_attacker_xz.length_squared() < 0.01) or (_facing_dir.dot(to_attacker_xz.normalized()) >= cos(deg_to_rad(half_deg)))
		if not v2_bypass_guard and v2_is_front:
			var front_dr: float = data.get_skill_float("raise_shield_v2", "front_dr", 0.80)
			guard_mult = 1.0 - front_dr
			_shield_v2_raw_taken += maxf(0.0, packet.base_damage)
	# SHIELD-02：腐化盾兵 raise_shield 360° 周身直接傷害 -60%（DoT／穿透／不可格擋穿透減傷）；正面 ±105° 供 cannot_guard_break_front 判定
	var was_cs_guarding: bool = _cs_guard_active
	var cs_is_front: bool = true
	var cs_bypass_guard: bool = (not packet.is_direct_hit) or packet.ignore_damage_reduction or (not packet.is_counterable())
	if was_cs_guarding:
		cs_is_front = (to_attacker_xz.length_squared() < 0.01) or (_facing_dir.dot(to_attacker_xz.normalized()) >= cos(deg_to_rad(105.0)))
		if not cs_bypass_guard:
			var cs_dr: float = data.get_skill_float("raise_shield", "dr", 0.60)
			guard_mult = 1.0 - cs_dr
	# 其他單位維持舊版正面 ±75° 架盾減傷 60%
	elif _shield_guard_timer > 0.0 and packet.is_counterable() and not packet.ignore_damage_reduction:
		var to_src := -packet.compute_knockback_dir(global_position)
		if to_src.length_squared() < 0.01 or _facing_dir.dot(to_src) >= cos(deg_to_rad(75.0)):
			guard_mult = 1.0 - _shield_dr

	# 盾兵／腐化盾兵「反圍毆被動」：每有 1 名敵方近戰貼身，受到的基礎小兵傷害額外減免 10%（上限 40%，DoT 不適用）
	var anti_swarm_mult: float = _compute_shield_anti_swarm_multiplier(packet)

	var dmg_mult: float = status_manager.get_damage_taken_multiplier(packet.ignore_damage_reduction) if is_instance_valid(status_manager) else 1.0
	if _shield_vuln_timer > 0.0 and _shield_vuln_bonus > 0.0:
		dmg_mult *= (1.0 + _shield_vuln_bonus)
	var dr_mult: float = guard_mult * anti_swarm_mult
	if _rts_shield_wall_dr_timer > 0.0 and _rts_shield_wall_dr > 0.0 and not packet.ignore_damage_reduction:
		# RTS 共鳴盾陣減傷（15%~35%）：與所有既有減傷合併後，總減傷硬上限為 60%（承受係數下限 0.40）
		var status_dr: float = minf(1.0, dmg_mult)
		var status_vuln: float = maxf(1.0, dmg_mult)
		dr_mult = maxf(0.40, status_dr * dr_mult * (1.0 - _rts_shield_wall_dr))
		dmg_mult = status_vuln
	var boss_aoe_mult: float = 1.0
	if data != null and data.faction == "ally" and ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		if packet.attack_type == DamagePacket.AttackType.GROUND_AOE and packet.is_boss_aoe:
			boss_aoe_mult = ArenaManager.boss_aoe_vs_minion_mult
	var actual: float = maxf(0.0, packet.base_damage * dmg_mult * dr_mult * boss_aoe_mult)

	if actual > 0.0:
		_ooc_timer = 0.0
		if packet.attack_type == DamagePacket.AttackType.MELEE:
			_cav_last_melee_dmg_age = 0.0
		if data != null and data.faction == "ally":
			if not packet.damage_cause.is_empty():
				last_damage_cause = packet.damage_cause
			elif packet.hit_style == "dot":
				last_damage_cause = "dot"
			elif packet.attacker != null and is_instance_valid(packet.attacker) and packet.attacker == ArenaManager.active_boss:
				last_damage_cause = "boss_melee"
			else:
				last_damage_cause = "other"
		if data != null and data.is_boss and ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
			var from_hero: bool = (packet.attacker == ArenaManager.hero) or (packet.source_faction == "player")
			var wid: int = 0
			var minion_uid: String = ""
			var hero_src: String = "other"
			if from_hero:
				hero_src = BossModeTelemetry.classify_hero_damage_source(packet, ArenaManager.hero)
			elif packet.attacker != null and is_instance_valid(packet.attacker):
				var wv: Variant = packet.attacker.get("boss_wave_id")
				if wv != null:
					wid = int(wv)
				var att_data: Variant = packet.attacker.get("data")
				if att_data != null and att_data.get("unit_id") != null:
					minion_uid = str(att_data.get("unit_id"))
				elif packet.attacker.is_in_group("weapon_minions"):
					# 權杖綁定隨從歸入主角其他傷害
					from_hero = true
					hero_src = "other"
				else:
					minion_uid = str(packet.attacker.name)
			var is_p2: bool = (_stone_slime_behavior != null and _stone_slime_behavior.phase >= 2) or (current_hp <= effective_max_hp * 0.5)
			ArenaManager.boss_telemetry.record_boss_damage(actual, from_hero, wid, hero_src, minion_uid, is_p2)
		if data.faction == "enemy" and ArenaManager.battle_stats != null:
			var dealt_by_hero: bool = packet.attacker != null and is_instance_valid(packet.attacker) and (packet.attacker == ArenaManager.hero or packet.attacker.is_in_group("weapon_minions"))
			ArenaManager.battle_stats.call("record_damage_dealt", actual, dealt_by_hero)

	# 傷害結算順序：magic_spring_shield → holy_beacon_shield（獨立護盾槽）→ HP（戰場號令鎖血最低 1 HP）
	# 排除 overkill 與鎖血 1 HP 邊界多計：effective_dmg = 實際護盾吸收 + (prev_hp - current_hp)
	var prev_hp: float = current_hp
	var absorbed: float = 0.0
	var hp_loss: float = actual
	if magic_spring_shield > 0.0 and hp_loss > 0.0:
		var m_abs: float = minf(magic_spring_shield, hp_loss)
		magic_spring_shield -= m_abs
		absorbed += m_abs
		hp_loss -= m_abs
	if holy_beacon_shield > 0.0 and hp_loss > 0.0:
		var hb_abs: float = minf(holy_beacon_shield, hp_loss)
		holy_beacon_shield -= hb_abs
		absorbed += hb_abs
		hp_loss -= hb_abs
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_holy_beacon_absorb(hb_abs)
	var lock_one_hp: bool = is_instance_valid(status_manager) and status_manager.has_death_prevention()
	if lock_one_hp:
		current_hp = maxf(1.0, current_hp - hp_loss)
	else:
		current_hp = maxf(0.0, current_hp - hp_loss)
	var effective_dmg: float = absorbed + maxf(0.0, prev_hp - current_hp)

	var from_hero_g: bool = (packet.attacker != null and is_instance_valid(ArenaManager.hero) and packet.attacker == ArenaManager.hero) or (packet.source_faction == "player")
	var att_uid: String = ""
	var att_side: String = ""
	if from_hero_g:
		att_side = "ally"
	elif packet.attacker != null and is_instance_valid(packet.attacker):
		var aud: Variant = packet.attacker.get("data")
		if aud != null and aud.get("unit_id") != null:
			att_uid = str(aud.get("unit_id"))
			att_side = str(aud.get("faction"))
		elif packet.attacker.is_in_group("weapon_minions"):
			from_hero_g = true
			att_side = "ally"

	if effective_dmg > 0.0:
		if from_hero_g:
			last_killer_id = "hero"
			last_killer_side = "ally"
		elif not att_uid.is_empty():
			last_killer_id = att_uid
			last_killer_side = att_side
		else:
			last_killer_id = "dot" if packet.hit_style == "dot" else "env"
			last_killer_side = ""
		if ArenaManager.is_stage_telemetry_active():
			var h_src: String = BossModeTelemetry.classify_hero_damage_source(packet, ArenaManager.hero) if from_hero_g else ""
			ArenaManager.stage_telemetry.record_unit_damage(data.faction, data.unit_id, effective_dmg, from_hero_g, h_src, att_side, att_uid)
			if is_instance_valid(status_manager) and status_manager.has_method("get_corrupt_armor_break_bonus"):
				var cab_bonus: float = float(status_manager.call("get_corrupt_armor_break_bonus"))
				if cab_bonus > 0.0:
					ArenaManager.stage_telemetry.record_mage_armor_break_bonus_damage(effective_dmg * (cab_bonus / (1.0 + cab_bonus)))
		# MAGE-04 / v3.4 索命咒與聖焰光束打斷判定（含修復 3 個舊 bug：大小寫比對、騎兵/刺兵暈眩誤斷、護盾全吸算有效命中）
		if (_active_action_name == "death_curse" or _active_action_name == "holy_flame_beam_v34") and not is_dead and packet.is_direct_hit:
			var is_beam_ch: bool = (_active_action_name == "holy_flame_beam_v34")
			var att_is_boss: bool = false
			if packet.attacker != null and is_instance_valid(packet.attacker):
				var ab_d: Variant = packet.attacker.get("data")
				if ab_d is UnitData and (ab_d as UnitData).is_boss:
					att_is_boss = true
			if att_is_boss and packet.knockback_dist >= 2.0:
				if is_beam_ch:
					_end_holy_flame_beam_v34(true, att_uid if not att_uid.is_empty() else "boss")
				else:
					_interrupt_death_curse(att_uid if not att_uid.is_empty() else "boss")
			elif att_uid in ["ally_assassin", "enemy_human_assassin", "enemy_wolf"]:
				# v3.4：護盾全額吸收（扣血 0、扣盾 > 0 => effective_dmg > 0）仍視為有效命中立即打斷
				if is_beam_ch:
					_end_holy_flame_beam_v34(true, att_uid)
				else:
					_interrupt_death_curse(att_uid)
			elif from_hero_g:
				var h_src_dc: String = BossModeTelemetry.classify_hero_damage_source(packet, ArenaManager.hero).to_lower()
				if h_src_dc in ["right_click", "q", "e", "r", "heavy", "skill"]:
					if is_beam_ch:
						_end_holy_flame_beam_v34(true, "hero")
					else:
						_interrupt_death_curse("hero")
				else:
					if is_beam_ch:
						_holy_beam_hero_basic_dmg += effective_dmg
						var b_pct: float = data.get_skill_float("holy_flame_beam", "hero_basic_interrupt_pct", 0.15)
						if _holy_beam_hero_basic_dmg >= effective_max_hp * b_pct:
							_end_holy_flame_beam_v34(true, "hero")
					else:
						_death_curse_hero_basic_dmg += effective_dmg
						var threshold_pct: float = data.get_skill_float("death_curse", "hero_basic_interrupt_pct", 0.15)
						if _death_curse_hero_basic_dmg >= effective_max_hp * threshold_pct:
							_interrupt_death_curse("hero")
	_hurt_flash_timer = maxf(_hurt_flash_timer, CombatJuice.HIT_FLASH_SEC)
	if is_dummy_passive:
		_dummy_idle_regen_timer = 3.5
	if actual > 0.0:
		GameEvents.damage_number_requested.emit(actual, global_position + Vector3(0.0, data.collision_height + 0.3, 0.0), packet.hit_style)
		if data.is_boss and packet.is_direct_hit:
			var spark_slot: String = CombatJuice.VFX_SLOT_HIT_HEAVY if (packet.hit_style == "crit" or actual >= 30.0) else CombatJuice.VFX_SLOT_HIT_LIGHT
			var hit_dir: Vector3 = packet.compute_knockback_dir(global_position)
			CombatJuice.spawn_vfx_slot(spark_slot, global_position - hit_dir * (collision_radius * 0.6) + Vector3(0.0, data.collision_height * 0.45, 0.0), hit_dir)

	if is_instance_valid(status_manager):
		for st in packet.statuses_to_apply:
			var sid: String = str(st.get("id", ""))
			if not sid.is_empty():
				if status_manager.apply_status(sid, float(st.get("duration", -1.0)), float(st.get("tick_amount", -1.0)), float(st.get("intensity", 1.0)), false):
					status_manager.set_status_applier(sid, from_hero_g, att_side, att_uid)

	# SHIELD-01 / CAVALRY-01 v2 舉盾擊退規則：掛 cannot_guard_break_front 時正面(<=105°)免疫破盾與擊退，側背(>105°)照常擊退
	var v2_skip_kb: bool = false
	var v2_strong_kb_break: bool = false
	if was_v2_guarding and packet.knockback_dist > 0.0:
		var strong_th: float = data.get_skill_float("raise_shield_v2", "strong_kb_threshold", 2.0)
		if packet.cannot_guard_break_front and v2_is_front:
			v2_skip_kb = true
		elif packet.knockback_dist >= strong_th:
			v2_strong_kb_break = true
		elif v2_is_front:
			v2_skip_kb = true
	if was_cs_guarding and packet.cannot_guard_break_front and cs_is_front and packet.knockback_dist > 0.0:
		v2_skip_kb = true

	# 擊退：首領「腐化守將」與木頭人站樁模式免疫位移
	if packet.knockback_dist > 0.0 and not v2_skip_kb and not data.is_boss and not is_dummy_passive:
		var dir: Vector3 = packet.compute_knockback_dir(global_position)
		if dir.length_squared() > 0.0001:
			_knockback_dir = dir
			_knockback_duration = KNOCKBACK_DURATION
			_knockback_timer = KNOCKBACK_DURATION
			_knockback_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	if current_hp <= 0.0:
		if is_dummy_immortal:
			current_hp = effective_max_hp
			GameEvents.counter_triggered.emit("木樁重置", global_position + Vector3(0.0, data.collision_height + 0.55, 0.0))
			return actual
		_die()
		return actual

	# SHIELD-02 腐化盾兵舉盾破盾與疊層（判定順序：先累計原始直傷檢查 >=144 或強擊退 >=2.0m → 達標直接破盾不疊層不刷新；未達標才 +1 層並刷新 6s）
	if _cs_guard_active:
		var cs_strong_th: float = data.get_skill_float("raise_shield", "strong_kb_threshold", 2.0)
		var cs_hit_strong_kb: bool = (packet.knockback_dist >= cs_strong_th) and not (packet.cannot_guard_break_front and cs_is_front)
		if packet.is_direct_hit and packet.base_damage > 0.0:
			_cs_guard_raw_cumul += packet.base_damage
			var cs_break_th: float = effective_max_hp * data.get_skill_float("raise_shield", "break_cumul_raw_pct", 0.10)
			if _cs_guard_raw_cumul >= cs_break_th or cs_hit_strong_kb:
				_break_corrupt_shield_guard()
			else:
				var max_st: int = int(data.get_skill_float("raise_shield", "max_stacks", 5.0))
				var st_dur: float = data.get_skill_float("raise_shield", "stack_duration", 6.0)
				_cs_aura_stacks = mini(max_st, _cs_aura_stacks + 1)
				_cs_aura_stack_timer = st_dur
		elif cs_hit_strong_kb:
			_break_corrupt_shield_guard()

	# SHIELD-01 破盾判定（死亡時已由 _die() 取消且不爆波）
	if _shield_v2_guard_active:
		if v2_strong_kb_break:
			_break_shield_v2_guard()
		elif (not v2_is_front) and (not v2_bypass_guard) and actual > 0.0:
			var bw: float = data.get_skill_float("raise_shield_v2", "back_break_hero_weight", 1.25) if from_hero_g else data.get_skill_float("raise_shield_v2", "back_break_minion_weight", 1.0)
			_shield_v2_back_dmg += actual * bw
			var break_th: float = effective_max_hp * data.get_skill_float("raise_shield_v2", "back_break_hp_pct", 0.12)
			if _shield_v2_back_dmg >= break_th:
				_break_shield_v2_guard()
		elif v2_is_front and (not v2_bypass_guard) and actual > 0.0:
			var rs_dict: Dictionary = data.skills.get("raise_shield_v2", {}) as Dictionary
			if bool(rs_dict.get("front_hard_break_enabled", false)):
				_shield_v2_front_dmg += actual
				if _shield_v2_front_dmg >= effective_max_hp * data.get_skill_float("raise_shield_v2", "front_hard_break_hp_pct", 0.35):
					_break_shield_v2_guard()

	var basic_minion: bool = _is_basic_minion()
	var triggered_stun: bool = false
	# SHIELD-01：舉盾期間正面直擊 0% 累積暈眩值；背面照常累積
	var v2_skip_stun: bool = (was_v2_guarding and v2_is_front and packet.is_direct_hit) or (was_cs_guarding and packet.is_direct_hit)
	# v3.4：追蹤此擊是否來自騎兵／腐化刺兵，避免其附帶暈眩誤斷 death_curse / holy_flame_beam_v34
	_last_hit_from_cav_or_spitter = false
	if packet.attacker != null and is_instance_valid(packet.attacker):
		var csa_d: Variant = packet.attacker.get("data")
		if csa_d is UnitData and (csa_d as UnitData).unit_id in ["ally_cavalry", "enemy_human_cavalry", "enemy_lancer"]:
			_last_hit_from_cav_or_spitter = true
	if not basic_minion and not v2_skip_stun and is_instance_valid(stun_component):
		triggered_stun = stun_component.add_stun_from_damage(actual, packet.get_effective_stun_multiplier(), packet.is_direct_hit, false, packet.allow_stun_accumulation)

	# CAVALRY-01 v2 / SPITTER-01 v2：獨立 0.4s 蓄力打斷分級（可斷普通蓄力／術士 corrupt_burst／聖焰引導，不可斷盾兵 M2/M3 霸體與 Boss）
	if packet.charge_interrupt_dur > 0.0 and can_be_charge_interrupted():
		var was_casting: bool = not _active_action_name.is_empty()
		if was_casting:
			_cancel_current_action()
			if ArenaManager.is_stage_telemetry_active() and packet.attacker != null and is_instance_valid(packet.attacker):
				var att_d: Variant = packet.attacker.get("data")
				if att_d is UnitData:
					var int_att_uid: String = (att_d as UnitData).unit_id
					if int_att_uid == "ally_cavalry":
						ArenaManager.stage_telemetry.record_cavalry_interrupt()
					elif int_att_uid == "enemy_lancer":
						ArenaManager.stage_telemetry.record_spitter_interrupt()
		_hurt_timer = maxf(_hurt_timer, packet.charge_interrupt_dur)
	# 一般直擊硬直 0.2s（首領、基礎小兵、腐化狼飛撲與 SHIELD-01 M2/M3 蓄力霸體期皆不觸發一般硬直）
	elif not (packet.charge_interrupt_dur > 0.0 and not can_be_charge_interrupted()) and _active_action_name != "death_curse" and _active_action_name != "holy_flame_beam_v34" and not basic_minion and not triggered_stun and not data.is_boss and not _has_action_super_armor() and packet.is_direct_hit and packet.causes_hitstun and guard_mult >= 0.99:
		_cancel_current_action()
		_hurt_timer = HURT_STUN_DURATION

	return actual


## 盾兵／腐化盾兵反圍毆被動計算：每有 1 名敵方近戰貼身，受到基礎小兵傷害額外減免 10%（上限 40%，DoT 不適用）
func _compute_shield_anti_swarm_multiplier(packet: DamagePacket) -> float:
	if data == null or (data.unit_id != "ally_shield" and data.unit_id != "enemy_shield"):
		return 1.0
	if packet == null or packet.ignore_damage_reduction or packet.hit_style == "dot":
		return 1.0
	if not _is_packet_from_basic_minion(packet):
		return 1.0
	var melee_count: int = _count_nearby_hostile_melee()
	if melee_count <= 0:
		return 1.0
	var dr: float = minf(shield_anti_swarm_dr_cap, float(melee_count) * shield_anti_swarm_dr_per_melee)
	return clampf(1.0 - dr, 0.0, 1.0)


func _is_packet_from_basic_minion(packet: DamagePacket) -> bool:
	if packet == null:
		return false
	if packet.attacker != null and is_instance_valid(packet.attacker):
		if packet.attacker is AIUnit:
			return (packet.attacker as AIUnit)._is_basic_minion()
		return false
	return packet.attacker_tier == ArenaManager.COLLISION_TIER_MINION


func _count_nearby_hostile_melee() -> int:
	if data == null or get_tree() == null:
		return 0
	var hostile_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var count: int = 0
	for node in get_tree().get_nodes_in_group(hostile_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		if node == ArenaManager.hero:
			if int(node.get("current_state")) == 8:
				continue
			if node.has_method("is_smoke_hidden_from_mobs") and node.call("is_smoke_hidden_from_mobs") == true:
				continue
			if _compute_net_distance(node) <= 2.6:
				count += 1
			continue
		if node is AIUnit:
			var other: AIUnit = node as AIUnit
			if other.is_dead or other.data == null or other.data.is_ranged:
				continue
			var close_range: float = maxf(2.4, other.data.attack_range + 0.55)
			if _compute_net_distance(other) <= close_range:
				count += 1
	return count


## 死亡瞬間立即關閉 Hurtbox、Hitbox 與實體層碰撞，播 0.5s 表現後 queue_free()（企劃書 6.2 節）
func _die() -> void:
	if is_dead:
		return
	if has_meta("_spitter_pinned_until"):
		var pin_until: int = int(get_meta("_spitter_pinned_until"))
		remove_meta("_spitter_pinned_until")
		if Time.get_ticks_msec() <= pin_until and ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_spitter_pin_kill()
	is_dead = true
	# 首領最後一擊死亡瞬間觸發斬殺衝擊幀（黑白高對比閃＋放射集中線＋0.2x 慢動作 0.5s）
	if data != null and data.is_boss:
		CombatJuice.trigger_boss_impact_frame(global_position)
	current_state = AIState.DISABLED
	_clear_charge_indicator()
	_clear_holy_flame_beam()
	_clear_shield_v2_m3_telegraph()
	_clear_shield_m2_cleave_telegraph()
	_clear_mage_burst_telegraph()
	if _active_action_name == "death_curse" or _death_curse_target != null:
		_end_death_curse(true, "death")
	if _active_action_name == "holy_flame_beam_v34" or _holy_beam_target != null:
		_end_holy_flame_beam_v34(true, "death")
	_clear_root_vfx()
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.notify_mage_curse_tank_died(self)
	_cancel_shield_v2_guard_on_death()
	if _corrupt_dot_vfx_sprite != null and is_instance_valid(_corrupt_dot_vfx_sprite):
		_corrupt_dot_vfx_sprite.visible = false
	if _corrupt_armor_break_vfx_sprite != null and is_instance_valid(_corrupt_armor_break_vfx_sprite):
		_corrupt_armor_break_vfx_sprite.visible = false
	if is_instance_valid(status_manager):
		status_manager.clear_all()
	_cancel_corrupt_shield_on_death()
	if _corrupt_aura_root != null and is_instance_valid(_corrupt_aura_root):
		_corrupt_aura_root.visible = false
	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.visible = false
	_cancel_current_action()
	collision_layer = 0
	collision_mask = 0
	if is_instance_valid(hurtbox):
		hurtbox.set_deferred("monitoring", false)
		hurtbox.set_deferred("monitorable", false)
	if is_instance_valid(nav_agent):
		nav_agent.avoidance_enabled = false
	if is_instance_valid(overhead_root):
		overhead_root.visible = false

	ArenaManager.notify_unit_died(self, data.faction, data.unit_id)

	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null and _anim_sprite.sprite_frames.has_animation(&"die"):
		_anim_sprite.play(&"die")
		var sf_d: SpriteFrames = _anim_sprite.sprite_frames
		var die_frames: int = maxi(1, sf_d.get_frame_count(&"die"))
		var die_fps: float = maxf(1.0, sf_d.get_animation_speed(&"die"))
		var die_dur: float = float(die_frames) / die_fps
		var tw_die := create_tween()
		tw_die.tween_interval(die_dur)
		tw_die.tween_property(_anim_sprite, "modulate:a", 0.0, 0.25)
		tw_die.tween_callback(queue_free)
	else:
		var tw := create_tween()
		tw.tween_property(visual_root, "scale", Vector3(1.15, 0.12, 1.15), DEATH_CLEANUP_DURATION)
		tw.tween_callback(queue_free)


## H1 嘲諷白名單接口（供權杖+盾 Q 聖盾近衛跳砸呼叫；對首領僅強制轉移目標不打斷首領紅圈）
func apply_taunt(taunter: Variant, duration: float) -> void:
	if is_dead or taunter == null or not is_instance_valid(taunter) or not (taunter is Node3D):
		return
	# SHIELD-01 授權例外：腐化狼於撲擊前搖與空中期間免疫嘲諷，落地後才吃嘲諷
	if data != null and data.unit_id == "enemy_wolf" and _is_wolf_pounce_super_armor():
		return
	forced_taunt_target = taunter
	taunt_timer = maxf(taunt_timer, duration)
	current_target = taunter


func clear_taunt_if_matches(taunter: Variant) -> void:
	if forced_taunt_target == taunter:
		forced_taunt_target = null
		taunt_timer = 0.0
		if current_target == taunter:
			current_target = null


func _acquire_target() -> Node3D:
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and forced_taunt_target is Node3D:
		var tt: Node3D = forced_taunt_target as Node3D
		if not tt.is_queued_for_deletion():
			return tt

	# WL6-2：首領模式仇恨偏向玩家（僅在周圍 boss_swarm_radius 內我方小兵 >= boss_swarm_threshold 才改打最近小兵並維持 3 秒）
	if data.is_boss and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.boss_hero_focus:
		var focus_tgt: Node3D = _acquire_boss_mode_focus_target()
		if focus_tgt != null:
			return focus_tgt

	# Phase 3 RTS 指定集火目標（包含場上可破壞石頭 DestructibleStone 或敵方首領/單位）
	if data.faction == "ally" and not is_in_group("weapon_minions") and rts_focus_timer > 0.0 and is_instance_valid(rts_focus_target):
		if not rts_focus_target.is_queued_for_deletion() and (not rts_focus_target.has_method("is_alive") or rts_focus_target.call("is_alive") == true):
			return rts_focus_target

	# MAGE-01：腐化術士射程內有坦優先打坦，否則打最近
	if _is_mage_v2():
		return _acquire_mage_v2_target()

	# WL6-3：首領模式下我方小兵優先打「非巨石且非倒數引爆」的小石頭
	if data.faction == "ally" and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.ally_target_stones:
		var stone_tgt: Node3D = _acquire_boss_mode_stone_target()
		if stone_tgt != null:
			return stone_tgt

	var enemy_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var best: Node3D = null
	var best_rank: int = 999
	var best_score: float = INF
	var is_assassin: bool = data.unit_id == "ally_assassin"
	var is_wolf: bool = data.unit_id == "enemy_wolf"
	var is_holy_mage: bool = data.unit_id == "ally_holy_mage"
	var is_enemy_mage: bool = data.unit_id == "enemy_mage"
	var max_detect_dist: float = BASE_DETECT_RANGE * maxf(1.0, data.detect_range_mult)
	var fallback_best: Node3D = null
	var fallback_score: float = INF
	for node in get_tree().get_nodes_in_group(enemy_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_untargetable") and bool(node.call("is_untargetable")):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		# WL6-3：首領模式開啟 ally_target_stones 時，巨石與咆哮引爆倒數中的石頭留給玩家，小兵不主動處理
		if data.faction == "ally" and ArenaManager.test_mode == ArenaManager.TestMode.BOSS and ArenaManager.ally_target_stones:
			if node.get("is_destructible_stone") == true:
				if node.get("is_giant") == true or node.get("is_detonating") == true:
					continue
		# 英雄死亡時不列為有效目標
		if node == ArenaManager.hero and int(node.get("current_state")) == 8:
			continue
		# 細劍煙霧隱匿：玩家身處煙霧圈且未現形時，非首領敵方小怪無法索敵（首領除外）
		if data.faction == "enemy" and not data.is_boss and node == ArenaManager.hero:
			if node.has_method("is_smoke_hidden_from_mobs") and bool(node.call("is_smoke_hidden_from_mobs")):
				continue
		var t3 := node as Node3D
		var dist: float = global_position.distance_to(t3.global_position)
		# 低仇恨潛行待命中的刺客：敵人距離 > 3.5m 時忽略不主動索敵
		if t3.has_method("is_low_aggro_stealth") and bool(t3.call("is_low_aggro_stealth")) and dist > ASSASSIN_STEALTH_BREAK_DIST:
			continue
		if dist < fallback_score:
			fallback_score = dist
			fallback_best = t3
		if dist > max_detect_dist:
			continue
		if is_assassin:
			# 刺客對稱分級（依敵對陣營＋角色類型，嚴禁寫死 unit_id）：法師角色最高 > 其他遠程 > 最近敵對目標
			var rank: int = 2
			if _is_target_mage_role(t3):
				rank = 0
			elif _is_target_ranged_role(t3):
				rank = 1
			if rank < best_rank or (rank == best_rank and dist < best_score):
				best_rank = rank
				best_score = dist
				best = t3
		elif is_wolf:
			# 腐化狼優先鎖定遠程角色：法師最高 > 其他遠程 > 最近敵對目標
			var rank: int = 2
			if _is_target_mage_role(t3):
				rank = 0
			elif _is_target_ranged_role(t3):
				rank = 1
			if rank < best_rank or (rank == best_rank and dist < best_score):
				best_rank = rank
				best_score = dist
				best = t3
		elif is_holy_mage:
			# 聖焰法師對稱分級（依敵對陣營＋角色類型）：盾兵角色最高 > 非首領高血近戰／首領／英雄（敵方視角） > 最近敵對目標
			var rank: int = 2
			if _is_target_shield_tank_role(t3):
				rank = 0
			elif _is_target_high_hp_front_role(t3) or (data.faction == "enemy" and t3 == ArenaManager.hero):
				rank = 1
			if rank < best_rank or (rank == best_rank and dist < best_score):
				best_rank = rank
				best_score = dist
				best = t3
		elif is_enemy_mage:
			# 腐化術士對稱分級：盾兵角色最高 > 其他前排／英雄 > 後排
			var rank: int = 2
			if _is_target_shield_tank_role(t3):
				rank = 0
			elif _is_target_high_hp_front_role(t3) or t3 == ArenaManager.hero:
				rank = 1
			if rank < best_rank or (rank == best_rank and dist < best_score):
				best_rank = rank
				best_score = dist
				best = t3
		else:
			var score: float = dist
			# 騎兵優先切後排（腐化術士、腐化植物）
			if data.prefer_backline:
				var ud: Variant = t3.get("data")
				if ud is UnitData and (ud as UnitData).formation_row == "back":
					score *= 0.45
			if score < best_score:
				best_score = score
				best = t3
	return best if best != null else fallback_best


func _is_target_mage_role(t3: Node3D) -> bool:
	var ud: Variant = t3.get("data")
	if not (ud is UnitData):
		return false
	return (ud as UnitData).is_caster


func _is_target_ranged_role(t3: Node3D) -> bool:
	var ud: Variant = t3.get("data")
	if not (ud is UnitData):
		return false
	return (ud as UnitData).is_ranged


func _is_target_shield_tank_role(t3: Node3D) -> bool:
	var ud: Variant = t3.get("data")
	if not (ud is UnitData):
		return false
	var udata: UnitData = ud as UnitData
	return udata.skills.has("raise_shield") or udata.skills.has("raise_shield_v2") or udata.skills.has("shield_wall") or udata.placeholder_style in ["shield", "corrupted_shield"]


func _is_target_high_hp_front_role(t3: Node3D) -> bool:
	var ud: Variant = t3.get("data")
	if not (ud is UnitData):
		return false
	var udata: UnitData = ud as UnitData
	if data != null and data.faction == "enemy":
		return (not udata.is_boss) and (udata.formation_row == "front" or udata.max_hp >= 220.0)
	return udata.is_boss or udata.formation_row == "front"


func _apply_enemy_human_visual_distinction() -> void:
	# 敵方人類軍視覺區分：暗紅／紫紅染色描邊＋腳底暗紫紅光環（頭頂血條已依 data.faction == "enemy" 顯示紅血條）
	special_tint = Color(1.24, 0.54, 0.72, 1.0)
	var ring := MeshInstance3D.new()
	ring.name = "EnemyHumanOutlineRing"
	var tor := TorusMesh.new()
	var r: float = maxf(0.42, collision_radius + 0.14)
	tor.inner_radius = r - 0.06
	tor.outer_radius = r + 0.06
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 12
	mat.albedo_color = Color(0.72, 0.10, 0.34, 0.90)
	tor.material = mat
	ring.mesh = tor
	ring.position = Vector3(0.0, 0.045, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func _is_valid_target(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not (target is Node3D):
		return false
	var t: Node3D = target as Node3D
	if t.is_queued_for_deletion():
		return false
	# H1 嘲諷白名單：被聖盾近衛嘲諷期間允許鎖定該無敵隨從
	if taunt_timer > 0.0 and t == forced_taunt_target:
		return true
	if t.has_method("is_untargetable") and bool(t.call("is_untargetable")):
		return false
	if t.has_method("is_alive") and not bool(t.call("is_alive")):
		return false
	if is_instance_valid(ArenaManager.hero) and t == ArenaManager.hero and int(t.get("current_state")) == 8:
		return false
	# 細劍煙霧隱匿：非首領小怪於玩家隱入煙霧時立刻失去索敵（首領不受影響）
	if data != null and data.faction == "enemy" and not data.is_boss and is_instance_valid(ArenaManager.hero) and t == ArenaManager.hero:
		if t.has_method("is_smoke_hidden_from_mobs") and bool(t.call("is_smoke_hidden_from_mobs")):
			return false
	return true


## 雙陣營通用分離推力（解決大量小兵／特種兵擠兌與互卡；高階單位無視低階單位分離以利穿陣）
func _compute_swarm_separation_vector() -> Vector3:
	if data == null or data.is_boss:
		return Vector3.ZERO
	var sep_rad: float = (1.15 if _is_basic_minion() else swarm_separation_radius)
	var sep_str: float = (2.10 if _is_basic_minion() else swarm_separation_strength)
	if sep_rad <= 0.05 or sep_str <= 0.01:
		return Vector3.ZERO
	var my_group: String = "ally_units" if data.faction == "ally" else "enemy_units"
	var sep := Vector3.ZERO
	var count: int = 0
	var rad_sq: float = sep_rad * sep_rad
	for node in get_tree().get_nodes_in_group(my_group):
		if node == self or node == ArenaManager.hero or not is_instance_valid(node) or not (node is Node3D):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var other_tier: int = ArenaManager.get_unit_collision_tier(node)
		if collision_tier > other_tier:
			continue
		var other: Node3D = node as Node3D
		var diff := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
		var d_sq: float = diff.length_squared()
		if d_sq < rad_sq and d_sq > 0.0001:
			var d: float = sqrt(d_sq)
			var weight: float = (sep_rad - d) / sep_rad
			sep += (diff / d) * weight
			count += 1
		elif d_sq <= 0.0001:
			sep += Vector3(_ambush_flank_sign, 0.0, 0.35).normalized()
			count += 1
	if count == 0:
		return Vector3.ZERO
	var mag: float = minf(sep.length(), 1.35)
	return sep.normalized() * (mag * sep_str)


func _count_closer_melee_peers(target: Node3D, my_net_dist: float) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var my_group: String = "ally_units" if data.faction == "ally" else "enemy_units"
	var close_cap: float = data.attack_range + 0.70
	var count: int = 0
	for node in get_tree().get_nodes_in_group(my_group):
		if node == self or not is_instance_valid(node) or not (node is AIUnit):
			continue
		var other: AIUnit = node as AIUnit
		if other.is_dead or other.data == null or other.data.is_boss or other.data.is_ranged:
			continue
		if other.current_target != target:
			continue
		var other_dist: float = other._compute_net_distance(target)
		if other_dist <= close_cap and (other_dist < my_net_dist - 0.05 or (absf(other_dist - my_net_dist) <= 0.05 and other.get_instance_id() < get_instance_id())):
			count += 1
	return count


func _acquire_boss_mode_focus_target() -> Node3D:
	# 1. 若處於小兵圍攻切換鎖定期（3.0s）且目標仍存活，持續打該小兵
	if _boss_swarm_lock_timer > 0.0 and _boss_swarm_target != null and is_instance_valid(_boss_swarm_target) and not _boss_swarm_target.is_queued_for_deletion():
		if not _boss_swarm_target.has_method("is_alive") or bool(_boss_swarm_target.call("is_alive")):
			return _boss_swarm_target
		_boss_swarm_target = null
		_boss_swarm_lock_timer = 0.0

	# 2. 統計 boss_swarm_radius (4.0m) 內的我方小兵數量
	var swarm_r: float = ArenaManager.boss_swarm_radius
	var swarm_cnt: int = 0
	var closest_minion: Node3D = null
	var closest_dist: float = INF
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node == ArenaManager.hero or node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var t3: Node3D = node as Node3D
		var d: float = global_position.distance_to(t3.global_position)
		if d <= swarm_r + collision_radius:
			swarm_cnt += 1
			if d < closest_dist:
				closest_dist = d
				closest_minion = t3

	if swarm_cnt >= ArenaManager.boss_swarm_threshold and closest_minion != null:
		_boss_swarm_target = closest_minion
		_boss_swarm_lock_timer = ArenaManager.boss_swarm_switch_min_duration
		return closest_minion

	# 3. 預設鎖定主角（若主角存活）
	var h: Node3D = ArenaManager.hero
	if h != null and is_instance_valid(h) and not h.is_queued_for_deletion() and int(h.get("current_state")) != 8:
		return h
	return null


func _acquire_boss_mode_stone_target() -> Node3D:
	var max_r: float = 0.0
	if data.unit_id == "ally_archer":
		max_r = ArenaManager.ally_archer_stone_range
	elif data.unit_id == "ally_spearman":
		# 槍兵若正與首領近身交戰，不轉火石頭
		var boss_n: Variant = ArenaManager.active_boss
		if boss_n != null and is_instance_valid(boss_n) and boss_n is Node3D:
			if _compute_net_distance(boss_n as Node3D) <= data.attack_range + 0.8:
				return null
		max_r = ArenaManager.ally_spearman_stone_range
	else:
		return null

	var best_stone: Node3D = null
	var best_d: float = max_r
	for node in get_tree().get_nodes_in_group("destructible_stones"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_untargetable") and bool(node.call("is_untargetable")):
			continue
		if node.get("is_giant") == true or node.get("is_detonating") == true:
			continue
		var s3: Node3D = node as Node3D
		var d: float = global_position.distance_to(s3.global_position)
		if d <= best_d:
			best_d = d
			best_stone = s3
	return best_stone


func _compute_boss_spread_slot(boss_node: Node3D) -> Vector3:
	var peers: Array[int] = []
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is AIUnit) or not is_instance_valid(node):
			continue
		var au: AIUnit = node as AIUnit
		if au.is_dead or au.data == null or au.data.is_ranged or au.data.is_boss:
			continue
		peers.append(au.get_instance_id())
	peers.sort()
	var idx: int = peers.find(get_instance_id())
	var total: int = maxi(1, peers.size())
	if idx < 0:
		idx = 0
	var b_rad_v: Variant = boss_node.get("collision_radius")
	var b_rad: float = float(b_rad_v) if b_rad_v != null else 1.45
	var ring_r: float = b_rad + collision_radius + maxf(0.45, data.attack_range * 0.72)
	var angle: float = (float(idx) / float(total)) * TAU
	var slot := boss_node.global_position + Vector3(cos(angle) * ring_r, 0.0, sin(angle) * ring_r)
	return ArenaManager.clamp_to_arena_oval(slot, collision_radius + 0.4)


func _navigate_toward(dest: Vector3, speed_factor: float) -> void:
	var spd: float = _get_effective_move_speed() * speed_factor
	var sep_vec: Vector3 = _compute_swarm_separation_vector()
	var desired_vel: Vector3 = Vector3.ZERO
	if is_instance_valid(nav_agent):
		nav_agent.max_speed = spd
		nav_agent.target_position = dest
		var next_pt: Vector3 = nav_agent.get_next_path_position()
		var to_next := Vector3(next_pt.x - global_position.x, 0.0, next_pt.z - global_position.z)
		if to_next.length_squared() < 0.02:
			to_next = Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
		if to_next.length_squared() > 0.01:
			desired_vel = to_next.normalized() * spd
		var blended_desired: Vector3 = desired_vel + sep_vec
		if blended_desired.length() > spd * 1.15:
			blended_desired = blended_desired.normalized() * (spd * 1.15)
		nav_agent.set_velocity(blended_desired)
		var move_v: Vector3 = (_rvo_velocity + sep_vec * 0.55) if _has_rvo_velocity else blended_desired
		# 防 RVO 死鎖發呆：若想往前移動卻被同陣營擠成接近 0 速，注入側向繞行分量脫離卡位
		if desired_vel.length() > spd * 0.5 and move_v.length() < spd * 0.25:
			var d_norm: Vector3 = desired_vel.normalized()
			var lateral := Vector3(-d_norm.z, 0.0, d_norm.x) * _ambush_flank_sign
			move_v = (lateral * 0.60 + d_norm * 0.40) * (spd * 0.85) + sep_vec * 0.65
		if move_v.length() > spd * 1.15:
			move_v = move_v.normalized() * (spd * 1.15)
		if move_v.length_squared() > 0.04:
			_facing_dir = Vector3(move_v.x, 0.0, move_v.z).normalized()
		_move_with_velocity(move_v + _compute_knockback_velocity())
	else:
		var to_d := Vector3(dest.x - global_position.x, 0.0, dest.z - global_position.z)
		if to_d.length_squared() > 0.01:
			desired_vel = to_d.normalized() * spd
			_facing_dir = to_d.normalized()
		var move_v: Vector3 = desired_vel + sep_vec
		if move_v.length() > spd * 1.15:
			move_v = move_v.normalized() * (spd * 1.15)
		_move_with_velocity(move_v + _compute_knockback_velocity())


func _on_rvo_velocity_computed(safe_velocity: Vector3) -> void:
	_rvo_velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	_has_rvo_velocity = true


func _move_with_velocity(vel: Vector3, is_charging: bool = false) -> Dictionary:
	velocity = Vector3(vel.x, 0.0, vel.z)
	move_and_slide()
	global_position.y = 0.0
	var push_res: Dictionary = ArenaManager.resolve_tier_push(self, vel, is_charging)
	global_position = ArenaManager.clamp_to_walkable_oval(global_position, ArenaManager.UNIT_WALL_INSET)
	return push_res


func _is_hitting_horizontal_wall(move_dir: Vector3) -> bool:
	for i in range(get_slide_collision_count()):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col == null:
			continue
		var n: Vector3 = col.get_normal()
		if absf(n.y) < 0.5:
			var flat_n := Vector3(n.x, 0.0, n.z)
			if flat_n.length_squared() > 0.01 and flat_n.normalized().dot(move_dir) < -0.35:
				return true
	return false


func _compute_knockback_velocity() -> Vector3:
	if _knockback_timer <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(_knockback_timer / maxf(0.05, _knockback_duration), 0.0, 1.0)
	return _knockback_dir * (_knockback_speed * ratio)


func _compute_net_distance(target: Variant) -> float:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return 999.0
	var t3: Node3D = target as Node3D
	var tr_val: Variant = t3.get("collision_radius")
	var tr: float = float(tr_val) if tr_val != null else 0.45
	var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
	return maxf(0.0, dist - collision_radius - tr)


func _dir_to(target: Variant) -> Vector3:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return _facing_dir
	var t3: Node3D = target as Node3D
	var d := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
	return d.normalized() if d.length_squared() > 0.0001 else _facing_dir


func _face_target(target: Variant) -> void:
	if target == null or not is_instance_valid(target):
		return
	_facing_dir = _dir_to(target)


func _get_effective_move_speed() -> float:
	var mult: float = status_manager.get_move_speed_multiplier() if is_instance_valid(status_manager) else 1.0
	if _breakthrough_speed_timer > 0.0:
		mult *= 1.40
	if _shield_v2_guard_active:
		mult *= data.get_skill_float("raise_shield_v2", "move_speed_mult", 0.5)
	elif _cs_guard_active:
		mult *= data.get_skill_float("raise_shield", "move_speed_mult", 0.5)
	elif _shield_guard_timer > 0.0:
		mult *= 0.65
	if data != null and data.faction == "enemy" and not data.is_boss:
		mult *= mob_chase_speed_mult
	return data.move_speed * effective_spd_mult * mult


func _get_effective_damage() -> float:
	var mult: float = status_manager.get_damage_dealt_multiplier() if is_instance_valid(status_manager) else 1.0
	return data.base_damage * special_atk_scale * effective_atk_mult * mult


## 建立視覺外觀（Tiny Swords / Grok 3D AnimatedSprite3D + 差異化 Placeholder 自動降級）
func _build_visual_representation() -> void:
	if TinySwordsSpriteFactory.has_sprite_frames(data.visual_mode):
		_anim_sprite = AnimatedSprite3D.new()
		_anim_sprite.sprite_frames = TinySwordsSpriteFactory.get_sprite_frames(data.visual_mode)
		_anim_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		var metrics: Dictionary = TinySwordsSpriteFactory.get_unit_sprite_metrics(data.unit_id, data.visual_mode)
		_anim_sprite.pixel_size = float(metrics.get("pixel_size", 0.0115))
		_anim_sprite.position = Vector3(0.0, float(metrics.get("foot_y", 0.50)), 0.0)
		_sprite_is_wide = bool(metrics.get("is_wide", false))
		_sprite_offset_x = float(metrics.get("offset_x", 0.0))
		_sprite_offset_y = float(metrics.get("offset_y", 0.0))
		if _sprite_is_wide:
			_anim_sprite.offset = Vector2(_sprite_offset_x, _sprite_offset_y)
		if data.visual_mode == "boss_stone_slime":
			_anim_sprite.play(&"p1_idle")
		else:
			_anim_sprite.play(&"idle")
		_anim_sprite.frame_changed.connect(_on_sprite_frame_changed)
		visual_root.add_child(_anim_sprite)
		_add_unit_contact_shadow()
		return

	var col: Color = data.placeholder_color
	var h: float = data.collision_height
	var r: float = data.collision_radius

	match data.placeholder_style:
		"spearman":
			# 圓頭盔長矛兵降級外觀（當 assets/units/blue_lancer/ 尚未匯入時顯示）
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.48, 0.0), Vector3(r * 1.75, h * 0.92, r * 1.75), col)
			var helm := SphereMesh.new()
			helm.radius = 0.28
			helm.height = 0.44
			_add_raw_mesh(helm, Vector3(0.0, h * 0.88, 0.0), Color(0.76, 0.84, 0.94, 1.0))
			_add_box_part(Vector3(0.08, 0.08, 1.95), Vector3(0.28, 0.88, 0.65), Color(0.62, 0.42, 0.24, 1.0))
			_add_box_part(Vector3(0.14, 0.10, 0.36), Vector3(0.28, 0.88, 1.72), Color(0.90, 0.95, 1.0, 1.0))
		"shield", "corrupted_shield":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 2.2, h, r * 2.2), col)
			_add_box_part(Vector3(0.55, 0.95, 0.16), Vector3(0.0, h * 0.48, 0.42), col.lightened(0.22))
		"cavalry":
			_add_box_part(Vector3(0.65, 0.65, 1.35), Vector3(0.0, 0.42, 0.0), col.darkened(0.18))
			_add_part(CapsuleMesh.new(), Vector3(0.0, 1.15, 0.05), Vector3(0.55, 0.95, 0.55), col.lightened(0.15))
		"assassin":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.45, h * 1.08, r * 1.45), col)
		"plant":
			var cyl := CylinderMesh.new()
			cyl.top_radius = r * 1.15
			cyl.bottom_radius = r * 1.3
			cyl.height = 0.85
			_add_raw_mesh(cyl, Vector3(0.0, 0.425, 0.0), col)
			_add_box_part(Vector3(0.85, 0.22, 0.85), Vector3(0.0, 0.92, 0.0), Color(0.22, 0.55, 0.28, 1.0))
		"lancer":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.65, h, r * 1.65), col)
			_add_box_part(Vector3(0.10, 0.10, 1.45), Vector3(0.22, 0.85, 0.55), Color(0.95, 0.82, 0.82, 1.0))
		"mage":
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.85, h, r * 1.85), col)
			var sph := SphereMesh.new()
			sph.radius = 0.22
			sph.height = 0.44
			_add_raw_mesh(sph, Vector3(0.0, h + 0.18, 0.0), Color(0.95, 0.35, 1.0, 1.0))
		"holy_mage":
			# 聖焰法師（我方破坦法師）：金白長袍＋青藍聖焰光球與金色光環，與紫色腐化術士明確區隔
			_add_part(CapsuleMesh.new(), Vector3(0.0, h * 0.5, 0.0), Vector3(r * 1.85, h, r * 1.85), Color(0.96, 0.94, 0.84, 1.0))
			_add_box_part(Vector3(0.54, 0.16, 0.54), Vector3(0.0, h * 0.72, 0.0), Color(0.98, 0.84, 0.32, 1.0))
			var horb := SphereMesh.new()
			horb.radius = 0.23
			horb.height = 0.46
			_add_raw_mesh(horb, Vector3(0.0, h + 0.22, 0.0), Color(0.36, 0.92, 1.0, 1.0))
			var hring := TorusMesh.new()
			hring.inner_radius = 0.28
			hring.outer_radius = 0.36
			_add_raw_mesh(hring, Vector3(0.0, h + 0.22, 0.0), Color(1.0, 0.90, 0.42, 1.0))
		"wolf":
			_add_box_part(Vector3(0.52, 0.50, 1.18), Vector3(0.0, 0.35, 0.0), col)
		"boss_warden":
			var bcap := CapsuleMesh.new()
			bcap.radius = r
			bcap.height = h
			_add_raw_mesh(bcap, Vector3(0.0, h * 0.5, 0.0), col)
			_add_box_part(Vector3(1.15, 1.45, 0.28), Vector3(-0.65, h * 0.50, 0.72), Color(0.25, 0.08, 0.38, 1.0))
			_add_box_part(Vector3(0.28, 1.75, 0.42), Vector3(0.85, h * 0.58, 0.45), Color(0.82, 0.25, 0.38, 1.0))
		"boss_stone_slime":
			# Phase 1：巨大灰石巨人＋岩縫微露發光白絲黏液
			var torso := BoxMesh.new()
			torso.size = Vector3(r * 1.9, h * 0.76, r * 1.6)
			_add_raw_mesh(torso, Vector3(0.0, h * 0.50, 0.0), Color(0.48, 0.50, 0.55, 1.0))
			_add_box_part(Vector3(0.75, 0.75, 0.75), Vector3(-r * 0.95, h * 0.74, 0.0), Color(0.42, 0.44, 0.49, 1.0))
			_add_box_part(Vector3(0.75, 0.75, 0.75), Vector3(r * 0.95, h * 0.74, 0.0), Color(0.42, 0.44, 0.49, 1.0))
			# 岩縫白絲微光條紋
			_add_box_part(Vector3(r * 1.98, 0.14, r * 1.66), Vector3(0.0, h * 0.52, 0.0), Color(0.95, 0.98, 1.0, 1.0))
			_add_box_part(Vector3(0.18, h * 0.62, r * 1.66), Vector3(0.0, h * 0.52, 0.0), Color(0.95, 0.98, 1.0, 1.0))
		_:
			var dcap := CapsuleMesh.new()
			dcap.radius = r
			dcap.height = h
			_add_raw_mesh(dcap, Vector3(0.0, h * 0.5, 0.0), col)
	_add_unit_contact_shadow()


func _add_unit_contact_shadow() -> void:
	var sh_key: String = "l" if (data != null and data.is_boss) else ("s" if _is_basic_minion() else "m")
	var sh_path: String = "res://assets/arena/env/shadows/contact_shadow_%s.png" % sh_key
	if not ResourceLoader.exists(sh_path):
		return
	var sp := Sprite3D.new()
	sp.name = "ContactShadow"
	sp.texture = load(sh_path) as Texture2D
	sp.pixel_size = 0.030 if sh_key == "l" else (0.012 if sh_key == "s" else 0.014)
	sp.rotation_degrees.x = -90.0
	sp.position.y = 0.006
	sp.shaded = false
	sp.transparent = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = -16
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sp)


## 雙階段石怪／黏液巨人：HP <= 50% 外殼崩解切換至白絲黏液巨人外觀
func switch_stone_slime_to_phase2_visual(defer_shatter: bool = false) -> void:
	if not is_instance_valid(visual_root) or data == null:
		return
	special_display_name = "黏液巨人"
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null:
		if defer_shatter:
			var target_anim: StringName = _phase_anim(_anim_sprite.animation)
			if _anim_sprite.sprite_frames.has_animation(target_anim):
				var was_playing: bool = _anim_sprite.is_playing()
				var cur_frame: int = _anim_sprite.frame
				var cur_progress: float = _anim_sprite.frame_progress
				var cur_speed: float = _anim_sprite.speed_scale
				var max_f: int = maxi(0, _anim_sprite.sprite_frames.get_frame_count(target_anim) - 1)
				var clamped_frame: int = clampi(cur_frame, 0, max_f)
				_anim_sprite.animation = target_anim
				_anim_sprite.set_frame_and_progress(clamped_frame, cur_progress)
				_anim_sprite.speed_scale = cur_speed
				if was_playing:
					_anim_sprite.play()
				else:
					_anim_sprite.pause()
			return
		if _anim_sprite.sprite_frames.has_animation(&"phase2_shatter"):
			_anim_sprite.speed_scale = 1.0
			_anim_sprite.play(&"phase2_shatter")
			return
	for ch in visual_root.get_children():
		ch.queue_free()
	_placeholder_mats.clear()
	_placeholder_base_colors.clear()
	var h: float = data.collision_height
	var r: float = data.collision_radius

	# Phase 2：發光乳白半透明黏液核心巨人＋纏繞白絲光環
	var core := CapsuleMesh.new()
	core.radius = r * 0.96
	core.height = h * 1.05
	_add_raw_mesh(core, Vector3(0.0, h * 0.52, 0.0), Color(0.92, 0.97, 1.0, 0.82))
	var inner_orb := SphereMesh.new()
	inner_orb.radius = r * 0.52
	inner_orb.height = r * 1.04
	_add_raw_mesh(inner_orb, Vector3(0.0, h * 0.56, 0.0), Color(1.0, 1.0, 1.0, 0.96))
	var silk1 := TorusMesh.new()
	silk1.inner_radius = r * 0.88
	silk1.outer_radius = r * 1.08
	var s1 := _add_raw_mesh(silk1, Vector3(0.0, h * 0.40, 0.0), Color(0.98, 1.0, 1.0, 0.90))
	s1.rotation = Vector3(0.28, 0.0, 0.22)
	var silk2 := TorusMesh.new()
	silk2.inner_radius = r * 0.78
	silk2.outer_radius = r * 0.96
	var s2 := _add_raw_mesh(silk2, Vector3(0.0, h * 0.74, 0.0), Color(0.88, 0.96, 1.0, 0.88))
	s2.rotation = Vector3(-0.32, 0.4, -0.20)
	special_display_name = "黏液巨人"


## 首領頂部血條動態標題（供 BattleUI 顯示目前首領名稱與階段／狂暴）
func get_boss_hud_title() -> String:
	if _stone_slime_behavior != null:
		return "戰場首領：%s" % _stone_slime_behavior.get_phase_display_title()
	var enrage: String = "  【狂暴 CD×0.65】" if current_hp <= effective_max_hp * 0.5 else ""
	return "戰場首領：%s%s" % [_get_display_name(), enrage]


func _add_part(mesh: CapsuleMesh, pos: Vector3, scale_v: Vector3, col: Color) -> void:
	mesh.radius = 0.5
	mesh.height = 1.0
	var mi := _add_raw_mesh(mesh, pos, col)
	mi.scale = scale_v


func _add_box_part(size_v: Vector3, pos: Vector3, col: Color) -> void:
	var box := BoxMesh.new()
	box.size = size_v
	_add_raw_mesh(box, pos, col)


func _add_raw_mesh(mesh: Mesh, pos: Vector3, col: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	visual_root.add_child(mi)
	_placeholder_mats.append(mat)
	_placeholder_base_colors.append(col)
	return mi


## 腐化盾兵小範圍腐化光環建置（暗紫色地面圈圈＋外環，每秒持續 3 點傷害不累暈）
func _build_corrupt_aura_if_needed() -> void:
	if data == null or not data.skills.has("corrupt_aura"):
		return
	_has_corrupt_aura = true
	_corrupt_aura_dps = data.get_skill_float("corrupt_aura", "min_dps", 4.0)
	_corrupt_aura_radius = data.get_skill_float("corrupt_aura", "radius", 6.0)
	_corrupt_aura_tick = maxf(0.10, data.get_skill_float("corrupt_aura", "tick", 0.5))
	_corrupt_aura_acc = 0.0
	_corrupt_aura_time = 0.0
	_cs_aura_anim_t = 0.0

	_corrupt_aura_root = Node3D.new()
	_corrupt_aura_root.position = Vector3(0.0, 0.05, 0.0)
	add_child(_corrupt_aura_root)

	# ART-SP-77：腐化光環地面循環 Sprite（512px, 10f @ 12fps，取代舊 6 幀版）
	var tex: Texture2D = load("res://assets/vfx/specials/vfx_corrupt_aura_ground_loop_1x10.png") as Texture2D
	if tex != null:
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.hframes = 10
		sp.vframes = 1
		sp.frame = 0
		sp.axis = Vector3.AXIS_Y
		sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sp.shaded = false
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		var fw: float = maxf(1.0, float(tex.get_width()) / 10.0)
		# ART-SP-77 可見水平外緣最大約在 512px 格的中心 ±232px（x=24～487），依此等比放大讓邊界落在判定半徑
		var visible_ratio: float = 232.0 / 256.0
		sp.pixel_size = (_corrupt_aura_radius * 2.0) / (fw * visible_ratio)
		sp.modulate = Color(1.0, 1.0, 1.0, 0.72)
		sp.render_priority = -6 # 地面層：畫在所有單位下面
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_corrupt_aura_root.add_child(sp)
		_cs_aura_sprite = sp


func _tick_corrupt_aura(delta: float) -> void:
	_corrupt_aura_time += delta
	if _cs_aura_sprite != null and is_instance_valid(_cs_aura_sprite):
		_cs_aura_anim_t += delta
		_cs_aura_sprite.frame = int(_cs_aura_anim_t * 12.0) % 10
		var stack_glow: float = 1.0 + float(_cs_aura_stacks) * 0.08
		_cs_aura_sprite.modulate = Color(stack_glow, 1.0 - float(_cs_aura_stacks) * 0.05, stack_glow, 0.72 + float(_cs_aura_stacks) * 0.04)

	# 每 0.15s 掃描 3.0m 內敵對目標，透過 StatusManager 套用不疊加光環 DoT（取最強）與 -15% 緩速（離開後 0.5s 消退）
	_corrupt_aura_acc += delta
	if _corrupt_aura_acc < 0.15:
		return
	_corrupt_aura_acc = 0.0

	var hp_pct: float = data.get_skill_float("corrupt_aura", "hp_pct_dps", 0.015)
	var min_dps: float = data.get_skill_float("corrupt_aura", "min_dps", 4.0)
	var max_dps: float = data.get_skill_float("corrupt_aura", "max_dps", 12.0)
	var stack_bonus: float = data.get_skill_float("raise_shield", "stack_bonus_pct", 0.10)
	var slow_linger: float = data.get_skill_float("corrupt_aura", "slow_linger", 0.5)
	var stack_mult: float = 1.0 + float(_cs_aura_stacks) * stack_bonus

	var target_group: String = "ally_units" if data.faction == "enemy" else "enemy_units"
	var targets: Array[Node] = get_tree().get_nodes_in_group(target_group)
	if data.faction == "enemy" and ArenaManager.hero != null and is_instance_valid(ArenaManager.hero):
		targets.append(ArenaManager.hero)
	for node in targets:
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3: Node3D = node as Node3D
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > _corrupt_aura_radius:
			continue
		var sm: Variant = t3.get("status_manager")
		if sm == null or not is_instance_valid(sm):
			continue
		var t_max_hp: float = 900.0
		var t_is_boss: bool = false
		var t_inv: bool = false
		if t3 == ArenaManager.hero:
			t_max_hp = float(t3.get("max_hp")) if t3.get("max_hp") != null else 900.0
			t_inv = float(t3.get("invincible_timer")) > 0.0 if t3.get("invincible_timer") != null else false
		else:
			t_max_hp = float(t3.get("effective_max_hp")) if t3.get("effective_max_hp") != null else 200.0
			var td: Variant = t3.get("data")
			t_is_boss = (td != null and bool(td.get("is_boss")))
		var base_dps: float = clampf(t_max_hp * hp_pct, min_dps, max_dps)
		var final_dps: float = base_dps * stack_mult
		var tick_dmg: float = final_dps * 0.5
		sm.call("apply_corrupt_aura_dot", tick_dmg, 0.65, self, data.unit_id, data.faction, t_inv)
		if not t_is_boss:
			sm.call("apply_status", "corrupt_aura_slow", slow_linger, -1.0, 1.0, t_inv)


func _build_overhead_bars() -> void:
	if not is_instance_valid(overhead_root):
		return
	overhead_root.position = Vector3(0.0, data.collision_height * special_visual_scale + 0.35, 0.0)
	if is_instance_valid(name_label):
		name_label.text = _get_display_name()
		name_label.modulate = Color(0.55, 0.85, 1.0, 1.0) if data.faction == "ally" else (Color(0.95, 0.55, 1.0, 1.0) if data.is_boss else Color(1.0, 0.55, 0.55, 1.0))
		name_label.position = Vector3(0.0, 0.34, 0.0)

	var bar_w: float = 1.5 if data.is_boss else 0.95
	# HP 背景與前景
	_create_bar_quad(Vector3(bar_w, 0.11, 0.01), Vector3(0.0, 0.14, 0.0), Color(0.1, 0.1, 0.12, 0.85))
	var hp_col: Color = Color(0.22, 0.72, 1.0, 1.0) if data.faction == "ally" else Color(0.95, 0.24, 0.24, 1.0)
	_hp_bar_fill = _create_bar_quad(Vector3(bar_w - 0.04, 0.08, 0.01), Vector3(0.0, 0.14, 0.01), hp_col)

	# 黃色暈眩條背景與前景（基礎小兵已拔除暈眩機制，不建立暈眩條）
	if not _is_basic_minion():
		_create_bar_quad(Vector3(bar_w, 0.07, 0.01), Vector3(0.0, 0.03, 0.0), Color(0.1, 0.1, 0.12, 0.85))
		_stun_bar_fill = _create_bar_quad(Vector3(bar_w - 0.04, 0.05, 0.01), Vector3(0.0, 0.03, 0.01), Color(1.0, 0.85, 0.18, 1.0))


func _create_bar_quad(size_v: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size_v.x, size_v.y)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.albedo_color = col
	quad.material = mat
	mi.mesh = quad
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overhead_root.add_child(mi)
	return mi


func _phase_anim(anim_name: StringName) -> StringName:
	if _stone_slime_behavior == null or _stone_slime_behavior.phase < 2:
		return anim_name
	var mapped: StringName = anim_name
	match anim_name:
		&"p1_slam":
			mapped = &"p2_slam"
		&"p1_throw":
			mapped = &"p2_throw"
		&"p1_leap":
			mapped = &"p2_leap"
		&"p1_roar":
			mapped = &"p2_roar"
		&"attack", &"attack2":
			mapped = &"p2_attack"
		&"p1_idle", &"idle":
			mapped = &"p2_idle"
		&"p1_walk", &"run":
			mapped = &"p2_walk"
		&"p1_hit":
			mapped = &"p2_hit"
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null:
		var sf: SpriteFrames = _anim_sprite.sprite_frames
		if sf.has_animation(mapped):
			return mapped
		if sf.has_animation(&"p2_attack"):
			return &"p2_attack"
		if sf.has_animation(&"p2_idle"):
			return &"p2_idle"
	return mapped


func _play_sprite_anim(anim_name: StringName) -> void:
	if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null:
		var resolved: StringName = _phase_anim(anim_name)
		if _anim_sprite.sprite_frames.has_animation(resolved):
			_anim_sprite.play(resolved)
		elif _stone_slime_behavior != null and _stone_slime_behavior.phase >= 2:
			if _anim_sprite.sprite_frames.has_animation(&"p2_attack"):
				_anim_sprite.play(&"p2_attack")
			elif _anim_sprite.sprite_frames.has_animation(&"p2_idle"):
				_anim_sprite.play(&"p2_idle")
		elif _anim_sprite.sprite_frames.has_animation(&"attack"):
			_anim_sprite.play(&"attack")


func _update_visuals() -> void:
	var tint: Color = status_manager.get_temporary_modulate_tint() if is_instance_valid(status_manager) else Color.WHITE
	if _hurt_flash_timer > 0.0:
		tint = Color(1.9, 1.9, 1.9, 1.0)
	var alpha: float = 0.42 if _is_stealth_standby else 1.0

	if (_stone_slime_behavior == null or not _stone_slime_behavior.is_leaping()) and _pounce_phase != "leap":
		visual_root.position.y = 0.0
	visual_root.scale = _base_visual_scale

	var dname: String = _get_display_name()
	if is_instance_valid(name_label):
		if _is_stealth_standby:
			name_label.text = "[潛行] " + dname
		else:
			name_label.text = dname

	if is_instance_valid(_anim_sprite):
		var frame_moved_sq: float = Vector2(global_position.x - _prev_visual_pos.x, global_position.z - _prev_visual_pos.z).length_squared()
		_prev_visual_pos = global_position
		var is_moving_now: bool = velocity.length_squared() > 0.09 or frame_moved_sq > 0.0001
		_anim_sprite.flip_h = _facing_dir.x < -0.01
		if _sprite_is_wide:
			var y_pivot_fix: float = 2.0 if _anim_sprite.animation == &"skill_charge_turn" else 0.0
			_anim_sprite.offset = Vector2(-_sprite_offset_x if _anim_sprite.flip_h else _sprite_offset_x, _sprite_offset_y + y_pivot_fix)
		var base_mod: Color = Color(0.88, 0.68, 0.72, 1.0) if (data.unit_id == "enemy_villager" and data.visual_mode == "red_warrior") else Color.WHITE
		var final_mod: Color = base_mod * special_tint * tint
		final_mod.a = alpha
		_anim_sprite.modulate = final_mod
		if not is_dead and _active_action_name.is_empty():
			if data.visual_mode == "boss_stone_slime":
				var boss_busy: bool = (_stone_slime_behavior != null and _stone_slime_behavior.is_busy)
				var playing_shatter: bool = (_anim_sprite.animation == &"phase2_shatter" and _anim_sprite.is_playing())
				if not boss_busy and not playing_shatter:
					var is_p2: bool = (_stone_slime_behavior != null and _stone_slime_behavior.phase >= 2)
					var anim_b: StringName
					if is_p2:
						anim_b = &"p2_walk" if is_moving_now else &"p2_idle"
					else:
						anim_b = &"p1_walk" if is_moving_now else &"p1_idle"
					if _anim_sprite.animation != anim_b or not _anim_sprite.is_playing():
						_anim_sprite.play(anim_b)
			else:
				var playing_pounce_land: bool = (_anim_sprite.animation == &"skill_pounce_land" and _anim_sprite.is_playing())
				if not playing_pounce_land:
					var anim: StringName = &"run" if is_moving_now else &"idle"
					if data.unit_id == "enemy_wolf":
						_anim_sprite.speed_scale = clampf(_get_effective_move_speed() / 3.5, 0.75, 1.85) if is_moving_now else 1.0
					if _anim_sprite.animation != anim or not _anim_sprite.is_playing():
						_anim_sprite.play(anim)
	else:
		if _facing_dir.length_squared() > 0.01:
			visual_root.rotation.y = atan2(_facing_dir.x, _facing_dir.z)
		for i in range(_placeholder_mats.size()):
			var c: Color = _placeholder_base_colors[i] * special_tint * tint
			c.a = alpha
			_placeholder_mats[i].albedo_color = c

	if _charge_indicator_sprite != null and is_instance_valid(_charge_indicator_sprite):
		_charge_indicator_t += get_process_delta_time()
		_charge_indicator_sprite.frame = clampi(int(_charge_indicator_t * 20.0), 0, 9)

	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.visible = not is_dead
		if not is_dead:
			ground_facing_indicator.set_facing_dir(_facing_dir)
			ground_facing_indicator.set_opacity_multiplier(0.35 if _is_stealth_standby else 1.0)

	# 更新頭頂迷你 HP / 暈眩條
	if is_instance_valid(_hp_bar_fill):
		var hp_ratio: float = clampf(current_hp / maxf(1.0, effective_max_hp), 0.0, 1.0)
		_hp_bar_fill.scale.x = maxf(0.001, hp_ratio)
	if is_instance_valid(_stun_bar_fill) and is_instance_valid(stun_component):
		var stun_ratio: float = clampf(stun_component.current_stun / maxf(1.0, stun_component.get_threshold()), 0.0, 1.0)
		_stun_bar_fill.scale.x = maxf(0.001, stun_ratio)
		_stun_bar_fill.visible = stun_ratio > 0.01


func _on_dot_tick(status_id: String, amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	# DoT 結算與直傷同軌：magic_spring_shield → holy_beacon_shield → HP（並遵守 battle_frenzy 1 HP 鎖血）
	var prev_hp: float = current_hp
	var absorbed: float = 0.0
	var hp_loss: float = amount
	if magic_spring_shield > 0.0 and hp_loss > 0.0:
		var m_abs: float = minf(magic_spring_shield, hp_loss)
		magic_spring_shield -= m_abs
		absorbed += m_abs
		hp_loss -= m_abs
	if holy_beacon_shield > 0.0 and hp_loss > 0.0:
		var hb_abs: float = minf(holy_beacon_shield, hp_loss)
		holy_beacon_shield -= hb_abs
		absorbed += hb_abs
		hp_loss -= hb_abs
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_holy_beacon_absorb(hb_abs)
	var lock_one_hp: bool = is_instance_valid(status_manager) and status_manager.has_death_prevention()
	if lock_one_hp:
		current_hp = maxf(1.0, current_hp - hp_loss)
	else:
		current_hp = maxf(0.0, current_hp - hp_loss)
	var effective_dot: float = absorbed + maxf(0.0, prev_hp - current_hp)
	var app: Dictionary = status_manager.get_status_applier(status_id) if is_instance_valid(status_manager) else {}
	var dot_from_hero: bool = bool(app.get("from_hero", false))
	var dot_att_side: String = str(app.get("side", ""))
	var dot_att_uid: String = str(app.get("unit_id", ""))
	if effective_dot > 0.0:
		if dot_from_hero:
			last_killer_id = "hero"
			last_killer_side = "ally"
		elif not dot_att_uid.is_empty():
			last_killer_id = dot_att_uid
			last_killer_side = dot_att_side
		else:
			last_killer_id = "dot"
			last_killer_side = dot_att_side
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_unit_damage(data.faction, data.unit_id, effective_dot, dot_from_hero, "dot" if dot_from_hero else "", dot_att_side, dot_att_uid)
			if status_id == "bleed":
				ArenaManager.stage_telemetry.record_bleed_damage(effective_dot)
			if status_id == "corrupt_aura_dot":
				ArenaManager.stage_telemetry.record_corrupt_shield_aura_damage(effective_dot)
			if status_id == "corrupt_dot":
				ArenaManager.stage_telemetry.record_mage_dot_damage(effective_dot, data != null and data.is_tank)
			if status_id == "death_curse_dot":
				ArenaManager.stage_telemetry.record_mage_curse_damage(effective_dot)
	if data != null and data.is_boss and ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		var is_p2: bool = (_stone_slime_behavior != null and _stone_slime_behavior.phase >= 2) or (current_hp <= effective_max_hp * 0.5)
		ArenaManager.boss_telemetry.record_boss_damage(effective_dot, dot_from_hero, 0, "dot" if dot_from_hero else "", dot_att_uid, is_p2)
	if is_dummy_passive:
		_dummy_idle_regen_timer = 3.5
	GameEvents.damage_number_requested.emit(amount, global_position + Vector3(0.0, data.collision_height + 0.25, 0.0), "dot")
	if current_hp <= 0.0:
		if is_dummy_immortal:
			current_hp = effective_max_hp
			GameEvents.counter_triggered.emit("木樁重置", global_position + Vector3(0.0, data.collision_height + 0.55, 0.0))
			return
		# 流血 DoT 擊殺遠程單位：僅致命一跳之 applier 狼實例回 20% effective_max_hp（無 3% 命中回血）
		if status_id == "bleed" and prev_hp > 0.0 and data != null and data.is_ranged:
			var killer_node: Variant = app.get("applier_node", null)
			if killer_node != null and is_instance_valid(killer_node) and killer_node is AIUnit:
				var kw: AIUnit = killer_node as AIUnit
				if kw.data != null and kw.data.unit_id == "enemy_wolf" and kw.data.faction != data.faction:
					kw.apply_wolf_lifesteal_heal(0.20)
		_die()


func _on_hot_tick(_status_id: String, amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var prev: float = current_hp
	current_hp = minf(effective_max_hp, current_hp + amount)
	if current_hp - prev > 0.01:
		GameEvents.damage_number_requested.emit(current_hp - prev, global_position + Vector3(0.0, data.collision_height + 0.25, 0.0), "heal")


func _on_stun_triggered(duration: float) -> void:
	if is_dead or _is_basic_minion():
		return
	# v3.4：騎兵／腐化刺兵暈眩不打斷 death_curse / holy_flame_beam_v34
	if (_active_action_name == "death_curse" or _active_action_name == "holy_flame_beam_v34") and _last_hit_from_cav_or_spitter:
		_last_hit_from_cav_or_spitter = false
		return
	_cancel_current_action()
	if is_instance_valid(status_manager):
		status_manager.apply_status("stun", duration)


func _on_status_applied(status_id: String, _duration: float) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(true)
	if status_id == "root":
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_root_applied()
		# specials_v33：定身掛上時在目標腳下播一次 vfx_root_apply_burst_1x6（24fps, 6f, hit=3, 不循環）
		CombatJuice.spawn_sprite_vfx(
			"res://assets/vfx/specials/vfx_root_apply_burst_1x6.png",
			global_position + Vector3(0.0, 0.08, 0.0),
			6,
			24.0,
			0.0085,
			_facing_dir
		)
		# v3.4：root 強制放下盾牌（無自然結束盾擊波）、破除狼飛撲霸體並立刻落地
		if _shield_v2_guard_active:
			_force_drop_shield_v2_no_wave()
		if _cs_guard_active:
			_break_corrupt_shield_guard()
		if _active_action_name == "wolf_pounce" and is_instance_valid(visual_root):
			visual_root.position.y = 0.0
	# v3.4：騎兵／腐化刺兵暈眩不打斷 death_curse / holy_flame_beam_v34
	if status_id == "stun" and (_active_action_name == "death_curse" or _active_action_name == "holy_flame_beam_v34") and _last_hit_from_cav_or_spitter:
		_last_hit_from_cav_or_spitter = false
		return
	if status_id == "stun" or status_id == "freeze" or status_id == "time_stasis" or status_id == "silence" or status_id == "root":
		if (_active_action_name == "death_curse" or _active_action_name == "holy_flame_beam_v34"):
			_pending_curse_interrupt_source = status_id
		_cancel_current_action()
		if _shield_v2_guard_active:
			if status_id == "root":
				_force_drop_shield_v2_no_wave()
			else:
				_break_shield_v2_guard()
		if _cs_guard_active:
			_break_corrupt_shield_guard()


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
	if status_id == "time_stasis" and not is_dead and _stone_slime_behavior != null:
		_stone_slime_behavior.on_time_stasis_ended()


# ==============================================================================
# SHIELD-01：人類盾兵（ally_shield，含反轉陣營 enemy_human_shield）完整實作
# - 獨立於腐化盾兵（enemy_shield），不影響其舊版 raise_shield / shield_slam
# ==============================================================================

# SHIELD-01-HF2：倍率預設值依盾種分流（人類盾兵 base 15 → 3.6/3.2/7.2；腐化盾兵 base 16 → 3.375/3.0/6.75，皆為 54/48/108）
func _shield_default_mult(mode: String) -> float:
	var corrupt: bool = _is_corrupt_shield_v2()
	match mode:
		"m1":
			return 3.375 if corrupt else 3.6
		"m2":
			return 3.0 if corrupt else 3.2
		"m3":
			return 6.75 if corrupt else 7.2
	return 1.0


# SHIELD-01-HF2：順劈斬起手敵群瞄準。候選＝radius 內存活敵對單位方向＋目前 _facing_dir；
# 評分＝該方向 ±half_angle_deg、radius 內涵蓋的敵人數；平手取與 _facing_dir 夾角最小者；
# radius 內無敵人則退回 _dir_to(target) 或 _facing_dir。距離判定與 _deliver_shield_sector_hit 相同（淨距離）。
func _pick_best_cleave_dir(radius: float, half_angle_deg: float, target: Node3D = null) -> Vector3:
	var face: Vector3 = Vector3(_facing_dir.x, 0.0, _facing_dir.z)
	if face.length_squared() < 0.0001:
		face = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	face = face.normalized()
	var enemies: Array[Vector3] = []
	for t3 in _collect_hostile_targets():
		if _compute_net_distance(t3) > radius:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if to_t.length_squared() < 0.0001:
			continue
		enemies.append(to_t.normalized())
	if enemies.is_empty():
		if is_instance_valid(target):
			var dt: Vector3 = _dir_to(target)
			if dt.length_squared() > 0.0001:
				return dt
		return face
	var candidates: Array[Vector3] = [face]
	candidates.append_array(enemies)
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	var best_dir: Vector3 = face
	var best_score: int = -1
	var best_align: float = -2.0
	for c in candidates:
		var score: int = 0
		for e in enemies:
			if c.dot(e) >= cos_lim - 0.0001:
				score += 1
		var align: float = c.dot(face)
		if score > best_score or (score == best_score and align > best_align + 0.0001):
			best_score = score
			best_align = align
			best_dir = c
	return best_dir


func _is_shield_v2() -> bool:
	return data != null and data.unit_id == "ally_shield" and data.skills.has("raise_shield_v2")


func _is_corrupt_shield_v2() -> bool:
	return data != null and data.unit_id == "enemy_shield" and data.skills.has("shield_cleave_270")


func _is_shield_v2_super_armor() -> bool:
	if _active_action_name == "shield_cleave_270":
		return not _s2_phase.is_empty() and _s2_phase != "recovery"
	if _active_action_name == "shield_heavy_slam":
		return not _action_fired
	if _active_action_name == "shield_slam" and _is_corrupt_shield_v2():
		return _cs_slam_phase == "windup"
	return false


func _has_action_super_armor() -> bool:
	return _is_wolf_pounce_super_armor() or _is_shield_v2_super_armor() or _is_mage_burst_super_armor() or _is_cavalry_out_leg_super_armor()


## CAVALRY-02：騎兵僅在去程（leg1）具霸體；一般直擊與輕硬直不打斷，PARRY 與硬控（暈眩／冰凍／時停）仍可打斷
func _is_cavalry_out_leg_super_armor() -> bool:
	return data != null and data.unit_id == "ally_cavalry" and _active_action_name == "charge" and _cav_charge_phase == "leg1"


func _angle_to_target_deg(tgt: Node3D) -> float:
	var to_t := Vector3(tgt.global_position.x - global_position.x, 0.0, tgt.global_position.z - global_position.z)
	if to_t.length_squared() < 0.0001:
		return 0.0
	var d: float = clampf(_facing_dir.normalized().dot(to_t.normalized()), -1.0, 1.0)
	return rad_to_deg(acos(d))


func _rotate_facing_toward(dir_target: Vector3, max_deg_step: float) -> void:
	var flat := Vector3(dir_target.x, 0.0, dir_target.z)
	if flat.length_squared() < 0.0001:
		return
	var tgt_dir: Vector3 = flat.normalized()
	var cur_dir: Vector3 = _facing_dir.normalized() if _facing_dir.length_squared() > 0.0001 else Vector3.RIGHT
	var cur_ang: float = atan2(cur_dir.z, cur_dir.x)
	var tgt_ang: float = atan2(tgt_dir.z, tgt_dir.x)
	var diff: float = wrapf(tgt_ang - cur_ang, -PI, PI)
	var step: float = deg_to_rad(max_deg_step)
	var new_ang: float = tgt_ang if absf(diff) <= step else (cur_ang + signf(diff) * step)
	_facing_dir = Vector3(cos(new_ang), 0.0, sin(new_ang)).normalized()


func _collect_hostile_targets() -> Array[Node3D]:
	var target_group: String = "enemy_units" if data.faction == "ally" else "ally_units"
	var out: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(target_group):
		if node == self or not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		if is_instance_valid(ArenaManager.hero) and node == ArenaManager.hero and int(node.get("current_state")) == 8:
			continue
		out.append(node as Node3D)
	if taunt_timer > 0.0 and forced_taunt_target != null and is_instance_valid(forced_taunt_target) and forced_taunt_target is Node3D:
		var ft: Node3D = forced_taunt_target as Node3D
		if not out.has(ft) and not ft.is_queued_for_deletion():
			if not ft.has_method("is_alive") or ft.call("is_alive") == true:
				out.append(ft)
	return out


func _count_hostile_minions_in_cone(radius: float, half_angle_deg: float) -> int:
	var cnt: int = 0
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	for t3 in _collect_hostile_targets():
		if is_instance_valid(ArenaManager.hero) and t3 == ArenaManager.hero:
			continue
		var tud: Variant = t3.get("data")
		if tud is UnitData and (tud as UnitData).is_boss:
			continue
		if _compute_net_distance(t3) > radius:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if to_t.length_squared() > 0.0001 and _facing_dir.dot(to_t.normalized()) < cos_lim:
			continue
		cnt += 1
	return cnt


func _can_raise_shield_v2() -> bool:
	if _shield_v2_guard_active or not _skill_ready("raise_shield_v2"):
		return false
	var r: float = data.get_skill_float("raise_shield_v2", "taunt_radius", 5.5)
	var ha: float = data.get_skill_float("raise_shield_v2", "taunt_half_angle_deg", 105.0)
	var min_e: int = int(data.get_skill_float("raise_shield_v2", "taunt_min_enemies", 2.0))
	return _count_hostile_minions_in_cone(r, ha) >= min_e


func _tick_shield_v2_ai(delta: float, tgt: Node3D) -> void:
	# v3.4：shield_throw 最高優先，立刻中斷舉盾／M1~M3 插隊，不進也不受限於 2.5s 共用鎖
	if _skill_ready("shield_throw"):
		var throw_tgt: Node3D = _pick_hostile_flanker(
			data.get_skill_float("shield_throw", "min_range", 0.5),
			data.get_skill_float("shield_throw", "max_range", 8.5)
		)
		if throw_tgt != null:
			if _shield_v2_guard_active:
				_force_drop_shield_v2_no_wave()
			_s2_pending_action = ""
			_s2_turn_timer = 0.0
			_start_shield_throw_action(throw_tgt)
			return

	var net_dist: float = _compute_net_distance(tgt)
	var dec_range: float = data.decision_range if data.decision_range > 0.0 else 3.5

	# 舉盾期間：不可放 M1/M2/M3，維持 0.5x 移速面向敵人緩步推進
	if _shield_v2_guard_active:
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		if net_dist > data.attack_range:
			_navigate_toward(tgt.global_position, 1.0)
		else:
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
		return

	# 轉向／接近執行中的待發出招
	if not _s2_pending_action.is_empty():
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		var ang: float = _angle_to_target_deg(tgt)
		if _s2_pending_action == "m1":
			if net_dist > 1.9:
				_navigate_toward(tgt.global_position, 1.0)
				_s2_turn_timer += delta
				if _s2_turn_timer >= 1.2:
					_s2_pending_action = ""
					_s2_turn_timer = 0.0
				return
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m1(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return
		elif _s2_pending_action == "m2":
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m2(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return
		elif _s2_pending_action == "m3":
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m3(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return

	# dist > 3.5m：追擊接近；若符合舉盾條件可先舉盾再接敵
	if net_dist > dec_range:
		if _can_raise_shield_v2():
			_start_raise_shield_v2()
			return
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		_navigate_toward(tgt.global_position, 1.0)
		return

	# dist <= 3.5m：MH 情境權重抽籤（禁止固定 1->2->3 循環）
	var ang_deg: float = _angle_to_target_deg(tgt)
	var locked: bool = _shield_shared_lock_timer > 0.0
	var m2_ok: bool = (not locked) and (not _is_mire_locked()) and _skill_ready("shield_cleave_270")
	var m3_ok: bool = (not locked) and _skill_ready("shield_heavy_slam")
	var can_raise: bool = _can_raise_shield_v2()

	var acts: Array[String] = []
	var weights: Array[float] = []
	var total_w: float = 0.0

	if can_raise:
		acts.append("raise")
		weights.append(35.0)
		total_w += 35.0

	if net_dist <= 1.9 and ang_deg <= 60.0:
		# 區間 A
		acts.append("m1")
		weights.append(45.0)
		total_w += 45.0
		if m2_ok:
			acts.append("m2")
			weights.append(35.0)
			total_w += 35.0
		if m3_ok:
			acts.append("m3")
			weights.append(20.0)
			total_w += 20.0
	elif net_dist <= 1.9:
		# 區間 B（abs(angle) > 60°）
		if m2_ok:
			acts.append("m2")
			weights.append(60.0)
			total_w += 60.0
		acts.append("m1")
		weights.append(40.0)
		total_w += 40.0
	else:
		# 區間 C（1.9m < dist <= 3.5m，不限角度）
		if m3_ok:
			acts.append("m3")
			weights.append(50.0)
			total_w += 50.0
		if m2_ok:
			acts.append("m2")
			weights.append(30.0)
			total_w += 30.0
		acts.append("m1")
		weights.append(20.0)
		total_w += 20.0

	var chosen: String = "m1"
	if total_w > 0.0:
		var roll: float = randf() * total_w
		var acc: float = 0.0
		for i in range(acts.size()):
			acc += weights[i]
			if roll <= acc:
				chosen = acts[i]
				break

	if shield_v2_record_decisions:
		_shield_v2_decision_log.append(chosen)
		if m2_ok:
			_shield_v2_m2_avail_decisions += 1
			if chosen == "m2":
				_shield_v2_m2_picked_when_avail += 1

	match chosen:
		"raise":
			_start_raise_shield_v2()
		"m1":
			if net_dist <= 1.9 and ang_deg <= 60.0:
				_start_shield_v2_m1(tgt)
			else:
				_s2_pending_action = "m1"
				_s2_turn_timer = 0.0
		"m2":
			if ang_deg > 135.0:
				_s2_pending_action = "m2"
				_s2_turn_timer = 0.0
			else:
				_start_shield_v2_m2(tgt)
		"m3":
			if ang_deg > 60.0:
				_s2_pending_action = "m3"
				_s2_turn_timer = 0.0
			else:
				_start_shield_v2_m3(tgt)


# --- Mode 1：shield_quick_swing（0.35s 判定，總長 1.10s，120° r1.9m，0.85x，無霸體） ---
func _start_shield_v2_m1(target: Node3D) -> void:
	_active_action_name = "shield_quick_swing"
	_action_timer = 0.0
	var atk_spd_m1: float = status_manager.get_attack_speed_multiplier() if is_instance_valid(status_manager) else 1.0
	var inv_spd_m1: float = 1.0 / maxf(atk_spd_m1, 0.30)
	_action_windup = data.get_skill_float("shield_quick_swing", "windup", 0.35) * inv_spd_m1
	_action_total = data.get_skill_float("shield_quick_swing", "total", 1.10) * inv_spd_m1
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_facing_dir = _action_dir
	if ArenaManager.is_stage_telemetry_active():
		if _is_corrupt_shield_v2():
			ArenaManager.stage_telemetry.record_corrupt_shield_m1_cast()
		else:
			ArenaManager.stage_telemetry.record_shield_m1_cast()
	_play_sprite_anim(&"attack")


func _tick_shield_v2_m1(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		_shield_v2_last_hit_times["m1"] = _action_timer
		var mult: float = data.get_skill_float("shield_quick_swing", "mult", _shield_default_mult("m1"))
		var stun_m: float = data.get_skill_float("shield_quick_swing", "stun_mult", 0.8)
		var r: float = data.get_skill_float("shield_quick_swing", "radius", 1.9)
		var ha: float = data.get_skill_float("shield_quick_swing", "half_angle_deg", 60.0)
		var slash_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.60) + Vector3(0.0, data.collision_height * special_visual_scale * 0.52, 0.0)
		var m1_slot: String = CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW if _is_corrupt_shield_v2() else CombatJuice.VFX_SLOT_SMEAR_GOLD
		CombatJuice.spawn_vfx_slot(m1_slot, slash_pos, _action_dir)
		_deliver_shield_sector_hit(mult, stun_m, 0.0, r, ha)
	if _action_timer >= _action_total:
		_finish_current_action(false)


# --- Mode 2：shield_cleave_270（270° 三連擊，判定 t=2.00 / 2.55 / 3.10s，總長 4.60s） ---
func _start_shield_v2_m2(target: Node3D) -> void:
	if _is_mire_locked():
		return
	_active_action_name = "shield_cleave_270"
	_s2_phase = "windup1"
	_s2_flash_fired = false
	_s2_hit_mask = 0
	_action_timer = 0.0
	_action_windup = data.get_skill_float("shield_cleave_270", "windup_1", 1.82)
	_action_total = data.get_skill_float("shield_cleave_270", "total", 4.60)
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	# SHIELD-01-HF2：起手改為敵群瞄準（人類盾兵 r3.8、腐化盾兵 r2.4，取各自 tres 半徑）
	var cleave_r: float = data.get_skill_float("shield_cleave_270", "radius", 2.4)
	var cleave_ha: float = data.get_skill_float("shield_cleave_270", "half_angle_deg", 135.0)
	_action_dir = _pick_best_cleave_dir(cleave_r, cleave_ha, target)
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_facing_dir = _action_dir
	_spawn_shield_m2_cleave_telegraph(cleave_r)
	if ArenaManager.is_stage_telemetry_active():
		if _is_corrupt_shield_v2():
			ArenaManager.stage_telemetry.record_corrupt_shield_m2_cast()
		else:
			ArenaManager.stage_telemetry.record_shield_m2_cast()
	var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
	CombatJuice.spawn_parry_timing_ring(glint_pos, minf(_action_windup, 1.5), Color(1.0, 0.90, 0.20, 0.96), 1.45)
	_play_sprite_anim(&"skill_cleave_270")


func _begin_shield_m2_lunge() -> void:
	_s2_lunge_dist_moved = 0.0
	_s2_lunge_stopped = false
	# 鎖定正面 60°（±30°）內最近存活敵人；無則直直往前，禁止 180° 轉身
	var best: Node3D = null
	var best_d: float = INF
	var cos_30: float = cos(deg_to_rad(30.0))
	for t3 in _collect_hostile_targets():
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if to_t.length_squared() < 0.0001:
			continue
		if _facing_dir.dot(to_t.normalized()) < cos_30:
			continue
		var nd: float = _compute_net_distance(t3)
		if nd < best_d:
			best_d = nd
			best = t3
	if best != null:
		_s2_lunge_dir = _dir_to(best)
		_facing_dir = _s2_lunge_dir
		_action_dir = _s2_lunge_dir
	else:
		_s2_lunge_dir = _facing_dir.normalized()
		_action_dir = _s2_lunge_dir


func _step_shield_m2_lunge(delta: float) -> void:
	var max_d: float = data.get_skill_float("shield_cleave_270", "lunge_max_dist", 0.5)
	var lunge_dur: float = maxf(0.05, data.get_skill_float("shield_cleave_270", "lunge_dur", 0.18))
	if _s2_lunge_stopped or _s2_lunge_dist_moved >= max_d:
		_move_with_velocity(_compute_knockback_velocity())
		return
	# 撞到敵我單位即停
	for grp in ["ally_units", "enemy_units"]:
		for node in get_tree().get_nodes_in_group(grp):
			if node == self or not (node is Node3D) or not is_instance_valid(node):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var o3 := node as Node3D
			var to_o := Vector3(o3.global_position.x - global_position.x, 0.0, o3.global_position.z - global_position.z)
			if to_o.length_squared() > 0.0001 and to_o.normalized().dot(_s2_lunge_dir) > 0.35:
				var orad: float = float(o3.get("collision_radius")) if o3.get("collision_radius") != null else 0.45
				if to_o.length() <= collision_radius + orad + 0.08:
					_s2_lunge_stopped = true
					_move_with_velocity(_compute_knockback_velocity())
					return
	var spd: float = max_d / lunge_dur
	var step_cap: float = minf(spd * delta, max_d - _s2_lunge_dist_moved)
	var eff_spd: float = step_cap / maxf(delta, 0.0001)
	var prev_p: Vector3 = global_position
	_move_with_velocity(_s2_lunge_dir * eff_spd + _compute_knockback_velocity())
	var moved: float = Vector2(global_position.x - prev_p.x, global_position.z - prev_p.z).length()
	_s2_lunge_dist_moved += moved
	if _is_hitting_horizontal_wall(_s2_lunge_dir) or moved < step_cap * 0.15:
		_s2_lunge_stopped = true


func _fire_shield_m2_hit(hit_idx: int) -> void:
	_s2_hit_mask |= (1 << hit_idx)
	_shield_v2_last_hit_times["m2_%d" % hit_idx] = _action_timer
	if not (is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_cleave_270"):
		_play_sprite_anim(&"attack")
	var mult: float = data.get_skill_float("shield_cleave_270", "mult", _shield_default_mult("m2"))
	var stun_m: float = data.get_skill_float("shield_cleave_270", "stun_mult", 1.0)
	var kb: float = data.get_skill_float("shield_cleave_270", "kb", 0.8)
	var r: float = data.get_skill_float("shield_cleave_270", "radius", 2.4)
	var ha: float = data.get_skill_float("shield_cleave_270", "half_angle_deg", 135.0)
	var vfx_scale: float = maxf(1.0, r / 2.4)
	var slash_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.65 * vfx_scale) + Vector3(0.0, data.collision_height * special_visual_scale * 0.55, 0.0)
	var slash_fx: Node3D = CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW, slash_pos, _action_dir)
	if slash_fx != null and is_instance_valid(slash_fx) and vfx_scale > 1.01:
		slash_fx.scale *= vfx_scale
	_deliver_shield_sector_hit(mult, stun_m, kb, r, ha)


func _tick_shield_v2_m2(delta: float) -> void:
	_update_shield_m2_cleave_telegraph()
	var w1: float = data.get_skill_float("shield_cleave_270", "windup_1", 1.82)
	var flash_lead: float = data.get_skill_float("shield_cleave_270", "flash_lead", 0.30)
	var ld: float = data.get_skill_float("shield_cleave_270", "lunge_dur", 0.18)
	var c2: float = data.get_skill_float("shield_cleave_270", "charge_2", 0.37)
	var c3: float = data.get_skill_float("shield_cleave_270", "charge_3", 0.37)
	var t_h1: float = w1 + ld            # 2.00
	var t_l2: float = t_h1 + c2          # 2.37
	var t_h2: float = t_l2 + ld          # 2.55
	var t_l3: float = t_h2 + c3          # 2.92
	var t_h3: float = t_l3 + ld          # 3.10

	if _action_timer < w1:
		_s2_phase = "windup1"
		if not _s2_flash_fired and _action_timer >= w1 - flash_lead:
			_s2_flash_fired = true
			var gp: Vector3 = global_position + _facing_dir * (collision_radius + 0.38) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
			CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, gp, _facing_dir)
			CombatJuice.spawn_parry_timing_ring(gp, flash_lead + ld, Color(1.0, 0.95, 0.25, 1.0), 1.35)
		_move_with_velocity(_compute_knockback_velocity())
		return

	if _action_timer < t_h1:
		if _s2_phase != "lunge1":
			_s2_phase = "lunge1"
			_begin_shield_m2_lunge()
		_step_shield_m2_lunge(delta)
		return

	_clear_shield_m2_cleave_telegraph()
	if (_s2_hit_mask & (1 << 1)) == 0:
		_fire_shield_m2_hit(1)
		if _active_action_name != "shield_cleave_270":
			return # 被 PARRY 中斷
		var gp2: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
		CombatJuice.spawn_parry_timing_ring(gp2, c2 + ld, Color(1.0, 0.90, 0.20, 0.96), 1.25)

	if _action_timer < t_l2:
		_s2_phase = "charge2"
		_move_with_velocity(_compute_knockback_velocity())
		return

	if _action_timer < t_h2:
		if _s2_phase != "lunge2":
			_s2_phase = "lunge2"
			_begin_shield_m2_lunge()
		_step_shield_m2_lunge(delta)
		return

	if (_s2_hit_mask & (1 << 2)) == 0:
		_fire_shield_m2_hit(2)
		if _active_action_name != "shield_cleave_270":
			return # 被 PARRY 中斷
		var gp3: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
		CombatJuice.spawn_parry_timing_ring(gp3, c3 + ld, Color(1.0, 0.90, 0.20, 0.96), 1.25)

	if _action_timer < t_l3:
		_s2_phase = "charge3"
		_move_with_velocity(_compute_knockback_velocity())
		return

	if _action_timer < t_h3:
		if _s2_phase != "lunge3":
			_s2_phase = "lunge3"
			_begin_shield_m2_lunge()
		_step_shield_m2_lunge(delta)
		return

	if (_s2_hit_mask & (1 << 3)) == 0:
		_fire_shield_m2_hit(3)
		if _active_action_name != "shield_cleave_270":
			return # 被 PARRY 中斷

	_s2_phase = "recovery"
	_move_with_velocity(_compute_knockback_velocity())
	if _action_timer >= _action_total:
		_skill_cooldowns["shield_cleave_270"] = data.get_skill_float("shield_cleave_270", "cd", 6.0)
		_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_cleave_270", "shared_lock", 2.5))
		_finish_current_action(false)


# --- Mode 3：shield_heavy_slam（前方圓形地面 AOE，r=2.4m offset=1.8m，2.50s 判定，總長 4.00s，不可格擋／PARRY） ---
func _start_shield_v2_m3(target: Node3D) -> void:
	_active_action_name = "shield_heavy_slam"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("shield_heavy_slam", "windup", 2.50)
	_action_total = data.get_skill_float("shield_heavy_slam", "total", 4.00)
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_facing_dir = _action_dir
	var offset: float = data.get_skill_float("shield_heavy_slam", "center_offset", 1.8)
	var radius: float = data.get_skill_float("shield_heavy_slam", "radius", 2.4)
	_s3_center = ArenaManager.clamp_to_arena_oval(global_position + _action_dir * offset, 0.5)
	_s3_aoe_id = GroundAoeWarning._next_aoe_id
	GroundAoeWarning._next_aoe_id += 1
	if ArenaManager.is_stage_telemetry_active():
		if _is_corrupt_shield_v2():
			ArenaManager.stage_telemetry.record_corrupt_shield_m3_cast()
		else:
			ArenaManager.stage_telemetry.record_shield_m3_cast()
	_spawn_shield_v2_m3_telegraph(_s3_center, radius)
	GameEvents.ground_aoe_spawned.emit(_s3_aoe_id, _s3_center, radius, data.faction)
	_play_sprite_anim(&"skill_heavy_slam")


func _spawn_shield_v2_m3_telegraph(center: Vector3, radius: float) -> void:
	_clear_shield_v2_m3_telegraph()
	if get_tree() == null or get_tree().current_scene == null:
		return
	var tex: Texture2D = load("res://assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.name = "ShieldHeavySlamTelegraph"
	sp.texture = tex
	sp.hframes = 8
	sp.vframes = 1
	sp.frame = 0
	var fw: float = maxf(1.0, float(tex.get_width()) / 8.0)
	sp.pixel_size = (radius * 2.0) / fw
	sp.axis = Vector3.AXIS_Y
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = 42
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.modulate = Color(1.15, 0.35, 0.35, 0.88)
	sp.add_to_group("arena_transient_fx")
	get_tree().current_scene.add_child(sp)
	sp.global_position = Vector3(center.x, 0.06, center.z)
	_s3_telegraph_sprite = sp


# SHIELD-01-HF2：順劈斬 270° 地面預警（正式美術 vfx_cleave_270_telegraph_yellow_1x10，512px 10f @20fps，正面朝 +X）
var _s2_cleave_telegraph: Sprite3D = null
const CLEAVE_TELEGRAPH_TICKS: Array[int] = [3, 3, 4, 3, 3, 4, 4, 2, 2, 2] # 每 tick 0.05s，合計 30 ticks = 1.50s

func _spawn_shield_m2_cleave_telegraph(radius: float) -> void:
	_clear_shield_m2_cleave_telegraph()
	if get_tree() == null:
		return
	# --script 驗收時 current_scene 為 null，退回掛在 root（遊戲中仍掛 current_scene）
	var fx_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var tex: Texture2D = load("res://assets/vfx/specials/vfx_cleave_270_telegraph_yellow_1x10.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.name = "ShieldCleave270Telegraph"
	sp.texture = tex
	sp.hframes = 10
	sp.vframes = 1
	sp.frame = 0
	var fw: float = maxf(1.0, float(tex.get_width()) / 10.0)
	# 美術 manifest：扇形可見半徑 236px（512px 格）
	sp.pixel_size = radius / (fw * 236.0 / 512.0)
	sp.axis = Vector3.AXIS_Y
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = -3 # 單位（>=0）下面、腐化光環（-6）上面
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.add_to_group("arena_transient_fx")
	fx_parent.add_child(sp)
	sp.global_position = Vector3(global_position.x, 0.07, global_position.z)
	_s2_cleave_telegraph = sp
	_update_shield_m2_cleave_telegraph()


func _update_shield_m2_cleave_telegraph() -> void:
	if _s2_cleave_telegraph == null or not is_instance_valid(_s2_cleave_telegraph):
		return
	_s2_cleave_telegraph.global_position = Vector3(global_position.x, 0.07, global_position.z)
	var d: Vector3 = _action_dir
	if d.length_squared() < 0.0001:
		d = _facing_dir
	# Sprite3D AXIS_Y 的貼圖 +X 為本地 +X；繞 Y 旋轉後對齊 _action_dir
	_s2_cleave_telegraph.rotation = Vector3(0.0, atan2(-d.z, d.x), 0.0)
	var w1: float = data.get_skill_float("shield_cleave_270", "windup_1", 1.82)
	var ld: float = data.get_skill_float("shield_cleave_270", "lunge_dur", 0.18)
	var total: float = maxf(0.01, w1 + ld)
	var t: float = maxf(0.0, _action_timer)
	# f7–f9 固定是命中前最後 0.30s 的閃爍；f0–f6 漸滿，前搖較長時（腐化盾兵）停在 f6
	var flash_start: float = maxf(0.0, total - 0.30)
	if t >= flash_start:
		var ft: float = t - flash_start
		var fr: int = 9
		for i in range(7, 10):
			var dur: float = float(CLEAVE_TELEGRAPH_TICKS[i]) / 20.0
			if ft < dur:
				fr = i
				break
			ft -= dur
		_s2_cleave_telegraph.frame = fr
		return
	var scale_t: float = 1.0 if flash_start >= 1.20 else flash_start / 1.20
	var acc: float = 0.0
	for i in range(7):
		acc += float(CLEAVE_TELEGRAPH_TICKS[i]) / 20.0 * scale_t
		if t < acc:
			_s2_cleave_telegraph.frame = i
			return
	_s2_cleave_telegraph.frame = 6


func _clear_shield_m2_cleave_telegraph() -> void:
	if _s2_cleave_telegraph != null and is_instance_valid(_s2_cleave_telegraph):
		_s2_cleave_telegraph.queue_free()
	_s2_cleave_telegraph = null


func _clear_shield_v2_m3_telegraph() -> void:
	if _s3_telegraph_sprite != null and is_instance_valid(_s3_telegraph_sprite):
		_s3_telegraph_sprite.queue_free()
	_s3_telegraph_sprite = null


func _tick_shield_v2_m3(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired:
		if _s3_telegraph_sprite != null and is_instance_valid(_s3_telegraph_sprite):
			var frac: float = clampf(_action_timer / maxf(0.01, _action_windup), 0.0, 0.999)
			_s3_telegraph_sprite.frame = clampi(int(frac * 8.0), 0, 7)
		if _action_timer >= _action_windup:
			_action_fired = true
			_shield_v2_last_hit_times["m3"] = _action_timer
			_clear_shield_v2_m3_telegraph()
			var radius: float = data.get_skill_float("shield_heavy_slam", "radius", 2.4)
			var mult: float = data.get_skill_float("shield_heavy_slam", "mult", _shield_default_mult("m3"))
			var stun_m: float = data.get_skill_float("shield_heavy_slam", "stun_mult", 2.2)
			var kb: float = data.get_skill_float("shield_heavy_slam", "kb", 4.5)
			var stag_np: float = data.get_skill_float("shield_heavy_slam", "stagger_non_player", 0.50)
			var dmg: float = _get_effective_damage() * mult
			CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_shield_bash_impact_1x6.png", _s3_center + Vector3(0.0, 0.50, 0.0), 6, 18.0, 0.015, _action_dir)
			for t3 in _collect_hostile_targets():
				var tr: float = float(t3.get("collision_radius")) if t3.get("collision_radius") != null else 0.45
				var d_xz: float = Vector2(t3.global_position.x - _s3_center.x, t3.global_position.z - _s3_center.z).length() - tr
				if d_xz > radius:
					continue
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.GROUND_AOE, dmg, stun_m, true, kb, Vector3.ZERO, _s3_aoe_id)
				pkt.is_unblockable = true
				pkt.set_source_position(_s3_center)
				if t3.has_method("receive_damage"):
					t3.call("receive_damage", pkt)
				if (not is_instance_valid(ArenaManager.hero) or t3 != ArenaManager.hero) and t3.has_method("apply_light_stagger"):
					t3.call("apply_light_stagger", stag_np)
	if _action_timer >= _action_total:
		_skill_cooldowns["shield_heavy_slam"] = data.get_skill_float("shield_heavy_slam", "cd", 7.0)
		_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_heavy_slam", "shared_lock", 2.5))
		_finish_current_action(false)


func _deliver_shield_sector_hit(mult: float, stun_m: float, kb: float, radius: float, half_angle_deg: float) -> void:
	var dmg: float = _get_effective_damage() * mult
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	for t3 in _collect_hostile_targets():
		if _compute_net_distance(t3) > radius:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if half_angle_deg < 179.0 and to_t.length_squared() > 0.0001 and _action_dir.dot(to_t.normalized()) < cos_lim:
			continue
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
		pkt.set_source_position(global_position)
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)
		# 若本次命中被主角 PARRY 中斷連擊，立刻停止後續目標掃描
		if _active_action_name.is_empty():
			return


# --- 舉盾 raise_shield_v2（持續 4.0s、210° 嘲諷、正面 -80% / 0% 暈眩、背擊 12% 破盾、自然結束爆盾擊波） ---
func _start_raise_shield_v2() -> void:
	if is_dead or _shield_v2_guard_active:
		return
	_shield_v2_guard_active = true
	_shield_v2_guard_timer = data.get_skill_float("raise_shield_v2", "duration", 4.0)
	_shield_v2_raw_taken = 0.0
	_shield_v2_back_dmg = 0.0
	_shield_v2_front_dmg = 0.0
	_shield_v2_taunted_units.clear()
	_shield_v2_barrier_anim_t = 0.0
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_shield_raise_cast()
	_play_sprite_anim(&"skill_shield_raise")
	_spawn_shield_v2_barrier_vfx()

	# 嘲諷前方 210°（±105°）、5.5m 內敵對小兵（排除 Boss 與主角；狼撲擊前搖／空中在 apply_taunt 免疫）
	var tr: float = data.get_skill_float("raise_shield_v2", "taunt_radius", 5.5)
	var tha: float = data.get_skill_float("raise_shield_v2", "taunt_half_angle_deg", 105.0)
	var tdur: float = data.get_skill_float("raise_shield_v2", "taunt_duration", 4.0)
	var cos_lim: float = cos(deg_to_rad(tha))
	for t3 in _collect_hostile_targets():
		if is_instance_valid(ArenaManager.hero) and t3 == ArenaManager.hero:
			continue
		var tud: Variant = t3.get("data")
		if tud is UnitData and (tud as UnitData).is_boss:
			continue
		if _compute_net_distance(t3) > tr:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if to_t.length_squared() > 0.0001 and _facing_dir.dot(to_t.normalized()) < cos_lim:
			continue
		if t3.has_method("apply_taunt"):
			t3.call("apply_taunt", self, tdur)
			if t3.get("forced_taunt_target") == self:
				_shield_v2_taunted_units.append(t3)


func _spawn_shield_v2_barrier_vfx() -> void:
	_clear_shield_v2_barrier_vfx()
	var tex: Texture2D = load("res://assets/vfx/gapfill/minion_ally_shield_guard_barrier_loop_1x6.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.name = "ShieldV2GuardBarrier"
	sp.texture = tex
	sp.hframes = 6
	sp.vframes = 1
	sp.frame = 0
	sp.pixel_size = 0.0085
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.transparent = true
	sp.no_depth_test = true
	sp.render_priority = 45
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_enemy_human_override:
		sp.modulate = Color(1.25, 0.45, 0.72, 0.90)
	add_child(sp)
	sp.position = Vector3(_facing_dir.x * 0.48, data.collision_height * 0.50, _facing_dir.z * 0.48)
	_shield_v2_barrier_sprite = sp


func _clear_shield_v2_barrier_vfx() -> void:
	if _shield_v2_barrier_sprite != null and is_instance_valid(_shield_v2_barrier_sprite):
		_shield_v2_barrier_sprite.queue_free()
	_shield_v2_barrier_sprite = null


func _clear_shield_v2_taunts() -> void:
	for u in _shield_v2_taunted_units:
		if u != null and is_instance_valid(u) and u.has_method("clear_taunt_if_matches"):
			u.call("clear_taunt_if_matches", self)
	_shield_v2_taunted_units.clear()


func _tick_shield_v2_guard(delta: float) -> void:
	_shield_v2_guard_timer -= delta
	_shield_v2_barrier_anim_t += delta
	if _shield_v2_barrier_sprite != null and is_instance_valid(_shield_v2_barrier_sprite):
		_shield_v2_barrier_sprite.frame = int(_shield_v2_barrier_anim_t * 10.0) % 6
		_shield_v2_barrier_sprite.position = Vector3(_facing_dir.x * 0.48, data.collision_height * 0.50, _facing_dir.z * 0.48)
		_shield_v2_barrier_sprite.flip_h = _facing_dir.x < -0.01
	if _shield_v2_guard_timer <= 0.0 and not is_dead:
		_end_shield_v2_guard_with_wave()


func _end_shield_v2_guard_with_wave() -> void:
	if not _shield_v2_guard_active or is_dead:
		return
	var raw_acc: float = _shield_v2_raw_taken
	_shield_v2_guard_active = false
	_shield_v2_guard_timer = 0.0
	_shield_v2_raw_taken = 0.0
	_clear_shield_v2_barrier_vfx()
	_clear_shield_v2_taunts()
	# 結束起算 10.0s CD，不觸發 2.5s 共用鎖
	_skill_cooldowns["raise_shield_v2"] = data.get_skill_float("raise_shield_v2", "cd", 10.0)
	_shield_v2_last_hit_times["wave"] = data.get_skill_float("raise_shield_v2", "duration", 4.0)

	# v3.4：raise_shield_v2 盾擊波改為純固定 18.0（不乘 _get_effective_damage、不吸收承傷轉化）
	var wave_dmg: float = data.get_skill_float("raise_shield_v2", "wave_min_dmg", 18.0)
	var wr: float = data.get_skill_float("raise_shield_v2", "wave_radius", 4.0)
	var wha: float = data.get_skill_float("raise_shield_v2", "wave_half_angle_deg", 105.0)
	var wkb: float = data.get_skill_float("raise_shield_v2", "wave_kb", 2.5)
	var wstun: float = data.get_skill_float("raise_shield_v2", "wave_stun_mult", 1.2)
	var wstag: float = data.get_skill_float("raise_shield_v2", "wave_stagger_non_player", 0.35)
	var cos_lim: float = cos(deg_to_rad(wha))

	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_shield_bash_impact_1x6.png", global_position + _facing_dir * 1.15 + Vector3(0.0, 0.90, 0.0), 6, 18.0, 0.015, _facing_dir)
	for t3 in _collect_hostile_targets():
		if _compute_net_distance(t3) > wr:
			continue
		var to_t := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if to_t.length_squared() > 0.0001 and _facing_dir.dot(to_t.normalized()) < cos_lim:
			continue
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, wave_dmg, wstun, true, wkb)
		pkt.set_source_position(global_position)
		var dealt: float = 0.0
		if t3.has_method("receive_damage"):
			dealt = float(t3.call("receive_damage", pkt))
		if (not is_instance_valid(ArenaManager.hero) or t3 != ArenaManager.hero) and t3.has_method("apply_light_stagger"):
			t3.call("apply_light_stagger", wstag)
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_shield_wave_hit(dealt)


func _break_shield_v2_guard() -> void:
	if not _shield_v2_guard_active:
		return
	_shield_v2_guard_active = false
	_shield_v2_guard_timer = 0.0
	_shield_v2_raw_taken = 0.0
	_shield_v2_back_dmg = 0.0
	_shield_v2_front_dmg = 0.0
	_clear_shield_v2_barrier_vfx()
	_clear_shield_v2_taunts()
	var stag: float = data.get_skill_float("raise_shield_v2", "break_stagger", 1.5)
	var vuln: float = data.get_skill_float("raise_shield_v2", "break_vuln", 0.25)
	_counter_stagger_timer = maxf(_counter_stagger_timer, stag)
	_shield_vuln_timer = maxf(_shield_vuln_timer, stag)
	_shield_vuln_bonus = maxf(_shield_vuln_bonus, vuln)
	_skill_cooldowns["raise_shield_v2"] = data.get_skill_float("raise_shield_v2", "cd", 10.0)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_shield_guard_break()
	GameEvents.counter_triggered.emit("破盾!", global_position + Vector3(0.0, data.collision_height + 0.5, 0.0))


func _cancel_shield_v2_guard_on_death() -> void:
	if not _shield_v2_guard_active:
		_clear_shield_v2_barrier_vfx()
		_clear_shield_v2_taunts()
		return
	_shield_v2_guard_active = false
	_shield_v2_guard_timer = 0.0
	_shield_v2_raw_taken = 0.0
	_clear_shield_v2_barrier_vfx()
	_clear_shield_v2_taunts()
	if data != null and data.skills.has("raise_shield_v2"):
		_skill_cooldowns["raise_shield_v2"] = data.get_skill_float("raise_shield_v2", "cd", 10.0)

# ==============================================================================
# SHIELD-02：腐化盾兵（enemy_shield）MH AI、腐化舉盾 raise_shield 與腐化衝鋒 shield_slam
# - 與人類盾兵共用 M1/M2/M3 時間軸與判定架構
# ==============================================================================

func _count_hostile_minions_in_radius_360(radius: float) -> int:
	if data == null or get_tree() == null:
		return 0
	var hostile_group: String = "ally_units" if data.faction == "enemy" else "enemy_units"
	var count: int = 0
	for node in get_tree().get_nodes_in_group(hostile_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var ud: Variant = node.get("data")
		if ud != null and bool(ud.get("is_boss")):
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
		if d <= radius:
			count += 1
	return count


func _can_raise_corrupt_shield() -> bool:
	if _cs_guard_active or not _skill_ready("raise_shield"):
		return false
	var r: float = data.get_skill_float("raise_shield", "taunt_radius", 5.5)
	var min_n: int = int(data.get_skill_float("raise_shield", "taunt_min_enemies", 2.0))
	return _count_hostile_minions_in_radius_360(r) >= min_n


func _tick_corrupt_shield_ai(delta: float, tgt: Node3D) -> void:
	# v3.4：shield_leap 最高優先，立刻中斷舉盾／M1~M3 插隊，不進也不受限於 2.5s 共用鎖
	if _skill_ready("shield_leap"):
		var leap_tgt: Node3D = _pick_hostile_flanker(
			data.get_skill_float("shield_leap", "min_range", 0.5),
			data.get_skill_float("shield_leap", "max_range", 7.0)
		)
		if leap_tgt != null:
			if _cs_guard_active:
				_break_corrupt_shield_guard()
			_s2_pending_action = ""
			_s2_turn_timer = 0.0
			_start_shield_leap_action(leap_tgt)
			return

	var net_dist: float = _compute_net_distance(tgt)
	var dec_range: float = data.decision_range if data.decision_range > 0.0 else 3.5

	# 舉盾期間：禁止 M1/M2/M3 與 shield_slam，移速 0.5x 面向敵人推進
	if _cs_guard_active:
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		if net_dist > data.attack_range:
			_navigate_toward(tgt.global_position, 1.0)
		else:
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
		return

	# 轉向／接近執行中的待發出招
	if not _s2_pending_action.is_empty():
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		var ang: float = _angle_to_target_deg(tgt)
		if _s2_pending_action == "m1":
			if net_dist > 1.9:
				_navigate_toward(tgt.global_position, 1.0)
				_s2_turn_timer += delta
				if _s2_turn_timer >= 1.2:
					_s2_pending_action = ""
					_s2_turn_timer = 0.0
				return
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m1(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return
		elif _s2_pending_action == "m2":
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m2(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return
		elif _s2_pending_action == "m3":
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_shield_v2_m3(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return
		elif _s2_pending_action == "slam":
			_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)
			if ang <= 25.0:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
				_start_corrupt_shield_slam(tgt)
				return
			_s2_turn_timer += delta
			if _s2_turn_timer >= 0.45:
				_s2_pending_action = ""
				_s2_turn_timer = 0.0
			return

	# dist > 5.0m：追擊
	if net_dist > 5.0:
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		_navigate_toward(tgt.global_position, 1.0)
		return

	var locked: bool = _shield_shared_lock_timer > 0.0
	var ang_deg: float = _angle_to_target_deg(tgt)

	# 3.5 < dist <= 5.0：shield_slam 優先（CD 好且非共用鎖）；其次 raise_shield；都不行就追擊
	if net_dist > dec_range:
		if (not locked) and (not _is_mire_locked()) and _skill_ready("shield_slam"):
			if shield_v2_record_decisions:
				_shield_v2_decision_log.append("slam")
			if ang_deg > 25.0:
				_s2_pending_action = "slam"
				_s2_turn_timer = 0.0
			else:
				_start_corrupt_shield_slam(tgt)
			return
		if _can_raise_corrupt_shield():
			if shield_v2_record_decisions:
				_shield_v2_decision_log.append("raise")
			_start_corrupt_raise_shield()
			return
		_rotate_facing_toward(_dir_to(tgt), 360.0 * delta)
		_navigate_toward(tgt.global_position, 1.0)
		return

	# dist <= 3.5m：MH 情境權重抽籤
	var m2_ok: bool = (not locked) and _skill_ready("shield_cleave_270")
	var m3_ok: bool = (not locked) and _skill_ready("shield_heavy_slam")
	var can_raise: bool = _can_raise_corrupt_shield()

	var acts: Array[String] = []
	var weights: Array[float] = []
	var total_w: float = 0.0

	if can_raise:
		acts.append("raise")
		weights.append(35.0)
		total_w += 35.0

	if net_dist <= 1.9 and ang_deg <= 60.0:
		# A 區
		acts.append("m1")
		weights.append(45.0)
		total_w += 45.0
		if m2_ok:
			acts.append("m2")
			weights.append(35.0)
			total_w += 35.0
		if m3_ok:
			acts.append("m3")
			weights.append(20.0)
			total_w += 20.0
	elif net_dist <= 1.9:
		# B 區
		if m2_ok:
			acts.append("m2")
			weights.append(60.0)
			total_w += 60.0
		acts.append("m1")
		weights.append(40.0)
		total_w += 40.0
	else:
		# C 區（1.9 < dist <= 3.5）
		if m3_ok:
			acts.append("m3")
			weights.append(50.0)
			total_w += 50.0
		if m2_ok:
			acts.append("m2")
			weights.append(30.0)
			total_w += 30.0
		acts.append("m1")
		weights.append(20.0)
		total_w += 20.0

	var chosen: String = "m1"
	if total_w > 0.0:
		var roll: float = randf() * total_w
		var acc: float = 0.0
		for i in range(acts.size()):
			acc += weights[i]
			if roll <= acc:
				chosen = acts[i]
				break

	if shield_v2_record_decisions:
		_shield_v2_decision_log.append(chosen)
		if m2_ok:
			_shield_v2_m2_avail_decisions += 1
			if chosen == "m2":
				_shield_v2_m2_picked_when_avail += 1

	match chosen:
		"raise":
			_start_corrupt_raise_shield()
		"m1":
			if net_dist <= 1.9 and ang_deg <= 60.0:
				_start_shield_v2_m1(tgt)
			else:
				_s2_pending_action = "m1"
				_s2_turn_timer = 0.0
		"m2":
			if ang_deg > 135.0:
				_s2_pending_action = "m2"
				_s2_turn_timer = 0.0
			else:
				_start_shield_v2_m2(tgt)
		"m3":
			if ang_deg > 60.0:
				_s2_pending_action = "m3"
				_s2_turn_timer = 0.0
			else:
				_start_shield_v2_m3(tgt)


# --- 腐化舉盾 raise_shield（4.0s、360° -60% DR、0% 累暈、累積 144 破盾、疊層 +10%/層上限 5 層 6s、CD 12s 無共用鎖） ---
func _start_corrupt_raise_shield() -> void:
	if is_dead or _cs_guard_active:
		return
	_cs_guard_active = true
	_cs_guard_timer = data.get_skill_float("raise_shield", "duration", 4.0)
	_shield_guard_timer = _cs_guard_timer
	_cs_guard_raw_cumul = 0.0
	_cs_taunted_units.clear()
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_corrupt_shield_raise_cast()
	_spawn_corrupt_shield_barrier_vfx()

	# 嘲諷 360° / 5.5m 內敵對小兵 4.0s（排除 Boss 與主角；狼撲擊前搖／空中由 apply_taunt 免疫）
	var t_radius: float = data.get_skill_float("raise_shield", "taunt_radius", 5.5)
	var t_dur: float = data.get_skill_float("raise_shield", "taunt_duration", 4.0)
	var hostile_group: String = "ally_units" if data.faction == "enemy" else "enemy_units"
	for node in get_tree().get_nodes_in_group(hostile_group):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var ud: Variant = node.get("data")
		if ud != null and bool(ud.get("is_boss")):
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
		if d > t_radius:
			continue
		if n3.has_method("apply_taunt"):
			n3.call("apply_taunt", self, t_dur)
			if n3.get("forced_taunt_target") == self:
				_cs_taunted_units.append(n3)


func _spawn_corrupt_shield_barrier_vfx() -> void:
	_clear_corrupt_shield_barrier_vfx()
	var tex: Texture2D = load("res://assets/vfx/gapfill/minion_enemy_shield_guard_barrier_loop_1x6.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.hframes = 6
	sp.vframes = 1
	sp.frame = 0
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.shaded = false
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var fh: float = maxf(1.0, float(tex.get_height()))
	sp.pixel_size = (data.collision_height * special_visual_scale * 1.18) / fh
	sp.position = Vector3(0.0, data.collision_height * special_visual_scale * 0.50, 0.0)
	sp.modulate = Color(1.0, 1.0, 1.0, 0.90)
	sp.render_priority = 12
	add_child(sp)
	_cs_barrier_sprite = sp
	_cs_barrier_anim_t = 0.0


func _clear_corrupt_shield_barrier_vfx() -> void:
	if _cs_barrier_sprite != null and is_instance_valid(_cs_barrier_sprite):
		_cs_barrier_sprite.queue_free()
	_cs_barrier_sprite = null


func _clear_corrupt_shield_taunts() -> void:
	for node in _cs_taunted_units:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			if node.get("forced_taunt_target") == self:
				node.set("forced_taunt_target", null)
				node.set("taunt_timer", 0.0)
	_cs_taunted_units.clear()


func _tick_corrupt_shield_guard(delta: float) -> void:
	if _cs_barrier_sprite != null and is_instance_valid(_cs_barrier_sprite):
		_cs_barrier_anim_t += delta
		_cs_barrier_sprite.frame = int(_cs_barrier_anim_t * 10.0) % 6
	_cs_guard_timer -= delta
	_shield_guard_timer = maxf(0.0, _cs_guard_timer)
	if _cs_guard_timer <= 0.0:
		# 自然結束：進入 12s CD（不觸發共用鎖），保留目前光環強化層數與 6s 餘威期
		_cs_guard_active = false
		_cs_guard_timer = 0.0
		_shield_guard_timer = 0.0
		_clear_corrupt_shield_barrier_vfx()
		_skill_cooldowns["raise_shield"] = data.get_skill_float("raise_shield", "cd", 12.0)


func _break_corrupt_shield_guard() -> void:
	if not _cs_guard_active:
		return
	_cs_guard_active = false
	_cs_guard_timer = 0.0
	_shield_guard_timer = 0.0
	_cs_guard_raw_cumul = 0.0
	_cs_aura_stacks = 0
	_cs_aura_stack_timer = 0.0
	_clear_corrupt_shield_barrier_vfx()
	_clear_corrupt_shield_taunts()
	_skill_cooldowns["raise_shield"] = data.get_skill_float("raise_shield", "cd", 12.0)
	var b_stag: float = data.get_skill_float("raise_shield", "break_stagger", 1.5)
	var b_vuln: float = data.get_skill_float("raise_shield", "break_vuln", 0.25)
	_counter_stagger_timer = maxf(_counter_stagger_timer, b_stag)
	_shield_vuln_timer = maxf(_shield_vuln_timer, b_stag)
	_shield_vuln_bonus = maxf(_shield_vuln_bonus, b_vuln)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_corrupt_shield_guard_break()
	GameEvents.counter_triggered.emit("GUARD BREAK!", global_position + Vector3(0.0, data.collision_height + 0.55, 0.0))


func _cancel_corrupt_shield_on_death() -> void:
	if _cs_guard_active:
		_cs_guard_active = false
		_cs_guard_timer = 0.0
		_shield_guard_timer = 0.0
		_skill_cooldowns["raise_shield"] = data.get_skill_float("raise_shield", "cd", 12.0)
	_cs_guard_raw_cumul = 0.0
	_cs_aura_stacks = 0
	_cs_aura_stack_timer = 0.0
	_clear_corrupt_shield_barrier_vfx()
	_clear_corrupt_shield_taunts()


# --- 腐化衝鋒 shield_slam（0.30s 霸體前搖 → 9.5 m/s 衝鋒最長 5.0m → 撞首敵／撞牆／滿距放 210°/3.2m 震擊波） ---
func _start_corrupt_shield_slam(target: Node3D) -> void:
	if _is_mire_locked():
		return
	_active_action_name = "shield_slam"
	_cs_slam_phase = "windup"
	_cs_slam_traveled = 0.0
	_action_timer = 0.0
	_action_windup = data.get_skill_float("shield_slam", "windup", 0.30)
	_action_total = _action_windup + 1.5
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.LEFT if data.faction == "enemy" else Vector3.RIGHT
	_facing_dir = _action_dir
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_corrupt_shield_slam_cast()
	var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
	CombatJuice.spawn_parry_timing_ring(glint_pos, _action_windup, Color(1.0, 0.90, 0.20, 0.96), 1.35)
	_play_sprite_anim(&"skill_shield_slam")


func _tick_corrupt_shield_slam(delta: float) -> void:
	if _cs_slam_phase == "windup":
		_move_with_velocity(_compute_knockback_velocity())
		if _action_timer >= _action_windup:
			_cs_slam_phase = "dash"
		return
	if _cs_slam_phase == "dash":
		var dash_spd: float = data.get_skill_float("shield_slam", "dash_speed", 9.5)
		var max_dist: float = data.get_skill_float("shield_slam", "dash_dist", 5.0)
		var step: float = minf(dash_spd * delta, maxf(0.0, max_dist - _cs_slam_traveled))
		var prev_pos: Vector3 = global_position
		# 撞到友軍直接穿過：衝鋒期間僅保留場地牆（Layer 1）碰撞，排除地板法線，敵人命中以顯式距離檢測
		collision_mask = 1
		velocity = Vector3(_action_dir.x * dash_spd, 0.0, _action_dir.z * dash_spd)
		move_and_slide()
		var moved: float = Vector2(global_position.x - prev_pos.x, global_position.z - prev_pos.z).length()
		_cs_slam_traveled += moved
		var hit_wall: bool = (Vector2(global_position.x, global_position.z).length() >= 19.3) or (step > 0.02 and moved < step * 0.25)
		if not hit_wall:
			for ci in range(get_slide_collision_count()):
				var col: KinematicCollision3D = get_slide_collision(ci)
				if col != null and absf(col.get_normal().y) < 0.5:
					hit_wall = true
					break
		var hit_hostile: bool = _check_corrupt_slam_hit_hostile()
		if hit_hostile or hit_wall or _cs_slam_traveled >= max_dist - 0.01:
			_fire_corrupt_shield_slam_wave()
			_skill_cooldowns["shield_slam"] = data.get_skill_float("shield_slam", "cd", 12.0)
			_shield_shared_lock_timer = maxf(_shield_shared_lock_timer, data.get_skill_float("shield_slam", "shared_lock", 2.5))
			_finish_current_action(false)


func _check_corrupt_slam_hit_hostile() -> bool:
	var hostile_group: String = "ally_units" if data.faction == "enemy" else "enemy_units"
	var cands: Array[Node] = get_tree().get_nodes_in_group(hostile_group)
	if data.faction == "enemy" and ArenaManager.hero != null and is_instance_valid(ArenaManager.hero):
		cands.append(ArenaManager.hero)
	for node in cands:
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var tr: float = float(n3.get("collision_radius")) if n3.get("collision_radius") != null else 0.45
		var d: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
		if d <= collision_radius + tr + 0.35:
			return true
	return false


func _fire_corrupt_shield_slam_wave() -> void:
	if is_dead:
		return
	_action_fired = true
	_shield_v2_last_hit_times["slam"] = _action_timer
	var mult: float = data.get_skill_float("shield_slam", "mult", 2.0)
	var kb: float = data.get_skill_float("shield_slam", "kb", 2.5)
	var stun_m: float = data.get_skill_float("shield_slam", "stun_mult", 1.5)
	var w_radius: float = data.get_skill_float("shield_slam", "wave_radius", 3.2)
	var w_half_deg: float = data.get_skill_float("shield_slam", "wave_half_angle_deg", 105.0)
	var w_stag: float = data.get_skill_float("shield_slam", "stagger_non_player", 0.40)
	var dmg: float = _get_effective_damage() * mult
	var cos_lim: float = cos(deg_to_rad(w_half_deg))

	var vpos: Vector3 = global_position + _action_dir * 0.9 + Vector3(0.0, data.collision_height * special_visual_scale * 0.45, 0.0)
	# ART-SP-80：腐化盾兵衝鋒震擊波（256px, 10f @ 20fps，紫體黃緣可格擋，取代 vfx_shield_bash_impact_1x6）
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_corrupt_shield_slam_wave_1x10.png", vpos, 10, 20.0, 0.016, _action_dir)

	var hostile_group: String = "ally_units" if data.faction == "enemy" else "enemy_units"
	var cands: Array[Node] = get_tree().get_nodes_in_group(hostile_group)
	if data.faction == "enemy" and ArenaManager.hero != null and is_instance_valid(ArenaManager.hero):
		cands.append(ArenaManager.hero)
	for node in cands:
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var delta_v := Vector3(n3.global_position.x - global_position.x, 0.0, n3.global_position.z - global_position.z)
		var dist: float = delta_v.length()
		if dist > w_radius:
			continue
		if dist > 0.05 and _action_dir.dot(delta_v / dist) < cos_lim:
			continue
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
		pkt.set_source_position(global_position)
		if n3.has_method("receive_damage"):
			var dealt: float = float(n3.call("receive_damage", pkt))
			if dealt > 0.0:
				if ArenaManager.is_stage_telemetry_active():
					ArenaManager.stage_telemetry.record_corrupt_shield_slam_wave_hit()
				if n3 != ArenaManager.hero and n3.has_method("apply_light_stagger"):
					n3.call("apply_light_stagger", w_stag)


# ==============================================================================
# MAGE-01：腐化術士（enemy_mage）完整重做
# - corrupt_bolt / corrupt_burst / corrupt_blink / corrupt_mire / corrupt_dot
# - 零友傷；不規則停頓沿用 mob_post_attack_pause + mob_attack_cd_jitter_max
# ==============================================================================

func _is_mage_v2() -> bool:
	return data != null and data.unit_id == "enemy_mage" and data.skills.has("corrupt_bolt")


func _is_mage_burst_super_armor() -> bool:
	return _active_action_name == "corrupt_burst" and not _action_fired


func _is_mire_locked() -> bool:
	# CAVALRY-02：騎兵（含敵方人類騎兵，unit_id 同為 ally_cavalry）不再被泥沼封鎖移動或技能，改由 StatusManager 施加 50% 移速緩速
	if data != null and data.unit_id == "ally_cavalry":
		return false
	return is_instance_valid(status_manager) and status_manager.is_movement_skill_locked()


func _is_target_tank(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if is_instance_valid(ArenaManager.hero) and node == ArenaManager.hero:
		return false
	var ud: Variant = node.get("data")
	if ud is UnitData:
		return (not (ud as UnitData).is_boss) and bool((ud as UnitData).is_tank)
	return false


func _acquire_mage_v2_target() -> Node3D:
	var hostiles: Array[Node3D] = _collect_hostile_targets()
	var best_tank: Node3D = null
	var best_tank_dist: float = INF
	var best_any: Node3D = null
	var best_any_dist: float = INF
	var rng: float = data.attack_range if data != null else 8.5
	for t3 in hostiles:
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d < best_any_dist:
			best_any_dist = d
			best_any = t3
		if d <= rng and _is_target_tank(t3) and d < best_tank_dist:
			best_tank_dist = d
			best_tank = t3
	return best_tank if best_tank != null else best_any


## MAGE-02：corrupt_burst 優先鎖定射程內存活的 is_tank 敵方，否則退回原目標
func _pick_mage_burst_target(fallback: Node3D) -> Node3D:
	var rng: float = data.attack_range if data != null else 8.5
	var best_tank: Node3D = null
	var best_tank_dist: float = INF
	for t3 in _collect_hostile_targets():
		if not _is_target_tank(t3):
			continue
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d <= rng and d < best_tank_dist:
			best_tank_dist = d
			best_tank = t3
	return best_tank if best_tank != null else fallback


## MAGE-02：corrupt_bolt 優先打射程內身上尚未掛 corrupt_dot 的敵方（皆已掛毒時退回原目標）
func _pick_mage_bolt_target(fallback: Node3D) -> Node3D:
	var rng: float = data.attack_range if data != null else 8.5
	var best_clean_tank: Node3D = null
	var best_clean_tank_dist: float = INF
	var best_clean_any: Node3D = null
	var best_clean_any_dist: float = INF
	for t3 in _collect_hostile_targets():
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > rng:
			continue
		var has_dot: bool = false
		var sm: Variant = t3.get("status_manager")
		if sm != null and is_instance_valid(sm) and sm.has_method("get_corrupt_dot_stack_count"):
			has_dot = int(sm.call("get_corrupt_dot_stack_count", data.faction)) > 0
		if has_dot:
			continue
		if _is_target_tank(t3) and d < best_clean_tank_dist:
			best_clean_tank_dist = d
			best_clean_tank = t3
		if d < best_clean_any_dist:
			best_clean_any_dist = d
			best_clean_any = t3
	if best_clean_tank != null:
		return best_clean_tank
	if best_clean_any != null:
		return best_clean_any
	return fallback


func _count_hostiles_within(center: Vector3, radius: float) -> int:
	var cnt: int = 0
	for t3 in _collect_hostile_targets():
		var d: float = Vector2(t3.global_position.x - center.x, t3.global_position.z - center.z).length()
		if d <= radius:
			cnt += 1
	return cnt


func _is_target_slowed(t3: Node3D) -> bool:
	if t3 == null or not is_instance_valid(t3):
		return false
	var sm: Variant = t3.get("status_manager")
	if sm != null and is_instance_valid(sm) and sm.has_method("get_move_speed_multiplier"):
		return float(sm.call("get_move_speed_multiplier")) < 0.99
	return false


func _is_target_in_mire(t3: Node3D) -> bool:
	if t3 == null or not is_instance_valid(t3):
		return false
	var sm: Variant = t3.get("status_manager")
	if sm != null and is_instance_valid(sm) and sm.has_method("has_status"):
		return bool(sm.call("has_status", "corrupt_mire"))
	return false


## 計算 Blink 安全落點：遠離威脅重心，依序試 0°、±45°、±90°，可走邊界內縮 0.35m，落點離所有敵人 >= 3.0m
## 找不到回傳 {"ok": false, "pos": Vector3.ZERO}
func compute_mage_blink_safe_point() -> Dictionary:
	var trigger_dist: float = data.get_skill_float("corrupt_blink", "trigger_dist", 3.0)
	var blink_dist: float = data.get_skill_float("corrupt_blink", "dist", 5.0)
	var min_safe: float = data.get_skill_float("corrupt_blink", "min_safe_dist", 3.0)
	var inset: float = data.get_skill_float("corrupt_blink", "wall_inset", 0.35)
	var hostiles: Array[Node3D] = _collect_hostile_targets()
	var threat_sum := Vector3.ZERO
	var threat_cnt: int = 0
	var nearest_dist: float = INF
	var nearest_pos := Vector3.ZERO
	for t3 in hostiles:
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d < nearest_dist:
			nearest_dist = d
			nearest_pos = t3.global_position
		if d <= trigger_dist:
			threat_sum += Vector3(t3.global_position.x, 0.0, t3.global_position.z)
			threat_cnt += 1
	if threat_cnt == 0:
		return {"ok": false, "pos": Vector3.ZERO}

	# MAGE-03：己方側方向（敵方在 +X 往 -X 推進，友方在 -X 往 +X 推進）
	var own_sign: float = 1.0 if data.faction == "enemy" else -1.0
	var own_side_dir := Vector3(own_sign, 0.0, 0.0)
	var threat_centroid: Vector3 = threat_sum / float(threat_cnt)
	var threat_from_behind: bool = ((threat_centroid.x - global_position.x) * own_sign) > 0.25

	# 收集存活的己方前排（槍兵／近戰），計算重心與最前線 X
	var own_group: String = "enemy_units" if data.faction == "enemy" else "ally_units"
	var fl_sum := Vector3.ZERO
	var fl_cnt: int = 0
	var fl_front_x: float = INF if own_sign > 0.0 else -INF
	for u in get_tree().get_nodes_in_group(own_group):
		if u == self or not is_instance_valid(u) or not (u is Node3D):
			continue
		if u.has_method("is_alive") and not bool(u.call("is_alive")):
			continue
		var ud: Variant = u.get("data")
		if ud == null or bool(ud.get("is_ranged")):
			continue
		var up: Vector3 = (u as Node3D).global_position
		fl_sum += Vector3(up.x, 0.0, up.z)
		fl_cnt += 1
		if own_sign > 0.0:
			fl_front_x = minf(fl_front_x, up.x)
		else:
			fl_front_x = maxf(fl_front_x, up.x)

	var min_move_dist: float = 1.5
	var eval_candidate := func(raw_pos: Vector3) -> Dictionary:
		var cand: Vector3 = ArenaManager.clamp_to_arena_oval(Vector3(raw_pos.x, 0.0, raw_pos.z), inset)
		var moved: float = Vector2(cand.x - global_position.x, cand.z - global_position.z).length()
		if moved < min_move_dist:
			return {"ok": false}
		if fl_cnt > 0 and ((cand.x - fl_front_x) * own_sign) < 0.0:
			return {"ok": false}
		var min_h_dist: float = INF
		for t3 in hostiles:
			var d_e: float = Vector2(t3.global_position.x - cand.x, t3.global_position.z - cand.z).length()
			if d_e < min_safe:
				return {"ok": false}
			if d_e < min_h_dist:
				min_h_dist = d_e
		return {"ok": true, "pos": cand, "min_h_dist": min_h_dist, "moved": moved}

	if fl_cnt > 0:
		var fl_centroid: Vector3 = fl_sum / float(fl_cnt)
		var ideal_pos := Vector3(fl_centroid.x + own_sign * 2.5, 0.0, fl_centroid.z)
		var raw_cands: Array[Vector3] = []
		if threat_from_behind:
			# 威脅來自背後（如刺客瞬移至身後）：改向側向閃現，仍絕不越過己方前排
			var side_angles: Array[float] = [90.0, -90.0, 67.5, -67.5, 112.5, -112.5, 45.0, -45.0]
			for deg in side_angles:
				var dir: Vector3 = own_side_dir.rotated(Vector3.UP, deg_to_rad(deg))
				raw_cands.append(Vector3(global_position.x + dir.x * blink_dist, 0.0, global_position.z + dir.z * blink_dist))
		else:
			# 優先鎖定己方槍兵／前排重心後方 2–3m 區間
			for bd in [2.5, 2.0, 3.0]:
				for z_off in [0.0, 1.5, -1.5, 3.0, -3.0]:
					var target_p := Vector3(fl_centroid.x + own_sign * bd, 0.0, fl_centroid.z + z_off)
					var delta_v := Vector3(target_p.x - global_position.x, 0.0, target_p.z - global_position.z)
					var dlen: float = delta_v.length()
					if dlen > blink_dist and dlen > 0.001:
						target_p = global_position + delta_v * (blink_dist / dlen)
					raw_cands.append(target_p)
			for i in range(16):
				var dir: Vector3 = own_side_dir.rotated(Vector3.UP, deg_to_rad(float(i) * 22.5))
				raw_cands.append(Vector3(global_position.x + dir.x * blink_dist, 0.0, global_position.z + dir.z * blink_dist))

		var best_ok: bool = false
		var best_pos := Vector3.ZERO
		var best_score: float = -INF
		for rc in raw_cands:
			var ev: Dictionary = eval_candidate.call(rc)
			if not bool(ev.get("ok", false)):
				continue
			var cp: Vector3 = ev["pos"] as Vector3
			var mhd: float = float(ev["min_h_dist"])
			var behind_off: float = (cp.x - fl_centroid.x) * own_sign
			var score: float = 0.0
			if threat_from_behind:
				var move_dir := Vector2(cp.x - global_position.x, cp.z - global_position.z).normalized()
				score += absf(move_dir.y) * 8.0
				score += minf(mhd, 8.0) * 1.2
				if behind_off >= 2.0 and behind_off <= 3.0:
					score += 2.0
			else:
				if behind_off >= 2.0 and behind_off <= 3.0:
					score += 8.0
				elif behind_off > 3.0:
					score += 3.0 - (behind_off - 3.0) * 1.2
				elif behind_off >= 0.0:
					score -= (2.0 - behind_off) * 2.5
				else:
					score -= 10.0 + absf(behind_off) * 2.0
				score -= cp.distance_to(ideal_pos) * 0.7
				score += minf(mhd, 8.0) * 0.6
			if score > best_score:
				best_score = score
				best_pos = cp
				best_ok = true
		if best_ok:
			return {"ok": true, "pos": best_pos}
		return {"ok": false, "pos": Vector3.ZERO}

	# 前排全滅：背離最近威脅，但仍朝向己方側閃現（若威脅在背後則先試側向）
	var away := Vector3(global_position.x - nearest_pos.x, 0.0, global_position.z - nearest_pos.z)
	if away.length_squared() < 0.0001:
		away = own_side_dir
	else:
		away = away.normalized()

	var try_dirs: Array[Vector3] = []
	if threat_from_behind:
		for deg in [90.0, -90.0, 60.0, -60.0, 30.0, -30.0, 0.0]:
			try_dirs.append(own_side_dir.rotated(Vector3.UP, deg_to_rad(deg)))
	else:
		for deg in [0.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 90.0, -90.0]:
			var d1: Vector3 = away.rotated(Vector3.UP, deg_to_rad(deg))
			if d1.x * own_sign >= -0.05:
				try_dirs.append(d1)
		for deg in [0.0, 45.0, -45.0, 90.0, -90.0]:
			try_dirs.append(own_side_dir.rotated(Vector3.UP, deg_to_rad(deg)))

	for dir in try_dirs:
		var ev: Dictionary = eval_candidate.call(Vector3(global_position.x + dir.x * blink_dist, 0.0, global_position.z + dir.z * blink_dist))
		if bool(ev.get("ok", false)):
			return {"ok": true, "pos": ev["pos"] as Vector3}
	return {"ok": false, "pos": Vector3.ZERO}


func _tick_mage_v2_ai(_delta: float, tgt: Node3D) -> void:
	# 動態重檢目標：若射程內出現坦克，優先轉火坦克
	var preferred: Node3D = _acquire_mage_v2_target()
	if preferred != null and preferred != tgt:
		current_target = preferred
		tgt = preferred

	_face_target(tgt)

	# 沿用既有不規則停頓（避免 CD 一好就機械連發）
	if _post_attack_pause_timer > 0.0:
		_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.45)
		return

	# 優先序 0（MAGE-04 最高）：death_curse（射程內有未被鎖定的 is_tank && !is_boss 且 CD 就緒）
	if _skill_ready("death_curse"):
		var curse_tgt: Node3D = _pick_mage_death_curse_target()
		if curse_tgt != null:
			_start_mage_death_curse(curse_tgt)
			return

	# 優先序 1：blink（最近威脅 <= 3m 且能算出安全點才起手，找不到不起手不吃 CD）
	if _skill_ready("corrupt_blink"):
		var blink_res: Dictionary = compute_mage_blink_safe_point()
		if bool(blink_res.get("ok", false)):
			_start_mage_blink(blink_res["pos"] as Vector3)
			return

	var dist_xz: float = Vector2(tgt.global_position.x - global_position.x, tgt.global_position.z - global_position.z).length()
	var atk_rng: float = data.attack_range if data != null else 8.5

	if dist_xz > atk_rng:
		_navigate_toward(tgt.global_position, 1.0)
		return

	_move_with_velocity(_compute_knockback_velocity() + _compute_swarm_separation_vector() * 0.35)

	# 優先序 2：mire（群聚 >= 2 或坦不在泥沼裡）
	if _skill_ready("corrupt_mire"):
		var mire_r: float = data.get_skill_float("corrupt_mire", "radius", 2.8)
		var mire_rng: float = data.get_skill_float("corrupt_mire", "range", 8.5)
		if dist_xz <= mire_rng:
			var cluster_m: int = _count_hostiles_within(tgt.global_position, mire_r)
			var tank_needs_mire: bool = _is_target_tank(tgt) and not _is_target_in_mire(tgt)
			if cluster_m >= 2 or tank_needs_mire:
				_start_mage_mire(tgt)
				return

	# 優先序 3：burst（優先鎖射程內坦克；群聚 >= 2、坦，或已被緩速的目標）
	if _skill_ready("corrupt_burst"):
		var burst_tgt: Node3D = _pick_mage_burst_target(tgt)
		var burst_r: float = data.get_skill_float("corrupt_burst", "radius", 2.4)
		var cluster_b: int = _count_hostiles_within(burst_tgt.global_position, burst_r)
		if cluster_b >= 2 or _is_target_tank(burst_tgt) or _is_target_slowed(burst_tgt):
			_start_mage_burst(burst_tgt)
			return

	# 優先序 4：bolt（優先打無 corrupt_dot 敵方，皆有則退回原目標）
	if _basic_cd_timer <= 0.0:
		var bolt_tgt: Node3D = _pick_mage_bolt_target(tgt)
		_start_mage_bolt(bolt_tgt)


# --- corrupt_bolt：0.35x = 5.775、可格擋、彈速 20、射程 10、前搖 0.20s、總長 0.78s ---
func _start_mage_bolt(target: Node3D) -> void:
	_active_action_name = "corrupt_bolt"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("corrupt_bolt", "windup", 0.20)
	_action_total = data.get_skill_float("corrupt_bolt", "total", 0.78)
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.LEFT if data.faction == "enemy" else Vector3.RIGHT
	_facing_dir = _action_dir
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_mage_bolt_cast()
	_play_sprite_anim(&"skill_corrupt_bolt")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _tick_mage_bolt(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_bolt":
		# skill_corrupt_bolt_1x10：16fps, hold=4, hit=5（f4 黃閃可格擋，f5 發射）
		if not _action_fired:
			var frac: float = clampf(_action_timer / maxf(0.01, _action_windup), 0.0, 1.0)
			_anim_sprite.frame = clampi(int(frac * 5.0), 0, 4)
		else:
			var post_t: float = _action_timer - _action_windup
			var post_dur: float = maxf(0.01, _action_total - _action_windup)
			_anim_sprite.frame = clampi(5 + int((post_t / post_dur) * 5.0), 5, 9)
	if not _action_glint_fired and _action_timer >= maxf(0.0, _action_windup - 0.10):
		_action_glint_fired = true
		var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.35) + Vector3(0.0, data.collision_height * special_visual_scale * 0.75, 0.0)
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _facing_dir)
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_bolt":
			_anim_sprite.frame = 5
		var mult: float = data.get_skill_float("corrupt_bolt", "mult", 0.35)
		var stun_m: float = data.get_skill_float("corrupt_bolt", "stun_mult", 1.0)
		var spd: float = data.get_skill_float("corrupt_bolt", "proj_speed", 20.0)
		var rng: float = data.get_skill_float("corrupt_bolt", "proj_range", 10.0)
		var dot_dur: float = data.get_skill_float("corrupt_dot", "duration", 4.0)
		var dmg: float = _get_effective_damage() * mult
		if get_parent() != null:
			AiProjectile.spawn_corrupt_bolt(get_parent(), global_position, _action_dir, self, data.faction, dmg, stun_m, spd, rng, dot_dur)
	if _action_timer >= _action_total:
		_basic_cd_timer = randf_range(0.05, maxf(0.06, mob_attack_cd_jitter_max))
		_finish_current_action(true)


# --- corrupt_burst：0.55x = 9.075、暈 1.0、不可格擋、r2.4 鎖定中心、1.20s 紅圈小霸體、總長 2.70s、CD 6.5s ---
func _start_mage_burst(target: Node3D) -> void:
	_active_action_name = "corrupt_burst"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("corrupt_burst", "windup", 1.20)
	_action_total = data.get_skill_float("corrupt_burst", "total", 2.70)
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.LEFT if data.faction == "enemy" else Vector3.RIGHT
	_facing_dir = _action_dir
	# MAGE-03：corrupt_burst 冷卻自前搖起手起算（週期 6.5s，不再於 2.70s 收招完畢後才起算）
	_skill_cooldowns["corrupt_burst"] = data.get_skill_float("corrupt_burst", "cd", 6.5) + randf_range(0.0, mob_attack_cd_jitter_max)
	var radius: float = data.get_skill_float("corrupt_burst", "radius", 2.4)
	var raw_center: Vector3 = target.global_position if is_instance_valid(target) else (global_position + _action_dir * 4.0)
	_mage_burst_center = ArenaManager.clamp_to_arena_oval(raw_center, 0.35)
	_mage_burst_aoe_id = GroundAoeWarning._next_aoe_id
	GroundAoeWarning._next_aoe_id += 1
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_mage_burst_cast()
	_spawn_mage_burst_telegraph(_mage_burst_center, radius)
	GameEvents.ground_aoe_spawned.emit(_mage_burst_aoe_id, _mage_burst_center, radius, data.faction)
	_play_sprite_anim(&"skill_corrupt_burst_charge")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _spawn_mage_burst_telegraph(center: Vector3, radius: float) -> void:
	_clear_mage_burst_telegraph()
	var host_parent: Node = get_tree().current_scene if (get_tree() != null and get_tree().current_scene != null) else get_parent()
	if host_parent == null:
		return
	var tex: Texture2D = load("res://assets/vfx/gapfill/vfx_telegraph_circle_red_1x8.png") as Texture2D
	if tex == null:
		return
	var sp := Sprite3D.new()
	sp.name = "MageBurstTelegraph"
	sp.texture = tex
	sp.hframes = 8
	sp.vframes = 1
	sp.frame = 0
	var fw: float = maxf(1.0, float(tex.get_width()) / 8.0)
	sp.pixel_size = (radius * 2.0) / fw
	sp.axis = Vector3.AXIS_Y
	sp.shaded = false
	sp.transparent = true
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.render_priority = -2
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.modulate = Color(1.15, 0.32, 0.38, 0.90)
	sp.add_to_group("arena_transient_fx")
	host_parent.add_child(sp)
	sp.global_position = Vector3(center.x, 0.06, center.z)
	_mage_burst_telegraph_sprite = sp


func _clear_mage_burst_telegraph() -> void:
	if _mage_burst_telegraph_sprite != null and is_instance_valid(_mage_burst_telegraph_sprite):
		_mage_burst_telegraph_sprite.queue_free()
	_mage_burst_telegraph_sprite = null


func _tick_mage_burst(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	# skill_corrupt_burst_charge_1x14：12fps, hold=6 (loop f5..f7 對齊 1.20s 前搖，末幀 f8 銜接 hit=9 落於 t=1.20s)
	if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_burst_charge":
		if not _action_fired:
			var intro_end: float = 5.0 / 12.0
			var pre_hit_start: float = maxf(intro_end, _action_windup - 1.0 / 12.0)
			if _action_timer < intro_end:
				_anim_sprite.frame = clampi(int(_action_timer * 12.0), 0, 4)
			elif _action_timer < pre_hit_start:
				_anim_sprite.frame = 5 + (int((_action_timer - intro_end) * 12.0) % 3)
			else:
				_anim_sprite.frame = 8
		else:
			var post_t: float = _action_timer - _action_windup
			_anim_sprite.frame = clampi(9 + int(post_t * 12.0), 9, 13)
	if not _action_fired:
		if _mage_burst_telegraph_sprite != null and is_instance_valid(_mage_burst_telegraph_sprite):
			var frac: float = clampf(_action_timer / maxf(0.01, _action_windup), 0.0, 0.999)
			_mage_burst_telegraph_sprite.frame = clampi(int(frac * 8.0), 0, 7)
		if _action_timer >= _action_windup:
			_action_fired = true
			_mage_v2_last_burst_hit_time = _action_timer
			_clear_mage_burst_telegraph()
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_burst_charge":
				_anim_sprite.frame = 9
			var radius: float = data.get_skill_float("corrupt_burst", "radius", 2.4)
			var mult: float = data.get_skill_float("corrupt_burst", "mult", 0.55)
			var stun_m: float = data.get_skill_float("corrupt_burst", "stun_mult", 1.0)
			var dot_dur: float = data.get_skill_float("corrupt_dot", "duration", 4.0)
			var dot_td: float = data.get_skill_float("corrupt_dot", "tick_damage", 4.5)
			var dot_dm: float = data.get_skill_float("corrupt_dot", "damage_mult", 1.0)
			var ab_dur: float = data.get_skill_float("corrupt_burst", "armor_break_duration", 6.5)
			var dmg: float = _get_effective_damage() * mult
			# 生成爆破紫柱 VFX（512px, 20fps, 12f, 半徑 2.4m）
			CombatJuice.spawn_sprite_vfx(
				"res://assets/vfx/specials/vfx_corrupt_burst_pillar_1x12.png",
				_mage_burst_center + Vector3(0.0, 1.80, 0.0),
				12,
				20.0,
				(radius * 2.0) / 512.0,
				_action_dir,
				get_parent()
			)
			for t3 in _collect_hostile_targets():
				var d_xz: float = Vector2(t3.global_position.x - _mage_burst_center.x, t3.global_position.z - _mage_burst_center.z).length()
				if d_xz > radius:
					continue
				var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.GROUND_AOE, dmg, stun_m, true, 0.0, Vector3.ZERO, _mage_burst_aoe_id)
				pkt.is_unblockable = true
				pkt.set_source_position(_mage_burst_center)
				var dealt: float = 0.0
				if t3.has_method("receive_damage"):
					dealt = float(t3.call("receive_damage", pkt))
				if dealt > 0.0:
					var sm: Variant = t3.get("status_manager")
					if sm != null and is_instance_valid(sm) and sm.has_method("apply_corrupt_dot_burst"):
						var t_inv: bool = (t3.get("invincible_timer") != null and float(t3.get("invincible_timer")) > 0.0) or (t3.get("realtime_invincible_timer") != null and float(t3.get("realtime_invincible_timer")) > 0.0)
						sm.call("apply_corrupt_dot_burst", data.faction, data.unit_id, self, t_inv, dot_dur, dot_td, dot_dm)
						# MAGE-03 腐蝕破甲：命中 is_tank 掛 corrupt_armor_break（全來源 +25% 受傷，持續 6.5s，後續爆裂刷新、取最強不疊加）
						if _is_target_tank(t3):
							var ab_bonus: float = data.get_skill_float("corrupt_burst", "armor_break_bonus", 0.25)
							if bool(sm.call("apply_status", "corrupt_armor_break", ab_dur, 0.0, ab_bonus, t_inv)):
								sm.call("set_status_applier", "corrupt_armor_break", false, data.faction, data.unit_id)
								if ArenaManager.is_stage_telemetry_active():
									ArenaManager.stage_telemetry.record_mage_armor_break_application()
	if _action_timer >= _action_total:
		_finish_current_action(true)


# --- corrupt_blink：CD 11、5m、0.20s 紫霧前搖（僅前搖被打斷才吃 CD） ---
func _start_mage_blink(dest: Vector3) -> void:
	_active_action_name = "corrupt_blink"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("corrupt_blink", "windup", 0.20)
	_action_total = _action_windup + 0.16
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_mage_blink_dest = Vector3(dest.x, 0.0, dest.z)
	_play_sprite_anim(&"skill_corrupt_blink")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0
	# 原地消失紫霧（256px, 30fps, 10f）
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/specials/vfx_corrupt_blink_start_1x10.png",
		global_position + Vector3(0.0, 0.90, 0.0),
		10,
		30.0,
		0.011,
		_facing_dir,
		get_parent()
	)


func _tick_mage_blink(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	# skill_corrupt_blink_1x8：30fps, hold=2, hit=3
	if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_blink":
		if not _action_fired:
			var frac: float = clampf(_action_timer / maxf(0.01, _action_windup), 0.0, 1.0)
			_anim_sprite.frame = clampi(int(frac * 3.0), 0, 2)
		else:
			var post_t: float = _action_timer - _action_windup
			_anim_sprite.frame = clampi(3 + int(post_t * 30.0), 3, 7)
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		global_position = _mage_blink_dest
		_skill_cooldowns["corrupt_blink"] = data.get_skill_float("corrupt_blink", "cd", 11.0)
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_mage_blink_cast()
		# 落地爆霧（256px, 20fps, 10f）
		CombatJuice.spawn_sprite_vfx(
			"res://assets/vfx/specials/vfx_corrupt_blink_end_1x10.png",
			global_position + Vector3(0.0, 0.90, 0.0),
			10,
			20.0,
			0.011,
			_facing_dir,
			get_parent()
		)
	if _action_timer >= _action_total:
		_finish_current_action(true)


# --- corrupt_mire：CD 7、前搖 0.40s、射程 8.5、r2.8、持續 4s；離開後減速持續 2s ---
func _start_mage_mire(target: Node3D) -> void:
	_active_action_name = "corrupt_mire"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("corrupt_mire", "windup", 0.40)
	_action_total = _action_windup + 0.45
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.LEFT if data.faction == "enemy" else Vector3.RIGHT
	_facing_dir = _action_dir
	var raw_center: Vector3 = target.global_position if is_instance_valid(target) else (global_position + _action_dir * 4.0)
	_mage_mire_center = ArenaManager.clamp_to_arena_oval(raw_center, 0.35)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_mage_mire_cast()
	_play_sprite_anim(&"skill_corrupt_mire")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _tick_mage_mire(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	# skill_corrupt_mire_1x10：15fps, hold=4, hit=6
	if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_corrupt_mire":
		if not _action_fired:
			var frac: float = clampf(_action_timer / maxf(0.01, _action_windup), 0.0, 1.0)
			_anim_sprite.frame = clampi(int(frac * 6.0), 0, 5)
		else:
			var post_t: float = _action_timer - _action_windup
			_anim_sprite.frame = clampi(6 + int(post_t * 15.0), 6, 9)
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		var radius: float = data.get_skill_float("corrupt_mire", "radius", 2.8)
		var dur: float = data.get_skill_float("corrupt_mire", "duration", 4.0)
		var parent_node: Node = get_tree().current_scene if (get_tree() != null and get_tree().current_scene != null) else get_parent()
		if parent_node != null:
			var ai_atk_slow: float = data.get_skill_float("corrupt_mire", "ai_atk_slow", 0.30)
			CorruptMireZone.spawn(parent_node, _mage_mire_center, data.faction, radius, dur, ai_atk_slow)
	if _action_timer >= _action_total:
		_skill_cooldowns["corrupt_mire"] = data.get_skill_float("corrupt_mire", "cd", 7.0) + randf_range(0.0, mob_attack_cd_jitter_max)
		# f7-f9 收招仍略微彎腰，回 Idle 時補 0.18s 垂直彈性過渡
		_mage_mire_recover_timer = 0.18
		_finish_current_action(true)


# --- 單位身上腐化 DoT 層數標記 VFX（stack1 / stack2 @ 10fps） ---
func _update_unit_corrupt_dot_vfx(delta: float) -> void:
	var stacks: int = 0
	if not is_dead and is_instance_valid(status_manager) and status_manager.has_method("get_corrupt_dot_stack_count"):
		stacks = int(status_manager.call("get_corrupt_dot_stack_count"))
	if stacks <= 0:
		if _corrupt_dot_vfx_sprite != null and is_instance_valid(_corrupt_dot_vfx_sprite):
			_corrupt_dot_vfx_sprite.visible = false
		_corrupt_dot_vfx_stacks = 0
		return
	if _corrupt_dot_vfx_sprite == null or not is_instance_valid(_corrupt_dot_vfx_sprite):
		var sp := Sprite3D.new()
		sp.name = "CorruptDotVfx"
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = 0.0110
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 48
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var h_off: float = (data.collision_height if data != null else 1.5) * special_visual_scale * 0.78
		sp.position = Vector3(0.0, h_off, 0.0)
		add_child(sp)
		_corrupt_dot_vfx_sprite = sp
		_corrupt_dot_vfx_stacks = 0
	var target_stack: int = 2 if stacks >= 2 else 1
	if _corrupt_dot_vfx_stacks != target_stack:
		var path: String = "res://assets/vfx/specials/vfx_corrupt_dot_stack2_1x8.png" if target_stack >= 2 else "res://assets/vfx/specials/vfx_corrupt_dot_stack1_1x8.png"
		var tex: Texture2D = load(path) as Texture2D
		if tex != null:
			_corrupt_dot_vfx_sprite.texture = tex
		_corrupt_dot_vfx_stacks = target_stack
	_corrupt_dot_vfx_sprite.visible = true
	_corrupt_dot_vfx_elapsed += delta
	_corrupt_dot_vfx_sprite.frame = int(_corrupt_dot_vfx_elapsed * 10.0) % 8


# --- MAGE-03 腐蝕破甲 debuff 指示 VFX（沿用既有 armor_break_loop_1x6 Sprite3D 並調為腐化紫；待美術客製專屬圖） ---
func _update_unit_corrupt_armor_break_vfx(delta: float) -> void:
	var has_cab: bool = not is_dead and is_instance_valid(status_manager) and status_manager.has_status("corrupt_armor_break")
	if not has_cab:
		if _corrupt_armor_break_vfx_sprite != null and is_instance_valid(_corrupt_armor_break_vfx_sprite):
			_corrupt_armor_break_vfx_sprite.visible = false
		return
	if _corrupt_armor_break_vfx_sprite == null or not is_instance_valid(_corrupt_armor_break_vfx_sprite):
		var sp := Sprite3D.new()
		sp.name = "CorruptArmorBreakVfx"
		sp.hframes = 6
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = 0.0095
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.modulate = Color(0.85, 0.35, 1.0, 0.92)
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 49
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tex: Texture2D = load("res://assets/vfx/gapfill/minion_holy_mage_armor_break_loop_1x6.png") as Texture2D
		if tex != null:
			sp.texture = tex
		var h_off: float = (data.collision_height if data != null else 1.5) * special_visual_scale * 0.95
		sp.position = Vector3(0.0, h_off, 0.0)
		add_child(sp)
		_corrupt_armor_break_vfx_sprite = sp
	_corrupt_armor_break_vfx_sprite.visible = true
	_corrupt_armor_break_vfx_elapsed += delta
	_corrupt_armor_break_vfx_sprite.frame = int(_corrupt_armor_break_vfx_elapsed * 10.0) % 6


# ==============================================================================
# CAVALRY-01 v2：過動干擾／二連折返破陣衝鋒 ＋ 突圍整隊 ＋ 共用特種兵 PARRY 覆寫
# ==============================================================================

## 共用特種兵精準看破（PARRY）覆寫：走 StatusManager（不動盾兵／全域 1.2s + 20%），供 CAVALRY-01 v2 與 SPITTER-01 v2 共用
func special_parry_override(skill_name: String, stagger_sec: float = 1.8, vuln_bonus: float = 0.30, full_cd: float = 7.0) -> void:
	_counter_stagger_timer = maxf(_counter_stagger_timer, stagger_sec)
	if is_instance_valid(status_manager):
		status_manager.apply_status("special_parry_vuln", stagger_sec, 0.0, vuln_bonus, false)
	if not skill_name.is_empty():
		_skill_cooldowns[skill_name] = full_cd + randf_range(0.0, mob_attack_cd_jitter_max)


## 獨立蓄力打斷分級旗標（不共用 is_hard_cc）：可斷普通蓄力／術士 corrupt_burst／聖焰引導，不可斷盾兵 M2/M3 霸體、舉盾與 Boss
func can_be_charge_interrupted() -> bool:
	if is_dead or data == null or data.is_boss:
		return false
	if _active_action_name in ["shield_cleave_270", "shield_heavy_slam"]:
		return false
	if _shield_v2_guard_active or _cs_guard_active:
		return false
	if _active_action_name == "death_curse" or _active_action_name == "holy_flame_beam_v34":
		return false
	return true


## 統計指定半徑內存活敵方近戰數（供騎兵突圍觸發條件判定）
func _count_nearby_hostile_melee_within(radius: float) -> int:
	var cnt: int = 0
	for t3 in _collect_hostile_targets():
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > radius:
			continue
		var ud: Variant = t3.get("data")
		if ud is UnitData and (ud as UnitData).is_ranged:
			continue
		cnt += 1
	return cnt


func _can_cast_cavalry_breakthrough() -> bool:
	if not _skill_ready("breakthrough"):
		return false
	var min_m: int = int(data.get_skill_float("breakthrough", "min_melee", 2.0))
	var rad: float = data.get_skill_float("breakthrough", "radius", 2.5)
	var recent_sec: float = data.get_skill_float("breakthrough", "recent_melee_sec", 1.0)
	return _cav_last_melee_dmg_age <= recent_sec and _count_nearby_hostile_melee_within(rad) >= min_m


## 測量沿 dir 方向在 Layer 1 牆面與可行走橢圓（內縮 0.35m）內的可行距離
func _measure_walkable_dist(origin: Vector3, dir: Vector3, max_dist: float, inset: float = ArenaManager.UNIT_WALL_INSET) -> float:
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() < 0.0001:
		return 0.0
	flat_dir = flat_dir.normalized()
	var limit: float = max_dist
	if get_world_3d() != null and get_world_3d().direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			origin + Vector3(0.0, 0.5, 0.0),
			origin + flat_dir * max_dist + Vector3(0.0, 0.5, 0.0),
			GameEvents.LAYER_ENVIRONMENT
		)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", origin) as Vector3
			limit = minf(limit, maxf(0.0, Vector2(hp.x - origin.x, hp.z - origin.z).length() - inset))
	# 逐步檢查橢圓邊界（內縮 inset）
	var step: float = 0.25
	var d: float = 0.0
	while d + step <= limit:
		var p: Vector3 = origin + flat_dir * (d + step)
		if not ArenaManager.is_inside_arena_oval(p, inset):
			return d
		d += step
	return minf(limit, d)


## CAVALRY-01 v2 折返直線幾何：限制於去程反向 ±60° 內，排除可行距離 < 2.0m 方向
## 評分：① 命中敵數 → ② 後排／遠程數 → ③ 最近目標距離短 → ④ 最接近去程 180° 反向
func _pick_cavalry_return_dir(out_dir: Vector3) -> Vector3:
	var rev_dir := Vector3(-out_dir.x, 0.0, -out_dir.z)
	if rev_dir.length_squared() < 0.0001:
		rev_dir = Vector3.LEFT if data.faction == "ally" else Vector3.RIGHT
	rev_dir = rev_dir.normalized()

	var max_deg: float = data.get_skill_float("charge", "return_max_angle_deg", 60.0)
	var min_cos: float = cos(deg_to_rad(max_deg))
	var dash_dist: float = data.get_skill_float("charge", "dash_dist", 8.0)
	var half_w: float = data.get_skill_float("charge", "corridor_half_width", 1.2)
	var hostiles: Array[Node3D] = _collect_hostile_targets()

	var candidates: Array[Vector3] = []
	# 1) 固定每 15° 候選（在 ±60° 範圍內：0, ±15, ±30, ±45, ±60）
	for deg in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0]:
		if absf(deg) <= max_deg + 0.01:
			candidates.append(rev_dir.rotated(Vector3.UP, deg_to_rad(deg)).normalized())
	# 2) 10.0m 內存活敵對單位水平方向（過濾在 ±60° 範圍內）
	for t3 in hostiles:
		var v := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		var l: float = v.length()
		if l > 0.05 and l <= 10.0:
			var d_norm: Vector3 = v / l
			if d_norm.dot(rev_dir) >= min_cos:
				candidates.append(d_norm)

	var best_dir: Vector3 = rev_dir
	var has_valid: bool = false
	var best_hits: int = -1
	var best_back: int = -1
	var best_near: float = INF
	var best_rev_dot: float = -2.0

	for cdir in candidates:
		var walk_d: float = _measure_walkable_dist(global_position, cdir, dash_dist, ArenaManager.UNIT_WALL_INSET)
		if walk_d < 2.0:
			continue
		var hits: int = 0
		var back_hits: int = 0
		var near_d: float = INF
		var corr_len: float = minf(dash_dist, walk_d)
		for t3 in hostiles:
			var rel := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
			var along: float = rel.dot(cdir)
			if along < -0.3 or along > corr_len + 0.35:
				continue
			var perp: float = absf(cdir.cross(rel).y)
			var tr: float = float(t3.get("collision_radius")) if t3.get("collision_radius") != null else 0.35
			if perp <= maxf(0.15, half_w - tr) + tr:
				hits += 1
				var dist_t: float = rel.length()
				if dist_t < near_d:
					near_d = dist_t
				if _is_cavalry_backline_target(t3):
					back_hits += 1
		var rev_dot: float = cdir.dot(rev_dir)
		var better: bool = false
		if not has_valid:
			better = true
		elif hits != best_hits:
			better = hits > best_hits
		elif back_hits != best_back:
			better = back_hits > best_back
		elif absf(near_d - best_near) > 0.05:
			better = near_d < best_near
		else:
			better = rev_dot > best_rev_dot
		if better:
			has_valid = true
			best_dir = cdir
			best_hits = hits
			best_back = back_hits
			best_near = near_d
			best_rev_dot = rev_dot

	return best_dir



## CAVALRY-02 去程路線選擇：
## 候選＝朝目前目標方向、朝 12m 內各敵對單位方向、以及目標方向 ±20/±35/±50/±70°。
## 若某路線走廊會撞上「舉盾中」盾兵的正面（盾兵面向與「盾兵→騎兵」夾角 ≤105°），視為撞盾正面。
## 目前目標方向未撞盾正面時維持原路線；撞到時改選不撞盾正面的路線，優先命中遠程（弓兵／術士／聖焰法師），
## 其次後排，其次命中數，再其次偏離原方向較小。全部候選都撞盾正面時，仍優先遠程命中。
func _pick_cavalry_out_dir(base_dir: Vector3) -> Vector3:
	var base := Vector3(base_dir.x, 0.0, base_dir.z)
	if base.length_squared() < 0.0001:
		return base_dir
	base = base.normalized()
	var dash_dist: float = data.get_skill_float("charge", "dash_dist", 8.0)
	var half_w: float = data.get_skill_float("charge", "corridor_half_width", 1.2)
	var hostiles: Array[Node3D] = _collect_hostile_targets()
	var shields: Array[Node3D] = []
	for t3 in hostiles:
		if _is_raised_shield_unit(t3):
			shields.append(t3)
	if shields.is_empty():
		return base

	var candidates: Array[Vector3] = [base]
	for deg in [20.0, -20.0, 35.0, -35.0, 50.0, -50.0, 70.0, -70.0]:
		candidates.append(base.rotated(Vector3.UP, deg_to_rad(deg)).normalized())
	for t3 in hostiles:
		var v := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		var l: float = v.length()
		if l > 0.05 and l <= 12.0:
			var dn: Vector3 = v / l
			if dn.dot(base) >= cos(deg_to_rad(80.0)):
				candidates.append(dn)

	var base_blocked: bool = _cavalry_line_hits_shield_front(base, dash_dist, half_w, shields)
	if not base_blocked:
		return base

	var best: Vector3 = base
	var best_clear: bool = false
	var best_ranged: int = -1
	var best_back: int = -1
	var best_hits: int = -1
	var best_dot: float = -2.0
	var found: bool = false
	for cdir in candidates:
		var walk_d: float = _measure_walkable_dist(global_position, cdir, dash_dist, ArenaManager.UNIT_WALL_INSET)
		if walk_d < 2.0:
			continue
		var clear: bool = not _cavalry_line_hits_shield_front(cdir, dash_dist, half_w, shields)
		var corr_len: float = minf(dash_dist, walk_d)
		var hits: int = 0
		var ranged_hits: int = 0
		var back_hits: int = 0
		for t3 in hostiles:
			var rel := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
			var along: float = rel.dot(cdir)
			if along < -0.3 or along > corr_len + 0.35:
				continue
			var perp: float = absf(cdir.cross(rel).y)
			var tr: float = float(t3.get("collision_radius")) if t3.get("collision_radius") != null else 0.35
			if perp <= half_w + tr:
				hits += 1
				if _is_cavalry_ranged_target(t3):
					ranged_hits += 1
				if _is_cavalry_backline_target(t3):
					back_hits += 1
		var d: float = cdir.dot(base)
		var better: bool = false
		if not found:
			better = true
		elif clear != best_clear:
			better = clear
		elif ranged_hits != best_ranged:
			better = ranged_hits > best_ranged
		elif back_hits != best_back:
			better = back_hits > best_back
		elif hits != best_hits:
			better = hits > best_hits
		else:
			better = d > best_dot
		if better:
			found = true
			best = cdir
			best_clear = clear
			best_ranged = ranged_hits
			best_back = back_hits
			best_hits = hits
			best_dot = d
	return best


func _is_raised_shield_unit(t3: Node3D) -> bool:
	if t3 == null or not is_instance_valid(t3):
		return false
	if t3.get("is_dead") == true:
		return false
	return t3.get("_shield_v2_guard_active") == true or t3.get("_cs_guard_active") == true


func _cavalry_line_hits_shield_front(cdir: Vector3, dash_dist: float, half_w: float, shields: Array[Node3D]) -> bool:
	var front_cos: float = cos(deg_to_rad(105.0))
	for sh in shields:
		var rel := Vector3(sh.global_position.x - global_position.x, 0.0, sh.global_position.z - global_position.z)
		var along: float = rel.dot(cdir)
		if along < -0.3 or along > dash_dist + 0.6:
			continue
		var perp: float = absf(cdir.cross(rel).y)
		var tr: float = float(sh.get("collision_radius")) if sh.get("collision_radius") != null else 0.45
		if perp > half_w + tr:
			continue
		var fv: Variant = sh.get("_facing_dir")
		if not (fv is Vector3):
			return true
		var facing := Vector3((fv as Vector3).x, 0.0, (fv as Vector3).z)
		var to_cav := Vector3(global_position.x - sh.global_position.x, 0.0, global_position.z - sh.global_position.z)
		if facing.length_squared() < 0.0001 or to_cav.length_squared() < 0.01:
			return true
		if facing.normalized().dot(to_cav.normalized()) >= front_cos:
			return true
	return false


func _is_cavalry_ranged_target(t3: Node3D) -> bool:
	if t3 == null or not is_instance_valid(t3):
		return false
	var ud: Variant = t3.get("data")
	if ud is UnitData:
		return (ud as UnitData).is_ranged
	return false

func _is_cavalry_backline_target(t3: Node3D) -> bool:
	if t3 == null or not is_instance_valid(t3):
		return false
	var ud: Variant = t3.get("data")
	if ud is UnitData:
		var u: UnitData = ud as UnitData
		return u.is_ranged or u.formation_row == "back"
	return false


func _start_cavalry_v2_charge(target: Node3D) -> void:
	_active_action_name = "charge"
	_cav_charge_phase = "windup1"
	_cav_phase_timer = 0.0
	_action_timer = 0.0
	_action_windup = data.get_skill_float("charge", "windup", 0.65)
	_action_dash_speed = data.get_skill_float("charge", "dash_speed", 12.0)
	_charge_dist_remaining = data.get_skill_float("charge", "dash_dist", 8.0)
	_charge_max_hits = int(data.get_skill_float("charge", "max_hits", -1.0))
	_charge_speed_damp = 1.0
	_action_fired = false
	_action_glint_fired = false
	_cav_turn_glint_fired = false
	_cav_turn_flipped = false
	_use_frame_driven_attack = false
	_is_directional_charge = false
	_charge_hit_targets.clear()
	_action_dir = _dir_to(target) if is_instance_valid(target) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.RIGHT if data.faction == "ally" else Vector3.LEFT
	_action_dir = Vector3(_action_dir.x, 0.0, _action_dir.z).normalized()
	# CAVALRY-02：去程路線選擇——避開會撞進舉盾正面（≤105°）的路線，優先斜切後排弓兵／術士
	_action_dir = _pick_cavalry_out_dir(_action_dir)
	_cav_out_dir = _action_dir
	_facing_dir = _action_dir
	_spawn_charge_indicator(_charge_dist_remaining, _action_dir)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_cavalry_charge_cast()
	_play_sprite_anim(&"skill_charge")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _fire_cavalry_parry_telegraph() -> void:
	var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.38) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _facing_dir)
	CombatJuice.spawn_parry_timing_ring(glint_pos, 0.30, Color(1.0, 0.90, 0.22, 1.0), 1.35)


## 高速衝鋒 substep 防穿牆與漏檢（每步 <= 0.25m，檢查 Layer 1 牆面與橢圓內縮 0.35m）
func _cavalry_charge_substep_move(dir: Vector3, total_step: float, mult: float, stun_m: float, kb: float) -> Dictionary:
	var sub_n: int = maxi(1, int(ceil(total_step / 0.25)))
	var sub_len: float = total_step / float(sub_n)
	var moved_total: float = 0.0
	var hit_wall: bool = false
	for _i in range(sub_n):
		var next_pos: Vector3 = global_position + dir * sub_len
		# Layer 1 牆面射線檢查
		if get_world_3d() != null and get_world_3d().direct_space_state != null:
			var q := PhysicsRayQueryParameters3D.create(
				global_position + Vector3(0.0, 0.5, 0.0),
				next_pos + dir * ArenaManager.UNIT_WALL_INSET + Vector3(0.0, 0.5, 0.0),
				GameEvents.LAYER_ENVIRONMENT
			)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				hit_wall = true
				break
		if not ArenaManager.is_inside_arena_oval(next_pos, ArenaManager.UNIT_WALL_INSET):
			global_position = ArenaManager.clamp_to_walkable_oval(next_pos, ArenaManager.UNIT_WALL_INSET)
			hit_wall = true
			break
		global_position = Vector3(next_pos.x, 0.0, next_pos.z)
		moved_total += sub_len
		_deliver_cavalry_v2_charge_hits(mult, stun_m, kb)
	return {"moved": moved_total, "hit_wall": hit_wall}


func _deliver_cavalry_v2_charge_hits(mult: float, stun_m: float, kb: float) -> void:
	var half_w: float = data.get_skill_float("charge", "corridor_half_width", 1.2)
	var int_dur: float = data.get_skill_float("charge", "interrupt_dur", 0.40)
	for t3 in _collect_hostile_targets():
		if _charge_hit_targets.has(t3):
			continue
		var rel := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		var tr: float = float(t3.get("collision_radius")) if t3.get("collision_radius") != null else 0.35
		if rel.length() > collision_radius + tr + maxf(0.45, half_w * 0.55):
			continue
		_charge_hit_targets.append(t3)
		# ART-SP-34：騎兵衝鋒撞擊特效
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/minion_cavalry_charge_impact_1x10.png", Vector3(t3.global_position.x, 0.85, t3.global_position.z), 10, 22.0, 0.0110, _action_dir)
		# 橫向分海擊飛：cross = _action_dir.cross(to_target).y；>=0 或 |cross|<0.001 向右，<0 向左
		var cross_y: float = _action_dir.cross(rel).y
		var right_vec := Vector3(-_action_dir.z, 0.0, _action_dir.x).normalized()
		var kb_vec: Vector3 = right_vec if (absf(cross_y) < 0.001 or cross_y >= 0.0) else (-right_vec)
		# CAVALRY-02：對遠程單位（弓兵／術士／聖焰法師等 is_ranged）衝鋒倍率 3.5，其餘維持 mult（2.5）
		var hit_mult: float = mult
		if _is_cavalry_ranged_target(t3):
			hit_mult = data.get_skill_float("charge", "ranged_mult", 3.5)
		var dmg: float = _get_effective_damage() * hit_mult
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb, kb_vec)
		pkt.explicit_knockback_dir = true
		pkt.cannot_guard_break_front = true
		pkt.charge_interrupt_dur = int_dur
		pkt.set_source_position(global_position)
		var prev_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
		var dealt: float = 0.0
		if t3.has_method("receive_damage"):
			dealt = float(t3.call("receive_damage", pkt))
		if ArenaManager.is_stage_telemetry_active():
			if dealt > 0.0:
				ArenaManager.stage_telemetry.record_cavalry_charge_damage(dealt)
			if _is_cavalry_backline_target(t3):
				ArenaManager.stage_telemetry.record_cavalry_backline_hit()
			var post_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
			if post_kb_t > prev_kb_t + 0.01:
				ArenaManager.stage_telemetry.record_cavalry_kb_unit()


func _enter_cavalry_turn_phase() -> void:
	_cav_charge_phase = "turn"
	_cav_phase_timer = 0.0
	_cav_turn_glint_fired = false
	_cav_turn_flipped = false
	_charge_hit_targets.clear()
	_cav_return_dir = _pick_cavalry_return_dir(_cav_out_dir)
	var dash_dist: float = data.get_skill_float("charge", "dash_dist", 8.0)
	_spawn_charge_indicator(dash_dist, _cav_return_dir)
	_play_sprite_anim(&"skill_charge_turn")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _tick_cavalry_v2_charge(delta: float) -> void:
	_cav_phase_timer += delta
	if _charge_indicator_sprite != null and is_instance_valid(_charge_indicator_sprite):
		_charge_indicator_t += delta
		_charge_indicator_sprite.frame = int(_charge_indicator_t * 20.0) % 10

	var windup_dur: float = data.get_skill_float("charge", "windup", 0.65)
	var turn_dur: float = data.get_skill_float("charge", "turn_dur", 0.55)
	var rec_dur: float = data.get_skill_float("charge", "recovery", 0.35)
	var flash_lead: float = data.get_skill_float("charge", "flash_lead", 0.30)
	var dash_spd: float = data.get_skill_float("charge", "dash_speed", 12.0)
	var dash_dist: float = data.get_skill_float("charge", "dash_dist", 8.0)
	var mult: float = data.get_skill_float("charge", "mult", 2.5)
	var stun_m: float = data.get_skill_float("charge", "stun_mult", 2.0)
	var kb: float = data.get_skill_float("charge", "kb", 2.2)

	match _cav_charge_phase:
		"windup1":
			_move_with_velocity(_compute_knockback_velocity())
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge":
				var f: int = clampi(int((_cav_phase_timer / maxf(0.01, windup_dur)) * 5.0), 0, 4)
				_anim_sprite.frame = f
			if not _action_glint_fired and _cav_phase_timer >= maxf(0.0, windup_dur - flash_lead):
				_action_glint_fired = true
				_fire_cavalry_parry_telegraph()
			if _cav_phase_timer >= windup_dur:
				_cav_charge_phase = "leg1"
				_cav_phase_timer = 0.0
				_charge_dist_remaining = dash_dist
				_clear_charge_indicator()
				_action_fired = true
				if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge":
					_anim_sprite.frame = 5

		"leg1":
			var step: float = minf(_charge_dist_remaining, dash_spd * delta)
			var res: Dictionary = _cavalry_charge_substep_move(_action_dir, step, mult, stun_m, kb)
			_charge_dist_remaining -= maxf(float(res["moved"]), step * 0.5)
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge":
				var frac1: float = clampf(1.0 - (_charge_dist_remaining / maxf(0.1, dash_dist)), 0.0, 1.0)
				# 末幀落在 f7（貼地幀），平滑銜接折返轉身
				_anim_sprite.frame = 5 + clampi(int(frac1 * 3.0), 0, 2)
			if bool(res["hit_wall"]) or _charge_dist_remaining <= 0.05:
				_enter_cavalry_turn_phase()

		"turn":
			_move_with_velocity(_compute_knockback_velocity())
			# 8f @ 40fps, ticks 2,3,3,3,3,2,3,3 (cum ms: 50,125,200,275,350,400,475,550), flip after f4 (>=350ms), hold f7
			var t_ms: float = _cav_phase_timer * 1000.0
			var tf: int = 7
			if t_ms < 50.0:
				tf = 0
			elif t_ms < 125.0:
				tf = 1
			elif t_ms < 200.0:
				tf = 2
			elif t_ms < 275.0:
				tf = 3
			elif t_ms < 350.0:
				tf = 4
			elif t_ms < 400.0:
				tf = 5
			elif t_ms < 475.0:
				tf = 6
			else:
				tf = 7
			if tf >= 5 and not _cav_turn_flipped:
				_cav_turn_flipped = true
				_facing_dir = _cav_return_dir
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge_turn":
				_anim_sprite.frame = tf
			if not _cav_turn_glint_fired and _cav_phase_timer >= maxf(0.0, turn_dur - flash_lead):
				_cav_turn_glint_fired = true
				_fire_cavalry_parry_telegraph()
			if _cav_phase_timer >= turn_dur:
				_cav_charge_phase = "leg2"
				_cav_phase_timer = 0.0
				_action_dir = _cav_return_dir
				_facing_dir = _cav_return_dir
				_charge_dist_remaining = dash_dist
				_clear_charge_indicator()
				_play_sprite_anim(&"skill_charge")
				if is_instance_valid(_anim_sprite):
					_anim_sprite.pause()
					# 規格要求：折返後從 ART-SP-29 f7（貼地幀）起接，而非 f5
					_anim_sprite.frame = 7

		"leg2":
			var step2: float = minf(_charge_dist_remaining, dash_spd * delta)
			var res2: Dictionary = _cavalry_charge_substep_move(_action_dir, step2, mult, stun_m, kb)
			_charge_dist_remaining -= maxf(float(res2["moved"]), step2 * 0.5)
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge":
				var frac2: float = clampf(1.0 - (_charge_dist_remaining / maxf(0.1, dash_dist)), 0.0, 1.0)
				_anim_sprite.frame = 7 + clampi(int(frac2 * 4.0), 0, 3)
			if bool(res2["hit_wall"]) or _charge_dist_remaining <= 0.05:
				_cav_charge_phase = "recovery"
				_cav_phase_timer = 0.0

		"recovery":
			_move_with_velocity(_compute_knockback_velocity())
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_charge":
				var rf: int = clampi(11 + int((_cav_phase_timer / maxf(0.01, rec_dur)) * 4.0), 11, 14)
				_anim_sprite.frame = rf
			if _cav_phase_timer >= rec_dur:
				_skill_cooldowns["charge"] = data.get_skill_float("charge", "cd", 7.0) + randf_range(0.0, mob_attack_cd_jitter_max)
				_finish_current_action(true)


## Skill 2：breakthrough（突圍整隊）— ART-SP-27 + ART-SP-36，2.5m 震開 kb 1.5m（不破盾）+50% 移速 2.0s + 免減速 1.5s（不解泥沼鎖）
func _start_cavalry_v2_breakthrough() -> void:
	_active_action_name = "breakthrough"
	_action_timer = 0.0
	_action_windup = 0.16
	_action_total = 0.42
	_action_fired = false
	_action_glint_fired = true
	_use_frame_driven_attack = false
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_cavalry_breakthrough_cast()
	_play_sprite_anim(&"skill_sweep")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.4
		_anim_sprite.play()


func _tick_cavalry_v2_breakthrough(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		var rad: float = data.get_skill_float("breakthrough", "radius", 2.5)
		var mult: float = data.get_skill_float("breakthrough", "mult", 1.0)
		var stun_m: float = data.get_skill_float("breakthrough", "stun_mult", 1.0)
		var kb: float = data.get_skill_float("breakthrough", "kb", 1.5)
		var spd_bonus: float = data.get_skill_float("breakthrough", "speed_bonus", 0.50)
		var spd_dur: float = data.get_skill_float("breakthrough", "speed_duration", 2.0)
		var imm_dur: float = data.get_skill_float("breakthrough", "slow_immune_duration", 1.5)
		# ART-SP-36：金色橫掃弧光 VFX
		CombatJuice.spawn_vfx_slot("vfx_cavalry_sweep_arc_gold", global_position + Vector3(0.0, 0.55, 0.0), _facing_dir)
		if is_instance_valid(status_manager):
			status_manager.apply_status("cavalry_haste", spd_dur, 0.0, spd_bonus, false)
			status_manager.apply_status("slow_immune", imm_dur, 0.0, 1.0, false)
		var dmg: float = _get_effective_damage() * mult
		for t3 in _collect_hostile_targets():
			var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
			if d > rad:
				continue
			var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
			pkt.cannot_guard_break_front = true
			pkt.set_source_position(global_position)
			var prev_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
			if t3.has_method("receive_damage"):
				t3.call("receive_damage", pkt)
			if ArenaManager.is_stage_telemetry_active():
				var post_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
				if post_kb_t > prev_kb_t + 0.01:
					ArenaManager.stage_telemetry.record_cavalry_kb_unit()
	if _action_timer >= _action_total:
		_skill_cooldowns["breakthrough"] = data.get_skill_float("breakthrough", "cd", 6.5) + randf_range(0.0, mob_attack_cd_jitter_max)
		_finish_current_action(true)


# ==============================================================================
# SPITTER-01 v2：腐化刺兵（enemy_lancer）貫穿主刺＋背後 4 發分海骨刺＋撤退整隊
# ==============================================================================

func on_spitter_main_spike_parried() -> void:
	if data == null or data.unit_id != "enemy_lancer":
		return
	if _active_action_name == "pierce_spike":
		_cancel_current_action()
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_spitter_pierce_parried()
	special_parry_override(
		"pierce_spike",
		data.get_skill_float("pierce_spike", "parry_stagger", 1.8),
		data.get_skill_float("pierce_spike", "parry_vuln", 0.30),
		data.get_skill_float("pierce_spike", "cd", 6.5)
	)


func _can_cast_spitter_retreat() -> bool:
	if not _skill_ready("spike_retreat"):
		return false
	var min_m: int = int(data.get_skill_float("spike_retreat", "min_melee", 2.0))
	var rad: float = data.get_skill_float("spike_retreat", "radius", 2.5)
	var recent_sec: float = data.get_skill_float("spike_retreat", "recent_melee_sec", 1.0)
	return _cav_last_melee_dmg_age <= recent_sec and _count_nearby_hostile_melee_within(rad) >= min_m


func _start_spitter_v2_pierce(target: Node3D) -> void:
	_active_action_name = "pierce_spike"
	_spitter_pierce_target = target
	_spitter_pierce_glint_fired = false
	_action_timer = 0.0
	_action_windup = data.get_skill_float("pierce_spike", "windup", 0.70)
	_action_total = _action_windup + data.get_skill_float("pierce_spike", "recovery", 0.40)
	_action_fired = false
	_use_frame_driven_attack = false
	_action_dir = _dir_to(target) if (target != null and is_instance_valid(target)) else _facing_dir
	if _action_dir.length_squared() < 0.0001:
		_action_dir = Vector3.LEFT if data.faction == "enemy" else Vector3.RIGHT
	_action_dir = Vector3(_action_dir.x, 0.0, _action_dir.z).normalized()
	_facing_dir = _action_dir
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_spitter_pierce_cast()
	_play_sprite_anim(&"skill_stab_spike_burst")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.pause()
		_anim_sprite.frame = 0


func _tick_spitter_v2_pierce(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	var windup: float = _action_windup
	var flash_lead: float = data.get_skill_float("pierce_spike", "flash_lead", 0.30)
	var main_range: float = data.get_skill_float("pierce_spike", "main_range", 7.5)

	if not _action_fired:
		# 前搖期間若鎖定目標死亡或閃出有效範圍（> 7.5m）：提前收手進入 1.5s 短冷卻
		if _spitter_pierce_target != null:
			var t_dead_or_gone: bool = not is_instance_valid(_spitter_pierce_target)
			if not t_dead_or_gone:
				var tn: Node3D = _spitter_pierce_target as Node3D
				if (tn.has_method("is_alive") and tn.call("is_alive") != true) or Vector2(tn.global_position.x - global_position.x, tn.global_position.z - global_position.z).length() > main_range + 0.5:
					t_dead_or_gone = true
				else:
					_action_dir = _dir_to(tn)
					_facing_dir = _action_dir
			if t_dead_or_gone:
				_skill_cooldowns["pierce_spike"] = data.get_skill_float("pierce_spike", "short_cd", 1.5) + randf_range(0.0, mob_attack_cd_jitter_max)
				_finish_current_action(false)
				return

		# ART-SP-87 拉伸 hold 對齊 0.70s 前搖（f0..f3 起勢，f4 蓄力停幀，f5 準備刺出）
		if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_stab_spike_burst":
			var ratio: float = clampf(_action_timer / maxf(0.01, windup), 0.0, 1.0)
			if ratio < 0.32:
				_anim_sprite.frame = clampi(int((ratio / 0.32) * 4.0), 0, 3)
			elif ratio < 0.90:
				_anim_sprite.frame = 4
			else:
				_anim_sprite.frame = 5

		# 最後 0.30s 黃色閃光＋時機圈
		if not _spitter_pierce_glint_fired and _action_timer >= maxf(0.0, windup - flash_lead):
			_spitter_pierce_glint_fired = true
			var glint_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.38) + Vector3(0.0, data.collision_height * special_visual_scale * 0.78, 0.0)
			CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _facing_dir)
			CombatJuice.spawn_parry_timing_ring(glint_pos, flash_lead, Color(1.0, 0.90, 0.22, 1.0), 1.35)

		if _action_timer >= windup:
			_action_fired = true
			if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_stab_spike_burst":
				_anim_sprite.frame = 6
			var parent_node: Node = get_parent()
			if parent_node != null:
				var eff_dmg: float = _get_effective_damage()
				var p_mult: float = data.get_skill_float("pierce_spike", "primary_mult", 2.0)
				var f_mult: float = data.get_skill_float("pierce_spike", "fan_mult", 0.8)
				var fan_spec: Dictionary = {
					"damage": eff_dmg * f_mult,
					"speed": data.get_skill_float("pierce_spike", "fan_speed", 14.0),
					"range": data.get_skill_float("pierce_spike", "fan_range", 4.5),
					"kb": data.get_skill_float("pierce_spike", "fan_kb", 2.5),
					"stun_mult": data.get_skill_float("pierce_spike", "stun_mult", 1.0),
				}
				var launch_pos: Vector3 = global_position + _action_dir * (collision_radius + 0.35)
				AiProjectile.spawn_pierce_main_spike(
					parent_node,
					launch_pos,
					_action_dir,
					self,
					data.faction,
					eff_dmg * p_mult,
					data.get_skill_float("pierce_spike", "stun_mult", 1.0),
					data.get_skill_float("pierce_spike", "main_speed", 22.0),
					main_range,
					data.get_skill_float("pierce_spike", "interrupt_dur", 0.40),
					fan_spec
				)
	else:
		# 收招 0.40s（f7..f11）
		if is_instance_valid(_anim_sprite) and _anim_sprite.animation == &"skill_stab_spike_burst":
			var rec_dur: float = maxf(0.01, _action_total - windup)
			var rf: float = clampf((_action_timer - windup) / rec_dur, 0.0, 1.0)
			_anim_sprite.frame = clampi(7 + int(rf * 5.0), 7, 11)
		if _action_timer >= _action_total:
			_skill_cooldowns["pierce_spike"] = data.get_skill_float("pierce_spike", "cd", 6.5) + randf_range(0.0, mob_attack_cd_jitter_max)
			_finish_current_action(true)


func _pick_spitter_retreat_dir() -> Vector3:
	var sum_pos := Vector3.ZERO
	var cnt: int = 0
	for t3 in _collect_hostile_targets():
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d <= 4.5:
			sum_pos += t3.global_position
			cnt += 1
	var away := Vector3.ZERO
	if cnt > 0:
		var centroid: Vector3 = sum_pos / float(cnt)
		away = Vector3(global_position.x - centroid.x, 0.0, global_position.z - centroid.z)
	if away.length_squared() < 0.0001:
		away = -_facing_dir
	away = Vector3(away.x, 0.0, away.z).normalized() if away.length_squared() > 0.0001 else Vector3.RIGHT
	# 撞牆時依序嘗試 0° → ±45° → ±90°
	var best_dir: Vector3 = away
	var best_walk: float = -1.0
	for deg in [0.0, 45.0, -45.0, 90.0, -90.0]:
		var cand: Vector3 = away.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
		var wd: float = _measure_walkable_dist(global_position, cand, 4.0, ArenaManager.UNIT_WALL_INSET)
		if wd >= 2.0:
			return cand
		if wd > best_walk:
			best_walk = wd
			best_dir = cand
	return best_dir


func _start_spitter_v2_retreat() -> void:
	_active_action_name = "spike_retreat"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("spike_retreat", "windup", 0.20)
	_action_total = _action_windup + 0.24
	_action_fired = false
	_use_frame_driven_attack = false
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_spitter_retreat_cast()
	_play_sprite_anim(&"skill_ground_spikes")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.speed_scale = 1.4
		_anim_sprite.play()


func _tick_spitter_v2_retreat(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		var rad: float = data.get_skill_float("spike_retreat", "radius", 2.5)
		var mult: float = data.get_skill_float("spike_retreat", "mult", 1.0)
		var kb: float = data.get_skill_float("spike_retreat", "kb", 1.5)
		var stun_m: float = data.get_skill_float("spike_retreat", "stun_mult", 1.0)
		var spd_bonus: float = data.get_skill_float("spike_retreat", "speed_bonus", 0.40)
		var spd_dur: float = data.get_skill_float("spike_retreat", "speed_duration", 1.8)
		# ART-SP-94：地面骨刺破土特效
		CombatJuice.spawn_vfx_slot("vfx_lancer_ground_spike_erupt", global_position + Vector3(0.0, 0.25, 0.0), _facing_dir)
		var dmg: float = _get_effective_damage() * mult
		for t3 in _collect_hostile_targets():
			var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
			if d > rad:
				continue
			var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, stun_m, true, kb)
			pkt.cannot_guard_break_front = true
			pkt.set_source_position(global_position)
			var prev_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
			if t3.has_method("receive_damage"):
				t3.call("receive_damage", pkt)
			if ArenaManager.is_stage_telemetry_active():
				var post_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
				if post_kb_t > prev_kb_t + 0.01:
					ArenaManager.stage_telemetry.record_spitter_kb_unit()
		_spitter_retreat_dir = _pick_spitter_retreat_dir()
		_spitter_retreat_timer = spd_dur
		if is_instance_valid(status_manager):
			status_manager.apply_status("spitter_retreat_haste", spd_dur, 0.0, spd_bonus, false)
	if _action_timer >= _action_total:
		_skill_cooldowns["spike_retreat"] = data.get_skill_float("spike_retreat", "cd", 6.5) + randf_range(0.0, mob_attack_cd_jitter_max)
		_finish_current_action(true)


# ==============================================================================
# MAGE-04：腐化術士新技能「索命咒」（death_curse）引導＋鎖鏈／咒印／打斷清理
# ==============================================================================

func _exit_tree() -> void:
	if _death_curse_target != null or not _death_curse_tether_tiles.is_empty() or _death_curse_mark_sprite != null or _death_curse_cap_mage != null or _death_curse_cap_target != null:
		_end_death_curse(false, "")


func _pick_mage_death_curse_target() -> Node3D:
	if data == null:
		return null
	var cast_rng: float = data.get_skill_float("death_curse", "cast_range", 8.5)
	var best: Node3D = null
	var best_d: float = INF
	var my_id: int = get_instance_id()
	for t3 in _collect_hostile_targets():
		if not _is_target_tank(t3):
			continue
		var ud: Variant = t3.get("data")
		if ud is UnitData and (ud as UnitData).is_boss:
			continue
		if t3.has_meta("_death_curse_owner_id"):
			var owner_id: int = int(t3.get_meta("_death_curse_owner_id"))
			if owner_id != my_id:
				continue
		var d_xz: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d_xz > cast_rng:
			continue
		if d_xz < best_d:
			best_d = d_xz
			best = t3
	return best


func _start_mage_death_curse(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	_active_action_name = "death_curse"
	_death_curse_target = target
	_death_curse_elapsed = 0.0
	_death_curse_tick_acc = 0.0
	_death_curse_hero_basic_dmg = 0.0
	_death_curse_anim_elapsed = 0.0
	_death_curse_start_done = false
	_death_curse_vfx_elapsed = 0.0
	_pending_curse_interrupt_source = ""
	_action_timer = 0.0
	_action_windup = 0.0
	_action_total = data.get_skill_float("death_curse", "max_duration", 15.0)
	_action_fired = true
	_action_glint_fired = true
	_use_frame_driven_attack = false
	_face_target(target)
	target.set_meta("_death_curse_owner_id", get_instance_id())
	# v3.4：death_curse 改上限 6.0s（12 跳）＋ root 強控（移除 80% 緩速），自然結束與打斷皆留 2.0s root + 2.0s 破甲
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm != null:
		var ab_bonus: float = data.get_skill_float("death_curse", "armor_break_bonus", 0.25)
		sm.apply_status("root", 2.0, 0.0, 1.0, false)
		if sm.apply_status("corrupt_armor_break", 6.5, 0.0, ab_bonus, false):
			sm.set_status_applier("corrupt_armor_break", false, data.faction, data.unit_id)
			if ArenaManager.is_stage_telemetry_active():
				ArenaManager.stage_telemetry.record_mage_armor_break_application()
		if sm.apply_status("death_curse_dot", 1.0, 0.0, 1.0, false):
			sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)
	_play_sprite_anim(&"skill_death_curse_channel_start")
	if is_instance_valid(_anim_sprite):
		_anim_sprite.play(&"skill_death_curse_channel_start")
	_spawn_death_curse_vfx(target)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_mage_curse_cast(target)


func _interrupt_death_curse(by_source: String) -> void:
	if _active_action_name != "death_curse":
		return
	_end_death_curse(true, by_source)


func _tick_mage_death_curse(delta: float) -> void:
	velocity = Vector3.ZERO
	if _death_curse_target == null or not is_instance_valid(_death_curse_target) or _death_curse_target.is_queued_for_deletion():
		_end_death_curse(false, "")
		return
	if _death_curse_target.has_method("is_alive") and _death_curse_target.call("is_alive") != true:
		_end_death_curse(false, "")
		return
	var break_rng: float = data.get_skill_float("death_curse", "break_range", 10.0)
	var max_dur: float = data.get_skill_float("death_curse", "max_duration", 15.0)
	var dist_xz: float = Vector2(_death_curse_target.global_position.x - global_position.x, _death_curse_target.global_position.z - global_position.z).length()
	if dist_xz > break_rng or _death_curse_elapsed >= max_dur:
		_end_death_curse(false, "")
		return

	_face_target(_death_curse_target)
	_death_curse_elapsed += delta
	_death_curse_anim_elapsed += delta
	_death_curse_vfx_elapsed += delta

	if not _death_curse_start_done and _death_curse_anim_elapsed >= 4.0 / 12.0:
		_death_curse_start_done = true
		if is_instance_valid(_anim_sprite) and _anim_sprite.sprite_frames != null and _anim_sprite.sprite_frames.has_animation(&"skill_death_curse_channel_loop"):
			_anim_sprite.play(&"skill_death_curse_channel_loop")

	var sm: StatusManager = _death_curse_target.get_node_or_null("StatusManager") as StatusManager
	if sm != null:
		var ab_bonus: float = data.get_skill_float("death_curse", "armor_break_bonus", 0.25)
		sm.refresh_root_silent(1.0)
		sm.apply_status("corrupt_armor_break", 1.0, 0.0, ab_bonus, false)
		sm.set_status_applier("corrupt_armor_break", false, data.faction, data.unit_id)
		sm.apply_status("death_curse_dot", 1.0, 0.0, 1.0, false)
		sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)

	var tick_iv: float = data.get_skill_float("death_curse", "tick_interval", 0.5)
	_death_curse_tick_acc += delta
	while _death_curse_tick_acc >= tick_iv:
		_death_curse_tick_acc -= tick_iv
		if _death_curse_target == null or not is_instance_valid(_death_curse_target):
			break
		var eff_hp_v: Variant = _death_curse_target.get("effective_max_hp")
		var tgt_max_hp: float = float(eff_hp_v) if (eff_hp_v != null and float(eff_hp_v) > 0.0) else 100.0
		var pct: float = data.get_skill_float("death_curse", "hp_pct_per_tick", 0.04)
		var raw_tick: float = tgt_max_hp * pct
		var vuln_m: float = sm.get_vulnerability_multiplier() if sm != null else 1.0
		var tick_dmg: float = raw_tick * vuln_m
		if sm != null:
			sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)
			sm.dot_tick.emit("death_curse_dot", tick_dmg)

	_update_death_curse_vfx(_death_curse_target)


func _end_death_curse(was_interrupted: bool, by_source: String) -> void:
	var tgt: Node3D = _death_curse_target
	var break_mid := Vector3(global_position.x, 1.0, global_position.z)
	if tgt != null and is_instance_valid(tgt):
		break_mid = (global_position + tgt.global_position) * 0.5
		break_mid.y = 1.0
		if tgt.has_meta("_death_curse_owner_id") and int(tgt.get_meta("_death_curse_owner_id")) == get_instance_id():
			tgt.remove_meta("_death_curse_owner_id")
		var sm: StatusManager = tgt.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			sm.remove_status("death_curse_slow")
			sm.remove_status("death_curse_dot")
			# v3.4：自然結束與所有打斷皆延續 2.0s root + 固定 2.0s corrupt_armor_break
			var r_linger: float = data.get_skill_float("death_curse", "root_linger", 2.0) if data != null else 2.0
			sm.refresh_root_silent(r_linger)
			var linger: float = data.get_skill_float("death_curse", "armor_break_linger", 2.0) if data != null else 2.0
			sm.cap_status_remaining("corrupt_armor_break", linger)

	_clear_death_curse_vfx()

	if was_interrupted:
		_spawn_death_curse_break_vfx(break_mid)
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_mage_curse_interrupted(by_source)

	var was_active: bool = (_active_action_name == "death_curse")
	_death_curse_target = null
	_death_curse_elapsed = 0.0
	_death_curse_tick_acc = 0.0
	_death_curse_hero_basic_dmg = 0.0
	_death_curse_start_done = false
	_pending_curse_interrupt_source = ""
	if data != null and (was_active or tgt != null):
		_skill_cooldowns["death_curse"] = data.get_skill_float("death_curse", "cd", 8.0)
	if was_active:
		_finish_current_action(false)


func _get_death_curse_mage_hand_pos() -> Vector3:
	return global_position + _facing_dir * 0.55 + Vector3(0.0, 1.05, 0.0)


func _spawn_death_curse_vfx(target: Node3D) -> void:
	_clear_death_curse_vfx()
	var host: Node = get_parent()
	if host == null:
		return
	var cap_m_tex: Texture2D = load("res://assets/vfx/specials/vfx_death_curse_tether_cap_mage_1x8.png") as Texture2D
	if cap_m_tex != null:
		var cm := Sprite3D.new()
		cm.name = "DeathCurseCapMage"
		cm.texture = cap_m_tex
		cm.hframes = 8
		cm.vframes = 1
		cm.frame = 0
		cm.pixel_size = 0.011
		cm.offset = Vector2(-24.0, 0.0)
		cm.shaded = false
		cm.transparent = true
		cm.double_sided = true
		cm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		cm.render_priority = 26
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cm.add_to_group("arena_transient_fx")
		host.add_child(cm)
		_death_curse_cap_mage = cm

	var cap_t_tex: Texture2D = load("res://assets/vfx/specials/vfx_death_curse_tether_cap_target_1x8.png") as Texture2D
	if cap_t_tex != null:
		var ct := Sprite3D.new()
		ct.name = "DeathCurseCapTarget"
		ct.texture = cap_t_tex
		ct.hframes = 8
		ct.vframes = 1
		ct.frame = 0
		ct.pixel_size = 0.011
		ct.offset = Vector2(24.0, 0.0)
		ct.shaded = false
		ct.transparent = true
		ct.double_sided = true
		ct.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ct.render_priority = 26
		ct.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ct.add_to_group("arena_transient_fx")
		host.add_child(ct)
		_death_curse_cap_target = ct

	var mark_tex: Texture2D = load("res://assets/vfx/specials/vfx_death_curse_mark_red_1x8.png") as Texture2D
	if mark_tex != null:
		var mk := Sprite3D.new()
		mk.name = "DeathCurseMark"
		mk.texture = mark_tex
		mk.hframes = 8
		mk.vframes = 1
		mk.frame = 0
		mk.pixel_size = 0.0095
		mk.axis = Vector3.AXIS_Y
		mk.shaded = false
		mk.transparent = true
		mk.double_sided = true
		mk.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mk.render_priority = -4
		mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mk.add_to_group("arena_transient_fx")
		host.add_child(mk)
		_death_curse_mark_sprite = mk

	_update_death_curse_vfx(target)


func _update_death_curse_vfx(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var host: Node = get_parent()
	if host == null:
		return
	var start_p: Vector3 = _get_death_curse_mage_hand_pos()
	var end_p: Vector3 = Vector3(target.global_position.x, 1.0, target.global_position.z)
	var diff := Vector3(end_p.x - start_p.x, 0.0, end_p.z - start_p.z)
	var dist: float = diff.length()
	var angle_y: float = atan2(-diff.z, diff.x)
	var frame_tether: int = int(_death_curse_vfx_elapsed * 12.0) % 8
	var frame_mark: int = int(_death_curse_vfx_elapsed * 10.0) % 8

	if _death_curse_cap_mage != null and is_instance_valid(_death_curse_cap_mage):
		_death_curse_cap_mage.global_position = start_p
		_death_curse_cap_mage.rotation = Vector3(0.0, angle_y, 0.0)
		_death_curse_cap_mage.frame = frame_tether
	if _death_curse_cap_target != null and is_instance_valid(_death_curse_cap_target):
		_death_curse_cap_target.global_position = end_p
		_death_curse_cap_target.rotation = Vector3(0.0, angle_y, 0.0)
		_death_curse_cap_target.frame = frame_tether
	if _death_curse_mark_sprite != null and is_instance_valid(_death_curse_mark_sprite):
		_death_curse_mark_sprite.global_position = Vector3(target.global_position.x, 0.04, target.global_position.z)
		_death_curse_mark_sprite.frame = frame_mark

	var tile_tex: Texture2D = load("res://assets/vfx/specials/vfx_death_curse_tether_red_1x8.png") as Texture2D
	if tile_tex == null:
		return
	var tile_px: float = 0.0055
	var tile_world_len: float = 512.0 * tile_px
	var needed: int = maxi(1, int(ceil(dist / maxf(0.1, tile_world_len))))
	while _death_curse_tether_tiles.size() < needed:
		var sp := Sprite3D.new()
		sp.name = "DeathCurseTetherTile_%d" % _death_curse_tether_tiles.size()
		sp.texture = tile_tex
		sp.hframes = 8
		sp.vframes = 1
		sp.region_enabled = true
		sp.pixel_size = tile_px
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 25
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.add_to_group("arena_transient_fx")
		host.add_child(sp)
		_death_curse_tether_tiles.append(sp)
	var dir_n: Vector3 = diff / maxf(0.001, dist)
	for i in range(_death_curse_tether_tiles.size()):
		var tile: Sprite3D = _death_curse_tether_tiles[i]
		if not is_instance_valid(tile):
			continue
		if i >= needed:
			tile.visible = false
			continue
		var seg_start: float = float(i) * tile_world_len
		var seg_len: float = minf(tile_world_len, maxf(0.05, dist - seg_start))
		var seg_px_w: float = clampf(seg_len / tile_px, 1.0, 512.0)
		tile.visible = true
		tile.region_rect = Rect2(float(frame_tether) * 512.0, 0.0, seg_px_w, 64.0)
		tile.global_position = start_p + dir_n * (seg_start + seg_len * 0.5)
		tile.rotation = Vector3(0.0, angle_y, 0.0)


func _clear_death_curse_vfx() -> void:
	for tile in _death_curse_tether_tiles:
		if tile != null and is_instance_valid(tile):
			tile.queue_free()
	_death_curse_tether_tiles.clear()
	if _death_curse_cap_mage != null and is_instance_valid(_death_curse_cap_mage):
		_death_curse_cap_mage.queue_free()
	_death_curse_cap_mage = null
	if _death_curse_cap_target != null and is_instance_valid(_death_curse_cap_target):
		_death_curse_cap_target.queue_free()
	_death_curse_cap_target = null
	if _death_curse_mark_sprite != null and is_instance_valid(_death_curse_mark_sprite):
		_death_curse_mark_sprite.queue_free()
	_death_curse_mark_sprite = null


func _spawn_death_curse_break_vfx(world_pos: Vector3) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/specials/vfx_death_curse_break_1x6.png",
		world_pos,
		6,
		24.0,
		0.011,
		_facing_dir,
		host
	)


# ==============================================================================
# SP-REWORK-v3.4：共用真傷／root 視覺／六隻特種兵三角剋制新技能實作
# ==============================================================================

## v3.4 統一真傷工具：無視一般減傷、舉盾減傷與所有護盾（含 holy_beacon），遵守 battle_frenzy 1 HP 鎖血；傷害與擊殺歸屬施放者
func apply_true_damage(amount: float, p_attacker: Variant, p_faction: String, cause: String = "") -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var prev_hp: float = current_hp
	var lock_one_hp: bool = is_instance_valid(status_manager) and status_manager.has_death_prevention()
	if lock_one_hp:
		current_hp = maxf(1.0, current_hp - amount)
	else:
		current_hp = maxf(0.0, current_hp - amount)
	var effective_td: float = maxf(0.0, prev_hp - current_hp)
	if effective_td <= 0.0:
		return 0.0

	var from_hero_g: bool = (p_attacker != null and is_instance_valid(ArenaManager.hero) and p_attacker == ArenaManager.hero) or (p_faction == "player")
	var att_uid: String = ""
	var att_side: String = p_faction
	if from_hero_g:
		att_side = "ally"
		last_killer_id = "hero"
		last_killer_side = "ally"
	elif p_attacker != null and is_instance_valid(p_attacker):
		var aud: Variant = p_attacker.get("data")
		if aud is UnitData:
			att_uid = (aud as UnitData).unit_id
			att_side = (aud as UnitData).faction
			last_killer_id = att_uid
			last_killer_side = att_side
		else:
			last_killer_id = cause if not cause.is_empty() else "true_dmg"
	else:
		last_killer_id = cause if not cause.is_empty() else "true_dmg"

	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_unit_damage(data.faction, data.unit_id, effective_td, from_hero_g, "other" if from_hero_g else "", att_side, att_uid)
		ArenaManager.stage_telemetry.record_true_damage(effective_td)
	if data != null and data.is_boss and ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		var is_p2: bool = (_stone_slime_behavior != null and _stone_slime_behavior.phase >= 2) or (current_hp <= effective_max_hp * 0.5)
		ArenaManager.boss_telemetry.record_boss_damage(effective_td, from_hero_g, 0, "other" if from_hero_g else "", att_uid, is_p2)
	_hurt_flash_timer = maxf(_hurt_flash_timer, CombatJuice.HIT_FLASH_SEC)
	GameEvents.damage_number_requested.emit(effective_td, global_position + Vector3(0.0, data.collision_height + 0.35, 0.0), "crit")
	if current_hp <= 0.0:
		if is_dummy_immortal:
			current_hp = effective_max_hp
			return effective_td
		_die()
	return effective_td


## v3.4：聖火信標獨立護盾槽（不覆蓋 magic_spring_shield，擋不住 30% 真傷）
func apply_holy_beacon_shield(amount: float, duration: float = 4.0) -> void:
	if is_dead or amount <= 0.0 or (data != null and data.is_boss):
		return
	if amount >= holy_beacon_shield:
		holy_beacon_shield = amount
	holy_beacon_timer = maxf(holy_beacon_timer, duration)


## v3.4：root 定身時強制放下人類盾兵舉盾（絕不觸發自然結束盾擊波）
func _force_drop_shield_v2_no_wave() -> void:
	if not _shield_v2_guard_active:
		return
	_shield_v2_guard_active = false
	_shield_v2_guard_timer = 0.0
	_shield_v2_raw_taken = 0.0
	_shield_v2_front_dmg = 0.0
	_shield_v2_back_dmg = 0.0
	_clear_shield_v2_barrier_vfx()
	_clear_shield_v2_taunts()
	if data != null:
		_skill_cooldowns["raise_shield_v2"] = data.get_skill_float("raise_shield_v2", "cd", 10.0)


## specials_v33：腳底定身鎖鏈環 Sprite3D（vfx_root_chain_ring_1x8，10fps，循環，單位下方）
func _update_root_vfx(delta: float) -> void:
	var has_r: bool = not is_dead and is_instance_valid(status_manager) and status_manager.has_status("root")
	if not has_r:
		if _root_vfx_sprite != null and is_instance_valid(_root_vfx_sprite):
			_root_vfx_sprite.visible = false
		return
	_root_vfx_elapsed += delta
	if _root_vfx_sprite == null or not is_instance_valid(_root_vfx_sprite):
		var tex: Texture2D = load("res://assets/vfx/specials/vfx_root_chain_ring_1x8.png") as Texture2D
		if tex == null:
			return
		var sp := Sprite3D.new()
		sp.name = "RootBindRing"
		sp.texture = tex
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = 0.0072
		sp.axis = Vector3.AXIS_Y
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = -3
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp)
		sp.position = Vector3(0.0, 0.05, 0.0)
		_root_vfx_sprite = sp
	_root_vfx_sprite.visible = true
	_root_vfx_sprite.frame = int(_root_vfx_elapsed * 10.0) % 8


func _clear_root_vfx() -> void:
	if _root_vfx_sprite != null and is_instance_valid(_root_vfx_sprite):
		_root_vfx_sprite.visible = false
	if _holy_beacon_bubble_sprite != null and is_instance_valid(_holy_beacon_bubble_sprite):
		_holy_beacon_bubble_sprite.visible = false


## specials_v33：友軍身上聖火信標護盾泡泡循環（vfx_holy_beacon_shield_bubble_1x8，256x256, 8f, 10fps, pivot=128,150, loop=yes）
func _update_holy_beacon_bubble_vfx(delta: float) -> void:
	var show_b: bool = not is_dead and holy_beacon_timer > 0.0 and holy_beacon_shield > 0.0
	if not show_b:
		if _holy_beacon_bubble_sprite != null and is_instance_valid(_holy_beacon_bubble_sprite):
			_holy_beacon_bubble_sprite.visible = false
		return
	_holy_beacon_bubble_elapsed += delta
	if _holy_beacon_bubble_sprite == null or not is_instance_valid(_holy_beacon_bubble_sprite):
		var tex: Texture2D = load("res://assets/vfx/specials/vfx_holy_beacon_shield_bubble_1x8.png") as Texture2D
		if tex == null:
			return
		var sp := Sprite3D.new()
		sp.name = "HolyBeaconBubble"
		sp.texture = tex
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = 0.0082
		sp.offset = Vector2(0.0, 22.0)
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 12
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp)
		sp.position = Vector3(0.0, 0.85, 0.0)
		_holy_beacon_bubble_sprite = sp
	_holy_beacon_bubble_sprite.visible = true
	_holy_beacon_bubble_sprite.frame = int(_holy_beacon_bubble_elapsed * 10.0) % 8


## 搜尋指定距離內最近敵對 is_flanker
func _pick_hostile_flanker(min_rng: float, max_rng: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for t3 in _collect_hostile_targets():
		var ud: Variant = t3.get("data")
		if not (ud is UnitData) or not (ud as UnitData).is_flanker:
			continue
		var d_xz: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d_xz < min_rng or d_xz > max_rng:
			continue
		if d_xz < best_d:
			best_d = d_xz
			best = t3
	return best


# --- [1] 人類盾兵 shield_throw（最高優先、黃色可 PARRY、連鎖 3 名敵對 is_flanker） ---
func _start_shield_throw_action(target: Node3D) -> void:
	_active_action_name = "shield_throw"
	_action_timer = 0.0
	_action_windup = data.get_skill_float("shield_throw", "windup", 0.35)
	_action_total = data.get_skill_float("shield_throw", "total", 0.65)
	_action_fired = false
	_action_glint_fired = false
	_use_frame_driven_attack = false
	_shield_leap_start = target.global_position
	_set_meta_target_node(target)
	_skill_cooldowns["shield_throw"] = data.get_skill_float("shield_throw", "cd", 7.0)
	_face_target(target)
	_play_sprite_anim(&"attack")


func _set_meta_target_node(t: Node3D) -> void:
	set_meta("_v34_skill_target", t)


func _tick_shield_throw_action(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_glint_fired and _action_timer >= maxf(0.0, _action_windup - 0.30):
		_action_glint_fired = true
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, global_position + Vector3(0.0, data.collision_height + 0.15, 0.0), _facing_dir)
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		var t_var: Variant = get_meta("_v34_skill_target", null)
		var tgt: Node3D = t_var as Node3D if (t_var != null and is_instance_valid(t_var) and t_var is Node3D) else _pick_hostile_flanker(0.5, 8.5)
		if tgt != null and get_parent() != null:
			AiProjectile.spawn_shield_throw(
				get_parent(),
				global_position,
				tgt,
				self,
				data.faction,
				data.get_skill_float("shield_throw", "proj_speed", 18.0),
				data.get_skill_float("shield_throw", "max_dist", 10.5),
				data.get_skill_float("shield_throw", "proj_radius", 0.45),
				int(data.get_skill_float("shield_throw", "max_bounces", 3.0)),
				data.get_skill_float("shield_throw", "bounce_radius", 5.0),
				data.get_skill_float("shield_throw", "true_dmg_pct", 0.30),
				data.get_skill_float("shield_throw", "root_duration", 2.0)
			)
	if _action_timer >= _action_total:
		_finish_current_action(true)


# --- [2] 腐化盾兵 shield_leap（最高優先、windup=0.15s、落地 2.1m 僅打敵對 is_flanker） ---
func _start_shield_leap_action(target: Node3D) -> void:
	_active_action_name = "shield_leap"
	_shield_leap_phase = "windup"
	_shield_leap_start = global_position
	_shield_leap_target_pos = ArenaManager.clamp_to_walkable_oval(Vector3(target.global_position.x, 0.0, target.global_position.z), 0.35)
	_shield_leap_elapsed = 0.0
	var dist: float = Vector2(_shield_leap_target_pos.x - _shield_leap_start.x, _shield_leap_target_pos.z - _shield_leap_start.z).length()
	var spd: float = data.get_skill_float("shield_leap", "leap_speed", 16.0)
	_shield_leap_dur = clampf(dist / maxf(1.0, spd), 0.10, 0.44)
	_shield_leap_arc = data.get_skill_float("shield_leap", "arc_height", 2.2)
	_shield_leap_cancelled_by_parry = false
	_action_timer = 0.0
	_action_windup = data.get_skill_float("shield_leap", "windup", 0.15)
	_action_total = _action_windup + _shield_leap_dur + data.get_skill_float("shield_leap", "recovery", 0.30)
	_action_fired = false
	_use_frame_driven_attack = false
	_skill_cooldowns["shield_leap"] = data.get_skill_float("shield_leap", "cd", 7.0)
	_face_target(target)
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, global_position + Vector3(0.0, data.collision_height + 0.15, 0.0), _facing_dir)
	_play_sprite_anim(&"attack")


func _tick_shield_leap_action(delta: float) -> void:
	if _shield_leap_phase == "windup":
		_move_with_velocity(_compute_knockback_velocity())
		if _action_timer >= _action_windup:
			_shield_leap_phase = "leap"
			_shield_leap_elapsed = 0.0
			_shield_leap_start = global_position
	elif _shield_leap_phase == "leap":
		_shield_leap_elapsed += delta
		var frac: float = clampf(_shield_leap_elapsed / maxf(0.05, _shield_leap_dur), 0.0, 1.0)
		var next_xz: Vector3 = _shield_leap_start.lerp(_shield_leap_target_pos, frac)
		next_xz.y = 0.0
		var clamped_xz: Vector3 = ArenaManager.clamp_to_walkable_oval(next_xz, 0.35)
		var hit_wall: bool = clamped_xz.distance_to(next_xz) > 0.05
		global_position = clamped_xz
		if is_instance_valid(visual_root):
			visual_root.position.y = sin(frac * PI) * _shield_leap_arc
		if frac >= 1.0 or hit_wall:
			_shield_leap_phase = "recovery"
			if is_instance_valid(visual_root):
				visual_root.position.y = 0.0
			_execute_shield_leap_aoe()
	else:
		_move_with_velocity(_compute_knockback_velocity())
	if _action_timer >= _action_total:
		_shield_leap_phase = ""
		_finish_current_action(true)


func _execute_shield_leap_aoe() -> void:
	var aoe_r: float = data.get_skill_float("shield_leap", "aoe_radius", 2.1)
	var td_pct: float = data.get_skill_float("shield_leap", "true_dmg_pct", 0.30)
	var r_dur: float = data.get_skill_float("shield_leap", "root_duration", 2.0)
	# specials_v33：vfx_shield_leap_landing_1x8（512x512, 8f, 16fps, hit=3, pivot=256,270, loop=no），依半徑 2.1m 縮放
	var leap_tex: Texture2D = load("res://assets/vfx/specials/vfx_shield_leap_landing_1x8.png") as Texture2D
	if leap_tex != null and get_parent() != null:
		var sp := Sprite3D.new()
		sp.name = "ShieldLeapLandingVfx"
		sp.texture = leap_tex
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = (aoe_r * 2.0) / 512.0
		sp.offset = Vector2(0.0, 14.0)
		sp.axis = Vector3.AXIS_Y
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = -2
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.add_to_group("arena_transient_fx")
		get_parent().add_child(sp)
		sp.global_position = Vector3(global_position.x, 0.07, global_position.z)
		var tw := sp.create_tween()
		tw.tween_method(func(idx: float) -> void:
			if is_instance_valid(sp):
				sp.frame = clampi(int(idx), 0, 7)
		, 0.0, 7.99, 8.0 / 16.0)
		tw.tween_callback(sp.queue_free)
	if _shield_leap_cancelled_by_parry:
		return
	for t3 in _collect_hostile_targets():
		var ud: Variant = t3.get("data")
		if not (ud is UnitData) or not (ud as UnitData).is_flanker:
			continue
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > aoe_r:
			continue
		if t3.has_method("apply_true_damage"):
			var t_hp: float = float(t3.get("current_hp")) if t3.get("current_hp") != null else 0.0
			t3.call("apply_true_damage", maxf(0.0, t_hp * td_pct), self, data.faction, "shield_leap")
		var sm: StatusManager = t3.get_node_or_null("StatusManager") as StatusManager
		if sm != null and is_instance_valid(t3) and (not t3.has_method("is_alive") or bool(t3.call("is_alive"))):
			if sm.apply_status("root", r_dur, 0.0, 1.0, false) and ArenaManager.is_stage_telemetry_active():
				ArenaManager.stage_telemetry.record_root_applied()
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_shield_leap_hit()


# --- [4] 刺客 v3.4：ambush 直線突擊（is_caster 30%+root / 後備 is_ranged 15% 無 root）＋ blade_bounce（3.6x 3 跳） ---
func _pick_assassin_ambush_v34_target() -> Dictionary:
	var max_rng: float = data.get_skill_float("ambush", "max_range", 8.5)
	var best_caster: Node3D = null
	var best_caster_d: float = INF
	var best_ranged: Node3D = null
	var best_ranged_d: float = INF
	for t3 in _collect_hostile_targets():
		if is_instance_valid(ArenaManager.hero) and t3 == ArenaManager.hero:
			continue
		var ud: Variant = t3.get("data")
		if not (ud is UnitData):
			continue
		var udata: UnitData = ud as UnitData
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > max_rng:
			continue
		if udata.is_caster and d < best_caster_d:
			best_caster_d = d
			best_caster = t3
		elif udata.is_ranged and d < best_ranged_d:
			best_ranged_d = d
			best_ranged = t3
	if best_caster != null:
		return {"target": best_caster, "is_fallback": false}
	if best_ranged != null:
		return {"target": best_ranged, "is_fallback": true}
	return {"target": null, "is_fallback": false}


func _start_assassin_ambush_v34(target: Node3D, is_fallback: bool) -> void:
	_break_assassin_stealth()
	_active_action_name = "ambush_v34"
	_ambush_dash_target = target
	_ambush_is_fallback = is_fallback
	_ambush_dash_start = global_position
	_ambush_dash_end = ArenaManager.clamp_to_walkable_oval(Vector3(target.global_position.x, 0.0, target.global_position.z), 0.35)
	var dist: float = Vector2(_ambush_dash_end.x - _ambush_dash_start.x, _ambush_dash_end.z - _ambush_dash_start.z).length()
	var spd: float = data.get_skill_float("ambush", "dash_speed", 18.0)
	_ambush_dash_dur = clampf(dist / maxf(1.0, spd), 0.08, 0.55)
	_ambush_dash_elapsed = 0.0
	_action_timer = 0.0
	_action_windup = data.get_skill_float("ambush", "windup", 0.25)
	_action_total = _action_windup + _ambush_dash_dur + 0.15
	_action_fired = false
	_use_frame_driven_attack = false
	_skill_cooldowns["ambush"] = data.get_skill_float("ambush", "cd", 7.0)
	_face_target(target)
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, global_position + Vector3(0.0, data.collision_height + 0.15, 0.0), _facing_dir)
	_play_sprite_anim(&"attack")


func _tick_assassin_ambush_v34(delta: float) -> void:
	if _action_timer < _action_windup:
		_move_with_velocity(_compute_knockback_velocity())
		return
	if not _action_fired:
		if _ambush_dash_target != null and is_instance_valid(_ambush_dash_target):
			_ambush_dash_end = ArenaManager.clamp_to_walkable_oval(Vector3(_ambush_dash_target.global_position.x, 0.0, _ambush_dash_target.global_position.z), 0.35)
		_ambush_dash_elapsed += delta
		var frac: float = clampf(_ambush_dash_elapsed / maxf(0.05, _ambush_dash_dur), 0.0, 1.0)
		var pos: Vector3 = ArenaManager.clamp_to_walkable_oval(_ambush_dash_start.lerp(_ambush_dash_end, frac), 0.35)
		pos.y = 0.0
		global_position = pos
		if frac >= 1.0:
			_action_fired = true
			if _ambush_dash_target != null and is_instance_valid(_ambush_dash_target) and (not _ambush_dash_target.has_method("is_alive") or bool(_ambush_dash_target.call("is_alive"))):
				var t: Node3D = _ambush_dash_target
				var pct: float = data.get_skill_float("ambush", "fallback_true_dmg_pct", 0.15) if _ambush_is_fallback else data.get_skill_float("ambush", "true_dmg_pct", 0.30)
				if t.has_method("apply_true_damage"):
					var t_hp: float = float(t.get("current_hp")) if t.get("current_hp") != null else 0.0
					t.call("apply_true_damage", maxf(0.0, t_hp * pct), self, data.faction, "ambush")
				# 確保打斷 is_caster 引導技（即使目標有護盾亦算有效命中）
				if not _ambush_is_fallback and is_instance_valid(t) and (not t.has_method("is_alive") or bool(t.call("is_alive"))):
					var sm: StatusManager = t.get_node_or_null("StatusManager") as StatusManager
					if sm != null:
						var r_dur: float = data.get_skill_float("ambush", "root_duration", 2.0)
						if sm.apply_status("root", r_dur, 0.0, 1.0, false) and ArenaManager.is_stage_telemetry_active():
							ArenaManager.stage_telemetry.record_root_applied()
				CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_assassin_backstab_cross_1x6.png", t.global_position + Vector3(0.0, 0.9, 0.0), 6, 22.0, 0.011, _facing_dir)
	if _action_timer >= _action_total:
		_ambush_dash_target = null
		_finish_current_action(true)


func _start_assassin_blade_bounce(target: Node3D) -> void:
	_active_action_name = "blade_bounce"
	_blade_bounce_target = target
	_action_timer = 0.0
	_action_windup = data.get_skill_float("blade_bounce", "windup", 0.25)
	_action_total = _action_windup + 0.25
	_action_fired = false
	_use_frame_driven_attack = false
	_skill_cooldowns["blade_bounce"] = data.get_skill_float("blade_bounce", "cd", 4.5)
	_face_target(target)
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, global_position + Vector3(0.0, data.collision_height + 0.15, 0.0), _facing_dir)
	_play_sprite_anim(&"attack")


func _tick_assassin_blade_bounce(_delta: float) -> void:
	_move_with_velocity(_compute_knockback_velocity())
	if not _action_fired and _action_timer >= _action_windup:
		_action_fired = true
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_blade_bounce_cast()
		var base_dmg: float = _get_effective_damage() * data.get_skill_float("blade_bounce", "mult", 3.6)
		var bounce_r: float = data.get_skill_float("blade_bounce", "bounce_radius", 4.0)
		var max_hits: int = int(data.get_skill_float("blade_bounce", "max_hits", 3.0))
		var decay: float = data.get_skill_float("blade_bounce", "decay", 0.40)
		var visited: Array = []
		var cur: Node3D = _blade_bounce_target
		var dmg: float = base_dmg
		var prev_pos: Vector3 = global_position
		for _hop in range(max_hits):
			if cur == null or not is_instance_valid(cur) or (cur.has_method("is_alive") and not bool(cur.call("is_alive"))):
				break
			if cur.has_method("is_invincible") and bool(cur.call("is_invincible")):
				break
			visited.append(cur)
			_spawn_blade_bounce_3slice_vfx(prev_pos, cur.global_position)
			var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, 1.0, true, 0.0)
			pkt.allow_parry = true
			pkt.set_source_position(global_position)
			var dealt: float = 0.0
			if cur.has_method("receive_damage"):
				dealt = float(cur.call("receive_damage", pkt))
			CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_blade_bounce_hit_1x6.png", cur.global_position + Vector3(0.0, 0.9, 0.0), 6, 20.0, 0.010, _facing_dir)
			prev_pos = cur.global_position
			# 任一跳被格擋／PARRY 擋住即終止後續連鎖
			if pkt.was_parried or dealt <= 0.0:
				break
			var next_t: Node3D = null
			var best_d: float = INF
			for cand in _collect_hostile_targets():
				if visited.has(cand):
					continue
				if cand.has_method("is_invincible") and bool(cand.call("is_invincible")):
					continue
				var d: float = Vector2(cand.global_position.x - cur.global_position.x, cand.global_position.z - cur.global_position.z).length()
				if d <= bounce_r and d < best_d:
					best_d = d
					next_t = cand
			cur = next_t
			dmg *= decay
	if _action_timer >= _action_total:
		_blade_bounce_target = null
		_finish_current_action(true)


# --- [5] 腐化狼 wolf_cleave（1.2m 內 >=2 敵 50/50 順劈 2 目標，吃 ×1.8 與 3% 噬血上限 2 人次） ---
func _execute_wolf_cleave(target: Node3D) -> void:
	_face_target(target)
	_basic_cd_timer = data.basic_attack_cooldown
	var r: float = data.get_skill_float("wolf_cleave", "radius", 1.2)
	var half_deg: float = data.get_skill_float("wolf_cleave", "half_angle_deg", 90.0)
	var max_t: int = int(data.get_skill_float("wolf_cleave", "max_targets", 2.0))
	var mult: float = data.get_skill_float("wolf_cleave", "mult", 0.6)
	var cos_lim: float = cos(deg_to_rad(half_deg))
	var cands: Array[Node3D] = []
	for t3 in _collect_hostile_targets():
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d > r + 0.35:
			continue
		var rel := Vector3(t3.global_position.x - global_position.x, 0.0, t3.global_position.z - global_position.z)
		if rel.length_squared() > 0.001 and _facing_dir.dot(rel.normalized()) < cos_lim:
			continue
		cands.append(t3)
	cands.shuffle()
	var slash_pos: Vector3 = global_position + _facing_dir * (collision_radius + 0.55) + Vector3(0.0, data.collision_height * 0.48, 0.0)
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_SLASH_YELLOW, slash_pos, _facing_dir)
	var hit_cnt: int = 0
	var base_dmg: float = _get_effective_damage() * mult
	for t3 in cands:
		if hit_cnt >= max_t:
			break
		hit_cnt += 1
		var is_ranged_prey: bool = _is_hostile_ai_ranged(t3)
		var dmg: float = base_dmg * 1.8 if is_ranged_prey else base_dmg
		var prev_hp: float = float(t3.get("current_hp")) if t3.get("current_hp") != null else 0.0
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, data.basic_attack_stun_mult, true, 0.0)
		pkt.allow_parry = true
		pkt.set_source_position(global_position)
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)
		var new_hp: float = float(t3.get("current_hp")) if (is_instance_valid(t3) and t3.get("current_hp") != null) else 0.0
		if new_hp < prev_hp and is_ranged_prey:
			apply_wolf_lifesteal_heal(0.03)
			if new_hp <= 0.0:
				apply_wolf_lifesteal_heal(0.20)


# --- [6] 聖焰法師 v3.4：holy_flame_beam_v34（對齊新版 death_curse）＋ holy_beacon ＋ flame_blast ---
func _start_holy_flame_beam_v34(target: Node3D) -> void:
	_active_action_name = "holy_flame_beam_v34"
	_holy_beam_target = target
	_holy_beam_elapsed = 0.0
	_holy_beam_tick_acc = 0.0
	_holy_beam_hero_basic_dmg = 0.0
	_pending_curse_interrupt_source = ""
	_action_timer = 0.0
	_action_windup = 0.0
	_action_total = data.get_skill_float("holy_flame_beam", "max_duration", 6.0)
	_action_fired = true
	_use_frame_driven_attack = false
	_face_target(target)
	target.set_meta("_death_curse_owner_id", get_instance_id())
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm != null:
		sm.apply_status("root", 2.0, 0.0, 1.0, false)
		var ab_bonus: float = data.get_skill_float("holy_flame_beam", "armor_break_bonus", 0.25)
		if sm.apply_status("corrupt_armor_break", 6.5, 0.0, ab_bonus, false):
			sm.set_status_applier("corrupt_armor_break", false, data.faction, data.unit_id)
		if sm.apply_status("death_curse_dot", 1.0, 0.0, 1.0, false):
			sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)
	_build_holy_flame_beam_vfx()
	_play_sprite_anim(_resolve_attack_anim_name("holy_flame_beam"))


func _tick_holy_flame_beam_v34(delta: float) -> void:
	velocity = Vector3.ZERO
	if _holy_beam_target == null or not is_instance_valid(_holy_beam_target) or _holy_beam_target.is_queued_for_deletion():
		_end_holy_flame_beam_v34(false, "")
		return
	if _holy_beam_target.has_method("is_alive") and _holy_beam_target.call("is_alive") != true:
		_end_holy_flame_beam_v34(false, "")
		return
	var break_rng: float = data.get_skill_float("holy_flame_beam", "break_range", 10.0)
	var max_dur: float = data.get_skill_float("holy_flame_beam", "max_duration", 6.0)
	var d_xz: float = Vector2(_holy_beam_target.global_position.x - global_position.x, _holy_beam_target.global_position.z - global_position.z).length()
	if d_xz > break_rng or _holy_beam_elapsed >= max_dur:
		_end_holy_flame_beam_v34(false, "")
		return
	_face_target(_holy_beam_target)
	_holy_beam_elapsed += delta
	var sm: StatusManager = _holy_beam_target.get_node_or_null("StatusManager") as StatusManager
	if sm != null:
		sm.refresh_root_silent(1.0)
		sm.apply_status("corrupt_armor_break", 1.0, 0.0, data.get_skill_float("holy_flame_beam", "armor_break_bonus", 0.25), false)
		sm.set_status_applier("corrupt_armor_break", false, data.faction, data.unit_id)
		sm.apply_status("death_curse_dot", 1.0, 0.0, 1.0, false)
		sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)
	var tick_iv: float = data.get_skill_float("holy_flame_beam", "tick_interval", 0.5)
	_holy_beam_tick_acc += delta
	while _holy_beam_tick_acc >= tick_iv:
		_holy_beam_tick_acc -= tick_iv
		if _holy_beam_target == null or not is_instance_valid(_holy_beam_target):
			break
		var eff_hp_v: Variant = _holy_beam_target.get("effective_max_hp")
		var tgt_max_hp: float = float(eff_hp_v) if (eff_hp_v != null and float(eff_hp_v) > 0.0) else 100.0
		var pct: float = data.get_skill_float("holy_flame_beam", "hp_pct_per_tick", 0.04)
		var vuln_m: float = sm.get_vulnerability_multiplier() if sm != null else 1.0
		var tick_dmg: float = tgt_max_hp * pct * vuln_m
		if sm != null:
			sm.set_status_applier("death_curse_dot", false, data.faction, data.unit_id)
			sm.dot_tick.emit("death_curse_dot", tick_dmg)


func _end_holy_flame_beam_v34(was_interrupted: bool, _by_source: String) -> void:
	var tgt: Node3D = _holy_beam_target
	if tgt != null and is_instance_valid(tgt):
		if tgt.has_meta("_death_curse_owner_id") and int(tgt.get_meta("_death_curse_owner_id")) == get_instance_id():
			tgt.remove_meta("_death_curse_owner_id")
		var sm: StatusManager = tgt.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			sm.remove_status("death_curse_dot")
			sm.refresh_root_silent(data.get_skill_float("holy_flame_beam", "root_linger", 2.0) if data != null else 2.0)
			sm.cap_status_remaining("corrupt_armor_break", data.get_skill_float("holy_flame_beam", "armor_break_linger", 2.0) if data != null else 2.0)
	_clear_holy_flame_beam()
	var was_active: bool = (_active_action_name == "holy_flame_beam_v34")
	_holy_beam_target = null
	_holy_beam_elapsed = 0.0
	_holy_beam_tick_acc = 0.0
	_holy_beam_hero_basic_dmg = 0.0
	if data != null and (was_active or tgt != null):
		_skill_cooldowns["holy_flame_beam"] = data.get_skill_float("holy_flame_beam", "cd", 8.0)
	if was_active:
		_finish_current_action(false)


func _cast_holy_mage_holy_beacon() -> void:
	var r: float = data.get_skill_float("holy_beacon", "radius", 8.0)
	var dur: float = data.get_skill_float("holy_beacon", "duration", 4.0)
	var pct: float = data.get_skill_float("holy_beacon", "hp_pct", 0.10)
	var flat: float = data.get_skill_float("holy_beacon", "flat", 30.0)
	_skill_cooldowns["holy_beacon"] = data.get_skill_float("holy_beacon", "cd", 8.0)
	var grp: String = "ally_units" if data.faction == "ally" else "enemy_units"
	for node in get_tree().get_nodes_in_group(grp):
		if not (node is Node3D) or not is_instance_valid(node) or node == ArenaManager.hero:
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		var d: float = Vector2(node.global_position.x - global_position.x, node.global_position.z - global_position.z).length()
		if d > r:
			continue
		if node.has_method("apply_holy_beacon_shield"):
			var hp_v: Variant = node.get("effective_max_hp")
			var mhp: float = float(hp_v) if (hp_v != null and float(hp_v) > 0.0) else 100.0
			node.call("apply_holy_beacon_shield", mhp * pct + flat, dur)
	# specials_v33：vfx_holy_beacon_ring_1x8（512x512, 8f, 12fps, pivot=256,256, loop=yes），依半徑 8.0m 縮放
	var beacon_tex: Texture2D = load("res://assets/vfx/specials/vfx_holy_beacon_ring_1x8.png") as Texture2D
	if beacon_tex != null and get_parent() != null:
		var sp := Sprite3D.new()
		sp.name = "HolyBeaconRingVfx"
		sp.texture = beacon_tex
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = (r * 2.0) / 512.0
		sp.axis = Vector3.AXIS_Y
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = -4
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.add_to_group("arena_transient_fx")
		get_parent().add_child(sp)
		sp.global_position = Vector3(global_position.x, 0.04, global_position.z)
		var tw := sp.create_tween()
		tw.tween_method(func(t_s: float) -> void:
			if is_instance_valid(sp):
				sp.frame = int(t_s * 12.0) % 8
		, 0.0, dur, dur)
		tw.tween_callback(sp.queue_free)


func _has_flame_blast_valid_target() -> bool:
	var r: float = data.get_skill_float("flame_blast", "radius", 2.0)
	for t3 in _collect_hostile_targets():
		if is_instance_valid(ArenaManager.hero) and t3 == ArenaManager.hero:
			continue
		var ud: Variant = t3.get("data")
		if not (ud is UnitData) or (ud as UnitData).is_flanker or (ud as UnitData).is_boss:
			continue
		var d: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
		if d <= r:
			return true
	return false


func _cast_holy_mage_flame_blast() -> void:
	var r: float = data.get_skill_float("flame_blast", "radius", 2.0)
	_skill_cooldowns["flame_blast"] = data.get_skill_float("flame_blast", "cd", 8.0)
	_flame_blast_pending_origin = global_position
	# specials_v33：hit 幀 = 2 @ 16fps (0.125s) 觸發傷害、擊退與線性緩速
	_flame_blast_pending_timer = 2.0 / 16.0
	# vfx_flame_blast_1x8（512x512, 8f, 16fps, hit=2, pivot=256,280, loop=no），依半徑 2.0m 縮放
	var fb_tex: Texture2D = load("res://assets/vfx/specials/vfx_flame_blast_1x8.png") as Texture2D
	if fb_tex != null and get_parent() != null:
		var sp := Sprite3D.new()
		sp.name = "FlameBlastVfx"
		sp.texture = fb_tex
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = (r * 2.0) / 512.0
		sp.offset = Vector2(0.0, 24.0)
		sp.axis = Vector3.AXIS_Y
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 4
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.add_to_group("arena_transient_fx")
		get_parent().add_child(sp)
		sp.global_position = Vector3(global_position.x, 0.10, global_position.z)
		var tw := sp.create_tween()
		tw.tween_method(func(idx: float) -> void:
			if is_instance_valid(sp):
				sp.frame = clampi(int(idx), 0, 7)
		, 0.0, 7.99, 8.0 / 16.0)
		tw.tween_callback(sp.queue_free)


func _deliver_holy_mage_flame_blast_hit(origin: Vector3) -> void:
	if is_dead or data == null:
		return
	var r: float = data.get_skill_float("flame_blast", "radius", 2.0)
	var dmg: float = data.get_skill_float("flame_blast", "dmg", 30.0)
	var kb: float = data.get_skill_float("flame_blast", "kb", 2.0)
	var slow_dur: float = data.get_skill_float("flame_blast", "slow_duration", 2.0)
	var slow_start: float = data.get_skill_float("flame_blast", "slow_start", 0.80)
	for t3 in _collect_hostile_targets():
		# v3.4：對 is_flanker、is_boss、玩家完全無效
		if is_instance_valid(ArenaManager.hero) and t3 == ArenaManager.hero:
			continue
		var ud: Variant = t3.get("data")
		if not (ud is UnitData) or (ud as UnitData).is_flanker or (ud as UnitData).is_boss:
			continue
		var d: float = Vector2(t3.global_position.x - origin.x, t3.global_position.z - origin.z).length()
		if d > r:
			continue
		var pkt := DamagePacket.create(self, data.faction, DamagePacket.AttackType.MELEE, dmg, 1.0, true, kb)
		pkt.set_source_position(origin)
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)
		var sm: StatusManager = t3.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			sm.apply_status("flame_blast_slow", slow_dur, 0.0, slow_start, false)


## specials_v33：刺客刀刃彈跳 3 段式水平拼接 Sprite3D（x0–80 斬痕端 / x80–200 重複拼接中段 / x200–256 箭尖端；嚴禁沿 X 縮放）
func _spawn_blade_bounce_3slice_vfx(from_pos: Vector3, to_pos: Vector3) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var tex: Texture2D = load("res://assets/vfx/specials/vfx_blade_bounce_1x6.png") as Texture2D
	if tex == null:
		return
	var p0 := Vector3(from_pos.x, 0.90, from_pos.z)
	var p1 := Vector3(to_pos.x, 0.90, to_pos.z)
	var diff := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	var dist: float = diff.length()
	if dist < 0.05:
		return
	var dir_n: Vector3 = diff / dist
	var angle_y: float = atan2(-diff.z, diff.x)
	var px: float = 0.0085
	var tail_w: float = 80.0 * px
	var mid_w: float = 120.0 * px
	var tip_w: float = 56.0 * px
	var mid_total: float = maxf(0.0, dist - tail_w - tip_w)
	var slices: Array[Sprite3D] = []
	var specs: Array = [[0.0, 80.0, tail_w * 0.5]]
	var cur_x: float = tail_w
	while cur_x < tail_w + mid_total - 0.001:
		var seg_w: float = minf(mid_w, (tail_w + mid_total) - cur_x)
		specs.append([80.0, seg_w / px, cur_x + seg_w * 0.5])
		cur_x += seg_w
	specs.append([200.0, 56.0, maxf(tail_w + mid_total, dist - tip_w) + tip_w * 0.5])

	for sc in specs:
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.hframes = 6
		sp.vframes = 1
		sp.region_enabled = true
		sp.region_rect = Rect2(float(sc[0]), 0.0, float(sc[1]), 64.0)
		sp.pixel_size = px
		sp.shaded = false
		sp.transparent = true
		sp.double_sided = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 24
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.add_to_group("arena_transient_fx")
		host.add_child(sp)
		sp.global_position = p0 + dir_n * float(sc[2])
		sp.rotation = Vector3(0.0, angle_y, 0.0)
		slices.append(sp)

	if not slices.is_empty():
		var tw := slices[0].create_tween()
		tw.tween_method(func(idx: float) -> void:
			var fi: int = clampi(int(idx), 0, 5)
			for i in range(slices.size()):
				var s: Sprite3D = slices[i]
				if is_instance_valid(s):
					var base_x: float = float(specs[i][0])
					var w_px: float = float(specs[i][1])
					s.region_rect = Rect2(float(fi) * 256.0 + base_x, 0.0, w_px, 64.0)
		, 0.0, 5.99, 6.0 / 16.0)
		tw.tween_callback(func() -> void:
			for s in slices:
				if is_instance_valid(s):
					s.queue_free()
		)
