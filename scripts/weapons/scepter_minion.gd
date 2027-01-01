class_name ScepterMinion
extends Node3D
## 權杖+盾武器綁定無敵隨從（聖盾近衛 scepter_guardian / 祈光教士 scepter_cleric）
## - 僅隸屬 weapon_minions 群組（嚴格排除於 ally_units / 勝負統計 / RTS F&C / E 孤軍聖域 / 十字弓友軍 Buff）
## - 採純 Node3D 無物理碰撞體，100% 不會對 Layer 2: Player_Body 產生實體阻擋防卡牆角
## - 無敵且預設不可選取（僅受 Q 近衛突襲嘲諷之敵人透過 H1 白名單短暫鎖定，傷害固定回傳 0）
## - 4 層優先權狀態機：
##   1. TELEPORT_LEASH：非 Q 跳躍且非 SKILL_HOLD 時，距英雄 > 12.0m 閃現回防
##   2. SKILL_HOLD：Q 近衛跳砸落地後 taunt_hold_timer = 3.0s 留在落點敲擊與嘲諷，禁止跟隨（E 可強制召回）
##   3. COMBAT：距英雄 近衛 7.5m / 教士 8.5m 內有存活敵即主動迎擊（近衛貼臉、教士 ~3.5m），目標死亡或距英雄 > 10.0m 脫戰
##   4. FOLLOW：無敵且非 SKILL_HOLD 時維持前後陣型（近衛前 2.5～3.0m / 教士後 2.5～3.0m），距站位 > 4.0m 才追隨

enum MinionState {
	TELEPORT_LEASH,
	SKILL_HOLD,
	COMBAT,
	FOLLOW,
}

const DEFAULT_LEASH_DISTANCE: float = 12.0
const DEFAULT_GUARDIAN_ENGAGE_RADIUS: float = 7.5
const DEFAULT_CLERIC_ENGAGE_RADIUS: float = 8.5
const DEFAULT_DISENGAGE_RADIUS: float = 10.0
const DEFAULT_FOLLOW_TRIGGER_DIST: float = 4.0
const DEFAULT_CLERIC_PREFERRED_DIST: float = 3.5

var role: String = "guardian"                   # "guardian" / "cleric"
var owner_weapon: WeaponScepterShield = null
var hero: CharacterBody3D = null
var collision_radius: float = 0.40
var current_state: MinionState = MinionState.FOLLOW

var _attack_timer: float = 0.45
var _attack_flash_timer: float = 0.0
var _move_speed: float = 6.4

## 優先權 2：Q 嘲諷駐守（乘算 Engine.time_scale；E 雙子聖域可強制提前清除並召回）
var taunt_hold_timer: float = 0.0
var _hold_anchor_pos: Vector3 = Vector3.ZERO
var _hold_taunt_pulse_timer: float = 0.0

## 優先權 3：COMBAT 目標鎖定（使用 Variant 防釋放目標型別報錯）
var _combat_target: Variant = null

## 優先權 4：FOLLOW 滯後追隨旗標（超過 4.0m 才啟動追隨，抵達站位 0.55m 內停下）
var _is_following: bool = false

## Q 近衛跳砸拋物線狀態
var is_leaping: bool = false
var _leap_elapsed: float = 0.0
var _leap_duration: float = 0.34
var _leap_start_pos: Vector3 = Vector3.ZERO
var _leap_end_pos: Vector3 = Vector3.ZERO
var _leap_callback: Callable = Callable()

## E 雙子聖域 4.5m 光環顯示與外觀節點
var _sanctuary_ring: Node3D = null
var _sanctuary_sprite: Sprite3D = null
var _sanctuary_anim_t: float = 0.0
var _visual_root: Node3D = null
var _sprite_3d: AnimatedSprite3D = null
var _sprite_is_wide: bool = false
var _sprite_offset_x: float = 0.0
var _sprite_offset_y: float = 0.0
var _placeholder_root: Node3D = null
var _label_3d: Label3D = null
var _facing_dir: Vector3 = Vector3.RIGHT
var _ground_facing_indicator: GroundFacingIndicator = null


func setup(p_role: String, p_weapon: WeaponScepterShield, p_hero: CharacterBody3D) -> void:
	role = p_role
	owner_weapon = p_weapon
	hero = p_hero
	# 依體型階級表同步腳底光圈半徑（聖盾近衛 1.8x -> 0.58m / 祈光教士 1.25x -> 0.42m）
	collision_radius = 0.58 if role == "guardian" else 0.42
	name = "ScepterGuardian" if role == "guardian" else "ScepterCleric"
	add_to_group("weapon_minions")
	_build_visuals()
	_build_sanctuary_ring()
	_build_ground_facing_indicator()
	if is_instance_valid(hero):
		_facing_dir = owner_weapon.get_hero_aim_dir() if is_instance_valid(owner_weapon) else Vector3.RIGHT
		global_position = _compute_ideal_anchor_pos()
		if is_instance_valid(_ground_facing_indicator):
			_ground_facing_indicator.snap_facing_dir(_facing_dir)


func is_untargetable() -> bool:
	return true


func is_alive() -> bool:
	return is_inside_tree() and not is_queued_for_deletion()


func is_in_skill_hold() -> bool:
	return taunt_hold_timer > 0.0


func get_state_name() -> String:
	match current_state:
		MinionState.TELEPORT_LEASH:
			return "LEASH"
		MinionState.SKILL_HOLD:
			return "HOLD"
		MinionState.COMBAT:
			return "COMBAT"
		_:
			return "FOLLOW"


## 無敵隨從受擊接口（嘲諷期間敵人攻擊命中固定返還 0 傷、無硬直）
func receive_damage(_packet: DamagePacket) -> float:
	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_shield_guard_barrier_loop_1x6.png", global_position + Vector3(0.0, 0.9, 0.0), 6, 20.0, 0.0085, Vector3.RIGHT, get_parent())
	return 0.0


func take_damage(_amount: float = 0.0) -> float:
	return 0.0


func set_sanctuary_ring_visible(show_ring: bool, radius: float = 4.5, is_lone: bool = false) -> void:
	if not is_instance_valid(_sanctuary_ring):
		return
	_sanctuary_ring.visible = show_ring
	if show_ring and is_instance_valid(_sanctuary_sprite):
		var sc: float = maxf(0.4, radius / 4.5)
		_sanctuary_sprite.scale = Vector3(sc, sc, 1.0)
		if role == "guardian":
			_sanctuary_sprite.modulate = Color(1.15, 0.95, 0.48, 0.88) if is_lone else Color(0.62, 0.90, 1.0, 0.78)
		else:
			_sanctuary_sprite.modulate = Color(1.15, 1.02, 0.55, 0.88) if is_lone else Color(0.75, 1.0, 0.85, 0.78)


func enter_skill_hold(anchor_pos: Vector3, duration: float = 3.0) -> void:
	taunt_hold_timer = maxf(0.0, duration)
	_hold_anchor_pos = _clamp_arena_pos(anchor_pos)
	_hold_taunt_pulse_timer = 0.45
	_combat_target = null
	_is_following = false
	current_state = MinionState.SKILL_HOLD


func clear_skill_hold() -> void:
	taunt_hold_timer = 0.0
	_hold_taunt_pulse_timer = 0.0


func instant_recall_to_hero() -> void:
	is_leaping = false
	_leap_callback = Callable()
	clear_skill_hold()
	_combat_target = null
	_is_following = false
	current_state = MinionState.FOLLOW
	if is_instance_valid(hero):
		global_position = _compute_ideal_anchor_pos()
		if is_instance_valid(owner_weapon):
			owner_weapon.spawn_temp_vfx_disc(global_position, 1.2, Color(1.0, 0.94, 0.55, 0.65), 0.22)


func start_leap_slam(target_pos: Vector3, on_land: Callable) -> void:
	clear_skill_hold()
	_combat_target = null
	_is_following = false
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
	if is_instance_valid(_sanctuary_ring) and _sanctuary_ring.visible and is_instance_valid(_sanctuary_sprite):
		_sanctuary_anim_t += delta
		_sanctuary_sprite.frame = int(_sanctuary_anim_t * 10.0) % 6

	# 英雄死亡時保持待機不動
	if int(hero.get("current_state")) == 8:
		return

	if _attack_flash_timer > 0.0:
		_attack_flash_timer = maxf(0.0, _attack_flash_timer - delta)

	var avatar_active: bool = owner_weapon.is_holy_avatar_active()
	var atk_speed_mult: float = 1.5 if avatar_active else 1.0
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta * atk_speed_mult)

	# 0. Q 近衛跳砸拋物線期間（跳躍中不觸發 TELEPORT_LEASH 與 FOLLOW）
	if is_leaping:
		_tick_leap(delta)
		_update_visual_feedback(avatar_active)
		return

	# 優先權 2：SKILL_HOLD（Q 嘲諷駐守；倒數乘算 Engine.time_scale，期間禁止跟隨英雄與閃現拉回）
	if taunt_hold_timer > 0.0:
		taunt_hold_timer = maxf(0.0, taunt_hold_timer - delta)
		current_state = MinionState.SKILL_HOLD
		_process_skill_hold(delta, avatar_active)
		_update_visual_feedback(avatar_active)
		return

	# 優先權 1：TELEPORT_LEASH（保底閃現；僅在非 Q 跳躍且非 SKILL_HOLD 時，距英雄 > 12.0m 閃現回防）
	var leash_dist: float = _get_param("minion_leash_dist", DEFAULT_LEASH_DISTANCE)
	var dist_to_hero: float = _horizontal_dist(global_position, hero.global_position)
	if dist_to_hero > leash_dist:
		current_state = MinionState.TELEPORT_LEASH
		instant_recall_to_hero()
		_update_visual_feedback(avatar_active)
		return

	# 優先權 3：COMBAT（主動接敵；英雄周圍 近衛 7.5m / 教士 8.5m 觸發，目標死亡或距英雄 > 10.0m 脫戰）
	var combat_node: Node3D = _resolve_combat_target()
	if combat_node != null:
		current_state = MinionState.COMBAT
		_is_following = false
		_process_combat(delta, combat_node, avatar_active)
		_update_visual_feedback(avatar_active)
		return

	# 優先權 4：FOLLOW（前後陣型跟隨；無敵且非 SKILL_HOLD 時，距站位 > 4.0m 才邁步追隨）
	current_state = MinionState.FOLLOW
	_process_follow(delta)
	_update_visual_feedback(avatar_active)


func _process_skill_hold(delta: float, avatar_active: bool) -> void:
	var q_radius: float = _get_param("q_radius", 3.0)
	var base_interval: float = 1.4 if role == "guardian" else 1.6
	var attack_range: float = 2.4 if role == "guardian" else 4.2

	# 駐守期間持續對落點周圍非首領敵人維持嘲諷（嚴格尊重首領 1.2s 減半規則不延長首領嘲諷）
	_hold_taunt_pulse_timer -= delta
	if _hold_taunt_pulse_timer <= 0.0:
		_hold_taunt_pulse_timer = 0.50
		for e in owner_weapon.get_enemy_targets():
			if not e.has_method("apply_taunt"):
				continue
			var ud: Variant = e.get("data")
			if ud is UnitData and (ud as UnitData).is_boss:
				continue
			if _horizontal_dist(e.global_position, global_position) <= q_radius + owner_weapon.get_target_radius(e):
				e.call("apply_taunt", self, minf(1.2, maxf(0.6, taunt_hold_timer)))

	# 在落點附近索敵並留守敲擊（不跟隨英雄，移動範圍限制於落點 2.4m 內）
	var local_target: Node3D = _find_nearest_enemy_to_point(_hold_anchor_pos, q_radius + 1.5)
	if local_target != null:
		var to_t := Vector3(local_target.global_position.x - global_position.x, 0.0, local_target.global_position.z - global_position.z)
		var stand_dist: float = collision_radius + owner_weapon.get_target_radius(local_target) + 0.55
		if to_t.length() > stand_dist:
			var desired: Vector3 = local_target.global_position - to_t.normalized() * stand_dist
			var offset_from_hold := Vector3(desired.x - _hold_anchor_pos.x, 0.0, desired.z - _hold_anchor_pos.z)
			if offset_from_hold.length() > 2.4:
				desired = _hold_anchor_pos + offset_from_hold.normalized() * 2.4
			_move_towards(desired, delta)
		else:
			_update_facing(to_t.x)
			if _attack_flash_timer <= 0.0:
				_play_anim(&"idle")

		if _attack_timer <= 0.0 and _compute_net_dist_to(local_target) <= attack_range:
			_execute_minion_attack(local_target, avatar_active)
			_attack_timer = base_interval
	else:
		if _horizontal_dist(global_position, _hold_anchor_pos) > 0.25:
			_move_towards(_hold_anchor_pos, delta)
		elif _attack_flash_timer <= 0.0:
			_play_anim(&"idle")


func _resolve_combat_target() -> Node3D:
	var engage_radius: float = (
		_get_param("guardian_engage_radius", DEFAULT_GUARDIAN_ENGAGE_RADIUS)
		if role == "guardian"
		else _get_param("cleric_engage_radius", DEFAULT_CLERIC_ENGAGE_RADIUS)
	)
	var disengage_radius: float = _get_param("minion_disengage_radius", DEFAULT_DISENGAGE_RADIUS)

	# 先檢查現有鎖定目標是否仍存活且未超出距英雄 10.0m 脫戰線（滯後防抽搐）
	if _combat_target != null and is_instance_valid(_combat_target) and _combat_target is Node3D:
		var ct: Node3D = _combat_target as Node3D
		var still_alive: bool = not ct.is_queued_for_deletion() and (not ct.has_method("is_alive") or bool(ct.call("is_alive")))
		if still_alive and _horizontal_dist(ct.global_position, hero.global_position) <= disengage_radius:
			return ct

	_combat_target = null

	# 只要英雄周圍 近衛 7.5m / 教士 8.5m 內有存活敵人，即主動迎擊（取距隨從最近者）
	var best: Node3D = null
	var best_minion_dist: float = INF
	for e in owner_weapon.get_enemy_targets():
		if _horizontal_dist(e.global_position, hero.global_position) > engage_radius:
			continue
		var md: float = _horizontal_dist(global_position, e.global_position)
		if md < best_minion_dist:
			best_minion_dist = md
			best = e

	_combat_target = best
	return best


func _process_combat(delta: float, target: Node3D, avatar_active: bool) -> void:
	var base_interval: float = 1.4 if role == "guardian" else 1.6
	var attack_range: float = 2.4 if role == "guardian" else 4.2
	var to_t := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
	var center_dist: float = to_t.length()

	if role == "guardian":
		# 近衛主動貼臉接戰
		var stand_dist: float = collision_radius + owner_weapon.get_target_radius(target) + 0.55
		if center_dist > stand_dist + 0.15:
			var desired: Vector3 = target.global_position - to_t.normalized() * stand_dist
			_move_towards(desired, delta)
		else:
			_update_facing(to_t.x)
			if _attack_flash_timer <= 0.0:
				_play_anim(&"idle")
	else:
		# 教士保持中距離 ~3.5m（2.9m～4.0m 穩定帶防抽搐）
		var pref_dist: float = _get_param("cleric_preferred_dist", DEFAULT_CLERIC_PREFERRED_DIST)
		if center_dist > pref_dist + 0.50:
			var approach_pos: Vector3 = target.global_position - to_t.normalized() * pref_dist
			_move_towards(approach_pos, delta)
		elif center_dist < maxf(1.8, pref_dist - 0.60):
			var away_dir: Vector3 = (-to_t.normalized()) if center_dist > 0.05 else Vector3(-1.0, 0.0, 0.0)
			var retreat_pos: Vector3 = _clamp_arena_pos(target.global_position + away_dir * pref_dist)
			# 後撤時不超出距英雄 9.5m 範圍
			var h_off := Vector3(retreat_pos.x - hero.global_position.x, 0.0, retreat_pos.z - hero.global_position.z)
			if h_off.length() > 9.5:
				retreat_pos = _clamp_arena_pos(hero.global_position + h_off.normalized() * 9.5)
			_move_towards(retreat_pos, delta)
		else:
			_update_facing(to_t.x)
			if _attack_flash_timer <= 0.0:
				_play_anim(&"idle")

	if _attack_timer <= 0.0 and _compute_net_dist_to(target) <= attack_range:
		_execute_minion_attack(target, avatar_active)
		_attack_timer = base_interval


func _process_follow(delta: float) -> void:
	var anchor_pos: Vector3 = _compute_ideal_anchor_pos()
	var trigger_dist: float = _get_param("minion_follow_trigger_dist", DEFAULT_FOLLOW_TRIGGER_DIST)
	var dist_to_anchor: float = _horizontal_dist(global_position, anchor_pos)

	if dist_to_anchor > trigger_dist:
		_is_following = true

	if _is_following:
		if dist_to_anchor <= 0.55:
			_is_following = false
			if _attack_flash_timer <= 0.0:
				_play_anim(&"idle")
		else:
			_move_towards(anchor_pos, delta)
	else:
		if _attack_flash_timer <= 0.0:
			_play_anim(&"idle")


func _move_towards(target_pos: Vector3, delta: float) -> void:
	var clamped: Vector3 = _clamp_arena_pos(target_pos)
	var move_vec := Vector3(clamped.x - global_position.x, 0.0, clamped.z - global_position.z)
	var move_dist: float = move_vec.length()
	if move_dist > 0.10:
		var step: float = minf(move_dist, _move_speed * delta)
		var dir_norm: Vector3 = move_vec.normalized()
		global_position = _clamp_arena_pos(global_position + dir_norm * step)
		_set_facing_vec(dir_norm)
		if _attack_flash_timer <= 0.0:
			_play_anim(&"run")
	elif _attack_flash_timer <= 0.0:
		_play_anim(&"idle")


func _update_visual_feedback(avatar_active: bool) -> void:
	if is_instance_valid(_visual_root) and not is_leaping:
		_visual_root.position.y = 0.14 * (_attack_flash_timer / 0.25) if _attack_flash_timer > 0.0 else 0.0
	if is_instance_valid(_ground_facing_indicator):
		_ground_facing_indicator.set_facing_dir(_facing_dir)
	if is_instance_valid(_label_3d):
		var base_name: String = "聖盾近衛" if role == "guardian" else "祈光教士"
		if taunt_hold_timer > 0.0:
			_label_3d.text = "%s [駐守 %.1fs]" % [base_name, taunt_hold_timer]
		else:
			_label_3d.text = base_name
		_label_3d.modulate = Color(1.0, 0.94, 0.42, 1.0) if avatar_active else Color(0.96, 0.94, 0.84, 0.95)


func _tick_leap(delta: float) -> void:
	_leap_elapsed += delta
	var t: float = clampf(_leap_elapsed / maxf(0.05, _leap_duration), 0.0, 1.0)
	var pos: Vector3 = _leap_start_pos.lerp(_leap_end_pos, t)
	pos.y = 0.0
	global_position = pos
	if is_instance_valid(_visual_root):
		_visual_root.position.y = sin(t * PI) * 2.2
	_set_facing_vec(Vector3(_leap_end_pos.x - _leap_start_pos.x, 0.0, _leap_end_pos.z - _leap_start_pos.z))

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
	_set_facing_vec(Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z))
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
		CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_HIT_SPARK_LIGHT, target.global_position + Vector3(0.0, 0.95, 0.0), Vector3.RIGHT, get_parent())
	else:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/minion_cleric_shockwave_1x5.png", target.global_position + Vector3(0.0, 0.85, 0.0), 5, 18.0, 0.011, Vector3.RIGHT, get_parent())

	var dealt: float = 0.0
	if target.has_method("receive_damage"):
		dealt = float(target.call("receive_damage", pkt))
		if target.has_method("set_last_hit_note"):
			var tag: String = "近衛敲擊" if role == "guardian" else "教士震波"
			if punishable:
				tag += "(懲戒)"
			target.call("set_last_hit_note", tag)

	# 累積聖光能量（由 owner_weapon.add_holy_energy 統一套用 holy_energy_gain_mult；隨從普攻固定 +0 共鳴）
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
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/minion_cleric_shockwave_1x5.png", target.global_position + Vector3(0.0, 0.85, 0.0), 5, 18.0, 0.013, Vector3.RIGHT, get_parent(), Color(1.15, 1.05, 0.65, 0.95))
		var wave_dmg: float = owner_weapon.get_hero_base_attack() * 0.45
		for e in owner_weapon.get_enemy_targets():
			if e == target:
				continue
			var d: float = _horizontal_dist(e.global_position, target.global_position)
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
		# 前後陣型：近衛偏前 2.5～3.0m（約 2.72m）
		offset = fwd * 2.55 + right * 0.95
	else:
		# 前後陣型：教士偏後 2.5～3.0m（約 2.72m）
		offset = -fwd * 2.55 - right * 0.95
	return _clamp_arena_pos(Vector3(hero.global_position.x, 0.0, hero.global_position.z) + offset)


func _find_nearest_enemy_to_point(point: Vector3, max_dist: float) -> Node3D:
	if not is_instance_valid(owner_weapon):
		return null
	var best: Node3D = null
	var best_d: float = max_dist
	for e in owner_weapon.get_enemy_targets():
		var d: float = _horizontal_dist(point, e.global_position)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _compute_net_dist_to(target: Node3D) -> float:
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(target.global_position.x, target.global_position.z)
	var tr: float = owner_weapon.get_target_radius(target) if is_instance_valid(owner_weapon) else 0.35
	return maxf(0.0, a.distance_to(b) - collision_radius - tr)


func _horizontal_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _get_param(key: String, default_val: float) -> float:
	if is_instance_valid(owner_weapon) and owner_weapon.data != null:
		return owner_weapon.data.get_param(key, default_val)
	return default_val


func _clamp_arena_pos(pos: Vector3) -> Vector3:
	return ArenaManager.clamp_to_arena_oval(pos, 0.85)


func _set_facing_vec(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0004:
		_facing_dir = flat.normalized()
		_update_facing(_facing_dir.x)


func _update_facing(dx: float) -> void:
	if is_instance_valid(_sprite_3d):
		if dx < -0.05:
			_sprite_3d.flip_h = true
		elif dx > 0.05:
			_sprite_3d.flip_h = false
		if _sprite_is_wide:
			_sprite_3d.offset = Vector2(-_sprite_offset_x if _sprite_3d.flip_h else _sprite_offset_x, _sprite_offset_y)


func _build_ground_facing_indicator() -> void:
	_ground_facing_indicator = GroundFacingIndicator.new()
	_ground_facing_indicator.name = "GroundFacingIndicator"
	add_child(_ground_facing_indicator)
	_ground_facing_indicator.configure(GroundFacingIndicator.FactionStyle.ALLY, collision_radius, _facing_dir)


func _play_anim(anim_name: StringName) -> void:
	if is_instance_valid(_sprite_3d) and _sprite_3d.sprite_frames != null:
		var target_anim: StringName = anim_name
		if not _sprite_3d.sprite_frames.has_animation(target_anim):
			if _sprite_3d.sprite_frames.has_animation(&"attack"):
				target_anim = &"attack"
			else:
				return
		if _sprite_3d.animation != target_anim or not _sprite_3d.is_playing():
			_sprite_3d.play(target_anim)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# 優先載入新版像素動作集橫條圖（res://assets/minions/<id>/{Idle,Run,Attack,Die}.png，自動套用體型比例表 1.8x / 1.25x），
	# 僅於橫條圖缺檔時才退回舊版 *_frames.tres 或金白 3D Placeholder
	var minion_id: String = "scepter_guardian" if role == "guardian" else "scepter_cleric"
	var folder: String = "res://assets/minions/%s" % minion_id
	var frames_path: String = "%s/%s_frames.tres" % [folder, minion_id]
	var sf: SpriteFrames = null
	var use_strip_alignment: bool = false
	if TinySwordsSpriteFactory.has_minion_sprite_frames(minion_id):
		sf = TinySwordsSpriteFactory.get_minion_sprite_frames(minion_id)
		use_strip_alignment = true
	elif ResourceLoader.exists(frames_path):
		sf = load(frames_path) as SpriteFrames
	if sf != null:
		_sprite_3d = AnimatedSprite3D.new()
		_sprite_3d.sprite_frames = sf
		if use_strip_alignment:
			var metrics: Dictionary = TinySwordsSpriteFactory.get_unit_sprite_metrics(minion_id, minion_id)
			_sprite_3d.pixel_size = float(metrics.get("pixel_size", 0.0115))
			_sprite_3d.position = Vector3(0.0, float(metrics.get("foot_y", 0.50)), 0.0)
			_sprite_is_wide = bool(metrics.get("is_wide", false))
			_sprite_offset_x = float(metrics.get("offset_x", 0.0))
			_sprite_offset_y = float(metrics.get("offset_y", 0.0))
			if _sprite_is_wide:
				_sprite_3d.offset = Vector2(_sprite_offset_x, _sprite_offset_y)
		else:
			_sprite_3d.pixel_size = 0.0065
			_sprite_3d.position = Vector3(0.0, 0.92, 0.0)
		_sprite_3d.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		_sprite_3d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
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
	_sanctuary_ring = Node3D.new()
	_sanctuary_ring.position = Vector3(0.0, 0.06, 0.0)
	_sanctuary_ring.visible = false
	add_child(_sanctuary_ring)
	var tex: Texture2D = load("res://assets/vfx/gapfill/minion_cleric_sanctuary_loop_1x6.png") as Texture2D
	if tex != null:
		_sanctuary_sprite = Sprite3D.new()
		_sanctuary_sprite.texture = tex
		_sanctuary_sprite.hframes = 6
		_sanctuary_sprite.vframes = 1
		_sanctuary_sprite.pixel_size = 0.024
		_sanctuary_sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		_sanctuary_sprite.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_sanctuary_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_sanctuary_sprite.shaded = false
		_sanctuary_sprite.transparent = true
		_sanctuary_sprite.no_depth_test = true
		_sanctuary_sprite.render_priority = 11
		_sanctuary_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sanctuary_ring.add_child(_sanctuary_sprite)
