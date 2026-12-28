class_name WeaponData
extends Resource
## 五大武器參數資源檔（對齊企劃書第五章 v4 技能化規格）
## 所有距離、倍率、暈眩倍率、技能冷卻、耐力消耗、動作時長與共鳴回饋皆以 @export var 公開。

@export var weapon_id: int = 0
@export var weapon_name: String = ""
@export var light_stamina_cost: float = 7.5
@export var heavy_stamina_cost: float = 15.0
@export var primary_range: float = 2.4
@export var secondary_range: float = 0.0

## v4 技能化規格（鍵位索引："rmb" / "q" / "e" / "r" / "light"）
@export var skill_names: Dictionary = {}
@export var skill_cooldowns: Dictionary = {}
@export var skill_stamina_costs: Dictionary = {}
@export var attack_durations: Dictionary = {}

@export var move_multipliers: Dictionary = {}
@export var stun_multipliers: Dictionary = {}
@export var resonance_gains: Dictionary = {}
@export var extra_params: Dictionary = {}


func get_skill_name(slot: String, default_val: String = "") -> String:
	return str(skill_names.get(slot, default_val))


func get_skill_cd(slot: String, default_val: float = 0.0) -> float:
	return float(skill_cooldowns.get(slot, default_val))


func get_skill_stamina(slot: String, default_val: float = -1.0) -> float:
	if skill_stamina_costs.has(slot):
		return float(skill_stamina_costs[slot])
	if default_val >= 0.0:
		return default_val
	return light_stamina_cost if slot == "light" else heavy_stamina_cost


func get_duration(key: String, default_val: float = 0.45) -> float:
	return float(attack_durations.get(key, default_val))


func get_move_mult(key: String, default_val: float = 1.0) -> float:
	return float(move_multipliers.get(key, default_val))


func get_stun_mult(key: String, default_val: float = 1.0) -> float:
	return float(stun_multipliers.get(key, default_val))


func get_resonance_gain(key: String, default_val: float = 0.0) -> float:
	return float(resonance_gains.get(key, default_val))


func get_param(key: String, default_val: float = 0.0) -> float:
	return float(extra_params.get(key, default_val))
