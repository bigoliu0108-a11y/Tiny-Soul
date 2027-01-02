extends SceneTree
## MAGE-03 腐化術士剋坦調整自動驗收腳本（B 泥沼殘留 + 1 Blink 定位 + 2 Burst 起手CD + 3 腐蝕破甲 + CSV 新指標）
## 用法：godot --headless --path . --script res://tools/check_mage_03.gd

var _am: Node = null
var _fails: Array[String] = []
var _passes: int = 0
const EPS: float = 0.08


func _init() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] ", label)
	else:
		_fails.append(label)
		print("[FAIL] ", label)


func _pframes(n: int) -> void:
	for _i in range(n):
		await physics_frame


func _spawn_unit(uid: String, pos: Vector3) -> Node3D:
	var ud: Resource = _am.call("get_unit_data", uid)
	return _am.call("_spawn_single_unit_returning", ud, pos) as Node3D


func _clear() -> void:
	_am.call("clear_arena")


func _run() -> void:
	_am = root.get_node("ArenaManager")
	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _pframes(10)
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)

	var hero: Node3D = _am.get("hero") as Node3D
	hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# =========================================================================
	# B. corrupt_mire CD=7s + 離圈 2.0s 殘留（移速 0.60 / 攻速 0.70 / 離圈不鎖位移技）
	# =========================================================================
	var ud_em: UnitData = _am.call("get_unit_data", "enemy_mage") as UnitData
	_check(absf(ud_em.get_skill_float("corrupt_mire", "cd", 0.0) - 7.0) < 0.01, "B1 enemy_mage corrupt_mire CD=7.0s")

	_clear()
	await _pframes(2)
	var sh: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	sh.set("is_dummy_passive", true)
	sh.set("is_dummy_immortal", true)
	var sm_sh: StatusManager = sh.get("status_manager") as StatusManager
	sm_sh.apply_corrupt_mire(0.25, false, false, false, 0.30)
	_check(sm_sh.has_status("corrupt_mire") and sm_sh.has_status("corrupt_mire_linger"), "B2 AI 套用泥沼同時掛上 corrupt_mire 與 corrupt_mire_linger")
	_check(sm_sh.is_movement_skill_locked(), "B3 區內 corrupt_mire 鎖定 AI 位移技")
	await _pframes(20)  # 0.33s > 0.25s，corrupt_mire 過期、linger 仍在
	_check((not sm_sh.has_status("corrupt_mire")) and sm_sh.has_status("corrupt_mire_linger"), "B4 離圈 0.33s 後 corrupt_mire 消失、corrupt_mire_linger 持續")
	_check(not sm_sh.is_movement_skill_locked(), "B5 離圈殘留期間不鎖定位移技")
	_check(absf(sm_sh.get_move_speed_multiplier() - 0.60) < 0.02 and absf(sm_sh.get_attack_speed_multiplier() - 0.70) < 0.02, "B6 殘留期間維持 -40% 移速(%.2f) 與 -30% 攻速(%.2f)" % [sm_sh.get_move_speed_multiplier(), sm_sh.get_attack_speed_multiplier()])
	# 最強來源不疊加
	sm_sh.apply_status("chill", 3.0, 0.0, 1.0, false)
	_check(absf(sm_sh.get_move_speed_multiplier() - 0.60) < 0.02 and absf(sm_sh.get_attack_speed_multiplier() - 0.70) < 0.02, "B7 殘留減速與冰緩取最強不疊加")
	# 主角不掛殘留、Boss 免疫
	var sm_hero: StatusManager = hero.get("status_manager") as StatusManager
	sm_hero.clear_all()
	sm_hero.apply_corrupt_mire(0.25, true, false, false, 0.30)
	_check(sm_hero.has_status("corrupt_mire") and (not sm_hero.has_status("corrupt_mire_linger")), "B8 主角不掛 corrupt_mire_linger")
	var boss: Node3D = _spawn_unit("boss_warden", Vector3(6.0, 0.0, 6.0))
	boss.set("is_dummy_passive", true)
	var sm_boss: StatusManager = boss.get("status_manager") as StatusManager
	sm_boss.apply_corrupt_mire(0.25, false, true, false, 0.30)
	_check((not sm_boss.has_status("corrupt_mire")) and (not sm_boss.has_status("corrupt_mire_linger")), "B9 Boss 免疫泥沼與殘留")

	# =========================================================================
	# 1. Blink 修復：優先落己方前排重心後方 2-3m、絕不越前排、背後威脅改側閃、邊界內縮 0.35、前排全滅往己方側
	# =========================================================================
	_clear()
	await _pframes(2)
	var mage: Node3D = _spawn_unit("enemy_mage", Vector3(6.0, 0.0, 0.0))
	var sp1: Node3D = _spawn_unit("enemy_shield", Vector3(4.0, 0.0, -1.0))
	var sp2: Node3D = _spawn_unit("enemy_shield", Vector3(4.0, 0.0, 1.0))
	sp1.set("is_dummy_passive", true)
	sp2.set("is_dummy_passive", true)
	var front_threat: Node3D = _spawn_unit("ally_shield", Vector3(4.2, 0.0, 0.0))
	front_threat.set("is_dummy_passive", true)
	await _pframes(1)
	var b1: Dictionary = mage.call("compute_mage_blink_safe_point") as Dictionary
	_check(bool(b1.get("ok", false)), "1a 有己方槍兵前排時算出 Blink 安全點")
	var bp1: Vector3 = b1["pos"] as Vector3
	_check(bp1.x >= 4.0 and bp1.x >= 6.0 - 0.1 and bp1.x <= 11.5, "1b Blink 落點絕不越過己方前排 (x=%.2f >= 4.00)" % bp1.x)
	_check(bool(_am.call("is_inside_arena_oval", bp1, 0.34)), "1c Blink 落點經競技場橢圓邊界內縮 0.35 clamp")

	# 背後威脅（刺客瞬移至術士身後 +X）-> 側閃且不越過己方前排
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(6.0, 0.0, 0.0))
	var sp3: Node3D = _spawn_unit("enemy_shield", Vector3(3.0, 0.0, 0.0))
	sp3.set("is_dummy_passive", true)
	var back_threat: Node3D = _spawn_unit("ally_assassin", Vector3(7.8, 0.0, 0.0))
	back_threat.set("is_dummy_passive", true)
	await _pframes(1)
	var b2: Dictionary = mage.call("compute_mage_blink_safe_point") as Dictionary
	var bp2: Vector3 = b2["pos"] as Vector3
	_check(bool(b2.get("ok", false)) and absf(bp2.z - mage.global_position.z) >= 2.5 and bp2.x >= 3.0, "1d 背後威脅時改向側向閃現且不越過己方前排 (pos=(%.2f, %.2f))" % [bp2.x, bp2.z])

	# 前排全滅 -> 背離最近威脅且往己方側 (+X)
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(0.0, 0.0, 0.0))
	var solo_threat: Node3D = _spawn_unit("ally_shield", Vector3(-1.8, 0.0, 0.2))
	solo_threat.set("is_dummy_passive", true)
	await _pframes(1)
	var b3: Dictionary = mage.call("compute_mage_blink_safe_point") as Dictionary
	var bp3: Vector3 = b3["pos"] as Vector3
	_check(bool(b3.get("ok", false)) and bp3.x > mage.global_position.x + 2.0, "1e 前排全滅時背離威脅並朝己方側(+X)閃現 (x=%.2f)" % bp3.x)

	# =========================================================================
	# 2. corrupt_burst CD 自前搖起手起算（2.70s 收招結束時剩餘 CD ≈ 3.8s，總週期 6.5s）
	# =========================================================================
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(5.0, 0.0, 0.0))
	var tank: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	tank.set("is_dummy_passive", true)
	tank.set("is_dummy_immortal", true)
	var nontank: Node3D = _spawn_unit("ally_spearman", Vector3(0.5, 0.0, 0.5))
	nontank.set("is_dummy_passive", true)
	nontank.set("is_dummy_immortal", true)
	mage.set("mob_attack_cd_jitter_max", 0.0)
	mage.call("_start_mage_burst", tank)
	var cd_at_start: float = float((mage.get("_skill_cooldowns") as Dictionary).get("corrupt_burst", 0.0))
	_check(absf(cd_at_start - 6.5) < 0.05, "2a corrupt_burst 前搖起手立即進 6.5s CD（實測 %.2fs）" % cd_at_start)
	while not str(mage.get("_active_action_name")).is_empty():
		await physics_frame
	var cd_at_end: float = float((mage.get("_skill_cooldowns") as Dictionary).get("corrupt_burst", 0.0))
	_check(absf(cd_at_end - 3.8) < 0.25, "2b corrupt_burst 2.70s 收招完畢後剩餘 CD ≈3.8s（實測 %.2fs，完整週期 6.5s）" % cd_at_end)

	# =========================================================================
	# 3. 腐蝕破甲 corrupt_armor_break（僅 is_tank、+25% 全來源受傷、6.5s、不疊加、Sprite3D VFX）
	# =========================================================================
	var sm_tank: StatusManager = tank.get("status_manager") as StatusManager
	var sm_nt: StatusManager = nontank.get("status_manager") as StatusManager
	_check(sm_tank.has_status("corrupt_armor_break"), "3a corrupt_burst 命中 is_tank 掛上 corrupt_armor_break")
	_check(not sm_nt.has_status("corrupt_armor_break"), "3b corrupt_burst 命中非坦不掛 corrupt_armor_break")
	var rem_cab: float = float((sm_tank.active_statuses.get("corrupt_armor_break", {}) as Dictionary).get("remaining", 0.0))
	_check(rem_cab > 4.5 and rem_cab <= 6.5, "3c corrupt_armor_break 持續 6.5s（burst 收招後剩餘 %.2fs）" % rem_cab)
	_check(absf(sm_tank.get_vulnerability_multiplier() - 1.25) < 0.01, "3d corrupt_armor_break 提供全來源 +25% 易傷（實測 %.2fx）" % sm_tank.get_vulnerability_multiplier())
	var app_cab: Dictionary = sm_tank.get_status_applier("corrupt_armor_break")
	_check(str(app_cab.get("unit_id", "")) == "enemy_mage", "3e get_status_applier 正確歸屬 enemy_mage")
	# 與聖焰 armor_break 取最強不疊加
	sm_tank.apply_status("armor_break", 5.0, 0.0, 1.0, false)
	_check(absf(sm_tank.get_vulnerability_multiplier() - 1.25) < 0.01, "3f corrupt_armor_break 與 armor_break 取最強不疊加（實測 %.2fx）" % sm_tank.get_vulnerability_multiplier())
	var vfx_sp: Variant = tank.get("_corrupt_armor_break_vfx_sprite")
	_check(vfx_sp != null and is_instance_valid(vfx_sp) and (vfx_sp is Sprite3D) and bool(vfx_sp.visible), "3g 破甲狀態顯示 Sprite3D debuff VFX（無 Mesh 佔位）")

	# =========================================================================
	# 4. 實戰 CSV v1.1 驗證 4 項新指標
	# =========================================================================
	_clear()
	await _pframes(2)
	hero.global_position = _am.call("get_hero_spawn_position")
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("start_battle",
		{"ally_shield": 2, "ally_spearman": 3, "ally_archer": 2},
		{"enemy_mage": 2, "enemy_shield": 1, "enemy_villager": 3}
	)
	Engine.time_scale = 6.0
	for _i in range(60 * 40):
		await physics_frame
		if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
			break
	Engine.time_scale = 1.0
	await _pframes(3)
	var csv_path: String = str(_am.get("last_formation_csv_path"))
	var csv_text: String = FileAccess.get_file_as_string(csv_path) if FileAccess.file_exists(csv_path) else ""
	_check(
		csv_text.contains("result,mage_blink_casts,")
		and csv_text.contains("result,mage_armor_break_applications,")
		and csv_text.contains("result,mage_armor_break_bonus_dmg,")
		and csv_text.contains("result,mage_mire_linger_unit_sec,"),
		"4a CSV v1.1 包含 4 項 MAGE-03 指標"
	)
	var tel: Variant = _am.get("stage_telemetry")
	print("[MAGE-03 SAMPLE] ab_apps=%d ab_bonus=%.1f mire_linger=%.2f blink=%d burst=%d" % [
		int(tel.get("mage_armor_break_applications")),
		float(tel.get("mage_armor_break_bonus_dmg")),
		float(tel.get("mage_mire_linger_unit_sec")),
		int(tel.get("mage_blink_casts")),
		int(tel.get("mage_burst_casts"))
	])
	_check(int(tel.get("mage_armor_break_applications")) > 0 and float(tel.get("mage_armor_break_bonus_dmg")) > 0.0 and float(tel.get("mage_mire_linger_unit_sec")) > 0.0, "4b 實戰觸發破甲次數、破甲增傷與泥沼殘留單位秒數")

	print("========================================")
	print("[check_mage_03] PASS=%d  FAIL=%d" % [_passes, _fails.size()])
	if not _fails.is_empty():
		for f in _fails:
			print("  FAILED: ", f)
	quit(0 if _fails.is_empty() else 1)




