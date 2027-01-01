class_name RtsTacticalController
extends Node3D
## Phase 3 RTS 共鳴策略 v5.1 與手把虛擬戰術游標控制器（P12-08）
## - 全程以 Unscaled 真實時間運作（0.1x 子彈時間下全速 60 FPS，不影響 AudioManager 濾波）
## - 統一地面基準常數 GROUND_PLANE_Y = 0.0 / DECAL_Y = 0.08，消除斜角鏡頭視差偏移
## - 6 兵種共鳴策略（槍/弓 30、聖焰/盾/騎/刺 45）＋三大操作模式（◎指定目標 / ◯指定區塊 / ⟶兩段路徑）
## - 統一疊加防膨脹：k = min(max(N - 1, 0), 4)，1.0 + 0.1 * k（最高 140%）僅乘固定基礎總效果；N > 5 全數演出、總傷封頂均分
## - 嚴格取消層級：rts_cancel（右鍵/B）逐層退回（路徑②→路徑①→退出瞄準態，留在 RTS）；toggle_rts（Shift/LT）直接退出 RTS；絕不扣共鳴

const GROUND_PLANE_Y: float = 0.0
const DECAL_Y: float = 0.08
const CURSOR_MOVE_SPEED: float = 18.0
const MAGNETIC_SNAP_RADIUS: float = 2.6
const ZONE_RADIUS: float = 4.0
const WALL_WIDTH: float = 6.0
const WALL_THICKNESS: float = 1.2
const WALL_DR_AURA_RADIUS: float = 3.5
const CHARGE_WIDTH: float = 3.2
const CHARGE_MIN_CONFIRM_DIST: float = 1.0
const CHARGE_MIN_EXTEND_DIST: float = 3.0
const CHARGE_MAX_DIST: float = 12.0

const RESONANCE_CAPS: Dictionary = {
	"ally_spearman": 5,
	"ally_archer": 5,
	"ally_holy_mage": 5,
	"ally_shield": 5,
	"ally_cavalry": 5,
	"ally_assassin": 5,
}

## RTS 主動魔法 Q/E/R v1.1 規格（獨立長 CD、不扣共鳴、沿用 ◯ 指定區塊預覽、純 Sprite VFX）
const MAGIC_SPECS: Dictionary = {
	1: {
		"id": "battle_frenzy",
		"name": "戰場號令",
		"radius": 6.0,
		"duration": 6.0,
		"cd": 50.0,
		"color": Color(1.0, 0.45, 0.20, 0.92),
		"vfx": "res://assets/vfx/gapfill/vfx_corrupt_empower_aura_loop_1x6.png",
		"vfx_frames": 6,
	},
	2: {
		"id": "healing_spring",
		"name": "治癒之泉",
		"radius": 5.5,
		"duration": 4.0,
		"cd": 30.0,
		"color": Color(0.32, 0.98, 0.58, 0.92),
		"vfx": "res://assets/vfx/gapfill/vfx_heal_potion_sparkle_1x6.png",
		"vfx_frames": 6,
	},
	3: {
		"id": "time_stasis",
		"name": "時間凝滯",
		"radius": 5.0,
		"duration": 3.0,
		"cd": 45.0,
		"color": Color(0.45, 0.85, 1.0, 0.92),
		"vfx": "res://assets/vfx/gapfill/vfx_freeze_block_loop_1x4.png",
		"vfx_frames": 4,
	},
}

const MAGIC_CINEMATIC_DURATION: float = 0.25
const MAGIC_CINEMATIC_TIME_SCALE: float = 0.05

var hero: Node3D = null
var is_active: bool = false

## 虛擬戰術游標狀態
var cursor_world_pos: Vector3 = Vector3.ZERO
var snapped_target: Node3D = null
var snapped_kind: String = "" # "stone_exploding" / "stone" / "boss" / "enemy"
var _locked_magnetic_target: Node3D = null
var _rts_cancel_held: bool = false

## RTS 主動魔法 Q/E/R 狀態與冷卻（CD 乘算 Engine.time_scale；演出計時器為 Unscaled 且跟隨暫停凍結）
var magic_cooldowns: Dictionary = {1: 0.0, 2: 0.0, 3: 0.0}
var pending_magic_slot: int = 0
var _magic_cinematic_timer: float = 0.0

## F 共鳴策略瞄準狀態（支援 target / zone / path_wall / path_charge）
var pending_resonance_id: String = ""
var pending_resonance_label: String = ""
var pending_resonance_cost: float = 0.0
var pending_resonance_mode: String = "target"
var _path_stage: int = 0 # 0=非路徑, 1=選起點/中心, 2=拉方向/終點
var _path_p1: Vector3 = Vector3.ZERO

## 場上持續型共鳴實體（聖焰噴柱、盾牆光環；受 Engine.time_scale 乘算）
var _active_flame_pillars: Array[Dictionary] = []
var _active_shield_walls: Array[Dictionary] = []

## 3D 視覺節點（游標環、磁吸鎖定環、區塊預覽環、路徑矩形預覽、即時連線）
var _cursor_root: Node3D = null
var _cursor_ring: MeshInstance3D = null
var _cursor_ring_mat: StandardMaterial3D = null
var _cursor_label: Label3D = null
var _snap_ring: MeshInstance3D = null
var _snap_ring_mat: StandardMaterial3D = null
var _zone_preview_ring: MeshInstance3D = null
var _zone_preview_mat: StandardMaterial3D = null
var _path_preview_box: MeshInstance3D = null
var _path_preview_mat: StandardMaterial3D = null
var _lines_mesh_inst: MeshInstance3D = null
var _lines_mesh: ImmediateMesh = null
var _lines_mat: StandardMaterial3D = null
var _pulse_time: float = 0.0


func setup(hero_node: Node3D) -> void:
	hero = hero_node
	_build_visuals()
	set_rts_active(false)
	GameEvents.battle_cleared.connect(_clear_persistent_resonance_fx)


func _build_visuals() -> void:
	_cursor_root = Node3D.new()
	_cursor_root.name = "RtsVirtualCursor"
	_cursor_root.top_level = true
	add_child(_cursor_root)

	_cursor_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.52
	torus.outer_radius = 0.68
	_cursor_ring_mat = StandardMaterial3D.new()
	_cursor_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_ring_mat.no_depth_test = true
	_cursor_ring_mat.render_priority = 22
	_cursor_ring_mat.albedo_color = Color(0.35, 0.90, 1.0, 0.92)
	torus.material = _cursor_ring_mat
	_cursor_ring.mesh = torus
	_cursor_ring.position = Vector3(0.0, DECAL_Y, 0.0)
	_cursor_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_cursor_ring)

	_cursor_label = Label3D.new()
	_cursor_label.position = Vector3(0.0, 0.85, 0.0)
	_cursor_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cursor_label.no_depth_test = true
	_cursor_label.render_priority = 24
	_cursor_label.font_size = 24
	_cursor_label.outline_size = 6
	_cursor_label.modulate = Color(1.0, 0.96, 0.72, 1.0)
	_cursor_root.add_child(_cursor_label)

	_snap_ring = MeshInstance3D.new()
	_snap_ring.top_level = true
	var snap_torus := TorusMesh.new()
	snap_torus.inner_radius = 0.82
	snap_torus.outer_radius = 1.02
	_snap_ring_mat = StandardMaterial3D.new()
	_snap_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_snap_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_snap_ring_mat.no_depth_test = true
	_snap_ring_mat.render_priority = 23
	_snap_ring_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.95)
	snap_torus.material = _snap_ring_mat
	_snap_ring.mesh = snap_torus
	_snap_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snap_ring.visible = false
	add_child(_snap_ring)

	# ◯ 指定區塊（r = 4.0m）3D 地面預覽環
	_zone_preview_ring = MeshInstance3D.new()
	_zone_preview_ring.top_level = true
	var zt := TorusMesh.new()
	zt.inner_radius = ZONE_RADIUS - 0.14
	zt.outer_radius = ZONE_RADIUS
	_zone_preview_mat = StandardMaterial3D.new()
	_zone_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_zone_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_zone_preview_mat.no_depth_test = true
	_zone_preview_mat.render_priority = 21
	_zone_preview_mat.albedo_color = Color(1.0, 0.78, 0.24, 0.88)
	zt.material = _zone_preview_mat
	_zone_preview_ring.mesh = zt
	_zone_preview_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_preview_ring.visible = false
	add_child(_zone_preview_ring)

	# ⟶ 兩段路徑（盾牆 6.0×1.2m / 騎兵 3.2×L）3D 地面矩形預覽
	_path_preview_box = MeshInstance3D.new()
	_path_preview_box.top_level = true
	var pbox := BoxMesh.new()
	pbox.size = Vector3(1.0, 0.04, 1.0)
	_path_preview_mat = StandardMaterial3D.new()
	_path_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_path_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_path_preview_mat.no_depth_test = true
	_path_preview_mat.render_priority = 20
	_path_preview_mat.albedo_color = Color(0.38, 0.88, 1.0, 0.45)
	pbox.material = _path_preview_mat
	_path_preview_box.mesh = pbox
	_path_preview_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path_preview_box.visible = false
	add_child(_path_preview_box)

	_lines_mesh_inst = MeshInstance3D.new()
	_lines_mesh_inst.name = "RtsTacticalLines"
	_lines_mesh_inst.top_level = true
	_lines_mesh = ImmediateMesh.new()
	_lines_mat = StandardMaterial3D.new()
	_lines_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lines_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lines_mat.vertex_color_use_as_albedo = true
	_lines_mat.no_depth_test = true
	_lines_mat.render_priority = 18
	_lines_mesh_inst.mesh = _lines_mesh
	_lines_mesh_inst.material_override = _lines_mat
	_lines_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lines_mesh_inst)


func set_rts_active(active: bool) -> void:
	is_active = active
	if not active:
		cancel_resonance_targeting(false)
		cancel_magic_targeting(false)
		snapped_target = null
		snapped_kind = ""
		_locked_magnetic_target = null
		_rts_cancel_held = false
		if is_instance_valid(_cursor_root):
			_cursor_root.visible = false
		if is_instance_valid(_snap_ring):
			_snap_ring.visible = false
		if is_instance_valid(_zone_preview_ring):
			_zone_preview_ring.visible = false
		if is_instance_valid(_path_preview_box):
			_path_preview_box.visible = false
		if _lines_mesh != null:
			_lines_mesh.clear_surfaces()
		return
	if is_instance_valid(hero):
		cursor_world_pos = Vector3(hero.global_position.x, GROUND_PLANE_Y, hero.global_position.z)
	if is_instance_valid(_cursor_root):
		_cursor_root.visible = true


func is_targeting_resonance() -> bool:
	return not pending_resonance_id.is_empty()


func is_targeting_magic() -> bool:
	return pending_magic_slot >= 1 and pending_magic_slot <= 3


func is_magic_cinematic_active() -> bool:
	return _magic_cinematic_timer > 0.0


func toggle_magnetic_lock() -> void:
	if is_instance_valid(_locked_magnetic_target):
		_locked_magnetic_target = null
		if is_instance_valid(hero):
			GameEvents.counter_triggered.emit("解除戰術鎖定", hero.global_position + Vector3(0.0, 2.2, 0.0))
		return
	if is_instance_valid(snapped_target):
		_locked_magnetic_target = snapped_target
		GameEvents.counter_triggered.emit("磁吸鎖定目標", snapped_target.global_position + Vector3(0.0, 2.0, 0.0))


func request_magic_slot(slot: int) -> void:
	if not MAGIC_SPECS.has(slot):
		return
	if _magic_cinematic_timer > 0.0:
		return
	# 瞄準中再按同一鍵 → 取消瞄準（留在 RTS）
	if pending_magic_slot == slot:
		cancel_magic_targeting(true)
		return
	var spec: Dictionary = MAGIC_SPECS[slot] as Dictionary
	var cd_rem: float = float(magic_cooldowns.get(slot, 0.0))
	# CD 中按下直接擋下提示冷卻，絕不先取消 F 共鳴瞄準
	if cd_rem > 0.05:
		if is_instance_valid(hero):
			GameEvents.counter_triggered.emit("%s 冷卻中 (%.1fs)" % [str(spec["name"]), cd_rem], hero.global_position + Vector3(0.0, 2.2, 0.0))
		return
	# 合法就緒：與 F 共鳴互斥，先取消 F 瞄準再進入（或無縫切換）魔法預覽
	cancel_resonance_targeting(false)
	pending_magic_slot = slot
	_emit_targeting_hud()


func cancel_magic_targeting(show_toast: bool = true) -> void:
	if pending_magic_slot == 0:
		return
	var prev_name: String = str((MAGIC_SPECS.get(pending_magic_slot, {}) as Dictionary).get("name", "魔法"))
	pending_magic_slot = 0
	if is_instance_valid(_zone_preview_ring) and not is_targeting_resonance():
		_zone_preview_ring.visible = false
	GameEvents.rts_resonance_targeting_changed.emit(false, {})
	if show_toast and is_instance_valid(hero):
		GameEvents.counter_triggered.emit("取消 %s（未扣 CD）" % prev_name, hero.global_position + Vector3(0.0, 2.2, 0.0))


func get_magic_slot_status() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot in [1, 2, 3]:
		var spec: Dictionary = MAGIC_SPECS[slot] as Dictionary
		var rem: float = maxf(0.0, float(magic_cooldowns.get(slot, 0.0)))
		out.append({
			"slot": slot,
			"id": str(spec["id"]),
			"name": str(spec["name"]),
			"remaining": rem,
			"cd": float(spec["cd"]),
			"targeting": pending_magic_slot == slot,
			"ready": rem <= 0.05,
		})
	return out


func begin_resonance_targeting(unit_id: String, label: String, cost: float, mode: String = "target") -> void:
	pending_resonance_id = unit_id
	pending_resonance_label = label
	pending_resonance_cost = cost
	pending_resonance_mode = mode
	_path_stage = 1 if mode in ["path_wall", "path_charge"] else 0
	_path_p1 = Vector3.ZERO
	_emit_targeting_hud()


func step_back_or_cancel_targeting(show_toast: bool = true) -> void:
	if not is_targeting_resonance():
		return
	if _path_stage == 2:
		_path_stage = 1
		_emit_targeting_hud()
		if show_toast and is_instance_valid(hero):
			GameEvents.counter_triggered.emit("退回 ① 重選起點", hero.global_position + Vector3(0.0, 2.2, 0.0))
		return
	cancel_resonance_targeting(show_toast)


func cancel_resonance_targeting(show_toast: bool = true) -> void:
	if pending_resonance_id.is_empty():
		return
	var prev_label: String = pending_resonance_label
	pending_resonance_id = ""
	pending_resonance_label = ""
	pending_resonance_cost = 0.0
	pending_resonance_mode = "target"
	_path_stage = 0
	if is_instance_valid(_zone_preview_ring):
		_zone_preview_ring.visible = false
	if is_instance_valid(_path_preview_box):
		_path_preview_box.visible = false
	GameEvents.rts_resonance_targeting_changed.emit(false, {})
	if show_toast and is_instance_valid(hero):
		GameEvents.counter_triggered.emit("取消 %s（未扣共鳴）" % prev_label, hero.global_position + Vector3(0.0, 2.2, 0.0))


func _emit_targeting_hud() -> void:
	if is_targeting_magic():
		var spec: Dictionary = MAGIC_SPECS[pending_magic_slot] as Dictionary
		var rad: float = float(spec["radius"])
		var valid_cnt: int = _collect_magic_valid_targets(pending_magic_slot, get_effective_target_pos()).size()
		GameEvents.rts_resonance_targeting_changed.emit(true, {
			"unit_id": str(spec["id"]),
			"label": "魔法・%s" % str(spec["name"]),
			"alive_n": valid_cnt,
			"cost": 0.0,
			"is_magic": true,
			"stage_text": "◯ 指定區塊 (r=%.1fm｜目標 %d)" % [rad, valid_cnt],
		})
		return
	if not is_targeting_resonance():
		GameEvents.rts_resonance_targeting_changed.emit(false, {})
		return
	var alive_n: int = _collect_all_eligible_units(pending_resonance_id).size()
	var stage_txt: String = "◎ 指定目標"
	if pending_resonance_mode == "zone":
		stage_txt = "◯ 指定區塊 (r=%.0fm)" % ZONE_RADIUS
	elif pending_resonance_mode == "path_wall":
		stage_txt = "① 選盾牆中心 → ② 拉朝向" if _path_stage == 1 else "② 拉法線朝向（≥1.0m）"
	elif pending_resonance_mode == "path_charge":
		stage_txt = "① 選衝鋒起點 → ② 拉終點" if _path_stage == 1 else "② 拉衝鋒終點（3～12m）"
	GameEvents.rts_resonance_targeting_changed.emit(true, {
		"unit_id": pending_resonance_id,
		"label": pending_resonance_label,
		"alive_n": alive_n,
		"cost": pending_resonance_cost,
		"stage_text": stage_txt,
	})


func tick_unscaled(real_dt: float, wheels_open: bool, pointer_blocked: bool) -> void:
	if not is_active or not is_instance_valid(hero):
		return
	_pulse_time += real_dt

	# 安全檢查：瞄準期間若該兵種存活數 N 歸零，立刻提示並安全退出瞄準態不扣資源
	if is_targeting_resonance():
		var cur_n: int = _collect_all_eligible_units(pending_resonance_id).size()
		if cur_n <= 0:
			GameEvents.counter_triggered.emit("%s 全員倒下，已取消瞄準（未扣共鳴）" % pending_resonance_label, hero.global_position + Vector3(0.0, 2.3, 0.0))
			cancel_resonance_targeting(false)
		else:
			_emit_targeting_hud()

	_update_virtual_cursor(real_dt, wheels_open)
	_update_magnetic_snap()
	_update_cursor_visuals()
	_redraw_tactical_lines()

	if wheels_open or pointer_blocked:
		return

	# 取消層級：rts_cancel（右鍵 / RT 閾值 0.5 + edge-trigger 防微晃連發）逐層退回並留在 RTS
	var cancel_edge: bool = false
	if InputDeviceManager.is_gamepad:
		var cancel_str: float = Input.get_action_strength("rts_cancel")
		if not _rts_cancel_held and cancel_str >= 0.50:
			_rts_cancel_held = true
			cancel_edge = true
		elif _rts_cancel_held and cancel_str < 0.35:
			_rts_cancel_held = false
	else:
		cancel_edge = Input.is_action_just_pressed("rts_cancel")

	if cancel_edge:
		if is_targeting_magic():
			cancel_magic_targeting(true)
		else:
			step_back_or_cancel_targeting(true)
		return

	# 左鍵 / X 確認
	if Input.is_action_just_pressed("rts_confirm"):
		if _magic_cinematic_timer > 0.0:
			return
		if is_targeting_magic():
			_handle_magic_confirm_click()
		elif is_targeting_resonance():
			_handle_resonance_confirm_click()
		else:
			_confirm_direct_tactical_order()


func _process(delta: float) -> void:
	# 0.25s 真實時間子彈時間演出（因本節點為 PROCESS_MODE_PAUSABLE，暫停時自動凍結）
	if _magic_cinematic_timer > 0.0:
		var real_dt: float = CombatJuice.get_unscaled_dt(delta)
		_magic_cinematic_timer = maxf(0.0, _magic_cinematic_timer - real_dt)
		if _magic_cinematic_timer <= 0.0:
			Engine.time_scale = 0.1 if is_active else ArenaManager.get_time_scale_default()
	if is_active and is_targeting_magic():
		_emit_targeting_hud()


func _physics_process(delta: float) -> void:
	for slot in [1, 2, 3]:
		if float(magic_cooldowns.get(slot, 0.0)) > 0.0:
			magic_cooldowns[slot] = maxf(0.0, float(magic_cooldowns[slot]) - delta)
	_tick_flame_pillars(delta)
	_tick_shield_walls(delta)


func _update_virtual_cursor(real_dt: float, wheels_open: bool) -> void:
	if InputDeviceManager.is_gamepad:
		if not wheels_open:
			var stick_move: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
			var stick_aim: Vector2 = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
			var drive: Vector2 = stick_aim if stick_aim.length() >= InputDeviceManager.STICK_DEADZONE else stick_move
			if drive.length() >= InputDeviceManager.STICK_DEADZONE:
				cursor_world_pos += Vector3(drive.x, 0.0, drive.y) * CURSOR_MOVE_SPEED * real_dt
				cursor_world_pos = ArenaManager.clamp_to_arena_oval(cursor_world_pos, 0.65)
				cursor_world_pos.y = GROUND_PLANE_Y
	else:
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			var mpos: Vector2 = get_viewport().get_mouse_position()
			var orig: Vector3 = cam.project_ray_origin(mpos)
			var dir: Vector3 = cam.project_ray_normal(mpos)
			var hit: Variant = Plane(Vector3.UP, GROUND_PLANE_Y).intersects_ray(orig, dir)
			if hit != null:
				var p: Vector3 = hit as Vector3
				cursor_world_pos = ArenaManager.clamp_to_arena_oval(Vector3(p.x, GROUND_PLANE_Y, p.z), 0.65)
				cursor_world_pos.y = GROUND_PLANE_Y


## 目標磁吸（倒數引爆石頭 > 一般石頭 > 首領 > 敵方單位；刺客手把同層級破平手優先遠程／法師）
func _update_magnetic_snap() -> void:
	# R3 磁吸鎖定優先保持（目標死亡或離開樹時自動解鎖）
	if _locked_magnetic_target != null:
		if not is_instance_valid(_locked_magnetic_target) or _locked_magnetic_target.is_queued_for_deletion() or (_locked_magnetic_target.has_method("is_alive") and _locked_magnetic_target.call("is_alive") != true):
			_locked_magnetic_target = null
		else:
			snapped_target = _locked_magnetic_target
			snapped_kind = "stone_exploding" if (_locked_magnetic_target.is_in_group("destructible_stones") and _locked_magnetic_target.get("is_detonating") == true) else (
				"stone" if _locked_magnetic_target.is_in_group("destructible_stones") else "enemy"
			)
			return
	snapped_target = null
	snapped_kind = ""
	var best_score: float = INF
	var best_node: Node3D = null
	var best_kind: String = ""
	var prefer_ranged_tiebreak: bool = (pending_resonance_id == "ally_assassin" and InputDeviceManager.is_gamepad)

	for node in get_tree().get_nodes_in_group("destructible_stones"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var s3: Node3D = node as Node3D
		var dist: float = Vector2(s3.global_position.x - cursor_world_pos.x, s3.global_position.z - cursor_world_pos.z).length()
		var sr: float = float(s3.get("collision_radius")) if s3.get("collision_radius") != null else 0.5
		if dist <= MAGNETIC_SNAP_RADIUS + sr:
			var det_t: float = float(s3.get("detonate_timer")) if s3.get("detonate_timer") != null else 0.0
			var prio_bonus: float = -3.0 if det_t > 0.0 else -1.8
			var score: float = dist + prio_bonus
			if score < best_score:
				best_score = score
				best_node = s3
				best_kind = "stone_exploding" if det_t > 0.0 else "stone"

	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("destructible_stones"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var e3: Node3D = node as Node3D
		var dist: float = Vector2(e3.global_position.x - cursor_world_pos.x, e3.global_position.z - cursor_world_pos.z).length()
		var er: float = float(e3.get("collision_radius")) if e3.get("collision_radius") != null else 0.5
		if dist <= MAGNETIC_SNAP_RADIUS + er:
			var ud: Variant = e3.get("data")
			var is_boss: bool = (ud != null and bool(ud.get("is_boss")))
			var is_ranged: bool = (ud != null and float(ud.get("attack_range")) >= 5.0)
			var prio_bonus: float = -2.2 if is_boss else (-0.25 if (prefer_ranged_tiebreak and is_ranged) else 0.0)
			var score: float = dist + prio_bonus
			if score < best_score:
				best_score = score
				best_node = e3
				best_kind = "boss" if is_boss else "enemy"

	snapped_target = best_node
	snapped_kind = best_kind


func get_effective_target_pos() -> Vector3:
	if is_targeting_magic():
		return Vector3(cursor_world_pos.x, GROUND_PLANE_Y, cursor_world_pos.z)
	if pending_resonance_mode in ["zone", "path_wall", "path_charge"]:
		return Vector3(cursor_world_pos.x, GROUND_PLANE_Y, cursor_world_pos.z)
	if is_instance_valid(snapped_target):
		return Vector3(snapped_target.global_position.x, GROUND_PLANE_Y, snapped_target.global_position.z)
	return Vector3(cursor_world_pos.x, GROUND_PLANE_Y, cursor_world_pos.z)


func _update_cursor_visuals() -> void:
	if not is_instance_valid(_cursor_root):
		return
	var eff_pos: Vector3 = get_effective_target_pos()
	_cursor_root.global_position = eff_pos
	var pulse: float = 1.0 + 0.08 * sin(_pulse_time * 8.0)
	_cursor_ring.scale = Vector3(pulse, 1.0, pulse)

	if is_instance_valid(_zone_preview_ring):
		var show_magic_zone: bool = is_targeting_magic()
		var show_res_zone: bool = is_targeting_resonance() and pending_resonance_mode == "zone"
		_zone_preview_ring.visible = show_magic_zone or show_res_zone
		if show_magic_zone:
			var mspec: Dictionary = MAGIC_SPECS[pending_magic_slot] as Dictionary
			var r_scale: float = float(mspec["radius"]) / ZONE_RADIUS
			_zone_preview_ring.global_position = Vector3(eff_pos.x, DECAL_Y, eff_pos.z)
			_zone_preview_ring.scale = Vector3(r_scale, 1.0, r_scale)
			_zone_preview_mat.albedo_color = mspec["color"] as Color
		elif show_res_zone:
			_zone_preview_ring.global_position = Vector3(eff_pos.x, DECAL_Y, eff_pos.z)
			_zone_preview_ring.scale = Vector3.ONE
			_zone_preview_mat.albedo_color = Color(0.45, 0.96, 1.0, 0.88) if pending_resonance_id == "ally_holy_mage" else Color(1.0, 0.62, 0.22, 0.88)

	if is_instance_valid(_path_preview_box):
		var show_path: bool = is_targeting_resonance() and _path_stage == 2 and pending_resonance_mode in ["path_wall", "path_charge"]
		_path_preview_box.visible = show_path
		if show_path:
			var raw_v := Vector3(eff_pos.x - _path_p1.x, 0.0, eff_pos.z - _path_p1.z)
			var raw_d: float = raw_v.length()
			var valid: bool = raw_d >= CHARGE_MIN_CONFIRM_DIST
			var fwd: Vector3 = raw_v.normalized() if raw_d > 0.01 else Vector3.RIGHT
			if pending_resonance_mode == "path_wall":
				_path_preview_box.global_position = Vector3(_path_p1.x, DECAL_Y, _path_p1.z)
				_path_preview_box.scale = Vector3(WALL_WIDTH, 1.0, WALL_THICKNESS)
				_path_preview_box.rotation.y = atan2(fwd.x, fwd.z)
				_path_preview_mat.albedo_color = Color(0.35, 0.88, 1.0, 0.52) if valid else Color(1.0, 0.30, 0.30, 0.48)
			else:
				var clamped_len: float = clampf(raw_d, CHARGE_MIN_EXTEND_DIST, CHARGE_MAX_DIST) if valid else maxf(raw_d, 0.5)
				var p2: Vector3 = ArenaManager.clamp_to_arena_oval(_path_p1 + fwd * clamped_len, 0.7)
				var mid: Vector3 = (_path_p1 + p2) * 0.5
				var actual_len: float = maxf(0.5, Vector2(p2.x - _path_p1.x, p2.z - _path_p1.z).length())
				_path_preview_box.global_position = Vector3(mid.x, DECAL_Y, mid.z)
				_path_preview_box.scale = Vector3(CHARGE_WIDTH, 1.0, actual_len)
				_path_preview_box.rotation.y = atan2(fwd.x, fwd.z)
				_path_preview_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.50) if valid else Color(1.0, 0.30, 0.30, 0.48)

	if is_targeting_resonance():
		_cursor_ring_mat.albedo_color = Color(1.0, 0.85, 0.22, 0.96)
		_cursor_label.text = ""
	elif is_instance_valid(snapped_target):
		if snapped_kind == "stone_exploding":
			_cursor_ring_mat.albedo_color = Color(1.0, 0.30, 0.15, 0.98)
			_cursor_label.text = "⚠ 優先拆引爆石"
		elif snapped_kind == "stone":
			_cursor_ring_mat.albedo_color = Color(0.35, 1.0, 0.55, 0.96)
			_cursor_label.text = "◆ 資源石頭"
		elif snapped_kind == "boss":
			_cursor_ring_mat.albedo_color = Color(1.0, 0.35, 0.30, 0.96)
			_cursor_label.text = "☠ 首領"
		else:
			_cursor_ring_mat.albedo_color = Color(1.0, 0.55, 0.30, 0.94)
			_cursor_label.text = "⚔ 集火"
	else:
		_cursor_ring_mat.albedo_color = Color(0.35, 0.90, 1.0, 0.85)
		_cursor_label.text = ""

	if is_instance_valid(_snap_ring):
		var show_snap: bool = is_instance_valid(snapped_target) and (not is_targeting_resonance() or pending_resonance_mode == "target")
		_snap_ring.visible = show_snap
		if show_snap:
			var r_val: Variant = snapped_target.get("collision_radius")
			var sr: float = maxf(0.75, float(r_val) + 0.35) if r_val != null else 0.95
			_snap_ring.global_position = Vector3(snapped_target.global_position.x, DECAL_Y + 0.02, snapped_target.global_position.z)
			_snap_ring.scale = Vector3(sr * pulse, 1.0, sr * pulse)
			_snap_ring_mat.albedo_color = Color(1.0, 0.25, 0.15, 0.95) if snapped_kind == "stone_exploding" else (
				Color(0.35, 1.0, 0.55, 0.95) if snapped_kind == "stone" else Color(1.0, 0.42, 0.25, 0.95)
			)


## 取得場上所有存活且非 DISABLED 之指定兵種（不截斷，N > 5 全數參與演出）
func _collect_all_eligible_units(unit_id: String) -> Array[Node3D]:
	var matched: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("ally_units"):
		if node == hero or not (node is Node3D) or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		if node.has_method("is_rts_eligible") and node.call("is_rts_eligible") != true:
			continue
		var ud: Variant = node.get("data")
		if ud != null and str(ud.get("unit_id")) == unit_id:
			matched.append(node as Node3D)
	return matched


func _handle_magic_confirm_click() -> void:
	var slot: int = pending_magic_slot
	if not MAGIC_SPECS.has(slot):
		return
	var eff_pos: Vector3 = get_effective_target_pos()
	var targets: Array[Node3D] = _collect_magic_valid_targets(slot, eff_pos)
	# 空放防呆：圈內 0 個合法目標禁止施放、不扣 CD
	if targets.is_empty():
		GameEvents.counter_triggered.emit("範圍內無合法目標（未扣 CD）", eff_pos + Vector3(0.0, 1.8, 0.0))
		return
	var spec: Dictionary = MAGIC_SPECS[slot] as Dictionary
	magic_cooldowns[slot] = float(spec["cd"])
	pending_magic_slot = 0
	if is_instance_valid(_zone_preview_ring):
		_zone_preview_ring.visible = false
	GameEvents.rts_resonance_targeting_changed.emit(false, {})

	var host: Node = hero.get_parent() if is_instance_valid(hero) else get_parent()
	var vfx_path: String = str(spec["vfx"])
	var vfx_frames: int = int(spec["vfx_frames"])
	var vfx_col: Color = spec["color"] as Color
	# 嚴格使用 Sprite 序列幀特效（絕不生成純色 Mesh／圓盤暫代）
	CombatJuice.spawn_sprite_vfx(vfx_path, Vector3(eff_pos.x, DECAL_Y + 0.15, eff_pos.z), vfx_frames, 14.0, 0.020, Vector3.RIGHT, host, vfx_col, false, 0.55)

	for t in targets:
		if not is_instance_valid(t):
			continue
		match slot:
			1:
				if t.has_method("apply_rts_battle_frenzy"):
					t.call("apply_rts_battle_frenzy", 6.0)
			2:
				if t.has_method("apply_rts_healing_spring"):
					t.call("apply_rts_healing_spring")
			3:
				if t.is_in_group("destructible_stones"):
					if t.has_method("apply_time_stasis"):
						t.call("apply_time_stasis", 3.0)
				else:
					var ud: Variant = t.get("data")
					var is_boss: bool = (ud != null and bool(ud.get("is_boss")))
					if t.has_method("apply_rts_time_stasis"):
						t.call("apply_rts_time_stasis", 2.0 if is_boss else 3.0)
		CombatJuice.spawn_sprite_vfx(vfx_path, t.global_position + Vector3(0.0, 0.85, 0.0), vfx_frames, 14.0, 0.0085, Vector3.RIGHT, host, vfx_col, false, 0.45)

	# 成功施放瞬間觸發 0.25s Unscaled 0.05x 子彈時間演出（不影響暫停凍結）
	_magic_cinematic_timer = MAGIC_CINEMATIC_DURATION
	Engine.time_scale = MAGIC_CINEMATIC_TIME_SCALE
	if is_instance_valid(hero):
		hero.set("rts_cmd_anim_timer", 0.45)
		hero.call("play_weapon_animation", &"rts_command")
	GameEvents.counter_triggered.emit("✦ %s ×%d" % [str(spec["name"]), targets.size()], eff_pos + Vector3(0.0, 2.2, 0.0))


func _collect_magic_valid_targets(slot: int, center: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not MAGIC_SPECS.has(slot):
		return out
	var rad: float = float((MAGIC_SPECS[slot] as Dictionary)["radius"])
	if slot == 1 or slot == 2:
		# Q / E 一律不影響玩家（主角）且排除權杖雙隨從，僅作用於圈內存活我方 AI 單位
		for node in get_tree().get_nodes_in_group("ally_units"):
			if node == hero or not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.is_in_group("weapon_minions"):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var tr_v: Variant = n3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.45
			if Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length() <= rad + tr:
				out.append(n3)
	elif slot == 3:
		# R 時間凝滯：敵方存活 AI 單位 ＋ 正處 3.0s 閃光倒數之 DestructibleStone（未倒數石頭不計為合法目標）
		var seen: Dictionary = {}
		for node in get_tree().get_nodes_in_group("enemy_units"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if node.is_in_group("destructible_stones"):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			var n3: Node3D = node as Node3D
			var tr_v: Variant = n3.get("collision_radius")
			var tr: float = float(tr_v) if tr_v != null else 0.5
			if Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length() <= rad + tr:
				seen[node.get_instance_id()] = true
				out.append(n3)
		for node in get_tree().get_nodes_in_group("destructible_stones"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
				continue
			if seen.has(node.get_instance_id()):
				continue
			if node.has_method("is_alive") and node.call("is_alive") != true:
				continue
			if node.get("is_detonating") != true:
				continue
			var s3: Node3D = node as Node3D
			var sr_v: Variant = s3.get("collision_radius")
			var sr: float = float(sr_v) if sr_v != null else 0.45
			if Vector2(s3.global_position.x - center.x, s3.global_position.z - center.z).length() <= rad + sr:
				out.append(s3)
	return out


func _handle_resonance_confirm_click() -> void:
	var eff_pos: Vector3 = get_effective_target_pos()
	match pending_resonance_mode:
		"target":
			if not is_instance_valid(snapped_target):
				GameEvents.counter_triggered.emit("請鎖定敵人或石頭目標", eff_pos + Vector3(0.0, 1.6, 0.0))
				return
			_execute_resonance_cast(eff_pos, snapped_target, Vector3.ZERO)
		"zone":
			_execute_resonance_cast(eff_pos, null, Vector3.ZERO)
		"path_wall", "path_charge":
			if _path_stage == 1:
				_path_p1 = eff_pos
				_path_stage = 2
				_emit_targeting_hud()
				return
			var delta_v := Vector3(eff_pos.x - _path_p1.x, 0.0, eff_pos.z - _path_p1.z)
			if delta_v.length() < CHARGE_MIN_CONFIRM_DIST:
				GameEvents.counter_triggered.emit("距離須 ≥ 1.0m", eff_pos + Vector3(0.0, 1.6, 0.0))
				return
			_execute_resonance_cast(_path_p1, null, eff_pos)


func _execute_resonance_cast(p1: Vector3, target_node: Node3D, p2: Vector3) -> void:
	var uid: String = pending_resonance_id
	var label: String = pending_resonance_label
	var cost: float = pending_resonance_cost
	# 最終確認瞬間重驗並快照 N 與 current_resonance >= cost
	var responders: Array[Node3D] = _collect_all_eligible_units(uid)
	var n_alive: int = responders.size()
	if n_alive <= 0:
		GameEvents.counter_triggered.emit("場上無可用兵種（未扣共鳴）", hero.global_position + Vector3(0.0, 2.2, 0.0))
		cancel_resonance_targeting(false)
		return
	if not bool(hero.call("spend_resonance", cost)):
		GameEvents.counter_triggered.emit("共鳴不足 (%d)" % int(cost), hero.global_position + Vector3(0.0, 2.2, 0.0))
		cancel_resonance_targeting(false)
		return

	# v5.1 統一疊加防膨脹：k = min(max(N - 1, 0), 4)，最高 140%
	var k: int = mini(maxi(n_alive - 1, 0), 4)
	var dmg_scale: float = 1.0 + 0.1 * float(k)

	var spec: Dictionary = {
		"n_alive": n_alive,
		"k": k,
		"dmg_scale": dmg_scale,
		"p1": p1,
		"p2": p2,
		"target_node": target_node,
	}

	if uid == "ally_holy_mage":
		_spawn_holy_flame_pillar(p1, responders, k, dmg_scale)
	elif uid == "ally_shield":
		var normal_v := Vector3(p2.x - p1.x, 0.0, p2.z - p1.z).normalized()
		_spawn_shield_wall_aura(p1, normal_v, k)
		for i in range(n_alive):
			if responders[i].has_method("execute_rts_resonance_v51"):
				responders[i].call("execute_rts_resonance_v51", uid, spec, i, n_alive)
	else:
		for i in range(n_alive):
			if responders[i].has_method("execute_rts_resonance_v51"):
				responders[i].call("execute_rts_resonance_v51", uid, spec, i, n_alive)

	hero.set("rts_cmd_anim_timer", 0.45)
	hero.call("play_weapon_animation", &"rts_command")
	GameEvents.rts_resonance_executed.emit(uid, p1, n_alive)
	var pct_txt: String = "100%%" if k == 0 else "+%d%%" % (k * 10)
	GameEvents.counter_triggered.emit("★ %s ×%d (%s)" % [label, n_alive, pct_txt], p1 + Vector3(0.0, 2.0, 0.0))
	cancel_resonance_targeting(false)


## 聖焰法師共鳴：圈內召喚 4.0s～5.0s 聖焰噴柱（r=1.4m, 4.5 m/s 僅在 4.0m 圓內追蹤敵人或石頭）
func _spawn_holy_flame_pillar(zone_center: Vector3, responders: Array[Node3D], k: int, dmg_scale: float) -> void:
	var host: Node = hero.get_parent()
	if host == null:
		return
	var dur: float = 4.0 + float(k / 2) * 0.5 # 4.0s ~ 5.0s
	var base_atk: float = 27.0
	if not responders.is_empty():
		var ud: Variant = responders[0].get("data")
		if ud != null:
			base_atk = float(ud.get("base_damage"))
	# 單跳直擊噴柱傷吃 dmg_scale（最高 140%）；破坦 DoT 維持既有公式不灌入 k
	var direct_tick_dmg: float = (base_atk * 0.45) * dmg_scale

	var pillar_sp: Sprite3D = CombatJuice.spawn_sprite_vfx(
		"res://assets/vfx/gapfill/vfx_fire_ground_loop_1x6.png",
		Vector3(zone_center.x, DECAL_Y, zone_center.z),
		6, 14.0, 0.014, Vector3.RIGHT, host, Color(0.55, 0.96, 1.0, 0.96), true, dur
	)
	for i in range(responders.size()):
		if responders[i].has_method("execute_rts_resonance_v51"):
			responders[i].call("execute_rts_resonance_v51", "ally_holy_mage", {"p1": zone_center, "k": k, "n_alive": responders.size()}, i, responders.size())

	_active_flame_pillars.append({
		"center": Vector3(zone_center.x, GROUND_PLANE_Y, zone_center.z),
		"pos": Vector3(zone_center.x, GROUND_PLANE_Y, zone_center.z),
		"remaining": dur,
		"tick_accum": 0.45,
		"direct_tick_dmg": direct_tick_dmg,
		"sprite": pillar_sp,
	})


func _tick_flame_pillars(delta: float) -> void:
	if _active_flame_pillars.is_empty() or not is_instance_valid(hero):
		return
	for i in range(_active_flame_pillars.size() - 1, -1, -1):
		var fp: Dictionary = _active_flame_pillars[i]
		fp["remaining"] = float(fp["remaining"]) - delta
		if float(fp["remaining"]) <= 0.0:
			_active_flame_pillars.remove_at(i)
			continue
		var zc: Vector3 = fp["center"] as Vector3
		var cur_p: Vector3 = fp["pos"] as Vector3
		# 僅在 4.0m 圓內追蹤最近敵人或可破壞石頭（移速 4.5 m/s）
		var chase_tgt: Node3D = _find_nearest_enemy_or_stone_in_zone(zc, ZONE_RADIUS)
		if is_instance_valid(chase_tgt):
			var to_t := Vector3(chase_tgt.global_position.x - cur_p.x, 0.0, chase_tgt.global_position.z - cur_p.z)
			if to_t.length() > 0.15:
				cur_p += to_t.normalized() * minf(to_t.length(), 4.5 * delta)
				var off := Vector3(cur_p.x - zc.x, 0.0, cur_p.z - zc.z)
				if off.length() > ZONE_RADIUS:
					cur_p = zc + off.normalized() * ZONE_RADIUS
				fp["pos"] = cur_p
		var sp: Sprite3D = fp.get("sprite", null) as Sprite3D
		if is_instance_valid(sp):
			sp.global_position = Vector3(cur_p.x, DECAL_Y, cur_p.z)

		fp["tick_accum"] = float(fp["tick_accum"]) + delta
		if float(fp["tick_accum"]) >= 0.5:
			fp["tick_accum"] = float(fp["tick_accum"]) - 0.5
			var dt_dmg: float = float(fp["direct_tick_dmg"])
			for node in get_tree().get_nodes_in_group("enemy_units"):
				if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
					continue
				if node.has_method("is_alive") and node.call("is_alive") != true:
					continue
				var n3: Node3D = node as Node3D
				var tr_v: Variant = n3.get("collision_radius")
				var tr: float = float(tr_v) if tr_v != null else 0.5
				if Vector2(n3.global_position.x - cur_p.x, n3.global_position.z - cur_p.z).length() <= 1.4 + tr:
					# 直擊噴柱傷（含 k 疊加最高 140%）
					var pkt := DamagePacket.create(hero, "ally", DamagePacket.AttackType.GROUND_AOE, dt_dmg, 0.4, false, 0.0)
					pkt.set_source_position(cur_p)
					if n3.has_method("receive_damage"):
						n3.call("receive_damage", pkt)
					# 既有破坦 DoT（上限 30/跳，不灌入 k）
					var sm: Variant = n3.get("status_manager")
					if sm != null and sm.has_method("apply_status"):
						var emax: float = float(n3.get("effective_max_hp")) if n3.get("effective_max_hp") != null else 200.0
						var tank_tick: float = minf(2.5 + 0.025 * emax, 30.0)
						sm.call("apply_status", "corrupt_lingering", 2.0, tank_tick)


func _find_nearest_enemy_or_stone_in_zone(center: Vector3, radius: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("enemy_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var d: float = Vector2(n3.global_position.x - center.x, n3.global_position.z - center.z).length()
		if d <= radius and d < best_d:
			best_d = d
			best = n3
	return best


## 盾兵共鳴：寬 6.0m 厚 1.2m 盾牆，持續 5.0s～7.0s，3.5m 內賦予友軍 15%～35% 減傷（硬上限 60%）並擊退 2.0m
func _spawn_shield_wall_aura(center: Vector3, normal_dir: Vector3, k: int) -> void:
	var dur: float = 5.0 + 0.5 * float(k) # 5.0s ~ 7.0s
	var dr: float = 0.15 + 0.05 * float(k) # 15% ~ 35%
	_active_shield_walls.append({
		"center": Vector3(center.x, GROUND_PLANE_Y, center.z),
		"normal": normal_dir,
		"remaining": dur,
		"dr": dr,
		"kb_accum": 0.9,
	})


func _tick_shield_walls(delta: float) -> void:
	if _active_shield_walls.is_empty():
		return
	for i in range(_active_shield_walls.size() - 1, -1, -1):
		var sw: Dictionary = _active_shield_walls[i]
		sw["remaining"] = float(sw["remaining"]) - delta
		if float(sw["remaining"]) <= 0.0:
			_active_shield_walls.remove_at(i)
			continue
		var wc: Vector3 = sw["center"] as Vector3
		var wn: Vector3 = sw["normal"] as Vector3
		var wr := Vector3(-wn.z, 0.0, wn.x)
		var dr_val: float = float(sw["dr"])
		# 3.5m 內所有我方單位刷新盾牆減傷光環（全來源總減傷硬上限 60%）
		for node in get_tree().get_nodes_in_group("ally_units"):
			if not (node is Node3D) or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
				continue
			var n3: Node3D = node as Node3D
			if Vector2(n3.global_position.x - wc.x, n3.global_position.z - wc.z).length() <= WALL_DR_AURA_RADIUS:
				if n3.has_method("apply_rts_shield_wall_dr"):
					n3.call("apply_rts_shield_wall_dr", dr_val, 0.6)
		# 每 1.0s 對寬 6.0m 厚 1.2m 盾牆內近敵施加 2.0m 擊退
		sw["kb_accum"] = float(sw["kb_accum"]) + delta
		if float(sw["kb_accum"]) >= 1.0:
			sw["kb_accum"] = float(sw["kb_accum"]) - 1.0
			for node in get_tree().get_nodes_in_group("enemy_units"):
				if not (node is Node3D) or not is_instance_valid(node) or node.is_in_group("destructible_stones"):
					continue
				if node.has_method("is_alive") and node.call("is_alive") != true:
					continue
				var e3: Node3D = node as Node3D
				var rel := Vector3(e3.global_position.x - wc.x, 0.0, e3.global_position.z - wc.z)
				var along_w: float = absf(rel.dot(wr))
				var along_n: float = absf(rel.dot(wn))
				if along_w <= WALL_WIDTH * 0.5 + 0.5 and along_n <= WALL_THICKNESS * 0.5 + 0.8:
					var pkt := DamagePacket.create(hero, "ally", DamagePacket.AttackType.MELEE, 0.0, 0.0, false, 2.0)
					pkt.set_source_position(wc - wn * 1.5)
					pkt.causes_hitstun = false
					if e3.has_method("receive_damage"):
						e3.call("receive_damage", pkt)


func _clear_persistent_resonance_fx() -> void:
	_active_flame_pillars.clear()
	_active_shield_walls.clear()
	magic_cooldowns = {1: 0.0, 2: 0.0, 3: 0.0}
	pending_magic_slot = 0
	if _magic_cinematic_timer > 0.0:
		_magic_cinematic_timer = 0.0
		Engine.time_scale = 0.1 if is_active else ArenaManager.get_time_scale_default()


func _confirm_direct_tactical_order() -> void:
	var radius: float = 15.0
	var duration: float = 8.0
	var affected: int = 0
	var target_pos: Vector3 = get_effective_target_pos()
	var has_target: bool = is_instance_valid(snapped_target)

	for node in get_tree().get_nodes_in_group("ally_units"):
		if node == hero or not (node is Node3D) or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var dist: float = Vector2(n3.global_position.x - hero.global_position.x, n3.global_position.z - hero.global_position.z).length()
		if dist > radius:
			continue
		if has_target and n3.has_method("apply_rts_focus_target"):
			n3.call("apply_rts_focus_target", snapped_target, duration)
			affected += 1
		elif not has_target and n3.has_method("apply_rts_hold_point"):
			n3.call("apply_rts_hold_point", target_pos, duration)
			affected += 1

	if affected > 0:
		hero.set("rts_cmd_anim_timer", 0.35)
		hero.call("play_weapon_animation", &"rts_command")
		GameEvents.rts_focus_target_issued.emit(snapped_target if has_target else null, target_pos, affected)
		if has_target:
			var tag: String = "集火拆石!" if snapped_kind in ["stone", "stone_exploding"] else "集火目標!"
			GameEvents.counter_triggered.emit("%s (%d隻)" % [tag, affected], target_pos + Vector3(0.0, 2.0, 0.0))
		else:
			GameEvents.counter_triggered.emit("移動駐守 (%d隻)" % affected, target_pos + Vector3(0.0, 1.8, 0.0))


func _redraw_tactical_lines() -> void:
	if _lines_mesh == null:
		return
	_lines_mesh.clear_surfaces()
	var segments: Array[Dictionary] = []

	if is_targeting_resonance():
		var eff_pos: Vector3 = get_effective_target_pos()
		var anchor_p: Vector3 = _path_p1 if _path_stage == 2 else eff_pos
		for u in _collect_all_eligible_units(pending_resonance_id):
			segments.append({
				"a": Vector3(u.global_position.x, DECAL_Y + 0.06, u.global_position.z),
				"b": Vector3(anchor_p.x, DECAL_Y + 0.06, anchor_p.z),
				"col": Color(1.0, 0.88, 0.25, 0.90),
			})
		if _path_stage == 2:
			segments.append({
				"a": Vector3(_path_p1.x, DECAL_Y + 0.10, _path_p1.z),
				"b": Vector3(eff_pos.x, DECAL_Y + 0.10, eff_pos.z),
				"col": Color(0.42, 0.96, 1.0, 0.96),
			})

	for node in get_tree().get_nodes_in_group("ally_units"):
		if node == hero or not (node is Node3D) or not is_instance_valid(node) or node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		var focus_t: Variant = n3.get("rts_focus_timer")
		var focus_node: Variant = n3.get("rts_focus_target")
		if focus_t != null and float(focus_t) > 0.0 and focus_node != null and is_instance_valid(focus_node) and focus_node is Node3D:
			var f3: Node3D = focus_node as Node3D
			var line_col: Color = Color(0.35, 1.0, 0.55, 0.88) if f3.is_in_group("destructible_stones") else Color(1.0, 0.40, 0.28, 0.85)
			segments.append({
				"a": Vector3(n3.global_position.x, DECAL_Y + 0.05, n3.global_position.z),
				"b": Vector3(f3.global_position.x, DECAL_Y + 0.05, f3.global_position.z),
				"col": line_col,
			})

	if segments.is_empty():
		return

	_lines_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for seg in segments:
		var col: Color = seg["col"] as Color
		_lines_mesh.surface_set_color(col)
		_lines_mesh.surface_add_vertex(seg["a"] as Vector3)
		_lines_mesh.surface_set_color(col)
		_lines_mesh.surface_add_vertex(seg["b"] as Vector3)
	_lines_mesh.surface_end()
