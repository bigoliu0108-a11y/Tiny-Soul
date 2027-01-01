extends CharacterBody3D
## 主角控制器（Phase 1+2 整合版：ARPG/RTS 雙模式、真實時間管線、F/C 雙模輪盤、Q/E/R 技能路由）
## 嚴格對齊企劃書 2.2 / 3.2 / 4.2～4.4 / 5.1～5.5 / 7.1～7.2 / 9.1～9.3 節定案數值。

enum HeroState {
	IDLE,
	MOVE,
	ACTION,
	DODGE,
	POTION,
	HURT,
	STUNNED,
	FROZEN,
	DEAD,
}

## 數學瞄準平面：英雄腰部高度 y = 0.9m（不佔用物理層，消除斜角鏡頭視差）
const AIM_PLANE: Plane = Plane(Vector3.UP, 0.9)

## 企劃書定案數值常數
const DODGE_DUST_TEX_PATH: String = "res://assets/fx/Dust_01.png"
const DODGE_AFTERIMAGE_TIMES: Array[float] = [0.03, 0.08, 0.13, 0.18]

const POTION_INSTANT_HEAL_RATIO: float = 0.15   # 135 HP (900 HP 基準，隨 Max HP 動態換算)
const POTION_HOT_DURATION: float = 4.0          # 總計 8 跳合計回復 30% Max HP
const POTION_STIFF_DURATION: float = 0.50

const HURT_STUN_DURATION: float = 0.20
const KNOCKBACK_DURATION: float = 0.20
const PLAYER_STUN_DURATION: float = 2.0
const WHEEL_HOLD_THRESHOLD: float = 0.18        # F 短按切上一把／長按展開 5 格武器輪盤門檻
const MAX_DAMAGE_REDUCTION_CAP: float = 0.85    # 非精準格擋之總減傷上限（85%）

## Phase 2 RTS 定案常數（M5 拍板：15.0m 半徑、8.0s 絕對命令、0.1x 子彈時間）
const RTS_TIME_SCALE: float = 0.1
const RTS_COMMAND_RADIUS: float = 15.0
const RTS_COMMAND_DURATION: float = 8.0

## 物理實體層僅與環境牆壁硬碰撞；單位間推擠統一依物理碰撞等級（玩家 4 > 首領 3 > 特種兵 2 > 小兵 1）結算
const NORMAL_COLLISION_MASK: int = GameEvents.LAYER_ENVIRONMENT
const DODGE_COLLISION_MASK: int = GameEvents.LAYER_ENVIRONMENT

var collision_radius: float = 0.45
var collision_tier: int = ArenaManager.COLLISION_TIER_PLAYER

@export var move_speed: float = 4.8             # 基礎移速 4.8 m/s
@export var base_max_hp: float = 900.0          # 正式定案基礎生命值 900 HP（受 13 單位調整閥縮放）
@export var max_hp: float = 900.0               # 實際生效生命上限（預設 100% = 900 HP，暈眩門檻 20% = 180）
@export var base_attack: float = 25.0           # 基礎攻擊基準值 25（不可變基準）
@export var max_stamina: float = 100.0          # 耐力上限 100
@export var stamina_regen_delay: float = 0.75   # 脫離耗耐動作 0.75s 後回復
@export var stamina_regen_rate: float = 20.0    # 每秒回復 20 點
@export var max_potions: int = 3                # 最多持有 3 瓶
@export var dodge_distance: float = 5.2         # 黑帝斯式長距爆發衝刺總距離（m）
@export var dodge_duration: float = 0.45        # 衝刺總時長（s）
@export var dodge_dash_duration: float = 0.20   # 前段爆發衝刺時長（0.00s～0.20s）
@export var dodge_dash_dist_ratio: float = 0.80 # 前段爆發完成位移比例（80%）
@export var dodge_iframe_duration: float = 0.30 # 無敵幀時長（s）
@export var dodge_stamina_cost: float = 12.5    # 單次翻滾耗耐
@export var max_resonance: float = 100.0        # 共鳴上限 100.0
@export var resonance_regen_rate: float = 1.5   # 每秒自動回復 +1.5
@export var hitstun_icd_duration: float = 0.80  # 受擊硬直免疫冷卻（防群怪錯開攻速無限僵直，乘算 time_scale）
@export var hitstun_roll_cancel_delay: float = 0.0 # 受擊硬直中允許按 Space 翻滾脫離的最小延遲（0.0 = 立即取消）
@export var show_aim_debug_indicator: bool = true

## 英雄獨立傷害與移動速度倍率（供 13 單位調整閥單次乘算，防雙重縮放）
var hero_attack_mult: float = 1.0
var hero_speed_mult: float = 1.0

## 練招輔助開關（供木頭人模式勾選）
var debug_infinite_stamina: bool = false
var debug_no_cooldown: bool = false

## 雙模式狀態（ARPG 1.0x / RTS 0.1x）
var is_rts_mode: bool = false

## 嚴格分離之移動向量與瞄準向量（嚴禁合併為單一 facing_dir）
var move_dir: Vector3 = Vector3.ZERO
var aim_dir: Vector3 = Vector3.RIGHT
var aim_world_point: Vector3 = Vector3.RIGHT

## 核心生存數值
var current_hp: float = 900.0
var absorb_shield: float = 0.0                  # 吸收護盾（例如聖光化身 30% Max HP 護盾）
var max_absorb_shield: float = 0.0
var current_stamina: float = 100.0
var current_potions: int = 3
var current_resonance: float = 0.0

## 狀態機與武器管理
var current_state: HeroState = HeroState.IDLE
var current_weapon_id: int = 0
var last_weapon_id: int = 1
var pending_weapon_id: int = -1

var weapons: Array[WeaponBase] = []
var active_weapon: WeaponBase = null

## F / C 輪盤狀態（以真實時間驅動，切換 Shift 時強制收起）
var _f_holding: bool = false
var _f_hold_timer: float = 0.0
var _f_wheel_open: bool = false
var _f_open_pos: Vector2 = Vector2.ZERO
const RTS_TACTICAL_SCRIPT: Script = preload("res://scripts/rts/rts_tactical_controller.gd")
var _c_wheel_open: bool = false
var _rts_command_ring: MeshInstance3D = null
var _rts_controller: Node3D = null

var stamina_regen_delay_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_dir: Vector3 = Vector3.RIGHT
var _dodge_afterimage_idx: int = 0
var _dodge_dust_tex: Texture2D = null
var potion_stiff_timer: float = 0.0
var hurt_timer: float = 0.0
var hurt_flash_timer: float = 0.0
var _using_hero_wide_sheet: bool = false
var _warned_missing_anims: Dictionary = {}
var _hero_wide_offset_x: float = 96.0
var _hero_wide_offset_y: float = 131.0
var hitstun_icd_timer: float = 0.0              # 受擊硬直免疫冷卻（隨 Engine.time_scale 倒數）
var invincible_timer: float = 0.0               # 閃避無敵（隨 time_scale）
var realtime_invincible_timer: float = 0.0      # 看破／精準格擋 1.0s 真實時間無敵霸體
var universal_parry_timer: float = 0.0          # 早按精準格擋判定窗（Unscaled 120ms，對齊 PARRY_EARLY_TOLERANCE_SEC）
var _late_parry_grace_timer: float = 0.0        # 晚按寬容判定窗（Unscaled 40ms，對齊 PARRY_LATE_TOLERANCE_SEC）
var _late_parry_damage_refund: float = 0.0
var _late_parry_attacker: Variant = null
var _input_buffer: Dictionary = {}              # Unscaled 輸入緩衝表：action_name -> remaining real sec
var rts_cmd_anim_timer: float = 0.0             # RTS 指令短播動畫計時（真實時間）
var _corrupt_dot_vfx_sprite: Sprite3D = null
var _corrupt_dot_vfx_stacks: int = 0
var _corrupt_dot_vfx_elapsed: float = 0.0

var knockback_timer: float = 0.0
var knockback_initial_speed: float = 0.0
var knockback_dir: Vector3 = Vector3.ZERO

@onready var visual_sprite: AnimatedSprite3D = $VisualSprite
@onready var hurtbox: Area3D = $Hurtbox
@onready var status_manager: StatusManager = $StatusManager
@onready var stun_component: StunComponent = $StunComponent
@onready var aim_reticle: MeshInstance3D = $AimReticle
@onready var aim_arrow: MeshInstance3D = $AimArrow
@onready var ground_facing_indicator: GroundFacingIndicator = $GroundFacingIndicator


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = GameEvents.LAYER_PLAYER_BODY
	collision_mask = NORMAL_COLLISION_MASK
	add_to_group("ally_units")
	add_to_group("player")

	if is_instance_valid(hurtbox):
		hurtbox.collision_layer = GameEvents.LAYER_ALLY_HURTBOX
		hurtbox.collision_mask = 0

	if is_instance_valid(visual_sprite):
		visual_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		visual_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if TinySwordsSpriteFactory.has_hero_wide_sprite_frames():
			visual_sprite.sprite_frames = TinySwordsSpriteFactory.get_hero_wide_sprite_frames()
			_using_hero_wide_sheet = true
		var hero_metrics: Dictionary = TinySwordsSpriteFactory.get_hero_sprite_metrics()
		visual_sprite.pixel_size = float(hero_metrics.get("pixel_size", 0.00785))
		visual_sprite.position.y = float(hero_metrics.get("foot_y", 0.0))
		if _using_hero_wide_sheet:
			_hero_wide_offset_x = float(hero_metrics.get("offset_x", 96.0))
			_hero_wide_offset_y = float(hero_metrics.get("offset_y", 131.0))
			visual_sprite.offset = Vector2(_hero_wide_offset_x, _hero_wide_offset_y)
		visual_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		visual_sprite.play(&"idle")

	if is_instance_valid(aim_reticle):
		aim_reticle.visible = show_aim_debug_indicator
		aim_reticle.top_level = true
	if is_instance_valid(aim_arrow):
		aim_arrow.visible = false
	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.configure(GroundFacingIndicator.FactionStyle.PLAYER, collision_radius, aim_dir)

	_build_rts_command_ring()
	_rts_controller = RTS_TACTICAL_SCRIPT.new() as Node3D
	_rts_controller.name = "RtsTacticalController"
	add_child(_rts_controller)
	_rts_controller.call("setup", self)
	_setup_combat_components()
	_setup_weapons()

	# 套用目前 ArenaManager 之玩家血量、傷害與移動速度倍率（13 單位調整閥）
	apply_hp_multiplier(ArenaManager.get_hp_multiplier_for_unit("player"))
	apply_attack_multiplier(ArenaManager.get_atk_multiplier_for_unit("player"))
	apply_speed_multiplier(ArenaManager.get_spd_multiplier_for_unit("player"))

	GameEvents.battle_started.connect(_on_battle_reset_requested)
	GameEvents.battle_cleared.connect(_on_battle_cleared)

	ArenaManager.register_hero(self)
	_emit_all_telemetry()
	GameEvents.mode_changed.emit(false, ArenaManager.debug_time_scale)


func _exit_tree() -> void:
	# 安全還原 Engine.time_scale，避免離開場景殘留 0.1x 慢動作
	Engine.time_scale = 1.0


func _build_rts_command_ring() -> void:
	_rts_command_ring = MeshInstance3D.new()
	_rts_command_ring.name = "RTSCommandPreviewRing"
	var torus := TorusMesh.new()
	torus.inner_radius = RTS_COMMAND_RADIUS - 0.16
	torus.outer_radius = RTS_COMMAND_RADIUS + 0.16
	torus.rings = 48
	torus.ring_segments = 12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.28, 0.96, 0.78, 0.65)
	torus.material = mat
	_rts_command_ring.mesh = torus
	_rts_command_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rts_command_ring.position = Vector3(0.0, 0.08, 0.0)
	_rts_command_ring.visible = false
	add_child(_rts_command_ring)


## 即時隨玩家血量倍率更新 Max HP / 當前 HP 比例 / 20% 暈眩門檻（由不可變基準值單次乘算）
func apply_hp_multiplier(mult: float) -> void:
	var old_max_hp: float = maxf(1.0, max_hp)
	var ratio: float = clampf(current_hp / old_max_hp, 0.0, 1.0)
	max_hp = maxf(1.0, base_max_hp * mult)
	if current_state != HeroState.DEAD:
		current_hp = clampf(max_hp * ratio, 1.0 if current_hp > 0.0 else 0.0, max_hp)
		if max_absorb_shield > 0.0 and absorb_shield > 0.0:
			var scale_factor: float = max_hp / old_max_hp
			max_absorb_shield *= scale_factor
			absorb_shield = minf(max_absorb_shield, absorb_shield * scale_factor)
	if is_instance_valid(stun_component):
		stun_component.update_max_hp(max_hp)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)


func apply_attack_multiplier(mult: float) -> void:
	hero_attack_mult = clampf(mult, 0.25, 3.0)


func apply_speed_multiplier(mult: float) -> void:
	hero_speed_mult = clampf(mult, 0.25, 3.0)


func get_effective_base_attack() -> float:
	return base_attack * hero_attack_mult


func _setup_combat_components() -> void:
	if is_instance_valid(status_manager):
		status_manager.is_ally_or_player = true
		status_manager.has_ice_cc_dr = true
		status_manager.empower_bonus = 0.20
		status_manager.status_applied.connect(_on_status_applied)
		status_manager.status_removed.connect(_on_status_removed)
		status_manager.dot_tick.connect(_on_dot_tick)
		status_manager.hot_tick.connect(_on_hot_tick)

	if is_instance_valid(stun_component):
		stun_component.configure(max_hp, PLAYER_STUN_DURATION)
		stun_component.stun_changed.connect(_on_stun_changed)
		stun_component.stun_triggered.connect(_on_stun_triggered)


func _setup_weapons() -> void:
	var weapon_root := Node.new()
	weapon_root.name = "Weapons"
	add_child(weapon_root)

	var instances: Array[WeaponBase] = [
		WeaponKatana.new(),
		WeaponScepterShield.new(),
		WeaponSpear.new(),
		WeaponCrossbow.new(),
		WeaponRapierBuckler.new(),
	]
	var res_paths: Array[String] = [
		"res://resources/weapons/katana.tres",
		"res://resources/weapons/scepter_shield.tres",
		"res://resources/weapons/spear.tres",
		"res://resources/weapons/crossbow.tres",
		"res://resources/weapons/rapier_buckler.tres",
	]

	weapons.clear()
	for i in range(instances.size()):
		var w: WeaponBase = instances[i]
		var wd: WeaponData = load(res_paths[i]) as WeaponData
		weapon_root.add_child(w)
		w.setup(self, wd)
		weapons.append(w)

	current_weapon_id = 0
	last_weapon_id = 1
	active_weapon = weapons[0]
	active_weapon.on_equip()
	GameEvents.weapon_switched.emit(current_weapon_id, active_weapon.data.weapon_name)


func _process(delta: float) -> void:
	# 真實時間驅動（全速渲染 FPS，不受 Engine.time_scale = 0.1 降頻為 6Hz 之影響）
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)
	if realtime_invincible_timer > 0.0:
		realtime_invincible_timer = maxf(0.0, realtime_invincible_timer - real_dt)
	if universal_parry_timer > 0.0:
		universal_parry_timer = maxf(0.0, universal_parry_timer - real_dt)
	if _late_parry_grace_timer > 0.0:
		_late_parry_grace_timer = maxf(0.0, _late_parry_grace_timer - real_dt)
		if _late_parry_grace_timer <= 0.0:
			_late_parry_damage_refund = 0.0
			_late_parry_attacker = null
	if hurt_flash_timer > 0.0:
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - real_dt)
	_update_hero_corrupt_dot_vfx(delta)
	if rts_cmd_anim_timer > 0.0:
		rts_cmd_anim_timer = maxf(0.0, rts_cmd_anim_timer - real_dt)
	_tick_unscaled_input_buffer(real_dt)

	_update_aim_from_mouse()

	if current_state == HeroState.DEAD:
		if is_rts_mode:
			set_rts_mode(false)
		_close_all_wheels()
		return

	# Shift 切換 ARPG (1.0x) ↔ RTS (0.1x)（放於 _process 確保 0.1x 下絕不漏接按鍵）
	if Input.is_action_just_pressed("toggle_rts"):
		set_rts_mode(not is_rts_mode)

	# 焦點隔離：戰鬥中（非暫停）禁止殘留 UI 按鈕搶焦點吃掉手把 ui_accept (A) / ui_cancel (B)
	if not get_tree().paused and get_viewport() != null:
		var foc: Control = get_viewport().gui_get_focus_owner()
		if foc != null and not (foc is LineEdit) and not (foc is TextEdit) and not (foc is SpinBox):
			get_viewport().gui_release_focus()

	# R3 (lock_target)：ARPG 鎖定／解鎖最近敵人；RTS 磁吸鎖定／解鎖
	if Input.is_action_just_pressed("lock_target"):
		if is_rts_mode:
			if is_instance_valid(_rts_controller) and _rts_controller.has_method("toggle_magnetic_lock"):
				_rts_controller.call("toggle_magnetic_lock")
		else:
			_toggle_arpg_lock_target()

	# 處理雙模式 F 輪盤（ARPG 武器切換 / RTS 共鳴轉盤）與 C 輪盤（RTS 絕對命令）
	_handle_dual_mode_wheels(real_dt)

	if is_rts_mode:
		_handle_rts_mode_inputs()
		if is_instance_valid(_rts_controller):
			_rts_controller.call("tick_unscaled", real_dt, _f_wheel_open or _c_wheel_open, is_pointer_over_blocking_ui() or ArenaManager.is_placement_mode_active())
		_update_visuals()
	elif not _f_wheel_open and not is_pointer_over_blocking_ui() and not ArenaManager.is_placement_mode_active():
		_capture_unscaled_input_buffer()


func _physics_process(delta: float) -> void:
	# Unscaled Hitstop 頓幀期間凍結主角物理與動作推進（輸入緩衝仍在 _process 持續預讀不吃鍵）
	if CombatJuice.is_node_frozen(self):
		_update_visuals()
		return

	_update_scaled_timers(delta)

	if current_state == HeroState.DEAD:
		_update_visuals()
		return

	if not is_rts_mode:
		_handle_arpg_survival_and_weapon_inputs(delta)

	# 驅動當前武器 tick，並讓未裝備武器於背景持續冷卻 CD
	for w in weapons:
		if w == active_weapon:
			w.tick(delta)
		else:
			w.tick_background(delta)

	_process_state_movement(delta)
	global_position = ArenaManager.clamp_to_arena_oval(global_position, 0.65)
	_try_consume_pending_weapon_switch()
	_update_stamina_and_resonance(delta)
	_update_visuals()


func _update_scaled_timers(delta: float) -> void:
	if invincible_timer > 0.0:
		invincible_timer = maxf(0.0, invincible_timer - delta)
	if hitstun_icd_timer > 0.0:
		hitstun_icd_timer = maxf(0.0, hitstun_icd_timer - delta)
	if knockback_timer > 0.0:
		knockback_timer = maxf(0.0, knockback_timer - delta)


func _tick_unscaled_input_buffer(real_dt: float) -> void:
	if _input_buffer.is_empty():
		return
	var expired: Array[String] = []
	for act in _input_buffer.keys():
		var rem: float = float(_input_buffer[act]) - real_dt
		if rem <= 0.0:
			expired.append(act as String)
		else:
			_input_buffer[act] = rem
	for act in expired:
		_input_buffer.erase(act)


func _capture_unscaled_input_buffer() -> void:
	for act in ["dodge", "attack_heavy", "attack_light", "skill_1", "skill_2", "skill_3", "support_action"]:
		if Input.is_action_just_pressed(act):
			_input_buffer[act] = CombatJuice.INPUT_BUFFER_SEC
			if act == "attack_heavy":
				# 晚按寬容 40ms 補救：若剛受到可反制攻擊 <= 40ms 內按下格擋，立刻退傷並觸發完美格擋！
				if _late_parry_grace_timer > 0.0 and current_state != HeroState.DEAD:
					_trigger_late_grace_parry()
				else:
					universal_parry_timer = CombatJuice.PARRY_EARLY_TOLERANCE_SEC


func _trigger_late_grace_parry() -> void:
	var refund: float = _late_parry_damage_refund
	var atk: Variant = _late_parry_attacker
	_late_parry_grace_timer = 0.0
	_late_parry_damage_refund = 0.0
	_late_parry_attacker = null
	if refund > 0.0:
		current_hp = minf(max_hp, current_hp + refund)
		GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if current_state == HeroState.HURT:
		hurt_timer = 0.0
		current_state = HeroState.IDLE
	realtime_invincible_timer = maxf(realtime_invincible_timer, 0.35)
	var spark_pos: Vector3 = global_position + aim_dir * 0.95 + Vector3(0.0, 1.15, 0.0)
	CombatJuice.trigger_perfect_mechanic("PARRY", spark_pos, self, atk)
	if atk != null and is_instance_valid(atk) and atk.has_method("on_counter_interrupted"):
		atk.call("on_counter_interrupted", "PARRY!", CombatJuice.PARRY_STAGGER_SEC)


func has_buffered_input(action: String) -> bool:
	return float(_input_buffer.get(action, 0.0)) > 0.0


func consume_buffered_input(action: String) -> bool:
	if has_buffered_input(action):
		_input_buffer.erase(action)
		return true
	return false


func clear_input_buffer() -> void:
	_input_buffer.clear()


## ARPG ↔ RTS 模式切換（H3 防呆：切模式強制收輪盤、安全取消可取消蓄力／導引；退出 RTS 還原至全域時間閥而非寫死 1.0）
func set_rts_mode(enable: bool) -> void:
	if is_rts_mode == enable:
		return
	is_rts_mode = enable
	_close_all_wheels()
	if is_instance_valid(_rts_controller):
		_rts_controller.call("set_rts_active", is_rts_mode)
	if is_rts_mode and active_weapon != null:
		active_weapon.on_rts_mode_entered()
	Engine.time_scale = RTS_TIME_SCALE if is_rts_mode else ArenaManager.debug_time_scale
	GameEvents.mode_changed.emit(is_rts_mode, Engine.time_scale)


func _handle_dual_mode_wheels(unscaled_dt: float) -> void:
	if is_rts_mode:
		_handle_rts_wheels()
	else:
		_handle_arpg_f_weapon_wheel(unscaled_dt)


## ARPG 模式：F 短按 (<0.18s) 切上一把；長按 (>=0.18s) 展開 5 格武器輪盤（動作中暫存 pending_weapon_id）
func _handle_arpg_f_weapon_wheel(unscaled_dt: float) -> void:
	if Input.is_action_just_pressed("switch_wheel"):
		_f_holding = true
		_f_hold_timer = 0.0
		_f_wheel_open = false
		_f_open_pos = get_viewport().get_visible_rect().size * 0.5 if InputDeviceManager.is_gamepad else get_viewport().get_mouse_position()

	if _f_holding:
		_f_hold_timer += unscaled_dt
		if not _f_wheel_open and _f_hold_timer >= WHEEL_HOLD_THRESHOLD:
			_f_wheel_open = true
			GameEvents.radial_wheel_toggled.emit(true, _f_open_pos, "weapon", {})
			GameEvents.weapon_wheel_toggled.emit(true, _f_open_pos)

		if not Input.is_action_pressed("switch_wheel"):
			var was_wheel: bool = _f_wheel_open
			var selected_id: int = -1
			if was_wheel:
				selected_id = _query_wheel_selected_sector()
				GameEvents.radial_wheel_toggled.emit(false, Vector2.ZERO, "weapon", {})
				GameEvents.weapon_wheel_toggled.emit(false, Vector2.ZERO)
			else:
				selected_id = last_weapon_id

			_f_holding = false
			_f_hold_timer = 0.0
			_f_wheel_open = false

			if selected_id >= 0 and selected_id < weapons.size():
				request_weapon_switch(selected_id)


## RTS 模式：F 展開 5 格共鳴轉盤（選完進入點地／目標瞄準，右鍵/B 取消不扣）；C 展開 3 格絕對命令轉盤（含 15.0m 範圍預覽圈）
func _handle_rts_wheels() -> void:
	# F 鍵：5 格兵種共鳴轉盤（即時開啟，放開確認進入點地／目標施放狀態）
	if Input.is_action_just_pressed("switch_wheel") and not _c_wheel_open:
		if is_instance_valid(_rts_controller) and bool(_rts_controller.call("is_targeting_resonance")):
			_rts_controller.call("cancel_resonance_targeting", false)
		if is_instance_valid(_rts_controller) and _rts_controller.has_method("cancel_magic_targeting"):
			_rts_controller.call("cancel_magic_targeting", false)
		_f_holding = true
		_f_wheel_open = true
		_f_open_pos = get_viewport().get_visible_rect().size * 0.5 if InputDeviceManager.is_gamepad else get_viewport().get_mouse_position()
		var ctx: Dictionary = {
			"resonance": current_resonance,
			"alive_counts": _collect_ally_unit_counts(),
		}
		GameEvents.radial_wheel_toggled.emit(true, _f_open_pos, "rts_resonance", ctx)

	if _f_wheel_open and not Input.is_action_pressed("switch_wheel"):
		var payload: Dictionary = _query_wheel_payload()
		_f_wheel_open = false
		_f_holding = false
		GameEvents.radial_wheel_toggled.emit(false, Vector2.ZERO, "rts_resonance", {})
		if not payload.is_empty():
			var uid: String = str(payload.get("id", ""))
			var cost: float = float(payload.get("cost", 40.0))
			var lbl: String = str(payload.get("label", uid))
			var counts: Dictionary = _collect_ally_unit_counts()
			var alive: int = int(counts.get(uid, 0))
			if alive < 1:
				GameEvents.counter_triggered.emit("場上無存活兵種", global_position + Vector3(0.0, 2.2, 0.0))
			elif current_resonance < cost:
				GameEvents.counter_triggered.emit("共鳴不足 (%d)" % int(cost), global_position + Vector3(0.0, 2.2, 0.0))
			else:
				GameEvents.rts_resonance_selected.emit(uid, cost)
				if is_instance_valid(_rts_controller):
					_rts_controller.call("begin_resonance_targeting", uid, lbl, cost, str(payload.get("mode", "target")))

	# C 鍵：3 格絕對命令轉盤（英雄周圍 15.0m，持續 8.0s）
	if Input.is_action_just_pressed("support_action") and not _f_wheel_open:
		if is_instance_valid(_rts_controller) and bool(_rts_controller.call("is_targeting_resonance")):
			_rts_controller.call("cancel_resonance_targeting", false)
		if is_instance_valid(_rts_controller) and _rts_controller.has_method("cancel_magic_targeting"):
			_rts_controller.call("cancel_magic_targeting", false)
		_c_wheel_open = true
		var pos: Vector2 = get_viewport().get_visible_rect().size * 0.5 if InputDeviceManager.is_gamepad else get_viewport().get_mouse_position()
		GameEvents.radial_wheel_toggled.emit(true, pos, "rts_command", {})
		_set_rts_command_preview(true)

	if _c_wheel_open and not Input.is_action_pressed("support_action"):
		var payload: Dictionary = _query_wheel_payload()
		_c_wheel_open = false
		GameEvents.radial_wheel_toggled.emit(false, Vector2.ZERO, "rts_command", {})
		_set_rts_command_preview(false)
		if not payload.is_empty():
			var cmd_id: String = str(payload.get("id", ""))
			var cmd_label: String = str(payload.get("label", cmd_id))
			_issue_rts_absolute_command(cmd_id, cmd_label)


func _issue_rts_absolute_command(cmd_id: String, cmd_label: String) -> void:
	rts_cmd_anim_timer = 0.45
	play_weapon_animation(&"rts_command")
	GameEvents.rts_command_issued.emit(cmd_id, global_position, RTS_COMMAND_RADIUS, RTS_COMMAND_DURATION)
	# 即時套用至 15.0m 內我方 AI 單位（嚴格排除 weapon_minions 雙隨從）
	var affected: int = 0
	for node in get_tree().get_nodes_in_group("ally_units"):
		if node == self or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
			continue
		if node is Node3D and node.has_method("apply_rts_command"):
			var n3: Node3D = node as Node3D
			var dist: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
			if dist <= RTS_COMMAND_RADIUS:
				n3.call("apply_rts_command", cmd_id, RTS_COMMAND_DURATION)
				affected += 1
	GameEvents.counter_triggered.emit("命令：%s (%d隻)" % [cmd_label, affected], global_position + Vector3(0.0, 2.3, 0.0))


func _set_rts_command_preview(active: bool) -> void:
	if is_instance_valid(_rts_command_ring):
		_rts_command_ring.visible = active
	GameEvents.rts_command_preview_changed.emit(active, global_position, RTS_COMMAND_RADIUS)


func _collect_ally_unit_counts() -> Dictionary:
	var counts: Dictionary = {
		"ally_spearman": 0,
		"ally_archer": 0,
		"ally_holy_mage": 0,
		"ally_shield": 0,
		"ally_cavalry": 0,
		"ally_assassin": 0,
	}
	for node in get_tree().get_nodes_in_group("ally_units"):
		if node == self or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and not bool(node.call("is_alive")):
			continue
		if node.has_method("is_rts_eligible") and not bool(node.call("is_rts_eligible")):
			continue
		var ud: Variant = node.get("data")
		if ud == null:
			ud = node.get("unit_data")
		if ud != null:
			var uid: String = str(ud.get("unit_id"))
			if counts.has(uid):
				counts[uid] = int(counts[uid]) + 1
	return counts


func _close_all_wheels() -> void:
	if _f_wheel_open or _c_wheel_open:
		GameEvents.radial_wheel_toggled.emit(false, Vector2.ZERO, "weapon", {})
		GameEvents.weapon_wheel_toggled.emit(false, Vector2.ZERO)
	_f_holding = false
	_f_hold_timer = 0.0
	_f_wheel_open = false
	if _c_wheel_open:
		_c_wheel_open = false
		_set_rts_command_preview(false)


func _query_wheel_selected_sector() -> int:
	var wheels: Array[Node] = get_tree().get_nodes_in_group("radial_weapon_wheel")
	for w in wheels:
		if w.has_method("compute_sector_at_mouse"):
			return int(w.call("compute_sector_at_mouse"))
	return -1


func _query_wheel_payload() -> Dictionary:
	var wheels: Array[Node] = get_tree().get_nodes_in_group("radial_weapon_wheel")
	for w in wheels:
		if w.has_method("get_selected_payload"):
			return w.call("get_selected_payload") as Dictionary
	return {}


## RTS 模式下按鍵處理：嚴格讀取 magic_1/2/3（雙向互斥：RTS 下絕不讀 skill_1/2/3）
func _handle_rts_mode_inputs() -> void:
	if _f_wheel_open or _c_wheel_open:
		return
	if Input.is_action_just_pressed("magic_1"):
		GameEvents.rts_magic_slot_pressed.emit(1)
		if is_instance_valid(_rts_controller) and _rts_controller.has_method("request_magic_slot"):
			_rts_controller.call("request_magic_slot", 1)
	elif Input.is_action_just_pressed("magic_2"):
		GameEvents.rts_magic_slot_pressed.emit(2)
		if is_instance_valid(_rts_controller) and _rts_controller.has_method("request_magic_slot"):
			_rts_controller.call("request_magic_slot", 2)
	elif Input.is_action_just_pressed("magic_3"):
		GameEvents.rts_magic_slot_pressed.emit(3)
		if is_instance_valid(_rts_controller) and _rts_controller.has_method("request_magic_slot"):
			_rts_controller.call("request_magic_slot", 3)


## 武器切換防呆：僅允許於 IDLE / MOVE 立即完成切換；動作期間暫存 pending_weapon_id
func request_weapon_switch(target_id: int) -> void:
	if target_id < 0 or target_id >= weapons.size():
		return
	if target_id == current_weapon_id:
		pending_weapon_id = -1
		return
	if can_switch_weapon_now():
		_apply_weapon_switch(target_id)
	else:
		pending_weapon_id = target_id


func _try_consume_pending_weapon_switch() -> void:
	if pending_weapon_id >= 0 and can_switch_weapon_now():
		var target_id: int = pending_weapon_id
		pending_weapon_id = -1
		if target_id != current_weapon_id:
			_apply_weapon_switch(target_id)


func _apply_weapon_switch(target_id: int) -> void:
	if active_weapon != null:
		active_weapon.on_unequip()
	last_weapon_id = current_weapon_id
	current_weapon_id = target_id
	active_weapon = weapons[current_weapon_id]
	active_weapon.on_equip()
	GameEvents.weapon_switched.emit(current_weapon_id, active_weapon.data.weapon_name)


func _handle_arpg_survival_and_weapon_inputs(delta: float) -> void:
	# 翻滾期間：通知武器（供十字弓 0.25s～0.50s 翻滾戰術補滿判定）
	if current_state == HeroState.DODGE:
		if active_weapon != null:
			active_weapon.on_dodge_frame(dodge_duration - dodge_timer)
		return

	# 硬控場／喝藥僵直中不接受其他動作指令
	if current_state in [HeroState.STUNNED, HeroState.FROZEN, HeroState.POTION]:
		return

	# 受擊硬直期間：允許直接按 Space（或預讀緩衝）翻滾強制取消脫離（防多隻小怪圍毆按不出翻滾）
	if current_state == HeroState.HURT:
		if can_roll_cancel_hitstun() and (Input.is_action_just_pressed("dodge") or has_buffered_input("dodge")):
			consume_buffered_input("dodge")
			try_dodge()
		return

	# C 鍵恢復藥劑：允許於待機／移動（或取消普攻／後搖）且不受耐力歸零影響
	var can_override: bool = (active_weapon == null) or active_weapon.can_cancel_for_skill_or_dodge()
	if can_override and (Input.is_action_just_pressed("support_action") or has_buffered_input("support_action")):
		consume_buffered_input("support_action")
		if active_weapon != null and active_weapon.is_busy:
			active_weapon.cancel_current_action_for_override()
			current_state = HeroState.IDLE
		try_use_potion()
		return

	# Space 閃避翻滾：待機／移動、普攻後搖（Recovery）或武器允許取消狀態皆可立即觸發（支援 0.15s Unscaled 緩衝）
	var can_dodge_override: bool = (active_weapon == null) or active_weapon.can_cancel_for_dodge()
	if can_dodge_override and (Input.is_action_just_pressed("dodge") or has_buffered_input("dodge")):
		consume_buffered_input("dodge")
		if active_weapon != null and active_weapon.is_busy:
			active_weapon.cancel_current_action_for_override()
			current_state = HeroState.IDLE
		try_dodge()
		return

	# 自走棋式單點放置模式：左鍵點草地生成 1 隻單位（不觸發主角攻擊）；右鍵／ESC 退出放置模式
	if ArenaManager.is_placement_mode_active():
		if Input.is_action_just_pressed("ui_cancel"):
			ArenaManager.clear_placement_mode()
			return
		if not is_pointer_over_blocking_ui():
			if Input.is_action_just_pressed("attack_light"):
				ArenaManager.spawn_single_unit_at(ArenaManager.placement_unit_id, aim_world_point)
				return
			if Input.is_action_just_pressed("attack_heavy"):
				ArenaManager.clear_placement_mode()
				return
		return

	# 武器攻擊／格擋／招架／Q/E/R 技能輸入（輪盤展開或游標停於 MOUSE_FILTER_STOP UI 時不穿透觸發）
	if active_weapon != null and not _f_wheel_open and not is_pointer_over_blocking_ui():
		active_weapon.handle_input(delta)


func is_pointer_over_blocking_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var curr: Node = hovered
	while curr != null and curr is Control:
		if (curr as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			return true
		curr = curr.get_parent()
	return false


func _process_state_movement(delta: float) -> void:
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# 手把按住 RB 開啟輪盤時攔截左蘑菇頭移動，改作輪盤選格
	if InputDeviceManager.is_gamepad and (_f_wheel_open or _c_wheel_open or Input.is_action_pressed("switch_wheel")):
		input_vec = Vector2.ZERO
	move_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized() if input_vec.length_squared() > 0.0001 else Vector3.ZERO

	var speed_mult: float = (status_manager.get_move_speed_multiplier() if is_instance_valid(status_manager) else 1.0) * hero_speed_mult
	var kb_velocity: Vector3 = _compute_knockback_velocity()

	# 若正在執行武器動作（且未處於 DODGE / POTION / HURT / STUNNED / FROZEN）
	if current_state not in [HeroState.DODGE, HeroState.POTION, HeroState.HURT, HeroState.STUNNED, HeroState.FROZEN]:
		if active_weapon != null and active_weapon.is_busy:
			current_state = HeroState.ACTION
			collision_mask = DODGE_COLLISION_MASK if active_weapon.ignore_unit_bodies_during_action else NORMAL_COLLISION_MASK
			if active_weapon.is_action_blocking_movement():
				velocity = active_weapon.get_action_velocity() + kb_velocity
			else:
				var w_mult: float = active_weapon.get_move_speed_multiplier()
				velocity = move_dir * (move_speed * speed_mult * w_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			if not is_ignoring_unit_collision():
				ArenaManager.resolve_tier_push(self, velocity, active_weapon.ignore_unit_bodies_during_action)
			return
		elif current_state == HeroState.ACTION:
			collision_mask = NORMAL_COLLISION_MASK
			current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE

	match current_state:
		HeroState.DODGE:
			var prev_elapsed: float = clampf(dodge_duration - dodge_timer, 0.0, dodge_duration)
			dodge_timer -= delta
			var next_elapsed: float = clampf(dodge_duration - dodge_timer, 0.0, dodge_duration)
			var prev_s: float = _eval_dodge_displacement(prev_elapsed)
			var next_s: float = _eval_dodge_displacement(next_elapsed)
			var step_speed: float = (next_s - prev_s) / maxf(delta, 0.0001)
			velocity = dodge_dir * step_speed
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			while _dodge_afterimage_idx < DODGE_AFTERIMAGE_TIMES.size() and next_elapsed >= DODGE_AFTERIMAGE_TIMES[_dodge_afterimage_idx]:
				_dodge_afterimage_idx += 1
				_spawn_dodge_afterimage()
			if dodge_timer <= 0.0:
				_end_dodge()

		HeroState.POTION:
			potion_stiff_timer -= delta
			velocity = move_dir * (move_speed * speed_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)
			if potion_stiff_timer <= 0.0:
				current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE

		HeroState.HURT:
			hurt_timer -= delta
			velocity = kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)
			if hurt_timer <= 0.0:
				_return_from_interrupt()

		HeroState.STUNNED, HeroState.FROZEN:
			velocity = kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, Vector3.ZERO, false)

		_:
			current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE
			velocity = move_dir * (move_speed * speed_mult) + kb_velocity
			velocity.y = 0.0
			move_and_slide()
			global_position.y = 0.0
			ArenaManager.resolve_tier_push(self, velocity, false)


func _update_stamina_and_resonance(delta: float) -> void:
	if debug_infinite_stamina:
		if current_stamina < max_stamina:
			current_stamina = max_stamina
			GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)
	elif stamina_regen_delay_timer > 0.0:
		stamina_regen_delay_timer = maxf(0.0, stamina_regen_delay_timer - delta)
	elif current_stamina < max_stamina:
		current_stamina = minf(max_stamina, current_stamina + stamina_regen_rate * delta)
		GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)

	if current_resonance < max_resonance:
		current_resonance = minf(max_resonance, current_resonance + resonance_regen_rate * delta)
		GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)


func can_spend_stamina(cost: float) -> bool:
	if cost <= 0.0 or debug_infinite_stamina:
		return true
	return current_stamina > 0.0


func spend_stamina(cost: float) -> bool:
	if cost <= 0.0 or debug_infinite_stamina:
		return true
	if current_stamina <= 0.0:
		return false
	current_stamina = maxf(0.0, current_stamina - cost)
	stamina_regen_delay_timer = stamina_regen_delay
	GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)
	return true


func restore_stamina(amount: float) -> void:
	if amount <= 0.0:
		return
	current_stamina = minf(max_stamina, current_stamina + amount)
	GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)


func add_resonance(amount: float) -> void:
	if amount == 0.0:
		return
	current_resonance = clampf(current_resonance + amount, 0.0, max_resonance)
	GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)


func spend_resonance(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if current_resonance < cost:
		return false
	current_resonance = maxf(0.0, current_resonance - cost)
	GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)
	return true


func grant_realtime_invincibility(duration: float) -> void:
	realtime_invincible_timer = maxf(realtime_invincible_timer, duration)


func grant_absorb_shield(amount: float) -> void:
	if amount <= 0.0 or current_state == HeroState.DEAD:
		return
	max_absorb_shield = maxf(max_absorb_shield, amount)
	absorb_shield = maxf(absorb_shield, amount)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)


func clear_absorb_shield() -> void:
	if absorb_shield <= 0.0 and max_absorb_shield <= 0.0:
		return
	absorb_shield = 0.0
	max_absorb_shield = 0.0
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)


func _consume_absorb_shield(incoming_damage: float) -> float:
	if incoming_damage <= 0.0 or absorb_shield <= 0.0:
		return incoming_damage
	var absorbed: float = minf(absorb_shield, incoming_damage)
	absorb_shield = maxf(0.0, absorb_shield - absorbed)
	if absorbed > 0.01:
		GameEvents.damage_number_requested.emit(absorbed, global_position + Vector3(0.0, 2.0, 0.0), "shield")
	return maxf(0.0, incoming_damage - absorbed)


func is_weapon_stun_immune() -> bool:
	return active_weapon != null and active_weapon.is_stun_immune_active()


func _resolve_hero_anim_name(anim_name: StringName) -> StringName:
	if not is_instance_valid(visual_sprite) or visual_sprite.sprite_frames == null:
		return anim_name
	if visual_sprite.sprite_frames.has_animation(anim_name):
		return anim_name
	var s: String = String(anim_name)
	# 紅線一：第九章正式名稱必須存在於圖組；缺名時大聲警告（每名稱一次）而非無聲退回
	if not _warned_missing_anims.has(s):
		_warned_missing_anims[s] = true
		push_warning("[Hero] 缺少正式動畫名稱 '%s'（請補至 TinySwordsSpriteFactory.HERO_CH9_ALIASES）" % s)
	if s.begins_with("katana_"):
		return &"katana_attack"
	if s.begins_with("scepter_"):
		return &"scepter_attack"
	if s.begins_with("spear_"):
		return &"spear_attack"
	if s.begins_with("xbow_") or s.begins_with("crossbow_"):
		return &"crossbow_attack"
	if s.begins_with("rapier_"):
		return &"rapier_attack"
	return &"idle"


func play_weapon_animation(anim_name: StringName) -> void:
	if is_instance_valid(visual_sprite) and visual_sprite.sprite_frames != null:
		var resolved: StringName = _resolve_hero_anim_name(anim_name)
		if visual_sprite.sprite_frames.has_animation(resolved):
			visual_sprite.stop()
			visual_sprite.play(resolved)


func can_roll_cancel_hitstun() -> bool:
	if current_state != HeroState.HURT:
		return false
	var hurt_elapsed: float = maxf(0.0, HURT_STUN_DURATION - hurt_timer)
	return hurt_elapsed >= maxf(0.0, hitstun_roll_cancel_delay)


func _is_heavy_interrupt_packet(packet: DamagePacket) -> bool:
	if packet == null:
		return false
	# 首領任何直擊重攻或首領紅圈皆具強制打斷權
	if packet.is_boss_aoe or packet.attacker_tier >= ArenaManager.COLLISION_TIER_BOSS:
		return true
	# 菁英／特種兵（Tier 2）重擊（強擊退 / 高削韌 / 地面重擊紅圈）可強制打斷；一般小怪輕擊不覆蓋 ICD 與硬直計時
	if packet.attacker_tier >= ArenaManager.COLLISION_TIER_SPECIAL:
		return (
			packet.knockback_dist >= 1.5
			or packet.stun_multiplier >= 1.2
			or packet.attack_type == DamagePacket.AttackType.GROUND_AOE
		)
	return false


func try_dodge() -> bool:
	var from_hurt_cancel: bool = can_roll_cancel_hitstun()
	if current_state not in [HeroState.IDLE, HeroState.MOVE] and not from_hurt_cancel:
		return false
	if is_instance_valid(status_manager) and status_manager.is_dodge_suppressed():
		GameEvents.counter_triggered.emit("黏液壓制!", global_position + Vector3(0.0, 2.0, 0.0))
		return false
	if not spend_stamina(dodge_stamina_cost):
		return false

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_vec.length_squared() > 0.0001:
		dodge_dir = Vector3(input_vec.x, 0.0, input_vec.y).normalized()
	else:
		dodge_dir = aim_dir if aim_dir.length_squared() > 0.0001 else Vector3.RIGHT

	if active_weapon != null:
		active_weapon.on_dodge_started()

	if from_hurt_cancel:
		hurt_timer = 0.0
		knockback_timer = 0.0

	dodge_timer = dodge_duration
	_dodge_afterimage_idx = 0
	invincible_timer = maxf(invincible_timer, dodge_iframe_duration)
	collision_mask = DODGE_COLLISION_MASK
	current_state = HeroState.DODGE
	_spawn_dodge_dust(global_position, dodge_dir)
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"dodge")
	return true


## 非線性爆發衝刺位移曲線（Ease-Out）：
## - 0.00s～0.20s（衝刺段）：高速爆發衝出（峰值 ~22 m/s、均速 ~20.8 m/s），完成 80% 總位移
## - 0.20s～0.45s（滑停段）：二次減速煞車至 0，完成剩餘 20% 總位移
func _eval_dodge_displacement(elapsed: float) -> float:
	var total_t: float = maxf(dodge_duration, 0.01)
	var t: float = clampf(elapsed, 0.0, total_t)
	var t1: float = clampf(dodge_dash_duration, 0.01, total_t - 0.01)
	var t2: float = maxf(total_t - t1, 0.01)
	var d1: float = dodge_distance * clampf(dodge_dash_dist_ratio, 0.1, 0.95)
	var d2: float = dodge_distance - d1
	if t <= t1:
		var u1: float = t / t1
		return d1 * (1.08 * u1 - 0.08 * u1 * u1)
	var u2: float = (t - t1) / t2
	return d1 + d2 * (1.0 - (1.0 - u2) * (1.0 - u2))


## 起滾腳底塵煙（Dust_01.png：512x64，8 格 64x64 序列幀）
func _spawn_dodge_dust(origin_pos: Vector3, dir: Vector3) -> void:
	if _dodge_dust_tex == null and ResourceLoader.exists(DODGE_DUST_TEX_PATH):
		_dodge_dust_tex = load(DODGE_DUST_TEX_PATH) as Texture2D
	if _dodge_dust_tex == null or get_parent() == null:
		return
	var dust := Sprite3D.new()
	dust.texture = _dodge_dust_tex
	dust.hframes = 8
	dust.frame = 0
	dust.pixel_size = 0.022
	dust.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	dust.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	dust.shaded = false
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.render_priority = 4
	dust.modulate = Color(1.0, 0.96, 0.88, 0.88)
	dust.flip_h = dir.x < -0.01
	get_parent().add_child(dust)
	var start_pos: Vector3 = origin_pos - dir * 0.25 + Vector3(0.0, 0.42, 0.0)
	dust.global_position = start_pos
	var tw: Tween = dust.create_tween()
	tw.set_parallel(true)
	tw.tween_property(dust, "frame", 7, 0.28)
	tw.tween_property(dust, "global_position", start_pos - dir * 0.45, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(dust, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(dust.queue_free)


## 衝刺段半透明殘影（0.00s～0.20s 期間拉出 4 個殘影）
func _spawn_dodge_afterimage() -> void:
	if not is_instance_valid(visual_sprite) or visual_sprite.sprite_frames == null or get_parent() == null:
		return
	var anim_nm: StringName = visual_sprite.animation
	if not visual_sprite.sprite_frames.has_animation(anim_nm):
		return
	var fc: int = visual_sprite.sprite_frames.get_frame_count(anim_nm)
	if fc <= 0:
		return
	var tex: Texture2D = visual_sprite.sprite_frames.get_frame_texture(anim_nm, clampi(visual_sprite.frame, 0, fc - 1))
	if tex == null:
		return
	var ghost := Sprite3D.new()
	ghost.texture = tex
	ghost.pixel_size = visual_sprite.pixel_size
	ghost.offset = visual_sprite.offset
	ghost.flip_h = visual_sprite.flip_h
	ghost.billboard = visual_sprite.billboard
	ghost.texture_filter = visual_sprite.texture_filter
	ghost.shaded = false
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.render_priority = 2
	ghost.modulate = Color(0.55, 0.88, 1.0, 0.52)
	get_parent().add_child(ghost)
	ghost.global_position = visual_sprite.global_position
	var tw: Tween = ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ghost.queue_free)


func _end_dodge() -> void:
	dodge_timer = 0.0
	collision_mask = NORMAL_COLLISION_MASK
	if current_state == HeroState.DODGE:
		current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE


func try_use_potion() -> bool:
	if current_potions <= 0:
		return false
	if current_state not in [HeroState.IDLE, HeroState.MOVE]:
		return false

	current_potions -= 1
	GameEvents.hero_potion_changed.emit(current_potions, max_potions)

	heal(max_hp * POTION_INSTANT_HEAL_RATIO)
	if ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		ArenaManager.boss_telemetry.record_hero_potion()
	if is_instance_valid(status_manager):
		# 4.0s 共 8 跳合計回復 30% Max HP（隨英雄血量調整閥動態換算，L7）
		var tick_heal: float = (max_hp * 0.30) / 8.0
		status_manager.apply_status("potion_hot", POTION_HOT_DURATION, tick_heal)

	potion_stiff_timer = POTION_STIFF_DURATION
	current_state = HeroState.POTION
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_hero_potion_used()
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"use_potion")
	return true


func heal(amount: float) -> void:
	if amount <= 0.0 or current_state == HeroState.DEAD:
		return
	var prev_hp: float = current_hp
	current_hp = minf(max_hp, current_hp + amount)
	var actual_heal: float = current_hp - prev_hp
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if actual_heal > 0.01:
		GameEvents.damage_number_requested.emit(actual_heal, global_position + Vector3(0.0, 1.9, 0.0), "heal")


func is_invincible() -> bool:
	var weapon_inv: bool = active_weapon != null and active_weapon.is_invincible_action
	return invincible_timer > 0.0 or realtime_invincible_timer > 0.0 or weapon_inv


func is_ignoring_unit_collision() -> bool:
	if current_state == HeroState.DODGE:
		return true
	if active_weapon != null and (active_weapon.is_invincible_action or active_weapon.ignore_unit_bodies_during_action):
		return true
	return false


func receive_damage(packet: DamagePacket) -> float:
	if packet == null or current_state == HeroState.DEAD:
		return 0.0

	if is_invincible():
		# 允許在非閃避狀態之真實時間無敵期間（例如權杖精準格擋 1.0s 無敵）接續主動連彈反制
		if (
			current_state != HeroState.DODGE
			and active_weapon != null
			and active_weapon.can_chain_counter_while_invincible()
		):
			active_weapon.try_intercept_incoming_attack(packet)
		return 0.0

	# 先交由當前武器判定看破／精準格擋／常規格擋／主動招架、常駐霸體與免疫暈眩（聖光化身）
	var guard_dmg_mult: float = 1.0
	var suppress_hitstun: bool = false
	var weapon_stun_immune: bool = false
	var weapon_passive_dr: float = 0.0
	if active_weapon != null:
		if active_weapon.has_super_armor():
			suppress_hitstun = true
		if active_weapon.is_stun_immune_active():
			weapon_stun_immune = true
		weapon_passive_dr = clampf(active_weapon.get_passive_damage_reduction(), 0.0, 0.90)
		var intercept: Dictionary = active_weapon.try_intercept_incoming_attack(packet)
		if bool(intercept.get("handled", false)):
			guard_dmg_mult = float(intercept.get("damage_multiplier", 0.0))
			suppress_hitstun = suppress_hitstun or bool(intercept.get("no_hitstun", true))
			if guard_dmg_mult <= 0.0:
				universal_parry_timer = 0.0
				return 0.0

	# 通用精準格擋（Perfect Parry / Deflect）：按下右鍵後 parry_window_sec = 0.20s（Unscaled）內受擊觸發
	if universal_parry_timer > 0.0 and packet.is_counterable() and packet.allow_parry:
		universal_parry_timer = 0.0
		packet.was_parried = true
		realtime_invincible_timer = maxf(realtime_invincible_timer, 0.35)
		var spark_pos: Vector3 = global_position + aim_dir * 0.95 + Vector3(0.0, 1.15, 0.0)
		CombatJuice.trigger_perfect_mechanic("PARRY", spark_pos, self, packet.attacker)
		if packet.attacker != null and is_instance_valid(packet.attacker) and packet.attacker.has_method("on_counter_interrupted"):
			packet.attacker.call("on_counter_interrupted", "PARRY!", CombatJuice.PARRY_STAGGER_SEC)
		return 0.0

	var vuln_mult: float = status_manager.get_vulnerability_multiplier() if is_instance_valid(status_manager) else 1.0
	var red_mult: float = 1.0
	if not packet.ignore_damage_reduction:
		if is_instance_valid(status_manager):
			red_mult *= status_manager.get_reduction_multiplier()
		red_mult *= guard_dmg_mult
		red_mult *= (1.0 - weapon_passive_dr)
		red_mult = maxf(1.0 - MAX_DAMAGE_REDUCTION_CAP, red_mult)
	var actual_damage: float = maxf(0.0, packet.base_damage * vuln_mult * red_mult)

	# 吸收護盾優先承傷（如聖光化身 30% Max HP 護盾）；GAUNTLET 統計排除 overkill 但含護盾吸收
	var effective_hero_dmg: float = minf(actual_damage, absorb_shield + current_hp)
	var hp_damage: float = _consume_absorb_shield(actual_damage)
	current_hp = maxf(0.0, current_hp - hp_damage)
	if effective_hero_dmg > 0.0 and ArenaManager.is_stage_telemetry_active():
		var src_u: String = "dot" if packet.hit_style == "dot" else "env"
		if packet.attacker != null and is_instance_valid(packet.attacker):
			var aud: Variant = packet.attacker.get("data")
			if aud != null and aud.get("unit_id") != null:
				src_u = str(aud.get("unit_id"))
		ArenaManager.stage_telemetry.record_hero_damage_taken(src_u, effective_hero_dmg)
	if hp_damage > 0.0:
		if ArenaManager.battle_stats != null:
			ArenaManager.battle_stats.call("record_hero_damage_taken", hp_damage)
		if ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
			ArenaManager.boss_telemetry.record_hero_damage(hp_damage)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if hp_damage > 0.0:
		hurt_flash_timer = maxf(hurt_flash_timer, CombatJuice.HIT_FLASH_SEC)
		if packet.is_counterable():
			# 開啟 40ms（Unscaled）晚按精準格擋寬容窗
			_late_parry_grace_timer = CombatJuice.PARRY_LATE_TOLERANCE_SEC
			_late_parry_damage_refund = hp_damage
			_late_parry_attacker = packet.attacker
		var dmg_dir: Vector3 = packet.compute_knockback_dir(global_position)
		CombatJuice.trigger_directional_shake(dmg_dir, CombatJuice.SHAKE_LIGHT_AMP * 0.85, CombatJuice.SHAKE_LIGHT_DUR)
		GameEvents.damage_number_requested.emit(hp_damage, global_position + Vector3(0.0, 1.8, 0.0), packet.hit_style)

	if is_instance_valid(status_manager):
		for st in packet.statuses_to_apply:
			var sid: String = str(st.get("id", ""))
			if sid == "stun" and weapon_stun_immune:
				continue
			if not sid.is_empty():
				status_manager.apply_status(
					sid,
					float(st.get("duration", -1.0)),
					float(st.get("tick_amount", -1.0)),
					float(st.get("intensity", 1.0)),
					false
				)

	var anti_light_kb: bool = is_instance_valid(status_manager) and status_manager.has_anti_light_knockback() and packet.knockback_dist <= 1.6
	var weapon_kb_immune: bool = active_weapon != null and active_weapon.is_knockback_immune_active()
	if packet.knockback_dist > 0.0 and not suppress_hitstun and not anti_light_kb and not weapon_kb_immune:
		var dir: Vector3 = packet.compute_knockback_dir(global_position)
		if dir.length_squared() > 0.0001:
			knockback_dir = dir
			knockback_timer = KNOCKBACK_DURATION
			knockback_initial_speed = (2.0 * packet.knockback_dist) / KNOCKBACK_DURATION

	if current_hp <= 0.0:
		_die()
		return actual_damage

	var triggered_stun: bool = false
	if is_instance_valid(stun_component) and not weapon_stun_immune and hp_damage > 0.0:
		triggered_stun = stun_component.add_stun_from_damage(
			hp_damage,
			packet.get_effective_stun_multiplier(),
			packet.is_direct_hit,
			false,
			packet.allow_stun_accumulation
		)

	if not triggered_stun and not suppress_hitstun and hp_damage > 0.0 and packet.is_direct_hit and packet.causes_hitstun:
		if current_state not in [HeroState.STUNNED, HeroState.FROZEN]:
			var heavy_interrupt: bool = _is_heavy_interrupt_packet(packet)
			# 一般小怪輕擊：硬直中不重置 hurt_timer，且 0.8s 硬直免疫期內不再次觸發硬直／打斷動作（照常扣血與閃紅）
			# 菁英／首領重擊：可突破硬直免疫冷卻強制打斷
			var can_trigger_hitstun: bool = heavy_interrupt or (hitstun_icd_timer <= 0.0 and current_state != HeroState.HURT)
			if can_trigger_hitstun:
				if active_weapon != null and active_weapon.is_busy:
					active_weapon.on_interrupted()
				collision_mask = NORMAL_COLLISION_MASK
				potion_stiff_timer = 0.0
				dodge_timer = 0.0
				hurt_timer = HURT_STUN_DURATION
				hurt_flash_timer = maxf(hurt_flash_timer, 0.14)
				hitstun_icd_timer = maxf(0.0, hitstun_icd_duration)
				current_state = HeroState.HURT
				if is_instance_valid(visual_sprite):
					visual_sprite.play(&"hurt")

	return actual_damage


func _die() -> void:
	if is_rts_mode:
		set_rts_mode(false)
	if active_weapon != null:
		active_weapon.on_interrupted()
	_close_all_wheels()
	clear_absorb_shield()
	current_state = HeroState.DEAD
	dodge_timer = 0.0
	potion_stiff_timer = 0.0
	hurt_timer = 0.0
	collision_mask = GameEvents.LAYER_ENVIRONMENT
	if is_instance_valid(hurtbox):
		hurtbox.set_deferred("monitoring", false)
		hurtbox.set_deferred("monitorable", false)
	if is_instance_valid(visual_sprite):
		visual_sprite.play(&"death")
	ArenaManager.notify_hero_died()


func reset_for_battle() -> void:
	if is_rts_mode:
		set_rts_mode(false)
	if active_weapon != null:
		active_weapon.on_interrupted()
	for w in weapons:
		w.reset_all_cooldowns()
	_close_all_wheels()
	max_hp = maxf(1.0, base_max_hp * ArenaManager.get_hp_multiplier_for_unit("player"))
	hero_attack_mult = ArenaManager.get_atk_multiplier_for_unit("player")
	hero_speed_mult = ArenaManager.get_spd_multiplier_for_unit("player")
	Engine.time_scale = ArenaManager.debug_time_scale
	current_hp = max_hp
	absorb_shield = 0.0
	max_absorb_shield = 0.0
	current_stamina = max_stamina
	current_potions = max_potions
	current_resonance = 0.0
	pending_weapon_id = -1
	stamina_regen_delay_timer = 0.0
	dodge_timer = 0.0
	potion_stiff_timer = 0.0
	hurt_timer = 0.0
	hurt_flash_timer = 0.0
	hitstun_icd_timer = 0.0
	invincible_timer = 0.0
	realtime_invincible_timer = 0.0
	rts_cmd_anim_timer = 0.0
	knockback_timer = 0.0
	current_state = HeroState.IDLE
	collision_mask = NORMAL_COLLISION_MASK
	if is_instance_valid(hurtbox):
		hurtbox.monitoring = true
		hurtbox.monitorable = true
	if is_instance_valid(status_manager):
		status_manager.clear_all()
	if is_instance_valid(stun_component):
		stun_component.configure(max_hp, PLAYER_STUN_DURATION)
	if is_instance_valid(visual_sprite):
		visual_sprite.modulate = Color.WHITE
		visual_sprite.play(&"idle")
	_emit_all_telemetry()


func _compute_knockback_velocity() -> Vector3:
	if knockback_timer <= 0.0:
		return Vector3.ZERO
	var ratio: float = clampf(knockback_timer / KNOCKBACK_DURATION, 0.0, 1.0)
	return knockback_dir * (knockback_initial_speed * ratio)


var _arpg_locked_target: Variant = null


func _toggle_arpg_lock_target() -> void:
	if _arpg_locked_target != null and is_instance_valid(_arpg_locked_target):
		_arpg_locked_target = null
		GameEvents.counter_triggered.emit("解除鎖定", global_position + Vector3(0.0, 2.1, 0.0))
		return
	var best: Node3D = _find_nearest_enemy_for_gamepad(14.0)
	if best != null:
		_arpg_locked_target = best
		GameEvents.counter_triggered.emit("鎖定目標", best.global_position + Vector3(0.0, 2.0, 0.0))


func _find_nearest_enemy_for_gamepad(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_range
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
		if d < best_d:
			best_d = d
			best = n3
	return best


func _update_aim_from_mouse() -> void:
	if InputDeviceManager.is_gamepad:
		if _arpg_locked_target != null:
			if not is_instance_valid(_arpg_locked_target) or (_arpg_locked_target.has_method("is_alive") and _arpg_locked_target.call("is_alive") != true):
				_arpg_locked_target = null
		var rstick: Vector2 = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
		if rstick.length() >= InputDeviceManager.STICK_DEADZONE:
			aim_dir = Vector3(rstick.x, 0.0, rstick.y).normalized()
			aim_world_point = global_position + aim_dir * 6.0 + Vector3(0.0, 0.9, 0.0)
		elif _arpg_locked_target != null and is_instance_valid(_arpg_locked_target):
			var lt: Node3D = _arpg_locked_target as Node3D
			var d_vec := Vector3(lt.global_position.x - global_position.x, 0.0, lt.global_position.z - global_position.z)
			if d_vec.length_squared() > 0.0001:
				aim_dir = d_vec.normalized()
			aim_world_point = Vector3(lt.global_position.x, 0.9, lt.global_position.z)
		else:
			var auto_tgt: Node3D = _find_nearest_enemy_for_gamepad(10.0)
			if auto_tgt != null:
				var ad := Vector3(auto_tgt.global_position.x - global_position.x, 0.0, auto_tgt.global_position.z - global_position.z)
				if ad.length_squared() > 0.0001:
					aim_dir = ad.normalized()
				aim_world_point = Vector3(auto_tgt.global_position.x, 0.9, auto_tgt.global_position.z)
			else:
				if move_dir.length_squared() > 0.001:
					aim_dir = move_dir.normalized()
				aim_world_point = global_position + aim_dir * 6.0 + Vector3(0.0, 0.9, 0.0)
		GameEvents.hero_aim_updated.emit(aim_world_point, aim_dir)
		return

	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return

	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var ray_origin: Vector3 = cam.project_ray_origin(mouse_pos)
	var ray_normal: Vector3 = cam.project_ray_normal(mouse_pos)
	var intersection: Variant = AIM_PLANE.intersects_ray(ray_origin, ray_normal)
	if intersection == null:
		return

	aim_world_point = intersection as Vector3
	var planar_delta := Vector3(
		aim_world_point.x - global_position.x,
		0.0,
		aim_world_point.z - global_position.z
	)
	if planar_delta.length_squared() > 0.0001:
		aim_dir = planar_delta.normalized()
		GameEvents.hero_aim_updated.emit(aim_world_point, aim_dir)


func _update_visuals() -> void:
	if is_instance_valid(visual_sprite):
		if current_state != HeroState.DEAD and current_state != HeroState.FROZEN:
			if aim_dir.x < -0.01:
				visual_sprite.flip_h = true
			elif aim_dir.x > 0.01:
				visual_sprite.flip_h = false

		# 寬幅 512×320 偏左 Pivot (x=160) 動態鏡像補償：確保左右翻轉時角色腳底站立點完全不瞬移
		if _using_hero_wide_sheet:
			visual_sprite.offset = Vector2(-_hero_wide_offset_x if visual_sprite.flip_h else _hero_wide_offset_x, _hero_wide_offset_y)

		var target_anim: StringName = _resolve_hero_anim_name(_get_desired_animation())
		if visual_sprite.animation != target_anim or (not visual_sprite.is_playing() and target_anim in [&"idle", &"run", &"stunned"]):
			visual_sprite.play(target_anim)

		visual_sprite.modulate = _get_status_modulate()

	if show_aim_debug_indicator:
		if is_instance_valid(aim_reticle):
			aim_reticle.global_position = Vector3(aim_world_point.x, 0.05, aim_world_point.z)
			var mat: StandardMaterial3D = (aim_reticle.mesh as TorusMesh).material as StandardMaterial3D if aim_reticle.mesh is TorusMesh else null
			if mat != null:
				if is_rts_mode:
					mat.albedo_color = Color(0.32, 0.92, 1.0, 0.95)
				elif ArenaManager.is_placement_mode_active():
					var ud: UnitData = ArenaManager.get_unit_data(ArenaManager.placement_unit_id)
					if ud != null and ud.is_boss:
						mat.albedo_color = Color(0.75, 0.30, 1.0, 0.95)
					elif ud != null and ud.faction == "enemy":
						mat.albedo_color = Color(1.0, 0.28, 0.28, 0.95)
					else:
						mat.albedo_color = Color(0.28, 0.72, 1.0, 0.95)
				else:
					mat.albedo_color = Color(1.0, 0.85, 0.25, 0.85)
		if is_instance_valid(aim_arrow):
			aim_arrow.visible = false

	if is_instance_valid(ground_facing_indicator):
		ground_facing_indicator.visible = (current_state != HeroState.DEAD)
		if current_state != HeroState.DEAD:
			ground_facing_indicator.set_facing_dir(aim_dir)
			ground_facing_indicator.set_opacity_multiplier(0.35 if is_smoke_hidden_from_mobs() else 1.0)


func _get_desired_animation() -> StringName:
	if rts_cmd_anim_timer > 0.0 and current_state in [HeroState.IDLE, HeroState.MOVE]:
		return &"rts_command"
	match current_state:
		HeroState.DEAD:
			return &"death"
		HeroState.FROZEN:
			return &"frozen"
		HeroState.STUNNED:
			return &"stunned"
		HeroState.HURT:
			return &"hurt"
		HeroState.DODGE:
			return &"dodge"
		HeroState.POTION:
			return &"use_potion"
		HeroState.ACTION:
			if active_weapon != null and active_weapon.is_busy:
				return active_weapon.get_desired_animation()
			return &"idle"
		HeroState.MOVE:
			return &"run"
		_:
			return &"idle"


func _get_status_modulate() -> Color:
	if hurt_flash_timer > 0.0:
		return Color(2.0, 2.0, 2.0, 1.0)
	var base_tint: Color = (
		status_manager.get_temporary_modulate_tint()
		if is_instance_valid(status_manager)
		else Color.WHITE
	)
	if active_weapon != null and active_weapon.has_method("is_holy_avatar_active") and bool(active_weapon.call("is_holy_avatar_active")):
		var pulse: float = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.012)
		base_tint = base_tint.lerp(Color(1.48, 1.36, 0.78, 1.0), 0.72 + 0.16 * pulse)
	if is_invincible():
		base_tint.a = 0.68
	if is_smoke_hidden_from_mobs():
		base_tint = base_tint.lerp(Color(0.62, 0.66, 0.78, 1.0), 0.45)
		base_tint.a = minf(base_tint.a, 0.38)
	elif is_hero_in_smoke():
		base_tint = base_tint.lerp(Color(0.78, 0.82, 0.92, 1.0), 0.25)
		base_tint.a = minf(base_tint.a, 0.84)
	return base_tint


func is_hero_in_smoke() -> bool:
	if active_weapon != null and active_weapon.has_method("is_hero_in_smoke"):
		return bool(active_weapon.call("is_hero_in_smoke"))
	return false


func is_smoke_hidden_from_mobs() -> bool:
	if current_state == HeroState.DEAD:
		return false
	if active_weapon != null and active_weapon.has_method("is_hero_smoke_hidden"):
		return bool(active_weapon.call("is_hero_smoke_hidden"))
	return false


func _return_from_interrupt() -> void:
	if is_instance_valid(status_manager):
		if status_manager.has_status("freeze"):
			current_state = HeroState.FROZEN
			return
		if status_manager.has_status("stun"):
			current_state = HeroState.STUNNED
			return
	current_state = HeroState.MOVE if move_dir.length_squared() > 0.001 else HeroState.IDLE


func can_switch_weapon_now() -> bool:
	if current_state != HeroState.IDLE and current_state != HeroState.MOVE:
		return false
	if active_weapon != null and active_weapon.is_busy:
		return false
	return true


func get_active_weapon_status_text() -> String:
	var txt: String = active_weapon.get_weapon_status_text() if active_weapon != null else "None"
	if pending_weapon_id >= 0 and pending_weapon_id < weapons.size():
		txt += " [待切→%s]" % weapons[pending_weapon_id].data.weapon_name
	return txt


func get_active_weapon_skill_slots() -> Array[Dictionary]:
	if active_weapon != null:
		return active_weapon.get_skill_hud_slots()
	return []


func _emit_all_telemetry() -> void:
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	GameEvents.hero_stamina_changed.emit(current_stamina, max_stamina)
	if is_instance_valid(stun_component):
		GameEvents.hero_stun_changed.emit(stun_component.current_stun, stun_component.get_threshold())
	GameEvents.hero_potion_changed.emit(current_potions, max_potions)
	GameEvents.hero_resonance_changed.emit(current_resonance, max_resonance)
	if active_weapon != null:
		active_weapon.emit_hud_telemetry()


func _on_stun_changed(curr: float, max_val: float) -> void:
	GameEvents.hero_stun_changed.emit(curr, max_val)


func _on_stun_triggered(duration: float) -> void:
	if current_state == HeroState.DEAD or is_weapon_stun_immune():
		if is_instance_valid(stun_component):
			stun_component.set_stun_active(false)
		return
	if is_instance_valid(status_manager):
		status_manager.apply_status("stun", duration)


func _on_status_applied(status_id: String, _duration: float) -> void:
	if current_state == HeroState.DEAD:
		return
	if status_id == "stun" and is_weapon_stun_immune():
		if is_instance_valid(status_manager):
			status_manager.remove_status("stun")
		return
	if status_id == "freeze":
		if active_weapon != null:
			active_weapon.on_interrupted()
		_end_dodge()
		potion_stiff_timer = 0.0
		current_state = HeroState.FROZEN
	elif status_id == "stun":
		if is_instance_valid(stun_component):
			stun_component.set_stun_active(true)
		if active_weapon != null:
			active_weapon.on_interrupted()
		_end_dodge()
		potion_stiff_timer = 0.0
		if current_state != HeroState.FROZEN:
			current_state = HeroState.STUNNED


func _on_status_removed(status_id: String) -> void:
	if status_id == "stun" and is_instance_valid(stun_component):
		stun_component.set_stun_active(false)
	if current_state == HeroState.DEAD:
		return
	if status_id == "freeze" or status_id == "stun":
		_return_from_interrupt()


func _on_dot_tick(status_id: String, amount: float) -> void:
	if current_state == HeroState.DEAD or amount <= 0.0:
		return
	var effective_dot: float = minf(amount, absorb_shield + current_hp)
	var hp_damage: float = _consume_absorb_shield(amount)
	if hp_damage > 0.0:
		current_hp = maxf(0.0, current_hp - hp_damage)
		GameEvents.damage_number_requested.emit(hp_damage, global_position + Vector3(0.0, 1.85, 0.0), "dot")
	if effective_dot > 0.0 and ArenaManager.is_stage_telemetry_active():
		var src_u: String = "dot"
		var src_side: String = ""
		if is_instance_valid(status_manager):
			var app: Dictionary = status_manager.get_status_applier(status_id)
			var uid: String = str(app.get("unit_id", ""))
			src_side = str(app.get("side", ""))
			if not uid.is_empty():
				src_u = uid
		ArenaManager.stage_telemetry.record_hero_damage_taken(src_u, effective_dot)
		if status_id == "bleed":
			ArenaManager.stage_telemetry.record_bleed_damage(effective_dot)
		if status_id == "corrupt_aura_dot":
			ArenaManager.stage_telemetry.record_corrupt_shield_aura_damage(effective_dot)
		if status_id == "corrupt_dot":
			ArenaManager.stage_telemetry.record_mage_dot_damage(effective_dot, false)
			if not src_side.is_empty() and src_u != "dot":
				ArenaManager.stage_telemetry.record_unit_dmg_dealt_only(src_side, src_u, effective_dot)
	GameEvents.hero_hp_changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		_die()


func _on_hot_tick(_status_id: String, amount: float) -> void:
	heal(amount)


func _on_battle_reset_requested(_enemy_total: int) -> void:
	reset_for_battle()


func _on_battle_cleared() -> void:
	reset_for_battle()


func _update_hero_corrupt_dot_vfx(delta: float) -> void:
	var stacks: int = 0
	if current_state != HeroState.DEAD and is_instance_valid(status_manager) and status_manager.has_method("get_corrupt_dot_stack_count"):
		stacks = int(status_manager.call("get_corrupt_dot_stack_count"))
	if stacks <= 0:
		if _corrupt_dot_vfx_sprite != null and is_instance_valid(_corrupt_dot_vfx_sprite):
			_corrupt_dot_vfx_sprite.visible = false
		_corrupt_dot_vfx_stacks = 0
		return
	if _corrupt_dot_vfx_sprite == null or not is_instance_valid(_corrupt_dot_vfx_sprite):
		var sp := Sprite3D.new()
		sp.name = "HeroCorruptDotVfx"
		sp.hframes = 8
		sp.vframes = 1
		sp.frame = 0
		sp.pixel_size = 0.0115
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sp.render_priority = 48
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.position = Vector3(0.0, 1.35, 0.0)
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
