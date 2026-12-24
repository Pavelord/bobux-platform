extends Node3D

const DEFAULT_COLOR := Color(0.0509804, 0.411765, 0.67451)
const PROPERTIES := {
	"Color3": DEFAULT_COLOR, "SurfaceColor3": DEFAULT_COLOR, "LineThickness": 0.05,
	"Transparency": 0.0, "SurfaceTransparency": 1.0, "Visible": true,
}

var _outline: MultiMeshInstance3D
var _fill: MeshInstance3D
var _target_id := 0
var _parts: Array[Node] = []
var _last_size := Vector3.ZERO
var _last_thickness := -1.0
var _refresh_parts := true
var _spatial: GDScript

func _ready() -> void:
	set_process(false)
	# Manifest properties are assigned after parenting in some loaders.
	refresh_selection.call_deferred()

func selection_property(key: String) -> Variant:
	var fallback: Variant = PROPERTIES[key]
	var props: Dictionary = get_meta("roblox_properties", {})
	var value: Variant = props.get(key, fallback)
	if fallback is Color and value is Array and value.size() >= 3:
		return Color(float(value[0]), float(value[1]), float(value[2]))
	return value

func set_selection_property(key: String, value: Variant) -> bool:
	var fallback: Variant = PROPERTIES[key]
	if fallback is Color:
		if not value is Color: return false
	elif fallback is bool:
		value = value != null and (not value is bool or value)
	else:
		if not (value is float or value is int) or not is_finite(float(value)): return false
		value = maxf(0.0, float(value)) if key == "LineThickness" else clampf(float(value), 0.0, 1.0)
	var props: Dictionary = get_meta("roblox_properties", {}).duplicate(false)
	props[key] = [value.r, value.g, value.b] if value is Color else value
	set_meta("roblox_properties", props)
	return true

func refresh_selection() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	var state := get_tree().root.get_node_or_null("GameState")
	var props: Dictionary = get_meta("roblox_properties", {})
	var reference: Variant = get_meta("Adornee") if has_meta("Adornee") else props.get("Adornee")
	var active := (state == null or not bool(state.get("dedicated_server_mode"))) and bool(selection_property("Visible"))
	active = active and reference != null and not reference is bool
	if reference is String or reference is int or reference is float:
		active = active and str(reference) not in ["", "-1", "-1.0", "<null>"]
	set_process(active)
	if not active:
		_watch_target(null)
		_set_renderer_visibility(false)
		return
	_configure_materials()

func _process(_delta: float) -> void:
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var wrapper: Variant = engine.BobuxInstance.wrap(self)._get(&"Adornee")
	var target: Node3D = wrapper.node as Node3D if wrapper != null else null
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_inside_tree() or target.get_viewport() != get_viewport() or not engine.BobuxInstance.wrap(self)._is_node_under_workspace(self):
		_watch_target(null)
		_set_renderer_visibility(false)
		return
	_watch_target(target)
	if _refresh_parts:
		_refresh_parts = false
		_parts.clear()
		if target is MeshInstance3D or bool(target.get_meta("bobux_character_part_proxy", false)):
			_parts.append(target)
		else:
			for candidate in target.find_children("*", "MeshInstance3D", true, false):
				if not bool(candidate.get_meta("bobux_runtime_generated", false)) and candidate.has_meta("roblox_class"):
					_parts.append(candidate)
	var frame := target.global_transform.orthonormalized()
	if not target is MeshInstance3D:
		var primary: Variant = wrapper._get(&"PrimaryPart")
		if primary != null and primary.node is Node3D and primary.node.is_inside_tree():
			frame = (primary.node as Node3D).global_transform.orthonormalized()
	var inverse := frame.affine_inverse()
	var extents := AABB()
	if _spatial == null: _spatial = load("res://addons/roblox_runtime/roblox_spatial_query.gd")
	for part: Node3D in _parts:
		if not is_instance_valid(part) or part.is_queued_for_deletion(): continue
		var bounds: AABB = (inverse * part.global_transform) * _spatial.bounds(part)
		extents = extents.merge(bounds) if extents.has_volume() else bounds
	if not extents.has_volume() or not extents.is_finite():
		_set_renderer_visibility(false)
		return
	if _outline == null: _create_renderers()
	frame.origin = frame * extents.get_center()
	_outline.global_transform = frame
	_fill.global_transform = frame
	var thickness := float(selection_property("LineThickness")) * float(engine.BobuxInstance.wrap(self)._stud_scale())
	if not extents.size.is_equal_approx(_last_size) or not is_equal_approx(thickness, _last_thickness):
		_update_geometry(extents.size, thickness)
	_set_renderer_visibility(true)

func _watch_target(target: Node3D) -> void:
	var id := target.get_instance_id() if target != null else 0
	if id == _target_id: return
	_target_id = id
	_refresh_parts = true
	_parts.clear()
	var changed := _target_tree_changed
	if target != null and not get_tree().node_added.is_connected(changed):
		get_tree().node_added.connect(changed)
		get_tree().node_removed.connect(changed)
	elif target == null and get_tree().node_added.is_connected(changed):
		get_tree().node_added.disconnect(changed)
		get_tree().node_removed.disconnect(changed)

func _target_tree_changed(child: Node) -> void:
	var target := instance_from_id(_target_id) as Node
	if is_instance_valid(target) and (target.is_ancestor_of(child) or child in _parts): _refresh_parts = true

func _create_renderers() -> void:
	_outline = MultiMeshInstance3D.new()
	_outline.name = "SelectionOutline"
	_outline.multimesh = MultiMesh.new()
	_outline.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_outline.multimesh.mesh = BoxMesh.new()
	_outline.multimesh.instance_count = 12
	_fill = MeshInstance3D.new()
	_fill.name = "SelectionSurface"
	_fill.mesh = BoxMesh.new()
	for renderer: GeometryInstance3D in [_outline, _fill]:
		renderer.set_meta("bobux_runtime_generated", true)
		renderer.top_level = true
		renderer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		renderer.material_override = material
		add_child(renderer)
	_configure_materials()

func _configure_materials() -> void:
	if _outline == null: return
	for index in 2:
		var renderer: GeometryInstance3D = _outline if index == 0 else _fill
		var material := renderer.material_override as StandardMaterial3D
		var color: Color = selection_property("Color3" if index == 0 else "SurfaceColor3")
		color.a = 1.0 - clampf(float(selection_property("Transparency" if index == 0 else "SurfaceTransparency")), 0.0, 1.0)
		material.albedo_color = color
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED

func _set_renderer_visibility(value: bool) -> void:
	if _outline == null: return
	_outline.visible = value and _last_thickness > 0.0 and _outline.material_override.albedo_color.a > 0.0
	_fill.visible = value and _fill.material_override.albedo_color.a > 0.0

func _update_geometry(size_: Vector3, thickness: float) -> void:
	_last_size = size_
	_last_thickness = thickness
	(_fill.mesh as BoxMesh).size = size_ + Vector3.ONE * 0.001
	for axis in 3:
		var first := (axis + 1) % 3
		var second := (axis + 2) % 3
		var scale_ := Vector3.ONE * maxf(thickness, 0.0001)
		scale_[axis] += size_[axis]
		for corner in 4:
			var offset := Vector3.ZERO
			offset[first] = size_[first] * (0.5 if corner & 1 else -0.5)
			offset[second] = size_[second] * (0.5 if corner & 2 else -0.5)
			_outline.multimesh.set_instance_transform(axis * 4 + corner, Transform3D(Basis.from_scale(scale_), offset))
