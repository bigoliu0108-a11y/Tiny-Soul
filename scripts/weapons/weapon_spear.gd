class_name WeaponSpear
extends WeaponBase
## #2 長矛 — 華爾滋控距與鋒尖節拍（對齊企劃書 5.3 / 9.2 節）

var tip_rhythm_stacks: int = 0
var tip_rhythm_timer: float = 0.0

var _move_dir_locked: Vector3 = Vector3.RIGHT
var _segment_stage: int = 0
var _is_charging_finale: bool = false


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_segment_stage = 0
	_is_charging_finale = false


func on_unequip() -> void:
	super.on_unequip()
	tip_rhythm_stacks = 0
	tip_rhythm_timer = 0.0


func _get_attack_speed_multiplier() -> float:
	# 鋒尖節拍提供微幅攻速提升（每層 +6%，滿 3 層 +18%）
	return super._get_attack_speed_multiplier() * (1.0 + float(tip_rhythm_stacks) * 0.06)


func handle_input(_delta: float) -> void:
	if _is_charging_finale:
		if not Input.is_action_pressed("attack_heavy"):
			_release_finale()
		return

	var inp: String = poll_chord_input()
	if inp.is_empty():
		return

	if is_busy:
		if is_buffer_window_open():
			buffered_input = inp
		return

	_execute_input(inp)


func _consume_buffered_input(input_type: String) -> void:
	_execute_input(input_type)


func _execute_input(inp: String) -> void:
	# 推距成功後 1.0s 窗口內按重攻 → 免費墊步矛尖突刺
	if has_counter_followup("spear_push") and (inp == "heavy" or inp == "light_heavy"):
		clear_counter_followup()
		_start_counter_lunge()
		return

	if inp == "light_heavy":
		_start_butt_sweep()
		return

	if inp == "light":
		_start_light_thrust()
		return

	if inp == "heavy":
		match combo_step:
			1:
				_start_waltz_retreat()
			2:
				_start_double_thrust()
			3:
				_start_finale_charge()
			_:
				_start_butt_sweep()


func _start_light_thrust() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	combo_step = (combo_step % 3) + 1
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("light", &"spear_light", 0.50, false)


func _start_butt_sweep() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("butt_sweep", &"spear_butt_sweep", 0.54, false)


func _start_counter_lunge() -> void:
	# 推距後免費派生（0 耐力）
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("counter_lunge", &"spear_counter_lunge", 0.54, false)


func _start_waltz_retreat() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("waltz_retreat", &"spear_waltz_retreat", 0.58, false)


func _start_double_thrust() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("double_thrust", &"spear_double_thrust", 0.92, false)


func _start_finale_charge() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_is_charging_finale = true
	_move_dir_locked = get_hero_aim_dir()
	start_action("finale_charge", &"spear_waltz_retreat", 99.0, false)


func _release_finale() -> void:
	_is_charging_finale = false
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	start_action("finale", &"spear_finale", 0.72, true)


func _tick_weapon(delta: float, _unscaled_dt: float) -> void:
	if tip_rhythm_stacks > 0:
		tip_rhythm_timer -= delta
		if tip_rhythm_timer <= 0.0:
			tip_rhythm_stacks = 0
			tip_rhythm_timer = 0.0

	if not is_busy:
		return

	if _is_charging_finale:
		# 蓄勢拉矛微後撤
		action_velocity = -_move_dir_locked * 1.2 if action_elapsed < 0.25 else Vector3.ZERO
		action_elapsed += delta
		return

	action_elapsed += delta
	match current_move_id:
		"light":
			action_velocity = Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.18:
				_segment_stage = 1
				_fire_spear_thrust("light", false, 0.0)

		"butt_sweep":
			action_velocity = -_move_dir_locked * 3.0 if action_elapsed < 0.28 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.16:
				_segment_stage = 1
				_fire_butt_sweep()

		"counter_lunge":
			action_velocity = _move_dir_locked * 4.2 if action_elapsed < 0.22 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.20:
				_segment_stage = 1
				_fire_spear_thrust("counter_lunge", false, 0.0)

		"waltz_retreat":
			action_velocity = -_move_dir_locked * (1.8 / 0.34) if action_elapsed < 0.34 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.20:
				_segment_stage = 1
				_fire_spear_thrust("waltz_retreat", false, 0.0)

		"double_thrust":
			# 三拍：0.7x 快戳 → 0.7x 快戳 → 墊步重刺穿透 1.3x
			if _segment_stage == 0 and action_elapsed >= 0.18:
				_segment_stage = 1
				hit_targets.clear()
				_fire_spear_thrust("double_fast", false, 0.0)
			elif _segment_stage == 1 and action_elapsed >= 0.42:
				_segment_stage = 2
				hit_targets.clear()
				_fire_spear_thrust("double_fast", false, 0.0)
			elif _segment_stage == 2 and action_elapsed >= 0.68:
				_segment_stage = 3
				hit_targets.clear()
				_fire_spear_thrust("double_heavy", false, 1.5)
			action_velocity = _move_dir_locked * 4.5 if (action_elapsed >= 0.52 and action_elapsed < 0.70) else Vector3.ZERO

		"finale":
			action_velocity = _move_dir_locked * 6.0 if action_elapsed < 0.28 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.24:
				_segment_stage = 1
				_fire_spear_thrust("finale", false, 1.5)

	if action_elapsed >= action_duration:
		finish_action()


## 長矛距離分段結算（3.5m 總射程：外圈 75%～100%、中圈 40%～75%、內圈 0%～40%）
func _fire_spear_thrust(move_key: String, is_pushback_skill: bool, base_kb: float) -> void:
	var max_range: float = data.primary_range   # 3.5m
	var outer_min: float = data.get_param("outer_min_ratio", 0.75)
	var mid_min: float = data.get_param("mid_min_ratio", 0.40)

	# 視覺回饋：內中圈銀白槍線 + 外圈矛尖高光（75%～100%）
	var p_start: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
	var p_outer_start: Vector3 = p_start + _move_dir_locked * (max_range * outer_min)
	var p_tip: Vector3 = p_start + _move_dir_locked * max_range
	spawn_temp_vfx_beam(p_start, p_outer_start, 0.22, Color(0.85, 0.9, 1.0, 0.50), 0.16)
	spawn_temp_vfx_beam(p_outer_start, p_tip, 0.42, Color(1.0, 0.85, 0.25, 0.85), 0.20)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, max_range, 24.0, true)
	var move_mult: float = data.get_move_mult(move_key, 1.0)
	var stacked_this_swing: bool = false
	var any_inner_reset: bool = false

	for t in hits:
		var net_dist: float = compute_net_distance(t)
		var ratio: float = clampf(net_dist / max_range, 0.0, 1.0)
		var dist_mult: float = 1.0
		var stun_mult: float = 1.0
		var res_gain: float = 0.0
		var style: String = "normal"
		var zone_label: String = "中圈 1.0x"
		var causes_stun: bool = true
		var kb: float = base_kb

		if ratio >= outer_min:
			dist_mult = data.get_param("outer_dmg_mult", 1.5)
			stun_mult = data.get_stun_mult("outer", 1.5)
			res_gain = data.get_resonance_gain("outer_base", 6.0) + float(tip_rhythm_stacks) * data.get_resonance_gain("outer_per_stack", 1.0)
			res_gain = minf(res_gain, 9.0)
			style = "crit"
			zone_label = "外圈矛尖 1.5x (%.2fm)" % net_dist
			if not stacked_this_swing:
				stacked_this_swing = true
				tip_rhythm_stacks = mini(int(data.get_param("max_tip_stacks", 3.0)), tip_rhythm_stacks + 1)
			tip_rhythm_timer = data.get_param("tip_decay_time", 4.0)
		elif ratio >= mid_min:
			dist_mult = data.get_param("mid_dmg_mult", 1.0)
			stun_mult = data.get_stun_mult("mid", 1.0)
			res_gain = data.get_resonance_gain("mid", 2.0)
			zone_label = "中圈 1.0x (%.2fm)" % net_dist
			if tip_rhythm_stacks > 0:
				tip_rhythm_timer = data.get_param("tip_decay_time", 4.0)
		else:
			dist_mult = data.get_param("inner_dmg_mult", 0.55)
			stun_mult = data.get_stun_mult("inner", 0.5)
			res_gain = data.get_resonance_gain("inner", 0.0)
			style = "weak"
			zone_label = "內圈懲罰 0.55x (%.2fm)" % net_dist
			causes_stun = false
			kb = 0.0
			if not is_pushback_skill:
				any_inner_reset = true

		var final_dmg: float = get_hero_base_attack() * move_mult * dist_mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, final_dmg, stun_mult, true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.causes_hitstun = causes_stun
		pkt.hit_style = style
		if deliver_hit(t, pkt, zone_label) > 0.0 and res_gain > 0.0:
			hero.call("add_resonance", res_gain)

	if any_inner_reset and not stacked_this_swing:
		tip_rhythm_stacks = 0
		tip_rhythm_timer = 0.0


## 柄擊拒止：強擊退 3.0m 推距技，不歸零鋒尖節拍；推至外圈開 1.0s 免費墊步突刺窗
func _fire_butt_sweep() -> void:
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, 2.6 + HERO_COLLISION_RADIUS, 85.0, Color(0.95, 0.72, 0.35, 0.55), 0.24)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, 2.6, 85.0, true)
	var dmg: float = get_hero_base_attack() * data.get_move_mult("butt_sweep", 0.6)
	var any_pushed: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, 1.0, true, 3.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "柄擊拒止 0.6x (強擊退3m)") > 0.0:
			any_pushed = true
	if any_pushed:
		hero.call("add_resonance", data.get_resonance_gain("mid", 2.0))
		open_counter_followup("spear_push", data.get_param("followup_window", 1.0), false)


func get_weapon_status_text() -> String:
	var stacks_str: String = "鋒尖節拍 %d/3" % tip_rhythm_stacks
	if tip_rhythm_stacks > 0:
		stacks_str += " (%.1fs)" % tip_rhythm_timer
	if has_counter_followup("spear_push"):
		return "長矛 | %s | 推距追擊窗 %.2fs（右鍵免費突刺）" % [stacks_str, counter_followup_timer]
	return "長矛 | %s | 連段 %d/3" % [stacks_str, combo_step]
