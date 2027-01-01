extends SceneTree
## UI-PAD-01 v2 自動化驗收：手把導覽/編輯、Xbox↔Switch 設定檔、5槽原子存檔、F5/F6快捷鍵、CSV欄位、木樁黃閃
## 用法：godot --headless --path . --script res://tools/check_ui_pad_01.gd

var _am: Node = null
var _idm: Node = null
var _fails: Array[String] = []
var _passes: int = 0
var _csvs: Array[String] = []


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


func _find_script_node(n: Node, suffix: String) -> Node:
	var s: Script = n.get_script() as Script
	if s != null and s.resource_path.ends_with(suffix):
		return n
	for c in n.get_children():
		var r: Node = _find_script_node(c, suffix)
		if r != null:
			return r
	return null


func _send_key(menu: Node, code: Key, pressed: bool = true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	menu.call("_input", ev)


func _send_joy(menu: Node, btn: JoyButton, pressed: bool = true) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	ev.pressed = pressed
	menu.call("_input", ev)


func _action_has_joy_btn(action: String, btn: JoyButton) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
			return true
	return false


func _parse_csv_flat(path: String) -> Dictionary:
	var out: Dictionary = {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line: String = f.get_line().strip_edges()
		if line.is_empty():
			continue
		var parts: PackedStringArray = line.split(",")
		if parts.size() >= 3 and parts[0] in ["meta", "config", "result"]:
			out[parts[0] + "," + parts[1]] = parts[2]
	f.close()
	return out


func _run() -> void:
	_am = root.get_node_or_null("ArenaManager")
	_idm = root.get_node_or_null("InputDeviceManager")
	_check(_am != null and _idm != null, "Autoload ArenaManager & InputDeviceManager 存在")
	if _am == null or _idm == null:
		quit(1)
		return

	var arena: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await _frames(10)

	var bui: Node = _find_script_node(arena, "ui/battle_ui.gd")
	var menu: Node = _find_script_node(arena, "ui/arena_menu.gd")
	_check(bui != null, "找到 BattleUI 節點")
	_check(menu != null, "找到 ArenaMenu 3-Tab 選單節點")
	if bui == null or menu == null:
		quit(1)
		return

	# ===== 1. InputMap 檢查 =====
	for act in ["menu_toggle", "menu_confirm", "menu_cancel", "menu_up", "menu_down", "menu_left", "menu_right", "menu_tab_prev", "menu_tab_next", "quick_start", "quick_clear"]:
		_check(InputMap.has_action(act) and not InputMap.action_get_events(act).is_empty(), "InputMap 動作存在且有綁定: " + act)

	# ===== 2. 舊 UI 移除確認（Tab 面板 / 單點放置 / 波次 UI）＋保留波次程式碼 =====
	_check(bui.get("_left_panel_container") == null, "Tab 浮動測試面板已移除")
	_check((bui.get("_placement_buttons") as Dictionary).is_empty(), "單點放置 UI 按鈕已移除")
	_check(bui.get("_moba_wave_label") == null and bui.get("_boss_wave_label") == null, "MOBA／首領波次 UI 已移除")
	_check(_am.has_method("_spawn_moba_wave") and _am.has_method("configure_periodic_formation_waves"), "ArenaManager 波次程式碼路徑仍保留")

	# ===== 3. Xbox ↔ Switch 設定檔與獨立確認鍵位置覆蓋 =====
	_idm.call("set_gamepad_profile", "AUTO", false)
	_idm.call("set_confirm_position", "AUTO", false)
	_idm.call("set_simulated_joy_name", "Nintendo Switch Pro Controller")
	_check(_idm.call("get_resolved_profile") == "SWITCH", "AUTO 偵測 Pro Controller → SWITCH")
	_check(_idm.call("get_resolved_confirm_position") == "EAST", "SWITCH 預設確認鍵位置 → EAST")
	_check(_action_has_joy_btn("menu_confirm", JOY_BUTTON_B) and _action_has_joy_btn("menu_cancel", JOY_BUTTON_A), "SWITCH EAST 綁定 confirm=B / cancel=A")

	_idm.call("set_simulated_joy_name", "Xbox Wireless Controller")
	_check(_idm.call("get_resolved_profile") == "XBOX", "AUTO 偵測 Xbox 手把 → XBOX")
	_check(_idm.call("get_resolved_confirm_position") == "SOUTH", "XBOX 預設確認鍵位置 → SOUTH")
	_check(_action_has_joy_btn("menu_confirm", JOY_BUTTON_A) and _action_has_joy_btn("menu_cancel", JOY_BUTTON_B), "XBOX SOUTH 綁定 confirm=A / cancel=B")

	# 獨立覆蓋確認鍵位置
	_idm.call("set_gamepad_profile", "SWITCH", false)
	_idm.call("set_confirm_position", "SOUTH", false)
	_check(_idm.call("get_resolved_profile") == "SWITCH" and _idm.call("get_resolved_confirm_position") == "SOUTH", "SWITCH 手動覆蓋確認鍵 SOUTH 生效")
	_check(_action_has_joy_btn("menu_confirm", JOY_BUTTON_A), "SWITCH + SOUTH → menu_confirm=JOY_BUTTON_A")

	_idm.call("set_gamepad_profile", "XBOX", false)
	_idm.call("set_confirm_position", "EAST", false)
	_check(_idm.call("get_resolved_profile") == "XBOX" and _idm.call("get_resolved_confirm_position") == "EAST", "XBOX 手動覆蓋確認鍵 EAST 生效")
	_check(_action_has_joy_btn("menu_confirm", JOY_BUTTON_B), "XBOX + EAST → menu_confirm=JOY_BUTTON_B")

	# 還原為 XBOX + SOUTH 進行後續選單模擬測試
	_idm.call("set_gamepad_profile", "XBOX", false)
	_idm.call("set_confirm_position", "AUTO", false)
	_idm.call("set_simulated_joy_name", "")

	# ===== 4. 模擬 InputEvent 測試 3-Tab 選單導覽／編輯與 3 種陣列模式 =====
	_send_key(menu, KEY_ESCAPE, true)
	await _frames(2)
	_check(bool(menu.get("is_open")) == true and paused == true, "ESC 開啟 3-Tab 選單並暫停遊戲")
	_check(int(menu.get("nav_state")) == int(ArenaMenu.NavState.NAVIGATE), "開啟預設為 NAVIGATE 導覽狀態")
	_check(int(menu.get("active_tab")) == 0, "預設在分頁 0（陣列配置）")

	# 切換分頁 LB/RB
	_send_joy(menu, JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(int(menu.get("active_tab")) == 1, "RB 切至分頁 1（木樁練習）")
	_send_joy(menu, JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(int(menu.get("active_tab")) == 2, "RB 切至分頁 2（系統設定）")
	_send_joy(menu, JOY_BUTTON_LEFT_SHOULDER, true)
	_send_joy(menu, JOY_BUTTON_LEFT_SHOULDER, true)
	_check(int(menu.get("active_tab")) == 0, "LB 兩次回到分頁 0（陣列配置）")

	# 進入 EDIT 狀態切換模式：formation -> periodic -> boss -> formation
	_send_joy(menu, JOY_BUTTON_A, true)
	_check(int(menu.get("nav_state")) == int(ArenaMenu.NavState.EDIT), "按確認鍵進入 EDIT 編輯狀態")
	_send_joy(menu, JOY_BUTTON_DPAD_RIGHT, true)
	_check(str(menu.get("current_mode")) == "periodic", "EDIT 中按右切至 periodic（週期出兵）")
	var items_p: Array = menu.get("_current_items") as Array
	var has_interval: bool = items_p.any(func(it: Dictionary) -> bool: return str(it.get("id", "")) == "wave_interval")
	var has_wcount: bool = items_p.any(func(it: Dictionary) -> bool: return str(it.get("id", "")) == "wave_count")
	_check(has_interval and has_wcount, "週期出兵模式動態顯示「出兵間隔」與「波數」列")

	_send_joy(menu, JOY_BUTTON_DPAD_RIGHT, true)
	_check(str(menu.get("current_mode")) == "boss", "EDIT 中再按右切至 boss（首領）")
	var items_b: Array = menu.get("_current_items") as Array
	var has_bscene: bool = items_b.any(func(it: Dictionary) -> bool: return str(it.get("id", "")) == "boss_scenario")
	var has_cheats: bool = items_b.any(func(it: Dictionary) -> bool: return str(it.get("id", "")) == "boss_cheat_stam")
	_check(has_bscene and has_cheats, "首領模式顯示首領場景與作弊開關")

	_send_joy(menu, JOY_BUTTON_DPAD_LEFT, true)
	_send_joy(menu, JOY_BUTTON_DPAD_LEFT, true)
	_check(str(menu.get("current_mode")) == "formation", "切回 formation（陣列）模式")
	_send_joy(menu, JOY_BUTTON_B, true)
	_check(int(menu.get("nav_state")) == int(ArenaMenu.NavState.NAVIGATE), "按取消鍵退出 EDIT 回到 NAVIGATE")

	# 按下移動焦點，再用 JOY_BUTTON_START 關閉選單
	_send_joy(menu, JOY_BUTTON_DPAD_DOWN, true)
	_check(int(menu.get("selected_index")) == 1, "D-Pad Down 焦點移至索引 1")
	_send_joy(menu, JOY_BUTTON_START, true)
	await _frames(2)
	_check(bool(menu.get("is_open")) == false and paused == false, "Menu/+ 關閉選單並解除暫停")

	# ===== 5. 5 槽原子存檔／讀檔（含 mode、settings、未知 key 忽略、舊→新 unit_id 轉譯） =====
	var test_path: String = "user://_test_uipad_presets.json"
	var abs_test: String = ProjectSettings.globalize_path(test_path)
	var sample_data: Dictionary = FormationPresetStore.make_default_data()
	sample_data["settings"] = {"gamepad_profile": "SWITCH", "confirm_position": "SOUTH"}
	(sample_data["slots"] as Array)[2] = {
		"name": "我的週期測試",
		"mode": "periodic",
		"allies": {"ally_spearman": 4},
		"enemies": {"enemy_lancer": 2},
		"wave_interval": 15.0,
		"wave_count": 4,
		"boss_scenario": "S5",
		"cheats": {"infinite_stamina": true, "no_cooldown": false},
	}
	var saved_ok: bool = FormationPresetStore.save_all(sample_data, test_path)
	_check(saved_ok, "FormationPresetStore.save_all 原子寫入成功")
	_check(FileAccess.file_exists(abs_test) and not FileAccess.file_exists(abs_test + ".tmp"), "原子寫入後目標檔存在且無殘留 .tmp")
	var loaded: Dictionary = FormationPresetStore.load_all(test_path)
	_check((loaded["slots"] as Array).size() == 5, "讀取回 5 個存檔槽")
	_check(str((loaded["settings"] as Dictionary).get("gamepad_profile", "")) == "SWITCH" and str((loaded["settings"] as Dictionary).get("confirm_position", "")) == "SOUTH", "settings（profile + confirm_position）讀寫一致")
	var s2: Dictionary = (loaded["slots"] as Array)[2] as Dictionary
	_check(str(s2.get("mode", "")) == "periodic" and int(s2.get("wave_count", 0)) == 4 and int((s2["enemies"] as Dictionary).get("enemy_lancer", 0)) == 2, "槽 3 mode/wave_count/enemies 讀寫一致")

	# 寫入含未知 unit_id 與舊版 unit_id 的 JSON 驗證安全載入
	var dirty_json: String = JSON.stringify({
		"version": 1,
		"settings": {"gamepad_profile": "INVALID", "confirm_position": "EAST"},
		"slots": [{
			"name": "LegacySlot",
			"mode": "formation",
			"allies": {"spearman": 3, "ghost_unit_999": 5},
			"enemies": {"spitter": 2, "corrupt_shield": 1, "enemy_human_mage": 1, "unknown_boss": 9},
		}],
	})
	var df: FileAccess = FileAccess.open(abs_test, FileAccess.WRITE)
	df.store_string(dirty_json)
	df.close()
	var clean_loaded: Dictionary = FormationPresetStore.load_all(test_path)
	var s0: Dictionary = (clean_loaded["slots"] as Array)[0] as Dictionary
	var a0: Dictionary = s0["allies"] as Dictionary
	var e0: Dictionary = s0["enemies"] as Dictionary
	_check(not a0.has("ghost_unit_999") and not e0.has("unknown_boss"), "載入時自動忽略未知 unit_id key")
	_check(int(a0.get("ally_spearman", 0)) == 3 and int(e0.get("enemy_lancer", 0)) == 2 and int(e0.get("enemy_shield", 0)) == 1 and int(e0.get("enemy_human_holy_mage", 0)) == 1, "舊→新 unit_id 轉譯正確（spearman/spitter/corrupt_shield/enemy_human_mage）")
	_check(str((clean_loaded["settings"] as Dictionary).get("gamepad_profile", "")) == "AUTO", "非法 gamepad_profile 回退 AUTO")
	DirAccess.remove_absolute(abs_test)

	# ===== 6. F5 quick_start + CSV 欄位（preset_name / mode / cheats=1 / outcome=ABORTED）+ F6 長按 quick_clear =====
	_am.formation_csv_written.connect(func(p: String) -> void: _csvs.append(p))
	FormationController.start(
		{"ally_spearman": 2, "enemy_villager": 2},
		{"mode": "formation", "preset_name": "UIPAD_PRESET_A", "cheats": {"infinite_stamina": true, "no_cooldown": false}}
	)
	await _frames(6)
	_check(int(_am.call("get_alive_enemy_count")) == 2, "FormationController.start 成功生成 2 名敵軍")

	# 戰鬥中模擬 F5（quick_start）重開 → 前一場應結算為 outcome=ABORTED 且帶 preset_name / mode / cheats=1
	var c0: int = _csvs.size()
	_send_key(menu, KEY_F5, true)
	await _frames(6)
	_check(_csvs.size() == c0 + 1, "F5 quick_start 中途重開寫出 1 份 CSV")
	if _csvs.size() > c0:
		var flat: Dictionary = _parse_csv_flat(_csvs[c0])
		_check(str(flat.get("result,outcome", "")) == "ABORTED", "F5 中途重開 CSV outcome=ABORTED（實際 %s）" % str(flat.get("result,outcome", "")))
		_check(str(flat.get("config,preset_name", "")) == "UIPAD_PRESET_A", "CSV 含 config,preset_name=UIPAD_PRESET_A")
		_check(str(flat.get("config,mode", "")) == "formation", "CSV 含 config,mode=formation")
		_check(str(flat.get("config,cheats", "")) == "1", "開啟作弊時 CSV 含 config,cheats=1")

	# F6 短按不可清空
	_send_key(menu, KEY_F6, true)
	await _frames(5)
	_send_key(menu, KEY_F6, false)
	await _frames(2)
	_check(int(_am.call("get_alive_enemy_count")) > 0, "F6 短按 (<600ms) 不會觸發 quick_clear")

	# D-Pad Down 長按 (>=600ms，用真實 Time.get_ticks_msec()) 觸發 quick_clear
	_send_joy(menu, JOY_BUTTON_DPAD_DOWN, true)
	var t0_ms: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0_ms < 680:
		await process_frame
	_send_joy(menu, JOY_BUTTON_DPAD_DOWN, false)
	await _frames(3)
	_check(int(_am.call("get_alive_enemy_count")) == 0 and int(_am.get("state")) == int(_am.ArenaState.IDLE), "D-Pad Down 長按 (>=600ms) 觸發 quick_clear 清空場地")

	# 還原作弊狀態
	if is_instance_valid(_am.get("hero")):
		_am.get("hero").set("debug_infinite_stamina", false)
		_am.get("hero").set("debug_no_cooldown", false)

	# ===== 7. 木樁 3.0s 反擊前黃閃（純精靈圖 VFX，無幾何體） =====
	var d_scene: PackedScene = load("res://scenes/arena/training_dummy.tscn") as PackedScene
	var dummy: Node3D = d_scene.instantiate() as Node3D
	_am.get("arena_root").add_child(dummy)
	dummy.global_position = Vector3(2.0, 0.0, 0.0)
	dummy.call("set_auto_melee", true)
	var flashed: bool = false
	for _i in range(220):
		await physics_frame
		if int(dummy.get("yellow_flash_count")) >= 1:
			flashed = true
			break
	var vfx_node: Variant = dummy.get("last_yellow_flash_vfx")
	var has_sprite_vfx: bool = false
	var has_mesh_fx: bool = false
	if vfx_node is Node and is_instance_valid(vfx_node):
		var stack: Array = [vfx_node]
		while not stack.is_empty():
			var cur: Node = stack.pop_back() as Node
			if cur is AnimatedSprite3D or cur is Sprite3D:
				has_sprite_vfx = true
			if cur is MeshInstance3D:
				has_mesh_fx = true
			for ch in cur.get_children():
				stack.append(ch)
	_check(flashed, "練習木樁 3.0s 反擊前觸發黃色閃光（yellow_flash_count=%d）" % int(dummy.get("yellow_flash_count")))
	_check(has_sprite_vfx and not has_mesh_fx, "木樁黃閃使用既有精靈圖序列 VFX（無 MeshInstance3D）")
	dummy.queue_free()

	print("==== UI-PAD-01 v2 結果：PASS %d / FAIL %d ====" % [_passes, _fails.size()])
	for fl in _fails:
		print("  FAIL: ", fl)
	quit(0 if _fails.is_empty() else 1)
