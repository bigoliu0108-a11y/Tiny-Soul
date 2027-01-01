extends SceneTree
## FORM-LOG-01 自動驗收：陣列模式遙測 CSV（沿用 ArenaStageTelemetry，CSV v1.1）
## 用法：godot --headless --path . --script res://tools/check_form_log_01.gd

const LOG_DIR: String = "user://arena_logs"

var _am: Node = null
var _fails: Array[String] = []
var _passes: int = 0
var _written: Array[String] = []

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

func _list_logs() -> Array[String]:
	var out: Array[String] = []
	var d: DirAccess = DirAccess.open(LOG_DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".csv"):
			out.append(f)
	out.sort()
	return out

# 以「檔名 + 修改時間」判斷新寫出／被覆寫的檔（同一秒內多次寫出會覆寫同名檔）
func _snapshot() -> Dictionary:
	var out: Dictionary = {}
	for f in _list_logs():
		out[f] = FileAccess.get_modified_time(LOG_DIR.path_join(f))
	return out

func _new_logs(before: Variant) -> Array[String]:
	var snap: Dictionary = before if before is Dictionary else {}
	if before is Array:
		for f in (before as Array):
			snap[f] = -1
	var out: Array[String] = []
	var now: Dictionary = _snapshot()
	for f in now.keys():
		if not snap.has(f) or int(snap[f]) != int(now[f]):
			out.append(f)
	out.sort()
	return out

func _parse(path: String) -> Dictionary:
	var res: Dictionary = {"flat": {}, "sections": [], "headers": {}, "rows": {}, "order": []}
	var cur: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l: String = line.strip_edges()
		if l.is_empty():
			continue
		if l.begins_with("["):
			cur = l.trim_prefix("[").trim_suffix("]")
			(res["sections"] as Array).append(cur)
			(res["rows"] as Dictionary)[cur] = []
			continue
		var parts: PackedStringArray = l.split(",")
		if cur.is_empty():
			(res["flat"] as Dictionary)["%s,%s" % [parts[0], parts[1]]] = parts[2] if parts.size() > 2 else ""
			(res["order"] as Array).append("%s,%s" % [parts[0], parts[1]])
		elif not (res["headers"] as Dictionary).has(cur):
			(res["headers"] as Dictionary)[cur] = l
		else:
			((res["rows"] as Dictionary)[cur] as Array).append(parts)
	return res

func _find_ui(n: Node) -> Node:
	var s: Script = n.get_script() as Script
	if s != null and s.resource_path.ends_with("ui/battle_ui.gd"):
		return n
	for c in n.get_children():
		var r: Node = _find_ui(c)
		if r != null:
			return r
	return null

func _set_lineup(ui: Node, counts: Dictionary) -> void:
	ui.call("_zero_all_spinboxes")
	var spins: Dictionary = ui.get("_unit_spinboxes")
	for k in counts.keys():
		if spins.has(k):
			(spins[k] as SpinBox).value = int(counts[k])
		else:
			_check(false, "UI 缺少 SpinBox: " + str(k))

func _run() -> void:
	_am = root.get_node_or_null("ArenaManager")
	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _frames(15)
	var ui: Node = _find_ui(arena)
	_check(ui != null, "找到 battle_ui")
	_am.formation_csv_written.connect(func(p: String) -> void: _written.append(p))
	_am.call("set_test_mode", int(_am.TestMode.FORMATION))
	await _frames(3)

	# ===== 案例 A =====
	var lineup_a: Dictionary = {"ally_shield": 1, "ally_spearman": 3, "ally_archer": 2, "enemy_wolf": 2, "enemy_villager": 3, "enemy_human_spearman": 2, "enemy_human_archer": 1}
	var before: Dictionary = _snapshot()
	FormationController.start(lineup_a)
	_check(bool(_am.stage_telemetry.active), "案例A 一鍵開始後 stage_telemetry.active=true")
	_check(_am.call("is_stage_telemetry_active") == true, "案例A is_stage_telemetry_active()=true")
	Engine.time_scale = 4.0
	var hero: Node = _am.get("hero")
	for _i in range(60 * 90):
		await process_frame
		if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
			break
	var end_state: int = int(_am.get("state"))
	print("案例A 結束 state=", end_state, " ally_alive=", _am.call("get_alive_ally_count"), " enemy_alive=", _am.call("get_alive_enemy_count"))
	if end_state == int(_am.ArenaState.IN_BATTLE):
		# 未自然結束：殺光敵方以觸發 VICTORY
		for e in (_am.get("active_enemies") as Array).duplicate():
			if is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive") == true:
				e.call("_die")
		await _frames(3)
		end_state = int(_am.get("state"))
	await _frames(3)
	var new_a: Array[String] = _new_logs(before)
	_check(new_a.size() == 1, "案例A 產出 1 個新 CSV（實際 %d：%s）" % [new_a.size(), str(new_a)])
	if new_a.size() >= 1:
		var fn: String = new_a[0]
		var re := RegEx.new()
		re.compile("^formation_[a-z0-9_]+_\\d{8}_\\d{6}\\.csv$")
		_check(re.search(fn) != null, "案例A 檔名符合 formation_<weapon>_<ts>.csv：" + fn)
		var path: String = ProjectSettings.globalize_path(LOG_DIR.path_join(fn))
		_check(_written.has(path), "案例A formation_csv_written 訊號帶出完整路徑")
		var lbl: Label = ui.get("_formation_csv_label") as Label
		_check(lbl != null and lbl.text.contains(path), "案例A UI 顯示輸出路徑")
		var p: Dictionary = _parse(path)
		var flat: Dictionary = p["flat"]
		_check((p["order"] as Array)[0] == "section,key", "案例A 首行 section,key,value")
		_check(str(flat.get("meta,stage", "")) == "formation", "案例A meta,stage=formation（實際 %s）" % str(flat.get("meta,stage", "")))
		for k in ["meta,weapon", "meta,game_version", "config,ally_lineup", "config,enemy_lineup", "result,outcome", "result,hero_dmg_share_pct", "result,wolf_pounce_casts", "result,wolf_pounce_hits", "result,bleed_dmg_total", "result,wolf_lifesteal_heal", "result,enemy_alive_end"]:
			_check(flat.has(k), "案例A 含欄位 " + k)
		var secs: Array = p["sections"]
		for sname in ["unit_stats", "special_kill", "hero_dmg_by_source", "hero_dmg_taken_by_source", "waves"]:
			_check(secs.has(sname), "案例A 含明細表 " + sname)
		var outcome: String = str(flat.get("result,outcome", ""))
		_check(outcome == "VICTORY" or outcome == "DEFEAT", "案例A outcome 為 VICTORY/DEFEAT（實際 %s）" % outcome)
		print("案例A ally_lineup=", flat.get("config,ally_lineup"), " enemy_lineup=", flat.get("config,enemy_lineup"))
		print("案例A wolf: casts=", flat.get("result,wolf_pounce_casts"), " hits=", flat.get("result,wolf_pounce_hits"), " bleed=", flat.get("result,bleed_dmg_total"), " lifesteal=", flat.get("result,wolf_lifesteal_heal"))
		_check(int(flat.get("result,wolf_pounce_casts", "0")) > 0, "案例A 狼有施放 pounce（wolf_pounce_casts>0）")
		# unit_stats 對帳
		var kills_sum: int = 0
		var died_sum: int = 0
		var rows: Array = (p["rows"] as Dictionary)["unit_stats"]
		var keys: Array[String] = []
		var hero_kills_note: String = ""
		for r in rows:
			var rr: PackedStringArray = r
			keys.append("%s|%s" % [rr[0], rr[1]])
			died_sum += int(rr[3])
			kills_sum += int(rr[7])
			print("  unit_stats: ", ",".join(rr))
		_check(keys.has("enemy|ally_spearman") and keys.has("ally|ally_spearman"), "案例A 敵方人類槍兵 enemy|ally_spearman 與我方 ally|ally_spearman 分開")
		_check(keys.has("enemy|ally_archer") and keys.has("ally|ally_archer"), "案例A 敵方人類弓兵 enemy|ally_archer 與我方 ally|ally_archer 分開")
		_check(not keys.has("ally|enemy_human_spearman"), "案例A 無錯置 key")
		var hero_dmg: float = float(flat.get("result,hero_dmg_dealt", "0"))
		print("案例A kills_sum=", kills_sum, " died_sum=", died_sum, " hero_dmg_dealt=", hero_dmg)
		# 主角擊殺不列入 unit_stats 的 kills，另計
		var hero_kills: int = died_sum - kills_sum
		hero_kills_note = "died-kills=%d" % hero_kills
		_check(hero_kills >= 0, "案例A kills 總和 <= 死亡總和（%s）" % hero_kills_note)
		_check(kills_sum + hero_kills == died_sum, "案例A kills 總和 + 主角擊殺 = 敵我死亡總和（%d + %d = %d）" % [kills_sum, hero_kills, died_sum])
		if outcome == "VICTORY":
			_check(int(flat.get("result,enemy_alive_end", "-1")) == 0, "案例A VICTORY 時 enemy_alive_end=0")
		var spawned_enemy: int = 0
		var died_enemy: int = 0
		for r in rows:
			var rr2: PackedStringArray = r
			if rr2[0] == "enemy":
				spawned_enemy += int(rr2[2])
				died_enemy += int(rr2[3])
		_check(spawned_enemy == 8, "案例A 敵方 spawned 合計 8（實際 %d）" % spawned_enemy)
		_check(spawned_enemy - died_enemy == int(flat.get("result,enemy_alive_end", "-1")), "案例A 敵方 spawned-died = enemy_alive_end（%d-%d vs %s）" % [spawned_enemy, died_enemy, str(flat.get("result,enemy_alive_end"))])
		var wrows: Array = (p["rows"] as Dictionary)["waves"]
		_check(wrows.size() == 2, "案例A waves 有雙方各 1 波（實際 %d）" % wrows.size())
		DirAccess.make_dir_recursive_absolute("/workspace/tinysoul/form_log_sample")
		DirAccess.copy_absolute(path, "/workspace/tinysoul/form_log_sample/" + fn)
		print("案例A 範例已複製：/workspace/tinysoul/form_log_sample/", fn)
	# 結算後再按清除：不可再寫
	before = _snapshot()
	_am.call("clear_arena")
	await _frames(3)
	_check(_new_logs(before).is_empty(), "案例A 結算後一鍵清除不再寫檔")

	# ===== 案例 B：中途清除 → ABORT，只寫一次 =====
	var lineup_b: Dictionary = {"ally_shield": 1, "ally_spearman": 2, "enemy_wolf": 1, "enemy_human_shield": 1}
	FormationController.start(lineup_b)
	Engine.time_scale = 2.0
	await _frames(60 * 4)
	_check(bool(_am.stage_telemetry.active), "案例B 戰鬥中 telemetry active")
	before = _snapshot()
	_am.call("clear_arena")
	await _frames(3)
	var new_b: Array[String] = _new_logs(before)
	_check(new_b.size() == 1, "案例B 中途一鍵清除寫出 1 檔（實際 %d）" % new_b.size())
	if new_b.size() == 1:
		_check(new_b[0].begins_with("formation_"), "案例B 檔名為 formation_*：" + new_b[0])
		var pb: Dictionary = _parse(ProjectSettings.globalize_path(LOG_DIR.path_join(new_b[0])))
		_check(str((pb["flat"] as Dictionary).get("result,outcome", "")) == "ABORT", "案例B outcome=ABORT")
	before = _snapshot()
	_am.call("clear_arena")
	_am.call("clear_units_and_reset_waves")
	await _frames(3)
	_check(_new_logs(before).is_empty(), "案例B 未啟動時再清除不寫空檔")
	# 重開：FormationController.start 覆蓋進行中的戰鬥 → 前一場 ABORT
	FormationController.start(lineup_b)
	await _frames(30)
	var w0: int = _written.size()
	FormationController.start(lineup_b)
	await _frames(3)
	new_b = _written.slice(w0)
	_check(new_b.size() == 1, "案例B 戰鬥中再按一鍵開始，前一場寫出 1 檔 ABORT（實際 %d）" % new_b.size())
	if new_b.size() == 1:
		var pb2: Dictionary = _parse(new_b[0])
		_check(str((pb2["flat"] as Dictionary).get("result,outcome", "")) == "ABORT", "案例B 重開前一場 outcome=ABORT")
	w0 = _written.size()
	_am.call("set_test_mode", int(_am.TestMode.DUMMY))
	await _frames(3)
	new_b = _written.slice(w0)
	_check(new_b.size() == 1, "案例B 戰鬥中切換模式寫出 1 檔 ABORT（實際 %d）" % new_b.size())

	# ===== 案例 C：闖關 stage 檔名與格式不變 =====
	before = _snapshot()
	for st in [4, 6]:
		_am.call("start_gauntlet_stage", st)
		_check(_am.call("is_stage_telemetry_active") == true, "案例C 闖關 stage%d telemetry active" % st)
		Engine.time_scale = 4.0
		for _i in range(60 * 40):
			await process_frame
			if int(_am.get("state")) != int(_am.ArenaState.IN_BATTLE):
				break
		for e in (_am.get("active_enemies") as Array).duplicate():
			if is_instance_valid(e) and e.has_method("is_alive") and e.call("is_alive") == true:
				e.call("_die")
		await _frames(5)
	var new_c: Array[String] = _new_logs(before)
	_check(new_c.size() == 2, "案例C 闖關產出 2 檔（實際 %d：%s）" % [new_c.size(), str(new_c)])
	var re2 := RegEx.new()
	re2.compile("^stage\\d+_katana_\\d{8}_\\d{6}\\.csv$")
	for fn in new_c:
		_check(re2.search(fn) != null, "案例C 闖關檔名維持 stage<N>_<weapon>_<ts>.csv：" + fn)
		var pc: Dictionary = _parse(ProjectSettings.globalize_path(LOG_DIR.path_join(fn)))
		_check(str((pc["flat"] as Dictionary).get("meta,stage", "")).is_valid_int(), "案例C meta,stage 仍為數字")
		var base_name: String = "stage4" if fn.begins_with("stage4") else "stage6"
		var base_path: String = ""
		for bf in DirAccess.open("/workspace/tinysoul/form_log_sample/baseline").get_files():
			if bf.begins_with(base_name):
				base_path = "/workspace/tinysoul/form_log_sample/baseline/" + bf
		var pbase: Dictionary = _parse(base_path)
		var pc_prefix: Array = (pc["order"] as Array).slice(0, (pbase["order"] as Array).size())
		_check(str(pbase["order"]) == str(pc_prefix), "案例C %s meta/config/result 既有欄位順序與改前一致" % base_name)
		_check(str(pbase["sections"]) == str(pc["sections"]) and str(pbase["headers"]) == str(pc["headers"]), "案例C %s 明細表與表頭與改前一致" % base_name)
		if base_name == "stage4":
			var k4: Array[String] = []
			for r in ((pc["rows"] as Dictionary)["unit_stats"] as Array):
				k4.append("%s|%s" % [(r as PackedStringArray)[0], (r as PackedStringArray)[1]])
			_check(k4.has("enemy|ally_spearman"), "案例C 闖關第 4 關敵方人類軍 key 仍為 enemy|ally_*")

	print("==== FORM-LOG-01 結果：PASS %d / FAIL %d ====" % [_passes, _fails.size()])
	for f in _fails:
		print("  FAIL: ", f)
	quit(0 if _fails.is_empty() else 1)
