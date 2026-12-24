@tool
extends RefCounted

## Authoring support is intentionally restricted to what the current Bobux
## renderer can preview. Unknown properties/children are retained unmodified.
const Values := preload("res://addons/roblox_studio/roblox_lighting_values.gd")
const Preview := preload("res://addons/roblox_studio/roblox_lighting_preview.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Grading := preload("res://addons/roblox_studio/studio_color_grading.gd")
const DEFAULTS := {
	"ColorGradingEffect": {"Enabled": true, "TonemapperPreset": 0},
	"BloomEffect": {"Enabled": true, "Intensity": 1.0, "Size": 24.0, "Threshold": 2.0},
	"Atmosphere": {"Color": [0.78, 0.78, 0.78], "Density": 0.3, "Haze": 0.0, "Glare": 0.0, "Offset": 0.25},
	"ColorCorrectionEffect": {"Enabled": true, "Brightness": 0.0, "Contrast": 0.0, "Saturation": 0.0},
}
const BOUNDS := {
	"Intensity": [0, 2, 0.01], "Size": [0, 56, 1], "Threshold": [0, 4, 0.01],
	"Density": [0, 1, 0.001], "Haze": [0, 10, 0.01], "Glare": [0, 10, 0.01], "Offset": [-1, 1, 0.01],
	"Brightness": [-1, 1, 0.01], "Contrast": [-1, 1, 0.01], "Saturation": [-1, 1, 0.01],
}


static func _props(node: Node) -> Dictionary:
	var raw: Variant = node.get_meta("roblox_properties", {})
	var props: Dictionary = raw.duplicate(true) if raw is Dictionary else {}
	var defaults: Dictionary = DEFAULTS.get(node.get_meta("roblox_class", ""), {})
	props.merge(defaults, false)
	return props


static func _number(props: Dictionary, key: String, kind: String) -> float:
	var limits: Array = BOUNDS[key]
	return clampf(Values.number(props.get(key), DEFAULTS[kind][key]), limits[0], limits[1])


static func build(panel: RefCounted, container: VBoxContainer, node: Node, kind: String) -> void:
	var host: Node = panel._studio
	var props := _props(node)
	var group: VBoxContainer = panel._add_section(container, "Appearance")
	for key in DEFAULTS[kind]:
		var commit := _commit.bind(host, node, key)
		var control: Control
		if key == "Enabled":
			var toggle := CheckBox.new()
			toggle.button_pressed = bool(props[key])
			toggle.toggled.connect(commit)
			control = toggle
		elif key == "TonemapperPreset":
			var menu := OptionButton.new()
			menu.add_item("Default", 0)
			menu.add_item("Retro", 1)
			menu.select(Grading.preset(props[key]))
			menu.item_selected.connect(commit)
			menu.tooltip_text = "Retro softens contrast and saturation using the Bobux tone curve."
			control = menu
		elif key == "Color":
			control = panel.make_color_value_button(node, Values.color(props[key], Color.GRAY), commit)
		else:
			var spin := SpinBox.new()
			var bounds: Array = BOUNDS[key]
			spin.min_value = bounds[0]
			spin.max_value = bounds[1]
			spin.step = bounds[2]
			spin.set_value_no_signal(_number(props, key, kind))
			spin.value_changed.connect(commit)
			if key == "Size":
				spin.tooltip_text = "Bobux approximates bloom size using glow spread, not a pixel radius."
			elif key == "Glare":
				spin.tooltip_text = "Use Haze above zero to see glare."
			control = spin
		control.name = kind + key
		panel._row(group, key, control)


static func _commit(value: Variant, host: Node, node: Node, key: String) -> void:
	if not is_instance_valid(host) or not is_instance_valid(node) or host.is_restoring_history or host._is_studio_editing_locked(false):
		return
	if node.is_queued_for_deletion() or host.editor_selection.get_nodes() != [node]:
		return
	var kind := str(node.get_meta("roblox_class", ""))
	if not DEFAULTS.has(kind) or not DEFAULTS[kind].has(key):
		return
	var before: Dictionary = node.get_meta("roblox_properties", {}).duplicate(true)
	var props := _props(node)
	if key == "Enabled" and value is bool:
		props[key] = value
	elif key == "TonemapperPreset" and value is int and value in [0, 1]:
		if value == Grading.preset(props[key]): return
		props[key] = value
	elif key == "Color" and value is Color:
		props[key] = Values.rgb(value)
	elif BOUNDS.has(key) and (value is float or value is int) and is_finite(float(value)):
		props[key] = clampf(value, BOUNDS[key][0], BOUNDS[key][1])
	else:
		return
	if before == props:
		return
	var service: Node = host.data_model.get_service("Lighting")
	var env := Preview.environment(host)
	if not is_instance_valid(service) or not is_instance_valid(host.sun_light) or env == null:
		return
	var settings: Dictionary = host.current_roblox_environment_settings
	var prior := Preview.capture_state(service, settings, env, host.sun_light)
	prior["effect_props"] = before
	node.set_meta("roblox_properties", props)
	if node.get_parent() == service:
		_render(host, service, kind)
	var next := Preview.capture_state(service, settings, env, host.sun_light)
	next["effect_props"] = props.duplicate(true)
	# Children are re-instantiated by Stop. The existing document endpoint
	# resolves that replacement by ref and refuses ambiguous matches.
	var endpoint := History.TreeEdit._endpoint(host, node)
	var edit := {"effect": endpoint, "service": weakref(service), "document": settings, "before": prior, "after": next}
	History.append(host, {"label": kind + "." + key, "lighting_edit": edit})
	if value is Color:
		host._show_properties_for_node(node)


## A service-scoped listener covers insert, paste, delete, reparent and their
## Undo/Redo paths without modifying those generic tree operations. It never
## runs over a partially constructed manifest or while restoring Play mode.
static func watch(host: Node) -> void:
	if not is_instance_valid(host.data_model):
		return
	var service: Node = host.data_model.get_service("Lighting")
	if not is_instance_valid(service):
		return
	unwatch(service)
	var state := {"members": _members(service), "document": host.current_roblox_environment_settings}
	var callback := _changed.bind(host, service, state)
	service.set_meta(&"_bobux_lighting_watch", callback)
	service.child_order_changed.connect(callback)


static func unwatch(service: Node) -> void:
	if not service.has_meta(&"_bobux_lighting_watch"):
		return
	var previous: Callable = service.get_meta(&"_bobux_lighting_watch")
	if service.child_order_changed.is_connected(previous):
		service.child_order_changed.disconnect(previous)
	service.remove_meta(&"_bobux_lighting_watch")


static func _members(service: Node) -> Dictionary:
	var groups := {}
	for kind in DEFAULTS:
		groups[kind] = []
	for child in service.get_children():
		var kind := str(child.get_meta("roblox_class", ""))
		if groups.has(kind) and not child.is_queued_for_deletion():
			groups[kind].append(child.get_instance_id())
	return groups


static func _changed(host: Node, service: Node, state: Dictionary) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
		return
	if not is_same(state.document, host.current_roblox_environment_settings):
		return
	var before: Dictionary = state.members
	state.members = _members(service)
	if host.studio_playtest_active or host.studio_operation_busy or host.has_meta(&"_rbxl_staging_document"):
		return
	for kind in DEFAULTS:
		if state.members[kind] != before[kind]:
			_render(host, service, kind)


static func _render(host: Node, service: Node, kind: String) -> void:
	var env := Preview.environment(host)
	if env == null:
		return
	var settings: Dictionary = host.current_roblox_environment_settings
	var active: Array[Dictionary] = []
	for child in service.get_children():
		if child.is_queued_for_deletion() or child.get_meta("roblox_class", "") != kind:
			continue
		var props := _props(child)
		if kind == "Atmosphere" or props.get("Enabled", true):
			active.append(props)
	match kind:
		"BloomEffect":
			_bloom(active, env)
		"ColorGradingEffect":
			Grading.refresh(service, env, settings)
		"ColorCorrectionEffect":
			# Correct the ungraded frame first; a currently active preset
			# must not accumulate or disappear when saturation is edited.
			Grading.restore(env, settings)
			_correction(active, env)
			Grading.refresh(service, env, settings)
		"Atmosphere":
			if active.is_empty():
				settings.erase("atmosphere")
				if host.has_meta("roblox_atmosphere_properties"):
					host.remove_meta("roblox_atmosphere_properties")
				env.fog_sky_affect = 0.08
				env.fog_sun_scatter = 0.0
				env.fog_aerial_perspective = 0.0
				Preview._apply_fog(Preview.properties(service, settings), env, host._get_workspace_stud_scale())
			else:
				var chosen: Dictionary = active[0]
				settings["atmosphere"] = chosen.duplicate(true)
				host.set_meta("roblox_atmosphere_properties", chosen.duplicate(true))
				_atmosphere(chosen, env, host._get_workspace_stud_scale())
	Preview._capture_render(settings, env, host.sun_light)


## Compatibility has one glow pass. Compose enabled contributions with an
## intensity-weighted spread and minimum threshold, never override each other
## merely because an unrelated, disabled instance follows the enabled one.
static func _bloom(active: Array[Dictionary], env: Environment) -> void:
	var strength := 0.0
	var weighted := 0.0
	var threshold := 4.0
	for props in active:
		var intensity := _number(props, "Intensity", "BloomEffect")
		var radius := _number(props, "Size", "BloomEffect")
		if intensity <= 0.0 or radius <= 0.0:
			continue
		strength += intensity
		weighted += radius * intensity
		threshold = minf(threshold, _number(props, "Threshold", "BloomEffect"))
	env.glow_enabled = strength > 0.0
	env.glow_intensity = minf(strength, 2.0)
	env.glow_bloom = weighted / (strength * 160.0) if strength > 0.0 else 0.0
	env.glow_hdr_threshold = threshold if strength > 0.0 else 1.0


static func _correction(active: Array[Dictionary], env: Environment) -> void:
	var brightness := 1.0
	var contrast := 1.0
	var saturation := 1.0
	for props in active:
		brightness += _number(props, "Brightness", "ColorCorrectionEffect")
		contrast *= 1.0 + _number(props, "Contrast", "ColorCorrectionEffect")
		saturation *= 1.0 + _number(props, "Saturation", "ColorCorrectionEffect")
	env.adjustment_enabled = not active.is_empty()
	env.adjustment_brightness = clampf(brightness, 0.0, 3.0)
	env.adjustment_contrast = clampf(contrast, 0.0, 3.0)
	env.adjustment_saturation = clampf(saturation, 0.0, 3.0)


## Exponential distance fog in Godot units, not a physical scattering model.
static func _atmosphere(props: Dictionary, env: Environment, units: float) -> void:
	var density := _number(props, "Density", "Atmosphere")
	var haze := _number(props, "Haze", "Atmosphere") / 10.0
	var glare := _number(props, "Glare", "Atmosphere") / 10.0
	var offset := _number(props, "Offset", "Atmosphere")
	env.fog_enabled = density > 0.0 or haze > 0.0
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Values.color(props.get("Color"), Color(0.78, 0.78, 0.78))
	env.fog_density = clampf((density * density * 0.004 + haze * 0.002) / maxf(0.01, units), 0.0, 0.05)
	env.fog_sky_affect = clampf(0.05 + density * 0.24 + haze * 0.6 - offset * 0.1, 0.0, 1.0)
	env.fog_aerial_perspective = haze
	env.fog_sun_scatter = clampf(glare * haze, 0.0, 1.0)
