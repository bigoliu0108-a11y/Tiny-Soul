extends CharacterBody2D

@export var team: String = "blue" # "blue" or "red"
@export var unit_type: String = "warrior" # "warrior" or "archer"
@export var max_hp: float = 100.0
@export var move_speed: float = 88.0
@export var attack_range: float = 68.0
@export var attack_damage: float = 18.0
@export var attack_cooldown: float = 0.85

var hp: float
var target: Node2D = null
var cooldown_timer: float = 0.0
var hit_flash_timer: float = 0.0
var is_dead: bool = false
var current_anim: String = ""

@onready var sprite: Sprite2D = $Sprite2D

var tex_idle: Texture2D
var tex_run: Texture2D
var tex_attack: Texture2D
var tex_arrow: Texture2D

var idle_frames: int = 8
var run_frames: int = 6
var attack_frames: int = 4
var anim_time: float = 0.0
var anim_fps: float = 10.0
var attack_anim_timer: float = 0.0

func _ready() -> void:
	hp = max_hp
	add_to_group("units")
	add_to_group("team_" + team)
	
	# Load textures dynamically based on team & unit_type
	var base := "res://assets/units/%s_%s/" % [team, unit_type]
	if unit_type == "warrior":
		tex_idle = load(base + "Warrior_Idle.png")
		tex_run = load(base + "Warrior_Run.png")
		tex_attack = load(base + "Warrior_Attack1.png")
		idle_frames = 8
		run_frames = 6
		attack_frames = 4
		attack_range = 64.0
		attack_damage = 20.0
		max_hp = 120.0
		hp = max_hp
	else:
		tex_idle = load(base + "Archer_Idle.png")
		tex_run = load(base + "Archer_Run.png")
		tex_attack = load(base + "Archer_Shoot.png")
		tex_arrow = load(base + "Arrow.png")
		idle_frames = 6
		run_frames = 4
		attack_frames = 8
		attack_range = 280.0
		attack_damage = 14.0
		max_hp = 75.0
		hp = max_hp
		attack_cooldown = 1.25
		move_speed = 76.0
	
	_play_anim("idle")

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	
	if cooldown_timer > 0.0:
		cooldown_timer -= delta
	if attack_anim_timer > 0.0:
		attack_anim_timer -= delta
	if hit_flash_timer > 0.0:
		hit_flash_timer -= delta
		sprite.modulate = Color(1.6, 0.5, 0.5) if hit_flash_timer > 0.0 else Color.WHITE
	
	# Acquire nearest enemy
	if not is_instance_valid(target) or target.is_dead:
		target = _find_nearest_enemy()
	
	if target:
		var to_target: Vector2 = target.global_position - global_position
		var dist: float = to_target.length()
		sprite.flip_h = to_target.x < 0.0
		
		if dist > attack_range:
			velocity = to_target.normalized() * move_speed
			move_and_slide()
			if attack_anim_timer <= 0.0:
				_play_anim("run")
		else:
			velocity = Vector2.ZERO
			if cooldown_timer <= 0.0:
				_perform_attack()
				cooldown_timer = attack_cooldown
			elif attack_anim_timer <= 0.0:
				_play_anim("idle")
	else:
		velocity = Vector2.ZERO
		if attack_anim_timer <= 0.0:
			_play_anim("idle")
	
	_update_frame(delta)

func _find_nearest_enemy() -> Node2D:
	var enemy_group := "team_red" if team == "blue" else "team_blue"
	var enemies := get_tree().get_nodes_in_group(enemy_group)
	var best: Node2D = null
	var best_dist: float = INF
	for e in enemies:
		if not is_instance_valid(e) or e.is_dead:
			continue
		var d: float = global_position.distance_squared_to(e.global_position)
		if d < best_dist:
			best_dist = d
			best = e
	return best

func _perform_attack() -> void:
	_play_anim("attack")
	attack_anim_timer = 0.45
	if unit_type == "warrior":
		if is_instance_valid(target) and not target.is_dead:
			target.take_damage(attack_damage, global_position)
	else:
		_spawn_arrow()

func _spawn_arrow() -> void:
	if not is_instance_valid(target):
		return
	var arrow_scene := load("res://scenes/Arrow.tscn")
	if arrow_scene:
		var arrow: Area2D = arrow_scene.instantiate()
		arrow.global_position = global_position + Vector2(0, -18)
		arrow.setup(target.global_position, team, attack_damage, tex_arrow)
		get_parent().add_child(arrow)

func take_damage(amount: float, from_pos: Vector2) -> void:
	if is_dead:
		return
	hp -= amount
	hit_flash_timer = 0.14
	sprite.modulate = Color(1.6, 0.5, 0.5)
	
	# Tiny knockback
	var push := (global_position - from_pos).normalized() * 12.0
	velocity = push
	move_and_slide()
	
	if hp <= 0.0:
		is_dead = true
		var tw := create_tween()
		tw.tween_property(sprite, "modulate:a", 0.0, 0.35)
		tw.tween_callback(queue_free)

func _play_anim(anim: String) -> void:
	if current_anim == anim:
		return
	current_anim = anim
	anim_time = 0.0
	if anim == "idle":
		sprite.texture = tex_idle
		sprite.hframes = idle_frames
	elif anim == "run":
		sprite.texture = tex_run
		sprite.hframes = run_frames
	elif anim == "attack":
		sprite.texture = tex_attack
		sprite.hframes = attack_frames
	sprite.frame = 0

func _update_frame(delta: float) -> void:
	anim_time += delta * anim_fps
	var count: int = sprite.hframes
	if count > 0:
		sprite.frame = int(anim_time) % count
