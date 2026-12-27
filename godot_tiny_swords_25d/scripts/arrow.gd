extends Area2D

var velocity: Vector2 = Vector2.ZERO
var team: String = "blue"
var damage: float = 14.0
var lifetime: float = 2.0

@onready var sprite: Sprite2D = $Sprite2D

func setup(target_pos: Vector2, shooter_team: String, dmg: float, tex: Texture2D) -> void:
	team = shooter_team
	damage = dmg
	var dir := (target_pos - global_position).normalized()
	velocity = dir * 420.0
	rotation = dir.angle()
	if sprite and tex:
		sprite.texture = tex

func _physics_process(delta: float) -> void:
	position += velocity * delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("units"):
		if body.team != team and not body.is_dead:
			body.take_damage(damage, global_position)
			queue_free()
	elif body.is_in_group("obstacles"):
		# Arrow blocked by tree trunk or rock!
		queue_free()
