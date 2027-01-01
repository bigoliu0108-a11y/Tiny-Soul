extends Node
## M-A 本機進度存檔底層框架（Autoload: SaveManager，INF-08）
## - 寫入 user://save.json（與 user://settings.cfg 完全隔離）
## - 支援 schema_version、寫前備份 user://save.json.bak、損毀自動回退備份與安全預設初始化
## - 本階段僅提供穩定讀寫框架，不綁定尚未定案的關卡解鎖或評級規則

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://save.json"
const DEFAULT_BACKUP_PATH: String = "user://save.json.bak"
const DEFAULT_TEMP_PATH: String = "user://save.json.tmp"

var save_path: String = DEFAULT_SAVE_PATH
var backup_path: String = DEFAULT_BACKUP_PATH
var temp_path: String = DEFAULT_TEMP_PATH

var data: Dictionary = {}
var last_load_source: String = "default" # "primary" / "backup" / "default"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_progress()


func _make_default_data() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"updated_at_unix": int(Time.get_unix_time_from_system()),
		"profile": {
			"total_runs": 0,
			"total_victories": 0,
			"best_clear_time_sec": 0.0,
		},
		"unlocked_stages": [],
		"unlocked_weapons": [0, 1, 2, 3, 4],
		"last_run_stats": {},
	}


func set_paths_for_test(p_save: String, p_backup: String, p_temp: String) -> void:
	save_path = p_save
	backup_path = p_backup
	temp_path = p_temp


func _try_read_and_validate(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw: String = f.get_as_text()
	f.close()
	if raw.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return {}
	var dict: Dictionary = parsed as Dictionary
	if not dict.has("schema_version") or int(dict["schema_version"]) <= 0:
		return {}
	return _migrate_and_merge_defaults(dict)


func _migrate_and_merge_defaults(loaded: Dictionary) -> Dictionary:
	var merged: Dictionary = _make_default_data()
	for k in loaded.keys():
		if k == "profile" and loaded[k] is Dictionary:
			var prof: Dictionary = merged["profile"] as Dictionary
			for pk in (loaded[k] as Dictionary).keys():
				prof[pk] = (loaded[k] as Dictionary)[pk]
			merged["profile"] = prof
		else:
			merged[k] = loaded[k]
	merged["schema_version"] = SCHEMA_VERSION
	return merged


func load_progress() -> Dictionary:
	var primary: Dictionary = _try_read_and_validate(save_path)
	if not primary.is_empty():
		data = primary
		last_load_source = "primary"
		return data

	var bak: Dictionary = _try_read_and_validate(backup_path)
	if not bak.is_empty():
		push_warning("[SaveManager] 主存檔損毀或遺失，已自動從備份檔還原：%s" % backup_path)
		data = bak
		last_load_source = "backup"
		_write_raw_json(save_path, data)
		return data

	data = _make_default_data()
	last_load_source = "default"
	return data


func save_progress() -> bool:
	if data.is_empty():
		data = _make_default_data()
	data["schema_version"] = SCHEMA_VERSION
	data["updated_at_unix"] = int(Time.get_unix_time_from_system())

	# 1. 先寫入暫存檔並驗證可正常反序列化
	if not _write_raw_json(temp_path, data):
		return false
	if _try_read_and_validate(temp_path).is_empty():
		return false

	# 2. 若既有主存檔有效，先複製備份至 .bak
	var existing: Dictionary = _try_read_and_validate(save_path)
	if not existing.is_empty():
		_write_raw_json(backup_path, existing)

	# 3. 寫入正式主存檔並清除暫存檔
	var ok: bool = _write_raw_json(save_path, data)
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	return ok


func _write_raw_json(path: String, payload: Dictionary) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.flush()
	f.close()
	return true


func record_run_summary(stats: Dictionary, auto_save: bool = false) -> void:
	if data.is_empty():
		data = _make_default_data()
	var prof: Dictionary = data.get("profile", {}) as Dictionary
	prof["total_runs"] = int(prof.get("total_runs", 0)) + 1
	if str(stats.get("outcome", "")) == "VICTORY":
		prof["total_victories"] = int(prof.get("total_victories", 0)) + 1
		var dur: float = float(stats.get("elapsed_sec", 0.0))
		var best: float = float(prof.get("best_clear_time_sec", 0.0))
		if dur > 0.0 and (best <= 0.0 or dur < best):
			prof["best_clear_time_sec"] = snappedf(dur, 0.01)
	data["profile"] = prof
	data["last_run_stats"] = stats.duplicate(true)
	if auto_save:
		save_progress()
