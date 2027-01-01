extends SceneTree
## SPITTER-01 v2 腐化刺兵（enemy_lancer）完整自動化驗收腳本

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


func _count_fan_spikes() -> int:
	var c: int = 0
	for n in get_nodes_in_group("arena_transient_fx"):
		if is_instance_valid(n) and n.get("is_spitter_fan_spike") == true:
			c += 1
	return c


func _run_all() -> void:
	print("=== SPITTER-01 v2 ACCEPTANCE START ===")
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

	_am.stage_telemetry.start_stage({"stage_id": "spitter_02_check", "label": "SPITTER-01 v2 Check"})

	# 1. 基礎數值與 V132 刪除驗證
	var res_ud: Resource = load("res://resources/units/enemy_lancer.tres")
	_check(absf(float(res_ud.get("max_hp")) - 550.0) < 0.1, "Base max_hp == 550.0")
	_check(bool(res_ud.get("is_tank")) == false, "Base is_tank == false")
	_check(absf(float(res_ud.get("base_damage")) - 16.0) < 0.1, "Base base_damage == 16.0")
	_check(absf(float(res_ud.get("move_speed")) - 4.2) < 0.01, "Base move_speed == 4.2")
	_check(absf(float(res_ud.get("aoe_dodge_chance"))) < 0.001, "Base aoe_dodge_chance == 0.0")
	var proj_src: String = FileAccess.get_file_as_string("res://scripts/ai/ai_projectile.gd")
	_check(proj_src.find("_build_bone_spike_visual") == -1, "V132 _build_bone_spike_visual deleted from ai_projectile.gd")

	var spitter: Node3D = _spawn("res://resources/units/enemy_lancer.tres", Vector3(4.0, 0.0, 0.0), "enemy")
	await _pframes(2)
	var stun_c: Node = spitter.get("stun_component")
	var st_th: float = float(stun_c.get("max_hp_ref")) * float(stun_c.get("threshold_ratio")) if stun_c != null else 0.0
	_check(absf(st_th - 110.0) < 0.5, "Stun threshold == 110 (got %.1f)" % st_th)
	_check(spitter.call("_resolve_attack_anim_name", "pierce_spike") == &"skill_stab_spike_burst", "pierce_spike uses ART-SP-87")
	_check(spitter.call("_resolve_attack_anim_name", "spike_retreat") == &"skill_ground_spikes", "spike_retreat uses ART-SP-88")

	# 2. 前搖期間目標死亡／閃離 → 1.5s 短 CD
	var temp_t: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(0.0, 0.0, 0.0), "ally")
	temp_t.set("is_dummy_passive", true)
	spitter.call("_start_spitter_v2_pierce", temp_t)
	await _pframes(12)
	temp_t.global_position = Vector3(-12.0, 0.0, 0.0) # 閃出 > 7.5m
	await _pframes(4)
	var cds: Dictionary = spitter.get("_skill_cooldowns")
	var scd: float = float(cds.get("pierce_spike", 0.0))
	_check(str(spitter.get("_active_action_name")).is_empty() and scd >= 1.4 and scd <= 2.0, "Windup target dodge -> 1.5s short CD (got %.2f)" % scd)
	temp_t.queue_free()
	await _pframes(2)

	# 3. 主刺空揮（無目標）→ 銷毀且不吐骨刺
	cds["pierce_spike"] = 0.0
	spitter.set("_facing_dir", Vector3(-1.0, 0.0, 0.0))
	spitter.call("_start_spitter_v2_pierce", null)
	var saw_hold_f4: bool = false
	var saw_glint: bool = false
	var anim_sp: AnimatedSprite3D = spitter.get("_anim_sprite") as AnimatedSprite3D
	var fan_on_miss: int = 0
	for _f in range(120):
		await physics_frame
		if anim_sp.animation == &"skill_stab_spike_burst" and anim_sp.frame == 4:
			saw_hold_f4 = true
		if bool(spitter.get("_spitter_pierce_glint_fired")):
			saw_glint = true
		fan_on_miss = maxi(fan_on_miss, _count_fan_spikes())
		if str(spitter.get("_active_action_name")).is_empty() and _f > 40:
			break
	_check(saw_hold_f4, "ART-SP-87 stretched hold on f4 during 0.70s windup")
	_check(saw_glint, "Yellow flash + timing ring fired in last 0.30s of windup")
	_check(fan_on_miss == 0, "Main spike miss spawned 0 bone spikes")
	_check(float(cds.get("pierce_spike", 0.0)) >= 6.4, "Full CD >= 6.5s started after pierce_spike")

	# 4. 主刺命中：2.0x (32 dmg)、無擊退、0.4s 蓄力打斷聖焰法師引導、背後 4 發骨刺（±20°/±50°、0.8x = 12.8 dmg、2.5m 擊退、排除主目標、每目標至多吃 1 發）
	var hmage: Node3D = _spawn("res://resources/units/ally_holy_mage.tres", Vector3(0.0, 0.0, 0.0), "ally")
	hmage.get("data").set("move_speed", 0.0)
	hmage.set("_active_action_name", "holy_flame_beam")
	hmage.set("_action_timer", 0.0)
	hmage.set("_action_total", 9.0)
	hmage.set("_beam_active", true)
	hmage.set("_beam_remaining", 5.0)
	hmage.get("data").set("max_hp", 1000.0)
	hmage.set("current_hp", 1000.0)

	var rear_a: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(-1.8, 0.0, 0.75), "ally")
	var rear_b: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(-1.8, 0.0, -0.75), "ally")
	rear_a.get("data").set("move_speed", 0.0)
	rear_b.get("data").set("move_speed", 0.0)
	rear_a.get("data").set("max_hp", 1000.0)
	rear_a.set("current_hp", 1000.0)
	rear_b.get("data").set("max_hp", 1000.0)
	rear_b.set("current_hp", 1000.0)
	rear_a.set("_basic_cd_timer", 99.0)
	rear_b.set("_basic_cd_timer", 99.0)
	rear_a.get("data").set("attack_range", 0.1)
	rear_b.get("data").set("attack_range", 0.1)
	hmage.set("_action_dir", Vector3(0.0, 0.0, 1.0))
	hmage.set("_facing_dir", Vector3(0.0, 0.0, 1.0))
	hmage.get("data").set("attack_range", 0.1)
	await _pframes(2)

	cds["pierce_spike"] = 0.0
	spitter.call("_start_spitter_v2_pierce", hmage)
	var peak_fan: int = 0
	var fan_allow_parry_false: bool = false
	var fan_angles_ok: bool = false
	for _f in range(140):
		await physics_frame
		var fc: int = _count_fan_spikes()
		if fc > peak_fan:
			peak_fan = fc
			if fc == 4:
				var degs: Array[float] = []
				for n in get_nodes_in_group("arena_transient_fx"):
					if is_instance_valid(n) and n.get("is_spitter_fan_spike") == true:
						if not bool(n.get("allow_parry")):
							fan_allow_parry_false = true
						var d3: Vector3 = n.get("direction") as Vector3
						var ang: float = rad_to_deg(atan2(d3.z, -d3.x))
						degs.append(ang)
				degs.sort()
				if degs.size() == 4:
					fan_angles_ok = (absf(degs[0] + 50.0) < 5.0 and absf(degs[1] + 20.0) < 5.0 and absf(degs[2] - 20.0) < 5.0 and absf(degs[3] - 50.0) < 5.0)
		if _f > 85 and fc == 0 and str(spitter.get("_active_action_name")).is_empty():
			break

	var hmage_dmg: float = 1000.0 - float(hmage.get("current_hp"))
	_check(absf(hmage_dmg - 32.0) < 1.0, "Primary target took 2.0x (32.0) dmg (got %.1f)" % hmage_dmg)
	_check(float(hmage.get("_knockback_timer")) <= 0.01, "Primary target took 0 knockback")
	_check(str(hmage.get("_active_action_name")).is_empty(), "0.4s interrupt cancelled holy_flame_beam channel")
	_check(peak_fan == 4, "Spawned 4 rear bone spikes (got %d)" % peak_fan)
	_check(fan_angles_ok, "Bone spikes fired at ±20° and ±50°")
	_check(fan_allow_parry_false, "Bone spikes allow_parry == false (blockable, not parryable)")
	var ra_dmg: float = 1000.0 - float(rear_a.get("current_hp"))
	var rb_dmg: float = 1000.0 - float(rear_b.get("current_hp"))
	_check(ra_dmg > 10.0 and ra_dmg <= 14.0 and rb_dmg > 10.0 and rb_dmg <= 14.0, "Rear targets took 0.8x (12.8) at most 1 spike each (a=%.1f, b=%.1f)" % [ra_dmg, rb_dmg])
	_check(int(_am.stage_telemetry.get("spitter_kb_units")) >= 1, "Telemetry recorded spitter_kb_units")
	_check(int(_am.stage_telemetry.get("spitter_isolations")) >= 1, "Telemetry recorded spitter_isolations")
	_check(int(_am.stage_telemetry.get("spitter_interrupts")) >= 1, "Telemetry recorded spitter_interrupts")

	hmage.queue_free()
	rear_a.queue_free()
	rear_b.queue_free()
	await _pframes(2)

	# 5. 舉盾正面 <=105° 免疫骨刺擊退與破盾；常規格擋主刺仍會吐骨刺
	var sh: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(0.0, 0.0, 0.0), "ally")
	sh.get("data").set("move_speed", 0.0)
	sh.set("_facing_dir", Vector3(1.0, 0.0, 0.0))
	sh.set("_shield_v2_guard_active", true)
	sh.set("_shield_v2_guard_timer", 5.0)
	var rear_sh: Node3D = _spawn("res://resources/units/ally_shield.tres", Vector3(-1.8, 0.0, 0.70), "ally")
	rear_sh.get("data").set("move_speed", 0.0)
	rear_sh.set("_facing_dir", Vector3(1.0, 0.0, 0.0))
	rear_sh.set("_shield_v2_guard_active", true)
	rear_sh.set("_shield_v2_guard_timer", 5.0)
	await _pframes(2)

	cds["pierce_spike"] = 0.0
	spitter.call("_start_spitter_v2_pierce", sh)
	var fan_on_block: int = 0
	for _f in range(110):
		await physics_frame
		fan_on_block = maxi(fan_on_block, _count_fan_spikes())
		if _f > 80 and _count_fan_spikes() == 0:
			break
	_check(fan_on_block == 4, "Normal shield block on main spike still fired 4 bone spikes")
	_check(bool(rear_sh.get("_shield_v2_guard_active")) and float(rear_sh.get("_knockback_timer")) <= 0.01, "Rear raised shield facing <=105° immune to bone spike KB & guard break")
	sh.queue_free()
	rear_sh.queue_free()
	await _pframes(2)

	# 6. 主刺被主角 PARRY：取消整段、不吐骨刺、共用 special_parry_override（1.8s 硬直、+30% 易傷、6.5s 完整 CD）
	if hero != null:
		hero.global_position = Vector3(1.0, 0.0, 0.0)
		hero.set("universal_parry_timer", 0.50)
		cds["pierce_spike"] = 0.0
		spitter.global_position = Vector3(4.0, 0.0, 0.0)
		var fan_spec_p: Dictionary = {"damage": 12.8, "speed": 14.0, "range": 4.5, "kb": 2.5, "stun_mult": 1.0}
		var proj_cls: Script = load("res://scripts/ai/ai_projectile.gd")
		proj_cls.spawn_pierce_main_spike(arena, Vector3(3.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 32.0, 1.0, 22.0, 7.5, 0.40, fan_spec_p)
		var fan_after_parry: int = 0
		for _f in range(25):
			await physics_frame
			fan_after_parry = maxi(fan_after_parry, _count_fan_spikes())
		_check(fan_after_parry == 0, "PARRY on main spike cancelled rear bone spikes")
		_check(float(spitter.get("_counter_stagger_timer")) >= 1.70, "PARRY stagger == 1.8s (got %.2f)" % float(spitter.get("_counter_stagger_timer")))
		var sm: Node = spitter.get("status_manager")
		_check(absf(float(sm.call("get_vulnerability_multiplier")) - 1.30) < 0.02, "PARRY vuln +30%% via StatusManager (got %.2f)" % float(sm.call("get_vulnerability_multiplier")))
		_check(float(cds.get("pierce_spike", 0.0)) >= 6.4, "PARRY starts full 6.5s CD")
		_check(int(_am.stage_telemetry.get("spitter_pierce_parried")) >= 1, "Telemetry recorded spitter_pierce_parried")
		hero.global_position = Vector3(-16.0, 0.0, -14.0)

	# 7. spike_retreat：條件（>=2 近戰 2.5m 內 AND 1s 內受近戰傷害）、推開 1.5m 不破盾、+40% 移速 1.8s、遇牆 0°→±45°→±90°
	spitter.set("_counter_stagger_timer", 0.0)
	cds["spike_retreat"] = 0.0
	spitter.global_position = Vector3(16.8, 0.0, 0.0) # 貼近東牆，逼出遇牆轉向
	spitter.set("_cav_last_melee_dmg_age", 3.0)
	var m1: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(15.5, 0.0, 0.5), "ally")
	var m2: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(15.5, 0.0, -0.5), "ally")
	m1.set("is_dummy_passive", true)
	m2.set("is_dummy_passive", true)
	await _pframes(2)
	_check(bool(spitter.call("_can_cast_spitter_retreat")) == false, "spike_retreat blocked without recent melee dmg <=1.0s")
	spitter.set("_cav_last_melee_dmg_age", 0.2)
	_check(bool(spitter.call("_can_cast_spitter_retreat")) == true, "spike_retreat allowed with >=2 melee within 2.5m AND recent melee dmg")
	spitter.call("_start_spitter_v2_retreat")
	await _pframes(28)
	var sm2: Node = spitter.get("status_manager")
	_check(absf(float(sm2.call("get_move_speed_multiplier")) - 1.40) < 0.05, "spike_retreat applies +40%% speed (got %.2f)" % float(sm2.call("get_move_speed_multiplier")))
	var rdir: Vector3 = spitter.get("_spitter_retreat_dir") as Vector3
	_check(absf(rdir.z) > 0.35 or rdir.x < 0.7, "spike_retreat steered away from East wall via 0°/±45°/±90° (dir=%s)" % str(rdir))
	_check(bool(_am.call("is_inside_arena_oval", spitter.global_position, 0.30)), "spike_retreat stayed inside walkable oval (inset 0.35m)")
	m1.queue_free()
	m2.queue_free()

	# 8. spitter_pin_kills 驗證 + CSV v1.1 7 欄位檢查
	var low_hp: Node3D = _spawn("res://resources/units/ally_archer.tres", Vector3(1.0, 0.0, 0.0), "ally")
	low_hp.set("is_dummy_passive", true)
	low_hp.set("current_hp", 10.0)
	spitter.global_position = Vector3(4.0, 0.0, 0.0)
	var proj_cls2: Script = load("res://scripts/ai/ai_projectile.gd")
	proj_cls2.spawn_pierce_main_spike(arena, Vector3(3.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 32.0, 1.0, 22.0, 7.5, 0.40, {})
	await _pframes(20)
	_check(int(_am.stage_telemetry.get("spitter_pin_kills")) >= 1, "Telemetry recorded spitter_pin_kills")

	var csv_path: String = str(_am.stage_telemetry.call("finalize_and_write", "victory", 1, 0))
	var csv_txt: String = FileAccess.get_file_as_string(csv_path) if not csv_path.is_empty() else ""
	for k in [
		"spitter_pierce_casts",
		"spitter_pierce_parried",
		"spitter_kb_units",
		"spitter_interrupts",
		"spitter_retreat_casts",
		"spitter_isolations",
		"spitter_pin_kills",
	]:
		_check(csv_txt.find("result,%s," % k) != -1, "CSV v1.1 contains result,%s" % k)

	print("=== SPITTER-01 v2 ACCEPTANCE SUMMARY: %d/%d PASSED ===" % [_checks - _fails.size(), _checks])
	quit(0 if _fails.is_empty() else 1)
