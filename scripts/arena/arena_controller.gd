extends Node3D
## 40m × 40m 競技場主控制器（對齊企劃書 3.1 / 8.1 / 9.1 節）
## 負責註冊競技場與外圍景觀樹石（嚴格限制於空氣牆外圍，場內保持平坦無障礙）。

@export var spawn_outer_scenery: bool = true
@export var outer_scenery_seed: int = 20261227

const OUTER_TREE_SPECS: Array[Dictionary] = [
	{"path": "res://assets/trees/Tree1.png", "hframes": 8, "pixel_size": 0.018},
	{"path": "res://assets/trees/Tree2.png", "hframes": 8, "pixel_size": 0.018},
	{"path": "res://assets/trees/Tree3.png", "hframes": 8, "pixel_size": 0.018},
	{"path": "res://assets/trees/Tree4.png", "hframes": 8, "pixel_size": 0.018},
]
const OUTER_DECO_SPECS: Array[Dictionary] = [
	{"path": "res://assets/deco/Rock1.png", "hframes": 1, "pixel_size": 0.018},
	{"path": "res://assets/deco/Rock2.png", "hframes": 1, "pixel_size": 0.018},
	{"path": "res://assets/deco/Rock3.png", "hframes": 1, "pixel_size": 0.018},
	{"path": "res://assets/deco/Bushe1.png", "hframes": 8, "pixel_size": 0.015},
	{"path": "res://assets/deco/Bushe2.png", "hframes": 8, "pixel_size": 0.015},
]

@onready var outer_scenery_root: Node3D = $OuterScenery
@onready var hero_node: Node3D = $Hero
@onready var arena_camera: Camera3D = $ArenaCamera


func _ready() -> void:
	ArenaManager.register_arena(self)
	if is_instance_valid(hero_node):
		hero_node.global_position = ArenaManager.get_hero_spawn_position()
		if arena_camera != null and arena_camera.has_method("set_target"):
			arena_camera.call("set_target", hero_node, true)
	if spawn_outer_scenery:
		_populate_outer_scenery()


## 僅於 40m×40m 空氣牆外圍（樹 |x|/|z| >= 23.0m、石頭草叢 >= 22.2m）配置純視覺 Sprite3D，不帶碰撞體。
## 注意：Tree1～4 與 Bushe1～2 為 8 幀橫條精靈圖，必須設 hframes = 8 僅取單幀，避免橫條跨界滲入場內。
func _populate_outer_scenery() -> void:
	var loaded_trees: Array[Dictionary] = _load_scenery_specs(OUTER_TREE_SPECS)
	var loaded_decos: Array[Dictionary] = _load_scenery_specs(OUTER_DECO_SPECS)

	if loaded_trees.is_empty() and loaded_decos.is_empty():
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = outer_scenery_seed

	var half_arena: float = ArenaManager.ARENA_HALF_EXTENT
	var tree_min_ext: float = half_arena + 3.0   # >= 23.0m（單棵樹半寬 ~1.7m，樹冠邊緣仍嚴格在 ±20m 牆外）
	var deco_min_ext: float = half_arena + 2.2   # >= 22.2m（草叢／石頭半寬 <= 1.0m，嚴格在 ±20m 牆外）
	var outer_margin: float = half_arena + 11.0  # <= 31.0m

	# 沿四邊外圍環狀放置樹木
	for i in range(44):
		var pos: Vector3 = _sample_outer_ring_point(rng, tree_min_ext, outer_margin)
		if not loaded_trees.is_empty():
			var spec: Dictionary = loaded_trees[rng.randi() % loaded_trees.size()]
			_spawn_scenery_sprite(spec, pos, rng.randf_range(0.9, 1.12), rng)

	# 沿四邊外圍環狀放置石頭與灌木
	for i in range(36):
		var pos: Vector3 = _sample_outer_ring_point(rng, deco_min_ext, outer_margin - 1.0)
		if not loaded_decos.is_empty():
			var spec: Dictionary = loaded_decos[rng.randi() % loaded_decos.size()]
			_spawn_scenery_sprite(spec, pos, rng.randf_range(0.85, 1.12), rng)


func _load_scenery_specs(specs: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for spec in specs:
		var tex: Texture2D = load(spec["path"] as String) as Texture2D
		if tex != null:
			result.append({
				"tex": tex,
				"hframes": int(spec["hframes"]),
				"pixel_size": float(spec["pixel_size"]),
			})
	return result


func _sample_outer_ring_point(rng: RandomNumberGenerator, min_ext: float, max_ext: float) -> Vector3:
	var side: int = rng.randi() % 4
	var p: Vector3
	match side:
		0: # 北側 (z <= -min_ext)
			p = Vector3(rng.randf_range(-max_ext, max_ext), 0.0, rng.randf_range(-max_ext, -min_ext))
		1: # 南側 (z >= +min_ext)
			p = Vector3(rng.randf_range(-max_ext, max_ext), 0.0, rng.randf_range(min_ext, max_ext))
		2: # 西側 (x <= -min_ext)
			p = Vector3(rng.randf_range(-max_ext, -min_ext), 0.0, rng.randf_range(-min_ext, min_ext))
		_: # 東側 (x >= +min_ext)
			p = Vector3(rng.randf_range(min_ext, max_ext), 0.0, rng.randf_range(-min_ext, min_ext))
	# 雙重保險：確保任何點絕不會落在 ±min_ext 方形內
	assert(absf(p.x) >= min_ext or absf(p.z) >= min_ext, "Outer scenery spawned inside arena!")
	return p


func _spawn_scenery_sprite(spec: Dictionary, ground_pos: Vector3, scale_mul: float, rng: RandomNumberGenerator) -> void:
	var tex: Texture2D = spec["tex"] as Texture2D
	var hframes_count: int = int(spec["hframes"])
	var sp := Sprite3D.new()
	sp.texture = tex
	sp.hframes = hframes_count
	sp.frame = rng.randi() % hframes_count if hframes_count > 1 else 0
	sp.pixel_size = float(spec["pixel_size"]) * scale_mul
	# 統一採用 BILLBOARD_FIXED_Y，確保樹石垂直站立不隨鏡頭外傾
	sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	sp.shaded = false
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var half_h: float = float(tex.get_height()) * 0.5 * sp.pixel_size
	sp.position = Vector3(ground_pos.x, half_h, ground_pos.z)
	outer_scenery_root.add_child(sp)
