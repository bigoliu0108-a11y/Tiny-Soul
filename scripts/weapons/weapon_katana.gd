class_name WeaponKatana
extends WeaponBase
## #0 武士刀（雙手）— 看破與爆發連段（對齊企劃書 5.1 / 9.2 節）

var _move_hit_fired: bool = false
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _foresight_window_timer: float = 0.0
var _foresight_consumed: bool = false
var _foresight_source_move: String = ""
var _pending_iai_followup: bool = false
var _is_charging_iai: bool = false
var _rush_targets: Array = []
var _rush_index: int = 0
var _rush_step_timer: float = 0.0


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_foresight_window_timer = 0.0
	_foresight_consumed = false
	_foresight_source_move = ""
	_pending_iai_followup = false
	_is_charging_iai = false
	_rush_targets.clear()
	_rush_index = 0
	_rush_step_timer = 0.0


func handle_input(_delta: float) -> void:
	# 居合蓄勢期間：放開重擊即拔刀斬擊
	if _is_charging_iai:
		if not Input.is_action_pressed("attack_heavy"):
			_release_iai_slash()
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
	# 1. 看破成功追擊窗（免耐力 0 消耗，真實時間 1.0s）
	if has_counter_followup("katana_foresight_cut"):
		if inp == "light":
			clear_counter_followup()
			_start_swallow_slash(true)
			return
		elif inp == "heavy" or inp == "light_heavy":
			clear_counter_followup()
			_start_spin_slash(false)
			return
	elif has_counter_followup("katana_iai"):
		if inp == "heavy" or inp == "light_heavy":
			clear_counter_followup()
			_start_spin_slash(true)
			return

	# 2. 輕+重（0.1s 緩衝）— 劍切
	if inp == "light_heavy":
		_start_foresight_cut()
		return

	# 3. 輕攻擊連段（1 → 2 → 3）
	if inp == "light":
		_start_light_attack()
		return

	# 4. 重攻擊依連段階段派生
	if inp == "heavy":
		match combo_step:
			1:
				_start_swallow_slash(false)
			2:
				_start_rush_slash()
			3:
				_start_iai_charge()
			_:
				_start_foresight_cut()


func _start_light_attack() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	combo_step = (combo_step % 3) + 1
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("light", &"katana_combo", 0.48, false)


func _start_foresight_cut() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_foresight_window_timer = 0.38
	_foresight_consumed = false
	_foresight_source_move = "foresight_cut"
	start_action("foresight_cut", &"katana_foresight_cut", 0.52, true)


func _start_swallow_slash(free_followup: bool) -> void:
	if not free_followup and not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("swallow_slash", &"katana_swallow_slash", 0.56, false)


func _start_rush_slash() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_rush_targets.clear()
	var candidates: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, data.secondary_range, 70.0, false)
	candidates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return hero.global_position.distance_squared_to(a.global_position) < hero.global_position.distance_squared_to(b.global_position)
	)
	var max_cnt: int = int(data.get_param("rush_max_targets", 5.0))
	for i in range(mini(candidates.size(), max_cnt)):
		_rush_targets.append(candidates[i])
	_rush_index = 0
	_rush_step_timer = 0.0
	_move_hit_fired = false
	var dur: float = maxf(0.36, 0.10 * float(maxi(1, _rush_targets.size())) + 0.16)
	start_action("rush_slash", &"katana_foresight_cut", dur, true)


func _start_iai_charge() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_is_charging_iai = true
	_move_dir_locked = get_hero_aim_dir()
	start_action("iai_charge", &"katana_iai_charge", 99.0, false)


func _release_iai_slash() -> void:
	_is_charging_iai = false
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_foresight_window_timer = data.get_param("iai_foresight_window", 0.30)
	_foresight_consumed = false
	_foresight_source_move = "iai_slash"
	_pending_iai_followup = false
	start_action("iai_slash", &"katana_iai_slash", 0.64, false)


func _start_spin_slash(is_big: bool) -> void:
	# 看破專屬派生技一律免耐力（0 消耗）
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	var move_key: String = "big_spin_slash" if is_big else "spin_slash"
	start_action(move_key, &"katana_big_spin", 0.62 if is_big else 0.54, false)


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	# 看破判定窗採真實時間（不乘 Engine.time_scale）
	if _foresight_window_timer > 0.0:
		_foresight_window_timer = maxf(0.0, _foresight_window_timer - unscaled_dt)

	if not is_busy:
		return

	if _is_charging_iai:
		action_velocity = Vector3.ZERO
		return

	action_elapsed += delta
	match current_move_id:
		"light":
			action_velocity = _move_dir_locked * 1.4 if action_elapsed < 0.18 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.18:
				_move_hit_fired = true
				_fire_sector_slash("light", data.primary_range, 65.0, data.get_stun_mult("default", 1.0), data.get_resonance_gain("light", 2.0), 0.0, Color(1.0, 0.35, 0.35, 0.45))

		"foresight_cut":
			var dash_dist: float = data.get_param("foresight_dash_dist", 3.0)
			action_velocity = _move_dir_locked * (dash_dist / 0.34) if action_elapsed < 0.34 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.14:
				_move_hit_fired = true
				_fire_sector_slash("foresight_cut", data.primary_range, 55.0, data.get_stun_mult("default", 1.0), data.get_resonance_gain("heavy", 5.0), 0.0, Color(1.0, 0.55, 0.25, 0.55))

		"swallow_slash":
			action_velocity = -_move_dir_locked * (2.0 / 0.32) if action_elapsed < 0.32 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.20:
				_move_hit_fired = true
				_fire_swallow_wave()

		"rush_slash":
			_tick_rush_slash(delta)

		"iai_slash":
			action_velocity = _move_dir_locked * 3.8 if action_elapsed < 0.18 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.20:
				_move_hit_fired = true
				_fire_sector_slash("iai_slash", 3.6, 100.0, data.get_stun_mult("iai_slash", 1.5), data.get_resonance_gain("heavy", 5.0), 1.5, Color(1.0, 0.2, 0.2, 0.65), "crit")

		"spin_slash", "big_spin_slash":
			var is_big: bool = current_move_id == "big_spin_slash"
			action_velocity = Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.20:
				_move_hit_fired = true
				var rng_val: float = 3.6 if is_big else 3.0
				var stun_m: float = 1.5 if is_big else 1.0
				_fire_sector_slash(current_move_id, rng_val, 180.0, stun_m, data.get_resonance_gain("heavy", 5.0), 3.0 if is_big else 1.5, Color(1.0, 0.85, 0.25, 0.65), "crit")

	if action_elapsed >= action_duration:
		var was_iai: bool = current_move_id == "iai_slash"
		finish_action()
		# 居合看破：照常打完拔刀斬擊後，再開 1.0s 真實時間追擊窗（企劃書 5.1 節）
		if was_iai and _pending_iai_followup:
			_pending_iai_followup = false
			open_counter_followup("katana_iai", data.get_param("followup_window", 1.0), true)


func _tick_rush_slash(delta: float) -> void:
	if _rush_targets.is_empty():
		action_velocity = _move_dir_locked * 8.0 if action_elapsed < 0.22 else Vector3.ZERO
		if not _move_hit_fired and action_elapsed >= 0.10:
			_move_hit_fired = true
			_fire_sector_slash("rush_slash", 3.0, 65.0, 1.0, data.get_resonance_gain("heavy", 5.0), 0.0, Color(1.0, 0.35, 0.6, 0.55))
		return

	action_velocity = Vector3.ZERO
	_rush_step_timer -= delta
	if _rush_index < _rush_targets.size() and _rush_step_timer <= 0.0:
		var target_var: Variant = _rush_targets[_rush_index]
		_rush_index += 1
		_rush_step_timer = 0.09
		if target_var != null and is_instance_valid(target_var) and target_var is Node3D:
			var target: Node3D = target_var as Node3D
			var start_p: Vector3 = hero.global_position + Vector3(0.0, 0.8, 0.0)
			var to_t := Vector3(target.global_position.x - hero.global_position.x, 0.0, target.global_position.z - hero.global_position.z)
			var dir := to_t.normalized() if to_t.length_squared() > 0.01 else _move_dir_locked
			var stop_pos := target.global_position - dir * (HERO_COLLISION_RADIUS + get_target_radius(target) + 0.35)
			stop_pos.x = clampf(stop_pos.x, -ArenaManager.ARENA_HALF_EXTENT + 0.6, ArenaManager.ARENA_HALF_EXTENT - 0.6)
			stop_pos.z = clampf(stop_pos.z, -ArenaManager.ARENA_HALF_EXTENT + 0.6, ArenaManager.ARENA_HALF_EXTENT - 0.6)
			stop_pos.y = 0.0
			hero.global_position = stop_pos
			spawn_temp_vfx_beam(start_p, target.global_position + Vector3(0.0, 0.8, 0.0), 0.35, Color(1.0, 0.3, 0.5, 0.75), 0.20)
			var dmg: float = get_hero_base_attack() * data.get_move_mult("rush_slash", 1.1)
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, 1.0, true, 0.0)
			pkt.set_source_position(hero.global_position)
			if deliver_hit(target, pkt, "穿梭斬 1.1x") > 0.0:
				hero.call("add_resonance", data.get_resonance_gain("heavy", 5.0))


func _fire_sector_slash(
	move_key: String,
	max_range: float,
	half_angle_deg: float,
	stun_mult: float,
	res_gain: float,
	kb_dist: float,
	vfx_color: Color,
	style: String = "normal"
) -> void:
	var dmg: float = get_hero_base_attack() * data.get_move_mult(move_key, 1.0)
	if half_angle_deg >= 179.0:
		spawn_temp_vfx_disc(hero.global_position, max_range, vfx_color, 0.22)
	else:
		spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, max_range + HERO_COLLISION_RADIUS, half_angle_deg, vfx_color, 0.22)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, max_range, half_angle_deg, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_mult, true, kb_dist)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s %.1fx" % [move_key, data.get_move_mult(move_key, 1.0)]) > 0.0:
			any_hit = true
	if any_hit and res_gain > 0.0:
		hero.call("add_resonance", res_gain)


func _fire_swallow_wave() -> void:
	var wave_range: float = data.secondary_range
	var end_p: Vector3 = hero.global_position + _move_dir_locked * wave_range
	spawn_temp_vfx_beam(hero.global_position + Vector3(0.0, 0.85, 0.0), end_p + Vector3(0.0, 0.85, 0.0), 0.75, Color(0.95, 0.3, 0.35, 0.75), 0.22)
	var dmg: float = get_hero_base_attack() * data.get_move_mult("swallow_slash", 0.8)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, wave_range, 24.0, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, 1.0, true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "飛燕斬 0.8x") > 0.0:
			any_hit = true
	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("heavy", 5.0))


## 看破攔截（單次判定窗最多觸發一次；GROUND_AOE 不可看破）
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if _foresight_window_timer <= 0.0 or _foresight_consumed:
		return {"handled": false}

	_foresight_consumed = true
	_foresight_window_timer = 0.0
	hero.call("add_resonance", data.get_resonance_gain("foresight", 9.0))
	interrupt_attacker(packet.attacker, "FORESIGHT")
	spawn_temp_vfx_disc(hero.global_position, 2.2, Color(1.0, 0.85, 0.2, 0.75), 0.25)

	if _foresight_source_move == "iai_slash":
		# 居合看破：保留追擊旗標，待拔刀斬打完才開啟 1.0s 真實時間大迴旋斬窗
		_pending_iai_followup = true
	else:
		open_counter_followup("katana_foresight_cut", data.get_param("followup_window", 1.0), true)

	return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "FORESIGHT"}


func get_weapon_status_text() -> String:
	if _is_charging_iai:
		return "武士刀 | 居合蓄勢中（放開右鍵拔刀）"
	if has_counter_followup("katana_iai"):
		return "武士刀 | 居合看破窗 %.2fs（右鍵免費大迴旋斬 2.2x）" % counter_followup_timer
	if has_counter_followup("katana_foresight_cut"):
		return "武士刀 | 看破追擊窗 %.2fs（左鍵飛燕 / 右鍵迴旋斬）" % counter_followup_timer
	if _foresight_window_timer > 0.0 and not _foresight_consumed:
		return "武士刀 | 看破判定中!"
	return "武士刀 | 連段 %d/3" % combo_step
