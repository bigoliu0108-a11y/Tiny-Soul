extends Node
## 《Tiny Soul》音訊總管 (Autoload: AudioManager)
## 1. 建立 Master / BGM / SFX 三條音訊匯流排（註冊於 CombatJuice 之前，自動接管全 22 軌戰鬥 SFX）。
##    註：TinySoul_SFX_Pack 第 23 軌 `sfx_preview_demo` 為試聽展示用串燒音檔，正式遊戲略過不接入。
## 2. 提供 BGM 狀態切換接口：arena（競技場常駐）/ boss_p1（首領戰 P1）/ boss_p2（首領戰 P2）/ silent。
## 3. RTS 0.1x 子彈時間自動啟用低通濾波（Low-Pass Filter 20000Hz -> 780Hz）＋降調（PitchShift 1.0 -> 0.82），
##    切回 ARPG 時以 Unscaled 真實時間平滑恢復原音。

signal bgm_state_changed(state: String)
signal rts_audio_filter_changed(active: bool)

const BUS_MASTER: String = "Master"
const BUS_BGM: String = "BGM"
const BUS_SFX: String = "SFX"

const ARPG_CUTOFF_HZ: float = 20000.0
const RTS_CUTOFF_HZ: float = 780.0
const ARPG_PITCH_SCALE: float = 1.0
const RTS_PITCH_SCALE: float = 0.82
const FILTER_LERP_SPEED: float = 9.0
const BGM_CROSSFADE_SEC: float = 0.85

var current_bgm_state: String = "arena"
var is_rts_filter_active: bool = false

var _bgm_streams: Dictionary = {} # state -> AudioStream
var _bgm_players: Array[AudioStreamPlayer] = []
var _active_bgm_idx: int = 0
var _bgm_fade_elapsed: float = 0.0
var _bgm_fading: bool = false

var _lpf_effects: Array[AudioEffectLowPassFilter] = []
var _pitch_effects: Array[AudioEffectPitchShift] = []
var _effect_bus_indices: Array[int] = []
var _filter_blend: float = 0.0
var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()
	_setup_audio_buses()
	_setup_bgm_players()
	_autoload_bgm_if_present()
	_connect_events()


func _setup_audio_buses() -> void:
	_ensure_bus(BUS_BGM)
	_ensure_bus(BUS_SFX)
	_lpf_effects.clear()
	_pitch_effects.clear()
	_effect_bus_indices.clear()

	for bus_name in [BUS_BGM, BUS_SFX]:
		var idx: int = AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = ARPG_CUTOFF_HZ
		lpf.resonance = 0.55
		AudioServer.add_bus_effect(idx, lpf)
		var lpf_slot: int = AudioServer.get_bus_effect_count(idx) - 1
		AudioServer.set_bus_effect_enabled(idx, lpf_slot, false)

		var pitch := AudioEffectPitchShift.new()
		pitch.pitch_scale = ARPG_PITCH_SCALE
		AudioServer.add_bus_effect(idx, pitch)
		var pitch_slot: int = AudioServer.get_bus_effect_count(idx) - 1
		AudioServer.set_bus_effect_enabled(idx, pitch_slot, false)

		_lpf_effects.append(lpf)
		_pitch_effects.append(pitch)
		_effect_bus_indices.append(idx)


func _ensure_bus(bus_name: String) -> int:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	var new_idx: int = AudioServer.bus_count
	AudioServer.add_bus(new_idx)
	AudioServer.set_bus_name(new_idx, bus_name)
	AudioServer.set_bus_send(new_idx, BUS_MASTER)
	return new_idx


func _setup_bgm_players() -> void:
	_bgm_players.clear()
	for i in range(2):
		var p := AudioStreamPlayer.new()
		p.name = "BgmPlayer_%d" % i
		p.bus = StringName(BUS_BGM)
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.volume_db = -80.0
		add_child(p)
		_bgm_players.append(p)


func _autoload_bgm_if_present() -> void:
	for state_key in ["arena", "boss_p1", "boss_p2"]:
		for ext in ["ogg", "wav", "mp3"]:
			var path: String = "res://assets/audio/bgm/%s.%s" % [state_key, ext]
			if ResourceLoader.exists(path):
				var s: AudioStream = load(path) as AudioStream
				if s != null:
					_bgm_streams[state_key] = s
					break


func _connect_events() -> void:
	GameEvents.mode_changed.connect(_on_mode_changed)
	GameEvents.boss_registered.connect(func(_boss: Node3D) -> void: set_bgm_state("boss_p1"))
	GameEvents.battle_cleared.connect(func() -> void: set_bgm_state("arena"))
	GameEvents.victory_triggered.connect(func() -> void: set_bgm_state("arena"))
	GameEvents.defeat_triggered.connect(func() -> void: set_bgm_state("arena"))


func register_bgm_stream(state: String, stream: AudioStream) -> void:
	_bgm_streams[state] = stream
	if state == current_bgm_state and stream != null:
		set_bgm_state(state, true)


func notify_boss_phase2() -> void:
	set_bgm_state("boss_p2")


func set_bgm_state(state: String, force: bool = false) -> void:
	if not force and state == current_bgm_state:
		return
	current_bgm_state = state
	bgm_state_changed.emit(current_bgm_state)

	var next_stream: AudioStream = _bgm_streams.get(state, null) as AudioStream
	var prev_idx: int = _active_bgm_idx
	var next_idx: int = 1 - _active_bgm_idx
	_active_bgm_idx = next_idx

	var next_p: AudioStreamPlayer = _bgm_players[next_idx]
	if next_stream != null and state != "silent":
		next_p.stream = next_stream
		next_p.volume_db = -80.0
		next_p.play()
	else:
		next_p.stop()
		next_p.volume_db = -80.0

	if _bgm_players[prev_idx].playing or next_p.playing:
		_bgm_fade_elapsed = 0.0
		_bgm_fading = true


func set_bus_volume_linear(bus_name: String, linear_val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var v: float = clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(0.001, v)))


func set_master_volume(linear_val: float) -> void:
	set_bus_volume_linear(BUS_MASTER, linear_val)


func set_bgm_volume(linear_val: float) -> void:
	set_bus_volume_linear(BUS_BGM, linear_val)


func set_sfx_volume(linear_val: float) -> void:
	set_bus_volume_linear(BUS_SFX, linear_val)


func _on_mode_changed(is_rts: bool, _time_scale: float) -> void:
	is_rts_filter_active = is_rts
	rts_audio_filter_changed.emit(is_rts_filter_active)


func _process(_delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = clampf(float(now_usec - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now_usec

	# 1. RTS 0.1x 低通濾波＋降調平滑過渡（使用 Unscaled Real Time）
	var target_blend: float = 1.0 if is_rts_filter_active else 0.0
	if absf(_filter_blend - target_blend) > 0.001:
		_filter_blend = move_toward(_filter_blend, target_blend, real_dt * FILTER_LERP_SPEED)
		_apply_filter_blend(_filter_blend)

	# 2. BGM 交叉淡入淡出（使用 Unscaled Real Time）
	if _bgm_fading and _bgm_players.size() >= 2:
		_bgm_fade_elapsed += real_dt
		var t: float = clampf(_bgm_fade_elapsed / BGM_CROSSFADE_SEC, 0.0, 1.0)
		var cur_p: AudioStreamPlayer = _bgm_players[_active_bgm_idx]
		var prev_p: AudioStreamPlayer = _bgm_players[1 - _active_bgm_idx]
		if cur_p.playing:
			cur_p.volume_db = lerpf(-40.0, 0.0, t)
		if prev_p.playing:
			prev_p.volume_db = lerpf(0.0, -40.0, t)
			if t >= 1.0:
				prev_p.stop()
		if t >= 1.0:
			_bgm_fading = false


func _apply_filter_blend(blend: float) -> void:
	var enabled: bool = blend > 0.01
	var cutoff: float = lerpf(ARPG_CUTOFF_HZ, RTS_CUTOFF_HZ, blend)
	var pitch_val: float = lerpf(ARPG_PITCH_SCALE, RTS_PITCH_SCALE, blend)
	for i in range(_effect_bus_indices.size()):
		var bus_idx: int = _effect_bus_indices[i]
		_lpf_effects[i].cutoff_hz = cutoff
		_pitch_effects[i].pitch_scale = pitch_val
		if AudioServer.get_bus_effect_count(bus_idx) >= 2:
			AudioServer.set_bus_effect_enabled(bus_idx, 0, enabled)
			AudioServer.set_bus_effect_enabled(bus_idx, 1, enabled)
