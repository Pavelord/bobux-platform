extends Node
## Device preferences only; never serialized into a user's place or play world.
var host: Node
var path := ""
var panels := {}
var splits := {}
var defaults := {}
var timer: Timer
var applying := false
var pending_state := {}
var docks: Node
var chrome: Node
var output: PanelContainer
var wide_explorer := false
var show_hover_over := true

func configure(studio: Node, filename: String) -> void:
	host = studio
	path = filename
	panels = {"explorer": studio.explorer_dock_panel, "properties": studio.properties_dock_panel, "toolbox": studio.toolbox_dock_panel}
	docks = preload("res://addons/roblox_studio/studio_floating_docks.gd").new()
	add_child(docks)
	docks.configure(studio, self, panels)
	for key in ["MainSplit", "WorkspaceAndDocksSplit", "RightDockSplit"]:
		splits[key] = studio.main_container.find_child(key, true, false)
		if is_instance_valid(splits[key]): splits[key].dragged.connect(func(_offset): changed())
	chrome = preload("res://addons/roblox_studio/studio_workspace_chrome.gd").new()
	add_child(chrome)
	chrome.configure(studio, self)
	output = preload("res://addons/roblox_studio/studio_output_dock.gd").new()
	output.configure(studio)
	docks.visibility_synced.connect(chrome.sync)
	host.toolbox_content_tabs.tab_changed.connect(func(_tab: int): changed())
	timer = Timer.new()
	timer.one_shot = true
	timer.wait_time = 0.3
	timer.timeout.connect(_flush_pending)
	add_child(timer)
	# Signal connection is automatically removed if an embedded Studio closes
	# before its first frame. An await would resume a destroyed class instance.
	get_tree().process_frame.connect(_finish_configure, CONNECT_ONE_SHOT)

func open_output() -> void:
	if is_instance_valid(output): output.show()

func begin_console_command() -> void:
	if is_instance_valid(output): output.begin_console_command()

func finish_console_command(result: Dictionary) -> void:
	if is_instance_valid(output): output.finish_console_command(result)

func is_output_control(control: Control) -> bool:
	return is_instance_valid(output) and (control == output or control == output.toggle or output.is_ancestor_of(control))

func reveal_active_tab() -> void:
	if is_instance_valid(chrome): chrome.reveal_active_tab()

func _finish_configure() -> void:
	if not is_inside_tree() or not is_instance_valid(host): return
	defaults = capture()
	if not path.is_empty() and FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null and file.get_length() <= 16384:
			var value: Variant = JSON.parse_string(file.get_as_text())
			if valid(value): apply(value)
	_sync_menu()

func capture() -> Dictionary:
	var result := {"version": 1, "panels": {}, "splits": {}, "placements": docks.capture(), "ribbon_folded": chrome.ribbon_folded}
	result["toolbar"] = chrome.toolbar_options.capture()
	result["wide_explorer"] = wide_explorer
	result["show_hover_over"] = show_hover_over
	result["assistant"] = host.toolbox_content_tabs.current_tab == 1
	result["camera_scroll_multiplier"] = get_meta("camera_scroll_multiplier", 1.0)
	if host.roblox_explorer != null:
		result["explorer"] = {
			"expand_hierarchy_when_selecting": host.roblox_explorer.expand_hierarchy_when_selecting,
			"increment_names_for_new_instances": host.roblox_explorer.increment_names_for_new_instances,
			"services": host.roblox_explorer.service_visibility.duplicate(),
		}
	for key in panels: result.panels[key] = panels[key].visible
	for key in splits:
		var split: SplitContainer = splits[key]
		if not is_instance_valid(split): continue
		var axis := split.size.y if split.vertical else split.size.x
		var fractions: Array = []
		for offset in split.split_offsets: fractions.append(clampf(float(offset) / maxf(axis, 1), -1, 1))
		result.splits[key] = fractions
	return result

func valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("version") != 1 or not value.get("panels") is Dictionary or not value.get("splits") is Dictionary: return false
	if value.has("toolbar") and not preload("res://addons/roblox_studio/studio_toolbar_options.gd").valid(value.toolbar): return false
	if value.has("camera_scroll_multiplier") and value.camera_scroll_multiplier not in preload("res://addons/roblox_studio/studio_view_options.gd").SPEEDS: return false
	if value.has("ribbon_folded") and not value.ribbon_folded is bool: return false
	# Optional v1 settings must be real booleans; never coerce strings or 0/1.
	for setting in ["wide_explorer", "assistant", "show_hover_over"]:
		if value.has(setting) and not value[setting] is bool: return false
	if value.has("explorer") and (not value.explorer is Dictionary or not value.explorer.get("expand_hierarchy_when_selecting") is bool): return false
	if value.has("explorer") and not value.explorer.get("increment_names_for_new_instances", false) is bool: return false
	if value.has("explorer") and value.explorer.has("services"):
		var overrides: Variant = value.explorer.services
		if not overrides is Dictionary or overrides.size() > 256: return false
		for service in overrides:
			if not service is String or not service.is_valid_identifier() or service.length() > 128 or not overrides[service] is bool:
				return false
	for key in value.panels:
		if not panels.has(key) or not value.panels[key] is bool: return false
	for key in value.splits:
		if not splits.has(key) or not value.splits[key] is Array or value.splits[key].size() > 2: return false
		for number in value.splits[key]:
			if not (number is float or number is int) or not is_finite(float(number)) or absf(number) > 1: return false
	if value.has("placements"):
		if not value.placements is Dictionary: return false
		for key in value.placements:
			var entry: Variant = value.placements[key]
			if not panels.has(key) or not entry is Dictionary or not entry.get("floating") is bool: return false
			for field in ["position", "size"]:
				if not entry.get(field) is Array or entry[field].size() != 2: return false
				for number in entry[field]:
					if not (number is float or number is int) or not is_finite(float(number)) or absf(number) > 100000 or number != int(number): return false
			if entry.size[0] < 270 or entry.size[1] < 240 or entry.size[0] > 8192 or entry.size[1] > 8192: return false
	return true

func apply(value: Dictionary) -> void:
	if not valid(value): return
	applying = true
	wide_explorer = value.get("wide_explorer", false)
	show_hover_over = value.get("show_hover_over", true)
	host.toolbox_content_tabs.current_tab = 1 if value.get("assistant", false) else 0
	chrome.ribbon_folded = value.get("ribbon_folded", false)
	chrome.toolbar_options.apply(value.get("toolbar", {}))
	set_meta("camera_scroll_multiplier", value.get("camera_scroll_multiplier", 1.0))
	chrome.view_options._sync()
	if value.has("explorer") and host.roblox_explorer != null:
		host.roblox_explorer.expand_hierarchy_when_selecting = value.explorer.expand_hierarchy_when_selecting
		host.roblox_explorer.increment_names_for_new_instances = value.explorer.get("increment_names_for_new_instances", false)
		var overrides: Dictionary = value.explorer.get("services", {})
		if host.roblox_explorer.service_visibility != overrides:
			host.roblox_explorer.service_visibility = overrides.duplicate()
			host._refresh_explorer()
	if value.has("placements"): docks.apply(value.placements)
	for key in value.panels: panels[key].visible = value.panels[key]
	for key in value.splits:
		var split: SplitContainer = splits[key]
		var axis := split.size.y if split.vertical else split.size.x
		var offsets := PackedInt32Array()
		for fraction in value.splits[key]: offsets.append(roundi(fraction * axis))
		split.split_offsets = offsets
	docks.sync_visibility()
	chrome.fit_docks()
	applying = false
	_sync_menu()

func _sync_menu() -> void:
	for pair in [["explorer",501], ["properties",502], ["toolbox",503]]:
		var active: bool = panels[pair[0]].visible and (pair[0] != "toolbox" or host.toolbox_content_tabs.current_tab == 0)
		host._set_studio_menu_item_checked("Window", pair[1], active)

func workspace_preset(wide: bool) -> void:
	# Explicit desktop actions only. Never replace custom tabs, camera,
	# search, editor buffers, or any of the place's objects.
	if defaults.is_empty() or host._is_studio_editing_locked(false): return
	host._set_script_focus_mode(false)
	var state := capture()
	state.panels = {"toolbox": wide, "explorer": true, "properties": not wide}
	state.assistant = wide
	state.wide_explorer = wide
	for key in state.placements:
		state.placements[key].floating = false
	for key in state.splits:
		state.splits[key] = [0]
	apply(state)
	save()

func changed() -> void:
	_sync_menu()
	docks.sync_visibility()
	if applying or not is_instance_valid(timer) or bool(host._script_focus_mode) or host.studio_playtest_active: return
	# The right container must not leave an empty strip after both docks close.
	if not path.is_empty():
		pending_state = capture()
		timer.start()

func save() -> void:
	if path.is_empty() or applying or bool(host._script_focus_mode) or host.studio_playtest_active: return
	pending_state = capture()
	_flush_pending()

func _flush_pending() -> void:
	if path.is_empty() or pending_state.is_empty(): return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".next", FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(pending_state, "  "))
	file.flush()
	file.close()
	var error := DirAccess.rename_absolute(path + ".next", path)
	if error != OK: push_warning("Studio layout could not be saved: " + error_string(error))
	else: pending_state.clear()

func _exit_tree() -> void:
	# Flush a captured user edit even if focus/Play hid docks before debounce.
	# No live panel reads here: children may already be leaving the tree.
	_flush_pending()

func reset_layout() -> void:
	if defaults.is_empty(): return
	host._set_script_focus_mode(false)
	var reset := defaults.duplicate(true)
	reset.toolbar = chrome.toolbar_options.with_custom(defaults.get("toolbar", {}))
	apply(reset)
	save()
