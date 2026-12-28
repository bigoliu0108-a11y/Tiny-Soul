class_name ScepterMinion
extends Node3D
## 權杖+盾武器綁定無敵隨從（聖盾近衛 scepter_guardian / 祈光教士 scepter_cleric）
## - 僅隸屬 weapon_minions 群組（嚴格排除於 ally_units / 勝負統計 / RTS F&C / E 孤軍聖域 / 十字弓友軍 Buff）
## - 採純 Node3D 無物理碰撞體，100% 不會對 Layer 2: Player_Body 產生實體阻擋防卡牆角
## - 無敵且預設不可選取（僅受 Q 近衛突襲嘲諷之敵人透過 H1 白名單短暫鎖定，傷害固定回傳 0）
## - 若 res://assets/minions/<id>/ 已放入散圖或 SpriteFrames 則自動載入，否則顯示金白 3D Placeholder

const BLINK_RECALL_DISTANCE: float = 12.0

var role: String = "guardian"                   # "guardian" / "cleric"
var owner_weapon: WeaponScepterShield = null
var hero: CharacterBody3D = null
var collision_radius: float = 0.40

var _attack_timer: float = 0.6
var _attack_flash_timer: float = 0.0
var _move_speed: float = 6.2

## Q 近衛跳砸拋物線狀態
var is_leaping: bool = false
var _leap_elapsed: float = 0.0
var _leap_duration: float = 0.34
var _leap_start_pos: Vector3 = Vector3.ZERO
var _leap_end_pos: Vector3 = Vector3.ZERO
var _leap_callback: Callable = Callable()

## E 雙子聖域 4.5m 光環顯示
var _sanctuary_ring: MeshInstance3D = null
var _visual_root: Node3D = null
var _sprite_3d: AnimatedSprite3D = null
var _placeholder_root: Node3D = null
var _label_3d: Label3D = null


func setup(p_role: String, p_weapon: WeaponScepterShield, p_hero: CharacterBody3D) -> void:
	role = p_role
	owner_weapon = p_weapon
	hero = p_hero
	name = "ScepterGuardian" if role == "guardian" else "ScepterCleric"
	add_to_group("weapon_minions")
	_build_visuals()
	_build_sanctuary_ring()
	if is_instance_valid(hero):
		global_position = _compute_ideal_anchor_pos()


func is_untargetable() -> bool:
	return true


func is_alive() -> bool:
	return is_inside_tree() and not is_queued_for_deletion()


## 無敵隨從受擊接口（嘲諷期間敵人攻擊命中固定返還 0 傷、無硬直）
func receive_damage(_packet: DamagePacket) -> float:
	if is_instance_valid(owner_weapon):
		owner_weapon.spawn_temp_vfx_disc(global_position, 0.9, Color(1.0, 0.94, 0.55, 0.55), 0.14)
	return 0.0


func take_damage(_amount: float = 0.0) -> float:
	return 0.0


func set_sanctuary_ring_visible(show_ring: bool, radius: float = 4.5, is_lone: bool = false) -> void:
	if not is_instance_valid(_sanctuary_ring):
		return
	_sanctuary_ring.visible = show_ring
	if show_ring and _sanctuary_ring.mesh is TorusMesh:
		var torus: TorusMesh = _sanctuary_ring.mesh as TorusMesh
		torus.inner_radius = maxf(0.2, radius - 0.14)
		torus.outer_radius = radius
		var mat: StandardMaterial3D = torus.material as StandardMaterial3D
		if mat != null:
			if role == "guardian":
				mat.albedo_color = Color(1.0, 0.85, 0.30, 0.42) if is_lone else Color(0.45, 0.82, 1.0, 0.32)
			else:
				mat.albedo_color = Color(1.0, 0.92, 0.38, 0.42) if is_lone else Color(0.55, 1.0, 0.72, 0.32)


func instant_recall_to_hero() -> void:
	is_leaping = false
	_leap_callback = Callable()
	if is_instance_valid(hero):
		global_position = _compute_ideal_anchor_pos()
		if is_instance_valid(owner_weapon):
			owner_weapon.spawn_temp_vfx_disc(global_position, 1.2, Color(1.0, 0.94, 0.55, 0.65), 0.22)


func start_leap_slam(target_pos: Vector3, on_land: Callable) -> void:
	is_leaping = true
	_leap_elapsed = 0.0
	_leap_duration = 0.34
	_leap_start_pos = Vector3(global_position.x, 0.0, global_position.z)
	_leap_end_pos = _clamp_arena_pos(target_pos)
	_leap_callback = on_land
	_play_anim(&"leap_slam")


func play_cast_visual() -> void:
	_attack_flash_timer = 0.25
	_play_anim(&"cast_aura")


func _process(delta: float) -> void:
	if not is_instance_valid(hero) or not is_instance_valid(owner_weapon):
		queue_free()
		return

	# 英雄死亡時保持待機不動
	if int(hero.get("current_state")) == 8:
		return

	if _attack_flash_timer > 0.0:
		_attack_flash_timer = maxf(0.0, _attack_flash_timer - delta)

	# 1. Q 近衛跳砸拋物線期間
	if is_leaping:
		_tick_leap(delta)
		return

	# 2. 超距 > 12.0m 自動閃現回防（企劃書 5.2 節）
	var dist_to_hero: float = Vector2(global_position.x - hero.global_position.x, global_position.z - hero.global_position.z).length()
	if dist_to_hero > BLINK_RECALL_DISTANCE:
		instant_recall_to_hero()
		return

	# 3. 索敵與自動普攻（化身期攻速 +50% 並附加 1.8m 聖光震波）
	var avatar_active: bool = owner_weapon.is_holy_avatar_active()
	var atk_speed_mult: float = 1.5 if avatar_active else 1.0
	var base_interval: float = 1.4 if role == "guardian" else 1.6
	var attack_range: float = 2.4 if role == "guardian" else 3.0
	var engage_radius: float = 4.2 if role == "guardian" else 4.8

	var target: Node3D = _find_nearest_enemy(engage_radius)
	var desired_pos: Vector3 = _compute_ideal_anchor_pos()
	if target != null and role == "guardian":
		# 近衛會在錨點附近主動迎擊近距離敵人，但不過度遠離英雄
		var to_t := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
		var stand_dist: float = collision_radius + owner_weapon.get_target_radius(target) + 0.75
		if to_t.length() > stand_dist:
			var step_target: Vector3 = target.global_position - to_t.normalized() * stand_dist
			if step_target.distance_to(hero.global_position) <= 5.5:
				desired_pos = step_target

	# 平滑移動至定位點
	var move_vec := Vector3(desired_pos.x - global_position.x, 0.0, desired_pos.z - global_position.z)
	var move_dist: float = move_vec.length()
	if move_dist > 0.12:
		var step: float = minf(move_dist, _move_speed * delta)
		global_position = _clamp_arena_pos(global_position + move_vec.normalized() * step)
		_update_facing(move_vec.x)
		if _attack_flash_timer <= 0.0:
			_play_anim(&"run")
	elif _attack_flash_timer <= 0.0:
		_play_anim(&"idle")

	# 普攻冷卻倒數與結算
	_attack_timer -= delta * atk_speed_mult
	if _attack_timer <= 0.0 and target != null:
		var net_d: float = _compute_net_dist_to(target)
		if net_d <= attack_range:
			_execute_minion_attack(target, avatar_active)
			_attack_timer = base_interval

	# 視覺回饋（攻擊瞬間微跳＋化身金光）
	if is_instance_valid(_visual_root):
		_visual_root.position.y = 0.14 * (_attack_flash_timer / 0.25) if _attack_flash_timer > 0.0 else 0.0
	if is_instance_valid(_label_3d):
		_label_3d.modulate = Color(1.0, 0.94, 0.42, 1.0) if avatar_active else Color(0.96, 0.94, 0.84, 0.95)


func _tick_leap(delta: float) -> void:
	_leap_elapsed += delta
	var t: float = clampf(_leap_elapsed / maxf(0.05, _leap_duration), 0.0, 1.0)
	var pos: Vector3 = _leap_start_pos.lerp(_leap_end_pos, t)
	pos.y = 0.0
	global_position = pos
	if is_instance_valid(_visual_root):
		_visual_root.position.y = sin(t * PI) * 2.2
	_update_facing(_leap_end_pos.x - _leap_start_pos.x)

	if t >= 1.0:
		is_leaping = false
		if is_instance_valid(_visual_root):
			_visual_root.position.y = 0.0
		var cb: Callable = _leap_callback
		_leap_callback = Callable()
		if cb.is_valid():
			cb.call(_leap_end_pos)


func _execute_minion_attack(target: Node3D, avatar_active: bool) -> void:
	_attack_flash_timer = 0.22
	_update_facing(target.global_position.x - global_position.x)
	_play_anim(&"attack")

	var mult: float = (
		owner_weapon.data.get_move_mult("guardian_attack", 0.5)
		if role == "guardian"
		else owner_weapon.data.get_move_mult("cleric_attack", 0.7)
	)
	var stun_m: float = (
		owner_weapon.data.get_stun_mult("guardian_attack", 2.0)
		if role == "guardian"
		else owner_weapon.data.get_stun_mult("cleric_attack", 1.0)
	)

	var punishable: bool = owner_weapon.is_target_punishable(target)
	var punish_mult: float = owner_weapon.get_punish_damage_multiplier(punishable)
	var dmg: float = owner_weapon.get_hero_base_attack() * mult * punish_mult

	var atk_type: int = DamagePacket.AttackType.MELEE if role == "guardian" else DamagePacket.AttackType.PROJECTILE
	var pkt := DamagePacket.create(hero, "player", atk_type, dmg, stun_m, true, 0.0)
	pkt.set_source_position(global_position)
	pkt.hit_style = "crit" if punishable else "normal"

	if role == "guardian":
		owner_weapon.spawn_temp_vfx_disc(target.global_position, 1.05, Color(1.0, 0.90, 0.42, 0.55), 0.16)
	else:
		owner_weapon.spawn_temp_vfx_beam(global_position + Vector3(0.0, 0.95, 0.0), target.global_position + Vector3(0.0, 0.95, 0.0), 0.34, Color(1.0, 0.95, 0.62, 0.75), 0.18)

	var dealt: float = 0.0
	if target.has_method("receive_damage"):
		dealt = float(target.call("receive_damage", pkt))
		if target.has_method("set_last_hit_note"):
			var tag: String = "近衛敲擊" if role == "guardian" else "教士震波"
			if punishable:
				tag += "(懲戒)"
			target.call("set_last_hit_note", tag)

	# 累積聖光能量（隨從普攻固定 +0 共鳴）
	if dealt > 0.0:
		if role == "guardian":
			var gain: float = (
				owner_weapon.data.get_param("holy_energy_guardian_punish", 8.0)
				if punishable
				else owner_weapon.data.get_param("holy_energy_guardian", 4.0)
			)
			owner_weapon.add_holy_energy(gain)
		else:
			owner_weapon.add_holy_energy(owner_weapon.data.get_param("holy_energy_cleric", 6.0))

	# 聖光化身期：隨從普攻額外附帶 1.8m 聖光震波（is_direct_hit = false）
	if avatar_active:
		var wave_r: float = owner_weapon.data.get_param("avatar_minion_wave_radius", 1.8)
		owner_weapon.spawn_temp_vfx_disc(target.global_position, wave_r, Color(1.0, 0.94, 0.45, 0.50), 0.20)
		var wave_dmg: float = owner_weapon.get_hero_base_attack() * 0.45
		for e in owner_weapon.get_enemy_targets():
			if e == target:
				continue
			var d: float = Vector2(e.global_position.x - target.global_position.x, e.global_position.z - target.global_position.z).length()
			if d <= wave_r + owner_weapon.get_target_radius(e):
				var wpkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, wave_dmg, 0.0, false, 0.0)
				wpkt.set_source_position(target.global_position)
				if e.has_method("receive_damage"):
					e.call("receive_damage", wpkt)


func _compute_ideal_anchor_pos() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var fwd: Vector3 = owner_weapon.get_hero_aim_dir() if is_instance_valid(owner_weapon) else Vector3.RIGHT
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var offset: Vector3
	if role == "guardian":
		# 側前方 1.8m～2.5m（約 2.15m）
		offset = fwd * 1.75 + right * 1.25
	else:
		# 側後方 2.0m～2.8m（約 2.35m）
		offset = -fwd * 1.95 - right * 1.30
	return _clamp_arena_pos(Vector3(hero.global_position.x, 0.0, hero.global_position.z) + offset)


func _find_nearest_enemy(max_dist: float) -> Node3D:
	if not is_instance_valid(owner_weapon):
		return null
	var best: Node3D = null
	var best_d: float = max_dist
	for e in owner_weapon.get_enemy_targets():
		var d: float = _compute_net_dist_to(e)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _compute_net_dist_to(target: Node3D) -> float:
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(target.global_position.x, target.global_position.z)
	var tr: float = owner_weapon.get_target_radius(target) if is_instance_valid(owner_weapon) else 0.35
	return maxf(0.0, a.distance_to(b) - collision_radius - tr)


func _clamp_arena_pos(pos: Vector3) -> Vector3:
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - 0.80
	return Vector3(clampf(pos.x, -lim, lim), 0.0, clampf(pos.z, -lim, lim))


func _update_facing(dx: float) -> void:
	if is_instance_valid(_sprite_3d):
		if dx < -0.05:
			_sprite_3d.flip_h = true
		elif dx > 0.05:
			_sprite_3d.flip_h = false


func _play_anim(anim_name: StringName) -> void:
	if is_instance_valid(_sprite_3d) and _sprite_3d.sprite_frames != null:
		if _sprite_3d.sprite_frames.has_animation(anim_name):
			if _sprite_3d.animation != anim_name:
				_sprite_3d.play(anim_name)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# 優先偵測正式精靈圖目錄 res://assets/minions/<id>/，若尚未放入則自動使用金白 3D Placeholder
	var folder: String = "res://assets/minions/scepter_guardian" if role == "guardian" else "res://assets/minions/scepter_cleric"
	var frames_path: String = "%s/%s_frames.tres" % [folder, "scepter_guardian" if role == "guardian" else "scepter_cleric"]
	if ResourceLoader.exists(frames_path):
		var sf: SpriteFrames = load(frames_path) as SpriteFrames
		if sf != null:
			_sprite_3d = AnimatedSprite3D.new()
			_sprite_3d.sprite_frames = sf
			_sprite_3d.pixel_size = 0.0065
			_sprite_3d.position = Vector3(0.0, 0.98, 0.0)
			_sprite_3d.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			_sprite_3d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			_visual_root.add_child(_sprite_3d)
			_play_anim(&"idle")
			_add_name_label()
			return

	# 金白聖光 3D Placeholder（清晰區分近衛塔盾與教士光輪）
	_placeholder_root = Node3D.new()
	_visual_root.add_child(_placeholder_root)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.98, 0.93, 0.74, 1.0) if role == "guardian" else Color(0.95, 0.97, 1.0, 1.0)
	body_mat.emission_enabled = true
	body_mat.emission = Color(0.55, 0.45, 0.16, 1.0)
	body_mat.emission_energy_multiplier = 0.45

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.84, 0.28, 1.0)
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(0.85, 0.68, 0.18, 1.0)
	gold_mat.emission_energy_multiplier = 0.75

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.34 if role == "guardian" else 0.26
	cap.height = 1.45 if role == "guardian" else 1.50
	cap.material = body_mat
	body.mesh = cap
	body.position = Vector3(0.0, cap.height * 0.5, 0.0)
	_placeholder_root.add_child(body)

	if role == "guardian":
		# 聖盾近衛：厚重金色塔盾
		var shield := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.18, 0.95, 0.62)
		sbox.material = gold_mat
		shield.mesh = sbox
		shield.position = Vector3(0.36, 0.78, 0.0)
		_placeholder_root.add_child(shield)
	else:
		# 祈光教士：頭頂懸浮聖金光輪
		var halo := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.24
		torus.outer_radius = 0.32
		torus.material = gold_mat
		halo.mesh = torus
		halo.position = Vector3(0.0, 1.72, 0.0)
		_placeholder_root.add_child(halo)

	_add_name_label()


func _add_name_label() -> void:
	_label_3d = Label3D.new()
	_label_3d.text = "聖盾近衛" if role == "guardian" else "祈光教士"
	_label_3d.position = Vector3(0.0, 2.02, 0.0)
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 26
	_label_3d.pixel_size = 0.0085
	_label_3d.outline_size = 6
	_label_3d.modulate = Color(1.0, 0.95, 0.75, 0.95)
	add_child(_label_3d)


func _build_sanctuary_ring() -> void:
	_sanctuary_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.36
	torus.outer_radius = 4.50
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.90, 1.0, 0.32)
	torus.material = mat
	_sanctuary_ring.mesh = torus
	_sanctuary_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sanctuary_ring.position = Vector3(0.0, 0.05, 0.0)
	_sanctuary_ring.visible = false
	add_child(_sanctuary_ring)
