class_name StunComponent
extends Node
## 暈眩累積元件（對齊企劃書 4.2 / 7.2 節）
## - 門檻 = 35% Max HP（英雄 300 HP → 105 點）。
## - 僅 is_direct_hit = true 累積暈眩：ΔStun = 減傷後實際承受傷害 × stun_multiplier。
## - 超過 5.0 秒未受直擊後，每秒衰減 5% Max HP（計時器自動跟隨 Engine.time_scale）。

signal stun_changed(current_stun: float, max_stun: float)
signal stun_triggered(duration: float)

@export var max_hp_ref: float = 300.0
@export var threshold_ratio: float = 0.35
@export var decay_delay: float = 5.0
@export var decay_rate_ratio: float = 0.05
@export var stun_duration: float = 4.0       # 一般單位 4.0s；主角於 hero_controller 設為 2.0s

var current_stun: float = 0.0
var time_since_last_direct_hit: float = 0.0
var is_currently_stunned: bool = false


func configure(p_max_hp: float, p_stun_duration: float) -> void:
	max_hp_ref = p_max_hp
	stun_duration = p_stun_duration
	current_stun = 0.0
	time_since_last_direct_hit = 0.0
	is_currently_stunned = false
	stun_changed.emit(current_stun, get_threshold())


## 即時隨血量倍率調節棒同步更新 35% Max HP 暈眩門檻（保留目前暈眩進度比例）
func update_max_hp(new_max_hp: float) -> void:
	var old_thresh: float = get_threshold()
	var ratio: float = (current_stun / old_thresh) if old_thresh > 0.0 else 0.0
	max_hp_ref = maxf(1.0, new_max_hp)
	current_stun = clampf(get_threshold() * ratio, 0.0, get_threshold())
	stun_changed.emit(current_stun, get_threshold())


func get_threshold() -> float:
	return max_hp_ref * threshold_ratio


func get_decay_countdown() -> float:
	if current_stun <= 0.0 or is_currently_stunned:
		return 0.0
	return maxf(0.0, decay_delay - time_since_last_direct_hit)


func _process(delta: float) -> void:
	if current_stun <= 0.0 or is_currently_stunned:
		return
	time_since_last_direct_hit += delta
	if time_since_last_direct_hit >= decay_delay:
		var decay_per_sec: float = max_hp_ref * decay_rate_ratio
		current_stun = maxf(0.0, current_stun - decay_per_sec * delta)
		stun_changed.emit(current_stun, get_threshold())


## 嘗試依實際承受傷害累積暈眩；達標時觸發暈眩並回傳 true
func add_stun_from_damage(
	actual_damage: float,
	stun_multiplier: float,
	is_direct_hit: bool,
	target_invincible: bool = false,
	force_allow: bool = false
) -> bool:
	if (not is_direct_hit and not force_allow) or target_invincible or is_currently_stunned:
		return false
	if actual_damage <= 0.0 or stun_multiplier <= 0.0:
		return false

	time_since_last_direct_hit = 0.0
	var threshold: float = get_threshold()
	current_stun = minf(threshold, current_stun + actual_damage * stun_multiplier)
	stun_changed.emit(current_stun, threshold)

	if current_stun >= threshold:
		current_stun = 0.0
		is_currently_stunned = true
		stun_changed.emit(current_stun, threshold)
		stun_triggered.emit(stun_duration)
		return true
	return false


func set_stun_active(active: bool) -> void:
	is_currently_stunned = active


func reset() -> void:
	current_stun = 0.0
	time_since_last_direct_hit = 0.0
	is_currently_stunned = false
	stun_changed.emit(current_stun, get_threshold())
