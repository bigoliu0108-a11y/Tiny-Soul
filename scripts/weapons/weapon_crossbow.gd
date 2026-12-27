class_name WeaponCrossbow
extends WeaponBase
## #3 十字弓 — 無屬性貫穿引爆器與 7 種鍊金反應（對齊企劃書 5.4 / 7.2 / 9.2 節重構定案）
## - 右鍵零硬直切換拋投藥瓶（毒 → 冰 → 火）
## - 左鍵短按 <=0.18s 拋投藥瓶鋪場（0.1x 不累暈，留 4.0s 藥劑池）
## - 左鍵長按 >0.18s 讀條 0.55s 上弦 或 翻滾 0.25s～0.50s 精準裝填（+5 共鳴）→ 裝填無屬性純物理貫穿弩箭 (1.4x)
## - 對友軍穿透：刷新既有解藥 HoT / 冰霜護甲 / 武器增傷時間
## - 對敵軍穿透：依既有毒／冰／火 Debuff 組合觸發 7 種鍊金反應並清除參與 Debuff，寫入 3.0s alchemy_reaction_cooldown 防無限引爆

enum AlchemyType {
	POISON = 0,
	FROST = 1,
	FLAME = 2,
}

const ALCHEMY_NAMES: Array[String] = ["毒藥劑", "寒冰藥劑", "火焰藥劑"]
const ALCHEMY_COLORS: Array[Color] = [
	Color(0.65, 0.30, 0.95, 0.55),
	Color(0.35, 0.80, 1.00, 0.55),
	Color(1.00, 0.45, 0.18, 0.55),
]

var current_alchemy: AlchemyType = AlchemyType.POISON
var is_loaded: bool = false

var _holding_light_for_reload: bool = false
var _light_hold_time: float = 0.0
var _roll_reload_used_this_dodge: bool = false
var _switch_anim_flash_timer: float = 0.0

## 場上進行中之拋投藥瓶、藥劑池、毒火餘燼池與無屬性貫穿弩箭
var _active_flasks: Array[Dictionary] = []
var _active_pools: Array[Dictionary] = []
var _active_embers: Array[Dictionary] = []
var _active_bolts: Array[Dictionary] = []


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_holding_light_for_reload = false
	_light_hold_time = 0.0
	_switch_anim_flash_timer = 0.0


func on_dodge_started() -> void:
	super.on_dodge_started()
	_roll_reload_used_this_dodge = false


## 翻滾精準裝填：閃避 0.25s～0.50s 黃金區間按左鍵 → 瞬間上弦並回復共鳴 +5
func on_dodge_frame(dodge_elapsed: float) -> void:
	if _roll_reload_used_this_dodge or is_loaded:
		return
	var min_t: float = data.get_param("roll_reload_min", 0.25)
	var max_t: float = data.get_param("roll_reload_max", 0.50)
	if dodge_elapsed >= min_t and dodge_elapsed <= max_t and Input.is_action_just_pressed("attack_light"):
		_roll_reload_used_this_dodge = true
		is_loaded = true
		hero.call("add_resonance", data.get_resonance_gain("roll_reload", 5.0))
		if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
			hero.call("play_weapon_animation", &"xbow_roll_reload")
		GameEvents.counter_triggered.emit("ROLL RELOAD", hero.global_position + Vector3(0.0, 2.0, 0.0))


func handle_input(_delta: float) -> void:
	# 右鍵單按：零硬直循環切換拋投藥瓶（毒 → 冰 → 火）
	if Input.is_action_just_pressed("attack_heavy"):
		_cycle_alchemy()

	# 已上弦：左鍵發射無屬性純物理貫穿弩箭（引爆器）
	if is_loaded:
		if not is_busy and Input.is_action_just_pressed("attack_light"):
			_fire_pierce_shot()
		return

	# 未上弦：左鍵按住 <= 0.18s 放開拋投藥瓶，> 0.18s 轉入常規 0.55s 上弦
	if not is_busy and not _holding_light_for_reload:
		if Input.is_action_just_pressed("attack_light"):
			_holding_light_for_reload = true
			_light_hold_time = 0.0
	elif _holding_light_for_reload:
		if not Input.is_action_pressed("attack_light"):
			var held: float = _light_hold_time
			_holding_light_for_reload = false
			_light_hold_time = 0.0
			if held <= data.get_param("tap_threshold", 0.18):
				_start_throw_potion()


func _cycle_alchemy() -> void:
	current_alchemy = ((int(current_alchemy) + 1) % 3) as AlchemyType
	if not is_busy:
		_switch_anim_flash_timer = 0.22
		var anim: StringName = &"xbow_switch_frost" if current_alchemy == AlchemyType.FROST else &"xbow_switch_flame"
		if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
			hero.call("play_weapon_animation", anim)


func _start_throw_potion() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	start_action("throw_potion", &"xbow_throw_potion", 0.38, false)
	_spawn_thrown_flask(current_alchemy)


func _start_regular_reload() -> void:
	_holding_light_for_reload = false
	_light_hold_time = 0.0
	start_action("reload", &"xbow_reload", data.get_param("reload_duration", 0.55), false)


func _fire_pierce_shot() -> void:
	if not hero.call("spend_stamina", data.light_stamina_cost):
		return
	is_loaded = false
	start_action("pierce_shot", &"xbow_pierce_shot", 0.38, false)
	_spawn_piercing_bolt()


func _process(delta: float) -> void:
	_tick_flasks(delta)
	_tick_pools(delta)
	_tick_embers(delta)
	_tick_bolts(delta)


func _tick_weapon(delta: float, _unscaled_dt: float) -> void:
	if _switch_anim_flash_timer > 0.0:
		_switch_anim_flash_timer = maxf(0.0, _switch_anim_flash_timer - delta)

	if _holding_light_for_reload:
		_light_hold_time += delta
		if _light_hold_time > data.get_param("tap_threshold", 0.18):
			_start_regular_reload()

	if not is_busy:
		return

	action_elapsed += delta
	if current_move_id == "reload":
		if not Input.is_action_pressed("attack_light"):
			finish_action()
			return
		if action_elapsed >= action_duration:
			is_loaded = true
			finish_action()
			return

	if action_elapsed >= action_duration:
		finish_action()


func _spawn_thrown_flask(alchemy: AlchemyType) -> void:
	var start_pos: Vector3 = hero.global_position + Vector3(0.0, 1.0, 0.0)
	var target_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var delta_xz := Vector3(target_pt.x - hero.global_position.x, 0.0, target_pt.z - hero.global_position.z)
	var max_d: float = data.get_param("throw_max_dist", 8.0)
	if delta_xz.length() > max_d:
		delta_xz = delta_xz.normalized() * max_d
	var end_pos := Vector3(hero.global_position.x + delta_xz.x, 0.0, hero.global_position.z + delta_xz.z)
	end_pos.x = clampf(end_pos.x, -ArenaManager.ARENA_HALF_EXTENT + 0.5, ArenaManager.ARENA_HALF_EXTENT - 0.5)
	end_pos.z = clampf(end_pos.z, -ArenaManager.ARENA_HALF_EXTENT + 0.5, ArenaManager.ARENA_HALF_EXTENT - 0.5)

	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18
	sph.height = 0.36
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = ALCHEMY_COLORS[int(alchemy)]
	sph.material = mat
	orb.mesh = sph
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(orb)
	orb.global_position = start_pos

	_active_flasks.append({
		"node": orb,
		"start": start_pos,
		"end": end_pos,
		"elapsed": 0.0,
		"duration": data.get_param("throw_flight_time", 0.45),
		"alchemy": alchemy,
	})


func _tick_flasks(delta: float) -> void:
	for i in range(_active_flasks.size() - 1, -1, -1):
		var f: Dictionary = _active_flasks[i]
		f["elapsed"] = float(f["elapsed"]) + delta
		var t: float = clampf(float(f["elapsed"]) / float(f["duration"]), 0.0, 1.0)
		var pos: Vector3 = (f["start"] as Vector3).lerp(f["end"] as Vector3, t)
		pos.y += sin(t * PI) * 2.4
		var node: MeshInstance3D = f["node"] as MeshInstance3D
		if is_instance_valid(node):
			node.global_position = pos
		if t >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			_on_flask_landed(f["end"] as Vector3, f["alchemy"] as AlchemyType)
			_active_flasks.remove_at(i)


func _on_flask_landed(land_pos: Vector3, alchemy: AlchemyType) -> void:
	var pool_r: float = data.get_param("pool_radius", 2.2)
	var impact_dmg: float = get_hero_base_attack() * data.get_move_mult("throw_potion", 0.1)

	# 落地 0.1x 輕微衝擊傷（is_direct_hit = false，不累暈、共鳴 +0）
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - land_pos.x, e.global_position.z - land_pos.z).length()
		if d <= pool_r + get_target_radius(e):
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, impact_dmg, 0.0, false, 0.0)
			pkt.set_source_position(land_pos)
			pkt.causes_hitstun = false
			pkt.hit_style = "weak"
			if e.has_method("receive_damage"):
				e.call("receive_damage", pkt)

	var disc := _create_ground_pool_disc(land_pos, pool_r, ALCHEMY_COLORS[int(alchemy)], 0.03)
	_active_pools.append({
		"node": disc,
		"pos": land_pos,
		"radius": pool_r,
		"alchemy": alchemy,
		"remaining": data.get_param("pool_duration", 4.0),
		"tick_accum": 0.5,
	})


func _create_ground_pool_disc(pos: Vector3, radius: float, color: Color, y_height: float) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.04
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	cyl.material = mat
	disc.mesh = cyl
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(disc)
	disc.global_position = Vector3(pos.x, y_height, pos.z)
	return disc


func _tick_pools(delta: float) -> void:
	var intensity: float = data.get_param("pool_intensity", 0.65)
	for i in range(_active_pools.size() - 1, -1, -1):
		var p: Dictionary = _active_pools[i]
		p["remaining"] = float(p["remaining"]) - delta
		p["tick_accum"] = float(p["tick_accum"]) + delta
		if float(p["tick_accum"]) >= 0.5:
			p["tick_accum"] = float(p["tick_accum"]) - 0.5
			_apply_pool_tick(p["pos"] as Vector3, float(p["radius"]), p["alchemy"] as AlchemyType, intensity)
		if float(p["remaining"]) <= 0.0:
			var n: MeshInstance3D = p["node"] as MeshInstance3D
			if is_instance_valid(n):
				n.queue_free()
			_active_pools.remove_at(i)


func _apply_pool_tick(center: Vector3, radius: float, alchemy: AlchemyType, intensity: float) -> void:
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
		if d <= radius + get_target_radius(e):
			var sm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				match alchemy:
					AlchemyType.POISON:
						sm.apply_status("poison", 6.0 * intensity, 2.0 * intensity)
						sm.apply_status("poison_weaken", 6.0 * intensity)
					AlchemyType.FROST:
						sm.apply_status("chill", 4.0 * intensity, -1.0, intensity)
					AlchemyType.FLAME:
						sm.apply_status("burn", 5.0 * intensity, 3.0 * intensity)

	for a in get_ally_targets(true):
		var d: float = Vector2(a.global_position.x - center.x, a.global_position.z - center.z).length()
		if d <= radius + get_target_radius(a):
			var sm: StatusManager = a.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				match alchemy:
					AlchemyType.POISON:
						sm.apply_status("antidote_hot", 6.0 * intensity, 2.5 * intensity)
					AlchemyType.FROST:
						sm.apply_status("frost_armor", 4.0 * intensity)
					AlchemyType.FLAME:
						sm.apply_status("empower", 5.0 * intensity)


## 爆破類鍊金反應發生於藥劑池範圍內時，立即蒸發／摧毀該藥劑池（防無限引爆）
func _evaporate_pools_in_radius(center: Vector3, blast_radius: float) -> void:
	for i in range(_active_pools.size() - 1, -1, -1):
		var p: Dictionary = _active_pools[i]
		var pool_pos: Vector3 = p["pos"] as Vector3
		var pool_r: float = float(p["radius"])
		var dist: float = Vector2(pool_pos.x - center.x, pool_pos.z - center.z).length()
		if dist <= blast_radius + pool_r:
			var n: MeshInstance3D = p["node"] as MeshInstance3D
			if is_instance_valid(n):
				n.queue_free()
			spawn_temp_vfx_disc(pool_pos, pool_r * 0.85, Color(0.95, 0.95, 0.95, 0.45), 0.25)
			_active_pools.remove_at(i)


## 毒＋火「瘴氣爆燃」殘留 2.5s 小型毒火餘燼（每 0.5s 結算微弱燃燒）
func _spawn_ember_zone(center: Vector3) -> void:
	var r: float = 1.8
	var disc := _create_ground_pool_disc(center, r, Color(0.95, 0.42, 0.20, 0.42), 0.04)
	_active_embers.append({
		"node": disc,
		"pos": center,
		"radius": r,
		"remaining": data.get_param("ember_duration", 2.5),
		"tick_accum": 0.0,
	})


func _tick_embers(delta: float) -> void:
	for i in range(_active_embers.size() - 1, -1, -1):
		var em: Dictionary = _active_embers[i]
		em["remaining"] = float(em["remaining"]) - delta
		em["tick_accum"] = float(em["tick_accum"]) + delta
		if float(em["tick_accum"]) >= 0.5:
			em["tick_accum"] = float(em["tick_accum"]) - 0.5
			var pos: Vector3 = em["pos"] as Vector3
			var rad: float = float(em["radius"])
			for e in get_enemy_targets():
				var d: float = Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
				if d <= rad + get_target_radius(e):
					var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.GROUND_AOE, 2.5, 0.0, false, 0.0)
					pkt.set_source_position(pos)
					pkt.causes_hitstun = false
					pkt.hit_style = "dot"
					if e.has_method("receive_damage"):
						e.call("receive_damage", pkt)
		if float(em["remaining"]) <= 0.0:
			var n: MeshInstance3D = em["node"] as MeshInstance3D
			if is_instance_valid(n):
				n.queue_free()
			_active_embers.remove_at(i)


## 發射無屬性純物理貫穿弩箭（1.4x，不自帶元素，作為 Debuff 引爆器）
func _spawn_piercing_bolt() -> void:
	var dir: Vector3 = get_hero_aim_dir()
	var start_pos: Vector3 = hero.global_position + Vector3(0.0, 0.9, 0.0) + dir * 0.6

	var bolt_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.14, 0.95)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.96, 1.0, 1.0) # 無屬性純白銀色弩箭
	box.material = mat
	bolt_mesh.mesh = box
	bolt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(bolt_mesh)
	bolt_mesh.global_position = start_pos
	bolt_mesh.look_at(start_pos + dir, Vector3.UP)

	_active_bolts.append({
		"node": bolt_mesh,
		"pos": start_pos,
		"dir": dir,
		"traveled": 0.0,
		"max_dist": data.get_param("bolt_range", 11.0),
		"speed": data.get_param("bolt_speed", 28.0),
		"hit_set": [],
	})


func _tick_bolts(delta: float) -> void:
	for i in range(_active_bolts.size() - 1, -1, -1):
		var b: Dictionary = _active_bolts[i]
		var step: float = float(b["speed"]) * delta
		var old_pos: Vector3 = b["pos"] as Vector3
		var new_pos: Vector3 = old_pos + (b["dir"] as Vector3) * step
		b["pos"] = new_pos
		b["traveled"] = float(b["traveled"]) + step

		var node: MeshInstance3D = b["node"] as MeshInstance3D
		if is_instance_valid(node):
			node.global_position = new_pos

		_check_bolt_hits(b, old_pos, new_pos)

		var out_of_arena: bool = absf(new_pos.x) >= ArenaManager.ARENA_HALF_EXTENT or absf(new_pos.z) >= ArenaManager.ARENA_HALF_EXTENT
		if float(b["traveled"]) >= float(b["max_dist"]) or out_of_arena:
			if is_instance_valid(node):
				node.queue_free()
			_active_bolts.remove_at(i)


func _check_bolt_hits(b: Dictionary, p0: Vector3, p1: Vector3) -> void:
	var hit_set: Array = b["hit_set"]
	var phys_dmg: float = get_hero_base_attack() * data.get_move_mult("pierce_shot", 1.4)

	# 1. 對敵軍穿透：先結算 1.4x 無屬性純物理貫穿傷，再依 Debuff 組合觸發 7 種鍊金反應
	for e in get_enemy_targets():
		if hit_set.has(e):
			continue
		if _point_segment_dist_xz(e.global_position, p0, p1) <= get_target_radius(e) + 0.35:
			hit_set.append(e)
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, phys_dmg, data.get_stun_mult("pierce_shot", 1.0), true, 0.0)
			pkt.set_source_position(p0)
			if e.has_method("receive_damage"):
				e.call("receive_damage", pkt)
			hero.call("add_resonance", data.get_resonance_gain("pierce_shot", 5.0))
			_try_trigger_alchemy_reaction(e)

	# 2. 對友軍穿透：不觸發負面爆破，改為刷新既有之解藥 HoT / 冰霜護甲 / 武器增傷剩餘時間
	for a in get_ally_targets(false):
		if hit_set.has(a):
			continue
		if _point_segment_dist_xz(a.global_position, p0, p1) <= get_target_radius(a) + 0.35:
			hit_set.append(a)
			var sm: StatusManager = a.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				var refreshed: bool = false
				if sm.refresh_existing_status("antidote_hot", 6.0):
					refreshed = true
				if sm.refresh_existing_status("frost_armor", 4.0):
					refreshed = true
				if sm.refresh_existing_status("empower", 5.0):
					refreshed = true
				if refreshed:
					spawn_temp_vfx_disc(a.global_position, 1.0, Color(0.45, 1.0, 0.65, 0.55), 0.20)


## 7 種鍊金反應總樞紐（含 3.0s 防無限引爆冷卻與反應 Debuff 清除）
func _try_trigger_alchemy_reaction(target_var: Variant) -> void:
	if target_var == null or not is_instance_valid(target_var) or not (target_var is Node3D):
		return
	var target: Node3D = target_var as Node3D
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null:
		return

	if not sm.can_trigger_alchemy_reaction():
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "純物理貫穿 1.4x (鍊金反應冷卻中)")
		return

	var has_poison: bool = sm.has_status("poison")
	var has_ice: bool = sm.has_status("chill")
	var has_fire: bool = sm.has_status("burn")

	if not has_poison and not has_ice and not has_fire:
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "純物理貫穿 1.4x (無鍊金印記)")
		return

	# 清除所有參與本次反應的 Debuff，並立即啟動 3.0s 鍊金反應冷卻
	if has_poison:
		sm.remove_status("poison")
		sm.remove_status("poison_weaken")
	if has_ice:
		sm.remove_status("chill")
	if has_fire:
		sm.remove_status("burn")
	sm.start_alchemy_reaction_cooldown(data.get_param("reaction_cooldown", 3.0))
	hero.call("add_resonance", data.get_resonance_gain("detonate", 6.0))

	var pos: Vector3 = target.global_position
	var spread_r: float = data.get_param("spread_radius", 3.0)
	var blast_r: float = data.get_param("blast_radius", 2.8)
	var chaos_r: float = data.get_param("chaos_radius", 3.5)

	# 7. 毒＋冰＋火（三重）→ 混沌鍊金・煉獄崩解
	if has_poison and has_ice and has_fire:
		_evaporate_pools_in_radius(pos, chaos_r)
		spawn_temp_vfx_disc(pos, chaos_r, Color(0.95, 0.25, 0.85, 0.80), 0.36)
		GameEvents.counter_triggered.emit("煉獄崩解 3.2x!!", pos + Vector3(0.0, 2.3, 0.0))
		var dmg: float = get_hero_base_attack() * data.get_move_mult("chaos_collapse", 3.2)
		for e in get_enemy_targets():
			var d: float = Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
			if d <= chaos_r + get_target_radius(e):
				var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("chaos_collapse", 2.5), false, 3.0)
				pkt.set_source_position(pos)
				pkt.allow_stun_accumulation = true
				pkt.ignore_damage_reduction = true   # 真實衝擊傷（無視護甲／減傷）
				pkt.hit_style = "crit"
				if e.has_method("receive_damage"):
					e.call("receive_damage", pkt)
				var esm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
				if esm != null:
					esm.apply_status("alchemy_vulnerable", 4.0)
					esm.start_alchemy_reaction_cooldown(data.get_param("reaction_cooldown", 3.0))
				if e.has_method("set_last_hit_note"):
					e.call("set_last_hit_note", "混沌鍊金・煉獄崩解 3.2x (真實傷+脆弱4s)")
		return

	# 5. 冰＋火（雙重）→ 熱脹碎裂
	if has_ice and has_fire:
		_evaporate_pools_in_radius(pos, blast_r)
		spawn_temp_vfx_disc(pos, blast_r, Color(0.65, 0.90, 1.0, 0.78), 0.30)
		GameEvents.counter_triggered.emit("熱脹碎裂 2.2x!", pos + Vector3(0.0, 2.2, 0.0))
		var dmg: float = get_hero_base_attack() * data.get_move_mult("thermal_shatter", 2.2)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("thermal_shatter", 2.0), false, 1.5)
		pkt.set_source_position(hero.global_position)
		pkt.allow_stun_accumulation = true   # 2.0x 暈眩倍率（破防斷招用）
		pkt.hit_style = "crit"
		if target.has_method("receive_damage"):
			target.call("receive_damage", pkt)
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "熱脹碎裂 2.2x (2.0x 暈眩破防)")
		return

	# 4. 毒＋火（雙重）→ 瘴氣爆燃
	if has_poison and has_fire:
		_evaporate_pools_in_radius(pos, blast_r)
		spawn_temp_vfx_disc(pos, blast_r, Color(0.95, 0.45, 0.25, 0.75), 0.30)
		GameEvents.counter_triggered.emit("瘴氣爆燃 1.8x!", pos + Vector3(0.0, 2.2, 0.0))
		_deal_aoe_blast(pos, blast_r, data.get_move_mult("miasma_blast", 1.8), "瘴氣爆燃 1.8x")
		_spawn_ember_zone(pos)
		return

	# 6. 毒＋冰（雙重）→ 凝霜毒結晶
	if has_poison and has_ice:
		spawn_temp_vfx_disc(pos, spread_r, Color(0.55, 0.78, 1.0, 0.65), 0.28)
		GameEvents.counter_triggered.emit("凝霜毒結晶!", pos + Vector3(0.0, 2.2, 0.0))
		sm.apply_status("freeze", 2.5)
		_spread_plague(pos, spread_r, "凝霜毒結晶 (擴散中毒+降防)")
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "凝霜毒結晶 (凍結2.5s + 3m擴散)")
		return

	# 3. 火（單一）→ 燃燒爆破
	if has_fire:
		_evaporate_pools_in_radius(pos, blast_r)
		spawn_temp_vfx_disc(pos, blast_r, Color(1.0, 0.42, 0.12, 0.75), 0.28)
		GameEvents.counter_triggered.emit("燃燒爆破 1.8x!", pos + Vector3(0.0, 2.2, 0.0))
		_deal_aoe_blast(pos, blast_r, data.get_move_mult("fire_blast", 1.8), "燃燒爆破 1.8x")
		return

	# 2. 冰（單一）→ 深度凍結
	if has_ice:
		spawn_temp_vfx_disc(pos, 1.8, Color(0.35, 0.85, 1.0, 0.72), 0.26)
		var froze: bool = sm.apply_status("freeze", 4.0)
		GameEvents.counter_triggered.emit("深度凍結 4s!" if froze else "冰控遞減免疫", pos + Vector3(0.0, 2.2, 0.0))
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "深度凍結 4.0s" if froze else "深度凍結遭 8s 遞減免疫")
		return

	# 1. 毒（單一）→ 疫病擴散（不造成大爆破，強制擴散中毒＋降防/降攻至 3.0m）
	if has_poison:
		spawn_temp_vfx_disc(pos, spread_r, Color(0.68, 0.25, 0.95, 0.65), 0.28)
		GameEvents.counter_triggered.emit("疫病擴散!", pos + Vector3(0.0, 2.2, 0.0))
		_spread_plague(pos, spread_r, "疫病擴散 (中毒+降防降攻)")


func _deal_aoe_blast(center: Vector3, radius: float, mult: float, tag: String) -> void:
	var dmg: float = get_hero_base_attack() * mult
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
		if d <= radius + get_target_radius(e):
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, 0.0, false, 1.5)
			pkt.set_source_position(center)
			pkt.hit_style = "crit"
			if e.has_method("receive_damage"):
				e.call("receive_damage", pkt)
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", tag)


func _spread_plague(center: Vector3, radius: float, tag: String) -> void:
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
		if d <= radius + get_target_radius(e):
			var esm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
			if esm != null:
				esm.apply_status("poison", 6.0, 2.0)
				esm.apply_status("poison_weaken", 6.0)
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", tag)


func _point_segment_dist_xz(pt: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(pt.x, pt.z)
	var v := Vector2(a.x, a.z)
	var w := Vector2(b.x, b.z)
	var l2: float = v.distance_squared_to(w)
	if l2 < 0.0001:
		return p.distance_to(v)
	var t: float = clampf((p - v).dot(w - v) / l2, 0.0, 1.0)
	return p.distance_to(v + (w - v) * t)


func is_action_blocking_movement() -> bool:
	if current_move_id == "reload":
		return false
	return is_busy


func get_move_speed_multiplier() -> float:
	if current_move_id == "reload":
		return 0.65
	return 1.0


func get_weapon_status_text() -> String:
	var state_str: String = "已上弦【純物理引爆箭 1/1】" if is_loaded else ("上弦中..." if current_move_id == "reload" else "未上弦 (0/1)")
	return "十字弓 | 藥瓶:[%s] | %s" % [ALCHEMY_NAMES[int(current_alchemy)], state_str]
