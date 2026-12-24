@tool
extends RefCounted
## Height-changing brushes use a temporary sampler. All actual writes still
## go through the editor, so one drag, cancellation, meshing and Undo remain
## a single transaction. Do not sample a whole +/-64-column for each stamp:
## the brush should never erode a distant ceiling, or create floating sheets.
const WATER := preload("res://addons/roblox_runtime/terrain_surface_net.gd").WATER
const EMPTY := -2147483647
var _editor
var _grid: GridMap
var _shape := 0
var _size := 0.0
var _height := 0.0
var _strength := 1.0
var _skip_water := false
var _pivot := 0


func _init(editor) -> void:
	_editor = editor
	_grid = editor._grid
	_skip_water = editor._ignore_liquid()
	if is_instance_valid(editor._brush_shape):
		_shape = editor._brush_shape.selected
	if is_instance_valid(editor._guide):
		_strength = editor._guide.strength.value
		_pivot = editor._guide.pivot.selected


func apply(mode: String, center: Vector3i, radius: int, height: int, kind: int) -> int:
	_size = _editor._radius_spin.value if is_instance_valid(_editor._radius_spin) else float(radius)
	_height = _size * 2.0 if _shape == 0 else float(height)
	if mode == "flatten":
		return _flatten(center, radius)
	if mode == "smooth":
		return _smooth(center, radius)
	return _sculpt(center, radius, kind, mode == "erode")


func _inside(x: float, z: float) -> bool:
	if _shape == 1:
		return maxf(absf(x), absf(z)) <= _size
	return x*x + z*z <= maxf(0.751, (_size + 0.2) ** 2)


func _present(id: int) -> bool:
	return id >= 0 and (not _skip_water or id != WATER)


func _surface(x: int, z: int, lo: int, hi: int) -> int:
	# A solid column extending past the brush is not a local top.
	# Sample from the top down to avoid opening cavities from below.
	if _present(_grid.get_cell_item(Vector3i(x,hi+1,z))):
		return EMPTY
	for y in range(hi, lo-1, -1):
		if _present(_grid.get_cell_item(Vector3i(x,y,z))):
			return y
	return EMPTY


func _flatten(center: Vector3i, radius: int) -> int:
	var offset: Vector3 = _editor._offset
	# The world-space plane corresponds to the top of a voxel, not its
	# center. Keep it pinned during a drag regardless of hills or edit depth.
	var level := roundi(float(center.y) + offset.y + 0.5) - 1
	var mode := 2
	if is_instance_valid(_editor._guide):
		mode = _editor._guide.flatten_mode.selected
		if _editor._guide.flatten_plane.selected == 1:
			level = _editor._guide._fixed_level()
	if _editor._stroke_active:
		if _editor._flatten_target == null:
			_editor._flatten_target = level
		level = int(_editor._flatten_target)
	var changed := 0
	for x in range(-radius, radius+1):
		for z in range(-radius, radius+1):
			var dx := float(x) - offset.x
			var dz := float(z) - offset.z
			if not _inside(dx, dz):
				continue
			# A low-strength drag must not converge to full strength merely
			# because mouse events were sampled more densely on a fast PC.
			var column := Vector2i(center.x+x, center.z+z)
			if _editor._stroke_active and _editor._weights.has(column):
				continue
			var reach := 0.5 * _height
			if _shape == 0:
				reach = sqrt(maxf(0.0, (_size + 0.2)**2 - dx*dx - dz*dz))
			var shift := 0.0 if _pivot == 0 else (0.5 if _pivot == 1 else -0.5) * _height
			var high := level + floori(shift + reach + 0.5)
			var low := level + ceili(shift - reach - 0.5)
			var y := _surface(column.x, column.y, low, high)
			if y == EMPTY or y == level:
				continue
			if (y > level and mode == 1) or (y < level and mode == 0):
				continue
			var steps := clampi(ceili(absf(float(level-y))*_strength - 0.00001), 1, absi(level-y))
			var top := Vector3i(column.x, y, column.y)
			var kind := _grid.get_cell_item(top)
			if _editor._stroke_active: _editor._weights[column] = true
			if y > level:
				for i in steps:
					var pos := top + Vector3i.DOWN * i
					# Leave unrelated material below a gap alone.
					if not _present(_grid.get_cell_item(pos)): break
					_editor._set_stamp_cell(pos, -1)
					changed += 1
			else:
				for i in steps:
					var pos := top + Vector3i.UP * (i+1)
					# In particular, never replace ignored water.
					if _grid.get_cell_item(pos) != -1: break
					_editor._set_stamp_cell(pos, kind)
					changed += 1
	return changed


func _sample(center: Vector3i, x: int, z: int) -> bool:
	if _strength >= 1.0 or (x == 0 and z == 0):
		return true
	var key := Vector2i(center.x+x, center.z+z)
	var falloff := clampf(1.0 - float(x*x + z*z) / ((_size + 0.5) ** 2), 0.0, 1.0)
	var pressure := float(_editor._weights.get(key, 0.0)) + _strength * falloff
	_editor._weights[key] = pressure - 1.0 if pressure >= 0.5 else pressure
	return pressure >= 0.5


func _sculpt(center: Vector3i, radius: int, kind: int, erode: bool) -> int:
	var changed := 0
	var reach := ceili(_height * 0.5)
	for x in range(-radius, radius+1):
		for z in range(-radius, radius+1):
			if not _inside(x, z) or not _sample(center, x, z):
				continue
			var y := _surface(center.x+x, center.z+z, center.y-reach, center.y+reach)
			if y == EMPTY:
				continue
			var cell := Vector3i(center.x+x, y, center.z+z)
			if erode:
				_editor._set_stamp_cell(cell, -1)
				changed += 1
			elif _grid.get_cell_item(cell + Vector3i.UP) == -1:
				_editor._set_stamp_cell(cell + Vector3i.UP, kind)
				changed += 1
	return changed


func _smooth(center: Vector3i, radius: int) -> int:
	# Freeze the neighborhood before applying any writes. Neighbors can
	# supply context outside the brush but only reached columns may change.
	var heights := {}
	var reach := ceili(_height * 0.5)
	var context := maxi(reach + 1, 4)
	for x in range(-radius-1, radius+2):
		for z in range(-radius-1, radius+2):
			var y := _surface(center.x+x, center.z+z, center.y-context, center.y+context)
			if y != EMPTY:
				heights[Vector2i(x,z)] = y
	var changed := 0
	for key in heights:
		var pos: Vector2i = key
		var level: int = heights[pos]
		if absi(level - center.y) > reach or not _inside(pos.x, pos.y) or not _sample(center, pos.x, pos.y):
			continue
		var total := 0
		var samples := 0
		for delta in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = pos + delta
			if heights.has(neighbor):
				total += int(heights[neighbor])
				samples += 1
		if samples < 2: continue
		var target := roundi(float(total) / float(samples))
		var cell := Vector3i(center.x + pos.x, level, center.z + pos.y)
		if target > level and _grid.get_cell_item(cell + Vector3i.UP) == -1:
			_editor._set_stamp_cell(cell + Vector3i.UP, _grid.get_cell_item(cell))
			changed += 1
		elif target < level:
			_editor._set_stamp_cell(cell, -1)
			changed += 1
	return changed
