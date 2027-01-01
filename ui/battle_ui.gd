extends CanvasLayer
## Phase 1 正式 BattleUI（完整對齊企劃書 8.2 節 + 四類血量倍率調節棒 + 自走棋式單點放置模式）
## - 左下：HP（紅）、Stamina（綠）、Stun（黃，達標閃爍）、Q 藥劑槽（3/3 + 0.5s 進度）＋ 1/2/3 魔法預留格
## - 底部中央：上排武器專屬狀態、下排固定橫列 0～4 武器格
## - 游標層：RadialWeaponWheel（Shift 長按）＋ FloatingTextLayer（全場傷害與反制跳字）
## - 右上與上方中央：Resonance / 100 進度條、戰場兵力、首領血條／暈眩條／狀態條與 VICTORY / DEFEAT 橫幅
## - 左上（可收合、MOUSE_FILTER_STOP 防穿透）：4 類血量倍率拉桿（25%～500%, step 25）、自走棋單點放置、12 兵種數量配置與一鍵開始／一鍵清除

const WEAPON_SLOTS: Array[String] = [
	"0: 武士刀",
	"1: 權杖+盾",
	"2: 長矛",
	"3: 十字弓",
	"4: 細劍+盾槍",
]

## 陣列模式「敵方人類軍」：獨立 key（enemy_human_<兵種>），生成時由 ArenaManager 去掉前綴換回 ally_* 並複用 GAUNTLET 反轉陣營機制
const ENEMY_HUMAN_UNIT_DEFS: Array[Dictionary] = [
	{"id": "enemy_human_spearman",  "label": "敵方 槍兵",     "short": "敵方槍兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_archer",    "label": "敵方 弓兵",     "short": "敵方弓兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_shield",    "label": "敵方 盾兵",     "short": "敵方盾兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_cavalry",   "label": "敵方 騎兵",     "short": "敵方騎兵",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_assassin",  "label": "敵方 刺客",     "short": "敵方刺客",     "faction": "enemy_human", "default": 0},
	{"id": "enemy_human_holy_mage", "label": "敵方 聖焰法師", "short": "敵方聖焰法師", "faction": "enemy_human", "default": 0},
]

const ALL_UNIT_DEFS: Array[Dictionary] = [
	{"id": "ally_spearman",  "label": "我方 槍兵",     "short": "槍兵",     "faction": "ally",  "default": 2},
	{"id": "ally_archer",    "label": "我方 弓兵",     "short": "弓兵",     "faction": "ally",  "default": 1},
	{"id": "ally_shield",    "label": "我方 盾兵",     "short": "盾兵",     "faction": "ally",  "default": 1},
	{"id": "ally_cavalry",   "label": "我方 騎兵",     "short": "騎兵",     "faction": "ally",  "default": 0},
	{"id": "ally_assassin",  "label": "我方 刺客",     "short": "刺客",     "faction": "ally",  "default": 0},
	{"id": "ally_holy_mage", "label": "我方 聖焰法師", "short": "聖焰法師", "faction": "ally",  "default": 0},
	{"id": "enemy_villager", "label": "敵方 腐化村民", "short": "腐化村民", "faction": "enemy", "default": 2},
	{"id": "enemy_plant",    "label": "敵方 腐化植物", "short": "腐化植物", "faction": "enemy", "default": 1},
	{"id": "enemy_shield",   "label": "敵方 腐化盾兵", "short": "腐化盾兵", "faction": "enemy", "default": 0},
	{"id": "enemy_lancer",   "label": "敵方 腐化刺兵", "short": "腐化刺兵", "faction": "enemy", "default": 0},
	{"id": "enemy_mage",     "label": "敵方 腐化術士", "short": "腐化術士", "faction": "enemy", "default": 1},
	{"id": "enemy_wolf",     "label": "敵方 腐化狼",   "short": "腐化狼",   "faction": "enemy", "default": 0},
	{"id": "boss_warden",      "label": "首領 腐化守將", "short": "腐化守將", "faction": "boss",  "default": 1},
	{"id": "boss_stone_slime", "label": "首領 石怪巨人", "short": "石怪巨人", "faction": "boss",  "default": 0},
]

var _hp: float = 900.0
var _max_hp: float = 900.0
var _stamina: float = 100.0
var _max_stamina: float = 100.0
var _stun: float = 0.0
var _max_stun: float = 105.0
var _potions: int = 3
var _max_potions: int = 3
var _resonance: float = 0.0
var _max_resonance: float = 100.0
var _current_weapon_id: int = 0
var _is_rts_mode: bool = false
var _panel_collapsed: bool = true
var _left_panel_container: PanelContainer = null
var _stun_flash_accum: float = 0.0

## UI 節點參照
var _hp_bar: ProgressBar
var _hp_text: Label
var _stamina_bar: ProgressBar
var _stamina_text: Label
var _stun_bar: ProgressBar
var _stun_text: Label
var _potion_label: Label
var _potion_icon: TextureRect
var _potion_stiff_bar: ProgressBar
var _mode_badge_panel: PanelContainer
var _mode_badge_icon: TextureRect
var _mode_badge_label: Label
var _rts_targeting_panel: PanelContainer = null
var _rts_targeting_label: Label = null
var _skill_slot_panels: Array[PanelContainer] = []
var _skill_slot_icons: Array[TextureRect] = []
var _skill_slot_labels: Array[Label] = []
var _waltz_cell_icons: Array[TextureRect] = []
var _waltz_beat3_perfect_ring: TextureRect = null
var _vial_cell_icons: Array[TextureRect] = []
var _vial_cell_select_frames: Array[TextureRect] = []
var _xbow_ammo_pips: Array[TextureRect] = []
var _xbow_roll_empower_icon: TextureRect = null
var _xbow_ammo_label: Label = null
# 武士刀專屬 HUD
var _katana_hud_panel: PanelContainer = null
var _katana_qi_icons: Array[TextureRect] = []
var _katana_charge_icons: Array[TextureRect] = []
var _katana_hud_label: Label = null
# 權杖+盾專屬 HUD
var _scepter_hud_panel: PanelContainer = null
var _scepter_holy_bar: TextureProgressBar = null
var _scepter_avatar_frame: TextureRect = null
var _scepter_guardian_icon: TextureRect = null
var _scepter_cleric_icon: TextureRect = null
var _scepter_hud_label: Label = null
# 細劍+盾槍專屬 HUD
var _rapier_hud_panel: PanelContainer = null
var _rapier_smoke_icons: Array[TextureRect] = []
var _rapier_stealth_eye: TextureRect = null
var _rapier_pierce_icon: TextureRect = null
var _rapier_hud_label: Label = null
var _ui_tex_cache: Dictionary = {}
var _hero_status_label: Label

var _weapon_status_label: Label
var _weapon_slot_panels: Array[PanelContainer] = []
var _waltz_bar_panel: PanelContainer = null
var _waltz_cell_panels: Array[PanelContainer] = []
var _waltz_cell_labels: Array[Label] = []
var _vial_bar_panel: PanelContainer = null
var _vial_cell_panels: Array[PanelContainer] = []
var _vial_cell_masks: Array[ColorRect] = []
var _vial_cell_labels: Array[Label] = []

var _resonance_bar: ProgressBar
var _resonance_text: Label
var _arena_count_label: Label

var _boss_panel: PanelContainer
var _boss_title_label: Label
var _boss_hp_bar: ProgressBar
var _boss_stun_bar: ProgressBar
var _boss_status_label: Label

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label

var _toggle_panel_btn: Button
var _panel_body: Control
var _placement_status_label: Label
var _placement_buttons: Dictionary = {}
var _unit_spinboxes: Dictionary = {}
var _enemy_human_toggle: Button = null

## 三種測試模式切換與獨立浮動 Debug Window 參照
const PAUSE_MENU_SCRIPT := preload("res://ui/pause_menu.gd")

var _debug_window: DebugValveWindow = null
var _debug_window_btn: Button = null
var _csv_log_check: CheckBox = null
var _pause_menu: Control = null
var _mode_buttons: Dictionary = {}
var _dummy_section: Control = null
var _moba_section: Control = null
var _boss_section: Control = null
var _gauntlet_section: Control = null
var _formation_section: Control = null
var _gauntlet_stage_opt: OptionButton = null
var _gauntlet_status_label: Label = null
var _gauntlet_csv_label: Label = null
var _formation_csv_label: Label = null
var _gauntlet_points_label: Label = null
var _gauntlet_ignore_death_chk: CheckBox = null
var _gauntlet_p2_delay_sb: SpinBox = null
var _gauntlet_ally_sbs: Dictionary = {}
var _moba_wave_label: Label = null
var _moba_cap_label: Label = null
var _moba_pause_btn: Button = null
var _boss_wave_label: Label = null
var _boss_cap_label: Label = null
var _boss_pause_btn: Button = null
var _boss_summary_label: Label = null
var _dummy_passive_chk: CheckBox = null
var _dummy_inf_stam_chk: CheckBox = null
var _dummy_no_cd_chk: CheckBox = null


func _ready() -> void:
	_build_ui()
	_connect_signals()
	_update_weapon_slot_highlights()
	_sync_from_hero_if_ready()
	_refresh_test_mode_ui(int(ArenaManager.test_mode))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			if kev.keycode == KEY_F2 and _debug_window != null:
				_debug_window.toggle_window()
				_update_debug_window_btn_text()
				get_viewport().set_input_as_handled()
			elif kev.keycode == KEY_F1:
				var next_mode: int = (int(ArenaManager.test_mode) + 1) % 4
				ArenaManager.set_test_mode(next_mode)
				get_viewport().set_input_as_handled()
			elif kev.keycode == KEY_TAB:
				_toggle_left_test_panel()
				get_viewport().set_input_as_handled()


func _toggle_left_test_panel() -> void:
	_panel_collapsed = not _panel_collapsed
	if _panel_body != null:
		_panel_body.visible = not _panel_collapsed
	if _toggle_panel_btn != null:
		_toggle_panel_btn.text = "▶ 展開測試面板 [Tab]" if _panel_collapsed else "▼ 收合測試面板 [Tab]"
	if _left_panel_container != null:
		_left_panel_container.offset_bottom = 58.0 if _panel_collapsed else 528.0


func _connect_signals() -> void:
	GameEvents.hero_hp_changed.connect(func(c: float, m: float) -> void: _hp = c; _max_hp = m)
	GameEvents.hero_stamina_changed.connect(func(c: float, m: float) -> void: _stamina = c; _max_stamina = m)
	GameEvents.hero_stun_changed.connect(func(c: float, m: float) -> void: _stun = c; _max_stun = m)
	GameEvents.hero_potion_changed.connect(func(c: int, m: int) -> void: _potions = c; _max_potions = m)
	GameEvents.hero_resonance_changed.connect(func(c: float, m: float) -> void: _resonance = c; _max_resonance = m)
	GameEvents.weapon_switched.connect(func(wid: int, _wname: String) -> void:
		_current_weapon_id = wid
		_update_weapon_slot_highlights()
	)
	GameEvents.mode_changed.connect(func(is_rts: bool, _ts: float) -> void:
		_is_rts_mode = is_rts
		_update_mode_badge()
		if not is_rts and is_instance_valid(_rts_targeting_panel):
			_rts_targeting_panel.visible = false
	)
	GameEvents.rts_resonance_targeting_changed.connect(_on_rts_resonance_targeting_changed)
	GameEvents.battle_started.connect(func(_enemy_total: int) -> void: _banner_panel.visible = false)
	GameEvents.battle_cleared.connect(func() -> void: _banner_panel.visible = false)
	GameEvents.victory_triggered.connect(func() -> void:
		_banner_title.text = "VICTORY"
		_banner_title.modulate = Color(1.0, 0.88, 0.25, 1.0)
		_banner_sub.text = "敵方部隊全滅！點擊左上「一鍵清除」或「一鍵開始」重新開戰"
		_banner_panel.visible = true
	)
	GameEvents.defeat_triggered.connect(func() -> void:
		_banner_title.text = "DEFEAT"
		_banner_title.modulate = Color(1.0, 0.28, 0.28, 1.0)
		_banner_sub.text = "英雄 HP 歸零！點擊左上「一鍵清除」或「一鍵開始」重試"
		_banner_panel.visible = true
	)
	ArenaManager.placement_mode_changed.connect(_on_placement_mode_changed)
	ArenaManager.test_mode_changed.connect(_refresh_test_mode_ui)
	ArenaManager.debug_time_scale_changed.connect(func(_ts: float) -> void: _update_mode_badge())
	ArenaManager.moba_wave_updated.connect(_on_moba_wave_updated)
	ArenaManager.boss_mode_wave_updated.connect(_on_boss_mode_wave_updated)
	ArenaManager.boss_mode_summary_ready.connect(_on_boss_mode_summary_ready)
	ArenaManager.gauntlet_stage_updated.connect(_on_gauntlet_stage_updated)
	ArenaManager.gauntlet_csv_written.connect(_on_gauntlet_csv_written)
	ArenaManager.formation_csv_written.connect(_on_formation_csv_written)


func _sync_from_hero_if_ready() -> void:
	var hero: Node = ArenaManager.hero
	if is_instance_valid(hero):
		_hp = float(hero.get("current_hp"))
		_max_hp = float(hero.get("max_hp"))
		_stamina = float(hero.get("current_stamina"))
		_max_stamina = float(hero.get("max_stamina"))
		_potions = int(hero.get("current_potions"))
		_max_potions = int(hero.get("max_potions"))
		_resonance = float(hero.get("current_resonance"))
		_max_resonance = float(hero.get("max_resonance"))
		_current_weapon_id = int(hero.get("current_weapon_id"))
		var sc: StunComponent = hero.get_node_or_null("StunComponent") as StunComponent
		if sc != null:
			_stun = sc.current_stun
			_max_stun = sc.get_threshold()
		_update_weapon_slot_highlights()


func _process(delta: float) -> void:
	var real_dt: float = clampf(delta / maxf(Engine.time_scale, 0.001), 0.0, 0.05)
	_stun_flash_accum += real_dt
	_refresh_hero_vitals()
	_refresh_weapon_panel()
	_refresh_top_right_and_boss()


func _build_ui() -> void:
	# 跳字與 Shift 輪盤（皆設 MOUSE_FILTER_IGNORE）
	add_child(FloatingTextLayer.new())
	add_child(RadialWeaponWheel.new())

	_build_bottom_left_vitals()
	_build_bottom_center_weapons()
	_build_bottom_rts_targeting_bar()
	_build_top_right_resonance()
	_build_top_center_boss_bar()
	_build_center_banner()
	_build_top_left_sandbox_panel()

	# 獨立可拖曳浮動測試閥／特種兵視窗（預設隱藏，按 F2 或左上鈕開關）
	_debug_window = DebugValveWindow.new()
	_debug_window.visibility_changed.connect(_update_debug_window_btn_text)
	add_child(_debug_window)

	# ESC 暫停選單與設定檔（主音量 / BGM / SFX / 視窗模式 / 一鍵重開競技場）
	_pause_menu = PAUSE_MENU_SCRIPT.new() as Control
	add_child(_pause_menu)


func _make_panel_style(bg: Color, border: Color = Color(0.75, 0.78, 0.85, 0.35), radius: int = 6) -> StyleBoxFlat:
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


func _make_bar(fill_color: Color, bg_color: Color, bar_height: float) -> Array:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(0.0, bar_height)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bar := ProgressBar.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	wrap.add_child(bar)

	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(lbl)

	return [wrap, bar, lbl]


## 1. 左下：HP（紅）、Stamina（綠）、Stun（黃）、C 藥劑槽＋Q/E/R 技能冷卻（RTS 下切為魔法預留）＋Shift 模式指示
func _build_bottom_left_vitals() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 16.0
	panel.offset_top = -196.0
	panel.offset_right = 392.0
	panel.offset_bottom = -14.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.08, 0.11, 0.84)))
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var top_bar_row := HBoxContainer.new()
	top_bar_row.add_theme_constant_override("separation", 6)
	top_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_bar_row)

	var hp_pack: Array = _make_bar(Color(0.86, 0.20, 0.22, 1.0), Color(0.18, 0.08, 0.09, 0.9), 20.0)
	top_bar_row.add_child(hp_pack[0] as Control)
	_hp_bar = hp_pack[1] as ProgressBar
	_hp_text = hp_pack[2] as Label

	_mode_badge_panel = PanelContainer.new()
	_mode_badge_panel.custom_minimum_size = Vector2(124.0, 22.0)
	_mode_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar_row.add_child(_mode_badge_panel)

	var mode_hbox := HBoxContainer.new()
	mode_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_hbox.add_theme_constant_override("separation", 4)
	mode_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_badge_panel.add_child(mode_hbox)

	_mode_badge_icon = _make_icon_rect("res://assets/ui/skills/icon_mode_arpg.png", Vector2(16.0, 16.0))
	mode_hbox.add_child(_mode_badge_icon)

	_mode_badge_label = Label.new()
	_mode_badge_label.text = "[Shift] ARPG 1.0x"
	_mode_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_badge_label.add_theme_font_size_override("font_size", 10)
	_mode_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_hbox.add_child(_mode_badge_label)
	_update_mode_badge()

	var st_pack: Array = _make_bar(Color(0.20, 0.76, 0.36, 1.0), Color(0.08, 0.16, 0.10, 0.9), 16.0)
	vbox.add_child(st_pack[0] as Control)
	_stamina_bar = st_pack[1] as ProgressBar
	_stamina_text = st_pack[2] as Label

	var stun_pack: Array = _make_bar(Color(0.95, 0.78, 0.16, 1.0), Color(0.18, 0.15, 0.07, 0.9), 14.0)
	vbox.add_child(stun_pack[0] as Control)
	_stun_bar = stun_pack[1] as ProgressBar
	_stun_text = stun_pack[2] as Label

	# 下排：C 藥劑槽 + Q / E / R 武器技能冷卻格（RTS 模式下切換為獨立 CD 主動魔法預留格）
	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 6)
	slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(slot_row)

	var c_box := PanelContainer.new()
	c_box.custom_minimum_size = Vector2(92.0, 48.0)
	c_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.24, 0.16, 0.9), Color(0.35, 0.85, 0.50, 0.7), 4))
	slot_row.add_child(c_box)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_box.add_child(cv)

	var c_row := HBoxContainer.new()
	c_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_row.add_theme_constant_override("separation", 3)
	c_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(c_row)

	_potion_icon = _make_icon_rect("res://assets/ui/skills/icon_potion_heal.png", Vector2(20.0, 20.0))
	c_row.add_child(_potion_icon)

	_potion_label = Label.new()
	_potion_label.text = "[C] 藥劑 3/3"
	_potion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_label.add_theme_font_size_override("font_size", 10)
	_potion_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_row.add_child(_potion_label)

	_potion_stiff_bar = ProgressBar.new()
	_potion_stiff_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_potion_stiff_bar.show_percentage = false
	_potion_stiff_bar.max_value = 0.5
	_potion_stiff_bar.value = 0.0
	_potion_stiff_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_potion_stiff_bar)

	_skill_slot_panels.clear()
	_skill_slot_icons.clear()
	_skill_slot_labels.clear()
	var keys: Array[String] = ["Q", "E", "R"]
	for i in range(3):
		var s_box := PanelContainer.new()
		s_box.custom_minimum_size = Vector2(88.0, 48.0)
		s_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.14, 0.19, 0.88), Color(0.55, 0.62, 0.72, 0.55), 4))
		slot_row.add_child(s_box)

		var sh := HBoxContainer.new()
		sh.alignment = BoxContainer.ALIGNMENT_CENTER
		sh.add_theme_constant_override("separation", 3)
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_box.add_child(sh)

		var s_ico := _make_icon_rect("", Vector2(24.0, 24.0))
		sh.add_child(s_ico)

		var sl := Label.new()
		sl.text = "[%s]\n就緒" % keys[i]
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 10)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh.add_child(sl)
		_skill_slot_panels.append(s_box)
		_skill_slot_icons.append(s_ico)
		_skill_slot_labels.append(sl)

	_hero_status_label = Label.new()
	_hero_status_label.add_theme_font_size_override("font_size", 11)
	_hero_status_label.modulate = Color(0.85, 0.92, 1.0, 0.92)
	_hero_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hero_status_label)


## 2. 底部中央：武器專屬狀態 + 0～4 固定橫列
func _build_bottom_rts_targeting_bar() -> void:
	_rts_targeting_panel = PanelContainer.new()
	_rts_targeting_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_rts_targeting_panel.offset_left = -330.0
	_rts_targeting_panel.offset_top = -128.0
	_rts_targeting_panel.offset_right = 330.0
	_rts_targeting_panel.offset_bottom = -92.0
	_rts_targeting_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rts_targeting_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.14, 0.22, 0.92), Color(0.98, 0.84, 0.28, 0.95), 6))
	_rts_targeting_panel.visible = false
	add_child(_rts_targeting_panel)

	_rts_targeting_label = Label.new()
	_rts_targeting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rts_targeting_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rts_targeting_label.add_theme_font_size_override("font_size", 14)
	_rts_targeting_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 1.0))
	_rts_targeting_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rts_targeting_panel.add_child(_rts_targeting_label)


func _on_rts_resonance_targeting_changed(active: bool, info: Dictionary) -> void:
	if not is_instance_valid(_rts_targeting_panel) or not is_instance_valid(_rts_targeting_label):
		return
	_rts_targeting_panel.visible = active
	if not active:
		return
	var skill_name: String = str(info.get("label", ""))
	var stage_txt: String = str(info.get("stage_text", ""))
	var k_ok: String = InputDeviceManager.get_action_hint("rts_confirm")
	var k_cancel: String = InputDeviceManager.get_action_hint("rts_cancel")
	if bool(info.get("is_magic", false)):
		_rts_targeting_label.text = "%s  |  %s  |  [%s]確認  [%s]取消" % [
			skill_name, stage_txt, k_ok, k_cancel
		]
		return
	var alive_n: int = int(info.get("alive_n", 0))
	var bonus_pct: int = mini(maxi(alive_n - 1, 0), 4) * 10
	var bonus_txt: String = "×%d (+%d%%)" % [alive_n, bonus_pct] if bonus_pct > 0 else "×%d (100%%)" % alive_n
	var cost: int = int(info.get("cost", 30))
	_rts_targeting_label.text = "%s  %s  |  耗%d  |  %s  |  [%s]確認  [%s]取消" % [
		skill_name, bonus_txt, cost, stage_txt, k_ok, k_cancel
	]


func _build_bottom_center_weapons() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -280.0
	panel.offset_top = -84.0
	panel.offset_right = 280.0
	panel.offset_bottom = -14.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.08, 0.11, 0.82)))
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	_weapon_status_label = Label.new()
	_weapon_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_status_label.add_theme_font_size_override("font_size", 13)
	_weapon_status_label.modulate = Color(1.0, 0.93, 0.62, 1.0)
	_weapon_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_weapon_status_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(row)

	_weapon_slot_panels.clear()
	var weapon_icon_paths: Array[String] = [
		"res://assets/ui/wheel/icon_weapon_0_katana.png",
		"res://assets/ui/wheel/icon_weapon_1_scepter_shield.png",
		"res://assets/ui/wheel/icon_weapon_2_spear.png",
		"res://assets/ui/wheel/icon_weapon_3_crossbow.png",
		"res://assets/ui/wheel/icon_weapon_4_rapier_buckler.png",
	]
	for i in range(WEAPON_SLOTS.size()):
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(106.0, 28.0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(chip)
		var ch := HBoxContainer.new()
		ch.alignment = BoxContainer.ALIGNMENT_CENTER
		ch.add_theme_constant_override("separation", 4)
		ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(ch)
		if i < weapon_icon_paths.size():
			ch.add_child(_make_icon_rect(weapon_icon_paths[i], Vector2(20.0, 20.0)))
		var lbl := Label.new()
		lbl.text = WEAPON_SLOTS[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ch.add_child(lbl)
		_weapon_slot_panels.append(chip)

	# 長矛專屬：底部中央放大 3 拍華爾滋節拍譜（僅裝備 #2 長矛時顯示）
	_waltz_bar_panel = PanelContainer.new()
	_waltz_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_waltz_bar_panel.offset_left = -225.0
	_waltz_bar_panel.offset_top = -134.0
	_waltz_bar_panel.offset_right = 225.0
	_waltz_bar_panel.offset_bottom = -90.0
	_waltz_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waltz_bar_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.88), Color(0.85, 0.75, 0.35, 0.65), 6))
	_waltz_bar_panel.visible = false
	add_child(_waltz_bar_panel)

	var wrow := HBoxContainer.new()
	wrow.alignment = BoxContainer.ALIGNMENT_CENTER
	wrow.add_theme_constant_override("separation", 10)
	wrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waltz_bar_panel.add_child(wrow)

	_waltz_cell_panels.clear()
	_waltz_cell_icons.clear()
	_waltz_cell_labels.clear()
	for wi in range(3):
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(138.0, 32.0)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrow.add_child(cell)
		var wh := HBoxContainer.new()
		wh.alignment = BoxContainer.ALIGNMENT_CENTER
		wh.add_theme_constant_override("separation", 4)
		wh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(wh)
		var wico := _make_icon_rect("", Vector2(24.0, 24.0))
		wico.texture = _slice_ui_atlas("res://assets/ui/hud/hud_spear_waltz_beats.png", wi, 3)
		wico.visible = wico.texture != null
		if wi == 2:
			var wico_wrap := Control.new()
			wico_wrap.custom_minimum_size = Vector2(26.0, 26.0)
			wico_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wico.set_anchors_preset(Control.PRESET_FULL_RECT)
			wico_wrap.add_child(wico)
			_waltz_beat3_perfect_ring = _make_icon_rect("res://assets/ui/hud/hud_spear_beat3_perfect.png", Vector2(26.0, 26.0))
			_waltz_beat3_perfect_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
			_waltz_beat3_perfect_ring.visible = false
			wico_wrap.add_child(_waltz_beat3_perfect_ring)
			wh.add_child(wico_wrap)
		else:
			wh.add_child(wico)
		var clbl := Label.new()
		clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		clbl.add_theme_font_size_override("font_size", 12)
		clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wh.add_child(clbl)
		_waltz_cell_panels.append(cell)
		_waltz_cell_icons.append(wico)
		_waltz_cell_labels.append(clbl)

	# 十字弓專屬：底部中央三藥瓶（火 / 毒 / 冰）＋選中紫金外框＋彈藥豆＋翻滾強化（僅裝備 #3 十字弓時顯示）
	_vial_bar_panel = PanelContainer.new()
	_vial_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_vial_bar_panel.offset_left = -265.0
	_vial_bar_panel.offset_top = -158.0
	_vial_bar_panel.offset_right = 265.0
	_vial_bar_panel.offset_bottom = -90.0
	_vial_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vial_bar_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.88), Color(0.55, 0.72, 0.90, 0.65), 6))
	_vial_bar_panel.visible = false
	add_child(_vial_bar_panel)

	var xbow_vbox := VBoxContainer.new()
	xbow_vbox.add_theme_constant_override("separation", 4)
	xbow_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vial_bar_panel.add_child(xbow_vbox)

	# 上排：彈藥豆（1×4）＋翻滾強化藍光（1×1）
	var ammo_row := HBoxContainer.new()
	ammo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ammo_row.add_theme_constant_override("separation", 5)
	ammo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xbow_vbox.add_child(ammo_row)

	_xbow_ammo_pips.clear()
	for _ai in range(5):
		var pip := _make_icon_rect("", Vector2(20.0, 20.0))
		ammo_row.add_child(pip)
		_xbow_ammo_pips.append(pip)

	_xbow_ammo_label = Label.new()
	_xbow_ammo_label.text = "貫穿 5/5"
	_xbow_ammo_label.add_theme_font_size_override("font_size", 11)
	_xbow_ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_row.add_child(_xbow_ammo_label)

	_xbow_roll_empower_icon = _make_icon_rect("res://assets/ui/hud/hud_xbow_roll_empower.png", Vector2(22.0, 22.0))
	_xbow_roll_empower_icon.visible = false
	ammo_row.add_child(_xbow_roll_empower_icon)

	# 下排：三藥瓶（火/毒/冰）＋選中紫金外框疊加
	var vrow := HBoxContainer.new()
	vrow.alignment = BoxContainer.ALIGNMENT_CENTER
	vrow.add_theme_constant_override("separation", 10)
	vrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xbow_vbox.add_child(vrow)

	_vial_cell_panels.clear()
	_vial_cell_masks.clear()
	_vial_cell_icons.clear()
	_vial_cell_select_frames.clear()
	_vial_cell_labels.clear()
	# hud_xbow_vials.png 排列順序：0=毒、1=冰、2=火；UI 槽位順序：0=火、1=毒、2=冰
	var vial_atlas_map: Array[int] = [2, 0, 1]
	for j in range(3):
		var vcell := PanelContainer.new()
		vcell.custom_minimum_size = Vector2(152.0, 32.0)
		vcell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vrow.add_child(vcell)

		var holder := Control.new()
		holder.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vcell.add_child(holder)

		var cd_mask := ColorRect.new()
		cd_mask.color = Color(0.04, 0.05, 0.08, 0.74)
		cd_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_mask.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		cd_mask.anchor_right = 0.0
		holder.add_child(cd_mask)

		var vh := HBoxContainer.new()
		vh.set_anchors_preset(Control.PRESET_FULL_RECT)
		vh.alignment = BoxContainer.ALIGNMENT_CENTER
		vh.add_theme_constant_override("separation", 4)
		vh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(vh)

		var vico_wrap := Control.new()
		vico_wrap.custom_minimum_size = Vector2(26.0, 26.0)
		vico_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vico := _make_icon_rect("", Vector2(24.0, 24.0))
		vico.set_anchors_preset(Control.PRESET_FULL_RECT)
		vico.texture = _slice_ui_atlas("res://assets/ui/hud/hud_xbow_vials.png", vial_atlas_map[j], 3)
		vico.visible = vico.texture != null
		vico_wrap.add_child(vico)
		var sel_frame := _make_icon_rect("res://assets/ui/hud/hud_xbow_vial_selected.png", Vector2(26.0, 26.0))
		sel_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		sel_frame.visible = false
		vico_wrap.add_child(sel_frame)
		vh.add_child(vico_wrap)

		var vlbl := Label.new()
		vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vlbl.add_theme_font_size_override("font_size", 12)
		vlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vh.add_child(vlbl)

		_vial_cell_panels.append(vcell)
		_vial_cell_masks.append(cd_mask)
		_vial_cell_icons.append(vico)
		_vial_cell_select_frames.append(sel_frame)
		_vial_cell_labels.append(vlbl)

	_build_extra_weapon_huds()


## 3. 右上：Resonance / 100 測試條與戰場兵力
func _build_top_right_resonance() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -270.0
	panel.offset_top = 14.0
	panel.offset_right = -16.0
	panel.offset_bottom = 96.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.08, 0.11, 0.82)))
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var res_pack: Array = _make_bar(Color(0.24, 0.78, 0.98, 1.0), Color(0.08, 0.14, 0.20, 0.9), 20.0)
	vbox.add_child(res_pack[0] as Control)
	_resonance_bar = res_pack[1] as ProgressBar
	_resonance_text = res_pack[2] as Label

	_arena_count_label = Label.new()
	_arena_count_label.add_theme_font_size_override("font_size", 12)
	_arena_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_arena_count_label)


## 4. 上方中央：首領「腐化守將」專屬血條、暈眩條與狀態條
func _build_top_center_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -220.0
	_boss_panel.offset_top = 14.0
	_boss_panel.offset_right = 220.0
	_boss_panel.offset_bottom = 104.0
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.visible = false
	_boss_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.06, 0.16, 0.88), Color(0.75, 0.35, 0.95, 0.75)))
	add_child(_boss_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_child(vbox)

	_boss_title_label = Label.new()
	_boss_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_title_label.add_theme_font_size_override("font_size", 13)
	_boss_title_label.modulate = Color(0.95, 0.75, 1.0, 1.0)
	_boss_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_boss_title_label)

	var bhp_pack: Array = _make_bar(Color(0.68, 0.16, 0.76, 1.0), Color(0.18, 0.08, 0.22, 0.92), 18.0)
	vbox.add_child(bhp_pack[0] as Control)
	_boss_hp_bar = bhp_pack[1] as ProgressBar
	_boss_hp_bar.set_meta("lbl", bhp_pack[2])

	var bstun_pack: Array = _make_bar(Color(0.95, 0.80, 0.18, 1.0), Color(0.18, 0.15, 0.07, 0.92), 12.0)
	vbox.add_child(bstun_pack[0] as Control)
	_boss_stun_bar = bstun_pack[1] as ProgressBar
	_boss_stun_bar.set_meta("lbl", bstun_pack[2])

	_boss_status_label = Label.new()
	_boss_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_status_label.add_theme_font_size_override("font_size", 11)
	_boss_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_boss_status_label)


## 5. 中央勝負橫幅
func _build_center_banner() -> void:
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_CENTER)
	_banner_panel.offset_left = -260.0
	_banner_panel.offset_top = -70.0
	_banner_panel.offset_right = 260.0
	_banner_panel.offset_bottom = 70.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.visible = false
	_banner_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.06, 0.09, 0.84), Color(0.95, 0.85, 0.45, 0.75), 10))
	add_child(_banner_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_child(vbox)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 48)
	_banner_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner_title.add_theme_constant_override("outline_size", 6)
	_banner_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_size_override("font_size", 13)
	_banner_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_banner_sub)


## 6. 左上可收合戰場測試面板（MOUSE_FILTER_STOP 防滑鼠穿透觸發攻擊）
func _build_top_left_sandbox_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 14.0
	panel.offset_top = 14.0
	panel.offset_right = 338.0
	panel.offset_bottom = 528.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.07, 0.09, 0.12, 0.88), Color(0.75, 0.80, 0.90, 0.45)))
	add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	outer.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(outer)

	_left_panel_container = panel
	_toggle_panel_btn = Button.new()
	_toggle_panel_btn.text = "▶ 展開測試面板 [Tab]" if _panel_collapsed else "▼ 收合測試面板 [Tab]"
	_toggle_panel_btn.focus_mode = Control.FOCUS_NONE
	_toggle_panel_btn.pressed.connect(_toggle_left_test_panel)
	outer.add_child(_toggle_panel_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.visible = not _panel_collapsed
	outer.add_child(scroll)
	_panel_body = scroll
	panel.offset_bottom = 58.0 if _panel_collapsed else 528.0

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	body.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.add_child(body)

	# --- A. 三種測試模式切換（木頭人 / MOBA / 陣列配置）＋ 獨立浮動測試閥視窗開關 ---
	var sec_mode := Label.new()
	sec_mode.text = "【測試模式切換 [F1]（切換自動乾淨重置）】"
	sec_mode.add_theme_font_size_override("font_size", 11)
	sec_mode.modulate = Color(1.0, 0.90, 0.55, 1.0)
	body.add_child(sec_mode)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 4)
	body.add_child(mode_row)

	_mode_buttons.clear()
	var mode_defs: Array[Dictionary] = [
		{"mode": int(ArenaManager.TestMode.GAUNTLET),  "label": "10關闖關"},
		{"mode": int(ArenaManager.TestMode.DUMMY),     "label": "木頭人"},
		{"mode": int(ArenaManager.TestMode.MOBA),      "label": "MOBA"},
		{"mode": int(ArenaManager.TestMode.BOSS),      "label": "首領"},
		{"mode": int(ArenaManager.TestMode.FORMATION), "label": "陣列"},
	]
	for md in mode_defs:
		var m_val: int = int(md["mode"])
		var mbtn := Button.new()
		mbtn.text = str(md["label"])
		mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbtn.focus_mode = Control.FOCUS_NONE
		mbtn.add_theme_font_size_override("font_size", 11)
		mbtn.pressed.connect(func() -> void: ArenaManager.set_test_mode(m_val))
		mode_row.add_child(mbtn)
		_mode_buttons[m_val] = mbtn

	_debug_window_btn = Button.new()
	_debug_window_btn.text = "⚙ 開啟 數值閥 & 特種兵視窗 [F2]"
	_debug_window_btn.focus_mode = Control.FOCUS_NONE
	_debug_window_btn.add_theme_font_size_override("font_size", 11)
	_debug_window_btn.modulate = Color(0.65, 0.94, 1.0, 1.0)
	_debug_window_btn.pressed.connect(func() -> void:
		if _debug_window != null:
			_debug_window.toggle_window()
			_update_debug_window_btn_text()
	)
	body.add_child(_debug_window_btn)

	_csv_log_check = CheckBox.new()
	_csv_log_check.text = "匯出一般戰鬥 CSV 日誌（預設關閉）"
	_csv_log_check.button_pressed = ArenaManager.csv_battle_log_enabled
	_csv_log_check.focus_mode = Control.FOCUS_NONE
	_csv_log_check.mouse_filter = Control.MOUSE_FILTER_STOP
	_csv_log_check.add_theme_font_size_override("font_size", 11)
	_csv_log_check.toggled.connect(func(on: bool) -> void: ArenaManager.set_csv_battle_log_enabled(on))
	body.add_child(_csv_log_check)

	body.add_child(HSeparator.new())

	# --- 模式 1：木頭人模式控制區 ---
	_dummy_section = _build_dummy_mode_section()
	body.add_child(_dummy_section)

	# --- 模式 2：MOBA 模式控制區 ---
	_moba_section = _build_moba_mode_section()
	body.add_child(_moba_section)

	# --- 模式 3：首領模式（WL6）控制區 ---
	_boss_section = _build_boss_mode_section()
	body.add_child(_boss_section)

	# --- 模式 4：Demo 10 關測試闖關模式控制區 ---
	_gauntlet_section = _build_gauntlet_mode_section()
	body.add_child(_gauntlet_section)

	# --- 模式 3：陣列配置模式控制區（保留原有自走棋單點放置 + 12 兵種三列配置） ---
	var formation_box := VBoxContainer.new()
	formation_box.add_theme_constant_override("separation", 6)
	formation_box.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(formation_box)
	_formation_section = formation_box

	# --- B. 自走棋式單點放置模式 ---
	var sec_b := Label.new()
	sec_b.text = "【自走棋單點放置：選兵種 → 點草地生成 1 隻】"
	sec_b.add_theme_font_size_override("font_size", 11)
	sec_b.modulate = Color(0.55, 0.90, 1.0, 1.0)
	formation_box.add_child(sec_b)

	var place_hdr := HBoxContainer.new()
	place_hdr.add_theme_constant_override("separation", 4)
	formation_box.add_child(place_hdr)

	_placement_status_label = Label.new()
	_placement_status_label.text = "放置模式：關閉（正常戰鬥）"
	_placement_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placement_status_label.add_theme_font_size_override("font_size", 11)
	place_hdr.add_child(_placement_status_label)

	var exit_place_btn := Button.new()
	exit_place_btn.text = "退出放置"
	exit_place_btn.focus_mode = Control.FOCUS_NONE
	exit_place_btn.add_theme_font_size_override("font_size", 11)
	exit_place_btn.pressed.connect(func() -> void: ArenaManager.clear_placement_mode())
	place_hdr.add_child(exit_place_btn)

	var place_grid := GridContainer.new()
	place_grid.columns = 3
	place_grid.add_theme_constant_override("h_separation", 4)
	place_grid.add_theme_constant_override("v_separation", 4)
	formation_box.add_child(place_grid)

	_placement_buttons.clear()
	for def in ALL_UNIT_DEFS:
		var uid: String = def["id"] as String
		var btn := Button.new()
		btn.text = def["short"] as String
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		var f: String = def["faction"] as String
		btn.modulate = Color(0.65, 0.88, 1.0, 1.0) if f == "ally" else (Color(0.92, 0.65, 1.0, 1.0) if f == "boss" else Color(1.0, 0.68, 0.68, 1.0))
		btn.pressed.connect(func() -> void:
			if ArenaManager.placement_unit_id == uid:
				ArenaManager.clear_placement_mode()
			else:
				ArenaManager.set_placement_unit(uid)
		)
		place_grid.add_child(btn)
		_placement_buttons[uid] = btn

	formation_box.add_child(HSeparator.new())

	# --- C. 12 兵種三列陣型數量配置 ＋ 一鍵開始／一鍵清除 ---
	var sec_c_row := HBoxContainer.new()
	formation_box.add_child(sec_c_row)
	var sec_c := Label.new()
	sec_c.text = "【三列陣型數量配置 (最小 0)】"
	sec_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_c.add_theme_font_size_override("font_size", 11)
	sec_c.modulate = Color(0.75, 1.0, 0.72, 1.0)
	sec_c_row.add_child(sec_c)

	var zero_btn := Button.new()
	zero_btn.text = "歸零(空場)"
	zero_btn.focus_mode = Control.FOCUS_NONE
	zero_btn.add_theme_font_size_override("font_size", 10)
	zero_btn.pressed.connect(_zero_all_spinboxes)
	sec_c_row.add_child(zero_btn)

	var spin_grid := GridContainer.new()
	spin_grid.columns = 2
	spin_grid.add_theme_constant_override("h_separation", 8)
	spin_grid.add_theme_constant_override("v_separation", 3)
	formation_box.add_child(spin_grid)

	_unit_spinboxes.clear()
	for def in ALL_UNIT_DEFS:
		var uid: String = def["id"] as String
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := Label.new()
		lbl.text = def["short"] as String
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		var f: String = def["faction"] as String
		lbl.modulate = Color(0.65, 0.88, 1.0, 1.0) if f == "ally" else (Color(0.92, 0.65, 1.0, 1.0) if f == "boss" else Color(1.0, 0.68, 0.68, 1.0))
		row.add_child(lbl)

		var sb := SpinBox.new()
		sb.min_value = 0
		sb.max_value = 5 if f == "boss" else 30
		sb.step = 1
		sb.value = int(def["default"])
		sb.custom_minimum_size = Vector2(68.0, 22.0)
		row.add_child(sb)
		spin_grid.add_child(row)
		_unit_spinboxes[uid] = sb

	# --- C-2. 敵方人類軍（反轉陣營，FORM-HUMAN-01）：獨立 key enemy_human_*，摺疊區塊避免擠爆面板 ---
	var eh_toggle := Button.new()
	eh_toggle.text = "▶ 敵方人類軍（反轉陣營）"
	eh_toggle.toggle_mode = true
	eh_toggle.focus_mode = Control.FOCUS_NONE
	eh_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	eh_toggle.add_theme_font_size_override("font_size", 11)
	eh_toggle.modulate = Color(1.0, 0.55, 0.72, 1.0)
	formation_box.add_child(eh_toggle)

	var eh_grid := GridContainer.new()
	eh_grid.columns = 2
	eh_grid.add_theme_constant_override("h_separation", 8)
	eh_grid.add_theme_constant_override("v_separation", 3)
	eh_grid.visible = false
	formation_box.add_child(eh_grid)
	eh_toggle.toggled.connect(func(on: bool) -> void:
		eh_grid.visible = on
		eh_toggle.text = ("▼ " if on else "▶ ") + "敵方人類軍（反轉陣營）"
	)
	_enemy_human_toggle = eh_toggle

	for def in ENEMY_HUMAN_UNIT_DEFS:
		var eh_uid: String = def["id"] as String
		var eh_row := HBoxContainer.new()
		eh_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var eh_lbl := Label.new()
		eh_lbl.text = def["short"] as String
		eh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eh_lbl.add_theme_font_size_override("font_size", 11)
		eh_lbl.modulate = Color(1.0, 0.55, 0.72, 1.0)
		eh_row.add_child(eh_lbl)

		var eh_sb := SpinBox.new()
		eh_sb.min_value = 0
		eh_sb.max_value = 30
		eh_sb.step = 1
		eh_sb.value = int(def["default"])
		eh_sb.custom_minimum_size = Vector2(68.0, 22.0)
		eh_row.add_child(eh_sb)
		eh_grid.add_child(eh_row)
		_unit_spinboxes[eh_uid] = eh_sb

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	formation_box.add_child(action_row)

	var start_btn := Button.new()
	start_btn.text = "一鍵開始"
	start_btn.focus_mode = Control.FOCUS_NONE
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.modulate = Color(0.55, 1.0, 0.62, 1.0)
	start_btn.pressed.connect(_on_start_battle_pressed)
	action_row.add_child(start_btn)

	var clear_btn := Button.new()
	clear_btn.text = "一鍵清除"
	clear_btn.focus_mode = Control.FOCUS_NONE
	clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_btn.modulate = Color(1.0, 0.58, 0.58, 1.0)
	clear_btn.pressed.connect(func() -> void:
		ArenaManager.clear_placement_mode()
		ArenaManager.clear_arena()
	)
	action_row.add_child(clear_btn)

	# FORM-LOG-01：陣列模式遙測 CSV 輸出路徑（預設寫出，不受「匯出一般戰鬥 CSV 日誌」開關影響）
	var fl_csv_label := Label.new()
	fl_csv_label.text = "遙測 CSV: user://arena_logs/formation_*.csv（結算或清除後自動寫出）"
	fl_csv_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fl_csv_label.add_theme_font_size_override("font_size", 10)
	fl_csv_label.modulate = Color(0.85, 0.85, 0.7, 1.0)
	formation_box.add_child(fl_csv_label)
	_formation_csv_label = fl_csv_label


func _build_dummy_mode_section() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_STOP

	var hdr := Label.new()
	hdr.text = "【木頭人練招模式】"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.modulate = Color(0.95, 0.85, 0.45, 1.0)
	box.add_child(hdr)

	var desc := Label.new()
	desc.text = "敵方原地站樁不移動、不反擊；HP 歸零或 3.5s 未受擊自動回滿，方便測連招、疊層與 AOE。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 10)
	desc.modulate = Color(0.82, 0.88, 0.94, 0.92)
	box.add_child(desc)

	_dummy_passive_chk = CheckBox.new()
	_dummy_passive_chk.text = "敵方原地站樁（取消勾選改為會攻擊，測招架）"
	_dummy_passive_chk.button_pressed = ArenaManager.dummy_passive_enabled
	_dummy_passive_chk.focus_mode = Control.FOCUS_NONE
	_dummy_passive_chk.add_theme_font_size_override("font_size", 11)
	_dummy_passive_chk.toggled.connect(func(p: bool) -> void: ArenaManager.set_dummy_passive(p))
	box.add_child(_dummy_passive_chk)

	_dummy_inf_stam_chk = CheckBox.new()
	_dummy_inf_stam_chk.text = "無限耐力"
	_dummy_inf_stam_chk.focus_mode = Control.FOCUS_NONE
	_dummy_inf_stam_chk.add_theme_font_size_override("font_size", 11)
	_dummy_inf_stam_chk.toggled.connect(func(p: bool) -> void:
		if is_instance_valid(ArenaManager.hero):
			ArenaManager.hero.set("debug_infinite_stamina", p)
	)
	box.add_child(_dummy_inf_stam_chk)

	_dummy_no_cd_chk = CheckBox.new()
	_dummy_no_cd_chk.text = "技能無冷卻 (0 CD)"
	_dummy_no_cd_chk.focus_mode = Control.FOCUS_NONE
	_dummy_no_cd_chk.add_theme_font_size_override("font_size", 11)
	_dummy_no_cd_chk.toggled.connect(func(p: bool) -> void:
		if is_instance_valid(ArenaManager.hero):
			ArenaManager.hero.set("debug_no_cooldown", p)
	)
	box.add_child(_dummy_no_cd_chk)

	var fill_btn := Button.new()
	fill_btn.text = "一鍵滿武器資源 ＋ 滿共鳴"
	fill_btn.focus_mode = Control.FOCUS_NONE
	fill_btn.add_theme_font_size_override("font_size", 11)
	fill_btn.modulate = Color(1.0, 0.90, 0.45, 1.0)
	fill_btn.pressed.connect(func() -> void:
		var hero: Node = ArenaManager.hero
		if is_instance_valid(hero):
			hero.set("current_resonance", float(hero.get("max_resonance")))
			GameEvents.hero_resonance_changed.emit(float(hero.get("current_resonance")), float(hero.get("max_resonance")))
			var aw: Variant = hero.get("active_weapon")
			if aw != null and is_instance_valid(aw) and aw.has_method("fill_weapon_resource"):
				aw.call("fill_weapon_resource")
	)
	box.add_child(fill_btn)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 4)
	box.add_child(add_row)

	var add_boss := Button.new()
	add_boss.text = "+首領木樁"
	add_boss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_boss.focus_mode = Control.FOCUS_NONE
	add_boss.add_theme_font_size_override("font_size", 10)
	add_boss.pressed.connect(func() -> void: ArenaManager.spawn_dummy_unit_near_hero("boss_warden", 1))
	add_row.add_child(add_boss)

	var add_mobs := Button.new()
	add_mobs.text = "+村民×3"
	add_mobs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_mobs.focus_mode = Control.FOCUS_NONE
	add_mobs.add_theme_font_size_override("font_size", 10)
	add_mobs.pressed.connect(func() -> void: ArenaManager.spawn_dummy_unit_near_hero("enemy_villager", 3))
	add_row.add_child(add_mobs)

	var add_shield := Button.new()
	add_shield.text = "+盾兵木樁"
	add_shield.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_shield.focus_mode = Control.FOCUS_NONE
	add_shield.add_theme_font_size_override("font_size", 10)
	add_shield.pressed.connect(func() -> void: ArenaManager.spawn_dummy_unit_near_hero("enemy_shield", 1))
	add_row.add_child(add_shield)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 6)
	box.add_child(reset_row)

	var reset_dummy_btn := Button.new()
	reset_dummy_btn.text = "重置木樁配置"
	reset_dummy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_dummy_btn.focus_mode = Control.FOCUS_NONE
	reset_dummy_btn.modulate = Color(0.60, 0.95, 0.65, 1.0)
	reset_dummy_btn.pressed.connect(func() -> void: ArenaManager.clear_units_and_reset_waves())
	reset_row.add_child(reset_dummy_btn)

	var clear_dummy_btn := Button.new()
	clear_dummy_btn.text = "一鍵清除"
	clear_dummy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_dummy_btn.focus_mode = Control.FOCUS_NONE
	clear_dummy_btn.modulate = Color(1.0, 0.58, 0.58, 1.0)
	clear_dummy_btn.pressed.connect(func() -> void: ArenaManager.clear_arena())
	reset_row.add_child(clear_dummy_btn)

	return box


func _build_moba_mode_section() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_STOP

	var hdr := Label.new()
	hdr.text = "【MOBA 自動出兵模式】"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.modulate = Color(0.55, 0.94, 1.0, 1.0)
	box.add_child(hdr)

	var rule_lbl := Label.new()
	rule_lbl.text = "每 20.0s（隨時間閥）自動推進：\n・我方：5 長槍兵 + 1 弓箭手\n・敵方：8 腐化村民 + 1 腐化植物\n・雙方常規兵上限各 50 隻（F2 特種兵空投不計入上限）"
	rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule_lbl.add_theme_font_size_override("font_size", 10)
	rule_lbl.modulate = Color(0.84, 0.90, 0.96, 0.94)
	box.add_child(rule_lbl)

	_moba_wave_label = Label.new()
	_moba_wave_label.text = "第 0 波  |  下波倒數：20.0s"
	_moba_wave_label.add_theme_font_size_override("font_size", 12)
	_moba_wave_label.modulate = Color(1.0, 0.92, 0.52, 1.0)
	box.add_child(_moba_wave_label)

	_moba_cap_label = Label.new()
	_moba_cap_label.text = "我方 0/50 (+特種0)  vs  敵方 0/50 (+特種0)"
	_moba_cap_label.add_theme_font_size_override("font_size", 11)
	_moba_cap_label.modulate = Color(0.75, 0.96, 0.80, 1.0)
	box.add_child(_moba_cap_label)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	box.add_child(row1)

	_moba_pause_btn = Button.new()
	_moba_pause_btn.text = "暫停出兵"
	_moba_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_moba_pause_btn.focus_mode = Control.FOCUS_NONE
	_moba_pause_btn.pressed.connect(func() -> void:
		ArenaManager.set_moba_paused(not ArenaManager.moba_paused)
		_moba_pause_btn.text = "繼續出兵" if ArenaManager.moba_paused else "暫停出兵"
	)
	row1.add_child(_moba_pause_btn)

	var next_wave_btn := Button.new()
	next_wave_btn.text = "立即出一波"
	next_wave_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_wave_btn.focus_mode = Control.FOCUS_NONE
	next_wave_btn.modulate = Color(0.60, 0.92, 1.0, 1.0)
	next_wave_btn.pressed.connect(func() -> void: ArenaManager.force_next_moba_wave())
	row1.add_child(next_wave_btn)

	var reset_wave_btn := Button.new()
	reset_wave_btn.text = "一鍵清場／重置波次"
	reset_wave_btn.focus_mode = Control.FOCUS_NONE
	reset_wave_btn.modulate = Color(1.0, 0.62, 0.55, 1.0)
	reset_wave_btn.pressed.connect(func() -> void: ArenaManager.clear_units_and_reset_waves())
	box.add_child(reset_wave_btn)

	return box


func _build_boss_mode_section() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_STOP

	var hdr := Label.new()
	hdr.text = "【首領模式（WL6：僅我方定時刷兵）】"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.modulate = Color(1.0, 0.72, 0.45, 1.0)
	box.add_child(hdr)

	_boss_wave_label = Label.new()
	_boss_wave_label.text = "第 0 波  |  下波倒數：25.0s"
	_boss_wave_label.add_theme_font_size_override("font_size", 12)
	_boss_wave_label.modulate = Color(1.0, 0.92, 0.52, 1.0)
	box.add_child(_boss_wave_label)

	_boss_cap_label = Label.new()
	_boss_cap_label.text = "我方存活：0 / 10  |  場景：S4"
	_boss_cap_label.add_theme_font_size_override("font_size", 11)
	_boss_cap_label.modulate = Color(0.75, 0.96, 0.80, 1.0)
	box.add_child(_boss_cap_label)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	box.add_child(row1)

	_boss_pause_btn = Button.new()
	_boss_pause_btn.text = "暫停刷兵"
	_boss_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_pause_btn.focus_mode = Control.FOCUS_NONE
	_boss_pause_btn.pressed.connect(func() -> void:
		ArenaManager.set_boss_mode_paused(not ArenaManager.boss_mode_paused)
		_boss_pause_btn.text = "繼續刷兵" if ArenaManager.boss_mode_paused else "暫停刷兵"
	)
	row1.add_child(_boss_pause_btn)

	var restart_btn := Button.new()
	restart_btn.text = "重開本場"
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.modulate = Color(0.65, 0.92, 1.0, 1.0)
	restart_btn.pressed.connect(func() -> void: ArenaManager.set_test_mode(ArenaManager.TestMode.BOSS))
	row1.add_child(restart_btn)

	_boss_summary_label = Label.new()
	_boss_summary_label.text = "（結束後自動輸出 CSV 至 user://boss_mode_logs/ 並顯示摘要）"
	_boss_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_boss_summary_label.add_theme_font_size_override("font_size", 10)
	_boss_summary_label.modulate = Color(0.84, 0.92, 1.0, 0.92)
	box.add_child(_boss_summary_label)

	return box


func _build_gauntlet_mode_section() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_STOP

	var hdr := Label.new()
	hdr.text = "【Demo 10 關測試闖關＋CSV Telemetry v1.1】"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.modulate = Color(1.0, 0.86, 0.36, 1.0)
	box.add_child(hdr)

	var stage_row := HBoxContainer.new()
	stage_row.add_theme_constant_override("separation", 4)
	box.add_child(stage_row)

	_gauntlet_stage_opt = OptionButton.new()
	_gauntlet_stage_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauntlet_stage_opt.focus_mode = Control.FOCUS_NONE
	_gauntlet_stage_opt.add_theme_font_size_override("font_size", 11)
	for st_def in ArenaManager.GAUNTLET_STAGES:
		_gauntlet_stage_opt.add_item(str(st_def["title"]), int(st_def["stage"]))
	_gauntlet_stage_opt.item_selected.connect(func(idx: int) -> void:
		var st_num: int = _gauntlet_stage_opt.get_item_id(idx)
		_sync_gauntlet_lineup_spinboxes_from_stage(st_num)
		ArenaManager.start_gauntlet_stage(st_num, {}, false)
	)
	stage_row.add_child(_gauntlet_stage_opt)

	var retry_btn := Button.new()
	retry_btn.text = "重試本關"
	retry_btn.focus_mode = Control.FOCUS_NONE
	retry_btn.add_theme_font_size_override("font_size", 11)
	retry_btn.modulate = Color(0.60, 0.95, 0.72, 1.0)
	retry_btn.pressed.connect(func() -> void: ArenaManager.retry_gauntlet_stage())
	stage_row.add_child(retry_btn)

	_gauntlet_status_label = Label.new()
	_gauntlet_status_label.text = "第 1 關｜等待開始"
	_gauntlet_status_label.add_theme_font_size_override("font_size", 11)
	_gauntlet_status_label.modulate = Color(0.75, 0.96, 1.0, 1.0)
	box.add_child(_gauntlet_status_label)

	var dbg_row := HBoxContainer.new()
	dbg_row.add_theme_constant_override("separation", 6)
	box.add_child(dbg_row)

	_gauntlet_ignore_death_chk = CheckBox.new()
	_gauntlet_ignore_death_chk.text = "主角陣亡不判負"
	_gauntlet_ignore_death_chk.focus_mode = Control.FOCUS_NONE
	_gauntlet_ignore_death_chk.button_pressed = ArenaManager.ignore_hero_death
	_gauntlet_ignore_death_chk.add_theme_font_size_override("font_size", 10)
	_gauntlet_ignore_death_chk.toggled.connect(func(on: bool) -> void: ArenaManager.set_ignore_hero_death(on))
	dbg_row.add_child(_gauntlet_ignore_death_chk)

	var p2_lbl := Label.new()
	p2_lbl.text = "P2延遲(s):"
	p2_lbl.add_theme_font_size_override("font_size", 10)
	dbg_row.add_child(p2_lbl)

	_gauntlet_p2_delay_sb = SpinBox.new()
	_gauntlet_p2_delay_sb.min_value = 0.0
	_gauntlet_p2_delay_sb.max_value = 20.0
	_gauntlet_p2_delay_sb.step = 0.5
	_gauntlet_p2_delay_sb.value = ArenaManager.p2_reinforce_delay_sec
	_gauntlet_p2_delay_sb.custom_minimum_size = Vector2(62.0, 22.0)
	_gauntlet_p2_delay_sb.value_changed.connect(func(v: float) -> void: ArenaManager.set_p2_reinforce_delay(v))
	dbg_row.add_child(_gauntlet_p2_delay_sb)

	_gauntlet_points_label = Label.new()
	_gauntlet_points_label.text = "我方陣容微調（槍/弓 1點、特種 3點）｜0 點"
	_gauntlet_points_label.add_theme_font_size_override("font_size", 10)
	_gauntlet_points_label.modulate = Color(0.92, 0.90, 0.72, 1.0)
	box.add_child(_gauntlet_points_label)

	var g_grid := GridContainer.new()
	g_grid.columns = 3
	g_grid.add_theme_constant_override("h_separation", 4)
	g_grid.add_theme_constant_override("v_separation", 2)
	box.add_child(g_grid)

	_gauntlet_ally_sbs.clear()
	var g_units: Array[Array] = [
		["ally_spearman", "槍(1)"], ["ally_archer", "弓(1)"], ["ally_shield", "盾(3)"],
		["ally_cavalry", "騎(3)"], ["ally_assassin", "刺(3)"], ["ally_holy_mage", "法(3)"],
	]
	for pair in g_units:
		var uid: String = str(pair[0])
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = str(pair[1])
		l.add_theme_font_size_override("font_size", 10)
		h.add_child(l)
		var sb := SpinBox.new()
		sb.min_value = 0
		sb.max_value = 15
		sb.step = 1
		sb.custom_minimum_size = Vector2(52.0, 20.0)
		sb.value_changed.connect(func(_v: float) -> void: _update_gauntlet_points_label())
		h.add_child(sb)
		g_grid.add_child(h)
		_gauntlet_ally_sbs[uid] = sb

	var apply_row := HBoxContainer.new()
	apply_row.add_theme_constant_override("separation", 6)
	box.add_child(apply_row)

	var apply_btn := Button.new()
	apply_btn.text = "套用自訂陣容開戰"
	apply_btn.focus_mode = Control.FOCUS_NONE
	apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_btn.add_theme_font_size_override("font_size", 10)
	apply_btn.pressed.connect(func() -> void:
		var custom: Dictionary = _collect_gauntlet_spinboxes()
		ArenaManager.set_gauntlet_custom_ally_counts(custom)
		ArenaManager.start_gauntlet_stage(ArenaManager.current_gauntlet_stage, custom, true)
	)
	apply_row.add_child(apply_btn)

	var def_btn := Button.new()
	def_btn.text = "還原預設"
	def_btn.focus_mode = Control.FOCUS_NONE
	def_btn.add_theme_font_size_override("font_size", 10)
	def_btn.pressed.connect(func() -> void:
		ArenaManager.reset_gauntlet_default_lineup()
		_sync_gauntlet_lineup_spinboxes_from_stage(ArenaManager.current_gauntlet_stage)
		ArenaManager.start_gauntlet_stage(ArenaManager.current_gauntlet_stage, {}, false)
	)
	apply_row.add_child(def_btn)

	_gauntlet_csv_label = Label.new()
	_gauntlet_csv_label.text = "CSV: user://arena_logs/（結算後自動寫出）"
	_gauntlet_csv_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gauntlet_csv_label.add_theme_font_size_override("font_size", 9)
	_gauntlet_csv_label.modulate = Color(0.75, 0.85, 0.92, 0.88)
	box.add_child(_gauntlet_csv_label)

	_sync_gauntlet_lineup_spinboxes_from_stage(1)
	return box


func _collect_gauntlet_spinboxes() -> Dictionary:
	var out: Dictionary = {}
	for uid in _gauntlet_ally_sbs.keys():
		var sb: SpinBox = _gauntlet_ally_sbs[uid] as SpinBox
		var n: int = int(sb.value)
		if n > 0:
			out[uid] = n
	return out


func _sync_gauntlet_lineup_spinboxes_from_stage(stage_num: int) -> void:
	var def_ally: Dictionary = ArenaManager.get_gauntlet_stage_def(stage_num).get("ally", {}) as Dictionary
	for uid in _gauntlet_ally_sbs.keys():
		var sb: SpinBox = _gauntlet_ally_sbs[uid] as SpinBox
		sb.set_value_no_signal(float(int(def_ally.get(uid, 0))))
	_update_gauntlet_points_label()


func _update_gauntlet_points_label() -> void:
	if _gauntlet_points_label == null:
		return
	var cur: Dictionary = _collect_gauntlet_spinboxes()
	var pts: int = ArenaManager.compute_gauntlet_points(cur)
	_gauntlet_points_label.text = "我方陣容微調（槍/弓 1點、特種 3點）｜目前 %d 點" % pts


func _on_gauntlet_stage_updated(stage_num: int, status_text: String) -> void:
	if _gauntlet_stage_opt != null and _gauntlet_stage_opt.selected != stage_num - 1:
		_gauntlet_stage_opt.select(clampi(stage_num - 1, 0, _gauntlet_stage_opt.item_count - 1))
	if _gauntlet_status_label != null:
		_gauntlet_status_label.text = status_text


func _on_formation_csv_written(csv_path: String) -> void:
	if _formation_csv_label != null:
		_formation_csv_label.text = "遙測 CSV 已寫出: %s" % csv_path


func _on_gauntlet_csv_written(csv_path: String) -> void:
	if _gauntlet_csv_label != null:
		_gauntlet_csv_label.text = "CSV 已寫出: %s" % csv_path


func _refresh_test_mode_ui(mode: int) -> void:
	if _dummy_section != null:
		_dummy_section.visible = (mode == int(ArenaManager.TestMode.DUMMY))
	if _moba_section != null:
		_moba_section.visible = (mode == int(ArenaManager.TestMode.MOBA))
	if _boss_section != null:
		_boss_section.visible = (mode == int(ArenaManager.TestMode.BOSS))
	if _gauntlet_section != null:
		_gauntlet_section.visible = (mode == int(ArenaManager.TestMode.GAUNTLET))
	if _formation_section != null:
		_formation_section.visible = (mode == int(ArenaManager.TestMode.FORMATION))
	for m_key in _mode_buttons.keys():
		var btn: Button = _mode_buttons[m_key] as Button
		if int(m_key) == mode:
			btn.modulate = Color(1.0, 0.90, 0.38, 1.0)
		else:
			btn.modulate = Color(0.75, 0.80, 0.88, 0.82)
	if _moba_pause_btn != null:
		_moba_pause_btn.text = "繼續出兵" if ArenaManager.moba_paused else "暫停出兵"
	if _dummy_inf_stam_chk != null and is_instance_valid(ArenaManager.hero):
		_dummy_inf_stam_chk.set_pressed_no_signal(ArenaManager.hero.get("debug_infinite_stamina") == true)
	if _dummy_no_cd_chk != null and is_instance_valid(ArenaManager.hero):
		_dummy_no_cd_chk.set_pressed_no_signal(ArenaManager.hero.get("debug_no_cooldown") == true)


func _on_moba_wave_updated(wave_num: int, countdown: float, ally_reg: int, ally_spec: int, enemy_reg: int, enemy_spec: int) -> void:
	if _moba_wave_label != null:
		var pause_tag: String = " [已暫停]" if ArenaManager.moba_paused else ""
		_moba_wave_label.text = "第 %d 波  |  下波倒數：%.1fs%s" % [wave_num, countdown, pause_tag]
	if _moba_cap_label != null:
		var cap: int = ArenaManager.max_moba_units_per_team
		_moba_cap_label.text = "我方 %d/%d (+特種%d)  vs  敵方 %d/%d (+特種%d)" % [ally_reg, cap, ally_spec, enemy_reg, cap, enemy_spec]


func _on_boss_mode_wave_updated(wave_num: int, countdown: float, ally_alive: int, alive_cap: int) -> void:
	if _boss_wave_label != null:
		var pause_tag: String = " [已暫停]" if ArenaManager.boss_mode_paused else ""
		var cd_txt: String = "不刷新" if countdown < 0.0 else ("%.1fs" % countdown)
		_boss_wave_label.text = "第 %d 波  |  下波倒數：%s%s" % [wave_num, cd_txt, pause_tag]
	if _boss_cap_label != null:
		_boss_cap_label.text = "我方存活：%d / %d  |  場景：%s" % [ally_alive, alive_cap, ArenaManager.current_boss_scenario]
	if _boss_pause_btn != null:
		_boss_pause_btn.text = "繼續刷兵" if ArenaManager.boss_mode_paused else "暫停刷兵"


func _on_boss_mode_summary_ready(summary_text: String, csv_path: String) -> void:
	if _boss_summary_label != null:
		_boss_summary_label.text = "%s\nCSV: %s" % [summary_text, csv_path]


func _update_debug_window_btn_text() -> void:
	if _debug_window_btn == null or _debug_window == null:
		return
	_debug_window_btn.text = "⚙ 關閉 數值閥 & 特種兵視窗 [F2]" if _debug_window.visible else "⚙ 開啟 數值閥 & 特種兵視窗 [F2]"


func _zero_all_spinboxes() -> void:
	for uid in _unit_spinboxes.keys():
		(_unit_spinboxes[uid] as SpinBox).value = 0


func _on_start_battle_pressed() -> void:
	ArenaManager.clear_placement_mode()
	var allies: Dictionary = {}
	var enemies: Dictionary = {}
	for def in ALL_UNIT_DEFS:
		var uid: String = def["id"] as String
		var cnt: int = int((_unit_spinboxes[uid] as SpinBox).value)
		if cnt <= 0:
			continue
		if (def["faction"] as String) == "ally":
			allies[uid] = cnt
		else:
			enemies[uid] = cnt
	for def in ENEMY_HUMAN_UNIT_DEFS:
		var eh_uid: String = def["id"] as String
		var eh_cnt: int = int((_unit_spinboxes[eh_uid] as SpinBox).value)
		if eh_cnt > 0:
			enemies[eh_uid] = eh_cnt
	ArenaManager.start_battle(allies, enemies)


func _on_placement_mode_changed(unit_id: String) -> void:
	if unit_id.is_empty():
		_placement_status_label.text = "放置模式：關閉（正常戰鬥）"
		_placement_status_label.modulate = Color(0.85, 0.88, 0.92, 1.0)
	else:
		var ud: UnitData = ArenaManager.get_unit_data(unit_id)
		var uname: String = ud.display_name if ud != null else unit_id
		_placement_status_label.text = "放置中：【%s】左鍵點草地 / 右鍵退出" % uname
		_placement_status_label.modulate = Color(1.0, 0.90, 0.35, 1.0)

	for uid in _placement_buttons.keys():
		var btn: Button = _placement_buttons[uid] as Button
		btn.text = ("▶ " + _get_short_name(uid)) if uid == unit_id else _get_short_name(uid)


func _get_short_name(uid: String) -> String:
	for def in ALL_UNIT_DEFS:
		if (def["id"] as String) == uid:
			return def["short"] as String
	return uid


func _update_weapon_slot_highlights() -> void:
	for i in range(_weapon_slot_panels.size()):
		var chip: PanelContainer = _weapon_slot_panels[i]
		if i == _current_weapon_id:
			chip.add_theme_stylebox_override("panel", _make_panel_style(Color(0.28, 0.22, 0.08, 0.95), Color(1.0, 0.85, 0.28, 1.0), 4))
		else:
			chip.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.11, 0.14, 0.78), Color(0.45, 0.48, 0.55, 0.35), 4))


func _refresh_hero_vitals() -> void:
	var hero: Node = ArenaManager.hero
	var shield_hp: float = float(hero.get("absorb_shield")) if is_instance_valid(hero) else 0.0
	_hp_bar.max_value = maxf(1.0, _max_hp)
	_hp_bar.value = _hp
	if shield_hp > 0.5:
		_hp_text.text = "主角 HP  %.0f / %.0f  (+%.0f 護盾)" % [_hp, _max_hp, shield_hp]
	else:
		_hp_text.text = "主角 HP  %.0f / %.0f" % [_hp, _max_hp]

	_stamina_bar.max_value = maxf(1.0, _max_stamina)
	_stamina_bar.value = _stamina
	_stamina_text.text = "STAMINA  %.0f / %.0f" % [_stamina, _max_stamina]

	_stun_bar.max_value = maxf(1.0, _max_stun)
	_stun_bar.value = _stun
	_stun_text.text = "STUN  %.0f / %.0f" % [_stun, _max_stun]

	var is_stunned: bool = false
	var stiff_val: float = 0.0
	var status_str: String = "無"
	if is_instance_valid(hero):
		stiff_val = float(hero.get("potion_stiff_timer"))
		var sm: StatusManager = hero.get_node_or_null("StatusManager") as StatusManager
		if sm != null:
			is_stunned = sm.has_status("stun")
			var s: String = sm.get_active_status_summary()
			status_str = "無" if s == "None" else s

	var k_c: String = InputDeviceManager.get_action_hint("support_action")
	var k_f: String = InputDeviceManager.get_action_hint("switch_wheel")
	var k_ok: String = InputDeviceManager.get_action_hint("rts_confirm")
	_stun_bar.modulate = Color(1.4, 1.2, 0.5, 1.0) if (is_stunned and fmod(_stun_flash_accum, 0.24) < 0.12) else Color.WHITE
	_potion_label.text = "[%s] 命令轉盤" % k_c if _is_rts_mode else "[%s] 藥劑 %d/%d" % [k_c, _potions, _max_potions]
	_potion_stiff_bar.value = 0.0 if _is_rts_mode else stiff_val
	_refresh_skill_slots(hero)
	if _is_rts_mode:
		_hero_status_label.text = "RTS: [%s]集火/拆石 | [%s]共鳴 | [%s]命令" % [k_ok, k_f, k_c]
	else:
		_hero_status_label.text = "狀態: %s  |  [%s]切武器" % [status_str, k_f]
	_update_mode_badge()


func _update_mode_badge() -> void:
	if _mode_badge_panel == null or _mode_badge_label == null:
		return
	var k_rts: String = InputDeviceManager.get_action_hint("toggle_rts")
	var dev_tag: String = " [手把]" if InputDeviceManager.is_gamepad else ""
	if _is_rts_mode:
		if _mode_badge_icon != null:
			_mode_badge_icon.texture = _load_ui_tex("res://assets/ui/skills/icon_mode_rts.png")
		_mode_badge_label.text = "[%s] RTS 0.1x%s" % [k_rts, dev_tag]
		_mode_badge_label.modulate = Color(0.55, 0.96, 1.0, 1.0)
		var sb := _make_panel_style(Color(0.08, 0.22, 0.28, 0.95), Color(0.35, 0.90, 1.0, 0.95), 4)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		_mode_badge_panel.add_theme_stylebox_override("panel", sb)
	else:
		if _mode_badge_icon != null:
			_mode_badge_icon.texture = _load_ui_tex("res://assets/ui/skills/icon_mode_arpg.png")
		var arpg_pct: int = int(round(ArenaManager.debug_time_scale * 20.0)) * 5
		_mode_badge_label.text = "[%s] ARPG %.2fx%s" % [k_rts, float(arpg_pct) / 100.0, dev_tag]
		_mode_badge_label.modulate = Color(1.0, 0.90, 0.55, 1.0)
		var sb := _make_panel_style(Color(0.22, 0.16, 0.08, 0.90), Color(0.95, 0.78, 0.30, 0.80), 4)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		_mode_badge_panel.add_theme_stylebox_override("panel", sb)


func _load_ui_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _ui_tex_cache.has(path):
		return _ui_tex_cache[path] as Texture2D
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_ui_tex_cache[path] = tex
	return tex


func _slice_ui_atlas(path: String, index: int, count: int) -> AtlasTexture:
	var key: String = "%s#%d/%d" % [path, index, count]
	if _ui_tex_cache.has(key):
		return _ui_tex_cache[key] as AtlasTexture
	var tex: Texture2D = _load_ui_tex(path)
	if tex == null or count <= 0:
		return null
	var fw: float = float(tex.get_width()) / float(count)
	var fh: float = float(tex.get_height())
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(fw * float(index), 0.0, fw, fh)
	_ui_tex_cache[key] = at
	return at


func _slice_ui_atlas_v(path: String, row: int, rows: int) -> AtlasTexture:
	var key: String = "%s#v%d/%d" % [path, row, rows]
	if _ui_tex_cache.has(key):
		return _ui_tex_cache[key] as AtlasTexture
	var tex: Texture2D = _load_ui_tex(path)
	if tex == null or rows <= 0:
		return null
	var fw: float = float(tex.get_width())
	var fh: float = float(tex.get_height()) / float(rows)
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0.0, fh * float(row), fw, fh)
	_ui_tex_cache[key] = at
	return at


func _build_extra_weapon_huds() -> void:
	# 1. 武士刀專屬 HUD（#0：3 格氣刃槽 1×3 ＋ 3 顆劍切充能豆 1×2）
	_katana_hud_panel = PanelContainer.new()
	_katana_hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_katana_hud_panel.offset_left = -225.0
	_katana_hud_panel.offset_top = -134.0
	_katana_hud_panel.offset_right = 225.0
	_katana_hud_panel.offset_bottom = -90.0
	_katana_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_katana_hud_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.06, 0.08, 0.88), Color(0.95, 0.42, 0.28, 0.72), 6))
	_katana_hud_panel.visible = false
	add_child(_katana_hud_panel)

	var kh := HBoxContainer.new()
	kh.alignment = BoxContainer.ALIGNMENT_CENTER
	kh.add_theme_constant_override("separation", 8)
	kh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_katana_hud_panel.add_child(kh)

	_katana_qi_icons.clear()
	for _i in range(3):
		var qico := _make_icon_rect("", Vector2(28.0, 28.0))
		kh.add_child(qico)
		_katana_qi_icons.append(qico)

	var ksep := VSeparator.new()
	ksep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kh.add_child(ksep)

	_katana_charge_icons.clear()
	for _j in range(3):
		var cico := _make_icon_rect("", Vector2(24.0, 24.0))
		kh.add_child(cico)
		_katana_charge_icons.append(cico)

	_katana_hud_label = Label.new()
	_katana_hud_label.text = "氣刃 0/3 | 劍切 3/3"
	_katana_hud_label.add_theme_font_size_override("font_size", 11)
	_katana_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kh.add_child(_katana_hud_label)

	# 2. 權杖+盾專屬 HUD（#1：聖能條 1×2 上下雙條 ＋ 化身翼框 1×1 ＋ 雙隨從圖示 1×2）
	_scepter_hud_panel = PanelContainer.new()
	_scepter_hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_scepter_hud_panel.offset_left = -245.0
	_scepter_hud_panel.offset_top = -140.0
	_scepter_hud_panel.offset_right = 245.0
	_scepter_hud_panel.offset_bottom = -90.0
	_scepter_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scepter_hud_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.09, 0.12, 0.88), Color(1.0, 0.86, 0.34, 0.72), 6))
	_scepter_hud_panel.visible = false
	add_child(_scepter_hud_panel)

	var sh := HBoxContainer.new()
	sh.alignment = BoxContainer.ALIGNMENT_CENTER
	sh.add_theme_constant_override("separation", 8)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scepter_hud_panel.add_child(sh)

	_scepter_guardian_icon = _make_icon_rect("", Vector2(28.0, 28.0))
	_scepter_guardian_icon.texture = _slice_ui_atlas("res://assets/ui/hud/hud_scepter_minions.png", 0, 2)
	_scepter_guardian_icon.visible = _scepter_guardian_icon.texture != null
	sh.add_child(_scepter_guardian_icon)

	var bar_wrap := Control.new()
	bar_wrap.custom_minimum_size = Vector2(210.0, 38.0)
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(bar_wrap)

	_scepter_holy_bar = TextureProgressBar.new()
	_scepter_holy_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scepter_holy_bar.nine_patch_stretch = true
	_scepter_holy_bar.min_value = 0.0
	_scepter_holy_bar.max_value = 100.0
	_scepter_holy_bar.value = 0.0
	_scepter_holy_bar.texture_under = _slice_ui_atlas_v("res://assets/ui/hud/hud_scepter_holy_bar.png", 0, 2)
	_scepter_holy_bar.texture_progress = _slice_ui_atlas_v("res://assets/ui/hud/hud_scepter_holy_bar.png", 1, 2)
	_scepter_holy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_wrap.add_child(_scepter_holy_bar)

	_scepter_avatar_frame = _make_icon_rect("res://assets/ui/hud/hud_scepter_avatar_frame.png", Vector2(210.0, 38.0))
	_scepter_avatar_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scepter_avatar_frame.visible = false
	bar_wrap.add_child(_scepter_avatar_frame)

	_scepter_cleric_icon = _make_icon_rect("", Vector2(28.0, 28.0))
	_scepter_cleric_icon.texture = _slice_ui_atlas("res://assets/ui/hud/hud_scepter_minions.png", 1, 2)
	_scepter_cleric_icon.visible = _scepter_cleric_icon.texture != null
	sh.add_child(_scepter_cleric_icon)

	_scepter_hud_label = Label.new()
	_scepter_hud_label.text = "聖能 0/100"
	_scepter_hud_label.add_theme_font_size_override("font_size", 11)
	_scepter_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.add_child(_scepter_hud_label)

	# 3. 細劍+盾槍專屬 HUD（#4：煙霧彈充能 1×2 ＋ 潛行紫眼 1×1 ＋ 貫穿標記 1×3）
	_rapier_hud_panel = PanelContainer.new()
	_rapier_hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_rapier_hud_panel.offset_left = -225.0
	_rapier_hud_panel.offset_top = -134.0
	_rapier_hud_panel.offset_right = 225.0
	_rapier_hud_panel.offset_bottom = -90.0
	_rapier_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rapier_hud_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.06, 0.12, 0.88), Color(0.76, 0.45, 1.0, 0.72), 6))
	_rapier_hud_panel.visible = false
	add_child(_rapier_hud_panel)

	var rh := HBoxContainer.new()
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_theme_constant_override("separation", 8)
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rapier_hud_panel.add_child(rh)

	_rapier_smoke_icons.clear()
	for _k in range(2):
		var sico := _make_icon_rect("", Vector2(26.0, 26.0))
		rh.add_child(sico)
		_rapier_smoke_icons.append(sico)

	_rapier_stealth_eye = _make_icon_rect("res://assets/ui/hud/hud_rapier_stealth_eye.png", Vector2(28.0, 28.0))
	rh.add_child(_rapier_stealth_eye)

	_rapier_pierce_icon = _make_icon_rect("", Vector2(28.0, 28.0))
	rh.add_child(_rapier_pierce_icon)

	_rapier_hud_label = Label.new()
	_rapier_hud_label.text = "煙霧 2/2 | 可爆 0 隻"
	_rapier_hud_label.add_theme_font_size_override("font_size", 11)
	_rapier_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(_rapier_hud_label)


func _make_icon_rect(path: String, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		tr.texture = _load_ui_tex(path)
		tr.visible = tr.texture != null
	else:
		tr.visible = false
	return tr


func _get_skill_strip_path(wid: int) -> String:
	match wid:
		0: return "res://assets/ui/skills/icons_skills_katana.png"
		1: return "res://assets/ui/skills/icons_skills_scepter.png"
		2: return "res://assets/ui/skills/icons_skills_spear.png"
		3: return "res://assets/ui/skills/icons_skills_crossbow.png"
		4: return "res://assets/ui/skills/icons_skills_rapier.png"
		_: return ""


func _refresh_skill_slots(hero: Node) -> void:
	var keys: Array[String] = [
		InputDeviceManager.get_action_hint("skill_1"),
		InputDeviceManager.get_action_hint("skill_2"),
		InputDeviceManager.get_action_hint("skill_3"),
	]
	if _potion_icon != null:
		_potion_icon.visible = (not _is_rts_mode) and (_potion_icon.texture != null)
	if _is_rts_mode:
		var m_keys: Array[String] = [
			InputDeviceManager.get_action_hint("magic_1"),
			InputDeviceManager.get_action_hint("magic_2"),
			InputDeviceManager.get_action_hint("magic_3"),
		]
		var m_slots: Array = []
		if is_instance_valid(hero):
			var rts_ctrl: Variant = hero.get("_rts_controller")
			if rts_ctrl != null and is_instance_valid(rts_ctrl) and rts_ctrl.has_method("get_magic_slot_status"):
				m_slots = rts_ctrl.call("get_magic_slot_status") as Array
		for i in range(mini(3, _skill_slot_panels.size())):
			if i < _skill_slot_icons.size():
				_skill_slot_icons[i].visible = false
			if i < m_slots.size():
				var mi: Dictionary = m_slots[i] as Dictionary
				var mname: String = str(mi.get("name", "魔法%d" % (i + 1)))
				var mrem: float = float(mi.get("remaining", 0.0))
				var mtgt: bool = bool(mi.get("targeting", false))
				var st_txt: String = "瞄準中" if mtgt else ("%.1fs" % mrem if mrem > 0.05 else "就緒")
				_skill_slot_labels[i].text = "[%s] %s\n%s" % [m_keys[i], mname, st_txt]
				if mtgt:
					_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.28, 0.36, 0.96), Color(0.45, 0.92, 1.0, 1.0), 4))
					_skill_slot_labels[i].modulate = Color(0.75, 0.98, 1.0, 1.0)
				elif mrem > 0.05:
					_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.12, 0.15, 0.84), Color(0.42, 0.44, 0.50, 0.52), 4))
					_skill_slot_labels[i].modulate = Color(0.72, 0.74, 0.80, 0.88)
				else:
					_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.20, 0.28, 0.94), Color(0.38, 0.82, 1.0, 0.88), 4))
					_skill_slot_labels[i].modulate = Color(0.94, 0.98, 1.0, 1.0)
			else:
				_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.15, 0.18, 0.72), Color(0.45, 0.48, 0.52, 0.45), 4))
				_skill_slot_labels[i].text = "[%s] 魔法%d\n就緒" % [m_keys[i], i + 1]
				_skill_slot_labels[i].modulate = Color(0.85, 0.92, 1.0, 0.92)
		return

	var strip_path: String = _get_skill_strip_path(_current_weapon_id)
	var slots: Array = []
	if is_instance_valid(hero) and hero.has_method("get_active_weapon_skill_slots"):
		slots = hero.call("get_active_weapon_skill_slots") as Array

	for i in range(mini(3, _skill_slot_panels.size())):
		if i < _skill_slot_icons.size():
			var ico_tex: AtlasTexture = _slice_ui_atlas(strip_path, i, 3) if not strip_path.is_empty() else null
			_skill_slot_icons[i].texture = ico_tex
			_skill_slot_icons[i].visible = ico_tex != null
		if i < slots.size():
			var info: Dictionary = slots[i] as Dictionary
			var k: String = keys[i] if InputDeviceManager.is_gamepad else str(info.get("key", keys[i]))
			var sname: String = str(info.get("name", ""))
			var rem: float = float(info.get("remaining", 0.0))
			var hi: bool = bool(info.get("highlighted", false))
			var chg: String = str(info.get("charges_text", ""))
			var is_ready: bool = bool(info.get("ready", rem <= 0.05))
			var status_line: String = chg if ((hi or is_ready) and not chg.is_empty()) else ("%.1fs" % rem if rem > 0.05 else (chg if not chg.is_empty() else "就緒"))
			_skill_slot_labels[i].text = "[%s] %s\n%s" % [k, sname, status_line]
			if i < _skill_slot_icons.size():
				_skill_slot_icons[i].modulate = Color(0.45, 0.45, 0.50, 0.75) if (rem > 0.05 and not hi) else Color.WHITE
			if hi:
				_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.32, 0.24, 0.08, 0.95), Color(1.0, 0.88, 0.30, 1.0), 4))
				_skill_slot_labels[i].modulate = Color(1.0, 0.96, 0.70, 1.0)
			elif rem > 0.05:
				_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.12, 0.15, 0.82), Color(0.42, 0.44, 0.50, 0.50), 4))
				_skill_slot_labels[i].modulate = Color(0.72, 0.74, 0.80, 0.88)
			else:
				_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.17, 0.24, 0.92), Color(0.45, 0.74, 0.98, 0.75), 4))
				_skill_slot_labels[i].modulate = Color(0.94, 0.97, 1.0, 1.0)
		else:
			_skill_slot_labels[i].text = "[%s]\n--" % keys[i]


func _refresh_weapon_panel() -> void:
	var hero: Node = ArenaManager.hero
	if is_instance_valid(hero) and hero.has_method("get_active_weapon_status_text"):
		_weapon_status_label.text = str(hero.call("get_active_weapon_status_text"))
		var aw: Variant = hero.get("active_weapon")
		if aw != null and is_instance_valid(aw):
			if aw.has_method("is_holy_avatar_active") and bool(aw.call("is_holy_avatar_active")):
				_weapon_status_label.modulate = Color(1.0, 0.94, 0.42, 1.0)
			elif aw.has_method("is_holy_avatar_ready") and bool(aw.call("is_holy_avatar_ready")):
				_weapon_status_label.modulate = Color(1.0, 0.86, 0.58, 1.0)
			elif aw.has_method("is_current_beat_strong") and bool(aw.call("is_current_beat_strong")):
				_weapon_status_label.modulate = Color(1.0, 0.93, 0.38, 1.0)
			elif aw is WeaponCrossbow:
				var alch: int = int(aw.get("current_alchemy"))
				if alch == 0:
					_weapon_status_label.modulate = Color(0.86, 0.68, 1.0, 1.0)
				elif alch == 1:
					_weapon_status_label.modulate = Color(0.62, 0.92, 1.0, 1.0)
				else:
					_weapon_status_label.modulate = Color(1.0, 0.72, 0.45, 1.0)
			else:
				_weapon_status_label.modulate = Color.WHITE
			_refresh_katana_hud(aw)
			_refresh_scepter_hud(aw)
			_refresh_spear_waltz_bar(aw)
			_refresh_crossbow_vial_bar(aw)
			_refresh_rapier_hud(aw)
		else:
			if _katana_hud_panel != null:
				_katana_hud_panel.visible = false
			if _scepter_hud_panel != null:
				_scepter_hud_panel.visible = false
			if _waltz_bar_panel != null:
				_waltz_bar_panel.visible = false
			if _vial_bar_panel != null:
				_vial_bar_panel.visible = false
			if _rapier_hud_panel != null:
				_rapier_hud_panel.visible = false


func _refresh_katana_hud(active_weapon: Variant) -> void:
	if _katana_hud_panel == null:
		return
	if active_weapon == null or not is_instance_valid(active_weapon) or not active_weapon.has_method("get_weapon_resource_state"):
		_katana_hud_panel.visible = false
		return
	var res: Dictionary = active_weapon.call("get_weapon_resource_state") as Dictionary
	if str(res.get("resource_id", "")) != "qi_blade":
		_katana_hud_panel.visible = false
		return
	_katana_hud_panel.visible = true
	var qi: int = int(res.get("current", 0.0))
	var extra: Dictionary = res.get("extra", {}) as Dictionary
	var qi_timer: float = float(extra.get("timer", 0.0))
	var charges: int = int(extra.get("rmb_charges", 0))
	var max_chg: int = int(extra.get("rmb_max_charges", 3))
	var rechg: float = float(extra.get("rmb_recharge_timer", 0.0))

	for i in range(_katana_qi_icons.size()):
		var frame_idx: int = 2 if qi >= 3 else (1 if i < qi else 0)
		_katana_qi_icons[i].texture = _slice_ui_atlas("res://assets/ui/hud/hud_katana_qi_slot.png", frame_idx, 3)
		_katana_qi_icons[i].visible = _katana_qi_icons[i].texture != null

	for j in range(_katana_charge_icons.size()):
		var pip_idx: int = 1 if j < charges else 0
		_katana_charge_icons[j].texture = _slice_ui_atlas("res://assets/ui/hud/hud_katana_charge_pip.png", pip_idx, 2)
		_katana_charge_icons[j].visible = _katana_charge_icons[j].texture != null

	var qi_s: String = "氣刃 %d/3 (%.1fs)" % [qi, qi_timer] if qi > 0 else "氣刃 0/3"
	var ch_s: String = "劍切 %d/%d" % [charges, max_chg] if charges >= max_chg else "劍切 %d/%d (%.1fs)" % [charges, max_chg, rechg]
	_katana_hud_label.text = "%s | %s" % [qi_s, ch_s]
	_katana_hud_label.modulate = Color(1.0, 0.78, 0.35, 1.0) if qi >= 3 else Color(0.95, 0.90, 0.88, 0.95)


func _refresh_scepter_hud(active_weapon: Variant) -> void:
	if _scepter_hud_panel == null:
		return
	if active_weapon == null or not is_instance_valid(active_weapon) or not active_weapon.has_method("get_weapon_resource_state"):
		_scepter_hud_panel.visible = false
		return
	var res: Dictionary = active_weapon.call("get_weapon_resource_state") as Dictionary
	if str(res.get("resource_id", "")) != "holy_energy":
		_scepter_hud_panel.visible = false
		return
	_scepter_hud_panel.visible = true
	var energy: float = float(res.get("current", 0.0))
	var max_e: float = maxf(1.0, float(res.get("max", 100.0)))
	var extra: Dictionary = res.get("extra", {}) as Dictionary
	var av_timer: float = float(extra.get("avatar_timer", 0.0))
	var av_ready: bool = extra.get("avatar_ready") == true
	var sanc_timer: float = float(extra.get("sanctuary_timer", 0.0))

	if _scepter_holy_bar != null:
		_scepter_holy_bar.max_value = max_e
		_scepter_holy_bar.value = max_e if av_timer > 0.0 else energy
	if _scepter_avatar_frame != null:
		_scepter_avatar_frame.visible = av_ready or av_timer > 0.0
		_scepter_avatar_frame.modulate = Color(1.18, 1.08, 0.65, 1.0) if av_timer > 0.0 else Color(1.0, 0.95, 0.75, 0.78)
	var minion_tint: Color = Color(1.18, 1.12, 0.72, 1.0) if (av_timer > 0.0 or sanc_timer > 0.0) else Color.WHITE
	if _scepter_guardian_icon != null:
		_scepter_guardian_icon.modulate = minion_tint
	if _scepter_cleric_icon != null:
		_scepter_cleric_icon.modulate = minion_tint

	if av_timer > 0.0:
		_scepter_hud_label.text = "★ 聖光化身 %.1fs" % av_timer
		_scepter_hud_label.modulate = Color(1.0, 0.94, 0.42, 1.0)
	elif av_ready:
		_scepter_hud_label.text = "聖能 100/100 【就緒】"
		_scepter_hud_label.modulate = Color(1.0, 0.88, 0.48, 1.0)
	else:
		_scepter_hud_label.text = "聖能 %.0f/%.0f" % [energy, max_e]
		_scepter_hud_label.modulate = Color(0.95, 0.95, 0.98, 0.95)


func _refresh_rapier_hud(active_weapon: Variant) -> void:
	if _rapier_hud_panel == null:
		return
	if active_weapon == null or not is_instance_valid(active_weapon) or not active_weapon.has_method("get_weapon_resource_state"):
		_rapier_hud_panel.visible = false
		return
	var res: Dictionary = active_weapon.call("get_weapon_resource_state") as Dictionary
	if str(res.get("resource_id", "")) != "rapier_smoke_pierce":
		_rapier_hud_panel.visible = false
		return
	_rapier_hud_panel.visible = true
	var extra: Dictionary = res.get("extra", {}) as Dictionary
	var q_chg: int = int(extra.get("q_charges", 0))
	var q_max: int = int(extra.get("q_max_charges", 2))
	var q_rech: float = float(extra.get("q_recharge", 0.0))
	var in_smoke: bool = extra.get("in_smoke") == true
	var hidden: bool = extra.get("smoke_hidden") == true
	var marked: int = int(extra.get("marked_in_range", 0))

	for i in range(_rapier_smoke_icons.size()):
		var f_idx: int = 1 if i < q_chg else 0
		_rapier_smoke_icons[i].texture = _slice_ui_atlas("res://assets/ui/hud/hud_rapier_smoke_charge.png", f_idx, 2)
		_rapier_smoke_icons[i].visible = _rapier_smoke_icons[i].texture != null

	if _rapier_stealth_eye != null:
		_rapier_stealth_eye.visible = _rapier_stealth_eye.texture != null
		if hidden:
			_rapier_stealth_eye.modulate = Color(1.15, 0.85, 1.30, 1.0)
		elif in_smoke:
			_rapier_stealth_eye.modulate = Color(0.95, 0.72, 1.0, 0.65)
		else:
			_rapier_stealth_eye.modulate = Color(0.45, 0.45, 0.52, 0.45)

	if _rapier_pierce_icon != null:
		var p_idx: int = 2 if marked >= 3 else (1 if marked >= 1 else 0)
		_rapier_pierce_icon.texture = _slice_ui_atlas("res://assets/ui/hud/hud_rapier_pierce_mark.png", p_idx, 3)
		_rapier_pierce_icon.visible = _rapier_pierce_icon.texture != null
		_rapier_pierce_icon.modulate = Color.WHITE if marked > 0 else Color(0.55, 0.55, 0.62, 0.65)

	var smk_s: String = "煙霧 %d/%d" % [q_chg, q_max] if q_chg >= q_max else "煙霧 %d/%d (%.1fs)" % [q_chg, q_max, q_rech]
	var st_s: String = " | 隱匿" if hidden else (" | 現形" if in_smoke else "")
	_rapier_hud_label.text = "%s%s | 可爆 %d 隻" % [smk_s, st_s, marked]
	_rapier_hud_label.modulate = Color(0.92, 0.76, 1.0, 1.0) if (hidden or marked > 0) else Color(0.86, 0.88, 0.94, 0.92)


func _refresh_spear_waltz_bar(active_weapon: Variant) -> void:
	if _waltz_bar_panel == null:
		return
	if active_weapon == null or not is_instance_valid(active_weapon) or not active_weapon.has_method("get_weapon_resource_state"):
		_waltz_bar_panel.visible = false
		return
	var res: Dictionary = active_weapon.call("get_weapon_resource_state") as Dictionary
	if str(res.get("resource_id", "")) != "spear_waltz":
		_waltz_bar_panel.visible = false
		return

	_waltz_bar_panel.visible = true
	var extra: Dictionary = res.get("extra", {}) as Dictionary
	var cur_idx: int = int(extra.get("index", 0))
	var beat3_perfect: bool = bool(extra.get("beat3_perfect", false))
	if _waltz_beat3_perfect_ring != null:
		_waltz_beat3_perfect_ring.visible = beat3_perfect and (_waltz_beat3_perfect_ring.texture != null)
	var beat_names: Array[String] = ["1 快刺", "2 180°橫掃", "3 ★終結長突"]
	for i in range(mini(3, _waltz_cell_panels.size())):
		var is_climax: bool = (i == 2)
		var is_curr: bool = (i == cur_idx)
		var is_past: bool = (i < cur_idx)
		if i < _waltz_cell_icons.size():
			var b_idx: int = 2 if (is_climax and (is_curr or beat3_perfect)) else (1 if is_curr else 0)
			_waltz_cell_icons[i].texture = _slice_ui_atlas("res://assets/ui/hud/hud_spear_waltz_beats.png", b_idx, 3)
			_waltz_cell_icons[i].visible = _waltz_cell_icons[i].texture != null
		var cell: PanelContainer = _waltz_cell_panels[i]
		var lbl: Label = _waltz_cell_labels[i]
		if is_curr:
			if is_climax:
				var bg: Color = Color(0.55, 0.38, 0.05, 0.98) if beat3_perfect else Color(0.42, 0.28, 0.06, 0.96)
				cell.add_theme_stylebox_override("panel", _make_panel_style(bg, Color(1.0, 0.96, 0.28, 1.0), 5))
				lbl.text = "▶ 3 ★精準+30%" if beat3_perfect else "▶ 3 ★終結0耐"
				lbl.modulate = Color(1.0, 0.98, 0.65, 1.0)
			else:
				cell.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.26, 0.38, 0.96), Color(0.55, 0.92, 1.0, 1.0), 5))
				lbl.text = "▶ %s" % beat_names[i]
				lbl.modulate = Color(0.88, 0.97, 1.0, 1.0)
		elif is_past:
			cell.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.09, 0.11, 0.65), Color(0.35, 0.38, 0.42, 0.35), 4))
			lbl.text = "%s ✓" % beat_names[i]
			lbl.modulate = Color(0.55, 0.58, 0.62, 0.75)
		else:
			if is_climax:
				cell.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.18, 0.06, 0.88), Color(0.95, 0.78, 0.24, 0.80), 4))
				lbl.text = beat_names[i]
				lbl.modulate = Color(1.0, 0.88, 0.45, 0.95)
			else:
				cell.add_theme_stylebox_override("panel", _make_panel_style(Color(0.11, 0.13, 0.18, 0.82), Color(0.52, 0.58, 0.68, 0.50), 4))
				lbl.text = beat_names[i]
				lbl.modulate = Color(0.80, 0.84, 0.90, 0.88)


func _refresh_crossbow_vial_bar(active_weapon: Variant) -> void:
	if _vial_bar_panel == null:
		return
	if active_weapon == null or not is_instance_valid(active_weapon) or not active_weapon.has_method("get_weapon_resource_state"):
		_vial_bar_panel.visible = false
		return
	var res: Dictionary = active_weapon.call("get_weapon_resource_state") as Dictionary
	if str(res.get("resource_id", "")) != "crossbow_ammo":
		_vial_bar_panel.visible = false
		return

	_vial_bar_panel.visible = true
	var extra: Dictionary = res.get("extra", {}) as Dictionary
	var cur_alch: int = int(extra.get("alchemy", 2))
	var ammo_type: int = int(extra.get("ammo_type", 0))
	var is_aiming: bool = extra.get("is_aiming") == true
	var p_ammo: int = int(extra.get("pierce_ammo", 0))
	var p_max: int = int(extra.get("pierce_max", 5))
	var s_ammo: int = int(extra.get("shotgun_ammo", 0))
	var s_max: int = int(extra.get("shotgun_max", 2))
	var cur_ammo: int = p_ammo if ammo_type == 0 else s_ammo
	var cur_max: int = p_max if ammo_type == 0 else s_max
	for ai in range(_xbow_ammo_pips.size()):
		if ai < cur_max:
			var filled: bool = ai < cur_ammo
			var pip_f: int = 0 if not filled else (3 if is_aiming else (1 if ammo_type == 0 else 2))
			_xbow_ammo_pips[ai].texture = _slice_ui_atlas("res://assets/ui/hud/hud_xbow_ammo_pips.png", pip_f, 4)
			_xbow_ammo_pips[ai].visible = _xbow_ammo_pips[ai].texture != null
		else:
			_xbow_ammo_pips[ai].visible = false
	if _xbow_ammo_label != null:
		_xbow_ammo_label.text = ("貫穿 %d/%d" % [p_ammo, p_max]) if ammo_type == 0 else ("霰彈 %d/%d" % [s_ammo, s_max])
	if _xbow_roll_empower_icon != null:
		var roll_emp: bool = active_weapon.get("_roll_reload_pierce_empowered") == true
		_xbow_roll_empower_icon.visible = roll_emp and (_xbow_roll_empower_icon.texture != null)

	var cd_max: float = maxf(0.1, float(extra.get("vial_cd_max", 4.0)))
	var cds: Dictionary = extra.get("vial_cds", {}) as Dictionary
	# 順序：火(2) / 毒(0) / 冰(1)
	var defs: Array[Dictionary] = [
		{"key": "fire",   "alch": 2, "label": "火焰", "bg": Color(0.32, 0.14, 0.06, 0.92), "border": Color(1.0, 0.52, 0.20, 1.0), "txt": Color(1.0, 0.86, 0.65, 1.0)},
		{"key": "poison", "alch": 0, "label": "劇毒", "bg": Color(0.24, 0.10, 0.34, 0.92), "border": Color(0.78, 0.42, 1.0, 1.0), "txt": Color(0.92, 0.78, 1.0, 1.0)},
		{"key": "ice",    "alch": 1, "label": "寒冰", "bg": Color(0.08, 0.22, 0.32, 0.92), "border": Color(0.38, 0.88, 1.0, 1.0), "txt": Color(0.78, 0.96, 1.0, 1.0)},
	]
	for i in range(mini(3, _vial_cell_panels.size())):
		var d: Dictionary = defs[i]
		var rem: float = float(cds.get(str(d["key"]), 0.0))
		var is_sel: bool = (cur_alch == int(d["alch"]))
		if i < _vial_cell_select_frames.size():
			_vial_cell_select_frames[i].visible = is_sel and (_vial_cell_select_frames[i].texture != null)
		var cell: PanelContainer = _vial_cell_panels[i]
		var mask: ColorRect = _vial_cell_masks[i]
		var lbl: Label = _vial_cell_labels[i]
		var bg_col: Color = d["bg"] as Color
		var brd_col: Color = d["border"] as Color
		if is_sel:
			cell.add_theme_stylebox_override("panel", _make_panel_style(bg_col, Color(1.0, 0.96, 0.55, 1.0), 5))
		else:
			cell.add_theme_stylebox_override("panel", _make_panel_style(Color(bg_col.r * 0.6, bg_col.g * 0.6, bg_col.b * 0.6, 0.78), Color(brd_col.r, brd_col.g, brd_col.b, 0.45), 4))

		var ratio: float = clampf(rem / cd_max, 0.0, 1.0)
		mask.visible = rem > 0.05
		mask.anchor_right = ratio

		var prefix: String = "▶ " if is_sel else ""
		var state_s: String = "%.1fs" % rem if rem > 0.05 else "就緒"
		lbl.text = "%s%s  %s" % [prefix, str(d["label"]), state_s]
		lbl.modulate = Color(0.72, 0.75, 0.80, 0.88) if rem > 0.05 else (d["txt"] as Color)


func _refresh_top_right_and_boss() -> void:
	_resonance_bar.max_value = maxf(1.0, _max_resonance)
	_resonance_bar.value = _resonance
	_resonance_text.text = "RESONANCE  %.0f / %.0f%s" % [_resonance, _max_resonance, " [MAX]" if _resonance >= _max_resonance - 0.1 else ""]
	_resonance_bar.modulate = Color(1.25, 1.12, 0.55, 1.0) if _resonance >= _max_resonance - 0.1 else Color.WHITE

	var state_names: Array[String] = ["待機", "空場練招", "激戰中", "勝利", "敗北"]
	var s_txt: String = state_names[clampi(int(ArenaManager.state), 0, 4)]
	var mode_txt: String = ArenaManager.get_test_mode_name()
	if ArenaManager.test_mode == ArenaManager.TestMode.MOBA:
		_arena_count_label.text = "%s (W%d %.0fs) | 我%d 敵%d" % [mode_txt, ArenaManager.moba_wave_number, maxf(0.0, ArenaManager.moba_wave_timer), ArenaManager.get_alive_ally_count(), ArenaManager.get_alive_enemy_count()]
	else:
		_arena_count_label.text = "%s·%s | 我方 %d vs 敵方 %d" % [mode_txt, s_txt, ArenaManager.get_alive_ally_count(), ArenaManager.get_alive_enemy_count()]

	var boss: Variant = ArenaManager.active_boss
	if boss != null and is_instance_valid(boss) and (not boss.has_method("is_alive") or bool(boss.call("is_alive"))):
		_boss_panel.visible = true
		var bhp: float = float(boss.get("current_hp"))
		var bmax: float = float(boss.get("effective_max_hp"))
		if boss.has_method("get_boss_hud_title"):
			_boss_title_label.text = str(boss.call("get_boss_hud_title"))
		else:
			var enrage: String = "  【狂暴 CD×0.65】" if bhp <= bmax * 0.5 else ""
			_boss_title_label.text = "戰場首領：腐化守將%s" % enrage
		_boss_hp_bar.max_value = maxf(1.0, bmax)
		_boss_hp_bar.value = bhp
		(_boss_hp_bar.get_meta("lbl") as Label).text = "%.0f / %.0f" % [bhp, bmax]

		var bsc: StunComponent = boss.get_node_or_null("StunComponent") as StunComponent
		if bsc != null:
			_boss_stun_bar.max_value = maxf(1.0, bsc.get_threshold())
			_boss_stun_bar.value = bsc.current_stun
			(_boss_stun_bar.get_meta("lbl") as Label).text = "STUN %.0f / %.0f" % [bsc.current_stun, bsc.get_threshold()]

		var bsm: StatusManager = boss.get_node_or_null("StatusManager") as StatusManager
		_boss_status_label.text = "狀態: %s" % (bsm.get_active_status_summary() if bsm != null else "None")
	else:
		_boss_panel.visible = false
