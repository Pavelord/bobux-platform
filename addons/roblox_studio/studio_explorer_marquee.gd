extends Control
## Plain primary-button drags from genuine empty Explorer space. Do not steal
## row drags, fold arrows, insertion buttons or the Tree's modifier gestures.
## https://create.roblox.com/docs/studio/explorer#drag-select

const MIN_DRAG := 6.0
var _host: Control
var _tree: Tree
var _origin := Vector2.ZERO
var _box := Rect2()
var _root_id := 0
var _scroll := Vector2.ZERO
var _serial := 0


func install(studio: Control) -> void:
	_host = studio
	_tree = studio.explorer_tree
	name = "ExplorerSelectionBox"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	hide()
	_tree.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_input(false)
	_tree.gui_input.connect(_pointer)
	_tree.resized.connect(_cancel)
	_tree.visibility_changed.connect(_cancel)
	_tree.focus_exited.connect(_cancel)
	_tree.tree_exiting.connect(_cancel)


func tracking() -> bool:
	return _root_id != 0


func _cancel() -> void:
	_root_id = 0
	set_process_input(false)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and tracking(): _cancel()


func _input(event: InputEvent) -> void:
	# Active only while armed. Handle Escape before general editor shortcuts,
	# and disarm if a release is captured by another dock instead of this Tree.
	if not tracking(): return
	if event is InputEventKey and event.pressed:
		_cancel()
		if event.keycode == KEY_ESCAPE: get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT: _cancel()
		elif not event.pressed: _release_watchdog.call_deferred(_serial)


func _release_watchdog(serial: int) -> void:
	if tracking() and serial == _serial: _cancel()


func _available() -> bool:
	return _host.roblox_data_model_ready and _host.roblox_explorer != null \
		and not _host._is_studio_editing_locked(false) and not _host.is_restoring_history \
		and _tree.is_visible_in_tree() and _tree.get_root() != null \
		and _tree.select_mode == Tree.SELECT_MULTI and not get_viewport().gui_is_dragging()


func _same_view(root_id: int) -> bool:
	return _available() and _tree.has_focus() and _tree.get_root().get_instance_id() == root_id \
		and _tree.get_scroll() == _scroll


func _pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_serial += 1
			_cancel()
			if event.ctrl_pressed or event.shift_pressed or event.meta_pressed or event.alt_pressed \
					or event.double_click or not _available(): return
			# Test actual row bounds, not label length: blank space at the end
			# of a short name is still part of the row and can start a move.
			if not Rect2(Vector2.ZERO, _tree.size).grow(-3.0).has_point(event.position) \
					or _tree.get_item_at_position(event.position) != null \
					or _tree.get_item_at_position(Vector2(_tree.size.x * 0.5, event.position.y)) != null: return
			_origin = event.position
			_scroll = _tree.get_scroll()
			_root_id = _tree.get_root().get_instance_id()
			set_process_input(true)
		elif tracking():
			if visible and _same_view(_root_id) and Rect2(Vector2.ZERO, _tree.size).has_point(event.position):
				_tree.accept_event()
				_commit.call_deferred(_area(event.position), _root_id, _serial)
			_cancel()
	elif event is InputEventMouseMotion and tracking():
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0 or not _same_view(_root_id):
			_cancel()
			return
		if not visible and event.position.distance_squared_to(_origin) < MIN_DRAG * MIN_DRAG: return
		_tree.accept_event()
		_box = _area(event.position)
		show()
		queue_redraw()


func _area(point: Vector2) -> Rect2:
	var area := Rect2(_origin, point - _origin).abs()
	# A purely vertical sweep still has a one-pixel intersection with a row.
	area.size = area.size.max(Vector2.ONE)
	return area.intersection(Rect2(Vector2.ZERO, _tree.size))


func _draw() -> void:
	draw_rect(_box, Color("#2979DB2C"))
	draw_rect(_box, Color("#2979DB"), false, 1.0)


func _commit(area: Rect2, root_id: int, serial: int) -> void:
	# Commit once after native Tree handling. Never materialize folded nodes or
	# select context ancestors which merely lead to a direct search match.
	if serial != _serial or not is_inside_tree() or not _same_view(root_id): return
	var filtered: bool = _host.roblox_explorer._displaying_search_results
	var direct: Dictionary = _host.roblox_explorer._direct_matches
	var nodes: Array[Node] = []
	var row := _tree.get_root().get_first_child()
	while row != null:
		var bounds := _tree.get_item_area_rect(row)
		if bounds.position.y >= area.end.y: break
		if row.is_selectable(0) and row.is_visible_in_tree() and bounds.intersects(area):
			var id: Variant = row.get_metadata(0)
			if id is int and is_instance_id_valid(id) and (not filtered or direct.has(id)):
				var target := instance_from_id(id) as Node
				if target != null and not target.is_queued_for_deletion() and _host.is_ancestor_of(target):
					nodes.append(target)
		row = row.get_next_visible()
	_host._set_editor_selection(nodes)
