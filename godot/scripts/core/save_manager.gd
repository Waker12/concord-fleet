extends Node
## Campaign saves use Variant serialization so the exact RNG stream and typed values survive.

const SAVE_DIR := "user://saves"
const FORMAT_VERSION := 1
const MANUAL_SLOTS := ["slot_1", "slot_2", "slot_3"]
const CHECKPOINT_SLOTS := ["checkpoint_0", "checkpoint_1", "checkpoint_2"]

func _ready() -> void:
	_ensure_dir()

func _ensure_dir() -> bool:
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_error("Could not create campaign save directory: %s (%d)" % [SAVE_DIR, err])
		return false
	return true

func _valid_slot(slot: String) -> bool:
	return slot == "autosave" or MANUAL_SLOTS.has(slot) or CHECKPOINT_SLOTS.has(slot)

func _path(slot: String) -> String:
	return SAVE_DIR.path_join(slot + ".sav")

func has_slot(slot: String) -> bool:
	return _valid_slot(slot) and FileAccess.file_exists(_path(slot))

func has_autosave() -> bool:
	return has_slot("autosave")

func slot_info(slot: String) -> Dictionary:
	var payload := _read_payload(slot)
	if payload.is_empty():
		return {"exists": false, "label": "Empty slot"}
	var meta_value = payload.get("meta", {})
	if typeof(meta_value) != TYPE_DICTIONARY:
		push_error("Campaign save '%s' has invalid metadata." % slot)
		return {"exists": false, "label": "Invalid save"}
	var meta: Dictionary = meta_value
	return {
		"exists": true,
		"label": "Turn %d · %s" % [int(meta.get("turn", 1)), str(meta.get("node", "Unknown sector"))],
		"detail": "%s · %s" % [str(meta.get("saved_at", "Unknown date")), str(meta.get("reason", "Campaign save"))],
	}

func save_campaign(camp: Campaign, slot := "autosave", reason := "Manual save") -> bool:
	if camp == null or not _valid_slot(slot):
		push_error("Invalid campaign save request for slot '%s'." % slot)
		return false
	if not _ensure_dir():
		return false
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
	if camp == null:
		push_error("Cannot checkpoint a missing campaign.")
		return false
	for i in range(CHECKPOINT_SLOTS.size() - 1, 0, -1):
		var old_path := _path(CHECKPOINT_SLOTS[i - 1])
		var new_path := _path(CHECKPOINT_SLOTS[i])
		if not FileAccess.file_exists(old_path):
			continue
		if FileAccess.file_exists(new_path):
			var remove_err := DirAccess.remove_absolute(ProjectSettings.globalize_path(new_path))
			if remove_err != OK:
				push_error("Could not rotate campaign checkpoint '%s' (%d)." % [new_path, remove_err])
				return false
		var move_err := DirAccess.rename_absolute(ProjectSettings.globalize_path(old_path), ProjectSettings.globalize_path(new_path))
		if move_err != OK:
			push_error("Could not rotate campaign checkpoint '%s' (%d)." % [old_path, move_err])
			return false
	if not save_campaign(camp, CHECKPOINT_SLOTS[0], reason):
		return false
	return save_campaign(camp, "autosave", reason)

func load_campaign(slot := "autosave") -> Campaign:
	if not _valid_slot(slot):
		push_error("Invalid campaign load slot '%s'." % slot)
		return null
	var payload := _read_payload(slot)
	if payload.is_empty():
		return null
	if int(payload.get("format_version", -1)) != FORMAT_VERSION:
		push_error("Unsupported campaign save format in '%s'." % slot)
		return null
	var campaign_value = payload.get("campaign", null)
	if typeof(campaign_value) != TYPE_DICTIONARY or campaign_value.is_empty():
		push_error("Campaign save '%s' has no campaign state." % slot)
		return null
	var data: Dictionary = campaign_value
	return Campaign.from_save_data(data)

func delete_slot(slot: String) -> void:
	if not _valid_slot(slot):
		push_error("Invalid campaign save slot '%s'." % slot)
		return
	var path := _path(slot)
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK:
			push_error("Could not delete campaign save '%s' (%d)." % [path, err])

func load_checkpoint(index := 0) -> Campaign:
	if index < 0 or index >= CHECKPOINT_SLOTS.size():
		push_error("Campaign checkpoint index is out of range: %d." % index)
		return null
	return load_campaign(CHECKPOINT_SLOTS[index])

func _read_payload(slot: String) -> Dictionary:
	if not _valid_slot(slot):
		push_error("Invalid campaign save slot '%s'." % slot)
		return {}
	var path := _path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not read campaign save '%s' (%d)." % [path, FileAccess.get_open_error()])
		return {}
	var value = file.get_var(false)
	file.close()
	if typeof(value) != TYPE_DICTIONARY:
		push_error("Campaign save '%s' is not a valid data file." % path)
		return {}
	return value

func _write_payload(slot: String, payload: Dictionary) -> bool:
	var final_path := _path(slot)
	var temp_path := final_path + ".tmp"
	var backup_path := final_path + ".bak"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not create campaign save '%s' (%d)." % [temp_path, FileAccess.get_open_error()])
		return false
	file.store_var(payload, false)
	file.flush()
	var write_err := file.get_error()
	file.close()
	if write_err != OK:
		push_error("Could not write campaign save '%s' (%d)." % [temp_path, write_err])
		return false
	if FileAccess.file_exists(backup_path):
		var remove_err := DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))
		if remove_err != OK:
			push_error("Could not remove stale campaign backup '%s' (%d)." % [backup_path, remove_err])
			return false
	var had_old := FileAccess.file_exists(final_path)
	if had_old:
		var backup_err := DirAccess.rename_absolute(ProjectSettings.globalize_path(final_path), ProjectSettings.globalize_path(backup_path))
		if backup_err != OK:
			push_error("Could not preserve existing campaign save '%s' (%d)." % [final_path, backup_err])
			return false
	var save_err := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(final_path))
	if save_err != OK:
		if had_old:
			var restore_err := DirAccess.rename_absolute(ProjectSettings.globalize_path(backup_path), ProjectSettings.globalize_path(final_path))
			if restore_err != OK:
				push_error("Could not restore prior campaign save '%s' (%d)." % [final_path, restore_err])
		push_error("Could not finalize campaign save '%s' (%d)." % [final_path, save_err])
		return false
	if had_old:
		var remove_err := DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))
		if remove_err != OK:
			push_error("Saved campaign, but could not remove backup '%s' (%d)." % [backup_path, remove_err])
	return true
