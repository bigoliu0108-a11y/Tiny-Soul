class_name WeaponScepterShield
extends WeaponBase
## #1 權杖+盾 — 支援光環與精準格擋（對齊企劃書 5.2 / 9.2 節修正定案）
## - 橫掃聖擊：標準前方扇形判定（±65°）＋ 扇形視覺提示。
## - 聖光祈禱：導引期間可自由移動（移速 -50%，耗耐 7.5/s）；放開重擊後的 0.6 秒（真實時間）具精準格擋窗。

var _move_hit_fired: bool = false
var _move_dir_locked: Vector3 = Vector3.RIGHT
var _is_guarding: bool = false
var _is_praying: bool = false
var _perfect_guard_timer: float = 0.0           # 舉盾起始 0.5s 真實時間窗
var _post_prayer_pg_timer: float = 0.0          # 聖光祈禱放開重擊後 0.6s 真實時間窗
var _perfect_guard_consumed: bool = false

## 雙光環系統（跟隨英雄，同類刷新不疊加、異類［恢復＋加速］可同時並存）
var regen_aura_timer: float = 0.0
var haste_aura_timer: float = 0.0
var _aura_pulse_accum: float = 0.0
var _regen_ring_mesh: MeshInstance3D = null
var _haste_ring_mesh: MeshInstance3D = null


func on_unequip() -> void:
	super.on_unequip()
	_clear_auras()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_is_guarding = false
	_is_praying = false
	_perfect_guard_timer = 0.0
	_post_prayer_pg_timer = 0.0
	_perfect_guard_consumed = false


func _clear_auras() -> void:
	regen_aura_timer = 0.0
	haste_aura_timer = 0.0
	_aura_pulse_accum = 0.0
	if is_instance_valid(_regen_ring_mesh):
		_regen_ring_mesh.queue_free()
		_regen_ring_mesh = null
	if is_instance_valid(_haste_ring_mesh):
		_haste_ring_mesh.queue_free()
		_haste_ring_mesh = null


func handle_input(_delta: float) -> void:
	if _is_guarding:
		if has_counter_followup("scepter_pg") and Input.is_action_just_pressed("attack_heavy"):
			_is_guarding = false
			is_busy = false
			clear_counter_followup()
			_start_shockwave()
			return
		if not Input.is_action_pressed("attack_heavy"):
			_is_guarding = false
			finish_action()
		return

	# 聖光祈禱導引中：可自由移動 (-50%)，放開右鍵釋放聖光脈衝並開啟 0.6s 精準格擋窗
	if _is_praying:
		if not Input.is_action_pressed("attack_heavy"):
			_release_holy_pulse()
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
	# 精準格擋後 1.0s 真實時間窗口按重擊 → 免費（0 耐力）聖光震波
	if has_counter_followup("scepter_pg") and (inp == "heavy" or inp == "light_heavy"):
		clear_counter_followup()
		_start_shockwave()
		return

	if inp == "light_heavy":
		_start_guard()
		return

	if inp == "light":
		_start_light_attack()
		return

	if inp == "heavy":
		match combo_step:
			1:
				_start_holy_sweep()
			2:
				_start_war_cry()
			3:
				_start_prayer()
			_:
				_start_guard()


func _start_light_attack() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	combo_step = (combo_step % 3) + 1
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("light", &"scepter_light", 0.50, false)


func _start_guard() -> void:
	combo_step = 0
	_is_guarding = true
	_perfect_guard_timer = data.get_param("perfect_guard_window", 0.50)
	_perfect_guard_consumed = false
	start_action("guard", &"scepter_guard", 99.0, false)


func _start_shockwave() -> void:
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("shockwave", &"scepter_shockwave", 0.58, false)


func _start_holy_sweep() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("holy_sweep", &"scepter_holy_sweep", 0.56, false)


func _start_war_cry() -> void:
	if not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	start_action("war_cry", &"scepter_war_cry", 0.62, false)


func _start_prayer() -> void:
	if not hero.call("can_spend_stamina", 1.0):
		return
	combo_step = 0
	_is_praying = true
	# 精準格擋改至放開重擊後 0.6s，起始不再開啟
	_perfect_guard_timer = 0.0
	_post_prayer_pg_timer = 0.0
	_perfect_guard_consumed = false
	start_action("prayer", &"scepter_prayer", 99.0, false)


func _release_holy_pulse() -> void:
	_is_praying = false
	_move_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	# 持續光環放開重擊後開啟 0.6 秒真實時間精準格擋窗
	_post_prayer_pg_timer = data.get_param("prayer_post_perfect_guard_window", 0.60)
	_perfect_guard_consumed = false
	start_action("holy_pulse", &"scepter_shockwave", 0.58, false)


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	if _perfect_guard_timer > 0.0:
		_perfect_guard_timer = maxf(0.0, _perfect_guard_timer - unscaled_dt)
	if _post_prayer_pg_timer > 0.0:
		_post_prayer_pg_timer = maxf(0.0, _post_prayer_pg_timer - unscaled_dt)

	_tick_auras(delta)

	if not is_busy:
		return

	if _is_guarding:
		action_velocity = Vector3.ZERO
		return

	if _is_praying:
		action_velocity = Vector3.ZERO
		# 祈禱導引：每秒消耗 7.5 耐力並持續刷新恢復光環（可自由移動 -50%）
		var drain: float = data.get_param("prayer_stamina_per_sec", 7.5) * delta
		regen_aura_timer = maxf(regen_aura_timer, 0.6)
		var cur_stam: float = float(hero.get("current_stamina"))
		if cur_stam <= 0.0:
			_release_holy_pulse()
		else:
			hero.call("spend_stamina", drain)
			if float(hero.get("current_stamina")) <= 0.0:
				_release_holy_pulse()
		return

	action_elapsed += delta
	match current_move_id:
		"light":
			if not _move_hit_fired and action_elapsed >= 0.20:
				_move_hit_fired = true
				_fire_melee("light", data.primary_range, 60.0, data.get_stun_mult("light", 1.0), 0.0, Color(1.0, 0.9, 0.45, 0.45), true)

		"holy_sweep":
			if not _move_hit_fired and action_elapsed >= 0.22:
				_move_hit_fired = true
				_fire_holy_sweep()

		"war_cry":
			if not _move_hit_fired and action_elapsed >= 0.24:
				_move_hit_fired = true
				_activate_haste_aura(data.get_param("aura_duration", 5.0))
				_fire_melee("war_cry", 3.2, 180.0, data.get_stun_mult("war_cry", 1.5), 1.5, Color(1.0, 0.92, 0.35, 0.55), false)
				hero.call("add_resonance", data.get_resonance_gain("war_cry", 2.0))

		"shockwave":
			if not _move_hit_fired and action_elapsed >= 0.18:
				_move_hit_fired = true
				_activate_regen_aura(data.get_param("aura_duration", 5.0))
				_fire_melee("shockwave", 3.6, 180.0, data.get_stun_mult("shockwave", 1.5), 3.0, Color(0.55, 1.0, 0.65, 0.65), false, "crit")

		"holy_pulse":
			if not _move_hit_fired and action_elapsed >= 0.18:
				_move_hit_fired = true
				_fire_melee("holy_pulse", 3.8, 180.0, data.get_stun_mult("holy_pulse", 1.5), 1.5, Color(1.0, 0.95, 0.55, 0.65), false, "crit")

	if action_elapsed >= action_duration:
		finish_action()


func _fire_melee(
	move_key: String,
	max_range: float,
	half_angle: float,
	stun_mult: float,
	kb_dist: float,
	color: Color,
	grant_light_res: bool,
	style: String = "normal"
) -> void:
	var dmg: float = get_hero_base_attack() * data.get_move_mult(move_key, 1.0)
	if half_angle >= 179.0:
		spawn_temp_vfx_disc(hero.global_position, max_range, color, 0.24)
	else:
		spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, max_range + HERO_COLLISION_RADIUS, half_angle, color, 0.22)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, max_range, half_angle, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, stun_mult, true, kb_dist)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s %.1fx" % [move_key, data.get_move_mult(move_key, 1.0)]) > 0.0:
			any_hit = true
	if any_hit and grant_light_res:
		hero.call("add_resonance", data.get_resonance_gain("light", 2.0))


## 橫掃聖擊：標準前方扇形判定（±65°）與 3D 扇形視覺提示
func _fire_holy_sweep() -> void:
	var half_angle: float = data.get_param("holy_sweep_half_angle_deg", 65.0)
	var sweep_range: float = 2.5
	var dmg: float = get_hero_base_attack() * data.get_move_mult("holy_sweep", 1.0)
	spawn_temp_vfx_sector(hero.global_position, _move_dir_locked, sweep_range + HERO_COLLISION_RADIUS, half_angle, Color(1.0, 0.88, 0.35, 0.60), 0.26)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _move_dir_locked, sweep_range, half_angle, true)
	var hit_count: int = 0
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("holy_sweep", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "橫掃聖擊(扇形±%.0f°) 1.0x" % half_angle) > 0.0:
			hit_count += 1
	if hit_count > 0:
		var gain: float = data.get_resonance_gain("holy_sweep_base", 3.0) + float(hit_count - 1) * data.get_resonance_gain("holy_sweep_per_extra", 3.0)
		gain = minf(gain, data.get_resonance_gain("holy_sweep_cap", 12.0))
		hero.call("add_resonance", gain)


func _activate_regen_aura(duration: float) -> void:
	regen_aura_timer = maxf(regen_aura_timer, duration)


func _activate_haste_aura(duration: float) -> void:
	haste_aura_timer = maxf(haste_aura_timer, duration)


func _tick_auras(delta: float) -> void:
	if regen_aura_timer > 0.0:
		regen_aura_timer = maxf(0.0, regen_aura_timer - delta)
	if haste_aura_timer > 0.0:
		haste_aura_timer = maxf(0.0, haste_aura_timer - delta)

	_update_aura_ring_visuals()

	if regen_aura_timer <= 0.0 and haste_aura_timer <= 0.0:
		_aura_pulse_accum = 0.0
		return

	_aura_pulse_accum += delta
	if _aura_pulse_accum < 0.25:
		return
	_aura_pulse_accum = 0.0

	var radius: float = data.get_param("aura_radius", 4.5)
	var r_sq: float = radius * radius
	for ally in get_ally_targets(true):
		var a := Vector2(ally.global_position.x, ally.global_position.z)
		var h := Vector2(hero.global_position.x, hero.global_position.z)
		if a.distance_squared_to(h) <= r_sq:
			var sm: StatusManager = ally.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				if regen_aura_timer > 0.0:
					sm.apply_status("regen_aura", 0.65, 4.0)
				if haste_aura_timer > 0.0:
					sm.apply_status("haste", 0.65)


func _update_aura_ring_visuals() -> void:
	if not is_instance_valid(hero) or hero.get_parent() == null:
		return
	var radius: float = data.get_param("aura_radius", 4.5)
	if regen_aura_timer > 0.0:
		if not is_instance_valid(_regen_ring_mesh):
			_regen_ring_mesh = _create_aura_ring(radius, Color(0.35, 1.0, 0.55, 0.26))
		_regen_ring_mesh.global_position = Vector3(hero.global_position.x, 0.04, hero.global_position.z)
	elif is_instance_valid(_regen_ring_mesh):
		_regen_ring_mesh.queue_free()
		_regen_ring_mesh = null

	if haste_aura_timer > 0.0:
		if not is_instance_valid(_haste_ring_mesh):
			_haste_ring_mesh = _create_aura_ring(radius * 0.92, Color(1.0, 0.92, 0.35, 0.26))
		_haste_ring_mesh.global_position = Vector3(hero.global_position.x, 0.05, hero.global_position.z)
	elif is_instance_valid(_haste_ring_mesh):
		_haste_ring_mesh.queue_free()
		_haste_ring_mesh = null


func _create_aura_ring(radius: float, color: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.1, radius - 0.14)
	torus.outer_radius = radius
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	torus.material = mat
	inst.mesh = torus
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(inst)
	return inst


## 精準格擋（舉盾起始 0.5s／聖光祈禱放開重擊後 0.6s）與常規格擋（±75° 減傷 80%，扣 7.5 耐，不足破防）
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}

	var has_pg_window: bool = (_is_guarding and _perfect_guard_timer > 0.0) or (_post_prayer_pg_timer > 0.0)
	if not has_pg_window and not _is_guarding:
		return {"handled": false}

	# 正面 ±75° 扇形判定（dot >= cos(75°)）
	var to_source := -packet.compute_knockback_dir(hero.global_position)
	if to_source.length_squared() > 0.0001:
		var cos_limit: float = cos(deg_to_rad(data.get_param("frontal_cone_deg", 75.0)))
		if get_hero_aim_dir().dot(to_source) < cos_limit:
			return {"handled": false}

	# 1. 精準格擋（免耐、免傷、斷招、共鳴 +18、強化友軍、1.0s 真實無敵、免費聖光震波窗）
	if has_pg_window and not _perfect_guard_consumed:
		_perfect_guard_consumed = true
		_perfect_guard_timer = 0.0
		_post_prayer_pg_timer = 0.0
		hero.call("add_resonance", data.get_resonance_gain("perfect_guard", 18.0))
		hero.call("grant_realtime_invincibility", data.get_param("perfect_guard_invincible", 1.0))
		interrupt_attacker(packet.attacker, "PERFECT GUARD")
		_buff_nearby_allies_on_perfect_guard()
		spawn_temp_vfx_disc(hero.global_position, 2.8, Color(1.0, 0.95, 0.45, 0.75), 0.28)
		open_counter_followup("scepter_pg", 1.0, true)
		return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "PERFECT GUARD"}

	# 2. 常規格擋（不足 7.5 耐力則破防吃全傷）
	if _is_guarding:
		var guard_cost: float = data.get_param("guard_stamina_cost", 7.5)
		var cur_stam: float = float(hero.get("current_stamina"))
		if cur_stam >= guard_cost:
			hero.call("spend_stamina", guard_cost)
			spawn_temp_vfx_disc(hero.global_position + get_hero_aim_dir() * 0.7, 0.9, Color(0.55, 0.85, 1.0, 0.55), 0.16)
			return {
				"handled": true,
				"damage_multiplier": 1.0 - data.get_param("guard_damage_reduction", 0.80),
				"no_hitstun": true,
				"counter_type": "GUARD",
			}
		else:
			_is_guarding = false
			finish_action()
			GameEvents.counter_triggered.emit("GUARD BREAK", hero.global_position + Vector3(0.0, 2.1, 0.0))
			return {"handled": false}

	return {"handled": false}


func _buff_nearby_allies_on_perfect_guard() -> void:
	var radius: float = data.get_param("aura_radius", 4.5)
	var r_sq: float = radius * radius
	for ally in get_ally_targets(true):
		if ally.global_position.distance_squared_to(hero.global_position) <= r_sq:
			var sm: StatusManager = ally.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				sm.apply_status("empower", 4.0)
				sm.apply_status("haste", 4.0)


## 舉盾與聖光祈禱導引期間皆允許移動（移速 -50%）
func is_action_blocking_movement() -> bool:
	if _is_guarding or _is_praying:
		return false
	return is_busy


func get_move_speed_multiplier() -> float:
	if _is_guarding:
		return data.get_param("guard_move_speed_mult", 0.50)
	if _is_praying:
		return data.get_param("prayer_move_speed_mult", 0.50)
	return 1.0


func get_weapon_status_text() -> String:
	var auras: Array[String] = []
	if regen_aura_timer > 0.0:
		auras.append("恢復光環 %.1fs" % regen_aura_timer)
	if haste_aura_timer > 0.0:
		auras.append("加速光環 %.1fs" % haste_aura_timer)
	var aura_str: String = " | " + "+".join(auras) if not auras.is_empty() else ""
	if has_counter_followup("scepter_pg"):
		return "權杖+盾 | 精準格擋窗 %.2fs（右鍵免費聖光震波）%s" % [counter_followup_timer, aura_str]
	if _post_prayer_pg_timer > 0.0 and not _perfect_guard_consumed:
		return "權杖+盾 | 祈禱收招精準格擋窗 %.2fs!%s" % [_post_prayer_pg_timer, aura_str]
	if _is_guarding:
		return "權杖+盾 | %s%s" % ["精準格擋窗!" if _perfect_guard_timer > 0.0 else "常規格擋中 (移速50%%)", aura_str]
	if _is_praying:
		return "權杖+盾 | 聖光祈禱導引中 (可移動50%%，放開後0.6s精準格擋)%s" % aura_str
	return "權杖+盾 | 連段 %d/3%s" % [combo_step, aura_str]
