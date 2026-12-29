class_name WeaponRapierBuckler
extends WeaponBase
## #4 細劍+盾槍（v4 技能化重構，對齊企劃書 5.5 節）
## - 雙向量嚴格分離：位移（左鍵 1.85m / 右鍵側滑 1.2m / Q1 2.5m / Q2 2.2m / E 1.6m / R 3.5m）
##   一律透過 action_velocity → hero.move_and_slide() 受 Layer 1 空氣牆阻擋不穿模；
##   位移取自 WASD move_dir，劍刺與射擊朝向獨立取自滑鼠 aim_dir，嚴禁共用 facing_dir。
## - 左鍵：強化滑步三連刺（0.8x → 0.9x → 1.1x，7.5 耐/段，1.85m 滑步，可隨時取消後搖，可引爆粉塵）。
## - 右鍵：閃步格擋・反手刺擊（1.5s CD 動作結束起算，7.5 耐）：
##   1.2m 無無敵幀側滑 → 0.75s 招架（不可長按）；
##   0.00s～0.50s 嚴格真實時間精準招架（免傷斷敵招含首領、回共鳴 +5、裝填「高壓特彈」、自動免費反刺 1.2x）；
##   0.50s～0.75s 走完保底裝填「普通黑火藥」（不覆蓋高壓特彈）；切離武器強制清空彈倉。
## - Q：進退交錯步（5.0s CD，12.5 耐）：Q1 前刺 2.5m（0.9x）實際命中至少 1 敵才開 1.5s（time_scale）免費二段窗，
##   Q2 依 WASD 滑步 2.2m（0.8x）；揮空不開窗立即進 5.0s CD；兩段皆可引爆粉塵。
## - E：火藥灑落（6.0s CD，10.0 耐）：±48° 4.2m 散射先結算 1.0x 傷再掛載 6.0s「黑火藥粉塵」防同幀自爆，後座滑退 1.6m；
##   左鍵／右鍵反刺／Q／R 命中帶粉塵敵人炸出 +0.8x 火花爆破（1.5m、is_direct_hit=false、獨立於十字弓 3.0s 鍊金 CD）。
## - R：零距離全彈齊發（10.0s CD，15.0 耐）：清空彈倉（空 2.4x / 普通 2.7x / 高壓 3.2x＋額外共鳴 +9），
##   暈眩 2.2x、強擊退 4.0m、強制引爆範圍內所有粉塵，並向後無敵滑退 3.5m。

signal ammo_chamber_changed(ammo_type: int, ammo_name: String)
signal q_followup_window_changed(remaining: float, max_duration: float)

enum AmmoType {
	EMPTY = 0,
	NORMAL = 1,
	SPECIAL = 2,
}

const AMMO_NAMES: Array[String] = ["空倉", "普通黑火藥", "高壓特彈"]
const THRUST_HALF_ANGLE_DEG: float = 30.0

var ammo: AmmoType = AmmoType.EMPTY
var q_step2_window_timer: float = 0.0

var _move_hit_fired: bool = false
var _step_dir_locked: Vector3 = Vector3.RIGHT     # 僅負責滑步／側滑／後退位移
var _aim_dir_locked: Vector3 = Vector3.RIGHT      # 僅負責劍刺／盾槍射擊朝向
var _step_dist_locked: float = 0.0
var _step_move_dur: float = 0.20

## 右鍵招架狀態（前 0.50s 嚴格走真實時間 unscaled_dt，不受 RTS 0.1x 影響）
var _parry_active: bool = false
var _parry_triggered: bool = false
var _parry_realtime_elapsed: float = 0.0
var _parry_recovery_elapsed: float = 0.0

## E / R 後座滑退狀態（統一走 action_velocity -> hero.move_and_slide() 防穿牆）
var _recoil_sliding: bool = false
var _recoil_timer: float = 0.0
var _recoil_total_dur: float = 0.22
var _recoil_dist: float = 1.6
var _recoil_dir: Vector3 = Vector3.LEFT


func get_q_step2_window_max() -> float:
	return data.get_param("q_step_2_window", 1.5) if data != null else 1.5


func _set_ammo(new_ammo: AmmoType) -> void:
	if ammo == new_ammo:
		return
	ammo = new_ammo
	ammo_chamber_changed.emit(int(ammo), AMMO_NAMES[int(ammo)])
	emit_hud_telemetry()


func _set_q_step2_window(val: float) -> void:
	var clamped: float = maxf(0.0, val)
	var changed: bool = absf(clamped - q_step2_window_timer) > 0.001
	q_step2_window_timer = clamped
	if changed:
		q_followup_window_changed.emit(q_step2_window_timer, get_q_step2_window_max())


func _reset_transient_state() -> void:
	super._reset_transient_state()
	_move_hit_fired = false
	_parry_active = false
	_parry_triggered = false
	_parry_realtime_elapsed = 0.0
	_parry_recovery_elapsed = 0.0
	_recoil_sliding = false
	_recoil_timer = 0.0


func on_equip() -> void:
	super.on_equip()
	ammo_chamber_changed.emit(int(ammo), AMMO_NAMES[int(ammo)])
	q_followup_window_changed.emit(q_step2_window_timer, get_q_step2_window_max())
	emit_hud_telemetry()


func on_unequip() -> void:
	# 企劃書 5.5 節：F 鍵切離細劍時強制清空彈藥與未使用的 Q 二段窗
	if q_step2_window_timer > 0.0:
		_set_q_step2_window(0.0)
		start_cooldown("q")
	_set_ammo(AmmoType.EMPTY)
	super.on_unequip()


func on_rts_mode_entered() -> void:
	# 切入 RTS 時維持招架真實時間邏輯與既有狀態，不破壞彈倉
	pass


func reset_all_cooldowns() -> void:
	super.reset_all_cooldowns()
	_set_q_step2_window(0.0)
	_set_ammo(AmmoType.EMPTY)
	emit_hud_telemetry()


func on_dodge_started() -> void:
	if current_move_id in ["rmb_sidestep", "rmb_parry", "rmb_counter_thrust"]:
		start_cooldown("rmb")
	super.on_dodge_started()
	emit_hud_telemetry()


func on_interrupted() -> void:
	if current_move_id in ["rmb_sidestep", "rmb_parry", "rmb_counter_thrust"]:
		start_cooldown("rmb")
	super.on_interrupted()
	emit_hud_telemetry()


func handle_input(_delta: float) -> void:
	var inp: Dictionary = poll_skill_inputs()

	# 1. R 鍵：零距離・黑火藥全彈齊發（可取消左鍵普攻後搖）
	if bool(inp["r_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("r"):
			_start_r_barrage()
		return

	# 2. E 鍵：火藥灑落・粉塵附著（可取消左鍵普攻後搖）
	if bool(inp["e_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("e"):
			_start_e_powder_scatter()
		return

	# 3. Q 鍵：進退交錯步（二段窗開啟時 0 耐免費發動 Q2；否則發動 Q1）
	if bool(inp["q_just"]):
		if can_cancel_for_skill_or_dodge():
			if q_step2_window_timer > 0.0:
				_start_q_step_2()
				return
			if not is_skill_on_cooldown("q"):
				_start_q_step_1()
				return

	# 4. 右鍵：閃步格擋・反手刺擊（不可長按，可取消左鍵普攻後搖）
	if bool(inp["rmb_just"]):
		if can_cancel_for_skill_or_dodge() and not is_skill_on_cooldown("rmb"):
			_start_rmb_sidestep_parry()
		return

	# 5. 左鍵：強化滑步三連刺（60% 預輸入緩衝）
	if bool(inp["light_just"]):
		if is_busy:
			if is_light_combo_action and is_buffer_window_open():
				buffered_input = "light"
			return
		_start_rapier_thrust()


func _consume_buffered_input(input_type: String) -> void:
	if input_type == "light":
		_start_rapier_thrust()


## 依指定距離與平滑減速曲線計算 move_and_slide 速度（積分總位移精準貼合 dist，並受空氣牆阻擋）
func _compute_slide_velocity(dir: Vector3, dist: float, elapsed: float, duration: float) -> Vector3:
	if duration <= 0.001 or elapsed >= duration or dir.length_squared() <= 0.0001:
		return Vector3.ZERO
	# 線性遞減三角形速度剖面：v(t) = (2 * dist / duration) * (1 - t / duration)，積分恰好等於 dist
	var remain_ratio: float = clampf(1.0 - (elapsed / duration), 0.0, 1.0)
	return dir.normalized() * (((2.0 * dist) / duration) * remain_ratio)


## === 左鍵：強化滑步三連刺（1.85m 滑步，0.8x -> 0.9x -> 1.1x）===
func _start_rapier_thrust() -> void:
	var cost: float = data.get_skill_stamina("light", data.light_stamina_cost)
	if not hero.call("spend_stamina", cost):
		return
	combo_step = (combo_step % 3) + 1
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	# 嚴格分離：位移吃 WASD（無方向鍵輸入時沿滑鼠前墊步）；刺擊固定朝滑鼠
	_step_dir_locked = md if md.length_squared() > 0.001 else _aim_dir_locked
	_step_dist_locked = data.get_param("lunge_distance", 1.85)
	_step_move_dur = 0.22
	_move_hit_fired = false

	var move_key: String = "light_%d" % combo_step
	var dur: float = data.get_duration(move_key, 0.42 if combo_step < 3 else 0.48)
	start_action(move_key, &"rapier_combo", dur, false, true)
	spawn_temp_vfx_disc(hero.global_position, 0.55, Color(0.75, 0.88, 1.0, 0.35), 0.16)
	emit_hud_telemetry()


## === 右鍵：閃步格擋・反手刺擊（1.2m 無無敵側滑 -> 0.75s 招架）===
func _start_rmb_sidestep_parry() -> void:
	var cost: float = data.get_skill_stamina("rmb", data.get_param("parry_stamina_cost", 7.5))
	if not hero.call("spend_stamina", cost):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	# 未按 WASD 時預設沿瞄準右側橫滑，保持靈動閃步手感且絕不與 aim_dir 共用
	var fallback_side := Vector3(-_aim_dir_locked.z, 0.0, _aim_dir_locked.x).normalized()
	_step_dir_locked = md if md.length_squared() > 0.001 else fallback_side
	_step_dist_locked = data.get_param("parry_sidestep_dist", 1.2)
	_step_move_dur = data.get_duration("rmb_sidestep", 0.16)
	_parry_active = false
	_parry_triggered = false
	_parry_realtime_elapsed = 0.0
	_parry_recovery_elapsed = 0.0

	# 起手 1.2m 側滑不帶無敵幀（is_invincible_action = false）
	start_action("rmb_sidestep", &"rapier_feint_step", _step_move_dur, false, false)
	spawn_temp_vfx_disc(hero.global_position, 0.65, Color(0.60, 0.88, 1.0, 0.40), 0.16)
	emit_hud_telemetry()


func _enter_rmb_parry_stance() -> void:
	_parry_active = true
	_parry_triggered = false
	_parry_realtime_elapsed = 0.0
	_parry_recovery_elapsed = 0.0
	var total_dur: float = data.get_param("parry_total_duration", 0.75)
	start_action("rmb_parry", &"rapier_parry", total_dur, false, false)
	action_velocity = Vector3.ZERO
	spawn_temp_vfx_disc(hero.global_position, 1.05, Color(0.55, 0.88, 1.0, 0.45), 0.25)
	emit_hud_telemetry()


func _start_rmb_counter_thrust() -> void:
	_aim_dir_locked = get_hero_aim_dir()
	_step_dir_locked = _aim_dir_locked
	_step_dist_locked = 1.10
	_step_move_dur = 0.14
	_move_hit_fired = false
	var dur: float = data.get_duration("rmb_counter_thrust", 0.36)
	start_action("rmb_counter_thrust", &"rapier_combo", dur, false, false)
	is_invincible_action = true # 保護自動反刺出招不被同時落下的多段雜兵打斷
	emit_hud_telemetry()


## === Q：進退交錯步（Q1 命中才開 1.5s 免費 Q2 窗；揮空直接進 5.0s CD）===
func _start_q_step_1() -> void:
	var cost: float = data.get_skill_stamina("q", 12.5)
	if not hero.call("spend_stamina", cost):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	_step_dir_locked = md if md.length_squared() > 0.001 else _aim_dir_locked
	_step_dist_locked = data.get_param("q_step_1_dist", 2.5)
	_step_move_dur = 0.22
	_move_hit_fired = false

	var dur: float = data.get_duration("q_step_1", 0.42)
	start_action("q_step_1", &"rapier_feint_step", dur, false, false)
	spawn_temp_vfx_disc(hero.global_position, 0.75, Color(0.70, 0.94, 1.0, 0.45), 0.18)
	emit_hud_telemetry()


func _start_q_step_2() -> void:
	# Q2 免費（0 耐力），發動瞬間關閉二段窗並啟動 Q 5.0s 冷卻
	_set_q_step2_window(0.0)
	start_cooldown("q")
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	var md: Vector3 = get_hero_move_dir()
	_aim_dir_locked = get_hero_aim_dir()
	# 未按 WASD 時預設向後撤步滑刺，凸顯「進退交錯」手感
	_step_dir_locked = md if md.length_squared() > 0.001 else -_aim_dir_locked
	_step_dist_locked = data.get_param("q_step_2_dist", 2.2)
	_step_move_dur = 0.20
	_move_hit_fired = false

	var dur: float = data.get_duration("q_step_2", 0.40)
	start_action("q_step_2", &"rapier_feint_step", dur, false, false)
	spawn_temp_vfx_disc(hero.global_position, 0.75, Color(1.0, 0.86, 0.48, 0.48), 0.18)
	emit_hud_telemetry()


## === E：火藥灑落・粉塵附著（±48° 4.2m 先傷後掛 6.0s 粉塵防同幀自爆＋後座滑退 1.6m）===
func _start_e_powder_scatter() -> void:
	var cost: float = data.get_skill_stamina("e", 10.0)
	if not hero.call("spend_stamina", cost):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	start_cooldown("e")
	_aim_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_recoil_sliding = false
	_recoil_timer = 0.0

	var dur: float = data.get_duration("e_powder", 0.45)
	start_action("e_powder", &"rapier_powder_scatter", dur, false, false)
	emit_hud_telemetry()


## === R：零距離・黑火藥全彈齊發（空 2.4x / 普通 2.7x / 高壓 3.2x＋共鳴+9，強擊退 4.0m＋無敵滑退 3.5m）===
func _start_r_barrage() -> void:
	var cost: float = data.get_skill_stamina("r", 15.0)
	if not hero.call("spend_stamina", cost):
		return
	if is_busy:
		cancel_current_action_for_override()
	combo_step = 0
	start_cooldown("r")
	_aim_dir_locked = get_hero_aim_dir()
	_move_hit_fired = false
	_recoil_sliding = false
	_recoil_timer = 0.0

	var dur: float = data.get_duration("r_barrage", 0.55)
	start_action("r_barrage", &"rapier_gun_blast", dur, false, false)
	emit_hud_telemetry()


func _tick_weapon(delta: float, unscaled_dt: float) -> void:
	# Q 進退交錯步 1.5s 二段窗（乘算 Engine.time_scale；到期未用則啟動 Q 5.0s CD）
	if q_step2_window_timer > 0.0:
		var next_q2: float = maxf(0.0, q_step2_window_timer - delta)
		_set_q_step2_window(next_q2)
		if q_step2_window_timer <= 0.0:
			start_cooldown("q")
		emit_hud_telemetry()

	if _recoil_sliding:
		_recoil_timer = maxf(0.0, _recoil_timer - delta)
		if _recoil_timer <= 0.0:
			_recoil_sliding = false
			if current_move_id == "r_barrage":
				is_invincible_action = false

	if not is_busy:
		return

	action_elapsed += delta
	match current_move_id:
		"light_1", "light_2", "light_3":
			action_velocity = _compute_slide_velocity(_step_dir_locked, _step_dist_locked, action_elapsed, _step_move_dur)
			var hit_time: float = 0.19 if current_move_id == "light_3" else 0.15
			if not _move_hit_fired and action_elapsed >= hit_time:
				_move_hit_fired = true
				_execute_rapier_strike(current_move_id, data.get_move_mult(current_move_id, 0.8), data.get_resonance_gain("light", 2.0), "細劍滑刺")

		"rmb_sidestep":
			# 1.2m 無無敵幀側滑，走完立即轉入 0.75s 招架窗
			is_invincible_action = false
			action_velocity = _compute_slide_velocity(_step_dir_locked, _step_dist_locked, action_elapsed, _step_move_dur)
			if action_elapsed >= action_duration:
				_enter_rmb_parry_stance()
				return

		"rmb_parry":
			action_velocity = Vector3.ZERO
			var active_win: float = data.get_param("parry_active_window", 0.50)
			var total_dur: float = data.get_param("parry_total_duration", 0.75)
			var recovery_dur: float = maxf(0.05, total_dur - active_win)

			# 前 0.50s 精準招架嚴格採真實時間 unscaled_dt（不受 RTS 0.1x 影響）
			if _parry_realtime_elapsed < active_win:
				_parry_realtime_elapsed += unscaled_dt
				_parry_active = (_parry_realtime_elapsed < active_win) and (not _parry_triggered)
			else:
				_parry_active = false
				_parry_recovery_elapsed += delta
				if _parry_recovery_elapsed >= recovery_dur:
					# 走完 0.75s 保底裝填「普通黑火藥」（不可覆蓋既有的「高壓特彈」）
					if ammo == AmmoType.EMPTY:
						_set_ammo(AmmoType.NORMAL)
					start_cooldown("rmb")
					finish_action()
					emit_hud_telemetry()
					return
			return

		"rmb_counter_thrust":
			action_velocity = _compute_slide_velocity(_step_dir_locked, _step_dist_locked, action_elapsed, _step_move_dur)
			if not _move_hit_fired and action_elapsed >= 0.12:
				_move_hit_fired = true
				_execute_rapier_strike("parry_counter", data.get_move_mult("parry_counter", 1.2), 0.0, "招架反刺")
			if action_elapsed >= action_duration:
				is_invincible_action = false
				start_cooldown("rmb")
				finish_action()
				emit_hud_telemetry()
				return

		"q_step_1":
			action_velocity = _compute_slide_velocity(_step_dir_locked, _step_dist_locked, action_elapsed, _step_move_dur)
			if not _move_hit_fired and action_elapsed >= 0.16:
				_move_hit_fired = true
				var q1_hit: bool = _execute_rapier_strike("q_step_1", data.get_move_mult("q_step_1", 0.9), data.get_resonance_gain("skill", 5.0), "交錯步一段")
				if q1_hit:
					_set_q_step2_window(get_q_step2_window_max())
				else:
					# 防呆：首段揮空不開二段窗，立即啟動 5.0s CD
					_set_q_step2_window(0.0)
					start_cooldown("q")
				emit_hud_telemetry()

		"q_step_2":
			action_velocity = _compute_slide_velocity(_step_dir_locked, _step_dist_locked, action_elapsed, _step_move_dur)
			if not _move_hit_fired and action_elapsed >= 0.15:
				_move_hit_fired = true
				_execute_rapier_strike("q_step_2", data.get_move_mult("q_step_2", 0.8), data.get_resonance_gain("light", 2.0), "交錯步二段")

		"e_powder":
			if _recoil_sliding:
				var elapsed_recoil: float = _recoil_total_dur - _recoil_timer
				action_velocity = _compute_slide_velocity(_recoil_dir, _recoil_dist, elapsed_recoil, _recoil_total_dur)
			else:
				action_velocity = Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.14:
				_move_hit_fired = true
				_fire_e_powder_scatter()

		"r_barrage":
			if _recoil_sliding:
				is_invincible_action = true
				var elapsed_recoil: float = _recoil_total_dur - _recoil_timer
				action_velocity = _compute_slide_velocity(_recoil_dir, _recoil_dist, elapsed_recoil, _recoil_total_dur)
			else:
				action_velocity = Vector3.ZERO
			if not _move_hit_fired and action_elapsed >= 0.16:
				_move_hit_fired = true
				_fire_r_barrage()

	if action_elapsed >= action_duration:
		is_invincible_action = false
		finish_action()


func _execute_rapier_strike(move_key: String, mult: float, res_gain: float, label_prefix: String) -> bool:
	var reach: float = data.primary_range # 2.2m
	var dmg: float = get_hero_base_attack() * mult
	var p0: Vector3 = hero.global_position + Vector3(0.0, 0.85, 0.0)
	var beam_col: Color = Color(1.0, 0.90, 0.55, 0.90) if move_key == "parry_counter" else Color(0.85, 0.95, 1.0, 0.84)
	spawn_temp_vfx_beam(p0, p0 + _aim_dir_locked * reach, 0.22, beam_col, 0.18)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, reach, THRUST_HALF_ANGLE_DEG, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.MELEE, dmg, data.get_stun_mult("melee", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if move_key == "parry_counter":
			pkt.hit_style = "crit"
		if deliver_hit(t, pkt, "%s %.1fx" % [label_prefix, mult]) > 0.0:
			any_hit = true
			_try_detonate_black_powder(t)

	if any_hit and res_gain > 0.0:
		hero.call("add_resonance", res_gain)
	return any_hit


## E 火藥灑落：先結算本體 1.0x 傷害，再掛載 6.0s「黑火藥粉塵」（嚴格防同幀自爆），隨後後座滑退 1.6m
func _fire_e_powder_scatter() -> void:
	var max_range: float = data.get_param("shotgun_range", data.secondary_range)
	var cone_deg: float = data.get_param("shotgun_cone_deg", 48.0)
	var dmg: float = get_hero_base_attack() * data.get_move_mult("e_powder", 1.0)
	var powder_dur: float = data.get_param("powder_duration", 6.0)

	# 視覺：黑火藥粉塵扇形散射與暗灰煙塵
	spawn_temp_vfx_sector(hero.global_position, _aim_dir_locked, max_range + HERO_COLLISION_RADIUS, cone_deg, Color(0.32, 0.28, 0.26, 0.62), 0.30)
	spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 1.5, 1.55, Color(0.24, 0.22, 0.22, 0.68), 0.36)
	spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 2.7, 1.35, Color(0.35, 0.28, 0.22, 0.55), 0.40)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, max_range, cone_deg, true)
	var any_hit: bool = false
	for t in hits:
		# 步驟 1：先結算本體 1.0x 傷害（不觸發火花引爆）
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, data.get_stun_mult("melee", 1.0), true, 0.0)
		pkt.set_source_position(hero.global_position)
		if deliver_hit(t, pkt, "火藥灑落 1.0x") > 0.0:
			any_hit = true
		# 步驟 2：再掛載 6.0s「黑火藥粉塵」（防同幀自爆）
		if is_instance_valid(t) and (not t.has_method("is_alive") or bool(t.call("is_alive"))):
			var sm: StatusManager = t.get_node_or_null("StatusManager") as StatusManager
			if sm != null:
				sm.apply_status("black_powder", powder_dur)

	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))

	# 後座滑退 1.6m（透過 action_velocity -> move_and_slide 受空氣牆阻擋）
	_recoil_sliding = true
	_recoil_total_dur = 0.22
	_recoil_timer = _recoil_total_dur
	_recoil_dist = data.get_param("e_recoil_dist", 1.6)
	_recoil_dir = -_aim_dir_locked


## 黑火藥火花爆破：獨立於十字弓 3.0s 鍊金冷卻，單次附著限爆 1 次並清除粉塵（+0.8x、1.5m、is_direct_hit=false）
func _try_detonate_black_powder(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var sm: StatusManager = target.get_node_or_null("StatusManager") as StatusManager
	if sm == null or not sm.has_status("black_powder"):
		return false

	# 立即清除粉塵，保證每次附著僅爆 1 次
	sm.remove_status("black_powder")
	var blast_center: Vector3 = target.global_position
	var radius: float = data.get_param("powder_spark_radius", 1.5)
	var spark_dmg: float = get_hero_base_attack() * data.get_move_mult("powder_spark", 0.8)

	spawn_temp_vfx_disc(blast_center, radius, Color(1.0, 0.62, 0.16, 0.78), 0.26)
	spawn_temp_vfx_disc(blast_center, radius * 0.55, Color(1.0, 0.94, 0.52, 0.90), 0.18)

	var aoe_hits: Array[Node3D] = query_enemies_in_sector(blast_center, Vector3.RIGHT, radius, 180.0, false)
	for enemy in aoe_hits:
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.has_method("is_alive") and not bool(enemy.call("is_alive")):
			continue
		var spark_pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.GROUND_AOE, spark_dmg, 0.0, false, 0.0)
		spark_pkt.set_source_position(blast_center)
		spark_pkt.hit_style = "crit"
		# 直接呼叫 receive_damage（繞過本段普攻／技能的 hit_targets 去重），確保被擊中目標本人也能吃到 +0.8x 火花爆破
		if enemy.has_method("receive_damage"):
			enemy.call("receive_damage", spark_pkt)
			if enemy.has_method("set_last_hit_note"):
				enemy.call("set_last_hit_note", "黑火藥火花 +0.8x")
	return true


## R 零距離・黑火藥全彈齊發：清空彈倉（空 2.4x / 普通 2.7x / 高壓 3.2x＋共鳴+9），強制引爆所有殘留粉塵＋強擊退 4.0m＋無敵滑退 3.5m
func _fire_r_barrage() -> void:
	var fired_ammo: AmmoType = ammo
	_set_ammo(AmmoType.EMPTY)

	var mult: float = data.get_move_mult("r_empty", 2.4)
	var tag: String = "全彈齊發(空倉) 2.4x"
	if fired_ammo == AmmoType.NORMAL:
		mult = data.get_move_mult("r_normal", 2.7)
		tag = "全彈齊發(黑火藥) 2.7x"
	elif fired_ammo == AmmoType.SPECIAL:
		mult = data.get_move_mult("r_special", 3.2)
		tag = "全彈齊發(高壓特彈) 3.2x"

	var max_range: float = data.get_param("shotgun_range", data.secondary_range)
	var cone_deg: float = data.get_param("shotgun_cone_deg", 48.0)
	var stun_mult: float = data.get_stun_mult("r_barrage", 2.2)
	var kb_dist: float = data.get_param("r_knockback_dist", 4.0)
	var dmg: float = get_hero_base_attack() * mult

	# 視覺：±48° 寬扇形＋7 道擴散彈片＋濃白黑火藥煙霧
	var muzzle: Vector3 = hero.global_position + Vector3(0.0, 0.9, 0.0) + _aim_dir_locked * 0.55
	var sector_col: Color = Color(1.0, 0.82, 0.30, 0.62) if fired_ammo == AmmoType.SPECIAL else Color(1.0, 0.72, 0.42, 0.50)
	spawn_temp_vfx_sector(hero.global_position, _aim_dir_locked, max_range + HERO_COLLISION_RADIUS, cone_deg, sector_col, 0.30)
	var pellets: int = int(data.get_param("shotgun_pellet_beams", 7.0))
	for i in range(pellets):
		var frac: float = (float(i) / float(maxi(1, pellets - 1))) * 2.0 - 1.0
		var pellet_dir: Vector3 = _aim_dir_locked.rotated(Vector3.UP, deg_to_rad(frac * cone_deg * 0.9))
		spawn_temp_vfx_beam(muzzle, muzzle + pellet_dir * max_range, 0.13, Color(1.0, 0.94, 0.65, 0.90), 0.20)
	spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 1.2, 1.90, Color(0.96, 0.96, 0.96, 0.75), 0.40)
	spawn_temp_vfx_disc(hero.global_position + _aim_dir_locked * 2.3, 1.45, Color(0.90, 0.90, 0.90, 0.58), 0.44)

	var hits: Array[Node3D] = query_enemies_in_sector(hero.global_position, _aim_dir_locked, max_range, cone_deg, true)
	var any_hit: bool = false
	for t in hits:
		var pkt := DamagePacket.create(hero, "player", DamagePacket.AttackType.PROJECTILE, dmg, stun_mult, true, kb_dist)
		pkt.set_source_position(hero.global_position)
		pkt.hit_style = "crit"
		if deliver_hit(t, pkt, tag) > 0.0:
			any_hit = true
		# 強制引爆範圍內所有殘留黑火藥粉塵
		_try_detonate_black_powder(t)

	if any_hit:
		hero.call("add_resonance", data.get_resonance_gain("skill", 5.0))
		if fired_ammo == AmmoType.SPECIAL:
			hero.call("add_resonance", data.get_resonance_gain("r_special", 9.0))

	# 極限後座無敵滑退 3.5m（走 move_and_slide() 受 Layer 1 空氣牆阻擋）
	_recoil_sliding = true
	_recoil_total_dur = 0.28
	_recoil_timer = _recoil_total_dur
	_recoil_dist = data.get_param("r_recoil_dist", 3.5)
	_recoil_dir = -_aim_dir_locked
	is_invincible_action = true


## 右鍵 0.00s～0.50s（真實時間）精準招架：免傷斷敵招（含首領）＋共鳴+5＋裝填高壓特彈＋自動免費反刺 1.2x
func try_intercept_incoming_attack(packet: DamagePacket) -> Dictionary:
	if packet == null or not packet.is_counterable():
		return {"handled": false}
	if current_move_id != "rmb_parry" or not _parry_active or _parry_triggered:
		return {"handled": false}

	_parry_triggered = true
	_parry_active = false
	_set_ammo(AmmoType.SPECIAL)
	hero.call("add_resonance", data.get_resonance_gain("parry_success", 5.0))
	interrupt_attacker(packet.attacker, "PARRY")
	spawn_temp_vfx_disc(hero.global_position, 2.2, Color(0.55, 0.92, 1.0, 0.80), 0.24)
	# 自動免費補出墊步反刺（1.2x）
	_start_rmb_counter_thrust()
	return {"handled": true, "damage_multiplier": 0.0, "no_hitstun": true, "counter_type": "PARRY"}


func fill_weapon_resource() -> void:
	_set_ammo(AmmoType.SPECIAL)


func get_skill_hud_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = super.get_skill_hud_slots()
	for i in range(slots.size()):
		var sk: String = str(slots[i].get("slot", ""))
		if sk == "rmb":
			slots[i]["highlighted"] = _parry_active or current_move_id == "rmb_counter_thrust"
			slots[i]["charges_text"] = "高壓" if ammo == AmmoType.SPECIAL else ("普通" if ammo == AmmoType.NORMAL else "空倉")
		elif sk == "q":
			slots[i]["highlighted"] = q_step2_window_timer > 0.0
			if q_step2_window_timer > 0.0:
				slots[i]["charges_text"] = "二段 %.1fs" % q_step2_window_timer
		elif sk == "r":
			slots[i]["highlighted"] = ammo != AmmoType.EMPTY
			slots[i]["charges_text"] = "3.2x" if ammo == AmmoType.SPECIAL else ("2.7x" if ammo == AmmoType.NORMAL else "2.4x")
	return slots


func get_weapon_resource_state() -> Dictionary:
	return {
		"id": "rapier_chamber",
		"current": float(ammo),
		"max": 2.0,
		"extra": {
			"ammo_type": int(ammo),
			"ammo_name": AMMO_NAMES[int(ammo)],
			"q2_remaining": q_step2_window_timer,
			"q2_max": get_q_step2_window_max(),
			"parry_active": _parry_active,
		}
	}


func get_weapon_status_text() -> String:
	var ammo_str: String = AMMO_NAMES[int(ammo)]
	var r_tag: String = "3.2x" if ammo == AmmoType.SPECIAL else ("2.7x" if ammo == AmmoType.NORMAL else "2.4x")
	if _parry_active:
		return "細劍+盾槍 | [%s] | 精準招架判定中！" % ammo_str
	if q_step2_window_timer > 0.0:
		return "細劍+盾槍 | [%s] | Q 二段免費滑刺 %.1fs | R(%s)" % [ammo_str, q_step2_window_timer, r_tag]
	return "細劍+盾槍 | 彈倉 [%s] | R全彈(%s) | 連段 %d/3" % [ammo_str, r_tag, combo_step]
