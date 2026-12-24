extends Node

const DataModel = preload("res://addons/roblox_studio/roblox_data_model.gd")
const Gui = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const Insets = preload("res://addons/roblox_runtime/roblox_gui_insets.gd")
const Catalog = preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const PROJECTION := &"_bobux_live_gui_projection"
const SCROLL_AREA := &"_RobloxScrollArea"
const SCROLL_CANVAS := ^"_RobloxScrollArea/_RobloxCanvas"
const STACK_SOURCE := &"_bobux_gui_stack_source"
const STACK_ORDER := &"_bobux_gui_stack_order"
const GLOBAL_STACK := &"_bobux_gui_global_stack"
const POINTER_FILTER := &"_bobux_gui_pointer_filter"
const TOUCH_DRAG_THRESHOLD := 20.0
var engine: Node
var player_gui: Node
var host: Control
var _views: Dictionary = {}
var _styles: Dictionary = {}
var _style_inputs: Dictionary = {}
var _layouts: Dictionary = {}
var _decorator_styles: Dictionary = {}
var _page_layouts: Dictionary = {}
var _drag_detectors: Dictionary = {}
var _drag_captures: Dictionary = {}
var _gui_touches: Dictionary = {}
var _structure_dirty := false
var _sources := {}
var _dirty_sources := {}
var _layout_views := {}
var _source_by_view := {}
var _next_profile_msec := 0
var _screen_areas: Array[Rect2] = []
var _self_reference: WeakRef
var _uses_global_stack := false
var _masked_mouse := {}

# Geometry writes stay batched like other GUI changes. A Luau read of
# AbsoluteSize/AbsolutePosition is a barrier for its own dirty branch only.
var _pending_measure := {}
var _projecting := false

# Imported numeric values, text records and typed Luau enums all describe
# the same LayerCollector mode. Never cast an EnumItem object to int.
static func z_index_behavior(props: Dictionary) -> int:
	var value: Variant = props.get("ZIndexBehavior", 1)
	if value is int or value is float: return 0 if value == 0 else 1
	var mode: Variant = preload("res://addons/roblox_runtime/roblox_animation_clip.gd").enum_value("ZIndexBehavior", value)
	return 0 if mode == 0 else 1

# Godot's global transform normalizes angles and can include a rotated
# preview host. GuiBase2d keeps authored degrees, including complete turns.
static func absolute_rotation(source: Control) -> float:
	var degrees := 0.0
	var cursor: Node = source
	while cursor != null:
		var kind := str(cursor.get_meta("roblox_class", ""))
		if Catalog.derives_from(kind, "LayerCollector"): break
		if cursor is Control and Catalog.derives_from(kind, "GuiObject"):
			var props: Dictionary = cursor.get_meta("roblox_properties", {})
			var angle: Variant = props.get("Rotation", cursor.rotation_degrees)
			if angle is float or angle is int:
				degrees += float(angle)
		cursor = cursor.get_parent()
	return degrees

static func absolute_rect(source: Control) -> Rect2:
	var cursor: Control = source
	while cursor != null:
		var reference: Variant = cursor.get_meta(PROJECTION, false)
		if reference is WeakRef:
			var projection: Variant = reference.get_ref()
			if is_instance_valid(projection):
				projection._measure_branch(cursor)
				break
		cursor = cursor.get_parent_control()
	return Gui.absolute_rect(source)

func _measure_branch(source: Control) -> void:
	if _projecting or _pending_measure.is_empty() or not _has_live_roots(): return
	var branch := 0
	var cursor: Control = source
	while cursor != null and cursor != player_gui:
		var id := cursor.get_instance_id()
		if _pending_measure.has(id): branch = id
		cursor = cursor.get_parent_control()
	if branch != 0:
		_sync_changed_sources({branch: true})

static func owner_scale_changed(owner: Node) -> void:
	if owner is Control: source_changed(owner, "Scale")

static func source_changed(source: Node, property_name: String = "") -> void:
	var reference: Variant = source.get_meta(PROJECTION, false)
	if reference is WeakRef:
		var projection: Variant = reference.get_ref()
		if is_instance_valid(projection):
			var id := source.get_instance_id()
			projection._queue_source(id)
			if source is Control and property_name in ["Scale", "Position", "Size", "SizeConstraint", "AnchorPoint", "Rotation"]:
				projection._pending_measure[id] = true

static func request_layout(source: Node) -> void:
	var reference: Variant = source.get_meta(PROJECTION, false)
	if reference is WeakRef:
		var projection: Variant = reference.get_ref()
		if is_instance_valid(projection): projection._invalidate_structure()

func _ready() -> void:
	if not _has_live_roots():
		queue_free()
		return
	_self_reference = weakref(self)
	for view in host.find_children("*", "Control", true, false):
		var ref := str(view.get_meta("roblox_ref", ""))
		if not ref.is_empty(): _views[ref] = view
	host.resized.connect(_invalidate_structure)
	sync_now()

func _process(_delta: float) -> void:
	if not _has_live_roots():
		queue_free()
		return
	_flush_changes()

func _flush_changes() -> void:
	if _structure_dirty:
		sync_now()
	elif not _dirty_sources.is_empty():
		var pending := _dirty_sources
		_dirty_sources = {}
		_sync_changed_sources(pending)

func _has_live_roots() -> bool:
	return is_instance_valid(player_gui) and player_gui.is_inside_tree() and is_instance_valid(host) and host.is_inside_tree()

func _invalidate_structure() -> void:
	_structure_dirty = true


func _publish_screen_areas() -> Node:
	var areas := Insets.measure(player_gui.get_viewport(), host.size)
	if areas == _screen_areas: return null
	_screen_areas = areas
	var model := player_gui.get_node_or_null("../../..")
	if not model is DataModel: return null
	var service: Node = model.ensure_service("GuiService")
	var prior: Array = service.get_meta(Insets.AREAS_META, [])
	service.set_meta(Insets.AREAS_META, areas)
	return service if prior.is_empty() or prior[Insets.TOPBAR] != areas[Insets.TOPBAR] else null

func _queue_source(id: int) -> void:
	if _sources.has(id):
		_dirty_sources[id] = true

func _watch_source(source: Node, context: Array, observed: Dictionary) -> void:
	var id := source.get_instance_id()
	if not source.child_order_changed.is_connected(_invalidate_structure):
		source.child_order_changed.connect(_invalidate_structure)
	if source == player_gui or source is Control or str(source.get_meta("roblox_class", "")).begins_with("UI"):
		if not is_same(source.get_meta(PROJECTION, false), _self_reference):
			source.set_meta(PROJECTION, _self_reference)
	_sources[id] = context
	observed[id] = true

func _sync_changed_sources(changed: Dictionary) -> void:
	var roots := {}
	for id in changed:
		var source: Variant = instance_from_id(id)
		if not is_instance_valid(source) or source.is_queued_for_deletion() or not player_gui.is_ancestor_of(source):
			continue
		var context: Array = _sources.get(id, [])
		if context.is_empty() or not is_instance_valid(context[0]):
			continue
		var parent_view: Control = context[0]
		var managed_child := _layout_views.has(parent_view.get_instance_id())
		if parent_view.get_parent() != null and parent_view.get_parent().name == SCROLL_AREA:
			parent_view = parent_view.get_node_or_null("../..") as Control
		if parent_view == null: continue
		# Decorators affect their owner. A managed child's size or order can
		# affect its siblings, so recompute that layout together.
		if not source is Control or managed_child:
			var owner_id := int(_source_by_view.get(parent_view.get_instance_id(), 0))
			if owner_id == 0:
				sync_now()
				return
			var owner: Variant = instance_from_id(owner_id)
			if not is_instance_valid(owner): continue
			source = owner
		roots[source.get_instance_id()] = source
	var branches: Array = []
	for source in roots.values():
		var ancestor: Node = source.get_parent()
		while ancestor != null and ancestor != player_gui and not roots.has(ancestor.get_instance_id()):
			ancestor = ancestor.get_parent()
		if ancestor != player_gui: continue
		var context: Array = _sources[source.get_instance_id()]
		branches.append([context[0], context[1], context[2], [source]])
	if not branches.is_empty():
		_project(branches, false)

func sync_now() -> void:
	if not _has_live_roots():
		queue_free()
		return
	_structure_dirty = false
	_dirty_sources.clear()
	_pending_measure.clear()
	_source_by_view.clear()
	_layout_views.clear()
	_uses_global_stack = false
	var updated_service := _publish_screen_areas()
	_project([[host, false, 0, player_gui.get_children()]], true)
	if is_instance_valid(updated_service):
		engine.fire_roblox_instance_event(updated_service, "Changed", ["TopbarInset"])
		engine.fire_roblox_instance_event(updated_service, "PropertyChanged_TopbarInset")

func _project(pending: Array, full: bool) -> void:
	_projecting = true
	var profile_started := Time.get_ticks_usec()
	var seen := {}
	var observed := {}
	if full: _watch_source(player_gui, [], observed)
	var options: Dictionary = host.get_meta("bobux_gui_runtime_options", {}).duplicate()
	if bool(options.get("fit_to_viewport", false)):
		var design := Gui._vector2_from_variant(options.get("design_size", [1366.0, 768.0]), Vector2(1366, 768))
		options["gui_offset_scale"] = clampf(minf(host.size.x / maxf(design.x, 1.0), host.size.y / maxf(design.y, 1.0)), 0.42, 1.0)
	var options_hash := hash(options)
	var decorators: Array = []
	var scrollers := {}
	var stack_parents := {}
	var visited := 0
	var styled := 0
	var decorated := 0
	while not pending.is_empty():
		var pair: Array = pending.pop_back()
		var visual_parent: Control = pair[0]
		var global_z: bool = pair[1]
		var parent_z: int = pair[2]
		var context := [visual_parent, global_z, parent_z]
		for child in pair[3]:
			visited += 1
			if child.is_queued_for_deletion():
				continue
			_watch_source(child, context, observed)
			_pending_measure.erase(child.get_instance_id())
			if not child is Control:
				var child_class := str(child.get_meta("roblox_class", ""))
				if child_class == "UIScale":
					continue
				if child_class.begins_with("UI"):
					decorators.append([child, visual_parent])
				else:
					pending.append([visual_parent, global_z, parent_z, child.get_children()])
				continue
			var class_name_ := str(child.get_meta("roblox_class", "Frame"))
			var ref := str(child.get_meta("roblox_ref", ""))
			if ref.is_empty():
				ref = "runtime:%d" % child.get_instance_id()
				child.set_meta("roblox_ref", ref)
			seen[ref] = true
			var candidate: Variant = _views.get(ref)
			var view: Control = candidate if is_instance_valid(candidate) and not (candidate as Control).is_queued_for_deletion() else null
			if view == null:
				view = DataModel.create_instance(class_name_, str(child.name)) as Control
				if view == null: continue
				view.visibility_layer = 1
				view.set_meta("roblox_ref", ref)
				visual_parent.add_child(view)
				_views[ref] = view
				_style_inputs.erase(ref)
				_styles.erase(ref)
				_layouts.erase(ref)
				engine._bind_gui_controls_recursive(view, {ref: child})
			elif view.get_parent() != visual_parent and not (view.get_parent() != null and view.get_parent().has_meta(Insets.CLIP_META) and view.get_parent().get_parent() == visual_parent):
				if view.get_parent() == null:
					visual_parent.add_child(view)
				else:
					view.reparent(visual_parent, false)
			var source_id: int = child.get_instance_id()
			_source_by_view[view.get_instance_id()] = source_id
			var resize_callback := _queue_source.bind(source_id)
			if not view.resized.is_connected(resize_callback):
				view.resized.connect(resize_callback)
			var props: Dictionary = child.get_meta("roblox_properties", {})
			var view_ref: Variant = child.get_meta("bobux_gui_view", false)
			if not view_ref is WeakRef or view_ref.get_ref() != view:
				child.set_meta("bobux_gui_view", weakref(view))
			# Changes reach labels/frames as well as buttons. Layout is evaluated
			# against the visible viewport, not the invisible DataModel hierarchy.
			# Text and visibility synchronize separately. A clock/countdown should
			# not rebuild StyleBoxes, invalidate font layouts and reset decorators.
			var has_corner := false
			for part in child.get_children():
				if not part.is_queued_for_deletion() and part.get_meta("roblox_class", "") == "UICorner":
					has_corner = true
					break
			var style_input := hash([props, visual_parent.size, options_hash, has_corner])
			var layout_dirty := view.has_meta("_bobux_gui_layout_dirty")
			if layout_dirty or _style_inputs.get(ref) != style_input:
				_style_inputs[ref] = style_input
				var layout_hash := hash([props.get("Position"), props.get("Size"), props.get("SizeConstraint"), props.get("AnchorPoint"),
					props.get("Rotation"), props.get("ClipsDescendants"), visual_parent.size, options_hash])
				if layout_dirty or _layouts.get(ref) != layout_hash:
					Gui._apply_udim2_layout(view, props, options)
					view.remove_meta("_bobux_gui_layout_dirty")
					_layouts[ref] = layout_hash
				var style_props := props.duplicate(false)
				style_props.erase("Text")
				style_props.erase("Visible")
				style_props.erase("Position")
				var style_hash := hash([style_props, visual_parent.size, options_hash, has_corner])
				if layout_dirty or _styles.get(ref) != style_hash:
					styled += 1
					Gui._apply_visual_style(view, class_name_, props, options)
					view.set_meta("roblox_layout_order", int(props.get("LayoutOrder", 0)))
					if class_name_ in ["ImageLabel", "ImageButton"]:
						preload("res://addons/roblox_runtime/roblox_live_image.gd").sync_image(view, props, child)
						stack_parents[view] = true
					_styles[ref] = style_hash
			if class_name_ == "ScreenGui":
				Insets.layout_screen(view, visual_parent, props, _screen_areas)
			engine._sync_bound_gui_control(view, child)
			var ui_scale := Gui.ui_scale(child)
			var pivot := Gui._vector2_from_variant(props.get("AnchorPoint", []), Vector2.ZERO)
			if is_equal_approx(ui_scale, 1.0) and not is_zero_approx(view.rotation):
				pivot = Vector2(0.5, 0.5)
			view.pivot_offset = view.size * pivot
			view.scale = Vector2.ONE * ui_scale
			var captures_pointer := view is BaseButton or view is LineEdit or bool(props.get("Active", false))
			_set_pointer_filter(view, Control.MOUSE_FILTER_STOP if captures_pointer else Control.MOUSE_FILTER_IGNORE)
			var next_global_z := global_z
			var authored_z := int(props.get("ZIndex", 1))
			var stack_order := authored_z
			var stack_item := view
			if Gui._is_gui_root_class(class_name_):
				next_global_z = z_index_behavior(props) == 0
				view.set_meta(GLOBAL_STACK, next_global_z)
				_uses_global_stack = _uses_global_stack or next_global_z
				stack_order = int(props.get("DisplayOrder", 0))
				if view.get_parent() != visual_parent:
					stack_item = view.get_parent_control()
				authored_z = 0
			elif global_z:
				# Godot adds ancestor Z indices. Roblox Global orders all
				# descendants of this GUI by their own authored ZIndex.
				view.z_index = Gui._clamped_canvas_z_index(authored_z - parent_z)
			else:
				# Sibling ZIndex orders whole branches. Native tree order then
				# handles both drawing and mouse input in the same sequence.
				view.z_index = 0
			if full or stack_item.get_meta(STACK_SOURCE, 0) != source_id or stack_item.get_meta(STACK_ORDER, 0) != stack_order:
				stack_item.set_meta(STACK_SOURCE, source_id)
				stack_item.set_meta(STACK_ORDER, stack_order)
				stack_parents[visual_parent] = true
			if class_name_ == "ViewportFrame":
				preload("res://addons/roblox_runtime/roblox_viewport_frame.gd").attach(view, child, engine)
				for decorator in child.get_children():
					if not decorator.is_queued_for_deletion() and str(decorator.get_meta("roblox_class", "")).begins_with("UI"):
						_watch_source(decorator, [view, next_global_z, authored_z], observed)
						decorators.append([decorator, view])
				continue
			if view is ScrollContainer:
				scrollers[view] = child
				pending.append([_scroll_content(view, child, props, options), next_global_z, authored_z, child.get_children()])
			else:
				pending.append([view, next_global_z, authored_z, child.get_children()])
	# Layout objects live alongside their controls in Roblox. Apply them after
	# all children exist, including GUIs cloned out of tools during Play.
	var seen_decorators := {}
	var seen_page_layouts := {}
	if full: _drag_detectors.clear()
	for pair in decorators:
		var data: Node = pair[0]
		var view: Control = pair[1]
		var props: Dictionary = data.get_meta("roblox_properties", {})
		var kind := str(data.get_meta("roblox_class", ""))
		var scroll_content := view.get_parent() != null and view.get_parent().name == SCROLL_AREA
		if kind == "UIDragDetector" and data.has_method("start_drag") and view != host:
			if scroll_content: view = view.get_node("../..") as Control
			data.attach(view, float(options.get("gui_offset_scale", 1.0)))
			if not _drag_detectors.has(view.get_instance_id()):
				_drag_detectors[view.get_instance_id()] = data.get_instance_id()
			continue
		if kind == "UIPageLayout" and data.has_method("attach"):
			var parent_view := view.get_node_or_null(SCROLL_CANVAS) as Control if view is ScrollContainer else view
			if parent_view != null:
				data.attach(parent_view, _views)
				seen_page_layouts[data.get_instance_id()] = parent_view
			continue
		var owner_ref := str(view.get_meta("roblox_ref", ""))
		var dependencies: Array = [props, view.size, _styles.get(owner_ref), options]
		if kind in ["UIAspectRatioConstraint", "UISizeConstraint"]:
			dependencies.append(_layouts.get(owner_ref))
		if kind in ["UIListLayout", "UIGridLayout", "UIPadding"]:
			_layout_views[view.get_instance_id()] = true
			for child in Gui._direct_visual_children(view):
				var ref := str(child.get_meta("roblox_ref", ""))
				dependencies.append([child.get_instance_id(), _styles.get(ref), _layouts.get(ref), child.visible])
		elif scroll_content:
			# Decorations change the frame itself. Layout and padding act on the canvas.
			view = view.get_node("../..") as Control
			dependencies = [props, view.size, _styles.get(str(view.get_meta("roblox_ref", ""))), options]
		var id := data.get_instance_id()
		seen_decorators[id] = true
		var signature := hash(dependencies)
		if _decorator_styles.get(id) == signature: continue
		decorated += 1
		_decorator_styles[id] = signature
		match kind:
			"UIGridLayout": Gui._apply_grid_layout_to_control(view, props)
			"UIListLayout": Gui._apply_list_layout_to_control(view, props)
			"UIPadding": Gui._apply_padding_to_control(view, props)
			"UICorner": Gui._apply_corner_to_control(view, props)
			"UIStroke": Gui._apply_stroke_to_control(view, props)
			"UIAspectRatioConstraint": Gui._apply_aspect_ratio_constraint_to_control(view, props)
			"UISizeConstraint": Gui._apply_size_constraint_to_control(view, props)
			"UITextSizeConstraint": Gui._apply_text_size_constraint_to_control(view, props)
			"UIGradient": Gui._apply_gradient_tint_to_control(view, props)
	for view in scrollers:
		_resize_automatic_canvas(view, scrollers[view])
	for parent in stack_parents:
		_sync_stack_order(parent)
	if full:
		_remove_stale_projection(observed, seen, seen_decorators, seen_page_layouts)
	else:
		_page_layouts.merge(seen_page_layouts, true)
	_projecting = false
	if OS.get_cmdline_user_args().has("--profile-loading") and Time.get_ticks_msec() >= _next_profile_msec:
		_next_profile_msec = Time.get_ticks_msec() + 1000
		print("[gui-span] sync_ms=", (Time.get_ticks_usec()-profile_started)/1000.0, " visited=", visited, " styled=", styled, " decorated=", decorated, " full=", full)

func _sync_stack_order(parent: Control) -> void:
	var stack: Array[Control] = []
	for child in parent.get_children():
		if child is Control and child.has_meta(STACK_SOURCE) and not child.is_queued_for_deletion():
			stack.append(child)
	if stack.is_empty(): return
	stack.sort_custom(func(a: Control, b: Control) -> bool:
		var a_z := int(a.get_meta(STACK_ORDER))
		var b_z := int(b.get_meta(STACK_ORDER))
		if a_z != b_z: return a_z < b_z
		var a_source := instance_from_id(int(a.get_meta(STACK_SOURCE))) as Node
		var b_source := instance_from_id(int(b.get_meta(STACK_SOURCE))) as Node
		if a_source == null or b_source == null: return a.get_index() < b.get_index()
		# Equal-Z widgets render in authored order (the later sibling is on
		# top). Godot's comparator expects "less", not "greater". Controls
		# under logical folders can also share the same visual parent.
		if a_source.get_parent() == b_source.get_parent():
			return a_source.get_index() < b_source.get_index()
		return b_source.is_greater_than(a_source))
	# Texture, stroke and native scroll helpers are drawn below authored
	# siblings. Moving only out-of-order rows preserves native Control state.
	var first := parent.get_child_count() - stack.size()
	for index in stack.size():
		if parent.get_child(first + index) != stack[index]:
			parent.move_child(stack[index], first + index)

func _remove_stale_projection(observed: Dictionary, seen: Dictionary, seen_decorators: Dictionary, seen_page_layouts: Dictionary) -> void:
	for id in _sources.keys():
		if observed.has(id): continue
		var source: Variant = instance_from_id(id)
		if is_instance_valid(source):
			source.child_order_changed.disconnect(_invalidate_structure)
			var reference: Variant = source.get_meta(PROJECTION, false)
			if reference is WeakRef and reference.get_ref() == self:
				source.remove_meta(PROJECTION)
		_sources.erase(id)
	for id in _decorator_styles.keys():
		if not seen_decorators.has(id): _decorator_styles.erase(id)
	for id in _page_layouts:
		var old_parent: Variant = _page_layouts[id]
		if seen_page_layouts.get(id) == old_parent:
			continue
		var layout: Variant = instance_from_id(id)
		if is_instance_valid(layout) and not seen_page_layouts.has(id):
			layout.detach()
		if is_instance_valid(old_parent):
			for child in old_parent.get_children():
				if child is Control:
					var ref := str(child.get_meta("roblox_ref", ""))
					_style_inputs.erase(ref)
					_styles.erase(ref)
					_layouts.erase(ref)
					_queue_source(int(_source_by_view.get(child.get_instance_id(), 0)))
	_page_layouts = seen_page_layouts
	for ref in _views.keys():
		if seen.has(ref): continue
		var stale: Variant = _views[ref]
		if is_instance_valid(stale):
			var parent: Node = stale.get_parent()
			if parent != null and parent.has_meta(Insets.CLIP_META): parent.queue_free()
			else: stale.queue_free()
		_views.erase(ref)
		_style_inputs.erase(ref)
		_styles.erase(ref)
		_layouts.erase(ref)

func _scroll_content(view: ScrollContainer, source: Control, props: Dictionary, options: Dictionary) -> Control:
	var canvas := view.get_node_or_null(SCROLL_CANVAS) as Control
	if canvas == null:
		var area := Control.new()
		area.name = SCROLL_AREA
		area.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.add_child(area)
		canvas = Control.new()
		canvas.name = "_RobloxCanvas"
		canvas.mouse_filter = Control.MOUSE_FILTER_PASS
		area.add_child(canvas)
		var observe := _observe_scroll.bind(view, source.get_instance_id())
		view.get_h_scroll_bar().value_changed.connect(observe)
		view.get_v_scroll_bar().value_changed.connect(observe)
		if not source.has_meta("_bobux_pending_canvas_position"):
			source.set_meta("_bobux_pending_canvas_position", source.get_meta("_bobux_canvas_position", Gui._vector2_from_variant(props.get("CanvasPosition"), Vector2.ZERO)))
	var size_data := Gui._udim2_from_variant(props.get("CanvasSize", {}), {"x": {"scale": 0, "offset": 0}, "y": {"scale": 2, "offset": 0}})
	var offset_scale := float(options.get("gui_offset_scale", 1.0))
	# CanvasSize is relative to the frame's parent. Scaled child geometry is
	# relative to the authored canvas, independent of any automatic overflow.
	var authored_size := (view.get_parent_area_size() * Vector2(size_data.x.scale, size_data.y.scale) + Vector2(size_data.x.offset, size_data.y.offset) * offset_scale).max(view.size)
	canvas.size = authored_size
	var direction := _scroll_mode(props.get("ScrollingDirection", 2), {"X": 1, "Y": 2, "XY": 4}, 2)
	var enabled := bool(props.get("ScrollingEnabled", true))
	var show_bars := enabled and float(props.get("ScrollBarThickness", 12.0)) > 0.0
	var mode := ScrollContainer.SCROLL_MODE_AUTO if show_bars else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	view.horizontal_scroll_mode = mode if direction != 2 else ScrollContainer.SCROLL_MODE_DISABLED
	view.vertical_scroll_mode = mode if direction != 1 else ScrollContainer.SCROLL_MODE_DISABLED
	view.clip_contents = true
	_set_pointer_filter(view, Control.MOUSE_FILTER_PASS if enabled else Control.MOUSE_FILTER_IGNORE)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(canvas.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _automatic_canvas_mode(props) != 0: _layout_views[canvas.get_instance_id()] = true
	if source.has_meta("_bobux_pending_canvas_position"):
		_apply_scroll_position.call_deferred(view, source.get_instance_id())
	return canvas

func _scroll_mode(value: Variant, names: Dictionary, fallback: int) -> int:
	return int(value) if value is int or value is float else int(names.get(str(value).get_slice(".", str(value).count(".")), fallback))

func _automatic_canvas_mode(props: Dictionary) -> int:
	return _scroll_mode(props.get("AutomaticCanvasSize", 0), {"None": 0, "X": 1, "Y": 2, "XY": 3}, 0)

func _resize_automatic_canvas(view: ScrollContainer, source: Control) -> void:
	var props: Dictionary = source.get_meta("roblox_properties", {})
	var automatic := _automatic_canvas_mode(props)
	var canvas := view.get_node(SCROLL_CANVAS) as Control
	var extent := canvas.size
	if automatic != 0:
		var padding := Gui._padding_from_meta(canvas)
		var end_padding := Vector2(padding.right, padding.bottom)
		for child in Gui._direct_visual_children(canvas):
			if not child.visible or child.is_queued_for_deletion(): continue
			var position: Vector2 = child.position if canvas.has_meta("bobux_gui_layout_applied") else child.get_meta("bobux_gui_position_offset", Vector2.ZERO)
			var edge := position + child.size * child.scale.abs() + end_padding
			if automatic & 1: extent.x = maxf(extent.x, edge.x)
			if automatic & 2: extent.y = maxf(extent.y, edge.y)
	view.set_meta("_bobux_absolute_canvas_size", extent)
	# A Godot ScrollContainer inherits its content's minimum size on disabled
	# axes. Only scrollable axes may take a minimum from the canvas extent.
	var area := canvas.get_parent() as Control
	area.custom_minimum_size = Vector2(
		extent.x if view.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED else 0.0,
		extent.y if view.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED else 0.0
	)

func _apply_scroll_position(view: ScrollContainer, id: int) -> void:
	var source: Variant = instance_from_id(id)
	if not is_instance_valid(view) or not is_instance_valid(source) or not source.has_meta("_bobux_pending_canvas_position"): return
	var desired: Vector2 = source.get_meta("_bobux_pending_canvas_position")
	view.scroll_horizontal = roundi(desired.x)
	view.scroll_vertical = roundi(desired.y)
	source.remove_meta("_bobux_pending_canvas_position")
	_observe_scroll(0.0, view, id)

func _observe_scroll(_value: float, view: ScrollContainer, id: int) -> void:
	var source: Variant = instance_from_id(id)
	if not is_instance_valid(source) or source.has_meta("_bobux_pending_canvas_position"): return
	var position := Vector2(view.scroll_horizontal, view.scroll_vertical)
	var props: Dictionary = source.get_meta("roblox_properties", {})
	var prior: Vector2 = source.get_meta("_bobux_canvas_position", Gui._vector2_from_variant(props.get("CanvasPosition"), Vector2.ZERO))
	if position == prior: return
	source.set_meta("_bobux_canvas_position", position)
	engine.fire_roblox_instance_event(source, "Changed", ["CanvasPosition"])
	engine.fire_roblox_instance_event(source, "PropertyChanged_CanvasPosition")

func _scroll_bar(view: ScrollContainer, horizontal: bool) -> ScrollBar:
	var mode := view.horizontal_scroll_mode if horizontal else view.vertical_scroll_mode
	if _pointer_filter(view) == Control.MOUSE_FILTER_IGNORE or mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return null
	var bar := view.get_h_scroll_bar() if horizontal else view.get_v_scroll_bar()
	return bar if bar.max_value - bar.page > bar.min_value else null


func _handle_wheel(event: InputEventMouseButton) -> bool:
	if not event.pressed or event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]: return false
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered != host and not host.is_ancestor_of(hovered) and not hovered.is_ancestor_of(host) and _contains_point(hovered, event.position):
		return false
	# A wheel event can arrive before another mouse-motion event. Use this
	# event's point so a previously hovered button cannot route it elsewhere.
	var target := _pointer_target_at(host, event.position)
	var over_gui := target != null
	while target != null and target != host and host.is_ancestor_of(target):
		if target is ScrollContainer and _contains_point(target, event.position):
			var horizontal: bool = event.shift_pressed or event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT] or target.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
			var bar := _scroll_bar(target, horizontal)
			if bar != null:
				var before := bar.value
				var sign_ := -1.0 if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT] else 1.0
				bar.value += sign_ * 100.0 * (event.factor if event.factor > 0.0 else 1.0)
				if bar.value != before: return true
		for id in _page_layouts:
			if _page_layouts[id] != target: continue
			var layout: Variant = instance_from_id(id)
			if is_instance_valid(layout) and not layout.is_queued_for_deletion() and layout.handle_input(event):
				return true
		target = target.get_parent_control()
	return over_gui

func _input(event: InputEvent) -> void:
	if not _has_live_roots() or not host.is_visible_in_tree(): return
	if event is InputEventMouseButton and _handle_wheel(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and (_uses_global_stack or not _masked_mouse.is_empty()):
		var ignored: Array[Control] = []
		_pointer_target_at(host, event.position, ignored)
		_apply_mouse_masks(ignored)
	if _handle_gui_drag(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton:
		for id in _page_layouts:
			var layout: Variant = instance_from_id(id)
			if is_instance_valid(layout) and not layout.is_queued_for_deletion() and layout.handle_input(event):
				if event is InputEventScreenTouch:
					_gui_touches.erase(event.index)
				get_viewport().set_input_as_handled()
				return
	if _handle_gui_touch(event):
		get_viewport().set_input_as_handled()


func _handle_gui_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			var target := _pointer_target_at(host, event.position)
			if target == null: return false
			_gui_touches[event.index] = {"target": target, "start": event.position, "last": event.position, "dragging": false, "bar": null}
			return true
		if not _gui_touches.has(event.index): return false
		var touch: Dictionary = _gui_touches[event.index]
		_gui_touches.erase(event.index)
		if not event.canceled and not touch.dragging and is_instance_valid(touch.target) and touch.target is BaseButton and not touch.target.disabled and _pointer_target_at(host, event.position) == touch.target:
			touch.target.pressed.emit()
		return true
	if not event is InputEventScreenDrag or not _gui_touches.has(event.index): return false
	var touch: Dictionary = _gui_touches[event.index]
	if not touch.dragging:
		var displacement: Vector2 = event.position - touch.start
		if displacement.length_squared() < TOUCH_DRAG_THRESHOLD * TOUCH_DRAG_THRESHOLD: return true
		touch.dragging = true
		touch.bar = _touch_scroll_bar(touch.target, touch.start, absf(displacement.x) > absf(displacement.y))
	var bar: Variant = touch.bar
	if is_instance_valid(bar):
		var scroll_view := bar.get_parent() as ScrollContainer
		if scroll_view != null and scroll_view.is_visible_in_tree() and _pointer_filter(scroll_view) != Control.MOUSE_FILTER_IGNORE:
			var offset: Vector2 = scroll_view.get_global_transform().affine_inverse().basis_xform(event.position - touch.last)
			bar.value -= offset.x if bar is HScrollBar else offset.y
	touch.last = event.position
	return true


func _touch_scroll_bar(target: Variant, start: Vector2, horizontal: bool) -> ScrollBar:
	while is_instance_valid(target) and target != host and host.is_ancestor_of(target):
		if target is ScrollContainer and _contains_point(target, start):
			var bar := _scroll_bar(target, horizontal)
			if bar != null: return bar
		target = target.get_parent_control()
	return null


func _contains_point(control: Control, point: Vector2) -> bool:
	var local_point := control.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, control.size).has_point(local_point)

func _pointer_target_at(control: Control, point: Vector2, ignored: Variant = null) -> Control:
	if not control.is_visible_in_tree() or control.is_queued_for_deletion(): return null
	var inside := _contains_point(control, point)
	if control.clip_contents and not inside: return null
	if bool(control.get_meta(GLOBAL_STACK, false)):
		return _global_pointer_target_at(control, point, ignored)
	for index in range(control.get_child_count() - 1, -1, -1):
		var child := control.get_child(index)
		if child is Control:
			var hit := _pointer_target_at(child, point, ignored)
			if hit != null: return hit
	return control if inside and _captures_pointer(control) else null

func _global_pointer_target_at(screen: Control, point: Vector2, ignored: Variant) -> Control:
	var hits: Array[Control] = []
	_collect_global_hits(screen, point, hits)
	if hits.is_empty(): return null
	var top := 0
	for index in range(1, hits.size()):
		if int(hits[index].get_meta(STACK_ORDER, 0)) > int(hits[top].get_meta(STACK_ORDER, 0)):
			top = index
	# The first hit is the Control Godot would pick without considering Z.
	# Mask only earlier, overlapping hits so the actual button or text box
	# still receives Godot's native focus, press and release.
	if ignored != null:
		for index in top:
			ignored.append(hits[index])
	return hits[top]

# BasePlayerGui:GetGuiObjectsAtPosition uses the same clip and transform
# tests as native input, but includes labels, inactive frames and lower layers.
# Coordinates are relative to the core UI origin, even for an inset-free screen.
static func objects_at_position(gui: Node, position: Vector2) -> Array[Node]:
	var reference: Variant = gui.get_meta(PROJECTION, false)
	var projection: Variant = reference.get_ref() if reference is WeakRef else null
	if not is_instance_valid(projection) or projection.player_gui != gui: return []
	return projection._objects_at_position(position)

func _objects_at_position(position: Vector2) -> Array[Node]:
	var result: Array[Node] = []
	if _projecting or not _has_live_roots() or not host.is_visible_in_tree(): return result
	_flush_changes()
	var local_point := position + _screen_areas[Insets.CORE].position
	if not _screen_areas[Insets.FULL].has_point(local_point): return result
	var point := host.get_global_transform_with_canvas() * local_point
	# Host children are already in DisplayOrder. Global Z affects only a
	# single LayerCollector; ties must retain the existing front-to-back order.
	var hits: Array[Control] = []
	for index in range(host.get_child_count()-1, -1, -1):
		var screen := host.get_child(index) as Control
		if screen == null or screen.is_queued_for_deletion(): continue
		if screen.has_meta(Insets.CLIP_META):
			if not _contains_point(screen, point) or screen.get_child_count() == 0: continue
			screen = screen.get_child(0) as Control
		if screen == null or not screen.has_meta(GLOBAL_STACK): continue
		hits.clear()
		_collect_global_hits(screen, point, hits, false)
		if hits.size() > 1 and screen.get_meta(GLOBAL_STACK):
			var by_z := {}
			for hit in hits:
				var z := int(hit.get_meta(STACK_ORDER, 0))
				if not by_z.has(z): by_z[z] = []
				by_z[z].append(hit)
			var layers := by_z.keys()
			layers.sort()
			layers.reverse()
			hits.clear()
			for z in layers: hits.append_array(by_z[z])
		for hit in hits:
			var source := instance_from_id(_source_by_view[hit.get_instance_id()]) as Node
			if is_instance_valid(source) and not source.is_queued_for_deletion() and Catalog.derives_from(str(source.get_meta("roblox_class", "")), "GuiObject"):
				result.append(source)
	return result

func _collect_global_hits(control: Control, point: Vector2, hits: Array[Control], pointer_only := true) -> void:
	if not control.is_visible_in_tree() or control.is_queued_for_deletion(): return
	var inside := _contains_point(control, point)
	if control.clip_contents and not inside: return
	for index in range(control.get_child_count() - 1, -1, -1):
		var child := control.get_child(index)
		if child is Control:
			_collect_global_hits(child, point, hits, pointer_only)
	if inside and (_captures_pointer(control) if pointer_only else _source_by_view.has(control.get_instance_id())):
		hits.append(control)

func _captures_pointer(view: Control) -> bool:
	return _source_by_view.has(view.get_instance_id()) and _pointer_filter(view) != Control.MOUSE_FILTER_IGNORE

func _pointer_filter(view: Control) -> Control.MouseFilter:
	return int(view.get_meta(POINTER_FILTER, view.mouse_filter)) as Control.MouseFilter

func _set_pointer_filter(view: Control, filter: Control.MouseFilter) -> void:
	view.set_meta(POINTER_FILTER, filter)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE if _masked_mouse.has(view.get_instance_id()) else filter

func _apply_mouse_masks(ignored: Array[Control]) -> void:
	var next := {}
	for view in ignored:
		next[view.get_instance_id()] = true
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in _masked_mouse:
		if next.has(id): continue
		var view := instance_from_id(id) as Control
		if is_instance_valid(view):
			view.mouse_filter = _pointer_filter(view)
	_masked_mouse = next

func _handle_gui_drag(event: InputEvent) -> bool:
	if _drag_detectors.is_empty() and _drag_captures.is_empty():
		return false
	var pointer := -1
	var pressed := false
	var released := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenTouch:
		pointer = event.index
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenDrag:
		pointer = event.index
	elif not event is InputEventMouseMotion:
		return false
	if _drag_captures.has(pointer):
		var active: Variant = instance_from_id(_drag_captures[pointer])
		if released:
			_drag_captures.erase(pointer)
			if is_instance_valid(active):
				if not (event is InputEventScreenTouch and event.canceled):
					active.move_drag(event.position)
				active.end_drag(event.position)
		elif is_instance_valid(active):
			active.move_drag(event.position)
		return true
	if pressed:
		var detector := _drag_at(host, event.position)
		if detector != null and detector.start_drag(event.position):
			_drag_captures[pointer] = detector.get_instance_id()
			return true
	return false

func _drag_at(control: Control, point: Vector2) -> Node:
	if not control.is_visible_in_tree() or control.is_queued_for_deletion():
		return null
	var local_point: Vector2 = control.get_global_transform().affine_inverse() * point
	var inside := Rect2(Vector2.ZERO, control.size).has_point(local_point)
	if control.clip_contents and not inside:
		return null
	var controls: Array[Control] = []
	for child in control.get_children():
		if child is Control:
			controls.append(child)
	controls.sort_custom(func(a: Control, b: Control): return a.get_index() > b.get_index() if a.z_index == b.z_index else a.z_index > b.z_index)
	for child in controls:
		var detector := _drag_at(child, point)
		if detector != null:
			return detector
	var id := int(_drag_detectors.get(control.get_instance_id(), 0))
	if inside and id != 0:
		var candidate: Variant = instance_from_id(id)
		if is_instance_valid(candidate) and bool(candidate.property_value("Enabled")):
			return candidate
	return null
