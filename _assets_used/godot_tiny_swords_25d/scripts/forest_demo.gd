extends Node2D

@onready var world_y_sort: Node2D = $WorldYSort
@onready var camera: Camera2D = $Camera2D
@onready var status_label: Label = $CanvasLayer/StatusLabel

var unit_scene: PackedScene = preload("res://scenes/Unit.tscn")
var tree_scene: PackedScene = preload("res://scenes/Tree.tscn")
var rock_scene: PackedScene = preload("res://scenes/Rock.tscn")
var bush_scene: PackedScene = preload("res://scenes/Bush.tscn")

var tree_textures: Array[Texture2D] = []
var rock_textures: Array[Texture2D] = []
var bush_textures: Array[Texture2D] = []

var camera_speed: float = 380.0
var map_size: Vector2 = Vector2(1600, 1000)

func _ready() -> void:
	tree_textures = [
		load("res://assets/trees/Tree1.png"),
		load("res://assets/trees/Tree2.png"),
		load("res://assets/trees/Tree3.png"),
		load("res://assets/trees/Tree4.png"),
	]
	rock_textures = [
		load("res://assets/deco/Rock1.png"),
		load("res://assets/deco/Rock2.png"),
		load("res://assets/deco/Rock3.png"),
	]
	bush_textures = [
		load("res://assets/deco/Bushe1.png"),
		load("res://assets/deco/Bushe2.png"),
	]
	
	_build_forest()
	_spawn_armies()

func _process(delta: float) -> void:
	# Simple WASD / Arrow camera pan for inspecting the 2.5D occlusion
	var input_vec := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if input_vec != Vector2.ZERO:
		camera.position += input_vec * camera_speed * delta
	
	# Update counts
	var blue_count := get_tree().get_nodes_in_group("team_blue").size()
	var red_count := get_tree().get_nodes_in_group("team_red").size()
	if status_label:
		status_label.text = "2.5D Forest Melee Demo | Blue: %d  vs  Red: %d | 方向鍵移動鏡頭 | R 重新開戰" % [blue_count, red_count]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		get_tree().reload_current_scene()

func _build_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	
	# Place a dense central forest ring with a clearing in the very middle for melee chaos
	var center := Vector2.ZERO
	for i in range(38):
		var angle := rng.randf_range(0, TAU)
		var dist := rng.randf_range(120.0, 560.0)
		var pos := center + Vector2(cos(angle), sin(angle) * 0.72) * dist
		# Keep a small battle corridor in the middle
		if pos.length() < 95.0:
			continue
		var t: StaticBody2D = tree_scene.instantiate()
		t.position = pos
		var sp: Sprite2D = t.get_node("Sprite2D")
		var tex: Texture2D = tree_textures[i % tree_textures.size()]
		sp.texture = tex
		sp.hframes = 8
		sp.frame = rng.randi_range(0, 7)
		# Bottom-center anchor for accurate 2.5D Y-sort occlusion
		var fh := tex.get_height()
		sp.offset = Vector2(0, -fh * 0.5 + 18.0)
		t.add_to_group("obstacles")
		world_y_sort.add_child(t)
	
	# Rocks (solid colliders + Y-sort)
	for i in range(18):
		var pos := Vector2(rng.randf_range(-560, 560), rng.randf_range(-340, 340))
		if pos.length() < 80.0:
			continue
		var r: StaticBody2D = rock_scene.instantiate()
		r.position = pos
		var sp: Sprite2D = r.get_node("Sprite2D")
		sp.texture = rock_textures[i % rock_textures.size()]
		r.add_to_group("obstacles")
		world_y_sort.add_child(r)
	
	# Bushes (visual Y-sort occlusion, walkable)
	for i in range(28):
		var pos := Vector2(rng.randf_range(-580, 580), rng.randf_range(-360, 360))
		var b: Node2D = bush_scene.instantiate()
		b.position = pos
		var sp: Sprite2D = b.get_node("Sprite2D")
		sp.texture = bush_textures[i % bush_textures.size()]
		sp.hframes = 8
		sp.frame = rng.randi_range(0, 7)
		world_y_sort.add_child(b)

func _spawn_armies() -> void:
	# Blue army (West)
	for i in range(7):
		var u: CharacterBody2D = unit_scene.instantiate()
		u.team = "blue"
		u.unit_type = "warrior"
		u.position = Vector2(-340 + (i % 2) * 45, -160 + i * 52)
		world_y_sort.add_child(u)
	for i in range(4):
		var u: CharacterBody2D = unit_scene.instantiate()
		u.team = "blue"
		u.unit_type = "archer"
		u.position = Vector2(-460, -120 + i * 80)
		world_y_sort.add_child(u)
	
	# Red army (East)
	for i in range(7):
		var u: CharacterBody2D = unit_scene.instantiate()
		u.team = "red"
		u.unit_type = "warrior"
		u.position = Vector2(340 - (i % 2) * 45, -160 + i * 52)
		world_y_sort.add_child(u)
	for i in range(4):
		var u: CharacterBody2D = unit_scene.instantiate()
		u.team = "red"
		u.unit_type = "archer"
		u.position = Vector2(460, -120 + i * 80)
		world_y_sort.add_child(u)
