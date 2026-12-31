class_name WeaponRapierBuckler
extends WeaponBase
## #4 細劍+盾槍（P12-07 新版重構：陰險決鬥・穿刺疊層 → 煙霧暗殺 → 響指連鎖爆破）
## 1. 被動「弱點穿刺」：上限 6 層 / 8.0s（重複疊加刷新）；正面 +1 層，側面／背面（依敵人 Facing 向量）或於煙霧圈內攻擊固定 +2 層。
## 2. 左鍵「單點前刺 / 長按穿身繞背」：0ms 朝滑鼠前刺（move_and_slide 防穿牆），單點命中即停不穿過；長按穿身繞至敵背強制 +2 層。
## 3. 右鍵「精準招架」：0.00s～0.50s 嚴格真實時間窗（不受 RTS 0.1x 影響）；成功斷敵招（含首領）、0.38s 無敵幀、
##    原地掉 2.0s 迷你黑煙（不耗 Q 充能）、move_and_slide 瞬步繞至敵背、並將右鍵 CD 縮短至 0.30s 以便連架首領連擊。
## 4. Q 鍵「黑火藥煙霧彈」：2 層充能（2/2）；朝滑鼠投擲 4.0s 地板煙霧圈；圈內非首領小怪無法索敵、全攻擊視為背刺（+2 層）、
##    攻擊瞬間短暫現形 0.5s 後立刻重新隱入煙霧。
## 5. E 鍵「原地響指・連鎖爆破」：1～2 層清層單體爆破；3～6 層清層觸發 2.2m AOE 爆破並延遲 0.08s（time_scale）連鎖引爆附近帶穿刺敵人（單次引爆鏈每敵限爆 1 次）。
## 6. R 鍵「暗影圓舞曲」：短暫無敵化為殘影，對範圍內全員高速瞬移背刺 1 次（全員固定 +2 層穿刺），最後滑回原地收刀，可無縫接 E 響指骨牌大爆破。

signal smoke_charges_changed(charges: int, max_charges: int, recharge_remaining: float)
signal smoke_stealth_changed(in_smoke: bool, is_hidden: bool, reveal_remaining: float)

const THRUST_HALF_ANGLE_DEG: float = 34.0

## 可於 Inspector 微調之長按穿身繞背門檻（定案 0.22s～0.25s，預設 0.24s）與左鍵耗耐（預設 3.5）
@export var lmb_hold_threshold: float = 0.24
@export var lmb_stamina_cost: float = 3.5
## R 暗影圓舞曲演出節奏參數（皆乘算 Engine.time_scale）
@export var waltz_windup_duration: float = 0.12
@export var waltz_hop_interval: float = 0.06
@export var waltz_max_hop_total: float = 0.90
@export var waltz_trail_lifetime: float = 0.40

## Q 煙霧彈 2 層充能制（背景亦可回復，乘算 Engine.time_scale）
var q_max_charges: int = 2
var q_charges: int = 2
var q_recharge_timer: float = 0.0

## 煙霧圈列表：{pos: Vector3, radius: float, remaining: float, duration: float, is_mini: bool, root: Node3D}
var _smoke_zones: Array[Dictionary] = []
var smoke_reveal_timer: float = 0.0
var _last_in_smoke: bool = false
var _last_smoke_hidden: bool = false

## 左鍵：單點前刺 vs 長按穿身繞背狀態
var _aim_dir_locked: Vector3 = Vector3.RIGHT
var _lmb_hold_elapsed: float = 0.0
var _lmb_still_held: bool = false
var _lmb_is_passthrough: bool = false
var _lmb_stopped_on_hit: bool = false
var _lmb_resonance_awarded: bool = false
var _lmb_backstab_stamina_awarded: bool = false
var _lmb_move_dur: float = 0.24
var _lmb_dist: float = 2.3

## 右鍵：精準招架（前 0.50s 嚴格真實時間 unscaled_dt）與招架後繞背滑步
var _parry_active: bool = false
var _parry_triggered: bool = false
var _parry_realtime_elapsed: float = 0.0
var _parry_recovery_elapsed: float = 0.0
var _parry_slide_dir: Vector3 = Vector3.RIGHT
var _parry_slide_dist: float = 0.0
var _parry_slide_dur: float = 0.15
var _parry_pending_landing_smoke: bool = false

## E 響指連鎖爆破隊列：{target: Node3D, delay: float, chain_id: int, from_pos: Vector3}
var _chain_seq: int = 0
var _chain_detonated_sets: Dictionary = {}       # chain_id -> Dictionary{instance_id: true}
var _pending_chain_detonations: Array[Dictionary] = []
var _move_hit_fired: bool = false

## R 暗影圓舞曲狀態（0.12s 起手預告 → 0.06s 間隔全員背刺＋0.4s 軌跡殘影 → 滑回原地收刀並同步閃爍穿刺印記）
var _waltz_origin_pos: Vector3 = Vector3.ZERO
var _waltz_targets: Array = []
var _waltz_hit_enemies: Array = []
var _waltz_is_single_target: bool = false
var _waltz_index: int = 0
var _waltz_phase: String = ""                    # "windup" / "hopping" / "returning"
var _waltz_windup_timer: float = 0.0
var _waltz_hop_timer: float = 0.0
var _waltz_effective_hop: float = 0.06
var _waltz_return_dir: Vector3 = Vector3.ZERO
var _waltz_return_dist: float = 0.0
var _waltz_return_elapsed: float = 0.0
var _waltz_return_dur: float = 0.16

## 3D 頭頂穿刺層數標記（instance_id -> {target: Node3D, label: Label3D}）
var _mark_badges: Dictionary = {}


func setup(p_hero: CharacterBody3D, p_data: WeaponData) -> void:
	super.setup(p_hero, p_data)
	q_max_charges = maxi(1, int(data.get_param("q_max_charges", 2.0))) if data != null else 2
	q_charges = q_max_charges
	q_recharge_timer = 0.0
	if data != null and data.extra_params.has("lmb_hold_threshold"):
		lmb_hold_threshold = data.get_param("lmb_hold_threshold", 0.24)
	if data != null:
		lmb_stamina_cost = data.get_skill_stamina("light", 3.5)
		waltz_windup_duration = data.get_duration("r_waltz_windup", 0.12)
		waltz_hop_interval = data.get_duration("r_waltz_hop", 0.06)
		waltz_max_hop_total = data.get_duration("r_waltz_max_hop_total", 0.90)
		waltz_trail_lifetime = data.get_duration("r_waltz_trail_lifetime", 0.40)


func on_equip() -> void:
	super.on_equip()
	smoke_charges_changed.emit(q_charges, q_max_charges, q_recharge_timer)
	_emit_smoke_stealth_if_changed(true)
	emit_hud_telemetry()


func on_unequip() -> void:
	smoke_reveal_timer = 0.0
	_emit_smoke_stealth_if_changed(true)
	super.on_unequip()


func _exit_tree() -> void:
	_clear_all_smoke_zones()
	_clear_all_mark_badges()


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	q_charges = q_max_charges
	q_recharge_timer = 0.0
	smoke_reveal_timer = 0.0
	_pending_chain_detonations.clear()
	_chain_detonated_sets.clear()
	_clear_all_smoke_zones()
	_clear_all_mark_badges()
	smoke_charges_changed.emit(q_charges, q_max_charges, q_recharge_timer)
	_emit_smoke_stealth_if_changed(true)
	emit_hud_telemetry()


func on_dodge_started() -> void:
	if current_move_id == "rmb_parry" and not _parry_triggered:
		start_cooldown("rmb")
	super.on_dodge_started()


func on_interrupted() -> void:
	if current_move_id == "rmb_parry" and not _parry_triggered:
		start_cooldown("rmb")
	super.on_interrupted()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_lmb_hold_elapsed = 0.0
	_lmb_still_held = false
	_lmb_is_passthrough = false
	_lmb_stopped_on_hit = false
	_lmb_resonance_awarded = false
	_lmb_backstab_stamina_awarded = false
	_parry_active = false
	_parry_triggered = false
	_parry_realtime_elapsed = 0.0
	_parry_recovery_elapsed = 0.0
	_parry_pending_landing_smoke = false
	_waltz_targets.clear()
	_waltz_hit_enemies.clear()
	_waltz_is_single_target = false
	_waltz_index = 0
	_waltz_phase = ""
	_waltz_windup_timer = 0.0
	_waltz_hop_timer = 0.0
	_waltz_effective_hop = 0.06


## 供 HeroController 與 AIUnit 查詢之煙霧狀態接口
func is_hero_in_smoke() -> bool:
	if not is_instance_valid(hero) or _smoke_zones.is_empty():
		return false
	var hp := Vector2(hero.global_position.x, hero.global_position.z)
	for z in _smoke_zones:
		var zp: Vector3 = z["pos"] as Vector3
		var r: float = float(z["radius"])
		if hp.distance_squared_to(Vector2(zp.x, zp.z)) <= r * r:
			return true
	return false


func is_hero_smoke_hidden() -> bool:
	return is_hero_in_smoke() and smoke_reveal_timer <= 0.0


func _trigger_smoke_attack_reveal() -> void:
	if is_hero_in_smoke():
		smoke_reveal_timer = data.get_param("smoke_attack_reveal_dur", 0.50)
		_emit_smoke_stealth_if_changed(false)


func _emit_smoke_stealth_if_changed(force: bool) -> void:
	var in_s: bool = is_hero_in_smoke()
	var hid: bool = is_hero_smoke_hidden()
	if force or in_s != _last_in_smoke or hid != _last_smoke_hidden:
		_last_in_smoke = in_s
		_last_smoke_hidden = hid
		smoke_stealth_changed.emit(in_s, hid, smoke_reveal_timer)


func fill_weapon_resource() -> void:
	q_charges = q_max_charges
	q_recharge_timer = 0.0
	smoke_charges_changed.emit(q_charges, q_max_charges, q_recharge_timer)
	emit_hud_telemetry()


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. R 暗影圓舞曲進行中不接受覆寫（全程無敵殘影）
	if current_move_id == "r_shadow_waltz":
		return

	# 2. R 鍵：暗影圓舞曲（可取消左鍵後搖）
	if bool(inp["r_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("r"):
			_try_start_r_shadow_waltz()
		return

	# 3. E 鍵：原地響指・連鎖爆破（可取消左鍵後搖，落地可無縫接 E）
	if bool(inp["e_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("e"):
			_try_start_e_snap_detonate()
		return

	# 4. Q 鍵：黑火藥煙霧彈（2 層充能，可取消左鍵後搖）
	if bool(inp["q_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_q_smoke_bomb()
		return

	# 5. 右鍵：精準招架（0 耐力，強制中斷左鍵後搖／蓄勢與多數收招動作立即舉劍，0.00s～0.50s 真實時間）
	if bool(inp["rmb_just"]):
		var can_parry_override: bool = (
			not is_skill_on_cooldown("rmb")
			and current_move_id != "rmb_parry"
			and current_move_id != "r_shadow_waltz"
		)
		if can_parry_override:
			_try_start_rmb_parry()
		return

	# 6. 左鍵：單點前刺（放開即發、命中即停） / 長按穿身繞背（持續按住 >= 0.24s 才穿透）
	if bool(inp["light_just"]):
		if is_busy:
			if is_light_combo_action and current_move_id != "light_windup" and is_buffer_window_open():
				buffered_input = "light"
			return
		_try_start_lmb_windup()


func _consume_buffered_input(input_type: String) -> void:
	if input_type == "light":
		_try_start_lmb_windup()


## === 左鍵起手分流：先舉劍蓄勢（不穿透），放開 < 0.24s 走「單點前刺 1.0x」，按住 >= 0.24s 走「長按穿身繞背 1.0x」===
func _try_start_lmb_windup() -> void:
	if not bool(hero.call("can_spend_stamina", lmb_stamina_cost)):
		return
	_aim_dir_locked = get_hero_aim_dir()
	_lmb_hold_elapsed = 0.0
	_lmb_still_held = Input.is_action_pressed("attack_light")
	_lmb_is_passthrough = false
	_lmb_stopped_on_hit = false
	_lmb_resonance_awarded = false
	_lmb_backstab_stamina_awarded = false
	# 蓄勢期間嚴格禁止穿透單位，且標記為 is_light_attack = true 確保隨時可被右鍵/Q/E/R/Space 中斷
	start_action("light_windup", &"rapier_combo", maxf(0.25, lmb_hold_threshold + 0.05), false, true)
	action_velocity = Vector3.ZERO


func _launch_lmb_tap_thrust() -> void:
	if not bool(hero.call("spend_stamina", lmb_stamina_cost)):
		finish_action()
		return
	combo_step = 0
	_aim_dir_locked = get_hero_aim_dir()
	_lmb_is_passthrough = false
	_lmb_stopped_on_hit = false
	_lmb_resonance_awarded = false
	_lmb_backstab_stamina_awarded = false
	_lmb_dist = data.get_param("lmb_tap_dist", 2.1)
	_lmb_move_dur = 0.20
	_trigger_smoke_attack_reveal()

	var dur: float = data.get_duration("light_tap", 0.34)
	# 單點前刺：統一 1.0x，嚴格保持 ignore_unit_bodies_during_action = false，不可關閉敵人阻擋
	start_action("light_tap_thrust", &"rapier_combo", dur, false, true)
	spawn_temp_vfx_disc(hero.global_position, 0.50, Color(0.82, 0.90, 1.0, 0.36), 0.14)


func _launch_lmb_pierce_dash() -> void:
	if not bool(hero.call("spend_stamina", lmb_stamina_cost)):
		finish_action()
		return
	combo_step = 0
	_aim_dir_locked = get_hero_aim_dir()
	_lmb_is_passthrough = true
	_lmb_stopped_on_hit = false
	_lmb_resonance_awarded = false
	_lmb_backstab_stamina_awarded = false
	_lmb_dist = data.get_param("lmb_pierce_dist", 4.0)
	_lmb_move_dur = 0.26
	_trigger_smoke_attack_reveal()

	var dur: float = data.get_duration("light_pierce", 0.42)
	# 長按穿身繞背：統一 1.0x，覆蓋整段位移（約 0.26s）之短暫無敵幀，穿透到敵人正後方拿 +2 層背刺穿刺
	start_action("light_pierce_dash", &"rapier_feint_step", dur, true, true)
	is_invincible_action = true
	spawn_temp_vfx_disc(hero.global_position, 0.85, Color(0.76, 0.45, 1.0, 0.58), 0.20)


## === 右鍵：精準招架（0 耐力，強制中斷後搖立即舉劍；0.00s～0.50s 真實時間判定；成功回 +20 耐並縮 CD 至 0.30s）===
func _try_start_rmb_parry() -> void:
	var cost: float = data.get_skill_stamina("rmb", 0.0)
	if cost > 0.0 and not bool(hero.call("spend_stamina", cost)):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	_aim_dir_locked = get_hero_aim_dir()
	_parry_active = true
	_parry_triggered = false
	_parry_realtime_elapsed = 0.0
	_parry_recovery_elapsed = 0.0

	var total_dur: float = data.get_param("parry_total_duration", 0.72)
	start_action("rmb_parry", &"rapier_parry", total_dur, false, false)
	action_velocity = Vector3.ZERO
	spawn_temp_vfx_disc(hero.global_position, 1.15, Color(0.55, 0.88, 1.0, 0.50), 0.26)
	emit_hud_telemetry()


## === Q 鍵：黑火藥煙霧彈（2 層充能，4.0s 地板煙霧圈）===
func _try_start_q_smoke_bomb() -> void:
	var no_cd: bool = is_instance_valid(hero) and bool(hero.get("debug_no_cooldown"))
	if not no_cd and q_charges <= 0:
		return
	var cost: float = data.get_skill_stamina("q", 10.0)
	if not bool(hero.call("spend_stamina", cost)):
		return
	if is_busy:
		cancel_current_action_for_override()

	if not no_cd:
		var was_full: bool = (q_charges >= q_max_charges)
		q_charges = maxi(0, q_charges - 1)
		if was_full or q_recharge_timer <= 0.0:
			q_recharge_timer = data.get_skill_cd("q", 7.0)
		smoke_charges_changed.emit(q_charges, q_max_charges, q_recharge_timer)

	combo_step = 0
	_aim_dir_locked = get_hero_aim_dir()
	var aim_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var offset := Vector3(aim_pt.x - hero.global_position.x, 0.0, aim_pt.z - hero.global_position.z)
	var max_throw: float = data.get_param("q_throw_max_dist", 8.0)
	if offset.length() > max_throw:
		offset = offset.normalized() * max_throw
	var target_pos: Vector3 = _clamp_safe_pos(Vector3(hero.global_position.x + offset.x, 0.0, hero.global_position.z + offset.z))

	# 視覺拋擲弧線＋落地生成 4.0s 黑火藥煙霧圈
	spawn_temp_vfx_beam(hero.global_position + Vector3(0.0, 0.95, 0.0), target_pos + Vector3(0.0, 0.4, 0.0), 0.16, Color(0.38, 0.36, 0.45, 0.72), 0.18)
	_spawn_smoke_zone(
		target_pos,
		data.get_param("q_smoke_radius", 3.2),
		data.get_param("q_smoke_duration", 4.0),
		false
	)
	start_action("q_smoke", &"rapier_powder_scatter", data.get_duration("q_smoke", 0.28), false, false)
	emit_hud_telemetry()


## === E 鍵：原地響指・連鎖爆破 ===
func _try_start_e_snap_detonate() -> void:
	var cost: float = data.get_skill_stamina("e", 10.0)
	if not bool(hero.call("spend_stamina", cost)):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	start_cooldown("e")
	_aim_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_trigger_smoke_attack_reveal()
	start_action("e_snap", &"rapier_gun_blast", data.get_duration("e_snap", 0.34), false, false)
	emit_hud_telemetry()


## === R 鍵：暗影圓舞曲（0.12s 起手預告 → 0.06s 間隔無敵殘影全員瞬移背刺 +2 層 → 滑回原地收刀＋印記高亮）===
func _try_start_r_shadow_waltz() -> void:
	var radius: float = data.get_param("r_waltz_radius", 8.5)
	var targets: Array = _collect_enemies_within_radius(hero.global_position, radius)
	if targets.is_empty():
		GameEvents.counter_triggered.emit("範圍內無目標", hero.global_position + Vector3(0.0, 2.2, 0.0))
		return

	var cost: float = data.get_skill_stamina("r", 15.0)
	if not bool(hero.call("spend_stamina", cost)):
		return
	if is_busy:
		cancel_current_action_for_override()

	combo_step = 0
	start_cooldown("r")
	_trigger_smoke_attack_reveal()

	_waltz_origin_pos = _clamp_safe_pos(hero.global_position)
	# 單體目標補償：僅鎖定 1 名敵人時，高速來回瞬移背刺 3 次（總計 +6 層直接疊滿）
	_waltz_is_single_target = (targets.size() == 1)
	if _waltz_is_single_target:
		_waltz_targets = [targets[0], targets[0], targets[0]]
	else:
		_waltz_targets = targets
	_waltz_hit_enemies.clear()
	_waltz_index = 0
	_waltz_phase = "windup"
	_waltz_windup_timer = maxf(0.05, waltz_windup_duration)

	# 目標過多時自動微縮單次間隔，確保總跳躍演出不超過 0.90s
	var hop_count: int = _waltz_targets.size()
	var raw_total: float = float(hop_count) * waltz_hop_interval
	if raw_total > waltz_max_hop_total and hop_count > 0:
		_waltz_effective_hop = maxf(0.025, waltz_max_hop_total / float(hop_count))
	else:
		_waltz_effective_hop = waltz_hop_interval
	_waltz_hop_timer = 0.0

	var ret_dur: float = data.get_duration("r_waltz_return", 0.16)
	var total_dur: float = _waltz_windup_timer + float(hop_count) * _waltz_effective_hop + ret_dur + 0.15
	start_action("r_shadow_waltz", &"rapier_shadow_waltz", total_dur, true, false)
	is_invincible_action = true
	action_velocity = Vector3.ZERO

	# 起手 0.12s 微預告視覺：腳底蓄力暗紫亮環＋壓暗閃光
	spawn_temp_vfx_disc(_waltz_origin_pos, 2.6, Color(0.18, 0.12, 0.34, 0.72), _waltz_windup_timer + 0.12)
	_spawn_waltz_ring(_waltz_origin_pos, 2.2, Color(0.76, 0.54, 1.0, 0.95), _waltz_windup_timer + 0.18)
	GameEvents.counter_triggered.emit("暗影圓舞曲・單體三連!" if _waltz_is_single_target else "暗影圓舞曲!", hero.global_position + Vector3(0.0, 2.35, 0.0))
	emit_hud_telemetry()


func tick_background(delta: float) -> void:
	super.tick_background(delta)
	_tick_q_charges(delta)
	_tick_smoke_zones(delta)
	_tick_chain_detonations(delta)
	_tick_mark_badges()


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	_tick_q_charges(delta)
	_tick_smoke_zones(delta)
	_tick_chain_detonations(delta)
	_tick_mark_badges()

	if smoke_reveal_timer > 0.0:
		smoke_reveal_timer = maxf(0.0, smoke_reveal_timer - delta)
	_emit_smoke_stealth_if_changed(false)

	if not is_busy:
		return

	action_elapsed += delta
	match current_move_id:
		"light_windup":
			action_velocity = Vector3.ZERO
			_aim_dir_locked = get_hero_aim_dir()
			if not Input.is_action_pressed("attack_light"):
				# 未滿長按門檻即放開 → 單點前刺（命中即停、絕不穿身）
				_launch_lmb_tap_thrust()
				return
			_lmb_hold_elapsed += unscaled_dt
			if _lmb_hold_elapsed >= lmb_hold_threshold:
				# 持續按住達 0.24s 門檻 → 長按穿身繞背（穿透敵身必拿 +2 穿刺）
				_launch_lmb_pierce_dash()
				return
			return

		"light_tap_thrust":
			_tick_lmb_tap_thrust()

		"light_pierce_dash":
			_tick_lmb_pierce_dash()

		"rmb_parry":
			action_velocity = Vector3.ZERO
			var active_win: float = data.get_param("parry_active_window", 0.50)
			var total_dur: float = data.get_param("parry_total_duration", 0.72)
			var recovery_dur: float = maxf(0.05, total_dur - active_win)

			# 前 0.50s 精準招架嚴格採真實時間 unscaled_dt（不受 RTS 0.1x 影響）
			if _parry_realtime_elapsed < active_win:
				_parry_realtime_elapsed += unscaled_dt
				_parry_active = (_parry_realtime_elapsed < active_win) and (not _parry_triggered)
			else:
				_parry_active = false
				_parry_recovery_elapsed += delta
				if _parry_recovery_elapsed >= recovery_dur:
					start_cooldown("rmb")
					finish_action()
					emit_hud_telemetry()
					return
			return

		"rmb_parry_slide":
			# 招架成功後高速滑到敵人正後方 1.75m（走 action_velocity -> hero.move_and_slide 防穿牆），落地瞬間於玩家落點生成 2.0s 迷你黑煙
			action_velocity = _compute_slide_velocity(_parry_slide_dir, _parry_slide_dist, action_elapsed, _parry_slide_dur)
			if action_elapsed >= action_duration:
				if _parry_pending_landing_smoke:
					_parry_pending_landing_smoke = false
					_spawn_smoke_zone(
						hero.global_position,
						data.get_param("parry_mini_smoke_radius", 2.4),
						data.get_param("parry_mini_smoke_dur", 2.0),
						true
					)
					_emit_smoke_stealth_if_changed(true)
				is_invincible_action = false
				finish_action()
				emit_hud_telemetry()
				return

		"q_smoke":
			action_velocity = Vector3.ZERO
			if action_elapsed >= action_duration:
				finish_action()
				return

		"e_snap":
			action_velocity = Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.08:
				_move_hit_fired = true
				_execute_e_snap_initial_wave()
			if action_elapsed >= action_duration:
				finish_action()
				return

		"r_shadow_waltz":
			_tick_r_shadow_waltz(delta)
			return

	if action_elapsed >= action_duration:
		is_invincible_action = false
		finish_action()


## 單點前刺：一旦接觸或命中前方敵人，立刻歸零剩餘位移停在敵人正面（嚴禁穿身）
func _tick_lmb_tap_thrust() -> void:
	ignore_unit_bodies_during_action = false

	# 若已接觸敵人（淨距 <= 0.35m）或已命中目標，立即歸零位移停在敵人正面
	var contact_enemy: bool = _has_enemy_blocking_front(0.35, 55.0)
	if _lmb_stopped_on_hit or contact_enemy:
		_lmb_stopped_on_hit = true
		action_velocity = Vector3.ZERO
	else:
		action_velocity = _compute_slide_velocity(_aim_dir_locked, _lmb_dist, action_elapsed, _lmb_move_dur)

	# 立即偵測刺擊命中（無前搖盲區，接觸即停步並結算傷害）
	if action_elapsed <= _lmb_move_dur + 0.04 and hit_targets.is_empty():
		var reach: float = data.primary_range
		var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, reach, THRUST_HALF_ANGLE_DEG, true)
		if not hits.is_empty():
			_lmb_stopped_on_hit = true
			action_velocity = Vector3.ZERO

			var dmg_mult: float = data.get_move_mult("light_tap", 1.0)
			var dmg: float = get_hero_base_attack() * dmg_mult
			var p0: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
			spawn_temp_vfx_beam(p0, p0 + _aim_dir_locked * reach, 0.22, Color(0.88, 0.96, 1.0, 0.88), 0.16)

			for t in hits:
				var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("melee", 1.0), true, 0.0)
				pkt.set_source_position(hero.global_position)
				var mark_res: Dictionary = _apply_pierce_mark(t, hero.global_position, false)
				var is_bs: bool = bool(mark_res.get("backstab", false))
				if is_bs:
					pkt.hit_style = "crit"
				var note: String = "%s 穿刺%d/6 (+%d)" % [
					"背刺" if is_bs else "前刺",
					int(mark_res.get("stacks", 0)),
					int(mark_res.get("added", 0)),
				]
				if deliver_hit(t, pkt, note) > 0.0:
					if not _lmb_resonance_awarded:
						_lmb_resonance_awarded = true
						hero.call("add_resonance", data.get_resonance_gain("light", 2.0))
					if is_bs and not _lmb_backstab_stamina_awarded:
						_lmb_backstab_stamina_awarded = true
						hero.call("restore_stamina", data.get_param("lmb_backstab_stamina_restore", 5.0))


## 長按穿身繞背：統一 1.0x，位移期間（0.26s）全程無敵，透過 move_and_slide 穿透敵人繞至背後（固定 +2 層穿刺＋回 5 耐）
func _tick_lmb_pierce_dash() -> void:
	var inv_dur: float = data.get_param("lmb_pierce_invincible_dur", 0.26)
	is_invincible_action = (action_elapsed <= inv_dur)
	ignore_unit_bodies_during_action = true
	action_velocity = _compute_slide_velocity(_aim_dir_locked, _lmb_dist, action_elapsed, _lmb_move_dur)

	if action_elapsed <= _lmb_move_dur + 0.04:
		var reach: float = data.primary_range + 0.35
		var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, reach, THRUST_HALF_ANGLE_DEG + 10.0, true)
		if not hits.is_empty():
			var dmg_mult: float = data.get_move_mult("light_pierce", 1.0)
			var dmg: float = get_hero_base_attack() * dmg_mult
			var p0: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
			spawn_temp_vfx_beam(p0, p0 + _aim_dir_locked * reach, 0.28, Color(0.86, 0.52, 1.0, 0.92), 0.18)

			for t in hits:
				var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("melee", 1.0), true, 0.0)
				pkt.set_source_position(hero.global_position)
				pkt.hit_style = "crit"
				var mark_res: Dictionary = _apply_pierce_mark(t, hero.global_position, true)
				var note: String = "穿身繞背 穿刺%d/6 (+2)" % int(mark_res.get("stacks", 0))
				if deliver_hit(t, pkt, note) > 0.0:
					if not _lmb_resonance_awarded:
						_lmb_resonance_awarded = true
						hero.call("add_resonance", data.get_resonance_gain("light", 2.0))
					if not _lmb_backstab_stamina_awarded:
						_lmb_backstab_stamina_awarded = true
						hero.call("restore_stamina", data.get_param("lmb_backstab_stamina_restore", 5.0))


func _has_enemy_blocking_front(max_net_gap: float, half_angle_deg: float) -> bool:
	var cos_lim: float = cos(deg_to_rad(half_angle_deg))
	for e in get_enemy_targets():
		if compute_net_distance(e) > max_net_gap:
			continue
		var to_e := Vector3(e.global_position.x - hero.global_position.x, 0.0, e.global_position.z - hero.global_position.z)
		if to_e.length_squared() < 0.01 or _aim_dir_locked.dot(to_e.normalized()) >= cos_lim:
			return true
	return false


## === 右鍵精準招架攔截（0.00s～0.50s 真實時間；斷敵招＋0.38s 無敵＋回 +20 耐＋原地 2.0s 迷你煙＋滑至敵背 1.75m＋CD 降至 0.30s）===
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if current_move_id != "rmb_parry" or not _parry_active or _parry_triggered:
		return {"handled": false}

	_parry_triggered = true
	_parry_active = false

	# 1. 立即給滿 0.38s 真實時間無敵幀（確保不吃同幀或緊接而來的後續傷害）
	var inv_dur: float = data.get_param("parry_invincible_dur", 0.38)
	hero.call("grant_realtime_invincibility", inv_dur)
	is_invincible_action = true

	# 2. 斷敵招（含首領）、+5 共鳴、額外回復 +20 耐力
	interrupt_attacker(packet.attacker, "PARRY +20耐")
	hero.call("add_resonance", data.get_resonance_gain("parry_success", 5.0))
	hero.call("restore_stamina", data.get_param("parry_stamina_restore", 20.0))
	spawn_temp_vfx_disc(hero.global_position, 2.3, Color(0.55, 0.94, 1.0, 0.86), 0.26)

	# 3. 標記繞背落點生成 2.0s 迷你黑煙（於 rmb_parry_slide 完成落地瞬間在玩家背後落點生成，不消耗 Q 充能）
	_parry_pending_landing_smoke = true

	# 4. 大幅縮短右鍵 CD 至 0.30s（便於連續招架首領多段連擊）
	start_cooldown("rmb", data.get_param("parry_success_cd", 0.30))

	# 5. 瞬步滑到該敵人正後方 1.5m～2.0m（預設 1.75m 淨距，統一走 move_and_slide 防穿牆）
	var clearance: float = data.get_param("parry_behind_clearance", 1.75)
	var behind_pos: Vector3 = _compute_behind_position(packet.attacker, hero.global_position + _aim_dir_locked * 3.0, clearance)
	var delta_vec := Vector3(behind_pos.x - hero.global_position.x, 0.0, behind_pos.z - hero.global_position.z)
	_parry_slide_dur = data.get_duration("rmb_parry_slide", 0.18)
	_parry_slide_dist = minf(delta_vec.length(), 7.5)
	_parry_slide_dir = delta_vec.normalized() if delta_vec.length_squared() > 0.0001 else _aim_dir_locked

	# 視覺：青紫色殘影軌跡＋敵背落點閃環
	spawn_temp_vfx_beam(hero.global_position + Vector3(0.0, 0.90, 0.0), behind_pos + Vector3(0.0, 0.90, 0.0), 0.36, Color(0.55, 0.90, 1.0, 0.85), 0.24)
	spawn_temp_vfx_disc(behind_pos, 1.25, Color(0.72, 0.52, 1.0, 0.65), 0.26)

	start_action("rmb_parry_slide", &"rapier_feint_step", _parry_slide_dur, true, false)
	is_invincible_action = true
	emit_hud_telemetry()
	return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "PARRY"}


## === E 鍵原地響指：先掃描 9.0m 內帶穿刺敵人即時引爆，3～6 層觸發 2.2m AOE 並延遲 0.08s 連鎖引爆 ===
func _execute_e_snap_initial_wave() -> void:
	var snap_radius: float = data.get_param("e_snap_radius", 9.0)
	spawn_temp_vfx_disc(hero.global_position, 2.4, Color(1.0, 0.72, 0.25, 0.75), 0.24)
	spawn_temp_vfx_disc(hero.global_position, snap_radius * 0.45, Color(1.0, 0.42, 0.28, 0.38), 0.20)

	_chain_seq += 1
	var chain_id: int = _chain_seq
	_chain_detonated_sets[chain_id] = {}

	var candidates: Array = _collect_enemies_within_radius(hero.global_position, snap_radius)
	# 先篩選範圍內帶有穿刺印記之目標，並依層數由高至低排序
	var marked_candidates: Array = []
	for e in candidates:
		if _get_enemy_pierce_stacks(e as Node3D) > 0:
			marked_candidates.append(e)
	marked_candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		var sa: int = _get_enemy_pierce_stacks(a)
		var sb: int = _get_enemy_pierce_stacks(b)
		if sa != sb:
			return sa > sb
		return hero.global_position.distance_squared_to(a.global_position) < hero.global_position.distance_squared_to(b.global_position)
	)

	# 單體集中爆破判定：僅引爆 1 名敵人且其 2.2m 內無其他可連鎖帶印記敵人 → 套用 +50% 增傷
	var is_focused_single: bool = false
	if marked_candidates.size() == 1:
		var solo_tgt: Node3D = marked_candidates[0] as Node3D
		var solo_stacks: int = _get_enemy_pierce_stacks(solo_tgt)
		var aoe_r: float = data.get_param("e_aoe_radius", 2.2)
		var will_chain: bool = (solo_stacks >= 3) and _has_other_marked_in_radius(solo_tgt, aoe_r)
		is_focused_single = not will_chain

	var popped_count: int = 0
	var had_big_pop: bool = false
	for e in marked_candidates:
		var n3: Node3D = e as Node3D
		if _is_queued_in_chain(chain_id, n3.get_instance_id()):
			continue
		if _get_enemy_pierce_stacks(n3) > 0:
			var stacks_popped: int = _detonate_enemy_pierce(n3, chain_id, hero.global_position, is_focused_single)
			if stacks_popped > 0:
				popped_count += 1
				if stacks_popped >= 6:
					had_big_pop = true

	if popped_count > 0:
		var banner_txt: String = "集中爆破 +50%!" if is_focused_single else ("響指爆破 ×%d!" % popped_count)
		GameEvents.counter_triggered.emit(banner_txt, hero.global_position + Vector3(0.0, 2.35, 0.0))
		hero.call("add_resonance", data.get_resonance_gain("snap_chain_bonus", 9.0) if (popped_count >= 3 or had_big_pop) else data.get_resonance_gain("skill", 5.0))
	else:
		GameEvents.counter_triggered.emit("無穿刺目標", hero.global_position + Vector3(0.0, 2.2, 0.0))


func _has_other_marked_in_radius(center_target: Node3D, radius: float) -> bool:
	var c_pos: Vector3 = center_target.global_position
	for enemy in get_enemy_targets():
		if enemy == center_target:
			continue
		var d: float = Vector2(enemy.global_position.x - c_pos.x, enemy.global_position.z - c_pos.z).length()
		if d <= radius + get_target_radius(enemy) and _get_enemy_pierce_stacks(enemy) > 0:
			return true
	return false


func _detonate_enemy_pierce(target: Node3D, chain_id: int, from_pos: Vector3, focused_single: bool = false) -> int:
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		return 0
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		return 0

	var detonated_map: Dictionary = _chain_detonated_sets.get(chain_id, {}) as Dictionary
	var tid: int = target.get_instance_id()
	# 防無窮迴圈：單次引爆鏈每敵限爆 1 次
	if detonated_map.has(tid):
		return 0

	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null:
		return 0
	var stacks: int = sm.consume_status_stacks("pierce_mark")
	if stacks <= 0:
		return 0

	detonated_map[tid] = true
	_chain_detonated_sets[chain_id] = detonated_map
	_remove_mark_badge(tid)
	# E 響指引爆：每炸中 1 名帶穿刺敵人（含 0.08s 骨牌連鎖引爆）回復耐力 +5
	hero.call("restore_stamina", data.get_param("e_detonate_stamina_restore", 5.0))

	var blast_pos: Vector3 = target.global_position
	var mult_key: String = "snap_%d" % clampi(stacks, 1, 6)
	var base_mult: float = data.get_move_mult(mult_key, 0.85 * float(stacks))
	var focus_mult: float = (1.0 + data.get_param("e_focused_single_bonus", 0.50)) if focused_single else 1.0
	var mult: float = base_mult * focus_mult
	var dmg: float = get_hero_base_attack() * mult
	var is_aoe: bool = stacks >= 3

	if from_pos.distance_squared_to(blast_pos) > 0.25:
		spawn_temp_vfx_beam(from_pos + Vector3(0.0, 0.9, 0.0), blast_pos + Vector3(0.0, 0.9, 0.0), 0.16, Color(1.0, 0.72, 0.22, 0.85), 0.18)

	if not is_aoe:
		# 1～2 層：單體黑火藥爆破（不擴散、不連鎖；若為單體集中爆破套用 +50% 增傷）
		spawn_temp_vfx_disc(blast_pos, 1.35 if focused_single else 1.15, Color(1.0, 0.68, 0.22, 0.86) if focused_single else Color(1.0, 0.56, 0.18, 0.80), 0.26)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.GROUND_AOE, dmg, data.get_stun_mult("snap_single", 0.8), false, 0.0)
		pkt.set_source_position(blast_pos)
		pkt.hit_style = "crit" if (stacks == 2 or focused_single) else "normal"
		if target.has_method("receive_damage"):
			target.call("receive_damage", pkt)
			if target.has_method("set_last_hit_note"):
				var note_prefix: String = "集中爆破" if focused_single else "單體爆破"
				target.call("set_last_hit_note", "%s(%d層) %.2fx" % [note_prefix, stacks, mult])
	else:
		# 3～6 層：2.2m AOE 黑火藥連鎖爆破（單體集中爆破套用 +50% 增傷），並以 0.08s 延遲連鎖引爆附近帶穿刺敵人
		var aoe_r: float = data.get_param("e_aoe_radius", 2.2)
		var chain_delay: float = data.get_param("e_chain_delay", 0.08)
		var kb: float = 1.5 if stacks >= 5 else 0.0
		spawn_temp_vfx_disc(blast_pos, aoe_r, Color(1.0, 0.42, 0.16, 0.82), 0.30)
		spawn_temp_vfx_disc(blast_pos, aoe_r * (0.70 if focused_single else 0.55), Color(1.0, 0.94, 0.48, 0.95), 0.24)
		if focused_single:
			_spawn_waltz_ring(blast_pos, aoe_r * 0.85, Color(1.0, 0.84, 0.24, 0.95), 0.32)

		for enemy in get_enemy_targets():
			var d: float = Vector2(enemy.global_position.x - blast_pos.x, enemy.global_position.z - blast_pos.z).length()
			if d > aoe_r + get_target_radius(enemy):
				continue
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.GROUND_AOE, dmg, data.get_stun_mult("snap_aoe", 1.4), false, kb)
			pkt.set_source_position(blast_pos)
			pkt.allow_stun_accumulation = true
			pkt.hit_style = "crit"
			if enemy.has_method("receive_damage"):
				enemy.call("receive_damage", pkt)
				if enemy.has_method("set_last_hit_note"):
					var note_prefix: String = "集中爆破" if focused_single else "連鎖爆破"
					enemy.call("set_last_hit_note", "%s(%d層) %.2fx" % [note_prefix, stacks, mult])

			# 排入 0.08s 連鎖引爆隊列（若該鄰近敵人仍存活、帶穿刺且尚未在本鏈爆過）
			var eid: int = enemy.get_instance_id()
			if enemy != target and not detonated_map.has(eid) and _get_enemy_pierce_stacks(enemy) > 0:
				_enqueue_chain_detonation(enemy, chain_delay, chain_id, blast_pos)

	return stacks


func _is_queued_in_chain(chain_id: int, tid: int) -> bool:
	for entry in _pending_chain_detonations:
		if int(entry["chain_id"]) == chain_id and int(entry["tid"]) == tid:
			return true
	return false


func _enqueue_chain_detonation(target: Node3D, delay: float, chain_id: int, from_pos: Vector3) -> void:
	var tid: int = target.get_instance_id()
	if _is_queued_in_chain(chain_id, tid):
		return
	_pending_chain_detonations.append({
		"target": target,
		"tid": tid,
		"delay": delay,
		"chain_id": chain_id,
		"from_pos": from_pos,
	})


func _tick_chain_detonations(delta: float) -> void:
	if _pending_chain_detonations.is_empty():
		return
	var ready_list: Array[Dictionary] = []
	var keep: Array[Dictionary] = []
	for entry in _pending_chain_detonations:
		entry["delay"] = float(entry["delay"]) - delta
		if float(entry["delay"]) <= 0.0:
			ready_list.append(entry)
		else:
			keep.append(entry)
	_pending_chain_detonations = keep

	for item in ready_list:
		var t: Variant = item["target"]
		if t != null and is_instance_valid(t) and t is Node3D:
			_detonate_enemy_pierce(t as Node3D, int(item["chain_id"]), item["from_pos"] as Vector3)

	if _pending_chain_detonations.is_empty() and _chain_detonated_sets.size() > 8:
		_chain_detonated_sets.clear()


## === R 暗影圓舞曲：0.12s 起手預告 → 0.06s 間隔全員瞬移背刺（含 0.4s 軌跡與殘影）→ 滑回原地收刀並同步閃爍穿刺印記 ===
func _tick_r_shadow_waltz(delta: float) -> void:
	is_invincible_action = true
	ignore_unit_bodies_during_action = true

	# 階段 1：0.12s 起手蓄力停頓預告（乘算 Engine.time_scale）
	if _waltz_phase == "windup":
		action_velocity = Vector3.ZERO
		_waltz_windup_timer -= delta
		if _waltz_windup_timer <= 0.0:
			_waltz_phase = "hopping"
			_waltz_hop_timer = 0.0
			_spawn_waltz_afterimage(hero.global_position, waltz_trail_lifetime)
		return

	# 階段 3：全員刺完後滑回原地並收刀
	if _waltz_phase == "returning":
		_waltz_return_elapsed += delta
		action_velocity = _compute_slide_velocity(_waltz_return_dir, _waltz_return_dist, _waltz_return_elapsed, _waltz_return_dur)
		if _waltz_return_elapsed >= _waltz_return_dur:
			action_velocity = Vector3.ZERO
			is_invincible_action = false
			hero.call("grant_realtime_invincibility", 0.22)
			_finish_waltz_sheathe_and_flash()
		return

	# 階段 2：依 0.06s 間隔逐一瞬移背刺每位敵人（絕不同幀一次結算）
	action_velocity = Vector3.ZERO
	_waltz_hop_timer -= delta
	if _waltz_hop_timer > 0.0:
		return

	while _waltz_index < _waltz_targets.size():
		var cand: Variant = _waltz_targets[_waltz_index]
		_waltz_index += 1
		if cand == null or not is_instance_valid(cand) or not (cand is Node3D):
			continue
		var tgt: Node3D = cand as Node3D
		if tgt.is_queued_for_deletion() or (tgt.has_method("is_alive") and not bool(tgt.call("is_alive"))):
			continue

		var prev_pos: Vector3 = hero.global_position
		var hop_idx_zero: int = _waltz_index - 1
		var back_pos: Vector3
		if _waltz_is_single_target:
			# 單體 3 連背刺：在敵人背後左／右／正後三點交錯穿梭，拉出清晰折線刀光與殘影並直疊 +6 層
			var angle_offsets: Array[float] = [-52.0, 52.0, 0.0]
			var ang_deg: float = angle_offsets[hop_idx_zero % angle_offsets.size()]
			back_pos = _compute_behind_position_angled(tgt, 1.25, ang_deg)
		else:
			back_pos = _compute_behind_position(tgt, tgt.global_position, 1.05)

		# 留下上一個位置的半透明角色殘影 ＋ 兩點之間持續 0.4s 的高速折線刀光軌跡
		_spawn_waltz_afterimage(prev_pos, waltz_trail_lifetime)
		_spawn_waltz_blade_trail(prev_pos, back_pos, waltz_trail_lifetime)

		hero.global_position = back_pos
		hero.call("play_weapon_animation", &"rapier_feint_step")
		spawn_temp_vfx_disc(tgt.global_position, 1.50, Color(0.92, 0.45, 1.0, 0.72), 0.26)
		_spawn_waltz_blade_trail(back_pos, tgt.global_position, waltz_trail_lifetime * 0.85)

		var dmg: float = get_hero_base_attack() * data.get_move_mult("r_waltz_backstab", 0.85)
		var mark_res: Dictionary = _apply_pierce_mark(tgt, back_pos, true)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("r_waltz", 1.0), true, 0.0)
		pkt.set_source_position(back_pos)
		pkt.hit_style = "crit"
		if tgt.has_method("receive_damage"):
			tgt.call("receive_damage", pkt)
			if tgt.has_method("set_last_hit_note"):
				tgt.call("set_last_hit_note", "圓舞背刺 穿刺%d/6 (+2)" % int(mark_res.get("stacks", 0)))

		if not _waltz_hit_enemies.has(tgt):
			_waltz_hit_enemies.append(tgt)
		_waltz_hop_timer = _waltz_effective_hop
		return

	# 所有目標皆已背刺完成 → 留下最終殘影與折線刀光，滑回原地收刀
	hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))
	var final_pos: Vector3 = hero.global_position
	_spawn_waltz_afterimage(final_pos, waltz_trail_lifetime)
	_spawn_waltz_blade_trail(final_pos, _waltz_origin_pos, waltz_trail_lifetime)

	var to_orig := Vector3(_waltz_origin_pos.x - final_pos.x, 0.0, _waltz_origin_pos.z - final_pos.z)
	_waltz_phase = "returning"
	_waltz_return_elapsed = 0.0
	_waltz_return_dur = data.get_duration("r_waltz_return", 0.16)
	_waltz_return_dist = to_orig.length()
	_waltz_return_dir = to_orig.normalized() if _waltz_return_dist > 0.05 else Vector3.ZERO
	hero.call("play_weapon_animation", &"rapier_combo")


## 結尾收刀：全員身上的穿刺印記同步高亮閃爍，並提示無縫接 E 響指連鎖爆破
func _finish_waltz_sheathe_and_flash() -> void:
	_spawn_waltz_ring(hero.global_position, 2.0, Color(1.0, 0.78, 0.35, 0.92), 0.36)
	spawn_temp_vfx_disc(hero.global_position, 1.65, Color(0.82, 0.58, 1.0, 0.65), 0.28)

	var flashed_cnt: int = 0
	for enemy_v in _waltz_hit_enemies:
		if enemy_v == null or not is_instance_valid(enemy_v) or not (enemy_v is Node3D):
			continue
		var enemy: Node3D = enemy_v as Node3D
		if enemy.is_queued_for_deletion() or (enemy.has_method("is_alive") and not bool(enemy.call("is_alive"))):
			continue
		var stacks: int = _get_enemy_pierce_stacks(enemy)
		if stacks <= 0:
			continue
		flashed_cnt += 1
		# 每個被刺敵人同步爆發金紅閃環並放大閃爍頭頂 ♦×N 標記
		_spawn_waltz_ring(enemy.global_position, 1.35, Color(1.0, 0.52, 0.22, 0.95), 0.38)
		var tid: int = enemy.get_instance_id()
		if _mark_badges.has(tid):
			var l_var: Variant = (_mark_badges[tid] as Dictionary).get("label")
			if l_var != null and is_instance_valid(l_var):
				var lbl: Label3D = l_var as Label3D
				lbl.scale = Vector3(1.55, 1.55, 1.55)
				lbl.modulate = Color(1.0, 0.95, 0.42, 1.0)
				var tw := lbl.create_tween()
				tw.tween_property(lbl, "scale", Vector3.ONE, 0.35)

	if flashed_cnt > 0:
		GameEvents.counter_triggered.emit("收刀! 接 [E] 響指爆破 (%d隻)" % flashed_cnt, hero.global_position + Vector3(0.0, 2.45, 0.0))

	_waltz_phase = ""
	_waltz_hit_enemies.clear()
	finish_action()
	emit_hud_telemetry()


## 高速折線刀光軌跡（雙層核心＋外暈，預設持續 0.40s 後淡出，自動隨 Engine.time_scale 同步）
func _spawn_waltz_blade_trail(p_from: Vector3, p_to: Vector3, lifetime: float) -> void:
	var a := Vector3(p_from.x, 0.90, p_from.z)
	var b := Vector3(p_to.x, 0.90, p_to.z)
	if a.distance_squared_to(b) < 0.04:
		return
	# 外層紫紅刀氣拖影
	spawn_temp_vfx_beam(a, b, 0.36, Color(0.72, 0.38, 1.0, 0.72), lifetime)
	# 內層銳利亮白核心線
	spawn_temp_vfx_beam(a + Vector3(0.0, 0.04, 0.0), b + Vector3(0.0, 0.04, 0.0), 0.11, Color(1.0, 0.92, 1.0, 0.95), lifetime * 0.85)


## 留下主角當下影格之半透明暗影殘影（持續約 0.40s 淡出，自動隨 Engine.time_scale 同步）
func _spawn_waltz_afterimage(world_pos: Vector3, lifetime: float) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var vs: AnimatedSprite3D = hero.get_node_or_null("VisualSprite") as AnimatedSprite3D
	if vs == null or vs.sprite_frames == null:
		return
	var anim: StringName = vs.animation
	if not vs.sprite_frames.has_animation(anim):
		anim = &"rapier_attack" if vs.sprite_frames.has_animation(&"rapier_attack") else &"rapier_feint_step"
	if not vs.sprite_frames.has_animation(anim):
		return
	var frame_idx: int = clampi(vs.frame, 0, maxi(0, vs.sprite_frames.get_frame_count(anim) - 1))
	var tex: Texture2D = vs.sprite_frames.get_frame_texture(anim, frame_idx)
	if tex == null:
		return

	var ghost := Sprite3D.new()
	ghost.texture = tex
	ghost.pixel_size = vs.pixel_size
	ghost.offset = vs.offset
	ghost.flip_h = vs.flip_h
	ghost.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	ghost.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	ghost.modulate = Color(0.68, 0.45, 1.0, 0.72)
	ghost.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(ghost)
	ghost.global_position = Vector3(world_pos.x, vs.position.y, world_pos.z)

	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, lifetime)
	tw.tween_callback(ghost.queue_free)


func _spawn_waltz_ring(pos: Vector3, radius: float, color: Color, lifetime: float) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.15, radius - 0.14)
	torus.outer_radius = radius
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	torus.material = mat
	inst.mesh = torus
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(inst)
	inst.global_position = Vector3(pos.x, 0.09, pos.z)
	var tw := inst.create_tween()
	tw.set_parallel(true)
	tw.tween_property(inst, "scale", Vector3(1.18, 1.0, 1.18), lifetime)
	tw.tween_property(mat, "albedo_color:a", 0.0, lifetime)
	tw.set_parallel(false)
	tw.tween_callback(inst.queue_free)


## === 被動「弱點穿刺」側背角度判定與疊層 ===
func _is_flank_or_back(target: Node3D, attack_origin: Vector3) -> bool:
	var to_attacker := Vector3(attack_origin.x - target.global_position.x, 0.0, attack_origin.z - target.global_position.z)
	if to_attacker.length_squared() < 0.0001:
		return false
	to_attacker = to_attacker.normalized()

	var f_var: Variant = target.get("_facing_dir")
	var enemy_fwd: Vector3 = (f_var as Vector3) if (f_var is Vector3 and (f_var as Vector3).length_squared() > 0.001) else Vector3.LEFT
	enemy_fwd.y = 0.0
	enemy_fwd = enemy_fwd.normalized() if enemy_fwd.length_squared() > 0.001 else Vector3.LEFT

	# 正面扇形為 ±60°（dot > cos(60°) = 0.5）；其餘側面與背面皆判定為陰險背刺 +2 層
	var front_cos: float = cos(deg_to_rad(data.get_param("front_cone_half_deg", 60.0)))
	return enemy_fwd.dot(to_attacker) <= front_cos


func _apply_pierce_mark(target: Node3D, attack_origin: Vector3, force_backstab: bool = false) -> Dictionary:
	if target == null or not is_instance_valid(target):
		return {"stacks": 0, "added": 0, "backstab": false, "overflow_cd_reduce": 0.0}
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null:
		return {"stacks": 0, "added": 0, "backstab": false, "overflow_cd_reduce": 0.0}

	var is_backstab: bool = force_backstab or is_hero_in_smoke() or _is_flank_or_back(target, attack_origin)
	var add_stacks: int = 2 if is_backstab else 1
	var max_s: int = int(data.get_param("pierce_max_stacks", 6.0))
	var dur: float = data.get_param("pierce_duration", 8.0)
	var prev_stacks: int = sm.get_status_stacks("pierce_mark")
	var new_stacks: int = sm.add_stacking_status("pierce_mark", add_stacks, max_s, dur, false)
	_ensure_or_update_mark_badge(target, new_stacks)

	# 滿層溢出補償：命中已達 6 層上限的敵人時，不浪費層數，直接縮短 E 剩餘 CD（正面 -0.5s / 側背或煙霧 -1.0s）
	var cd_reduce: float = 0.0
	if prev_stacks >= max_s:
		cd_reduce = data.get_param("overflow_e_cd_backstab", 1.0) if is_backstab else data.get_param("overflow_e_cd_front", 0.5)
		if is_skill_on_cooldown("e"):
			reduce_cooldown("e", cd_reduce)
			emit_hud_telemetry()
			GameEvents.counter_triggered.emit("滿層溢出 E -%.1fs" % cd_reduce, target.global_position + Vector3(0.0, 2.25, 0.0))

	return {"stacks": new_stacks, "added": add_stacks, "backstab": is_backstab, "overflow_cd_reduce": cd_reduce}


func _get_enemy_pierce_stacks(target: Node3D) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	return sm.get_status_stacks("pierce_mark") if sm != null else 0


## === 3D 煙霧圈管理（Q 4.0s / 招架 2.0s 迷你煙）===
func _spawn_smoke_zone(pos: Vector3, radius: float, duration: float, is_mini: bool) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var root := Node3D.new()
	root.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(root)
	root.global_position = Vector3(pos.x, 0.0, pos.z)

	# 地面深炭黑煙霧底盤
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.06
	var disc_mat := StandardMaterial3D.new()
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.albedo_color = Color(0.11, 0.11, 0.16, 0.62 if is_mini else 0.72)
	cyl.material = disc_mat
	disc.mesh = cyl
	disc.position = Vector3(0.0, 0.05, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)

	# 邊界光環（清楚標示隱匿有效半徑）
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, radius - 0.12)
	torus.outer_radius = radius
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.58, 0.52, 0.88, 0.68)
	torus.material = ring_mat
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.07, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)

	# 立體翻滾黑煙雲球（多團半透明球體營造 2.5D 煙霧厚度）
	var puff_mats: Array[StandardMaterial3D] = []
	var puff_count: int = 4 if is_mini else 6
	for i in range(puff_count):
		var puff := MeshInstance3D.new()
		var sph := SphereMesh.new()
		var pr: float = radius * (0.36 if i == 0 else 0.28)
		sph.radius = pr
		sph.height = pr * 1.45
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.albedo_color = Color(0.16, 0.16, 0.22, 0.52)
		sph.material = pmat
		puff.mesh = sph
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == 0:
			puff.position = Vector3(0.0, pr * 0.55, 0.0)
		else:
			var ang: float = TAU * float(i - 1) / float(maxi(1, puff_count - 1))
			puff.position = Vector3(cos(ang) * radius * 0.48, pr * 0.48, sin(ang) * radius * 0.48)
		root.add_child(puff)
		puff_mats.append(pmat)

	_smoke_zones.append({
		"pos": Vector3(pos.x, 0.0, pos.z),
		"radius": radius,
		"remaining": duration,
		"duration": duration,
		"is_mini": is_mini,
		"root": root,
		"disc_mat": disc_mat,
		"ring_mat": ring_mat,
		"puff_mats": puff_mats,
	})


func _tick_smoke_zones(delta: float) -> void:
	if _smoke_zones.is_empty():
		return
	var keep: Array[Dictionary] = []
	var hp := Vector2(hero.global_position.x, hero.global_position.z) if is_instance_valid(hero) else Vector2.ZERO
	for z in _smoke_zones:
		var root_node: Variant = z["root"]
		if root_node == null or not is_instance_valid(root_node):
			continue
		z["remaining"] = float(z["remaining"]) - delta
		var rem: float = float(z["remaining"])
		if rem <= 0.0:
			(root_node as Node).queue_free()
			continue
		# 最後 0.6s 平滑淡出；英雄身在圈內時邊框亮青紫色提示隱匿生效
		var fade: float = clampf(rem / 0.6, 0.0, 1.0)
		var zp: Vector3 = z["pos"] as Vector3
		var r: float = float(z["radius"])
		var inside: bool = is_instance_valid(hero) and hp.distance_squared_to(Vector2(zp.x, zp.z)) <= r * r
		(z["disc_mat"] as StandardMaterial3D).albedo_color.a = (0.62 if bool(z["is_mini"]) else 0.72) * fade
		var rmat: StandardMaterial3D = z["ring_mat"] as StandardMaterial3D
		rmat.albedo_color = (Color(0.45, 0.96, 0.88, 0.85) if inside else Color(0.58, 0.52, 0.88, 0.58))
		rmat.albedo_color.a *= fade
		for pm in (z["puff_mats"] as Array):
			(pm as StandardMaterial3D).albedo_color.a = 0.52 * fade
		keep.append(z)
	_smoke_zones = keep


func _clear_all_smoke_zones() -> void:
	for z in _smoke_zones:
		var rn: Variant = z.get("root")
		if rn != null and is_instance_valid(rn):
			(rn as Node).queue_free()
	_smoke_zones.clear()


func _tick_q_charges(delta: float) -> void:
	if is_instance_valid(hero) and bool(hero.get("debug_no_cooldown")):
		q_charges = q_max_charges
		q_recharge_timer = 0.0
		return
	if q_charges >= q_max_charges:
		q_recharge_timer = 0.0
		return
	var cd_per_charge: float = maxf(0.1, data.get_skill_cd("q", 7.0) if data != null else 7.0)
	if q_recharge_timer <= 0.0:
		q_recharge_timer = cd_per_charge
	q_recharge_timer -= delta
	while q_recharge_timer <= 0.0 and q_charges < q_max_charges:
		q_charges += 1
		if q_charges < q_max_charges:
			q_recharge_timer += cd_per_charge
		else:
			q_recharge_timer = 0.0
		smoke_charges_changed.emit(q_charges, q_max_charges, q_recharge_timer)


## === 頭頂穿刺層數 3D 標記（♦×1..♦×6，3 層以上橘紅高亮提示可連鎖）===
func _ensure_or_update_mark_badge(target: Node3D, stacks: int) -> void:
	var tid: int = target.get_instance_id()
	if stacks <= 0:
		_remove_mark_badge(tid)
		return
	var lbl: Label3D = null
	if _mark_badges.has(tid):
		var existing: Dictionary = _mark_badges[tid]
		var l_var: Variant = existing.get("label")
		if l_var != null and is_instance_valid(l_var):
			lbl = l_var as Label3D
	if lbl == null:
		lbl = Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 34
		lbl.pixel_size = 0.009
		lbl.outline_size = 8
		lbl.no_depth_test = true
		lbl.render_priority = 30
		target.add_child(lbl)
		lbl.position = Vector3(0.0, 2.35, 0.0)
		_mark_badges[tid] = {"target": target, "label": lbl}
	lbl.text = "♦×%d%s" % [stacks, " [連鎖]" if stacks >= 3 else ""]
	lbl.modulate = Color(1.0, 0.45, 0.20, 1.0) if stacks >= 3 else Color(0.95, 0.72, 1.0, 0.96)


func _remove_mark_badge(tid: int) -> void:
	if not _mark_badges.has(tid):
		return
	var entry: Dictionary = _mark_badges[tid]
	var l_var: Variant = entry.get("label")
	if l_var != null and is_instance_valid(l_var):
		(l_var as Node).queue_free()
	_mark_badges.erase(tid)


func _tick_mark_badges() -> void:
	if _mark_badges.is_empty():
		return
	var to_remove: Array[int] = []
	for tid_v in _mark_badges.keys():
		var tid: int = int(tid_v)
		var entry: Dictionary = _mark_badges[tid]
		var t_var: Variant = entry.get("target")
		var l_var: Variant = entry.get("label")
		if t_var == null or not is_instance_valid(t_var) or not (t_var is Node3D):
			to_remove.append(tid)
			continue
		var t3: Node3D = t_var as Node3D
		if t3.is_queued_for_deletion() or (t3.has_method("is_alive") and not bool(t3.call("is_alive"))):
			to_remove.append(tid)
			continue
		var stacks: int = _get_enemy_pierce_stacks(t3)
		if stacks <= 0:
			to_remove.append(tid)
		elif l_var != null and is_instance_valid(l_var):
			var lbl: Label3D = l_var as Label3D
			lbl.text = "♦×%d%s" % [stacks, " [連鎖]" if stacks >= 3 else ""]
			lbl.modulate = Color(1.0, 0.45, 0.20, 1.0) if stacks >= 3 else Color(0.95, 0.72, 1.0, 0.96)
	for tid in to_remove:
		_remove_mark_badge(tid)


func _clear_all_mark_badges() -> void:
	for tid_v in _mark_badges.keys():
		var entry: Dictionary = _mark_badges[tid_v]
		var l_var: Variant = entry.get("label")
		if l_var != null and is_instance_valid(l_var):
			(l_var as Node).queue_free()
	_mark_badges.clear()


## === 通用空間輔助 ===
func _compute_slide_velocity(dir: Vector3, dist: float, elapsed: float, duration: float) -> Vector3:
	if duration <= 0.001 or elapsed >= duration or dir.length_squared() <= 0.0001 or dist <= 0.001:
		return Vector3.ZERO
	var remain_ratio: float = clampf(1.0 - (elapsed / duration), 0.0, 1.0)
	return dir.normalized() * (((2.0 * dist) / duration) * remain_ratio)


func _compute_behind_position(target: Variant, fallback_pos: Vector3, clearance: float = 0.95) -> Vector3:
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return _clamp_safe_pos(fallback_pos)
	var t3: Node3D = target as Node3D
	var f_var: Variant = t3.get("_facing_dir")
	var enemy_fwd: Vector3 = (f_var as Vector3) if (f_var is Vector3 and (f_var as Vector3).length_squared() > 0.001) else Vector3.LEFT
	enemy_fwd.y = 0.0
	enemy_fwd = enemy_fwd.normalized() if enemy_fwd.length_squared() > 0.001 else Vector3.LEFT

	# 優先使用敵人正後方（-enemy_fwd）；若恰好指向主角身後則改採穿過敵身之方向確保確實繞背
	var behind_dir: Vector3 = -enemy_fwd
	if is_instance_valid(hero):
		var hero_to_enemy := Vector3(t3.global_position.x - hero.global_position.x, 0.0, t3.global_position.z - hero.global_position.z)
		if hero_to_enemy.length_squared() > 0.01 and behind_dir.dot(hero_to_enemy.normalized()) < -0.25:
			behind_dir = hero_to_enemy.normalized()

	var stand_dist: float = HERO_COLLISION_RADIUS + get_target_radius(t3) + clearance
	return _clamp_safe_pos(Vector3(t3.global_position.x, 0.0, t3.global_position.z) + behind_dir * stand_dist)


## 單體 R 圓舞曲專用來回交錯背刺站位（依敵人正後方旋轉 angle_deg）
func _compute_behind_position_angled(t3: Node3D, clearance: float, angle_deg: float) -> Vector3:
	var f_var: Variant = t3.get("_facing_dir")
	var enemy_fwd: Vector3 = (f_var as Vector3) if (f_var is Vector3 and (f_var as Vector3).length_squared() > 0.001) else Vector3.LEFT
	enemy_fwd.y = 0.0
	enemy_fwd = enemy_fwd.normalized() if enemy_fwd.length_squared() > 0.001 else Vector3.LEFT
	var behind_dir: Vector3 = (-enemy_fwd).rotated(Vector3.UP, deg_to_rad(angle_deg)).normalized()
	var stand_dist: float = HERO_COLLISION_RADIUS + get_target_radius(t3) + clearance
	return _clamp_safe_pos(Vector3(t3.global_position.x, 0.0, t3.global_position.z) + behind_dir * stand_dist)


func _collect_enemies_within_radius(center: Vector3, radius: float) -> Array:
	var list: Array = []
	var c2 := Vector2(center.x, center.z)
	for e in get_enemy_targets():
		var d: float = c2.distance_to(Vector2(e.global_position.x, e.global_position.z))
		if d <= radius + get_target_radius(e):
			list.append(e)
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return center.distance_squared_to(a.global_position) < center.distance_squared_to(b.global_position)
	)
	return list


func _count_marked_enemies_in_snap_range() -> int:
	if not is_instance_valid(hero) or data == null:
		return 0
	var r: float = data.get_param("e_snap_radius", 9.0)
	var cnt: int = 0
	for e in _collect_enemies_within_radius(hero.global_position, r):
		if _get_enemy_pierce_stacks(e as Node3D) > 0:
			cnt += 1
	return cnt


func _clamp_safe_pos(pos: Vector3) -> Vector3:
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	return Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))


## === HUD 與狀態顯示 ===
func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	var marked_cnt: int = _count_marked_enemies_in_snap_range()
	for i in range(slots.size()):
		var sk: String = str(slots[i].get("slot", ""))
		if sk == "q":
			slots[i]["remaining"] = q_recharge_timer if q_charges < q_max_charges else 0.0
			slots[i]["ready"] = q_charges >= 1
			slots[i]["highlighted"] = is_hero_in_smoke()
			slots[i]["charges_text"] = "%d/%d" % [q_charges, q_max_charges] if q_charges >= q_max_charges else ("%d/%d(%.1f)" % [q_charges, q_max_charges, q_recharge_timer])
		elif sk == "e":
			slots[i]["highlighted"] = marked_cnt > 0 and not is_skill_on_cooldown("e")
			if marked_cnt > 0 and not is_skill_on_cooldown("e"):
				slots[i]["charges_text"] = "爆%d隻" % marked_cnt
		elif sk == "r":
			var waltz_cnt: int = _collect_enemies_within_radius(hero.global_position, data.get_param("r_waltz_radius", 8.5)).size() if is_instance_valid(hero) else 0
			slots[i]["highlighted"] = waltz_cnt > 0 and not is_skill_on_cooldown("r")
		elif sk == "rmb":
			slots[i]["highlighted"] = _parry_active
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"resource_id": "rapier_smoke_pierce",
		"current": float(q_charges),
		"max": float(q_max_charges),
		"extra": {
			"q_charges": q_charges,
			"q_max_charges": q_max_charges,
			"q_recharge": q_recharge_timer,
			"in_smoke": is_hero_in_smoke(),
			"smoke_hidden": is_hero_smoke_hidden(),
			"reveal_timer": smoke_reveal_timer,
			"marked_in_range": _count_marked_enemies_in_snap_range(),
		},
	}


func get_weapon_status_text() -> String:
	var q_txt: String = "煙霧 %d/%d" % [q_charges, q_max_charges] if q_charges >= q_max_charges else ("煙霧 %d/%d (%.1fs)" % [q_charges, q_max_charges, q_recharge_timer])
	var smoke_txt: String = ""
	if is_hero_smoke_hidden():
		smoke_txt = " | 【煙霧隱匿・全攻背刺+2】"
	elif is_hero_in_smoke():
		smoke_txt = " | 【煙霧現形 %.1fs・背刺+2】" % smoke_reveal_timer
	var marked_cnt: int = _count_marked_enemies_in_snap_range()
	var snap_txt: String = " | 可爆 %d 隻" % marked_cnt if marked_cnt > 0 else ""

	if _parry_active:
		return "細劍+盾槍 | %s | 精準招架判定中!%s" % [q_txt, smoke_txt]
	if current_move_id == "r_shadow_waltz":
		if _waltz_phase == "windup":
			return "細劍+盾槍 | 暗影圓舞曲蓄勢中...（無敵）"
		if _waltz_phase == "returning":
			return "細劍+盾槍 | 暗影圓舞曲收刀歸位!（可接 E 響指爆破）"
		return "細劍+盾槍 | 暗影圓舞曲背刺中 %d/%d（無敵）" % [_waltz_index, maxi(1, _waltz_targets.size())]
	if current_move_id == "light_windup":
		return "細劍+盾槍 | %s | 蓄勢中 (放開前刺 / 按住穿身)%s" % [q_txt, smoke_txt]
	if current_move_id == "light_pierce_dash":
		return "細劍+盾槍 | 穿身繞背 (+2穿刺)%s" % smoke_txt
	return "細劍+盾槍 | %s%s%s（左鍵點前刺／按住%.2fs穿身）" % [q_txt, snap_txt, smoke_txt, lmb_hold_threshold]
