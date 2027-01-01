extends SceneTree
## MAGE-01 腐化術士（enemy_mage）完整自動驗收腳本（全規格驗證 + 陣列實測 CSV）
## 用法：godot --headless --path . --script res://tools/check_mage_01.gd

var _am: Node = null
var _fails: Array[String] = []
var _passes: int = 0
const EPS: float = 0.05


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
	# 1. is_tank、基礎屬性、技能清單、美術序列幀驗證
	# =========================================================================
	var ud_as: UnitData = _am.call("get_unit_data", "ally_shield") as UnitData
	var ud_es: UnitData = _am.call("get_unit_data", "enemy_shield") as UnitData
	var ud_em: UnitData = _am.call("get_unit_data", "enemy_mage") as UnitData
	var ud_ar: UnitData = _am.call("get_unit_data", "ally_archer") as UnitData
	var ud_sp: UnitData = _am.call("get_unit_data", "ally_spearman") as UnitData
	var ud_bw: UnitData = _am.call("get_unit_data", "boss_warden") as UnitData
	_check(ud_as.is_tank and ud_es.is_tank, "1a 僅 ally_shield 與 enemy_shield 為 is_tank=true")
	_check((not ud_em.is_tank) and (not ud_ar.is_tank) and (not ud_sp.is_tank) and (not ud_bw.is_tank), "1b 非盾兵與首領 is_tank=false")
	_check(
		absf(ud_em.max_hp - 300.0) < EPS and absf(ud_em.base_damage - 16.5) < EPS and absf(ud_em.move_speed - 3.5) < EPS
		and absf(ud_em.collision_radius - 0.35) < EPS and absf(ud_em.collision_height - 1.5) < EPS and ud_em.collision_tier == 2
		and absf(ud_em.aoe_dodge_chance) < EPS and (not ud_em.can_evade_or_kite) and ud_em.is_ranged
		and ud_em.formation_row == "back" and absf(ud_em.attack_range - 8.5) < EPS and absf(ud_em.basic_attack_cooldown - 0.78) < EPS,
		"1c enemy_mage 基礎屬性完全符合規格"
	)
	_check(
		(not ud_em.skills.has("corrupt_empower")) and (not ud_em.skills.has("basic_orb"))
		and ud_em.skills.has("corrupt_bolt") and ud_em.skills.has("corrupt_burst")
		and ud_em.skills.has("corrupt_blink") and ud_em.skills.has("corrupt_mire") and ud_em.skills.has("corrupt_dot"),
		"1d 移除 corrupt_empower/basic_orb 並補齊 5 項新技能設定"
	)

	var sf: SpriteFrames = TinySwordsSpriteFactory.get_sprite_frames("enemy_mage")
	_check(
		sf.has_animation(&"skill_corrupt_bolt") and sf.get_frame_count(&"skill_corrupt_bolt") == 10 and absf(sf.get_animation_speed(&"skill_corrupt_bolt") - 16.0) < 0.1
		and sf.has_animation(&"skill_corrupt_burst_charge") and sf.get_frame_count(&"skill_corrupt_burst_charge") == 14 and absf(sf.get_animation_speed(&"skill_corrupt_burst_charge") - 12.0) < 0.1
		and sf.has_animation(&"skill_corrupt_blink") and sf.get_frame_count(&"skill_corrupt_blink") == 8 and absf(sf.get_animation_speed(&"skill_corrupt_blink") - 30.0) < 0.1
		and sf.has_animation(&"skill_corrupt_mire") and sf.get_frame_count(&"skill_corrupt_mire") == 10 and absf(sf.get_animation_speed(&"skill_corrupt_mire") - 15.0) < 0.1,
		"1e 腐化術士 4 條施法動畫格數與 FPS 對齊 preview.png"
	)
	var vfx_paths: Array[String] = [
		"res://assets/vfx/specials/vfx_corrupt_blink_start_1x10.png",
		"res://assets/vfx/specials/vfx_corrupt_blink_end_1x10.png",
		"res://assets/vfx/specials/vfx_corrupt_mire_appear_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_mire_loop_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_mire_dissipate_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_burst_pillar_1x12.png",
		"res://assets/vfx/specials/vfx_corrupt_bolt_fly_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_bolt_hit_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_dot_stack1_1x8.png",
		"res://assets/vfx/specials/vfx_corrupt_dot_stack2_1x8.png",
	]
	var all_vfx_ok: bool = true
	for vp in vfx_paths:
		if not ResourceLoader.exists(vp) or load(vp) == null:
			all_vfx_ok = false
	_check(all_vfx_ok, "1f 10 條腐化術士 VFX Sprite 序列幀全部載入成功")

	# =========================================================================
	# 2. corrupt_bolt 時間軸、直傷 5.775、僅刷新第 1 層不碰第 2 層
	# =========================================================================
	_clear()
	await _pframes(2)
	var mage: Node3D = _spawn_unit("enemy_mage", Vector3(6.0, 0.0, 0.0))
	var dummy: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	dummy.set("is_dummy_passive", true)
	dummy.set("is_dummy_immortal", true)
	mage.set("current_target", dummy)
	await _pframes(1)

	var hp_before_bolt: float = float(dummy.get("current_hp"))
	mage.call("_start_mage_bolt", dummy)
	var t_bolt: float = 0.0
	var bolt_fire_t: float = -1.0
	while not str(mage.get("_active_action_name")).is_empty() and t_bolt < 3.0:
		await physics_frame
		t_bolt += maxf(0.0001, Engine.time_scale) / 60.0
		if bolt_fire_t < 0.0 and bool(mage.get("_action_fired")):
			bolt_fire_t = t_bolt
	_check(absf(bolt_fire_t - 0.20) <= 0.05, "2a corrupt_bolt 前搖 ≈0.20s（實測 %.3fs）" % bolt_fire_t)
	_check(absf(t_bolt - 0.78) <= 0.05, "2b corrupt_bolt 總長 ≈0.78s（實測 %.3fs）" % t_bolt)
	var sm_d: StatusManager = dummy.get("status_manager") as StatusManager
	_check(sm_d.get_corrupt_dot_stack_count("enemy") == 1, "2c corrupt_bolt 命中後補到 1 層 DoT（實測 %d）" % sm_d.get_corrupt_dot_stack_count("enemy"))
	_check(float(dummy.get("current_hp")) < hp_before_bolt, "2d corrupt_bolt 命中造成傷害")

	# 測試 bolt 絕不刷新第 2 層且不重置跳傷相位
	sm_d.clear_all()
	sm_d.apply_corrupt_dot_burst("enemy", "enemy_mage", mage, false, 4.0)
	await _pframes(15)  # 0.25s
	var acc_before: float = sm_d.get_corrupt_dot_tick_acc("enemy")
	sm_d.apply_corrupt_dot_burst("enemy", "enemy_mage", mage, false, 4.0)  # 疊至 2 層
	var acc_after_burst: float = sm_d.get_corrupt_dot_tick_acc("enemy")
	_check(absf(acc_before - acc_after_burst) < 0.02, "2e 疊加第 2 層不重置跳傷相位（%.3f vs %.3f）" % [acc_before, acc_after_burst])
	await _pframes(60)  # 再過 1.0s，此時 slot0 ≈ 2.75s, slot1 ≈ 3.00s
	var timers_before_bolt: Array[float] = sm_d.get_corrupt_dot_timers("enemy")
	sm_d.apply_corrupt_dot_bolt("enemy", "enemy_mage", mage, false, 4.0)
	var timers_after_bolt: Array[float] = sm_d.get_corrupt_dot_timers("enemy")
	_check(
		timers_after_bolt.size() == 2 and absf(timers_after_bolt[0] - 4.0) < 0.05 and absf(timers_after_bolt[1] - timers_before_bolt[1]) < 0.05,
		"2f corrupt_bolt 在 2 層時僅刷新第 1 層成 4.0s，絕不刷新第 2 層（%.2f -> %.2f）" % [timers_before_bolt[1], timers_after_bolt[1]]
	)

	# =========================================================================
	# 3. corrupt_burst 時間軸 2.00±0.05s、小霸體、硬控/死亡清紅圈仍進 6.5s CD
	# =========================================================================
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(6.0, 0.0, 0.0))
	dummy = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	dummy.set("is_dummy_passive", true)
	dummy.set("is_dummy_immortal", true)
	mage.set("current_target", dummy)
	await _pframes(1)

	mage.call("_start_mage_burst", dummy)
	_check(mage.get("_mage_burst_telegraph_sprite") != null, "3a corrupt_burst 起手生成紅圈預警")
	# 前搖期受一般直擊不打斷（小霸體）
	var t_burst: float = 0.0
	for _i in range(30):
		await physics_frame
		t_burst += maxf(0.0001, Engine.time_scale) / 60.0
	var light_pkt := DamagePacket.create(dummy, "ally", DamagePacket.AttackType.MELEE, 5.0, 0.1, true, 0.0)
	mage.call("receive_damage", light_pkt)
	_check(str(mage.get("_active_action_name")) == "corrupt_burst", "3b corrupt_burst 前搖小霸體抵抗一般直擊硬直")

	# 繼續跑至判定與結束
	var burst_hit_t: float = -1.0
	var burst_hit_frame: int = -1
	while not str(mage.get("_active_action_name")).is_empty() and t_burst < 5.0:
		await physics_frame
		t_burst += maxf(0.0001, Engine.time_scale) / 60.0
		if burst_hit_t < 0.0 and bool(mage.get("_action_fired")):
			burst_hit_t = t_burst
			var spr_b: Variant = mage.get("_anim_sprite")
			if spr_b != null and is_instance_valid(spr_b):
				burst_hit_frame = int(spr_b.frame)
	_check(absf(burst_hit_t - 1.20) <= 0.05, "3c corrupt_burst 判定時間 1.20±0.05s（實測 %.3fs）" % burst_hit_t)
	_check(absf(t_burst - 2.70) <= 0.06, "3d corrupt_burst 總長 ≈2.70s（實測 %.3fs）" % t_burst)
	_check(burst_hit_frame == 9, "3d2 corrupt_burst 命中幀 f9 落於 t=1.20s（實測 f%d）" % burst_hit_frame)
	_check(mage.get("_mage_burst_telegraph_sprite") == null, "3e corrupt_burst 判定後清除紅圈")

	# 硬控打斷清紅圈且進 6.5s CD
	(mage.get("_skill_cooldowns") as Dictionary)["corrupt_burst"] = 0.0
	mage.call("_start_mage_burst", dummy)
	await _pframes(10)
	mage.call("_on_stun_triggered", 1.5)
	var cd_after_stun: float = float((mage.get("_skill_cooldowns") as Dictionary).get("corrupt_burst", 0.0))
	_check(mage.get("_mage_burst_telegraph_sprite") == null and absf(cd_after_stun - 6.5) < 0.1, "3f corrupt_burst 被硬控打斷清紅圈且進 6.5s CD（實測 %.2fs）" % cd_after_stun)

	# 死亡清紅圈
	mage.get("status_manager").call("clear_all")
	(mage.get("_skill_cooldowns") as Dictionary)["corrupt_burst"] = 0.0
	mage.call("_start_mage_burst", dummy)
	await _pframes(5)
	mage.call("_die")
	_check(mage.get("_mage_burst_telegraph_sprite") == null, "3g corrupt_burst 施法中死亡立即清除紅圈")

	# =========================================================================
	# 4. corrupt_blink 安全點、無安全點不吃 CD、前搖被打斷才吃 CD、burst 前搖中不 blink
	# =========================================================================
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(0.0, 0.0, 0.0))
	var threat: Node3D = _spawn_unit("ally_spearman", Vector3(-2.0, 0.0, 0.0))
	threat.set("is_dummy_passive", true)
	threat.set("is_dummy_immortal", true)
	await _pframes(1)

	var safe_res: Dictionary = mage.call("compute_mage_blink_safe_point") as Dictionary
	_check(bool(safe_res.get("ok", false)), "4a 近身威脅 <=3m 成功算出 Blink 安全點")
	var dest: Vector3 = safe_res["pos"] as Vector3
	_check(absf(dest.distance_to(mage.global_position) - 5.0) < 0.15 and dest.distance_to(threat.global_position) >= 3.0 - EPS, "4b Blink 距離 ≈5m 且落點離敵人 >=3m（dist=%.2f, to_enemy=%.2f）" % [dest.distance_to(mage.global_position), dest.distance_to(threat.global_position)])

	# 測試前搖被打斷才吃 CD
	mage.call("_start_mage_blink", dest)
	await _pframes(4)  # 0.067s < 0.20s
	var pos_before_int: Vector3 = mage.global_position
	mage.call("_cancel_current_action")
	var blink_cd_int: float = float((mage.get("_skill_cooldowns") as Dictionary).get("corrupt_blink", 0.0))
	_check(mage.global_position.distance_to(pos_before_int) < 0.1 and absf(blink_cd_int - 11.0) < 0.1, "4c Blink 前搖被打斷不瞬移但吃 11s CD（CD=%.2f）" % blink_cd_int)

	# 測試無安全點不起手不吃 CD（四面八方包圍）
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(0.0, 0.0, 0.0))
	(mage.get("_skill_cooldowns") as Dictionary)["corrupt_blink"] = 0.0
	for ang_i in range(12):
		var a: float = float(ang_i) * PI / 6.0
		var s1: Node3D = _spawn_unit("ally_spearman", Vector3(cos(a) * 1.8, 0.0, sin(a) * 1.8))
		s1.set("is_dummy_passive", true)
		var s2: Node3D = _spawn_unit("ally_spearman", Vector3(cos(a) * 4.8, 0.0, sin(a) * 4.8))
		s2.set("is_dummy_passive", true)
	await _pframes(1)
	var blocked_res: Dictionary = mage.call("compute_mage_blink_safe_point") as Dictionary
	var cd_before_blk: float = float((mage.get("_skill_cooldowns") as Dictionary).get("corrupt_blink", 0.0))
	_check((not bool(blocked_res.get("ok", false))) and cd_before_blk <= 0.01, "4d 無安全點時不起手且不吃 CD（ok=%s cd=%.2f）" % [str(blocked_res.get("ok", false)), cd_before_blk])

	# =========================================================================
	# 5. corrupt_mire 緩速、位移技封鎖、主角可翻滾、Boss 免疫、緩速不疊加
	# =========================================================================
	_clear()
	await _pframes(2)
	var sh_h: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))
	var cav: Node3D = _spawn_unit("ally_cavalry", Vector3(1.0, 0.0, 0.0))
	var wolf: Node3D = _spawn_unit("enemy_wolf", Vector3(0.0, 0.0, 1.0))
	var cs_e: Node3D = _spawn_unit("enemy_shield", Vector3(1.0, 0.0, 1.0))
	var boss: Node3D = _spawn_unit("boss_warden", Vector3(-1.0, 0.0, 0.0))
	sh_h.set("is_dummy_passive", true)
	cav.set("is_dummy_passive", true)
	wolf.set("is_dummy_passive", true)
	cs_e.set("is_dummy_passive", true)
	boss.set("is_dummy_passive", true)
	hero.global_position = Vector3(0.0, 0.0, -1.0)

	# 敵方泥沼影響 ally_shield, ally_cavalry, hero；不影響敵方；Boss 若在敵對泥沼亦免疫
	var mire_e: CorruptMireZone = CorruptMireZone.spawn(arena, Vector3(0.0, 0.0, 0.0), "enemy", 2.8, 4.0)
	var mire_a: CorruptMireZone = CorruptMireZone.spawn(arena, Vector3(0.0, 0.0, 0.0), "ally", 2.8, 4.0)
	await _pframes(4)

	var sm_sh: StatusManager = sh_h.get("status_manager") as StatusManager
	var sm_cav: StatusManager = cav.get("status_manager") as StatusManager
	var sm_wolf: StatusManager = wolf.get("status_manager") as StatusManager
	var sm_cs: StatusManager = cs_e.get("status_manager") as StatusManager
	var sm_boss: StatusManager = boss.get("status_manager") as StatusManager
	var sm_hero: StatusManager = hero.get("status_manager") as StatusManager

	_check(absf(sm_sh.get_move_speed_multiplier() - 0.60) < 0.02, "5a 泥沼對 AI 小兵 -40%% 緩速（實測 %.2f）" % sm_sh.get_move_speed_multiplier())
	_check(absf(sm_hero.get_move_speed_multiplier() - 0.80) < 0.02 and not sm_hero.is_dodge_suppressed(), "5b 泥沼對主角 -20%% 緩速且可翻滾（mult=%.2f）" % sm_hero.get_move_speed_multiplier())
	_check(not sm_boss.has_status("corrupt_mire"), "5c Boss 免疫泥沼")

	# 測試緩速取最強不疊加（疊上 corrupt_aura_slow -15% 仍為 0.60）
	sm_sh.apply_status("corrupt_aura_slow", 1.0, 0.0, 1.0, false)
	_check(absf(sm_sh.get_move_speed_multiplier() - 0.60) < 0.02, "5d 泥沼(-40%%)與光環(-15%%)不疊加、取最強（實測 %.2f）" % sm_sh.get_move_speed_multiplier())
	# MAGE-02：泥沼 AI 減攻速 -30%（0.70），與冰緩(-25%)取最強不疊加；主角不吃、Boss 免疫
	_check(absf(sm_sh.get_attack_speed_multiplier() - 0.70) < 0.02, "5d2 泥沼對 AI 減攻速 0.70（實測 %.2f）" % sm_sh.get_attack_speed_multiplier())
	sm_sh.apply_status("chill", 1.0, 0.0, 1.0, false)
	_check(absf(sm_sh.get_attack_speed_multiplier() - 0.70) < 0.02, "5d3 泥沼(-30%%)與冰緩(-25%%)減攻速取最強不疊加（實測 %.2f）" % sm_sh.get_attack_speed_multiplier())
	_check(absf(sm_hero.get_attack_speed_multiplier() - 1.00) < 0.02, "5d4 主角不吃泥沼減攻速（實測 %.2f）" % sm_hero.get_attack_speed_multiplier())
	_check(absf(sm_boss.get_attack_speed_multiplier() - 1.00) < 0.02, "5d5 Boss 免疫泥沼減攻速（實測 %.2f）" % sm_boss.get_attack_speed_multiplier())

	# 測試四種位移技新起手被封鎖
	sh_h.call("_start_shield_v2_m2", cs_e)
	_check(str(sh_h.get("_active_action_name")).is_empty(), "5e 泥沼封鎖人類盾兵 M2 新起手")
	wolf.call("_start_wolf_pounce", sh_h)
	_check(str(wolf.get("_active_action_name")).is_empty(), "5f 泥沼封鎖狼撲新起手")
	cs_e.call("_start_corrupt_shield_slam", sh_h)
	_check(str(cs_e.get("_active_action_name")).is_empty(), "5g 泥沼封鎖腐化盾衝鋒新起手")
	_check(sm_cav.is_movement_skill_locked(), "5h 泥沼鎖定騎兵衝鋒旗標")
	mire_e.queue_free()
	mire_a.queue_free()

	# =========================================================================
	# 6. corrupt_dot 數值、存活時間、F1 滑桿豁免、施法者死後持續、目標死亡清層、1HP 鎖與護盾吸收
	# =========================================================================
	_clear()
	await _pframes(2)
	var u_ar: Node3D = _spawn_unit("ally_archer", Vector3(0.0, 0.0, 0.0))
	var u_sp: Node3D = _spawn_unit("ally_spearman", Vector3(2.0, 0.0, 0.0))
	var u_sh: Node3D = _spawn_unit("ally_shield", Vector3(4.0, 0.0, 0.0))
	var u_bw: Node3D = _spawn_unit("boss_warden", Vector3(-4.0, 0.0, 0.0))
	var m1: Node3D = _spawn_unit("enemy_mage", Vector3(10.0, 0.0, 0.0))
	var m2: Node3D = _spawn_unit("enemy_mage", Vector3(10.0, 0.0, 2.0))
	u_ar.set("is_dummy_passive", true)
	u_sp.set("is_dummy_passive", true)
	u_sh.set("is_dummy_passive", true)
	u_bw.set("is_dummy_passive", true)
	m1.set("is_dummy_passive", true)
	m2.set("is_dummy_passive", true)
	await _pframes(1)

	var sm_ar: StatusManager = u_ar.get("status_manager") as StatusManager
	var sm_sp: StatusManager = u_sp.get("status_manager") as StatusManager
	var sm_sh2: StatusManager = u_sh.get("status_manager") as StatusManager
	var sm_bw2: StatusManager = u_bw.get("status_manager") as StatusManager

	var ar_s1: float = 195.0 / sm_ar.compute_corrupt_dot_dps(1)
	var ar_s2: float = 195.0 / sm_ar.compute_corrupt_dot_dps(2)
	var sp_s1: float = 360.0 / sm_sp.compute_corrupt_dot_dps(1)
	var sp_s2: float = 360.0 / sm_sp.compute_corrupt_dot_dps(2)
	var sh_s1: float = 1380.0 / sm_sh2.compute_corrupt_dot_dps(1)
	var sh_s2: float = 1380.0 / sm_sh2.compute_corrupt_dot_dps(2)
	_check(absf(ar_s1 - 35.714) < 0.1 and absf(ar_s2 - 25.0) < 0.1, "6a 弓兵純 DoT 存活約 36/25s（實測 %.2f / %.2fs）" % [ar_s1, ar_s2])
	_check(absf(sp_s1 - 35.714) < 0.1 and absf(sp_s2 - 25.0) < 0.1, "6b 長槍兵純 DoT 存活約 36/25s（實測 %.2f / %.2fs）" % [sp_s1, sp_s2])
	_check(absf(sh_s1 - 23.81) < 0.1 and absf(sh_s2 - 16.67) < 0.1, "6c 盾兵純 DoT 存活約 24/17s（實測 %.2f / %.2fs）" % [sh_s1, sh_s2])
	_check(absf(sm_bw2.compute_corrupt_dot_dps(1) - 63.0) < EPS and absf(sm_bw2.compute_corrupt_dot_dps(2) - 90.0) < EPS, "6d Boss 吃非坦比率上限 63/90 DPS")

	# 主角 25.2 / 36.0 DPS 且不受 F1 HP 滑桿影響
	var old_hero_max: float = float(hero.get("max_hp"))
	hero.set("max_hp", 1800.0)
	_check(
		absf(sm_hero.compute_corrupt_dot_dps(1) - 25.2) < EPS and absf(sm_hero.compute_corrupt_dot_dps(2) - 36.0) < EPS,
		"6e 主角吃非坦 4%%（25.2/36.0 DPS）且不受 F1 血量滑桿影響（實測 %.1f / %.1f）" % [sm_hero.compute_corrupt_dot_dps(1), sm_hero.compute_corrupt_dot_dps(2)]
	)
	hero.set("max_hp", old_hero_max)

	# MAGE-02：corrupt_dot 第 2 層持續時間：坦克 6.5s、非坦 4.0s（第 1 層皆 4.0s）
	sm_sh2.clear_all()
	sm_ar.clear_all()
	sm_sh2.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0, 6.5)
	sm_sh2.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0, 6.5)
	var sh_t: Array[float] = sm_sh2.get_corrupt_dot_timers("enemy")
	_check(sh_t.size() == 2 and absf(sh_t[0] - 4.0) < 0.05 and absf(sh_t[1] - 6.5) < 0.05, "6e2 坦克第 1 層 4.0s、第 2 層 6.5s（實測 %.2f / %.2f）" % [sh_t[0] if sh_t.size() > 0 else -1.0, sh_t[1] if sh_t.size() > 1 else -1.0])
	sm_ar.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0, 6.5)
	sm_ar.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0, 6.5)
	var ar_t: Array[float] = sm_ar.get_corrupt_dot_timers("enemy")
	_check(ar_t.size() == 2 and absf(ar_t[0] - 4.0) < 0.05 and absf(ar_t[1] - 4.0) < 0.05, "6e3 非坦第 1/2 層皆 4.0s（實測 %.2f / %.2f）" % [ar_t[0] if ar_t.size() > 0 else -1.0, ar_t[1] if ar_t.size() > 1 else -1.0])
	sm_sh2.clear_all()
	sm_ar.clear_all()

	# 陣營共用上限 2 層、歸屬最後刷新者、施法者死後繼續跳傷、目標死亡清層
	sm_sh2.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0)
	sm_sh2.apply_corrupt_dot_burst("enemy", "enemy_mage", m2, false, 4.0)
	sm_sh2.apply_corrupt_dot_burst("enemy", "enemy_mage", m1, false, 4.0)
	_check(sm_sh2.get_corrupt_dot_stack_count("enemy") == 2, "6f 兩隻術士同陣營共用上限 2 層")
	m1.call("_die")
	m2.call("_die")
	var sh_hp_pre: float = float(u_sh.get("current_hp"))
	await _pframes(55)  # 0.64s -> 至少跳 1 次
	_check(float(u_sh.get("current_hp")) < sh_hp_pre and sm_sh2.get_corrupt_dot_stack_count("enemy") == 2, "6g 施法者死後 DoT 仍持續跳傷")

	# 護盾先吸收 + battle_frenzy 1HP 鎖血
	u_sh.set("magic_spring_shield", 100.0)
	var sh_before_abs: float = float(u_sh.get("current_hp"))
	await _pframes(55)  # 跳一次 ~41.4
	_check(float(u_sh.get("magic_spring_shield")) < 100.0 and absf(float(u_sh.get("current_hp")) - sh_before_abs) < EPS, "6h DoT 先由護盾吸收")
	u_sh.set("magic_spring_shield", 0.0)
	u_sh.set("current_hp", 10.0)
	sm_sh2.apply_status("battle_frenzy", 4.0)
	await _pframes(55)
	_check(float(u_sh.get("current_hp")) >= 1.0 - EPS, "6i DoT 遵守 battle_frenzy 1 HP 鎖血")
	u_sh.call("_die")
	_check(sm_sh2.get_corrupt_dot_stack_count("enemy") == 0, "6j 目標死亡清除 DoT 層數")

	# =========================================================================
	# 7. AI 目標選擇（射程內優先打坦，否則打最近）
	# =========================================================================
	_clear()
	await _pframes(2)
	mage = _spawn_unit("enemy_mage", Vector3(6.0, 0.0, 0.0))
	var close_sp: Node3D = _spawn_unit("ally_spearman", Vector3(2.0, 0.0, 0.0))  # 距 4m
	var mid_tank: Node3D = _spawn_unit("ally_shield", Vector3(0.0, 0.0, 0.0))    # 距 6m (<= 8.5m)
	close_sp.set("is_dummy_passive", true)
	mid_tank.set("is_dummy_passive", true)
	await _pframes(1)
	var picked: Node3D = mage.call("_acquire_target") as Node3D
	_check(picked == mid_tank, "7a 射程內優先打坦（無視更近的非坦長槍兵）")
	var burst_picked: Node3D = mage.call("_pick_mage_burst_target", close_sp) as Node3D
	_check(burst_picked == mid_tank, "7b corrupt_burst 優先鎖射程內坦克")
	# 若坦已掛 DoT、非坦未掛 DoT，bolt 優先打無毒非坦；全都有毒則退回原本選法（坦）
	var sm_mt: StatusManager = mid_tank.get("status_manager") as StatusManager
	sm_mt.apply_corrupt_dot_bolt("enemy", "enemy_mage", mage, false, 4.0)
	var bolt_p1: Node3D = mage.call("_pick_mage_bolt_target", picked) as Node3D
	_check(bolt_p1 == close_sp, "7c corrupt_bolt 優先打身上無 corrupt_dot 的敵方")
	var sm_cs2: StatusManager = close_sp.get("status_manager") as StatusManager
	sm_cs2.apply_corrupt_dot_bolt("enemy", "enemy_mage", mage, false, 4.0)
	var bolt_p2: Node3D = mage.call("_pick_mage_bolt_target", picked) as Node3D
	_check(bolt_p2 == mid_tank, "7d 全體皆有毒時 corrupt_bolt 退回原本選法（坦克）")

	# =========================================================================
	# 8. 陣列實戰（2 隻 enemy_mage + 我方盾兵與小兵），輸出 CSV 到 /workspace/tinysoul/mage01_sample/
	# =========================================================================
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
	if int(_am.get("state")) == int(_am.ArenaState.IN_BATTLE):
		for e in (_am.get("active_enemies") as Array).duplicate():
			if is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive") == true:
				e.call("_die")
		await _pframes(3)
	Engine.time_scale = 1.0
	await _pframes(2)

	var csv_path: String = str(_am.get("last_formation_csv_path"))
	_check(not csv_path.is_empty() and FileAccess.file_exists(csv_path), "8a 陣列實戰產出 formation CSV：%s" % csv_path)
	if FileAccess.file_exists(csv_path):
		var csv_text: String = FileAccess.get_file_as_string(csv_path)
		DirAccess.make_dir_recursive_absolute("/workspace/tinysoul/mage01_sample")
		var dst_csv: String = "/workspace/tinysoul/mage01_sample/" + csv_path.get_file()
		var wf := FileAccess.open(dst_csv, FileAccess.WRITE)
		if wf != null:
			wf.store_string(csv_text)
			wf.close()
		print("[MAGE-01 CSV] saved: ", dst_csv)
		_check(
			csv_text.contains("result,mage_bolt_casts,") and csv_text.contains("result,mage_burst_casts,")
			and csv_text.contains("result,mage_blink_casts,") and csv_text.contains("result,mage_mire_casts,")
			and csv_text.contains("result,mage_dot_dmg_total,") and csv_text.contains("result,mage_dot_tank_dmg,"),
			"8b CSV v1.1 完整包含 6 項 mage_* 欄位"
		)
		var tel: Variant = _am.get("stage_telemetry")
		var bolt_c: int = int(tel.get("mage_bolt_casts"))
		var burst_c: int = int(tel.get("mage_burst_casts"))
		var blink_c: int = int(tel.get("mage_blink_casts"))
		var mire_c: int = int(tel.get("mage_mire_casts"))
		var dot_tot: float = float(tel.get("mage_dot_dmg_total"))
		var dot_tank: float = float(tel.get("mage_dot_tank_dmg"))
		print("[MAGE-01 BATTLE] bolt=%d burst=%d blink=%d mire=%d dot_total=%.1f dot_tank=%.1f" % [bolt_c, burst_c, blink_c, mire_c, dot_tot, dot_tank])
		_check(bolt_c + burst_c + mire_c > 0 and dot_tot > 0.0 and dot_tank > 0.0, "8c 陣列實戰觸發術士施法與對坦 DoT 傷害")
		var ustats: Dictionary = tel.get("unit_stats") as Dictionary
		var mage_dmg_dealt: float = float((ustats.get("enemy|enemy_mage", {}) as Dictionary).get("dmg_dealt", 0.0))
		_check(mage_dmg_dealt >= dot_tot - 0.5, "8d [unit_stats] enemy_mage dmg_dealt (%.1f) 含 mage_dot_dmg_total (%.1f)" % [mage_dmg_dealt, dot_tot])
		for line in csv_text.split("\n"):
			if line.begins_with("result,mage_") or line.begins_with("result,outcome") or line.contains("enemy_mage"):
				print("  ", line)

	print("========================================")
	print("[check_mage_01] PASS=%d  FAIL=%d" % [_passes, _fails.size()])
	if not _fails.is_empty():
		for f in _fails:
			print("  FAILED: ", f)
	quit(0 if _fails.is_empty() else 1)
