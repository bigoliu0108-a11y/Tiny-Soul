extends SceneTree
## 紅線一硬檢查：主角寬幅圖組必須涵蓋
##   (a) protagonist_frames.tres 全部正式動畫名稱（第九章 9.2）
##   (b) scripts/ 內以 &"<武器前綴>_xxx" 呼叫的所有主角動畫名稱
## 用法：godot --headless --path . --script res://tools/check_hero_anims.gd
## 結果：全部涵蓋 exit 0；有缺 exit 1 並列出缺名

const FACTORY := preload("res://scripts/ai/tiny_swords_sprite_factory.gd")
const PREFIX_RE := "&\"((?:katana|scepter|spear|xbow|crossbow|rapier|magic|rts)_[a-z0-9_]+)\""


func _init() -> void:
	var wide: SpriteFrames = FACTORY.get_hero_wide_sprite_frames()
	var required: Dictionary = {}

	var tres: SpriteFrames = load("res://assets/protagonist/protagonist_frames.tres")
	for n in tres.get_animation_names():
		if String(n) != "default":
			required[String(n)] = "protagonist_frames.tres"

	var re := RegEx.new()
	re.compile(PREFIX_RE)
	for path in _list_gd("res://scripts"):
		var txt: String = FileAccess.get_file_as_string(path)
		for m in re.search_all(txt):
			var n: String = m.get_string(1)
			if not required.has(n):
				required[n] = path.get_file()

	var missing: Array = []
	for n in required.keys():
		if not wide.has_animation(StringName(n)):
			missing.append("%s  (from %s)" % [n, required[n]])
		elif wide.get_frame_count(StringName(n)) <= 0:
			missing.append("%s  (0 frames)" % n)

	print("[check_hero_anims] required=%d  wide_total=%d  missing=%d" % [required.size(), wide.get_animation_names().size(), missing.size()])
	missing.sort()
	for line in missing:
		print("  MISSING: ", line)
	quit(1 if missing.size() > 0 else 0)


func _list_gd(dir_path: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		out.append_array(_list_gd(dir_path.path_join(sub)))
	return out
