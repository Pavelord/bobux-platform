@tool
class_name RbxlTerrainBuilder
extends RefCounted

## Imported SmoothGrid classification. The native empty stream is recognized;
## a full binary terrain decoder is still required for nonempty terrain.
## Never reinterpret arbitrary binary header bytes as occupied cells.


const TERRAIN_CELL_STUDS := 4.0

# Roblox Terrain material enum → display colour (approx).
const TERRAIN_COLORS := {
	1: Color(0.42, 0.36, 0.27),  # Grass
	2: Color(0.55, 0.50, 0.40),  # Slate
	3: Color(0.78, 0.72, 0.58),  # Sand
	4: Color(0.30, 0.34, 0.38),  # Water
	5: Color(0.65, 0.60, 0.55),  # Basalt
	6: Color(0.80, 0.80, 0.85),  # Snow
	7: Color(0.70, 0.68, 0.66),  # Limestone
	8: Color(0.40, 0.30, 0.20),  # Mud
	9: Color(0.50, 0.45, 0.40),  # Ground
	11: Color(0.30, 0.30, 0.32), # Asphalt
	12: Color(0.85, 0.85, 0.90), # Salt
	17: Color(0.40, 0.55, 0.85), # Glacier
	12 + 256: Color(0.55, 0.50, 0.40),
}

var _cell_meshes: Dictionary = {} # material_id → Mesh (MeshLibrary rid)
var _mesh_library: MeshLibrary = null
var _grid_map: GridMap = null


func build_into(parent: Node3D, props: Dictionary, scale: float) -> void:
	var smooth_grid: Variant = props.get("SmoothGrid", null)
	if smooth_grid == null:
		smooth_grid = props.get("smoothgrid", null)
	if smooth_grid == null:
		parent.set_meta("bobux_terrain_status", "missing_smooth_grid")
		return

	var bytes:=_smooth_grid_bytes(smooth_grid)
	# Captured native Ctrl+N has exactly 01 05 and ReadVoxels confirms no
	# occupied cells. These are format bytes, never material/cell samples.
	if bytes==PackedByteArray([1,5]) or bytes.is_empty():
		parent.set_meta("bobux_terrain_status", "empty_smooth_grid" if bytes==PackedByteArray([1,5]) else "unparsed_smooth_grid")
		return
	# The former byte-run heuristic invented a flat terrain from arbitrary
	# binary headers. Preserve unsupported input without fabricating geometry.
	parent.set_meta("bobux_terrain_status", "unparsed_smooth_grid")
	return


func _build_decoded_grid(parent: Node3D, voxels: Array, scale: float) -> void:
	var cell_size := Vector3.ONE * TERRAIN_CELL_STUDS * scale

	_grid_map = GridMap.new()
	_grid_map.name = "TerrainGridMap"
	_grid_map.set_meta("bobux_runtime_generated", true)
	_grid_map.cell_size = cell_size
	_grid_map.cell_center_x = true
	_grid_map.cell_center_y = true
	_grid_map.cell_center_z = true
	_mesh_library = _build_mesh_library()
	_grid_map.mesh_library = _mesh_library
	parent.add_child(_grid_map, false)
	_grid_map.owner = parent

	for cell in voxels:
		var x: int = int(cell[0])
		var y: int = int(cell[1])
		var z: int = int(cell[2])
		var mat_id: int = int(cell[3])
		var item: int = _mesh_library.find_item_by_name("mat_%d" % mat_id)
		if item < 0:
			item = 0
		_grid_map.set_cell_item(Vector3i(x, y, z), item)


func _build_mesh_library() -> MeshLibrary:
	var lib := MeshLibrary.new()
	# Ensure a default (index 0) cell.
	var ids := [0]
	for key in TERRAIN_COLORS:
		ids.append(key)
	for mat_id in ids:
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		var mat := StandardMaterial3D.new()
		mat.albedo_color = TERRAIN_COLORS.get(mat_id, Color(0.5, 0.5, 0.5))
		mat.roughness = 0.95
		mesh.surface_set_material(0, mat)
		var item_name := "mat_%d" % mat_id
		var idx: int = int(mat_id)
		lib.create_item(idx)
		lib.set_item_name(idx, item_name)
		lib.set_item_mesh(idx, mesh)
	return lib


# ── SmoothGrid decoding ─────────────────────────────────────────────────────

func _smooth_grid_bytes(raw: Variant) -> PackedByteArray:
	# Decode only the converter's binary envelope, not the voxel stream.
	if raw == null:
		return []
	var bytes: PackedByteArray
	if typeof(raw) == TYPE_PACKED_BYTE_ARRAY:
		bytes = raw
	elif typeof(raw) == TYPE_ARRAY:
		for b in raw:
			bytes.append(int(b))
	elif typeof(raw) == TYPE_DICTIONARY:
		var encoded := str((raw as Dictionary).get("__bobux_binary_base64", ""))
		if encoded.is_empty():
			return []
		bytes = Marshalls.base64_to_raw(encoded)
	elif typeof(raw) == TYPE_STRING:
		var text := str(raw)
		if text.begins_with("__bobux_blob__:"):
			return []
		bytes = text.to_ascii_buffer()
	else:
		return []

	if bytes.is_empty():
		return []

	return bytes
