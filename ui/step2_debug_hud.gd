extends CanvasLayer
## Phase 1 Step 4 臨時除錯與小隊開戰測試介面（將於 Step 5 替換為正式 BattleUI）
## 提供一鍵生成測試小隊、全 12 兵種大亂鬥、空場練招、一鍵清除，並即時顯示雙方兵力、首領血量與勝負橫幅。

const WEAPON_SLOT_NAMES: Array[String] = [
	"0: 武士刀",
	"1: 權杖+盾",
	"2: 長矛",
	"3: 十字弓",
	"4: 細劍+盾槍",
]

var _hp: float = 300.0
var _max_hp: float = 300.0
var _stamina: float = 100.0
var _max_stamina: float = 100.0
var _stun: float = 0.0
var _max_stun: float = 105.0
var _potions: int = 3
var _max_potions: int = 3
var _resonance: float = 0.0
var _max_resonance: float = 100.0
var _current_weapon_id: int = 0
var _last_event_log: String = "點左上「一鍵開戰」測試 12 種 AI 混戰、紅圈單次閃避與勝負邊界！"

var _stats_label: Label
var _log_label: Label
var _weapon_status_label: Label
var _weapon_bar_label: Label
var _arena_status_label: Label
var _banner_label: Label


func _ready() -> void:
	_build_ui()
	GameEvents.hero_hp_changed.connect(func(c: float, m: float) -> void: _hp = c; _max_hp = m)
	GameEvents.hero_stamina_changed.connect(func(c: float, m: float) -> void: _stamina = c; _max_stamina = m)
	GameEvents.hero_stun_changed.connect(func(c: float, m: float) -> void: _stun = c; _max_stun = m)
	GameEvents.hero_potion_changed.connect(func(c: int, m: int) -> void: _potions = c; _max_potions = m)
	GameEvents.hero_resonance_changed.connect(func(c: float, m: float) -> void: _resonance = c; _max_resonance = m)
	GameEvents.weapon_switched.connect(func(wid: int, wname: String) -> void:
		_current_weapon_id = wid
		_last_event_log = "切換武器 → #%d %s" % [wid, wname]
	)
	GameEvents.counter_triggered.connect(func(ctype: String, _p: Vector3) -> void: _last_event_log = "觸發: %s!" % ctype)
	GameEvents.battle_started.connect(func(enemy_total: int) -> void:
		_banner_label.visible = false
		_last_event_log = "開戰！（敵方 %d 隻；空場則為練招模式）" % enemy_total
	)
	GameEvents.battle_cleared.connect(func() -> void:
		_banner_label.visible = false
		_last_event_log = "已一鍵清除戰場並補滿 3/3 藥劑"
	)
	GameEvents.victory_triggered.connect(func() -> void:
		_banner_label.text = "VICTORY"
		_banner_label.modulate = Color(1.0, 0.88, 0.25, 1.0)
		_banner_label.visible = true
		_last_event_log = "VICTORY：敵軍全滅！"
	)
	GameEvents.defeat_triggered.connect(func() -> void:
		_banner_label.text = "DEFEAT"
		_banner_label.modulate = Color(1.0, 0.28, 0.28, 1.0)
		_banner_label.visible = true
		_last_event_log = "DEFEAT：英雄陣亡！"
	)


func _process(_delta: float) -> void:
	_refresh_text()


func _build_ui() -> void:
	add_child(FloatingTextLayer.new())
	add_child(RadialWeaponWheel.new())

	# 左下數值顯示面板
	var info_panel := PanelContainer.new()
	info_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info_panel.offset_left = 16.0
	info_panel.offset_top = -185.0
	info_panel.offset_right = 455.0
	info_panel.offset_bottom = -16.0
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(vbox)

	_stats_label = Label.new()
	_stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_stats_label)

	_log_label = Label.new()
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_label.modulate = Color(1.0, 0.92, 0.55, 1.0)
	vbox.add_child(_log_label)

	# 底部中央：武器狀態 + 0～4 武器列表
	var weapon_panel := PanelContainer.new()
	weapon_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	weapon_panel.offset_left = -280.0
	weapon_panel.offset_top = -82.0
	weapon_panel.offset_right = 280.0
	weapon_panel.offset_bottom = -14.0
	weapon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(weapon_panel)

	var wbox := VBoxContainer.new()
	wbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_panel.add_child(wbox)

	_weapon_status_label = Label.new()
	_weapon_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_status_label.modulate = Color(1.0, 0.93, 0.62, 1.0)
	wbox.add_child(_weapon_status_label)

	_weapon_bar_label = Label.new()
	_weapon_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_bar_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wbox.add_child(_weapon_bar_label)

	# 右上：戰場兵力、共鳴與首領狀態
	var right_panel := PanelContainer.new()
	right_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_panel.offset_left = -340.0
	right_panel.offset_top = 16.0
	right_panel.offset_right = -16.0
	right_panel.offset_bottom = 140.0
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right_panel)

	_arena_status_label = Label.new()
	_arena_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_panel.add_child(_arena_status_label)

	# 中央勝負橫幅
	_banner_label = Label.new()
	_banner_label.set_anchors_preset(Control.PRESET_CENTER)
	_banner_label.offset_left = -200.0
	_banner_label.offset_top = -60.0
	_banner_label.offset_right = 200.0
	_banner_label.offset_bottom = 60.0
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 56)
	_banner_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner_label.add_theme_constant_override("outline_size", 8)
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.visible = false
	add_child(_banner_label)

	# 左上：Step 4 一鍵小隊測試面板（MOUSE_FILTER_STOP 防滑鼠穿透觸發攻擊）
	var test_panel := PanelContainer.new()
	test_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	test_panel.offset_left = 16.0
	test_panel.offset_top = 16.0
	test_panel.offset_right = 350.0
	test_panel.offset_bottom = 250.0
	test_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(test_panel)

	var btn_box := VBoxContainer.new()
	test_panel.add_child(btn_box)

	var title := Label.new()
	title.text = "Step 4 臨時小隊開戰面板（Step 5 升級正式 BattleUI）"
	btn_box.add_child(title)

	_add_button(btn_box, "1. 一鍵開戰：預設小隊 (2槍1弓1盾 vs 2村1植1術1王)", _start_squad_battle)
	_add_button(btn_box, "2. 一鍵開戰：全 12 兵種大亂鬥 (各1隻含首領)", _start_all_12_battle)
	_add_button(btn_box, "3. 一鍵開戰：空場練招 (敵0隻，驗證不誤跳勝利)", _start_empty_practice)
	_add_button(btn_box, "4. 一鍵清除戰場 (重置英雄滿血/3瓶藥)", _clear_arena)
	_add_button(btn_box, "5. 測試 Phase 2 接口：我方 8s 全隊迴避優先", _test_rts_evade)


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _start_squad_battle() -> void:
	ArenaManager.start_battle(
		{"ally_spearman": 2, "ally_archer": 1, "ally_shield": 1},
		{"enemy_villager": 2, "enemy_plant": 1, "enemy_mage": 1, "boss_warden": 1}
	)


func _start_all_12_battle() -> void:
	ArenaManager.start_battle(
		{"ally_spearman": 1, "ally_archer": 1, "ally_shield": 1, "ally_cavalry": 1, "ally_assassin": 1},
		{"enemy_villager": 1, "enemy_plant": 1, "enemy_shield": 1, "enemy_lancer": 1, "enemy_mage": 1, "enemy_wolf": 1, "boss_warden": 1}
	)


func _start_empty_practice() -> void:
	ArenaManager.start_battle({"ally_spearman": 1}, {})


func _clear_arena() -> void:
	ArenaManager.clear_arena()


func _test_rts_evade() -> void:
	if is_instance_valid(ArenaManager.hero):
		ArenaManager.apply_rts_command_to_allies("EVADE_PRIORITY", ArenaManager.hero.global_position, 20.0, 8.0)
		_last_event_log = "已發送 Phase 2 測試指令：EVADE_PRIORITY (8.0s)"


func _refresh_text() -> void:
	var hero: Node = ArenaManager.hero
	var state_str: String = "N/A"
	var status_str: String = "None"
	var w_status: String = "武士刀"

	if is_instance_valid(hero):
		var st_idx: int = int(hero.get("current_state"))
		state_str = ["IDLE", "MOVE", "ACTION", "DODGE", "POTION", "HURT", "STUNNED", "FROZEN", "DEAD"][clampi(st_idx, 0, 8)]
		if hero.has_method("get_active_weapon_status_text"):
			w_status = str(hero.call("get_active_weapon_status_text"))
		var sm: StatusManager = hero.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			status_str = sm.get_active_status_summary()

	_stats_label.text = (
		"HP: %.1f / %.0f   |   Potion (Q): %d / %d\n" % [_hp, _max_hp, _potions, _max_potions]
		+ "Stamina: %.1f / %.0f   |   Stun: %.1f / %.0f\n" % [_stamina, _max_stamina, _stun, _max_stun]
		+ "Resonance: %.1f / %.0f (+1.5/s)\n" % [_resonance, _max_resonance]
		+ "State: %s   |   Statuses: %s" % [state_str, status_str]
	)
	_log_label.text = "Log: " + _last_event_log
	_weapon_status_label.text = w_status

	var bar_parts: Array[String] = []
	for i in range(WEAPON_SLOT_NAMES.size()):
		bar_parts.append("[%s]" % WEAPON_SLOT_NAMES[i] if i == _current_weapon_id else WEAPON_SLOT_NAMES[i])
	_weapon_bar_label.text = "  ".join(bar_parts)

	var a_state_names: Array[String] = ["IDLE", "EMPTY_PRACTICE", "IN_BATTLE", "VICTORY", "DEFEAT"]
	var a_state: String = a_state_names[clampi(int(ArenaManager.state), 0, 4)]
	var boss_str: String = "首領：無"
	if is_instance_valid(ArenaManager.active_boss):
		var b: Node = ArenaManager.active_boss
		var bhp: float = float(b.get("current_hp"))
		var bsc: StunComponent = b.get_node_or_null("StunComponent") as StunComponent
		var bsm: StatusManager = b.get_node_or_null("StatusManager") as StatusManager
		var enrage: String = " [狂暴 CD×0.65]" if bhp <= 240.0 else ""
		boss_str = "首領 腐化守將: HP %.0f/480%s\n  Stun %.0f/168 | %s" % [
			bhp, enrage,
			bsc.current_stun if bsc != null else 0.0,
			bsm.get_active_status_summary() if bsm != null else "None"
		]

	_arena_status_label.text = (
		"Arena: %s\n" % a_state
		+ "我方存活: %d   |   敵方存活: %d (初始 %d)\n" % [ArenaManager.get_alive_ally_count(), ArenaManager.get_alive_enemy_count(), ArenaManager.initial_enemy_count]
		+ "Resonance: %.1f / 100\n" % _resonance
		+ boss_str
	)
