extends Node
## Reparents live editor panels. Documents, selection and signals stay in Studio.
signal visibility_synced
var host: Node
var layout: Node
var panels := {}
var homes := {}
var windows := {}
var geometry := {}
var elapsed := 0.0

func configure(studio: Node, preferences: Node, controls: Dictionary) -> void:
	host = studio
	layout = preferences
	panels = controls
	for key in panels:
		var panel: Control = panels[key]
		homes[key] = {"parent": panel.get_parent(), "index": panel.get_index()}
		geometry[key] = {"position": [80, 100], "size": [360, 600]}

func is_floating(key: String) -> bool:
	return windows.has(key)

func toggle(key: String) -> void:
	set_floating(key, not is_floating(key))
	layout.changed()

func set_floating(key: String, enabled: bool) -> void:
	if not panels.has(key) or enabled == is_floating(key): return
	var panel: Control = panels[key]
	if enabled:
		var window := Window.new()
		window.hide()
		window.name = "Floating" + key.capitalize()
		window.title = key.capitalize() + " · Bobux Studio"
		window.force_native = true
		window.transient = true
		window.min_size = Vector2i(270, 240)
		window.close_requested.connect(func(): host._set_tool_window_visible(key, false))
		add_child(window)
		var surface := MarginContainer.new()
		surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		window.add_child(surface)
		panel.reparent(surface, false)
		windows[key] = window
		_apply_geometry(key)
	else:
		_remember_geometry(key)
		var window: Window = windows[key]
		panel.reparent(homes[key].parent, false)
		homes[key].parent.move_child(panel, mini(int(homes[key].index), homes[key].parent.get_child_count() - 1))
		windows.erase(key)
		window.hide()
		window.queue_free()
	_refresh_button(key)
	sync_visibility()

func _refresh_button(key: String) -> void:
	var button: Button = panels[key].find_child("FloatDockButton", true, false)
	if button != null:
		button.text = ""
		var path := "M2 5h7v7H2zM5 5V2h7v7H9" if is_floating(key) else "M7 2h5v5M12 2L5 9M6 4H2v8h8V8"
		button.icon = preload("res://addons/roblox_studio/studio_chrome_theme.gd").svg('<path d="%s" fill="none" stroke="#405B73" stroke-width="1.25" stroke-linejoin="round"/>' % path)
		button.tooltip_text = "Dock " + key.capitalize() if is_floating(key) else "Float " + key.capitalize()

func sync_visibility() -> void:
	for key in windows:
		var show_panel: bool = panels[key].visible and not host._script_focus_mode
		windows[key].visible = show_panel
	# Floating panels don't reserve a strip inside the main window.
	host.right_side.visible = not host._script_focus_mode and (
		(panels.explorer.visible and not is_floating("explorer")) or
		(panels.properties.visible and not is_floating("properties")))
	visibility_synced.emit()

func capture() -> Dictionary:
	var result := {}
	for key in panels:
		_remember_geometry(key)
		result[key] = geometry[key].duplicate(true)
		result[key]["floating"] = is_floating(key)
	return result

func apply(placements: Dictionary) -> void:
	for key in placements:
		geometry[key] = {"position": placements[key].position.duplicate(), "size": placements[key].size.duplicate()}
		set_floating(key, placements[key].floating)
		if is_floating(key): _apply_geometry(key)
	sync_visibility()

func _apply_geometry(key: String) -> void:
	var data: Dictionary = geometry[key]
	var area := Rect2i(Vector2i(data.position[0], data.position[1]), Vector2i(data.size[0], data.size[1]))
	if DisplayServer.get_name() != "headless":
		var screen := DisplayServer.get_primary_screen()
		for index in DisplayServer.get_screen_count():
			if DisplayServer.screen_get_usable_rect(index).has_point(area.position): screen = index
		var usable := DisplayServer.screen_get_usable_rect(screen)
		area.size = area.size.clamp(Vector2i(270, 240), usable.size.max(Vector2i(270, 240)))
		area.position.x = clampi(area.position.x, usable.position.x, usable.end.x - area.size.x)
		area.position.y = clampi(area.position.y, usable.position.y + 32, maxi(usable.position.y + 32, usable.end.y - area.size.y))
	windows[key].size = area.size
	windows[key].position = area.position
	_remember_geometry(key)

func _remember_geometry(key: String) -> void:
	if not is_floating(key): return
	var window: Window = windows[key]
	geometry[key] = {"position": [window.position.x, window.position.y], "size": [window.size.x, window.size.y]}

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < 0.25 or not is_instance_valid(layout): return
	elapsed = 0
	var moved := false
	for key in windows:
		if not windows[key].visible: continue
		var before: Dictionary = geometry[key].duplicate(true)
		_remember_geometry(key)
		moved = moved or before != geometry[key]
	if moved: layout.changed()

func has_text_focus() -> bool:
	for window: Window in windows.values():
		if not window.visible or not window.has_focus(): continue
		var focused: Control = window.gui_get_focus_owner()
		while focused != null:
			if focused is LineEdit or focused is TextEdit or focused is SpinBox: return true
			focused = focused.get_parent() as Control
	return false
