extends SceneTree
## SHIELD-02 腐化盾兵（enemy_shield）完整自動驗收腳本（9 項規格驗證 + 陣列實測 CSV）
## 用法：godot --headless --path . --script res://tools/check_shield_02.gd

var _am: Node = null
var _fails: Array[String] = []
var _passes: int = 0

func _init() -> void:
	call_deferred("_run")

func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] ", label)
	else:
		_fails.append(label)
		print("[FAIL] ", label)

# SHIELD-01-HF2 量測輔助：累計目標掉血量；木樁閒置回血（HP 上升）不計入
func _hf2_track(u: Node3D, trk: Dictionary) -> void:
	var hp: float = float(u.get("current_hp"))
	if hp < float(trk["prev"]):
		trk["lost"] = float(trk["lost"]) + float(trk["prev"]) - hp
	trk["prev"] = hp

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
	# 1. 時間軸判定點誤差 <= ±0.05s（M1 / M2 / M3 / 衝鋒 / 舉盾）
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var dummy: Node3D = _spawn_unit("ally_spearman", Vector3(1.6, 0.0, 0.0))
	dummy.set("is_dummy_passive", true)
	dummy.set("is_dummy_immortal", true)
	cs.set("current_target", dummy)
	cs.set("_facing_dir", Vector3.RIGHT)
	await _pframes(1)

	# M1: 0.35s hit, 1.10s total
	cs.call("_start_shield_v2_m1", dummy)
	var t_m1: float = 0.0
	var m1_hit_t: float = -1.0
	while not str(cs.get("_active_action_name")).is_empty() and t_m1 < 3.0:
		await physics_frame
		t_m1 += maxf(0.0001, Engine.time_scale) / 60.0
		if m1_hit_t < 0.0 and bool(cs.get("_action_fired")):
			m1_hit_t = t_m1
	_check(absf(m1_hit_t - 0.35) <= 0.05, "1a M1 判定時間 ≈0.35s（實測 %.3fs）" % m1_hit_t)
	_check(absf(t_m1 - 1.10) <= 0.05, "1b M1 總長 ≈1.10s（實測 %.3fs）" % t_m1)

	# M2: 2.00 / 2.55 / 3.10s hits, 4.60s total
	cs.global_position = Vector3(0.0, 0.0, 0.0)
	dummy.global_position = Vector3(2.2, 0.0, 0.0)
	cs.set("_facing_dir", Vector3.RIGHT)
	cs.call("_start_shield_v2_m2", dummy)
	var t_m2: float = 0.0
	var m2_hits: Array[float] = [-1.0, -1.0, -1.0]
	while not str(cs.get("_active_action_name")).is_empty() and t_m2 < 8.0:
		await physics_frame
		t_m2 += maxf(0.0001, Engine.time_scale) / 60.0
		var mask: int = int(cs.get("_s2_hit_mask"))
		for k in range(3):
			if m2_hits[k] < 0.0 and (mask & (1 << (k + 1))) != 0:
				m2_hits[k] = t_m2
	_check(absf(m2_hits[0] - 2.00) <= 0.05, "1c M2 第1段 ≈2.00s（實測 %.3fs）" % m2_hits[0])
	_check(absf(m2_hits[1] - 2.55) <= 0.05, "1d M2 第2段 ≈2.55s（實測 %.3fs）" % m2_hits[1])
	_check(absf(m2_hits[2] - 3.10) <= 0.05, "1e M2 第3段 ≈3.10s（實測 %.3fs）" % m2_hits[2])
	_check(absf(t_m2 - 4.60) <= 0.05, "1f M2 總長 ≈4.60s（實測 %.3fs）" % t_m2)

	# M3: 2.50s hit, 4.00s total
	cs.global_position = Vector3(0.0, 0.0, 0.0)
	dummy.global_position = Vector3(2.2, 0.0, 0.0)
	cs.set("_facing_dir", Vector3.RIGHT)
	cs.call("_start_shield_v2_m3", dummy)
	var t_m3: float = 0.0
	var m3_hit_t: float = -1.0
	while not str(cs.get("_active_action_name")).is_empty() and t_m3 < 7.0:
		await physics_frame
		t_m3 += maxf(0.0001, Engine.time_scale) / 60.0
		if m3_hit_t < 0.0 and bool(cs.get("_action_fired")):
			m3_hit_t = t_m3
	_check(absf(m3_hit_t - 2.50) <= 0.05, "1g M3 判定時間 ≈2.50s（實測 %.3fs）" % m3_hit_t)
	_check(absf(t_m3 - 4.00) <= 0.05, "1h M3 總長 ≈4.00s（實測 %.3fs）" % t_m3)

	# shield_slam: 0.30s windup -> dash 5.0m at 9.5 m/s (~0.526s) -> wave at ~0.826s
	cs.global_position = Vector3(-4.0, 0.0, 0.0)
	dummy.global_position = Vector3(12.0, 0.0, 0.0)
	cs.set("_facing_dir", Vector3.RIGHT)
	cs.call("_start_corrupt_shield_slam", dummy)
	var t_sl: float = 0.0
	var sl_dash_t: float = -1.0
	while not str(cs.get("_active_action_name")).is_empty() and t_sl < 3.0:
		await physics_frame
		t_sl += maxf(0.0001, Engine.time_scale) / 60.0
		if sl_dash_t < 0.0 and str(cs.get("_cs_slam_phase")) == "dash":
			sl_dash_t = t_sl
	_check(absf(sl_dash_t - 0.30) <= 0.05, "1i 衝鋒前搖結束 ≈0.30s（實測 %.3fs）" % sl_dash_t)
	_check(absf(t_sl - 0.826) <= 0.05, "1j 衝鋒滿距 5m 觸發波 ≈0.826s（實測 %.3fs）" % t_sl)

	# raise_shield: 4.00s natural end, 12.0s CD
	cs.call("_start_corrupt_raise_shield")
	var t_g: float = 0.0
	while bool(cs.get("_cs_guard_active")) and t_g < 7.0:
		await physics_frame
		t_g += maxf(0.0001, Engine.time_scale) / 60.0
	_check(absf(t_g - 4.00) <= 0.05, "1k 舉盾自然結束 ≈4.00s（實測 %.3fs）" % t_g)
	_check(absf(float((cs.get("_skill_cooldowns") as Dictionary).get("raise_shield", 0.0)) - 12.0) <= 0.1, "1l 舉盾自然結束起算 12s CD")

	# =========================================================================
	# 2. 零友傷（腐化盾兵 M1/M2/M3/衝鋒/光環皆不傷敵方友軍）
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs2: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var e_vil2: Node3D = _spawn_unit("enemy_villager", Vector3(1.2, 0.0, 0.0))
	e_vil2.set("is_dummy_passive", true)
	var vil2_hp0: float = float(e_vil2.get("current_hp"))
	cs2.set("_facing_dir", Vector3.RIGHT)
	cs2.set("_action_dir", Vector3.RIGHT)
	cs2.call("_deliver_shield_sector_hit", 1.5, 1.0, 0.8, 2.4, 135.0)
	cs2.call("_fire_corrupt_shield_slam_wave")
	await _pframes(40)
	_check(absf(float(e_vil2.get("current_hp")) - vil2_hp0) < 0.01, "2a 腐化盾兵零友傷（敵方村民 HP %.1f -> %.1f）" % [vil2_hp0, float(e_vil2.get("current_hp"))])

	# =========================================================================
	# 3. 累積破盾（144.0）：達標不先疊層、清嘲諷、歸零層數、1.5s +25%、12s CD；DoT/零傷不累計；10x15 累加必破
	# =========================================================================
	_clear()
	await _pframes(2)
	_am.stage_telemetry.start_stage({"stage": "formation", "weapon": "katana"})
	var cs3: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var a3: Node3D = _spawn_unit("ally_spearman", Vector3(-2.0, 0.0, 0.0))
	a3.set("is_dummy_passive", true)
	cs3.call("_start_corrupt_raise_shield")
	_check(a3.get("forced_taunt_target") == cs3, "3a 360° 舉盾嘲諷背後友軍小兵")
	# DoT 與零傷不累計也不疊層
	var p_dot3 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 200.0, 0.0, false, 0.0)
	cs3.call("receive_damage", p_dot3)
	var p_zero3 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 0.0, 0.0, true, 0.0)
	cs3.call("receive_damage", p_zero3)
	_check(bool(cs3.get("_cs_guard_active")) and absf(float(cs3.get("_cs_guard_raw_cumul"))) < 0.01 and int(cs3.get("_cs_aura_stacks")) == 0, "3b DoT 與零傷不累計也不疊層")
	# 9 下 15 點 = 135 < 144（未破，疊至上限 5 層）
	var p_15 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 15.0, 0.0, true, 0.0)
	for _i in range(9):
		cs3.call("receive_damage", p_15)
	_check(bool(cs3.get("_cs_guard_active")) and absf(float(cs3.get("_cs_guard_raw_cumul")) - 135.0) < 0.01 and int(cs3.get("_cs_aura_stacks")) == 5, "3c 9×15=135<144 未破且疊滿 5 層")
	# 第 10 下 15 點 = 150 >= 144 → 強制破盾，清層數、清嘲諷、1.5s 失衡 +25% 易傷、12s CD
	cs3.call("receive_damage", p_15)
	_check(not bool(cs3.get("_cs_guard_active")), "3d 第10下 150>=144 累積破盾")
	_check(int(cs3.get("_cs_aura_stacks")) == 0 and float(cs3.get("_cs_aura_stack_timer")) <= 0.0, "3e 破盾立即歸零層數且不先疊層")
	_check(a3.get("forced_taunt_target") == null and float(a3.get("taunt_timer")) <= 0.0, "3f 破盾清除嘲諷")
	_check(absf(float(cs3.get("_counter_stagger_timer")) - 1.5) <= 0.05, "3g 破盾進入 1.5s 失衡（%.2fs）" % float(cs3.get("_counter_stagger_timer")))
	var d3_v: float = float(cs3.call("receive_damage", DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 100.0, 0.0, true, 0.0)))
	_check(absf(d3_v - 125.0) <= 0.5, "3h 破盾期間 +25%% 易傷（100 → %.1f）" % d3_v)
	_check(absf(float((cs3.get("_skill_cooldowns") as Dictionary).get("raise_shield", 0.0)) - 12.0) <= 0.1, "3i 破盾進入 12s CD")
	_check(int(_am.stage_telemetry.corrupt_shield_guard_breaks) == 1, "3j 遙測 corrupt_shield_guard_breaks=1")
	# 單發 144 直接破盾也不先疊層
	cs3.set("_skill_cooldowns", {})
	cs3.set("_counter_stagger_timer", 0.0)
	cs3.call("_start_corrupt_raise_shield")
	cs3.call("receive_damage", DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 144.0, 0.0, true, 0.0))
	_check(not bool(cs3.get("_cs_guard_active")) and int(cs3.get("_cs_aura_stacks")) == 0, "3k 單發 144 直接破盾不先疊層（stacks=0）")
	_am.stage_telemetry.active = false

	# =========================================================================
	# 4. 疊層（+1/次，上限 5，刷新 6s）；自然結束後 6s 餘威吃硬控/高傷不清層，死亡才清層
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs4: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	cs4.call("_start_corrupt_raise_shield")
	var p_10 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 10.0, 0.0, true, 0.0)
	for _i in range(6):
		cs4.call("receive_damage", p_10)
	_check(int(cs4.get("_cs_aura_stacks")) == 5 and absf(float(cs4.get("_cs_aura_stack_timer")) - 6.0) <= 0.05, "4a 6次有效命中疊層封頂 5 且刷新 6.0s")
	# 讓舉盾自然結束（直接設 timer=0.01 跑 2 幀）
	cs4.set("_cs_guard_timer", 0.005)
	await _pframes(3)
	_check(not bool(cs4.get("_cs_guard_active")) and int(cs4.get("_cs_aura_stacks")) == 5, "4b 舉盾自然結束保留 5 層進入餘威期")
	# 餘威期吃硬控(stun)與高傷(300)不清層
	(cs4.get("status_manager") as Node).call("apply_status", "stun", 1.0)
	cs4.call("receive_damage", DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 300.0, 0.0, true, 3.0))
	_check(int(cs4.get("_cs_aura_stacks")) == 5, "4c 餘威期吃硬控與高傷不清層（stacks=5）")
	# 死亡才清層
	var p_kill4 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 9999.0, 0.0, true, 0.0)
	p_kill4.ignore_damage_reduction = true
	cs4.call("receive_damage", p_kill4)
	_check(bool(cs4.get("is_dead")) and int(cs4.get("_cs_aura_stacks")) == 0, "4d 死亡清除層數（stacks=0）")

	# =========================================================================
	# 5. 硬控（暈眩／冰凍／kb>=2）直接破盾；人類盾兵盾擊波與 M3 可破腐化盾兵舉盾
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs5: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var sh5: Node3D = _spawn_unit("ally_shield", Vector3(-1.8, 0.0, 0.0))
	sh5.set("_facing_dir", Vector3.RIGHT)
	# 5a 暈眩破盾
	cs5.call("_start_corrupt_raise_shield")
	(cs5.get("status_manager") as Node).call("apply_status", "stun", 1.0)
	_check(not bool(cs5.get("_cs_guard_active")), "5a 暈眩直接破盾")
	# 5b 冰凍破盾
	cs5.set("_skill_cooldowns", {})
	(cs5.get("status_manager") as Node).call("remove_status", "stun")
	cs5.call("_start_corrupt_raise_shield")
	(cs5.get("status_manager") as Node).call("apply_status", "freeze", 1.0)
	_check(not bool(cs5.get("_cs_guard_active")), "5b 冰凍直接破盾")
	# 5c 人類盾兵盾擊波(kb=2.5)直接破盾
	cs5.set("_skill_cooldowns", {})
	(cs5.get("status_manager") as Node).call("remove_status", "freeze")
	cs5.call("_start_corrupt_raise_shield")
	sh5.call("_start_raise_shield_v2")
	sh5.call("_end_shield_v2_guard_with_wave")
	_check(not bool(cs5.get("_cs_guard_active")), "5c 人類盾兵盾擊波(kb=2.5)直接破腐化盾兵舉盾")
	# 5d 人類盾兵 M3(kb=4.5)直接破盾
	cs5.set("_skill_cooldowns", {})
	cs5.global_position = Vector3(0.0, 0.0, 0.0)
	sh5.global_position = Vector3(-1.8, 0.0, 0.0)
	sh5.set("_facing_dir", Vector3.RIGHT)
	cs5.call("_start_corrupt_raise_shield")
	sh5.call("_start_shield_v2_m3", cs5)
	sh5.set("_action_timer", 2.49)
	await _pframes(5)
	_check(not bool(cs5.get("_cs_guard_active")), "5d 人類盾兵 M3(kb=4.5)直接破腐化盾兵舉盾")

	# =========================================================================
	# 6. 光環：公式正確（滿層每跳 9.0）、雙腐化盾兵不疊加取最強、緩速不疊加、主角吃／Boss 免疫、走 StatusManager
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs6_low: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var cs6_hi: Node3D = _spawn_unit("enemy_shield", Vector3(0.5, 0.0, 0.5))
	cs6_low.set("is_dummy_passive", true)
	cs6_hi.set("is_dummy_passive", true)
	cs6_low.set("_cs_aura_stacks", 0)
	cs6_hi.set("_cs_aura_stacks", 5)
	cs6_hi.set("_cs_aura_stack_timer", 6.0)
	# ally_shield max_hp=1380 -> 1380*0.015=20.7 -> clamp 12.0 DPS -> 5層 18.0 DPS -> 每跳 9.0
	var tgt6: Node3D = _spawn_unit("ally_shield", Vector3(1.5, 0.0, 0.0))
	tgt6.set("is_dummy_passive", true)
	hero.global_position = Vector3(-1.5, 0.0, 0.0)
	await _pframes(20)
	var sm_tgt6: Node = tgt6.get("status_manager")
	var sm_hero: Node = hero.get("status_manager")
	var dot_entry: Dictionary = (sm_tgt6.get("active_statuses") as Dictionary).get("corrupt_aura_dot", {}) as Dictionary
	var tick_val: float = float(dot_entry.get("tick_damage", 0.0))
	_check(absf(tick_val - 9.0) <= 0.05, "6a 雙腐化盾兵(0層+5層)不疊加取最強，滿層每跳 9.0（實測 %.2f）" % tick_val)
	var spd_t6: float = float(sm_tgt6.call("get_move_speed_multiplier"))
	_check(absf(spd_t6 - 0.85) <= 0.01, "6b 雙腐化盾兵緩速不疊加固定 0.85（實測 %.3f）" % spd_t6)
	# 再疊 slow_30(-30%) 時應取最強 0.70，不可乘成 0.70*0.85=0.595
	sm_tgt6.call("apply_status", "slow_30", 2.0)
	var spd_t6_comb: float = float(sm_tgt6.call("get_move_speed_multiplier"))
	_check(absf(spd_t6_comb - 0.70) <= 0.01, "6c 緩速與其他緩速(slow_30)不疊加取最強 0.70（實測 %.3f）" % spd_t6_comb)
	var spd_hero: float = float(sm_hero.call("get_move_speed_multiplier"))
	_check(absf(spd_hero - 0.85) <= 0.01, "6d 主角吃光環 -15%% 緩速（實測 %.3f）" % spd_hero)
	# Boss 免疫緩速（借檢查 is_boss 判斷）
	var boss6: Node3D = _spawn_unit("boss_warden", Vector3(1.5, 0.0, 1.0))
	boss6.set("is_dummy_passive", true)
	boss6.add_to_group("ally_units")
	await _pframes(20)
	var sm_boss6: Node = boss6.get("status_manager")
	_check(not bool(sm_boss6.call("has_status", "corrupt_aura_slow")), "6e Boss 免疫光環緩速")
	hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# =========================================================================
	# 7. 衝鋒：撞敵觸發 210°/3.2m 波、撞友軍穿過、被打斷/死亡取消波且 CD/鎖正確
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs7: Node3D = _spawn_unit("enemy_shield", Vector3(-3.0, 0.0, 0.0))
	var ally_vil7: Node3D = _spawn_unit("enemy_villager", Vector3(-1.5, 0.0, 0.0))
	var enemy_sp7: Node3D = _spawn_unit("ally_spearman", Vector3(0.5, 0.0, 0.0))
	ally_vil7.set("is_dummy_passive", true)
	enemy_sp7.set("is_dummy_passive", true)
	var av7_hp0: float = float(ally_vil7.get("current_hp"))
	var esp7_hp0: float = float(enemy_sp7.get("current_hp"))
	cs7.set("_facing_dir", Vector3.RIGHT)
	cs7.call("_start_corrupt_shield_slam", enemy_sp7)
	for _i in range(120):
		await physics_frame
		if str(cs7.get("_active_action_name")).is_empty():
			break
	_check(float(enemy_sp7.get("current_hp")) < esp7_hp0 and absf(float(ally_vil7.get("current_hp")) - av7_hp0) < 0.01, "7a 衝鋒穿過友軍並於撞敵後觸發震擊波（敵傷 %.1f，友傷 0）" % (esp7_hp0 - float(enemy_sp7.get("current_hp"))))
	_check(absf(float((cs7.get("_skill_cooldowns") as Dictionary).get("shield_slam", 0.0)) - 12.0) <= 0.2 and float(cs7.get("_shield_shared_lock_timer")) > 2.0, "7b 衝鋒結束觸發 12s CD 與 2.5s 共用鎖")
	# 打斷取消震擊波
	cs7.set("_skill_cooldowns", {})
	cs7.set("_shield_shared_lock_timer", 0.0)
	var esp7_hp1: float = float(enemy_sp7.get("current_hp"))
	cs7.call("_start_corrupt_shield_slam", enemy_sp7)
	await _pframes(5)
	(cs7.get("status_manager") as Node).call("apply_status", "stun", 1.0)
	await _pframes(5)
	# SHIELD-01-HF2：光環半徑 3→6m 後，ally_spearman（距腐化盾約 3.5m）會吃到光環 DoT；
	# 此處只確認「震擊波（32 傷）沒有觸發」，容許光環 DoT（每跳約 2.7）。
	var esp7_drop: float = esp7_hp1 - float(enemy_sp7.get("current_hp"))
	print("7c 打斷期間 ally_spearman 掉血 %.2f（震擊波為 32）" % esp7_drop)
	_check(str(cs7.get("_active_action_name")).is_empty() and esp7_drop >= -0.01 and esp7_drop < 16.0 and absf(float((cs7.get("_skill_cooldowns") as Dictionary).get("shield_slam", 0.0)) - 12.0) <= 0.2, "7c 衝鋒前搖被硬控打斷取消波並進 12s CD")

	# =========================================================================
	# 8. MH AI：>=30 次出招、無 3 招循環重複、M2 可用選中率 25%~65%、中距離衝鋒優先
	# =========================================================================
	_clear()
	await _pframes(2)
	var cs8_mid: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	var d8_mid: Node3D = _spawn_unit("ally_spearman", Vector3(5.0, 0.0, 0.0))
	d8_mid.set("is_dummy_passive", true)
	cs8_mid.global_position = Vector3(0.0, 0.0, 0.0)
	d8_mid.global_position = Vector3(5.7, 0.0, 0.0)
	cs8_mid.set("current_target", d8_mid)
	cs8_mid.set("_facing_dir", Vector3.RIGHT)
	cs8_mid.set("_skill_cooldowns", {"shield_slam": 0.0, "raise_shield": 0.0, "shield_cleave_270": 0.0, "shield_heavy_slam": 0.0})
	cs8_mid.set("_shield_shared_lock_timer", 0.0)
	cs8_mid.set("shield_v2_record_decisions", true)
	await _pframes(15)
	var mid_log: Array = cs8_mid.get("_shield_v2_decision_log") as Array
	_check(mid_log.size() > 0 and str(mid_log[0]) == "slam", "8a 中距離(net_dist=%.2fm)衝鋒優先（首選=%s）" % [float(cs8_mid.call("_compute_net_distance", d8_mid)), str(mid_log[0]) if mid_log.size() > 0 else "none"])

	var all_seq: Array[String] = []
	var m2_avail_total: int = 0
	var m2_picked_total: int = 0
	Engine.time_scale = 4.0
	for round_i in range(5):
		_clear()
		await _pframes(2)
		var ai_cs: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
		var ai_d: Node3D = _spawn_unit("ally_spearman", Vector3(1.6 if round_i % 2 == 0 else 2.5, 0.0, 0.0))
		ai_d.set("is_dummy_passive", true)
		ai_d.set("is_dummy_immortal", true)
		ai_cs.set("shield_v2_record_decisions", true)
		ai_cs.set("current_target", ai_d)
		for _f in range(60 * 18):
			await physics_frame
			if not is_instance_valid(ai_cs) or bool(ai_cs.get("is_dead")):
				break
			if (ai_cs.get("_shield_v2_decision_log") as Array).size() >= 18:
				break
		var rlog: Array = ai_cs.get("_shield_v2_decision_log") as Array
		for x in rlog:
			all_seq.append(str(x))
		m2_avail_total += int(ai_cs.get("_shield_v2_m2_avail_decisions"))
		m2_picked_total += int(ai_cs.get("_shield_v2_m2_picked_when_avail"))
	Engine.time_scale = 1.0
	var has_fixed_cycle: bool = false
	for i in range(0, maxi(0, all_seq.size() - 8)):
		var a0: String = all_seq[i]
		var a1: String = all_seq[i + 1]
		var a2: String = all_seq[i + 2]
		if a0 != a1 and a1 != a2 and a0 != a2:
			if all_seq[i + 3] == a0 and all_seq[i + 4] == a1 and all_seq[i + 5] == a2 and all_seq[i + 6] == a0 and all_seq[i + 7] == a1 and all_seq[i + 8] == a2:
				has_fixed_cycle = true
				break
	var m2_ratio: float = float(m2_picked_total) / float(maxi(1, m2_avail_total))
	print("8 AI 序列（共 %d 次）：%s" % [all_seq.size(), ",".join(all_seq.slice(0, mini(35, all_seq.size())))])
	print("8 M2 可用決策：%d / %d = %.1f%%" % [m2_picked_total, m2_avail_total, m2_ratio * 100.0])
	_check(all_seq.size() >= 30, "8b 收集 >=30 次決策（實測 %d）" % all_seq.size())
	_check(not has_fixed_cycle, "8c 無固定 3 招循環重複")
	_check(m2_avail_total > 0 and m2_ratio >= 0.25 and m2_ratio <= 0.65, "8d M2 可用選中率在 25%%~65%%（實測 %.1f%%, %d/%d）" % [m2_ratio * 100.0, m2_picked_total, m2_avail_total])

	# =========================================================================
	# 9. 遙測分流：shield_* 與 corrupt_shield_* 獨立計數零重複
	# =========================================================================
	_clear()
	await _pframes(2)
	_am.stage_telemetry.start_stage({"stage": "formation", "weapon": "katana"})
	var sh9: Node3D = _spawn_unit("ally_shield", Vector3(-2.0, 0.0, 0.0))
	var cs9: Node3D = _spawn_unit("enemy_shield", Vector3(2.0, 0.0, 0.0))
	sh9.call("_start_shield_v2_m1", cs9)
	sh9.call("_start_shield_v2_m2", cs9)
	sh9.call("_start_shield_v2_m3", cs9)
	cs9.call("_start_shield_v2_m1", sh9)
	cs9.call("_start_shield_v2_m2", sh9)
	cs9.call("_start_shield_v2_m3", sh9)
	_check(int(_am.stage_telemetry.shield_m1_casts) == 1 and int(_am.stage_telemetry.shield_m2_casts) == 1 and int(_am.stage_telemetry.shield_m3_casts) == 1, "9a 人類盾兵僅計入 shield_m1/m2/m3=1/1/1")
	_check(int(_am.stage_telemetry.corrupt_shield_m1_casts) == 1 and int(_am.stage_telemetry.corrupt_shield_m2_casts) == 1 and int(_am.stage_telemetry.corrupt_shield_m3_casts) == 1, "9b 腐化盾兵僅計入 corrupt_shield_m1/m2/m3=1/1/1")
	_am.stage_telemetry.active = false

	# =========================================================================
	# 11. SHIELD-01-HF2：腐化盾兵倍率、光環半徑 6m、M2 敵群瞄準、270° 地面預警
	# =========================================================================
	Engine.time_scale = 1.0
	_clear()
	await _pframes(2)
	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	var ud_c: Resource = _am.call("get_unit_data", "enemy_shield")
	_check(absf(float(ud_c.get("base_damage")) - 16.0) < 0.001, "11a 腐化盾兵 base_damage = 16（實測 %.2f）" % float(ud_c.get("base_damage")))
	var sk_c: Dictionary = ud_c.get("skills") as Dictionary
	_check(absf(float((sk_c["shield_quick_swing"] as Dictionary)["mult"]) - 3.375) < 0.001 and absf(float((sk_c["shield_cleave_270"] as Dictionary)["mult"]) - 3.0) < 0.001 and absf(float((sk_c["shield_heavy_slam"] as Dictionary)["mult"]) - 6.75) < 0.001, "11b enemy_shield.tres 倍率 M1/M2/M3 = 3.375/3.0/6.75")
	var m2c: Dictionary = sk_c["shield_cleave_270"] as Dictionary
	var m3c: Dictionary = sk_c["shield_heavy_slam"] as Dictionary
	_check(absf(float(m2c["radius"]) - 2.4) < 0.001 and absf(float(m2c["total"]) - 4.60) < 0.001 and absf(float(m3c["radius"]) - 2.4) < 0.001 and absf(float(m3c["center_offset"]) - 1.8) < 0.001, "11c 腐化盾兵時長與範圍維持 SHIELD-02 現況（M2 r2.4 / 4.60；M3 r2.4 off 1.8）")
	_check(absf(float((sk_c["corrupt_aura"] as Dictionary)["radius"]) - 6.0) < 0.001, "11d corrupt_aura 半徑 6.0m（實測 %.2f）" % float((sk_c["corrupt_aura"] as Dictionary)["radius"]))

	var cs11: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	_check(absf(float(cs11.get("_corrupt_aura_radius")) - 6.0) < 0.001, "11e 執行期光環半徑 6.0m（實測 %.2f）" % float(cs11.get("_corrupt_aura_radius")))
	var asp: Variant = cs11.get("_cs_aura_sprite")
	var aura_diam: float = -1.0
	if asp != null and is_instance_valid(asp):
		var at: Texture2D = (asp as Sprite3D).texture
		aura_diam = float(at.get_width()) / float((asp as Sprite3D).hframes) * (asp as Sprite3D).pixel_size * (232.0 / 256.0)
	var aura_ok: bool = false
	if asp != null and is_instance_valid(asp):
		aura_ok = absf(aura_diam - 12.0) <= 0.1 and (asp as Sprite3D).render_priority <= -1 and (asp as Sprite3D).texture.resource_path.ends_with("vfx_corrupt_aura_ground_loop_1x10.png")
	_check(aura_ok, "11f 地面光環 ART-SP-77 可見邊界直徑 12m，繪於單位下方（實測 %.2f）" % aura_diam)
	# 光環命中範圍：5.0m 內吃到、6.5m 外不吃
	var in5: Node3D = _spawn_unit("ally_spearman", Vector3(5.0, 0.0, 0.0))
	var out65: Node3D = _spawn_unit("ally_spearman", Vector3(0.0, 0.0, 6.6))
	in5.set("is_dummy_passive", true)
	out65.set("is_dummy_passive", true)
	cs11.set("is_dummy_passive", true)
	await _pframes(30)
	var in_has: bool = bool((in5.get("status_manager") as Node).call("has_status", "corrupt_aura_dot"))
	var out_has: bool = bool((out65.get("status_manager") as Node).call("has_status", "corrupt_aura_dot"))
	_check(in_has and not out_has, "11g 光環 5.0m 目標吃到 DoT、6.6m 目標不吃（in=%s out=%s）" % [str(in_has), str(out_has)])

	_clear()
	await _pframes(2)
	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	var cs12: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	cs12.set("_has_corrupt_aura", false) # 量測招式本身傷害，排除光環 DoT 干擾
	var dm12: Node3D = _spawn_unit("ally_shield", Vector3(-1.5, 0.0, 0.0)) # 高血量木樁，避免被打死重置
	dm12.set("is_dummy_passive", true)
	dm12.set("is_dummy_immortal", true)
	cs12.set("_facing_dir", Vector3.LEFT)
	cs12.set("current_target", dm12)
	await _pframes(1)
	var trk := {"prev": float(dm12.get("current_hp")), "lost": 0.0}
	cs12.call("_start_shield_v2_m1", dm12)
	for _i in range(120):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(cs12.get("_active_action_name")).is_empty():
			break
	var d1: float = float(trk["lost"])
	_check(absf(d1 - 54.0) <= 0.6, "11h 腐化盾兵 M1 傷害 16×3.375 = 54（實測 %.1f）" % d1)
	for _i in range(90):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(cs12.get("_active_action_name")).is_empty():
			break
	trk["prev"] = float(dm12.get("current_hp"))
	trk["lost"] = 0.0
	cs12.call("_start_shield_v2_m2", dm12)
	var tele_seen: bool = false
	for _i in range(360):
		await physics_frame
		_hf2_track(dm12, trk)
		var tg: Variant = cs12.get("_s2_cleave_telegraph")
		if tg != null and is_instance_valid(tg) and tg is Sprite3D:
			var tg_sp: Sprite3D = tg as Sprite3D
			var cs_aura: Sprite3D = cs12.get("_cs_aura_sprite") as Sprite3D
			tele_seen = tg_sp.material_override == null and tg_sp.texture.resource_path == "res://assets/vfx/specials/vfx_cleave_270_telegraph_yellow_1x10.png" and tg_sp.render_priority < 0 and cs_aura != null and tg_sp.render_priority > cs_aura.render_priority and absf(tg_sp.pixel_size * (tg_sp.texture.get_width() / 10.0) * 236.0 / 512.0 - 2.4) < 0.01
		if str(cs12.get("_active_action_name")).is_empty():
			break
	var d2: float = float(trk["lost"])
	_check(absf(d2 - 144.0) <= 1.5, "11i 腐化盾兵 M2 三連全中 3×48 = 144（實測 %.1f）" % d2)
	_check(tele_seen, "11j 腐化盾兵 M2 前搖期間出現正式 270° 地面預警 Sprite（2.4m，光環之上、單位之下）")
	for _i in range(90):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(cs12.get("_active_action_name")).is_empty():
			break
	cs12.global_position = Vector3(0.0, 0.0, 0.0)
	dm12.global_position = Vector3(-2.2, 0.0, 0.0)
	cs12.set("_facing_dir", Vector3.LEFT)
	trk["prev"] = float(dm12.get("current_hp"))
	trk["lost"] = 0.0
	cs12.call("_start_shield_v2_m3", dm12)
	for _i in range(360):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(cs12.get("_active_action_name")).is_empty():
			break
	var d3: float = float(trk["lost"])
	_check(absf(d3 - 108.0) <= 1.0, "11k 腐化盾兵 M3 傷害 16×6.75 = 108（實測 %.1f）" % d3)

	# M2 敵群瞄準（半徑 2.4）
	_clear()
	await _pframes(2)
	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	var cs13: Node3D = _spawn_unit("enemy_shield", Vector3(0.0, 0.0, 0.0))
	cs13.set("is_dummy_passive", true)
	var front13: Node3D = _spawn_unit("ally_spearman", Vector3(-2.0, 0.0, 0.0))
	var back13: Array[Node3D] = []
	for ang in [150.0, 180.0, 210.0]:
		var a: float = deg_to_rad(ang)
		back13.append(_spawn_unit("ally_spearman", Vector3(-cos(a) * 2.0, 0.0, sin(a) * 2.0)))
	for u in back13 + [front13]:
		u.set("is_dummy_passive", true)
		u.set("is_dummy_immortal", true)
	cs13.set("_facing_dir", Vector3.LEFT)
	await _pframes(1)
	cs13.call("_start_shield_v2_m2", front13)
	var ad: Vector3 = cs13.get("_action_dir")
	var cos135: float = cos(deg_to_rad(135.0))
	var cover: int = 0
	for u in back13 + [front13]:
		var tv := Vector3(u.global_position.x - cs13.global_position.x, 0.0, u.global_position.z - cs13.global_position.z).normalized()
		if ad.dot(tv) >= cos135:
			cover += 1
	var ad_ang: float = rad_to_deg(atan2(ad.z, -ad.x))
	print("11 腐化 M2 瞄準：相對正面夾角 %.1f° 覆蓋=%d" % [ad_ang, cover])
	_check(cover >= 3 and ad.dot(Vector3.LEFT) < 0.0, "11l 腐化盾兵 M2 起手選覆蓋最多敵人的方向（相對正面 %.1f°，覆蓋 %d/4）" % [ad_ang, cover])

	# =========================================================================
	# 10. 陣列模式實測：我方 2 盾兵、3 槍兵、2 弓兵 vs 敵方 2 腐化盾兵、4 村民、1 狼
	# =========================================================================
	hero.global_position = _am.call("get_hero_spawn_position")
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("start_battle",
		{"ally_shield": 2, "ally_spearman": 3, "ally_archer": 2},
		{"enemy_shield": 2, "enemy_villager": 4, "enemy_wolf": 1}
	)
	Engine.time_scale = 6.0
	for _i in range(60 * 60):
		await physics_frame
		if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
			break
	if int(_am.get("state")) == int(_am.ArenaState.IN_BATTLE):
		for e in (_am.get("active_enemies") as Array).duplicate():
			if is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive") == true:
				e.call("_die")
		await _pframes(3)
	Engine.time_scale = 1.0
	await _pframes(2)
	var csv_path: String = str(_am.get("last_formation_csv_path"))
	_check(not csv_path.is_empty() and FileAccess.file_exists(csv_path), "10a 實測產出 formation CSV：%s" % csv_path)
	if FileAccess.file_exists(csv_path):
		var csv_txt: String = FileAccess.get_file_as_string(csv_path)
		for k in ["corrupt_shield_m1_casts", "corrupt_shield_m2_casts", "corrupt_shield_m3_casts", "corrupt_shield_raise_casts", "corrupt_shield_guard_breaks", "corrupt_shield_slam_casts", "corrupt_shield_slam_wave_hits", "corrupt_shield_aura_dmg_total"]:
			_check(csv_txt.contains("result," + k + ","), "10b CSV 含欄位 result," + k)
		DirAccess.make_dir_recursive_absolute("/workspace/tinysoul/shield02_sample")
		var dst: String = "/workspace/tinysoul/shield02_sample/" + csv_path.get_file()
		var wf := FileAccess.open(dst, FileAccess.WRITE)
		if wf != null:
			wf.store_string(csv_txt)
			wf.close()
			print("10 實測 CSV 已複製：", dst)
		for line in csv_txt.split("\n"):
			if line.begins_with("result,corrupt_shield_") or line.begins_with("result,shield_") or line.begins_with("result,outcome") or line.contains("enemy_shield"):
				print("  ", line)

	print("==== SHIELD-02 結果：PASS %d / FAIL %d ====" % [_passes, _fails.size()])
	for f in _fails:
		print("  FAIL: ", f)
	quit(0 if _fails.is_empty() else 1)
