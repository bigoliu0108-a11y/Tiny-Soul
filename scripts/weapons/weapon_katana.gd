class_name WeaponKatana
extends WeaponBase
## #0 武士刀（雙手）— 看破與爆發連段（對齊企劃書 5.1 / 9.2 節）
## 飛梭斬（重構）：長按右鍵（重擊）收刀蓄力並於地面顯示隨時間線性拉長之指向箭頭（3.0m～10.0m），
## 鬆開後以投射物高速突進；命中敵人即進入無敵 5 連斬並落於安全落點，未命中則衝至箭頭終點停下。

var _move_hit_fired: bool = false
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _foresight_window_timer: float = 0.0
var _foresight_consumed: bool = false
var _foresight_source_move: String = ""
var _pending_iai_followup: bool = false
var _is_charging_iai: bool = false

## 飛梭斬（長按重擊蓄力指向技 → 投射物突進 → 命中無敵 5 連斬）
var _shuttle_phase: String = ""                 # "" / "charge" / "dash" / "chain"
var _shuttle_charge_time: float = 0.0
var _shuttle_target_dist: float = 3.0
var _shuttle_dist_remaining: float = 0.0
var _shuttle_dash_speed: float = 24.0
var _shuttle_prev_pos: Vector3 = Vector3.ZERO
var _shuttle_chain_targets: Array = []          # 5 連斬目標排程（長度最多 5）
var _shuttle_hit_once_ids: Dictionary = {}      # 記錄首斬／重複斬倍率區分
var _shuttle_slash_index: int = 0
var _shuttle_slash_timer: float = 0.0
var _shuttle_last_target_pos: Vector3 = Vector3.ZERO
var _shuttle_last_target_radius: float = 0.35
var _shuttle_resonance_awarded: bool = false
var _shuttle_arrow_root: Node3D = null
var _shuttle_shaft_mesh: MeshInstance3D = null
var _shuttle_head_mesh: MeshInstance3D = null
var _shuttle_arrow_mat: StandardMaterial3D = null


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_foresight_window_timer = 0.0
	_foresight_consumed = false
	_foresight_source_move = ""
	_pending_iai_followup = false
	_is_charging_iai = false
	_shuttle_phase = ""
	_shuttle_charge_time = 0.0
	_shuttle_target_dist = 3.0
	_shuttle_dist_remaining = 0.0
	_shuttle_chain_targets.clear()
	_shuttle_hit_once_ids.clear()
	_shuttle_slash_index = 0
	_shuttle_slash_timer = 0.0
	_shuttle_resonance_awarded = false
	_clear_shuttle_arrow()


func handle_input(_delta: float) -> void:
	# 1. 居合蓄勢期間：放開重擊即拔刀斬擊
	if _is_charging_iai:
		if not Input.is_action_pressed("attack_heavy"):
			_release_iai_slash()
		return

	# 2. 飛梭斬收刀蓄力期間：
	#    - 前 0.10s 若補按左鍵，無縫轉為「輕+重 劍切」（避免同時按搶拍）
	#    - 放開右鍵即鎖定方向高速射出
	if _shuttle_phase == "charge":
		if _shuttle_charge_time <= CHORD_WINDOW and Input.is_action_just_pressed("attack_light"):
			_cancel_shuttle_charge()
			_start_foresight_cut()
			return
		if not Input.is_action_pressed("attack_heavy"):
			_launch_shuttle_dash()
		return

	# 3. 飛梭斬突進或 5 連斬期間不收新指令（結尾 60% 緩衝外）
	if _shuttle_phase == "dash" or _shuttle_phase == "chain":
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

	# 4. 重攻擊依連段階段派生：
	#    - 連段 1 → 飛燕斬
	#    - 連段 3 → 居合蓄勢斬
	#    - 待機 (0) 或連段 2 → 長按右鍵收刀蓄力「飛梭斬」指向技
	if inp == "heavy":
		match combo_step:
			1:
				_start_swallow_slash(false)
			3:
				_start_iai_charge()
			_:
				_start_shuttle_charge()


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


## 開始飛梭斬收刀蓄力（長按右鍵；鬆開時才實際扣耐力並發射，方便前 0.1s 轉劍切）
func _start_shuttle_charge() -> void:
	if not bool(hero.call("can_spend_stamina", data.heavy_stamina_cost)):
		return
	combo_step = 0
	_shuttle_phase = "charge"
	_shuttle_charge_time = 0.0
	_shuttle_target_dist = data.get_param("shuttle_min_dist", 3.0)
	_move_dir_locked = get_hero_aim_dir()
	start_action("shuttle_charge", &"katana_iai_charge", 99.0, false)
	_ensure_shuttle_arrow()
	_update_shuttle_arrow(_move_dir_locked, _shuttle_target_dist, 0.0)


func _cancel_shuttle_charge() -> void:
	_shuttle_phase = ""
	_shuttle_charge_time = 0.0
	_clear_shuttle_arrow()
	finish_action()


## 鬆開右鍵：將主角以投射物模式高速朝指向箭頭方向射出
func _launch_shuttle_dash() -> void:
	_clear_shuttle_arrow()
	if not bool(hero.call("spend_stamina", data.heavy_stamina_cost)):
		_shuttle_phase = ""
		finish_action()
		return
	_move_dir_locked = get_hero_aim_dir()
	_shuttle_dash_speed = maxf(12.0, data.get_param("shuttle_dash_speed", 24.0))
	_shuttle_dist_remaining = maxf(data.get_param("shuttle_min_dist", 3.0), _shuttle_target_dist)
	_shuttle_prev_pos = hero.global_position
	_shuttle_phase = "dash"
	_shuttle_resonance_awarded = false
	var dash_dur: float = (_shuttle_dist_remaining / _shuttle_dash_speed) + 0.18
	start_action("shuttle_dash", &"katana_foresight_cut", dash_dur, true)


## 突進途中命中敵人：立即進入無敵 5 連斬狀態
func _enter_shuttle_chain(primary_target: Node3D) -> void:
	_shuttle_phase = "chain"
	is_invincible_action = true
	ignore_unit_bodies_during_action = true
	action_velocity = Vector3.ZERO
	_shuttle_chain_targets.clear()
	_shuttle_hit_once_ids.clear()
	_shuttle_slash_index = 0
	_shuttle_slash_timer = 0.0
	_shuttle_last_target_pos = primary_target.global_position
	_shuttle_last_target_radius = get_target_radius(primary_target)

	var max_slashes: int = maxi(1, int(data.get_param("rush_max_targets", 5.0)))
	var chain_radius: float = data.get_param("shuttle_chain_radius", 6.5)
	var unique_targets: Array[Node3D] = [primary_target]

	var nearby: Array[Node3D] = []
	for e in get_enemy_targets():
		if e == primary_target:
			continue
		var d: float = Vector2(e.global_position.x - primary_target.global_position.x, e.global_position.z - primary_target.global_position.z).length()
		if d <= chain_radius:
			nearby.append(e)
	nearby.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return primary_target.global_position.distance_squared_to(a.global_position) < primary_target.global_position.distance_squared_to(b.global_position)
	)
	for e in nearby:
		if unique_targets.size() >= max_slashes:
			break
		unique_targets.append(e)

	# 排滿 5 斬（周圍敵人不足 5 名時循環斬擊現有目標）
	for i in range(max_slashes):
		_shuttle_chain_targets.append(unique_targets[i % unique_targets.size()])

	current_move_id = "shuttle_chain"
	action_elapsed = 0.0
	action_duration = float(max_slashes) * 0.095 + 0.14
	if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
		hero.call("play_weapon_animation", &"katana_big_spin")
	spawn_temp_vfx_disc(primary_target.global_position, 1.8, Color(1.0, 0.85, 0.30, 0.72), 0.22)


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

	# 飛梭斬三階段專屬流程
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


func _tick_shuttle_charge(delta: float) -> void:
	action_velocity = Vector3.ZERO
	var min_d: float = data.get_param("shuttle_min_dist", 3.0)
	var max_d: float = data.get_param("shuttle_max_dist", 10.0)
	var max_t: float = maxf(0.2, data.get_param("shuttle_charge_time", 1.0))
	_shuttle_charge_time = minf(max_t, _shuttle_charge_time + delta)
	var ratio: float = clampf(_shuttle_charge_time / max_t, 0.0, 1.0)
	_shuttle_target_dist = lerpf(min_d, max_d, ratio)
	_move_dir_locked = get_hero_aim_dir()
	_update_shuttle_arrow(_move_dir_locked, _shuttle_target_dist, ratio)


func _tick_shuttle_dash(delta: float) -> void:
	action_elapsed += delta
	var curr_pos: Vector3 = hero.global_position
	var hit_enemy: Node3D = _find_enemy_on_dash_segment(_shuttle_prev_pos, curr_pos)
	if hit_enemy != null:
		spawn_temp_vfx_beam(_shuttle_prev_pos + Vector3(0.0, 0.85, 0.0), hit_enemy.global_position + Vector3(0.0, 0.85, 0.0), 0.45, Color(1.0, 0.35, 0.45, 0.80), 0.20)
		_enter_shuttle_chain(hit_enemy)
		return

	var seg_moved: float = Vector2(curr_pos.x - _shuttle_prev_pos.x, curr_pos.z - _shuttle_prev_pos.z).length()
	if seg_moved > 0.08:
		spawn_temp_vfx_beam(_shuttle_prev_pos + Vector3(0.0, 0.80, 0.0), curr_pos + Vector3(0.0, 0.80, 0.0), 0.28, Color(1.0, 0.42, 0.55, 0.55), 0.14)
	_shuttle_prev_pos = curr_pos

	# 依剩餘距離驅動投射物突進（最後一小步夾緊避免超過箭頭終點；起手首幀不誤觸上一幀貼牆狀態）
	var step_dist: float = _shuttle_dash_speed * delta
	if _shuttle_dist_remaining <= 0.0 or (action_elapsed > 0.04 and hero.is_on_wall()):
		# 未命中保底：安全停在終點，絕不卡住狀態機
		action_velocity = Vector3.ZERO
		_shuttle_phase = ""
		finish_action()
		return

	var eff_speed: float = _shuttle_dash_speed if step_dist <= _shuttle_dist_remaining else (_shuttle_dist_remaining / maxf(delta, 0.001))
	action_velocity = _move_dir_locked * eff_speed
	_shuttle_dist_remaining = maxf(0.0, _shuttle_dist_remaining - step_dist)


func _tick_shuttle_chain(delta: float) -> void:
	action_elapsed += delta
	action_velocity = Vector3.ZERO
	_shuttle_slash_timer -= delta

	if _shuttle_slash_index < _shuttle_chain_targets.size() and _shuttle_slash_timer <= 0.0:
		var target: Node3D = _pick_alive_chain_target(_shuttle_slash_index)
		_shuttle_slash_index += 1
		_shuttle_slash_timer = 0.085

		if target == null:
			_finish_shuttle_chain()
			return

		var prev_p: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
		var tgt_pos: Vector3 = target.global_position
		var tgt_r: float = get_target_radius(target)
		_shuttle_last_target_pos = tgt_pos
		_shuttle_last_target_radius = tgt_r

		# 瞬移至目標側前方進行快速連鎖斬擊
		var side_angle: float = float(_shuttle_slash_index) * 1.25
		var offset_dir := Vector3(cos(side_angle), 0.0, sin(side_angle))
		var slash_pos := _clamp_safe_hero_pos(tgt_pos + offset_dir * (HERO_COLLISION_RADIUS + tgt_r + 0.35))
		hero.global_position = slash_pos

		spawn_temp_vfx_beam(prev_p, tgt_pos + Vector3(0.0, 0.85, 0.0), 0.42, Color(1.0, 0.25, 0.48, 0.88), 0.22)
		spawn_temp_vfx_disc(tgt_pos, 1.25, Color(1.0, 0.85, 0.35, 0.55), 0.16)
		if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
			hero.call("play_weapon_animation", &"katana_big_spin" if _shuttle_slash_index == _shuttle_chain_targets.size() else &"katana_foresight_cut")

		# 首斬滿倍率、同目標重複斬擊採 repeat_ratio（0.6x）
		var tid: int = target.get_instance_id()
		var is_repeat: bool = _shuttle_hit_once_ids.has(tid)
		_shuttle_hit_once_ids[tid] = true
		var base_mult: float = data.get_move_mult("rush_slash", 1.1)
		var mult: float = base_mult * (data.get_param("shuttle_repeat_ratio", 0.6) if is_repeat else 1.0)
		var stun_m: float = 0.6 if is_repeat else 1.0
		var dmg: float = get_hero_base_attack() * mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_m, true, 0.0)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = "crit" if _shuttle_slash_index == _shuttle_chain_targets.size() else "normal"
		if target.has_method("receive_damage"):
			var dealt: float = float(target.call("receive_damage", pkt))
			if target.has_method("set_last_hit_note"):
				target.call("set_last_hit_note", "飛梭斬 %d/%d" % [_shuttle_slash_index, _shuttle_chain_targets.size()])
			if dealt > 0.0 and not _shuttle_resonance_awarded:
				_shuttle_resonance_awarded = true
				hero.call("add_resonance", data.get_resonance_gain("heavy", 5.0))

	if _shuttle_slash_index >= _shuttle_chain_targets.size() and _shuttle_slash_timer <= 0.0:
		_finish_shuttle_chain()


func _pick_alive_chain_target(idx: int) -> Node3D:
	if idx < _shuttle_chain_targets.size():
		var cand: Variant = _shuttle_chain_targets[idx]
		if cand != null and is_instance_valid(cand) and cand is Node3D:
			var n3: Node3D = cand as Node3D
			if not n3.is_queued_for_deletion() and (not n3.has_method("is_alive") or bool(n3.call("is_alive"))):
				return n3
	# 若排定目標已死，回退搜尋附近仍存活之敵人
	var chain_radius: float = data.get_param("shuttle_chain_radius", 6.5)
	var best: Node3D = null
	var best_d_sq: float = chain_radius * chain_radius
	for e in get_enemy_targets():
		var d_sq: float = _shuttle_last_target_pos.distance_squared_to(e.global_position)
		if d_sq <= best_d_sq:
			best_d_sq = d_sq
			best = e
	return best


func _finish_shuttle_chain() -> void:
	# 5 連斬結束：落於最後一名敵人沿原本衝刺方向之前方安全落點
	var landing_dist: float = HERO_COLLISION_RADIUS + _shuttle_last_target_radius + 0.85
	var safe_pos: Vector3 = _clamp_safe_hero_pos(_shuttle_last_target_pos + _move_dir_locked * landing_dist)
	hero.global_position = safe_pos
	spawn_temp_vfx_disc(safe_pos, 1.4, Color(1.0, 0.90, 0.45, 0.55), 0.20)
	_shuttle_phase = ""
	_shuttle_chain_targets.clear()
	_shuttle_hit_once_ids.clear()
	is_invincible_action = false
	finish_action()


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


## 建立／更新地面指向箭頭指示器（隨蓄力時間線性拉長 3.0m～10.0m）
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

	# 箭桿
	_shuttle_shaft_mesh = MeshInstance3D.new()
	var shaft_box := BoxMesh.new()
	shaft_box.size = Vector3(0.36, 0.04, 1.0)
	shaft_box.material = _shuttle_arrow_mat
	_shuttle_shaft_mesh.mesh = shaft_box
	_shuttle_shaft_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shuttle_arrow_root.add_child(_shuttle_shaft_mesh)

	# 箭頭三角尖端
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
		# 隨蓄力比例從紅橘漸變為金黃（滿蓄高能提示）
		var c: Color = Color(1.0, 0.35, 0.25, 0.62).lerp(Color(1.0, 0.90, 0.30, 0.85), charge_ratio)
		_shuttle_arrow_mat.albedo_color = c


func _clear_shuttle_arrow() -> void:
	if _shuttle_arrow_root != null and is_instance_valid(_shuttle_arrow_root):
		_shuttle_arrow_root.queue_free()
	_shuttle_arrow_root = null
	_shuttle_shaft_mesh = null
	_shuttle_head_mesh = null
	_shuttle_arrow_mat = null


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


## 看破攔截（單次判定窗最多觸發一次；首領 GROUND_AOE 不可看破）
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
	if _shuttle_phase == "charge":
		var max_d: float = data.get_param("shuttle_max_dist", 10.0)
		return "武士刀 | 飛梭斬收刀蓄力 %.1fm / %.1fm（放開右鍵突進）" % [_shuttle_target_dist, max_d]
	if _shuttle_phase == "dash":
		return "武士刀 | 飛梭斬高速突進中!"
	if _shuttle_phase == "chain":
		return "武士刀 | 飛梭 5 連斬 %d/%d（無敵）" % [_shuttle_slash_index, maxi(1, _shuttle_chain_targets.size())]
	if _is_charging_iai:
		return "武士刀 | 居合蓄勢中（放開右鍵拔刀）"
	if has_counter_followup("katana_iai"):
		return "武士刀 | 居合看破窗 %.2fs（右鍵免費大迴旋斬 2.2x）" % counter_followup_timer
	if has_counter_followup("katana_foresight_cut"):
		return "武士刀 | 看破追擊窗 %.2fs（左鍵飛燕 / 右鍵迴旋斬）" % counter_followup_timer
	if _foresight_window_timer > 0.0 and not _foresight_consumed:
		return "武士刀 | 看破判定中!"
	return "武士刀 | 連段 %d/3（長按右鍵：飛梭斬蓄力）" % combo_step
