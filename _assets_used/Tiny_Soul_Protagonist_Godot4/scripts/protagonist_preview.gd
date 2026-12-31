extends Node3D
## Tiny Soul — 主角完整動作預覽控制器 (Phase 1 全武器 + Phase 2 魔法/RTS)
## 操作：Space 播放下一招，左/右方向鍵切換，R 鍵切回待機

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var label: Label3D = $Label3D

var anims: Array[String] = []
var idx: int = 0

func _ready() -> void:
	var sf: SpriteFrames = load("res://assets/protagonist/protagonist_frames.tres")
	if sf:
		sprite.sprite_frames = sf
		for a in sf.get_animation_names():
			anims.append(String(a))
		_play_idx(0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_RIGHT]:
			_play_idx((idx + 1) % anims.size())
		elif event.keycode == KEY_LEFT:
			_play_idx((idx - 1 + anims.size()) % anims.size())
		elif event.keycode == KEY_R:
			_play_idx(0)

func _play_idx(i: int) -> void:
	if anims.is_empty(): return
	idx = i
	sprite.play(anims[idx])
	label.text = "Tiny Soul Protagonist\n[%s] (%d/%d)" % [anims[idx], idx + 1, anims.size()]
