class_name WeaponScepterShield
extends WeaponBase
## #1 權杖+盾 — v4 雙隨從協同、舉盾專精、聖光懲戒與聖光化身（對齊企劃書 5.2 / 9.2 節）
## - 左鍵：3 段聖槌連擊（0.9x→1.0x→1.2x，0ms 出手，隨時可被右鍵 / Q / E / R / Space 取消）
## - 右鍵：0s CD 舉盾（移速 50%）；前 0.5s（真實時間）精準格擋（0 耐、斷招、+9 共鳴、1.0s 無敵、+35 聖光）；
##         超過 0.5s 常規格擋（±75° 減傷 80%、扣 7.5 耐［化身期 0 耐］、+10 聖光含 0.8s 內置冷卻）
## - 聖光能量（0～100）滿 100 鎖定就緒 → 下一次 Q / E / R 或精準格擋啟動 10.0s 聖光化身（切離權杖立即歸零中止）
## - 被動「聖光懲戒」：Q/R 或隨從命中暈眩／4.0s 暈眩免疫期敵人 +35%（化身 +60%），英雄技能並回 +5 耐力
## - Q 近衛突襲（6s / 15 耐）：近衛跳砸 3.0m（0.8x / 2.0x 暈）嘲諷 2.5s（首領 1.2s 不斷紅圈）＋教士 3s 30% 減傷罩（+12 聖光）
## - E 雙子聖域（8s / 15 耐）：近衛超 3.5m 閃回，雙隨從展開 4.5m 光環 5s；4.5m 內無其他友軍觸發「孤軍聖域」（+10 聖光）
## - R 天降審判（10s / 20 耐）：可移動 50% 導引 1.5s（滿蓄最多停 1.0s 自動施放，可隨時取消不扣資源），合擊 3.5m（1.5x→2.2x / 2.8x 暈 / +20 聖光）

## 聖光能量與 10.0s 聖光化身（乘算 Engine.time_scale；切離權杖歸零中止）
var holy_energy: float = 0.0
var holy_avatar_timer: float = 0.0

## 雙武器綁定隨從（切離權杖自動退場）
var guardian_minion: ScepterMinion = null
var cleric_minion: ScepterMinion = null

## 動作與舉盾狀態
var _move_hit_fired: bool = false
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _light_step_active: int = 1
var _is_guarding: bool = false
var _perfect_guard_timer: float = 0.0           # 舉盾前 0.5s 真實時間精準格擋窗
var _perfect_guard_consumed: bool = false
var _regular_guard_energy_icd: float = 0.0      # 常規格擋 +10 聖光 0.8s 內置冷卻（防小兵洗條）

## E 雙子聖域／孤軍聖域計時（5.0s）與脈衝
var sanctuary_timer: float = 0.0
var sanctuary_is_lone: bool = false
var _aura_pulse_accum: float = 0.0
var _avatar_regen_ring: MeshInstance3D = null

## R 天降審判可移動導引（最多 1.5s 蓄滿，滿後最多停留 1.0s 自動轟下）
var _is_channeling_r: bool = false
var _r_channel_elapsed: float = 0.0
var _r_target_pos: Vector3 = Vector3.ZERO
var _r_preview_ring: MeshInstance3D = null


func on_equip() -> void:
	super.on_equip()
	_spawn_minions()


func on_unequip() -> void:
	# 切離權杖：立即退場雙隨從、中止聖光化身並歸零聖光能量（企劃書 5.2 節）
	holy_energy = 0.0
	holy_avatar_timer = 0.0
	sanctuary_timer = 0.0
	sanctuary_is_lone = false
	_clear_r_preview()
	_clear_avatar_ring()
	_despawn_minions()
	super.on_unequip()


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	holy_energy = 0.0
	holy_avatar_timer = 0.0
	sanctuary_timer = 0.0
	sanctuary_is_lone = false
	_regular_guard_energy_icd = 0.0
	_clear_r_preview()
	_clear_avatar_ring()
	if is_instance_valid(guardian_minion):
		guardian_minion.set_sanctuary_ring_visible(false)
		guardian_minion.instant_recall_to_hero()
	if is_instance_valid(cleric_minion):
		cleric_minion.set_sanctuary_ring_visible(false)
		cleric_minion.instant_recall_to_hero()


func on_rts_mode_entered() -> void:
	# H3 防呆：R 導引中切入 RTS 安全取消且不扣 CD／耐力／聖光就緒
	if _is_channeling_r:
		_cancel_r_channel()
	elif _is_guarding:
		_stop_guard()


func on_dodge_started() -> void:
	if _is_channeling_r:
		_clear_r_preview()
	super.on_dodge_started()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_is_guarding = false
	_perfect_guard_timer = 0.0
	_perfect_guard_consumed = false
	_is_channeling_r = false
	_r_channel_elapsed = 0.0
	_clear_r_preview()


func is_holy_avatar_active() -> bool:
	return holy_avatar_timer > 0.0


func is_holy_avatar_ready() -> bool:
	var max_e: float = data.get_param("holy_energy_max", 100.0) if data != null else 100.0
	return holy_avatar_timer <= 0.0 and holy_energy >= max_e - 0.001


func has_super_armor() -> bool:
	return is_holy_avatar_active()


func can_cancel_for_dodge() -> bool:
	if super.can_cancel_for_dodge():
		return true
	# 舉盾中與 R 導引中皆可隨時按 Space 閃避解除／取消
	return _is_guarding or _is_channeling_r


func fill_weapon_resource() -> void:
	if holy_avatar_timer <= 0.0:
		holy_energy = data.get_param("holy_energy_max", 100.0) if data != null else 100.0
		emit_hud_telemetry()


func add_holy_energy(amount: float) -> void:
	# 化身期間不累積新能量（企劃書 5.2 節）
	if holy_avatar_timer > 0.0 or amount <= 0.0:
		return
	var max_e: float = data.get_param("holy_energy_max", 100.0) if data != null else 100.0
	var was_ready: bool = holy_energy >= max_e - 0.001
	holy_energy = minf(max_e, holy_energy + amount)
	if not was_ready and holy_energy >= max_e - 0.001 and is_instance_valid(hero):
		GameEvents.counter_triggered.emit("聖光化身就緒!", hero.global_position + Vector3(0.0, 2.45, 0.0))


func _try_activate_holy_avatar_if_ready() -> bool:
	if not is_holy_avatar_ready():
		return false
	holy_avatar_timer = data.get_param("avatar_duration", 10.0)
	if is_instance_valid(hero):
		GameEvents.counter_triggered.emit("聖光化身啟動! (10s)", hero.global_position + Vector3(0.0, 2.55, 0.0))
		spawn_temp_vfx_disc(hero.global_position, 4.5, Color(1.0, 0.94, 0.42, 0.72), 0.35)
	return true


## 被動「聖光懲戒」：目標處於暈眩或 4.0s 暈眩免疫期
func is_target_punishable(target: Variant) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm != null and sm.has_status("stun"):
		return true
	var sc: StunComponent = target.get_node_or_null("StunComponent") as StunComponent
	if sc != null and (sc.is_currently_stunned or sc.is_stun_immune()):
		return true
	return false


func get_punish_damage_multiplier(punishable: bool) -> float:
	if not punishable:
		return 1.0
	var bonus: float = (
		data.get_param("avatar_punish_bonus", 0.60)
		if is_holy_avatar_active()
		else data.get_param("punish_bonus", 0.35)
	)
	return 1.0 + bonus


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. R 天降審判導引中：右鍵舉盾取消（不扣資源）、放開 R 合擊轟下
	if _is_channeling_r:
		if bool(inp["rmb_just"]):
			_cancel_r_channel()
			_start_guard()
			return
		if not bool(inp["r_held"]):
			_release_r_judgment()
		return

	# 2. 舉盾中：可隨時按 Q / E / R 強制解除並出招；放開右鍵解除舉盾
	if _is_guarding:
		if bool(inp["q_just"]):
			_stop_guard()
			_try_start_q_assault()
			return
		if bool(inp["e_just"]):
			_stop_guard()
			_try_start_e_sanctuary()
			return
		if bool(inp["r_just"]):
			_stop_guard()
			_try_start_r_channel()
			return
		if not bool(inp["rmb_held"]):
			_stop_guard()
		return

	# 3. 技能與 0s CD 舉盾：左鍵普攻任意時刻皆可取消後搖
	if bool(inp["rmb_just"]):
		if can_cancel_for_skill_or_dodge():
			if is_busy:
				cancel_current_action_for_override()
			_start_guard()
		return

	if bool(inp["q_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_q_assault()
		elif is_buffer_window_open():
			buffered_input = "q"
		return

	if bool(inp["e_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_e_sanctuary()
		elif is_buffer_window_open():
			buffered_input = "e"
		return

	if bool(inp["r_just"]):
		if can_cancel_for_skill_or_dodge():
			_try_start_r_channel()
		elif is_buffer_window_open():
			buffered_input = "r"
		return

	# 4. 左鍵 3 段聖槌連擊
	if bool(inp["light_just"]):
		if not is_busy:
			_try_start_light_attack()
		elif is_buffer_window_open():
			buffered_input = "light"


func _consume_buffered_input(input_type: String) -> void:
	match input_type:
		"light":
			_try_start_light_attack()
		"q":
			_try_start_q_assault()
		"e":
			_try_start_e_sanctuary()
		"r":
			_try_start_r_channel()


## 左鍵：3 段聖槌連擊（0.9x → 1.0x → 1.2x，0ms 出手）
func _try_start_light_attack() -> void:
	var cost: float = data.get_skill_stamina("light", 7.5)
	if not bool(hero.call("spend_stamina", cost)):
		return
	combo_step = (combo_step % 3) + 1
	_light_step_active = combo_step
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	var dur: float = data.get_duration("light_%d" % _light_step_active, 0.48)
	start_action("light_%d" % _light_step_active, &"scepter_light", dur, false, true)


## 右鍵：0s CD 舉盾（鐵壁蓄能，前 0.5s 真實時間精準格擋）
func _start_guard() -> void:
	combo_step = 0
	_is_guarding = true
	_perfect_guard_timer = data.get_param("perfect_guard_window", 0.50)
	_perfect_guard_consumed = false
	start_action("guard", &"scepter_guard", 99.0, false, false)


func _stop_guard() -> void:
	_is_guarding = false
	_perfect_guard_timer = 0.0
	if current_move_id == "guard":
		cancel_current_action_for_override()


## Q：近衛突襲（CD 6.0s / 耐力 15.0［化身 0 耐］；近衛跳砸嘲諷＋教士 3s 30% 減傷罩＋+12 聖光）
func _try_start_q_assault() -> void:
	if is_skill_on_cooldown("q"):
		return
	var will_be_avatar: bool = is_holy_avatar_active() or is_holy_avatar_ready()
	if not will_be_avatar:
		var cost: float = data.get_skill_stamina("q", 15.0)
		if not bool(hero.call("spend_stamina", cost)):
			return

	if is_busy:
		cancel_current_action_for_override()

	_try_activate_holy_avatar_if_ready()
	start_cooldown("q")
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = true
	start_action("q_assault", &"scepter_war_cry", data.get_duration("q_assault", 0.48), false, false)

	_ensure_minions_alive()
	# 計算跳砸落點（上限 8.0m）
	var aim_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var offset := Vector3(aim_pt.x - hero.global_position.x, 0.0, aim_pt.z - hero.global_position.z)
	var max_d: float = data.get_param("q_max_dist", 8.0)
	if offset.length() > max_d:
		offset = offset.normalized() * max_d
	var slam_pos := Vector3(hero.global_position.x + offset.x, 0.0, hero.global_position.z + offset.z)

	# 教士立即為主角套上 3.0s 30% 減傷罩
	var hero_sm: StatusManager = hero.get_node_or_null("StatusManager") as StatusManager
	if hero_sm != null:
		hero_sm.apply_status("cleric_shield", data.get_param("q_cleric_shield_duration", 3.0), -1.0, 1.0, false)
	if is_instance_valid(cleric_minion):
		cleric_minion.play_cast_visual()
	spawn_temp_vfx_disc(hero.global_position, 1.4, Color(1.0, 0.94, 0.55, 0.60), 0.25)

	add_holy_energy(data.get_param("holy_energy_q", 12.0))
	hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))

	if is_instance_valid(guardian_minion):
		guardian_minion.start_leap_slam(slam_pos, _on_guardian_q_slam_land)
	else:
		_on_guardian_q_slam_land(slam_pos)


func _on_guardian_q_slam_land(slam_pos: Vector3) -> void:
	if not is_instance_valid(hero) or data == null:
		return
	var radius: float = data.get_param("q_radius", 3.0)
	var base_mult: float = data.get_move_mult("q_assault", 0.8)
	var stun_m: float = data.get_stun_mult("q_assault", 2.0)
	var taunt_norm: float = data.get_param("q_taunt_duration", 2.5)
	var taunt_boss: float = data.get_param("q_boss_taunt_duration", 1.2)
	var punish_stam: float = data.get_param("punish_stamina_restore", 5.0)

	spawn_temp_vfx_disc(slam_pos, radius, Color(1.0, 0.86, 0.28, 0.72), 0.30)

	for e in get_enemy_targets():
		var dist: float = Vector2(e.global_position.x - slam_pos.x, e.global_position.z - slam_pos.z).length()
		if dist > radius + get_target_radius(e):
			continue
		var punishable: bool = is_target_punishable(e)
		var dmg: float = get_hero_base_attack() * base_mult * get_punish_damage_multiplier(punishable)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_m, true, 0.0)
		pkt.set_source_position(slam_pos)
		pkt.hit_style = "crit" if punishable else "normal"
		if e.has_method("receive_damage"):
			var dealt: float = float(e.call("receive_damage", pkt))
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", "近衛突襲%s" % ("(懲戒)" if punishable else ""))
			if dealt > 0.0 and punishable:
				hero.call("restore_stamina", punish_stam)

		# H1 嘲諷白名單（對首領減半 1.2s 且絕不打斷首領紅圈）
		if e.has_method("apply_taunt") and is_instance_valid(guardian_minion):
			var ud: Variant = e.get("data")
			var is_boss_unit: bool = (ud is UnitData and (ud as UnitData).is_boss)
			e.call("apply_taunt", guardian_minion, taunt_boss if is_boss_unit else taunt_norm)


## E：雙子聖域（CD 8.0s / 耐力 15.0［化身 0 耐］；近衛 > 3.5m 閃回＋雙 4.5m 光環＋孤軍聖域檢測）
func _try_start_e_sanctuary() -> void:
	if is_skill_on_cooldown("e"):
		return
	var will_be_avatar: bool = is_holy_avatar_active() or is_holy_avatar_ready()
	if not will_be_avatar:
		var cost: float = data.get_skill_stamina("e", 15.0)
		if not bool(hero.call("spend_stamina", cost)):
			return

	if is_busy:
		cancel_current_action_for_override()

	_try_activate_holy_avatar_if_ready()
	start_cooldown("e")
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = true
	start_action("e_sanctuary", &"scepter_holy_sweep", data.get_duration("e_sanctuary", 0.45), false, false)

	_ensure_minions_alive()
	# 若近衛距英雄 > 3.5m 立即回防再展開雙光環
	if is_instance_valid(guardian_minion):
		var g_dist: float = Vector2(guardian_minion.global_position.x - hero.global_position.x, guardian_minion.global_position.z - hero.global_position.z).length()
		if g_dist > 3.5 or guardian_minion.is_leaping:
			guardian_minion.instant_recall_to_hero()
		guardian_minion.play_cast_visual()
	if is_instance_valid(cleric_minion):
		cleric_minion.play_cast_visual()

	var aura_r: float = data.get_param("aura_radius", 4.5)
	var aura_dur: float = data.get_param("aura_duration", 5.0)

	# 孤軍聖域掃描：4.5m 內嚴格排除英雄與武器雙隨從（get_ally_targets(false) 已排除 weapon_minions）
	var other_allies_near: int = 0
	for ally in get_ally_targets(false):
		var d: float = Vector2(ally.global_position.x - hero.global_position.x, ally.global_position.z - hero.global_position.z).length()
		if d <= aura_r:
			other_allies_near += 1

	sanctuary_timer = aura_dur
	sanctuary_is_lone = (other_allies_near == 0)
	_aura_pulse_accum = 0.25  # 下一幀立即觸發第一波光環賦予

	if sanctuary_is_lone:
		hero.call("restore_stamina", data.get_param("e_lone_stamina_restore", 25.0))
		var cd_red: float = data.get_param("e_lone_cd_reduce", 2.0)
		reduce_cooldown("q", cd_red)
		reduce_cooldown("r", cd_red)
		GameEvents.counter_triggered.emit("孤軍聖域! (+25耐 / Q&R -2s)", hero.global_position + Vector3(0.0, 2.35, 0.0))
	else:
		GameEvents.counter_triggered.emit("雙子聖域展開!", hero.global_position + Vector3(0.0, 2.35, 0.0))

	if is_instance_valid(guardian_minion):
		guardian_minion.set_sanctuary_ring_visible(true, aura_r, sanctuary_is_lone)
	if is_instance_valid(cleric_minion):
		cleric_minion.set_sanctuary_ring_visible(true, aura_r, sanctuary_is_lone)

	add_holy_energy(data.get_param("holy_energy_e", 10.0))
	hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))


## R：天降審判導引開始（可移動 50%，不扣 CD／耐力／聖光就緒，中途隨時可取消）
func _try_start_r_channel() -> void:
	if is_skill_on_cooldown("r"):
		return
	var will_be_avatar: bool = is_holy_avatar_active() or is_holy_avatar_ready()
	if not will_be_avatar:
		var cost: float = data.get_skill_stamina("r", 20.0)
		if not bool(hero.call("can_spend_stamina", cost)):
			return

	if is_busy:
		cancel_current_action_for_override()

	combo_step = 0
	_is_channeling_r = true
	_r_channel_elapsed = 0.0
	_r_target_pos = _compute_r_target_pos()
	start_action("r_channel", &"scepter_prayer", 99.0, false, false)
	_ensure_r_preview_ring()
	_update_r_preview_ring(0.0)


func _cancel_r_channel() -> void:
	_is_channeling_r = false
	_r_channel_elapsed = 0.0
	_clear_r_preview()
	if current_move_id == "r_channel":
		cancel_current_action_for_override()


func _release_r_judgment() -> void:
	var max_ch: float = maxf(0.1, data.get_param("r_max_channel", 1.5))
	var ratio: float = clampf(_r_channel_elapsed / max_ch, 0.0, 1.0)
	var slam_pos: Vector3 = _r_target_pos
	_is_channeling_r = false
	_r_channel_elapsed = 0.0
	_clear_r_preview()

	# 正式釋放瞬間才檢查並扣除資源／啟動化身／起算 10.0s CD
	var will_be_avatar: bool = is_holy_avatar_active() or is_holy_avatar_ready()
	if not will_be_avatar:
		var cost: float = data.get_skill_stamina("r", 20.0)
		if not bool(hero.call("spend_stamina", cost)):
			finish_action()
			return

	_try_activate_holy_avatar_if_ready()
	start_cooldown("r")

	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_r_target_pos = slam_pos
	set_meta("r_charge_ratio", ratio)
	start_action("r_judgment", &"scepter_shockwave", data.get_duration("r_judgment", 0.60), false, false)

	if is_instance_valid(guardian_minion):
		guardian_minion.play_cast_visual()
	if is_instance_valid(cleric_minion):
		cleric_minion.play_cast_visual()


func _execute_r_judgment_slam() -> void:
	var ratio: float = float(get_meta("r_charge_ratio", 0.0))
	var min_m: float = data.get_move_mult("r_judgment_min", 1.5)
	var max_m: float = data.get_move_mult("r_judgment_max", 2.2)
	var base_mult: float = lerpf(min_m, max_m, ratio)
	var stun_m: float = data.get_stun_mult("r_judgment", 2.8)
	var radius: float = data.get_param("r_radius", 3.5)
	var punish_stam: float = data.get_param("punish_stamina_restore", 5.0)
	var pos: Vector3 = _r_target_pos

	# 視覺：金色光柱＋3.5m 審判衝擊圈
	spawn_temp_vfx_disc(pos, radius, Color(1.0, 0.92, 0.35, 0.82), 0.38)
	_spawn_judgment_pillar(pos, radius * 0.45)

	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
		if d > radius + get_target_radius(e):
			continue
		var punishable: bool = is_target_punishable(e)
		var dmg: float = get_hero_base_attack() * base_mult * get_punish_damage_multiplier(punishable)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_m, true, 1.5)
		pkt.set_source_position(pos)
		pkt.hit_style = "crit"
		if deliver_hit(e, pkt, "天降審判 %.2fx%s" % [base_mult, "(懲戒)" if punishable else ""]) > 0.0:
			if punishable:
				hero.call("restore_stamina", punish_stam)

	add_holy_energy(data.get_param("holy_energy_r", 20.0))
	hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	if _perfect_guard_timer > 0.0:
		_perfect_guard_timer = maxf(0.0, _perfect_guard_timer - unscaled_dt)
	if _regular_guard_energy_icd > 0.0:
		_regular_guard_energy_icd = maxf(0.0, _regular_guard_energy_icd - delta)

	# 聖光化身 10.0s 倒數（乘算 Engine.time_scale；結束歸零聖光能量）
	if holy_avatar_timer > 0.0:
		holy_avatar_timer = maxf(0.0, holy_avatar_timer - delta)
		if holy_avatar_timer <= 0.0:
			holy_energy = 0.0
			_clear_avatar_ring()

	# 雙子聖域／聖光化身基礎恢復光環結算
	_tick_sanctuary_and_avatar_auras(delta)

	if not is_busy:
		return

	if _is_guarding:
		action_velocity = Vector3.ZERO
		return

	if _is_channeling_r:
		action_velocity = Vector3.ZERO
		_r_channel_elapsed += delta
		_r_target_pos = _compute_r_target_pos()
		var max_ch: float = maxf(0.1, data.get_param("r_max_channel", 1.5))
		var max_hold: float = data.get_param("r_max_hold", 2.5)
		_update_r_preview_ring(clampf(_r_channel_elapsed / max_ch, 0.0, 1.0))
		# M2 定案：滿 1.5s 後最多停留 1.0s（總 2.5s）自動轟下
		if _r_channel_elapsed >= max_hold:
			_release_r_judgment()
		return

	action_elapsed += delta
	match current_move_id:
		"light_1", "light_2", "light_3":
			action_velocity = _move_dir_locked * 1.1 if action_elapsed < 0.14 else Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.12:
				_move_hit_fired = true
				var mult_val: float = data.get_move_mult("light_%d" % _light_step_active, 1.0)
				_fire_light_mace(mult_val, _light_step_active)

		"r_judgment":
			action_velocity = Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.16:
				_move_hit_fired = true
				_execute_r_judgment_slam()

	if action_elapsed >= action_duration:
		finish_action()


func _fire_light_mace(mult: float, step_idx: int) -> void:
	var dmg: float = get_hero_base_attack() * mult
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, data.primary_range + HERO_COLLISION_RADIUS, 62.0, Color(1.0, 0.90, 0.42, 0.50), 0.20)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, data.primary_range, 62.0, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("light", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "聖槌%d %.1fx" % [step_idx, mult]) > 0.0:
			any_hit = true
	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("light", 2.0))


func _tick_sanctuary_and_avatar_auras(delta: float) -> void:
	if sanctuary_timer > 0.0:
		sanctuary_timer = maxf(0.0, sanctuary_timer - delta)
		if sanctuary_timer <= 0.0:
			sanctuary_is_lone = false
			if is_instance_valid(guardian_minion):
				guardian_minion.set_sanctuary_ring_visible(false)
			if is_instance_valid(cleric_minion):
				cleric_minion.set_sanctuary_ring_visible(false)

	var avatar_on: bool = is_holy_avatar_active()
	_update_avatar_regen_ring(avatar_on)

	if sanctuary_timer <= 0.0 and not avatar_on:
		_aura_pulse_accum = 0.0
		return

	_aura_pulse_accum += delta
	if _aura_pulse_accum < 0.25:
		return
	_aura_pulse_accum = 0.0

	var radius: float = data.get_param("aura_radius", 4.5)
	var r_sq: float = radius * radius
	var g_pos: Vector3 = guardian_minion.global_position if is_instance_valid(guardian_minion) else hero.global_position
	var c_pos: Vector3 = cleric_minion.global_position if is_instance_valid(cleric_minion) else hero.global_position
	var h_pos: Vector3 = hero.global_position
	var base_regen: float = data.get_param("avatar_regen_per_tick", 4.0)

	for ally in get_ally_targets(true):
		var sm: StatusManager = ally.get_node_or_null("StatusManager") as StatusManager
		if sm == null:
			continue
		var ap := Vector2(ally.global_position.x, ally.global_position.z)

		# 1. 聖光化身：英雄自身 4.5m 基礎恢復光環（每 0.5s 回 4 HP；孤軍聖域疊加 +50% → 6 HP）
		if avatar_on and ap.distance_squared_to(Vector2(h_pos.x, h_pos.z)) <= r_sq:
			var tick_val: float = base_regen * (1.5 if (sanctuary_timer > 0.0 and sanctuary_is_lone) else 1.0)
			sm.apply_status("regen_aura", 0.65, tick_val)

		# 2. E 雙子聖域／孤軍聖域（5.0s）
		if sanctuary_timer > 0.0:
			if ap.distance_squared_to(Vector2(g_pos.x, g_pos.z)) <= r_sq:
				var dr_intensity: float = 1.5 if sanctuary_is_lone else 1.0
				sm.apply_status("sanctuary_guard", 0.65, -1.0, dr_intensity)
			if ap.distance_squared_to(Vector2(c_pos.x, c_pos.z)) <= r_sq:
				sm.apply_status("haste", 0.65)
			if sanctuary_is_lone and ally == hero:
				sm.apply_status("regen_aura", 0.65, base_regen * 1.5)


## 精準格擋（舉盾前 0.5s 真實時間）與常規格擋（±75° 減傷 80%，扣 7.5 耐［化身期 0 耐］，0.8s 內置冷卻疊 +10 聖光）
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if not _is_guarding:
		return {"handled": false}

	# 正面 ±75° 扇形判定
	var to_source := -packet.compute_knockback_dir(hero.global_position)
	if to_source.length_squared() > 0.0001:
		var cos_limit: float = cos(deg_to_rad(data.get_param("frontal_cone_deg", 75.0)))
		if get_hero_aim_dir().dot(to_source) < cos_limit:
			return {"handled": false}

	# 1. 精準格擋（前 0.5s 真實時間，按住不刷新；與常規格擋 0.8s ICD 獨立）
	if _perfect_guard_timer > 0.0 and not _perfect_guard_consumed:
		_perfect_guard_consumed = true
		_perfect_guard_timer = 0.0
		hero.call("add_resonance", data.get_resonance_gain("perfect_guard", 9.0))
		hero.call("grant_realtime_invincibility", data.get_param("perfect_guard_invincible", 1.0))
		interrupt_attacker(packet.attacker, "PERFECT GUARD")
		# 若能量早已滿 100 鎖定就緒，直接啟動 10.0s 聖光化身；否則累積 +35 聖光
		if not _try_activate_holy_avatar_if_ready():
			add_holy_energy(data.get_param("holy_energy_perfect_guard", 35.0))
		spawn_temp_vfx_disc(hero.global_position, 2.8, Color(1.0, 0.95, 0.45, 0.78), 0.28)
		return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "PERFECT GUARD"}

	# 2. 常規格擋（化身期 0 耐力；平時扣 7.5 耐力，不足破防）
	var avatar_on: bool = is_holy_avatar_active()
	var guard_cost: float = 0.0 if avatar_on else data.get_param("guard_stamina_cost", 7.5)
	if guard_cost <= 0.0 or bool(hero.call("can_spend_stamina", guard_cost)):
		if guard_cost > 0.0:
			hero.call("spend_stamina", guard_cost)
		# 常規格擋 +10 聖光具 0.8s 內置冷卻防小兵洗條
		if _regular_guard_energy_icd <= 0.0:
			_regular_guard_energy_icd = data.get_param("regular_guard_energy_icd", 0.8)
			add_holy_energy(data.get_param("holy_energy_regular_guard", 10.0))
		spawn_temp_vfx_disc(hero.global_position + get_hero_aim_dir() * 0.7, 0.9, Color(0.55, 0.85, 1.0, 0.55), 0.16)
		return {
			"handled": true,
			"damage_multiplier": 1.0 - data.get_param("guard_damage_reduction", 0.80),
			"no_hitstun": true,
			"counter_type": "GUARD",
		}
	else:
		_stop_guard()
		GameEvents.counter_triggered.emit("GUARD BREAK", hero.global_position + Vector3(0.0, 2.1, 0.0))
		return {"handled": false}


func _spawn_minions() -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	if not is_instance_valid(guardian_minion):
		guardian_minion = ScepterMinion.new()
		hero.get_parent().add_child(guardian_minion)
		guardian_minion.setup("guardian", self, hero)
	if not is_instance_valid(cleric_minion):
		cleric_minion = ScepterMinion.new()
		hero.get_parent().add_child(cleric_minion)
		cleric_minion.setup("cleric", self, hero)


func _ensure_minions_alive() -> void:
	if not is_instance_valid(guardian_minion) or not is_instance_valid(cleric_minion):
		_spawn_minions()


func _despawn_minions() -> void:
	# 退場前先清除所有敵人身上指向近衛的嘲諷（H1 防呆）
	if is_instance_valid(guardian_minion) and is_instance_valid(hero):
		for e in get_enemy_targets():
			if e.has_method("clear_taunt_if_matches"):
				e.call("clear_taunt_if_matches", guardian_minion)
	if is_instance_valid(guardian_minion):
		guardian_minion.queue_free()
	guardian_minion = null
	if is_instance_valid(cleric_minion):
		cleric_minion.queue_free()
	cleric_minion = null


func _compute_r_target_pos() -> Vector3:
	if not is_instance_valid(hero):
		return Vector3.ZERO
	var aim_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var offset := Vector3(aim_pt.x - hero.global_position.x, 0.0, aim_pt.z - hero.global_position.z)
	if offset.length() > 6.5:
		offset = offset.normalized() * 6.5
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.8
	return Vector3(
		clampf(hero.global_position.x + offset.x, -lim, lim),
		0.0,
		clampf(hero.global_position.z + offset.z, -lim, lim)
	)


func _ensure_r_preview_ring() -> void:
	if is_instance_valid(_r_preview_ring) or not is_instance_valid(hero) or hero.get_parent() == null:
		return
	_r_preview_ring = MeshInstance3D.new()
	_r_preview_ring.add_to_group("arena_transient_fx")
	var torus := TorusMesh.new()
	var r: float = data.get_param("r_radius", 3.5)
	torus.inner_radius = maxf(0.2, r - 0.16)
	torus.outer_radius = r
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.88, 0.32, 0.65)
	torus.material = mat
	_r_preview_ring.mesh = torus
	_r_preview_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(_r_preview_ring)


func _update_r_preview_ring(ratio: float) -> void:
	if not is_instance_valid(_r_preview_ring):
		return
	_r_preview_ring.global_position = Vector3(_r_target_pos.x, 0.08, _r_target_pos.z)
	var mat: StandardMaterial3D = (_r_preview_ring.mesh as TorusMesh).material as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(1.0, 0.78, 0.25, 0.50).lerp(Color(1.0, 0.96, 0.52, 0.92), ratio)


func _clear_r_preview() -> void:
	if is_instance_valid(_r_preview_ring):
		_r_preview_ring.queue_free()
	_r_preview_ring = null


func _spawn_judgment_pillar(pos: Vector3, radius: float) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.75
	cyl.bottom_radius = radius
	cyl.height = 7.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.55, 0.72)
	cyl.material = mat
	pillar.mesh = cyl
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(pillar)
	pillar.global_position = Vector3(pos.x, 3.75, pos.z)
	var tw := pillar.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.36)
	tw.tween_callback(pillar.queue_free)


func _update_avatar_regen_ring(show_ring: bool) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	if show_ring:
		if not is_instance_valid(_avatar_regen_ring):
			_avatar_regen_ring = MeshInstance3D.new()
			var r: float = data.get_param("aura_radius", 4.5)
			var torus := TorusMesh.new()
			torus.inner_radius = maxf(0.2, r - 0.14)
			torus.outer_radius = r
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.0, 0.94, 0.42, 0.35)
			torus.material = mat
			_avatar_regen_ring.mesh = torus
			_avatar_regen_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hero.get_parent().add_child(_avatar_regen_ring)
		_avatar_regen_ring.global_position = Vector3(hero.global_position.x, 0.04, hero.global_position.z)
	else:
		_clear_avatar_ring()


func _clear_avatar_ring() -> void:
	if is_instance_valid(_avatar_regen_ring):
		_avatar_regen_ring.queue_free()
	_avatar_regen_ring = null


## 舉盾與 R 天降審判導引期間皆允許自由移動（移速 50%）
func is_action_blocking_movement() -> bool:
	if _is_guarding or _is_channeling_r:
		return false
	return is_busy


func get_move_speed_multiplier() -> float:
	if _is_guarding:
		return data.get_param("guard_move_speed_mult", 0.50)
	if _is_channeling_r:
		return data.get_param("r_move_speed_mult", 0.50)
	return 1.0


func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	var avatar_ready: bool = is_holy_avatar_ready()
	var avatar_on: bool = is_holy_avatar_active()
	if avatar_ready or avatar_on:
		for i in range(mini(3, slots.size())):
			slots[i]["highlighted"] = true
			if avatar_on and float(slots[i].get("remaining", 0.0)) <= 0.05:
				slots[i]["charges_text"] = "0耐化身"
			elif avatar_ready and float(slots[i].get("remaining", 0.0)) <= 0.05:
				slots[i]["charges_text"] = "觸發化身"
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"resource_id": "holy_energy",
		"current": holy_energy,
		"max": data.get_param("holy_energy_max", 100.0),
		"extra": {
			"avatar_timer": holy_avatar_timer,
			"avatar_ready": is_holy_avatar_ready(),
			"sanctuary_timer": sanctuary_timer,
			"sanctuary_is_lone": sanctuary_is_lone,
		},
	}


func get_weapon_status_text() -> String:
	var energy_txt: String
	if is_holy_avatar_active():
		energy_txt = "【聖光化身 %.1fs | 0耐霸體】" % holy_avatar_timer
	elif is_holy_avatar_ready():
		energy_txt = "聖光 100/100 【化身就緒!】"
	else:
		energy_txt = "聖光 %.0f/100" % holy_energy

	var sanc_txt: String = ""
	if sanctuary_timer > 0.0:
		sanc_txt = " | %s %.1fs" % ["孤軍聖域" if sanctuary_is_lone else "雙子聖域", sanctuary_timer]

	if _is_channeling_r:
		var ratio: float = clampf(_r_channel_elapsed / maxf(0.1, data.get_param("r_max_channel", 1.5)), 0.0, 1.0)
		var mult_now: float = lerpf(data.get_move_mult("r_judgment_min", 1.5), data.get_move_mult("r_judgment_max", 2.2), ratio)
		return "權杖+盾 | %s | 天降審判導引 %.0f%% (%.2fx，放開 R 轟落 / 右鍵或 Space 取消)%s" % [energy_txt, ratio * 100.0, mult_now, sanc_txt]
	if _is_guarding:
		return "權杖+盾 | %s | %s%s" % [energy_txt, "精準格擋窗!" if _perfect_guard_timer > 0.0 else "常規格擋 (移速50%%)", sanc_txt]
	return "權杖+盾 | %s | 雙隨從協同 | 連段 %d/3%s" % [energy_txt, combo_step, sanc_txt]
