class_name DestructibleStone
extends StaticBody3D
## 雙階段石怪／黏液巨人核心戰略物件：「可破壞石頭」（小石頭 r=0.35m / 4倍大巨石 r=0.70m）
## - 敵方陣營可破壞物件（Layer 6: Enemy_Hurtbox + enemy_units 群組），主角 5 武器與我方小兵皆可主動攻擊。
## - 不註冊至 ArenaManager.active_enemies，避免首領死亡後因場上殘留石頭卡住勝利判定。
## - 三態視覺：① 一般灰石態 / ② 技能 5 白絲裹附態 / ③ 技能 4 3.0s 閃光倒數＋引爆紅圈態。
## - 雙向結算：
##   * 被我方打碎（含 3.0s 閃光期間）→ 立即取消爆炸，對周圍 4.0m 我方（含英雄）掛 1 層 stone_break_hot。
##   * 被吼叫引爆倒數 3.0s 歸零 → 紅圈 GROUND_AOE 傷害＋全場我方（含英雄）掛 1 層 stone_explode_dot；
##     若已裹上白絲，額外在原地生成一灘 SlimePool。
## - 所有計時器（飛行弧線、3.0s 閃光倒數）皆乘算 Engine.time_scale（RTS 0.1x 同步）。

const SMALL_RADIUS: float = 0.35
const GIANT_RADIUS: float = 0.70
const SMALL_HP: float = 55.0
const GIANT_HP: float = 130.0
const BREAK_HOT_RADIUS: float = 4.0
const SMALL_EXPLODE_RADIUS: float = 2.6
const GIANT_EXPLODE_RADIUS: float = 4.2
const SMALL_EXPLODE_DAMAGE: float = 38.0
const GIANT_EXPLODE_DAMAGE: float = 72.0

var is_destructible_stone: bool = true
var is_giant: bool = false
var collision_radius: float = SMALL_RADIUS
var collision_tier: int = ArenaManager.COLLISION_TIER_MINION
var effective_max_hp: float = SMALL_HP
var current_hp: float = SMALL_HP
var is_dead: bool = false
var owner_boss: Variant = null

## 石頭狀態（態 2 白絲裹附 / 態 3 吼叫引爆 3.0s 倒數）
var is_slime_coated: bool = false
var is_detonating: bool = false
var detonate_timer: float = 0.0
var detonate_duration: float = 3.0
var time_stasis_timer: float = 0.0
var _last_hit_by_hero: bool = false
var _last_hit_wave_id: int = 0
static var _stone_aoe_seq: int = 800000

## 拋物線落地狀態（受 Layer 1 空氣牆限制）
var _in_flight: bool = false
var _flight_elapsed: float = 0.0
var _flight_duration: float = 0.55
var _flight_start: Vector3 = Vector3.ZERO
var _flight_end: Vector3 = Vector3.ZERO
var _flight_arc_height: float = 2.4
var _landing_aoe_damage: float = 0.0
var _landing_aoe_radius: float = 0.0
var _landing_slow_duration: float = 0.0

var _hurt_flash_timer: float = 0.0
var _visual_root: Node3D = null
var _stone_sprite: Sprite3D = null
var _rock_mats: Array[StandardMaterial3D] = []
var _slime_coat_node: Node3D = null
var _warn_root: Node3D = null
var _warn_fill: MeshInstance3D = null
var _hp_bar_fill: MeshInstance3D = null
var _hurtbox: Area3D = null
var _nav_obstacle: NavigationObstacle3D = null


static func spawn_stone(
	parent: Node,
	start_pos: Vector3,
	target_pos: Vector3,
	p_is_giant: bool,
	p_boss: Variant,
	p_flight_dur: float = 0.55,
	p_arc_height: float = 2.4,
	p_landing_dmg: float = 0.0,
	p_landing_radius: float = 0.0,
	p_landing_slow_dur: float = 0.0
) -> DestructibleStone:
	if parent == null or not is_instance_valid(parent):
		return null
	var stone := DestructibleStone.new()
	stone.is_giant = p_is_giant
	stone.owner_boss = p_boss
	stone.collision_radius = GIANT_RADIUS if p_is_giant else SMALL_RADIUS
	stone.effective_max_hp = GIANT_HP if p_is_giant else SMALL_HP
	stone.current_hp = stone.effective_max_hp
	stone._flight_start = Vector3(start_pos.x, 0.0, start_pos.z)
	var lim: float = ArenaManager.ARENA_HALF_EXTENT - stone.collision_radius - 0.5
	stone._flight_end = Vector3(clampf(target_pos.x, -lim, lim), 0.0, clampf(target_pos.z, -lim, lim))
	stone._flight_duration = maxf(0.15, p_flight_dur)
	stone._flight_arc_height = maxf(0.5, p_arc_height)
	stone._landing_aoe_damage = maxf(0.0, p_landing_dmg)
	stone._landing_aoe_radius = maxf(0.0, p_landing_radius)
	stone._landing_slow_duration = maxf(0.0, p_landing_slow_dur)
	stone._in_flight = true
	stone._flight_elapsed = 0.0

	parent.add_child(stone)
	stone.global_position = stone._flight_start
	return stone


func _ready() -> void:
	collision_layer = GameEvents.LAYER_ENEMY_BODY
	collision_mask = 0
	add_to_group("enemy_units")
	add_to_group("destructible_stones")
	add_to_group("arena_transient_fx")
	if not is_giant and ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		ArenaManager.boss_telemetry.record_small_stone_spawned()

	_build_collision_and_hurtbox()
	_build_visuals()
	_build_overhead_hp_bar()


func _build_collision_and_hurtbox() -> void:
	var h: float = 1.45 if is_giant else 0.78
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = collision_radius
	cyl_shape.height = h
	col.shape = cyl_shape
	col.position.y = h * 0.5
	add_child(col)

	# NavigationObstacle3D：阻礙尋路與移動但不完全擋死
	_nav_obstacle = NavigationObstacle3D.new()
	_nav_obstacle.radius = collision_radius + 0.12
	_nav_obstacle.avoidance_enabled = true
	_nav_obstacle.height = h
	add_child(_nav_obstacle)

	# Layer 6: Enemy_Hurtbox（供英雄武器與我方小兵偵測受擊）
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.collision_layer = GameEvents.LAYER_ENEMY_HURTBOX
	_hurtbox.collision_mask = 0
	var hcol := CollisionShape3D.new()
	hcol.shape = cyl_shape.duplicate()
	hcol.position.y = h * 0.5
	_hurtbox.add_child(hcol)
	add_child(_hurtbox)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var scale_f: float = 2.0 if is_giant else 1.0
	var tex_path: String = "res://assets/units/boss_stone_slime/prop_stone_giant_states.png" if is_giant else "res://assets/units/boss_stone_slime/prop_stone_small_states.png"
	if ResourceLoader.exists(tex_path):
		var tex: Texture2D = load(tex_path) as Texture2D
		if tex != null:
			_stone_sprite = Sprite3D.new()
			_stone_sprite.texture = tex
			_stone_sprite.hframes = 3
			_stone_sprite.vframes = 1
			_stone_sprite.frame = 0
			_stone_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			_stone_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			_stone_sprite.pixel_size = 0.0068 if is_giant else 0.0038
			_stone_sprite.position = Vector3(0.0, 0.72 if is_giant else 0.40, 0.0)
			# 空中落石排序高於小兵單位（render_priority=20 + sorting_offset），落地後恢復；陰影維持地面層
			_stone_sprite.render_priority = 20 if _in_flight else 0
			_stone_sprite.sorting_offset = 4.0 if _in_flight else 0.0
			_visual_root.add_child(_stone_sprite)

	if _stone_sprite == null:
		var base_gray := Color(0.50, 0.52, 0.56, 1.0) if not is_giant else Color(0.42, 0.44, 0.49, 1.0)

		# 態 1：多面灰岩塊（主岩塊 + 側角稜岩）
		var main_rock := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.36 * scale_f
		sph.height = 0.68 * scale_f
		sph.radial_segments = 7
		sph.rings = 4
		var mat1 := StandardMaterial3D.new()
		mat1.albedo_color = base_gray
		mat1.roughness = 0.92
		sph.material = mat1
		main_rock.mesh = sph
		main_rock.position = Vector3(0.0, 0.32 * scale_f, 0.0)
		main_rock.scale = Vector3(1.05, 0.92, 0.96)
		_visual_root.add_child(main_rock)
		_rock_mats.append(mat1)

		var side_rock := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.38, 0.46, 0.34) * scale_f
		var mat2 := StandardMaterial3D.new()
		mat2.albedo_color = base_gray.darkened(0.12)
		mat2.roughness = 0.95
		box.material = mat2
		side_rock.mesh = box
		side_rock.position = Vector3(0.14 * scale_f, 0.25 * scale_f, 0.08 * scale_f)
		side_rock.rotation = Vector3(0.22, 0.65, -0.18)
		_visual_root.add_child(side_rock)
		_rock_mats.append(mat2)

		# 態 2：白絲裹附覆蓋層（預設隱藏，被技能 5 或黏液池觸及時顯示）
		_slime_coat_node = Node3D.new()
		_slime_coat_node.visible = false
		_visual_root.add_child(_slime_coat_node)

		var coat_mesh := MeshInstance3D.new()
		var csph := SphereMesh.new()
		csph.radius = 0.42 * scale_f
		csph.height = 0.78 * scale_f
		csph.radial_segments = 10
		csph.rings = 6
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.albedo_color = Color(0.95, 0.98, 1.0, 0.56)
		csph.material = cmat
		coat_mesh.mesh = csph
		coat_mesh.position = Vector3(0.0, 0.34 * scale_f, 0.0)
		_slime_coat_node.add_child(coat_mesh)

		var silk_band := MeshInstance3D.new()
		var btorus := TorusMesh.new()
		btorus.inner_radius = 0.34 * scale_f
		btorus.outer_radius = 0.43 * scale_f
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = Color(1.0, 1.0, 1.0, 0.92)
		btorus.material = bmat
		silk_band.mesh = btorus
		silk_band.position = Vector3(0.0, 0.24 * scale_f, 0.0)
		silk_band.rotation = Vector3(0.35, 0.0, 0.25)
		_slime_coat_node.add_child(silk_band)

	# 態 3：吼叫引爆 3.0s 紅圈預警（預設隱藏）
	_warn_root = Node3D.new()
	_warn_root.visible = false
	add_child(_warn_root)

	var exp_r: float = get_explosion_radius()
	var ring := MeshInstance3D.new()
	var rtor := TorusMesh.new()
	rtor.inner_radius = maxf(0.15, exp_r - 0.07)
	rtor.outer_radius = exp_r
	# 爆石紅圈改走橢圓裁切 Shader ＋ render_priority = -14（繪製於圍牆下方，不蓋牆也不溢出場外）
	var oval_shader: Shader = load("res://scripts/ai/oval_aoe_clip.gdshader") as Shader
	var rcol := Color(1.0, 0.24, 0.16, 0.62)
	if oval_shader != null:
		var rsh := ShaderMaterial.new()
		rsh.shader = oval_shader
		rsh.set_shader_parameter("tint_color", rcol)
		rsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		rsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		rsh.render_priority = -14
		rtor.material = rsh
	else:
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.render_priority = -14
		rmat.albedo_color = rcol
		rtor.material = rmat
	ring.mesh = rtor
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06
	_warn_root.add_child(ring)

	_warn_fill = MeshInstance3D.new()
	var fcyl := CylinderMesh.new()
	fcyl.top_radius = exp_r
	fcyl.bottom_radius = exp_r
	fcyl.height = 0.03
	var fcol := Color(1.0, 0.24, 0.14, 0.09)
	if oval_shader != null:
		var fsh := ShaderMaterial.new()
		fsh.shader = oval_shader
		fsh.set_shader_parameter("tint_color", fcol)
		fsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		fsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		fsh.render_priority = -15
		fcyl.material = fsh
	else:
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.render_priority = -15
		fmat.albedo_color = fcol
		fcyl.material = fmat
	_warn_fill.mesh = fcyl
	_warn_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warn_fill.position.y = 0.04
	_warn_fill.scale = Vector3(0.08, 1.0, 0.08)
	_warn_root.add_child(_warn_fill)


func _build_overhead_hp_bar() -> void:
	var bar_root := Node3D.new()
	bar_root.position = Vector3(0.0, 1.65 if is_giant else 0.98, 0.0)
	add_child(bar_root)

	var bw: float = 1.05 if is_giant else 0.68
	_add_bar_quad(bar_root, Vector2(bw, 0.09), Vector3(0.0, 0.0, 0.0), Color(0.10, 0.10, 0.12, 0.85))
	_hp_bar_fill = _add_bar_quad(bar_root, Vector2(bw - 0.03, 0.06), Vector3(0.0, 0.0, 0.01), Color(0.96, 0.78, 0.26, 1.0))


func _add_bar_quad(parent: Node3D, sz: Vector2, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = true
	m.albedo_color = col
	q.material = m
	mi.mesh = q
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func is_alive() -> bool:
	return not is_dead


func is_untargetable() -> bool:
	return is_dead or _in_flight


func get_explosion_radius() -> float:
	return GIANT_EXPLODE_RADIUS if is_giant else SMALL_EXPLODE_RADIUS


func get_explosion_damage() -> float:
	var atk_scale: float = ArenaManager.get_atk_multiplier_for_unit("boss_stone_slime")
	return (GIANT_EXPLODE_DAMAGE if is_giant else SMALL_EXPLODE_DAMAGE) * atk_scale


## 態 2：裹上白絲（技能 5 或黏液池觸及）
func apply_slime_coat() -> void:
	if is_dead or is_slime_coated:
		return
	is_slime_coated = true
	if is_instance_valid(_slime_coat_node):
		_slime_coat_node.visible = true


## 態 3：由技能 4 吼叫啟動 3.0s 引爆閃光倒數（乘算 Engine.time_scale）
func start_roar_detonation(countdown: float = 3.0) -> void:
	if is_dead or is_detonating:
		return
	is_detonating = true
	detonate_duration = maxf(0.5, countdown)
	detonate_timer = detonate_duration
	if is_instance_valid(_warn_root):
		_warn_root.visible = true
	if is_instance_valid(_warn_fill):
		_warn_fill.scale = Vector3(0.08, 1.0, 0.08)
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/gapfill/vfx_rock_warning_pulse_1x6.png",
		global_position + Vector3(0.0, 0.95 if is_giant else 0.55, 0.0),
		6, 12.0, 0.011 if is_giant else 0.0075, Vector3.RIGHT, get_parent()
	)
	_stone_aoe_seq += 1
	GameEvents.ground_aoe_spawned.emit(_stone_aoe_seq, global_position, get_explosion_radius(), "enemy")


func cancel_detonation() -> void:
	is_detonating = false
	detonate_timer = 0.0
	time_stasis_timer = 0.0
	if is_instance_valid(_warn_root):
		_warn_root.visible = false


## RTS 主動魔法 R「時間凝滯」：僅對正在 3.0s 閃光倒數中之石頭生效，暫停倒數 3.0s（重複施放刷新）
func apply_time_stasis(duration: float = 3.0) -> bool:
	if is_dead or not is_detonating:
		return false
	time_stasis_timer = maxf(time_stasis_timer, duration)
	return true


func _process(delta: float) -> void:
	if is_dead:
		return

	if _hurt_flash_timer > 0.0:
		_hurt_flash_timer = maxf(0.0, _hurt_flash_timer - delta)

	# 1. 拋物線噴出／投擲落點（乘算 Engine.time_scale）
	if _in_flight:
		_flight_elapsed += delta
		var t: float = clampf(_flight_elapsed / _flight_duration, 0.0, 1.0)
		var pos: Vector3 = _flight_start.lerp(_flight_end, t)
		var arc_y: float = 4.0 * _flight_arc_height * t * (1.0 - t)
		global_position = Vector3(pos.x, 0.0, pos.z)
		if is_instance_valid(_visual_root):
			_visual_root.position.y = arc_y
		if t >= 1.0:
			_on_landed()
		return

	# 2. 技能 4 吼叫 3.0s 閃光倒數（乘算 Engine.time_scale，時間凝滯期間暫停倒數）
	if is_detonating:
		if time_stasis_timer > 0.0:
			time_stasis_timer = maxf(0.0, time_stasis_timer - delta)
			var prog_st: float = clampf(1.0 - (detonate_timer / maxf(0.1, detonate_duration)), 0.0, 1.0)
			_update_rock_tint(true, prog_st)
			return
		detonate_timer -= delta
		var prog: float = clampf(1.0 - (detonate_timer / maxf(0.1, detonate_duration)), 0.0, 1.0)
		if is_instance_valid(_warn_fill):
			var s: float = lerpf(0.08, 1.0, prog)
			_warn_fill.scale = Vector3(s, 1.0, s)
		_update_rock_tint(true, prog)
		if detonate_timer <= 0.0:
			_explode_from_roar()
			return
	else:
		_update_rock_tint(false, 0.0)


func _on_landed() -> void:
	_in_flight = false
	global_position = _flight_end
	if is_instance_valid(_visual_root):
		_visual_root.position.y = 0.0
	if is_instance_valid(_stone_sprite):
		_stone_sprite.render_priority = 0
		_stone_sprite.sorting_offset = 0.0
	CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/gapfill/vfx_dust_landing_1x6.png",
		global_position + Vector3(0.0, 0.12, 0.0),
		6, 16.0, 0.014 if is_giant else 0.008, Vector3.RIGHT, get_parent()
	)

	# 若帶有落地 AOE（技能 2 巨石投擲）：結算範圍傷害與 slow_40 緩速
	if _landing_aoe_damage > 0.0 and _landing_aoe_radius > 0.0 and get_tree() != null:
		for node in get_tree().get_nodes_in_group("ally_units"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var t3: Node3D = node as Node3D
			var tr_v: Variant = t3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.45
			var dist: float = Vector2(t3.global_position.x - global_position.x, t3.global_position.z - global_position.z).length()
			if dist <= _landing_aoe_radius + tr:
				var pkt := DamagePacket.create(
					owner_boss if is_instance_valid(owner_boss) else null,
					"enemy",
					DamagePacket.AttackType.GROUND_AOE,
					_landing_aoe_damage,
					1.2,
					true,
					1.8
				)
				pkt.set_source_position(global_position)
				pkt.is_boss_aoe = true
				pkt.damage_cause = "boulder_throw"
				if _landing_slow_duration > 0.0:
					pkt.statuses_to_apply.append({"id": "slow_40", "duration": _landing_slow_duration, "intensity": 1.0})
				if t3.has_method("receive_damage"):
					t3.call("receive_damage", pkt)
		_spawn_ring_vfx(global_position, _landing_aoe_radius, Color(0.85, 0.72, 0.50, 0.75), 0.30)


func _update_rock_tint(flashing: bool, prog: float) -> void:
	if is_instance_valid(_stone_sprite):
		# 三態切幀：0 = 灰石、1 = 白絲裹附、2 = 3.0s 紅閃倒數
		_stone_sprite.frame = 2 if flashing else (1 if is_slime_coated else 0)
		if _hurt_flash_timer > 0.0:
			_stone_sprite.modulate = Color(1.65, 1.65, 1.65, 1.0)
		elif flashing:
			var freq: float = lerpf(10.0, 28.0, prog)
			var pulse: float = 0.5 + 0.5 * sin(prog * freq * PI)
			_stone_sprite.modulate = Color(1.0, 0.72 + 0.28 * pulse, 0.72 + 0.28 * pulse, 1.0)
		else:
			_stone_sprite.modulate = Color.WHITE
		return

	var base_gray := Color(0.50, 0.52, 0.56, 1.0) if not is_giant else Color(0.42, 0.44, 0.49, 1.0)
	var col: Color = base_gray
	if _hurt_flash_timer > 0.0:
		col = Color(1.65, 1.65, 1.65, 1.0)
	elif flashing:
		var freq: float = lerpf(10.0, 28.0, prog)
		var pulse: float = 0.5 + 0.5 * sin(prog * freq * PI)
		col = base_gray.lerp(Color(1.0, 0.22, 0.16, 1.0), 0.35 + 0.65 * pulse)
	for m in _rock_mats:
		m.albedo_color = col


## 受擊判定：支援英雄 5 把武器與我方小兵攻擊
func receive_damage(packet: DamagePacket) -> float:
	if packet == null or is_dead or _in_flight:
		return 0.0
	if packet.source_faction == "enemy":
		return 0.0
	var actual: float = maxf(0.0, packet.base_damage)
	if actual <= 0.0:
		return 0.0
	_last_hit_by_hero = (packet.attacker == ArenaManager.hero) or (packet.source_faction == "player")
	_last_hit_wave_id = 0
	if not _last_hit_by_hero and packet.attacker != null and is_instance_valid(packet.attacker):
		var wid_v: Variant = packet.attacker.get("boss_wave_id")
		if wid_v != null:
			_last_hit_wave_id = int(wid_v)
	current_hp = maxf(0.0, current_hp - actual)
	_hurt_flash_timer = 0.10
	GameEvents.damage_number_requested.emit(actual, global_position + Vector3(0.0, 1.35 if is_giant else 0.90, 0.0), packet.hit_style)
	if is_instance_valid(_hp_bar_fill):
		_hp_bar_fill.scale.x = maxf(0.001, clampf(current_hp / maxf(1.0, effective_max_hp), 0.0, 1.0))

	if current_hp <= 0.0:
		_break_by_allies()
	return actual


## 被我方打碎（含 3.0s 閃光期間防呆：立即取消爆炸，對周圍 4.0m 我方掛載 1 層獨立計時破石 HoT）
func _break_by_allies() -> void:
	if is_dead:
		return
	var was_detonating: bool = is_detonating
	time_stasis_timer = 0.0
	cancel_detonation()
	_mark_dead_and_disable()
	if ArenaManager.battle_stats != null:
		ArenaManager.battle_stats.call("record_stone_broken")
	if ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
		ArenaManager.boss_telemetry.record_stone_broken(_last_hit_by_hero, _last_hit_wave_id)

	if get_tree() != null:
		for node in get_tree().get_nodes_in_group("ally_units"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.is_in_group("weapon_minions"):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var dist: float = Vector2(n3.global_position.x - global_position.x, n3.global_position.z - global_position.z).length()
			if dist <= BREAK_HOT_RADIUS:
				var sm: StatusManager = n3.get_node_or_null("StatusManager") as StatusManager
				if sm != null:
					sm.add_independent_stack("stone_break_hot", StatusManager.INDEPENDENT_STACK_DURATION, StatusManager.INDEPENDENT_STACK_MAX, false)

	_spawn_ring_vfx(global_position, BREAK_HOT_RADIUS, Color(0.35, 0.98, 0.58, 0.72), 0.38)
	var tag: String = "拆爆成功! 破石HoT" if was_detonating else "破石 HoT!"
	GameEvents.counter_triggered.emit(tag, global_position + Vector3(0.0, 1.5, 0.0))
	queue_free()


## 被吼叫倒數 3.0s 引爆：紅圈 GROUND_AOE 傷害 ＋ 全場我方（含英雄）掛 1 層獨立計時爆石 DoT
func _explode_from_roar() -> void:
	if is_dead:
		return
	var coated: bool = is_slime_coated
	var exp_pos: Vector3 = global_position
	var exp_r: float = get_explosion_radius()
	var exp_dmg: float = get_explosion_damage()
	var parent_node: Node = get_parent()

	cancel_detonation()
	_mark_dead_and_disable()

	if get_tree() != null:
		for node in get_tree().get_nodes_in_group("ally_units"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.is_in_group("weapon_minions"):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var tr_v: Variant = n3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.45
			var dist: float = Vector2(n3.global_position.x - exp_pos.x, n3.global_position.z - exp_pos.z).length()
			# 1. 紅圈範圍內造成 GROUND_AOE 爆發傷害
			if dist <= exp_r + tr:
				var pkt := DamagePacket.create(
					owner_boss if is_instance_valid(owner_boss) else null,
					"enemy",
					DamagePacket.AttackType.GROUND_AOE,
					exp_dmg,
					1.2 if is_giant else 0.8,
					true,
					2.2 if is_giant else 1.2
				)
				pkt.set_source_position(exp_pos)
				pkt.is_boss_aoe = true
				pkt.damage_cause = "stone_explode"
				if n3.has_method("receive_damage"):
					n3.call("receive_damage", pkt)

			# 2. 全場所有我方單位（含英雄）掛載 1 層獨立計時爆石 DoT
			var sm: StatusManager = n3.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				var inv: bool = n3.has_method("is_invincible") and n3.call("is_invincible") == true
				sm.add_independent_stack("stone_explode_dot", StatusManager.INDEPENDENT_STACK_DURATION, StatusManager.INDEPENDENT_STACK_MAX, inv)

	# 3. 若已裹上白絲（態 2），額外在原地留下一灘黏液池
	if coated and parent_node != null and is_instance_valid(parent_node):
		SlimePool.spawn(parent_node, exp_pos, 3.4 if is_giant else 2.5, 6.0)

	_spawn_ring_vfx(exp_pos, exp_r, Color(1.0, 0.25, 0.14, 0.88), 0.36)
	CombatJuice.play_sfx_slot("sfx_rock_explode")
	GameEvents.counter_triggered.emit("爆石! 全場DoT", exp_pos + Vector3(0.0, 1.8, 0.0))
	queue_free()


## 被首領技能 6「黏液吞噬」吸收：不爆炸、不觸發破石 HoT
func consume_by_boss() -> void:
	if is_dead:
		return
	cancel_detonation()
	_mark_dead_and_disable()
	queue_free()


func _mark_dead_and_disable() -> void:
	is_dead = true
	collision_layer = 0
	if is_instance_valid(_hurtbox):
		_hurtbox.set_deferred("monitoring", false)
		_hurtbox.set_deferred("monitorable", false)
	if is_instance_valid(_nav_obstacle):
		_nav_obstacle.avoidance_enabled = false


func _spawn_ring_vfx(center: Vector3, rad: float, col: Color, dur: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var ring := MeshInstance3D.new()
	ring.add_to_group("arena_transient_fx")
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.15, rad - 0.18)
	torus.outer_radius = rad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(ring)
	ring.global_position = Vector3(center.x, 0.10, center.z)
	ring.scale = Vector3(0.25, 1.0, 0.25)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE, dur)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)
