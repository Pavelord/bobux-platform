extends RefCounted
## Group sibling GuiObjects inside a transparent Frame in Edit. The wrapper's
## bounds come from the live projection, not hidden DataModel Control sizes.
const TreeEdit := preload("res://addons/roblox_studio/studio_tree_commands.gd")
const Detached := preload("res://addons/roblox_studio/studio_detached_instance.gd")
const DataModel := preload("res://addons/roblox_studio/roblox_data_model.gd")
const History := preload("res://addons/roblox_studio/studio_gui_history.gd")
const Design := preload("res://addons/roblox_studio/studio_gui_design.gd")
const Naming := preload("res://addons/roblox_studio/studio_instance_names.gd")
const KEYS := ["Position", "Size"]
const LAYOUT := ["UIListLayout", "UIGridLayout", "UIPageLayout", "UITableLayout", "UIPadding", "UIScale"]

static func _manual(parent: Node) -> bool:
	if not parent is Control or parent.get_meta("roblox_class", "") in ["ScrollingFrame", "ViewportFrame"]: return false
	var props: Dictionary = parent.get_meta("roblox_properties", {})
	if str(props.get("AutomaticSize", 0)) not in ["0", "0.0", "None", "Enum.AutomaticSize.None"]: return false
	for child in parent.get_children():
		if child.get_meta("roblox_class", "") in LAYOUT: return false
	return true

static func is_gui_selection(host: Node) -> bool:
	var selected: Array = host.editor_selection.get_nodes()
	if selected.is_empty(): return false
	for node in selected:
		if not is_instance_valid(node) or not node is Control or node.get_meta("roblox_class", "") in Design.ROOTS: return false
	return true

static func _selected(host: Node) -> Array[Node]:
	var selected := TreeEdit.roots(host.editor_selection.get_nodes())
	if selected.is_empty() or not selected[0] is Control: return []
	var parent := selected[0].get_parent()
	if not _manual(parent) or not host.data_model.is_ancestor_of(parent): return []
	for node in selected:
		if not node is Control or node.get_parent() != parent or node.get_meta("roblox_class", "") in Design.ROOTS: return []
	selected.sort_custom(func(a: Node,b: Node): return a.get_index() < b.get_index())
	return selected

static func plan(host: Node) -> Dictionary:
	var nodes := _selected(host)
	if nodes.is_empty() or not is_instance_valid(host.viewport_container_node): return {}
	var handles: Node = host.viewport_container_node.find_child("GuiEditHandles", true, false)
	if not is_instance_valid(handles) or not handles.has_method("view_for"): return {}
	var parent_view: Control
	var inverse: Transform2D
	var bounds: Rect2
	for node in nodes:
		var view: Control = handles.view_for(node)
		if not is_instance_valid(view): return {}
		if parent_view == null:
			parent_view = view.get_parent_control()
			if parent_view == null or not parent_view.size.is_finite() or parent_view.size.x < 1 or parent_view.size.y < 1: return {}
			var transform := parent_view.get_global_transform()
			if not transform.is_finite() or is_zero_approx(transform.determinant()): return {}
			inverse = transform.affine_inverse()
			bounds = Rect2(inverse * view.get_global_transform().origin, Vector2.ZERO)
		if parent_view != view.get_parent_control(): return {}
		var local := inverse * view.get_global_transform()
		for unit in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			var corner: Vector2 = local * (view.size * unit)
			if not corner.is_finite(): return {}
			bounds = bounds.expand(corner)
	if bounds.size.x < 1.0 or bounds.size.y < 1.0: return {}
	return {"children": nodes, "origin": bounds.position / parent_view.size, "extent": bounds.size / parent_view.size}

static func _factor(dim: Dictionary) -> Vector2:
	return Vector2(dim.x.scale, dim.y.scale)

static func _basis(node: Control, extent: Vector2) -> Vector2:
	var props: Dictionary = node.get_meta("roblox_properties", {})
	return Design.Runtime.constrained_size_basis(extent, props.get("SizeConstraint", 0))

static func _state(node: Control) -> Dictionary:
	return History._capture(node, KEYS)

static func _placement(position: Dictionary, size: Dictionary) -> Dictionary:
	return {"values": {"Position": position, "Size": size}, "position": Design.offset(position), "size": Design.offset(size).max(Vector2.ZERO)}

static func _inside(node: Control, origin: Vector2, extent: Vector2) -> Dictionary:
	# Solve the affine UDim2 relation for *every* parent extent, rather than
	# baking today's viewport pixels into a layout. AnchorPoint is unchanged.
	var pos := Design.dimension(node, "Position")
	var size := Design.dimension(node, "Size")
	return _placement(
		Design.record(Design.offset(pos), (_factor(pos) - origin) / extent),
		Design.record(Design.offset(size), _factor(size) / _basis(node, extent)))

static func group(host: Node) -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history: return false
	var placement := plan(host)
	if placement.is_empty(): return false
	var children: Array[Node] = placement.children
	var parent := children[0].get_parent()
	var frame := DataModel.create_instance("Frame", "Frame") as Control
	Design.initialize(frame, "Frame")
	Naming.prepare(host, parent, frame, "Frame")
	var props: Dictionary = frame.get_meta("roblox_properties", {})
	props["BackgroundTransparency"] = 1.0
	props["BorderSizePixel"] = 0
	props["ClipsDescendants"] = false
	props["Active"] = false
	# The projection adds the Z-index of every ancestor to a child.
	props["ZIndex"] = 0
	frame.set_meta("roblox_properties", props)
	History._write(frame, KEYS, _placement(Design.record(Vector2.ZERO, placement.origin), Design.record(Vector2.ZERO, placement.extent)))
	var edit := _record(host, parent, frame, children[0].get_index(), true)
	for node in children:
		edit.children.append({
			"node": TreeEdit._endpoint(host, node), "index": node.get_index(),
			"outside": _state(node), "inside": _inside(node, placement.origin, placement.extent)
		})
	return _commit(host, edit, "Group as Frame")

static func ungroup_target(host: Node) -> Control:
	var selected := _selected(host)
	if selected.size() != 1: return null
	var frame := selected[0] as Control
	if frame.get_meta("roblox_class", "") != "Frame" or not _manual(frame) or frame.get_child_count() == 0: return null
	var props: Dictionary = frame.get_meta("roblox_properties", {})
	var anchor := Design.Runtime._vector2_from_variant(props.get("AnchorPoint", [0, 0]), Vector2.INF)
	if not anchor.is_zero_approx(): return null
	if int(props.get("BorderSizePixel", 0)) != 0 or bool(props.get("Active", false)): return null
	if str(props.get("SizeConstraint", 0)) not in ["0", "0.0", "RelativeXY", "Enum.SizeConstraint.RelativeXY"]: return null
	if not is_zero_approx(float(props.get("Rotation", 0.0))) or bool(props.get("ClipsDescendants", false)): return null
	if float(props.get("BackgroundTransparency", 0.0)) < 1.0 or not bool(props.get("Visible", true)): return null
	for child in frame.get_children():
		if not child is Control or child.get_meta("roblox_class", "") in Design.ROOTS: return null
	return frame

static func _outside(node: Control, frame_pos: Dictionary, frame_size: Dictionary) -> Dictionary:
	var pos := Design.dimension(node, "Position")
	var size := Design.dimension(node, "Size")
	return _placement(
		Design.record(Design.offset(frame_pos) + Design.offset(pos) + _factor(pos) * Design.offset(frame_size),
			_factor(frame_pos) + _factor(pos) * _factor(frame_size)),
		Design.record(Design.offset(size) + _factor(size) * _basis(node, Design.offset(frame_size)),
			_factor(size) * _basis(node, _factor(frame_size))))

static func ungroup(host: Node) -> bool:
	if host._is_studio_editing_locked() or host.is_restoring_history: return false
	var frame := ungroup_target(host)
	if frame == null: return false
	var pos := Design.dimension(frame, "Position")
	var size := Design.dimension(frame, "Size")
	var index := frame.get_index()
	var edit := _record(host, frame.get_parent(), frame, index, false)
	for child in frame.get_children():
		edit.children.append({
			"node": TreeEdit._endpoint(host, child), "index": index + child.get_index(),
			"inside": _state(child), "outside": _outside(child, pos, size)
		})
	return _commit(host, edit, "Ungroup Frame")

static func _record(host: Node, parent: Node, frame: Control, index: int, grouping: bool) -> Dictionary:
	return {
		"frame": TreeEdit._endpoint(host, frame), "parent": TreeEdit._endpoint(host, parent), "index": index,
		"grouped": grouping, "owner": Detached.acquire(frame), "children": [], "entries": {}
	}

static func _commit(host: Node, edit: Dictionary, label: String) -> bool:
	if not apply(host, edit, true): return false
	History.append(host, {"label": label, "group_edit": edit})
	return true

static func apply(host: Node, edit: Dictionary, forward: bool) -> bool:
	var grouping: bool = edit.grouped == forward
	var parent := TreeEdit._resolve(host, edit.parent) as Control
	var frame := (edit.frame.weak.get_ref() if grouping else TreeEdit._resolve(host, edit.frame)) as Control
	if not is_instance_valid(parent) or not is_instance_valid(frame) or frame.is_queued_for_deletion(): return false
	if grouping:
		if frame.get_parent() != null or frame.get_child_count() != 0: return false
	elif frame.get_parent() != parent or frame.get_child_count() != edit.children.size():
		return false
	var children: Array[Node] = []
	for row in edit.children:
		var child := TreeEdit._resolve(host, row.node)
		if not child is Control or child.get_parent() != (parent if grouping else frame): return false
		children.append(child)
	# Resolve every participant before mutating; foreign children must never
	# be discarded when a stale history entry is replayed after Play/Stop.
	edit.frame.weak = weakref(frame)
	edit.owner = Detached.acquire(frame)
	if grouping:
		parent.add_child(frame, true)
		TreeEdit._restore_manifest_entries(host.current_roblox_place_manifest, edit.entries)
	for i in children.size():
		var child := children[i]
		child.reparent(frame if grouping else parent, false)
		History._write(child, KEYS, edit.children[i].inside if grouping else edit.children[i].outside)
	if grouping:
		parent.move_child(frame, mini(edit.index, parent.get_child_count() - 1))
	else:
		parent.remove_child(frame)
		for i in children.size():
			parent.move_child(children[i], mini(edit.children[i].index, parent.get_child_count() - 1))
		edit.entries = TreeEdit._remove_manifest_entries(host.current_roblox_place_manifest, {edit.frame.ref: true})
	host._refresh_explorer()
	host._set_editor_selection([frame] if grouping else children)
	host._on_data_model_gui_changed()
	return true
