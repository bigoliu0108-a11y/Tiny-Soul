class_name DamagePacket
extends RefCounted
## 統一傷害封包（對齊企劃書 7.1 / 7.2 節）
## 供主角武器、AI 單位、投射物與地面紅圈共用；所有直擊與狀態傷害皆透過此結構傳遞。

enum AttackType {
	MELEE,
	PROJECTILE,
	GROUND_AOE,
}

const MINION_STUN_SCALE: float = 0.5            # 小兵（Tier 1）攻擊之削韌折減係數

var attacker: Variant = null
var attacker_tier: int = 0                      # 1=小兵(削韌×0.5), 2=特種兵, 3=首領, 4=玩家
var source_faction: String = ""                 # "player" / "ally" / "enemy"
var attack_type: AttackType = AttackType.MELEE
var base_damage: float = 0.0
var stun_multiplier: float = 1.0                # 暈眩倍率（乘算減傷後實際承受傷害）
var is_direct_hit: bool = true                  # DoT、0.1x 拋投藥瓶與爆破範圍傷為 false（防無限連鎖）
var allow_stun_accumulation: bool = false       # 供爆破類特殊反應（熱脹碎裂 2.0x / 煉獄崩解 2.5x）於 is_direct_hit=false 時仍可累暈
var ignore_damage_reduction: bool = false       # 真實衝擊傷（如煉獄崩解 3.2x 無視護甲與減傷）
var knockback_dist: float = 0.0                 # 兩級擊退：輕 1.5m / 強 3.0m
var knockback_dir: Vector3 = Vector3.ZERO
var source_position: Vector3 = Vector3.ZERO     # 攻擊來源世界座標（無實體 attacker 時使用）
var has_source_position: bool = false
var aoe_id: int = -1                            # GROUND_AOE 唯一識別碼（AI 單次擲骰防抖用）
var is_boss_aoe: bool = false                   # 僅首領「腐化守將」的 GROUND_AOE 不可反制；一般小兵／特種兵紅圈可反制
var is_unblockable: bool = false                # SHIELD-01 Mode 3 等不可格擋／不可 PARRY 攻擊
var cannot_guard_break_front: bool = false      # CAVALRY-01 v2 / SPITTER-01 v2：命中舉盾正面(<=105°)免疫破盾與擊退
var charge_interrupt_dur: float = 0.0           # 獨立 0.4s 蓄力打斷旗標（不共用 is_hard_cc，可斷普通蓄力／術士 burst，不可斷盾 M2/M3 與 Boss）
var explicit_knockback_dir: bool = false        # true 時 compute_knockback_dir 直接沿用 knockback_dir（供騎兵橫向分海擊飛）
var allow_parry: bool = true                    # false 時仍可常規格擋，但不可觸發 PARRY（供腐化刺兵背後扇形骨刺使用）
var was_parried: bool = false                   # 命中時若被主角 PARRY，由 hero_controller 寫回 true
var causes_hitstun: bool = true                 # 長矛內圈懲罰設為 false
var hit_style: String = "normal"                # "normal" / "crit" / "weak" / "dot" / "heal"
var damage_cause: String = ""                   # 死因／來源標籤（boss_melee / leap_crush / boulder_throw / stone_explode / slime_pool / dot / other）
var statuses_to_apply: Array[Dictionary] = []   # 命中附帶狀態清單


static func create(
	p_attacker: Variant,
	p_faction: String,
	p_attack_type: AttackType,
	p_damage: float,
	p_stun_mult: float = 1.0,
	p_is_direct_hit: bool = true,
	p_knockback_dist: float = 0.0,
	p_knockback_dir: Vector3 = Vector3.ZERO,
	p_aoe_id: int = -1
) -> DamagePacket:
	var pkt := DamagePacket.new()
	pkt.attacker = p_attacker
	pkt.source_faction = p_faction
	pkt.attack_type = p_attack_type
	pkt.base_damage = p_damage
	pkt.stun_multiplier = p_stun_mult
	pkt.is_direct_hit = p_is_direct_hit
	pkt.knockback_dist = p_knockback_dist
	pkt.knockback_dir = p_knockback_dir
	pkt.aoe_id = p_aoe_id
	pkt.attacker_tier = resolve_attacker_tier(p_attacker)
	return pkt


static func resolve_attacker_tier(p_attacker: Variant) -> int:
	if p_attacker == null or not is_instance_valid(p_attacker):
		return 0
	var tp: Variant = p_attacker.get("collision_tier")
	if tp != null and int(tp) > 0:
		return int(tp)
	var ud: Variant = p_attacker.get("data")
	if ud is UnitData and (ud as UnitData).collision_tier > 0:
		return (ud as UnitData).collision_tier
	return 0


## 取得套用小兵（Tier 1）削韌 ×0.5 折減後之有效暈眩倍率（傷害不受影響）
func get_effective_stun_multiplier() -> float:
	if attacker_tier == 1:
		return stun_multiplier * MINION_STUN_SCALE
	return stun_multiplier


## 僅首領「腐化守將」的 GROUND_AOE 與非直擊持續傷害（地面 DoT / 腐化光環）不可反制；一般小兵與特種兵直擊紅圈開放反制
func is_counterable() -> bool:
	if not is_direct_hit or is_unblockable:
		return false
	if attack_type == AttackType.GROUND_AOE:
		return not is_boss_aoe
	return true


func set_source_position(pos: Vector3) -> DamagePacket:
	source_position = pos
	has_source_position = true
	return self


## 統一擊退方向計算：優先依 (受擊者位置 - 攻擊來源位置) 之 X/Z 水平向量正規化，絕不使用受擊者 aim_dir
func compute_knockback_dir(victim_pos: Vector3) -> Vector3:
	if explicit_knockback_dir and knockback_dir.length_squared() > 0.0001:
		var ed := Vector3(knockback_dir.x, 0.0, knockback_dir.z)
		if ed.length_squared() > 0.0001:
			return ed.normalized()
	var dir := Vector3.ZERO
	if attacker != null and is_instance_valid(attacker) and attacker is Node3D:
		dir = victim_pos - (attacker as Node3D).global_position
	elif has_source_position:
		dir = victim_pos - source_position
	else:
		dir = knockback_dir
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		return dir.normalized()
	return Vector3.ZERO
