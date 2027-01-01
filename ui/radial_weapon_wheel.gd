class_name RadialWeaponWheel
extends Control
## 三模共用圓形轉盤（對齊企劃書 2.2 / 3.2 / 8.2 節）
## 1. "weapon"（ARPG 長按 F >= 0.18s）：5 格（各 72°）武器切換輪盤
## 2. "rts_resonance"（RTS 按住 F）：5 格（各 72°）我方兵種共鳴策略轉盤（槍/弓 40、盾/騎/刺 60）
## 3. "rts_command"（RTS 按住 C）：3 格（各 120°）絕對命令轉盤（迴避優先 / 堅守陣地 / 全軍攻擊，8.0s）
## - 中心 20px 死區（不觸發）
## - MOUSE_FILTER_IGNORE 不阻斷角色移動
## - 以真實時間運作，0.1x RTS 子彈時間下零延遲

const DEADZONE_RADIUS: float = 20.0
const GAMEPAD_STICK_DEADZONE: float = 0.20
const OUTER_RADIUS: float = 128.0
const ICON_RADIUS: float = 72.0
const LABEL_RADIUS: float = 96.0

const WEAPON_SECTORS: Array[Dictionary] = [
	{"id": 0, "label": "0: 武士刀",    "sub": "氣刃看破"},
	{"id": 1, "label": "1: 權杖+盾",   "sub": "雙隨從化身"},
	{"id": 2, "label": "2: 長矛",      "sub": "華爾滋5拍"},
	{"id": 3, "label": "3: 十字弓",    "sub": "雙彈鍊金"},
	{"id": 4, "label": "4: 細劍+盾槍", "sub": "招架黑火藥"},
]

const RTS_RESONANCE_SECTORS: Array[Dictionary] = [
	{"id": "ally_spearman",  "label": "槍兵",     "cost": 30.0, "cap": 5, "mode": "target",      "mode_icon": "◎"},
	{"id": "ally_archer",    "label": "弓兵",     "cost": 30.0, "cap": 5, "mode": "zone",        "mode_icon": "◯"},
	{"id": "ally_holy_mage", "label": "聖焰法師", "cost": 45.0, "cap": 5, "mode": "zone",        "mode_icon": "◯"},
	{"id": "ally_shield",    "label": "盾兵",     "cost": 45.0, "cap": 5, "mode": "path_wall",   "mode_icon": "⟶"},
	{"id": "ally_cavalry",   "label": "騎兵",     "cost": 45.0, "cap": 5, "mode": "path_charge", "mode_icon": "⟶"},
	{"id": "ally_assassin",  "label": "刺客",     "cost": 45.0, "cap": 5, "mode": "target",      "mode_icon": "◎"},
]

const RTS_COMMAND_SECTORS: Array[Dictionary] = [
	{"id": "EVADE_PRIORITY", "label": "全隊迴避優先", "sub": "100% 閃紅圈 (8s)"},
	{"id": "HOLD_POSITION",  "label": "全隊堅守陣地", "sub": "守位架盾 (8s)"},
	{"id": "ALL_OUT_ATTACK", "label": "全軍攻擊",     "sub": "0% 閃避集火 (8s)"},
]

var wheel_center: Vector2 = Vector2.ZERO
var hovered_sector: int = -1
var current_weapon_id: int = 0
var is_open: bool = false
var wheel_mode: String = "weapon"
var wheel_context: Dictionary = {}

## 正式輪盤美術貼圖（res://assets/ui/wheel/，若缺檔則自動降級純程式繪製）
var _tex_base_5: Texture2D = null
var _tex_hl_5: Texture2D = null
var _tex_base_3: Texture2D = null
var _tex_hl_3: Texture2D = null
var _weapon_icons: Array[Texture2D] = []
var _rts_cmd_icons: Array[Texture2D] = []
var _rts_res_icons: Array[Texture2D] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_to_group("radial_weapon_wheel")
	_load_wheel_textures()
	GameEvents.weapon_wheel_toggled.connect(_on_legacy_weapon_wheel_toggled)
	GameEvents.radial_wheel_toggled.connect(_on_radial_wheel_toggled)
	GameEvents.weapon_switched.connect(func(wid: int, _wname: String) -> void: current_weapon_id = wid)


func _load_wheel_textures() -> void:
	_tex_base_5 = _try_load_tex("res://assets/ui/wheel/ui_wheel_base_5.png")
	_tex_hl_5 = _try_load_tex("res://assets/ui/wheel/ui_wheel_sector_5_highlight.png")
	_tex_base_3 = _try_load_tex("res://assets/ui/wheel/ui_wheel_base_3.png")
	_tex_hl_3 = _try_load_tex("res://assets/ui/wheel/ui_wheel_sector_3_highlight.png")
	_weapon_icons = [
		_try_load_tex("res://assets/ui/wheel/icon_weapon_0_katana.png"),
		_try_load_tex("res://assets/ui/wheel/icon_weapon_1_scepter_shield.png"),
		_try_load_tex("res://assets/ui/wheel/icon_weapon_2_spear.png"),
		_try_load_tex("res://assets/ui/wheel/icon_weapon_3_crossbow.png"),
		_try_load_tex("res://assets/ui/wheel/icon_weapon_4_rapier_buckler.png"),
	]
	_rts_cmd_icons = _slice_strip("res://assets/ui/wheel/icon_rts_command_pack.png", 3)
	_rts_res_icons = _slice_strip("res://assets/ui/wheel/icon_rts_resonance_pack.png", 5)


func _try_load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _slice_strip(path: String, count: int) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var tex: Texture2D = _try_load_tex(path)
	if tex == null or count <= 0:
		return out
	var fw: float = float(tex.get_width()) / float(count)
	var fh: float = float(tex.get_height())
	for i in range(count):
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(fw * float(i), 0.0, fw, fh)
		out.append(at)
	return out


func _get_sector_icon(index: int) -> Texture2D:
	if wheel_mode == "rts_command":
		return _rts_cmd_icons[index] if index >= 0 and index < _rts_cmd_icons.size() else null
	if wheel_mode == "rts_resonance":
		# 舊 5 格圖包索引對應：0槍 1弓 2盾 3騎 4刺；新 6 格順時針為 0槍 1弓 2聖焰法師(暫代程式紋章) 3盾 4騎 5刺
		var pack_map: Array[int] = [0, 1, -1, 2, 3, 4]
		if index >= 0 and index < pack_map.size():
			var pi: int = pack_map[index]
			if pi >= 0 and pi < _rts_res_icons.size():
				return _rts_res_icons[pi]
		return null
	return _weapon_icons[index] if index >= 0 and index < _weapon_icons.size() else null


func _process(_delta: float) -> void:
	if not is_open:
		return
	hovered_sector = compute_sector_at_mouse()
	queue_redraw()


func _on_legacy_weapon_wheel_toggled(open_state: bool, screen_pos: Vector2) -> void:
	_apply_wheel_state(open_state, screen_pos, "weapon", {})


func _on_radial_wheel_toggled(open_state: bool, screen_pos: Vector2, mode: String, context: Dictionary) -> void:
	_apply_wheel_state(open_state, screen_pos, mode, context)


func _apply_wheel_state(open_state: bool, screen_pos: Vector2, mode: String, context: Dictionary) -> void:
	is_open = open_state
	visible = open_state
	wheel_mode = mode if not mode.is_empty() else "weapon"
	wheel_context = context
	if open_state:
		var vp_size: Vector2 = get_viewport_rect().size
		wheel_center = Vector2(
			clampf(screen_pos.x, OUTER_RADIUS + 14.0, maxf(OUTER_RADIUS + 14.0, vp_size.x - OUTER_RADIUS - 14.0)),
			clampf(screen_pos.y, OUTER_RADIUS + 14.0, maxf(OUTER_RADIUS + 14.0, vp_size.y - OUTER_RADIUS - 14.0))
		)
		hovered_sector = compute_sector_at_mouse()
		queue_redraw()
	else:
		hovered_sector = -1


func _get_sector_defs() -> Array[Dictionary]:
	match wheel_mode:
		"rts_resonance":
			return RTS_RESONANCE_SECTORS
		"rts_command":
			return RTS_COMMAND_SECTORS
		_:
			return WEAPON_SECTORS


## 依目前滑鼠位置或手把搖桿（deadzone = 0.20）計算對應格索引（0..N-1）；中心 20px 死區回傳 -1
func compute_sector_at_mouse() -> int:
	var defs: Array[Dictionary] = _get_sector_defs()
	var count: int = defs.size()
	if count <= 0:
		return -1
	var step_deg: float = 360.0 / float(count)

	# 手把右搖桿優先（若已連接手把且推動幅度 >= 0.20，支援 RTS 0.1x Unscaled 即時快選）
	var joy_vec: Vector2 = _get_gamepad_stick_vector()
	if joy_vec.length() >= GAMEPAD_STICK_DEADZONE:
		var joy_ang: float = fposmod(atan2(joy_vec.y, joy_vec.x) + PI * 0.5 + deg_to_rad(step_deg * 0.5), TAU)
		return int(floor(joy_ang / deg_to_rad(step_deg))) % count

	var delta_vec: Vector2 = get_viewport().get_mouse_position() - wheel_center
	if delta_vec.length() < DEADZONE_RADIUS:
		return -1
	var angle: float = fposmod(atan2(delta_vec.y, delta_vec.x) + PI * 0.5 + deg_to_rad(step_deg * 0.5), TAU)
	return int(floor(angle / deg_to_rad(step_deg))) % count


func _get_gamepad_stick_vector() -> Vector2:
	# Xbox v1.1 定案：RB + 左蘑菇頭選格（左搖桿優先，右搖桿備援）
	var l_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if l_vec.length() >= GAMEPAD_STICK_DEADZONE:
		return l_vec
	var r_vec: Vector2 = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if r_vec.length() >= GAMEPAD_STICK_DEADZONE:
		return r_vec
	return Vector2.ZERO


## 取得目前指向扇區之完整資料字典（若在死區則回傳空字典）
func get_selected_payload() -> Dictionary:
	var idx: int = compute_sector_at_mouse()
	var defs: Array[Dictionary] = _get_sector_defs()
	if idx < 0 or idx >= defs.size():
		return {}
	return defs[idx]


func _is_sector_enabled(def: Dictionary) -> bool:
	if wheel_mode != "rts_resonance":
		return true
	var res_now: float = float(wheel_context.get("resonance", 0.0))
	var cost: float = float(def.get("cost", 40.0))
	var counts: Dictionary = wheel_context.get("alive_counts", {}) as Dictionary
	var alive: int = int(counts.get(str(def.get("id", "")), 0))
	return res_now >= cost and alive >= 1


func _draw() -> void:
	if not is_open:
		return

	var defs: Array[Dictionary] = _get_sector_defs()
	var count: int = defs.size()
	if count <= 0:
		return
	var step_deg: float = 360.0 / float(count)

	# 依模式區分外框主色調
	var ring_color: Color = Color(0.92, 0.86, 0.65, 0.88)
	var center_title: String = "武器"
	if wheel_mode == "rts_resonance":
		ring_color = Color(0.45, 0.88, 1.0, 0.92)
		center_title = "共鳴"
	elif wheel_mode == "rts_command":
		ring_color = Color(0.42, 1.0, 0.72, 0.92)
		center_title = "命令"

	# 背景外圓底盤（6 格共鳴輪盤採精確 60° 程式底盤；5 格武器與 3 格命令沿用正式輪盤貼圖）
	var base_tex: Texture2D = null
	var hl_tex: Texture2D = null
	if wheel_mode == "rts_command":
		base_tex = _tex_base_3
		hl_tex = _tex_hl_3
	elif wheel_mode == "weapon":
		base_tex = _tex_base_5
		hl_tex = _tex_hl_5
	var base_sz: float = OUTER_RADIUS * 2.20
	if base_tex != null:
		draw_texture_rect(base_tex, Rect2(wheel_center - Vector2(base_sz, base_sz) * 0.5, Vector2(base_sz, base_sz)), false, Color(1.0, 1.0, 1.0, 0.94))
	else:
		draw_circle(wheel_center, OUTER_RADIUS, Color(0.07, 0.09, 0.14, 0.88))

	# 繪製扇區高亮（扇區 0 基準 -90° = 12 點鐘正上方，順時針每格 +step_deg）
	for i in range(count):
		var def: Dictionary = defs[i]
		var start_deg: float = -90.0 - step_deg * 0.5 + float(i) * step_deg
		var end_deg: float = start_deg + step_deg
		var is_hovered: bool = (i == hovered_sector)
		var enabled: bool = _is_sector_enabled(def)
		var is_current: bool = (wheel_mode == "weapon" and int(def.get("id", -1)) == current_weapon_id)

		if is_hovered or is_current:
			if hl_tex != null:
				var rot_rad: float = deg_to_rad(float(i) * step_deg)
				var hl_mod: Color
				if not enabled:
					hl_mod = Color(0.85, 0.30, 0.30, 0.55)
				elif is_hovered:
					hl_mod = Color(1.12, 1.08, 1.0, 0.96)
				else:
					hl_mod = Color(0.80, 0.90, 1.0, 0.52)
				draw_set_transform(wheel_center, rot_rad, Vector2.ONE)
				draw_texture_rect(hl_tex, Rect2(-Vector2(base_sz, base_sz) * 0.5, Vector2(base_sz, base_sz)), false, hl_mod)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				var fill_col: Color
				if not enabled:
					fill_col = Color(0.45, 0.16, 0.16, 0.36)
				elif is_hovered:
					fill_col = Color(0.32, 0.82, 1.0, 0.48) if wheel_mode == "rts_resonance" else (
						Color(0.32, 0.92, 0.58, 0.45) if wheel_mode == "rts_command" else Color(0.95, 0.78, 0.28, 0.46)
					)
				else:
					fill_col = Color(0.35, 0.65, 0.95, 0.28)
				_draw_sector_polygon(wheel_center, DEADZONE_RADIUS, OUTER_RADIUS, deg_to_rad(start_deg), deg_to_rad(end_deg), fill_col)

		if base_tex == null:
			var rad: float = deg_to_rad(start_deg)
			var p_in: Vector2 = wheel_center + Vector2(cos(rad), sin(rad)) * DEADZONE_RADIUS
			var p_out: Vector2 = wheel_center + Vector2(cos(rad), sin(rad)) * OUTER_RADIUS
			draw_line(p_in, p_out, Color(0.82, 0.88, 0.95, 0.45), 1.5, true)

	# 外框與中心死區圓（共鳴模式下略放大圓心區以便單行顯示「兵種  100%/+XX%/×0」）
	var hub_r: float = 34.0 if wheel_mode == "rts_resonance" else DEADZONE_RADIUS
	draw_arc(wheel_center, OUTER_RADIUS, 0.0, TAU, 48, ring_color, 2.2, true)
	draw_circle(wheel_center, hub_r, Color(0.11, 0.13, 0.19, 0.96))
	draw_arc(wheel_center, hub_r, 0.0, TAU, 32, ring_color, 1.6, true)

	var font: Font = ThemeDB.fallback_font
	if wheel_mode == "rts_resonance":
		# 圓心區僅於懸停／選中顯示一行：「槍兵  100%」/「槍兵  +10%..+40%」/「槍兵  ×0」
		if hovered_sector >= 0 and hovered_sector < count:
			var hdef: Dictionary = defs[hovered_sector]
			var hcounts: Dictionary = wheel_context.get("alive_counts", {}) as Dictionary
			var halive: int = int(hcounts.get(str(hdef.get("id", "")), 0))
			var hname: String = str(hdef.get("label", ""))
			var hstat: String = "×0" if halive <= 0 else ("100%" if halive == 1 else "+%d%%" % (mini(halive - 1, 4) * 10))
			var hub_line: String = "%s  %s" % [hname, hstat]
			var hcol: Color = Color(0.65, 0.65, 0.70, 0.85) if halive <= 0 else (Color(1.0, 0.90, 0.35, 1.0) if halive >= 5 else Color(0.88, 0.97, 1.0, 1.0))
			var hsz: Vector2 = font.get_string_size(hub_line, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			draw_string(font, wheel_center - Vector2(hsz.x * 0.5, -hsz.y * 0.25), hub_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, hcol)
		else:
			var c_size: Vector2 = font.get_string_size(center_title, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			draw_string(font, wheel_center - Vector2(c_size.x * 0.5, -c_size.y * 0.25), center_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ring_color)
	else:
		var c_size: Vector2 = font.get_string_size(center_title, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		draw_string(font, wheel_center - Vector2(c_size.x * 0.5, -c_size.y * 0.25), center_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ring_color)

	# 各扇區繪製
	for i in range(count):
		var def: Dictionary = defs[i]
		var enabled: bool = _is_sector_enabled(def)
		var mid_rad: float = deg_to_rad(-90.0 + float(i) * step_deg)
		var icon_tex: Texture2D = _get_sector_icon(i)

		if wheel_mode == "rts_resonance":
			# v5.1 極簡 4 元素：① 中央高對比兵種圖示 ② 右上 ×N 徽章（N>=5 亮金框） ③ 下方消耗數字 ④ 右下操作模式小圖示
			var counts: Dictionary = wheel_context.get("alive_counts", {}) as Dictionary
			var res_now: float = float(wheel_context.get("resonance", 0.0))
			var alive: int = int(counts.get(str(def.get("id", "")), 0))
			var cost: int = int(def.get("cost", 30))
			var mode_icon: String = str(def.get("mode_icon", "◎"))
			var cell_center: Vector2 = wheel_center + Vector2(cos(mid_rad), sin(mid_rad)) * 82.0

			# ① 中央高對比兵種圖示（聖焰法師暫以高對比雙環火焰紋章代替）
			var isz: float = 36.0 if i == hovered_sector else 32.0
			var imod: Color = Color(0.42, 0.44, 0.48, 0.55) if alive <= 0 else (
				Color(0.68, 0.68, 0.72, 0.80) if res_now < float(cost) else (Color(1.16, 1.12, 0.96, 1.0) if i == hovered_sector else Color.WHITE)
			)
			if icon_tex != null:
				draw_texture_rect(icon_tex, Rect2(cell_center - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, imod)
			else:
				var flame_col: Color = Color(0.55, 0.56, 0.60, 0.65) if alive <= 0 else Color(0.42, 0.95, 1.0, 0.96)
				draw_circle(cell_center, 14.0, Color(0.10, 0.16, 0.24, 0.90))
				draw_arc(cell_center, 14.0, 0.0, TAU, 20, flame_col, 2.2, true)
				var ftxt: String = "焰"
				var fsz: Vector2 = font.get_string_size(ftxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
				draw_string(font, cell_center - Vector2(fsz.x * 0.5, -fsz.y * 0.28), ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.90, 0.35, 1.0) if alive > 0 else flame_col)

			# ② 右上 ×N 徽章（N >= 5 亮金框，N == 0 灰暗 ×0）
			var badge_pos: Vector2 = cell_center + Vector2(18.0, -16.0)
			var badge_txt: String = "×%d" % alive
			var badge_rect := Rect2(badge_pos - Vector2(14.0, 9.0), Vector2(28.0, 17.0))
			var badge_bg: Color = Color(0.14, 0.14, 0.17, 0.92) if alive <= 0 else (Color(0.28, 0.20, 0.05, 0.95) if alive >= 5 else Color(0.10, 0.18, 0.26, 0.92))
			var badge_border: Color = Color(0.42, 0.44, 0.48, 0.65) if alive <= 0 else (Color(1.0, 0.86, 0.25, 1.0) if alive >= 5 else Color(0.55, 0.85, 0.98, 0.80))
			draw_rect(badge_rect, badge_bg, true)
			draw_rect(badge_rect, badge_border, false, 1.8 if alive >= 5 else 1.1)
			var bsz: Vector2 = font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(font, badge_pos - Vector2(bsz.x * 0.5, -bsz.y * 0.28), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.58, 0.58, 0.62, 0.85) if alive <= 0 else (Color(1.0, 0.94, 0.45, 1.0) if alive >= 5 else Color(0.92, 0.97, 1.0, 1.0)))

			# ③ 下方消耗數字（共鳴不足轉紅鎖死）
			var cost_txt: String = "%d" % cost
			var cost_col: Color = Color(1.0, 0.32, 0.32, 0.98) if res_now < float(cost) else (Color(0.52, 0.54, 0.58, 0.72) if alive <= 0 else Color(0.95, 0.96, 1.0, 0.96))
			var csz: Vector2 = font.get_string_size(cost_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			draw_string(font, cell_center + Vector2(-csz.x * 0.5, 25.0), cost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, cost_col)

			# ④ 右下操作模式小圖示（◎ / ◯ / ⟶）
			var mcol: Color = Color(0.50, 0.52, 0.56, 0.65) if alive <= 0 else Color(0.65, 0.95, 1.0, 0.95)
			draw_string(font, cell_center + Vector2(13.0, 24.0), mode_icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, mcol)
			continue

		var pos: Vector2 = wheel_center + Vector2(cos(mid_rad), sin(mid_rad)) * (LABEL_RADIUS if icon_tex != null else 76.0)
		if icon_tex != null:
			var icon_pos: Vector2 = wheel_center + Vector2(cos(mid_rad), sin(mid_rad)) * ICON_RADIUS
			var isz: float = 40.0 if i == hovered_sector else 34.0
			var imod: Color = Color(0.45, 0.45, 0.50, 0.65) if not enabled else (Color(1.15, 1.12, 0.95, 1.0) if i == hovered_sector else Color.WHITE)
			draw_texture_rect(icon_tex, Rect2(icon_pos - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, imod)

		var main_txt: String = str(def.get("label", ""))
		var sub_txt: String = str(def.get("sub", ""))
		var main_col: Color = Color(0.55, 0.56, 0.60, 0.72) if not enabled else (Color(1.0, 0.97, 0.72, 1.0) if i == hovered_sector else Color(0.92, 0.95, 1.0, 0.95))
		var main_sz: Vector2 = font.get_string_size(main_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
		draw_string(font, pos - Vector2(main_sz.x * 0.5, 2.0), main_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, main_col)

		if not sub_txt.is_empty():
			var sub_col: Color = Color(0.75, 0.85, 0.92, 0.88) if enabled else Color(0.78, 0.42, 0.42, 0.82)
			var sub_sz: Vector2 = font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(font, pos + Vector2(-sub_sz.x * 0.5, 13.0), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, sub_col)


func _draw_sector_polygon(center: Vector2, r_in: float, r_out: float, a0: float, a1: float, col: Color) -> void:
	var steps: int = 12
	var pts := PackedVector2Array()
	for s in range(steps + 1):
		var a: float = lerpf(a0, a1, float(s) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_out)
	for s in range(steps, -1, -1):
		var a: float = lerpf(a0, a1, float(s) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * r_in)
	draw_colored_polygon(pts, col)
