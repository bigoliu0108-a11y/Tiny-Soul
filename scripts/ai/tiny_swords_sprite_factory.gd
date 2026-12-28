class_name TinySwordsSpriteFactory
extends RefCounted
## 將 godot_tiny_swords_25d 的 192×192 橫條貼圖轉換為純 3D AnimatedSprite3D 用之 SpriteFrames
## 嚴格僅取用貼圖與幀切分規格（對齊企劃書 9.1 B / 9.3 節），絕不混入任何 2D 節點或腳本。

static var _cache: Dictionary = {}


static func has_sprite_frames(mode: String) -> bool:
	match mode:
		"blue_warrior":
			return ResourceLoader.exists("res://assets/units/blue_warrior/Warrior_Idle.png")
		"blue_archer":
			return ResourceLoader.exists("res://assets/units/blue_archer/Archer_Idle.png")
		"red_warrior":
			return ResourceLoader.exists("res://assets/units/red_warrior/Warrior_Idle.png")
		"blue_lancer":
			return ResourceLoader.exists("res://assets/units/blue_lancer/Lancer_Idle.png")
		_:
			return false


static func get_sprite_frames(mode: String) -> SpriteFrames:
	if _cache.has(mode):
		return _cache[mode] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	match mode:
		"blue_warrior":
			_add_strip(sf, &"idle", "res://assets/units/blue_warrior/Warrior_Idle.png", 8, 9.0, true)
			_add_strip(sf, &"run", "res://assets/units/blue_warrior/Warrior_Run.png", 6, 10.0, true)
			_add_strip(sf, &"attack", "res://assets/units/blue_warrior/Warrior_Attack1.png", 4, 9.0, false)
			_add_strip(sf, &"attack2", "res://assets/units/blue_warrior/Warrior_Attack2.png", 4, 9.0, false)
		"blue_lancer":
			_add_strip(sf, &"idle", "res://assets/units/blue_lancer/Lancer_Idle.png", 0, 9.0, true)
			_add_strip(sf, &"run", "res://assets/units/blue_lancer/Lancer_Run.png", 0, 10.0, true)
			var atk_path: String = "res://assets/units/blue_lancer/Lancer_Right_Attack.png"
			if not ResourceLoader.exists(atk_path):
				atk_path = "res://assets/units/blue_lancer/Lancer_Attack.png"
			if not ResourceLoader.exists(atk_path):
				atk_path = "res://assets/units/blue_lancer/Lancer_Attack1.png"
			_add_strip(sf, &"attack", atk_path, 0, 10.0, false)
		"blue_archer":
			_add_strip(sf, &"idle", "res://assets/units/blue_archer/Archer_Idle.png", 6, 8.0, true)
			_add_strip(sf, &"run", "res://assets/units/blue_archer/Archer_Run.png", 4, 9.0, true)
			_add_strip(sf, &"attack", "res://assets/units/blue_archer/Archer_Shoot.png", 8, 10.0, false)
		"red_warrior":
			_add_strip(sf, &"idle", "res://assets/units/red_warrior/Warrior_Idle.png", 8, 9.0, true)
			_add_strip(sf, &"run", "res://assets/units/red_warrior/Warrior_Run.png", 6, 10.0, true)
			_add_strip(sf, &"attack", "res://assets/units/red_warrior/Warrior_Attack1.png", 4, 9.0, false)
			_add_strip(sf, &"attack2", "res://assets/units/red_warrior/Warrior_Attack2.png", 4, 9.0, false)

	_cache[mode] = sf
	return sf


static func _add_strip(
	sf: SpriteFrames,
	anim_name: StringName,
	tex_path: String,
	frame_count: int,
	fps: float,
	loop: bool
) -> void:
	if not ResourceLoader.exists(tex_path):
		return
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return
	var count: int = frame_count
	if count <= 0 and tex.get_height() > 0:
		count = maxi(1, roundi(float(tex.get_width()) / float(tex.get_height())))
	if count <= 0:
		return
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	var fw: float = float(tex.get_width()) / float(count)
	var fh: float = float(tex.get_height())
	for i in range(count):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(fw * float(i), 0.0, fw, fh)
		sf.add_frame(anim_name, atlas)
