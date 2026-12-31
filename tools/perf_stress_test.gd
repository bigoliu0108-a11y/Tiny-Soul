extends SceneTree
## 40～60 隻單位同場混戰無頭效能體檢腳本（只測不改，Godot 4.3 --headless）
## 用法：godot --headless --path . --script res://tools/perf_stress_test.gd
## 輸出：50 隻（25v25）與 60 隻（30v30）同場混戰之 avg/p95/max 幀耗時、等效 FPS、節點數、投射物尖峰與熱點分佈。

const WARMUP_FRAMES: int = 10
const SAMPLE_FRAMES: int = 120

var _arena_node: Node = null
var _am: Node = null


func _init() -> void:
	call_deferred("_run_benchmark")


func _run_benchmark() -> void:
	var packed: PackedScene = load("res://scenes/arena.tscn") as PackedScene
	if packed == null:
		print("[perf_stress_test] ERROR: 無法載入 res://scenes/arena.tscn")
		quit(2)
		return

	_arena_node = packed.instantiate()
	root.add_child(_arena_node)
	_am = root.get_node_or_null("ArenaManager")
	if _am == null:
		print("[perf_stress_test] ERROR: 找不到 ArenaManager")
		quit(2)
		return

	# 等待場景初始化完成
	for _i in range(4):
		await process_frame

	print("=== Tiny Soul 效能初步體檢（Godot 4.3 Headless，只測不改）===")
	await _run_case("Case A: 50 單位混戰 (25 vs 25)", {
		"ally_spearman": 14, "ally_archer": 5, "ally_shield": 3, "ally_holy_mage": 2, "ally_cavalry": 1,
	}, {
		"enemy_villager": 14, "enemy_plant": 4, "enemy_shield": 3, "enemy_lancer": 2, "enemy_mage": 1, "enemy_wolf": 1,
	})

	await _run_case("Case B: 60 單位混戰 (30 vs 30)", {
		"ally_spearman": 16, "ally_archer": 6, "ally_shield": 4, "ally_holy_mage": 2, "ally_cavalry": 1, "ally_assassin": 1,
	}, {
		"enemy_villager": 16, "enemy_plant": 5, "enemy_shield": 4, "enemy_lancer": 2, "enemy_mage": 2, "enemy_wolf": 1,
	})

	_am.call("clear_arena")
	await process_frame
	print("=== 效能體檢完成 ===")
	quit(0)


func _run_case(label: String, ally_counts: Dictionary, enemy_counts: Dictionary) -> void:
	_am.call("set_test_mode", 0) # FORMATION
	_am.call("start_battle", ally_counts, enemy_counts)
	# 取消時間減速，以 1.0x 實戰負載測壓
	Engine.time_scale = 1.0

	for _w in range(WARMUP_FRAMES):
		await physics_frame

	var frame_ms: Array[float] = []
	var peak_nodes: int = 0
	var peak_fx: int = 0
	var peak_units: int = 0
	var total_proc_ms: float = 0.0
	var total_phys_ms: float = 0.0

	var prev_usec: int = Time.get_ticks_usec()
	for _f in range(SAMPLE_FRAMES):
		await physics_frame
		var now_usec: int = Time.get_ticks_usec()
		var dt_ms: float = float(now_usec - prev_usec) / 1000.0
		prev_usec = now_usec
		frame_ms.append(dt_ms)

		var n_cnt: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var fx_cnt: int = get_nodes_in_group("arena_transient_fx").size()
		var u_cnt: int = int(_am.call("get_alive_ally_count")) + int(_am.call("get_alive_enemy_count"))
		peak_nodes = maxi(peak_nodes, n_cnt)
		peak_fx = maxi(peak_fx, fx_cnt)
		peak_units = maxi(peak_units, u_cnt)
		total_proc_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		total_phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

	frame_ms.sort()
	var sum_ms: float = 0.0
	for v in frame_ms:
		sum_ms += v
	var avg_ms: float = sum_ms / float(frame_ms.size())
	var p95_ms: float = frame_ms[clampi(int(frame_ms.size() * 0.95), 0, frame_ms.size() - 1)]
	var max_ms: float = frame_ms[frame_ms.size() - 1]
	var avg_proc: float = total_proc_ms / float(SAMPLE_FRAMES)
	var avg_phys: float = total_phys_ms / float(SAMPLE_FRAMES)
	var cpu_total_ms: float = avg_proc + avg_phys
	var est_cpu_fps: float = 1000.0 / maxf(0.1, cpu_total_ms)
	var wall_fps: float = 1000.0 / maxf(0.1, avg_ms)

	print("[%s]" % label)
	print("  PeakAliveUnits=%d | PeakTotalNodes=%d | PeakTransientFX/Proj=%d" % [peak_units, peak_nodes, peak_fx])
	print("  WallFrame: avg=%.2fms (%.1f FPS) | p95=%.2fms | max=%.2fms" % [avg_ms, wall_fps, p95_ms, max_ms])
	print("  EngineCPU: process=%.2fms + physics=%.2fms = %.2fms (CPU上限 ~%.1f FPS)" % [avg_proc, avg_phys, cpu_total_ms, est_cpu_fps])
	print("  StaticMem=%.1f MB | Active3DObjects=%d" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0),
		int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
	])
