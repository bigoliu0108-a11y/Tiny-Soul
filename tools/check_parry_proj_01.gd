extends SceneTree
## PARRY-PROJ-01 黃色投射物被精準格擋碎裂消失 自動化驗收腳本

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


func _count_active_proj() -> int:
	var c: int = 0
	for n in get_nodes_in_group("arena_transient_fx"):
		if is_instance_valid(n) and n.visible and n.get_script() != null and str(n.get_script().resource_path).ends_with("ai_projectile.gd"):
			c += 1
	return c


func _run_all() -> void:
	print("=== PARRY-PROJ-01 ACCEPTANCE START ===")
	_am = root.get_node("ArenaManager")
	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _pframes(10)
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _pframes(2)
	_am.call("clear_arena")
	await _pframes(2)

	var hero: Node3D = _am.get("hero") as Node3D
	_check(hero != null, "Hero exists")
	hero.global_position = Vector3(0.0, 0.0, 0.0)
	hero.set("current_hp", 900.0)
	hero.set("aim_dir", Vector3(1.0, 0.0, 0.0))

	# 啟動陣列遙測（比照 FORM-LOG-01）
	_am.stage_telemetry.start_stage({
		"stage": "parry_proj_01_check",
		"weapon": "katana",
		"ally_lineup": "ally_spearman:1",
		"enemy_lineup": "enemy_lancer:1",
	})
	_am.set("state", int(_am.ArenaState.IN_BATTLE))

	# 後方 3m 站一名我方槍兵，驗證 PARRY 碎裂後不穿透傷及後方
	var rear_ally: Node3D = _spawn("res://resources/units/ally_spearman.tres", Vector3(-3.0, 0.0, 0.0))
	await _pframes(2)
	var rear_hp0: float = float(rear_ally.get("current_hp"))

	# 敵方腐化刺兵
	var spitter: Node3D = _spawn("res://resources/units/enemy_lancer.tres", Vector3(6.0, 0.0, 0.0))
	await _pframes(2)
	var proj_cls: GDScript = load("res://scripts/ai/ai_projectile.gd") as GDScript

	# 1. 腐化刺兵主刺（allow_parry=true）被主角 PARRY → 立即碎裂、不傷後方、不吐骨刺、special_parry_override 生效
	hero.set("universal_parry_timer", 0.50)
	var fan_spec: Dictionary = {"count": 4, "angles": [-50.0, -20.0, 20.0, 50.0], "speed": 14.0, "range": 4.5, "dmg": 12.8, "stun_mult": 1.0, "kb": 2.5}
	var spike: Node3D = proj_cls.spawn_pierce_main_spike(arena, Vector3(2.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 32.0, 1.0, 22.0, 7.5, 0.40, fan_spec)
	_check(bool(spike.get("allow_parry")), "Main spike allow_parry == true")
	var fan_seen: int = 0
	for _i in range(20):
		await _pframes(1)
		fan_seen = maxi(fan_seen, _count_fan_spikes())
	_check(not is_instance_valid(spike) or not spike.visible, "Main spike destroyed/recycled after PARRY")
	_check(fan_seen == 0, "Rear bone spikes NOT spawned after PARRY (got %d)" % fan_seen)
	_check(absf(float(rear_ally.get("current_hp")) - rear_hp0) < 0.01, "Rear ally (3m behind hero) took 0 damage after main spike PARRY")
	_check(float(spitter.get("_counter_stagger_timer")) >= 1.70, "Spitter stagger == 1.8s (got %.2f)" % float(spitter.get("_counter_stagger_timer")))
	var sm: Node = spitter.get("status_manager") as Node
	_check(absf(float(sm.call("get_vulnerability_multiplier")) - 1.30) < 0.02, "Spitter vuln +30%% (got %.2f)" % float(sm.call("get_vulnerability_multiplier")))
	var cds: Dictionary = spitter.get("_skill_cooldowns") as Dictionary
	_check(float(cds.get("pierce_spike", 0.0)) >= 6.4, "Spitter enters full 6.5s CD")
	_check(int(_am.stage_telemetry.parry_projectile_shattered) == 1, "Telemetry parry_projectile_shattered == 1 (got %d)" % int(_am.stage_telemetry.parry_projectile_shattered))

	# 2. 共用規則：一般黃色弓箭（allow_parry=true）被主角 PARRY → 立即碎裂、不傷後方、計數 +1
	hero.set("realtime_invincible_timer", 0.0)
	hero.set("universal_parry_timer", 0.50)
	var arrow: Node3D = proj_cls.spawn_arrow(arena, Vector3(2.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 25.0, false)
	_check(bool(arrow.get("allow_parry")), "Enemy arrow allow_parry == true")
	await _pframes(18)
	_check(not is_instance_valid(arrow) or not arrow.visible, "Enemy arrow destroyed/recycled after PARRY")
	_check(absf(float(rear_ally.get("current_hp")) - rear_hp0) < 0.01, "Rear ally took 0 damage after arrow PARRY")
	_check(int(_am.stage_telemetry.parry_projectile_shattered) == 2, "Telemetry parry_projectile_shattered == 2 (got %d)" % int(_am.stage_telemetry.parry_projectile_shattered))

	# 3. 腐化法球（allow_parry=true）帶腐化池 spec 被 PARRY → 不生成腐化池、計數 +1
	hero.set("realtime_invincible_timer", 0.0)
	hero.set("universal_parry_timer", 0.50)
	var pool_count_before: int = get_nodes_in_group("ground_aoes").size()
	var orb: Node3D = proj_cls.spawn_corrupt_pool_orb(arena, Vector3(2.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 20.0, {"radius": 2.4, "zone_duration": 4.0}, 16.0, 12.0)
	await _pframes(18)
	_check(not is_instance_valid(orb) or not orb.visible, "Corrupt pool orb destroyed/recycled after PARRY")
	_check(get_nodes_in_group("ground_aoes").size() == pool_count_before, "No corrupt pool spawned after orb PARRY")
	_check(int(_am.stage_telemetry.parry_projectile_shattered) == 3, "Telemetry parry_projectile_shattered == 3 (got %d)" % int(_am.stage_telemetry.parry_projectile_shattered))

	# 4. allow_parry=false 的背後骨刺不受影響（即使主角開著 universal_parry_timer 也不碎裂為 PARRY，主角照常受傷）
	hero.set("realtime_invincible_timer", 0.0)
	hero.set("universal_parry_timer", 0.50)
	var hero_hp0: float = float(hero.get("current_hp"))
	var fan_spike: Node3D = proj_cls.spawn_bone_spike(arena, Vector3(2.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 15.0, 1.0, null, 14.0, 4.5, 0.0)
	_check(not bool(fan_spike.get("allow_parry")), "Bone spike allow_parry == false")
	await _pframes(18)
	_check(float(hero.get("current_hp")) < hero_hp0 - 0.1, "Bone spike (allow_parry=false) NOT parried, hero took damage (%.1f -> %.1f)" % [hero_hp0, float(hero.get("current_hp"))])
	_check(int(_am.stage_telemetry.parry_projectile_shattered) == 3, "Telemetry parry_projectile_shattered still 3 after bone spike")

	# 5. 主刺命中無 PARRY 狀態的單位（一般受擊/格擋路徑）→ 仍照常吐背後骨刺
	hero.set("universal_parry_timer", 0.0)
	hero.set("realtime_invincible_timer", 0.0)
	var fan_seen_normal: int = 0
	proj_cls.spawn_pierce_main_spike(arena, Vector3(2.2, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0), spitter, "enemy", 10.0, 0.0, 22.0, 7.5, 0.0, fan_spec)
	for _i in range(18):
		await _pframes(1)
		fan_seen_normal = maxi(fan_seen_normal, _count_fan_spikes())
	_check(fan_seen_normal > 0, "Normal hit/block on main spike still spawns rear bone spikes (got %d)" % fan_seen_normal)
	_check(int(_am.stage_telemetry.parry_projectile_shattered) == 3, "Telemetry parry_projectile_shattered still 3 after non-parry hit")

	# 6. CSV 輸出欄位檢查（result,parry_projectile_shattered,3）
	var csv_path: String = _am.stage_telemetry.finalize_and_write("ABORT", 1, 1)
	_check(not csv_path.is_empty() and FileAccess.file_exists(csv_path), "CSV written: %s" % csv_path)
	if FileAccess.file_exists(csv_path):
		var txt: String = FileAccess.get_file_as_string(csv_path)
		_check(txt.find("result,parry_projectile_shattered,3") != -1, "CSV contains result,parry_projectile_shattered,3")

	# 7. 共用碎裂 VFX 路徑與無 Mesh 確認
	var proj_src: String = FileAccess.get_file_as_string("res://scripts/ai/ai_projectile.gd")
	_check(proj_src.find("res://assets/vfx/juice/vfx_parry_projectile_shatter_yellow_1x6.png") != -1, "Uses sprite VFX vfx_parry_projectile_shatter_yellow_1x6.png")
	_check(proj_src.find("func _handle_parried_shatter") != -1, "Shared _handle_parried_shatter exists in ai_projectile.gd")

	_am.call("clear_arena")
	await _pframes(2)
	print("=== PARRY-PROJ-01 CHECKS: %d/%d PASS ===" % [_checks - _fails.size(), _checks])
	if not _fails.is_empty():
		print("FAILURES:")
		for f in _fails:
			print("  - %s" % f)
		quit(1)
	quit(0)
