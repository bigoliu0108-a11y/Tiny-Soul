class_name WeaponData
extends Resource
## 五大武器參數資源檔（對齊企劃書第五章，所有距離、倍率、暈眩倍率與共鳴回饋皆以 @export var 公開）

@export var weapon_id: int = 0
@export var weapon_name: String = ""
@export var light_stamina_cost: float = 15.0
@export var heavy_stamina_cost: float = 30.0
@export var primary_range: float = 2.4
@export var secondary_range: float = 0.0
@export var move_multipliers: Dictionary = {}
@export var stun_multipliers: Dictionary = {}
@export var resonance_gains: Dictionary = {}
@export var extra_params: Dictionary = {}


func get_move_mult(key: String, default_val: float = 1.0) -> float:
	return float(move_multipliers.get(key, default_val))


func get_stun_mult(key: String, default_val: float = 1.0) -> float:
	return float(stun_multipliers.get(key, default_val))


func get_resonance_gain(key: String, default_val: float = 0.0) -> float:
	return float(resonance_gains.get(key, default_val))


func get_param(key: String, default_val: float = 0.0) -> float:
	return float(extra_params.get(key, default_val))
