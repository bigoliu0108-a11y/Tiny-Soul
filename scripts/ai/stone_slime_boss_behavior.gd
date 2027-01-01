class_name StoneSlimeBossBehavior
extends Node
## 雙階段首領《石怪／黏液巨人》(boss_stone_slime) 專屬技能與階段控制器
## - Phase 1 (HP > 50%)：灰石巨人＋岩縫白絲微光，可用技能 1～4。
## - Phase 2 (HP <= 50%)：外殼崩解切換白絲黏液巨人形態，保留技能 1～4 並解鎖技能 5、6。
## - 所有計時器（前搖、跳躍、導引、冷卻、石頭引爆與黏液池）一律乘算 Engine.time_scale（RTS 0.1x 同步）。

## 雙階段石怪／黏液巨人全技能冷卻倍率（集中常數，預設 2.0x 便於 F5 實測隨時微調）
const BOSS_CD_MULTIPLIER: float = 2.0

var boss: AIUnit = null
var phase: int = 1
var is_busy: bool = false
var _pending_phase2_after_stasis: bool = false
var _pending_shatter: bool = false
var _playing_shatter: bool = false

var _active_skill: String = ""
var _elapsed: float = 0.0
var _duration: float = 0.0
var _windup: float = 0.0
var _fired: bool = false
var _glint_fired: bool = false
var _hold_started: bool = false
var _hold_remaining: float = 0.0
var _leap_takeoff_started: bool = false
var _leap_air_elapsed: float = 0.0
var _skill_frame_spec: Dictionary = {}
var _locked_dir: Vector3 = Vector3.LEFT
var _locked_pos: Vector3 = Vector3.ZERO
var _leap_start_pos: Vector3 = Vector3.ZERO
var _leap_end_pos: Vector3 = Vector3.ZERO

## 技能 6「黏液吞噬」導引連線目標與 3D 白絲連線特效
var _devour_targets: Array[Node3D] = []
var _devour_beams: Array[MeshInstance3D] = []
var _telegraph_vfx: Node3D = null


func setup(p_boss: AIUnit) -> void:
	boss = p_boss
	phase = 1
	is_busy = false


func get_phase_display_title() -> String:
	if phase >= 2:
		return "黏液巨人 [Phase 2]"
	return "石怪巨人 [Phase 1]"


func is_leaping() -> bool:
	return is_busy and _active_skill == "leap_crush" and _leap_takeoff_started and not _fired


## 檢查是否觸發 Phase 1 → Phase 2（HP <= 50%；時間凝滯期間延後；出招中設 _pending_shatter 等該招結束再播完整轉場）
func check_phase_transition() -> void:
	if boss == null or boss.is_dead or phase >= 2:
		return
	if boss.current_hp <= boss.effective_max_hp * 0.5:
		if is_instance_valid(boss.status_manager) and boss.status_manager.has_status("time_stasis"):
			_pending_phase2_after_stasis = true
			return
		_pending_phase2_after_stasis = false
		phase = 2
		var boss_mid_action: bool = is_busy or (not boss._active_action_name.is_empty())
		if boss_mid_action:
			_pending_shatter = true
			boss.switch_stone_slime_to_phase2_visual(true)
		else:
			_start_phase2_shatter()
		if get_tree() != null and get_tree().root.has_node("AudioManager"):
			get_tree().root.get_node("AudioManager").call("notify_boss_phase2")
		_spawn_burst_ring(boss.global_position, 4.5, Color(0.95, 0.98, 1.0, 0.92), 0.55)
		GameEvents.counter_triggered.emit("外殼崩解！黏液巨人覺醒", boss.global_position + Vector3(0.0, 3.0, 0.0))
		ArenaManager.notify_boss_phase2_entered()


func _start_phase2_shatter() -> void:
	if boss == null or boss.is_dead:
		return
	_pending_shatter = false
	_playing_shatter = true
	is_busy = true
	boss.switch_stone_slime_to_phase2_visual(false)


func on_time_stasis_ended() -> void:
	if _pending_phase2_after_stasis and boss != null and not boss.is_dead:
		_pending_phase2_after_stasis = false
		check_phase_transition()


## 被暈眩、冰凍或玩家反制打斷時呼叫（中斷技能 6 導引並清理白絲連線與預警）
func on_interrupted() -> void:
	if _active_skill == "slime_devour" and is_instance_valid(boss):
		GameEvents.counter_triggered.emit("吞噬中斷!", boss.global_position + Vector3(0.0, 2.8, 0.0))
	_finish_skill()


## 嘗試依優先序施放 6 招首領技能；成功啟動回傳 true
func try_cast_skill(target: Node3D, net_dist: float) -> bool:
	if boss == null or boss.is_dead or is_busy or target == null or not is_instance_valid(target):
		return false

	check_phase_transition()

	# P2 技能 6：黏液吞噬（場上有存活石頭且自身受損或就緒時優先導引，拉出 2～3 條白絲連線）
	if phase >= 2 and boss._skill_ready("slime_devour"):
		var stones: Array[Node3D] = _find_nearest_stones(16.0, 3)
		if stones.size() >= 1:
			_start_slime_devour(stones)
			return true

	# P1 技能 4：吼叫引爆（18.0m 內有至少 2 顆非倒數中石頭，或場上有巨石時觸發 3.0s 引爆）
	if boss._skill_ready("roar_detonate"):
		var roar_r: float = boss.data.get_skill_float("roar_detonate", "radius", 18.0)
		var ready_stones: Array[Node3D] = _find_detonatable_stones(roar_r)
		if ready_stones.size() >= 2 or (ready_stones.size() == 1 and ready_stones[0].get("is_giant") == true):
			_start_roar_detonate()
			return true

	# P2 技能 5：白絲黏液牽引（撒出黏液池並裹附範圍內石頭）
	if phase >= 2 and boss._skill_ready("slime_spray") and net_dist <= 9.5:
		_start_slime_spray(target)
		return true

	# P1 技能 1：135° 捶地噴石（中近距 5.5m 內噴出 8 顆小石頭）
	if boss._skill_ready("stone_slam_spray") and net_dist <= 5.8:
		_start_stone_slam_spray(target)
		return true

	# P1 技能 2：巨石投擲（WL6-2：首領模式且 boss_hero_focus 開啟時永遠瞄準主角，主角死亡才例外）
	if boss._skill_ready("boulder_throw"):
		var throw_tgt: Node3D = _get_hero_focus_target_or_null()
		if throw_tgt == null:
			throw_tgt = _find_farthest_ally(18.5)
		if throw_tgt != null:
			_start_boulder_throw(throw_tgt)
			return true

	# P1 技能 3：跳躍重壓（WL6-2：首領模式且 boss_hero_focus 開啟時永遠瞄準主角，主角死亡才例外）
	if boss._skill_ready("leap_crush"):
		var leap_tgt: Node3D = _get_hero_focus_target_or_null()
		if leap_tgt == null:
			leap_tgt = target
		var leap_dist: float = boss._compute_net_distance(leap_tgt) if leap_tgt != null else net_dist
		if leap_tgt != null and leap_dist >= 2.2 and leap_dist <= 15.0:
			_start_leap_crush(leap_tgt)
			return true

	return false


func tick(delta: float) -> void:
	if boss == null or boss.is_dead:
		_playing_shatter = false
		_pending_shatter = false
		_finish_skill()
		return
	check_phase_transition()
	if _playing_shatter:
		# 播放 phase2_shatter 期間鎖死移動與出招（is_busy=true），播完才回 p2_idle
		boss._move_with_velocity(Vector3.ZERO)
		var sp_sh: AnimatedSprite3D = boss._anim_sprite if is_instance_valid(boss) else null
		if not is_instance_valid(sp_sh) or sp_sh.animation != &"phase2_shatter" or not sp_sh.is_playing():
			_playing_shatter = false
			is_busy = false
		return
	if not is_busy:
		if _pending_shatter and boss._active_action_name.is_empty():
			_start_phase2_shatter()
		return

	_elapsed += delta

	# 動畫判定幀驅動 ＋ Anticipation Hold（舉手頂點停格 0.35～0.42s → 快速砸下進 hit_frame，杜絕動畫結束才扣血）
	var sp: AnimatedSprite3D = boss._anim_sprite if is_instance_valid(boss) else null
	if _active_skill != "slime_devour" and is_instance_valid(sp) and sp.sprite_frames != null:
		if _skill_frame_spec.is_empty():
			_skill_frame_spec = CombatJuice.get_attack_frame_spec("boss_" + _active_skill, false)
		var hold_f: int = int(_skill_frame_spec.get("hold_frame", 1))
		var hit_f: int = int(_skill_frame_spec.get("hit_frame", 3))
		var act_frames: Array = _skill_frame_spec.get("active_frames", [3, 4]) as Array
		var snap_spd: float = float(_skill_frame_spec.get("snap_speed", 1.25))

		if _hold_remaining > 0.0:
			boss._move_with_velocity(Vector3.ZERO)
			_hold_remaining -= delta
			if _hold_remaining <= 0.0:
				sp.speed_scale = snap_spd
				sp.play()
			return

		if not _hold_started and sp.frame >= hold_f:
			_hold_started = true
			_hold_remaining = float(_skill_frame_spec.get("hold_sec", 0.40))
			sp.pause()
			if not _glint_fired:
				_glint_fired = true
				var anim_fps: float = maxf(1.0, sp.sprite_frames.get_animation_speed(sp.animation))
				var snap_to_hit_sec: float = float(maxi(1, hit_f - hold_f)) / (anim_fps * snap_spd)
				var total_lead_sec: float = _hold_remaining + snap_to_hit_sec
				var glint_pos: Vector3 = boss.global_position + _locked_dir * (boss.collision_radius + 0.85) + Vector3(0.0, boss.data.collision_height * boss.special_visual_scale * 0.68, 0.0)
				if bool(_skill_frame_spec.get("counterable", false)):
					CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT_YELLOW, glint_pos, _locked_dir)
					CombatJuice.spawn_parry_timing_ring(glint_pos, total_lead_sec, Color(1.0, 0.90, 0.20, 0.96), 1.85)
				else:
					CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_ENEMY_GLINT, glint_pos, _locked_dir)
			return

		var reached_hit_frame: bool = _hold_started and sp.frame >= hit_f
		var anim_finished: bool = _hold_started and not sp.is_playing()
		match _active_skill:
			"stone_slam_spray":
				boss._move_with_velocity(Vector3.ZERO)
				if not _fired and reached_hit_frame:
					_fired = true
					_clear_telegraph()
					CombatJuice.log_hit_frame("boss_stone_slime", str(sp.animation), sp.frame, act_frames, "stone_slam_spray (YELLOW)")
					CombatJuice.spawn_debug_hitbox_sector(boss.global_position, _locked_dir, boss.data.get_skill_float("stone_slam_spray", "radius", 5.5), 135.0, Color(1.0, 0.90, 0.20, 0.42), 0.18)
					_execute_stone_slam_spray()
				if anim_finished or _elapsed >= _duration + 0.65:
					_finish_skill()
				return
			"boulder_throw":
				boss._move_with_velocity(Vector3.ZERO)
				if not _fired and reached_hit_frame:
					_fired = true
					_clear_telegraph()
					CombatJuice.log_hit_frame("boss_stone_slime", str(sp.animation), sp.frame, act_frames, "boulder_throw (RED)")
					_execute_boulder_throw()
				if anim_finished or _elapsed >= _duration + 0.65:
					_finish_skill()
				return
			"roar_detonate":
				boss._move_with_velocity(Vector3.ZERO)
				if not _fired and reached_hit_frame:
					_fired = true
					_clear_telegraph()
					CombatJuice.log_hit_frame("boss_stone_slime", str(sp.animation), sp.frame, act_frames, "roar_detonate (RED)")
					_execute_roar_detonate()
				if anim_finished or _elapsed >= _duration + 0.65:
					_finish_skill()
				return
			"slime_spray":
				boss._move_with_velocity(Vector3.ZERO)
				if not _fired and reached_hit_frame:
					_fired = true
					_clear_telegraph()
					CombatJuice.log_hit_frame("boss_stone_slime", str(sp.animation), sp.frame, act_frames, "slime_spray (RED)")
					_execute_slime_spray()
				if anim_finished or _elapsed >= _duration + 0.65:
					_finish_skill()
				return
			"leap_crush":
				# 第 2 格起跳（拋物線滯空飛向落點），第 4 格（hit_frame）落地觸發震波傷害，徹底分離起跳與落地判定
				const LEAP_TAKEOFF_FRAME: int = 2
				if not _hold_started or sp.frame < LEAP_TAKEOFF_FRAME:
					boss._move_with_velocity(Vector3.ZERO)
				elif not _fired:
					if not _leap_takeoff_started:
						_leap_takeoff_started = true
						_leap_air_elapsed = 0.0
					_leap_air_elapsed += delta
					var anim_fps_l: float = maxf(1.0, sp.sprite_frames.get_animation_speed(sp.animation))
					var expected_air_dur: float = maxf(0.16, float(maxi(1, hit_f - LEAP_TAKEOFF_FRAME)) / (anim_fps_l * snap_spd))
					var air_t: float = clampf(_leap_air_elapsed / expected_air_dur, 0.0, 1.0)
					if reached_hit_frame:
						air_t = 1.0
					var pos: Vector3 = _leap_start_pos.lerp(_leap_end_pos, air_t)
					boss.global_position = Vector3(pos.x, 0.0, pos.z)
					boss.visual_root.position.y = 4.0 * 3.2 * air_t * (1.0 - air_t)
					if reached_hit_frame:
						_fired = true
						boss.global_position = Vector3(_leap_end_pos.x, 0.0, _leap_end_pos.z)
						boss.visual_root.position.y = 0.0
						_clear_telegraph()
						CombatJuice.log_hit_frame("boss_stone_slime", str(sp.animation), sp.frame, act_frames, "leap_crush landing (RED)")
						CombatJuice.spawn_debug_hitbox_circle(boss.global_position, boss.data.get_skill_float("leap_crush", "radius", 3.2), Color(1.0, 0.22, 0.18, 0.42), 0.20)
						_execute_leap_crush_landing()
				else:
					boss._move_with_velocity(Vector3.ZERO)
				if (_fired and anim_finished) or _elapsed >= _duration + 0.85:
					boss.visual_root.position.y = 0.0
					_finish_skill()
				return

	match _active_skill:
		"stone_slam_spray":
			boss._move_with_velocity(Vector3.ZERO)
			if not _fired and _elapsed >= _windup:
				_fired = true
				_clear_telegraph()
				_execute_stone_slam_spray()
			if _elapsed >= _duration:
				_finish_skill()

		"boulder_throw":
			boss._move_with_velocity(Vector3.ZERO)
			if not _fired and _elapsed >= _windup:
				_fired = true
				_clear_telegraph()
				_execute_boulder_throw()
			if _elapsed >= _duration:
				_finish_skill()

		"leap_crush":
			if _elapsed < _windup:
				boss._move_with_velocity(Vector3.ZERO)
			else:
				var air_dur: float = maxf(0.15, _duration - _windup - 0.25)
				var air_t: float = clampf((_elapsed - _windup) / air_dur, 0.0, 1.0)
				var pos: Vector3 = _leap_start_pos.lerp(_leap_end_pos, air_t)
				boss.global_position = Vector3(pos.x, 0.0, pos.z)
				boss.visual_root.position.y = 4.0 * 3.2 * air_t * (1.0 - air_t)
				if not _fired and air_t >= 1.0:
					_fired = true
					boss.visual_root.position.y = 0.0
					_clear_telegraph()
					_execute_leap_crush_landing()
			if _elapsed >= _duration:
				boss.visual_root.position.y = 0.0
				_finish_skill()

		"roar_detonate":
			boss._move_with_velocity(Vector3.ZERO)
			if not _fired and _elapsed >= _windup:
				_fired = true
				_clear_telegraph()
				_execute_roar_detonate()
			if _elapsed >= _duration:
				_finish_skill()

		"slime_spray":
			boss._move_with_velocity(Vector3.ZERO)
			if not _fired and _elapsed >= _windup:
				_fired = true
				_clear_telegraph()
				_execute_slime_spray()
			if _elapsed >= _duration:
				_finish_skill()

		"slime_devour":
			boss._move_with_velocity(Vector3.ZERO)
			_update_devour_beams()
			if _devour_targets.is_empty():
				GameEvents.counter_triggered.emit("連線石頭全碎！吞噬失敗", boss.global_position + Vector3(0.0, 2.8, 0.0))
				_finish_skill()
				return
			if _elapsed >= _duration:
				_execute_slime_devour_complete()
				_finish_skill()


# === 技能 1：135° 捶地噴石（GROUND_AOE + 噴出 8 顆小石頭）===
func _start_stone_slam_spray(target: Node3D) -> void:
	is_busy = true
	_active_skill = "stone_slam_spray"
	_elapsed = 0.0
	_windup = 0.72
	_duration = 1.15
	_fired = false
	_locked_dir = boss._dir_to(target)
	boss._facing_dir = _locked_dir
	boss._set_skill_cd("stone_slam_spray")
	boss._play_sprite_anim(&"p1_slam")
	var rad: float = boss.data.get_skill_float("stone_slam_spray", "radius", 5.5)
	# 🟡 黃色扇形預警：可精準格擋／招架／看破的近戰重砸
	_spawn_sector_telegraph(boss.global_position, _locked_dir, rad, 135.0, Color(1.0, 0.88, 0.20, 0.14))
	_emit_boss_aoe_warning(boss.global_position + _locked_dir * (rad * 0.45), rad * 0.65)


func _execute_stone_slam_spray() -> void:
	var rad: float = boss.data.get_skill_float("stone_slam_spray", "radius", 5.5)
	var half_deg: float = boss.data.get_skill_float("stone_slam_spray", "arc_deg", 135.0) * 0.5
	var mult: float = boss.data.get_skill_float("stone_slam_spray", "mult", 1.35)
	var stone_cnt: int = int(boss.data.get_skill_float("stone_slam_spray", "stone_count", 8.0))
	var cos_lim: float = cos(deg_to_rad(half_deg))
	var dmg: float = boss._get_effective_damage() * mult

	# 1. 前方 135° GROUND_AOE 捶地傷害
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3: Node3D = node as Node3D
		if boss._compute_net_distance(t3) > rad:
			continue
		var to_t := Vector3(t3.global_position.x - boss.global_position.x, 0.0, t3.global_position.z - boss.global_position.z)
		if to_t.length_squared() > 0.01 and _locked_dir.dot(to_t.normalized()) < cos_lim:
			continue
		# 可防禦反制之近戰重砸（AttackType.MELEE，is_boss_aoe = false → 允許 PARRY / DEFLECT / FORESIGHT）
		var pkt := DamagePacket.create(boss, "enemy", DamagePacket.AttackType.MELEE, dmg, 1.4, true, 2.0)
		pkt.set_source_position(boss.global_position)
		pkt.is_boss_aoe = false
		pkt.damage_cause = "boss_melee"
		if t3.has_method("receive_damage"):
			t3.call("receive_damage", pkt)

	# 2. 朝前方 135° 噴出 8 顆小石頭（落點受 Layer 1 空氣牆限制）
	var parent_node: Node = boss.get_parent()
	for i in range(stone_cnt):
		var frac: float = (float(i) / maxf(1.0, float(stone_cnt - 1))) * 2.0 - 1.0
		var ang: float = deg_to_rad(frac * (half_deg - 6.0) + randf_range(-4.0, 4.0))
		var dir_i: Vector3 = _locked_dir.rotated(Vector3.UP, ang).normalized()
		var dist_i: float = randf_range(3.2, 9.2)
		var dest: Vector3 = _clamp_to_air_wall(boss.global_position + dir_i * dist_i, DestructibleStone.SMALL_RADIUS)
		DestructibleStone.spawn_stone(parent_node, boss.global_position + _locked_dir * 0.8, dest, false, boss, randf_range(0.42, 0.64), randf_range(1.6, 2.6))

	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_BOSS_SLAM_ARC_YELLOW, boss.global_position + _locked_dir * 1.6 + Vector3(0.0, 0.5, 0.0), _locked_dir)
	_spawn_burst_ring(boss.global_position + _locked_dir * 1.4, rad * 0.72, Color(0.95, 0.52, 0.22, 0.75), 0.32)


# === 技能 2：巨石投擲（鎖定遠程，投擲 4 倍大巨石＋落地 AOE 與緩速）===
func _start_boulder_throw(target: Node3D) -> void:
	is_busy = true
	_active_skill = "boulder_throw"
	_elapsed = 0.0
	_windup = 0.62
	_duration = 1.02
	_fired = false
	_locked_pos = _clamp_to_air_wall(target.global_position, DestructibleStone.GIANT_RADIUS)
	_locked_dir = boss._dir_to(target)
	boss._facing_dir = _locked_dir
	boss._set_skill_cd("boulder_throw")
	boss._play_sprite_anim(&"p1_throw")
	var rad: float = boss.data.get_skill_float("boulder_throw", "radius", 2.6)
	# 🔴 紅色預警圈（細外框＋低透明填充）：不可格擋重型砸石
	_spawn_circle_telegraph(_locked_pos, rad, Color(1.0, 0.20, 0.16, 0.11))
	_emit_boss_aoe_warning(_locked_pos, rad)


func _execute_boulder_throw() -> void:
	var rad: float = boss.data.get_skill_float("boulder_throw", "radius", 2.6)
	var mult: float = boss.data.get_skill_float("boulder_throw", "mult", 1.40)
	var slow_dur: float = boss.data.get_skill_float("boulder_throw", "slow_duration", 3.0)
	var dmg: float = boss._get_effective_damage() * mult
	DestructibleStone.spawn_stone(
		boss.get_parent(),
		boss.global_position + _locked_dir * 0.9,
		_locked_pos,
		true,
		boss,
		0.58,
		4.2,
		dmg,
		rad,
		slow_dur
	)


# === 技能 3：跳躍重壓（GROUND_AOE 位移，受空氣牆限制，落地擊退周圍敵方）===
func _start_leap_crush(target: Node3D) -> void:
	is_busy = true
	_active_skill = "leap_crush"
	_elapsed = 0.0
	_windup = 0.65
	_duration = 1.42
	_fired = false
	_leap_start_pos = boss.global_position
	_leap_end_pos = _clamp_to_air_wall(target.global_position, boss.collision_radius + 0.3)
	_locked_dir = boss._dir_to(target)
	boss._facing_dir = _locked_dir
	boss._set_skill_cd("leap_crush")
	boss._play_sprite_anim(&"p1_leap")
	var rad: float = boss.data.get_skill_float("leap_crush", "radius", 3.2)
	# 🔴 紅色預警圈（細外框＋低透明填充）：不可格擋震地跳砸
	_spawn_circle_telegraph(_leap_end_pos, rad, Color(1.0, 0.20, 0.16, 0.11))
	_emit_boss_aoe_warning(_leap_end_pos, rad)


func _execute_leap_crush_landing() -> void:
	var rad: float = boss.data.get_skill_float("leap_crush", "radius", 3.2)
	var mult: float = boss.data.get_skill_float("leap_crush", "mult", 1.50)
	var kb: float = boss.data.get_skill_float("leap_crush", "kb", 3.6)
	var dmg: float = boss._get_effective_damage() * mult

	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var t3: Node3D = node as Node3D
		var tr_v: Variant = t3.get("collision_radius")
		var tr: float = float(tr_v) if tr_v != null else 0.45
		var dist: float = Vector2(t3.global_position.x - boss.global_position.x, t3.global_position.z - boss.global_position.z).length()
		if dist <= rad + tr:
			var pkt := DamagePacket.create(boss, "enemy", DamagePacket.AttackType.GROUND_AOE, dmg, 1.5, true, kb)
			pkt.set_source_position(boss.global_position)
			pkt.is_boss_aoe = true
			pkt.damage_cause = "leap_crush"
			if t3.has_method("receive_damage"):
				t3.call("receive_damage", pkt)

	CombatJuice.spawn_vfx_slot(CombatJuice.VFX_SLOT_BOSS_SLAM_HEAVY_RED, boss.global_position + Vector3(0.0, 0.55, 0.0), _locked_dir)
	_spawn_burst_ring(boss.global_position, rad, Color(1.0, 0.30, 0.18, 0.85), 0.36)


func _get_hero_focus_target_or_null() -> Node3D:
	if ArenaManager.test_mode != ArenaManager.TestMode.BOSS or not ArenaManager.boss_hero_focus:
		return null
	var h: Node3D = ArenaManager.hero
	if h == null or not is_instance_valid(h) or h.is_queued_for_deletion():
		return null
	if int(h.get("current_state")) == 8:
		return null
	return h


var _boss_aoe_seq: int = 700000


func _emit_boss_aoe_warning(center: Vector3, radius: float) -> void:
	_boss_aoe_seq += 1
	GameEvents.ground_aoe_spawned.emit(_boss_aoe_seq, center, radius, "enemy")


# === 技能 4：吼叫引爆（純狀態觸發無直接傷害；半徑 18.0m 內存活石頭啟動 3.0s 引爆）===
func _start_roar_detonate() -> void:
	is_busy = true
	_active_skill = "roar_detonate"
	_elapsed = 0.0
	_windup = 0.65
	_duration = 1.05
	_fired = false
	boss._set_skill_cd("roar_detonate")
	boss._play_sprite_anim(&"p1_roar")
	GameEvents.counter_triggered.emit("首領吼叫！3.0s 引爆石頭", boss.global_position + Vector3(0.0, 2.9, 0.0))


func _execute_roar_detonate() -> void:
	CombatJuice.play_sfx_slot("sfx_boss_roar")
	var roar_r: float = boss.data.get_skill_float("roar_detonate", "radius", 18.0)
	var countdown: float = boss.data.get_skill_float("roar_detonate", "countdown", 3.0)
	var stones: Array[Node3D] = _find_detonatable_stones(roar_r)
	for s in stones:
		if s.has_method("start_roar_detonation"):
			s.call("start_roar_detonation", countdown)
	_spawn_burst_ring(boss.global_position, minf(roar_r, ArenaManager.ARENA_HALF_EXTENT), Color(1.0, 0.42, 0.22, 0.72), 0.55)


# === P2 技能 5：白絲黏液牽引（扇形落地黏液池＋石頭裹附白絲）===
func _start_slime_spray(target: Node3D) -> void:
	is_busy = true
	_active_skill = "slime_spray"
	_elapsed = 0.0
	_windup = 0.55
	_duration = 0.95
	_fired = false
	_locked_dir = boss._dir_to(target)
	boss._facing_dir = _locked_dir
	boss._set_skill_cd("slime_spray")
	boss._play_sprite_anim(&"p2_slime_spray")
	var cone_r: float = boss.data.get_skill_float("slime_spray", "cone_range", 9.5)
	_spawn_sector_telegraph(boss.global_position, _locked_dir, cone_r, 110.0, Color(0.92, 0.96, 1.0, 0.36))


func _execute_slime_spray() -> void:
	var pool_r: float = boss.data.get_skill_float("slime_spray", "radius", 2.6)
	var pool_dur: float = boss.data.get_skill_float("slime_spray", "pool_duration", 6.0)
	var cone_r: float = boss.data.get_skill_float("slime_spray", "cone_range", 9.5)
	var parent_node: Node = boss.get_parent()

	# 前方扇形落點生成 3 灘白絲黏液池
	for deg in [-28.0, 0.0, 28.0]:
		var dir_i: Vector3 = _locked_dir.rotated(Vector3.UP, deg_to_rad(deg)).normalized()
		var dist_i: float = 5.4 if deg == 0.0 else 4.2
		var p_pos: Vector3 = _clamp_to_air_wall(boss.global_position + dir_i * dist_i, 1.0)
		SlimePool.spawn(parent_node, p_pos, pool_r, pool_dur)

	# 扇形範圍內所有存活石頭裹上白絲（態 2）
	var cos_lim: float = cos(deg_to_rad(58.0))
	for s in get_tree().get_nodes_in_group("destructible_stones"):
		if not (s is Node3D) or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if s.has_method("is_alive") and s.call("is_alive") != true:
			continue
		var s3: Node3D = s as Node3D
		var rel := Vector3(s3.global_position.x - boss.global_position.x, 0.0, s3.global_position.z - boss.global_position.z)
		if rel.length() <= cone_r and (rel.length_squared() < 0.01 or _locked_dir.dot(rel.normalized()) >= cos_lim):
			if s3.has_method("apply_slime_coat"):
				s3.call("apply_slime_coat")


# === P2 技能 6：黏液吞噬（導引連線 2～3 顆石頭，可打斷／可敲碎中斷）===
func _start_slime_devour(stones: Array[Node3D]) -> void:
	is_busy = true
	_active_skill = "slime_devour"
	_elapsed = 0.0
	_duration = boss.data.get_skill_float("slime_devour", "channel_time", 2.6)
	_windup = _duration
	_fired = false
	_devour_targets = stones.duplicate()
	boss._set_skill_cd("slime_devour")
	boss._play_sprite_anim(&"p2_devour")
	GameEvents.counter_triggered.emit("黏液吞噬導引！快打斷或敲石", boss.global_position + Vector3(0.0, 2.9, 0.0))
	_update_devour_beams()


func _update_devour_beams() -> void:
	# 過濾已被我方打碎或消失的石頭
	var alive: Array[Node3D] = []
	for s in _devour_targets:
		if s != null and is_instance_valid(s) and not s.is_queued_for_deletion():
			if not s.has_method("is_alive") or s.call("is_alive") == true:
				alive.append(s)
	_devour_targets = alive

	_clear_devour_beams()
	if get_tree() == null or get_tree().current_scene == null:
		return

	var boss_core: Vector3 = boss.global_position + Vector3(0.0, 1.35, 0.0)
	for s in _devour_targets:
		var end_pt: Vector3 = s.global_position + Vector3(0.0, 0.55, 0.0)
		var diff: Vector3 = end_pt - boss_core
		var dist: float = diff.length()
		if dist < 0.1:
			continue
		var beam := MeshInstance3D.new()
		beam.add_to_group("arena_transient_fx")
		var box := BoxMesh.new()
		box.size = Vector3(0.18, 0.18, dist)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.96, 1.0, 1.0, 0.88)
		box.material = mat
		beam.mesh = box
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_tree().current_scene.add_child(beam)
		beam.global_position = (boss_core + end_pt) * 0.5
		beam.look_at(end_pt, Vector3.UP)
		_devour_beams.append(beam)


func _execute_slime_devour_complete() -> void:
	var heal_small: float = boss.data.get_skill_float("slime_devour", "heal_small_pct", 0.04)
	var heal_giant: float = boss.data.get_skill_float("slime_devour", "heal_giant_pct", 0.08)
	var total_heal_pct: float = 0.0
	var absorbed_count: int = 0

	for s in _devour_targets:
		if s == null or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if s.has_method("is_alive") and s.call("is_alive") != true:
			continue
		total_heal_pct += heal_giant if s.get("is_giant") == true else heal_small
		absorbed_count += 1
		if s.has_method("consume_by_boss"):
			s.call("consume_by_boss")

	if absorbed_count <= 0:
		return

	# 回復 HP ＋ 短暫強化（empower 6.0s）＋ 強化黏液爆裂波
	var heal_hp: float = boss.effective_max_hp * total_heal_pct
	var prev_hp: float = boss.current_hp
	boss.current_hp = minf(boss.effective_max_hp, boss.current_hp + heal_hp)
	var actual_heal: float = boss.current_hp - prev_hp
	if actual_heal > 0.5:
		if ArenaManager.test_mode == ArenaManager.TestMode.BOSS:
			ArenaManager.boss_telemetry.record_boss_heal(actual_heal)
		GameEvents.damage_number_requested.emit(actual_heal, boss.global_position + Vector3(0.0, 2.7, 0.0), "heal")
	if is_instance_valid(boss.status_manager):
		boss.status_manager.apply_status("empower", 6.0)

	var blast_r: float = 4.6
	var blast_dmg: float = boss._get_effective_damage() * (0.9 + 0.25 * float(absorbed_count))
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		var n3: Node3D = node as Node3D
		if Vector2(n3.global_position.x - boss.global_position.x, n3.global_position.z - boss.global_position.z).length() <= blast_r:
			var pkt := DamagePacket.create(boss, "enemy", DamagePacket.AttackType.GROUND_AOE, blast_dmg, 1.2, true, 2.2)
			pkt.set_source_position(boss.global_position)
			pkt.is_boss_aoe = true
			pkt.is_boss_aoe = true
			pkt.statuses_to_apply.append({"id": "slime_snare", "duration": 2.0, "intensity": 1.0})
			if n3.has_method("receive_damage"):
				n3.call("receive_damage", pkt)

	_spawn_burst_ring(boss.global_position, blast_r, Color(0.95, 1.0, 1.0, 0.90), 0.42)
	GameEvents.counter_triggered.emit("吞噬 %d 顆石頭！回血強化" % absorbed_count, boss.global_position + Vector3(0.0, 3.0, 0.0))


func _finish_skill() -> void:
	is_busy = false
	_active_skill = ""
	_elapsed = 0.0
	_duration = 0.0
	_fired = false
	_glint_fired = false
	_hold_started = false
	_hold_remaining = 0.0
	_leap_takeoff_started = false
	_leap_air_elapsed = 0.0
	_skill_frame_spec = {}
	if is_instance_valid(boss) and is_instance_valid(boss._anim_sprite):
		boss._anim_sprite.speed_scale = 1.0
	_devour_targets.clear()
	_clear_devour_beams()
	_clear_telegraph()
	if is_instance_valid(boss) and is_instance_valid(boss.visual_root):
		boss.visual_root.position.y = 0.0
	if _pending_shatter and boss != null and not boss.is_dead and not _playing_shatter:
		_start_phase2_shatter()


func _clear_devour_beams() -> void:
	for b in _devour_beams:
		if b != null and is_instance_valid(b):
			b.queue_free()
	_devour_beams.clear()


func _clear_telegraph() -> void:
	if _telegraph_vfx != null and is_instance_valid(_telegraph_vfx):
		_telegraph_vfx.queue_free()
	_telegraph_vfx = null


func _find_detonatable_stones(max_radius: float) -> Array[Node3D]:
	var res: Array[Node3D] = []
	if get_tree() == null or boss == null:
		return res
	var r_sq: float = max_radius * max_radius
	for s in get_tree().get_nodes_in_group("destructible_stones"):
		if not (s is Node3D) or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if s.has_method("is_alive") and s.call("is_alive") != true:
			continue
		if s.get("is_detonating") == true:
			continue
		var s3: Node3D = s as Node3D
		if s3.global_position.distance_squared_to(boss.global_position) <= r_sq:
			res.append(s3)
	return res


func _find_nearest_stones(max_radius: float, max_count: int) -> Array[Node3D]:
	var pairs: Array[Dictionary] = []
	if get_tree() == null or boss == null:
		return []
	var r_sq: float = max_radius * max_radius
	for s in get_tree().get_nodes_in_group("destructible_stones"):
		if not (s is Node3D) or not is_instance_valid(s) or s.is_queued_for_deletion():
			continue
		if s.has_method("is_alive") and s.call("is_alive") != true:
			continue
		var s3: Node3D = s as Node3D
		var d_sq: float = s3.global_position.distance_squared_to(boss.global_position)
		if d_sq <= r_sq:
			pairs.append({"node": s3, "d_sq": d_sq})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d_sq"]) < float(b["d_sq"]))
	var out: Array[Node3D] = []
	for i in range(mini(max_count, pairs.size())):
		out.append(pairs[i]["node"] as Node3D)
	return out


func _find_farthest_ally(max_range: float) -> Node3D:
	if get_tree() == null or boss == null:
		return null
	var best: Node3D = null
	var best_score: float = -1.0
	for node in get_tree().get_nodes_in_group("ally_units"):
		if not (node is Node3D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.is_in_group("weapon_minions"):
			continue
		if node.has_method("is_alive") and node.call("is_alive") != true:
			continue
		if node == ArenaManager.hero and int(node.get("current_state")) == 8:
			continue
		var n3: Node3D = node as Node3D
		var d: float = boss.global_position.distance_to(n3.global_position)
		if d > max_range:
			continue
		var score: float = d
		var ud: Variant = n3.get("data")
		if ud is UnitData and (ud as UnitData).is_ranged:
			score += 3.5
		if score > best_score:
			best_score = score
			best = n3
	return best


func _clamp_to_air_wall(pos: Vector3, margin: float) -> Vector3:
	return ArenaManager.clamp_to_arena_oval(pos, maxf(0.8, margin + 0.45))


func _spawn_circle_telegraph(center: Vector3, rad: float, col: Color) -> void:
	_clear_telegraph()
	if get_tree() == null or get_tree().current_scene == null:
		return
	_telegraph_vfx = Node3D.new()
	_telegraph_vfx.add_to_group("arena_transient_fx")
	get_tree().current_scene.add_child(_telegraph_vfx)
	_telegraph_vfx.global_position = Vector3(center.x, 0.07, center.z)

	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad
	cyl.bottom_radius = rad
	cyl.height = 0.03
	# 橢圓裁切＋深度測試繪製於圍牆下方（render_priority = -14，絕不蓋到牆面或溢出場外，§11）
	var oval_shader: Shader = load("res://scripts/ai/oval_aoe_clip.gdshader") as Shader
	if oval_shader != null:
		var fsh := ShaderMaterial.new()
		fsh.shader = oval_shader
		fsh.set_shader_parameter("tint_color", col)
		fsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		fsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		fsh.render_priority = -15
		cyl.material = fsh
	else:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = -15
		mat.albedo_color = col
		cyl.material = mat
	disc.mesh = cyl
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_vfx.add_child(disc)

	var border := MeshInstance3D.new()
	var btor := TorusMesh.new()
	btor.inner_radius = maxf(0.2, rad - 0.08)
	btor.outer_radius = rad
	var border_col := Color(col.r, col.g, col.b, 0.74)
	if oval_shader != null:
		var bsh := ShaderMaterial.new()
		bsh.shader = oval_shader
		bsh.set_shader_parameter("tint_color", border_col)
		bsh.set_shader_parameter("oval_a", ArenaManager.ARENA_OVAL_A)
		bsh.set_shader_parameter("oval_b", ArenaManager.ARENA_OVAL_B)
		bsh.render_priority = -14
		btor.material = bsh
	else:
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.render_priority = -14
		bmat.albedo_color = border_col
		btor.material = bmat
	border.mesh = btor
	border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	border.position.y = 0.02
	_telegraph_vfx.add_child(border)


func _spawn_sector_telegraph(origin: Vector3, dir: Vector3, rad: float, arc_deg: float, col: Color) -> void:
	_clear_telegraph()
	if get_tree() == null or get_tree().current_scene == null:
		return
	_telegraph_vfx = Node3D.new()
	_telegraph_vfx.add_to_group("arena_transient_fx")
	get_tree().current_scene.add_child(_telegraph_vfx)
	_telegraph_vfx.global_position = Vector3(origin.x, 0.07, origin.z)

	var base_yaw: float = atan2(dir.x, dir.z)
	var half_deg: float = arc_deg * 0.5
	var rays: int = 5
	for i in range(rays):
		var frac: float = (float(i) / float(rays - 1)) * 2.0 - 1.0
		var ang: float = base_yaw + deg_to_rad(frac * half_deg)
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.36, 0.04, rad)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = 15
		mat.no_depth_test = true
		mat.albedo_color = col
		box.material = mat
		bar.mesh = box
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.position = Vector3(sin(ang) * rad * 0.5, 0.0, cos(ang) * rad * 0.5)
		bar.rotation.y = ang
		_telegraph_vfx.add_child(bar)


func _spawn_burst_ring(center: Vector3, rad: float, col: Color, dur: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var ring := MeshInstance3D.new()
	ring.add_to_group("arena_transient_fx")
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.2, rad - 0.22)
	torus.outer_radius = rad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 16
	mat.no_depth_test = true
	mat.albedo_color = col
	torus.material = mat
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(ring)
	ring.global_position = Vector3(center.x, 0.12, center.z)
	ring.scale = Vector3(0.2, 1.0, 0.2)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE, dur)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.chain().tween_callback(ring.queue_free)
