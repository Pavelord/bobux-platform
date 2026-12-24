extends Control
## Thin edit-time input layer. Rendered Controls are disposable; edits always
## land on the corresponding authored StarterGui, never on a running PlayerGui.
const Design = preload("res://addons/roblox_studio/studio_gui_design.gd")
const Runtime = Design.Runtime
const BLUE := Color("#1584f5")
const HANDLES := [
	Vector2(0, 0), Vector2(.5, 0), Vector2(1, 0), Vector2(1, .5),
	Vector2(1, 1), Vector2(.5, 1), Vector2(0, 1), Vector2(0, .5)
]
var _studio: Node
var _items: Array[Control] = []
var _by_source := {}
var _source := {}
var _selected: Control
var _drag: Control
var _handle := -1
var _start: Vector2
var _before: Rect2
var _changes := {}

static func attach(studio: Node, gui_root: Control, authored: Dictionary, views: Dictionary) -> void:
	var editor := new()
	editor.name = "GuiEditHandles"
	editor._studio = studio
	var layers := {}
	for ref in views:
		var view: Control = views[ref]
		var logical: Variant = authored.get(ref)
		if not logical is Control or view.get_meta("roblox_class", "") in Design.ROOTS:
			continue
		# Older projects also carried Enabled on ordinary widgets. Only the
		# LayerCollector uses Enabled; Visible controls the actual GuiObject.
		if view.visible:
			view.visible = logical.visible and bool(logical.get_meta("roblox_properties", {}).get("Visible", true))
		if view is Button and view.disabled:
			# Editor previews are non-interactive, not authored disabled states.
			view.add_theme_stylebox_override("disabled", view.get_theme_stylebox("normal"))
			view.add_theme_color_override("font_disabled_color", view.get_theme_color("font_color"))
		var layer := view.z_index
		var ancestor := view.get_parent_control()
		while ancestor != null and ancestor != gui_root:
			layer += ancestor.z_index
			ancestor = ancestor.get_parent_control()
		if not layers.has(layer):
			layers[layer] = []
		layers[layer].append(view)
		editor._source[view] = logical
		editor._by_source[logical] = view
	if layers.is_empty():
		editor.free()
		return
	var order := layers.keys()
	order.sort()
	for layer in order:
		editor._items.append_array(layers[layer])
	editor._items.reverse()
	editor.z_index = 3500
	editor.mouse_filter = Control.MOUSE_FILTER_PASS
	gui_root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Selection tools need the projected dimensions, not the hidden DataModel
## node's fallback rectangle. Return nothing for hidden/stale projections.
func view_for(source: Node) -> Control:
	if not is_instance_valid(source) or source.is_queued_for_deletion() or is_queued_for_deletion():
		return null
	var view: Control = _by_source.get(source)
	return view if is_instance_valid(view) and not view.is_queued_for_deletion() and view.is_visible_in_tree() else null

func _process(_delta: float) -> void:
	# Reopening a document can free the old Explorer selection before the
	# new HUD processes its first frame. Test validity before checking type.
	if not is_instance_valid(_selected) and (not is_instance_valid(_studio.explorer_selected_node) or not _studio.explorer_selected_node is Control):
		return
	var nodes: Array = _studio.editor_selection.get_nodes()
	var selected: Control = _by_source.get(nodes[0]) if nodes.size() == 1 else null
	if selected != _selected:
		_selected = selected
		queue_redraw()

func _transform(view: Control) -> Transform2D:
	return get_global_transform().affine_inverse() * view.get_global_transform()

func _inside(view: Control, point: Vector2) -> bool:
	var transform := _transform(view)
	if is_zero_approx(transform.determinant()):
		return false
	return Rect2(Vector2.ZERO, view.size).has_point(transform.affine_inverse() * point)

func _clipped(view: Control, point: Vector2) -> bool:
	var parent := view.get_parent_control()
	while parent != null and parent != get_parent():
		if parent.clip_contents and not _inside(parent, point):
			return true
		parent = parent.get_parent_control()
	return false

func _pick(point: Vector2) -> Control:
	for view in _items:
		if not is_instance_valid(view) or not view.is_visible_in_tree() or not _inside(view, point):
			continue
		if not is_instance_valid(_source[view]) or _clipped(view, point):
			continue
		if view.get_meta("roblox_class", "") in ["Frame", "CanvasGroup"] and view != _selected:
			if float(_source[view].get_meta("roblox_properties", {}).get("BackgroundTransparency", 0.0)) >= 1.0:
				continue
		return view
	return null

func _handle_at(point: Vector2) -> int:
	if not is_instance_valid(_selected) or not _selected.is_visible_in_tree():
		return -1
	var transform := _transform(_selected)
	for i in HANDLES.size():
		if (transform * (_selected.size * HANDLES[i])).distance_squared_to(point) <= 36.0:
			return i
	return -1

func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point) or _studio._is_studio_editing_locked(false):
		return false
	return _handle_at(point) >= 0 or _pick(point) != null

func _draw() -> void:
	if not is_instance_valid(_selected) or not _selected.is_visible_in_tree():
		return
	var transform := _transform(_selected)
	var points := PackedVector2Array()
	for h in HANDLES:
		points.append(transform * (_selected.size * h))
	points.append(points[0])
	draw_polyline(points, BLUE, 1.5)
	for point in points:
		var rect := Rect2(point - Vector2(3.5, 3.5), Vector2(7, 7))
		draw_rect(rect, Color.WHITE)
		draw_rect(rect, BLUE, false)
	var caption := "%d × %d" % [roundi(_selected.size.x), roundi(_selected.size.y)]
	var font := get_theme_default_font()
	var width := ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var badge := Vector2(width + 12, 19)
	var origin := points[5] + Vector2(-badge.x * .5, 9.0)
	if origin.y + badge.y > size.y:
		origin.y = points[1].y - badge.y - 9.0
	origin = origin.clamp(Vector2.ZERO, (size - badge).max(Vector2.ZERO)).round()
	draw_rect(Rect2(origin, badge), Color("#ffdf68"))
	draw_string(font, origin + Vector2(6, 14), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#1c221f"))

func _gui_input(event: InputEvent) -> void:
	if _studio._is_studio_editing_locked():
		return
	if event is InputEventMouseMotion:
		var handle := _handle if is_instance_valid(_drag) else _handle_at(event.position)
		mouse_default_cursor_shape = CURSOR_MOVE if handle < 0 else [CURSOR_FDIAGSIZE, CURSOR_VSIZE, CURSOR_BDIAGSIZE, CURSOR_HSIZE][handle % 4]
		if is_instance_valid(_drag):
			_preview(event.position)
			accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_handle = _handle_at(event.position)
			_drag = _selected if _handle >= 0 else _pick(event.position)
			if not is_instance_valid(_drag):
				return
			_start = event.position
			_before = Rect2(_drag.position, _drag.size)
			_changes = {}
			_studio._set_editor_selection([_source[_drag]])
			accept_event()
			# A layout overwrites these values after every solve. Do not write
			# a hidden Position or claim a drag that will immediately snap back.
			var parent: Node = _source[_drag].get_parent()
			for child in parent.get_children():
				var layout := str(child.get_meta("roblox_class", ""))
				if layout == "UIGridLayout" or (_handle < 0 and layout in ["UIListLayout", "UIPageLayout"]):
					if _studio.toolbar_status_label:
						_studio.toolbar_status_label.text = layout + " controls this object. Edit LayoutOrder or the layout."
					_drag = null
					break
		elif is_instance_valid(_drag):
			_preview(event.position)
			accept_event()
			_finish(true)

func _input(event: InputEvent) -> void:
	if is_instance_valid(_drag) and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_instance_valid(_drag):
		_finish(false)
	elif what == NOTIFICATION_RESIZED:
		queue_redraw()

func _preview(point: Vector2) -> void:
	if not is_instance_valid(_source[_drag]):
		_finish(false)
		return
	var source: Control = _source[_drag]
	var delta := point - _start
	if delta.length_squared() < 4.0:
		delta = Vector2.ZERO
	var basis := _transform(_drag.get_parent_control())
	if is_zero_approx(basis.determinant()):
		return
	var movement := basis.affine_inverse().basis_xform(delta).round()
	var increase := Vector2.ZERO
	if _handle >= 0:
		var local_basis := _drag.get_transform()
		if is_zero_approx(local_basis.determinant()):
			return
		var direction: Vector2 = HANDLES[_handle] * 2.0 - Vector2.ONE
		increase = (local_basis.affine_inverse().basis_xform(movement) * direction).round()
		increase = increase.max(Vector2.ONE - _before.size)
		movement = local_basis.basis_xform(increase * direction * .5) - increase * .5
	_drag.size = _before.size + increase
	_drag.position = _before.position + movement
	_changes = {}
	if not increase.is_zero_approx():
		_changes.Size = Design.shift(Design.dimension(source, "Size"), increase)
		var anchor := Runtime._vector2_from_variant(source.get_meta("roblox_properties", {}).get("AnchorPoint", []), Vector2.ZERO)
		movement += anchor * increase
	if not movement.is_zero_approx():
		_changes.Position = Design.shift(Design.dimension(source, "Position"), movement.round())
	queue_redraw()

func _finish(commit: bool) -> void:
	var view := _drag
	_drag = null
	mouse_default_cursor_shape = CURSOR_ARROW
	if not commit or _changes.is_empty() or not is_instance_valid(_source[view]):
		view.size = _before.size
		view.position = _before.position
		queue_redraw()
		return
	var source: Control = _source[view]
	if preload("res://addons/roblox_studio/studio_gui_history.gd").edit(_studio, source, _changes, "Move UI" if _handle < 0 else "Resize UI"):
		_studio._show_properties_for_node(source)
