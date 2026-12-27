class_name WeaponRapierBuckler
extends WeaponBase
## #4 細劍+盾槍 — 強化小墊步位移分離與零距離黑火藥／霰彈特殊彈（對齊企劃書 5.5 / 9.2 節修正定案）
## - 輕三連：強化小墊步與側滑位移（1.85m，嚴格取自 WASD move_dir，與滑鼠 aim_dir 徹底分離）
## - 主動招架：0.75s（耗 7.5 耐），前 0.50s 精準招架填「特殊彈藥（霰彈）」＋共鳴 +5；走完保底填「普通鉛彈」
## - 特殊彈藥：寬錐形霰彈槍表現與判定（±48°、4.2m、多彈片擴散彈道與濃白煙）

enum AmmoType {
	EMPTY = 0,
	LEAD = 1,
	SPECIAL = 2,
}

const AMMO_NAMES: Array[String] = ["未裝填", "普通鉛彈", "特殊彈藥(霰彈)"]

var ammo: AmmoType = AmmoType.EMPTY
var _move_hit_fired: bool = false
var _step_dir_locked: Vector3 = Vector3.RIGHT   # 僅負責小墊步／側滑位移（來自 move_dir）
var _aim_dir_locked: Vector3 = Vector3.RIGHT    # 僅負責刺擊／開槍判定（來自 aim_dir）
var _parry_active: bool = false
var _parry_triggered: bool = false
var _is_recoil_sliding: bool = false
var _recoil_timer: float = 0.0
var _recoil_dir: Vector3 = Vector3.LEFT


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_parry_active = false
	_parry_triggered = false
	_is_recoil_sliding = false
	_recoil_timer = 0.0


func on_interrupted() -> void:
	super.on_interrupted()


func handle_input(_delta: float) -> void:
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
	# 精準招架後 1.0s 窗口：免費（0 耐力）小墊步貼胸轟發特殊彈藥（霰彈）
	if has_counter_followup("rapier_parry") and (inp == "heavy" or inp == "light_heavy") and ammo != AmmoType.EMPTY:
		clear_counter_followup()
		_start_shield_gun_blast(true)
		return

	if inp == "light_heavy":
		if ammo != AmmoType.EMPTY:
			_start_shield_gun_blast(false)
		else:
			_start_active_parry()
		return

	if inp == "light":
		_start_rapier_thrust()
		return

	if inp == "heavy":
		_start_active_parry()


func _start_rapier_thrust() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	combo_step = (combo_step % 3) + 1
	# 嚴格向量分離：小墊步／側滑取 WASD move_dir（無輸入才 fallback aim_dir）；刺擊固定朝向 aim_dir
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	_step_dir_locked = md if md.length_squared() > 0.001 else _aim_dir_locked
	_move_hit_fired = false
	var move_key: String = "light_%d" % combo_step
	var dur: float = 0.42 if combo_step == 1 else (0.44 if combo_step == 2 else 0.52)
	start_action(move_key, &"rapier_combo", dur, false)
	spawn_temp_vfx_disc(hero.global_position, 0.55, Color(0.75, 0.88, 1.0, 0.35), 0.16)


func _start_active_parry() -> void:
	if not hero.call("spend_stamina", data.get_param("parry_stamina_cost", 7.5)):
		return
	combo_step = 0
	_aim_dir_locked = get_hero_aim_dir()
	_parry_active = true
	_parry_triggered = false
	start_action("parry", &"rapier_parry", data.get_param("parry_total_duration", 0.75), false)


func _start_shield_gun_blast(is_parry_followup: bool) -> void:
	if ammo == AmmoType.EMPTY:
		return
	if not is_parry_followup and not hero.call("spend_stamina", data.heavy_stamina_cost):
		return
	combo_step = 0
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	_step_dir_locked = _aim_dir_locked if is_parry_followup else (md if md.length_squared() > 0.001 else Vector3.ZERO)
	_move_hit_fired = false
	_is_recoil_sliding = false
	start_action("gun_followup" if is_parry_followup else "gun_blast", &"rapier_gun_blast", 0.56, false)


func _tick_weapon(delta: float, _unscaled_dt: float) -> void:
	if _is_recoil_sliding:
		_recoil_timer -= delta
		if _recoil_timer <= 0.0:
			_is_recoil_sliding = false

	if not is_busy:
		return

	action_elapsed += delta
	match current_move_id:
		"light_1", "light_2", "light_3":
			# 強化小墊步與左右側滑位移體感（1.85m 於前 0.22s 快速平滑滑步）
			var step_dur: float = 0.22
			var lunge_dist: float = data.get_param("lunge_distance", 1.85)
			if action_elapsed < step_dur:
				var falloff: float = clampf(1.0 - (action_elapsed / step_dur) * 0.45, 0.35, 1.0)
				action_velocity = _step_dir_locked * ((lunge_dist / step_dur) * 1.25 * falloff)
			else:
				action_velocity = Vector3.ZERO

			var hit_time: float = 0.20 if current_move_id == "light_3" else 0.16
			if not _move_hit_fired and action_elapsed >= hit_time:
				_move_hit_fired = true
				_fire_rapier_thrust(current_move_id)

		"parry":
			action_velocity = Vector3.ZERO
			var active_win: float = data.get_param("parry_active_window", 0.50)
			if action_elapsed >= active_win:
				_parry_active = false
			if action_elapsed >= action_duration:
				if ammo == AmmoType.EMPTY:
					ammo = AmmoType.LEAD
				_parry_active = false
				finish_action()
				return

		"gun_blast", "gun_followup":
			if _is_recoil_sliding:
				var ratio: float = clampf(_recoil_timer / 0.20, 0.0, 1.0)
				var recoil_dist: float = data.get_param("recoil_distance", 1.65)
				action_velocity = _recoil_dir * (((2.0 * recoil_dist) / 0.20) * ratio)
			elif current_move_id == "gun_followup" and action_elapsed < 0.12:
				action_velocity = _step_dir_locked * 8.5
			else:
				action_velocity = Vector3.ZERO

			if not _move_hit_fired and action_elapsed >= 0.14:
				_move_hit_fired = true
				_fire_shield_gun_hitscan()

	if action_elapsed >= action_duration:
		finish_action()


func _fire_rapier_thrust(move_key: String) -> void:
	var reach: float = data.primary_range   # 2.2m
	var dmg: float = get_hero_base_attack() * data.get_move_mult(move_key, 0.8)
	var p0: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
	spawn_temp_vfx_beam(p0, p0 + _aim_dir_locked * reach, 0.20, Color(0.85, 0.95, 1.0, 0.80), 0.18)
	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, reach, 28.0, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("melee", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "細劍刺擊 %.1fx" % data.get_move_mult(move_key, 0.8)) > 0.0:
			any_hit = true
	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("light", 2.0))


## 盾槍 Hitscan：普通鉛彈 ±25° 單發／特殊彈藥 ±48° 寬錐形霰彈槍多彈片擴散
func _fire_shield_gun_hitscan() -> void:
	var fired_ammo: AmmoType = ammo
	ammo = AmmoType.EMPTY
	if fired_ammo == AmmoType.EMPTY:
		return

	var is_special: bool = fired_ammo == AmmoType.SPECIAL
	var base_mult: float = data.get_move_mult("special_shot", 1.8) if is_special else data.get_move_mult("lead_shot", 1.2)
	var stun_mult: float = data.get_stun_mult("special_shot", 2.0) if is_special else data.get_stun_mult("lead_shot", 1.0)
	var max_range: float = data.get_param("shotgun_range", 4.2) if is_special else data.secondary_range
	var cone_deg: float = data.get_param("shotgun_cone_deg", 48.0) if is_special else data.get_param("gun_cone_deg", 25.0)
	var pb_ratio: float = data.get_param("point_blank_ratio", 0.35)
	var mid_ratio: float = data.get_param("mid_ratio", 0.70)

	# 視覺回饋：特殊彈採霰彈槍寬扇形＋7 道擴散彈片＋濃白黑火藥煙霧
	var muzzle: Vector3 = hero.global_position + Vector3(0.0, 0.9, 0.0) + _aim_dir_locked * 0.55
	if is_special:
		spawn_temp_vfx_sector(hero.global_position, _aim_dir_locked, max_range, cone_deg, Color(1.0, 0.88, 0.45, 0.48), 0.26)
		var pellets: int = int(data.get_param("shotgun_pellet_beams", 7.0))
		for i in range(pellets):
			var frac: float = (float(i) / float(maxi(1, pellets - 1))) * 2.0 - 1.0
			var pellet_dir: Vector3 = _aim_dir_locked.rotated(Vector3.UP, deg_to_rad(frac * cone_deg * 0.9))
			spawn_temp_vfx_beam(muzzle, muzzle + pellet_dir * max_range, 0.11, Color(1.0, 0.94, 0.65, 0.88), 0.18)
		# 多團濃白黑火藥煙霧
		spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 1.2, 1.85, Color(0.96, 0.96, 0.96, 0.72), 0.38)
		spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 2.1, 1.35, Color(0.92, 0.92, 0.92, 0.55), 0.42)
	else:
		spawn_temp_vfx_beam(muzzle, muzzle + _aim_dir_locked * max_range, 0.50, Color(1.0, 0.92, 0.70, 0.65), 0.18)
		spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 1.0, 1.15, Color(0.95, 0.95, 0.95, 0.62), 0.30)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, max_range, cone_deg, true)
	var any_hit: bool = false
	var any_point_blank: bool = false

	for t in hits:
		var net_dist: float = compute_net_distance(t)
		var ratio: float = clampf(net_dist / max_range, 0.0, 1.0)
		var dist_mult: float = 0.25
		var kb: float = 0.0
		var style: String = "weak"
		var zone_tag: String = "遠距 0.25x"

		if ratio <= pb_ratio:
			dist_mult = data.get_param("point_blank_mult", 1.8)
			kb = 3.0
			style = "crit"
			zone_tag = "貼胸轟發 1.8x (%.2fm)" % net_dist
			any_point_blank = true
		elif ratio <= mid_ratio:
			dist_mult = data.get_param("mid_mult", 0.70)
			kb = 1.5
			style = "normal"
			zone_tag = "中距 0.7x (%.2fm)" % net_dist
		else:
			dist_mult = data.get_param("far_mult", 0.25)
			zone_tag = "遠距 0.25x (%.2fm)" % net_dist

		var final_dmg: float = get_hero_base_attack() * base_mult * dist_mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, final_dmg, stun_mult, true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s %s" % ["霰彈特殊彈" if is_special else "鉛彈", zone_tag]) > 0.0:
			any_hit = true

	if any_point_blank or is_special:
		_is_recoil_sliding = true
		_recoil_timer = 0.20
		_recoil_dir = -_aim_dir_locked

	if any_hit:
		if is_special:
			hero.call("add_resonance", data.get_resonance_gain("special_point_blank", 9.0))
		else:
			hero.call("add_resonance", data.get_resonance_gain("lead_hit", 5.0))


func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if not _parry_active or _parry_triggered:
		return {"handled": false}

	_parry_triggered = true
	_parry_active = false
	ammo = AmmoType.SPECIAL
	hero.call("add_resonance", data.get_resonance_gain("parry_success", 5.0))
	interrupt_attacker(packet.attacker, "PARRY")
	spawn_temp_vfx_disc(hero.global_position, 2.2, Color(0.55, 0.90, 1.0, 0.75), 0.24)
	open_counter_followup("rapier_parry", data.get_param("followup_window", 1.0), true)
	finish_action()
	return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "PARRY"}


func get_weapon_status_text() -> String:
	var ammo_str: String = AMMO_NAMES[int(ammo)]
	if has_counter_followup("rapier_parry"):
		return "細劍+盾槍 | [%s] | 招架追擊窗 %.2fs（右鍵免費霰彈貼胸轟發）" % [ammo_str, counter_followup_timer]
	if _parry_active:
		return "細劍+盾槍 | 主動招架判定中!"
	return "細劍+盾槍 | [%s] | 連段 %d/3" % [ammo_str, combo_step]
