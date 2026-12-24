extends RefCounted
## Editor-only preferences for two light classes. Never serialize an instance,
## accept arbitrary property keys, or change the runtime/import factories.
const Properties := preload("res://addons/roblox_studio/studio_property_commands.gd")
const SAVE := 223
const RESET := 224
const POINT := "PointLight"
const SPOT := "SpotLight"
const FILE := "light-defaults-v1.json"
const LIMIT := 4096


static func _path(host: Node) -> String:
	if not is_instance_valid(host.studio_layout_state): return ""
	var path: String = host.studio_layout_state.path
	if not path.begins_with("user://") or ".." in path or "\\" in path or path.get_file().to_lower() in ["", FILE]:
		return ""
	return path.get_base_dir().path_join(FILE)


static func _kind(node: Node) -> String:
	var name_ := str(node.get_meta("roblox_class", ""))
	if node is OmniLight3D and name_ == POINT: return POINT
	if node is SpotLight3D and name_ == SPOT: return SPOT
	return ""


static func _selected(host: Node) -> Light3D:
	if not is_instance_valid(host.editor_selection): return null
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() != 1: return null
	var lamp := selected[0] as Light3D
	if not is_instance_valid(lamp) or lamp.is_queued_for_deletion() or _kind(lamp).is_empty(): return null
	if not host.is_ancestor_of(lamp) or not host._is_studio_ai_scene_node(lamp): return null
	return lamp


static func _number(value: Variant, maximum: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= 0 and value <= maximum


static func _valid(kind: String, data: Variant) -> bool:
	if not data is Dictionary or data.size() != (5 if kind == SPOT else 4): return false
	if not data.get("Enabled") is bool or not _number(data.get("Brightness"), 100000.0): return false
	if not _number(data.get("Range"), 100000.0): return false
	if kind == SPOT and not _number(data.get("Angle"), 180.0): return false
	var tint: Variant = data.get("Color")
	if not tint is Array or tint.size() != 3: return false
	for channel in tint:
		if not _number(channel, 1.0): return false
	return kind in [POINT, SPOT]


static func _capture(host: Node, lamp: Light3D) -> Dictionary:
	# Same units as the Properties controls: studs and the full cone angle.
	var scale: float = host._get_workspace_stud_scale()
	if not is_finite(scale) or scale <= 0.0: return {}
	var reach: float = lamp.spot_range if lamp is SpotLight3D else lamp.omni_range
	var tint := lamp.light_color
	var values := {"Brightness": lamp.light_energy, "Enabled": lamp.visible,
		"Range": reach / scale, "Color": [tint.r, tint.g, tint.b]}
	if lamp is SpotLight3D: values["Angle"] = lamp.spot_angle * 2.0
	return values if _valid(_kind(lamp), values) else {}


static func _read(path: String) -> Dictionary:
	if path.is_empty(): return {}
	if not FileAccess.file_exists(path): return {"raw": PackedByteArray(), "lights": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {}
	var size := file.get_length()
	if size <= 0 or size > LIMIT:
		file.close()
		return {}
	var raw := file.get_buffer(size)
	file.close()
	if raw.size() != size: return {}
	var text := raw.get_string_from_utf8()
	if text.to_utf8_buffer() != raw: return {}
	var parser := JSON.new()
	if parser.parse(text) != OK: return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.size() != 2 or not data.get("lights") is Dictionary: return {}
	if not _number(data.get("version"), 1) or data.version != 1: return {}
	for kind in data.lights:
		if not _valid(kind, data.lights[kind]): return {}
	return {"raw": raw, "lights": data.lights}


static func _store(path: String, prior: PackedByteArray, lights: Dictionary) -> bool:
	var bytes := JSON.stringify({"version": 1, "lights": lights}, "", true, true).to_utf8_buffer()
	if bytes.size() > LIMIT or DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return false
	var stage := path + ".%d.%d.next" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(stage): return false
	var file := FileAccess.open(stage, FileAccess.WRITE)
	if file == null: return false
	var complete := file.store_buffer(bytes)
	file.flush()
	complete = complete and file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	# Only replace a still-current snapshot with a complete, readable record.
	if complete and _read(stage).get("raw") == bytes and _read(path).get("raw") == prior:
		if DirAccess.rename_absolute(stage, path) == OK: return true
	DirAccess.remove_absolute(stage)
	return false


static func describe(host: Node, id: int) -> Dictionary:
	var lamp := _selected(host)
	var kind := _kind(lamp) if lamp != null else "Light"
	var caption := ("Save as Default " if id == SAVE else "Reset Default ") + kind
	var reason := ""
	if host._is_studio_editing_locked(false) or host.is_restoring_history:
		reason = "Wait for editing to resume."
	elif lamp == null:
		reason = "Select one PointLight or SpotLight."
	elif _path(host).is_empty():
		reason = "Local preferences are unavailable."
	elif id == SAVE and _capture(host, lamp).is_empty():
		reason = "Check the light values in Properties."
	elif id == RESET and not _read(_path(host)).get("lights", {}).has(kind):
		reason = "No saved default for this light."
	return {"enabled": reason.is_empty(), "reason": reason, "caption": caption,
		"target": lamp.get_instance_id() if lamp != null else 0}


static func execute(host: Node, id: int, expected: int) -> String:
	var lamp := _selected(host)
	if lamp == null or lamp.get_instance_id() != expected: return "Selection changed. Reopen Edit."
	if host._is_studio_editing_locked(false) or host.is_restoring_history: return "Wait for editing to resume."
	var kind := _kind(lamp)
	var path := _path(host)
	var current := _read(path)
	if current.is_empty(): return "Could not read the light defaults. No changes were made."
	var lights: Dictionary = current.lights
	if id == SAVE:
		var values := _capture(host, lamp)
		if values.is_empty(): return "Check the light values in Properties."
		lights[kind] = values
	elif id == RESET and lights.has(kind):
		lights.erase(kind)
	else:
		return "No saved default for this light."
	if not _store(path, current.raw, lights): return "Could not save light defaults. Reopen Edit and try again."
	return "Default %s %s." % [kind, "saved" if id == SAVE else "reset"]


static func apply_to_new(host: Node, lamp: Light3D) -> void:
	var kind := _kind(lamp)
	if kind.is_empty() or host._is_studio_editing_locked(false) or host.is_restoring_history: return
	var lights: Dictionary = _read(_path(host)).get("lights", {})
	if not lights.has(kind): return
	# Write before recording insertion. The ordinary creation undo owns
	# the whole lamp, including these properties, not four separate edits.
	var values: Dictionary = lights[kind]
	for key in values:
		Properties._write(host, lamp, key, values[key])
