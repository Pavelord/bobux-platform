@tool
extends RefCounted

## Disposable visual and static collision derived from verified solid spans.
## Never write generated geometry back to Cells or replace the original grids.
const Grid := preload("res://addons/rbxl_importer_v2/smooth_grid_v2.gd")
const PREVIEW_NAME := "ImportedSolidPreview"
const CELL_STUDS := 4.0


static func build_into(terrain: Node3D, props: Dictionary, stud_scale: float) -> void:
	if terrain.has_meta("bobux_terrain_preview_stats"):
		# Studio restores the same live Terrain on first import. Do not decode twice.
		if terrain.get_meta("bobux_terrain_status", "") != "solid_cells_preview" or terrain.has_node(PREVIEW_NAME):
			return
	var started := Time.get_ticks_usec()
	var result := Grid.decode(props.get("SmoothGrid", props.get("smoothgrid")))
	var boxes: Array = result.boxes
	var stats := result.duplicate(false)
	stats["boxes"] = boxes.size()
	if not boxes.is_empty():
		if not is_finite(stud_scale) or stud_scale < 0.0001 or stud_scale > 100.0:
			stats["status"] = "unparsed_smooth_grid"
			stats["reason"] = "invalid scene scale"
		else:
			_build(terrain, props, stud_scale * CELL_STUDS, boxes, stats)
	stats["usec"] = Time.get_ticks_usec() - started
	terrain.set_meta("bobux_terrain_status", stats.status)
	terrain.set_meta("bobux_terrain_preview_stats", stats)


static func _build(terrain: Node3D, props: Dictionary, unit: float, boxes: Array, stats: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = PREVIEW_NAME
	body.add_to_group(&"bobux_imported_solid_terrain", true)
	body.collision_layer = 1 if bool(props.get("CanCollide", true)) else (16 if bool(props.get("CanQuery", true)) else 0)
	body.collision_mask = 0
	body.set_meta("bobux_runtime_generated", true)
	var palette: Variant = props.get("MaterialColors")
	var materials := {}
	var spawn := Vector3.ZERO
	var best_height := -INF
	var best_area := -INF
	stats["surface"] = "cell_boxes"
	for box in boxes:
		var low: Vector3i = box[0]
		var high: Vector3i = box[1]
		var slot: int = box[2]
		var name: String = Grid.MATERIALS[slot]
		var extent := high - low
		var size := Vector3(extent) * unit
		var center := Vector3(low + high) * (unit * 0.5) * Vector3(1, 1, -1)
		var mesh: Mesh
		var shape: Shape3D
		# With no adjacent regions, match the measured half-cell offset and
		# edge slope on wide faces. Never inflate disjoint or touching boxes.
		if boxes.size() == 1 and mini(extent.x, mini(extent.y, extent.z)) > 2:
			mesh = _bevel(size * 0.5, unit)
			shape = mesh.create_trimesh_shape()
			stats["surface"] = "single_solid_bevel"
		else:
			var cube := BoxMesh.new()
			cube.size = size
			mesh = cube
			var block := BoxShape3D.new()
			block.size = size
			shape = block
		if not materials.has(slot):
			var material := StandardMaterial3D.new()
			material.roughness = 0.95
			var rgb: Variant = palette.get(name) if palette is Dictionary else null
			if _valid_rgb(rgb):
				material.albedo_color = Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
			else:
				material.albedo_color = Color(0.5, 0.5, 0.5)
				stats["palette_fallback"] = true
			materials[slot] = material
		var visual := MeshInstance3D.new()
		visual.set_meta("bobux_runtime_generated", true)
		visual.set_meta("bobux_terrain_material", name)
		visual.mesh = mesh
		visual.material_override = materials[slot]
		visual.position = center
		body.add_child(visual)
		var collider := CollisionShape3D.new()
		collider.set_meta("bobux_runtime_generated", true)
		collider.set_meta("bobux_terrain_material", name)
		collider.shape = shape
		collider.position = center
		body.add_child(collider)
		var top := center.y + mesh.get_aabb().end.y
		var area := size.x * size.z
		if top > best_height or (is_equal_approx(top, best_height) and area > best_area):
			best_height = top
			best_area = area
			spawn = Vector3(center.x, top, center.z)
	if materials.size() == 1:
		body.set_meta("roblox_material_name", Grid.MATERIALS[boxes[0][2]])
	body.set_meta("bobux_terrain_spawn_local", spawn)
	terrain.add_child(body)


static func restore_generated_markers(terrain: Node3D) -> void:
	# Both PackedScene and duplicate-based Play checkpoints strip runtime
	# flags. Do not serialize these helpers as playable duplicate instances.
	var grid := terrain.get_node_or_null("EditableTerrainGrid") as GridMap
	if grid != null:
		grid.set_meta("bobux_runtime_generated", true)
	var body := terrain.get_node_or_null(PREVIEW_NAME) as StaticBody3D
	if body != null and body.has_meta("bobux_terrain_spawn_local"):
		body.set_meta("bobux_runtime_generated", true)
		for helper in body.get_children():
			if helper.has_meta("bobux_terrain_material"):
				helper.set_meta("bobux_runtime_generated", true)


static func spawn_surface(workspace: Node3D) -> Variant:
	if workspace == null or not workspace.is_inside_tree():
		return null
	for terrain in workspace.get_tree().get_nodes_in_group("studio_terrain"):
		if terrain.get_parent() != workspace or terrain.is_queued_for_deletion():
			continue
		var body := terrain.get_node_or_null(PREVIEW_NAME) as StaticBody3D
		if body == null or (body.collision_layer & 1) == 0:
			continue
		var point: Variant = body.get_meta("bobux_terrain_spawn_local", false)
		if point is Vector3 and point.is_finite():
			return body.to_global(point)
	return null


static func _valid_rgb(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for channel in value:
		if not (channel is int or channel is float) or not (channel >= 0 and channel <= 255) or int(channel) != channel:
			return false
	return true


# Approximate the silhouette of a single fully occupied cuboid with two rings
# on each face. This is not a general Roblox smooth-terrain mesher. Reuse this
# mesh for collision; no physics or render objects are created per voxel.
static func _bevel(half: Vector3, unit: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side in [-1, 1]:
			var outer: Array[Vector3] = []
			var inner: Array[Vector3] = []
			for corner in corners:
				var p := Vector3.ZERO
				p[axis] = half[axis] * side
				p[u] = half[u] * corner.x
				p[v] = half[v] * corner.y
				outer.append(p)
				p[axis] += unit * 0.5 * side
				p[u] -= unit * corner.x
				p[v] -= unit * corner.y
				inner.append(p)
			_quad(vertices, normals, inner, side)
			for i in 4:
				var j := (i + 1) % 4
				_quad(vertices, normals, [outer[i], outer[j], inner[j], inner[i]], side)
	var buffers := []
	buffers.resize(Mesh.ARRAY_MAX)
	buffers[Mesh.ARRAY_VERTEX] = vertices
	buffers[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, buffers)
	return mesh


static func _quad(vertices: PackedVector3Array, normals: PackedVector3Array, corners: Array, side: int) -> void:
	var a: Vector3 = corners[0]
	var b: Vector3 = corners[1]
	var c: Vector3 = corners[2]
	var normal := (b - a).cross(c - a).normalized() * side
	# Clockwise front faces in Godot.
	for index in ([0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]):
		vertices.append(corners[index])
		normals.append(normal)
