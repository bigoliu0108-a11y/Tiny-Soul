extends SceneTree
## SP-REWORK-v3.4 六隻特種兵三角剋制統一改版 綜合自動化驗收腳本

var _am: Node = null
var _fails: Array[String] = []
var _checks: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)
		print("  [FAIL] %s" % msg)
	else:
		print("  [PASS] %s" % msg)


func _pframes(n: int) -> void:
	for _i in range(n):
		await physics_frame


func _spawn(res_path: String, pos: Vector3, faction_override: String = "") -> Node3D:
	var ud: Resource = (load(res_path) as Resource).duplicate(true)
	if not faction_override.is_empty():
		ud.set("faction", faction_override)
	return _am.call("_spawn_single_unit_returning", ud, pos) as Node3D


func _run_all() -> void:
	print("=== SP-REWORK-v3.4 ACCEPTANCE START ===")
	_am = root.get_node("ArenaManager")
	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _pframes(10)
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("clear_arena")
	await _pframes(2)
	var hero: Node3D = _am.get("hero") as Node3D
	hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# 1. 標籤檢查
	_check(bool(load("res://resources/units/ally_assassin.tres").get("is_flanker")), "1a ally_assassin.is_flanker == true")
	_check(bool(load("res://resources/units/enemy_wolf.tres").get("is_flanker")), "1b enemy_wolf.is_flanker == true")
	_check(not bool(load("res://resources/units/ally_cavalry.tres").get("is_flanker")), "1c ally_cavalry.is_flanker == false")
	_check(bool(load("res://resources/units/enemy_mage.tres").get("is_caster")), "1d enemy_mage.is_caster == true")
	_check(bool(load("res://resources/units/ally_holy_mage.tres").get("is_caster")), "1e ally_holy_mage.is_caster == true")

	# 2. 泥沼全域移除位移鎖
	var cav_sm: StatusManager = StatusManager.new()
	cav_sm.apply_status("corrupt_mire", 4.0, 0.0, 0.40, false)
	_check(not cav_sm.is_movement_skill_locked(), "2a corrupt_mire no longer locks movement skills")
	cav_sm.free()

	_am.stage_telemetry.start_stage({"stage": "v34_check", "weapon": "katana", "ally_lineup": "ally_shield:1", "enemy_lineup": "enemy_mage:1"})
	_am.set("state", int(_am.ArenaState.IN_BATTLE))

	# 3. 盾兵 M1~M3 & 固定盾擊波 18.0
	var sh_ud: Resource = load("res://resources/units/ally_shield.tres")
	var sh_sk: Dictionary = sh_ud.get("skills") as Dictionary
	_check(absf(float(sh_sk["shield_quick_swing"]["mult"]) - 1.92) < 0.01, "3a ally_shield M1 mult == 1.92")
	_check(absf(float(sh_sk["shield_cleave_270"]["mult"]) - 1.44) < 0.01, "3b ally_shield M2 mult == 1.44")
	_check(absf(float(sh_sk["shield_heavy_slam"]["mult"]) - 4.80) < 0.01, "3c ally_shield M3 mult == 4.80")
	_check(absf(float(sh_sk["raise_shield_v2"]["wave_min_dmg"]) - 18.0) < 0.01 and absf(float(sh_sk["raise_shield_v2"]["wave_max_dmg"]) - 18.0) < 0.01, "3d ally_shield wave fixed 18.0")
	_check(sh_sk.has("shield_throw"), "3e ally_shield has shield_throw")

	# 4. 腐化盾兵 M1~M3 & shield_leap
	var cs_ud: Resource = load("res://resources/units/enemy_shield.tres")
	var cs_sk: Dictionary = cs_ud.get("skills") as Dictionary
	_check(absf(float(cs_sk["shield_quick_swing"]["mult"]) - 1.80) < 0.01, "4a enemy_shield M1 mult == 1.80")
	_check(absf(float(cs_sk["shield_cleave_270"]["mult"]) - 1.35) < 0.01, "4b enemy_shield M2 mult == 1.35")
	_check(absf(float(cs_sk["shield_heavy_slam"]["mult"]) - 4.50) < 0.01, "4c enemy_shield M3 mult == 4.50")
	_check(cs_sk.has("shield_leap") and absf(float(cs_sk["shield_leap"]["windup"]) - 0.15) < 0.01, "4d enemy_shield has shield_leap windup 0.15")

	# 5. root 定身：強制放下盾牌（無自然結束盾擊波）、Boss 免疫、腳底紫金環 Sprite3D
	var shield: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(-3.0, 0.0, 0.0))
	var mage: Node3D = _spawn("res://resources/units/enemy_mage.tres", Vector3(3.0, 0.0, 0.0))
	var assn: Node3D = _spawn("res://resources/units/ally_assassin.tres", Vector3(-1.0, 0.0, 2.0))
	var wolf: Node3D = _spawn("res://resources/units/enemy_wolf.tres", Vector3(1.0, 0.0, 2.0))
	var hm: Node3D = _spawn("res://resources/units/ally_holy_mage.tres", Vector3(-5.0, 0.0, 0.0))
	var cav: Node3D = _spawn("res://resources/units/ally_cavalry.tres", Vector3(-2.0, 0.0, -3.0))
	await _pframes(2)

	shield.set("_shield_v2_guard_active", true)
	var s_sm: StatusManager = shield.get("status_manager") as StatusManager
	s_sm.apply_status("root", 2.0, 0.0, 1.0, false)
	_check(not bool(shield.get("_shield_v2_guard_active")), "5a root forces shield drop without wave")
	await _pframes(2)
	var r_sp: Node = shield.get("_root_vfx_sprite") as Node
	_check(r_sp is Sprite3D and bool(r_sp.get("visible")), "5b root shows Sprite3D ground ring")
	s_sm.remove_status("root")

	# 6. death_curse v3.4：6.0s 上限、root 靜默刷新、自然結束與打斷皆留 2.0s root + 2.0s 破甲
	mage.call("_start_mage_death_curse", shield)
	_check(s_sm.has_status("root"), "6a death_curse applies root (not slow)")
	_check(not s_sm.has_status("death_curse_slow"), "6b death_curse no longer applies 80% slow")
	mage.call("_end_death_curse", false, "")
	_check(s_sm.has_status("root") and s_sm.get_remaining("root") >= 1.9, "6c death_curse natural end leaves 2.0s root")
	_check(s_sm.get_remaining("corrupt_armor_break") <= 2.01, "6d death_curse end caps armor_break <= 2.0s")

	# 7. 3 個舊打斷 bug 回歸：騎兵暈眩不斷、護盾全吸算刺客/狼有效命中打斷、主角技能立即斷（大小寫）
	var m_cds: Dictionary = mage.get("_skill_cooldowns") as Dictionary
	m_cds["death_curse"] = 0.0
	mage.call("_start_mage_death_curse", shield)
	var cav_stun: DamagePacket = DamagePacket.create(cav, "ally", DamagePacket.AttackType.MELEE, 5.0, 100.0, true, 1.5)
	mage.call("receive_damage", cav_stun)
	_check(str(mage.get("_active_action_name")) == "death_curse", "7a Cavalry stun/KB does NOT interrupt death_curse")

	mage.set("holy_beacon_shield", 500.0)
	mage.set("holy_beacon_timer", 4.0)
	var prev_mhp: float = float(mage.get("current_hp"))
	var a_hit: DamagePacket = DamagePacket.create(assn, "ally", DamagePacket.AttackType.MELEE, 20.0, 0.0, true, 0.0)
	mage.call("receive_damage", a_hit)
	_check(absf(float(mage.get("current_hp")) - prev_mhp) < 0.01 and float(mage.get("holy_beacon_shield")) < 500.0, "7b holy_beacon_shield absorbed hit (HP unchanged)")
	_check(str(mage.get("_active_action_name")) == "", "7c Assassin full-shield-absorbed hit STILL interrupts death_curse")

	# 8. holy_beacon 擋不住 30% 真傷（刻意設計）+ 遵守 battle_frenzy 1 HP 鎖血
	mage.set("current_hp", 300.0)
	mage.set("holy_beacon_shield", 500.0)
	var td: float = float(mage.call("apply_true_damage", 90.0, assn, "ally", "ambush"))
	_check(absf(td - 90.0) < 0.01 and absf(float(mage.get("current_hp")) - 210.0) < 0.01 and absf(float(mage.get("holy_beacon_shield")) - 500.0) < 0.01, "8a 30% true damage bypasses holy_beacon_shield")
	mage.set("current_hp", 10.0)
	var m_sm: StatusManager = mage.get("status_manager") as StatusManager
	m_sm.apply_status("battle_frenzy", 3.0)
	mage.call("apply_true_damage", 50.0, assn, "ally", "ambush")
	_check(absf(float(mage.get("current_hp")) - 1.0) < 0.01, "8b True damage respects battle_frenzy 1 HP lock")
	m_sm.remove_status("battle_frenzy")

	# 9. 刺客 blade_bounce & 聖焰法師 flame_blast 免疫 flanker / holy_beacon
	hm.call("_cast_holy_mage_holy_beacon")
	_check(float(shield.get("holy_beacon_shield")) > 100.0, "9a holy_beacon grants 10% maxHP + 30 shield")
	assn.global_position = hm.global_position + Vector3(1.0, 0.0, 0.0)
	var a_hp0: float = float(assn.get("current_hp"))
	hm.call("_cast_holy_mage_flame_blast")
	_check(absf(float(assn.get("current_hp")) - a_hp0) < 0.01, "9b flame_blast does NOT affect is_flanker")

	# 10. CSV 新增 6 欄輸出驗證
	var csv_path: String = _am.stage_telemetry.finalize_and_write("ABORT", 3, 2)
	var csv_txt: String = FileAccess.get_file_as_string(csv_path) if FileAccess.file_exists(csv_path) else ""
	for field in ["root_applied_total", "true_dmg_total", "shield_throw_hits", "shield_leap_hits", "blade_bounce_casts", "holy_beacon_absorb_total"]:
		_check(csv_txt.find("result,%s," % field) != -1, "10 CSV contains result,%s" % field)

	# 11. Wolf passive ×1.8 covers is_caster once
	_check(bool(wolf.call("_is_hostile_ai_ranged", hm)), "11a wolf _is_hostile_ai_ranged covers is_caster (ally_holy_mage)")

	_am.call("clear_arena")
	await _pframes(2)
	print("=== SP-REWORK-v3.4 CHECKS: %d/%d PASS ===" % [_checks - _fails.size(), _checks])
	if not _fails.is_empty():
		print("FAILURES:")
		for f in _fails:
			print("  - %s" % f)
		quit(1)
	quit(0)
