@tool
extends RefCounted

# A region is a box of integer cell coordinates stored in X, Z, Y order.
# Material -1 is air. The editor never writes until the user accepts a diff.
const LIMIT := Vector3i(64, 16, 64)
const CENTER_LIMIT := 8192


static func snapshot(grid: GridMap, start: Vector3i, extent: Vector3i) -> PackedInt32Array:
	var cells := PackedInt32Array()
	cells.resize(extent.x * extent.y * extent.z)
	if not is_instance_valid(grid):
		cells.fill(-1)
		return cells
	var i := 0
	for x in range(extent.x):
		for z in range(extent.z):
			for y in range(extent.y):
				cells[i] = grid.get_cell_item(start + Vector3i(x, y, z))
				i += 1
	return cells


static func transform(cells: PackedInt32Array, action: String, source: int, target: int, water: int) -> PackedInt32Array:
	var result := cells.duplicate()
	for i in range(cells.size()):
		match action:
			"Fill": result[i] = target
			"Delete": result[i] = -1
			"Replace":
				if cells[i] == source:
					result[i] = target
			"Add Water":
				if cells[i] == -1:
					result[i] = water
			"Remove Water":
				if cells[i] == water:
					result[i] = -1
	return result


static func rotate_right(cells: PackedInt32Array, extent: Vector3i) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(cells.size())
	for x in range(extent.x):
		for z in range(extent.z):
			var dest := ((extent.z - 1 - z) * extent.x + x) * extent.y
			var src := (x * extent.z + z) * extent.y
			for y in range(extent.y):
				result[dest + y] = cells[src + y]
	return result


static func differences(before: PackedInt32Array, after: PackedInt32Array) -> Vector3i:
	var counts := Vector3i.ZERO
	for i in range(before.size()):
		if before[i] == after[i]:
			continue
		if after[i] == -1:
			counts.z += 1
		elif before[i] == -1:
			counts.x += 1
		else:
			counts.y += 1
	return counts


static func commit(editor, plan: Dictionary) -> bool:
	if plan.is_empty() or not editor._can_edit():
		return false
	var extent: Vector3i = plan.extent
	var start: Vector3i = plan.start
	if extent.x < 1 or extent.y < 1 or extent.z < 1:
		return false
	if extent.x > LIMIT.x or extent.y > LIMIT.y or extent.z > LIMIT.z:
		return false
	var cells: PackedInt32Array = plan.after
	if cells.size() != extent.x * extent.y * extent.z or plan.before == cells:
		return false
	# A history action, map switch or concurrent edit invalidates the preview.
	var grid_id: int = editor._grid.get_instance_id() if is_instance_valid(editor._grid) else 0
	if grid_id != plan.grid_id or snapshot(editor._grid, start, extent) != plan.before:
		return false
	if not editor._ensure_editable_grid():
		return false
	var before: Dictionary = editor._properties()
	var i := 0
	for x in range(extent.x):
		for z in range(extent.z):
			for y in range(extent.y):
				if plan.before[i] != cells[i]:
					editor._grid.set_cell_item(start + Vector3i(x, y, z), cells[i])
				i += 1
	editor._sync_metadata()
	editor._notify_changed("Terrain: " + str(plan.action), before)
	return true


static func make_outline(parent: Node) -> MeshInstance3D:
	# Sibling of Workspace, not a Part or a descendant of authored terrain.
	var preview := MeshInstance3D.new()
	preview.name = "TerrainRegionPreview"
	preview.set_meta("bobux_editor_only", true)
	preview.add_to_group("bobux_editor_only")
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for axis in range(3):
		for a in [0.0, 1.0]:
			for b in [0.0, 1.0]:
				var p := Vector3.ZERO
				p[(axis + 1) % 3] = a
				p[(axis + 2) % 3] = b
				lines.surface_add_vertex(p)
				p[axis] = 1.0
				lines.surface_add_vertex(p)
	lines.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.albedo_color = Color("#20ABF5")
	preview.material_override = mat
	preview.mesh = lines
	parent.add_child(preview)
	return preview
