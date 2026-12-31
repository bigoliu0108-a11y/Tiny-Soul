class_name WeaponSpear
extends WeaponBase
## #2 長矛 — v4 3 拍華爾滋招式變化、保齡球柄擊、3x 穿陣遊龍與 3.0s 霸體移動大風車（對齊企劃書 5.3 / 9.2 節）
## - 射程基準：spear_max_range = 4.5m（第 3 拍終結突刺 1.2x = 5.4m）
##   · 外圈（70%～100%）：1.5x 傷 / 1.5x 暈（亮金黃 Sweet Spot）
##   · 中圈（35%～70%）：1.0x 傷 / 1.0x 暈（青白標準區）
##   · 內圈（0%～35%）：保底 0.6x 傷 / 0.5x 暈 / 無硬直 / 共鳴 +0（暗灰衰減區）
## - 3 拍華爾滋循環（切離保留拍序；第 3 拍為終結強拍，0 耐無視 stamina <= 0）：
##   · 第 1 拍：快速直線穿刺（低前搖、單排貫穿、0.9x）
##   · 第 2 拍：180° 前方半月大橫掃（清側邊貼身敵、強制將內圈敵掃出至外圈、1.0x）
##   · 第 3 拍（終結拍）：1.2x 超長距離貫穿長突（5.4m、1.2x）；精準踩拍額外 +30% 傷害＋矛尖火花＋Hitstop 回饋，命中回 +25 耐
##   · 雙層 3 拍 UI：主角腳邊 1.0m 3D 節拍弧 ＋ BattleUI 底部 3 格放大節拍譜
## - 右鍵：柄擊微撤（CD 3.5s / 10 耐）＋ 保齡球碰撞效應（被擊退敵進 0.5s 撞擊狀態，沿途撞到同夥造成 0.3x 傷＋0.6s 硬直＋40% 緩速）
## - Q：疾風三連突（CD 4.5s / 15 耐；0.5s 三連刺 0.65x×3；第 3 拍強拍追加 5.5m 裂空矛氣 +0.9x 強制外圈）
## - E：遊龍突進（CD 7.5s / 15 耐；衝刺距離 3.0x = 12.0m、無視小兵碰撞體積穿陣、沿途附加 40% 緩速 2.0s；2.0s 視窗可補按至 2 段［第 3 拍 3 段］）
## - R：旋風大風車（CD 10.0s / 15 耐；持續 3.0s 霸體＋高速移動 1.35x～1.50x＋高頻切割 18 段＋4.5m 持續向外推開敵人，播 spear_whirlwind 循環動畫）

const WALTZ_CYCLE_LENGTH: int = 3

## 3 拍華爾滋拍序（0 = 第1拍穿刺 / 1 = 第2拍180°橫掃 / 2 = 第3拍終結長突；切離武器保留拍序）
var waltz_index: int = 0

## 第 3 拍精準踩拍窗（第 2 拍打完開啟，乘算 Engine.time_scale）與短暫 Hitstop
var _beat3_perfect_window: float = 0.0
var _beat3_is_perfect: bool = false
var _hitstop_active: bool = false
var _hitstop_end_usec: int = 0

## 當前招式動作狀態
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _light_beat_active: int = 0
var _segment_stage: int = 0
var _current_move_is_strong: bool = false
var _light_strong_restored: bool = false

## E 遊龍突進多段視窗（乘算 Engine.time_scale；用完最後一段或視窗過期才開始 7.5s CD）
var _e_charges_remaining: int = 0
var _e_recast_window: float = 0.0
var _e_dash_dir: Vector3 = Vector3.RIGHT

## R 旋風大風車 3.0s 高頻移動絞肉機狀態
var _r_hits_fired: int = 0
var _r_is_strong: bool = false

## 3D 腳邊 1.0m 3 拍華爾滋節拍弧節點
var _waltz_arc_root: Node3D = null
var _waltz_arc_nodes: Array[MeshInstance3D] = []
var _waltz_tip_glint: MeshInstance3D = null
var _waltz_vfx_time: float = 0.0


func _exit_tree() -> void:
	_clear_hitstop_safely()


func _process(_delta: float) -> void:
	if _hitstop_active and Time.get_ticks_usec() >= _hitstop_end_usec:
		_clear_hitstop_safely()


func on_equip() -> void:
	super.on_equip()
	_ensure_waltz_arc_visual()
	_update_waltz_arc_visual(0.0)
	emit_hud_telemetry()


func on_unequip() -> void:
	# 保留 waltz_index 防切武器洗拍；安全還原 Hitstop
	_clear_hitstop_safely()
	if _e_charges_remaining > 0 or _e_recast_window > 0.0:
		_e_charges_remaining = 0
		_e_recast_window = 0.0
		start_cooldown("e")
	_clear_waltz_arc_visual()
	super.on_unequip()


func on_rts_mode_entered() -> void:
	_clear_hitstop_safely()


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	_clear_hitstop_safely()
	_e_charges_remaining = 0
	_e_recast_window = 0.0
	_beat3_perfect_window = 0.0
	_beat3_is_perfect = false
	waltz_index = 0
	emit_hud_telemetry()


func on_dodge_started() -> void:
	_clear_hitstop_safely()
	if current_move_id == "e_dash" and _e_charges_remaining <= 0:
		start_cooldown("e")
	super.on_dodge_started()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_segment_stage = 0
	_current_move_is_strong = false
	_light_strong_restored = false
	_beat3_is_perfect = false
	_r_hits_fired = 0
	_r_is_strong = false


## 第 3 拍（waltz_index == 2）為每輪終結強拍
func is_current_beat_strong() -> bool:
	return waltz_index == 2


func is_beat3_perfect_ready() -> bool:
	return waltz_index == 2 and _beat3_perfect_window > 0.0


## R 旋風大風車 3.0s 期間霸體＋免疫擊退（方案 A：移動控場絞肉機）
func has_super_armor() -> bool:
	return is_busy and current_move_id == "r_whirlwind"


func is_knockback_immune_active() -> bool:
	return is_busy and current_move_id == "r_whirlwind"


func can_cancel_for_dodge() -> bool:
	if super.can_cancel_for_dodge():
		return true
	return current_move_id in ["q_flurry", "r_whirlwind"]


func is_action_blocking_movement() -> bool:
	if is_busy and current_move_id == "r_whirlwind":
		return false
	return is_busy


func get_move_speed_multiplier() -> float:
	if is_busy and current_move_id == "r_whirlwind":
		var base_r_spd: float = data.get_param("r_move_speed_mult", 1.35)
		var bonus: float = data.get_param("r_strong_speed_bonus", 0.15) if _r_is_strong else 0.0
		return base_r_spd + bonus
	return 1.0


func fill_weapon_resource() -> void:
	# 木頭人模式一鍵滿資源：直接跳至第 3 拍精準踩拍終結窗
	waltz_index = 2
	_beat3_perfect_window = data.get_param("beat3_perfect_window", 0.90)
	emit_hud_telemetry()


func _consume_waltz_beat() -> Dictionary:
	var beat_idx: int = waltz_index
	var strong: bool = (beat_idx == 2)
	var perfect_beat3: bool = strong and (_beat3_perfect_window > 0.0)
	waltz_index = (waltz_index + 1) % WALTZ_CYCLE_LENGTH
	if beat_idx == 1:
		# 第 2 拍施放後開啟第 3 拍精準踩拍窗口
		_beat3_perfect_window = data.get_param("beat3_perfect_window", 0.90)
	else:
		_beat3_perfect_window = 0.0
	emit_hud_telemetry()
	return {"beat": beat_idx, "strong": strong, "perfect": perfect_beat3}


func _try_pay_stamina_for_beat(slot: String, default_cost: float, is_strong: bool) -> bool:
	if is_strong:
		var bonus_stam: float = data.get_param("strong_beat_stamina_restore", 20.0)
		if bonus_stam > 0.0 and is_instance_valid(hero) and hero.has_method("restore_stamina"):
			hero.call("restore_stamina", bonus_stam)
		return true
	var cost: float = data.get_skill_stamina(slot, default_cost)
	return bool(hero.call("spend_stamina", cost))


func _trigger_hitstop(duration: float) -> void:
	if duration <= 0.0 or not is_instance_valid(hero):
		return
	if hero.get("is_rts_mode") == true:
		return
	_hitstop_active = true
	_hitstop_end_usec = Time.get_ticks_usec() + int(duration * 1000000.0)
	Engine.time_scale = 0.14


func _clear_hitstop_safely() -> void:
	if _hitstop_active:
		_hitstop_active = false
		_hitstop_end_usec = 0
		if is_instance_valid(hero) and hero.get("is_rts_mode") == true:
			Engine.time_scale = 0.1
		else:
			Engine.time_scale = ArenaManager.debug_time_scale


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. 右鍵 / Q / E / R：左鍵任意時刻可取消後搖
	if bool(inp["rmb_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_rmb_butt_sweep()
		elif is_buffer_window_open():
			buffered_input = "rmb"
		return

	if bool(inp["q_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_q_flurry()
		elif is_buffer_window_open():
			buffered_input = "q"
		return

	if bool(inp["e_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_e_dragon_dash()
		elif is_buffer_window_open():
			buffered_input = "e"
		return

	if bool(inp["r_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_r_whirlwind()
		elif is_buffer_window_open():
			buffered_input = "r"
		return

	# 2. 左鍵 3 拍華爾滋招式變化（第 1 拍快刺 → 第 2 拍 180° 橫掃 → 第 3 拍 1.2x 超長貫穿終結突）
	if bool(inp["light_just"]):
		if not is_busy:
			_try_start_light_waltz()
		elif is_buffer_window_open():
			buffered_input = "light"


func _consume_buffered_input(input_type: String) -> void:
	match input_type:
		"light":
			_try_start_light_waltz()
		"rmb":
			_try_start_rmb_butt_sweep()
		"q":
			_try_start_q_flurry()
		"e":
			_try_start_e_dragon_dash()
		"r":
			_try_start_r_whirlwind()


## 左鍵：3 拍華爾滋循環（Beat 0 快刺 / Beat 1 180°半月大橫掃 / Beat 2 1.2x 超長貫穿終結拍）
func _try_start_light_waltz() -> void:
	var strong: bool = is_current_beat_strong()
	if not _try_pay_stamina_for_beat("light", 7.5, strong):
		return
	var beat_info: Dictionary = _consume_waltz_beat()
	_light_beat_active = int(beat_info["beat"])
	_current_move_is_strong = bool(beat_info["strong"])
	_beat3_is_perfect = bool(beat_info["perfect"])
	_light_strong_restored = false
	combo_step = _light_beat_active + 1
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0

	var anim_name: StringName = &"spear_light"
	var move_id: String = "light_1"
	var dur: float = data.get_duration("light_1", 0.36)
	if _light_beat_active == 1:
		anim_name = &"spear_butt_sweep"
		move_id = "light_2"
		dur = data.get_duration("light_2", 0.44)
	elif _light_beat_active == 2:
		anim_name = &"spear_finale"
		move_id = "light_3"
		dur = data.get_duration("light_3", 0.54)
	start_action(move_id, anim_name, dur, false, true)


## 右鍵：柄擊微撤（CD 3.5s / 10 耐）＋ 保齡球碰撞效應（0.5s 擊飛沿途撞人 0.3x＋0.6s 硬直＋40% 緩速）
func _try_start_rmb_butt_sweep() -> void:
	if is_skill_on_cooldown("rmb"):
		return
	var strong: bool = is_current_beat_strong()
	if not _try_pay_stamina_for_beat("rmb", 10.0, strong):
		return

	if is_busy:
		cancel_current_action_for_override()

	_consume_waltz_beat()
	start_cooldown("rmb")
	combo_step = 0
	_current_move_is_strong = strong
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	var dur: float = data.get_duration("rmb_sweep", 0.46) + (0.34 if strong else 0.0)
	start_action("rmb_sweep", &"spear_butt_sweep", dur, false, false)


## Q：疾風三連突（CD 4.5s / 15 耐；0.5s 極速 3 連刺；第 3 拍強拍自動揮出貫穿 5.5m 裂空矛氣）
func _try_start_q_flurry() -> void:
	if is_skill_on_cooldown("q"):
		return
	var strong: bool = is_current_beat_strong()
	if not _try_pay_stamina_for_beat("q", 15.0, strong):
		return

	if is_busy:
		cancel_current_action_for_override()

	_consume_waltz_beat()
	start_cooldown("q")
	combo_step = 0
	_current_move_is_strong = strong
	_move_dir_locked = get_hero_aim_dir()
	_segment_stage = 0
	var dur: float = data.get_duration("q_flurry", 0.50) + (0.24 if strong else 0.0)
	start_action("q_flurry", &"spear_double_thrust", dur, false, false)


## E：遊龍突進（CD 7.5s / 15 耐；衝刺距離 3.0x = 12.0m、無視小兵碰撞穿陣、沿途附加 40% 緩速 2.0s）
func _try_start_e_dragon_dash() -> void:
	var is_recast: bool = _e_charges_remaining > 0 and _e_recast_window > 0.0
	if not is_recast:
		if is_skill_on_cooldown("e"):
			return
		var strong: bool = is_current_beat_strong()
		if not _try_pay_stamina_for_beat("e", 15.0, strong):
			return
		if is_busy:
			cancel_current_action_for_override()
		_consume_waltz_beat()
		_e_charges_remaining = 2 if strong else 1
		_current_move_is_strong = strong
		if strong and is_instance_valid(hero):
			GameEvents.counter_triggered.emit("★強拍遊龍 (3段穿陣!)", hero.global_position + Vector3(0.0, 2.35, 0.0))
	else:
		if is_busy:
			cancel_current_action_for_override()
		_e_charges_remaining -= 1
		_e_recast_window = 0.0

	combo_step = 0
	# 一律朝向滑鼠／準星世界座標方向（不再吃 WASD）；若與主角重疊則 fallback 至主角目前面朝方向
	var aim_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var to_cursor := Vector3(aim_pt.x - hero.global_position.x, 0.0, aim_pt.z - hero.global_position.z)
	if to_cursor.length_squared() > 0.04:
		_e_dash_dir = to_cursor.normalized()
	else:
		_e_dash_dir = get_hero_aim_dir()
	_move_dir_locked = _e_dash_dir
	_segment_stage = 0

	var dur: float = data.get_duration("e_dash", 0.42)
	start_action("e_dash", &"spear_counter_lunge", dur, true, false)
	is_invincible_action = true
	emit_hud_telemetry()


## R：旋風大風車（方案 A 移動控場絞肉機：3.0s 霸體＋高速移動＋18 段高頻切割＋4.5m 持續向外推開）
func _try_start_r_whirlwind() -> void:
	if is_skill_on_cooldown("r"):
		return
	var strong: bool = is_current_beat_strong()
	if not _try_pay_stamina_for_beat("r", 15.0, strong):
		return

	if is_busy:
		cancel_current_action_for_override()

	_consume_waltz_beat()
	start_cooldown("r")
	combo_step = 0
	_current_move_is_strong = strong
	_r_is_strong = strong
	_r_hits_fired = 0
	_segment_stage = 0
	_move_dir_locked = get_hero_aim_dir()

	var spin_dur: float = data.get_duration("r_whirlwind", 3.00)
	var total_dur: float = spin_dur + (0.28 if strong else 0.0)
	start_action("r_whirlwind", &"spear_whirlwind", total_dur, false, false)
	if is_instance_valid(hero):
		var msg: String = "★強拍大風車 (3s 霸體高速!)" if strong else "旋風大風車 (3s 霸體控場!)"
		GameEvents.counter_triggered.emit(msg, hero.global_position + Vector3(0.0, 2.35, 0.0))


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	# 0. 短暫真實時間 Hitstop 還原（僅 ARPG 生效，不影響 RTS 0.1x）
	if _hitstop_active and Time.get_ticks_usec() >= _hitstop_end_usec:
		_clear_hitstop_safely()

	# 1. 更新腳邊 1.0m 3 拍 3D 節拍弧
	_update_waltz_arc_visual(unscaled_dt)

	# 2. 第 3 拍精準踩拍窗倒數（乘算 Engine.time_scale）
	if _beat3_perfect_window > 0.0 and (not is_busy or current_move_id != "light_2"):
		_beat3_perfect_window = maxf(0.0, _beat3_perfect_window - delta)

	# 3. E 遊龍突進 2.0s 補按視窗倒數（乘算 Engine.time_scale）
	if _e_recast_window > 0.0 and (not is_busy or current_move_id != "e_dash"):
		_e_recast_window = maxf(0.0, _e_recast_window - delta)
		if _e_recast_window <= 0.0:
			_e_charges_remaining = 0
			start_cooldown("e")
			emit_hud_telemetry()

	if not is_busy:
		return

	action_elapsed += delta
	match current_move_id:
		"light_1":
			# 第 1 拍：低前搖快速直線穿刺
			action_velocity = _move_dir_locked * 1.2 if action_elapsed < 0.10 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.09:
				_segment_stage = 1
				var mult_val: float = data.get_move_mult("light_1", 0.9)
				var res: Dictionary = _fire_spear_thrust(mult_val, false, 0.0, "第1拍快刺", data.primary_range, 1.0)
				if bool(res["any_non_inner"]):
					hero.call("add_resonance", data.get_resonance_gain("light", 2.0))

		"light_2":
			# 第 2 拍：180° 前方半月大橫掃（清側邊貼身敵、強制將內圈敵掃出外圈）
			action_velocity = _move_dir_locked * 1.5 if action_elapsed < 0.14 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.14:
				_segment_stage = 1
				var res2: Dictionary = _fire_beat2_crescent_sweep()
				if bool(res2["any_non_inner"]):
					hero.call("add_resonance", data.get_resonance_gain("light", 2.0))

		"light_3":
			# 第 3 拍（終結拍）：1.2x 超長距離貫穿長突（5.4m）；精準踩拍 +30% 傷＋火花＋Hitstop
			action_velocity = _move_dir_locked * 4.4 if action_elapsed < 0.18 else Vector3.ZERO
			if _segment_stage == 0 and action_elapsed >= 0.16:
				_segment_stage = 1
				var range3: float = data.primary_range * data.get_param("beat3_range_mult", 1.2)  # 5.4m
				var bonus_mult: float = (1.0 + data.get_param("beat3_perfect_dmg_bonus", 0.30)) if _beat3_is_perfect else 1.0
				var mult3: float = data.get_move_mult("light_3", 1.2)
				var lbl3: String = "★精準終結長突" if _beat3_is_perfect else "第3拍終結長突"
				var res3: Dictionary = _fire_spear_thrust(mult3, false, 1.6, lbl3, range3, bonus_mult)
				if _beat3_is_perfect:
					_spawn_beat3_perfect_sparks(range3)
				if bool(res3["any_non_inner"]):
					hero.call("add_resonance", data.get_resonance_gain("light", 2.0))
				if bool(res3["any_hit"]):
					if _beat3_is_perfect:
						CombatJuice.trigger_perfect_mechanic("STRONG_BEAT", hero.global_position + get_hero_aim_dir() * 1.15 + Vector3(0.0, 1.2, 0.0), hero, null)
						GameEvents.counter_triggered.emit("★精準終結 +30%!", hero.global_position + Vector3(0.0, 2.45, 0.0))
						_trigger_hitstop(data.get_param("beat3_hitstop_duration", 0.055))
					if not _light_strong_restored:
						_light_strong_restored = true
						var stam_back: float = data.get_param("strong_light_stamina_restore", 25.0)
						hero.call("restore_stamina", stam_back)

		"rmb_sweep":
			var sweep_dur: float = data.get_duration("rmb_sweep", 0.46)
			if _segment_stage == 0:
				var retreat_d: float = data.get_param("rmb_retreat_dist", 1.0)
				action_velocity = -_move_dir_locked * (retreat_d / 0.24) if (action_elapsed >= 0.12 and action_elapsed < 0.36) else Vector3.ZERO
				if action_elapsed >= 0.12:
					_segment_stage = 1
					_fire_rmb_bowling_sweep()
			elif _segment_stage == 1 and _current_move_is_strong:
				var retreat_d: float = data.get_param("rmb_retreat_dist", 1.0)
				if action_elapsed < 0.36:
					action_velocity = -_move_dir_locked * (retreat_d / 0.24)
				elif action_elapsed < sweep_dur + 0.14:
					_move_dir_locked = get_hero_aim_dir()
					action_velocity = _move_dir_locked * 4.5
					if current_anim != &"spear_counter_lunge":
						current_anim = &"spear_counter_lunge"
						if hero.has_method("play_weapon_animation"):
							hero.call("play_weapon_animation", &"spear_counter_lunge")
				else:
					action_velocity = Vector3.ZERO
					_segment_stage = 2
					hit_targets.clear()
					var bonus_mult: float = data.get_move_mult("butt_strong_thrust", 1.0)
					_fire_spear_thrust(bonus_mult, true, 1.5, "★強拍補刺", data.primary_range, 1.0)
			else:
				action_velocity = Vector3.ZERO

		"q_flurry":
			action_velocity = _move_dir_locked * 1.4 if action_elapsed < 0.42 else Vector3.ZERO
			var hit_mult: float = data.get_move_mult("q_flurry_hit", 0.65)
			if _segment_stage == 0 and action_elapsed >= 0.10:
				_segment_stage = 1
				hit_targets.clear()
				_fire_spear_thrust(hit_mult, false, 0.0, "疾風突1", data.primary_range, 1.0)
				hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))
			elif _segment_stage == 1 and action_elapsed >= 0.25:
				_segment_stage = 2
				hit_targets.clear()
				_move_dir_locked = get_hero_aim_dir()
				_fire_spear_thrust(hit_mult, false, 0.0, "疾風突2", data.primary_range, 1.0)
			elif _segment_stage == 2 and action_elapsed >= 0.40:
				_segment_stage = 3
				hit_targets.clear()
				_move_dir_locked = get_hero_aim_dir()
				_fire_spear_thrust(hit_mult, false, 0.0, "疾風突3", data.primary_range, 1.0)
			elif _segment_stage == 3 and _current_move_is_strong and action_elapsed >= 0.54:
				_segment_stage = 4
				hit_targets.clear()
				_move_dir_locked = get_hero_aim_dir()
				current_anim = &"spear_finale"
				if hero.has_method("play_weapon_animation"):
					hero.call("play_weapon_animation", &"spear_finale")
				_fire_q_wind_wave()

		"e_dash":
			var dash_dist: float = data.get_param("e_dash_dist", 12.0)
			var dash_spd: float = dash_dist / maxf(0.12, action_duration)
			action_velocity = _e_dash_dir * dash_spd
			_tick_e_dragon_dash_hits()
			if _segment_stage == 0:
				_segment_stage = 1
				hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))
				spawn_temp_vfx_beam(
					hero.global_position + Vector3(0.0, 0.85, 0.0),
					hero.global_position + _e_dash_dir * minf(dash_dist, 12.0) + Vector3(0.0, 0.85, 0.0),
					0.52,
					Color(1.0, 0.88, 0.30, 0.78) if _current_move_is_strong else Color(0.45, 0.92, 1.0, 0.72),
					0.30
				)

		"r_whirlwind":
			var spin_dur: float = data.get_duration("r_whirlwind", 3.00)
			var total_ticks: int = maxi(1, int(data.get_param("r_whirlwind_hits", 18.0)))
			var tick_interval: float = spin_dur / float(total_ticks)
			if _r_hits_fired < total_ticks and action_elapsed >= float(_r_hits_fired) * tick_interval + 0.04:
				_r_hits_fired += 1
				hit_targets.clear()
				_fire_r_whirlwind_tick(_r_hits_fired == 1)
			elif _r_is_strong and _segment_stage == 0 and action_elapsed >= spin_dur + 0.08:
				_segment_stage = 1
				hit_targets.clear()
				_move_dir_locked = get_hero_aim_dir()
				current_anim = &"spear_finale"
				if hero.has_method("play_weapon_animation"):
					hero.call("play_weapon_animation", &"spear_finale")
				var fin_mult: float = data.get_move_mult("r_strong_thrust", 1.0)
				_fire_spear_thrust(fin_mult, true, 2.0, "★強拍穿透補刺", data.primary_range * 1.2, 1.0)

	if action_elapsed >= action_duration:
		var finished_move: String = current_move_id
		finish_action()
		if finished_move == "e_dash":
			if _e_charges_remaining > 0:
				_e_recast_window = data.get_param("e_recast_window", 2.0)
			else:
				start_cooldown("e")
			emit_hud_telemetry()


## 三圈長矛直線穿刺（外圈 70%～100% 1.5x / 中圈 35%～70% 1.0x / 內圈 0%～35% 保底 0.6x）
func _fire_spear_thrust(
	move_mult: float,
	force_outer: bool,
	base_kb: float,
	move_label: String,
	max_range: float,
	extra_dmg_mult: float = 1.0
) -> Dictionary:
	var outer_min: float = data.get_param("outer_min_ratio", 0.70)
	var mid_min: float = data.get_param("mid_min_ratio", 0.35)

	# 三圈明確分色視覺槍芒（暗灰內圈 / 青白中圈 / 亮金外圈）
	var p0: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
	var p_mid: Vector3 = p0 + _move_dir_locked * (max_range * mid_min)
	var p_out: Vector3 = p0 + _move_dir_locked * (max_range * outer_min)
	var p_tip: Vector3 = p0 + _move_dir_locked * max_range

	if force_outer:
		spawn_temp_vfx_beam(p0, p_tip, 0.50, Color(1.0, 0.90, 0.28, 0.94), 0.22)
		spawn_temp_vfx_disc(hero.global_position + _move_dir_locked * max_range, 0.90, Color(1.0, 0.92, 0.35, 0.80), 0.22)
	else:
		spawn_temp_vfx_beam(p0, p_mid, 0.16, Color(0.56, 0.54, 0.58, 0.42), 0.14)
		spawn_temp_vfx_beam(p_mid, p_out, 0.26, Color(0.62, 0.90, 1.0, 0.72), 0.17)
		spawn_temp_vfx_beam(p_out, p_tip, 0.52 if extra_dmg_mult > 1.05 else 0.46, Color(1.0, 0.88, 0.24, 0.95), 0.24)
		spawn_temp_vfx_disc(hero.global_position + _move_dir_locked * (max_range * 0.86), 0.65 if extra_dmg_mult > 1.05 else 0.50, Color(1.0, 0.90, 0.28, 0.65), 0.20)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, max_range, 24.0, true)
	var any_hit: bool = false
	var any_non_inner: bool = false

	for t in hits:
		var net_dist: float = compute_net_distance(t)
		var ratio: float = clampf(net_dist / maxf(0.1, max_range), 0.0, 1.0)
		var dist_mult: float = 1.0
		var stun_mult: float = 1.0
		var style: String = "normal"
		var zone_tag: String = "中圈"
		var causes_stun: bool = true
		var kb: float = base_kb

		if force_outer or ratio >= outer_min:
			dist_mult = data.get_param("outer_dmg_mult", 1.5)
			stun_mult = data.get_stun_mult("outer", 1.5)
			style = "crit"
			zone_tag = "外圈矛尖 1.5x"
			any_non_inner = true
		elif ratio >= mid_min:
			dist_mult = data.get_param("mid_dmg_mult", 1.0)
			stun_mult = data.get_stun_mult("mid", 1.0)
			style = "crit" if extra_dmg_mult > 1.05 else "normal"
			zone_tag = "中圈 1.0x"
			any_non_inner = true
		else:
			dist_mult = data.get_param("inner_dmg_mult", 0.60)
			stun_mult = data.get_stun_mult("inner", 0.5)
			style = "weak"
			zone_tag = "內圈保底 0.6x"
			causes_stun = false
			kb = 0.0

		var final_dmg: float = get_hero_base_attack() * move_mult * dist_mult * extra_dmg_mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, final_dmg, stun_mult, true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.causes_hitstun = causes_stun
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s [%s %.2fm]" % [move_label, zone_tag, net_dist]) > 0.0:
			any_hit = true

	return {"any_hit": any_hit, "any_non_inner": any_non_inner}


## 第 2 拍：180° 前方半月大橫掃（清側邊貼身敵、強制將內圈敵人掃出內圈）
func _fire_beat2_crescent_sweep() -> Dictionary:
	var sweep_range: float = data.get_param("beat2_sweep_range", 3.8)
	var outer_min: float = data.get_param("outer_min_ratio", 0.70)
	var mid_min: float = data.get_param("mid_min_ratio", 0.35)
	var inner_kb: float = data.get_param("beat2_inner_knockback", 2.8)
	var base_mult: float = data.get_move_mult("light_2", 1.0)

	# 180° 半月雙層弧光（外沿亮金＋中層青白）
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, sweep_range + HERO_COLLISION_RADIUS, 90.0, Color(1.0, 0.90, 0.34, 0.52), 0.22)
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, sweep_range * outer_min + HERO_COLLISION_RADIUS, 90.0, Color(0.58, 0.92, 1.0, 0.42), 0.18)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, sweep_range, 90.0, true)
	var any_hit: bool = false
	var any_non_inner: bool = false

	for t in hits:
		var net_dist: float = compute_net_distance(t)
		var ratio: float = clampf(net_dist / maxf(0.1, sweep_range), 0.0, 1.0)
		var dist_mult: float = 1.0
		var stun_mult: float = 1.0
		var kb: float = 1.0
		var style: String = "normal"
		var zone_tag: String = "中圈"

		if ratio >= outer_min:
			dist_mult = data.get_param("outer_dmg_mult", 1.5)
			stun_mult = data.get_stun_mult("outer", 1.5)
			style = "crit"
			zone_tag = "外圈 1.5x"
			any_non_inner = true
		elif ratio >= mid_min:
			dist_mult = data.get_param("mid_dmg_mult", 1.0)
			stun_mult = data.get_stun_mult("mid", 1.0)
			kb = 1.4
			any_non_inner = true
		else:
			# 第 2 拍半月橫掃核心特色：強制把貼身內圈敵人掃出內圈！
			dist_mult = data.get_param("inner_dmg_mult", 0.60)
			stun_mult = data.get_stun_mult("inner", 0.5)
			kb = inner_kb
			style = "weak"
			zone_tag = "內圈掃出"

		var final_dmg: float = get_hero_base_attack() * base_mult * dist_mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, final_dmg, stun_mult, true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		if deliver_hit(t, pkt, "第2拍半月掃 [%s %.2fm]" % [zone_tag, net_dist]) > 0.0:
			any_hit = true

	return {"any_hit": any_hit, "any_non_inner": any_non_inner}


## 第 3 拍精準踩拍矛尖火花視覺特效
func _spawn_beat3_perfect_sparks(range3: float) -> void:
	if not is_instance_valid(hero):
		return
	var tip_pos: Vector3 = hero.global_position + _move_dir_locked * range3
	spawn_temp_vfx_disc(tip_pos, 1.35, Color(1.0, 0.96, 0.45, 0.92), 0.28)
	var right := Vector3(-_move_dir_locked.z, 0.0, _move_dir_locked.x).normalized()
	for ang_deg in [-55.0, -25.0, 25.0, 55.0]:
		var spark_dir: Vector3 = (_move_dir_locked * cos(deg_to_rad(ang_deg)) + right * sin(deg_to_rad(ang_deg))).normalized()
		var p_a: Vector3 = tip_pos + Vector3(0.0, 0.85, 0.0)
		var p_b: Vector3 = p_a + spark_dir * 1.35
		spawn_temp_vfx_beam(p_a, p_b, 0.22, Color(1.0, 0.95, 0.35, 0.95), 0.22)


## 右鍵柄擊微撤＋「保齡球碰撞效應」（0.5s 擊飛撞擊同夥造成 0.3x 傷＋0.6s 硬直＋40% 緩速）
func _fire_rmb_bowling_sweep() -> void:
	var sweep_range: float = 3.2
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, sweep_range + HERO_COLLISION_RADIUS, 85.0, Color(1.0, 0.80, 0.32, 0.68), 0.24)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, sweep_range, 85.0, true)
	var dmg: float = get_hero_base_attack() * data.get_move_mult("butt_sweep", 0.8)
	var kb: float = data.get_param("rmb_knockback_dist", 3.6)
	var bowl_dur: float = data.get_param("rmb_bowling_duration", 0.5)
	var bowl_dmg: float = get_hero_base_attack() * data.get_move_mult("butt_bowling_collision", 0.3)
	var bowl_stagger: float = data.get_param("rmb_bowling_stagger", 0.6)
	var bowl_slow: float = data.get_param("rmb_bowling_slow_duration", 2.0)

	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, 1.0, true, kb)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "柄擊保齡球 0.8x (擊飛%.1fm)" % kb) > 0.0:
			var launch_dir := Vector3(t.global_position.x - hero.global_position.x, 0.0, t.global_position.z - hero.global_position.z)
			if launch_dir.length_squared() <= 0.0001:
				launch_dir = _move_dir_locked
			if t.has_method("start_bowling_knockback"):
				t.call("start_bowling_knockback", hero, launch_dir.normalized(), kb, bowl_dur, bowl_dmg, bowl_stagger, bowl_slow)

	hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))


## Q 強拍裂空矛氣（貫穿直線，強制外圈矛尖 1.5x 傷害與 1.5x 暈眩）
func _fire_q_wind_wave() -> void:
	var wave_range: float = data.get_param("q_wave_range", 5.5)
	var p0: Vector3 = hero.global_position + Vector3(0.0, 0.90, 0.0)
	var p1: Vector3 = p0 + _move_dir_locked * wave_range
	spawn_temp_vfx_beam(p0, p1, 0.68, Color(1.0, 0.92, 0.32, 0.92), 0.28)
	spawn_temp_vfx_disc(hero.global_position + _move_dir_locked * wave_range, 1.15, Color(1.0, 0.94, 0.42, 0.70), 0.24)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, wave_range, 20.0, true)
	var dmg: float = get_hero_base_attack() * data.get_move_mult("q_wind_wave", 0.9) * data.get_param("outer_dmg_mult", 1.5)
	var stun_m: float = data.get_stun_mult("outer", 1.5)
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, stun_m, true, 1.2)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = "crit"
		deliver_hit(t, pkt, "★裂空矛氣 0.9x×1.5x")


## E 遊龍突進沿途碰撞結算（3x 距離 12m 無視小兵體積穿陣 ＋ 40% 緩速 2.0s）
func _tick_e_dragon_dash_hits() -> void:
	var dmg: float = get_hero_base_attack() * data.get_move_mult("e_dragon_dash", 0.9)
	var slow_dur: float = data.get_param("e_slow_duration", 2.0)
	var hit_radius: float = 1.75
	for e in get_enemy_targets():
		if hit_targets.has(e):
			continue
		var d: float = Vector2(e.global_position.x - hero.global_position.x, e.global_position.z - hero.global_position.z).length()
		if d <= hit_radius + get_target_radius(e):
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, 1.0, true, 0.8)
			pkt.set_source_position(hero.global_position)
			pkt.hit_style = "crit" if _current_move_is_strong else "normal"
			pkt.statuses_to_apply.append({"id": "slow_40", "duration": slow_dur, "intensity": 1.0})
			deliver_hit(e, pkt, "遊龍穿陣 0.9x (緩速40%)")


## R 旋風大風車單段結算（3.0s 18 段高頻切割 ＋ 4.5m 內持續向外推開至外圈甜蜜點）
func _fire_r_whirlwind_tick(is_first_tick: bool) -> void:
	var radius: float = data.get_param("r_whirlwind_radius", data.primary_range)  # 4.5m
	var outer_min: float = data.get_param("outer_min_ratio", 0.70)
	var mid_min: float = data.get_param("mid_min_ratio", 0.35)
	var tick_mult: float = data.get_move_mult("r_whirlwind_tick", 0.30)
	var push_kb: float = data.get_param("r_whirlwind_push_kb", 2.6)

	var ring_col: Color = Color(1.0, 0.90, 0.30, 0.62) if _r_is_strong else Color(0.55, 0.94, 1.0, 0.56)
	spawn_temp_vfx_disc(hero.global_position, radius, ring_col, 0.16)
	spawn_temp_vfx_disc(hero.global_position, radius * outer_min, Color(0.75, 0.95, 1.0, 0.28), 0.14)

	if is_first_tick:
		hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))

	for e in get_enemy_targets():
		var net_dist: float = compute_net_distance(e)
		if net_dist > radius:
			continue
		var ratio: float = clampf(net_dist / maxf(0.1, radius), 0.0, 1.0)
		var dist_mult: float = 1.0
		var stun_mult: float = 1.0
		var kb: float = push_kb * 0.32
		var style: String = "normal"

		if ratio >= outer_min:
			dist_mult = data.get_param("outer_dmg_mult", 1.5)
			stun_mult = data.get_stun_mult("outer", 1.5)
			kb = push_kb * 0.30
			style = "crit"
		elif ratio >= mid_min:
			dist_mult = data.get_param("mid_dmg_mult", 1.0)
			stun_mult = data.get_stun_mult("mid", 1.0)
			kb = push_kb * 0.70
		else:
			dist_mult = data.get_param("inner_dmg_mult", 0.60)
			stun_mult = data.get_stun_mult("inner", 0.5)
			kb = push_kb
			style = "weak"

		var final_dmg: float = get_hero_base_attack() * tick_mult * dist_mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, final_dmg, stun_mult, true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		deliver_hit(e, pkt, "旋風絞肉 #%d" % _r_hits_fired)


## === 3D 腳邊 1.0m 3 拍華爾滋近身節拍弧 ===
func _ensure_waltz_arc_visual() -> void:
	if is_instance_valid(_waltz_arc_root) or not is_instance_valid(hero) or hero.get_parent() == null:
		return
	_waltz_arc_root = Node3D.new()
	_waltz_arc_root.name = "SpearWaltzArc"
	hero.get_parent().add_child(_waltz_arc_root)

	_waltz_arc_nodes.clear()
	for _i in range(WALTZ_CYCLE_LENGTH):
		var orb := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.16
		cyl.bottom_radius = 0.16
		cyl.height = 0.05
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.85, 0.90, 1.0, 0.75)
		cyl.material = mat
		orb.mesh = cyl
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_waltz_arc_root.add_child(orb)
		_waltz_arc_nodes.append(orb)

	# 第 3 拍（終結拍）就緒時的金色矛尖火花指示點
	_waltz_tip_glint = MeshInstance3D.new()
	var glint_mesh := SphereMesh.new()
	glint_mesh.radius = 0.16
	glint_mesh.height = 0.32
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(1.0, 0.95, 0.30, 0.95)
	glint_mesh.material = gmat
	_waltz_tip_glint.mesh = glint_mesh
	_waltz_tip_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_waltz_arc_root.add_child(_waltz_tip_glint)


func _update_waltz_arc_visual(unscaled_dt: float) -> void:
	if not is_instance_valid(hero):
		return
	if not is_instance_valid(_waltz_arc_root):
		_ensure_waltz_arc_visual()
	if not is_instance_valid(_waltz_arc_root):
		return

	_waltz_vfx_time += maxf(0.0, unscaled_dt)
	_waltz_arc_root.global_position = Vector3(hero.global_position.x, 0.0, hero.global_position.z)

	var aim: Vector3 = get_hero_aim_dir()
	var base_ang: float = atan2(aim.z, aim.x)
	var arc_radius: float = 1.0
	var pulse: float = 0.5 + 0.5 * sin(_waltz_vfx_time * 10.0)
	var perfect_now: bool = is_beat3_perfect_ready()

	for i in range(mini(WALTZ_CYCLE_LENGTH, _waltz_arc_nodes.size())):
		var node: MeshInstance3D = _waltz_arc_nodes[i]
		if not is_instance_valid(node):
			continue
		var offset_deg: float = -45.0 + float(i) * 45.0
		var ang: float = base_ang + deg_to_rad(offset_deg)
		node.position = Vector3(cos(ang) * arc_radius, 0.09, sin(ang) * arc_radius)

		var is_climax: bool = (i == 2)
		var is_curr: bool = (i == waltz_index)
		var is_past: bool = (i < waltz_index)
		var mat: StandardMaterial3D = (node.mesh as CylinderMesh).material as StandardMaterial3D

		if is_curr:
			var sc: float = (1.65 + 0.30 * pulse) if (is_climax and perfect_now) else (1.50 + 0.16 * pulse if is_climax else 1.40 + 0.08 * pulse)
			node.scale = Vector3(sc, 1.0, sc)
			if mat != null:
				if is_climax:
					mat.albedo_color = Color(1.0, 0.98, 0.32, 1.0) if perfect_now else Color(1.0, 0.86, 0.25, 0.96)
				elif i == 1:
					mat.albedo_color = Color(0.42, 0.94, 1.0, 0.96)
				else:
					mat.albedo_color = Color(0.75, 0.92, 1.0, 0.95)
		elif is_past:
			node.scale = Vector3(0.72, 1.0, 0.72)
			if mat != null:
				mat.albedo_color = Color(0.45, 0.48, 0.55, 0.28)
		else:
			node.scale = Vector3(1.08, 1.0, 1.08) if is_climax else Vector3(0.92, 1.0, 0.92)
			if mat != null:
				mat.albedo_color = Color(1.0, 0.80, 0.22, 0.85) if is_climax else Color(0.72, 0.82, 0.92, 0.60)

	if is_instance_valid(_waltz_tip_glint):
		var curr_strong: bool = is_current_beat_strong()
		_waltz_tip_glint.visible = curr_strong
		if curr_strong:
			_waltz_tip_glint.position = Vector3(aim.x * 1.50, 1.05 + 0.10 * pulse, aim.z * 1.50)
			var gs: float = (1.15 + 0.45 * pulse) if perfect_now else (0.85 + 0.25 * pulse)
			_waltz_tip_glint.scale = Vector3.ONE * gs


func _clear_waltz_arc_visual() -> void:
	if is_instance_valid(_waltz_arc_root):
		_waltz_arc_root.queue_free()
	_waltz_arc_root = null
	_waltz_arc_nodes.clear()
	_waltz_tip_glint = null


func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	var strong_now: bool = is_current_beat_strong()
	for i in range(mini(3, slots.size())):
		var slot_id: String = str(slots[i].get("slot", ""))
		if slot_id == "e" and _e_charges_remaining > 0 and _e_recast_window > 0.0:
			slots[i]["highlighted"] = true
			slots[i]["charges_text"] = "再衝(%d) %.1fs" % [_e_charges_remaining, _e_recast_window]
		elif strong_now and float(slots[i].get("remaining", 0.0)) <= 0.05:
			slots[i]["highlighted"] = true
			slots[i]["charges_text"] = "★第3拍0耐"
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"resource_id": "spear_waltz",
		"current": float(waltz_index + 1),
		"max": float(WALTZ_CYCLE_LENGTH),
		"extra": {
			"cycle_length": WALTZ_CYCLE_LENGTH,
			"index": waltz_index,
			"is_strong": is_current_beat_strong(),
			"beat3_perfect": is_beat3_perfect_ready(),
			"beat3_window": _beat3_perfect_window,
			"e_charges": _e_charges_remaining,
			"e_window": _e_recast_window,
		},
	}


func get_weapon_status_text() -> String:
	var labels: Array[String] = ["1穿刺", "2橫掃", "3★終結"]
	var tokens: Array[String] = []
	for i in range(WALTZ_CYCLE_LENGTH):
		tokens.append("[%s]" % labels[i] if i == waltz_index else labels[i])
	var beat_tag: String = ""
	if is_beat3_perfect_ready():
		beat_tag = "★精準踩拍窗 (+30%傷 / 0耐!)"
	elif is_current_beat_strong():
		beat_tag = "★第3拍終結長突 (1.2x射程 / 0耐)"
	elif waltz_index == 1:
		beat_tag = "第2拍 180°半月大橫掃"
	else:
		beat_tag = "第1拍 快速直線穿刺"
	var e_txt: String = " | 遊龍剩%d段(%.1fs)" % [_e_charges_remaining, _e_recast_window] if (_e_charges_remaining > 0 and _e_recast_window > 0.0) else ""
	return "長矛 (4.5m三圈) | 3拍華爾滋 %s | %s%s" % [" → ".join(tokens), beat_tag, e_txt]
