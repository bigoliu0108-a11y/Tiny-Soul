extends SceneTree
## CAVALRY-01 v2 完整自動化驗收腳本（涵蓋基礎數值、二連折返、±60° 路線、分海擊飛、舉盾免疫、PARRY、0.4s 打斷、突圍、泥沼鎖、防穿牆、動畫銜接與 7 項 CSV 指標）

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
	print("=== CAVALRY-01 v2 ACCEPTANCE START ===")
	_am = root.get_node("ArenaManager")
	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _pframes(10)
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("clear_arena")
	await _pframes(2)

	var hero: Node3D = _am.get("hero") as Node3D
	if hero != null:
		hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# 開啟 Telemetry 驗證 7 項 CSV 指標
	_am.stage_telemetry.start_stage({"stage_id": "cavalry_02_check", "label": "CAVALRY-01 v2 Check"})

	# 1. 基礎數值與陣營鏡像檢查
	var cav_res: Resource = load("res://resources/units/ally_cavalry.tres")
	_check(absf(float(cav_res.get("max_hp")) - 620.0) < 0.1, "Base max_hp == 620.0 (CAVALRY-02 step 5) (got %.1f)" % float(cav_res.get("max_hp")))
	_check(bool(cav_res.get("is_tank")) == false, "Base is_tank == false")
	_check(absf(float(cav_res.get("move_speed")) - 4.8) < 0.01, "Base move_speed == 4.8 (CAVALRY-02 step 5) (got %.2f)" % float(cav_res.get("move_speed")))
	_check(absf(float(cav_res.get("base_damage")) - 16.0) < 0.1, "Base base_damage == 16.0 (got %.1f)" % float(cav_res.get("base_damage")))

	var ally_cav: Node3D = _spawn("res://resources/units/ally_cavalry.tres", Vector3(-6.0, 0.0, 0.0), "ally")
	var enemy_cav: Node3D = _spawn("res://resources/units/ally_cavalry.tres", Vector3(6.0, 0.0, 4.0), "enemy")
	await _pframes(2)
	_check(str(enemy_cav.get("data").get("faction")) == "enemy" and absf(float(enemy_cav.get("data").get("max_hp")) - 620.0) < 0.1, "enemy_human_cavalry mirrors ally_cavalry stats")

	# 2. SpriteFrames 動畫與素材檢查
	var anim_sp: AnimatedSprite3D = ally_cav.get("_anim_sprite") as AnimatedSprite3D
	var sf: SpriteFrames = anim_sp.sprite_frames
	_check(sf.has_animation(&"skill_charge_turn"), "skill_charge_turn registered in SpriteFrames")
	_check(sf.get_frame_count(&"skill_charge_turn") == 8, "skill_charge_turn has 8 frames")
	_check(sf.get_animation_loop(&"skill_charge_turn") == false, "skill_charge_turn loop == false")
	_check(ally_cav.call("_resolve_attack_anim_name", "basic") == &"skill_lance_thrust", "basic attack uses skill_lance_thrust (ART-SP-26)")
	_check(ally_cav.call("_resolve_attack_anim_name", "breakthrough") == &"skill_sweep", "breakthrough uses skill_sweep (ART-SP-27)")

	# 3. 完整二連折返衝鋒（時間軸 ~2.88s、無限穿透、mult 2.5 = 40 dmg、±60° 折返、藍/紅地面預警、f4 翻轉、f7 銜接、2px pivot fix、橫向 2.2m 擊飛）
	var dummies: Array[Node3D] = []
	for i in range(4):
		var d: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-3.5 + float(i) * 1.4, 0.0, 0.15), "enemy")
		d.get("data").set("max_hp", 1000.0)
		d.set("current_hp", 1000.0)
		dummies.append(d)
	var back_arch: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(0.5, 0.0, -0.2), "enemy")
	back_arch.get("data").set("max_hp", 1000.0)
	back_arch.set("current_hp", 1000.0)
	await _pframes(2)

	ally_cav.call("_start_cavalry_v2_charge", dummies[0])
	var ally_ind: Sprite3D = ally_cav.get("_charge_indicator_sprite") as Sprite3D
	_check(ally_ind != null and ally_ind.texture.resource_path.ends_with("vfx_cavalry_charge_lane_blue_1x10.png"), "Ally charge lane uses ART-SP-32 blue")
	enemy_cav.call("_start_cavalry_v2_charge", ally_cav)
	var enemy_ind: Sprite3D = enemy_cav.get("_charge_indicator_sprite") as Sprite3D
	_check(enemy_ind != null and enemy_ind.texture.resource_path.ends_with("vfx_telegraph_line_red_3phase_1x10.png"), "Enemy charge lane uses ART-SP-03 red")
	enemy_cav.call("_cancel_current_action")
	enemy_cav.queue_free()

	var saw_turn: bool = false
	var turn_y_fix_ok: bool = false
	var saw_leg2_f7: bool = false
	var return_angle_ok: bool = false
	var saw_return_lane: bool = false
	var elapsed: float = 0.0
	var prev_phase: String = "windup1"
	for _f in range(320):
		await physics_frame
		elapsed += ally_cav.get_physics_process_delta_time()
		var ph: String = str(ally_cav.get("_cav_charge_phase"))
		if ph == "turn" and not saw_turn:
			saw_turn = true
			var rev: Vector3 = (-(ally_cav.get("_cav_out_dir") as Vector3)).normalized()
			var dot_v: float = (ally_cav.get("_cav_return_dir") as Vector3).normalized().dot(rev)
			return_angle_ok = (dot_v >= cos(deg_to_rad(60.0)) - 0.005)
			saw_return_lane = (ally_cav.get("_charge_indicator_sprite") != null)
		if ph == "turn" and anim_sp.animation == &"skill_charge_turn":
			if absf(anim_sp.offset.y - (float(ally_cav.get("_sprite_offset_y")) + 2.0)) < 0.1:
				turn_y_fix_ok = true
		if ph != prev_phase:
			print("    [phase] %.2fs: %s -> %s (pos=%s, rem=%.2f)" % [elapsed, prev_phase, ph, str(ally_cav.global_position), float(ally_cav.get("_charge_dist_remaining"))])
		if ph == "leg2" and prev_phase == "turn":
			saw_leg2_f7 = (anim_sp.animation == &"skill_charge" and anim_sp.frame >= 7)
		prev_phase = ph
		if ph.is_empty():
			break

	_check(saw_turn, "Two-leg charge entered turnaround phase")
	_check(saw_return_lane, "Turnaround drew ground return lane")
	_check(return_angle_ok, "Return direction within ±60° of -out_dir")
	_check(turn_y_fix_ok, "Turnaround applied +2px Y pivot fix (290 vs 288)")
	_check(saw_leg2_f7, "Leg2 transitioned from ART-SP-29 f7 (grounded frame)")
	_check(elapsed >= 2.2 and elapsed <= 3.3, "Full two-leg charge duration ~2.88s (got %.2fs)" % elapsed)
	var hit_cnt: int = 0
	var lat_moved: int = 0
	for d in dummies:
		if float(d.get("current_hp")) < 999.0:
			hit_cnt += 1
		if absf(d.global_position.z - 0.15) > 0.5:
			lat_moved += 1
	_check(hit_cnt >= 3, "Unlimited pierce hit multiple units (hit %d/4 dummies)" % hit_cnt)
	_check(lat_moved >= 2, "Lateral knockback displaced targets perpendicular to charge (%d/4)" % lat_moved)
	var cds: Dictionary = ally_cav.get("_skill_cooldowns")
	_check(float(cds.get("charge", 0.0)) >= 6.9, "Charge CD >= 7.0s started after completion")

	for d in dummies:
		d.queue_free()
	back_arch.queue_free()
	await _pframes(2)

	# 4. 舉盾正面 <=105° 免疫破盾與擊退；側背 >105° 照常擊退 2.2m（人類盾兵 + 腐化盾兵）
	var dp_cls: Script = load("res://scripts/combat/damage_packet.gd")
	var h_shield: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(0.0, 0.0, 0.0), "enemy")
	h_shield.set("_facing_dir", Vector3(-1.0, 0.0, 0.0))
	h_shield.set("_shield_v2_guard_active", true)
	var p_front = dp_cls.create(ally_cav, "ally", 0, 40.0, 2.0, true, 2.2, Vector3(0.0, 0.0, 1.0))
	p_front.explicit_knockback_dir = true
	p_front.cannot_guard_break_front = true
	p_front.set_source_position(Vector3(-2.0, 0.0, 0.0))
	# 讓 ally_cav 位於盾兵正面 (-2,0,0) 以驗證真實方位判定
	ally_cav.global_position = Vector3(-2.0, 0.0, 0.0)
	h_shield.call("receive_damage", p_front)
	_check(bool(h_shield.get("_shield_v2_guard_active")) and float(h_shield.get("_knockback_timer")) <= 0.01, "Human raised shield front (<=105°) immune to guard break & knockback")

	var p_back = dp_cls.create(ally_cav, "ally", 0, 40.0, 2.0, true, 2.2, Vector3(0.0, 0.0, 1.0))
	p_back.explicit_knockback_dir = true
	p_back.cannot_guard_break_front = true
	ally_cav.global_position = Vector3(2.0, 0.0, 0.0)
	p_back.set_source_position(Vector3(2.0, 0.0, 0.0))
	h_shield.call("receive_damage", p_back)
	_check(float(h_shield.get("_knockback_timer")) > 0.05, "Human raised shield back (>105°) knocked back normally")
	h_shield.queue_free()

	var c_shield: Node3D = _spawn("res://resources/units/enemy_shield.tres", Vector3(0.0, 0.0, 0.0), "enemy")
	c_shield.set("_facing_dir", Vector3(-1.0, 0.0, 0.0))
	c_shield.set("_cs_guard_active", true)
	ally_cav.global_position = Vector3(-2.0, 0.0, 0.0)
	c_shield.call("receive_damage", p_front)
	_check(bool(c_shield.get("_cs_guard_active")) and float(c_shield.get("_knockback_timer")) <= 0.01, "Corrupt raised shield front (<=105°) immune to guard break & knockback")
	ally_cav.global_position = Vector3(2.0, 0.0, 0.0)
	c_shield.call("receive_damage", p_back)
	_check(float(c_shield.get("_knockback_timer")) > 0.05, "Corrupt raised shield back (>105°) knocked back normally")
	c_shield.queue_free()

	# 5. PARRY 取消整段衝鋒：stagger 1.8s + vuln +30% + full CD 7.0s + telemetry
	cds["charge"] = 0.0
	ally_cav.call("_start_cavalry_v2_charge", null)
	ally_cav.call("on_counter_interrupted", "parry")
	_check(str(ally_cav.get("_cav_charge_phase")).is_empty(), "PARRY cancelled whole charge")
	_check(float(ally_cav.get("_counter_stagger_timer")) >= 1.75, "PARRY stagger == 1.8s (got %.2f)" % float(ally_cav.get("_counter_stagger_timer")))
	var sm: Node = ally_cav.get("status_manager")
	_check(absf(float(sm.call("get_vulnerability_multiplier")) - 1.30) < 0.02, "PARRY vulnerability +30%% via StatusManager (got %.2f)" % float(sm.call("get_vulnerability_multiplier")))
	_check(float(cds.get("charge", 0.0)) >= 6.9, "PARRY starts full 7.0s CD")
	_check(int(_am.stage_telemetry.get("cavalry_charge_parried")) >= 1, "Telemetry recorded cavalry_charge_parried")

	# 6. 0.4s 蓄力打斷（可斷術士 corrupt_burst；不可斷盾兵 M2/M3 與 Boss）
	var mage: Node3D = _spawn("res://resources/units/enemy_mage.tres", Vector3(2.0, 0.0, 0.0), "enemy")
	mage.set("_active_action_name", "corrupt_burst")
	var p_int = dp_cls.create(ally_cav, "ally", 0, 40.0, 1.0, true, 0.0)
	p_int.charge_interrupt_dur = 0.40
	mage.call("receive_damage", p_int)
	_check(str(mage.get("_active_action_name")).is_empty() and float(mage.get("_hurt_timer")) >= 0.35, "0.4s charge_interrupt interrupted mage corrupt_burst")
	mage.queue_free()

	var sh_m2: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(2.0, 0.0, 0.0), "enemy")
	sh_m2.set("_active_action_name", "shield_cleave_270")
	sh_m2.set("_s2_phase", "charge1")
	sh_m2.call("receive_damage", p_int)
	_check(str(sh_m2.get("_active_action_name")) == "shield_cleave_270", "0.4s charge_interrupt did NOT interrupt shield M2")
	sh_m2.queue_free()

	var boss_dummy: Node3D = _spawn("res://resources/units/enemy_shield.tres", Vector3(2.0, 0.0, 0.0), "enemy")
	boss_dummy.get("data").set("is_boss", true)
	boss_dummy.set("_active_action_name", "basic")
	_check(bool(boss_dummy.call("can_be_charge_interrupted")) == false, "Boss cannot be charge_interrupted")
	boss_dummy.queue_free()

	# 7. breakthrough 條件（>=2 近戰 2.5m 內 AND 近 1.0s 受到近戰傷害）、+50% 移速 2.0s、免減速 1.5s（不解泥沼鎖）+ L1489 泥沼鎖阻擋 charge
	ally_cav.set("_counter_stagger_timer", 0.0)
	cds["breakthrough"] = 0.0
	ally_cav.set("_cav_last_melee_dmg_age", 5.0)
	var m1: Node3D = _spawn("res://resources/units/ally_spearman.tres", ally_cav.global_position + Vector3(1.2, 0.0, 0.0), "enemy")
	var m2: Node3D = _spawn("res://resources/units/ally_spearman.tres", ally_cav.global_position + Vector3(-1.2, 0.0, 0.0), "enemy")
	await _pframes(2)
	_check(bool(ally_cav.call("_can_cast_cavalry_breakthrough")) == false, "Breakthrough blocked without recent melee damage (<=1.0s)")
	ally_cav.set("_cav_last_melee_dmg_age", 0.2)
	_check(bool(ally_cav.call("_can_cast_cavalry_breakthrough")) == true, "Breakthrough allowed with >=2 melee within 2.5m AND recent melee dmg <=1.0s")
	ally_cav.call("_start_cavalry_v2_breakthrough")
	await _pframes(15)
	sm.call("apply_status", "slow", 3.0, 0.0, 0.5, false)
	sm.call("apply_status", "corrupt_mire", 3.0, 0.0, 0.35, false)
	_check(absf(float(sm.call("get_move_speed_multiplier")) - 0.75) < 0.05, "CAVALRY-02: breakthrough +50%% speed with mire 50%% slow => 0.75 (mult=%.2f)" % float(sm.call("get_move_speed_multiplier")))
	_check(bool(ally_cav.call("_is_mire_locked")) == false, "CAVALRY-02: cavalry is NOT locked by corrupt_mire")
	sm.call("remove_status", "corrupt_mire") if sm.has_method("remove_status") else null
	m1.queue_free()
	m2.queue_free()

	# 8. 防穿牆驗證：貼近邊界高速衝鋒不會穿出可行走橢圓
	ally_cav.global_position = Vector3(14.0, 0.0, 0.0)
	ally_cav.call("_cavalry_charge_substep_move", Vector3(1.0, 0.0, 0.0), 6.0, 2.5, 2.0, 2.2)
	_check(bool(_am.call("is_inside_arena_oval", ally_cav.global_position, 0.30)), "Wall clamp prevented high-speed charge from exiting arena oval (pos=%s)" % str(ally_cav.global_position))


	# 10. CAVALRY-02 新規則
	ally_cav.set("_counter_stagger_timer", 0.0)
	ally_cav.set("_hurt_timer", 0.0)
	var smc: Node = ally_cav.get("status_manager")
	for sid in ["corrupt_mire", "slow_immune", "stun", "cavalry_haste"]:
		if smc.has_method("remove_status"):
			smc.call("remove_status", sid)
	await _pframes(2)

	# 10a 泥沼：騎兵緩速 50%，其他單位維持 -40% 且封鎖
	smc.call("apply_corrupt_mire", 3.0, false, false, false, 0.30)
	_check(absf(float(smc.call("get_move_speed_multiplier")) - 0.50) < 0.02, "CAVALRY-02 mire slows cavalry by 50%% (mult=%.2f)" % float(smc.call("get_move_speed_multiplier")))
	_check(bool(ally_cav.call("_is_mire_locked")) == false, "CAVALRY-02 mire does not lock cavalry")
	var cds2: Dictionary = ally_cav.get("_skill_cooldowns")
	cds2["charge"] = 0.0
	ally_cav.set("_active_action_name", "")
	ally_cav.set("_cav_charge_phase", "")
	var mire_tgt: Node3D = _spawn("res://resources/units/ally_archer.tres", ally_cav.global_position + Vector3(4.0, 0.0, 0.0), "enemy")
	mire_tgt.set("is_dummy_passive", true)
	await _pframes(1)
	var started: bool = bool(ally_cav.call("_try_gap_closer_skill", mire_tgt, 4.0))
	_check(started and str(ally_cav.get("_active_action_name")) == "charge", "CAVALRY-02 cavalry can start charge while in mire")
	ally_cav.call("_cancel_current_action")
	smc.call("remove_status", "corrupt_mire") if smc.has_method("remove_status") else null
	var sp_other: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-6.0, 0.0, 5.0), "ally")
	await _pframes(1)
	var smo: Node = sp_other.get("status_manager")
	smo.call("apply_corrupt_mire", 3.0, false, false, false, 0.30)
	_check(absf(float(smo.call("get_move_speed_multiplier")) - 0.60) < 0.02 and bool(sp_other.call("_is_mire_locked")) == true, "Other units keep mire -40%% slow and movement-skill lock (mult=%.2f)" % float(smo.call("get_move_speed_multiplier")))
	sp_other.queue_free()
	mire_tgt.queue_free()
	await _pframes(2)

	# 10b 去程霸體：一般直擊與輕硬直不打斷 leg1；PARRY 與硬控仍打斷；回程無霸體
	ally_cav.global_position = Vector3(-6.0, 0.0, 0.0)
	var hitter: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-4.0, 0.0, 0.0), "enemy")
	hitter.set("is_dummy_passive", true)
	await _pframes(1)
	ally_cav.call("_start_cavalry_v2_charge", hitter)
	ally_cav.set("_cav_charge_phase", "leg1")
	_check(bool(ally_cav.call("_is_cavalry_out_leg_super_armor")) == true, "Out leg (leg1) has super armor")
	var hp_before: float = float(ally_cav.get("current_hp"))
	var pk = dp_cls.create(hitter, "enemy", 0, 20.0, 1.0, true, 0.0)
	ally_cav.call("receive_damage", pk)
	await _pframes(2)
	_check(str(ally_cav.get("_cav_charge_phase")) == "leg1", "Normal hit does not cancel out leg (phase=%s)" % str(ally_cav.get("_cav_charge_phase")))
	_check(float(ally_cav.get("current_hp")) < hp_before, "Normal hit still deals damage during out-leg super armor")
	ally_cav.call("apply_light_stagger", 0.5)
	await _pframes(2)
	_check(str(ally_cav.get("_cav_charge_phase")) == "leg1", "Light stagger (shield M3 stagger_non_player) does not cancel out leg")
	ally_cav.call("on_counter_interrupted", "parry")
	_check(str(ally_cav.get("_cav_charge_phase")).is_empty(), "PARRY still cancels out leg")
	ally_cav.set("_counter_stagger_timer", 0.0)
	await _pframes(2)

	ally_cav.call("_start_cavalry_v2_charge", hitter)
	ally_cav.set("_cav_charge_phase", "leg1")
	smc.call("apply_status", "stun", 1.0, 0.0, 1.0, false)
	await _pframes(2)
	_check(str(ally_cav.get("_cav_charge_phase")).is_empty(), "Hard CC (stun) still cancels out leg")
	smc.call("remove_status", "stun") if smc.has_method("remove_status") else null
	ally_cav.set("_hurt_timer", 0.0)
	await _pframes(3)

	ally_cav.call("_start_cavalry_v2_charge", hitter)
	ally_cav.set("_cav_charge_phase", "leg2")
	_check(bool(ally_cav.call("_is_cavalry_out_leg_super_armor")) == false, "Return leg (leg2) has no super armor")
	var pk2 = dp_cls.create(hitter, "enemy", 0, 20.0, 1.0, true, 0.0)
	ally_cav.call("receive_damage", pk2)
	await _pframes(2)
	_check(str(ally_cav.get("_cav_charge_phase")).is_empty(), "Normal hit cancels return leg (no super armor)")
	ally_cav.set("_hurt_timer", 0.0)
	hitter.queue_free()
	await _pframes(3)

	# 10c 對遠程倍率 3.5、近戰 2.5
	ally_cav.global_position = Vector3(-6.0, 0.0, 0.0)
	var r_arch: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(-5.2, 0.0, 0.0), "enemy")
	var m_spear: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-6.0, 0.0, 0.8), "enemy")
	r_arch.set("is_dummy_passive", true)
	m_spear.set("is_dummy_passive", true)
	await _pframes(1)
	ally_cav.set("_action_dir", Vector3(1.0, 0.0, 0.0))
	ally_cav.set("_charge_hit_targets", [])
	var ra_hp: float = float(r_arch.get("current_hp"))
	var ms_hp: float = float(m_spear.get("current_hp"))
	ally_cav.call("_deliver_cavalry_v2_charge_hits", 2.5, 2.0, 2.2)
	var ra_d: float = ra_hp - float(r_arch.get("current_hp"))
	var ms_d: float = ms_hp - float(m_spear.get("current_hp"))
	var base_dmg: float = float(ally_cav.call("_get_effective_damage"))
	print("  [INFO] ranged dmg=%.1f melee dmg=%.1f base=%.1f" % [ra_d, ms_d, base_dmg])
	_check(ra_d > 0.0 and ms_d > 0.0 and absf(ra_d / ms_d - 3.5 / 2.5) < 0.08, "Charge vs ranged uses 3.5x while melee uses 2.5x (ratio %.2f)" % (ra_d / maxf(0.01, ms_d)))
	r_arch.queue_free()
	m_spear.queue_free()
	ally_cav.call("_cancel_current_action")
	await _pframes(2)

	# 10d 去程路線：舉盾正面擋路時改走斜線；盾未舉或無盾時維持原方向
	ally_cav.global_position = Vector3(-4.0, 0.0, 0.0)
	var rsh: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(0.0, 0.0, 0.0), "enemy")
	var rarch: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(3.0, 0.0, 3.2), "enemy")
	rsh.set("is_dummy_passive", true)
	rarch.set("is_dummy_passive", true)
	rsh.set("_facing_dir", Vector3(-1.0, 0.0, 0.0))
	await _pframes(1)
	var d_noguard: Vector3 = ally_cav.call("_pick_cavalry_out_dir", Vector3(1.0, 0.0, 0.0))
	_check(d_noguard.dot(Vector3(1.0, 0.0, 0.0)) > 0.999, "Shield not raised: out direction unchanged")
	rsh.set("_shield_v2_guard_active", true)
	var d_guard: Vector3 = ally_cav.call("_pick_cavalry_out_dir", Vector3(1.0, 0.0, 0.0))
	var shields_arr: Array[Node3D] = [rsh]
	var still_front: bool = bool(ally_cav.call("_cavalry_line_hits_shield_front", d_guard, 8.0, 1.2, shields_arr))
	print("  [INFO] guarded out dir=%s angle=%.1f" % [str(d_guard), rad_to_deg(Vector3(1.0, 0.0, 0.0).angle_to(d_guard))])
	_check(d_guard.dot(Vector3(1.0, 0.0, 0.0)) < 0.999 and not still_front, "Raised shield front on path: out direction reroutes off the shield front")
	_check(d_guard.z > 0.0, "Rerouted line leans toward the archer side")
	rsh.queue_free()
	rarch.queue_free()
	await _pframes(2)

	# 9. CSV v1.1 輸出驗證（7 欄位）
	var csv_path: String = str(_am.stage_telemetry.call("finalize_and_write", "victory", 1, 0))
	var csv_txt: String = FileAccess.get_file_as_string(csv_path) if not csv_path.is_empty() else ""
	for k in [
		"cavalry_charge_casts",
		"cavalry_charge_parried",
		"cavalry_breakthrough_casts",
		"cavalry_charge_dmg_total",
		"cavalry_kb_units",
		"cavalry_backline_hits",
		"cavalry_interrupts",
	]:
		_check(csv_txt.find("result,%s," % k) != -1, "CSV v1.1 contains result,%s" % k)

	print("=== CAVALRY-01 v2 ACCEPTANCE SUMMARY: %d/%d PASSED ===" % [_checks - _fails.size(), _checks])
	quit(0 if _fails.is_empty() else 1)
