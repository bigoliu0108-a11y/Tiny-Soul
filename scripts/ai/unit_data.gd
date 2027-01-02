class_name UnitData
extends Resource
## 全陣營 12 種 AI 單位資料資源（對齊企劃書 6.1 / 6.2 / 9.1 B 節）

@export var unit_id: String = ""
@export var display_name: String = ""
@export var faction: String = "ally"            # "ally" / "enemy"
@export var formation_row: String = "front"     # "front" / "mid" / "back"
@export var is_boss: bool = false
@export var is_tank: bool = false
@export var is_flanker: bool = false
@export var is_caster: bool = false

## 基礎屬性（對齊企劃書 4.1 / 6.1 節換算數值）
@export var max_hp: float = 120.0
@export var base_damage: float = 15.0
@export var move_speed: float = 3.5
@export var collision_radius: float = 0.35
@export var collision_height: float = 1.5
## 物理碰撞等級：玩家 (4) > 首領 (3) > 特種兵 (2) > 小兵 (1)
@export var collision_tier: int = 1

## AI 戰術參數（企劃書 6.2 節）
@export var aoe_dodge_chance: float = 0.0       # 我方 70/60/40/30/10%，敵方與首領一律 0%
@export var can_evade_or_kite: bool = false     # 敵方全系列固定為 false
@export var kite_range: float = 0.0             # 我方弓兵 3.0m
@export var prefer_backline: bool = false       # 刺客／騎兵優先切後排
@export var detect_range_mult: float = 1.0      # 索敵／突襲切入距離倍率（刺客 = 2.0）
@export var attack_range: float = 1.5
@export var decision_range: float = 0.0           # 獨立決策距離（>0 時供 MH 情境權重 AI 使用，如 ally_shield = 3.5m）
@export var basic_attack_cooldown: float = 1.25
@export var basic_attack_stun_mult: float = 1.0
@export var is_ranged: bool = false

## 視覺模式（企劃書 9.1 B 節：Tiny Swords 3D 精靈圖＋Placeholder 自動降級）
@export var visual_mode: String = "placeholder" # "blue_warrior" / "blue_lancer" / "blue_archer" / "red_warrior" / "placeholder"
@export var placeholder_style: String = "capsule"
@export var placeholder_color: Color = Color(0.25, 0.55, 0.95, 1.0)

## 技能倍率與冷卻（宣告於資源檔，便於後續平衡調校）
@export var skills: Dictionary = {}


func get_skill_float(skill_name: String, key: String, default_val: float = 0.0) -> float:
	if not skills.has(skill_name):
		return default_val
	var d: Dictionary = skills[skill_name]
	return float(d.get(key, default_val))
