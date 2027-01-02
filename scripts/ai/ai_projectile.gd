class_name AiProjectile
extends Node3D
## AI 單位 3D 投射物（我方弓箭 18.0 m/s 沿用 Arrow.png；敵方遠程法球 16.0 m/s）
## 維護局部 hit_targets 去重，屬 AttackType.PROJECTILE（可被英雄看破／精準格擋／招架）。

var attacker: Variant = null
var attacker_tier: int = 0
var source_faction: String = "ally"
var direction: Vector3 = Vector3.RIGHT
var speed: float = 18.0
var max_range: float = 12.0
var damage: float = 20.0
var stun_multiplier: float = 1.0
var causes_hitstun: bool = true
var allow_stun_accumulation: bool = true
var hit_style: String = "normal"
var excluded_target: Variant = null
var statuses_to_apply: Array[Dictionary] = []
## 命中爆開持續傷害地面池設定（供腐化術士投射物爆破使用）
var impact_pool_spec: Dictionary = {}
var impact_vfx_path: String = ""
var impact_vfx_frames: int = 4
var impact_vfx_fps: float = 18.0
var apply_corrupt_bolt_dot: bool = false
var corrupt_bolt_dot_duration: float = 4.0
var applier_unit_id: String = ""
## SPITTER-01 v2：主刺與背後扇形骨刺屬性
var knockback_dist: float = 0.0
var cannot_guard_break_front: bool = false
var charge_interrupt_dur: float = 0.0
var allow_parry: bool = true
var is_spitter_main_spike: bool = false
var is_spitter_fan_spike: bool = false
var spitter_fan_spec: Dictionary = {}
var spitter_fan_shared_hits: Array = []
var spitter_isolation_flag: Array = []
## SP-REWORK-v3.4：人類盾兵連鎖飛盾 shield_throw
var is_shield_throw: bool = false
var shield_throw_target: Node3D = null
var shield_throw_bounces_left: int = 0
var shield_throw_bounce_radius: float = 5.0
var shield_throw_true_dmg_pct: float = 0.30
var shield_throw_root_dur: float = 2.0
var shield_throw_hit_radius: float = 0.45
var _shield_throw_visited: Array = []

const MAX_PROJECTILE_POOL: int = 48
## PARRY-PROJ-01 / MAGE-04 美術包：黃色投射物被精準格擋碎裂 VFX（256x256, 6f, 24fps, hit=1, 不循環）
const PARRY_SHATTER_VFX_PATH: String = "res://assets/vfx/juice/vfx_parry_projectile_shatter_yellow_1x6.png"
const PARRY_SHATTER_VFX_FRAMES: int = 6
const PARRY_SHATTER_VFX_FPS: float = 24.0
static var _pool: Array[AiProjectile] = []

var _traveled: float = 0.0
var _hit_targets: Array[Node] = []
var _anim_sprite: Sprite3D = null
var _anim_frames: int = 1
var _anim_fps: float = 14.0
var _anim_elapsed: float = 0.0


static func clear_pool() -> void:
	for p in _pool:
		if is_instance_valid(p):
			p.free()
	_pool.clear()


static func _acquire(parent: Node) -> AiProjectile:
	var proj: AiProjectile = null
	while not _pool.is_empty():
		var cand: AiProjectile = _pool.pop_back() as AiProjectile
		if is_instance_valid(cand):
			proj = cand
			break
	if proj == null:
		proj = AiProjectile.new()
	proj.attacker = null
	proj.attacker_tier = 0
	proj.source_faction = "ally"
	proj.direction = Vector3.RIGHT
	proj.speed = 18.0
	proj.max_range = 12.0
	proj.damage = 20.0
	proj.stun_multiplier = 1.0
	proj.causes_hitstun = true
	proj.allow_stun_accumulation = true
	proj.hit_style = "normal"
	proj.excluded_target = null
	proj.statuses_to_apply.clear()
	proj.impact_pool_spec.clear()
	proj.impact_vfx_path = ""
	proj.impact_vfx_frames = 4
	proj.impact_vfx_fps = 18.0
	proj.apply_corrupt_bolt_dot = false
	proj.corrupt_bolt_dot_duration = 4.0
	proj.applier_unit_id = ""
	proj.knockback_dist = 0.0
	proj.cannot_guard_break_front = false
	proj.charge_interrupt_dur = 0.0
	proj.allow_parry = true
	proj.is_spitter_main_spike = false
	proj.is_spitter_fan_spike = false
	proj.spitter_fan_spec.clear()
	proj.spitter_fan_shared_hits = []
	proj.spitter_isolation_flag = []
	proj.is_shield_throw = false
	proj.shield_throw_target = null
	proj.shield_throw_bounces_left = 0
	proj.shield_throw_bounce_radius = 5.0
	proj.shield_throw_true_dmg_pct = 0.30
	proj.shield_throw_root_dur = 2.0
	proj.shield_throw_hit_radius = 0.45
	proj._shield_throw_visited.clear()
	proj._traveled = 0.0
	proj._hit_targets.clear()
	proj._anim_elapsed = 0.0
	proj.visible = true
	proj.set_physics_process(true)
	if proj.get_parent() != parent:
		if proj.get_parent() != null:
			proj.get_parent().remove_child(proj)
		parent.add_child(proj)
	if not proj.is_in_group("arena_transient_fx"):
		proj.add_to_group("arena_transient_fx")
	return proj


func _recycle() -> void:
	set_physics_process(false)
	visible = false
	attacker = null
	excluded_target = null
	_hit_targets.clear()
	statuses_to_apply.clear()
	impact_pool_spec.clear()
	apply_corrupt_bolt_dot = false
	applier_unit_id = ""
	knockback_dist = 0.0
	cannot_guard_break_front = false
	charge_interrupt_dur = 0.0
	allow_parry = true
	is_spitter_main_spike = false
	is_spitter_fan_spike = false
	spitter_fan_spec.clear()
	spitter_fan_shared_hits = []
	spitter_isolation_flag = []
	if get_parent() != null:
		get_parent().remove_child(self)
	if _pool.size() < MAX_PROJECTILE_POOL:
		_pool.append(self)
	else:
		queue_free()


static func spawn_arrow(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_damage: float,
	apply_burn: bool = false
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	proj.direction = Vector3(dir.x, 0.0, dir.z).normalized()
	proj.speed = 18.0 # 企劃書 7.1 節：弓箭 18.0 m/s
	proj.max_range = 12.0
	proj.damage = p_damage
	if apply_burn:
		proj.statuses_to_apply.append({"id": "burn", "duration": 5.0})
	proj.global_position = Vector3(start_pos.x, 0.95, start_pos.z)
	proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_archer_arrow_impact_1x4.png"
	proj.impact_vfx_frames = 4
	proj._build_arrow_visual(apply_burn)
	return proj


static func spawn_magic_orb(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_damage: float,
	color: Color = Color(0.82, 0.25, 0.92, 1.0)
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	proj.direction = Vector3(dir.x, 0.0, dir.z).normalized()
	proj.speed = 16.0
	proj.max_range = 11.0
	proj.damage = p_damage
	proj.global_position = Vector3(start_pos.x, 0.95, start_pos.z)
	if p_faction == "ally":
		proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_holy_mage_orb_impact_1x4.png"
		proj.impact_vfx_frames = 4
		# ART-SP-59：聖焰法師聖光彈 128x128 8f @ 16fps 循環（取代舊 4 幀版）
		proj._build_sprite_proj("res://assets/vfx/specials/minion_holy_mage_orb_fly_1x8.png", 8, 16.0, 0.0150, Color.WHITE)
	else:
		proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_enemy_plant_orb_impact_1x4.png"
		proj.impact_vfx_frames = 4
		proj._build_sprite_proj("res://assets/vfx/gapfill/vfx_proj_corrupt_orb_1x4.png", 4, 14.0, 0.0085, Color.WHITE)
	return proj




## MAGE-01 腐化術士 corrupt_bolt：可格擋、彈速 20、射程 10、命中補/刷新第 1 層 DoT（絕不碰第 2 層）
static func spawn_corrupt_bolt(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_damage: float,
	p_stun_mult: float = 1.0,
	p_speed: float = 20.0,
	p_max_range: float = 10.0,
	p_dot_duration: float = 4.0
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	proj.direction = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.LEFT
	proj.speed = p_speed
	proj.max_range = p_max_range
	proj.damage = p_damage
	proj.stun_multiplier = p_stun_mult
	proj.apply_corrupt_bolt_dot = true
	proj.corrupt_bolt_dot_duration = p_dot_duration
	proj.applier_unit_id = "enemy_mage"
	if p_attacker != null and is_instance_valid(p_attacker):
		var ud: Variant = p_attacker.get("data")
		if ud is UnitData:
			proj.applier_unit_id = (ud as UnitData).unit_id
	proj.global_position = Vector3(start_pos.x, 0.95, start_pos.z)
	proj.impact_vfx_path = "res://assets/vfx/specials/vfx_corrupt_bolt_hit_1x8.png"
	proj.impact_vfx_frames = 8
	proj.impact_vfx_fps = 30.0
	proj._build_sprite_proj("res://assets/vfx/specials/vfx_corrupt_bolt_fly_1x8.png", 8, 20.0, 0.0085, Color.WHITE)
	return proj


## 腐化術士投射物技能：命中目標後爆開生成持續傷害腐化池（破坦百分比 DoT + 2.0s 殘留）
static func spawn_corrupt_pool_orb(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_direct_damage: float,
	p_pool_spec: Dictionary,
	p_speed: float = 17.5,
	p_max_range: float = 12.0
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	proj.direction = Vector3(dir.x, 0.0, dir.z).normalized()
	proj.speed = p_speed
	proj.max_range = p_max_range
	proj.damage = p_direct_damage
	proj.impact_pool_spec = p_pool_spec.duplicate(true)
	proj.global_position = Vector3(start_pos.x, 0.95, start_pos.z)
	proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_impact_1x6.png"
	proj.impact_vfx_frames = 6
	proj._build_sprite_proj("res://assets/vfx/gapfill/minion_enemy_mage_corrupt_burst_orb_fly_1x4.png", 4, 14.0, 0.0095, Color.WHITE)
	return proj


## SPITTER-01 v2 主刺投射物（速度 22 m/s、上限 7.5m、2.0x 無擊退、0.4s 蓄力打斷；命中或常規格擋後於目標背後觸發 4 發扇形骨刺，被 PARRY 取消整段且不吐骨刺）
static func spawn_pierce_main_spike(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_damage: float,
	p_stun_mult: float = 1.0,
	p_speed: float = 22.0,
	p_max_range: float = 7.5,
	p_interrupt_dur: float = 0.40,
	p_fan_spec: Dictionary = {}
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	proj.direction = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.LEFT
	proj.speed = p_speed
	proj.max_range = p_max_range
	proj.damage = p_damage
	proj.stun_multiplier = p_stun_mult
	proj.knockback_dist = 0.0
	proj.charge_interrupt_dur = p_interrupt_dur
	proj.allow_parry = true
	proj.is_spitter_main_spike = true
	proj.spitter_fan_spec = p_fan_spec.duplicate(true)
	proj.hit_style = "crit"
	proj.global_position = Vector3(start_pos.x, 0.90, start_pos.z)
	proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_enemy_lancer_bone_spike_impact_1x4.png"
	proj.impact_vfx_frames = 4
	proj._build_sprite_proj("res://assets/vfx/gapfill/minion_enemy_lancer_bone_spike_fly_1x4.png", 4, 18.0, 0.0120, Color.WHITE)
	return proj


## SPITTER-01 v2 背後扇形散射骨刺（±20°/±50°、14 m/s、4.5m、0.8x、擊退 2.5m、排除主目標、每名其他目標最多吃 1 發、可格擋不可 PARRY）
static func spawn_bone_spike(
	parent: Node,
	start_pos: Vector3,
	dir: Vector3,
	p_attacker: Variant,
	p_faction: String,
	p_damage: float,
	p_stun_mult: float = 1.0,
	p_excluded_target: Variant = null,
	p_speed: float = 14.0,
	p_max_range: float = 4.5,
	p_knockback: float = 2.5,
	p_shared_hits: Array = [],
	p_iso_flag: Array = []
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	proj.direction = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.LEFT
	proj.speed = p_speed
	proj.max_range = p_max_range
	proj.damage = p_damage
	proj.stun_multiplier = p_stun_mult
	proj.knockback_dist = p_knockback
	proj.cannot_guard_break_front = true
	proj.allow_parry = false
	proj.is_spitter_fan_spike = true
	proj.spitter_fan_shared_hits = p_shared_hits
	proj.spitter_isolation_flag = p_iso_flag
	proj.hit_style = "crit"
	proj.excluded_target = p_excluded_target
	proj.global_position = Vector3(start_pos.x, 0.90, start_pos.z)
	proj.impact_vfx_path = "res://assets/vfx/gapfill/minion_enemy_lancer_bone_spike_impact_1x4.png"
	proj.impact_vfx_frames = 4
	proj._build_sprite_proj("res://assets/vfx/gapfill/minion_enemy_lancer_bone_spike_fly_1x4.png", 4, 16.0, 0.0090, Color.WHITE)
	return proj


static func spawn_shield_throw(
	parent: Node,
	start_pos: Vector3,
	target: Node3D,
	p_attacker: Variant,
	p_faction: String,
	p_speed: float = 18.0,
	p_max_dist: float = 10.5,
	p_hit_radius: float = 0.45,
	p_max_bounces: int = 3,
	p_bounce_radius: float = 5.0,
	p_true_dmg_pct: float = 0.30,
	p_root_dur: float = 2.0
) -> AiProjectile:
	var proj: AiProjectile = _acquire(parent)
	proj.attacker = p_attacker
	proj.attacker_tier = DamagePacket.resolve_attacker_tier(p_attacker)
	proj.source_faction = p_faction
	proj.is_shield_throw = true
	proj.shield_throw_target = target
	proj.shield_throw_bounces_left = maxi(1, p_max_bounces)
	proj.shield_throw_bounce_radius = p_bounce_radius
	proj.shield_throw_true_dmg_pct = p_true_dmg_pct
	proj.shield_throw_root_dur = p_root_dur
	proj.shield_throw_hit_radius = p_hit_radius
	proj.speed = p_speed
	proj.max_range = p_max_dist
	proj.allow_parry = true
	proj.damage = 0.0
	proj.global_position = Vector3(start_pos.x, 0.95, start_pos.z)
	if target != null and is_instance_valid(target):
		var d := Vector3(target.global_position.x - start_pos.x, 0.0, target.global_position.z - start_pos.z)
		proj.direction = d.normalized() if d.length_squared() > 0.0001 else (Vector3.RIGHT if p_faction == "ally" else Vector3.LEFT)
	else:
		proj.direction = Vector3.RIGHT if p_faction == "ally" else Vector3.LEFT
	# specials_v33：正式飛盾序列幀（128x128, 8f, 16fps, pivot 64,64, loop=yes，黃色可 PARRY）
	proj._build_sprite_proj("res://assets/vfx/specials/proj_shield_throw_1x8.png", 8, 16.0, 0.0110, Color.WHITE)
	return proj


func _build_sprite_proj(tex_path: String, frames: int, fps: float, ps: float, tint: Color) -> void:
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		if tex != null:
			var sp: Sprite3D = _anim_sprite if is_instance_valid(_anim_sprite) else Sprite3D.new()
			sp.texture = tex
			sp.hframes = maxi(1, frames)
			sp.vframes = 1
			sp.frame = 0
			sp.pixel_size = ps
			sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sp.shaded = false
			sp.transparent = true
			sp.flip_h = direction.x < -0.01
			sp.modulate = tint
			sp.render_priority = 30
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if sp.get_parent() != self:
				add_child(sp)
			_anim_sprite = sp
			_anim_frames = maxi(1, frames)
			_anim_fps = maxf(1.0, fps)
			return
	_build_orb_visual(tint)


func _build_arrow_visual(is_fire: bool) -> void:
	var gap_path: String = "res://assets/vfx/gapfill/vfx_proj_arrow_1x2.png"
	if ResourceLoader.exists(gap_path):
		_build_sprite_proj(gap_path, 2, 12.0, 0.0095, Color(1.3, 0.65, 0.3, 1.0) if is_fire else Color.WHITE)
		return
	var tex: Texture2D = load("res://assets/units/blue_archer/Arrow.png") as Texture2D
	if tex != null:
		var sp := Sprite3D.new()
		sp.texture = tex
		sp.pixel_size = 0.015
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		sp.flip_h = direction.x < 0.0
		sp.modulate = Color(1.3, 0.65, 0.3, 1.0) if is_fire else Color.WHITE
		add_child(sp)
	else:
		_build_orb_visual(Color(1.0, 0.55, 0.2, 1.0) if is_fire else Color(0.85, 0.92, 1.0, 1.0))


func _build_orb_visual(color: Color) -> void:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.16
	sph.height = 0.32
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	sph.material = mat
	mi.mesh = sph
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _physics_process(delta: float) -> void:
	if is_instance_valid(_anim_sprite) and _anim_frames > 1:
		_anim_elapsed += delta
		_anim_sprite.frame = int(_anim_elapsed * _anim_fps) % _anim_frames
	if is_shield_throw:
		_tick_shield_throw(delta)
		return
	var step: float = speed * delta
	var old_pos: Vector3 = global_position
	var new_pos: Vector3 = old_pos + direction * step
	global_position = new_pos
	_traveled += step

	var target_group: String = "enemy_units" if source_faction == "ally" else "ally_units"
	for node in get_tree().get_nodes_in_group(target_group):
		if not (node is Node3D) or not is_instance_valid(node) or _hit_targets.has(node):
			continue
		if excluded_target != null and is_instance_valid(excluded_target) and node == excluded_target:
			continue
		if is_spitter_fan_spike and spitter_fan_shared_hits.has(node):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3 := node as Node3D
		var tr_val: Variant = t3.get("collision_radius")
		var target_r: float = float(tr_val) if tr_val != null else 0.45
		if _point_segment_dist_xz(t3.global_position, old_pos, new_pos) <= target_r + 0.28:
			_hit_targets.append(t3)
			if is_spitter_fan_spike:
				spitter_fan_shared_hits.append(t3)
			var pkt := DamagePacket.create(
				attacker if is_instance_valid(attacker) else null,
				source_faction,
				DamagePacket.AttackType.PROJECTILE,
				damage,
				stun_multiplier,
				true,
				knockback_dist,
				direction
			)
			pkt.set_source_position(old_pos)
			pkt.hit_style = hit_style
			pkt.causes_hitstun = causes_hitstun
			pkt.allow_stun_accumulation = allow_stun_accumulation
			pkt.cannot_guard_break_front = cannot_guard_break_front
			pkt.charge_interrupt_dur = charge_interrupt_dur
			pkt.allow_parry = allow_parry
			if attacker_tier > 0:
				pkt.attacker_tier = attacker_tier
			pkt.statuses_to_apply = statuses_to_apply.duplicate(true)
			var was_alive_before: bool = not bool(t3.get("is_dead")) if t3.get("is_dead") != null else true
			var prev_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
			var dealt_dmg: float = 0.0
			if t3.has_method("receive_damage"):
				dealt_dmg = float(t3.call("receive_damage", pkt))
			# PARRY-PROJ-01：所有 allow_parry=true 的黃色投射物被主角 PARRY 時，共用「當場碎裂消失」規則
			# 停止移動與貫穿、不傷後方單位、不觸發後續效果（背後骨刺／DoT／腐化池）、不反彈
			if allow_parry and pkt.was_parried:
				_handle_parried_shatter(old_pos, t3)
				_recycle()
				return
			if is_spitter_main_spike:
				t3.set_meta("_spitter_pinned_until", Time.get_ticks_msec() + 3000)
				_spawn_spitter_rear_fan(t3)
				if was_alive_before and t3.get("is_dead") != null and bool(t3.get("is_dead")):
					t3.remove_meta("_spitter_pinned_until")
					if ArenaManager.is_stage_telemetry_active():
						ArenaManager.stage_telemetry.record_spitter_pin_kill()
			if is_spitter_fan_spike and ArenaManager.is_stage_telemetry_active():
				var post_kb_t: float = float(t3.get("_knockback_timer")) if t3.get("_knockback_timer") != null else 0.0
				if post_kb_t > prev_kb_t + 0.01:
					ArenaManager.stage_telemetry.record_spitter_kb_unit()
					if spitter_isolation_flag.size() > 0 and not bool(spitter_isolation_flag[0]):
						spitter_isolation_flag[0] = true
						ArenaManager.stage_telemetry.record_spitter_isolation()
				if was_alive_before and t3.get("is_dead") != null and bool(t3.get("is_dead")):
					ArenaManager.stage_telemetry.record_spitter_pin_kill()
			if apply_corrupt_bolt_dot and dealt_dmg > 0.0:
				var sm: Variant = t3.get("status_manager")
				if sm != null and is_instance_valid(sm) and sm.has_method("apply_corrupt_dot_bolt"):
					var t_inv: bool = (t3.get("invincible_timer") != null and float(t3.get("invincible_timer")) > 0.0) or (t3.get("realtime_invincible_timer") != null and float(t3.get("realtime_invincible_timer")) > 0.0)
					sm.call("apply_corrupt_dot_bolt", source_faction, applier_unit_id, attacker if is_instance_valid(attacker) else null, t_inv, corrupt_bolt_dot_duration)
			if not impact_vfx_path.is_empty():
				CombatJuice.spawn_sprite_vfx(impact_vfx_path, t3.global_position + Vector3(0.0, 0.9, 0.0), impact_vfx_frames, impact_vfx_fps, 0.0090, direction, get_parent())
			if not impact_pool_spec.is_empty():
				_spawn_impact_pool(t3.global_position)
			_recycle()
			return

	var out_of_arena: bool = absf(new_pos.x) >= ArenaManager.ARENA_HALF_EXTENT or absf(new_pos.z) >= ArenaManager.ARENA_HALF_EXTENT
	if _traveled >= max_range or out_of_arena:
		_recycle()


func _tick_shield_throw(delta: float) -> void:
	# 任意段飛行途中目標死亡即刻回收飛盾
	if shield_throw_target == null or not is_instance_valid(shield_throw_target) or shield_throw_target.is_queued_for_deletion():
		_recycle()
		return
	if shield_throw_target.has_method("is_alive") and shield_throw_target.call("is_alive") != true:
		_recycle()
		return
	var to_t := Vector3(shield_throw_target.global_position.x - global_position.x, 0.0, shield_throw_target.global_position.z - global_position.z)
	if to_t.length_squared() > 0.0001:
		direction = to_t.normalized()
	var step: float = speed * delta
	var old_pos: Vector3 = global_position
	var new_pos: Vector3 = old_pos + direction * step
	global_position = new_pos
	_traveled += step

	# 主角 PARRY-PROJ-01 攔截檢查（飛盾為黃色可 PARRY，碎裂取消效果、不跨距硬直盾兵）
	var hero_node: Node3D = ArenaManager.hero if is_instance_valid(ArenaManager.hero) else null
	if hero_node != null and source_faction == "enemy" and hero_node.get("current_state") != 8:
		var hr_v: Variant = hero_node.get("collision_radius")
		var hr: float = float(hr_v) if hr_v != null else 0.45
		if _point_segment_dist_xz(hero_node.global_position, old_pos, new_pos) <= hr + shield_throw_hit_radius:
			var pkt := DamagePacket.create(null, source_faction, DamagePacket.AttackType.PROJECTILE, 0.0, 0.0, true, 0.0, direction)
			pkt.allow_parry = true
			pkt.set_source_position(old_pos)
			if hero_node.has_method("receive_damage"):
				hero_node.call("receive_damage", pkt)
			if pkt.was_parried:
				_handle_parried_shatter(old_pos, hero_node)
				_recycle()
				return

	# 穿透所有非目標（含 is_tank），僅判定目前鎖定的敵對 is_flanker
	var tr_v: Variant = shield_throw_target.get("collision_radius")
	var tr: float = float(tr_v) if tr_v != null else 0.35
	if _point_segment_dist_xz(shield_throw_target.global_position, old_pos, new_pos) <= tr + shield_throw_hit_radius:
		var hit_t: Node3D = shield_throw_target
		_shield_throw_visited.append(hit_t)
		shield_throw_bounces_left -= 1
		# 30% 當前生命真傷（遵守 battle_frenzy 1 HP 鎖血、歸屬施放者、shadow_dodge 不可閃避）+ 2.0s root
		if hit_t.has_method("apply_true_damage"):
			var t_hp: float = float(hit_t.get("current_hp")) if hit_t.get("current_hp") != null else 0.0
			var td: float = maxf(0.0, t_hp * shield_throw_true_dmg_pct)
			hit_t.call("apply_true_damage", td, attacker if is_instance_valid(attacker) else null, source_faction, "shield_throw")
		var sm: StatusManager = hit_t.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			if sm.apply_status("root", shield_throw_root_dur, 0.0, 1.0, false) and ArenaManager.is_stage_telemetry_active():
				ArenaManager.stage_telemetry.record_root_applied()
		if ArenaManager.is_stage_telemetry_active():
			ArenaManager.stage_telemetry.record_shield_throw_hit()
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/specials/vfx_shield_throw_bounce_spark_1x6.png", hit_t.global_position + Vector3(0.0, 0.9, 0.0), 6, 24.0, 0.0095, direction, get_parent())

		# 尋找下一名不重複的敵對 is_flanker（連鎖半徑 5.0m）
		if shield_throw_bounces_left > 0:
			var next_t: Node3D = null
			var best_d: float = INF
			var enemy_grp: String = "enemy_units" if source_faction == "ally" else "ally_units"
			for node in get_tree().get_nodes_in_group(enemy_grp):
				if not (node is Node3D) or not is_instance_valid(node) or _shield_throw_visited.has(node):
					continue
				if node.has_method("is_alive") and node.call("is_alive") != true:
					continue
				var ud: Variant = node.get("data")
				if not (ud is UnitData) or not (ud as UnitData).is_flanker:
					continue
				var d: float = Vector2(node.global_position.x - hit_t.global_position.x, node.global_position.z - hit_t.global_position.z).length()
				if d <= shield_throw_bounce_radius and d < best_d:
					best_d = d
					next_t = node as Node3D
			if next_t != null:
				shield_throw_target = next_t
				_traveled = 0.0
				return
		_recycle()
		return

	if _traveled >= max_range:
		_recycle()


func _handle_parried_shatter(_hit_pos: Vector3, parrier: Node3D) -> void:
	# 音效沿用 hero_controller.gd -> CombatJuice.trigger_perfect_mechanic("PARRY") 的 sfx_parry_clang.wav，避免重複播放
	var shatter_pos: Vector3 = Vector3(global_position.x, 1.05, global_position.z)
	if parrier != null and is_instance_valid(parrier):
		shatter_pos = (global_position + parrier.global_position) * 0.5
		shatter_pos.y = 1.05
	CombatJuice.spawn_sprite_vfx(
		PARRY_SHATTER_VFX_PATH,
		shatter_pos,
		PARRY_SHATTER_VFX_FRAMES,
		PARRY_SHATTER_VFX_FPS,
		0.0110,
		-direction,
		get_parent()
	)
	if ArenaManager.is_stage_telemetry_active():
		ArenaManager.stage_telemetry.record_parry_projectile_shattered()
	if is_spitter_main_spike and attacker != null and is_instance_valid(attacker) and attacker.has_method("on_spitter_main_spike_parried"):
		attacker.call("on_spitter_main_spike_parried")


func _spawn_spitter_rear_fan(primary_target: Node3D) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null or primary_target == null or not is_instance_valid(primary_target):
		return
	var tr_val: Variant = primary_target.get("collision_radius")
	var target_r: float = float(tr_val) if tr_val != null else 0.45
	var exit_origin: Vector3 = primary_target.global_position + direction * (target_r + 0.30)
	# ART-SP-91：背後扇形爆裂特效
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/specials/minion_enemy_lancer_rear_fan_burst_1x10.png",
		Vector3(exit_origin.x, 0.85, exit_origin.z),
		10,
		22.0,
		0.0110,
		direction,
		parent_node
	)
	var fan_dmg: float = float(spitter_fan_spec.get("damage", damage * 0.4))
	var fan_spd: float = float(spitter_fan_spec.get("speed", 14.0))
	var fan_rng: float = float(spitter_fan_spec.get("range", 4.5))
	var fan_kb: float = float(spitter_fan_spec.get("kb", 2.5))
	var fan_stun: float = float(spitter_fan_spec.get("stun_mult", 1.0))
	var shared_hits: Array = []
	var iso_flag: Array = [false]
	for deg in [-50.0, -20.0, 20.0, 50.0]:
		var ldir: Vector3 = direction.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
		AiProjectile.spawn_bone_spike(
			parent_node,
			exit_origin,
			ldir,
			attacker,
			source_faction,
			fan_dmg,
			fan_stun,
			primary_target,
			fan_spd,
			fan_rng,
			fan_kb,
			shared_hits,
			iso_flag
		)


func _spawn_impact_pool(hit_pos: Vector3) -> void:
	if get_parent() == null:
		return
	GroundAoeWarning.spawn_instant_dot_pool(
		get_parent(),
		hit_pos,
		attacker if is_instance_valid(attacker) else null,
		source_faction,
		float(impact_pool_spec.get("radius", 2.4)),
		str(impact_pool_spec.get("theme", "corrupt")),
		str(impact_pool_spec.get("status_id", "corrupt_lingering")),
		float(impact_pool_spec.get("base_tick", 10.0)),
		float(impact_pool_spec.get("max_hp_pct", 0.06)),
		float(impact_pool_spec.get("max_tick_damage", 55.0)),
		float(impact_pool_spec.get("linger_duration", 2.0)),
		float(impact_pool_spec.get("zone_duration", 4.0)),
		str(impact_pool_spec.get("extra_status_id", "")),
		float(impact_pool_spec.get("extra_status_duration", 0.0))
	)


func _point_segment_dist_xz(pt: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(pt.x, pt.z)
	var v := Vector2(a.x, a.z)
	var w := Vector2(b.x, b.z)
	var l2: float = v.distance_squared_to(w)
	if l2 < 0.0001:
		return p.distance_to(v)
	var t: float = clampf((p - v).dot(w - v) / l2, 0.0, 1.0)
	return p.distance_to(v + (w - v) * t)
