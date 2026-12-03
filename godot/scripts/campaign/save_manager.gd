extends Node
## Campaign-only persistence. Campaign state is stored as Godot Variants so RNG and vectors round-trip exactly.

const VERSION := 1
const SLOT_COUNT := 3
const CHECKPOINT_COUNT := 3
var save_root := "user://"

func slot_path(index: int) -> String:
	return save_root.path_join("campaign_slot_%d.sav" % index)

func checkpoint_path(index: int) -> String:
	return save_root.path_join("campaign_checkpoint_%d.sav" % index)

func autosave_path() -> String:
	return save_root.path_join("campaign_autosave.sav")

func has_slot(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT and FileAccess.file_exists(slot_path(index))

func has_autosave() -> bool:
	return FileAccess.file_exists(autosave_path())

func has_checkpoint() -> bool:
	for i in CHECKPOINT_COUNT:
		if FileAccess.file_exists(checkpoint_path(i)):
			return true
	return false

func save_slot(campaign: Campaign, index: int) -> bool:
	if index < 0 or index >= SLOT_COUNT:
		push_error("Cannot save campaign: invalid manual slot %d." % index)
		return false
	return _write(slot_path(index), campaign, "Manual slot %d" % (index + 1))

func save_autosave(campaign: Campaign) -> bool:
	return _write(autosave_path(), campaign, "Autosave")

func save_checkpoint(campaign: Campaign, label: String) -> bool:
	var oldest_index := 0
	var oldest_time := INF
	for i in CHECKPOINT_COUNT:
		var path := checkpoint_path(i)
		var saved_at := -1.0
		if FileAccess.file_exists(path):
			var existing: Variant = _read_payload(path)
			if existing != null:
				saved_at = float(existing.get("saved_at", 0.0))
		if saved_at < oldest_time:
			oldest_time = saved_at
			oldest_index = i
	return _write(checkpoint_path(oldest_index), campaign, label)

func load_slot(index: int) -> Campaign:
	if index < 0 or index >= SLOT_COUNT:
		push_error("Cannot load campaign: invalid manual slot %d." % index)
		return null
	return _load(slot_path(index))

func load_autosave() -> Campaign:
	return _load(autosave_path())

func load_latest_checkpoint() -> Campaign:
	var latest_path := ""
	var latest_time := -INF
	for i in CHECKPOINT_COUNT:
		var path := checkpoint_path(i)
		if not FileAccess.file_exists(path):
			continue
		var payload: Variant = _read_payload(path)
		if payload == null:
			continue
		var saved_at := float(payload.get("saved_at", 0.0))
		if saved_at > latest_time:
			latest_time = saved_at
			latest_path = path
	if latest_path.is_empty():
		push_error("Cannot load campaign: no valid checkpoint exists.")
		return null
	return _load(latest_path)

func _write(path: String, campaign: Campaign, label: String) -> bool:
	if campaign == null:
		push_error("Cannot save campaign: no campaign state is active.")
		return false
	var payload := {
		"version": VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"label": label,
		"campaign": campaign.save_state(),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write campaign save at %s (error %d)." % [path, FileAccess.get_open_error()])
		return false
	file.store_var(payload, false)
	if file.get_error() != OK:
		push_error("Failed while writing campaign save at %s (error %d)." % [path, file.get_error()])
		file.close()
		return false
	file.close()
	return true

func _read_payload(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Cannot read campaign save at %s (error %d)." % [path, FileAccess.get_open_error()])
		return null
	var payload: Variant = file.get_var(false)
	file.close()
	if not payload is Dictionary or int(payload.get("version", -1)) != VERSION or not payload.get("campaign") is Dictionary:
		push_error("Campaign save at %s has an unsupported or invalid format." % path)
		return null
	return payload

func _load(path: String) -> Campaign:
	if not FileAccess.file_exists(path):
		push_error("Campaign save does not exist: %s." % path)
		return null
	var payload: Variant = _read_payload(path)
	if payload == null:
		return null
	var campaign := Campaign.new(1)
	if not campaign.load_state(payload.campaign):
		push_error("Campaign save at %s does not contain a compatible campaign state." % path)
		return null
	return campaign
