class_name FormationPresetStore
extends RefCounted
## UI-PAD-01 v2：5 槽陣列存檔與手把設定持久化（user://formation_presets.json）
## - 原子寫入：先寫入 <path>.tmp 並 flush，再以 DirAccess.rename_absolute 覆蓋目標檔
## - 安全讀取：忽略未知 unit_id key，並透過 FormationController.LEGACY_UNIT_ID_MAP 完成舊→新 unit_id 轉譯

const DEFAULT_PATH: String = "user://formation_presets.json"
const SLOT_COUNT: int = 5
const SCHEMA_VERSION: int = 1


static func make_default_slot(slot_index: int) -> Dictionary:
	var idx: int = clampi(slot_index, 0, SLOT_COUNT - 1)
	var split: Dictionary = FormationController.split_lineup(FormationController.get_default_counts())
	return {
		"name": "配置槽 %d" % (idx + 1),
		"mode": FormationController.MODE_FORMATION,
		"allies": (split["allies"] as Dictionary).duplicate(true) if idx == 0 else {},
		"enemies": (split["enemies"] as Dictionary).duplicate(true) if idx == 0 else {},
		"wave_interval": 20.0,
		"wave_count": 3,
		"boss_scenario": "S4",
		"cheats": {
			"infinite_stamina": false,
			"no_cooldown": false,
		},
	}


static func make_default_data() -> Dictionary:
	var slots: Array[Dictionary] = []
	for i in range(SLOT_COUNT):
		slots.append(make_default_slot(i))
	return {
		"version": SCHEMA_VERSION,
		"settings": {
			"gamepad_profile": "AUTO",
			"confirm_position": "AUTO",
		},
		"slots": slots,
	}


static func sanitize_slot(raw: Variant, slot_index: int) -> Dictionary:
	var def: Dictionary = make_default_slot(slot_index)
	if not (raw is Dictionary):
		return def
	var d: Dictionary = raw as Dictionary
	var slot_name: String = str(d.get("name", def["name"])).strip_edges()
	if slot_name.is_empty():
		slot_name = str(def["name"])
	var mode: String = FormationController.sanitize_mode(str(d.get("mode", FormationController.MODE_FORMATION)))
	var split: Dictionary = FormationController.split_lineup(d)
	var wave_interval: float = clampf(float(d.get("wave_interval", 20.0)), 3.0, 120.0)
	var wave_count: int = clampi(int(d.get("wave_count", 3)), 1, 20)
	var boss_scenario: String = str(d.get("boss_scenario", "S4")).strip_edges()
	if boss_scenario.is_empty():
		boss_scenario = "S4"
	var raw_cheats: Variant = d.get("cheats", {})
	var cheats: Dictionary = {
		"infinite_stamina": bool((raw_cheats as Dictionary).get("infinite_stamina", false)) if raw_cheats is Dictionary else false,
		"no_cooldown": bool((raw_cheats as Dictionary).get("no_cooldown", false)) if raw_cheats is Dictionary else false,
	}
	return {
		"name": slot_name,
		"mode": mode,
		"allies": split["allies"],
		"enemies": split["enemies"],
		"wave_interval": wave_interval,
		"wave_count": wave_count,
		"boss_scenario": boss_scenario,
		"cheats": cheats,
	}


static func sanitize_settings(raw: Variant) -> Dictionary:
	var gp: String = "AUTO"
	var cp: String = "AUTO"
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		var g: String = str(d.get("gamepad_profile", "AUTO")).strip_edges().to_upper()
		if g in ["AUTO", "XBOX", "SWITCH"]:
			gp = g
		var c: String = str(d.get("confirm_position", "AUTO")).strip_edges().to_upper()
		if c in ["AUTO", "SOUTH", "EAST"]:
			cp = c
	return {
		"gamepad_profile": gp,
		"confirm_position": cp,
	}


static func load_all(path: String = DEFAULT_PATH) -> Dictionary:
	var out: Dictionary = make_default_data()
	var abs_path: String = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return out
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return out
	var text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return out
	var root_d: Dictionary = parsed as Dictionary
	out["settings"] = sanitize_settings(root_d.get("settings", {}))
	var raw_slots: Variant = root_d.get("slots", [])
	var clean_slots: Array[Dictionary] = []
	for i in range(SLOT_COUNT):
		var raw_slot: Variant = (raw_slots as Array)[i] if (raw_slots is Array and i < (raw_slots as Array).size()) else null
		clean_slots.append(sanitize_slot(raw_slot, i))
	out["slots"] = clean_slots
	return out


## 原子寫入：寫至 .tmp → flush → 關閉 → DirAccess.rename_absolute 替換目標檔
static func save_all(data: Dictionary, path: String = DEFAULT_PATH) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(path)
	var base_dir: String = abs_path.get_base_dir()
	if not base_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(base_dir)
	var tmp_path: String = abs_path + ".tmp"

	var clean_slots: Array[Dictionary] = []
	var raw_slots: Variant = data.get("slots", [])
	for i in range(SLOT_COUNT):
		var raw_slot: Variant = (raw_slots as Array)[i] if (raw_slots is Array and i < (raw_slots as Array).size()) else null
		clean_slots.append(sanitize_slot(raw_slot, i))

	var payload: Dictionary = {
		"version": SCHEMA_VERSION,
		"settings": sanitize_settings(data.get("settings", {})),
		"slots": clean_slots,
	}
	var json_str: String = JSON.stringify(payload, "	")
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(json_str)
	f.flush()
	f.close()

	var err: Error = DirAccess.rename_absolute(tmp_path, abs_path)
	if err != OK:
		# 備援清除殘留 tmp
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		return false
	return true


static func save_slot(slot_index: int, slot_data: Dictionary, path: String = DEFAULT_PATH) -> bool:
	var idx: int = clampi(slot_index, 0, SLOT_COUNT - 1)
	var all_data: Dictionary = load_all(path)
	var slots: Array = all_data["slots"] as Array
	slots[idx] = sanitize_slot(slot_data, idx)
	all_data["slots"] = slots
	return save_all(all_data, path)


static func save_settings(gamepad_profile: String, confirm_position: String, path: String = DEFAULT_PATH) -> bool:
	var all_data: Dictionary = load_all(path)
	all_data["settings"] = sanitize_settings({
		"gamepad_profile": gamepad_profile,
		"confirm_position": confirm_position,
	})
	return save_all(all_data, path)
