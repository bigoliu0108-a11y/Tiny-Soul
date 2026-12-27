extends Camera3D
## 2.5D 俯視斜角平滑跟隨鏡頭（對齊企劃書 3.1 節）
## 預設俯角 50°（45°～55° 區間）、FOV 45°、距離 ~16.3m → 16:9 可視寬度約 24.0m（22m～26m 區間）。

@export var target_path: NodePath
@export var camera_offset: Vector3 = Vector3(0.0, 12.5, 10.5)
@export var pitch_degrees: float = -50.0
@export var follow_smoothness: float = 8.0
@export var clamp_to_arena: bool = false
@export var max_follow_extent: float = 18.0

var _target: Node3D = null


func _ready() -> void:
	rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target != null:
		global_position = _compute_desired_position(_target.global_position)
	GameEvents.hero_registered.connect(_on_hero_registered)


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var desired: Vector3 = _compute_desired_position(_target.global_position)
	var weight: float = 1.0 - exp(-follow_smoothness * delta)
	global_position = global_position.lerp(desired, clampf(weight, 0.0, 1.0))


func set_target(node: Node3D, snap_immediately: bool = true) -> void:
	_target = node
	if snap_immediately and is_instance_valid(_target):
		global_position = _compute_desired_position(_target.global_position)


func _on_hero_registered(hero_node: Node3D) -> void:
	if _target == null:
		set_target(hero_node, true)


func _compute_desired_position(target_pos: Vector3) -> Vector3:
	var focus: Vector3 = Vector3(target_pos.x, 0.0, target_pos.z)
	if clamp_to_arena:
		focus.x = clampf(focus.x, -max_follow_extent, max_follow_extent)
		focus.z = clampf(focus.z, -max_follow_extent, max_follow_extent)
	return focus + camera_offset
