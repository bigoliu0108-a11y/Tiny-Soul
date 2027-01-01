extends SceneTree
## SHIELD-01 完整自動驗收腳本（10 項規格驗證 + 陣列實測 CSV）
## 用法：godot --headless --path . --script res://tools/check_shield_01.gd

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

func _spawn_unit(uid: String, pos: Vector3, is_eh: bool = false) -> Node3D:
	if is_eh:
		return _am.call("_spawn_gauntlet_enemy_unit", uid, pos, true) as Node3D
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

	# 關閉場上主角干擾（移遠並暫停）做精確單元測試，稍後實測再歸位
	var hero: Node3D = _am.get("hero") as Node3D
	hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# =========================================================================
	# 1. 時間軸判定點誤差 <= ±0.05s（physics frame 計時，time_scale=1.0）
	# =========================================================================
	Engine.time_scale = 1.0
	_clear()
	await _pframes(2)
	var sh: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var dummy: Node3D = _spawn_unit("enemy_villager", Vector3(1.6, 0.0, 0.0))
	dummy.set("is_dummy_passive", true)
	dummy.set("is_dummy_immortal", true)
	sh.set("current_target", dummy)
	sh.set("_facing_dir", Vector3.RIGHT)
	await _pframes(1)

	# M1: hit at 0.35s, total 1.10s
	sh.call("_start_shield_v2_m1", dummy)
	var t_m1: float = 0.0
	var m1_hit_t: float = -1.0
	while not str(sh.get("_active_action_name")).is_empty() and t_m1 < 2.0:
		await physics_frame
		t_m1 += maxf(0.0001, Engine.time_scale) / 60.0
		if m1_hit_t < 0.0 and bool(sh.get("_action_fired")):
			m1_hit_t = t_m1
	_check(absf(m1_hit_t - 0.28) <= 0.05, "1a M1 判定時間 ≈0.28s（實測 %.3fs）" % m1_hit_t)
	_check(absf(t_m1 - 0.75) <= 0.05, "1b M1 總長 ≈0.75s（實測 %.3fs）" % t_m1)

	# M2: hits at 2.00s, 2.55s, 3.10s, total 4.60s
	sh.global_position = Vector3(0.0, 0.0, 0.0)
	dummy.global_position = Vector3(2.2, 0.0, 0.0)
	sh.set("_facing_dir", Vector3.RIGHT)
	sh.call("_start_shield_v2_m2", dummy)
	var t_m2: float = 0.0
	var m2_hits: Array[float] = [-1.0, -1.0, -1.0]
	while not str(sh.get("_active_action_name")).is_empty() and t_m2 < 8.0:
		await physics_frame
		t_m2 += maxf(0.0001, Engine.time_scale) / 60.0
		var mask: int = int(sh.get("_s2_hit_mask"))
		for k in range(3):
			if m2_hits[k] < 0.0 and (mask & (1 << (k + 1))) != 0:
				m2_hits[k] = t_m2
	_check(absf(m2_hits[0] - 1.50) <= 0.05, "1c M2 第1段判定 ≈1.50s（實測 %.3fs）" % m2_hits[0])
	_check(absf(m2_hits[1] - 2.05) <= 0.05, "1d M2 第2段判定 ≈2.05s（實測 %.3fs）" % m2_hits[1])
	_check(absf(m2_hits[2] - 2.60) <= 0.05, "1e M2 第3段判定 ≈2.60s（實測 %.3fs）" % m2_hits[2])
	_check(absf(t_m2 - 4.10) <= 0.05, "1f M2 總長 ≈4.10s（實測 %.3fs）" % t_m2)

	# M3: hit at 2.50s, total 4.00s
	sh.global_position = Vector3(0.0, 0.0, 0.0)
	dummy.global_position = Vector3(2.0, 0.0, 0.0)
	sh.set("_facing_dir", Vector3.RIGHT)
	sh.call("_start_shield_v2_m3", dummy)
	var t_m3: float = 0.0
	var m3_hit_t: float = -1.0
	while not str(sh.get("_active_action_name")).is_empty() and t_m3 < 7.0:
		await physics_frame
		t_m3 += maxf(0.0001, Engine.time_scale) / 60.0
		if m3_hit_t < 0.0 and bool(sh.get("_action_fired")):
			m3_hit_t = t_m3
	_check(absf(m3_hit_t - 2.00) <= 0.05, "1g M3 判定時間 ≈2.00s（實測 %.3fs）" % m3_hit_t)
	_check(absf(t_m3 - 3.50) <= 0.05, "1h M3 總長 ≈3.50s（實測 %.3fs）" % t_m3)
	var sh_ud: Resource = _am.call("get_unit_data", "ally_shield")
	var sh_sk: Dictionary = sh_ud.get("skills") as Dictionary
	var m2_r: float = float((sh_sk["shield_cleave_270"] as Dictionary).get("radius", 0.0))
	var m3_r: float = float((sh_sk["shield_heavy_slam"] as Dictionary).get("radius", 0.0))
	var m3_off: float = float((sh_sk["shield_heavy_slam"] as Dictionary).get("center_offset", 0.0))
	_check(absf(m2_r - 3.8) < 0.01, "1k M2 半徑熱修為 3.8m（實測 %.1fm）" % m2_r)
	_check(absf(m3_r - 3.4) < 0.01 and absf(m3_off - 2.2) < 0.01, "1l M3 半徑 3.4m / offset 2.2m（最遠 5.6m）")

	# raise_shield_v2: natural wave at 4.00s
	sh.global_position = Vector3(0.0, 0.0, 0.0)
	sh.set("_facing_dir", Vector3.RIGHT)
	sh.set("_shield_v2_last_hit_times", {})
	sh.call("_start_raise_shield_v2")
	var t_g: float = 0.0
	while bool(sh.get("_shield_v2_guard_active")) and t_g < 7.0:
		await physics_frame
		t_g += maxf(0.0001, Engine.time_scale) / 60.0
	_check(absf(t_g - 4.00) <= 0.05, "1i 舉盾自然結束盾擊波時間 ≈4.00s（實測 %.3fs）" % t_g)
	_check(absf(float((sh.get("_skill_cooldowns") as Dictionary).get("raise_shield_v2", 0.0)) - 10.0) <= 0.1, "1j 舉盾自然結束起算 10s CD")

	# =========================================================================
	# 2. 零友傷（我方盾兵不傷友軍；鏡像盾兵不傷敵軍）
	# =========================================================================
	_clear()
	await _pframes(2)
	var a_sh: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var a_sp: Node3D = _spawn_unit("ally_spearman", Vector3(1.2, 0.0, 0.0))
	var e_sh: Node3D = _spawn_unit("ally_shield", Vector3(6.0, 0.0, 0.0), true)
	var e_vil: Node3D = _spawn_unit("enemy_villager", Vector3(4.8, 0.0, 0.0))
	a_sp.set("is_dummy_passive", true)
	e_vil.set("is_dummy_passive", true)
	var a_sp_hp0: float = float(a_sp.get("current_hp"))
	var e_vil_hp0: float = float(e_vil.get("current_hp"))
	a_sh.set("_facing_dir", Vector3.RIGHT)
	a_sh.set("_action_dir", Vector3.RIGHT)
	a_sh.call("_deliver_shield_sector_hit", 1.5, 1.0, 0.8, 2.4, 135.0)
	e_sh.set("_facing_dir", Vector3.LEFT)
	e_sh.set("_action_dir", Vector3.LEFT)
	e_sh.call("_deliver_shield_sector_hit", 1.5, 1.0, 0.8, 2.4, 135.0)
	_check(absf(float(a_sp.get("current_hp")) - a_sp_hp0) < 0.01, "2a 我方盾兵零友傷（友方槍兵 HP %.1f -> %.1f）" % [a_sp_hp0, float(a_sp.get("current_hp"))])
	_check(absf(float(e_vil.get("current_hp")) - e_vil_hp0) < 0.01, "2b 鏡像盾兵零友傷（敵方村民 HP %.1f -> %.1f）" % [e_vil_hp0, float(e_vil.get("current_hp"))])

	# =========================================================================
	# 3. 背擊累計 165.6（含主角 1.25x）破盾、無盾擊波、清嘲諷、1.5s 失衡 +25% 易傷
	# =========================================================================
	_clear()
	await _pframes(2)
	_am.stage_telemetry.start_stage({"stage": "formation", "weapon": "katana"})
	var sh3: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var e_front: Node3D = _spawn_unit("enemy_villager", Vector3(2.0, 0.0, 0.0))
	var e_back: Node3D = _spawn_unit("enemy_shield", Vector3(-2.0, 0.0, 0.0))
	e_front.set("is_dummy_passive", true)
	e_back.set("is_dummy_passive", true)
	sh3.set("_facing_dir", Vector3.RIGHT)
	sh3.call("_start_raise_shield_v2")
	_check(e_front.get("forced_taunt_target") == sh3, "3a 舉盾成功嘲諷前方敵對小兵")
	var e_front_hp0: float = float(e_front.get("current_hp"))
	# 主角從背後打 100（100 * 1.25 = 125 < 165.6，未破）
	hero.global_position = Vector3(-2.5, 0.0, 0.0)
	var pkt_h := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 100.0, 0.0, true, 0.0)
	pkt_h.set_source_position(hero.global_position)
	sh3.call("receive_damage", pkt_h)
	_check(bool(sh3.get("_shield_v2_guard_active")), "3b 主角背擊 100(×1.25=125) 未達 165.6 尚未破盾")
	# 小兵從背後打 41（125 + 41 = 166 >= 165.6，必破！）
	var pkt_m := DamagePacket.create(e_back, "enemy", DamagePacket.AttackType.MELEE, 41.0, 0.0, true, 0.0)
	pkt_m.set_source_position(e_back.global_position)
	sh3.call("receive_damage", pkt_m)
	_check(not bool(sh3.get("_shield_v2_guard_active")), "3c 背擊累計 166>=165.6 必定破盾")
	_check(absf(float(e_front.get("current_hp")) - e_front_hp0) < 0.01, "3d 破盾不觸發盾擊波")
	_check(e_front.get("forced_taunt_target") == null and float(e_front.get("taunt_timer")) <= 0.0, "3e 破盾清除所有嘲諷")
	_check(absf(float(sh3.get("_counter_stagger_timer")) - 1.5) <= 0.05, "3f 破盾進入 1.5s 失衡（實測 %.2fs）" % float(sh3.get("_counter_stagger_timer")))
	var hp_pre_v: float = float(sh3.get("current_hp"))
	var pkt_v := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 100.0, 0.0, true, 0.0)
	var dealt_v: float = float(sh3.call("receive_damage", pkt_v))
	_check(absf(dealt_v - 125.0) <= 0.5 and hp_pre_v > float(sh3.get("current_hp")), "3g 破盾期間 +25%% 易傷（100 → %.1f）" % dealt_v)
	_check(int(_am.stage_telemetry.shield_guard_breaks) == 1, "3h 遙測 shield_guard_breaks=1")
	_am.stage_telemetry.active = false

	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	# =========================================================================
	# 4. 舉盾期間死亡：零死後爆波、清嘲諷
	# =========================================================================
	_clear()
	await _pframes(2)
	var sh4: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var ef4: Node3D = _spawn_unit("enemy_villager", Vector3(2.0, 0.0, 0.0))
	ef4.set("is_dummy_passive", true)
	sh4.set("_facing_dir", Vector3.RIGHT)
	sh4.call("_start_raise_shield_v2")
	var ef4_hp0: float = float(ef4.get("current_hp"))
	var pkt_kill := DamagePacket.create(ef4, "enemy", DamagePacket.AttackType.MELEE, 9999.0, 0.0, true, 0.0)
	pkt_kill.ignore_damage_reduction = true
	sh4.call("receive_damage", pkt_kill)
	await _pframes(5)
	_check(bool(sh4.get("is_dead")), "4a 盾兵於舉盾期間陣亡")
	_check(absf(float(ef4.get("current_hp")) - ef4_hp0) < 0.01, "4b 舉盾死亡零死後爆波")
	_check(ef4.get("forced_taunt_target") == null, "4c 舉盾死亡清除所有嘲諷")

	# =========================================================================
	# 5. 盾擊波傷害 [15, 90]、非蓄能來源不蓄能、raw>=150 觸頂 90、鏡像互破
	# =========================================================================
	_clear()
	await _pframes(2)
	var sh5: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var tgt5: Node3D = _spawn_unit("enemy_shield", Vector3(2.2, 0.0, 0.0))
	tgt5.set("is_dummy_passive", true)
	sh5.set("_facing_dir", Vector3.RIGHT)
	sh5.call("_start_raise_shield_v2")
	# DoT / ignore_dr / unblockable / back-hit 都不可蓄能
	var p_dot := DamagePacket.create(tgt5, "enemy", DamagePacket.AttackType.MELEE, 100.0, 0.0, false, 0.0)
	sh5.call("receive_damage", p_dot)
	var p_ign := DamagePacket.create(tgt5, "enemy", DamagePacket.AttackType.MELEE, 100.0, 0.0, true, 0.0)
	p_ign.ignore_damage_reduction = true
	sh5.call("receive_damage", p_ign)
	var p_unb := DamagePacket.create(tgt5, "enemy", DamagePacket.AttackType.GROUND_AOE, 100.0, 0.0, true, 0.0)
	p_unb.is_unblockable = true
	sh5.call("receive_damage", p_unb)
	var e5_back: Node3D = _spawn_unit("enemy_shield", Vector3(-2.0, 0.0, 0.0))
	e5_back.set("is_dummy_passive", true)
	var p_bak := DamagePacket.create(e5_back, "enemy", DamagePacket.AttackType.MELEE, 50.0, 0.0, true, 0.0)
	p_bak.set_source_position(Vector3(-2.0, 0.0, 0.0))
	sh5.call("receive_damage", p_bak)
	_check(absf(float(sh5.get("_shield_v2_raw_taken"))) < 0.01, "5a DoT/穿透/不可格擋/背擊皆不蓄能（raw=%.1f）" % float(sh5.get("_shield_v2_raw_taken")))
	var t5_hp0: float = float(tgt5.get("current_hp"))
	sh5.call("_end_shield_v2_guard_with_wave")
	var w_min: float = t5_hp0 - float(tgt5.get("current_hp"))
	_check(absf(w_min - 15.0) <= 0.5, "5b 無蓄能盾擊波下限 15.0（實測 %.1f）" % w_min)

	# raw >= 150 觸頂 90 + 鏡像互破
	var sh5_mirror: Node3D = _spawn_unit("ally_shield", Vector3(2.2, 0.0, 0.0), true)
	sh5_mirror.set("_facing_dir", Vector3.LEFT)
	sh5_mirror.call("_start_raise_shield_v2")
	sh5.call("_start_raise_shield_v2")
	var p_front := DamagePacket.create(sh5_mirror, "enemy", DamagePacket.AttackType.MELEE, 200.0, 0.0, true, 0.0)
	p_front.set_source_position(Vector3(2.2, 0.0, 0.0))
	sh5.call("receive_damage", p_front)
	_check(absf(float(sh5.get("_shield_v2_raw_taken")) - 200.0) < 0.01, "5c 正面可格擋直傷累計原始未減傷值 200.0")
	var m_hp0: float = float(sh5_mirror.get("current_hp"))
	sh5.call("_end_shield_v2_guard_with_wave")
	# 鏡像盾兵正舉盾吃正面 -80% 後才被 kb=2.5 破盾：實傷為 90 * 0.2 = 18.0（或驗證未舉盾對象吃滿 90.0）
	_check(not bool(sh5_mirror.get("_shield_v2_guard_active")), "5d 鏡像互破：盾擊波 kb=2.5 直接破掉對面盾兵舉盾")
	# 再測對未舉盾目標剛好 90.0
	var t5_hp1: float = float(tgt5.get("current_hp"))
	sh5.call("_start_raise_shield_v2")
	sh5.call("receive_damage", p_front)
	sh5.call("_end_shield_v2_guard_with_wave")
	var w_max: float = t5_hp1 - float(tgt5.get("current_hp"))
	_check(absf(w_max - 90.0) <= 0.5, "5e raw>=150 盾擊波傷害觸頂 90.0（實測 %.1f）" % w_max)

	# =========================================================================
	# 6. 正面 -80% / 背面 100%、正面 0% 暈眩、輕擊退正面免位移、強擊退破盾
	# =========================================================================
	_clear()
	await _pframes(2)
	var sh6: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var e6: Node3D = _spawn_unit("enemy_shield", Vector3(3.0, 0.0, 0.0))
	e6.set("is_dummy_passive", true)
	sh6.set("_facing_dir", Vector3.RIGHT)
	sh6.call("_start_raise_shield_v2")
	var stun_c: Node = sh6.get("stun_component")
	var stun0: float = float(stun_c.get("current_stun"))
	var p_f := DamagePacket.create(e6, "enemy", DamagePacket.AttackType.MELEE, 100.0, 2.0, true, 1.5)
	p_f.set_source_position(Vector3(3.0, 0.0, 0.0))
	var d_f: float = float(sh6.call("receive_damage", p_f))
	_check(absf(d_f - 20.0) <= 0.5, "6a 正面減傷 80%%（100 → %.1f）" % d_f)
	_check(absf(float(stun_c.get("current_stun")) - stun0) < 0.001, "6b 舉盾正面 0%% 累積暈眩")
	_check(float(sh6.get("_knockback_timer")) <= 0.0, "6c 舉盾正面輕擊退(1.5m)免疫位移")
	# 背面 100% + 累暈 + 輕擊退有效
	var e6_back: Node3D = _spawn_unit("enemy_shield", Vector3(-3.0, 0.0, 0.0))
	e6_back.set("is_dummy_passive", true)
	var p_b := DamagePacket.create(e6_back, "enemy", DamagePacket.AttackType.MELEE, 50.0, 1.0, true, 1.5)
	p_b.set_source_position(Vector3(-3.0, 0.0, 0.0))
	var d_b: float = float(sh6.call("receive_damage", p_b))
	_check(absf(d_b - 50.0) <= 0.5, "6d 背面吃滿 100%%（50 → %.1f）" % d_b)
	_check(float(stun_c.get("current_stun")) > stun0, "6e 背面正常累積暈眩（%.1f）" % float(stun_c.get("current_stun")))
	_check(float(sh6.get("_knockback_timer")) > 0.0, "6f 背面輕擊退照常擊退")
	# 強擊退 >=2.0m 正面破盾並擊退
	sh6.set("_knockback_timer", 0.0)
	var p_skb := DamagePacket.create(e6, "enemy", DamagePacket.AttackType.MELEE, 10.0, 0.0, true, 2.5)
	p_skb.set_source_position(Vector3(3.0, 0.0, 0.0))
	sh6.call("receive_damage", p_skb)
	_check(not bool(sh6.get("_shield_v2_guard_active")) and float(sh6.get("_knockback_timer")) > 0.0, "6g 強擊退(>=2.0m)正面直接破盾並擊退")

	# =========================================================================
	# 7. M2 被 PARRY：取消剩餘段數、1.2s 失衡 +20% 易傷、6s CD + 2.5s 共用鎖
	# =========================================================================
	_clear()
	await _pframes(2)
	_am.stage_telemetry.start_stage({"stage": "formation", "weapon": "katana"})
	var sh7: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var d7: Node3D = _spawn_unit("enemy_villager", Vector3(1.8, 0.0, 0.0))
	d7.set("is_dummy_passive", true)
	sh7.set("_facing_dir", Vector3.RIGHT)
	sh7.call("_start_shield_v2_m2", d7)
	await _pframes(10)
	sh7.call("on_counter_interrupted", "PARRY!")
	_check(str(sh7.get("_active_action_name")).is_empty(), "7a M2 被 PARRY 立即取消剩餘連擊")
	_check(absf(float(sh7.get("_counter_stagger_timer")) - 1.2) <= 0.05, "7b M2 PARRY 進入 1.2s 失衡（%.2fs）" % float(sh7.get("_counter_stagger_timer")))
	_check(absf(float((sh7.get("_skill_cooldowns") as Dictionary).get("shield_cleave_270", 0.0)) - 6.0) <= 0.1, "7c M2 PARRY 起算 6.0s 獨立 CD")
	_check(absf(float(sh7.get("_shield_shared_lock_timer")) - 2.5) <= 0.1, "7d M2 PARRY 觸發 2.5s 共用鎖")
	var p7 := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, 100.0, 0.0, true, 0.0)
	var d7_vuln: float = float(sh7.call("receive_damage", p7))
	_check(absf(d7_vuln - 120.0) <= 0.5, "7e M2 PARRY 期間 +20%% 易傷（100 → %.1f）" % d7_vuln)
	_check(int(_am.stage_telemetry.shield_m2_parried) == 1, "7f 遙測 shield_m2_parried=1")
	_am.stage_telemetry.active = false

	# =========================================================================
	# 8. 狼撲擊前搖＋空中免疫嘲諷，落地後吃嘲諷
	# =========================================================================
	_clear()
	await _pframes(2)
	var sh8: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var wolf8: Node3D = _spawn_unit("enemy_wolf", Vector3(3.0, 0.0, 0.0))
	var arch8: Node3D = _spawn_unit("ally_archer", Vector3(-2.0, 0.0, 0.0))
	wolf8.call("_start_wolf_pounce", arch8)
	# 前搖期
	wolf8.call("apply_taunt", sh8, 4.0)
	_check(wolf8.get("forced_taunt_target") == null, "8a 狼撲擊前搖期免疫嘲諷")
	# 空中期
	wolf8.set("_pounce_phase", "leap")
	wolf8.call("apply_taunt", sh8, 4.0)
	_check(wolf8.get("forced_taunt_target") == null, "8b 狼撲擊空中期免疫嘲諷")
	# 落地後
	wolf8.call("_finish_current_action", false)
	wolf8.call("apply_taunt", sh8, 4.0)
	_check(wolf8.get("forced_taunt_target") == sh8, "8c 狼落地後正常吃嘲諷")

	# =========================================================================
	# 9. enemy_shield 完全不動（skills 比對 + 實戰驗證）
	# =========================================================================
	var es_ud: Resource = _am.call("get_unit_data", "enemy_shield")
	var es_sk: Dictionary = es_ud.get("skills") as Dictionary
	_check(es_sk.has("raise_shield") and es_sk.has("shield_slam") and es_sk.has("corrupt_aura") and not es_sk.has("raise_shield_v2"), "9a enemy_shield.tres skills 維持舊版不動")
	_clear()
	await _pframes(2)
	var es9: Node3D = _spawn_unit("enemy_shield", Vector3(2.5, 0.0, 0.0))
	var sp9: Node3D = _spawn_unit("ally_spearman", Vector3(-1.5, 0.0, 0.0))
	_check(not bool(es9.call("_is_shield_v2")), "9b enemy_shield _is_shield_v2()=false")
	Engine.time_scale = 3.0
	var es_raised_old: bool = false
	var es_slammed: bool = false
	for _i in range(60 * 10):
		await physics_frame
		if not is_instance_valid(es9) or bool(es9.get("is_dead")):
			break
		if float(es9.get("_shield_guard_timer")) > 0.0:
			es_raised_old = true
		if str(es9.get("_active_action_name")) == "shield_slam":
			es_slammed = true
		if es_raised_old and es_slammed:
			break
	_check(es_raised_old or es_slammed, "9c enemy_shield 正常沿用舊版 raise_shield/shield_slam（guard=%s slam=%s）" % [str(es_raised_old), str(es_slammed)])

	# =========================================================================
	# 10. MH 情境權重 AI：>=30 次決策、無固定 3 招循環、M2 可用選中率 25%~65%
	# =========================================================================
	var all_seq: Array[String] = []
	var m2_avail_total: int = 0
	var m2_picked_total: int = 0
	Engine.time_scale = 4.0
	for round_i in range(4):
		_clear()
		await _pframes(2)
		var ai_sh: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
		ai_sh.set("shield_v2_record_decisions", true)
		var ai_t: Node3D = _spawn_unit("enemy_shield", Vector3(2.2, 0.0, 0.0))
		ai_t.set("is_dummy_passive", true)
		ai_t.set("is_dummy_immortal", true)
		ai_sh.set("current_target", ai_t)
		for _f in range(60 * 45):
			await physics_frame
			if not is_instance_valid(ai_sh) or bool(ai_sh.get("is_dead")):
				break
			var log_arr: Array = ai_sh.get("_shield_v2_decision_log") as Array
			if log_arr.size() >= 12:
				break
		for item in (ai_sh.get("_shield_v2_decision_log") as Array):
			all_seq.append(str(item))
		m2_avail_total += int(ai_sh.get("_shield_v2_m2_avail_decisions"))
		m2_picked_total += int(ai_sh.get("_shield_v2_m2_picked_when_avail"))

	var m2_rate: float = (float(m2_picked_total) / float(maxi(1, m2_avail_total))) * 100.0
	# 檢查是否出現固定 3 招循環（例如連續 3 組相同 3-gram）
	var has_fixed_3_cycle: bool = false
	for idx in range(all_seq.size() - 8):
		if all_seq[idx] == all_seq[idx + 3] and all_seq[idx + 1] == all_seq[idx + 4] and all_seq[idx + 2] == all_seq[idx + 5] \
			and all_seq[idx] == all_seq[idx + 6] and all_seq[idx + 1] == all_seq[idx + 7] and all_seq[idx + 2] == all_seq[idx + 8] \
			and not (all_seq[idx] == all_seq[idx + 1] and all_seq[idx + 1] == all_seq[idx + 2]):
			has_fixed_3_cycle = true
			break
	print("10 AI 序列（共 %d 次）：%s" % [all_seq.size(), ",".join(all_seq.slice(0, 35))])
	print("10 M2 可用決策：%d / %d = %.1f%%" % [m2_picked_total, m2_avail_total, m2_rate])
	_check(all_seq.size() >= 30, "10a 收集 >=30 次決策（實測 %d）" % all_seq.size())
	_check(not has_fixed_3_cycle, "10b 無固定 3 招循環重複")
	_check(m2_avail_total >= 10 and m2_rate >= 25.0 and m2_rate <= 65.0, "10c M2 可用選中率在 25%%~65%%（實測 %.1f%%, %d/%d）" % [m2_rate, m2_picked_total, m2_avail_total])

	# =========================================================================
	# 12. SHIELD-01-HF2：倍率、swarm 上限 0、M2 敵群瞄準、270° 地面預警
	# =========================================================================
	Engine.time_scale = 1.0
	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	_clear()
	await _pframes(2)
	var ud_h: Resource = _am.call("get_unit_data", "ally_shield")
	_check(absf(float(ud_h.get("base_damage")) - 15.0) < 0.001, "12a 人類盾兵 base_damage = 15（實測 %.2f）" % float(ud_h.get("base_damage")))
	var sk_h: Dictionary = ud_h.get("skills") as Dictionary
	_check(absf(float((sk_h["shield_quick_swing"] as Dictionary)["mult"]) - 3.6) < 0.001 and absf(float((sk_h["shield_cleave_270"] as Dictionary)["mult"]) - 3.2) < 0.001 and absf(float((sk_h["shield_heavy_slam"] as Dictionary)["mult"]) - 7.2) < 0.001, "12b ally_shield.tres 倍率 M1/M2/M3 = 3.6/3.2/7.2")
	var m2h: Dictionary = sk_h["shield_cleave_270"] as Dictionary
	var m3h: Dictionary = sk_h["shield_heavy_slam"] as Dictionary
	_check(absf(float(m2h["radius"]) - 3.8) < 0.001 and absf(float(m2h["windup_1"]) - 1.32) < 0.001 and absf(float(m2h["total"]) - 4.10) < 0.001 and absf(float(m3h["radius"]) - 3.4) < 0.001 and absf(float(m3h["center_offset"]) - 2.2) < 0.001, "12c 人類盾兵時長與範圍維持 HF1 現況（M2 r3.8 / 1.32 / 4.10；M3 r3.4 off 2.2）")

	# 實際傷害：對不死假人量測
	var sh12: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var dm12: Node3D = _spawn_unit("enemy_shield", Vector3(1.5, 0.0, 0.0)) # 高血量木樁，避免被打死重置
	dm12.set("is_dummy_passive", true)
	dm12.set("is_dummy_immortal", true)
	sh12.set("_facing_dir", Vector3.RIGHT)
	sh12.set("current_target", dm12)
	await _pframes(1)
	var trk := {"prev": float(dm12.get("current_hp")), "lost": 0.0}
	sh12.call("_start_shield_v2_m1", dm12)
	for _i in range(90):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(sh12.get("_active_action_name")).is_empty():
			break
	var d1: float = float(trk["lost"])
	_check(absf(d1 - 54.0) <= 0.6, "12d 人類盾兵 M1 傷害 15×3.6 = 54（實測 %.1f）" % d1)
	for _i in range(60):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(sh12.get("_active_action_name")).is_empty():
			break
	trk["prev"] = float(dm12.get("current_hp"))
	trk["lost"] = 0.0
	sh12.call("_start_shield_v2_m2", dm12)
	var tele_seen: bool = false
	var tele_is_sprite: bool = false
	for _i in range(300):
		await physics_frame
		_hf2_track(dm12, trk)
		var tg: Variant = sh12.get("_s2_cleave_telegraph")
		if tg != null and is_instance_valid(tg):
			tele_seen = true
			tele_is_sprite = tg is Sprite3D and (tg as Sprite3D).material_override == null and (tg as Sprite3D).texture.resource_path == "res://assets/vfx/specials/vfx_cleave_270_telegraph_yellow_1x10.png" and (tg as Sprite3D).render_priority < 0 and absf((tg as Sprite3D).pixel_size * ((tg as Sprite3D).texture.get_width() / 10.0) * 236.0 / 512.0 - 3.8) < 0.01
		if str(sh12.get("_active_action_name")).is_empty():
			break
	var d2: float = float(trk["lost"])
	_check(absf(d2 - 144.0) <= 1.5, "12e 人類盾兵 M2 三連全中 3×48 = 144（實測 %.1f）" % d2)
	_check(tele_seen and tele_is_sprite, "12f M2 前搖期間出現正式 270° 地面預警 Sprite（3.8m，繪於單位下方）")
	var tg_after: Variant = sh12.get("_s2_cleave_telegraph")
	_check(tg_after == null or not is_instance_valid(tg_after), "12g M2 結束後預警已清除")
	for _i in range(60):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(sh12.get("_active_action_name")).is_empty():
			break
	sh12.global_position = Vector3(0.0, 0.0, 0.0)
	dm12.global_position = Vector3(2.2, 0.0, 0.0)
	sh12.set("_facing_dir", Vector3.RIGHT)
	trk["prev"] = float(dm12.get("current_hp"))
	trk["lost"] = 0.0
	sh12.call("_start_shield_v2_m3", dm12)
	for _i in range(300):
		await physics_frame
		_hf2_track(dm12, trk)
		if str(sh12.get("_active_action_name")).is_empty():
			break
	var d3: float = float(trk["lost"])
	_check(absf(d3 - 108.0) <= 1.0, "12h 人類盾兵 M3 傷害 15×7.2 = 108（實測 %.1f）" % d3)

	# swarm 上限
	_check(int(sh12.get("swarm_max_close_attackers")) == 0, "12i swarm_max_close_attackers 預設 0（實測 %d）" % int(sh12.get("swarm_max_close_attackers")))

	# M2 敵群瞄準：正面 1 人、左後側群聚 3 人 → 應轉向覆蓋 3 人的方向
	_clear()
	await _pframes(2)
	hero.global_position = Vector3(-16.0, 0.0, -14.0)
	var sh13: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	sh13.set("is_dummy_passive", true)
	var front13: Node3D = _spawn_unit("ally_spearman", Vector3(2.5, 0.0, 0.0), true)
	var back13: Array[Node3D] = []
	for ang in [150.0, 180.0, 210.0]:
		var a: float = deg_to_rad(ang)
		var u: Node3D = _spawn_unit("ally_spearman", Vector3(cos(a) * 2.6, 0.0, sin(a) * 2.6), true)
		back13.append(u)
	for u in back13:
		u.set("is_dummy_passive", true)
		u.set("is_dummy_immortal", true)
	front13.set("is_dummy_passive", true)
	front13.set("is_dummy_immortal", true)
	sh13.set("_facing_dir", Vector3.RIGHT)
	await _pframes(1)
	var pick: Vector3 = sh13.call("_pick_best_cleave_dir", 3.8, 135.0, front13)
	var pick_ang: float = rad_to_deg(atan2(pick.z, pick.x))
	sh13.call("_start_shield_v2_m2", front13)
	var ad: Vector3 = sh13.get("_action_dir")
	var ad_ang: float = rad_to_deg(atan2(ad.z, ad.x))
	var cos135: float = cos(deg_to_rad(135.0))
	var cover: int = 0
	for u in back13 + [front13]:
		var tv := Vector3(u.global_position.x, 0.0, u.global_position.z).normalized()
		if ad.dot(tv) >= cos135:
			cover += 1
	print("12 M2 瞄準：pick=%.1f° action_dir=%.1f° 覆蓋=%d" % [pick_ang, ad_ang, cover])
	_check(cover >= 3 and absf(ad_ang) > 90.0, "12j M2 起手選覆蓋最多敵人的方向（action_dir %.1f°，覆蓋 %d/4）" % [ad_ang, cover])
	# 平手：只有正面 1 人時維持朝向該敵人（與 _facing_dir 夾角最小）
	for u in back13:
		u.global_position = Vector3(-14.0, 0.0, 12.0)
	sh13.call("_finish_current_action", false)
	sh13.set("_facing_dir", Vector3.RIGHT)
	var pick2: Vector3 = sh13.call("_pick_best_cleave_dir", 3.8, 135.0, front13)
	_check(pick2.dot(Vector3.RIGHT) > 0.99, "12k 只有正面 1 敵時維持正面（dot %.3f）" % pick2.dot(Vector3.RIGHT))

	# =========================================================================
	# 11. 陣列實測 CSV（我方盾兵 + 敵方村民、狼、鏡像盾兵）
	# =========================================================================
	hero.global_position = _am.call("get_hero_spawn_position")
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("start_battle",
		{"ally_shield": 2, "ally_spearman": 3, "ally_archer": 1},
		{"enemy_villager": 4, "enemy_wolf": 1, "enemy_human_shield": 1}
	)
	Engine.time_scale = 4.0
	for _i in range(60 * 90):
		await physics_frame
		if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
			break
	if int(_am.get("state")) == int(_am.ArenaState.IN_BATTLE):
		for e in (_am.get("active_enemies") as Array).duplicate():
			if is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive") == true:
				e.call("_die")
		await _pframes(3)
	var csv_path: String = str(_am.get("last_formation_csv_path"))
	_check(not csv_path.is_empty() and FileAccess.file_exists(csv_path), "11a 實測產出 formation CSV：" + csv_path)
	if not csv_path.is_empty() and FileAccess.file_exists(csv_path):
		var content: String = FileAccess.get_file_as_string(csv_path)
		for k in ["result,shield_m1_casts,", "result,shield_m2_casts,", "result,shield_m3_casts,", "result,shield_m2_parried,", "result,shield_raise_casts,", "result,shield_wave_hits,", "result,shield_wave_dmg_total,", "result,shield_guard_breaks,"]:
			_check(content.contains(k), "11b CSV 含欄位 " + k.trim_suffix(","))
		DirAccess.make_dir_recursive_absolute("/workspace/tinysoul/shield01_sample")
		var dst: String = "/workspace/tinysoul/shield01_sample/" + csv_path.get_file()
		DirAccess.copy_absolute(csv_path, dst)
		print("11 實測 CSV 已複製：", dst)
		for ln in content.split("\n"):
			if ln.begins_with("result,shield_") or ln.begins_with("result,outcome") or ln.begins_with("result,wolf_"):
				print("  ", ln)

	print("==== SHIELD-01 結果：PASS %d / FAIL %d ====" % [_passes, _fails.size()])
	for f in _fails:
		print("  FAIL: ", f)
	quit(0 if _fails.is_empty() else 1)
