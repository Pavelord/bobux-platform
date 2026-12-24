extends Node3D
## Disposable editor-only SurfaceGui projection. The authored controls stay in
## the DataModel. The projection is never a child of a Part, a Studio block,
## a Play binding, an input layer or a member of the screen HUD.
const Runtime := preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const Face := preload("res://addons/roblox_runtime/roblox_face_texture.gd")
const Dims := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const MAX_SURFACES := 4
const MAX_CONTROLS := 64
const MAX_TEXTURE := 1024
const MAX_CANVAS := 16384
const OPTIONS := {
	"draw_tools":false, "ignore_mouse":true, "editor_preview":true,
	"gui_offset_scale":1.0, "editor_preview_max_alpha":1.0,
	"suppress_fullscreen_blockers":false, "suppress_neutral_fullscreen_frames":false,
	"replace":false, "root_name":"Canvas", "z_index":0,
}

var _workspace: Node3D
var _scale := .5
var _views: Array[Dictionary] = []


# The HUD promotes orphans to root. Remove an entire SurfaceGui ancestry,
# even if the surface is disabled, unsupported, or has no valid Adornee.
# Resolve edges once, including non-GUI ancestors and legacy edge-only rows.
static func _surface_of(ref: String, parents: Dictionary, resolved: Dictionary) -> String:
	if resolved.has(ref): return resolved[ref]
	var path := {}
	var cursor := ref
	while not cursor.is_empty() and not resolved.has(cursor) and not path.has(cursor):
		path[cursor] = true
		cursor = parents.get(cursor, "")
	var root: String = resolved.get(cursor, "")
	for key in path:
		resolved[key] = root
	return root


static func _parts(host: Node) -> Dictionary:
	var parts := {}
	for candidate in host._get_editor_parts():
		if not candidate is MeshInstance3D: continue
		var ref := Runtime._normalize_ref(candidate.get_meta("roblox_ref", ""))
		if not ref.is_empty():
			parts[ref] = null if parts.has(ref) else candidate
	return parts


static func _planar(part: MeshInstance3D) -> bool:
	# A bounding box is not a valid plane for a wedge, cylinder or mesh.
	if not is_instance_valid(part) or not part.mesh is BoxMesh: return false
	if part.get_meta("roblox_class", "") not in ["Part", "Seat", "VehicleSeat", "SpawnLocation"]: return false
	var props: Dictionary = part.get_meta("roblox_properties", {})
	var shape: Variant = props.get("Shape", part.get_meta("Shape", 1))
	return shape in [1, 1.0, "1", "Block", "Box"]


static func _target(props: Dictionary, parent: String, parts: Dictionary) -> MeshInstance3D:
	var explicit: Variant = props.get("Adornee")
	if explicit is Dictionary:
		if not explicit.has("ref"): return null
		explicit = explicit.ref
	if explicit is Node:
		if not is_instance_valid(explicit): return null
		var ref := Runtime._normalize_ref(explicit.get_meta("roblox_ref", ""))
		return explicit as MeshInstance3D if parts.get(ref) == explicit else null
	var id := Runtime._normalize_ref(explicit)
	# Only an absent reference falls back to the immediate parent. Never
	# substitute a part by name if an explicit reference cannot be resolved.
	return parts.get(parent if id in ["", "-1"] else id) as MeshInstance3D


static func _enum_index(value: Variant, names: Array) -> int:
	if value is String:
		if not value.is_valid_int(): return names.find(value)
		value = int(value)
	if not (value is int or value is float) or not is_finite(value): return -1
	return int(value) if value >= 0 and value < names.size() and int(value) == value else -1


static func _projection(props: Dictionary) -> Dictionary:
	if not props.get("Enabled", true) or not props.get("AlwaysOnTop", false) is bool: return {}
	var face := _enum_index(props.get("Face", 5), ["Right","Top","Back","Left","Bottom","Front"])
	var mode := _enum_index(props.get("SizingMode", 1), ["FixedSize","PixelsPerStud"])
	var distance: Variant = props.get("MaxDistance", 1000)
	if face < 0 or mode < 0 or not (distance is int or distance is float) or not is_finite(distance) or distance < 0: return {}
	var projection := {"face":face, "fixed":Vector2.ZERO, "pixels":0.0, "distance":float(distance)}
	projection.top = props.get("AlwaysOnTop", false)
	if mode == 0:
		var size := Runtime._vector2_from_variant(props.get("CanvasSize", [800,600]), Vector2.ZERO)
		if not size.is_finite() or size.x <= 0 or size.y <= 0: return {}
		projection.fixed = size
	else:
		var pixels: Variant = props.get("PixelsPerStud", 50)
		if not (pixels is int or pixels is float) or not is_finite(pixels) or pixels <= 0: return {}
		projection.pixels = float(pixels)
	return projection


static func _local_row(source: Dictionary, parent: String) -> Dictionary:
	var row := source.duplicate(false)
	row.erase("service_name")
	row.parent_ref = parent
	var props: Dictionary = source.properties.duplicate(false) if source.get("properties") is Dictionary else {}
	if row.get("class") != "SurfaceGui":
		# Older exports may carry Enabled on every child, but only the root
		# LayerCollector uses it; authored child Visible must still work.
		props.erase("Enabled")
	if row.get("class") == "TextLabel":
		props.Text = str(props.get("Text", row.get("name", ""))).left(1024)
	row.properties = props
	return row


static func _branch(root: Dictionary, children: Dictionary) -> Array:
	# Breadth first: never reinterpret a descendant of an unsupported
	# ImageLabel, button, etc. as an independently drawable Frame.
	var rows := [_local_row(root, "")]
	var i := 0
	while i < rows.size():
		var parent := Runtime._normalize_ref(rows[i].ref)
		i += 1
		for row in children.get(parent, []):
			if rows.size() > MAX_CONTROLS: return rows
			rows.append(_local_row(row, parent))
	return rows


# Cut only the display copy. Never mutate the document's GUI or hierarchy.
func split_hud(host: Node, manifest: Dictionary) -> Dictionary:
	var rows: Array = manifest.get("gui", []) if manifest.get("gui") is Array else []
	var roots := {}
	var owners := {}
	for row in rows:
		if not row is Dictionary or row.get("class") != "SurfaceGui": continue
		var ref := Runtime._normalize_ref(row.get("ref"))
		if not ref.is_empty():
			roots[ref] = row
			owners[ref] = ref
	if roots.is_empty(): return manifest
	var parents := Runtime._build_parent_map(manifest.hierarchy if manifest.get("hierarchy") is Array else [])
	var seen := {}
	var duplicate := {}
	for row in rows:
		if not row is Dictionary: continue
		var ref := Runtime._normalize_ref(row.get("ref"))
		if ref.is_empty(): continue
		if seen.has(ref): duplicate[ref] = true
		seen[ref] = true
		if row.has("parent_ref"): parents[ref] = Runtime._normalize_ref(row.parent_ref)
	var hud := []
	var children := {}
	for row in rows:
		if not row is Dictionary: continue
		var ref := Runtime._normalize_ref(row.get("ref"))
		if _surface_of(ref, parents, owners).is_empty():
			hud.append(row)
		elif not duplicate.has(ref) and row.get("class") in ["TextLabel", "Frame"]:
			var parent: String = parents.get(ref, "")
			if not children.has(parent): children[parent] = []
			children[parent].append(row)
	var result := manifest.duplicate(false)
	result.gui = hud
	if children.is_empty() or not is_instance_valid(host.placement_parent): return result
	_workspace = host.placement_parent
	_scale = host._get_workspace_stud_scale()
	if not is_finite(_scale) or _scale <= 0.0: return result
	var parts := _parts(host)
	var services := Runtime._build_service_map(manifest)
	for ref in roots:
		if _views.size() >= MAX_SURFACES: break
		if duplicate.has(ref) or not children.has(ref): continue
		var root: Dictionary = roots[ref]
		var parent: String = parents.get(ref, "")
		var service := str(root.get("service_name", root.get("root_class", "")))
		if service.is_empty():
			if not parts.has(parent) and not Runtime._belongs_to_service(ref, parents, services, ["StarterGui", "Workspace"]): continue
		elif service not in ["StarterGui","Workspace"]: continue
		var props: Dictionary = root.properties if root.get("properties") is Dictionary else {}
		var view := _projection(props)
		if view.is_empty(): continue
		var part := _target(props, parent, parts)
		if not _planar(part): continue
		if not is_inside_tree():
			name = "StudioSurfacePreview"
			set_meta("bobux_runtime_generated", true)
			_workspace.get_parent().add_child(self)
		_attach(view, part, ref, _branch(root, children))
	return result


func _attach(view: Dictionary, part: MeshInstance3D, ref: String, rows: Array) -> void:
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.set_meta("bobux_runtime_generated", true)
	quad.set_meta("studio_surface_ref", ref)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.visibility_range_end = view.distance * _scale
	quad.visible = false
	add_child(quad)
	var canvas := SubViewport.new()
	canvas.set_meta("bobux_runtime_generated", true)
	canvas.disable_3d = true
	canvas.transparent_bg = true
	canvas.gui_disable_input = true
	canvas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	canvas.size = Vector2i(2, 2)
	quad.add_child(canvas)
	view.part = weakref(part)
	view.quad = quad
	view.canvas = canvas
	view.previous_transform = null
	view.previous_bounds = null
	_views.append(view)
	_sync(view)
	var control := Runtime.apply_manifest(canvas, {"gui":rows}, OPTIONS)
	control.set_meta("bobux_runtime_generated", true)
	control.remove_from_group(Runtime.DEFAULT_GROUP_NAME)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if view.top:
		material.no_depth_test = true
		material.render_priority = 127
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_BACK
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.albedo_texture = canvas.get_texture()
	quad.material_override = material


func _sync(view: Dictionary) -> void:
	var part := view.part.get_ref() as MeshInstance3D
	var quad: MeshInstance3D = view.quad
	if not _planar(part) or not part.is_inside_tree() or part.is_queued_for_deletion() \
			or not _workspace.is_ancestor_of(part) or not part.is_visible_in_tree():
		quad.visible = false
		return
	var xf := part.global_transform
	var bounds := part.mesh.get_aabb()
	if view.previous_transform != null and xf == view.previous_transform and bounds == view.previous_bounds:
		if not quad.visible: quad.visible = true
		return
	var face: int = view.face
	var world_scale := xf.basis.get_scale().abs()
	var size: Vector2 = view.fixed
	if view.pixels > 0.0:
		size = Face.face_dimensions(face, Dims.read(part, _scale)) * view.pixels
	if not xf.is_finite() or not size.is_finite() or size.x <= 0.0 or size.y <= 0.0 \
			or world_scale[world_scale.min_axis_index()] <= 0.000001:
		quad.visible = false
		return
	var dimensions := bounds.size.abs()
	var axis := face % 3
	var offset := 0.002 * _scale / world_scale[axis]
	var center: Vector3 = bounds.get_center() + Face.NORMALS[face] * (dimensions[axis] * .5 + offset)
	var extent := Face.face_dimensions(face, dimensions)
	if (quad.mesh as QuadMesh).size != extent: (quad.mesh as QuadMesh).size = extent
	quad.global_transform = xf * Transform3D(Basis.from_euler(Face.ROTATIONS[face]), center)
	# Logical 2D coordinates remain independent of GPU texture resolution.
	# Camera motion and rigid changes to the Part never request a redraw.
	var limit := minf(1.0, float(MAX_CANVAS) / maxf(size.x, size.y))
	var logical := Vector2i((size * limit).round().max(Vector2(2, 2)))
	var canvas: SubViewport = view.canvas
	if canvas.size_2d_override != logical:
		var downscale := minf(1.0, float(MAX_TEXTURE) / maxi(logical.x, logical.y))
		canvas.size = Vector2i((Vector2(logical) * downscale).round().max(Vector2(2, 2)))
		canvas.size_2d_override = logical
		canvas.size_2d_override_stretch = true
		canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.previous_transform = xf
	view.previous_bounds = bounds
	quad.visible = true


func _process(_delta: float) -> void:
	if not is_instance_valid(_workspace) or not _workspace.is_inside_tree():
		queue_free()
		return
	for view in _views:
		_sync(view)
