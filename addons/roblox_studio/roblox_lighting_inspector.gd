@tool
extends RefCounted

## Lighting is a service, not a local Light3D. A command updates the service,
## map payload and scene together and never takes a full geometry snapshot.
const Values := preload("res://addons/roblox_studio/roblox_lighting_values.gd")
const Preview := preload("res://addons/roblox_studio/roblox_lighting_preview.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")


static func environment(host: Node) -> Environment:
	return Preview.environment(host)


static func build(panel: RefCounted, container: VBoxContainer, service: Node) -> void:
	var host: Node = panel._studio
	if not is_instance_valid(host):
		return
	var env := environment(host)
	var sun: DirectionalLight3D = host.sun_light
	var settings: Dictionary = host.current_roblox_environment_settings
	var props := Preview.properties(service, settings)
	var groups := {
		"Appearance": ["Ambient", "Brightness", "ColorShift_Top", "GlobalShadows", "OutdoorAmbient"],
		"Environment": ["ClockTime", "GeographicLatitude", "TimeOfDay"],
		"Exposure": ["ExposureCompensation"],
	}
	if not Preview.has_atmosphere(service, settings):
		groups["Fog"] = ["FogColor", "FogEnd", "FogStart"]
	for title in groups:
		var section: VBoxContainer = panel._add_section(container, title)
		for key in groups[title]:
			var value: Variant = Preview.current_value(props, key, env, sun)
			var commit := _commit.bind(host, service, key)
			var control: Control
			if key == "TimeOfDay":
				var field := LineEdit.new()
				field.text = value
				field.placeholder_text = "HH:MM:SS"
				field.tooltip_text = "24-hour time, e.g. 06:18 or 21:30:45"
				field.text_submitted.connect(commit)
				field.focus_exited.connect(_finish_time.bind(field, host, service))
				control = field
			elif value is Color:
				# Use Studio's own Color3 dialog, but one Lighting delta rather
				# than the generic Color3 history (which can't restore the sun).
				control = panel.make_color_value_button(service, value, commit)
			elif value is bool:
				var toggle := CheckBox.new()
				toggle.button_pressed = value
				toggle.toggled.connect(commit)
				control = toggle
			else:
				var spin := SpinBox.new()
				var bounds: Array = Values.NUMBER_LIMITS[key]
				spin.min_value = bounds[0]
				spin.max_value = bounds[1]
				spin.step = bounds[2]
				spin.set_value_no_signal(value)
				spin.value_changed.connect(commit)
				control = spin
			control.name = "Lighting" + key
			panel._row(section, key, control)


static func _finish_time(field: LineEdit, host: Node, service: Node) -> void:
	if not field.is_inside_tree() or field.is_queued_for_deletion() or not is_instance_valid(service):
		return
	if is_instance_valid(host) and field.text != Values.clock_text(Values.clock_hours(Preview.properties(service, host.current_roblox_environment_settings))):
		_commit(field.text, host, service, "TimeOfDay")


static func _sync_time(host: Node, service: Node) -> void:
	var props := Preview.properties(service, host.current_roblox_environment_settings)
	var hour := Values.clock_hours(props)
	if is_instance_valid(host.time_slider):
		host.time_slider.set_value_no_signal(hour)
	var field := host.inspector_panel.find_child("LightingTimeOfDay", true, false) as LineEdit
	var spin := host.inspector_panel.find_child("LightingClockTime", true, false) as SpinBox
	if field != null:
		field.text = Values.clock_text(hour)
	if spin != null:
		spin.set_value_no_signal(hour)


static func _commit(value: Variant, host: Node, service: Node, key: String) -> void:
	if not is_instance_valid(host) or not is_instance_valid(service) or host.is_restoring_history:
		return
	if service.is_queued_for_deletion() or host.editor_selection.get_nodes() != [service] or host._is_studio_editing_locked(false):
		return
	var env := environment(host)
	var sun: DirectionalLight3D = host.sun_light
	if env == null or not is_instance_valid(sun):
		return
	var settings: Dictionary = host.current_roblox_environment_settings
	var before := Preview.capture_state(service, settings, env, sun)
	if not Preview.edit(service, settings, env, sun, key, value, host._get_workspace_stud_scale()):
		if key == "TimeOfDay" and Values.parse_clock(str(value)) < 0:
			if is_instance_valid(host.toolbar_status_label):
				host.toolbar_status_label.text = "Invalid time. Use HH:MM or HH:MM:SS."
			_sync_time(host, service)
		return
	host.set_meta("roblox_lighting_properties", settings.lighting.duplicate(true))
	var after := Preview.capture_state(service, settings, env, sun)
	var change := {"service": weakref(service), "document": settings, "before": before, "after": after}
	History.append(host, {"label": "Lighting." + key, "lighting_edit": change})
	if key == "TimeOfDay" or key == "ClockTime":
		_sync_time(host, service)
	elif value is Color:
		host._show_properties_for_node(service)


static func apply(host: Node, edit: Dictionary, direction: String) -> bool:
	if not is_same(edit.document, host.current_roblox_environment_settings):
		return false
	var service: Node = edit.service.get_ref()
	var env := environment(host)
	if not is_instance_valid(service) or not host.is_ancestor_of(service) or env == null or not is_instance_valid(host.sun_light):
		return false
	var effect: Node = History.TreeEdit._resolve(host, edit.effect) if edit.has("effect") else null
	if edit.has("effect") and (not is_instance_valid(effect) or not host.is_ancestor_of(effect)):
		return false
	host.is_restoring_history = true
	var settings: Dictionary = host.current_roblox_environment_settings
	Preview.restore_state(edit[direction], service, settings, env, host.sun_light)
	if settings.get("lighting") is Dictionary:
		host.set_meta("roblox_lighting_properties", settings.lighting.duplicate(true))
	elif host.has_meta("roblox_lighting_properties"):
		host.remove_meta("roblox_lighting_properties")
	if effect != null:
		effect.set_meta("roblox_properties", edit[direction].effect_props.duplicate(true))
		if effect.get_meta("roblox_class", "") == "Atmosphere":
			if settings.get("atmosphere") is Dictionary:
				host.set_meta("roblox_atmosphere_properties", settings.atmosphere.duplicate(true))
			elif host.has_meta("roblox_atmosphere_properties"):
				host.remove_meta("roblox_atmosphere_properties")
		if host.editor_selection.get_nodes() == [effect]:
			host._show_properties_for_node(effect)
	_sync_time(host, service)
	if host.editor_selection.get_nodes() == [service]:
		host._show_properties_for_node(service)
	host.is_restoring_history = false
	return true
