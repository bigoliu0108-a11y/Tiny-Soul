class_name TinySwordsSpriteFactory
extends RefCounted
## 將 godot_tiny_swords_25d 的 192×192 橫條貼圖轉換為純 3D AnimatedSprite3D 用之 SpriteFrames
## 嚴格僅取用貼圖與幀切分規格（對齊企劃書 9.1 B / 9.3 節），絕不混入任何 2D 節點或腳本。

## 全單位體型視覺階級比例表（集中常數管理，以基礎小兵 blue_warrior = 1.0x 為基準）
## 欲微調任何單位大小，直接修改下表倍率即可（腳底基準線 foot_y 會自動等比連動踩地 y=0）
const BASE_UNIT_PIXEL_SIZE: float = 0.0115
const BASE_UNIT_FOOT_Y: float = 0.50
const BASE_LANCER_FOOT_Y: float = 0.74
const HERO_BASE_PIXEL_SIZE: float = 0.0070
const HERO_BASE_FOOT_Y: float = 1.00
const HERO_VISUAL_SCALE_RATIO: float = 1.06 # 舊版 320px 主角微調倍率
## 主角新版寬幅 512×320 動作集規格（偏左 Pivot x=160、腳底 baseline_y=291、身體高度 204px）
## 204px × 0.00785 = 1.601m（相對 blue_warrior 1.012m = 1.58x，精準落於 1.5x～1.6x 體型階級）
const HERO_WIDE_PIXEL_SIZE: float = 0.00785
const HERO_WIDE_PIVOT_OFFSET_X: float = 96.0  # 512/2 - 160 = +96（flip_h=true 時鏡像為 -96，腳底完全不瞬移）
const HERO_WIDE_PIVOT_OFFSET_Y: float = 131.0 # 291 - 320/2 = +131（pixel y=291 精準踩地 y=0）
const BOSS_320_PIXEL_SIZE_PER_X: float = 0.00395 # 4.0x -> 0.0158（約 4.05m 巨人高度）
const BOSS_320_FOOT_PX_FROM_CENTER: float = 136.0 # 320px 圖中 baseline_y=296px，距中心 160px 為 136px

const UNIT_VISUAL_SCALE_TABLE: Dictionary = {
	# 一般小兵（1.0x）
	"ally_spearman": 1.00,
	"ally_archer": 1.00,
	"enemy_villager": 1.00,
	# 法師類（1.25x）
	"ally_holy_mage": 1.25,
	"scepter_cleric": 1.25,
	"enemy_mage": 1.25,
	# 切後排類（1.30x）與騎兵（1.50x）
	"ally_assassin": 1.30,
	"enemy_wolf": 1.30,
	"enemy_lancer": 1.30,
	"ally_cavalry": 1.50,
	# 特種兵／盾兵類（1.80x）
	"ally_shield": 1.80,
	"scepter_guardian": 1.80,
	"enemy_shield": 1.80,
	"enemy_plant": 1.80,
	# 首領《雙階段石怪／黏液巨人》（4.00x 巨人定案）
	"boss_stone_slime": 4.00,
}

const GROK_STANDARD_UNIT_MODES: PackedStringArray = [
	"ally_assassin",
	"ally_cavalry",
	"ally_holy_mage",
	"enemy_villager",
	"enemy_plant",
	"enemy_shield",
	"enemy_lancer",
	"enemy_mage",
	"enemy_wolf",
]

static var _cache: Dictionary = {}


static func get_unit_scale_multiplier(unit_id: String, visual_mode: String = "") -> float:
	if UNIT_VISUAL_SCALE_TABLE.has(unit_id):
		return float(UNIT_VISUAL_SCALE_TABLE[unit_id])
	if UNIT_VISUAL_SCALE_TABLE.has(visual_mode):
		return float(UNIT_VISUAL_SCALE_TABLE[visual_mode])
	return 1.0


## 取得單位 3D Sprite 之統一 pixel_size 與踩地 foot_y（自動依體型階級等比計算，不浮空不陷地）
static func get_unit_sprite_metrics(unit_id: String, visual_mode: String) -> Dictionary:
	var mult: float = get_unit_scale_multiplier(unit_id, visual_mode)
	if visual_mode == "boss_stone_slime" or unit_id == "boss_stone_slime":
		var ps_boss: float = BOSS_320_PIXEL_SIZE_PER_X * mult
		var fy_boss: float = BOSS_320_FOOT_PX_FROM_CENTER * ps_boss
		return {"scale_mult": mult, "pixel_size": ps_boss, "foot_y": fy_boss}
	var ps: float = BASE_UNIT_PIXEL_SIZE * mult
	var base_fy: float = BASE_LANCER_FOOT_Y if visual_mode == "blue_lancer" else BASE_UNIT_FOOT_Y
	return {"scale_mult": mult, "pixel_size": ps, "foot_y": base_fy * mult}


## 取得玩家主角之統一 pixel_size 與踩地參數（支援新版 512×320 寬幅偏左 Pivot 或舊版 320×320 回退）
static func get_hero_sprite_metrics() -> Dictionary:
	if has_hero_wide_sprite_frames():
		return {
			"is_wide": true,
			"pixel_size": HERO_WIDE_PIXEL_SIZE,
			"foot_y": 0.0,
			"offset_x": HERO_WIDE_PIVOT_OFFSET_X,
			"offset_y": HERO_WIDE_PIVOT_OFFSET_Y,
		}
	var ps: float = HERO_BASE_PIXEL_SIZE * HERO_VISUAL_SCALE_RATIO
	var fy: float = HERO_BASE_FOOT_Y * HERO_VISUAL_SCALE_RATIO
	return {"is_wide": false, "pixel_size": ps, "foot_y": fy, "offset_x": 0.0, "offset_y": 0.0}


static func has_hero_wide_sprite_frames() -> bool:
	return ResourceLoader.exists("res://assets/protagonist/wide/hero_idle.png")


static func get_hero_wide_sprite_frames() -> SpriteFrames:
	var cache_key: String = "hero_wide"
	if _cache.has(cache_key):
		return _cache[cache_key] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	var base: String = "res://assets/protagonist/wide"
	_add_strip(sf, &"idle", "%s/hero_idle.png" % base, 6, 9.0, true)
	_add_strip(sf, &"run", "%s/hero_walk.png" % base, 8, 12.0, true)
	_add_strip(sf, &"dodge", "%s/hero_dodge.png" % base, 6, 12.0, false)
	_add_strip(sf, &"death", "%s/hero_die.png" % base, 6, 10.0, false)
	_add_strip(sf, &"katana_attack", "%s/hero_katana_attack.png" % base, 6, 14.0, false)
	_add_strip(sf, &"scepter_attack", "%s/hero_scepter_attack.png" % base, 6, 14.0, false)
	_add_strip(sf, &"spear_attack", "%s/hero_spear_attack.png" % base, 8, 16.0, false)
	_add_strip(sf, &"crossbow_attack", "%s/hero_crossbow_attack.png" % base, 6, 14.0, false)
	_add_strip(sf, &"rapier_attack", "%s/hero_rapier_attack.png" % base, 6, 15.0, false)
	_cache[cache_key] = sf
	return sf


static func has_sprite_frames(mode: String) -> bool:
	if mode in GROK_STANDARD_UNIT_MODES:
		return ResourceLoader.exists("res://assets/units/%s/Idle.png" % mode)
	if mode == "boss_stone_slime":
		return ResourceLoader.exists("res://assets/units/boss_stone_slime/p1_idle.png")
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


static func has_minion_sprite_frames(minion_id: String) -> bool:
	return ResourceLoader.exists("res://assets/minions/%s/Idle.png" % minion_id)


static func get_minion_sprite_frames(minion_id: String) -> SpriteFrames:
	var cache_key: String = "minion:" + minion_id
	if _cache.has(cache_key):
		return _cache[cache_key] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	var base: String = "res://assets/minions/%s" % minion_id
	_add_strip(sf, &"idle", "%s/Idle.png" % base, 6, 9.0, true)
	_add_strip(sf, &"run", "%s/Run.png" % base, 8, 11.0, true)
	_add_strip(sf, &"attack", "%s/Attack.png" % base, 6, 11.0, false)
	_add_strip(sf, &"die", "%s/Die.png" % base, 6, 10.0, false)
	_cache[cache_key] = sf
	return sf


static func get_sprite_frames(mode: String) -> SpriteFrames:
	if _cache.has(mode):
		return _cache[mode] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	if mode in GROK_STANDARD_UNIT_MODES:
		var base: String = "res://assets/units/%s" % mode
		_add_strip(sf, &"idle", "%s/Idle.png" % base, 6, 9.0, true)
		_add_strip(sf, &"run", "%s/Run.png" % base, 8, 11.0, true)
		_add_strip(sf, &"attack", "%s/Attack.png" % base, 6, 11.0, false)
		_add_strip(sf, &"die", "%s/Die.png" % base, 6, 10.0, false)
		_cache[mode] = sf
		return sf

	if mode == "boss_stone_slime":
		var bbase: String = "res://assets/units/boss_stone_slime"
		_add_strip(sf, &"p1_idle", "%s/p1_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p1_walk", "%s/p1_walk.png" % bbase, 8, 9.0, true)
		_add_strip(sf, &"p1_slam", "%s/p1_slam.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_throw", "%s/p1_throw.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_leap", "%s/p1_leap.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_roar", "%s/p1_roar.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"phase2_shatter", "%s/phase2_shatter.png" % bbase, 6, 9.0, false)
		_add_strip(sf, &"p2_idle", "%s/p2_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p2_walk", "%s/p2_walk.png" % bbase, 8, 10.0, true)
		_add_strip(sf, &"p2_slime_spray", "%s/p2_slime_spray.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p2_devour", "%s/p2_devour.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p2_attack", "%s/p2_attack.png" % bbase, 6, 11.0, false)
		_add_strip(sf, &"die", "%s/die.png" % bbase, 6, 8.0, false)
		# 相容別名：供通用呼叫 fallback
		_add_strip(sf, &"idle", "%s/p1_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"run", "%s/p1_walk.png" % bbase, 8, 9.0, true)
		_add_strip(sf, &"attack", "%s/p1_slam.png" % bbase, 6, 10.0, false)
		_cache[mode] = sf
		return sf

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
