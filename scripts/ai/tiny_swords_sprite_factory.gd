class_name TinySwordsSpriteFactory
extends RefCounted
## 將 TinySoul_Master 正式去背像素橫條轉換為純 3D AnimatedSprite3D 用之 SpriteFrames
## 嚴格遵守 TinySoul_Master/HANDOFF.md 規格：
## - 主角、我方 8 隻、腐化 6 隻：512×320、偏左 Pivot (x=160, baseline y=288) -> offset=(+96, +128)
## - 首領 boss_stone_slime：768×480、偏左 Pivot (x=240, baseline y=432) -> offset=(+144, +192)
## - 全單位體型視覺階級比例表集中管理，腳底精準踩地 y=0 且 flip_h 鏡像不瞬移。

const BASE_UNIT_PIXEL_SIZE: float = 0.0115
const BASE_UNIT_FOOT_Y: float = 0.50
const BASE_LANCER_FOOT_Y: float = 0.74
const HERO_BASE_PIXEL_SIZE: float = 0.0070
const HERO_BASE_FOOT_Y: float = 1.00
const HERO_VISUAL_SCALE_RATIO: float = 1.06

## 主角新版寬幅 512×320（x=160, baseline y=288 -> offset_x=+96, offset_y=+128）
const HERO_WIDE_PIXEL_SIZE: float = 0.00785
const HERO_WIDE_PIVOT_OFFSET_X: float = 96.0
const HERO_WIDE_PIVOT_OFFSET_Y: float = 128.0

## 一般單位 v2 寬幅 512×320（身體高度 ~195px × 0.00525 = 1.024m = 1.0x 基準）
const UNIT_WIDE_PIXEL_SIZE_PER_X: float = 0.00525
const UNIT_WIDE_PIVOT_OFFSET_X: float = 96.0
const UNIT_WIDE_PIVOT_OFFSET_Y: float = 128.0

## 首領 boss_stone_slime 新版 768×480（x=240, baseline y=432 -> offset_x=+144, offset_y=+192）
## 4.0x 巨人體型維持約 4.05m 高度
const BOSS_480_PIXEL_SIZE_PER_X: float = 0.00265
const BOSS_480_PIVOT_OFFSET_X: float = 144.0
const BOSS_480_PIVOT_OFFSET_Y: float = 192.0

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
	"ally_spearman",
	"ally_archer",
	"ally_shield",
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

## 舊 visual_mode 名稱映射到新版 v2 單位 ID（確保現有 .tres 無縫升級至 512×320 v2）
const LEGACY_MODE_TO_V2: Dictionary = {
	"blue_lancer": "ally_spearman",
	"blue_archer": "ally_archer",
	"blue_warrior": "ally_shield",
	"red_warrior": "enemy_villager",
}

static var _cache: Dictionary = {}


static func get_unit_scale_multiplier(unit_id: String, visual_mode: String = "") -> float:
	if UNIT_VISUAL_SCALE_TABLE.has(unit_id):
		return float(UNIT_VISUAL_SCALE_TABLE[unit_id])
	if UNIT_VISUAL_SCALE_TABLE.has(visual_mode):
		return float(UNIT_VISUAL_SCALE_TABLE[visual_mode])
	return 1.0


static func _resolve_v2_mode(mode: String, unit_id: String = "") -> String:
	if unit_id in GROK_STANDARD_UNIT_MODES and ResourceLoader.exists("res://assets/units/%s/Idle.png" % unit_id):
		return unit_id
	if mode in GROK_STANDARD_UNIT_MODES and ResourceLoader.exists("res://assets/units/%s/Idle.png" % mode):
		return mode
	if LEGACY_MODE_TO_V2.has(mode):
		var mapped: String = str(LEGACY_MODE_TO_V2[mode])
		if ResourceLoader.exists("res://assets/units/%s/Idle.png" % mapped):
			return mapped
	return mode


## 取得單位 3D Sprite 之統一 pixel_size、踩地 foot_y 與寬幅偏左 Pivot 參數
static func get_unit_sprite_metrics(unit_id: String, visual_mode: String) -> Dictionary:
	var mult: float = get_unit_scale_multiplier(unit_id, visual_mode)
	if visual_mode == "boss_stone_slime" or unit_id == "boss_stone_slime":
		var ps_boss: float = BOSS_480_PIXEL_SIZE_PER_X * mult
		return {
			"scale_mult": mult,
			"is_wide": true,
			"pixel_size": ps_boss,
			"foot_y": 0.0,
			"offset_x": BOSS_480_PIVOT_OFFSET_X,
			"offset_y": BOSS_480_PIVOT_OFFSET_Y,
		}
	var resolved: String = _resolve_v2_mode(visual_mode, unit_id)
	if resolved in GROK_STANDARD_UNIT_MODES or unit_id in ["scepter_guardian", "scepter_cleric"]:
		var ps_wide: float = UNIT_WIDE_PIXEL_SIZE_PER_X * mult
		return {
			"scale_mult": mult,
			"is_wide": true,
			"pixel_size": ps_wide,
			"foot_y": 0.0,
			"offset_x": UNIT_WIDE_PIVOT_OFFSET_X,
			"offset_y": UNIT_WIDE_PIVOT_OFFSET_Y,
		}
	var ps: float = BASE_UNIT_PIXEL_SIZE * mult
	var base_fy: float = BASE_LANCER_FOOT_Y if visual_mode == "blue_lancer" else BASE_UNIT_FOOT_Y
	return {
		"scale_mult": mult,
		"is_wide": false,
		"pixel_size": ps,
		"foot_y": base_fy * mult,
		"offset_x": 0.0,
		"offset_y": 0.0,
	}


## 取得玩家主角之統一 pixel_size 與踩地參數（512×320 寬幅偏左 Pivot x=160, y=288）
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
	return ResourceLoader.exists("res://assets/protagonist/wide/hero_idle_1x6.png") or ResourceLoader.exists("res://assets/protagonist/wide/hero_idle.png")


static func get_hero_wide_sprite_frames() -> SpriteFrames:
	var cache_key: String = "hero_wide"
	if _cache.has(cache_key):
		return _cache[cache_key] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	var base: String = "res://assets/protagonist/wide"
	# 基礎動作
	_add_strip(sf, &"idle", "%s/hero_idle_1x6.png" % base, 6, 9.0, true)
	_add_strip(sf, &"run", "%s/hero_walk_1x8.png" % base, 8, 11.0, true)
	_add_strip(sf, &"dodge", "%s/hero_dodge_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"death", "%s/hero_die_1x6.png" % base, 6, 10.0, false)
	_add_strip(sf, &"hurt", "%s/hero_hurt_1x3.png" % base, 3, 12.0, false)
	_add_strip(sf, &"stunned", "%s/hero_stunned_loop_1x4.png" % base, 4, 8.0, true)
	_add_strip(sf, &"frozen", "%s/hero_frozen_1x3.png" % base, 3, 6.0, false)
	_add_strip(sf, &"use_potion", "%s/hero_use_potion_1x6.png" % base, 6, 10.0, false)

	# 格擋、彈刀與反擊（juice_hero）
	_add_strip(sf, &"guard_stance", "%s/hero_guard_stance_1x4.png" % base, 4, 10.0, false)
	_add_strip(sf, &"parry_success", "%s/hero_parry_success_1x6.png" % base, 6, 14.0, false)
	_add_strip(sf, &"parry_counter", "%s/hero_parry_counter_1x6.png" % base, 6, 14.0, false)

	# 五大武器普攻第 1/2/3 段＋收招＋接跑（對齊 combo_timing.json）
	var weapon_strips: Array = [
		["katana", "hero_katana_attack_1x6.png", 6, 10.0, 10.0, 9.5],
		["scepter", "hero_scepter_attack_1x6.png", 6, 9.0, 9.0, 9.0],
		["spear", "hero_spear_attack_1x8.png", 8, 10.0, 9.5, 9.5],
		["crossbow", "hero_crossbow_attack_1x6.png", 6, 10.0, 10.0, 9.5],
		["rapier", "hero_rapier_attack_1x6.png", 6, 10.5, 10.5, 10.0],
	]
	for ws in weapon_strips:
		var wkey: String = str(ws[0])
		_add_strip(sf, StringName("%s_attack" % wkey), "%s/%s" % [base, str(ws[1])], int(ws[2]), float(ws[3]), false)
		_add_strip(sf, StringName("%s_attack2" % wkey), "%s/hero_%s_attack2_1x6.png" % [base, wkey], 6, float(ws[4]), false)
		_add_strip(sf, StringName("%s_attack3" % wkey), "%s/hero_%s_attack3_1x8.png" % [base, wkey], 8, float(ws[5]), false)
		_add_strip(sf, StringName("%s_recover" % wkey), "%s/hero_%s_recover_to_idle_1x3.png" % [base, wkey], 3, 9.0, false)
		_add_strip(sf, StringName("%s_to_run" % wkey), "%s/hero_%s_attack_to_run_1x3.png" % [base, wkey], 3, 11.0, false)

	# 18 條武器專屬技能動作（同時保留舊別名供既有武器腳本無縫播放）
	_add_strip(sf, &"katana_foresight_cut", "%s/hero_katana_skill_foresight_cut_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"katana_swallow_slash", "%s/hero_katana_skill_swallow_slash_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"katana_shuttle_slash", "%s/hero_katana_skill_shuttle_slash_1x6.png" % base, 6, 14.0, false)
	_add_strip(sf, &"katana_rush_slash", "%s/hero_katana_skill_shuttle_slash_1x6.png" % base, 6, 14.0, false)
	_add_strip(sf, &"katana_iai", "%s/hero_katana_skill_iai_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"katana_big_spin", "%s/hero_katana_skill_iai_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"katana_combo", "%s/hero_katana_attack3_1x8.png" % base, 8, 12.0, false)

	_add_strip(sf, &"scepter_guard", "%s/hero_scepter_skill_guard_1x6.png" % base, 6, 10.0, false)
	_add_strip(sf, &"scepter_judgment", "%s/hero_scepter_skill_judgment_1x6.png" % base, 6, 10.0, false)
	_add_strip(sf, &"scepter_sanctuary", "%s/hero_scepter_skill_judgment_1x6.png" % base, 6, 10.0, false)

	_add_strip(sf, &"spear_waltz", "%s/hero_spear_skill_waltz_1x6.png" % base, 6, 11.0, false)
	_add_strip(sf, &"spear_dragon_dash", "%s/hero_spear_skill_dragon_dash_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"spear_counter_lunge", "%s/hero_spear_skill_dragon_dash_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"spear_whirlwind", "%s/hero_spear_skill_windmill_loop_1x6.png" % base, 6, 14.0, true)

	_add_strip(sf, &"xbow_potion_throw", "%s/hero_crossbow_skill_potion_throw_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"xbow_reload", "%s/hero_crossbow_skill_reload_1x6.png" % base, 6, 10.0, true)
	_add_strip(sf, &"xbow_shotgun_blast", "%s/hero_crossbow_attack3_1x8.png" % base, 8, 12.0, false)

	_add_strip(sf, &"rapier_smoke", "%s/hero_rapier_skill_smoke_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"rapier_powder_scatter", "%s/hero_rapier_skill_smoke_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"rapier_snap", "%s/hero_rapier_skill_snap_1x6.png" % base, 6, 12.0, false)
	_add_strip(sf, &"rapier_shadow_waltz", "%s/hero_rapier_skill_shadow_waltz_1x6.png" % base, 6, 14.0, false)
	_add_strip(sf, &"rapier_feint_step", "%s/hero_rapier_attack2_1x6.png" % base, 6, 12.0, false)

	# 第九章 9.2 正式動畫名稱 → 寬幅圖組 alias（暫代，待補幀清單見 docs/hero_wide_frame_request.md）
	# 幀號 0-based；依 TinySoul_Master/02_hero/hero_skills/skill_vfx_pairing.json 幀語意切段
	_add_chapter9_aliases(sf, base)

	_cache[cache_key] = sf
	return sf


static func has_sprite_frames(mode: String) -> bool:
	var resolved: String = _resolve_v2_mode(mode)
	if resolved in GROK_STANDARD_UNIT_MODES:
		return ResourceLoader.exists("res://assets/units/%s/Idle.png" % resolved)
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
	_add_strip(sf, &"hit", "%s/Hit.png" % base, 3, 12.0, false)
	_add_strip(sf, &"skill_shield_bash", "%s/skill_shield_bash.png" % base, 6, 11.0, false)
	_add_strip(sf, &"skill_shield_raise", "%s/skill_shield_raise.png" % base, 6, 10.0, false)
	_add_strip(sf, &"skill_heal", "%s/skill_heal.png" % base, 6, 10.0, false)
	# 補載近衛 leap_slam（5 幀散圖）與教士 cast_aura（4 幀散圖）專屬動作
	if minion_id == "scepter_guardian":
		_add_frame_sequence(sf, &"leap_slam", base, "leap_slam", 5, 11.0, false)
	elif minion_id == "scepter_cleric":
		_add_frame_sequence(sf, &"cast_aura", base, "cast_aura", 4, 10.0, false)
	_cache[cache_key] = sf
	return sf


static func _add_frame_sequence(sf: SpriteFrames, anim_name: StringName, base_dir: String, prefix: String, count: int, fps: float, loop: bool) -> void:
	var loaded: Array[Texture2D] = []
	for i in range(1, count + 1):
		var p: String = "%s/%s_%02d.png" % [base_dir, prefix, i]
		if ResourceLoader.exists(p):
			var t: Texture2D = load(p) as Texture2D
			if t != null:
				loaded.append(t)
	if loaded.is_empty():
		return
	if sf.has_animation(anim_name):
		sf.remove_animation(anim_name)
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	for tex in loaded:
		sf.add_frame(anim_name, tex)


static func get_sprite_frames(mode: String) -> SpriteFrames:
	var resolved: String = _resolve_v2_mode(mode)
	if _cache.has(resolved):
		return _cache[resolved] as SpriteFrames

	var sf := SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	if resolved in GROK_STANDARD_UNIT_MODES:
		var base: String = "res://assets/units/%s" % resolved
		_add_strip(sf, &"idle", "%s/Idle.png" % base, 6, 9.0, true)
		_add_strip(sf, &"run", "%s/Run.png" % base, 8, 11.0, true)
		_add_strip(sf, &"attack", "%s/Attack.png" % base, 6, 11.0, false)
		_add_strip(sf, &"die", "%s/Die.png" % base, 6, 10.0, false)
		_add_strip(sf, &"hit", "%s/Hit.png" % base, 3, 12.0, false)
		# 自動掛載該單位對應的 v2 技能動作
		for sk in [
			"skill_ambush", "skill_shadowstep", "skill_breakout", "skill_charge",
			"skill_beam_cast", "skill_shield_bash", "skill_shield_raise",
			"skill_stab_spike_burst", "skill_corrupt_burst", "skill_empower",
			"skill_corrupt_guard", "skill_shield_slam", "skill_shuttle_slash",
		]:
			var sk_path: String = "%s/%s.png" % [base, sk]
			if ResourceLoader.exists(sk_path):
				_add_strip(sf, StringName(sk), sk_path, 6, 11.0, sk == "skill_beam_cast")

		# MAGE-01：腐化術士專屬 512x320 新序列幀（依 preview.png 標題 fps 與格數註冊）
		if resolved == "enemy_mage":
			var mage_specs: Array = [
				[&"skill_corrupt_bolt", "%s/skill_corrupt_bolt_1x10.png" % base, 10, 16.0, false],
				[&"skill_corrupt_burst_charge", "%s/skill_corrupt_burst_charge_1x14.png" % base, 14, 12.0, false],
				[&"skill_corrupt_blink", "%s/skill_corrupt_blink_1x8.png" % base, 8, 30.0, false],
				[&"skill_corrupt_mire", "%s/skill_corrupt_mire_1x10.png" % base, 10, 15.0, false],
				[&"skill_death_curse_channel_start", "%s/skill_death_curse_channel_start_1x4.png" % base, 4, 12.0, false],
				[&"skill_death_curse_channel_loop", "%s/skill_death_curse_channel_loop_1x6.png" % base, 6, 10.0, true],
			]
			for ms in mage_specs:
				if ResourceLoader.exists(str(ms[1])):
					_add_strip(sf, ms[0] as StringName, str(ms[1]), int(ms[2]), float(ms[3]), bool(ms[4]))

		# ART-SP-P0-WIRE：特種兵 P0 三批 512x320 技能序列幀（逐格時長精準對齊既有判定點）
		match resolved:
			"ally_shield":
				# ART-SP-10: M2 270° 三連擊（判定 1.50/2.05/2.60s，總長 4.10s，命中 f7/f10/f13）
				_add_strip_timed(sf, &"skill_cleave_270", "%s/skill_cleave_270_1x18.png" % base, 18, PackedFloat32Array([
					0.255, 0.255, 0.255, 0.255, 0.15, 0.15, 0.18,
					0.185, 0.185, 0.18, 0.185, 0.185, 0.18, 0.185, 0.185,
					0.377, 0.377, 0.377
				]), false)
				# ART-SP-11: M3 重擊（判定 2.00s，總長 3.50s，命中 f6）
				_add_strip_timed(sf, &"skill_heavy_slam", "%s/skill_heavy_slam_1x14.png" % base, 14, PackedFloat32Array([
					0.25, 0.25, 0.25, 0.25, 0.50, 0.50,
					0.15, 0.15, 0.15,
					0.21, 0.21, 0.21, 0.21, 0.21
				]), false)
			"enemy_shield":
				# ART-SP-72: M2 270° 三連擊（腐化盾舊規格判定 2.00/2.55/3.10s，總長 4.60s，命中 f7/f10/f13）
				_add_strip_timed(sf, &"skill_cleave_270", "%s/skill_cleave_270_1x18.png" % base, 18, PackedFloat32Array([
					0.33, 0.33, 0.33, 0.33, 0.25, 0.25, 0.18,
					0.185, 0.185, 0.18, 0.185, 0.185, 0.18, 0.185, 0.185,
					0.377, 0.377, 0.377
				]), false)
				# ART-SP-73: M3 重擊（腐化盾舊規格判定 2.50s，總長 4.00s，manifest hit_frame=7）
				_add_strip_timed(sf, &"skill_heavy_slam", "%s/skill_heavy_slam_1x14.png" % base, 14, PackedFloat32Array([
					0.35, 0.35, 0.35, 0.35, 0.49, 0.49, 0.12,
					0.18, 0.18,
					0.228, 0.228, 0.228, 0.228, 0.228
				]), false)
				# ART-SP-75: 腐化衝鋒 shield_slam（前搖 0.30s f0-3 + 衝刺 0.528s f4-9 + 撞擊 f10-13）
				_add_strip_timed(sf, &"skill_shield_slam", "%s/skill_shield_slam_1x14.png" % base, 14, PackedFloat32Array([
					0.075, 0.075, 0.075, 0.075,
					0.088, 0.088, 0.088, 0.088, 0.088, 0.088,
					0.06, 0.06, 0.06, 0.06
				]), false)
			"enemy_wolf":
				# ART-SP-115/116/117: 狼撲三段（前搖 0.50s / 滯空 16fps loop / 落地 20fps）
				_add_strip_timed(sf, &"skill_pounce_windup", "%s/skill_pounce_windup_1x6.png" % base, 6, PackedFloat32Array([
					0.07, 0.07, 0.07, 0.07, 0.15, 0.07
				]), false)
				_add_strip(sf, &"skill_pounce_air", "%s/skill_pounce_air_1x4.png" % base, 4, 16.0, true)
				_add_strip(sf, &"skill_pounce_land", "%s/skill_pounce_land_1x8.png" % base, 8, 20.0, false)
			"ally_cavalry":
				# ART-SP-29: 騎槍衝鋒（前搖 0.30s f0-4 + 衝刺 0.54s f5-10 + 收勢 f11-14）
				_add_strip_timed(sf, &"skill_charge", "%s/skill_charge_v2_1x15.png" % base, 15, PackedFloat32Array([
					0.06, 0.06, 0.06, 0.06, 0.06,
					0.09, 0.09, 0.09, 0.09, 0.09, 0.09,
					0.04, 0.04, 0.04, 0.04
				]), false)
				# CAVALRY-01 v2: 折返轉身（8f @ 40fps, ticks 2,3,3,3,3,2,3,3 = 0.55s, flip after f4, hold f7, pivot 160,290）
				_add_strip_timed(sf, &"skill_charge_turn", "%s/skill_charge_turn_1x8.png" % base, 8, PackedFloat32Array([
					0.05, 0.075, 0.075, 0.075, 0.075, 0.05, 0.075, 0.075
				]), false)
				# ART-SP-26 (普攻刺槍) / ART-SP-27 (突圍橫掃)
				_add_strip(sf, &"skill_lance_thrust", "%s/skill_lance_thrust_1x8.png" % base, 8, 20.0, false)
				_add_strip(sf, &"skill_sweep", "%s/skill_sweep_1x12.png" % base, 12, 18.0, false)
			"ally_assassin":
				# ART-SP-45: 影襲背刺（12f @ 20fps，取代舊 6 幀 skill_ambush）
				_add_strip(sf, &"skill_ambush", "%s/skill_ambush_1x12.png" % base, 12, 20.0, false)
				# ART-SP-43 / ART-SP-44: 素材入庫註冊，待刺客重做玩法實作
				_add_strip(sf, &"skill_twin_slash", "%s/skill_twin_slash_1x10.png" % base, 10, 22.0, false)
				_add_strip(sf, &"skill_cross_slash", "%s/skill_cross_slash_1x12.png" % base, 12, 20.0, false)
			"ally_holy_mage":
				# ART-SP-57: 聖焰光束引導（15f @ 14fps，中段 f5-10 循環由 _tick_holy_flame_beam 控制）
				_add_strip(sf, &"skill_beam_cast", "%s/skill_beam_cast_1x15.png" % base, 15, 14.0, false)
			"enemy_lancer":
				# ART-SP-87: 貫穿尖刺（12f @ 18fps，取代舊 6 幀 skill_stab_spike_burst）
				_add_strip(sf, &"skill_stab_spike_burst", "%s/skill_stab_spike_burst_1x12.png" % base, 12, 18.0, false)
				# ART-SP-88: 素材入庫註冊，待腐化刺兵 M3 玩法實作
				_add_strip(sf, &"skill_ground_spikes", "%s/skill_ground_spikes_1x12.png" % base, 12, 16.0, false)
		_cache[resolved] = sf
		return sf

	if resolved == "boss_stone_slime":
		var bbase: String = "res://assets/units/boss_stone_slime"
		_add_strip(sf, &"p1_idle", "%s/p1_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p1_walk", "%s/p1_walk.png" % bbase, 8, 9.0, true)
		_add_strip(sf, &"p1_hit", "%s/p1_hit.png" % bbase, 3, 12.0, false)
		_add_strip(sf, &"p1_slam", "%s/p1_slam.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_throw", "%s/p1_throw.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_leap", "%s/p1_leap.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p1_roar", "%s/p1_roar.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"phase2_shatter", "%s/phase2_shatter.png" % bbase, 6, 9.0, false)
		_add_strip(sf, &"p2_idle", "%s/p2_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p2_walk", "%s/p2_walk.png" % bbase, 8, 10.0, true)
		_add_strip(sf, &"p2_hit", "%s/p2_hit.png" % bbase, 3, 12.0, false)
		_add_strip(sf, &"p2_slime_spray", "%s/p2_slime_spray.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p2_devour", "%s/p2_devour.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"p2_attack", "%s/p2_attack.png" % bbase, 6, 11.0, false)
		_add_strip(sf, &"p2_slam", "%s/p2_slam.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p2_throw", "%s/p2_throw.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p2_leap", "%s/p2_leap.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"p2_roar", "%s/p2_roar.png" % bbase, 6, 10.0, false)
		_add_strip(sf, &"die", "%s/die.png" % bbase, 6, 8.0, false)
		# 相容別名：供通用呼叫 fallback
		_add_strip(sf, &"idle", "%s/p1_idle.png" % bbase, 6, 8.0, true)
		_add_strip(sf, &"run", "%s/p1_walk.png" % bbase, 8, 9.0, true)
		_add_strip(sf, &"attack", "%s/p1_slam.png" % bbase, 6, 10.0, false)
		_cache[resolved] = sf
		return sf

	_cache[resolved] = sf
	return sf


## 第九章正式名稱 alias 表：[名稱, 檔名, 總幀數, 起幀, 迄幀, fps, loop]
## 已存在於寬幅圖組的名稱不覆蓋（避免蓋掉正式專屬動作）
const HERO_CH9_ALIASES: Array = [
	# #0 武士刀
	["katana_iai_charge", "hero_katana_skill_shuttle_slash_1x6.png", 6, 1, 2, 6.0, true],    # E 飛梭斬蓄力：低姿蓄力 2-3 格循環
	["katana_iai_slash", "hero_katana_skill_iai_1x6.png", 6, 0, 5, 12.0, false],             # R 居合拔刀：整條
	# #1 權杖+盾
	["scepter_light", "hero_scepter_attack_1x6.png", 6, 0, 5, 9.0, false],                   # LMB 輕擊
	["scepter_holy_sweep", "hero_scepter_attack2_1x6.png", 6, 0, 5, 9.0, false],             # 聖光橫掃
	["scepter_war_cry", "hero_scepter_skill_judgment_1x6.png", 6, 0, 3, 10.0, false],        # Q 號令突擊：舉杖高舉段
	["scepter_prayer", "hero_scepter_skill_judgment_1x6.png", 6, 2, 3, 6.0, true],           # R 引導：高舉引導 3-4 格循環
	["scepter_shockwave", "hero_scepter_skill_judgment_1x6.png", 6, 3, 5, 10.0, false],      # R 審判落地：第 5 格砸地
	# #2 長矛
	["spear_light", "hero_spear_attack_1x8.png", 8, 0, 7, 10.0, false],                      # 華爾滋第 1 拍快刺
	["spear_butt_sweep", "hero_spear_attack2_1x6.png", 6, 0, 5, 9.5, false],                 # 第 2 拍半月橫掃／RMB 柄擊
	["spear_finale", "hero_spear_attack3_1x8.png", 8, 0, 7, 9.5, false],                     # 第 3 拍超長貫穿突
	["spear_double_thrust", "hero_spear_skill_waltz_1x6.png", 6, 0, 5, 11.0, false],         # Q 連刺
	["spear_waltz_retreat", "hero_spear_recover_to_idle_1x3.png", 3, 0, 2, 9.0, false],      # 華爾滋撤步
	# #3 十字弓
	["xbow_pierce_shot", "hero_crossbow_attack_1x6.png", 6, 0, 5, 10.0, false],              # 貫穿彈／瞄準
	["xbow_roll_reload", "hero_dodge_1x6.png", 6, 0, 5, 12.0, false],                        # 翻滾補彈
	["xbow_switch_flame", "hero_crossbow_skill_reload_1x6.png", 6, 0, 2, 12.0, false],       # 切火藥瓶
	["xbow_switch_frost", "hero_crossbow_skill_reload_1x6.png", 6, 0, 2, 12.0, false],       # 切冰藥瓶
	["xbow_throw_potion", "hero_crossbow_skill_potion_throw_1x6.png", 6, 0, 5, 12.0, false], # RMB 拋瓶
	# #4 細劍+盾槍
	["rapier_combo", "hero_rapier_attack_1x6.png", 6, 0, 5, 10.5, false],                    # LMB 前刺
	["rapier_parry", "hero_guard_stance_1x4.png", 4, 0, 3, 14.0, false],                     # RMB 精準招架
	["rapier_gun_blast", "hero_rapier_skill_snap_1x6.png", 6, 0, 5, 12.0, false],            # E 響指
	# RTS 預留（本版不實裝魔法效果，僅確保名稱存在）
	["rts_command", "hero_guard_stance_1x4.png", 4, 0, 3, 10.0, false],
	["magic_1", "hero_guard_stance_1x4.png", 4, 0, 3, 10.0, false],
	["magic_2", "hero_guard_stance_1x4.png", 4, 0, 3, 10.0, false],
	["magic_3", "hero_guard_stance_1x4.png", 4, 0, 3, 10.0, false],
]


static func _add_chapter9_aliases(sf: SpriteFrames, base: String) -> void:
	for e in HERO_CH9_ALIASES:
		var n := StringName(str(e[0]))
		if sf.has_animation(n):
			continue
		_add_strip_range(sf, n, "%s/%s" % [base, str(e[1])], int(e[2]), int(e[3]), int(e[4]), float(e[5]), bool(e[6]))


## 只切出橫條中 [first, last]（0-based，含）的幀
static func _add_strip_range(
	sf: SpriteFrames,
	anim_name: StringName,
	tex_path: String,
	frame_count: int,
	first: int,
	last: int,
	fps: float,
	loop: bool
) -> void:
	if not ResourceLoader.exists(tex_path):
		push_warning("[HeroWide] alias 來源缺檔：%s → %s" % [anim_name, tex_path])
		return
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null or frame_count <= 0:
		return
	var a: int = clampi(first, 0, frame_count - 1)
	var b: int = clampi(last, a, frame_count - 1)
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	var fw: float = float(tex.get_width()) / float(frame_count)
	var fh: float = float(tex.get_height())
	for i in range(a, b + 1):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(fw * float(i), 0.0, fw, fh)
		sf.add_frame(anim_name, atlas)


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
	if sf.has_animation(anim_name):
		sf.remove_animation(anim_name)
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


static func _add_strip_timed(
	sf: SpriteFrames,
	anim_name: StringName,
	tex_path: String,
	frame_count: int,
	frame_durations: PackedFloat32Array,
	loop: bool
) -> void:
	if not ResourceLoader.exists(tex_path) or frame_count <= 0:
		return
	var tex: Texture2D = load(tex_path) as Texture2D
	if tex == null:
		return
	if sf.has_animation(anim_name):
		sf.remove_animation(anim_name)
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, 1.0)
	sf.set_animation_loop(anim_name, loop)
	var fw: float = float(tex.get_width()) / float(frame_count)
	var fh: float = float(tex.get_height())
	for i in range(frame_count):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(fw * float(i), 0.0, fw, fh)
		var dur: float = frame_durations[i] if i < frame_durations.size() else 0.06
		sf.add_frame(anim_name, atlas, maxf(0.01, dur))
