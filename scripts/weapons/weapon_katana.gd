class_name WeaponKatana
extends WeaponBase
## #0 武士刀（雙手）— v4 技能化連段、劍切看破與氣刃系統（對齊企劃書 5.1 / 9.2 節）
## - 左鍵：4 段普攻連斬（1.0x→1.1x→1.3x→1.4x，0ms 出刀，任意時刻可被右鍵 / Q / E / R / Space 取消後搖）
## - 右鍵：劍切（CD 4.0s / 耐力 15.0，3.0m 突進看破 → 1.0s 真實時間無敵霸體、自動三段斬、+9 共鳴、+1 氣刃）
## - Q：飛燕斬（CD 4.0s / 耐力 15.0，2.5m 內有敵才後跳，每層氣刃 +1 道獨立 hit_targets 飛行斬擊）
## - E：飛梭斬（CD 8.0s / 耐力 15.0，0～2.0s 蓄力；3 層氣刃 0s 滿蓄瞬發；hit_counts 單目標上限 3 刀、第 2/3 刀 0.5x）
## - R：居合單體斬（CD 10.0s / 耐力 20.0，5.0m×1.8m 窄線最近單體；0.35s 看破返還 +1 氣刃並免費追加 1.4x 歸鞘斬）
## - 氣刃（上限 3 層 / 15.0s / 切離清空）：Q/E/R 消耗全部氣刃，無視且不重設原 CD、固定 0 耐力且無視 stamina<=0。

## 氣刃系統（乘算 Engine.time_scale；切離武士刀強制清空）
var qi_blade_stacks: int = 0
var qi_blade_timer: float = 0.0

## 右鍵「劍切」3 次充能制（上限 3/3，單次充能 4.0s 乘算 Engine.time_scale）
var rmb_max_charges: int = 3
var rmb_charges: int = 3
var rmb_recharge_timer: float = 0.0

## 動作內部狀態
var _move_hit_fired: bool = false
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _light_step_active: int = 1

## 看破判定窗（真實時間）與劍切自動三段斬
var _foresight_window_timer: float = 0.0
var _foresight_consumed: bool = false
var _foresight_source_move: String = ""        # "foresight_cut" / "iai_slash"
var _counter_chain_step: int = 0               # 0..2 自動三段斬進度

## Q 飛燕斬多道飛行斬擊（每道各自獨立 hit_targets）
var _swallow_waves_remaining: int = 0
var _swallow_emit_timer: float = 0.0
var _swallow_should_backhop: bool = false
var _swallow_resonance_awarded: bool = false
var _active_waves: Array[Dictionary] = []

## E 飛梭斬三階段（charge / dash / chain）
var _shuttle_phase: String = ""
var _shuttle_charge_time: float = 0.0
var _shuttle_max_charge: float = 2.0
var _shuttle_target_dist: float = 3.0
var _shuttle_charge_mult: float = 1.0
var _shuttle_dist_remaining: float = 0.0
var _shuttle_dash_speed: float = 26.0
var _shuttle_prev_pos: Vector3 = Vector3.ZERO
var _shuttle_consumed_qi: int = 0
var _shuttle_max_slashes: int = 5
var _shuttle_chain_radius: float = 6.5
var _shuttle_slash_index: int = 0
var _shuttle_slash_timer: float = 0.0
var _shuttle_hit_counts: Dictionary = {}       # key: int instance_id -> int count (硬性上限 3 刀)
var _shuttle_last_target_pos: Vector3 = Vector3.ZERO
var _shuttle_last_target_radius: float = 0.35
var _shuttle_resonance_awarded: bool = false
var _shuttle_arrow_root: Node3D = null
var _shuttle_shaft_mesh: MeshInstance3D = null
var _shuttle_head_mesh: MeshInstance3D = null
var _qi_orbit_sprite: Sprite3D = null
var _qi_orbit_elapsed: float = 0.0
var _shuttle_arrow_mat: StandardMaterial3D = null

## R 居合單體斬與看破歸鞘斬
var _iai_locked_target: Variant = null
var _iai_qi_scale: float = 1.0
var _iai_pending_return: bool = false
var _iai_return_target: Variant = null


func setup(p_hero: CharacterBody3D, p_data: WeaponData) -> void:
	super.setup(p_hero, p_data)
	rmb_max_charges = maxi(1, int(data.get_param("foresight_max_charges", 3.0))) if data != null else 3
	rmb_charges = rmb_max_charges
	rmb_recharge_timer = 0.0


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	rmb_charges = rmb_max_charges
	rmb_recharge_timer = 0.0


func tick_background(delta: float) -> void:
	super.tick_background(delta)
	_tick_rmb_charges(delta)


func _tick_rmb_charges(delta: float) -> void:
	if is_instance_valid(hero) and hero.get("debug_no_cooldown") == true:
		rmb_charges = rmb_max_charges
		rmb_recharge_timer = 0.0
		return
	if rmb_charges >= rmb_max_charges:
		rmb_recharge_timer = 0.0
		return
	var cd_per_charge: float = maxf(0.1, data.get_skill_cd("rmb", 4.0) if data != null else 4.0)
	if rmb_recharge_timer <= 0.0:
		rmb_recharge_timer = cd_per_charge
	rmb_recharge_timer -= delta
	while rmb_recharge_timer <= 0.0 and rmb_charges < rmb_max_charges:
		rmb_charges += 1
		if rmb_charges < rmb_max_charges:
			rmb_recharge_timer += cd_per_charge
		else:
			rmb_recharge_timer = 0.0


func on_unequip() -> void:
	# 透過 F 切離武士刀強制清空氣刃（企劃書 5.1 節）
	qi_blade_stacks = 0
	qi_blade_timer = 0.0
	if is_instance_valid(_qi_orbit_sprite):
		_qi_orbit_sprite.queue_free()
		_qi_orbit_sprite = null
	_clear_all_flying_waves()
	super.on_unequip()


func on_rts_mode_entered() -> void:
	# H3 防呆：E 飛梭斬蓄力中切入 RTS 安全取消且不扣 CD／耐力／氣刃
	if _shuttle_phase == "charge":
		_cancel_shuttle_charge()


func on_dodge_started() -> void:
	if _shuttle_phase == "charge":
		_clear_shuttle_arrow()
	super.on_dodge_started()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_foresight_window_timer = 0.0
	_foresight_consumed = false
	_foresight_source_move = ""
	_counter_chain_step = 0
	_swallow_waves_remaining = 0
	_swallow_emit_timer = 0.0
	_swallow_should_backhop = false
	_swallow_resonance_awarded = false
	_shuttle_phase = ""
	_shuttle_charge_time = 0.0
	_shuttle_target_dist = 3.0
	_shuttle_charge_mult = 1.0
	_shuttle_dist_remaining = 0.0
	_shuttle_consumed_qi = 0
	_shuttle_slash_index = 0
	_shuttle_slash_timer = 0.0
	_shuttle_hit_counts.clear()
	_shuttle_resonance_awarded = false
	_clear_shuttle_arrow()
	_iai_locked_target = null
	_iai_qi_scale = 1.0
	_iai_pending_return = false
	_iai_return_target = null


func can_cancel_for_dodge() -> bool:
	if super.can_cancel_for_dodge():
		return true
	# 看破自動三段斬與 E 飛梭斬蓄力皆可按 Space 閃避取消（蓄力取消不扣資源與 CD）
	return current_move_id == "foresight_counter_chain" or _shuttle_phase == "charge"


func fill_weapon_resource() -> void:
	var max_s: int = int(data.get_param("qi_blade_max_stacks", 3.0))
	qi_blade_stacks = max_s
	qi_blade_timer = data.get_param("qi_blade_duration", 15.0)
	emit_hud_telemetry()


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. E 飛梭斬蓄力期間：放開 E 即正式扣資源並高速突進
	if _shuttle_phase == "charge":
		if not bool(inp["e_held"]):
			_launch_shuttle_dash()
		return

	# 2. E 飛梭斬突進或連斬期間鎖定動作
	if _shuttle_phase == "dash" or _shuttle_phase == "chain":
		return

	# 3. 技能／右鍵隨時可取消左鍵普攻後搖（企劃書 3.2 / 5.1 節）
	if bool(inp["rmb_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_foresight_cut()
		elif is_buffer_window_open():
			buffered_input = "rmb"
		return

	if bool(inp["q_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_swallow_slash()
		elif is_buffer_window_open():
			buffered_input = "q"
		return

	if bool(inp["e_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_shuttle_e()
		elif is_buffer_window_open():
			buffered_input = "e"
		return

	if bool(inp["r_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_iai_single_slash()
		elif is_buffer_window_open():
			buffered_input = "r"
		return

	# 4. 左鍵 4 段普攻連斬（60% 連段預輸入緩衝）
	if bool(inp["light_just"]):
		if not is_busy:
			_try_start_light_attack()
		elif is_buffer_window_open():
			buffered_input = "light"


func _consume_buffered_input(input_type: String) -> void:
	match input_type:
		"light":
			_try_start_light_attack()
		"rmb":
			_try_start_foresight_cut()
		"q":
			_try_start_swallow_slash()
		"e":
			_try_start_shuttle_e()
		"r":
			_try_start_iai_single_slash()


## 左鍵：4 段普攻連斬（1.0x → 1.1x → 1.3x → 1.4x，0ms 出刀）
func _try_start_light_attack() -> void:
	var cost: float = data.get_skill_stamina("light", 7.5)
	if not bool(hero.call("spend_stamina", cost)):
		return
	combo_step = (combo_step % 4) + 1
	_light_step_active = combo_step
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	var dur: float = data.get_duration("light_%d" % _light_step_active, 0.45)
	var light_anim: StringName = &"katana_attack" if _light_step_active == 1 else (&"katana_attack2" if _light_step_active == 2 else &"katana_attack3")
	start_action("light_%d" % _light_step_active, light_anim, dur, false, true)


## 右鍵：劍切（3 次充能制，單次充能 4.0s / 耐力 15.0 / 3.0m 突進全程看破）
func _try_start_foresight_cut() -> void:
	var no_cd: bool = is_instance_valid(hero) and hero.get("debug_no_cooldown") == true
	if not no_cd and rmb_charges <= 0:
		return
	var cost: float = data.get_skill_stamina("rmb", 15.0)
	if not bool(hero.call("spend_stamina", cost)):
		return
	if is_busy:
		cancel_current_action_for_override()
	if not no_cd:
		var was_full: bool = (rmb_charges >= rmb_max_charges)
		rmb_charges = maxi(0, rmb_charges - 1)
		if was_full or rmb_recharge_timer <= 0.0:
			rmb_recharge_timer = data.get_skill_cd("rmb", 4.0)
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	var dur: float = data.get_duration("rmb_dash", 0.42)
	var min_win: float = data.get_param("iai_foresight_window", 0.35)
	_foresight_window_timer = maxf(dur, min_win)
	_foresight_consumed = false
	_foresight_source_move = "foresight_cut"
	start_action("foresight_cut", &"katana_foresight_cut", dur, true, false)
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_dust_dash_1x6.png", hero.global_position - _move_dir_locked * 0.35 + Vector3(0.0, 0.35, 0.0), 6, 18.0, 0.0085, _move_dir_locked, hero.get_parent())


## Q：飛燕斬（CD 4.0s / 耐力 15.0；氣刃 >= 1 免 CD 免耐並每層 +1 道飛行斬擊）
func _try_start_swallow_slash() -> void:
	var use_qi: bool = qi_blade_stacks >= 1
	if not use_qi:
		if is_skill_on_cooldown("q"):
			return
		var cost: float = data.get_skill_stamina("q", 15.0)
		if not bool(hero.call("spend_stamina", cost)):
			return
		start_cooldown("q")

	if is_busy:
		cancel_current_action_for_override()

	var consumed_qi: int = _consume_all_qi_blade() if use_qi else 0
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_swallow_waves_remaining = 1 + consumed_qi
	_swallow_emit_timer = 0.08
	_swallow_resonance_awarded = false

	# 僅當英雄前方或周圍 2.5m 淨距內有敵人時才向後跳開（企劃書 5.1 節）
	var hop_range: float = data.get_param("swallow_backhop_enemy_range", 2.5)
	_swallow_should_backhop = false
	for e in get_enemy_targets():
		if compute_net_distance(e) <= hop_range:
			_swallow_should_backhop = true
			break

	var base_dur: float = data.get_duration("q_swallow", 0.46)
	var extra_dur: float = float(consumed_qi) * 0.08
	start_action("swallow_slash", &"katana_swallow_slash", base_dur + extra_dur, false, false)


## E：飛梭斬（CD 8.0s / 耐力 15.0；蓄力 0～2.0s，放開才扣資源與 CD；3 層氣刃 0s 滿蓄力瞬發）
func _try_start_shuttle_e() -> void:
	var has_qi: bool = qi_blade_stacks >= 1
	if not has_qi:
		if is_skill_on_cooldown("e"):
			return
		var cost: float = data.get_skill_stamina("e", 15.0)
		if not bool(hero.call("can_spend_stamina", cost)):
			return

	if is_busy:
		cancel_current_action_for_override()

	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()

	# H4 定案：3 層氣刃直接 0.0s 滿蓄力瞬發（修正 2.0 - 0.65×3 = 0.05s 誤差）
	if qi_blade_stacks >= 3:
		_shuttle_target_dist = data.get_param("shuttle_max_dist", 10.0)
		_shuttle_charge_mult = data.get_move_mult("shuttle_max", 1.5)
		_launch_shuttle_dash()
		return

	var base_t: float = data.get_param("shuttle_charge_time", 2.0)
	var per_qi: float = data.get_param("shuttle_qi_charge_reduce", 0.65)
	_shuttle_max_charge = maxf(0.1, base_t - per_qi * float(qi_blade_stacks))
	_shuttle_charge_time = 0.0
	_shuttle_target_dist = data.get_param("shuttle_min_dist", 3.0)
	_shuttle_charge_mult = data.get_move_mult("shuttle_min", 1.0)
	_shuttle_phase = "charge"
	start_action("shuttle_charge", &"katana_iai_charge", 99.0, false, false)
	_ensure_shuttle_arrow()
	_update_shuttle_arrow(_move_dir_locked, _shuttle_target_dist, 0.0)


func _cancel_shuttle_charge() -> void:
	_shuttle_phase = ""
	_shuttle_charge_time = 0.0
	_clear_shuttle_arrow()
	cancel_current_action_for_override()


func _launch_shuttle_dash() -> void:
	_clear_shuttle_arrow()

	# 正式突進瞬間才消耗氣刃或扣耐力與啟動 8.0s CD（不動原 CD 若使用氣刃）
	var use_qi: bool = qi_blade_stacks >= 1
	if use_qi:
		_shuttle_consumed_qi = _consume_all_qi_blade()
	else:
		_shuttle_consumed_qi = 0
		if is_skill_on_cooldown("e"):
			_shuttle_phase = ""
			finish_action()
			return
		var cost: float = data.get_skill_stamina("e", 15.0)
		if not bool(hero.call("spend_stamina", cost)):
			_shuttle_phase = ""
			finish_action()
			return
		start_cooldown("e")

	_move_dir_locked = get_hero_aim_dir()
	_shuttle_dash_speed = maxf(14.0, data.get_param("shuttle_dash_speed", 26.0))
	_shuttle_dist_remaining = maxf(data.get_param("shuttle_min_dist", 3.0), _shuttle_target_dist)
	_shuttle_prev_pos = hero.global_position
	_shuttle_max_slashes = 5 + 2 * _shuttle_consumed_qi
	_shuttle_chain_radius = (
		data.get_param("shuttle_qi_chain_radius", 8.0)
		if _shuttle_consumed_qi > 0
		else data.get_param("shuttle_chain_radius", 6.5)
	)
	_shuttle_phase = "dash"
	_shuttle_resonance_awarded = false
	var dash_dur: float = (_shuttle_dist_remaining / _shuttle_dash_speed) + 0.20
	start_action("shuttle_dash", &"katana_shuttle_slash", dash_dur, true, false)
	is_invincible_action = true


## R：居合單體斬（CD 10.0s / 耐力 20.0；5.0m×寬 1.8m 最近單體；0.35s 看破返還 +1 氣刃＋免費歸鞘斬 1.4x）
func _try_start_iai_single_slash() -> void:
	var use_qi: bool = qi_blade_stacks >= 1
	if not use_qi:
		if is_skill_on_cooldown("r"):
			return
		var cost: float = data.get_skill_stamina("r", 20.0)
		if not bool(hero.call("spend_stamina", cost)):
			return
		start_cooldown("r")

	if is_busy:
		cancel_current_action_for_override()

	var consumed_qi: int = _consume_all_qi_blade() if use_qi else 0
	match consumed_qi:
		1:
			_iai_qi_scale = data.get_param("iai_qi_1_mult", 1.3)
		2:
			_iai_qi_scale = data.get_param("iai_qi_2_mult", 1.6)
		3:
			_iai_qi_scale = data.get_param("iai_qi_3_mult", 2.0)
		_:
			_iai_qi_scale = 1.0

	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_iai_locked_target = _find_nearest_enemy_in_narrow_line(
		hero.global_position,
		_move_dir_locked,
		data.get_param("iai_lock_range", 5.0),
		data.get_param("iai_lock_half_width", 0.9)
	)
	_iai_pending_return = false
	_iai_return_target = _iai_locked_target

	# 拔刀起始 0.35s（真實時間）具看破窗
	_foresight_window_timer = data.get_param("iai_foresight_window", 0.35)
	_foresight_consumed = false
	_foresight_source_move = "iai_slash"

	var dur: float = data.get_duration("r_iai", 0.62)
	start_action("iai_slash", &"katana_iai_slash", dur, false, false)


func _start_iai_return_slash() -> void:
	_move_hit_fired = false
	_move_dir_locked = get_hero_aim_dir()
	var dur: float = data.get_duration("r_return", 0.42)
	start_action("iai_return_slash", &"katana_big_spin", dur, true, false)
	is_invincible_action = true


func _add_qi_blade(amount: int) -> void:
	var max_s: int = int(data.get_param("qi_blade_max_stacks", 3.0))
	qi_blade_stacks = mini(max_s, qi_blade_stacks + amount)
	qi_blade_timer = data.get_param("qi_blade_duration", 15.0)
	if is_instance_valid(hero):
		GameEvents.counter_triggered.emit("氣刃 %d/%d" % [qi_blade_stacks, max_s], hero.global_position + Vector3(0.0, 2.45, 0.0))


func _consume_all_qi_blade() -> int:
	var n: int = qi_blade_stacks
	qi_blade_stacks = 0
	qi_blade_timer = 0.0
	return n


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	# 右鍵劍切 3 次充能背景倒數（乘算 Engine.time_scale）
	_tick_rmb_charges(delta)

	# 氣刃計時（乘算 Engine.time_scale）
	if qi_blade_stacks > 0:
		qi_blade_timer -= delta
		if qi_blade_timer <= 0.0:
			qi_blade_stacks = 0
			qi_blade_timer = 0.0
	_update_qi_orbit_vfx(delta)

	# 看破判定窗採真實時間（不乘 Engine.time_scale）
	if _foresight_window_timer > 0.0:
		_foresight_window_timer = maxf(0.0, _foresight_window_timer - unscaled_dt)

	# 持續推進已發射之 Q 飛燕斬飛行斬波（即使動作結束仍飛完全程）
	_tick_flying_waves(delta)

	if not is_busy:
		return

	if _shuttle_phase == "charge":
		_tick_shuttle_charge(delta)
		return
	elif _shuttle_phase == "dash":
		_tick_shuttle_dash(delta)
		return
	elif _shuttle_phase == "chain":
		_tick_shuttle_chain(delta)
		return

	action_elapsed += delta
	match current_move_id:
		"light_1", "light_2", "light_3", "light_4":
			action_velocity = _move_dir_locked * 1.6 if action_elapsed < 0.14 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.10:
				_move_hit_fired = true
				var mult_key: String = "light_%d" % _light_step_active
				var mult_val: float = data.get_move_mult(mult_key, 1.0)
				var col: Color = Color(1.0, 0.42, 0.35, 0.48) if _light_step_active < 4 else Color(1.0, 0.72, 0.25, 0.62)
				_fire_sector_slash_raw(mult_val, "普攻%d" % _light_step_active, data.primary_range, 68.0, data.get_stun_mult("default", 1.0), data.get_resonance_gain("light", 2.0), 0.0, col)

		"foresight_cut":
			var dash_dist: float = data.get_param("foresight_dash_dist", 3.0)
			var dash_t: float = maxf(0.18, action_duration * 0.78)
			action_velocity = _move_dir_locked * (dash_dist / dash_t) if action_elapsed < dash_t else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.12:
				_move_hit_fired = true
				_fire_sector_slash_raw(data.get_move_mult("foresight_cut", 0.7), "劍切", data.primary_range, 58.0, data.get_stun_mult("default", 1.0), data.get_resonance_gain("skill", 5.0), 0.0, Color(1.0, 0.55, 0.25, 0.55))

		"foresight_counter_chain":
			# 看破自動三段連續斬擊（0.5x + 0.6x + 0.7x，每段清空 hit_targets，全程無敵霸體）
			action_velocity = _move_dir_locked * 1.8 if action_elapsed < 0.72 else Vector3.ZERO
			var t1: float = 0.12
			var t2: float = 0.40
			var t3: float = 0.68
			if _counter_chain_step == 0 and action_elapsed >= t1:
				_counter_chain_step = 1
				hit_targets.clear()
				hero.call("play_weapon_animation", &"katana_combo")
				_fire_sector_slash_raw(data.get_move_mult("foresight_hit_1", 0.5), "看破一閃", 2.9, 130.0, 1.0, 0.0, 0.0, Color(1.0, 0.88, 0.30, 0.58), "crit")
			elif _counter_chain_step == 1 and action_elapsed >= t2:
				_counter_chain_step = 2
				hit_targets.clear()
				hero.call("play_weapon_animation", &"katana_foresight_cut")
				_fire_sector_slash_raw(data.get_move_mult("foresight_hit_2", 0.6), "看破二連", 3.0, 150.0, 1.0, 0.0, 0.0, Color(1.0, 0.80, 0.22, 0.62), "crit")
			elif _counter_chain_step == 2 and action_elapsed >= t3:
				_counter_chain_step = 3
				hit_targets.clear()
				hero.call("play_weapon_animation", &"katana_big_spin")
				_fire_sector_slash_raw(data.get_move_mult("foresight_hit_3", 0.7), "看破終斬", 3.3, 180.0, 1.0, 0.0, 1.5, Color(1.0, 0.92, 0.35, 0.72), "crit")

		"swallow_slash":
			if _swallow_should_backhop and action_elapsed < 0.26:
				action_velocity = -_move_dir_locked * (2.2 / 0.26)
			else:
				action_velocity = Vector3.ZERO
			if _swallow_waves_remaining > 0:
				_swallow_emit_timer -= delta
				if _swallow_emit_timer <= 0.0:
					_spawn_swallow_wave(_swallow_waves_remaining)
					_swallow_waves_remaining -= 1
					_swallow_emit_timer = 0.08

		"iai_slash":
			action_velocity = _move_dir_locked * 3.5 if action_elapsed < 0.20 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.22:
				_move_hit_fired = true
				_execute_iai_single_hit()

		"iai_return_slash":
			# 歸鞘斬（+1.4x，不重複乘算氣刃倍率，期間無敵且清空 hit_targets）
			action_velocity = -_move_dir_locked * 2.0 if action_elapsed < 0.16 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.14:
				_move_hit_fired = true
				_execute_iai_return_hit()

	if action_elapsed >= action_duration:
		var trigger_return: bool = (current_move_id == "iai_slash" and _iai_pending_return)
		_iai_pending_return = false
		if trigger_return:
			_start_iai_return_slash()
		else:
			finish_action()


## Q 飛燕斬：生成朝前凸出之半月圓弧飛行斬擊波（寬度 2.0x，各自維護獨立 hit_targets）
func _spawn_swallow_wave(remaining_idx: int) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var speed: float = data.get_param("swallow_wave_speed", 20.0)
	var max_dist: float = data.get_param("swallow_wave_range", 7.5)
	var half_width: float = data.get_param("swallow_wave_half_width", 1.44)
	var arc_depth: float = data.get_param("swallow_wave_arc_depth", 0.65)
	var spread_angle: float = 0.0
	if remaining_idx > 1:
		# 連發同時帶極小交替微角讓視覺上每道圓弧斬波清楚可辨
		spread_angle = deg_to_rad(3.5 if (remaining_idx % 2 == 0) else -3.5)
	var dir: Vector3 = _move_dir_locked.rotated(Vector3.UP, spread_angle).normalized()

	var wave_sp := Sprite3D.new()
	var wtex: Texture2D = load("res://assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png") as Texture2D
	if wtex != null:
		wave_sp.texture = wtex
		wave_sp.hframes = 4
		wave_sp.vframes = 1
		wave_sp.frame = 0
		wave_sp.pixel_size = 0.0145
		wave_sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		wave_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		wave_sp.shaded = false
		wave_sp.transparent = true
		wave_sp.no_depth_test = true
		wave_sp.render_priority = 42
		wave_sp.flip_h = dir.x < -0.01
		wave_sp.modulate = Color(1.15, 1.05, 0.85, 0.96)
	wave_sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wave_sp.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(wave_sp)

	var start_pos := Vector3(hero.global_position.x, 0.85, hero.global_position.z) + dir * 0.65
	wave_sp.global_position = start_pos

	_active_waves.append({
		"pos": start_pos,
		"dir": dir,
		"speed": speed,
		"traveled": 0.0,
		"max_dist": max_dist,
		"half_width": half_width,
		"arc_depth": arc_depth,
		"hit_targets": [],  # 每道斬波完全獨立的去重名單
		"mesh": wave_sp,
		"anim_t": 0.0,
		"dmg": get_hero_base_attack() * data.get_move_mult("swallow_slash", 0.8),
	})


## 建構朝 +Z 方向凸出之半月形圓弧斬波 Mesh（視覺總寬 2 * half_width ≈ 2.88m）
func _build_swallow_crescent_mesh(half_width: float, arc_depth: float) -> ArrayMesh:
	var segments: int = 16
	var thickness: float = 0.42
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segments):
		var t0: float = -1.0 + 2.0 * (float(i) / float(segments))
		var t1: float = -1.0 + 2.0 * (float(i + 1) / float(segments))
		var x0: float = t0 * half_width
		var x1: float = t1 * half_width
		var c0: float = cos(t0 * PI * 0.5)
		var c1: float = cos(t1 * PI * 0.5)

		# 朝前（+Z）凸出之外弧與收尖之內弧，形成銳利半月刃形
		var z_front_0: float = arc_depth * c0
		var z_front_1: float = arc_depth * c1
		var z_back_0: float = z_front_0 - thickness * maxf(0.12, c0)
		var z_back_1: float = z_front_1 - thickness * maxf(0.12, c1)

		var f0 := Vector3(x0, 0.02, z_front_0)
		var f1 := Vector3(x1, 0.02, z_front_1)
		var b0 := Vector3(x0, 0.02, z_back_0)
		var b1 := Vector3(x1, 0.02, z_back_1)

		st.add_vertex(b0)
		st.add_vertex(f0)
		st.add_vertex(f1)
		st.add_vertex(b0)
		st.add_vertex(f1)
		st.add_vertex(b1)

	var arr_mesh: ArrayMesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.36, 0.44, 0.88)
	arr_mesh.surface_set_material(0, mat)
	return arr_mesh


func _tick_flying_waves(delta: float) -> void:
	if _active_waves.is_empty():
		return
	var keep: Array[Dictionary] = []
	for w in _active_waves:
		var step: float = float(w["speed"]) * delta
		var old_p: Vector3 = w["pos"] as Vector3
		var dir: Vector3 = w["dir"] as Vector3
		var new_p: Vector3 = old_p + dir * step
		w["pos"] = new_p
		w["traveled"] = float(w["traveled"]) + step

		var mesh_node: Variant = w["mesh"]
		if mesh_node != null and is_instance_valid(mesh_node):
			(mesh_node as Node3D).global_position = new_p
			if mesh_node is Sprite3D:
				var at: float = float(w.get("anim_t", 0.0)) + delta
				w["anim_t"] = at
				(mesh_node as Sprite3D).frame = int(at * 16.0) % 4

		var wave_hits: Array = w["hit_targets"] as Array
		var half_w: float = float(w["half_width"])
		var arc_d: float = float(w["arc_depth"])
		var fwd2 := Vector2(dir.x, dir.z).normalized()
		var right2 := Vector2(-fwd2.y, fwd2.x)
		var curr2 := Vector2(new_p.x, new_p.z)

		for e in get_enemy_targets():
			if wave_hits.has(e):
				continue
			var tr: float = get_target_radius(e)
			var rel := Vector2(e.global_position.x, e.global_position.z) - curr2
			var lat: float = absf(rel.dot(right2))
			if lat > half_w + tr:
				continue
			# 依橫向位置計算該處朝前凸出弧線之縱向範圍，涵蓋本幀位移掃過區間防穿模
			var norm_lat: float = clampf(lat / maxf(0.1, half_w), 0.0, 1.0)
			var local_bulge: float = arc_d * cos(norm_lat * PI * 0.5)
			var lon: float = rel.dot(fwd2)
			var min_lon: float = local_bulge - 0.42 - step - tr
			var max_lon: float = local_bulge + 0.25 + tr
			if lon >= min_lon and lon <= max_lon:
				wave_hits.append(e)
				var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, float(w["dmg"]), 1.0, true, 0.0)
				pkt.set_source_position(old_p)
				if e.has_method("receive_damage"):
					var dealt: float = float(e.call("receive_damage", pkt))
					if e.has_method("set_last_hit_note"):
						e.call("set_last_hit_note", "飛燕斬 0.8x")
					if dealt > 0.0 and not _swallow_resonance_awarded:
						_swallow_resonance_awarded = true
						hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))

		if float(w["traveled"]) >= float(w["max_dist"]):
			if mesh_node != null and is_instance_valid(mesh_node):
				(mesh_node as Node).queue_free()
		else:
			keep.append(w)
	_active_waves = keep


func _clear_all_flying_waves() -> void:
	for w in _active_waves:
		var mesh_node: Variant = w.get("mesh")
		if mesh_node != null and is_instance_valid(mesh_node):
			(mesh_node as Node).queue_free()
	_active_waves.clear()


## V013 氣刃層數周身環繞 Sprite3D（1～3 層逐級增亮與縮放，0 層自動隱藏）
func _update_qi_orbit_vfx(delta: float) -> void:
	if qi_blade_stacks <= 0 or not is_instance_valid(hero):
		if is_instance_valid(_qi_orbit_sprite):
			_qi_orbit_sprite.visible = false
		return
	if not is_instance_valid(_qi_orbit_sprite):
		var tex: Texture2D = load("res://assets/vfx/gapfill/vfx_katana_qi_blade_orbit_loop_1x6.png") as Texture2D
		if tex == null:
			return
		_qi_orbit_sprite = Sprite3D.new()
		_qi_orbit_sprite.name = "KatanaQiOrbitVFX"
		_qi_orbit_sprite.texture = tex
		_qi_orbit_sprite.hframes = 6
		_qi_orbit_sprite.vframes = 1
		_qi_orbit_sprite.pixel_size = 0.011
		_qi_orbit_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_qi_orbit_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_qi_orbit_sprite.shaded = false
		_qi_orbit_sprite.transparent = true
		_qi_orbit_sprite.no_depth_test = true
		_qi_orbit_sprite.render_priority = 38
		_qi_orbit_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hero.add_child(_qi_orbit_sprite)
		_qi_orbit_sprite.position = Vector3(0.0, 0.95, 0.0)
	_qi_orbit_sprite.visible = true
	_qi_orbit_elapsed += delta
	_qi_orbit_sprite.frame = int(_qi_orbit_elapsed * 12.0) % 6
	var sc: float = 0.85 + 0.15 * float(qi_blade_stacks)
	_qi_orbit_sprite.scale = Vector3.ONE * sc
	_qi_orbit_sprite.modulate = Color(1.0, 0.82, 0.55, 0.78) if qi_blade_stacks == 1 else (
		Color(1.15, 0.65, 0.35, 0.90) if qi_blade_stacks == 2 else Color(1.30, 0.42, 0.25, 1.0)
	)


## E 飛梭斬蓄力（0～max_charge：線性拉長 3.0m→10.0m 並提升倍率 1.0x→1.5x）
func _tick_shuttle_charge(delta: float) -> void:
	action_velocity = Vector3.ZERO
	var min_d: float = data.get_param("shuttle_min_dist", 3.0)
	var max_d: float = data.get_param("shuttle_max_dist", 10.0)
	var min_m: float = data.get_move_mult("shuttle_min", 1.0)
	var max_m: float = data.get_move_mult("shuttle_max", 1.5)
	_shuttle_charge_time = minf(_shuttle_max_charge, _shuttle_charge_time + delta)
	var ratio: float = clampf(_shuttle_charge_time / maxf(0.05, _shuttle_max_charge), 0.0, 1.0)
	_shuttle_target_dist = lerpf(min_d, max_d, ratio)
	_shuttle_charge_mult = lerpf(min_m, max_m, ratio)
	_move_dir_locked = get_hero_aim_dir()
	_update_shuttle_arrow(_move_dir_locked, _shuttle_target_dist, ratio)


func _tick_shuttle_dash(delta: float) -> void:
	action_elapsed += delta
	var curr_pos: Vector3 = hero.global_position
	var hit_enemy: Node3D = _find_enemy_on_dash_segment(_shuttle_prev_pos, curr_pos)
	if hit_enemy != null:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png", hit_enemy.global_position + Vector3(0.0, 0.9, 0.0), 4, 20.0, 0.011, _move_dir_locked, hero.get_parent(), Color(1.15, 0.65, 0.72, 0.95))
		_enter_shuttle_chain(hit_enemy)
		return

	var seg_moved: float = Vector2(curr_pos.x - _shuttle_prev_pos.x, curr_pos.z - _shuttle_prev_pos.z).length()
	if seg_moved > 0.35:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_dust_dash_1x6.png", _shuttle_prev_pos + Vector3(0.0, 0.35, 0.0), 6, 20.0, 0.0080, _move_dir_locked, hero.get_parent(), Color(1.0, 0.88, 0.90, 0.85))
	_shuttle_prev_pos = curr_pos

	var step_dist: float = _shuttle_dash_speed * delta
	var hit_wall: bool = action_elapsed > 0.04 and (_is_hero_blocked_by_wall(_move_dir_locked) or seg_moved < 0.005)
	if _shuttle_dist_remaining <= 0.0 or hit_wall:
		action_velocity = Vector3.ZERO
		is_invincible_action = false
		_shuttle_phase = ""
		finish_action()
		return

	var eff_speed: float = _shuttle_dash_speed if step_dist <= _shuttle_dist_remaining else (_shuttle_dist_remaining / maxf(delta, 0.001))
	action_velocity = _move_dir_locked * eff_speed
	_shuttle_dist_remaining = maxf(0.0, _shuttle_dist_remaining - step_dist)


func _is_hero_blocked_by_wall(dash_dir: Vector3) -> bool:
	if not is_instance_valid(hero):
		return false
	# MOTION_MODE_FLOATING 下地板碰撞也會讓 is_on_wall() 為 true，必須過濾僅判定水平法線牆面
	for i in range(hero.get_slide_collision_count()):
		var col: KinematicCollision3D = hero.get_slide_collision(i)
		if col == null:
			continue
		var n: Vector3 = col.get_normal()
		if absf(n.y) < 0.5:
			var flat_n := Vector3(n.x, 0.0, n.z)
			if flat_n.length_squared() > 0.01 and flat_n.normalized().dot(dash_dir) < -0.35:
				return true
	return false


func _enter_shuttle_chain(primary_target: Node3D) -> void:
	_shuttle_phase = "chain"
	is_invincible_action = true
	ignore_unit_bodies_during_action = true
	action_velocity = Vector3.ZERO
	_shuttle_hit_counts.clear()
	_shuttle_slash_index = 0
	_shuttle_slash_timer = 0.0
	_shuttle_last_target_pos = primary_target.global_position
	_shuttle_last_target_radius = get_target_radius(primary_target)
	current_move_id = "shuttle_chain"
	action_elapsed = 0.0
	action_duration = float(_shuttle_max_slashes) * 0.09 + 0.16
	hero.call("play_weapon_animation", &"katana_big_spin")
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png", primary_target.global_position + Vector3(0.0, 0.95, 0.0), 6, 22.0, 0.0115, _move_dir_locked, hero.get_parent())
	# 首刀直接鎖定觸發目標
	_execute_single_shuttle_slash(primary_target)


func _tick_shuttle_chain(delta: float) -> void:
	action_elapsed += delta
	action_velocity = Vector3.ZERO
	_shuttle_slash_timer -= delta

	if _shuttle_slash_index < _shuttle_max_slashes and _shuttle_slash_timer <= 0.0:
		var next_target: Node3D = _pick_next_shuttle_target()
		if next_target == null:
			# H4 定案：所有候選目標皆達 3 刀硬性上限或已清空 → 立即安全結束並落位
			_finish_shuttle_chain()
			return
		_execute_single_shuttle_slash(next_target)

	if _shuttle_slash_index >= _shuttle_max_slashes and _shuttle_slash_timer <= 0.0:
		_finish_shuttle_chain()


func _pick_next_shuttle_target() -> Node3D:
	var single_cap: int = int(data.get_param("shuttle_single_target_cap", 3.0))
	var best: Node3D = null
	var best_hits: int = 999
	var best_dist_sq: float = INF
	var r_sq: float = _shuttle_chain_radius * _shuttle_chain_radius
	for e in get_enemy_targets():
		var tid: int = e.get_instance_id()
		var cnt: int = int(_shuttle_hit_counts.get(tid, 0))
		if cnt >= single_cap:
			continue
		var d_sq: float = _shuttle_last_target_pos.distance_squared_to(e.global_position)
		if d_sq > r_sq:
			continue
		# 優先分散斬擊 hit_counts 較少之不同目標，其次選最近者
		if cnt < best_hits or (cnt == best_hits and d_sq < best_dist_sq):
			best_hits = cnt
			best_dist_sq = d_sq
			best = e
	return best


func _execute_single_shuttle_slash(target: Node3D) -> void:
	_shuttle_slash_index += 1
	_shuttle_slash_timer = 0.085

	var prev_p: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
	var tgt_pos: Vector3 = target.global_position
	var tgt_r: float = get_target_radius(target)
	_shuttle_last_target_pos = tgt_pos
	_shuttle_last_target_radius = tgt_r

	var side_angle: float = float(_shuttle_slash_index) * 1.25
	var offset_dir := Vector3(cos(side_angle), 0.0, sin(side_angle))
	hero.global_position = _clamp_safe_hero_pos(tgt_pos + offset_dir * (HERO_COLLISION_RADIUS + tgt_r + 0.35))

	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_flying_slash_1x4.png", tgt_pos + Vector3(0.0, 0.90, 0.0), 4, 22.0, 0.011, _move_dir_locked, hero.get_parent(), Color(1.15, 0.58, 0.68, 0.96))
	hero.call("play_weapon_animation", &"katana_big_spin" if _shuttle_slash_index == _shuttle_max_slashes else &"katana_foresight_cut")

	var tid: int = target.get_instance_id()
	var prev_hits: int = int(_shuttle_hit_counts.get(tid, 0))
	_shuttle_hit_counts[tid] = prev_hits + 1

	# 首刀滿蓄力倍率（1.0x～1.5x）；第 2、3 刀固定乘 0.5x（企劃書 5.1 節）
	var repeat_ratio: float = data.get_param("shuttle_repeat_ratio", 0.5)
	var final_mult: float = _shuttle_charge_mult * (repeat_ratio if prev_hits >= 1 else 1.0)
	var dmg: float = get_hero_base_attack() * final_mult
	var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("default", 1.0), true, 0.0)
	pkt.set_source_position(hero.global_position)
	pkt.hit_style = "crit" if prev_hits == 0 else "normal"
	if target.has_method("receive_damage"):
		var dealt: float = float(target.call("receive_damage", pkt))
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "飛梭斬 %d/%d (目標#%d)" % [_shuttle_slash_index, _shuttle_max_slashes, prev_hits + 1])
		if dealt > 0.0 and not _shuttle_resonance_awarded:
			_shuttle_resonance_awarded = true
			hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))


func _finish_shuttle_chain() -> void:
	var landing_dist: float = HERO_COLLISION_RADIUS + _shuttle_last_target_radius + 0.85
	var safe_pos: Vector3 = _clamp_safe_hero_pos(_shuttle_last_target_pos + _move_dir_locked * landing_dist)
	hero.global_position = safe_pos
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_dust_dash_1x6.png", safe_pos + Vector3(0.0, 0.35, 0.0), 6, 18.0, 0.0085, _move_dir_locked, hero.get_parent())
	_shuttle_phase = ""
	_shuttle_hit_counts.clear()
	is_invincible_action = false
	finish_action()


## R 居合單體斬：5.0m × 寬 1.8m（半寬 0.9m）窄線最近單體
func _find_nearest_enemy_in_narrow_line(origin: Vector3, forward: Vector3, max_len: float, half_width: float) -> Node3D:
	var fwd := Vector2(forward.x, forward.z).normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var orig := Vector2(origin.x, origin.z)
	var best: Node3D = null
	var best_proj: float = INF
	for e in get_enemy_targets():
		var rel := Vector2(e.global_position.x, e.global_position.z) - orig
		var proj: float = rel.dot(fwd)
		var perp: float = absf(rel.dot(right))
		var tr: float = get_target_radius(e)
		if proj >= -0.35 and proj <= max_len + HERO_COLLISION_RADIUS + tr and perp <= half_width + tr:
			if proj < best_proj:
				best_proj = proj
				best = e
	return best


func _execute_iai_single_hit() -> void:
	var lock_range: float = data.get_param("iai_lock_range", 5.0)
	var target: Node3D = null
	if _iai_locked_target != null and is_instance_valid(_iai_locked_target) and _iai_locked_target is Node3D:
		var cand: Node3D = _iai_locked_target as Node3D
		if not cand.is_queued_for_deletion() and (not cand.has_method("is_alive") or bool(cand.call("is_alive"))):
			target = cand
	if target == null:
		target = _find_nearest_enemy_in_narrow_line(hero.global_position, _move_dir_locked, lock_range, data.get_param("iai_lock_half_width", 0.9))

	var beam_end: Vector3 = target.global_position if target != null else (hero.global_position + _move_dir_locked * lock_range)
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png", beam_end + Vector3(0.0, 0.95, 0.0), 6, 20.0, 0.013, _move_dir_locked, hero.get_parent())

	if target == null:
		return

	_iai_return_target = target
	var base_mult: float = data.get_move_mult("iai_slash", 2.2) * _iai_qi_scale
	var dmg: float = get_hero_base_attack() * base_mult
	var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("iai_slash", 1.5), true, 1.5)
	pkt.set_source_position(hero.global_position)
	pkt.hit_style = "crit"
	if deliver_hit(target, pkt, "居合單體斬 %.2fx" % base_mult) > 0.0:
		hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))


func _execute_iai_return_hit() -> void:
	# 歸鞘斬：+1.4x（嚴禁重複乘算氣刃倍率），清空 hit_targets，鎖定原目標或窄線最近單體
	hit_targets.clear()
	var target: Node3D = null
	if _iai_return_target != null and is_instance_valid(_iai_return_target) and _iai_return_target is Node3D:
		var cand: Node3D = _iai_return_target as Node3D
		if not cand.is_queued_for_deletion() and (not cand.has_method("is_alive") or bool(cand.call("is_alive"))):
			target = cand
	if target == null:
		target = _find_nearest_enemy_in_narrow_line(hero.global_position, _move_dir_locked, data.get_param("iai_lock_range", 5.0), 1.2)

	var vfx_pos: Vector3 = target.global_position if target != null else (hero.global_position + _move_dir_locked * 2.4)
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png", vfx_pos + Vector3(0.0, 0.95, 0.0), 6, 22.0, 0.0135, _move_dir_locked, hero.get_parent(), Color(1.2, 1.05, 0.65, 1.0))
	if target == null:
		return

	var ret_mult: float = data.get_move_mult("iai_return", 1.4)
	var dmg: float = get_hero_base_attack() * ret_mult
	var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("iai_return", 1.5), true, 1.5)
	pkt.set_source_position(hero.global_position)
	pkt.hit_style = "crit"
	deliver_hit(target, pkt, "居合歸鞘斬 %.1fx" % ret_mult)


func _fire_sector_slash_raw(
	mult: float,
	label: String,
	max_range: float,
	half_angle_deg: float,
	stun_mult: float,
	res_gain: float,
	kb_dist: float,
	vfx_color: Color,
	style: String = "normal"
) -> void:
	var dmg: float = get_hero_base_attack() * mult
	var slash_pos: Vector3 = hero.global_position + _move_dir_locked * (max_range * 0.55) + Vector3(0.0, 0.95, 0.0)
	if half_angle_deg >= 179.0:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png", hero.global_position + Vector3(0.0, 0.95, 0.0), 6, 22.0, 0.0125, _move_dir_locked, hero.get_parent(), Color(1.15, 1.0, 0.65, 1.0))
	else:
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_SMEAR_GOLD, slash_pos, _move_dir_locked, hero.get_parent())
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, max_range, half_angle_deg, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_mult, true, kb_dist)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s %.1fx" % [label, mult]) > 0.0:
			any_hit = true
	if any_hit and res_gain > 0.0:
		hero.call("add_resonance", res_gain)


## 看破攔截（右鍵劍切全程 / R 居合前 0.30s；單次判定窗鎖死防刷滿；首領 GROUND_AOE 不可看破）
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if _foresight_window_timer <= 0.0 or _foresight_consumed:
		return {"handled": false}

	_foresight_consumed = true
	_foresight_window_timer = 0.0
	hero.call("add_resonance", data.get_resonance_gain("foresight", 9.0))
	var stam_refund: float = data.get_param("foresight_stamina_refund", 25.0)
	if stam_refund > 0.0 and hero.has_method("restore_stamina"):
		hero.call("restore_stamina", stam_refund)
	interrupt_attacker(packet.attacker, "FORESIGHT")
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_katana_iai_flash_1x6.png", hero.global_position + Vector3(0.0, 1.0, 0.0), 6, 22.0, 0.013, _move_dir_locked, hero.get_parent(), Color(1.25, 1.1, 0.65, 1.0))

	if _foresight_source_move == "iai_slash":
		# M1 定案：R 居合 0.30s 看破成功 → 免傷斷招、+9 共鳴、返還 +1 氣刃、免費追加 1.4x 歸鞘斬
		_add_qi_blade(1)
		_iai_pending_return = true
		hero.call("grant_realtime_invincibility", 0.65)
	else:
		# 右鍵劍切看破 → 1.0s 真實時間無敵霸體、+1 氣刃、中斷突進並自動打出三段連續斬擊
		_add_qi_blade(1)
		var inv_dur: float = data.get_param("foresight_invincible_time", 1.0)
		var chain_dur: float = data.get_duration("rmb_counter_chain", 0.95)
		hero.call("grant_realtime_invincibility", maxf(inv_dur, chain_dur))
		_counter_chain_step = 0
		start_action("foresight_counter_chain", &"katana_combo", chain_dur, true, false)
		is_invincible_action = true

	return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "FORESIGHT"}


func _find_enemy_on_dash_segment(p0: Vector3, p1: Vector3) -> Node3D:
	var best: Node3D = null
	var best_dist: float = INF
	for e in get_enemy_targets():
		var hit_r: float = HERO_COLLISION_RADIUS + get_target_radius(e) + 0.45
		var seg_d: float = _point_segment_dist_xz(e.global_position, p0, p1)
		if seg_d <= hit_r:
			var from_start: float = Vector2(e.global_position.x - p0.x, e.global_position.z - p0.z).length()
			if from_start < best_dist:
				best_dist = from_start
				best = e
	return best


func _point_segment_dist_xz(pt: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(pt.x, pt.z)
	var va := Vector2(a.x, a.z)
	var vb := Vector2(b.x, b.z)
	var ab := vb - va
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(va)
	var t: float = clampf((p - va).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(va + ab * t)


func _clamp_safe_hero_pos(pos: Vector3) -> Vector3:
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.85
	return Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))


func _ensure_shuttle_arrow() -> void:
	if _shuttle_arrow_root != null and is_instance_valid(_shuttle_arrow_root):
		return
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return

	_shuttle_arrow_root = Node3D.new()
	_shuttle_arrow_root.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(_shuttle_arrow_root)

	_shuttle_arrow_mat = StandardMaterial3D.new()
	_shuttle_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shuttle_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shuttle_arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shuttle_arrow_mat.albedo_color = Color(1.0, 0.38, 0.25, 0.65)

	_shuttle_shaft_mesh = MeshInstance3D.new()
	var shaft_box := BoxMesh.new()
	shaft_box.size = Vector3(0.36, 0.04, 1.0)
	shaft_box.material = _shuttle_arrow_mat
	_shuttle_shaft_mesh.mesh = shaft_box
	_shuttle_shaft_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shuttle_arrow_root.add_child(_shuttle_shaft_mesh)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.add_vertex(Vector3(0.0, 0.02, 0.85))
	st.add_vertex(Vector3(-0.55, 0.02, 0.0))
	st.add_vertex(Vector3(0.55, 0.02, 0.0))
	var head_arr: ArrayMesh = st.commit()
	head_arr.surface_set_material(0, _shuttle_arrow_mat)

	_shuttle_head_mesh = MeshInstance3D.new()
	_shuttle_head_mesh.mesh = head_arr
	_shuttle_head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shuttle_arrow_root.add_child(_shuttle_head_mesh)


func _update_shuttle_arrow(dir: Vector3, total_len: float, charge_ratio: float) -> void:
	if _shuttle_arrow_root == null or not is_instance_valid(_shuttle_arrow_root) or not is_instance_valid(hero):
		return
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 0.0001:
		d = Vector3.RIGHT
	d = d.normalized()

	_shuttle_arrow_root.global_position = Vector3(hero.global_position.x, 0.08, hero.global_position.z)
	_shuttle_arrow_root.rotation.y = atan2(d.x, d.z)

	var head_len: float = 0.85
	var shaft_len: float = maxf(0.5, total_len - head_len)
	if is_instance_valid(_shuttle_shaft_mesh):
		_shuttle_shaft_mesh.scale = Vector3(1.0, 1.0, shaft_len)
		_shuttle_shaft_mesh.position = Vector3(0.0, 0.0, shaft_len * 0.5)
	if is_instance_valid(_shuttle_head_mesh):
		_shuttle_head_mesh.position = Vector3(0.0, 0.0, shaft_len)
	if _shuttle_arrow_mat != null:
		var c: Color = Color(1.0, 0.35, 0.25, 0.62).lerp(Color(1.0, 0.90, 0.30, 0.88), charge_ratio)
		_shuttle_arrow_mat.albedo_color = c


func _clear_shuttle_arrow() -> void:
	if _shuttle_arrow_root != null and is_instance_valid(_shuttle_arrow_root):
		_shuttle_arrow_root.queue_free()
	_shuttle_arrow_root = null
	_shuttle_shaft_mesh = null
	_shuttle_head_mesh = null
	_shuttle_arrow_mat = null


## 回報左下 Q / E / R 與右鍵劍切充能狀態（氣刃 >= 1 時高亮顯示「氣刃免CD」且不蓋掉原 CD 倒數）
func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	if qi_blade_stacks >= 1:
		for i in range(mini(3, slots.size())):
			var rem: float = float(slots[i].get("remaining", 0.0))
			slots[i]["highlighted"] = true
			slots[i]["ready"] = true
			slots[i]["charges_text"] = "氣刃免CD" if rem <= 0.05 else ("免CD(%.1f)" % rem)
	if slots.size() >= 4:
		slots[3]["remaining"] = rmb_recharge_timer
		slots[3]["ready"] = rmb_charges >= 1
		slots[3]["charges_text"] = "%d/%d" % [rmb_charges, rmb_max_charges]
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"resource_id": "qi_blade",
		"current": float(qi_blade_stacks),
		"max": data.get_param("qi_blade_max_stacks", 3.0),
		"extra": {
			"timer": qi_blade_timer,
			"rmb_charges": rmb_charges,
			"rmb_max_charges": rmb_max_charges,
			"rmb_recharge_timer": rmb_recharge_timer,
		},
	}


func get_weapon_status_text() -> String:
	var qi_txt: String = "氣刃 %d/3 (%.1fs)" % [qi_blade_stacks, qi_blade_timer] if qi_blade_stacks > 0 else "氣刃 0/3"
	var rmb_txt: String = (
		"劍切 %d/%d" % [rmb_charges, rmb_max_charges]
		if rmb_charges >= rmb_max_charges
		else "劍切 %d/%d (%.1fs)" % [rmb_charges, rmb_max_charges, rmb_recharge_timer]
	)
	if _shuttle_phase == "charge":
		var max_d: float = data.get_param("shuttle_max_dist", 10.0)
		return "武士刀 | %s | 飛梭蓄力 %.1fm/%.1fm (%.2fx，放開 E 突進)" % [qi_txt, _shuttle_target_dist, max_d, _shuttle_charge_mult]
	if _shuttle_phase == "dash":
		return "武士刀 | %s | 飛梭高速突進中（無敵）" % qi_txt
	if _shuttle_phase == "chain":
		return "武士刀 | 飛梭連斬 %d/%d（無敵，單目標上限 3 刀）" % [_shuttle_slash_index, _shuttle_max_slashes]
	if current_move_id == "foresight_counter_chain":
		return "武士刀 | %s | 看破無敵三段斬! (可 Space 取消)" % qi_txt
	if current_move_id == "iai_return_slash":
		return "武士刀 | %s | 居合歸鞘斬 1.4x!" % qi_txt
	if _foresight_window_timer > 0.0 and not _foresight_consumed:
		return "武士刀 | %s | 看破判定中!" % qi_txt
	return "武士刀 | %s | %s | 連段 %d/4" % [qi_txt, rmb_txt, combo_step]
