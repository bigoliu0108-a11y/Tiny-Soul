extends SceneTree
## FORM-HUMAN-01 自動驗收：陣列模式敵方人類軍（反轉陣營）
## 用法：godot --headless --path . --script res://tools/check_form_human_01.gd

var _am: Node = null
var _ge: Node = null
var _fails: Array[String] = []
var _passes: int = 0
var _victory_count: int = 0
var _ranged_attack_events: Dictionary = {}   # instance_id -> count（遠程敵方人類兵造成的傷害數字事件，以位置歸屬）
var _eh_ranged: Array = []
var _spawn_pos: Dictionary = {}   # 生成當下位置（刺客會潛行繞背，站位以生成位置判定）

func _init() -> void:
	call_deferred("_run")

func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] ", label)
	else:
		_fails.append(label)
		print("[FAIL] ", label)

func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame

func _run() -> void:
	_am = root.get_node_or_null("ArenaManager")
	_ge = root.get_node_or_null("GameEvents")
	if _am == null or _ge == null:
		print("[FAIL] autoload missing")
		quit(1)
		return
	var scene: PackedScene = load("res://scenes/arena.tscn")
	var arena: Node = scene.instantiate()
	root.add_child(arena)
	await _frames(10)
	_ge.victory_triggered.connect(func() -> void: _victory_count += 1)
	_ge.damage_number_requested.connect(_on_dmg)
	_ge.unit_spawned.connect(func(u: Node3D, _f: String, _id: String) -> void: _spawn_pos[u.get_instance_id()] = u.global_position)

	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _frames(3)
	_check(int(_am.get("test_mode")) == int(_am.TestMode.FORMATION), "切到陣列模式")

	# --- UI：透過 battle_ui 的 SpinBox 與「一鍵開始」按鈕走真實 UI 路徑 ---
	var ui: Node = _find_ui(arena)
	var ui_ok: bool = ui != null
	_check(ui_ok, "找到 battle_ui 節點")
	if ui_ok:
		var spins: Dictionary = ui.get("_unit_spinboxes")
		for d in ["spearman", "archer", "shield", "cavalry", "assassin", "holy_mage"]:
			var k: String = "enemy_human_" + d
			_check(spins.has(k), "UI 敵方人類軍 SpinBox 存在: " + k)
			if spins.has(k):
				_check(int((spins[k] as SpinBox).value) == 0, "UI 預設 0: " + k)
		_check(ui.get("_enemy_human_toggle") != null, "UI 有「敵方人類軍」摺疊按鈕")

	# ===== 案例 A：我方 0，敵方 2 敵方槍兵 + 1 敵方聖焰法師（經 UI 按鈕） =====
	if ui_ok:
		_set_all_zero(ui)
		_set_spin(ui, "enemy_human_spearman", 2)
		_set_spin(ui, "enemy_human_holy_mage", 1)
		ui.call("_on_start_battle_pressed")
	else:
		_am.call("start_battle", {}, {"enemy_human_spearman": 2, "enemy_human_holy_mage": 1})
	await _frames(5)
	var enemies: Array = _alive(_am.get("active_enemies"))
	var allies: Array = _alive(_am.get("active_allies"))
	_check(enemies.size() == 3, "案例A 敵方生成 3 隻（實際 %d）" % enemies.size())
	_check(allies.size() == 0, "案例A 我方 0 隻（實際 %d）" % allies.size())
	_check(int(_am.get("initial_enemy_count")) == 3, "案例A initial_enemy_count=3（實際 %d）" % int(_am.get("initial_enemy_count")))
	_check(int(_am.call("get_alive_enemy_count")) == 3, "案例A 敵方剩餘=3")
	_verify_units(enemies, "案例A")
	for e in enemies:
		var uid: String = str((e.get("data") as Resource).get("unit_id"))
		var x: float = _spawn_x(e)
		if uid == "ally_spearman":
			_check(absf(x - 13.5) < 0.6, "案例A 敵方槍兵在中排 x≈13.5（實際 %.2f）" % x)
		elif uid == "ally_holy_mage":
			_check(absf(x - 15.5) < 0.6, "案例A 敵方聖焰法師在後排 x≈15.5（實際 %.2f）" % x)

	# 跑戰鬥：敵方人類兵應攻擊主角（我方無兵）
	_eh_ranged = enemies.filter(func(e: Node) -> bool: return str((e.get("data") as Resource).get("unit_id")) == "ally_holy_mage")
	Engine.time_scale = 4.0
	var hero: Node = _am.get("hero")
	var hero_hp0: float = float(hero.get("current_hp")) if is_instance_valid(hero) else -1.0
	var targeted_hero: bool = false
	var mage_cast: bool = false
	var mage_attacked: bool = false
	for _i in range(60 * 40):
		await process_frame
		for e in enemies:
			if is_instance_valid(e) and e.get("current_target") == hero:
				targeted_hero = true
		for m in _eh_ranged:
			if is_instance_valid(m):
				if m.get("_holy_flame_beam_active") == true or (m.get("_beam_active") == true):
					mage_cast = true
				if _ranged_attack_events.has(m.get_instance_id()):
					mage_attacked = true
		var hh: float = float(hero.get("current_hp")) if is_instance_valid(hero) else -1.0
		if targeted_hero and hh < hero_hp0 and (mage_cast or mage_attacked):
			break
		if int(_am.get("state")) == int(_am.ArenaState.DEFEAT):
			break
	var hero_hp1: float = float(hero.get("current_hp")) if is_instance_valid(hero) else -1.0
	_check(targeted_hero, "案例A 敵方人類兵鎖定主角")
	_check(hero_hp1 < hero_hp0, "案例A 主角受到敵方人類兵傷害（%.0f → %.0f）" % [hero_hp0, hero_hp1])
	_check(mage_cast or mage_attacked, "案例A 敵方聖焰法師有施法／攻擊（beam=%s dmg_events=%s）" % [str(mage_cast), str(mage_attacked)])

	# 殺光敵方 → 敵方剩餘 0 → VICTORY
	_victory_count = 0
	for e in _alive(_am.get("active_enemies")):
		e.call("_die")
	await _frames(3)
	_check(int(_am.call("get_alive_enemy_count")) == 0, "案例A 殺光後敵方剩餘=0")
	_check(int(_am.get("state")) == int(_am.ArenaState.VICTORY), "案例A 判定 VICTORY（state=%d）" % int(_am.get("state")))
	_check(_victory_count >= 1, "案例A victory_triggered 已發出")

	# 一鍵開始（重開）清殘留
	_am.call("start_battle", {"ally_spearman": 1}, {"enemy_human_spearman": 1})
	await _frames(5)
	_check(_alive(_am.get("active_enemies")).size() == 1 and _alive(_am.get("active_allies")).size() == 1, "案例A 一鍵開始後只剩新生成 1 敵 1 我")
	_check(_count_ai_units() == 2, "案例A 一鍵開始後場上 AI 單位共 2（實際 %d）" % _count_ai_units())

	# 一鍵清除
	_am.call("clear_arena")
	await _frames(5)
	_check(_count_ai_units() == 0, "案例A 一鍵清除後無殘留 AI 單位（實際 %d）" % _count_ai_units())
	_check(int(_am.call("get_alive_enemy_count")) == 0, "案例A 一鍵清除後敵方剩餘=0")

	# ===== 案例 B：6 種敵方人類兵各 1 + 我方少量兵，另混 1 腐化村民驗證同列不重疊 =====
	if ui_ok:
		_set_all_zero(ui)
		_set_spin(ui, "ally_spearman", 2)
		_set_spin(ui, "ally_archer", 1)
		_set_spin(ui, "enemy_villager", 1)
		for d in ["spearman", "archer", "shield", "cavalry", "assassin", "holy_mage"]:
			_set_spin(ui, "enemy_human_" + d, 1)
		ui.call("_on_start_battle_pressed")
	else:
		_am.call("start_battle", {"ally_spearman": 2, "ally_archer": 1}, {"enemy_villager": 1, "enemy_human_spearman": 1, "enemy_human_archer": 1, "enemy_human_shield": 1, "enemy_human_cavalry": 1, "enemy_human_assassin": 1, "enemy_human_holy_mage": 1})
	await _frames(5)
	enemies = _alive(_am.get("active_enemies"))
	allies = _alive(_am.get("active_allies"))
	_check(enemies.size() == 7, "案例B 敵方 7 隻（6 人類 + 1 村民，實際 %d）" % enemies.size())
	_check(allies.size() == 3, "案例B 我方 3 隻（實際 %d）" % allies.size())
	_check(int(_am.call("get_alive_enemy_count")) == 7, "案例B 敵方剩餘=7（含敵方人類兵）")
	var eh: Array = enemies.filter(func(e: Node) -> bool: return e.get("is_enemy_human_override") == true)
	_check(eh.size() == 6, "案例B 敵方人類兵 6 隻（實際 %d）" % eh.size())
	_verify_units(eh, "案例B")
	var row_expect: Dictionary = {"ally_shield": 11.5, "ally_cavalry": 11.5, "ally_spearman": 13.5, "ally_assassin": 13.5, "ally_archer": 15.5, "ally_holy_mage": 15.5}
	var row_name: Dictionary = {"ally_shield": "前排", "ally_cavalry": "前排", "ally_spearman": "中排", "ally_assassin": "中排", "ally_archer": "後排", "ally_holy_mage": "後排"}
	var positions: Array[Vector3] = []
	for e in enemies:
		positions.append(_spawn_pos.get(e.get_instance_id(), (e as Node3D).global_position))
	for e in eh:
		var uid: String = str((e.get("data") as Resource).get("unit_id"))
		var x: float = _spawn_x(e)
		_check(absf(x - float(row_expect[uid])) < 0.6, "案例B %s 在%s x≈%.1f（實際 %.2f）" % [uid, row_name[uid], float(row_expect[uid]), x])
	var overlap: bool = false
	for i in range(positions.size()):
		for j in range(i + 1, positions.size()):
			if positions[i].distance_to(positions[j]) < 0.8:
				overlap = true
	_check(not overlap, "案例B 敵方單位站位無重疊")
	for a in allies:
		_check(a.get("is_enemy_human_override") != true and str((a.get("data") as Resource).get("faction")) == "ally", "案例B 我方單位未被反轉: " + str((a.get("data") as Resource).get("unit_id")))

	# 雙方對打：敵方人類兵鎖定我方單位或主角，且遠程有攻擊
	_eh_ranged = eh.filter(func(e: Node) -> bool: return bool((e.get("data") as Resource).get("is_ranged")))
	_ranged_attack_events.clear()
	var eh_targets_ally_side: bool = false
	var ally_targets_eh: bool = false
	var ranged_acted: Dictionary = {}
	var ally_hp0: float = _sum_hp(allies)
	for _i in range(60 * 60):
		await process_frame
		for e in eh:
			if not is_instance_valid(e):
				continue
			var t: Variant = e.get("current_target")
			if t != null and is_instance_valid(t) and (t == hero or allies.has(t)):
				eh_targets_ally_side = true
		for a in allies:
			if is_instance_valid(a):
				var t2: Variant = a.get("current_target")
				if t2 != null and is_instance_valid(t2) and eh.has(t2):
					ally_targets_eh = true
		for r in _eh_ranged:
			if is_instance_valid(r) and _ranged_attack_events.has(r.get_instance_id()):
				ranged_acted[r.get_instance_id()] = true
		if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
			break
		if eh_targets_ally_side and ally_targets_eh and ranged_acted.size() >= 1 and _sum_hp(_alive(allies)) < ally_hp0:
			if _i > 60 * 8:
				break
	_check(eh_targets_ally_side, "案例B 敵方人類兵鎖定我方部隊／主角")
	_check(ally_targets_eh, "案例B 我方部隊鎖定敵方人類兵")
	_check(_sum_hp(_alive(allies)) < ally_hp0 or _alive(allies).size() < allies.size(), "案例B 我方部隊受到傷害")
	_check(ranged_acted.size() >= 1, "案例B 敵方遠程人類兵（弓／聖焰法師）有攻擊事件（%d 種）" % ranged_acted.size())

	# F1 倍率：敵方人類兵吃對應 ally_* 倍率，單次乘算
	_am.call("set_unit_hp_multiplier", "ally_spearman", 1.5)
	_am.call("set_unit_atk_multiplier", "ally_spearman", 2.0)
	_am.call("start_battle", {}, {"enemy_human_spearman": 1, "ally_spearman": 0})
	await _frames(5)
	var sp: Array = _alive(_am.get("active_enemies"))
	if sp.size() == 1:
		var base_hp: float = float((sp[0].get("data") as Resource).get("max_hp"))
		var ehp: float = float(sp[0].get("effective_max_hp"))
		var eatk: float = float(sp[0].get("effective_atk_mult"))
		_check(absf(ehp - base_hp * 1.5) < 0.01, "F1 HP 倍率 1.5 單次乘算：%.1f = %.1f×1.5" % [ehp, base_hp])
		_check(absf(eatk - 2.0) < 0.01, "F1 ATK 倍率 2.0 單次套用（實際 %.2f）" % eatk)
	else:
		_check(false, "F1 測試生成 1 隻敵方槍兵（實際 %d）" % sp.size())
	_am.call("set_unit_hp_multiplier", "ally_spearman", 1.0)
	_am.call("set_unit_atk_multiplier", "ally_spearman", 1.0)

	# 一鍵清除
	_am.call("clear_arena")
	await _frames(5)
	_check(_count_ai_units() == 0, "案例B 一鍵清除後無殘留 AI 單位（實際 %d）" % _count_ai_units())

	print("==== FORM-HUMAN-01 結果：PASS %d / FAIL %d ====" % [_passes, _fails.size()])
	for f in _fails:
		print("  FAIL: ", f)
	quit(0 if _fails.is_empty() else 1)

func _on_dmg(_amount: float, world_pos: Vector3, style: String) -> void:
	if style == "heal" or style == "shield":
		return
	# 傷害數字出現在受擊者位置；改以遠程單位的攻擊動作判斷，這裡記錄所有事件位置供參考
	for r in _eh_ranged:
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(world_pos) > 1.0:
			# 受擊點離遠程單位本身較遠 → 視為該遠程造成的傷害（近戰貼身）
			var t: Variant = r.get("current_target")
			if t != null and is_instance_valid(t) and (t as Node3D).global_position.distance_to(world_pos) < 2.5:
				_ranged_attack_events[r.get_instance_id()] = int(_ranged_attack_events.get(r.get_instance_id(), 0)) + 1

func _verify_units(units: Array, tag: String) -> void:
	for e in units:
		var d: Resource = e.get("data") as Resource
		var uid: String = str(d.get("unit_id"))
		_check(e.get("is_enemy_human_override") == true, "%s %s is_enemy_human_override=true" % [tag, uid])
		_check(str(d.get("faction")) == "enemy", "%s %s faction=enemy" % [tag, uid])
		_check(e.is_in_group("enemy_units") and not e.is_in_group("ally_units"), "%s %s 在 enemy_units 群組" % [tag, uid])
		_check(int(e.get("collision_layer")) == int(_ge.LAYER_ENEMY_BODY), "%s %s collision_layer=敵方身體層" % [tag, uid])
		var hb: Variant = e.get("hurtbox")
		if hb != null and is_instance_valid(hb):
			_check(int((hb as Area3D).collision_layer) == int(_ge.LAYER_ENEMY_HURTBOX), "%s %s hurtbox=敵方受擊層" % [tag, uid])
		_check(e.get_node_or_null("EnemyHumanOutlineRing") != null, "%s %s 有暗紫紅描邊光環" % [tag, uid])
		var fill: Variant = e.get("_hp_bar_fill")
		if fill != null and is_instance_valid(fill):
			var mat: StandardMaterial3D = (fill as MeshInstance3D).material_override as StandardMaterial3D
			if mat == null:
				mat = ((fill as MeshInstance3D).mesh as PrimitiveMesh).material as StandardMaterial3D
			var c: Color = mat.albedo_color if mat != null else Color.BLACK
			_check(c.r > 0.8 and c.g < 0.4 and c.b < 0.4, "%s %s 血條紅色 %s" % [tag, uid, str(c)])
		else:
			_check(false, "%s %s 找不到血條" % [tag, uid])
		_check((_am.get("active_enemies") as Array).has(e), "%s %s 登錄於 active_enemies" % [tag, uid])

func _spawn_x(e: Node) -> float:
	var p: Vector3 = _spawn_pos.get(e.get_instance_id(), (e as Node3D).global_position)
	return p.x

func _alive(arr: Variant) -> Array:
	var out: Array = []
	for u in (arr as Array):
		if u != null and is_instance_valid(u) and not u.is_queued_for_deletion() and u.has_method("is_alive") and u.call("is_alive") == true:
			out.append(u)
	return out

func _sum_hp(arr: Array) -> float:
	var s: float = 0.0
	for u in arr:
		if is_instance_valid(u):
			s += float(u.get("current_hp"))
	return s

func _count_ai_units() -> int:
	var n: int = 0
	var hero: Node = _am.get("hero")
	for g in ["ally_units", "enemy_units"]:
		for node in get_nodes_in_group(g):
			if node == hero or node.is_in_group("weapon_minions") or node.is_queued_for_deletion():
				continue
			n += 1
	return n

func _find_ui(n: Node) -> Node:
	var s: Script = n.get_script() as Script
	if s != null and s.resource_path.ends_with("ui/battle_ui.gd"):
		return n
	for c in n.get_children():
		var r: Node = _find_ui(c)
		if r != null:
			return r
	return null

func _set_spin(ui: Node, key: String, v: int) -> void:
	var spins: Dictionary = ui.get("_unit_spinboxes")
	if spins.has(key):
		(spins[key] as SpinBox).value = v

func _set_all_zero(ui: Node) -> void:
	ui.call("_zero_all_spinboxes")
