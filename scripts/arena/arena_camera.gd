extends Camera3D
## 2.5D 俯視斜角平滑跟隨鏡頭（對齊企劃書 2.2 / 3.1 節）
## - ARPG 模式：俯角 50°、FOV 45°、偏移 (0, 12.5, 10.5) → 16:9 可視寬度約 24.0m（22m～26m）
## - RTS 模式：平滑拉遠至偏移 (0, 23.0, 19.3) → 16:9 可視寬度約 44.2m（42m～46m，綜觀 40m×40m 全場）
## - 使用真實時間（unscaled delta），確保 0.1x 子彈時間下縮放與跟隨完全流暢無延遲。

@export var target_path: NodePath
@export var camera_offset: Vector3 = Vector3(0.0, 12.5, 10.5)
@export var rts_camera_offset: Vector3 = Vector3(0.0, 23.0, 19.3)
@export var pitch_degrees: float = -50.0
@export var follow_smoothness: float = 8.0
@export var zoom_smoothness: float = 9.0
@export var clamp_to_arena: bool = false
@export var max_follow_extent: float = 18.0
@export var rts_center_blend: float = 0.55  # RTS 下略微往場地中心靠攏以完整框住 40m×40m

var _target: Node3D = null
var _is_rts_mode: bool = false
var _current_offset: Vector3 = Vector3(0.0, 12.5, 10.5)
var _shake_dir: Vector3 = Vector3.RIGHT
var _shake_amp: float = 0.0
var _shake_rem: float = 0.0
var _shake_dur: float = 0.1
var _shake_phase: float = 0.0
var _base_fov: float = 45.0
var _zoom_punch_rem: float = 0.0
var _zoom_punch_dur: float = 0.20
var _zoom_punch_ratio: float = 1.0


func _ready() -> void:
	_base_fov = fov
	rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	_current_offset = camera_offset
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target != null:
		global_position = _compute_desired_position(_target.global_position)
	GameEvents.hero_registered.connect(_on_hero_registered)
	GameEvents.mode_changed.connect(_on_mode_changed)
	CombatJuice.screen_shake_requested.connect(_on_screen_shake_requested)
	CombatJuice.zoom_punch_requested.connect(_on_zoom_punch_requested)


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	# 真實時間驅動鏡頭跟隨、縮放與方向性微震（不受 Engine.time_scale = 0.1 影響）
	var real_dt: float = CombatJuice.get_unscaled_dt(delta)

	var target_offset: Vector3 = rts_camera_offset if _is_rts_mode else camera_offset
	var zoom_w: float = 1.0 - exp(-zoom_smoothness * real_dt)
	_current_offset = _current_offset.lerp(target_offset, clampf(zoom_w, 0.0, 1.0))

	var desired: Vector3 = _compute_desired_position(_target.global_position)
	var shake_offset: Vector3 = _tick_directional_shake(real_dt)
	_tick_zoom_punch(real_dt)
	var follow_w: float = 1.0 - exp(-follow_smoothness * real_dt)
	global_position = global_position.lerp(desired, clampf(follow_w, 0.0, 1.0)) + shake_offset


func _on_zoom_punch_requested(zoom_ratio: float, duration: float) -> void:
	_zoom_punch_ratio = minf(_zoom_punch_ratio, clampf(zoom_ratio, 0.85, 1.0)) if _zoom_punch_rem > 0.0 else clampf(zoom_ratio, 0.85, 1.0)
	_zoom_punch_dur = maxf(0.12, duration)
	_zoom_punch_rem = _zoom_punch_dur


func _tick_zoom_punch(real_dt: float) -> void:
	if _zoom_punch_rem <= 0.0:
		fov = lerpf(fov, _base_fov, clampf(12.0 * real_dt, 0.0, 1.0))
		return
	_zoom_punch_rem = maxf(0.0, _zoom_punch_rem - real_dt)
	var t: float = 1.0 - (_zoom_punch_rem / maxf(0.01, _zoom_punch_dur))
	var target_fov: float = _base_fov * _zoom_punch_ratio
	if t < 0.25:
		fov = lerpf(_base_fov, target_fov, t / 0.25)
	else:
		var back_t: float = (t - 0.25) / 0.75
		fov = lerpf(target_fov, _base_fov, back_t * back_t)


func _on_screen_shake_requested(direction: Vector3, intensity: float, duration: float) -> void:
	if intensity >= _shake_amp * 0.65 or _shake_rem <= 0.0:
		_shake_dir = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.RIGHT
		_shake_amp = maxf(_shake_amp, intensity)
		_shake_dur = maxf(0.04, duration)
		_shake_rem = maxf(_shake_rem, _shake_dur)
		_shake_phase = 0.0


func _tick_directional_shake(real_dt: float) -> Vector3:
	if _shake_rem <= 0.0:
		_shake_amp = 0.0
		return Vector3.ZERO
	_shake_rem = maxf(0.0, _shake_rem - real_dt)
	_shake_phase += real_dt * 68.0
	var decay: float = clampf(_shake_rem / maxf(0.01, _shake_dur), 0.0, 1.0)
	var wave: float = sin(_shake_phase) * decay * _shake_amp
	# 橫砍偏向左右（X）、重砸偏向垂直（Y/Z）
	var lateral := Vector3(_shake_dir.x, _shake_dir.y * 0.75, _shake_dir.z * 0.65)
	return lateral * wave


func set_target(node: Node3D, snap_immediately: bool = true) -> void:
	_target = node
	if snap_immediately and is_instance_valid(_target):
		global_position = _compute_desired_position(_target.global_position)


func _on_hero_registered(hero_node: Node3D) -> void:
	if _target == null:
		set_target(hero_node, true)


func _on_mode_changed(is_rts: bool, _time_scale: float) -> void:
	_is_rts_mode = is_rts


func _compute_desired_position(target_pos: Vector3) -> Vector3:
	var focus := Vector3(target_pos.x, 0.0, target_pos.z)
	if _is_rts_mode:
		focus = focus.lerp(Vector3.ZERO, clampf(rts_center_blend, 0.0, 1.0))
		focus.x = clampf(focus.x, -7.5, 7.5)
		focus.z = clampf(focus.z, -4.5, 4.5)
	elif clamp_to_arena:
		focus = ArenaManager.clamp_to_arena_oval(focus, 2.0)
	return focus + _current_offset
