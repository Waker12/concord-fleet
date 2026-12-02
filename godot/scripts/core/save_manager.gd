extends Node
## Campaign persistence. Binary Variant saves preserve Vector2, Color, arrays and dictionaries
## without JSON conversion loss. Files live in the platform's user:// save directory.

const SAVE_DIR := "user://saves"
const FORMAT_VERSION := 1
const MANUAL_SLOTS := ["slot_1", "slot_2", "slot_3"]
const CHECKPOINT_SLOTS := ["checkpoint_0", "checkpoint_1", "checkpoint_2"]

func _ready() -> void:
	_ensure_dir()

func _ensure_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))

func _path(slot: String) -> String:
	return SAVE_DIR.path_join(slot + ".sav")

func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(_path(slot))

func has_autosave() -> bool:
	return has_slot("autosave")

func slot_info(slot: String) -> Dictionary:
	var payload := _read_payload(slot)
	if payload.is_empty():
		return {"exists": false, "label": "Empty slot"}
	var meta: Dictionary = payload.get("meta", {})
	return {
		"exists": true,
		"label": "Turn %d · %s" % [int(meta.get("turn", 1)), str(meta.get("node", "Unknown sector"))],
		"detail": "%s · %s" % [str(meta.get("saved_at", "Unknown date")), str(meta.get("reason", "Manual save"))],
		"turn": int(meta.get("turn", 1)),
		"node": str(meta.get("node", "Unknown sector")),
		"saved_at": str(meta.get("saved_at", "")),
	}

func save_campaign(camp: Campaign, slot := "autosave", reason := "Manual save") -> bool:
	if camp == null or slot.strip_edges() == "":
		return false
	_ensure_dir()
	var node_name := "Unknown sector"
	if camp.player.node >= 0 and camp.player.node < camp.nodes.size():
		node_name = str(camp.nodes[camp.player.node].get("name", node_name))
	var payload := {
		"format_version": FORMAT_VERSION,
		"meta": {
			"saved_at": Time.get_datetime_string_from_system(true),
			"turn": camp.turn,
			"node": node_name,
			"reason": reason,
		},
		"campaign": camp.to_save_data(),
	}
	return _write_payload(slot, payload)

func save_checkpoint(camp: Campaign, reason := "Strategic checkpoint") -> bool:
	# Keep the latest autosave plus a short rollback history of three checkpoints.
	for i in range(CHECKPOINT_SLOTS.size() - 1, 0, -1):
		var old_path := _path(CHECKPOINT_SLOTS[i - 1])
		var new_path := _path(CHECKPOINT_SLOTS[i])
		if FileAccess.file_exists(old_path):
			if FileAccess.file_exists(new_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(new_path))
			DirAccess.rename_absolute(ProjectSettings.globalize_path(old_path), ProjectSettings.globalize_path(new_path))
	if not save_campaign(camp, CHECKPOINT_SLOTS[0], reason):
		return false
	return save_campaign(camp, "autosave", reason)

func checkpoint_count() -> int:
	var count := 0
	for slot in CHECKPOINT_SLOTS:
		if has_slot(slot):
			count += 1
	return count

func load_campaign(slot := "autosave") -> Campaign:
	var payload := _read_payload(slot)
	if payload.is_empty() or int(payload.get("format_version", -1)) != FORMAT_VERSION:
		return null
	var data: Dictionary = payload.get("campaign", {})
	if data.is_empty():
		return null
	return Campaign.from_save_data(data)

func delete_slot(slot: String) -> void:
	var path := _path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func load_checkpoint(index := 0) -> Campaign:
	if index < 0 or index >= CHECKPOINT_SLOTS.size():
		return null
	return load_campaign(CHECKPOINT_SLOTS[index])

func _read_payload(slot: String) -> Dictionary:
	var path := _path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var value = file.get_var(false)
	file.close()
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value

func _write_payload(slot: String, payload: Dictionary) -> bool:
	var final_path := _path(slot)
	var temp_path := final_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not create save file: " + temp_path)
		return false
	file.store_var(payload, false)
	file.flush()
	file.close()
	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(final_path))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(final_path))
	if err != OK:
		push_error("Could not finalize save file (%d): %s" % [err, final_path])
		return false
	return true
