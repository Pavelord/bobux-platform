@tool
extends RefCounted

## Surface Nets over the *centres* of occupied editable cells. Every exposed
## cell face joins four neighbouring dual vertices. Corners sample the same
## eight global cells on either side of a chunk boundary, including negatives.
## No baked geometry is an authored Part or part of Terrain.Cells.
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
const WATER := 5
const AXES := [Vector3i.RIGHT, Vector3i.UP, Vector3i.BACK]
const OFFSETS := [
	Vector3i(0,0,0), Vector3i(1,0,0), Vector3i(0,1,0), Vector3i(1,1,0),
	Vector3i(0,0,1), Vector3i(1,0,1), Vector3i(0,1,1), Vector3i(1,1,1)
]
const STEPS := [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
const FACES := [0x55, 0xaa, 0x33, 0xcc, 0x0f, 0xf0]
static var _links: Array[PackedByteArray] = []
static var _offsets := PackedVector3Array()
static var _normals := PackedVector3Array()

var _grid: GridMap
var _palette: Array
var _water: bool
var _cache := {}
var _corners: Array[Vector3i] = []
var _masks := PackedByteArray()
var _halo := {}
var _positions := PackedVector3Array()
var _shading := PackedVector3Array()
var _tints := PackedColorArray()
var _organic := PackedVector2Array()
var _mineral := PackedVector2Array()
var _indices := PackedInt32Array()


# Binary occupancy has 256 possible crossing patterns. Compute once instead
# of rescanning all twelve edges for every vertex of each affected chunk.
static func _prepare_tables() -> void:
	if not _offsets.is_empty():
		return
	for mask in 256:
		var linked := PackedByteArray()
		for side in 6:
			var face: int = FACES[side]
			if (mask & face) != 0 and (mask & face) != face:
				linked.append(side)
		_links.append(linked)
		var crossings := 0
		var position := Vector3.ZERO
		var normal := Vector3.ZERO
		for i in 8:
			if not (mask & (1 << i)):
				continue
			var corner := Vector3.ONE * 0.5 - Vector3(OFFSETS[i])
			normal -= corner
			for axis in 3:
				if not (mask & (1 << (i ^ (1 << axis)))):
					var mid := corner
					mid[axis] = 0.0
					position += mid
					crossings += 1
		# A small pull towards the lattice corner protects thin walls, ridges
		# and isolated cells from shrinking to a dot.
		_offsets.append(position * (0.72 / maxf(1.0, float(crossings))))
		_normals.append(normal.normalized() if not normal.is_zero_approx() else Vector3.UP)


func build(grid: GridMap, cells: Dictionary, palette: Array, liquid: bool, material: Material) -> ArrayMesh:
	_grid = grid
	_palette = palette
	_water = liquid
	_prepare_tables()
	for cell: Vector3i in cells:
		if (int(cells[cell]) == WATER) != _water:
			continue
		for axis in 3:
			var step: Vector3i = AXES[axis]
			if _open(cell + step):
				_quad(cell + step, axis, true)
			if _open(cell - step):
				_quad(cell, axis, false)
	if _indices.is_empty():
		return null
	if not _water:
		_relax()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _positions
	arrays[Mesh.ARRAY_NORMAL] = _shading
	arrays[Mesh.ARRAY_COLOR] = _tints
	arrays[Mesh.ARRAY_INDEX] = _indices
	if not _water:
		arrays[Mesh.ARRAY_TEX_UV] = _organic
		arrays[Mesh.ARRAY_TEX_UV2] = _mineral
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func _neighbour(key: Vector3i) -> int:
	var index: int = -1 if _water else _cache.get(key, -1)
	if index >= 0:
		return _masks[index]
	if _halo.has(key):
		return _halo[key]
	var mask := 0
	for i in 8:
		var id := _grid.get_cell_item(key - OFFSETS[i])
		if id >= 0 and id != WATER:
			mask |= 1 << i
	_halo[key] = mask
	return mask


func _relax() -> void:
	# A single constrained Laplacian step on the dual graph suppresses
	# voxel stair-steps. Isolated corners retain their thickness. Read *only*
	# immutable masks so meeting chunks and independently redrawn borders
	# produce exactly the same vertex, gradient and collision face.
	for index in _corners.size():
		var key := _corners[index]
		var mask := _masks[index]
		var offset := _land_offset(key,mask,index)
		_positions[index] = (Vector3(key) + offset) * _grid.cell_size


func _land_offset(key: Vector3i, mask: int, index: int = -1) -> Vector3:
	var center := _offsets[mask]
	var direction := _normals[mask]
	var steps := _links[mask]
	if steps.size() >= 3:
		var gradient := direction * 1.4
		var average := Vector3.ZERO
		for side in steps:
			var delta: Vector3i = STEPS[side]
			var neighbour := _neighbour(key + delta)
			average += Vector3(delta) + _offsets[neighbour]
			gradient += _normals[neighbour]
		# Degree-three vertices include both tiny isolated features and
		# smooth slopes crossing a voxel corner. Pinning all of them leaves
		# a triangular pit at each stair. Allow relaxation only when the
		# three neighboring normals agree with the central slope on average
		# by more than 2/3. For a lone voxel each dot is just 1/3.
		var alignment := direction.dot(gradient)
		if gradient.length_squared() > 0.0001 and alignment > 0.1:
			direction = gradient.normalized()
		if steps.size() > 3 or alignment > 1.4 + 2.0:
			var displacement := (average / steps.size() - center).dot(direction)
			center += direction * clampf(displacement * 0.84, -0.22, 0.24)
			center = center.clampf(-0.46,0.46)
	if index >= 0:
		_shading[index] = direction
		return center
	# A water cap ends at the *same relaxed dual vertex* as the bank.
	# Set it just inside the opaque surface to cover the interpolation
	# gap on a bend. A cliff can never lift a cap over physical sea level.
	var shore := (center - direction * 0.16).clampf(-0.465,0.465)
	shore.y = minf(-0.025,shore.y)
	return shore


func _open(cell: Vector3i) -> bool:
	var id := _grid.get_cell_item(cell)
	# At a water/solid interface the opaque land face is sufficient.
	return id < 0 or (not _water and id == WATER)


func _vertex(key: Vector3i) -> int:
	if _cache.has(key):
		return _cache[key]
	var mask := 0
	var count := 0
	var land := 0
	var bank_mask := 0
	var finish := Vector4.ZERO
	var tint := Color(0, 0, 0, 0)
	for i in 8:
		var id := _grid.get_cell_item(key - OFFSETS[i])
		if id < 0:
			continue
		if id != WATER:
			land += 1
			bank_mask |= 1 << i
		if (id == WATER) != _water:
			continue
		mask |= 1 << i
		tint += _palette[id].color
		if not _water and id < Palette.FINISH.size():
			finish += Palette.FINISH[id]
		count += 1
	var offset := _offsets[mask]
	var normal := _normals[mask]
	tint /= float(maxi(count, 1))
	if _water:
		# Liquid and solid use complementary samples. Carry a short vertical
		# depth probe in red to tint shallows, and attenuate waves at shore.
		var upper := (mask & 0x33) == 0
		var depth := 0.0
		if upper:
			for i in [2,3,6,7]:
				if not (mask & (1 << i)):
					continue
				depth += 1.0
				for d in range(1,4):
					if _grid.get_cell_item(key - OFFSETS[i] + Vector3i.DOWN * d) != WATER:
						break
					depth += 1.0
			depth *= 0.0625
			offset.y = -0.016
			if land > 0:
				offset = _land_offset(key,bank_mask)
			normal = Vector3.UP
		tint = Color(depth, 1.0 if land > 0 else 0.0, 0.0,
				clampf(depth * 1.75,0.0,1.0) if land == 0 else 0.0)
	else:
		finish /= float(maxi(count, 1))
		_organic.append(Vector2(finish.x, finish.y))
		_mineral.append(Vector2(finish.z, finish.w))
		_corners.append(key)
		_masks.append(mask)
		# Local cavity shading is consistent across independently built chunks.
		tint = land_tint(tint,count)
	var index := _positions.size()
	_cache[key] = index
	_positions.append((Vector3(key) + offset) * _grid.cell_size)
	_shading.append(normal)
	_tints.append(tint)
	return index


static func land_tint(tint: Color, count: int) -> Color:
	var light := clampf(1.08 - 0.025 * float(count), 0.84, 1.0)
	return Color(tint.r * light, tint.g * light, tint.b * light, 1.0)


func _quad(origin: Vector3i, axis: int, positive: bool) -> void:
	var u: Vector3i = AXES[(axis + 1) % 3]
	var v: Vector3i = AXES[(axis + 2) % 3]
	var a := _vertex(origin)
	var b := _vertex(origin + (v if positive else u))
	var c := _vertex(origin + u + v)
	var d := _vertex(origin + (u if positive else v))
	if _water and axis == 1 and positive and (_tints[a].g > 0 or _tints[b].g > 0 or _tints[c].g > 0 or _tints[d].g > 0):
		if _tints[a].r > 0 and _tints[b].r > 0 and _tints[c].r > 0 and _tints[d].r > 0:
			_cap(origin, a, b, c, d)
			return
	# Clockwise from outside, shorter diagonal to avoid twisted long slivers.
	if _positions[a].distance_squared_to(_positions[c]) > _positions[b].distance_squared_to(_positions[d]):
		var first := a
		a = b
		b = c
		c = d
		d = first
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
	_indices.append(a)
	_indices.append(c)
	_indices.append(d)


func _cap(origin: Vector3i, a: int, b: int, c: int, d: int) -> void:
	# Preserve the physical waterline over the centre of a shallow channel,
	# even if *all four* corners touch the bank. No new water or swim cells.
	var mid := _positions.size()
	_positions.append((Vector3(origin) + Vector3(0.5,-0.016,0.5)) * _grid.cell_size)
	_shading.append(Vector3.UP)
	var mean := (_tints[a] + _tints[b] + _tints[c] + _tints[d]) * 0.25
	_tints.append(Color(maxf(mean.r, 0.19), mean.g * 0.3, 0.0, mean.a))
	_indices.append_array(PackedInt32Array([a,b,mid,b,c,mid,c,d,mid,d,a,mid]))
