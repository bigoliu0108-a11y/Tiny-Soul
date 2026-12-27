extends Node3D
## Tiny Soul — 五大武器大師 Godot 4 (2.5D AnimatedSprite3D) 動作預覽控制器
## 操作：數字鍵 1~5 切換武器大師，空白鍵播放下一招，R 鍵切換 combo_showcase

const MASTERS := [
	"katana_master",
	"scepter_shield_master",
	"spear_master",
	"crossbow_master",
	"rapier_buckler_master",
]

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var label: Label3D = $Label3D

var master_idx: int = 0
var anim_idx: int = 0
var anim_list: Array[String] = []

func _ready() -> void:
	_load_master(0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _load_master(0)
			KEY_2: _load_master(1)
			KEY_3: _load_master(2)
			KEY_4: _load_master(3)
			KEY_5: _load_master(4)
			KEY_SPACE: _next_anim()
			KEY_R: sprite.play("combo_showcase")

func _load_master(idx: int) -> void:
	master_idx = clampi(idx, 0, MASTERS.size() - 1)
	var mid: String = MASTERS[master_idx]
	var frames_path: String = "res://assets/masters/%s/%s_frames.tres" % [mid, mid]
	var sf: SpriteFrames = load(frames_path)
	if sf:
		sprite.sprite_frames = sf
		anim_list.clear()
		for a in sf.get_animation_names():
			anim_list.append(String(a))
		anim_idx = 0
		_play_current()

func _next_anim() -> void:
	if anim_list.is_empty():
		return
	anim_idx = (anim_idx + 1) % anim_list.size()
	_play_current()

func _play_current() -> void:
	var aname: String = anim_list[anim_idx]
	sprite.play(aname)
	label.text = "%s\n[%s] (1-5 切換大師 / Space 換招)" % [MASTERS[master_idx], aname]
