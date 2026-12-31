class_name DebugValveWindow
extends PanelContainer
## 獨立可拖曳浮動測試視窗（Debug Window，熱鍵 F2 開關，全程 MOUSE_FILTER_STOP 防滑鼠穿透攻擊）
## 包含：
## 1. 全域時間閥（Engine.time_scale：10% ~ 200%，step 5%，預設 70% = 0.70x，不覆蓋 Unscaled 招架與 UI 操作）
## 2. 13 單位獨立數值調整閥（生命倍率 HP / 傷害倍率 ATK / 移動速度倍率 SPD，25% ~ 300%，step 5%）
## 3. 特種兵空投選單（我方 3 種 / 敵方 3 種，豁免 MOBA 50 隻上限）＋ 一鍵清場／重置波次

const TUNABLE_UNIT_ROWS: Array[Dictionary] = [
	{"id": "player",         "label": "英雄 主角",     "color": Color(1.0, 0.90, 0.45, 1.0)},
	{"id": "ally_spearman",  "label": "我方 槍兵",     "color": Color(0.62, 0.88, 1.0, 1.0)},
	{"id": "ally_archer",    "label": "我方 弓兵",     "color": Color(0.62, 0.88, 1.0, 1.0)},
	{"id": "ally_shield",    "label": "我方 盾兵",     "color": Color(0.62, 0.88, 1.0, 1.0)},
	{"id": "ally_cavalry",   "label": "我方 騎兵",     "color": Color(0.62, 0.88, 1.0, 1.0)},
	{"id": "ally_assassin",  "label": "我方 刺客",     "color": Color(0.62, 0.88, 1.0, 1.0)},
	{"id": "ally_holy_mage", "label": "我方 聖焰法師", "color": Color(0.98, 0.90, 0.52, 1.0)},
	{"id": "enemy_villager", "label": "敵方 腐化村民", "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "enemy_plant",    "label": "敵方 腐化植物", "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "enemy_shield",   "label": "敵方 腐化盾兵", "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "enemy_lancer",   "label": "敵方 腐化刺兵", "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "enemy_mage",     "label": "敵方 腐化術士", "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "enemy_wolf",     "label": "敵方 腐化狼",   "color": Color(1.0, 0.66, 0.66, 1.0)},
	{"id": "boss_warden",      "label": "首領 腐化守將", "color": Color(0.92, 0.62, 1.0, 1.0)},
	{"id": "boss_stone_slime", "label": "首領 石怪巨人", "color": Color(0.88, 0.94, 1.0, 1.0)},
]

const WINDOW_WIDTH: float = 670.0
const WINDOW_HEIGHT: float = 555.0

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _syncing_ui: bool = false
var _spawn_near_hero: bool = true
var _active_tab: int = 0  # 0: 13 單位數值閥, 1: 特種兵空投與波次

var _time_slider: HSlider = null
var _time_value_label: Label = null
var _tab_btn_valves: Button = null
var _tab_btn_drops: Button = null
var _valves_container: Control = null
var _drops_container: Control = null
var _moba_force_wave_btn: Button = null
var _moba_drop_info_label: Label = null

var _hp_sliders: Dictionary = {}
var _hp_labels: Dictionary = {}
var _atk_sliders: Dictionary = {}
var _atk_labels: Dictionary = {}
var _spd_sliders: Dictionary = {}
var _spd_labels: Dictionary = {}


func _ready() -> void:
	name = "DebugValveWindow"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = Vector2(WINDOW_WIDTH, WINDOW_HEIGHT)
	custom_minimum_size = Vector2(WINDOW_WIDTH, WINDOW_HEIGHT)
	visible = false

	var vp_size: Vector2 = get_viewport_rect().size
	position = Vector2(maxf(360.0, vp_size.x - WINDOW_WIDTH - 20.0), 110.0)

	add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.08, 0.12, 0.94), Color(0.85, 0.78, 0.42, 0.75), 8))

	_build_contents()
	_connect_signals()
	_sync_all_from_arena_manager()
	_switch_tab(0)


func toggle_window() -> void:
	visible = not visible
	if visible:
		_sync_all_from_arena_manager()
		_clamp_to_viewport()


func _connect_signals() -> void:
	ArenaManager.unit_multipliers_changed.connect(_sync_all_from_arena_manager)
	ArenaManager.debug_time_scale_changed.connect(_on_time_scale_changed)
	ArenaManager.test_mode_changed.connect(func(_mode: int) -> void: _refresh_moba_drop_controls())
	ArenaManager.moba_wave_updated.connect(func(_w: int, _cd: float, ar: int, aspc: int, er: int, espc: int) -> void:
		if _moba_drop_info_label != null:
			_moba_drop_info_label.text = "MOBA 兵力：我方常規 %d/%d (+特種 %d)  |  敵方常規 %d/%d (+特種 %d)" % [
				ar, ArenaManager.max_moba_units_per_team, aspc,
				er, ArenaManager.max_moba_units_per_team, espc,
			]
	)
	GameEvents.mode_changed.connect(func(_is_rts: bool, _ts: float) -> void:
		_on_time_scale_changed(ArenaManager.debug_time_scale)
	)


func _build_contents() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	# 1. 可拖曳標題列
	var title_bar := PanelContainer.new()
	title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	title_bar.add_theme_stylebox_override("panel", _make_box_style(Color(0.14, 0.17, 0.24, 0.96), Color(0.95, 0.82, 0.35, 0.70), 5))
	title_bar.gui_input.connect(_on_title_gui_input)
	root.add_child(title_bar)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_PASS
	title_bar.add_child(title_row)

	var title_lbl := Label.new()
	title_lbl.text = "⚙ 測試數值閥 ＆ 特種兵空投視窗 [F2]（按住此列拖曳）"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.modulate = Color(1.0, 0.92, 0.55, 1.0)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	title_row.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28.0, 22.0)
	close_btn.pressed.connect(func() -> void: visible = false)
	title_row.add_child(close_btn)

	# 2. 全域時間閥（常駐頂部：10% ~ 200%，固定 5% 一格）
	var time_panel := PanelContainer.new()
	time_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	time_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.12, 0.18, 0.92), Color(0.35, 0.78, 0.98, 0.55), 5))
	root.add_child(time_panel)

	var time_vbox := VBoxContainer.new()
	time_vbox.add_theme_constant_override("separation", 3)
	time_panel.add_child(time_vbox)

	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 8)
	time_vbox.add_child(time_row)

	var time_lbl := Label.new()
	time_lbl.text = "全域時間閥 (10%～200%)"
	time_lbl.add_theme_font_size_override("font_size", 11)
	time_lbl.modulate = Color(0.65, 0.92, 1.0, 1.0)
	time_row.add_child(time_lbl)

	_time_slider = HSlider.new()
	_time_slider.min_value = 10.0
	_time_slider.max_value = 200.0
	_time_slider.step = 5.0
	_time_slider.value = float(_snap_mult_to_pct5(ArenaManager.DEFAULT_TIME_SCALE))
	_time_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_slider.focus_mode = Control.FOCUS_NONE
	_time_slider.value_changed.connect(func(v: float) -> void:
		if _syncing_ui:
			return
		var pct: int = _snap_pct5(v)
		ArenaManager.set_debug_time_scale(float(pct) / 100.0)
	)
	time_row.add_child(_time_slider)

	_time_value_label = Label.new()
	var init_pct: int = _snap_mult_to_pct5(ArenaManager.DEFAULT_TIME_SCALE)
	_time_value_label.text = "%d%% (%.2fx)" % [init_pct, float(init_pct) / 100.0]
	_time_value_label.custom_minimum_size = Vector2(102.0, 0.0)
	_time_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_value_label.add_theme_font_size_override("font_size", 11)
	_time_value_label.modulate = Color(1.0, 0.95, 0.65, 1.0)
	time_row.add_child(_time_value_label)

	var time_slow_btn := Button.new()
	time_slow_btn.text = "0.25x"
	time_slow_btn.focus_mode = Control.FOCUS_NONE
	time_slow_btn.add_theme_font_size_override("font_size", 10)
	time_slow_btn.pressed.connect(func() -> void: ArenaManager.set_debug_time_scale(0.25))
	time_row.add_child(time_slow_btn)

	var time_default_btn := Button.new()
	time_default_btn.text = "0.70x"
	time_default_btn.focus_mode = Control.FOCUS_NONE
	time_default_btn.add_theme_font_size_override("font_size", 10)
	time_default_btn.pressed.connect(func() -> void: ArenaManager.set_debug_time_scale(ArenaManager.DEFAULT_TIME_SCALE))
	time_row.add_child(time_default_btn)

	# WL6 首領模式場景快速選單（S0～S7 一鍵套用）
	var boss_row := HBoxContainer.new()
	boss_row.add_theme_constant_override("separation", 6)
	time_vbox.add_child(boss_row)

	var boss_lbl := Label.new()
	boss_lbl.text = "首領模式場景："
	boss_lbl.add_theme_font_size_override("font_size", 11)
	boss_lbl.modulate = Color(1.0, 0.78, 0.45, 1.0)
	boss_row.add_child(boss_lbl)

	var scenario_opt := OptionButton.new()
	scenario_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scenario_opt.focus_mode = Control.FOCUS_NONE
	scenario_opt.add_theme_font_size_override("font_size", 11)
	var scenario_defs: Array[Array] = [
		["S0", "S0 對照組（開場6兵不刷新）"],
		["S1", "S1 只有刷兵＋P2援軍"],
		["S2", "S2 刷兵＋仇恨偏向玩家"],
		["S3", "S3 刷兵＋仇恨＋打石頭"],
		["S4", "S4 推薦組合（＋散開與躲紅圈）"],
		["S5", "S5 推薦＋脫戰回復"],
		["S6", "S6 推薦＋首領AOE對小兵×0.5"],
		["S7_20s", "S7 刷兵間隔 20s"],
		["S7_30s", "S7 刷兵間隔 30s"],
	]
	for idx in range(scenario_defs.size()):
		scenario_opt.add_item(str(scenario_defs[idx][1]), idx)
		scenario_opt.set_item_metadata(idx, str(scenario_defs[idx][0]))
	scenario_opt.select(4) # 預設 S4
	scenario_opt.item_selected.connect(func(idx: int) -> void:
		var sid: String = str(scenario_opt.get_item_metadata(idx))
		ArenaManager.apply_boss_scenario(sid, true)
	)
	boss_row.add_child(scenario_opt)

	var boss_go_btn := Button.new()
	boss_go_btn.text = "套用並開戰"
	boss_go_btn.focus_mode = Control.FOCUS_NONE
	boss_go_btn.add_theme_font_size_override("font_size", 10)
	boss_go_btn.modulate = Color(1.0, 0.85, 0.45, 1.0)
	boss_go_btn.pressed.connect(func() -> void:
		var sid: String = str(scenario_opt.get_item_metadata(scenario_opt.selected))
		ArenaManager.apply_boss_scenario(sid, false)
		ArenaManager.set_test_mode(ArenaManager.TestMode.BOSS)
	)
	boss_row.add_child(boss_go_btn)

	var time_reset_btn := Button.new()
	time_reset_btn.text = "1.00x"
	time_reset_btn.focus_mode = Control.FOCUS_NONE
	time_reset_btn.add_theme_font_size_override("font_size", 10)
	time_reset_btn.pressed.connect(func() -> void: ArenaManager.set_debug_time_scale(1.0))
	time_row.add_child(time_reset_btn)

	# 動作判定幀除錯列：Hitbox 可視化開關 ＋ 判定幀數 Log 開關 ＋ 即時幀數顯示
	var dbg_row := HBoxContainer.new()
	dbg_row.add_theme_constant_override("separation", 10)
	time_vbox.add_child(dbg_row)

	var cb_hitbox := CheckBox.new()
	cb_hitbox.text = "顯示 Hitbox"
	cb_hitbox.focus_mode = Control.FOCUS_NONE
	cb_hitbox.button_pressed = CombatJuice.debug_show_hitboxes
	cb_hitbox.add_theme_font_size_override("font_size", 11)
	cb_hitbox.toggled.connect(func(on: bool) -> void: CombatJuice.debug_show_hitboxes = on)
	dbg_row.add_child(cb_hitbox)

	var cb_flog := CheckBox.new()
	cb_flog.text = "記錄判定幀 Log"
	cb_flog.focus_mode = Control.FOCUS_NONE
	cb_flog.button_pressed = CombatJuice.debug_log_hit_frames
	cb_flog.add_theme_font_size_override("font_size", 11)
	cb_flog.toggled.connect(func(on: bool) -> void: CombatJuice.debug_log_hit_frames = on)
	dbg_row.add_child(cb_flog)

	var frame_log_lbl := Label.new()
	frame_log_lbl.text = "判定幀 Log：（開啟後於命中幀即時顯示）"
	frame_log_lbl.add_theme_font_size_override("font_size", 10)
	frame_log_lbl.modulate = Color(0.55, 0.98, 0.72, 0.92)
	time_vbox.add_child(frame_log_lbl)
	CombatJuice.debug_frame_logged.connect(func(msg: String) -> void:
		if is_instance_valid(frame_log_lbl):
			frame_log_lbl.text = msg
	)

	var time_hint := Label.new()
	time_hint.text = "※ 調整 Engine.time_scale（每格 5%）；不影響 Unscaled 真實時間招架／看破／UI 操作"
	time_hint.add_theme_font_size_override("font_size", 10)
	time_hint.modulate = Color(0.72, 0.80, 0.88, 0.88)
	time_vbox.add_child(time_hint)

	# 3. 分頁切換列（13 單位數值閥 / 特種兵空投與波次）
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	root.add_child(tab_row)

	_tab_btn_valves = Button.new()
	_tab_btn_valves.text = "15 單位獨立數值閥 (HP / ATK / SPD)"
	_tab_btn_valves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_btn_valves.focus_mode = Control.FOCUS_NONE
	_tab_btn_valves.add_theme_font_size_override("font_size", 11)
	_tab_btn_valves.pressed.connect(func() -> void: _switch_tab(0))
	tab_row.add_child(_tab_btn_valves)

	_tab_btn_drops = Button.new()
	_tab_btn_drops.text = "特種兵空投 ＆ 清場／重置波次"
	_tab_btn_drops.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_btn_drops.focus_mode = Control.FOCUS_NONE
	_tab_btn_drops.add_theme_font_size_override("font_size", 11)
	_tab_btn_drops.pressed.connect(func() -> void: _switch_tab(1))
	tab_row.add_child(_tab_btn_drops)

	# 4. Tab 1：13 單位獨立數值閥
	_valves_container = _build_valves_tab()
	_valves_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_valves_container)

	# 5. Tab 2：特種兵空投 ＋ 清場／重置波次
	_drops_container = _build_drops_tab()
	_drops_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_drops_container)


func _build_valves_tab() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_STOP

	# 批量調幅鈕列 1
	var batch1 := HBoxContainer.new()
	batch1.add_theme_constant_override("separation", 4)
	vbox.add_child(batch1)

	var reset_all_btn := _make_small_btn("全部重置 100%", Color(1.0, 0.88, 0.45, 1.0))
	reset_all_btn.pressed.connect(func() -> void: ArenaManager.reset_all_unit_multipliers())
	batch1.add_child(reset_all_btn)

	var ally_hp_m := _make_small_btn("我方HP -25%", Color(0.62, 0.88, 1.0, 1.0))
	ally_hp_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "hp", -0.25))
	batch1.add_child(ally_hp_m)

	var ally_hp_p := _make_small_btn("我方HP +25%", Color(0.62, 0.88, 1.0, 1.0))
	ally_hp_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "hp", 0.25))
	batch1.add_child(ally_hp_p)

	var ally_atk_m := _make_small_btn("我方ATK -25%", Color(0.62, 0.88, 1.0, 1.0))
	ally_atk_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "atk", -0.25))
	batch1.add_child(ally_atk_m)

	var ally_atk_p := _make_small_btn("我方ATK +25%", Color(0.62, 0.88, 1.0, 1.0))
	ally_atk_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "atk", 0.25))
	batch1.add_child(ally_atk_p)

	var ally_spd_m := _make_small_btn("我方SPD -25%", Color(0.58, 0.96, 0.92, 1.0))
	ally_spd_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "spd", -0.25))
	batch1.add_child(ally_spd_m)

	var ally_spd_p := _make_small_btn("我方SPD +25%", Color(0.58, 0.96, 0.92, 1.0))
	ally_spd_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("ally", "spd", 0.25))
	batch1.add_child(ally_spd_p)

	# 批量調幅鈕列 2
	var batch2 := HBoxContainer.new()
	batch2.add_theme_constant_override("separation", 4)
	vbox.add_child(batch2)

	var enemy_hp_m := _make_small_btn("敵方HP -25%", Color(1.0, 0.65, 0.65, 1.0))
	enemy_hp_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "hp", -0.25))
	batch2.add_child(enemy_hp_m)

	var enemy_hp_p := _make_small_btn("敵方HP +25%", Color(1.0, 0.65, 0.65, 1.0))
	enemy_hp_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "hp", 0.25))
	batch2.add_child(enemy_hp_p)

	var enemy_atk_m := _make_small_btn("敵方ATK -25%", Color(1.0, 0.65, 0.65, 1.0))
	enemy_atk_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "atk", -0.25))
	batch2.add_child(enemy_atk_m)

	var enemy_atk_p := _make_small_btn("敵方ATK +25%", Color(1.0, 0.65, 0.65, 1.0))
	enemy_atk_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "atk", 0.25))
	batch2.add_child(enemy_atk_p)

	var enemy_spd_m := _make_small_btn("敵方SPD -25%", Color(1.0, 0.78, 0.68, 1.0))
	enemy_spd_m.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "spd", -0.25))
	batch2.add_child(enemy_spd_m)

	var enemy_spd_p := _make_small_btn("敵方SPD +25%", Color(1.0, 0.78, 0.68, 1.0))
	enemy_spd_p.pressed.connect(func() -> void: ArenaManager.adjust_faction_multipliers("enemy", "spd", 0.25))
	batch2.add_child(enemy_spd_p)

	# 欄位標題
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	var h_name := Label.new()
	h_name.text = "單位 (15)"
	h_name.custom_minimum_size = Vector2(92.0, 0.0)
	h_name.add_theme_font_size_override("font_size", 10)
	h_name.modulate = Color(0.78, 0.82, 0.90, 0.9)
	hdr.add_child(h_name)

	var h_hp := Label.new()
	h_hp.text = "生命 HP (25~300%)"
	h_hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_hp.add_theme_font_size_override("font_size", 10)
	h_hp.modulate = Color(0.65, 0.98, 0.72, 0.95)
	hdr.add_child(h_hp)

	var h_atk := Label.new()
	h_atk.text = "傷害 ATK (25~300%)"
	h_atk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_atk.add_theme_font_size_override("font_size", 10)
	h_atk.modulate = Color(1.0, 0.78, 0.55, 0.95)
	hdr.add_child(h_atk)

	var h_spd := Label.new()
	h_spd.text = "移速 SPD (25~300%)"
	h_spd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spd.add_theme_font_size_override("font_size", 10)
	h_spd.modulate = Color(0.55, 0.94, 1.0, 0.95)
	hdr.add_child(h_spd)

	# 可捲動 13 單位列
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	list.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.add_child(list)

	_hp_sliders.clear()
	_hp_labels.clear()
	_atk_sliders.clear()
	_atk_labels.clear()
	_spd_sliders.clear()
	_spd_labels.clear()

	for def in TUNABLE_UNIT_ROWS:
		var uid: String = str(def["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		list.add_child(row)

		var ulbl := Label.new()
		ulbl.text = str(def["label"])
		ulbl.custom_minimum_size = Vector2(92.0, 0.0)
		ulbl.add_theme_font_size_override("font_size", 11)
		ulbl.modulate = def["color"] as Color
		row.add_child(ulbl)

		# HP 滑桿（固定 5% 一格：25% ~ 300%）
		var hp_s := HSlider.new()
		hp_s.min_value = 25.0
		hp_s.max_value = 300.0
		hp_s.step = 5.0
		hp_s.value = 100.0
		hp_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_s.focus_mode = Control.FOCUS_NONE
		row.add_child(hp_s)

		var hp_v := Label.new()
		hp_v.text = "100%"
		hp_v.custom_minimum_size = Vector2(36.0, 0.0)
		hp_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_v.add_theme_font_size_override("font_size", 10)
		hp_v.modulate = Color(0.75, 0.98, 0.78, 1.0)
		row.add_child(hp_v)

		# ATK 滑桿（固定 5% 一格：25% ~ 300%）
		var atk_s := HSlider.new()
		atk_s.min_value = 25.0
		atk_s.max_value = 300.0
		atk_s.step = 5.0
		atk_s.value = 100.0
		atk_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		atk_s.focus_mode = Control.FOCUS_NONE
		row.add_child(atk_s)

		var atk_v := Label.new()
		atk_v.text = "100%"
		atk_v.custom_minimum_size = Vector2(36.0, 0.0)
		atk_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		atk_v.add_theme_font_size_override("font_size", 10)
		atk_v.modulate = Color(1.0, 0.84, 0.62, 1.0)
		row.add_child(atk_v)

		# SPD 滑桿（固定 5% 一格：25% ~ 300%）
		var spd_s := HSlider.new()
		spd_s.min_value = 25.0
		spd_s.max_value = 300.0
		spd_s.step = 5.0
		spd_s.value = 100.0
		spd_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spd_s.focus_mode = Control.FOCUS_NONE
		row.add_child(spd_s)

		var spd_v := Label.new()
		spd_v.text = "100%"
		spd_v.custom_minimum_size = Vector2(36.0, 0.0)
		spd_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		spd_v.add_theme_font_size_override("font_size", 10)
		spd_v.modulate = Color(0.62, 0.95, 1.0, 1.0)
		row.add_child(spd_v)

		hp_s.value_changed.connect(func(v: float) -> void:
			var pct: int = _snap_pct5(v)
			hp_v.text = "%d%%" % pct
			if not _syncing_ui:
				ArenaManager.set_unit_hp_multiplier(uid, float(pct) / 100.0)
		)
		atk_s.value_changed.connect(func(v: float) -> void:
			var pct: int = _snap_pct5(v)
			atk_v.text = "%d%%" % pct
			if not _syncing_ui:
				ArenaManager.set_unit_atk_multiplier(uid, float(pct) / 100.0)
		)
		spd_s.value_changed.connect(func(v: float) -> void:
			var pct: int = _snap_pct5(v)
			spd_v.text = "%d%%" % pct
			if not _syncing_ui:
				ArenaManager.set_unit_spd_multiplier(uid, float(pct) / 100.0)
		)

		_hp_sliders[uid] = hp_s
		_hp_labels[uid] = hp_v
		_atk_sliders[uid] = atk_s
		_atk_labels[uid] = atk_v
		_spd_sliders[uid] = spd_s
		_spd_labels[uid] = spd_v

	return vbox


func _build_drops_tab() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_STOP

	var note := Label.new()
	note.text = "※ 手動空投特種兵標記 is_special_unit = true，不計入 MOBA 雙方各 50 隻上限。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.modulate = Color(0.95, 0.90, 0.62, 1.0)
	vbox.add_child(note)

	_moba_drop_info_label = Label.new()
	_moba_drop_info_label.text = "MOBA 兵力：尚未進入 MOBA 模式"
	_moba_drop_info_label.add_theme_font_size_override("font_size", 11)
	_moba_drop_info_label.modulate = Color(0.68, 0.92, 1.0, 1.0)
	vbox.add_child(_moba_drop_info_label)

	var pos_chk := CheckBox.new()
	pos_chk.text = "在英雄附近空投（取消勾選則於陣營出生點生成）"
	pos_chk.button_pressed = _spawn_near_hero
	pos_chk.focus_mode = Control.FOCUS_NONE
	pos_chk.add_theme_font_size_override("font_size", 11)
	pos_chk.toggled.connect(func(pressed: bool) -> void: _spawn_near_hero = pressed)
	vbox.add_child(pos_chk)

	vbox.add_child(HSeparator.new())

	# 我方特種兵空投
	var ally_hdr := Label.new()
	ally_hdr.text = "【我方特種兵空投】"
	ally_hdr.add_theme_font_size_override("font_size", 12)
	ally_hdr.modulate = Color(0.55, 0.88, 1.0, 1.0)
	vbox.add_child(ally_hdr)

	var ally_grid := VBoxContainer.new()
	ally_grid.add_theme_constant_override("separation", 5)
	vbox.add_child(ally_grid)

	_add_drop_button(ally_grid, "藍甲重盾衛（坦）  [盾衛強化・HP×1.4]", "drop_ally_heavy_shield", Color(0.55, 0.85, 1.0, 1.0))
	_add_drop_button(ally_grid, "精銳長槍兵（輸出）  [長槍強化・ATK×1.55]", "drop_ally_elite_lancer", Color(0.65, 0.95, 1.0, 1.0))
	_add_drop_button(ally_grid, "治療牧師（輔助）  [每 2.0s 施放 4.8m 治療脈衝]", "drop_ally_priest", Color(0.58, 1.0, 0.72, 1.0))
	_add_drop_button(ally_grid, "聖焰法師（破坦布）  [蝕甲+25%易傷＋6%HP DoT]", "drop_ally_holy_mage", Color(1.0, 0.92, 0.55, 1.0))

	vbox.add_child(HSeparator.new())

	# 敵方特種兵空投
	var enemy_hdr := Label.new()
	enemy_hdr.text = "【敵方特種兵空投】"
	enemy_hdr.add_theme_font_size_override("font_size", 12)
	enemy_hdr.modulate = Color(1.0, 0.60, 0.60, 1.0)
	vbox.add_child(enemy_hdr)

	var enemy_grid := VBoxContainer.new()
	enemy_grid.add_theme_constant_override("separation", 5)
	vbox.add_child(enemy_grid)

	_add_drop_button(enemy_grid, "腐化重斧兵（菁英／測招架）  [高傷重擊・ATK×1.45]", "drop_enemy_heavy_axe", Color(1.0, 0.62, 0.58, 1.0))
	_add_drop_button(enemy_grid, "腐化投手（遠程）  [遠程投擲・ATK×1.25]", "drop_enemy_thrower", Color(0.95, 0.65, 1.0, 1.0))
	_add_drop_button(enemy_grid, "腐化巨獸／首領（Boss／測單體補償與無視黑煙）", "drop_enemy_boss", Color(0.92, 0.50, 1.0, 1.0))
	_add_drop_button(enemy_grid, "雙階段石怪／黏液巨人（Boss／可破壞石頭＆白絲）", "drop_enemy_stone_slime", Color(0.86, 0.94, 1.0, 1.0))

	vbox.add_child(HSeparator.new())

	# 波次與清場控制
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	vbox.add_child(ctrl_row)

	var clear_wave_btn := Button.new()
	clear_wave_btn.text = "一鍵清場／重置波次"
	clear_wave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_wave_btn.custom_minimum_size = Vector2(0.0, 32.0)
	clear_wave_btn.focus_mode = Control.FOCUS_NONE
	clear_wave_btn.modulate = Color(1.0, 0.62, 0.52, 1.0)
	clear_wave_btn.pressed.connect(func() -> void: ArenaManager.clear_units_and_reset_waves())
	ctrl_row.add_child(clear_wave_btn)

	_moba_force_wave_btn = Button.new()
	_moba_force_wave_btn.text = "立即出下一波 (MOBA)"
	_moba_force_wave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_moba_force_wave_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_moba_force_wave_btn.focus_mode = Control.FOCUS_NONE
	_moba_force_wave_btn.modulate = Color(0.65, 0.95, 1.0, 1.0)
	_moba_force_wave_btn.pressed.connect(func() -> void: ArenaManager.force_next_moba_wave())
	ctrl_row.add_child(_moba_force_wave_btn)

	_refresh_moba_drop_controls()
	return vbox


func _add_drop_button(parent: Control, label_text: String, preset_id: String, col: Color) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0.0, 28.0)
	btn.add_theme_font_size_override("font_size", 11)
	btn.modulate = col
	btn.pressed.connect(func() -> void: ArenaManager.spawn_special_drop(preset_id, _spawn_near_hero))
	parent.add_child(btn)


func _make_small_btn(label_text: String, col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 10)
	btn.modulate = col
	return btn


func _switch_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	if _valves_container != null:
		_valves_container.visible = (_active_tab == 0)
	if _drops_container != null:
		_drops_container.visible = (_active_tab == 1)
	if _tab_btn_valves != null:
		_tab_btn_valves.modulate = Color(1.0, 0.90, 0.45, 1.0) if _active_tab == 0 else Color(0.75, 0.80, 0.88, 0.85)
	if _tab_btn_drops != null:
		_tab_btn_drops.modulate = Color(1.0, 0.90, 0.45, 1.0) if _active_tab == 1 else Color(0.75, 0.80, 0.88, 0.85)
	_refresh_moba_drop_controls()


func _refresh_moba_drop_controls() -> void:
	var is_moba: bool = (ArenaManager.test_mode == ArenaManager.TestMode.MOBA)
	if _moba_force_wave_btn != null:
		_moba_force_wave_btn.disabled = not is_moba
	if _moba_drop_info_label != null:
		if is_moba:
			_moba_drop_info_label.text = "MOBA 兵力：我方常規 %d/%d (+特種 %d)  |  敵方常規 %d/%d (+特種 %d)" % [
				ArenaManager.get_moba_regular_count("ally"), ArenaManager.max_moba_units_per_team, ArenaManager.get_special_drop_count("ally"),
				ArenaManager.get_moba_regular_count("enemy"), ArenaManager.max_moba_units_per_team, ArenaManager.get_special_drop_count("enemy"),
			]
		else:
			_moba_drop_info_label.text = "目前模式：%s（特種兵仍可隨時空投測試）" % ArenaManager.get_test_mode_name()


func _snap_pct5(raw_pct: float) -> int:
	return int(round(raw_pct / 5.0)) * 5


func _snap_mult_to_pct5(mult: float) -> int:
	return int(round(mult * 20.0)) * 5


func _sync_all_from_arena_manager() -> void:
	_syncing_ui = true
	for uid in _hp_sliders.keys():
		var hp_pct: int = _snap_mult_to_pct5(ArenaManager.get_hp_multiplier_for_unit(uid))
		(_hp_sliders[uid] as HSlider).value = float(hp_pct)
		(_hp_labels[uid] as Label).text = "%d%%" % hp_pct
	for uid in _atk_sliders.keys():
		var atk_pct: int = _snap_mult_to_pct5(ArenaManager.get_atk_multiplier_for_unit(uid))
		(_atk_sliders[uid] as HSlider).value = float(atk_pct)
		(_atk_labels[uid] as Label).text = "%d%%" % atk_pct
	for uid in _spd_sliders.keys():
		var spd_pct: int = _snap_mult_to_pct5(ArenaManager.get_spd_multiplier_for_unit(uid))
		(_spd_sliders[uid] as HSlider).value = float(spd_pct)
		(_spd_labels[uid] as Label).text = "%d%%" % spd_pct
	_on_time_scale_changed(ArenaManager.debug_time_scale)
	_syncing_ui = false


func _on_time_scale_changed(ts: float) -> void:
	_syncing_ui = true
	var pct: int = _snap_mult_to_pct5(ts)
	if _time_slider != null:
		_time_slider.value = float(pct)
	if _time_value_label != null:
		var in_rts: bool = is_instance_valid(ArenaManager.hero) and ArenaManager.hero.get("is_rts_mode") == true
		if in_rts:
			_time_value_label.text = "%d%% (RTS 0.1x)" % pct
			_time_value_label.modulate = Color(0.50, 0.96, 1.0, 1.0)
		else:
			_time_value_label.text = "%d%% (%.2fx)" % [pct, float(pct) / 100.0]
			_time_value_label.modulate = Color(1.0, 0.95, 0.65, 1.0)
	_syncing_ui = false


func _on_title_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_offset = get_global_mouse_position() - global_position
			else:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		global_position = get_global_mouse_position() - _drag_offset
		_clamp_to_viewport()


func _clamp_to_viewport() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	position.x = clampf(position.x, 8.0, maxf(8.0, vp.x - size.x - 8.0))
	position.y = clampf(position.y, 8.0, maxf(8.0, vp.y - size.y - 8.0))


func _make_box_style(bg: Color, border: Color, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb
