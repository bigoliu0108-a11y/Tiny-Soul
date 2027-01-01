class_name ArenaMenu
extends Control
## UI-PAD-01 v2：手把驅動 3-Tab 選單（陣列配置／木樁練習／系統設定）
## - 顯式雙狀態機：NAVIGATE（上下移動焦點）↔ EDIT（左右調整數值）
## - 全部按鍵透過 InputMap（menu_toggle / menu_confirm / menu_cancel / menu_up / menu_down / menu_left / menu_right / menu_tab_prev / menu_tab_next / quick_start / quick_clear）
## - 長按計時統一使用 Time.get_ticks_msec()

enum NavState {
	NAVIGATE,
	EDIT,
}

const TAB_TITLES: Array[String] = ["陣列配置", "木樁練習", "系統設定"]
const BOSS_SCENARIOS: Array[String] = ["S4", "S5", "S6", "S7"]
const TIME_SCALES: Array[float] = [0.25, 0.5, 1.0, 2.0]
const QUICK_CLEAR_HOLD_MS: int = 600

signal menu_toggled(opened: bool)
signal state_changed(new_state: int)

var is_open: bool = false
var nav_state: int = NavState.NAVIGATE
var active_tab: int = 0
var selected_index: int = 0

## 陣列分頁狀態
var current_mode: String = FormationController.MODE_FORMATION
var current_slot_index: int = 0
var wave_interval: float = 20.0
var wave_count: int = 3
var boss_scenario_index: int = 0
var cheat_inf_stamina: bool = false
var cheat_no_cooldown: bool = false
var unit_counts: Dictionary = {}
var preset_data: Dictionary = {}

## 木樁分頁狀態
var dummy_counter_enabled: bool = true

## F6 / D-Pad Down 長按狀態（使用 Time.get_ticks_msec()）
var _quick_clear_holding: bool = false
var _quick_clear_press_msec: int = 0
var _quick_clear_triggered: bool = false
var _toast_expire_msec: int = 0

## UI 節點
var _dim_bg: ColorRect = null
var _panel: PanelContainer = null
var _tab_buttons: Array[Button] = []
var _state_badge: Label = null
var _scroll: ScrollContainer = null
var _items_vbox: VBoxContainer = null
var _prompt_label: Label = null
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _clear_hold_bar: ProgressBar = null

var _current_items: Array[Dictionary] = []
var _row_panels: Array[PanelContainer] = []


func _ready() -> void:
	name = "ArenaMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	unit_counts = FormationController.get_default_counts()
	preset_data = FormationPresetStore.load_all()
	_apply_slot_to_ui(0, false)

	_build_ui()
	_set_menu_visible(false)

	if InputDeviceManager != null:
		if InputDeviceManager.has_signal("profile_changed"):
			InputDeviceManager.profile_changed.connect(func(_p: String, _c: String) -> void: _refresh_all())
	if GameEvents != null and GameEvents.has_signal("input_device_changed"):
		GameEvents.input_device_changed.connect(func(_g: bool, _t: String) -> void: _refresh_prompt_bar())


func _process(_delta: float) -> void:
	var now_ms: int = Time.get_ticks_msec()
	if _quick_clear_holding and not _quick_clear_triggered:
		var elapsed: int = now_ms - _quick_clear_press_msec
		if _clear_hold_bar != null:
			_clear_hold_bar.visible = true
			_clear_hold_bar.value = clampf(float(elapsed) / float(QUICK_CLEAR_HOLD_MS) * 100.0, 0.0, 100.0)
		if elapsed >= QUICK_CLEAR_HOLD_MS:
			_quick_clear_triggered = true
			if _clear_hold_bar != null:
				_clear_hold_bar.visible = false
			FormationController.quick_clear()
			show_toast("已清空場地 [quick_clear]")
	elif _clear_hold_bar != null and _clear_hold_bar.visible:
		_clear_hold_bar.visible = false

	if _toast_panel != null and _toast_panel.visible and now_ms >= _toast_expire_msec:
		_toast_panel.visible = false


func _input(event: InputEvent) -> void:
	if event == null:
		return

	# 1) 開關選單：ESC / Menu / +（透過 InputMap menu_toggle）
	if event.is_action_pressed("menu_toggle") and not event.is_echo():
		toggle_menu()
		get_viewport().set_input_as_handled()
		return

	# 2) 選單關閉時處理戰鬥快捷鍵：F5/D-Pad↑ quick_start、F6/D-Pad↓長按 quick_clear
	if not is_open:
		if event.is_action_pressed("quick_start") and not event.is_echo():
			var res: Dictionary = FormationController.quick_start()
			show_toast("快速開戰 [%s]" % str(res.get("mode", "formation")))
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("quick_clear") and not event.is_echo():
			_quick_clear_holding = true
			_quick_clear_press_msec = Time.get_ticks_msec()
			_quick_clear_triggered = false
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released("quick_clear"):
			_quick_clear_holding = false
			_quick_clear_triggered = false
			if _clear_hold_bar != null:
				_clear_hold_bar.visible = false
			get_viewport().set_input_as_handled()
			return
		return

	# 3) 選單開啟中：分頁切換
	if event.is_action_pressed("menu_tab_prev") and not event.is_echo():
		set_active_tab((active_tab + TAB_TITLES.size() - 1) % TAB_TITLES.size())
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("menu_tab_next") and not event.is_echo():
		set_active_tab((active_tab + 1) % TAB_TITLES.size())
		get_viewport().set_input_as_handled()
		return

	# 4) 導覽狀態 vs 編輯狀態
	if nav_state == NavState.NAVIGATE:
		if event.is_action_pressed("menu_up"):
			_move_selection(-1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("menu_down"):
			_move_selection(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("menu_confirm") and not event.is_echo():
			_activate_selected_item()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("menu_cancel") and not event.is_echo():
			close_menu()
			get_viewport().set_input_as_handled()
	else:
		# NavState.EDIT
		if event.is_action_pressed("menu_left"):
			_adjust_selected_item(-1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("menu_right"):
			_adjust_selected_item(1)
			get_viewport().set_input_as_handled()
		elif (event.is_action_pressed("menu_confirm") or event.is_action_pressed("menu_cancel")) and not event.is_echo():
			_set_nav_state(NavState.NAVIGATE)
			get_viewport().set_input_as_handled()


func toggle_menu() -> void:
	if is_open:
		close_menu()
	else:
		open_menu()


func open_menu() -> void:
	if is_open:
		return
	is_open = true
	_quick_clear_holding = false
	_quick_clear_triggered = false
	_set_nav_state(NavState.NAVIGATE)
	_sync_cheats_from_hero()
	_set_menu_visible(true)
	_rebuild_items()
	if get_tree() != null:
		get_tree().paused = true
	menu_toggled.emit(true)


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	_set_nav_state(NavState.NAVIGATE)
	_set_menu_visible(false)
	if get_tree() != null:
		get_tree().paused = false
	menu_toggled.emit(false)


func set_active_tab(tab_idx: int) -> void:
	active_tab = clampi(tab_idx, 0, TAB_TITLES.size() - 1)
	selected_index = 0
	_set_nav_state(NavState.NAVIGATE)
	_rebuild_items()


func set_formation_mode(mode: String) -> void:
	current_mode = FormationController.sanitize_mode(mode)
	_rebuild_items()


func _set_nav_state(s: int) -> void:
	if nav_state == s:
		_refresh_visual_highlights()
		return
	nav_state = s
	_refresh_visual_highlights()
	state_changed.emit(nav_state)


func _set_menu_visible(v: bool) -> void:
	if _dim_bg != null:
		_dim_bg.visible = v
	if _panel != null:
		_panel.visible = v
	mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE


func show_toast(msg: String, duration_ms: int = 2000) -> void:
	if _toast_label == null or _toast_panel == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_expire_msec = Time.get_ticks_msec() + duration_ms


func _sync_cheats_from_hero() -> void:
	if ArenaManager != null and is_instance_valid(ArenaManager.hero):
		cheat_inf_stamina = bool(ArenaManager.hero.get("debug_infinite_stamina"))
		cheat_no_cooldown = bool(ArenaManager.hero.get("debug_no_cooldown"))


func _apply_cheats_to_hero() -> void:
	if ArenaManager != null and is_instance_valid(ArenaManager.hero):
		ArenaManager.hero.set("debug_infinite_stamina", cheat_inf_stamina)
		ArenaManager.hero.set("debug_no_cooldown", cheat_no_cooldown)


func _apply_slot_to_ui(slot_idx: int, notify: bool = true) -> void:
	current_slot_index = clampi(slot_idx, 0, FormationPresetStore.SLOT_COUNT - 1)
	var slots: Array = preset_data.get("slots", []) as Array
	if current_slot_index >= slots.size():
		return
	var slot: Dictionary = slots[current_slot_index] as Dictionary
	current_mode = FormationController.sanitize_mode(str(slot.get("mode", FormationController.MODE_FORMATION)))
	wave_interval = clampf(float(slot.get("wave_interval", 20.0)), 5.0, 60.0)
	wave_count = clampi(int(slot.get("wave_count", 3)), 1, 10)
	var bsc: String = str(slot.get("boss_scenario", "S4"))
	var bidx: int = BOSS_SCENARIOS.find(bsc)
	boss_scenario_index = bidx if bidx >= 0 else 0
	var ch: Dictionary = slot.get("cheats", {}) as Dictionary
	cheat_inf_stamina = bool(ch.get("infinite_stamina", false))
	cheat_no_cooldown = bool(ch.get("no_cooldown", false))

	unit_counts = {}
	for d in FormationController.get_all_unit_defs():
		unit_counts[str(d["id"])] = 0
	var allies: Dictionary = slot.get("allies", {}) as Dictionary
	for k in allies.keys():
		unit_counts[str(k)] = int(allies[k])
	var enemies: Dictionary = slot.get("enemies", {}) as Dictionary
	for k in enemies.keys():
		unit_counts[str(k)] = int(enemies[k])
	if notify:
		show_toast("已載入 %s（%s）" % [str(slot.get("name", "配置槽")), _mode_display(current_mode)])


func _save_current_to_slot(slot_idx: int) -> bool:
	var idx: int = clampi(slot_idx, 0, FormationPresetStore.SLOT_COUNT - 1)
	var split: Dictionary = FormationController.split_lineup(unit_counts)
	var slot_payload: Dictionary = {
		"name": "配置槽 %d" % (idx + 1),
		"mode": current_mode,
		"allies": split["allies"],
		"enemies": split["enemies"],
		"wave_interval": wave_interval,
		"wave_count": wave_count,
		"boss_scenario": BOSS_SCENARIOS[boss_scenario_index],
		"cheats": {
			"infinite_stamina": cheat_inf_stamina,
			"no_cooldown": cheat_no_cooldown,
		},
	}
	var ok: bool = FormationPresetStore.save_slot(idx, slot_payload)
	if ok:
		preset_data = FormationPresetStore.load_all()
		show_toast("已儲存至 配置槽 %d（%s）" % [idx + 1, _mode_display(current_mode)])
	else:
		show_toast("存檔失敗！")
	return ok


func _start_from_menu() -> void:
	_apply_cheats_to_hero()
	var slots: Array = preset_data.get("slots", []) as Array
	var pname: String = "配置槽 %d" % (current_slot_index + 1)
	if current_slot_index < slots.size():
		pname = str((slots[current_slot_index] as Dictionary).get("name", pname))
	var opts: Dictionary = {
		"mode": current_mode,
		"preset_name": pname,
		"wave_interval": wave_interval,
		"wave_count": wave_count,
		"boss_scenario": BOSS_SCENARIOS[boss_scenario_index],
		"cheats": {
			"infinite_stamina": cheat_inf_stamina,
			"no_cooldown": cheat_no_cooldown,
		},
	}
	close_menu()
	FormationController.start(unit_counts, opts)
	show_toast("開始戰鬥：%s（%s）" % [pname, _mode_display(current_mode)])


func _mode_display(m: String) -> String:
	match m:
		FormationController.MODE_PERIODIC: return "週期出兵"
		FormationController.MODE_BOSS: return "首領"
		_: return "陣列"


func _move_selection(delta: int) -> void:
	if _current_items.is_empty():
		return
	selected_index = (selected_index + delta + _current_items.size()) % _current_items.size()
	_refresh_visual_highlights()


func _activate_selected_item() -> void:
	if selected_index < 0 or selected_index >= _current_items.size():
		return
	var item: Dictionary = _current_items[selected_index]
	var kind: String = str(item.get("kind", "action"))
	if kind == "edit":
		_set_nav_state(NavState.EDIT)
	elif kind == "toggle":
		var cb: Callable = item.get("on_toggle", Callable()) as Callable
		if cb.is_valid():
			cb.call()
		_rebuild_items()
	elif kind == "action":
		var cb: Callable = item.get("on_press", Callable()) as Callable
		if cb.is_valid():
			cb.call()


func _adjust_selected_item(step: int) -> void:
	if selected_index < 0 or selected_index >= _current_items.size():
		return
	var item: Dictionary = _current_items[selected_index]
	var cb: Callable = item.get("on_adjust", Callable()) as Callable
	if cb.is_valid():
		cb.call(step)
	_rebuild_items()


func _build_ui() -> void:
	_dim_bg = ColorRect.new()
	_dim_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim_bg.color = Color(0.02, 0.03, 0.06, 0.72)
	_dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim_bg)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -390.0
	_panel.offset_top = -275.0
	_panel.offset_right = 390.0
	_panel.offset_bottom = 275.0
	_panel.add_theme_stylebox_override("panel", _make_style(Color(0.07, 0.09, 0.14, 0.96), Color(0.55, 0.72, 0.98, 0.75), 10, 2))
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(root_vbox)

	# 頂部標題＋狀態燈號
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "戰術選單（3-Tab 手把重做）"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	_state_badge = Label.new()
	_state_badge.add_theme_font_size_override("font_size", 13)
	header.add_child(_state_badge)

	# 3-Tab 分頁列
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(tabs_row)
	_tab_buttons.clear()
	for i in range(TAB_TITLES.size()):
		var tb := Button.new()
		tb.text = "%d. %s" % [i + 1, TAB_TITLES[i]]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 14)
		var ti: int = i
		tb.pressed.connect(func() -> void: set_active_tab(ti))
		tabs_row.add_child(tb)
		_tab_buttons.append(tb)

	# 內容捲動區
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_scroll)

	_items_vbox = VBoxContainer.new()
	_items_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_vbox.add_theme_constant_override("separation", 5)
	_scroll.add_child(_items_vbox)

	# 底部動態按鍵提示列
	_prompt_label = Label.new()
	_prompt_label.add_theme_font_size_override("font_size", 12)
	_prompt_label.add_theme_color_override("font_color", Color(0.78, 0.88, 1.0, 0.95))
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_vbox.add_child(_prompt_label)

	# HUD Toast 與 F6/D-Pad↓ 長按進度條（選單關閉時亦可見）
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -200.0
	_toast_panel.offset_top = 62.0
	_toast_panel.offset_right = 200.0
	_toast_panel.offset_bottom = 96.0
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.11, 0.18, 0.90), Color(1.0, 0.86, 0.30, 0.85), 6, 1))
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.72, 1.0))
	_toast_panel.add_child(_toast_label)

	_clear_hold_bar = ProgressBar.new()
	_clear_hold_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_clear_hold_bar.offset_left = -120.0
	_clear_hold_bar.offset_top = 100.0
	_clear_hold_bar.offset_right = 120.0
	_clear_hold_bar.offset_bottom = 114.0
	_clear_hold_bar.show_percentage = false
	_clear_hold_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clear_hold_bar.visible = false
	add_child(_clear_hold_bar)


func _refresh_all() -> void:
	if is_open:
		_rebuild_items()
	else:
		_refresh_prompt_bar()


func _collect_items_for_tab() -> Array[Dictionary]:
	var items: Array[Dictionary] = []

	if active_tab == 0:
		# Tab 0: 陣列配置（頂部模式切換：陣列 / 週期出兵 / 首領）
		items.append({
			"id": "mode_switch",
			"label": "模式切換",
			"value": "◀  %s  ▶" % _mode_display(current_mode),
			"kind": "edit",
			"on_adjust": func(step: int) -> void:
				var idx: int = FormationController.VALID_MODES.find(current_mode)
				idx = (idx + step + FormationController.VALID_MODES.size()) % FormationController.VALID_MODES.size()
				current_mode = FormationController.VALID_MODES[idx]
		})

		var slots: Array = preset_data.get("slots", []) as Array
		var slot_mode_txt: String = "陣列"
		if current_slot_index < slots.size():
			slot_mode_txt = _mode_display(str((slots[current_slot_index] as Dictionary).get("mode", "formation")))
		items.append({
			"id": "slot_select",
			"label": "配置存檔槽（5 槽）",
			"value": "◀  槽 %d（%s）  ▶" % [current_slot_index + 1, slot_mode_txt],
			"kind": "edit",
			"on_adjust": func(step: int) -> void:
				current_slot_index = (current_slot_index + step + FormationPresetStore.SLOT_COUNT) % FormationPresetStore.SLOT_COUNT
		})
		items.append({
			"id": "slot_load",
			"label": "載入槽 %d 配置" % (current_slot_index + 1),
			"value": "[套用]",
			"kind": "action",
			"on_press": func() -> void:
				preset_data = FormationPresetStore.load_all()
				_apply_slot_to_ui(current_slot_index, true)
				_rebuild_items()
		})
		items.append({
			"id": "slot_save",
			"label": "儲存目前配置至槽 %d" % (current_slot_index + 1),
			"value": "[原子寫入]",
			"kind": "action",
			"on_press": func() -> void:
				_save_current_to_slot(current_slot_index)
				_rebuild_items()
		})

		if current_mode == FormationController.MODE_PERIODIC:
			items.append({
				"id": "wave_interval",
				"label": "週期出兵間隔",
				"value": "◀  %.0f 秒  ▶" % wave_interval,
				"kind": "edit",
				"on_adjust": func(step: int) -> void:
					wave_interval = clampf(wave_interval + float(step) * 5.0, 5.0, 60.0)
			})
			items.append({
				"id": "wave_count",
				"label": "週期出兵波數",
				"value": "◀  %d 波  ▶" % wave_count,
				"kind": "edit",
				"on_adjust": func(step: int) -> void:
					wave_count = clampi(wave_count + step, 1, 10)
			})
		elif current_mode == FormationController.MODE_BOSS:
			items.append({
				"id": "boss_scenario",
				"label": "首領場景預設",
				"value": "◀  %s  ▶" % BOSS_SCENARIOS[boss_scenario_index],
				"kind": "edit",
				"on_adjust": func(step: int) -> void:
					boss_scenario_index = (boss_scenario_index + step + BOSS_SCENARIOS.size()) % BOSS_SCENARIOS.size()
			})
			items.append({
				"id": "boss_cheat_stam",
				"label": "作弊開關：無限耐力",
				"value": "[開啟]" if cheat_inf_stamina else "[關閉]",
				"kind": "toggle",
				"on_toggle": func() -> void:
					cheat_inf_stamina = not cheat_inf_stamina
					_apply_cheats_to_hero()
			})
			items.append({
				"id": "boss_cheat_nocd",
				"label": "作弊開關：技能無冷卻 (0 CD)",
				"value": "[開啟]" if cheat_no_cooldown else "[關閉]",
				"kind": "toggle",
				"on_toggle": func() -> void:
					cheat_no_cooldown = not cheat_no_cooldown
					_apply_cheats_to_hero()
			})

		items.append({
			"id": "start_battle",
			"label": "▶ 立即開始戰鬥（%s）" % _mode_display(current_mode),
			"value": "[START]",
			"kind": "action",
			"on_press": func() -> void: _start_from_menu()
		})
		items.append({
			"id": "clear_arena",
			"label": "清空場地",
			"value": "[CLEAR]",
			"kind": "action",
			"on_press": func() -> void:
				close_menu()
				FormationController.quick_clear()
				show_toast("已清空場地")
		})

		if current_mode != FormationController.MODE_BOSS:
			items.append({
				"id": "zero_units",
				"label": "兵種數量全部歸零",
				"value": "[RESET]",
				"kind": "action",
				"on_press": func() -> void:
					for k in unit_counts.keys():
						unit_counts[k] = 0
					_rebuild_items()
			})
			for d in FormationController.get_all_unit_defs():
				var uid: String = str(d["id"])
				var cnt: int = int(unit_counts.get(uid, 0))
				items.append({
					"id": "unit_" + uid,
					"label": str(d["label"]),
					"value": "◀  %d  ▶" % cnt,
					"kind": "edit",
					"on_adjust": func(step: int) -> void:
						unit_counts[uid] = clampi(int(unit_counts.get(uid, 0)) + step, 0, 20)
				})

	elif active_tab == 1:
		# Tab 1: 木樁練習
		items.append({
			"id": "dummy_spawn_pack",
			"label": "切換木樁模式並生成預設木樁組",
			"value": "[生成]",
			"kind": "action",
			"on_press": func() -> void:
				close_menu()
				ArenaManager.set_test_mode(int(ArenaManager.TestMode.DUMMY))
				show_toast("已切換至木樁練習模式")
		})
		items.append({
			"id": "dummy_spawn_parry",
			"label": "生成 3.0s 黃閃反擊木樁（練 PARRY）",
			"value": "[生成]",
			"kind": "action",
			"on_press": func() -> void:
				close_menu()
				_spawn_parry_training_dummy()
		})
		items.append({
			"id": "dummy_passive",
			"label": "敵方單位站樁被動（不移動／不攻擊）",
			"value": "[開啟]" if (ArenaManager != null and ArenaManager.dummy_passive_enabled) else "[關閉]",
			"kind": "toggle",
			"on_toggle": func() -> void:
				if ArenaManager != null:
					ArenaManager.set_dummy_passive(not ArenaManager.dummy_passive_enabled)
		})
		items.append({
			"id": "dummy_counter_toggle",
			"label": "練習木樁 3.0s 黃閃反擊",
			"value": "[開啟]" if dummy_counter_enabled else "[關閉]",
			"kind": "toggle",
			"on_toggle": func() -> void:
				dummy_counter_enabled = not dummy_counter_enabled
				_apply_dummy_counter_to_all()
		})
		items.append({
			"id": "dummy_cheat_stam",
			"label": "作弊開關：無限耐力",
			"value": "[開啟]" if cheat_inf_stamina else "[關閉]",
			"kind": "toggle",
			"on_toggle": func() -> void:
				cheat_inf_stamina = not cheat_inf_stamina
				_apply_cheats_to_hero()
		})
		items.append({
			"id": "dummy_cheat_nocd",
			"label": "作弊開關：技能無冷卻 (0 CD)",
			"value": "[開啟]" if cheat_no_cooldown else "[關閉]",
			"kind": "toggle",
			"on_toggle": func() -> void:
				cheat_no_cooldown = not cheat_no_cooldown
				_apply_cheats_to_hero()
		})
		items.append({
			"id": "dummy_clear",
			"label": "清空場地",
			"value": "[CLEAR]",
			"kind": "action",
			"on_press": func() -> void:
				close_menu()
				FormationController.quick_clear()
				show_toast("已清空場地")
		})

	else:
		# Tab 2: 系統設定
		var cur_prof: String = InputDeviceManager.gamepad_profile if InputDeviceManager != null else "AUTO"
		var res_prof: String = InputDeviceManager.get_resolved_profile() if InputDeviceManager != null else "XBOX"
		var cur_cpos: String = InputDeviceManager.confirm_position if InputDeviceManager != null else "AUTO"
		var res_cpos: String = InputDeviceManager.get_resolved_confirm_position() if InputDeviceManager != null else "SOUTH"
		var jname: String = InputDeviceManager.get_active_joy_name() if InputDeviceManager != null else ""
		if jname.is_empty():
			jname = "未偵測實體手把"

		items.append({
			"id": "gamepad_profile",
			"label": "手把設定檔（%s）" % jname,
			"value": "◀  %s（生效：%s）  ▶" % [cur_prof, res_prof],
			"kind": "edit",
			"on_adjust": func(step: int) -> void:
				var opts: Array[String] = ["AUTO", "XBOX", "SWITCH"]
				var idx: int = (opts.find(cur_prof) + step + opts.size()) % opts.size()
				InputDeviceManager.set_gamepad_profile(opts[idx], true)
		})
		items.append({
			"id": "confirm_position",
			"label": "確認鍵位置（獨立覆蓋）",
			"value": "◀  %s（生效：%s）  ▶" % [cur_cpos, "下方 SOUTH" if res_cpos == "SOUTH" else "右側 EAST"],
			"kind": "edit",
			"on_adjust": func(step: int) -> void:
				var opts: Array[String] = ["AUTO", "SOUTH", "EAST"]
				var idx: int = (opts.find(cur_cpos) + step + opts.size()) % opts.size()
				InputDeviceManager.set_confirm_position(opts[idx], true)
		})
		var cur_ts: float = ArenaManager.debug_time_scale if ArenaManager != null else 1.0
		items.append({
			"id": "time_scale",
			"label": "戰鬥時間倍率",
			"value": "◀  %.2fx  ▶" % cur_ts,
			"kind": "edit",
			"on_adjust": func(step: int) -> void:
				var best_i: int = 2
				for i in range(TIME_SCALES.size()):
					if absf(TIME_SCALES[i] - cur_ts) < 0.05:
						best_i = i
						break
				var next_i: int = clampi(best_i + step, 0, TIME_SCALES.size() - 1)
				if ArenaManager != null and ArenaManager.has_method("set_debug_time_scale"):
					ArenaManager.set_debug_time_scale(TIME_SCALES[next_i])
		})
		items.append({
			"id": "resume_game",
			"label": "返回遊戲",
			"value": "[RESUME]",
			"kind": "action",
			"on_press": func() -> void: close_menu()
		})
		items.append({
			"id": "quit_game",
			"label": "離開遊戲",
			"value": "[QUIT]",
			"kind": "action",
			"on_press": func() -> void:
				close_menu()
				if get_tree() != null:
					get_tree().quit()
		})

	return items


func _spawn_parry_training_dummy() -> void:
	var scene: PackedScene = load("res://scenes/training_dummy.tscn") as PackedScene
	if scene == null or ArenaManager == null or ArenaManager.arena_root == null:
		return
	var inst: Node3D = scene.instantiate() as Node3D
	if inst == null:
		return
	ArenaManager.arena_root.add_child(inst)
	var base: Vector3 = ArenaManager.hero.global_position if is_instance_valid(ArenaManager.hero) else Vector3.ZERO
	inst.global_position = ArenaManager.clamp_to_walkable_oval(base + Vector3(2.4, 0.0, 0.0), 0.5)
	if inst.has_method("set_auto_melee"):
		inst.call("set_auto_melee", dummy_counter_enabled)
	show_toast("已生成練習木樁（3.0s 黃閃反擊：%s）" % ("開" if dummy_counter_enabled else "關"))


func _apply_dummy_counter_to_all() -> void:
	if get_tree() == null:
		return
	for n in get_tree().get_nodes_in_group("training_dummies"):
		if is_instance_valid(n) and n.has_method("set_auto_melee"):
			n.call("set_auto_melee", dummy_counter_enabled)


func _rebuild_items() -> void:
	if _items_vbox == null:
		return
	for c in _items_vbox.get_children():
		c.queue_free()
	_row_panels.clear()
	_current_items = _collect_items_for_tab()
	if _current_items.is_empty():
		selected_index = 0
	else:
		selected_index = clampi(selected_index, 0, _current_items.size() - 1)

	for i in range(_current_items.size()):
		var item: Dictionary = _current_items[i]
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.custom_minimum_size = Vector2(0.0, 34.0)
		var row_idx: int = i
		row_panel.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				selected_index = row_idx
				_activate_selected_item()
		)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		row_panel.add_child(hbox)

		var lbl := Label.new()
		lbl.text = str(item.get("label", ""))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 14)
		hbox.add_child(lbl)

		var val := Label.new()
		val.text = str(item.get("value", ""))
		val.add_theme_font_size_override("font_size", 14)
		val.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45, 1.0))
		hbox.add_child(val)

		_items_vbox.add_child(row_panel)
		_row_panels.append(row_panel)

	_refresh_visual_highlights()


func _refresh_visual_highlights() -> void:
	for i in range(_tab_buttons.size()):
		var tb: Button = _tab_buttons[i]
		tb.modulate = Color(1.0, 0.92, 0.42, 1.0) if i == active_tab else Color(0.70, 0.78, 0.90, 0.85)

	if _state_badge != null:
		if nav_state == NavState.EDIT:
			_state_badge.text = "[編輯狀態 EDIT]"
			_state_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25, 1.0))
		else:
			_state_badge.text = "[導覽狀態 NAVIGATE]"
			_state_badge.add_theme_color_override("font_color", Color(0.55, 0.88, 1.0, 1.0))

	for i in range(_row_panels.size()):
		var rp: PanelContainer = _row_panels[i]
		if i == selected_index:
			if nav_state == NavState.EDIT:
				rp.add_theme_stylebox_override("panel", _make_style(Color(0.32, 0.24, 0.06, 0.95), Color(1.0, 0.85, 0.22, 1.0), 5, 2))
			else:
				rp.add_theme_stylebox_override("panel", _make_style(Color(0.16, 0.26, 0.42, 0.95), Color(0.45, 0.82, 1.0, 1.0), 5, 2))
		else:
			rp.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.12, 0.18, 0.78), Color(0.30, 0.35, 0.45, 0.40), 5, 1))

	_refresh_prompt_bar()


func _refresh_prompt_bar() -> void:
	if _prompt_label == null:
		return
	var c_lbl: String = InputDeviceManager.get_menu_confirm_label() if InputDeviceManager != null else "Enter"
	var x_lbl: String = InputDeviceManager.get_menu_cancel_label() if InputDeviceManager != null else "Backspace"
	var t_lbl: String = InputDeviceManager.get_menu_toggle_label() if InputDeviceManager != null else "ESC"
	if nav_state == NavState.EDIT:
		_prompt_label.text = "[← / →] 調整數值   |   [%s / %s] 結束編輯   |   [%s] 關閉選單" % [c_lbl, x_lbl, t_lbl]
	else:
		_prompt_label.text = "[↑ / ↓] 移動   |   [%s] 確認/編輯   |   [%s] 關閉   |   [Q/E 或 LB/RB] 切換分頁" % [c_lbl, x_lbl]


func _make_style(bg: Color, border: Color, radius: int, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb
