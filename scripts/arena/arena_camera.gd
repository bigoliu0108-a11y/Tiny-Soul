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


func _ready() -> void:
	rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	_current_offset = camera_offset
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target != null:
		global_position = _compute_desired_position(_target.global_position)
	GameEvents.hero_registered.connect(_on_hero_registered)
	GameEvents.mode_changed.connect(_on_mode_changed)


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	# 真實時間驅動鏡頭跟隨與縮放（不受 Engine.time_scale = 0.1 影響）
	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.001), 0.0, 0.05)

	var target_offset: Vector3 = rts_camera_offset if _is_rts_mode else camera_offset
	var zoom_w: float = 1.0 - exp(-zoom_smoothness * real_dt)
	_current_offset = _current_offset.lerp(target_offset, clampf(zoom_w, 0.0, 1.0))

	var desired: Vector3 = _compute_desired_position(_target.global_position)
	var follow_w: float = 1.0 - exp(-follow_smoothness * real_dt)
	global_position = global_position.lerp(desired, clampf(follow_w, 0.0, 1.0))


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
		focus.x = clampf(focus.x, -8.0, 8.0)
		focus.z = clampf(focus.z, -8.0, 8.0)
	elif clamp_to_arena:
		focus.x = clampf(focus.x, -max_follow_extent, max_follow_extent)
		focus.z = clampf(focus.z, -max_follow_extent, max_follow_extent)
	return focus + _current_offset
