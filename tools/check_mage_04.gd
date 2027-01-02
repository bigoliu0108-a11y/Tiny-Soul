extends SceneTree
## MAGE-04 v3 腐化術士重做（固定值 corrupt_dot ＋ 索命咒 death_curse ＋ 美術包接線）自動化驗收腳本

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
	print("=== MAGE-04 v3 ACCEPTANCE START ===")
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

	# 1. enemy_mage.tres 舊欄位已清除、新固定值與 death_curse 齊備
	var ud: Resource = load("res://resources/units/enemy_mage.tres")
	var sk: Dictionary = ud.get("skills") as Dictionary
	var dot_d: Dictionary = sk.get("corrupt_dot", {}) as Dictionary
	_check(not dot_d.has("tank_pct") and not dot_d.has("other_pct") and not dot_d.has("dps_cap") and not dot_d.has("tank_tier2_duration") and not dot_d.has("stack1_ratio"), "1a Legacy corrupt_dot keys removed from enemy_mage.tres")
	_check(absf(float(dot_d.get("tick_damage", 0.0)) - 4.5) < 0.01 and absf(float(dot_d.get("damage_mult", 0.0)) - 1.0) < 0.01, "1b corrupt_dot fixed tick_damage=4.5, damage_mult=1.0")
	_check(sk.has("death_curse"), "1c death_curse skill config present in enemy_mage.tres")

	# 2. 固定值 corrupt_dot：1 層 9 DPS、2 層 18 DPS（全目標一致，不看 maxHP/is_tank）
	var sm_src: String = FileAccess.get_file_as_string("res://scripts/combat/status_manager.gd")
	_check(sm_src.find("tank_tier2_duration") == -1, "2a No tank_tier2_duration left in status_manager.gd")
	var shield: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(-3.0, 0.0, 0.0))
	var spear: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-3.0, 0.0, 3.0))
	var cav: Node3D = _spawn("res://resources/units/ally_cavalry.tres", Vector3(-3.0, 0.0, -3.0))
	var mage: Node3D = _spawn("res://resources/units/enemy_mage.tres", Vector3(3.0, 0.0, 0.0))
	await _pframes(2)

	var s_sm: StatusManager = shield.get("status_manager") as StatusManager
	var p_sm: StatusManager = spear.get("status_manager") as StatusManager
	_check(absf(s_sm.compute_corrupt_dot_dps(1) - 9.0) < 0.01 and absf(s_sm.compute_corrupt_dot_dps(2) - 18.0) < 0.01, "2b Shield fixed corrupt_dot DPS 9/18 (got %.1f/%.1f)" % [s_sm.compute_corrupt_dot_dps(1), s_sm.compute_corrupt_dot_dps(2)])
	_check(absf(p_sm.compute_corrupt_dot_dps(1) - 9.0) < 0.01 and absf(p_sm.compute_corrupt_dot_dps(2) - 18.0) < 0.01, "2c Spearman fixed corrupt_dot DPS 9/18")
	var st1: int = p_sm.apply_corrupt_dot_bolt("enemy", "enemy_mage", mage, false, 4.0, 4.5, 1.0)
	_check(st1 == 1, "2d First bolt applies stack 1")
	p_sm._tick_corrupt_dot(0.20)
	var acc_before: float = p_sm.get_corrupt_dot_tick_acc("enemy")
	var st2: int = p_sm.apply_corrupt_dot_burst("enemy", "enemy_mage", mage, false, 4.0, 4.5, 1.0)
	var timers: Array[float] = p_sm.get_corrupt_dot_timers("enemy")
	_check(st2 == 2 and timers.size() == 2 and absf(timers[0] - 4.0) < 0.01 and absf(timers[1] - 4.0) < 0.01, "2e Second hit reaches 2 stacks and resets both to 4.0s")
	_check(absf(p_sm.get_corrupt_dot_tick_acc("enemy") - acc_before) < 0.001, "2f Tick phase NOT reset on refresh")
	var st3: int = p_sm.apply_corrupt_dot_bolt("enemy", "enemy_mage", mage, false, 4.0, 4.5, 1.0)
	_check(st3 == 2, "2g Stack capped at 2")
	# 確認 ally_holy_mage 不受影響
	var hm: Node3D = _spawn("res://resources/units/ally_holy_mage.tres", Vector3(-6.0, 0.0, 6.0))
	_check(hm != null and hm.get("data") != null and (hm.get("data") as UnitData).skills.has("holy_flame_beam"), "2h ally_holy_mage unaffected")
	hm.queue_free()

	# 3. 索命咒目標篩選（僅 is_tank && !is_boss；騎兵不可被選；距離 <= 8.5m；多術士互斥）
	_am.stage_telemetry.start_stage({
		"stage": "mage_04_check",
		"weapon": "katana",
		"ally_lineup": "ally_shield:1;ally_spearman:1;ally_cavalry:1",
		"enemy_lineup": "enemy_mage:2",
	})
	_am.set("state", int(_am.ArenaState.IN_BATTLE))
	shield.global_position = Vector3(-3.0, 0.0, 0.0)
	cav.global_position = Vector3(1.0, 0.0, 0.0) # 騎兵更近但 is_tank=false
	mage.global_position = Vector3(3.0, 0.0, 0.0) # 距盾兵 6.0m <= 8.5m
	var picked: Node3D = mage.call("_pick_mage_death_curse_target") as Node3D
	_check(picked == shield, "3a death_curse picks shield tank, ignores closer cavalry")

	var mage2: Node3D = _spawn("res://resources/units/enemy_mage.tres", Vector3(3.0, 0.0, 2.0))
	await _pframes(1)
	mage.call("_start_mage_death_curse", shield)
	var picked2: Node3D = mage2.call("_pick_mage_death_curse_target") as Node3D
	_check(picked2 == null, "3b Second mage cannot double-curse same tank (mutex)")
	_check(s_sm.has_status("death_curse_slow"), "3c death_curse applies 80% slow")
	_check(absf(s_sm.get_move_speed_multiplier() - 0.20) < 0.02, "3d Slow multiplier == 0.20 (80%% slow, got %.2f)" % s_sm.get_move_speed_multiplier())
	_check(s_sm.has_status("corrupt_armor_break"), "3e death_curse applies corrupt_armor_break on start")
	_check(absf(s_sm.get_vulnerability_multiplier() - 1.25) < 0.02, "3f Vulnerability == 1.25x (+25%%)")

	# 4. 傷害計算：1380 HP 盾兵每 0.5s 跳 55.2 * 1.25 = 69.0（138 DPS），穿透舉盾、不蓄盾擊波、護盾吸收、鎖 1 HP
	shield.set("current_hp", 1380.0)
	shield.set("magic_spring_shield", 50.0)
	shield.set("_shield_v2_guard_active", true)
	shield.set("_shield_v2_front_dmg", 0.0)
	var prev_hp: float = float(shield.get("current_hp"))
	mage.call("_tick_mage_death_curse", 0.52)
	var sh_after: float = float(shield.get("magic_spring_shield"))
	var hp_drop: float = prev_hp - float(shield.get("current_hp"))
	_check(absf(sh_after) < 0.01 and absf(hp_drop - 19.0) < 0.5, "4a First tick 69.0 absorbed by shield 50 then 19 HP (shield=%.1f hp_drop=%.1f)" % [sh_after, hp_drop])
	_check(float(shield.get("_shield_v2_front_dmg")) < 0.01, "4b death_curse bypasses shield guard break counter")
	shield.set("_shield_v2_guard_active", false)

	# 5. battle_frenzy 1 HP 鎖血下引導持續不中斷
	shield.set("current_hp", 10.0)
	s_sm.apply_status("battle_frenzy", 5.0)
	mage.call("_tick_mage_death_curse", 0.52)
	_check(absf(float(shield.get("current_hp")) - 1.0) < 0.01 and str(mage.get("_active_action_name")) == "death_curse", "5a battle_frenzy locks HP at 1 and channel continues")
	s_sm.remove_status("battle_frenzy")

	# 6. 騎兵/刺兵 0.4s 蓄力打斷對 death_curse 無效
	_check(not bool(mage.call("can_be_charge_interrupted")), "6a can_be_charge_interrupted() == false during death_curse")
	var ci_pkt: DamagePacket = DamagePacket.create(cav, "ally", DamagePacket.AttackType.MELEE, 10.0, 0.0, true, 1.5)
	ci_pkt.charge_interrupt_dur = 0.40
	mage.call("receive_damage", ci_pkt)
	_check(str(mage.get("_active_action_name")) == "death_curse", "6b Charge interrupt / normal KB does NOT break death_curse")

	# 7. 刺客有效直傷打斷；零傷不斷；結束後破甲剩 <= 2.0s、緩速移除、互斥鎖釋放、CD == 8.0s
	var zero_pkt: DamagePacket = DamagePacket.create(null, "ally", DamagePacket.AttackType.MELEE, 0.0, 0.0, true, 0.0)
	mage.call("receive_damage", zero_pkt)
	_check(str(mage.get("_active_action_name")) == "death_curse", "7a Zero damage does NOT interrupt death_curse")
	var assn: Node3D = _spawn("res://resources/units/ally_assassin.tres", Vector3(2.0, 0.0, 0.0))
	var a_pkt: DamagePacket = DamagePacket.create(assn, "ally", DamagePacket.AttackType.MELEE, 20.0, 0.0, true, 0.0)
	mage.call("receive_damage", a_pkt)
	_check(str(mage.get("_active_action_name")) == "", "7b ally_assassin direct dmg > 0 interrupts death_curse")
	_check(not s_sm.has_status("death_curse_slow"), "7c Slow removed after interrupt")
	_check(s_sm.get_remaining("corrupt_armor_break") <= 2.01, "7d corrupt_armor_break capped <= 2.0s (got %.2f)" % s_sm.get_remaining("corrupt_armor_break"))
	_check(not shield.has_meta("_death_curse_owner_id"), "7e Mutex lock released")
	var cds: Dictionary = mage.get("_skill_cooldowns") as Dictionary
	_check(absf(float(cds.get("death_curse", 0.0)) - 8.0) < 0.05, "7f death_curse CD 8.0s starts on end")

	# 8. 主角普攻累計 >= 15% maxHP (45) 才打斷；重擊/技能立即打斷
	cds["death_curse"] = 0.0
	mage.set("current_hp", 300.0)
	mage.call("_start_mage_death_curse", shield)
	var h_basic1: DamagePacket = DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 20.0, 0.0, true, 0.0)
	h_basic1.damage_cause = "basic"
	mage.call("receive_damage", h_basic1)
	_check(str(mage.get("_active_action_name")) == "death_curse", "8a Hero basic 20 (<45) does NOT interrupt")
	var h_basic2: DamagePacket = DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 30.0, 0.0, true, 0.0)
	h_basic2.damage_cause = "basic"
	mage.call("receive_damage", h_basic2)
	_check(str(mage.get("_active_action_name")) == "", "8b Hero basic cumulative 50 (>=45) interrupts death_curse")

	# 9. tree_exiting 清理零孤兒節點 & 互斥鎖釋放
	cds["death_curse"] = 0.0
	mage2.call("_start_mage_death_curse", shield)
	_check(shield.has_meta("_death_curse_owner_id"), "9a Mutex held by mage2 before exit")
	mage2.free()
	_check(not shield.has_meta("_death_curse_owner_id"), "9b Mutex cleared cleanly on tree_exiting")
	_check(not s_sm.has_status("death_curse_slow"), "9c Slow cleared cleanly on tree_exiting")

	# 10. CSV 5 欄輸出檢查
	var csv_path: String = _am.stage_telemetry.finalize_and_write("ABORT", 2, 1)
	var csv_txt: String = FileAccess.get_file_as_string(csv_path) if FileAccess.file_exists(csv_path) else ""
	_check(csv_txt.find("result,mage_curse_casts,3") != -1, "10a CSV mage_curse_casts == 3")
	_check(csv_txt.find("result,mage_curse_interrupted,2") != -1, "10b CSV mage_curse_interrupted == 2")
	_check(csv_txt.find("result,mage_curse_interrupted_by,ally_assassin;hero") != -1, "10c CSV mage_curse_interrupted_by == ally_assassin;hero")
	_check(csv_txt.find("result,mage_curse_dmg_total,") != -1, "10d CSV mage_curse_dmg_total present")
	_check(csv_txt.find("result,mage_tank_melt_sec,N/A") != -1, "10e CSV mage_tank_melt_sec == N/A (tank alive)")

	# 11. 美術包 8 檔與 manifest 存在確認
	var required_art: Array[String] = [
		"res://assets/units/enemy_mage/skill_death_curse_channel_start_1x4.png",
		"res://assets/units/enemy_mage/skill_death_curse_channel_loop_1x6.png",
		"res://assets/vfx/specials/vfx_death_curse_tether_red_1x8.png",
		"res://assets/vfx/specials/vfx_death_curse_tether_cap_mage_1x8.png",
		"res://assets/vfx/specials/vfx_death_curse_tether_cap_target_1x8.png",
		"res://assets/vfx/specials/vfx_death_curse_mark_red_1x8.png",
		"res://assets/vfx/specials/vfx_death_curse_break_1x6.png",
		"res://assets/vfx/juice/vfx_parry_projectile_shatter_yellow_1x6.png",
		"res://docs/art/mage04_manifest.csv",
	]
	var missing_art: int = 0
	for p in required_art:
		if not FileAccess.file_exists(p):
			missing_art += 1
	_check(missing_art == 0, "11a All 8 mage04_pack PNGs and manifest exist in repo")

	_am.call("clear_arena")
	await _pframes(2)
	print("=== MAGE-04 v3 CHECKS: %d/%d PASS ===" % [_checks - _fails.size(), _checks])
	if not _fails.is_empty():
		print("FAILURES:")
		for f in _fails:
			print("  - %s" % f)
		quit(1)
	quit(0)
