class_name WeaponScepterShield
extends WeaponBase
## #1 權杖+盾 — v4 雙隨從 4 層 AI 協同、舉盾重舉冷卻、聖光懲戒與強化聖光化身（對齊企劃書 5.2 / 9.2 節）
## - 左鍵：3 段聖槌連擊（0.9x→1.0x→1.2x，0ms 出手，隨時可被右鍵 / Q / E / R / Space 取消）
## - 右鍵：舉盾（移速 50%）；前 0.5s（真實時間）精準格擋（0 耐、斷招、+9 共鳴、1.0s 無敵、基礎 +35 ×0.5 = +17.5 聖光）；
##         超過 0.5s 常規格擋（±75° 減傷 80%、扣 7.5 耐［化身期 0 耐］、基礎 +10 ×0.5 = +5 聖光含 0.8s 內置冷卻）；
##         取消／放開舉盾後進入 0.7s 重舉短冷卻（乘算 Engine.time_scale，防狂點刷新精準格擋窗）
## - 聖光能量（0～100，化身外全來源 ×0.5）滿 100 鎖定就緒 → 下一次 Q / E / R 或精準格擋啟動 10.0s 聖光化身：
##         0 耐霸體、免疫暈眩、額外 20% 減傷（受 85% 總減傷上限約束）、30% Max HP 吸收護盾、隨從攻速 +50%＋1.8m 震波、4.5m 恢復光環
## - 被動「聖光懲戒」：Q/R 或隨從命中暈眩／4.0s 暈眩免疫期敵人 +35%（化身 +60%），英雄技能並回 +5 耐力
## - Q 近衛突襲（6s / 15 耐）：近衛跳砸 3.0m（0.8x / 2.0x 暈）嘲諷 2.5s（首領 1.2s 不斷紅圈）並駐守 3.0s＋教士 3s 30% 減傷罩（+12×0.5 聖光）
## - E 雙子聖域（8s / 15 耐）：強制召回駐守／超距近衛，雙隨從展開 4.5m 光環 5s；4.5m 內無其他友軍觸發「孤軍聖域」（+10×0.5 聖光）
## - R 天降審判（10s / 20 耐）：可移動 50% 導引 1.5s（滿蓄最多停 1.0s 自動施放，可隨時取消不扣資源），合擊 3.5m（1.5x→2.2x / 2.8x 暈 / +20×0.5 聖光）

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
var _avatar_vfx_root: Node3D = null
var _avatar_vfx_time: float = 0.0
var _avatar_halo_lower: MeshInstance3D = null
var _avatar_halo_mid: MeshInstance3D = null
var _avatar_glow_col: MeshInstance3D = null
var _avatar_regen_ring: MeshInstance3D = null
var _avatar_particles: Array[MeshInstance3D] = []

## R 天降審判可移動導引（最多 1.5s 蓄滿，滿後最多停留 1.0s 自動轟下）
var _is_channeling_r: bool = false
var _r_channel_elapsed: float = 0.0
var _r_target_pos: Vector3 = Vector3.ZERO
var _r_preview_ring: MeshInstance3D = null
var _guard_barrier_sprite: Sprite3D = null
var _guard_barrier_elapsed: float = 0.0
var _avatar_aura_sprite: Sprite3D = null


func on_equip() -> void:
	super.on_equip()
	_spawn_minions()


func on_unequip() -> void:
	# 切離權杖：立即退場雙隨從、中止聖光化身、清除吸收護盾並歸零聖光能量（企劃書 5.2 節）
	if _is_guarding and not _perfect_guard_consumed:
		_start_guard_recast_cooldown()
	if holy_avatar_timer > 0.0:
		print("[Scepter] 切離權杖：聖光化身提前結束")
	holy_energy = 0.0
	holy_avatar_timer = 0.0
	sanctuary_timer = 0.0
	sanctuary_is_lone = false
	if is_instance_valid(hero) and hero.has_method("clear_absorb_shield"):
		hero.call("clear_absorb_shield")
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
	if is_instance_valid(hero) and hero.has_method("clear_absorb_shield"):
		hero.call("clear_absorb_shield")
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


func on_interrupted() -> void:
	if _is_guarding and not _perfect_guard_consumed:
		_start_guard_recast_cooldown()
	super.on_interrupted()


func on_dodge_started() -> void:
	if _is_guarding and not _perfect_guard_consumed:
		_start_guard_recast_cooldown()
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
	return holy_avatar_timer <= 0.0 and holy_energy >= max_e - 0.1


func has_super_armor() -> bool:
	return is_holy_avatar_active()


func is_stun_immune_active() -> bool:
	return is_holy_avatar_active()


func get_passive_damage_reduction() -> float:
	if not is_holy_avatar_active():
		return 0.0
	return data.get_param("avatar_damage_reduction", 0.20) if data != null else 0.20


func can_chain_counter_while_invincible() -> bool:
	return _is_guarding and _perfect_guard_timer > 0.0 and not _perfect_guard_consumed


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
	# 化身期間不累積新能量；化身期間外統一套用 holy_energy_gain_mult（預設 0.5x，企劃書 5.2 節）
	if holy_avatar_timer > 0.0 or amount <= 0.0:
		return
	var gain_mult: float = data.get_param("holy_energy_gain_mult", 0.5) if data != null else 0.5
	var effective_gain: float = amount * maxf(0.0, gain_mult)
	if effective_gain <= 0.0:
		return
	var max_e: float = data.get_param("holy_energy_max", 100.0) if data != null else 100.0
	var was_ready: bool = holy_energy >= max_e - 0.1
	holy_energy = minf(max_e, holy_energy + effective_gain)
	if holy_energy >= max_e - 0.1:
		holy_energy = max_e
	if not was_ready and holy_energy >= max_e - 0.1 and is_instance_valid(hero):
		GameEvents.counter_triggered.emit("聖光化身就緒!", hero.global_position + Vector3(0.0, 2.45, 0.0))
	emit_hud_telemetry()


func _try_activate_holy_avatar_if_ready() -> bool:
	if not is_holy_avatar_ready():
		return false
	var dur: float = data.get_param("avatar_duration", 10.0)
	# 啟動瞬間立即消耗聖光能量歸零，讓玩家一眼確認已進入聖光化身
	holy_energy = 0.0
	holy_avatar_timer = dur
	_avatar_vfx_time = 0.0
	var shield_amt: float = 0.0
	if is_instance_valid(hero):
		# 賦予最大生命值 30% 之吸收護盾（持續至化身結束或護盾耗盡）
		var shield_ratio: float = data.get_param("avatar_shield_max_hp_ratio", 0.30)
		var hero_max_hp: float = float(hero.get("max_hp"))
		shield_amt = hero_max_hp * shield_ratio
		if hero.has_method("grant_absorb_shield"):
			hero.call("grant_absorb_shield", shield_amt)
		GameEvents.counter_triggered.emit("★ 聖光化身啟動! (%.0fs / +%.0f護盾)" % [dur, shield_amt], hero.global_position + Vector3(0.0, 2.60, 0.0))
		spawn_temp_vfx_disc(hero.global_position, data.get_param("aura_radius", 4.5), Color(1.0, 0.96, 0.55, 0.85), 0.45)
		_spawn_expanding_holy_ring(hero.global_position, data.get_param("aura_radius", 4.5), Color(1.0, 0.98, 0.68, 0.95), 0.42)
		_update_avatar_regen_ring(true, 0.0)
	print("[Scepter] 聖光化身啟動 (%.1fs) | 聖光能量已歸零 | 護盾 +%.0f" % [dur, shield_amt])
	emit_hud_telemetry()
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

	# 1. R 天降審判導引中：右鍵取消導引（不扣資源；若重舉冷卻就緒則直接轉入舉盾）、放開 R 合擊轟下
	if _is_channeling_r:
		if bool(inp["rmb_just"]):
			_cancel_r_channel()
			_try_start_guard()
			return
		if not bool(inp["r_held"]):
			_release_r_judgment()
		return

	# 2. 舉盾中：可隨時按 Q / E / R 強制解除並出招；放開右鍵解除舉盾（啟動重舉短冷卻）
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

	# 3. 技能與舉盾（重舉短冷卻防連點刷新精準格擋窗）：左鍵普攻任意時刻皆可取消後搖
	if bool(inp["rmb_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("rmb"):
			if is_busy:
				cancel_current_action_for_override()
			_try_start_guard()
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
	var light_anim: StringName = &"scepter_attack" if _light_step_active == 1 else (&"scepter_attack2" if _light_step_active == 2 else &"scepter_attack3")
	start_action("light_%d" % _light_step_active, light_anim, dur, false, true)


## 右鍵：舉盾（鐵壁蓄能，前 0.5s 真實時間精準格擋；取消後進入 guard_recast_cooldown 防連點）
func _try_start_guard() -> bool:
	if is_skill_on_cooldown("rmb"):
		return false
	combo_step = 0
	_is_guarding = true
	_perfect_guard_timer = data.get_param("perfect_guard_window", 0.50)
	_perfect_guard_consumed = false
	start_action("guard", &"scepter_guard", 99.0, false, false)
	return true


func _start_guard_recast_cooldown() -> void:
	var recast_cd: float = data.get_param("guard_recast_cooldown", 0.70) if data != null else 0.70
	if recast_cd > 0.0:
		start_cooldown("rmb", recast_cd)


func _stop_guard() -> void:
	var was_guarding: bool = _is_guarding
	var had_perfect_guard: bool = _perfect_guard_consumed
	_is_guarding = false
	_perfect_guard_timer = 0.0
	if was_guarding:
		if had_perfect_guard:
			# 精準格擋無視重舉 CD，讓玩家可無縫接續連彈
			skill_cooldowns_remaining["rmb"] = 0.0
		else:
			_start_guard_recast_cooldown()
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
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_holy_barrier_loop_1x6.png", hero.global_position + Vector3(0.0, 1.0, 0.0), 6, 16.0, 0.011, Vector3.RIGHT, hero.get_parent())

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

	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/minion_guardian_leap_slam_1x6.png", slam_pos + Vector3(0.0, 0.85, 0.0), 6, 16.0, 0.014, Vector3.RIGHT, hero.get_parent())
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/minion_guardian_taunt_mark_loop_1x4.png", slam_pos + Vector3(0.0, 1.85, 0.0), 4, 10.0, 0.0095, Vector3.RIGHT, hero.get_parent(), Color.WHITE, false, 2.5)

	# 優先權 2：近衛跳砸落地後強制進入 3.0s 嘲諷駐守（禁止跟隨英雄，直到倒數歸零或施放 E 召回）
	if is_instance_valid(guardian_minion):
		var hold_dur: float = data.get_param("q_taunt_hold_duration", 3.0)
		guardian_minion.enter_skill_hold(slam_pos, hold_dur)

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
	start_action("e_sanctuary", &"scepter_sanctuary", data.get_duration("e_sanctuary", 0.45), false, false)

	_ensure_minions_alive()
	# 若近衛正處於 Q 嘲諷駐守（SKILL_HOLD）、跳躍中或距英雄 > 3.5m，立即強制召回再展開雙光環
	if is_instance_valid(guardian_minion):
		var g_dist: float = Vector2(guardian_minion.global_position.x - hero.global_position.x, guardian_minion.global_position.z - hero.global_position.z).length()
		if guardian_minion.is_in_skill_hold() or g_dist > 3.5 or guardian_minion.is_leaping:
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

	# 視覺：天降審判 Sprite 序列幀光柱＋衝擊圈（取代純色 disc 與程式光柱）
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_holy_judgment_1x8.png", pos + Vector3(0.0, 1.65, 0.0), 8, 16.0, 0.0175, Vector3.RIGHT, hero.get_parent())
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_holy_ring_wave_1x6.png", Vector3(pos.x, 0.12, pos.z), 6, 16.0, 0.018, Vector3.RIGHT, hero.get_parent(), Color(1.1, 1.0, 0.72, 0.95), true)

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

	# 聖光化身 10.0s 倒數（乘算 Engine.time_scale；結束移除剩餘吸收護盾與光環並提示）
	if holy_avatar_timer > 0.0:
		holy_avatar_timer = maxf(0.0, holy_avatar_timer - delta)
		if holy_avatar_timer <= 0.0:
			holy_energy = 0.0
			if is_instance_valid(hero) and hero.has_method("clear_absorb_shield"):
				hero.call("clear_absorb_shield")
			_clear_avatar_ring()
			if is_instance_valid(hero):
				GameEvents.counter_triggered.emit("聖光化身結束", hero.global_position + Vector3(0.0, 2.35, 0.0))
			print("[Scepter] 聖光化身結束")
			emit_hud_telemetry()

	# 雙子聖域／聖光化身基礎恢復光環結算與周身特效更新
	_tick_sanctuary_and_avatar_auras(delta, unscaled_dt)
	_update_guard_barrier_vfx(unscaled_dt)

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
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_SMEAR_GOLD, hero.global_position + _move_dir_locked * (data.primary_range * 0.55) + Vector3(0.0, 0.95, 0.0), _move_dir_locked, hero.get_parent())
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, data.primary_range, 62.0, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("light", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "聖槌%d %.1fx" % [step_idx, mult]) > 0.0:
			any_hit = true
	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("light", 2.0))


func _tick_sanctuary_and_avatar_auras(delta: float, unscaled_dt: float = 0.016) -> void:
	if sanctuary_timer > 0.0:
		sanctuary_timer = maxf(0.0, sanctuary_timer - delta)
		if sanctuary_timer <= 0.0:
			sanctuary_is_lone = false
			if is_instance_valid(guardian_minion):
				guardian_minion.set_sanctuary_ring_visible(false)
			if is_instance_valid(cleric_minion):
				cleric_minion.set_sanctuary_ring_visible(false)

	var avatar_on: bool = is_holy_avatar_active()
	_update_avatar_regen_ring(avatar_on, unscaled_dt)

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

	# 1. 精準格擋（前 0.5s 真實時間，按住不刷新；成功清除重舉 CD、+8 耐力、釋放 3.2m 360° 擊退波、連彈能量再減半）
	if _perfect_guard_timer > 0.0 and not _perfect_guard_consumed:
		var is_chain_during_invincible: bool = float(hero.get("realtime_invincible_timer")) > 0.0
		_perfect_guard_consumed = true
		_perfect_guard_timer = 0.0
		skill_cooldowns_remaining["rmb"] = 0.0
		hero.call("add_resonance", data.get_resonance_gain("perfect_guard", 9.0))
		hero.call("restore_stamina", data.get_param("perfect_guard_stamina_restore", 8.0))
		hero.call("grant_realtime_invincibility", data.get_param("perfect_guard_invincible", 1.0))
		interrupt_attacker(packet.attacker, "PERFECT GUARD")
		_fire_perfect_guard_holy_wave()
		# 若能量已滿 (>= 99.9) 鎖定就緒，直接啟動 10.0s 聖光化身並扣能歸零；否則累積聖光能量（1.0s 無敵內連彈再 ×0.5）
		if not _try_activate_holy_avatar_if_ready():
			var pg_energy: float = data.get_param("holy_energy_perfect_guard", 35.0)
			if is_chain_during_invincible:
				pg_energy *= data.get_param("perfect_guard_chain_energy_mult", 0.5)
			add_holy_energy(pg_energy)
		emit_hud_telemetry()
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
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_shield_guard_barrier_loop_1x6.png", hero.global_position + get_hero_aim_dir() * 0.65 + Vector3(0.0, 1.0, 0.0), 6, 20.0, 0.010, get_hero_aim_dir(), hero.get_parent())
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


## 精準格擋 360° 環形聖光波（半徑 3.2m：0.1x 傷害、擊退周圍敵人、強制中斷輕型敵人並給予 0.8s 輕微硬直）
func _fire_perfect_guard_holy_wave() -> void:
	if not is_instance_valid(hero) or data == null:
		return
	var wave_radius: float = data.get_param("perfect_guard_wave_radius", 3.2)
	var wave_mult: float = data.get_param("perfect_guard_wave_mult", 0.1)
	var wave_kb: float = data.get_param("perfect_guard_wave_knockback", 2.4)
	var wave_stagger: float = data.get_param("perfect_guard_wave_stagger", 0.8)
	var wave_dmg: float = get_hero_base_attack() * wave_mult
	var origin: Vector3 = hero.global_position

	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_holy_ring_wave_1x6.png", Vector3(origin.x, 0.12, origin.z), 6, 18.0, 0.0175, Vector3.RIGHT, hero.get_parent(), Color(1.15, 1.05, 0.75, 0.98), true)

	for e in get_enemy_targets():
		var dist: float = Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z).length()
		if dist > wave_radius + get_target_radius(e):
			continue
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, wave_dmg, 0.0, false, wave_kb)
		pkt.causes_hitstun = false
		pkt.set_source_position(origin)
		pkt.hit_style = "weak"
		if e.has_method("receive_damage"):
			e.call("receive_damage", pkt)
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", "聖光彈反波")
		if e.has_method("apply_light_stagger"):
			e.call("apply_light_stagger", wave_stagger)


func _spawn_expanding_holy_ring(origin: Vector3, target_radius: float, col: Color, duration: float) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var ring := MeshInstance3D.new()
	ring.add_to_group("arena_transient_fx")
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(ring)
	ring.global_position = Vector3(origin.x, 0.14, origin.z)
	ring.scale = Vector3(0.55, 1.0, 0.55)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_radius, 1.0, target_radius), duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)


func _update_guard_barrier_vfx(unscaled_dt: float) -> void:
	if not _is_guarding or not is_instance_valid(hero):
		if is_instance_valid(_guard_barrier_sprite):
			_guard_barrier_sprite.visible = false
		return
	if not is_instance_valid(_guard_barrier_sprite):
		var tex: Texture2D = load("res://assets/vfx/gapfill/vfx_holy_barrier_loop_1x6.png") as Texture2D
		if tex == null:
			return
		_guard_barrier_sprite = Sprite3D.new()
		_guard_barrier_sprite.name = "ScepterGuardBarrierVFX"
		_guard_barrier_sprite.texture = tex
		_guard_barrier_sprite.hframes = 6
		_guard_barrier_sprite.vframes = 1
		_guard_barrier_sprite.pixel_size = 0.0115
		_guard_barrier_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_guard_barrier_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_guard_barrier_sprite.shaded = false
		_guard_barrier_sprite.transparent = true
		_guard_barrier_sprite.no_depth_test = true
		_guard_barrier_sprite.render_priority = 40
		_guard_barrier_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hero.add_child(_guard_barrier_sprite)
	_guard_barrier_sprite.visible = true
	_guard_barrier_sprite.position = Vector3(0.0, 1.0, 0.0) + get_hero_aim_dir() * 0.45
	_guard_barrier_elapsed += unscaled_dt
	_guard_barrier_sprite.frame = int(_guard_barrier_elapsed * 14.0) % 6
	_guard_barrier_sprite.modulate = Color(1.25, 1.12, 0.72, 0.96) if _perfect_guard_timer > 0.0 else Color(0.85, 0.95, 1.0, 0.85)


func _update_avatar_regen_ring(show_ring: bool, unscaled_dt: float = 0.016) -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	if show_ring:
		if not is_instance_valid(_avatar_vfx_root):
			_build_avatar_vfx()
		_avatar_vfx_time += maxf(0.0, unscaled_dt)
		_avatar_vfx_root.global_position = Vector3(hero.global_position.x, 0.0, hero.global_position.z)
		if is_instance_valid(_avatar_aura_sprite):
			_avatar_aura_sprite.frame = int(_avatar_vfx_time * 12.0) % 6
	else:
		_clear_avatar_ring()


func _build_avatar_vfx() -> void:
	_avatar_vfx_root = Node3D.new()
	_avatar_vfx_root.name = "HolyAvatarVFX"
	_avatar_vfx_root.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(_avatar_vfx_root)

	# 聖光化身正式 Sprite3D 循環光環（取代純色 Mesh／Torus／粒子）
	var aura_tex: Texture2D = load("res://assets/vfx/gapfill/vfx_holy_avatar_aura_loop_1x6.png") as Texture2D
	if aura_tex != null:
		_avatar_aura_sprite = Sprite3D.new()
		_avatar_aura_sprite.texture = aura_tex
		_avatar_aura_sprite.hframes = 6
		_avatar_aura_sprite.vframes = 1
		_avatar_aura_sprite.pixel_size = 0.0135
		_avatar_aura_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_avatar_aura_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_avatar_aura_sprite.shaded = false
		_avatar_aura_sprite.transparent = true
		_avatar_aura_sprite.no_depth_test = true
		_avatar_aura_sprite.render_priority = 39
		_avatar_aura_sprite.position = Vector3(0.0, 1.05, 0.0)
		_avatar_aura_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_avatar_vfx_root.add_child(_avatar_aura_sprite)

	# 地面 4.5m 恢復光環貼地 Sprite3D
	var sanct_tex: Texture2D = load("res://assets/vfx/gapfill/minion_cleric_sanctuary_loop_1x6.png") as Texture2D
	if sanct_tex != null:
		var ground_sp := Sprite3D.new()
		ground_sp.texture = sanct_tex
		ground_sp.hframes = 6
		ground_sp.vframes = 1
		ground_sp.pixel_size = 0.024
		ground_sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		ground_sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		ground_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ground_sp.shaded = false
		ground_sp.transparent = true
		ground_sp.no_depth_test = true
		ground_sp.render_priority = 11
		ground_sp.position = Vector3(0.0, 0.07, 0.0)
		ground_sp.modulate = Color(1.15, 1.02, 0.65, 0.72)
		ground_sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_avatar_vfx_root.add_child(ground_sp)
	return

	var r: float = data.get_param("aura_radius", 4.5)

	# 1. 4.5m 基礎回血光環邊界（外圈亮金環＋柔和微光圓盤）
	_avatar_regen_ring = MeshInstance3D.new()
	var outer_torus := TorusMesh.new()
	outer_torus.inner_radius = maxf(0.2, r - 0.18)
	outer_torus.outer_radius = r
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.albedo_color = Color(1.0, 0.94, 0.45, 0.72)
	outer_torus.material = outer_mat
	_avatar_regen_ring.mesh = outer_torus
	_avatar_regen_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_avatar_regen_ring.position = Vector3(0.0, 0.06, 0.0)
	_avatar_vfx_root.add_child(_avatar_regen_ring)

	var fill_disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = r
	disc_mesh.bottom_radius = r
	disc_mesh.height = 0.02
	var disc_mat := StandardMaterial3D.new()
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.albedo_color = Color(1.0, 0.96, 0.62, 0.13)
	disc_mesh.material = disc_mat
	fill_disc.mesh = disc_mesh
	fill_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill_disc.position = Vector3(0.0, 0.03, 0.0)
	_avatar_vfx_root.add_child(fill_disc)

	# 2. 主角周身金白色護體光柱輪廓
	_avatar_glow_col = MeshInstance3D.new()
	var col_mesh := CylinderMesh.new()
	col_mesh.top_radius = 0.72
	col_mesh.bottom_radius = 0.92
	col_mesh.height = 2.05
	var col_mat := StandardMaterial3D.new()
	col_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	col_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	col_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	col_mat.albedo_color = Color(1.0, 0.97, 0.74, 0.22)
	col_mesh.material = col_mat
	_avatar_glow_col.mesh = col_mesh
	_avatar_glow_col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_avatar_glow_col.position = Vector3(0.0, 1.05, 0.0)
	_avatar_vfx_root.add_child(_avatar_glow_col)

	# 3. 腳邊與腰際雙層金白光環
	_avatar_halo_lower = MeshInstance3D.new()
	var lo_t := TorusMesh.new()
	lo_t.inner_radius = 0.82
	lo_t.outer_radius = 0.98
	var lo_mat := StandardMaterial3D.new()
	lo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lo_mat.albedo_color = Color(1.0, 0.98, 0.75, 0.88)
	lo_t.material = lo_mat
	_avatar_halo_lower.mesh = lo_t
	_avatar_halo_lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_avatar_halo_lower.position = Vector3(0.0, 0.14, 0.0)
	_avatar_vfx_root.add_child(_avatar_halo_lower)

	_avatar_halo_mid = MeshInstance3D.new()
	var mid_t := TorusMesh.new()
	mid_t.inner_radius = 0.68
	mid_t.outer_radius = 0.80
	var mid_mat := StandardMaterial3D.new()
	mid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mid_mat.albedo_color = Color(1.0, 0.96, 0.62, 0.78)
	mid_t.material = mid_mat
	_avatar_halo_mid.mesh = mid_t
	_avatar_halo_mid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_avatar_halo_mid.position = Vector3(0.0, 1.05, 0.0)
	_avatar_vfx_root.add_child(_avatar_halo_mid)

	# 4. 8 顆螺旋上升金白聖光粒子
	_avatar_particles.clear()
	var orb_mat := StandardMaterial3D.new()
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	orb_mat.albedo_color = Color(1.0, 0.99, 0.82, 0.94)
	for _i in range(8):
		var orb := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.08
		sp.height = 0.16
		sp.material = orb_mat
		orb.mesh = sp
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_avatar_vfx_root.add_child(orb)
		_avatar_particles.append(orb)


func _clear_avatar_ring() -> void:
	if is_instance_valid(_avatar_vfx_root):
		_avatar_vfx_root.queue_free()
	_avatar_vfx_root = null
	_avatar_halo_lower = null
	_avatar_halo_mid = null
	_avatar_glow_col = null
	_avatar_regen_ring = null
	_avatar_particles.clear()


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
		var sh: float = float(hero.get("absorb_shield")) if is_instance_valid(hero) else 0.0
		var sh_max: float = float(hero.get("max_absorb_shield")) if is_instance_valid(hero) else 0.0
		var sh_str: String = "護盾 %.0f/%.0f" % [sh, sh_max] if sh > 0.5 else "護盾 0/%.0f" % sh_max
		energy_txt = "★ 聖光化身 (%.1fs) | %s | 0耐霸體/免暈/減傷20%%" % [holy_avatar_timer, sh_str]
	elif is_holy_avatar_ready():
		energy_txt = "聖光 100.0/100 【化身就緒! Q/E/R 或精準格擋啟動】"
	else:
		energy_txt = "聖光 %.1f/100" % holy_energy

	var sanc_txt: String = ""
	if sanctuary_timer > 0.0:
		sanc_txt = " | %s %.1fs" % ["孤軍聖域" if sanctuary_is_lone else "雙子聖域", sanctuary_timer]

	var guard_cd_rem: float = get_skill_cooldown_remaining("rmb")
	var guard_cd_txt: String = " | 重舉CD %.1fs" % guard_cd_rem if (not _is_guarding and guard_cd_rem > 0.05) else ""

	if _is_channeling_r:
		var ratio: float = clampf(_r_channel_elapsed / maxf(0.1, data.get_param("r_max_channel", 1.5)), 0.0, 1.0)
		var mult_now: float = lerpf(data.get_move_mult("r_judgment_min", 1.5), data.get_move_mult("r_judgment_max", 2.2), ratio)
		return "權杖+盾 | %s | 天降審判導引 %.0f%% (%.2fx，放開 R 轟落 / 右鍵或 Space 取消)%s%s" % [energy_txt, ratio * 100.0, mult_now, sanc_txt, guard_cd_txt]
	if _is_guarding:
		return "權杖+盾 | %s | %s%s" % [energy_txt, "精準格擋窗!" if _perfect_guard_timer > 0.0 else "常規格擋 (移速50%)", sanc_txt]
	return "權杖+盾 | %s | 雙隨從協同 | 連段 %d/3%s%s" % [energy_txt, combo_step, sanc_txt, guard_cd_txt]
