class_name WeaponCrossbow
extends WeaponBase
## #3 十字弓 — v4 FPS 雙彈種、長按瞄準引爆（方案 1）、點/長按切藥瓶（方案 B）與單毒脆化瞬爆（方案 A）
## - 左鍵點按（<= 0.25s，0.5s 間隔）：一般快射（不觸發鍊金引爆，純吃子彈傷害；穿甲彈 5 發 / 霰彈 2 發播 xbow_shotgun_blast）
## - 左鍵長按（> 0.25s）：進入瞄準蓄力（移速 65%、顯示收束細瞄準線，可隨時 Space 翻滾取消不扣彈）→ 放開射出「引爆彈」專職引爆火/毒/冰 Debuff
## - 翻滾（Space）0.25s～0.50s 戰術裝填：固定補充 貫穿彈 +2 / 霰彈 +1（不再補滿整匣），+5 共鳴
## - 取消背景自動填充：彈匣打空或手動補滿須透過可見的 2.0s xbow_reload（loop=true，移速 50%，可閃避/Q/E/右鍵中斷）
## - 右鍵：瞬發拋投藥瓶（火 / 毒 / 冰 各自獨立 4.0s CD、無地板池）；火↔毒丟出後自動互切，冰丟出後自動彈回 last_main_potion
## - Q / E：穿甲彈(5) / 霰彈(2) 共用 1.0s 切彈 CD（已在該彈種不觸發）
## - R（A+B 整合）：點按（<= 0.2s）火 ↔ 毒對切（在冰狀態點按立即退回 last_main_potion）；長按（> 0.2s）記憶 last_main_potion 並秒切至「冰」
## - 單獨「毒」引爆（方案 A）：立即結算剩餘毒傷（DoT 瞬爆）＋ 附加 4.0s 脆化（brittle +15% 易傷）並清除毒狀態

enum AmmoType {
	PIERCE = 0,
	SHOTGUN = 1,
}

enum AlchemyType {
	POISON = 0,
	FROST = 1,
	FLAME = 2,
}

const AMMO_NAMES: Array[String] = ["貫穿彈", "霰彈"]
const ALCHEMY_NAMES: Array[String] = ["毒藥劑", "寒冰藥劑", "火焰藥劑"]
const ALCHEMY_SHORT: Array[String] = ["毒", "冰", "火"]
const ALCHEMY_COLORS: Array[Color] = [
	Color(0.65, 0.30, 0.95, 0.72),
	Color(0.35, 0.85, 1.00, 0.72),
	Color(1.00, 0.45, 0.18, 0.72),
]

## 霰彈白名單擴散 Debuff（嚴禁擴散 stun / brittle / alchemy_vulnerable / freeze / slow_40）
const SHOTGUN_SPREAD_WHITELIST: Array[String] = [
	"poison",
	"poison_weaken",
	"chill",
	"burn",
]

## 雙彈種與三藥瓶獨立冷卻狀態（取消背景自動填充，須以可見 xbow_reload 或翻滾 +2/+1 補彈）
var current_ammo_type: AmmoType = AmmoType.PIERCE
var pierce_ammo: int = 5
var shotgun_ammo: int = 2
var current_alchemy: AlchemyType = AlchemyType.FLAME
var last_main_potion: String = "fire"           # "fire" / "poison"（火↔毒自動互切與冰霜彈回基準）
var vial_cooldowns: Dictionary = {
	AlchemyType.FLAME: 0.0,
	AlchemyType.POISON: 0.0,
	AlchemyType.FROST: 0.0,
}

## 計時器與輸入分流（全部乘算 Engine.time_scale）
var fire_interval_timer: float = 0.0
var is_manual_reloading: bool = false
var manual_reload_elapsed: float = 0.0
var _auto_reload_pending: bool = false
var _roll_reload_used_this_dodge: bool = false
var _roll_reload_pierce_empowered: bool = false  # 翻滾裝填後第一發貫穿彈 +20% 傷害

## 左鍵點按快射 vs 長按瞄準引爆（> 0.25s 進瞄準）
var _lmb_holding: bool = false
var _lmb_hold_time: float = 0.0
var is_aiming_detonator: bool = false
var _aim_elapsed: float = 0.0
var _aim_sight_root: Node3D = null
var _aim_line_left: MeshInstance3D = null
var _aim_line_right: MeshInstance3D = null
var _aim_line_center: MeshInstance3D = null

## R 鍵點按（火↔毒）vs 長按（> 0.2s 秒切冰）
var _r_holding: bool = false
var _r_hold_time: float = 0.0
var _r_long_triggered: bool = false

## 場上進行中之拋投藥瓶、毒火餘燼（僅瘴氣爆燃 2.5s 殘留）與貫穿弩箭
var _active_flasks: Array[Dictionary] = []
var _active_embers: Array[Dictionary] = []
var _active_bolts: Array[Dictionary] = []


func setup(p_hero: CharacterBody3D, p_data: WeaponData) -> void:
	super.setup(p_hero, p_data)
	pierce_ammo = get_pierce_mag_max()
	shotgun_ammo = get_shotgun_mag_max()


func get_pierce_mag_max() -> int:
	return maxi(1, int(data.get_param("pierce_mag_max", 5.0))) if data != null else 5


func get_shotgun_mag_max() -> int:
	return maxi(1, int(data.get_param("shotgun_mag_max", 2.0))) if data != null else 2


func get_current_ammo() -> int:
	return pierce_ammo if current_ammo_type == AmmoType.PIERCE else shotgun_ammo


func get_current_ammo_max() -> int:
	return get_pierce_mag_max() if current_ammo_type == AmmoType.PIERCE else get_shotgun_mag_max()


func _set_current_ammo(val: int) -> void:
	if current_ammo_type == AmmoType.PIERCE:
		pierce_ammo = clampi(val, 0, get_pierce_mag_max())
	else:
		shotgun_ammo = clampi(val, 0, get_shotgun_mag_max())


func on_equip() -> void:
	super.on_equip()
	emit_hud_telemetry()


func on_unequip() -> void:
	_cancel_aiming_detonator()
	_cancel_manual_reload()
	_r_holding = false
	_r_hold_time = 0.0
	_r_long_triggered = false
	super.on_unequip()


func on_rts_mode_entered() -> void:
	# 切入 RTS 時安全取消瞄準蓄力（不扣彈）
	_cancel_aiming_detonator()
	_r_holding = false
	_r_hold_time = 0.0
	_r_long_triggered = false


func get_vial_cd_max() -> float:
	return data.get_param("vial_cooldown", 4.0) if data != null else 4.0


func get_vial_cd_remaining(vial_type: AlchemyType) -> float:
	if is_instance_valid(hero) and hero.get("debug_no_cooldown") == true:
		return 0.0
	return float(vial_cooldowns.get(vial_type, 0.0))


func is_vial_on_cooldown(vial_type: AlchemyType) -> bool:
	return get_vial_cd_remaining(vial_type) > 0.001


func _alchemy_from_main_name(main_name: String) -> AlchemyType:
	return AlchemyType.POISON if main_name == "poison" else AlchemyType.FLAME


func _sync_rmb_slot_cooldown() -> void:
	skill_cooldowns_max["rmb"] = get_vial_cd_max()
	skill_cooldowns_remaining["rmb"] = get_vial_cd_remaining(current_alchemy)


func _tick_vial_cooldowns(delta: float) -> void:
	var no_cd: bool = is_instance_valid(hero) and hero.get("debug_no_cooldown") == true
	for k in [AlchemyType.FLAME, AlchemyType.POISON, AlchemyType.FROST]:
		var rem: float = float(vial_cooldowns.get(k, 0.0))
		if no_cd:
			vial_cooldowns[k] = 0.0
		elif rem > 0.0:
			vial_cooldowns[k] = maxf(0.0, rem - delta)
	_sync_rmb_slot_cooldown()


func tick_background(delta: float) -> void:
	super.tick_background(delta)
	_tick_vial_cooldowns(delta)


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	pierce_ammo = get_pierce_mag_max()
	shotgun_ammo = get_shotgun_mag_max()
	fire_interval_timer = 0.0
	vial_cooldowns[AlchemyType.FLAME] = 0.0
	vial_cooldowns[AlchemyType.POISON] = 0.0
	vial_cooldowns[AlchemyType.FROST] = 0.0
	_roll_reload_pierce_empowered = false
	_sync_rmb_slot_cooldown()
	_cancel_aiming_detonator()
	_cancel_manual_reload()
	_clear_active_projectiles()
	emit_hud_telemetry()


func fill_weapon_resource() -> void:
	pierce_ammo = get_pierce_mag_max()
	shotgun_ammo = get_shotgun_mag_max()
	fire_interval_timer = 0.0
	_cancel_aiming_detonator()
	_cancel_manual_reload()
	emit_hud_telemetry()


func _reset_transient_state() -> void:
	super._reset_transient_state()
	is_manual_reloading = false
	manual_reload_elapsed = 0.0
	_auto_reload_pending = false
	_roll_reload_pierce_empowered = false
	_lmb_holding = false
	_lmb_hold_time = 0.0
	is_aiming_detonator = false
	_aim_elapsed = 0.0
	_clear_aim_sight()


func on_dodge_started() -> void:
	_cancel_aiming_detonator()
	_cancel_manual_reload()
	super.on_dodge_started()
	_roll_reload_used_this_dodge = false


## 翻滾（Space）0.25s～0.50s 快速裝填：固定補充 貫穿彈 +2 / 霰彈 +1（不再補滿整匣），+5 共鳴
func on_dodge_frame(dodge_elapsed: float) -> void:
	if _roll_reload_used_this_dodge:
		return
	if get_current_ammo() >= get_current_ammo_max():
		return
	var min_t: float = data.get_param("roll_reload_min", 0.25)
	var max_t: float = data.get_param("roll_reload_max", 0.50)
	if dodge_elapsed >= min_t and dodge_elapsed <= max_t and Input.is_action_just_pressed("attack_light"):
		_trigger_roll_reload()


func _trigger_roll_reload() -> void:
	_roll_reload_used_this_dodge = true
	_cancel_manual_reload()
	var add_amt: int = (
		int(data.get_param("roll_reload_pierce_add", 2.0))
		if current_ammo_type == AmmoType.PIERCE
		else int(data.get_param("roll_reload_shotgun_add", 1.0))
	)
	var before: int = get_current_ammo()
	_set_current_ammo(before + add_amt)
	var added_real: int = get_current_ammo() - before
	fire_interval_timer = 0.0
	_roll_reload_pierce_empowered = true
	hero.call("add_resonance", data.get_resonance_gain("roll_reload", 5.0))
	if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
		hero.call("play_weapon_animation", &"xbow_roll_reload")
	CombatJuice.trigger_perfect_mechanic("PERFECT_RELOAD", hero.global_position + Vector3(0.0, 1.25, 0.0), hero, null)
	GameEvents.counter_triggered.emit(
		"翻滾補彈 +%d (%d/%d) [下發貫穿+20%%]" % [added_real, get_current_ammo(), get_current_ammo_max()],
		hero.global_position + Vector3(0.0, 2.2, 0.0)
	)
	emit_hud_telemetry()


func can_cancel_for_dodge() -> bool:
	if super.can_cancel_for_dodge():
		return true
	# 瞄準蓄力、換彈中與射擊後搖皆可隨時 Space 翻滾取消
	return is_aiming_detonator or is_manual_reloading or current_move_id in ["pierce_shot", "shotgun_blast", "detonator_shot"]


func can_cancel_for_skill_or_dodge() -> bool:
	if super.can_cancel_for_skill_or_dodge():
		return true
	return is_aiming_detonator or is_manual_reloading or current_move_id in ["pierce_shot", "shotgun_blast", "detonator_shot"]


func is_action_blocking_movement() -> bool:
	if is_aiming_detonator or is_manual_reloading or current_move_id in ["manual_reload", "aim_detonator"]:
		return false
	return is_busy


func get_move_speed_multiplier() -> float:
	if is_manual_reloading or current_move_id == "manual_reload":
		return data.get_param("reload_move_speed_mult", 0.50)
	if is_aiming_detonator or current_move_id == "aim_detonator":
		return data.get_param("aim_move_speed_mult", 0.65)
	return 1.0


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. R 鍵（方案 B）：點按（<= 0.2s）火 ↔ 毒 雙向對切；長按（> 0.2s）秒切至「冰」
	if bool(inp["r_just"]):
		_r_holding = true
		_r_hold_time = 0.0
		_r_long_triggered = false
	if _r_holding and not bool(inp["r_held"]):
		if not _r_long_triggered:
			_toggle_fire_poison()
		_r_holding = false
		_r_hold_time = 0.0
		_r_long_triggered = false

	# 2. Q / E 鍵：雙彈種切換（共用 1.0s CD；已在該彈種不觸發；可中斷換彈或瞄準）
	if bool(inp["q_just"]):
		_try_switch_ammo(AmmoType.PIERCE)
		return
	if bool(inp["e_just"]):
		_try_switch_ammo(AmmoType.SHOTGUN)
		return

	# 3. 右鍵：瞬發拋投藥瓶（火/毒/冰各自獨立 4.0s CD，無地板池；可中斷換彈、瞄準或射擊後搖）
	if bool(inp["rmb_just"]):
		if not is_vial_on_cooldown(current_alchemy) and can_cancel_for_skill_or_dodge():
			_start_throw_potion()
		return

	# 4. 左鍵（方案 1）：點按（<= 0.25s）一般快射（不引爆）；長按（> 0.25s）瞄準蓄力 → 放開射出「引爆彈」
	# 瞄準引爆優先消耗貫穿彈（若當前在霰彈且彈數為 0，只要貫穿彈 > 0 仍可長按直接切貫穿進入瞄準蓄力）
	if is_aiming_detonator:
		if not bool(inp["light_held"]):
			_release_detonator_shot()
		return

	if _lmb_holding:
		if not bool(inp["light_held"]):
			_lmb_holding = false
			_lmb_hold_time = 0.0
			if not is_manual_reloading and not is_busy and fire_interval_timer <= 0.0:
				_fire_quick_shot()
		return

	if bool(inp["light_just"]):
		var has_any_ammo: bool = (pierce_ammo > 0) or (shotgun_ammo > 0)
		if is_manual_reloading:
			# 正在換彈（例如霰彈 0/2 自動裝填中）時，若貫穿彈仍有彈藥，允許按住左鍵於 >0.25s 轉入瞄準引爆
			if pierce_ammo > 0:
				_lmb_holding = true
				_lmb_hold_time = 0.0
			return
		if is_busy:
			return
		if not has_any_ammo:
			_start_manual_reload()
			return
		_lmb_holding = true
		_lmb_hold_time = 0.0


## R 點按（<= 0.2s）：在冰狀態下立即退回 last_main_potion；否則執行火 ↔ 毒雙向對切
func _toggle_fire_poison() -> void:
	if current_alchemy == AlchemyType.FROST:
		current_alchemy = _alchemy_from_main_name(last_main_potion)
	elif current_alchemy == AlchemyType.FLAME:
		current_alchemy = AlchemyType.POISON
		last_main_potion = "poison"
	else:
		current_alchemy = AlchemyType.FLAME
		last_main_potion = "fire"
	_sync_rmb_slot_cooldown()
	_play_alchemy_switch_feedback()


## R 長按（> 0.2s）：先記憶當前火/毒狀態 last_main_potion，再秒切至「寒冰藥劑」
func _switch_to_ice_vial() -> void:
	if current_alchemy == AlchemyType.FLAME:
		last_main_potion = "fire"
	elif current_alchemy == AlchemyType.POISON:
		last_main_potion = "poison"
	current_alchemy = AlchemyType.FROST
	_sync_rmb_slot_cooldown()
	_play_alchemy_switch_feedback()


func _play_alchemy_switch_feedback() -> void:
	if not is_busy and not is_aiming_detonator:
		var anim: StringName = &"xbow_switch_frost" if current_alchemy == AlchemyType.FROST else &"xbow_switch_flame"
		if is_instance_valid(hero) and hero.has_method("play_weapon_animation"):
			hero.call("play_weapon_animation", anim)
	if is_instance_valid(hero):
		GameEvents.counter_triggered.emit("藥瓶：%s" % ALCHEMY_NAMES[int(current_alchemy)], hero.global_position + Vector3(0.0, 2.15, 0.0))
		var sw_tex: String = "res://assets/vfx/gapfill/vfx_potion_fly_fire_1x4.png"
		if current_alchemy == AlchemyType.FROST:
			sw_tex = "res://assets/vfx/gapfill/vfx_potion_fly_frost_1x4.png"
		elif current_alchemy == AlchemyType.POISON:
			sw_tex = "res://assets/vfx/gapfill/vfx_potion_fly_poison_1x4.png"
		CombatJuice.spawn_sprite_vfx(sw_tex, hero.global_position + Vector3(0.0, 1.35, 0.0), 4, 16.0, 0.0065, Vector3.RIGHT, hero.get_parent())
	emit_hud_telemetry()


func _try_switch_ammo(target_type: AmmoType) -> bool:
	if current_ammo_type == target_type:
		return false
	if is_skill_on_cooldown("q") or is_skill_on_cooldown("e"):
		return false

	_cancel_aiming_detonator()
	if is_manual_reloading:
		_cancel_manual_reload()
	elif is_busy and current_move_id in ["pierce_shot", "shotgun_blast", "detonator_shot"]:
		cancel_current_action_for_override()

	current_ammo_type = target_type
	_auto_reload_pending = false
	var switch_cd: float = data.get_param("ammo_switch_cd", 1.0)
	start_cooldown("q", switch_cd)
	start_cooldown("e", switch_cd)
	if is_instance_valid(hero):
		GameEvents.counter_triggered.emit("切彈：%s (%d/%d)" % [AMMO_NAMES[int(current_ammo_type)], get_current_ammo(), get_current_ammo_max()], hero.global_position + Vector3(0.0, 2.15, 0.0))
	emit_hud_telemetry()
	return true


func _start_throw_potion() -> void:
	if is_vial_on_cooldown(current_alchemy):
		return
	_cancel_aiming_detonator()
	if is_manual_reloading:
		_cancel_manual_reload()
	elif is_busy:
		cancel_current_action_for_override()

	var thrown_type: AlchemyType = current_alchemy
	var no_cd: bool = is_instance_valid(hero) and hero.get("debug_no_cooldown") == true
	vial_cooldowns[thrown_type] = 0.0 if no_cd else get_vial_cd_max()

	start_action("throw_potion", &"xbow_throw_potion", data.get_duration("throw_potion", 0.36), false, false)
	_spawn_thrown_flask(thrown_type)

	# 丟出後自動切換：火 → 毒（記 poison）、毒 → 火（記 fire）、冰 → 立即彈回 last_main_potion
	if thrown_type == AlchemyType.FLAME:
		current_alchemy = AlchemyType.POISON
		last_main_potion = "poison"
	elif thrown_type == AlchemyType.POISON:
		current_alchemy = AlchemyType.FLAME
		last_main_potion = "fire"
	else:
		current_alchemy = _alchemy_from_main_name(last_main_potion)

	_sync_rmb_slot_cooldown()
	emit_hud_telemetry()


## 左鍵點按快射（不觸發鍊金引爆，純吃子彈傷害）
func _fire_quick_shot() -> void:
	if get_current_ammo() <= 0:
		_start_manual_reload()
		return

	_set_current_ammo(get_current_ammo() - 1)
	fire_interval_timer = data.get_param("fire_interval", 0.50)
	_auto_reload_pending = (get_current_ammo() <= 0)

	if current_ammo_type == AmmoType.PIERCE:
		start_action("pierce_shot", &"xbow_pierce_shot", data.get_duration("pierce_shot", 0.26), false, true)
		_spawn_piercing_bolt(false) # 快射：不觸發鍊金引爆
	else:
		start_action("shotgun_blast", &"xbow_shotgun_blast", data.get_duration("shotgun_blast", 0.30), false, true)
		_fire_shotgun_hitscan()

	emit_hud_telemetry()


## 左鍵長按（> 0.25s）進入瞄準蓄力（優先消耗貫穿彈；霰彈 0/2 時自動切貫穿進入瞄準，Space 隨時取消不扣彈）
func _enter_aiming_detonator() -> void:
	_lmb_holding = false
	_lmb_hold_time = 0.0
	if pierce_ammo <= 0 and shotgun_ammo <= 0:
		_start_manual_reload()
		return

	# 引爆彈優先使用貫穿彈：若當前在霰彈（尤其霰彈 0/2）且貫穿彈 > 0，自動無縫切至貫穿彈
	if pierce_ammo > 0:
		if is_manual_reloading:
			_cancel_manual_reload()
		if current_ammo_type != AmmoType.PIERCE:
			current_ammo_type = AmmoType.PIERCE
			_auto_reload_pending = false
	elif current_ammo_type != AmmoType.SHOTGUN:
		if is_manual_reloading:
			_cancel_manual_reload()
		current_ammo_type = AmmoType.SHOTGUN
		_auto_reload_pending = false

	is_aiming_detonator = true
	_aim_elapsed = 0.0
	start_action("aim_detonator", &"xbow_pierce_shot", 99.0, false, false)
	_ensure_aim_sight()
	_update_aim_sight(0.0)
	emit_hud_telemetry()


func _cancel_aiming_detonator() -> void:
	_lmb_holding = false
	_lmb_hold_time = 0.0
	if is_aiming_detonator or current_move_id == "aim_detonator":
		is_aiming_detonator = false
		_aim_elapsed = 0.0
		_clear_aim_sight()
		if current_move_id == "aim_detonator":
			cancel_current_action_for_override()


## 放開左鍵：射出「引爆彈」，專職引爆敵人身上的火／毒／冰 Debuff（優先消耗貫穿彈）
func _release_detonator_shot() -> void:
	is_aiming_detonator = false
	_aim_elapsed = 0.0
	_clear_aim_sight()
	if current_move_id == "aim_detonator":
		cancel_current_action_for_override()

	var used_pierce: bool = false
	if pierce_ammo > 0:
		current_ammo_type = AmmoType.PIERCE
		pierce_ammo = clampi(pierce_ammo - 1, 0, get_pierce_mag_max())
		used_pierce = true
	elif shotgun_ammo > 0:
		current_ammo_type = AmmoType.SHOTGUN
		shotgun_ammo = clampi(shotgun_ammo - 1, 0, get_shotgun_mag_max())
	else:
		_start_manual_reload()
		return

	fire_interval_timer = data.get_param("fire_interval", 0.50)
	_auto_reload_pending = (pierce_ammo <= 0 and shotgun_ammo <= 0)

	start_action("detonator_shot", &"xbow_pierce_shot", data.get_duration("pierce_shot", 0.26), false, true)
	_spawn_piercing_bolt(true, used_pierce) # 引爆彈：觸發鍊金反應！（消耗貫穿彈時可吃翻滾裝填 +20% 增傷）
	emit_hud_telemetry()


func _start_manual_reload() -> void:
	if is_manual_reloading or get_current_ammo() >= get_current_ammo_max():
		return
	_cancel_aiming_detonator()
	if is_busy:
		cancel_current_action_for_override()
	is_manual_reloading = true
	manual_reload_elapsed = 0.0
	_auto_reload_pending = false
	var reload_dur: float = data.get_param("manual_reload_time", 2.0)
	start_action("manual_reload", &"xbow_reload", reload_dur, false, false)
	emit_hud_telemetry()


func _cancel_manual_reload() -> void:
	if is_manual_reloading or current_move_id == "manual_reload":
		is_manual_reloading = false
		manual_reload_elapsed = 0.0
		_auto_reload_pending = false
		if current_move_id == "manual_reload":
			cancel_current_action_for_override()


func _process(delta: float) -> void:
	_tick_flasks(delta)
	_tick_embers(delta)
	_tick_bolts(delta)


func _tick_weapon(delta: float, _unscaled_dt: float) -> void:
	_tick_vial_cooldowns(delta)
	if fire_interval_timer > 0.0:
		fire_interval_timer = maxf(0.0, fire_interval_timer - delta)

	# R 鍵長按（> 0.2s）秒切至「寒冰藥劑」（乘算 Engine.time_scale）
	if _r_holding and not _r_long_triggered:
		_r_hold_time += delta
		if _r_hold_time > data.get_param("r_hold_ice_threshold", 0.20):
			_r_long_triggered = true
			_switch_to_ice_vial()

	# 左鍵按住超過 0.25s → 轉入瞄準蓄力（準備射出引爆彈；優先使用貫穿彈）
	if _lmb_holding:
		_lmb_hold_time += delta
		if _lmb_hold_time > data.get_param("aim_hold_threshold", 0.25) and fire_interval_timer <= 0.0:
			_enter_aiming_detonator()

	if not is_busy:
		if _auto_reload_pending and get_current_ammo() <= 0 and not _lmb_holding:
			_start_manual_reload()
		return

	if is_aiming_detonator and current_move_id == "aim_detonator":
		_aim_elapsed += delta
		var conv_t: float = maxf(0.05, data.get_param("aim_converge_time", 0.45))
		_update_aim_sight(clampf(_aim_elapsed / conv_t, 0.0, 1.0))
		return

	action_elapsed += delta
	if is_manual_reloading and current_move_id == "manual_reload":
		manual_reload_elapsed = action_elapsed
		if action_elapsed >= action_duration:
			is_manual_reloading = false
			manual_reload_elapsed = 0.0
			_set_current_ammo(get_current_ammo_max())
			finish_action()
			if is_instance_valid(hero):
				GameEvents.counter_triggered.emit("換彈完成! (%d/%d)" % [get_current_ammo(), get_current_ammo_max()], hero.global_position + Vector3(0.0, 2.15, 0.0))
			emit_hud_telemetry()
		return

	if action_elapsed >= action_duration:
		finish_action()
		if _auto_reload_pending and get_current_ammo() <= 0:
			_start_manual_reload()


## === 瞄準蓄力收束細瞄準線（3D 雙線收束為亮金單線）===
func _ensure_aim_sight() -> void:
	if is_instance_valid(_aim_sight_root) or not is_instance_valid(hero) or hero.get_parent() == null:
		return
	_aim_sight_root = Node3D.new()
	_aim_sight_root.name = "CrossbowAimSight"
	_aim_sight_root.add_to_group("arena_transient_fx")
	hero.get_parent().add_child(_aim_sight_root)

	_aim_line_left = _create_sight_bar(Color(1.0, 0.90, 0.45, 0.65), 0.05)
	_aim_line_right = _create_sight_bar(Color(1.0, 0.90, 0.45, 0.65), 0.05)
	_aim_line_center = _create_sight_bar(Color(1.0, 0.98, 0.55, 0.88), 0.08)
	_aim_sight_root.add_child(_aim_line_left)
	_aim_sight_root.add_child(_aim_line_right)
	_aim_sight_root.add_child(_aim_line_center)


func _create_sight_bar(col: Color, width: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.03, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	box.material = mat
	m.mesh = box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _update_aim_sight(converge_ratio: float) -> void:
	if not is_instance_valid(_aim_sight_root) or not is_instance_valid(hero):
		return
	var bolt_len: float = data.get_param("bolt_range", 12.0)
	var dir: Vector3 = get_hero_aim_dir()
	var origin: Vector3 = hero.global_position + Vector3(0.0, 0.92, 0.0)
	var spread_deg: float = lerpf(14.0, 0.6, converge_ratio)

	_position_sight_bar(_aim_line_center, origin, dir, bolt_len)
	_position_sight_bar(_aim_line_left, origin, dir.rotated(Vector3.UP, deg_to_rad(spread_deg)), bolt_len)
	_position_sight_bar(_aim_line_right, origin, dir.rotated(Vector3.UP, deg_to_rad(-spread_deg)), bolt_len)

	if is_instance_valid(_aim_line_center):
		var cmat: StandardMaterial3D = (_aim_line_center.mesh as BoxMesh).material as StandardMaterial3D
		if cmat != null:
			cmat.albedo_color = Color(1.0, 0.88, 0.35, 0.50).lerp(Color(1.0, 0.98, 0.58, 0.96), converge_ratio)


func _position_sight_bar(bar: MeshInstance3D, origin: Vector3, dir: Vector3, length: float) -> void:
	if not is_instance_valid(bar):
		return
	bar.global_position = origin + dir * (length * 0.5)
	bar.look_at(origin + dir * length, Vector3.UP)
	bar.scale = Vector3(1.0, 1.0, length)


func _clear_aim_sight() -> void:
	if is_instance_valid(_aim_sight_root):
		_aim_sight_root.queue_free()
	_aim_sight_root = null
	_aim_line_left = null
	_aim_line_right = null
	_aim_line_center = null


## === 右鍵瞬發拋投藥瓶（CD 2.0s，上限 8.0m，0.45s 拋物線，無地板殘留池）===
func _spawn_thrown_flask(alchemy: AlchemyType) -> void:
	var start_pos: Vector3 = hero.global_position + Vector3(0.0, 1.0, 0.0)
	var target_pt: Vector3 = hero.get("aim_world_point") as Vector3
	var delta_xz := Vector3(target_pt.x - hero.global_position.x, 0.0, target_pt.z - hero.global_position.z)
	var max_d: float = data.get_param("throw_max_dist", 8.0)
	if delta_xz.length() > max_d:
		delta_xz = delta_xz.normalized() * max_d
	var end_pos := Vector3(hero.global_position.x + delta_xz.x, 0.0, hero.global_position.z + delta_xz.z)
	end_pos.x = clampf(end_pos.x, -ArenaManager.ARENA_HALF_EXTENT + 0.5, ArenaManager.ARENA_HALF_EXTENT - 0.5)
	end_pos.z = clampf(end_pos.z, -ArenaManager.ARENA_HALF_EXTENT + 0.5, ArenaManager.ARENA_HALF_EXTENT - 0.5)

	var fly_tex_path: String = "res://assets/vfx/gapfill/vfx_potion_fly_fire_1x4.png"
	if alchemy == AlchemyType.FROST:
		fly_tex_path = "res://assets/vfx/gapfill/vfx_potion_fly_frost_1x4.png"
	elif alchemy == AlchemyType.POISON:
		fly_tex_path = "res://assets/vfx/gapfill/vfx_potion_fly_poison_1x4.png"
	var orb := Sprite3D.new()
	orb.add_to_group("arena_transient_fx")
	var ftex: Texture2D = load(fly_tex_path) as Texture2D
	if ftex != null:
		orb.texture = ftex
		orb.hframes = 4
		orb.vframes = 1
		orb.frame = 0
		orb.pixel_size = 0.0085
		orb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		orb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		orb.shaded = false
		orb.transparent = true
		orb.no_depth_test = true
		orb.render_priority = 42
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(orb)
	orb.global_position = start_pos

	_active_flasks.append({
		"node": orb,
		"start": start_pos,
		"end": end_pos,
		"elapsed": 0.0,
		"duration": data.get_param("throw_flight_time", 0.45),
		"alchemy": alchemy,
	})


func _tick_flasks(delta: float) -> void:
	for i in range(_active_flasks.size() - 1, -1, -1):
		var f: Dictionary = _active_flasks[i]
		f["elapsed"] = float(f["elapsed"]) + delta
		var t: float = clampf(float(f["elapsed"]) / maxf(0.05, float(f["duration"])), 0.0, 1.0)
		var pos: Vector3 = (f["start"] as Vector3).lerp(f["end"] as Vector3, t)
		pos.y += sin(t * PI) * 2.4
		var node: Node3D = f["node"] as Node3D
		if is_instance_valid(node):
			node.global_position = pos
			if node is Sprite3D:
				(node as Sprite3D).frame = int(float(f["elapsed"]) * 14.0) % 4
		if t >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			_on_flask_landed(f["end"] as Vector3, f["alchemy"] as AlchemyType)
			_active_flasks.remove_at(i)


## 砸地瞬發結算（無地板池）：火 / 毒 12.0s、冰 4.0s（隔離 slow_40），同時結算友軍 Buff
func _on_flask_landed(land_pos: Vector3, alchemy: AlchemyType) -> void:
	if not is_instance_valid(hero) or data == null:
		return
	var blast_r: float = data.get_param("vial_blast_radius", 2.4)
	var impact_dmg: float = get_hero_base_attack() * data.get_move_mult("throw_potion", 0.1)
	var fire_dur: float = data.get_param("vial_fire_duration", 12.0)
	var poison_dur: float = data.get_param("vial_poison_duration", 12.0)
	var ice_dur: float = data.get_param("vial_ice_duration", 4.0)

	var burst_tex: String = "res://assets/vfx/gapfill/vfx_potion_burst_fire_1x6.png"
	if alchemy == AlchemyType.FROST:
		burst_tex = "res://assets/vfx/gapfill/vfx_potion_burst_frost_1x6.png"
	elif alchemy == AlchemyType.POISON:
		burst_tex = "res://assets/vfx/gapfill/vfx_potion_burst_poison_1x6.png"
	CombatJuice.spawn_sprite_vfx(burst_tex, land_pos + Vector3(0.0, 0.75, 0.0), 6, 18.0, 0.014, Vector3.RIGHT, hero.get_parent())

	# 1. 對敵軍：0.1x 輕傷＋火/毒 12.0s 或 冰 4.0s（不污染長矛 slow_40）
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - land_pos.x, e.global_position.z - land_pos.z).length()
		if d > blast_r + get_target_radius(e):
			continue
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, impact_dmg, 0.0, false, 0.0)
		pkt.set_source_position(land_pos)
		pkt.causes_hitstun = false
		pkt.hit_style = "weak"
		if e.has_method("receive_damage"):
			e.call("receive_damage", pkt)

		var sm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			match alchemy:
				AlchemyType.POISON:
					sm.apply_status("poison", poison_dur, 2.0); sm.set_status_applier("poison", true, "ally", "")
					sm.apply_status("poison_weaken", poison_dur)
				AlchemyType.FROST:
					sm.apply_status("chill", ice_dur, -1.0, 1.0)
				AlchemyType.FLAME:
					sm.apply_status("burn", fire_dur, 3.0); sm.set_status_applier("burn", true, "ally", "")
		if e.has_method("set_last_hit_note"):
			e.call("set_last_hit_note", "瞬發%s" % ALCHEMY_NAMES[int(alchemy)])

	# 2. 對友軍（含英雄，排除權杖隨從）：同時結算對應 Buff
	for a in get_ally_targets(true):
		var d: float = Vector2(a.global_position.x - land_pos.x, a.global_position.z - land_pos.z).length()
		if d > blast_r + get_target_radius(a):
			continue
		var sm: StatusManager = a.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			match alchemy:
				AlchemyType.POISON:
					sm.apply_status("antidote_hot", 6.0, 2.5)
				AlchemyType.FROST:
					sm.apply_status("frost_armor", 4.0)
				AlchemyType.FLAME:
					sm.apply_status("empower", 5.0)


## === 霰彈快射（E 彈種，2 發，播 xbow_shotgun_blast）：Hitscan 4.5m ±48° 三段衰減＋近距 (<3.5m) 純短距擊退＋白名單擴散（不引爆）===
func _fire_shotgun_hitscan() -> void:
	var dir: Vector3 = get_hero_aim_dir()
	var sg_range: float = data.get_param("shotgun_range", 4.5)
	var half_angle: float = data.get_param("shotgun_cone_deg", 48.0)
	var close_max: float = data.get_param("shotgun_close_max", 1.8)
	var mid_max: float = data.get_param("shotgun_mid_max", 3.3)
	var push_range: float = data.get_param("shotgun_push_range", 3.5)
	var kb_close: float = data.get_param("shotgun_close_kb", 2.0)
	var kb_mid: float = data.get_param("shotgun_mid_kb", 1.6)
	var push_stagger: float = data.get_param("shotgun_push_stagger", 0.20)
	var fire_dur: float = data.get_param("vial_fire_duration", 12.0)
	var poison_dur: float = data.get_param("vial_poison_duration", 12.0)
	var ice_dur: float = data.get_param("vial_ice_duration", 4.0)

	CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_shotgun_blast_1x4.png", hero.global_position + dir * 1.85 + Vector3(0.0, 0.95, 0.0), 4, 20.0, 0.0155, dir, hero.get_parent())

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, dir, sg_range, half_angle, true)
	if hits.is_empty():
		return

	var collected_debuffs: Dictionary = {}
	for t in hits:
		var sm: StatusManager = t.get_node_or_null("StatusManager") as StatusManager
		if sm == null:
			continue
		for sid in SHOTGUN_SPREAD_WHITELIST:
			if sm.has_status(sid):
				collected_debuffs[sid] = true

	var any_hit: bool = false
	for t in hits:
		var net_dist: float = compute_net_distance(t)
		var is_push_range: bool = net_dist < push_range
		var mult: float
		var kb: float = 0.0
		var style: String
		var tag: String
		if net_dist <= close_max:
			mult = data.get_move_mult("shotgun_close", 1.8)
			style = "crit"
			tag = "霰彈貼身 1.8x"
		elif net_dist <= mid_max:
			mult = data.get_move_mult("shotgun_mid", 0.7)
			style = "normal"
			tag = "霰彈中距 0.7x"
		else:
			mult = data.get_move_mult("shotgun_far", 0.25)
			style = "weak"
			tag = "霰彈遠距 0.25x"

		# 防貼臉純短距推開（< 3.5m：1.6m~2.0m 擊退 + 0.2s 極短硬直；不觸發保齡球、不碰撞後排、不上 slow_40；首領免疫擊退與輕硬直）
		if is_push_range:
			kb = kb_close if net_dist <= close_max else kb_mid

		var dmg: float = get_hero_base_attack() * mult
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("shotgun", 1.0), true, kb)
		pkt.set_source_position(hero.global_position)
		pkt.causes_hitstun = is_push_range
		pkt.hit_style = style
		if deliver_hit(t, pkt, "%s (%.2fm)" % [tag, net_dist]) > 0.0:
			any_hit = true
			if is_push_range and is_instance_valid(t) and t.has_method("apply_light_stagger"):
				if not t.has_method("is_alive") or bool(t.call("is_alive")):
					t.call("apply_light_stagger", push_stagger)

	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("shotgun", 2.0))

	if not collected_debuffs.is_empty():
		var spread_applied: bool = false
		for t in hits:
			if not is_instance_valid(t):
				continue
			if t.has_method("is_alive") and not bool(t.call("is_alive")):
				continue
			var sm: StatusManager = t.get_node_or_null("StatusManager") as StatusManager
			if sm == null:
				continue
			for sid_var in collected_debuffs.keys():
				var sid: String = str(sid_var)
				match sid:
					"poison":
						sm.apply_status("poison", poison_dur, 2.0); sm.set_status_applier("poison", true, "ally", "")
						spread_applied = true
					"poison_weaken":
						sm.apply_status("poison_weaken", poison_dur)
						spread_applied = true
					"chill":
						sm.apply_status("chill", ice_dur, -1.0, 1.0)
						spread_applied = true
					"burn":
						sm.apply_status("burn", fire_dur, 3.0); sm.set_status_applier("burn", true, "ally", "")
						spread_applied = true
		if spread_applied and hits.size() >= 2:
			GameEvents.counter_triggered.emit("霰彈擴散!", hero.global_position + dir * 2.4 + Vector3(0.0, 2.0, 0.0))


## === 直線貫穿彈（is_detonator = false 快射不引爆 / is_detonator = true 長按瞄準引爆彈）===
func _spawn_piercing_bolt(is_detonator: bool, allow_roll_empower: bool = true) -> void:
	var dir: Vector3 = get_hero_aim_dir()
	# 對齊新版 512×320 寬幅十字弓槍口火光像素位置（距 Pivot x=160 約 1.35m、高 0.98m）
	var start_pos: Vector3 = hero.global_position + Vector3(0.0, 0.98, 0.0) + dir * 1.35
	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_HIT_SPARK_LIGHT, start_pos, dir, hero.get_parent())

	var is_empowered: bool = false
	var dmg_mult: float = 1.0
	if allow_roll_empower and _roll_reload_pierce_empowered:
		_roll_reload_pierce_empowered = false
		is_empowered = true
		dmg_mult = 1.0 + data.get_param("roll_reload_next_pierce_bonus", 0.20)

	var bolt_sp := Sprite3D.new()
	bolt_sp.add_to_group("arena_transient_fx")
	var btex: Texture2D = load("res://assets/vfx/gapfill/vfx_proj_bolt_1x2.png") as Texture2D
	if btex != null:
		bolt_sp.texture = btex
		bolt_sp.hframes = 2
		bolt_sp.vframes = 1
		bolt_sp.frame = 0
		bolt_sp.pixel_size = 0.0115 if (is_detonator or is_empowered) else 0.0090
		bolt_sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bolt_sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		bolt_sp.shaded = false
		bolt_sp.transparent = true
		bolt_sp.no_depth_test = true
		bolt_sp.render_priority = 42
		bolt_sp.flip_h = dir.x < -0.01
		if is_detonator:
			bolt_sp.modulate = Color(1.25, 1.15, 0.55, 1.0)
		elif is_empowered:
			bolt_sp.modulate = Color(0.65, 1.15, 1.05, 1.0)
		else:
			bolt_sp.modulate = Color.WHITE
	bolt_sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero.get_parent().add_child(bolt_sp)
	bolt_sp.global_position = start_pos

	var spd: float = (
		data.get_param("detonator_bolt_speed", 34.0)
		if is_detonator
		else data.get_param("bolt_speed", 28.0)
	)
	_active_bolts.append({
		"node": bolt_sp,
		"pos": start_pos,
		"dir": dir,
		"traveled": 0.0,
		"max_dist": data.get_param("bolt_range", 12.0),
		"speed": spd,
		"is_detonator": is_detonator,
		"is_empowered": is_empowered,
		"damage_mult": dmg_mult,
		"hit_set": [],
		"res_awarded": false,
		"anim_t": 0.0,
	})


func _tick_bolts(delta: float) -> void:
	for i in range(_active_bolts.size() - 1, -1, -1):
		var b: Dictionary = _active_bolts[i]
		var step: float = float(b["speed"]) * delta
		var old_pos: Vector3 = b["pos"] as Vector3
		var new_pos: Vector3 = old_pos + (b["dir"] as Vector3) * step
		b["pos"] = new_pos
		b["traveled"] = float(b["traveled"]) + step

		var node: Node3D = b["node"] as Node3D
		if is_instance_valid(node):
			node.global_position = new_pos
			if node is Sprite3D:
				var at: float = float(b.get("anim_t", 0.0)) + delta
				b["anim_t"] = at
				(node as Sprite3D).frame = int(at * 16.0) % 2

		_check_bolt_hits(b, old_pos, new_pos)

		var out_of_arena: bool = absf(new_pos.x) >= ArenaManager.ARENA_HALF_EXTENT or absf(new_pos.z) >= ArenaManager.ARENA_HALF_EXTENT
		if float(b["traveled"]) >= float(b["max_dist"]) or out_of_arena:
			if is_instance_valid(node):
				node.queue_free()
			_active_bolts.remove_at(i)


func _check_bolt_hits(b: Dictionary, p0: Vector3, p1: Vector3) -> void:
	var hit_set: Array = b["hit_set"]
	var is_detonator: bool = bool(b["is_detonator"])
	var is_empowered: bool = bool(b.get("is_empowered", false))
	var bolt_dmg_mult: float = float(b.get("damage_mult", 1.0))
	var mult_key: String = "detonator_shot" if is_detonator else "pierce_shot"
	var phys_dmg: float = get_hero_base_attack() * data.get_move_mult(mult_key, 1.4) * bolt_dmg_mult

	# 1. 對敵軍穿透：快射只吃純物理貫穿傷（不引爆）；長按瞄準「引爆彈」額外觸發鍊金引爆
	for e in get_enemy_targets():
		if hit_set.has(e):
			continue
		if _point_segment_dist_xz(e.global_position, p0, p1) <= get_target_radius(e) + 0.35:
			hit_set.append(e)
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, phys_dmg, data.get_stun_mult("pierce_shot", 1.0), true, 0.0)
			pkt.set_source_position(p0)
			pkt.hit_style = "crit" if (is_detonator or is_empowered) else "normal"
			if e.has_method("receive_damage"):
				e.call("receive_damage", pkt)
			CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_HIT_SPARK_HEAVY if is_detonator else CombatJuice.VFX_SLOT_HIT_SPARK_LIGHT, e.global_position + Vector3(0.0, 0.95, 0.0), b["dir"] as Vector3, hero.get_parent())
			if not bool(b["res_awarded"]):
				b["res_awarded"] = true
				hero.call("add_resonance", data.get_resonance_gain("pierce_shot", 2.0))
			if is_detonator:
				_try_trigger_alchemy_reaction(e)
			elif e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", "快射貫穿 1.4x (不引爆)")

	# 2. 對友軍穿透：刷新既有解藥 HoT / 冰霜護甲 / 武器增傷剩餘時間
	for a in get_ally_targets(false):
		if hit_set.has(a):
			continue
		if _point_segment_dist_xz(a.global_position, p0, p1) <= get_target_radius(a) + 0.35:
			hit_set.append(a)
			var sm: StatusManager = a.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				var refreshed: bool = false
				if sm.refresh_existing_status("antidote_hot", 6.0):
					refreshed = true
				if sm.refresh_existing_status("frost_armor", 4.0):
					refreshed = true
				if sm.refresh_existing_status("empower", 5.0):
					refreshed = true
				if refreshed:
					CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_heal_potion_sparkle_1x6.png", a.global_position + Vector3(0.0, 0.95, 0.0), 6, 16.0, 0.0085, Vector3.RIGHT, hero.get_parent())


## 7 種鍊金反應總樞紐（僅由長按「引爆彈」觸發；單毒採方案 A：剩餘毒傷瞬爆＋4.0s 脆化 +15%）
func _try_trigger_alchemy_reaction(target_var: Variant) -> void:
	if target_var == null or not is_instance_valid(target_var) or not (target_var is Node3D):
		return
	var target: Node3D = target_var as Node3D
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null:
		return

	if not sm.can_trigger_alchemy_reaction():
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "引爆彈 1.4x (鍊金冷卻中)")
		return

	var has_poison: bool = sm.has_status("poison")
	var has_ice: bool = sm.has_status("chill")
	var has_fire: bool = sm.has_status("burn")

	if not has_poison and not has_ice and not has_fire:
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "引爆彈 1.4x (無鍊金印記)")
		return

	# 在清除毒狀態之前先計算剩餘毒傷（供單毒 A 方案立即結算）
	var remaining_poison_dmg: float = 0.0
	if has_poison and sm.active_statuses.has("poison"):
		var p_entry: Dictionary = sm.active_statuses["poison"] as Dictionary
		var p_rem: float = maxf(0.0, float(p_entry.get("remaining", 0.0)))
		var p_tick: float = maxf(0.0, float(p_entry.get("tick_damage", 2.0)))
		var ticks_left: float = maxf(1.0, p_rem / StatusManager.TICK_INTERVAL)
		remaining_poison_dmg = ticks_left * p_tick

	# 清除所有參與本次反應的鍊金 Debuff（不碰長矛 slow_40），啟動 3.0s 防連鎖冷卻，回復共鳴 +6
	if has_poison:
		sm.remove_status("poison")
		sm.remove_status("poison_weaken")
	if has_ice:
		sm.remove_status("chill")
	if has_fire:
		sm.remove_status("burn")
	sm.start_alchemy_reaction_cooldown(data.get_param("reaction_cooldown", 3.0))
	hero.call("add_resonance", data.get_resonance_gain("detonate", 6.0))

	var pos: Vector3 = target.global_position
	var spread_r: float = data.get_param("spread_radius", 3.0)
	var blast_r: float = data.get_param("blast_radius", 2.8)
	var chaos_r: float = data.get_param("chaos_radius", 3.5)

	# 7. 毒＋冰＋火（三重）→ 混沌鍊金・煉獄崩解
	if has_poison and has_ice and has_fire:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_chaos_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.0185, Vector3.RIGHT, hero.get_parent())
		GameEvents.counter_triggered.emit("煉獄崩解 3.2x!!", pos + Vector3(0.0, 2.35, 0.0))
		var dmg: float = get_hero_base_attack() * data.get_move_mult("chaos_collapse", 3.2)
		for e in get_enemy_targets():
			var d: float = Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
			if d <= chaos_r + get_target_radius(e):
				var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("chaos_collapse", 2.5), false, 3.0)
				pkt.set_source_position(pos)
				pkt.allow_stun_accumulation = true
				pkt.ignore_damage_reduction = true
				pkt.hit_style = "crit"
				if e.has_method("receive_damage"):
					e.call("receive_damage", pkt)
				var esm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
				if esm != null:
					esm.apply_status("alchemy_vulnerable", 4.0)
					esm.start_alchemy_reaction_cooldown(data.get_param("reaction_cooldown", 3.0))
				if e.has_method("set_last_hit_note"):
					e.call("set_last_hit_note", "混沌鍊金・煉獄崩解 3.2x (真實傷+脆弱4s)")
		return

	# 5. 冰＋火（雙重）→ 熱脹碎裂
	if has_ice and has_fire:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_frost_fire_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.016, Vector3.RIGHT, hero.get_parent())
		GameEvents.counter_triggered.emit("熱脹碎裂 2.2x!", pos + Vector3(0.0, 2.2, 0.0))
		var dmg: float = get_hero_base_attack() * data.get_move_mult("thermal_shatter", 2.2)
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("thermal_shatter", 2.0), false, 1.5)
		pkt.set_source_position(hero.global_position)
		pkt.allow_stun_accumulation = true
		pkt.hit_style = "crit"
		if target.has_method("receive_damage"):
			target.call("receive_damage", pkt)
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "熱脹碎裂 2.2x (2.0x 暈眩破防)")
		return

	# 4. 毒＋火（雙重）→ 瘴氣爆燃
	if has_poison and has_fire:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_poison_fire_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.016, Vector3.RIGHT, hero.get_parent())
		GameEvents.counter_triggered.emit("瘴氣爆燃 1.8x!", pos + Vector3(0.0, 2.2, 0.0))
		_deal_aoe_blast(pos, blast_r, data.get_move_mult("miasma_blast", 1.8), "瘴氣爆燃 1.8x")
		_spawn_ember_zone(pos)
		return

	# 6. 毒＋冰（雙重）→ 凝霜毒結晶
	if has_poison and has_ice:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_poison_frost_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.0165, Vector3.RIGHT, hero.get_parent())
		GameEvents.counter_triggered.emit("凝霜毒結晶!", pos + Vector3(0.0, 2.2, 0.0))
		sm.apply_status("freeze", 2.5)
		_spread_plague(pos, spread_r, "凝霜毒結晶 (擴散中毒+降防)")
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "凝霜毒結晶 (凍結2.5s + 3m擴散)")
		return

	# 3. 火（單一）→ 燃燒爆破
	if has_fire:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_fire_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.016, Vector3.RIGHT, hero.get_parent())
		GameEvents.counter_triggered.emit("燃燒爆破 1.8x!", pos + Vector3(0.0, 2.2, 0.0))
		_deal_aoe_blast(pos, blast_r, data.get_move_mult("fire_blast", 1.8), "燃燒爆破 1.8x")
		return

	# 2. 冰（單一）→ 深度凍結
	if has_ice:
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_frost_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.014, Vector3.RIGHT, hero.get_parent())
		var froze: bool = sm.apply_status("freeze", 4.0)
		GameEvents.counter_triggered.emit("深度凍結 4s!" if froze else "冰控遞減免疫", pos + Vector3(0.0, 2.2, 0.0))
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "深度凍結 4.0s" if froze else "深度凍結遭 8s 遞減免疫")
		return

	# 1. 毒（單一，方案 A）→ 先立即結算剩餘毒傷（DoT 瞬爆），再附加 4.0s 脆化（brittle +15% 易傷），並已清除毒狀態
	if has_poison:
		var brittle_dur: float = data.get_param("poison_brittle_duration", 4.0)
		CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_alchemy_poison_1x8.png", pos + Vector3(0.0, 0.95, 0.0), 8, 18.0, 0.0145, Vector3.RIGHT, hero.get_parent())
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, remaining_poison_dmg, 0.0, false, 0.0)
		pkt.set_source_position(pos)
		pkt.causes_hitstun = false
		pkt.hit_style = "crit"
		if target.has_method("receive_damage"):
			target.call("receive_damage", pkt)
		sm.apply_status("brittle", brittle_dur)
		GameEvents.counter_triggered.emit("毒爆 %.0f + 脆化4s!" % remaining_poison_dmg, pos + Vector3(0.0, 2.25, 0.0))
		if target.has_method("set_last_hit_note"):
			target.call("set_last_hit_note", "毒爆結算 %.0f + 脆化(+15%% %.1fs)" % [remaining_poison_dmg, brittle_dur])


func _deal_aoe_blast(center: Vector3, radius: float, mult: float, tag: String) -> void:
	var dmg: float = get_hero_base_attack() * mult
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
		if d <= radius + get_target_radius(e):
			var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, 0.0, false, 1.5)
			pkt.set_source_position(center)
			pkt.hit_style = "crit"
			if e.has_method("receive_damage"):
				e.call("receive_damage", pkt)
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", tag)


func _spread_plague(center: Vector3, radius: float, tag: String) -> void:
	var poison_dur: float = data.get_param("vial_poison_duration", 12.0)
	for e in get_enemy_targets():
		var d: float = Vector2(e.global_position.x - center.x, e.global_position.z - center.z).length()
		if d <= radius + get_target_radius(e):
			var esm: StatusManager = e.get_node_or_null("StatusManager") as StatusManager
			if esm != null:
				esm.apply_status("poison", poison_dur, 2.0); esm.set_status_applier("poison", true, "ally", "")
				esm.apply_status("poison_weaken", poison_dur)
			if e.has_method("set_last_hit_note"):
				e.call("set_last_hit_note", tag)


func _spawn_ember_zone(center: Vector3) -> void:
	var r: float = 1.8
	var ember_dur: float = data.get_param("ember_duration", 2.5)
	var ember_sp: Sprite3D = CombatJuice.spawn_sprite_vfx("res://assets/vfx/gapfill/vfx_fire_ground_loop_1x6.png", Vector3(center.x, 0.08, center.z), 6, 12.0, 0.0155, Vector3.RIGHT, hero.get_parent(), Color.WHITE, true, ember_dur)
	_active_embers.append({
		"node": ember_sp,
		"pos": center,
		"radius": r,
		"remaining": ember_dur,
		"tick_accum": 0.0,
	})


func _tick_embers(delta: float) -> void:
	for i in range(_active_embers.size() - 1, -1, -1):
		var em: Dictionary = _active_embers[i]
		em["remaining"] = float(em["remaining"]) - delta
		em["tick_accum"] = float(em["tick_accum"]) + delta
		if float(em["tick_accum"]) >= 0.5:
			em["tick_accum"] = float(em["tick_accum"]) - 0.5
			var pos: Vector3 = em["pos"] as Vector3
			var rad: float = float(em["radius"])
			for e in get_enemy_targets():
				var d: float = Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
				if d <= rad + get_target_radius(e):
					var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.GROUND_AOE, 2.5, 0.0, false, 0.0)
					pkt.set_source_position(pos)
					pkt.causes_hitstun = false
					pkt.hit_style = "dot"
					if e.has_method("receive_damage"):
						e.call("receive_damage", pkt)
		if float(em["remaining"]) <= 0.0:
			var n: MeshInstance3D = em["node"] as MeshInstance3D
			if is_instance_valid(n):
				n.queue_free()
			_active_embers.remove_at(i)


func _clear_active_projectiles() -> void:
	for f in _active_flasks:
		var n: MeshInstance3D = f.get("node") as MeshInstance3D
		if is_instance_valid(n):
			n.queue_free()
	_active_flasks.clear()
	for em in _active_embers:
		var n: MeshInstance3D = em.get("node") as MeshInstance3D
		if is_instance_valid(n):
			n.queue_free()
	_active_embers.clear()
	for b in _active_bolts:
		var n: MeshInstance3D = b.get("node") as MeshInstance3D
		if is_instance_valid(n):
			n.queue_free()
	_active_bolts.clear()


func _point_segment_dist_xz(pt: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(pt.x, pt.z)
	var v := Vector2(a.x, a.z)
	var w := Vector2(b.x, b.z)
	var l2: float = v.distance_squared_to(w)
	if l2 < 0.0001:
		return p.distance_to(v)
	var t: float = clampf((p - v).dot(w - v) / l2, 0.0, 1.0)
	return p.distance_to(v + (w - v) * t)


func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	for i in range(mini(3, slots.size())):
		var sid: String = str(slots[i].get("slot", ""))
		if sid == "q":
			slots[i]["name"] = "貫穿彈"
			slots[i]["highlighted"] = (current_ammo_type == AmmoType.PIERCE)
			if float(slots[i].get("remaining", 0.0)) <= 0.05:
				slots[i]["charges_text"] = "%d/%d" % [pierce_ammo, get_pierce_mag_max()]
		elif sid == "e":
			slots[i]["name"] = "霰彈"
			slots[i]["highlighted"] = (current_ammo_type == AmmoType.SHOTGUN)
			if float(slots[i].get("remaining", 0.0)) <= 0.05:
				slots[i]["charges_text"] = "%d/%d" % [shotgun_ammo, get_shotgun_mag_max()]
		elif sid == "r":
			slots[i]["name"] = "藥瓶:%s" % ALCHEMY_SHORT[int(current_alchemy)]
			slots[i]["charges_text"] = "點火毒/長冰"
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"resource_id": "crossbow_ammo",
		"current": float(get_current_ammo()),
		"max": float(get_current_ammo_max()),
		"extra": {
			"ammo_type": int(current_ammo_type),
			"pierce_ammo": pierce_ammo,
			"pierce_max": get_pierce_mag_max(),
			"shotgun_ammo": shotgun_ammo,
			"shotgun_max": get_shotgun_mag_max(),
			"alchemy": int(current_alchemy),
			"alchemy_name": ALCHEMY_NAMES[int(current_alchemy)],
			"last_main_potion": last_main_potion,
			"vial_cd_max": get_vial_cd_max(),
			"vial_cds": {
				"fire": get_vial_cd_remaining(AlchemyType.FLAME),
				"poison": get_vial_cd_remaining(AlchemyType.POISON),
				"ice": get_vial_cd_remaining(AlchemyType.FROST),
			},
			"is_reloading": is_manual_reloading,
			"is_aiming": is_aiming_detonator,
			"reload_elapsed": manual_reload_elapsed,
			"reload_total": data.get_param("manual_reload_time", 2.0) if data != null else 2.0,
		},
	}


func get_weapon_status_text() -> String:
	var p_txt: String = "【貫穿彈 %d/%d】" % [pierce_ammo, get_pierce_mag_max()] if current_ammo_type == AmmoType.PIERCE else "貫穿彈 %d/%d" % [pierce_ammo, get_pierce_mag_max()]
	var s_txt: String = "【霰彈 %d/%d】" % [shotgun_ammo, get_shotgun_mag_max()] if current_ammo_type == AmmoType.SHOTGUN else "霰彈 %d/%d" % [shotgun_ammo, get_shotgun_mag_max()]
	var state_txt: String = ""
	if is_aiming_detonator:
		state_txt = " | ★瞄準引爆彈! (放開發射 / Space取消)"
	elif is_manual_reloading:
		var rem: float = maxf(0.0, data.get_param("manual_reload_time", 2.0) - manual_reload_elapsed)
		state_txt = " | 換彈中 %.1fs (移速50%%)" % rem
	var f_cd: float = get_vial_cd_remaining(AlchemyType.FLAME)
	var po_cd: float = get_vial_cd_remaining(AlchemyType.POISON)
	var i_cd: float = get_vial_cd_remaining(AlchemyType.FROST)
	var cur_cd: float = get_vial_cd_remaining(current_alchemy)
	var vial_cd: String = " (%.1fs)" % cur_cd if cur_cd > 0.05 else ""
	var cd_brief: String = "火:%s 毒:%s 冰:%s" % [
		"%.1fs" % f_cd if f_cd > 0.05 else "OK",
		"%.1fs" % po_cd if po_cd > 0.05 else "OK",
		"%.1fs" % i_cd if i_cd > 0.05 else "OK",
	]
	var empower_txt: String = " ★貫穿+20%%" if _roll_reload_pierce_empowered else ""
	return "十字弓 | %s%s / %s | [%s]%s (%s)%s" % [p_txt, empower_txt, s_txt, ALCHEMY_NAMES[int(current_alchemy)], vial_cd, cd_brief, state_txt]
