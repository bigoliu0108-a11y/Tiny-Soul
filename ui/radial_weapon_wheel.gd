class_name RadialWeaponWheel
extends Control
## Shift 長按展開之 5 格圓形武器輪盤（對齊企劃書 3.2 / 8.2 節）
## - 正上方起順時針 0～4（各 72°）：0 武士刀、1 權杖+盾、2 長矛、3 十字弓、4 細劍+盾槍
## - 中心 20px 死區（不切換）
## - MOUSE_FILTER_IGNORE 不阻斷角色移動

const DEADZONE_RADIUS: float = 20.0
const OUTER_RADIUS: float = 112.0
const LABEL_RADIUS: float = 72.0
const SECTOR_COUNT: int = 5
const WEAPON_LABELS: Array[String] = [
	"0: 武士刀",
	"1: 權杖+盾",
	"2: 長矛",
	"3: 十字弓",
	"4: 細劍+盾槍",
]

var wheel_center: Vector2 = Vector2.ZERO
var hovered_sector: int = -1
var current_weapon_id: int = 0
var is_open: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	add_to_group("radial_weapon_wheel")
	GameEvents.weapon_wheel_toggled.connect(_on_wheel_toggled)
	GameEvents.weapon_switched.connect(func(wid: int, _wname: String) -> void: current_weapon_id = wid)


func _process(_delta: float) -> void:
	if not is_open:
		return
	hovered_sector = compute_sector_at_mouse()
	queue_redraw()


func _on_wheel_toggled(open_state: bool, screen_pos: Vector2) -> void:
	is_open = open_state
	visible = open_state
	if open_state:
		var vp_size: Vector2 = get_viewport_rect().size
		wheel_center = Vector2(
			clampf(screen_pos.x, OUTER_RADIUS + 12.0, maxf(OUTER_RADIUS + 12.0, vp_size.x - OUTER_RADIUS - 12.0)),
			clampf(screen_pos.y, OUTER_RADIUS + 12.0, maxf(OUTER_RADIUS + 12.0, vp_size.y - OUTER_RADIUS - 12.0))
		)
		hovered_sector = compute_sector_at_mouse()
		queue_redraw()
	else:
		hovered_sector = -1


## 依目前滑鼠位置計算對應武器格（0～4）；中心 20px 死區回傳 -1
func compute_sector_at_mouse() -> int:
	var delta_vec: Vector2 = get_viewport().get_mouse_position() - wheel_center
	if delta_vec.length() < DEADZONE_RADIUS:
		return -1
	var angle: float = fposmod(atan2(delta_vec.y, delta_vec.x) + PI * 0.5 + deg_to_rad(36.0), TAU)
	return int(floor(angle / deg_to_rad(72.0))) % SECTOR_COUNT


func _draw() -> void:
	if not is_open:
		return

	# 背景外圓底盤
	draw_circle(wheel_center, OUTER_RADIUS, Color(0.08, 0.10, 0.14, 0.78))

	# 繪製 5 個 72° 扇區高亮與分隔線
	for i in range(SECTOR_COUNT):
		var start_deg: float = -90.0 - 36.0 + float(i) * 72.0
		var end_deg: float = start_deg + 72.0
		var is_hovered: bool = (i == hovered_sector)
		var is_current: bool = (i == current_weapon_id)
		if is_hovered or is_current:
			var fill_col: Color = Color(0.95, 0.78, 0.28, 0.45) if is_hovered else Color(0.35, 0.65, 0.95, 0.28)
			_draw_sector_polygon(wheel_center, DEADZONE_RADIUS, OUTER_RADIUS, deg_to_rad(start_deg), deg_to_rad(end_deg), fill_col)

		# 分隔線
		var rad: float = deg_to_rad(start_deg)
		var p_in: Vector2 = wheel_center + Vector2(cos(rad), sin(rad)) * DEADZONE_RADIUS
		var p_out: Vector2 = wheel_center + Vector2(cos(rad), sin(rad)) * OUTER_RADIUS
		draw_line(p_in, p_out, Color(0.85, 0.88, 0.92, 0.45), 1.5, true)

	# 外框與中心 20px 死區圓
	draw_arc(wheel_center, OUTER_RADIUS, 0.0, TAU, 48, Color(0.92, 0.86, 0.65, 0.85), 2.0, true)
	draw_circle(wheel_center, DEADZONE_RADIUS, Color(0.14, 0.16, 0.20, 0.92))
	draw_arc(wheel_center, DEADZONE_RADIUS, 0.0, TAU, 24, Color(0.85, 0.85, 0.85, 0.75), 1.5, true)

	# 各扇區文字標籤
	var font: Font = ThemeDB.fallback_font
	var font_size: int = 13
	for i in range(SECTOR_COUNT):
		var mid_rad: float = deg_to_rad(-90.0 + float(i) * 72.0)
		var pos: Vector2 = wheel_center + Vector2(cos(mid_rad), sin(mid_rad)) * LABEL_RADIUS
		var txt: String = WEAPON_LABELS[i]
		var str_size: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var txt_col: Color = Color(1.0, 0.96, 0.72, 1.0) if i == hovered_sector else Color(0.92, 0.94, 0.98, 0.92)
		draw_string(font, pos - Vector2(str_size.x * 0.5, -str_size.y * 0.25), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, txt_col)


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
