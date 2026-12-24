@tool
extends Node3D

## Disposable projection. The GridMap stays authoritative for editing, Luau,
## saving, history and region operations. Its normal MeshLibrary contains
## names only: neither duplicate box geometry nor hidden solid water.
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
const Net := preload("res://addons/roblox_runtime/terrain_surface_net.gd")
const Shades := preload("res://addons/roblox_runtime/terrain_material_colors.gd")
const Grass := preload("res://addons/roblox_runtime/terrain_grass.gd")
const GroundShader := preload("res://addons/roblox_runtime/terrain_ground.gdshader")
const DetailGroundShader := preload("res://addons/roblox_runtime/terrain_ground_detail.gdshader")
const WaterShader := preload("res://addons/roblox_runtime/terrain_water.gdshader")
const ROOT := "EditableSurface"
const WATER_LAYER := 1 << 8
const MAX_CELLS := 160000
const MAX_CHUNKS := 512
const CHUNK_BITS := 3

var _palette: Array
var _display: Array
var _buckets := {}
var _dirty := {}
var _pending := false
var _overflow := false
var _draw_collision_active := false
var _draw_originals := {}
var _retained_draw_chunks := 0
var _width := 0.0
var _solid_layer := 1
var _ground: ShaderMaterial
var _water: ShaderMaterial
var _grass: Grass


static func library(palette: Array, fallback_width: float = 0.0, water_props: Dictionary = {}) -> MeshLibrary:
	var lib := MeshLibrary.new()
	for i in palette.size():
		lib.create_item(i)
		lib.set_item_name(i, str(palette[i].name))
		# Bound cost even on an adversarial, widely scattered legacy map.
		if fallback_width <= 0.0:
			continue
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * fallback_width
		var mat := StandardMaterial3D.new()
		mat.albedo_color = palette[i].color
		if i != Net.WATER:
			var shape := BoxShape3D.new()
			shape.size = cube.size
			lib.set_item_shapes(i, [shape, Transform3D.IDENTITY])
		else:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			# Keep the legacy defaults for unconfigured fallback maps. Accept
			# authored appearance, without introducing displaced cube seams.
			var appearance := Palette.water_values(water_props)
			if water_props.has("WaterColor"):
				var tint: Color = appearance.WaterColor
				mat.albedo_color = Color(tint.r, tint.g, tint.b, mat.albedo_color.a)
			if water_props.has("WaterTransparency"):
				var tint := mat.albedo_color
				tint.a = 1.0 - float(appearance.WaterTransparency)
				mat.albedo_color = tint
			if water_props.has("WaterReflectance"):
				mat.metallic_specular = 0.82 * float(appearance.WaterReflectance)
				mat.roughness = 0.22 + 0.13 * (1.0 - float(appearance.WaterReflectance))
		cube.material = mat
		lib.set_item_mesh(i, cube)
	return lib


static func sync(grid: GridMap, palette: Array, play_layer: int = -1) -> void:
	var view: Variant = grid.get_node_or_null(ROOT)
	if view == null:
		view = new()
		view.name = ROOT
		view.set_meta("bobux_runtime_generated", true)
		grid.add_child(view)
	if play_layer >= 0:
		grid.set_meta("terrain_editor_play_layer", play_layer)
	view._reconcile(grid, palette, 1 | int(grid.get_meta("terrain_editor_play_layer", 0)))


# The land relaxation stencil reaches two cells in all directions. Water
# samples down to four cells from its surface for the shallow/deep tint.
static func _key(cell: Vector3i) -> Vector3i:
	return Vector3i(cell.x >> CHUNK_BITS, cell.y >> CHUNK_BITS, cell.z >> CHUNK_BITS)


func _touch(cell: Vector3i) -> void:
	var lo := _key(cell - Vector3i(2,2,2))
	var hi := _key(cell + Vector3i(2,4,2))
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				_dirty[Vector3i(x, y, z)] = true


func _reconcile(grid: GridMap, palette: Array, layer: int) -> void:
	_palette = palette
	var cells := grid.get_used_cells()
	var fresh := {}
	if cells.size() <= MAX_CELLS:
		for cell in cells:
			var key := _key(cell)
			if not fresh.has(key):
				fresh[key] = {}
				if fresh.size() > MAX_CHUNKS:
					break
			fresh[key][cell] = grid.get_cell_item(cell)
	var full := _overflow or _width != grid.cell_size.x or _solid_layer != layer
	_solid_layer = layer
	_width = grid.cell_size.x
	if cells.size() > MAX_CELLS or fresh.size() > MAX_CHUNKS:
		if not _overflow or full:
			_clear_meshes()
		_overflow = true
		_update_materials(grid)
		set_meta("terrain_budget_fallback", true)
		return
	if _overflow:
		grid.mesh_library = library(palette)
		_overflow = false
		remove_meta("terrain_budget_fallback")
	if full:
		# Removes copies restored by PackedScene/duplicate as well.
		_clear_meshes()
		for key in fresh:
			_dirty[key] = true
	else:
		# Direct bulk writes (heightmap, Luau, Generate and Undo/Redo)
		# can happen without individual brush notifications.
		for key in fresh:
			var next: Dictionary = fresh[key]
			var old: Dictionary = _buckets.get(key, {})
			if old == next:
				# Preserve canonical face order for later visual-only reuploads.
				fresh[key] = old
				continue
			for p in next:
				if next[p] != old.get(p, -1):
					_touch(p)
			for p in old:
				if not next.has(p):
					_touch(p)
		for key in _buckets:
			if not fresh.has(key):
				for p in _buckets[key]:
					_touch(p)
	_buckets = fresh
	if not _buckets.is_empty() or _grass != null or _ground != null:
		_update_materials(grid)
	_flush()


func _clear_meshes() -> void:
	end_draw_collision()
	_buckets.clear()
	_dirty.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


# Keep the inexpensive shader on mobile and web. The desktop-only
# micro-texture is removed at preprocessing time in the fallback.
static func _ground_shader(desktop: bool, mobile: bool, web: bool) -> Shader:
	return DetailGroundShader if desktop and not mobile and not web else GroundShader


func _update_materials(grid: GridMap) -> void:
	var props: Variant = grid.get_parent().get_meta("roblox_properties", {})
	if not props is Dictionary:
		props = {}
	var display := Shades.resolve(props,_palette)
	if _overflow:
		grid.mesh_library = library(display,_width,props)
		_display = display
		return
	Shades.refresh(self,grid,_buckets,_dirty,_display,display,_key)
	_display = display
	if _ground == null:
		_ground = ShaderMaterial.new()
		var desktop := OS.has_feature("windows") or OS.has_feature("linux") or OS.has_feature("macos")
		_ground.shader = _ground_shader(desktop, OS.has_feature("mobile"), OS.has_feature("web"))
		_water = ShaderMaterial.new()
		_water.shader = WaterShader
	var water := Palette.water_values(props)
	_water.set_shader_parameter("water_color", water.WaterColor)
	_water.set_shader_parameter("transparency", water.WaterTransparency)
	_water.set_shader_parameter("reflectance", water.WaterReflectance)
	# Keep a monotonic response across the whole 0..1 range. Compensate for
	# voxel width without letting waves tear through the surrounding bank.
	var amount: float = water.WaterWaveSize
	var height := lerpf(0.0, minf(0.075, _width * 0.075), minf(amount / 0.15, 1.0))
	height += maxf(0.0, (amount - 0.15) / 0.85) * (minf(0.5, _width * 0.17) - height)
	_water.set_shader_parameter("wave_height", height)
	_water.set_shader_parameter("wave_speed", float(water.WaterWaveSpeed) * 0.1)
	if _grass != null or Grass.opted_in(props):
		if _grass == null: _grass = Grass.new()
		_grass.configure(self,grid,props)
		_grass.update_tint(display[0].color,_palette[0].color)
		if not _grass._active: _grass = null


# Coalesce many interpolated stamps into one update per frame; mouse-up,
# Undo and runtime bulk edits call sync synchronously to flush the last stamp.
func painted(cell: Vector3i, id: int) -> void:
	if _overflow:
		return
	var key := _key(cell)
	if id < 0:
		if _buckets.has(key):
			_buckets[key].erase(cell)
			if _buckets[key].is_empty():
				_buckets.erase(key)
	else:
		if not _buckets.has(key):
			_buckets[key] = {}
		_buckets[key][cell] = id
	_touch(cell)
	if not _pending:
		_pending = true
		_flush.call_deferred()


func begin_draw_collision() -> void:
	if _overflow:
		return
	_draw_collision_active = true


func end_draw_collision() -> void:
	_draw_collision_active = false
	for label in _draw_originals:
		var original: Node3D = _draw_originals[label]
		if is_instance_valid(original):
			remove_child(original)
			original.queue_free()
		var latest := get_node_or_null(NodePath(label))
		if latest != null:
			for child in latest.get_children():
				if child is CollisionObject3D and child.has_meta("_draw_collision_layer"):
					child.collision_layer = int(child.get_meta("_draw_collision_layer"))
					child.remove_meta("_draw_collision_layer")
	_draw_originals.clear()
	_retained_draw_chunks = 0


func _hold_draw_collision(label: String, previous: Node3D, replacement: Node3D) -> Node3D:
	if not _draw_collision_active:
		return previous
	if previous == null and replacement == null:
		# A redraw invalidates the halo even where no surface exists.
		# There is no collision to retain, suppress or restore for a void.
		return null
	if not _draw_originals.has(label):
		# Keep the cap on real, retained collision chunks, not on names
		# of empty neighbours or newly drawn chunks (only a null marker).
		if (previous != null and _retained_draw_chunks >= 64) or _draw_originals.size() >= MAX_CHUNKS + 64:
			end_draw_collision()
			return previous
		_draw_originals[label] = previous
		if previous != null:
			_retained_draw_chunks += 1
			previous.name = "_DrawAim_" + label
			previous.hide()
			for child in previous.get_children():
				if not child is CollisionObject3D:
					previous.remove_child(child)
					child.queue_free()
			previous = null
	if replacement != null:
		for child in replacement.get_children():
			if child is CollisionObject3D:
				child.set_meta("_draw_collision_layer",child.collision_layer)
				child.collision_layer = 0
	return previous


func _flush() -> void:
	_pending = false
	var grid := get_parent() as GridMap
	if _dirty.is_empty() or grid == null or grid.is_queued_for_deletion() or _overflow:
		return
	if _buckets.size() > MAX_CHUNKS:
		_reconcile(grid, _palette, _solid_layer)
		return
	if _ground == null:
		_update_materials(grid)
	for key: Vector3i in _dirty:
		var label := "Chunk_%d_%d_%d" % [key.x, key.y, key.z]
		var previous := get_node_or_null(NodePath(label))
		var replacement: Node3D
		if _buckets.has(key):
			replacement = _build_chunk(grid, _buckets[key])
		previous = _hold_draw_collision(label, previous, replacement)
		if previous != null:
			remove_child(previous)
			previous.queue_free()
		if replacement != null:
			replacement.name = label
			add_child(replacement)
	_dirty.clear()


func _build_chunk(grid: GridMap, cells: Dictionary) -> Node3D:
	var chunk := Node3D.new()
	chunk.set_meta("bobux_runtime_generated", true)
	var land := Net.new().build(grid, cells, _display, false, _ground)
	if land != null:
		var body := StaticBody3D.new()
		body.collision_layer = _solid_layer
		body.collision_mask = 0
		body.set_meta("bobux_terrain_surface", true)
		body.set_meta("bobux_runtime_generated", true)
		chunk.add_child(body)
		var shape := CollisionShape3D.new()
		shape.shape = land.create_trimesh_shape()
		shape.set_meta("bobux_runtime_generated", true)
		body.add_child(shape)
		var rock := MeshInstance3D.new()
		rock.mesh = land
		rock.set_meta("bobux_runtime_generated", true)
		chunk.add_child(rock)
		if _grass != null:
			_grass.add_to(chunk,shape.shape as ConcavePolygonShape3D,grid)
	var wet := {}
	for p in cells:
		if int(cells[p]) == Net.WATER:
			wet[p] = true
	if not wet.is_empty():
		var water := Net.new().build(grid, cells, _palette, true, _water)
		if water != null:
			var liquid := MeshInstance3D.new()
			liquid.mesh = water
			liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			liquid.set_meta("bobux_runtime_generated", true)
			chunk.add_child(liquid)
		_add_water_contacts(chunk, wet)
	if chunk.get_child_count() == 0:
		chunk.free()
		return null
	return chunk


# Query-only, never a solid floor. The player's existing swimming probe sees
# the roblox_water group. Greedy boxes keep full 8x8x8 pools at one volume.
func _add_water_contacts(chunk: Node3D, wet: Dictionary) -> void:
	var volume := Area3D.new()
	volume.add_to_group("roblox_water", true)
	volume.set_meta("bobux_runtime_generated", true)
	volume.collision_layer = WATER_LAYER
	volume.collision_mask = 0
	volume.monitoring = false
	chunk.add_child(volume)
	var order := wet.keys()
	order.sort()
	for p: Vector3i in order:
		if not wet.has(p):
			continue
		var extent := Vector3i.ONE
		for axis in [0, 2, 1]:
			var step := Vector3i.ZERO
			step[axis] = 1
			var cross_section := extent
			cross_section[axis] = 1
			while _full(wet, p + step * extent[axis], cross_section):
				extent[axis] += 1
		for x in extent.x:
			for y in extent.y:
				for z in extent.z:
					wet.erase(p + Vector3i(x,y,z))
		var box := BoxShape3D.new()
		box.size = Vector3(extent) * _width
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = (Vector3(p) + Vector3(extent) * 0.5) * _width
		shape.set_meta("bobux_runtime_generated", true)
		volume.add_child(shape)


static func _full(wet: Dictionary, p: Vector3i, extent: Vector3i) -> bool:
	for x in extent.x:
		for y in extent.y:
			for z in extent.z:
				if not wet.has(p + Vector3i(x,y,z)):
					return false
	return true
