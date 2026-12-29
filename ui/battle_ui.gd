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

const ALL_UNIT_DEFS: Array[Dictionary] = [
	{"id": "ally_spearman",  "label": "我方 槍兵",     "short": "槍兵",     "faction": "ally",  "default": 2},
	{"id": "ally_archer",    "label": "我方 弓兵",     "short": "弓兵",     "faction": "ally",  "default": 1},
	{"id": "ally_shield",    "label": "我方 盾兵",     "short": "盾兵",     "faction": "ally",  "default": 1},
	{"id": "ally_cavalry",   "label": "我方 騎兵",     "short": "騎兵",     "faction": "ally",  "default": 0},
	{"id": "ally_assassin",  "label": "我方 刺客",     "short": "刺客",     "faction": "ally",  "default": 0},
	{"id": "enemy_villager", "label": "敵方 腐化村民", "short": "腐化村民", "faction": "enemy", "default": 2},
	{"id": "enemy_plant",    "label": "敵方 腐化植物", "short": "腐化植物", "faction": "enemy", "default": 1},
	{"id": "enemy_shield",   "label": "敵方 腐化盾兵", "short": "腐化盾兵", "faction": "enemy", "default": 0},
	{"id": "enemy_lancer",   "label": "敵方 腐化刺兵", "short": "腐化刺兵", "faction": "enemy", "default": 0},
	{"id": "enemy_mage",     "label": "敵方 腐化術士", "short": "腐化術士", "faction": "enemy", "default": 1},
	{"id": "enemy_wolf",     "label": "敵方 腐化狼",   "short": "腐化狼",   "faction": "enemy", "default": 0},
	{"id": "boss_warden",    "label": "首領 腐化守將", "short": "腐化守將", "faction": "boss",  "default": 1},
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
var _panel_collapsed: bool = false
var _stun_flash_accum: float = 0.0

## UI 節點參照
var _hp_bar: ProgressBar
var _hp_text: Label
var _stamina_bar: ProgressBar
var _stamina_text: Label
var _stun_bar: ProgressBar
var _stun_text: Label
var _potion_label: Label
var _potion_stiff_bar: ProgressBar
var _mode_badge_panel: PanelContainer
var _mode_badge_label: Label
var _skill_slot_panels: Array[PanelContainer] = []
var _skill_slot_labels: Array[Label] = []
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


func _ready() -> void:
	_build_ui()
	_connect_signals()
	_update_weapon_slot_highlights()
	_sync_from_hero_if_ready()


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
	)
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
	_build_top_right_resonance()
	_build_top_center_boss_bar()
	_build_center_banner()
	_build_top_left_sandbox_panel()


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
	_mode_badge_panel.custom_minimum_size = Vector2(106.0, 20.0)
	_mode_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar_row.add_child(_mode_badge_panel)

	_mode_badge_label = Label.new()
	_mode_badge_label.text = "[Shift] ARPG 1.0x"
	_mode_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_badge_label.add_theme_font_size_override("font_size", 10)
	_mode_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_badge_panel.add_child(_mode_badge_label)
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

	_potion_label = Label.new()
	_potion_label.text = "[C] 藥劑 3/3"
	_potion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_potion_label.add_theme_font_size_override("font_size", 11)
	_potion_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_potion_label)

	_potion_stiff_bar = ProgressBar.new()
	_potion_stiff_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_potion_stiff_bar.show_percentage = false
	_potion_stiff_bar.max_value = 0.5
	_potion_stiff_bar.value = 0.0
	_potion_stiff_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_potion_stiff_bar)

	_skill_slot_panels.clear()
	_skill_slot_labels.clear()
	var keys: Array[String] = ["Q", "E", "R"]
	for i in range(3):
		var s_box := PanelContainer.new()
		s_box.custom_minimum_size = Vector2(78.0, 48.0)
		s_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.12, 0.14, 0.19, 0.88), Color(0.55, 0.62, 0.72, 0.55), 4))
		slot_row.add_child(s_box)

		var sl := Label.new()
		sl.text = "[%s]\n就緒" % keys[i]
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 10)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s_box.add_child(sl)
		_skill_slot_panels.append(s_box)
		_skill_slot_labels.append(sl)

	_hero_status_label = Label.new()
	_hero_status_label.add_theme_font_size_override("font_size", 11)
	_hero_status_label.modulate = Color(0.85, 0.92, 1.0, 0.92)
	_hero_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hero_status_label)


## 2. 底部中央：武器專屬狀態 + 0～4 固定橫列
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
	for i in range(WEAPON_SLOTS.size()):
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(98.0, 26.0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(chip)
		var lbl := Label.new()
		lbl.text = WEAPON_SLOTS[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(lbl)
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
	_waltz_cell_labels.clear()
	for _i in range(3):
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(132.0, 32.0)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrow.add_child(cell)
		var clbl := Label.new()
		clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		clbl.add_theme_font_size_override("font_size", 12)
		clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(clbl)
		_waltz_cell_panels.append(cell)
		_waltz_cell_labels.append(clbl)

	# 十字弓專屬：底部中央三藥瓶（火 / 毒 / 冰）獨立 4.0s CD 槽位與遮罩（僅裝備 #3 十字弓時顯示）
	_vial_bar_panel = PanelContainer.new()
	_vial_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_vial_bar_panel.offset_left = -225.0
	_vial_bar_panel.offset_top = -134.0
	_vial_bar_panel.offset_right = 225.0
	_vial_bar_panel.offset_bottom = -90.0
	_vial_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vial_bar_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.08, 0.12, 0.88), Color(0.55, 0.72, 0.90, 0.65), 6))
	_vial_bar_panel.visible = false
	add_child(_vial_bar_panel)

	var vrow := HBoxContainer.new()
	vrow.alignment = BoxContainer.ALIGNMENT_CENTER
	vrow.add_theme_constant_override("separation", 10)
	vrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vial_bar_panel.add_child(vrow)

	_vial_cell_panels.clear()
	_vial_cell_masks.clear()
	_vial_cell_labels.clear()
	for _j in range(3):
		var vcell := PanelContainer.new()
		vcell.custom_minimum_size = Vector2(132.0, 32.0)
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

		var vlbl := Label.new()
		vlbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		vlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		vlbl.add_theme_font_size_override("font_size", 12)
		vlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(vlbl)

		_vial_cell_panels.append(vcell)
		_vial_cell_masks.append(cd_mask)
		_vial_cell_labels.append(vlbl)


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

	_toggle_panel_btn = Button.new()
	_toggle_panel_btn.text = "▼ 收合競技場測試面板"
	_toggle_panel_btn.focus_mode = Control.FOCUS_NONE
	_toggle_panel_btn.pressed.connect(func() -> void:
		_panel_collapsed = not _panel_collapsed
		_panel_body.visible = not _panel_collapsed
		_toggle_panel_btn.text = "▶ 展開競技場測試面板" if _panel_collapsed else "▼ 收合競技場測試面板"
		panel.offset_bottom = 58.0 if _panel_collapsed else 528.0
	)
	outer.add_child(_toggle_panel_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	outer.add_child(scroll)
	_panel_body = scroll

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	body.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.add_child(body)

	# --- A. 四類單位獨立血量倍率調節棒 (25%～500%, step = 25, 預設 100%) ---
	var sec_a := Label.new()
	sec_a.text = "【血量倍率調節棒 (25%～500%，連動 20% 暈眩)】"
	sec_a.add_theme_font_size_override("font_size", 11)
	sec_a.modulate = Color(1.0, 0.90, 0.55, 1.0)
	body.add_child(sec_a)

	_add_hp_slider_row(body, "小兵 HP", "minion")
	_add_hp_slider_row(body, "特種兵 HP", "special")
	_add_hp_slider_row(body, "首領 HP", "boss")
	_add_hp_slider_row(body, "玩家 HP", "player")

	body.add_child(HSeparator.new())

	# --- B. 自走棋式單點放置模式 ---
	var sec_b := Label.new()
	sec_b.text = "【自走棋單點放置：選兵種 → 點草地生成 1 隻】"
	sec_b.add_theme_font_size_override("font_size", 11)
	sec_b.modulate = Color(0.55, 0.90, 1.0, 1.0)
	body.add_child(sec_b)

	var place_hdr := HBoxContainer.new()
	place_hdr.add_theme_constant_override("separation", 4)
	body.add_child(place_hdr)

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
	body.add_child(place_grid)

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

	body.add_child(HSeparator.new())

	# --- C. 12 兵種三列陣型數量配置 ＋ 一鍵開始／一鍵清除 ---
	var sec_c_row := HBoxContainer.new()
	body.add_child(sec_c_row)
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
	body.add_child(spin_grid)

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

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	body.add_child(action_row)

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


func _add_hp_slider_row(parent: Control, label_text: String, category: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(68.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 11)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 25.0
	slider.max_value = 500.0
	slider.step = 25.0
	slider.value = 100.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.text = "100%"
	val_lbl.custom_minimum_size = Vector2(44.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.modulate = Color(0.95, 0.95, 0.72, 1.0)
	row.add_child(val_lbl)

	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%d%%" % int(round(v))
		ArenaManager.set_hp_multiplier(category, v / 100.0)
	)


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
		_hp_text.text = "HP  %.0f / %.0f  (+%.0f 護盾)" % [_hp, _max_hp, shield_hp]
	else:
		_hp_text.text = "HP  %.0f / %.0f" % [_hp, _max_hp]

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

	_stun_bar.modulate = Color(1.4, 1.2, 0.5, 1.0) if (is_stunned and fmod(_stun_flash_accum, 0.24) < 0.12) else Color.WHITE
	_potion_label.text = "[C] 命令轉盤" if _is_rts_mode else "[C] 藥劑 %d/%d" % [_potions, _max_potions]
	_potion_stiff_bar.value = 0.0 if _is_rts_mode else stiff_val
	_refresh_skill_slots(hero)
	_hero_status_label.text = "狀態: %s  |  [F]%s" % [status_str, "共鳴轉盤" if _is_rts_mode else "切武器"]


func _update_mode_badge() -> void:
	if _mode_badge_panel == null or _mode_badge_label == null:
		return
	if _is_rts_mode:
		_mode_badge_label.text = "[Shift] RTS 0.1x"
		_mode_badge_label.modulate = Color(0.55, 0.96, 1.0, 1.0)
		var sb := _make_panel_style(Color(0.08, 0.22, 0.28, 0.95), Color(0.35, 0.90, 1.0, 0.95), 4)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		_mode_badge_panel.add_theme_stylebox_override("panel", sb)
	else:
		_mode_badge_label.text = "[Shift] ARPG 1.0x"
		_mode_badge_label.modulate = Color(1.0, 0.90, 0.55, 1.0)
		var sb := _make_panel_style(Color(0.22, 0.16, 0.08, 0.90), Color(0.95, 0.78, 0.30, 0.80), 4)
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		_mode_badge_panel.add_theme_stylebox_override("panel", sb)


func _refresh_skill_slots(hero: Node) -> void:
	var keys: Array[String] = ["Q", "E", "R"]
	if _is_rts_mode:
		for i in range(mini(3, _skill_slot_panels.size())):
			_skill_slot_panels[i].add_theme_stylebox_override("panel", _make_panel_style(Color(0.14, 0.15, 0.18, 0.72), Color(0.45, 0.48, 0.52, 0.45), 4))
			_skill_slot_labels[i].text = "[%s] 魔法%d\n預留 --s" % [keys[i], i + 1]
			_skill_slot_labels[i].modulate = Color(0.62, 0.65, 0.70, 0.85)
		return

	var slots: Array = []
	if is_instance_valid(hero) and hero.has_method("get_active_weapon_skill_slots"):
		slots = hero.call("get_active_weapon_skill_slots") as Array

	for i in range(mini(3, _skill_slot_panels.size())):
		if i < slots.size():
			var info: Dictionary = slots[i] as Dictionary
			var k: String = str(info.get("key", keys[i]))
			var sname: String = str(info.get("name", ""))
			var rem: float = float(info.get("remaining", 0.0))
			var hi: bool = bool(info.get("highlighted", false))
			var chg: String = str(info.get("charges_text", ""))
			var is_ready: bool = bool(info.get("ready", rem <= 0.05))
			var status_line: String = chg if ((hi or is_ready) and not chg.is_empty()) else ("%.1fs" % rem if rem > 0.05 else (chg if not chg.is_empty() else "就緒"))
			_skill_slot_labels[i].text = "[%s] %s\n%s" % [k, sname, status_line]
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
			_refresh_spear_waltz_bar(aw)
			_refresh_crossbow_vial_bar(aw)
		else:
			if _waltz_bar_panel != null:
				_waltz_bar_panel.visible = false
			if _vial_bar_panel != null:
				_vial_bar_panel.visible = false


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
	var beat_names: Array[String] = ["1 快刺", "2 180°橫掃", "3 ★終結長突"]
	for i in range(mini(3, _waltz_cell_panels.size())):
		var is_climax: bool = (i == 2)
		var is_curr: bool = (i == cur_idx)
		var is_past: bool = (i < cur_idx)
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
	_arena_count_label.text = "戰場：%s  |  我方 %d  vs  敵方 %d" % [s_txt, ArenaManager.get_alive_ally_count(), ArenaManager.get_alive_enemy_count()]

	var boss: Variant = ArenaManager.active_boss
	if boss != null and is_instance_valid(boss) and (not boss.has_method("is_alive") or bool(boss.call("is_alive"))):
		_boss_panel.visible = true
		var bhp: float = float(boss.get("current_hp"))
		var bmax: float = float(boss.get("effective_max_hp"))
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
