extends RefCounted

## Walkable surface projection for local Part worlds. One bounded horizontal
## slice, not a 3D terrain navmesh. Failure is explicit: never invent a straight
## route across an unsupported floor, through a solid wall or between worlds.
const Spatial := preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const Enums := preload("res://addons/roblox_runtime/enums/roblox_enum_namespace.gd")
const MAX_CELLS := 65536
const MAX_CANDIDATES := 4096
const MAX_FILL_CELLS := 2097152
const MAX_CEILING_TESTS := 131072
const MAX_OUTPUT := 4096
const MAX_DISTANCE := 3000.0
const EPS := 0.025
const STEP_HEIGHT := 0.55
const JUMP_HEIGHT := 3.25

var region: Rect2i
var origin: Vector2
var spacing: float
var start: Vector3
var finish: Vector3
var support_y := 0.0
var goal: Vector2i
var radius: float
var height: float
var jump: bool
var costs: Dictionary
var grid: AStarGrid2D
var heights := PackedFloat32Array()
var jumps: Array[Dictionary] = []
var areas: Array[Dictionary] = []
var route: Array[Vector2i] = []
var samples: Array = []
var sample_indices: Array[int] = []

func configure(a: Vector3, b: Vector3, options: Dictionary) -> bool:
	if a.distance_to(b) > MAX_DISTANCE or a.abs().max(b.abs()).length() > 10000000.0:
		return false
	start = a
	finish = b
	radius = options.AgentRadius
	height = options.AgentHeight
	jump = options.AgentCanJump
	costs = options.Costs
	origin = Vector2(a.x, a.z)
	var delta := Vector2(b.x, b.z) - origin
	var padding := clampf(12.0 + delta.length() * 0.3 + radius, 16.0, 64.0)
	spacing = clampf(radius * 0.5, 0.5, 2.0)
	# Keep surface construction and search bounded even for long diagonal paths.
	for _attempt in 6:
		var margin := ceili(padding / spacing)
		goal = Vector2i((delta / spacing).round())
		var low := goal.min(Vector2i.ZERO) - Vector2i.ONE * margin
		var high := goal.max(Vector2i.ZERO) + Vector2i.ONE * margin
		region = Rect2i(low, high - low + Vector2i.ONE)
		if region.get_area() <= MAX_CELLS: break
		spacing *= 2.0
	if region.get_area() > MAX_CELLS or spacing > radius * 2.0: return false
	return true

func _allocate_grid() -> void:
	grid = AStarGrid2D.new()
	grid.region = region
	grid.cell_size = Vector2.ONE * spacing
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()

func _release_grid() -> void:
	# A live Path retains its route, not a 65k-cell A* workspace or actors.
	grid = null
	areas.clear()
	jumps.clear()

func _rect(box: AABB, margin: float) -> Rect2i:
	var low := (Vector2(box.position.x, box.position.z) - origin - Vector2.ONE * margin) / spacing
	var high := (Vector2(box.end.x, box.end.z) - origin + Vector2.ONE * margin) / spacing
	var first := Vector2i(low.ceil()).max(region.position)
	var last := Vector2i(high.floor()).min(region.end - Vector2i.ONE)
	return Rect2i(first, (last - first + Vector2i.ONE).max(Vector2i.ZERO))

static func _has_xz(box: AABB, point: Vector3, margin: float = 0.0) -> bool:
	return point.x >= box.position.x - margin and point.x <= box.end.x + margin and point.z >= box.position.z - margin and point.z <= box.end.z + margin

func _floor(rows: Array[Dictionary], at: Vector3) -> float:
	var best := -INF
	for row in rows:
		var box: AABB = row.box
		if row.solid and box.end.y <= at.y + EPS and box.end.y >= at.y - maxf(height * 1.5, 8.0) and _has_xz(box, at):
			best = maxf(best, box.end.y)
	return best

func _material_cost(part: Node, props: Dictionary) -> float:
	if costs.is_empty(): return 1.0
	var material: Variant = part.get_meta("Material", props.get("Material", 256))
	if material is int or material is float:
		for pair in Enums.DEFINITIONS.Material:
			if pair[1] == material:
				material = pair[0]
				break
	return float(costs.get(str(material).trim_prefix("Enum.Material."), 1.0))

func _collect(world: RefCounted) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var low := origin + Vector2(region.position) * spacing
	var high := origin + Vector2(region.end) * spacing
	var from: Vector3 = world._roblox_point_to_godot(Vector3(low.x - radius, minf(start.y,finish.y) - maxf(8.0, height * 1.5), low.y - radius))
	var to: Vector3 = world._roblox_point_to_godot(Vector3(high.x + radius, maxf(start.y,finish.y) + height + JUMP_HEIGHT, high.y + radius))
	var query := AABB(from, Vector3.ZERO).expand(to)
	if not query.is_finite(): return rows
	var candidates := Spatial.candidates_in_bounds(world.node, query)
	if candidates.size() > MAX_CANDIDATES: return rows
	for item in candidates:
		var part := item as MeshInstance3D
		if not is_instance_valid(part) or not part.is_inside_tree() or not world.node.is_ancestor_of(part) or part.get_meta("bobux_character_part_proxy", false):
			continue
		var bounds: AABB = part.global_transform * Spatial.bounds(part)
		if not bounds.is_finite() or not query.intersects(bounds): continue
		var p: Vector3 = world._godot_point_to_roblox(bounds.position)
		var q: Vector3 = world._godot_point_to_roblox(bounds.end)
		var box := AABB(p, Vector3.ZERO).expand(q)
		if not box.is_finite() or box.size.length() > 10000000.0: continue
		var props: Dictionary = part.get_meta("roblox_properties", {})
		var solid := bool(part.get_meta("can_collide", props.get("CanCollide", true)))
		var label := ""
		for child in part.get_children():
			if child.is_queued_for_deletion() or child.get_meta("roblox_class", "") != "PathfindingModifier": continue
			var data: Dictionary = child.get_meta("roblox_properties", {})
			if child.get_meta("PassThrough", data.get("PassThrough", false)): solid = false
			label = str(child.get_meta("Label", data.get("Label", "")))
			break
		if not solid and label.is_empty(): continue
		var cost := float(costs.get(label, _material_cost(part, props))) if not label.is_empty() else _material_cost(part, props)
		rows.append({"box": box, "solid": solid, "label": label, "cost": cost})
	return rows

func refresh(world: RefCounted, initial: bool) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(world.node) or not world.node.is_inside_tree() or world.node.is_queued_for_deletion():
		return false
	var rows := _collect(world)
	if rows.is_empty(): return false
	if initial:
		support_y = _floor(rows, start)
		if not is_finite(support_y): return false
		var other := _floor(rows, finish)
		if not is_finite(other) or absf(other - support_y) > STEP_HEIGHT: return false
	grid.fill_solid_region(region, true)
	# Bound overlapping floors, obstacles and penalties, not only the outer rectangle.
	var fill_budget := MAX_FILL_CELLS
	var obstacles: Array[Rect2i] = []
	var weights: Array[Dictionary] = []
	for row in rows:
		var box: AABB = row.box
		var top := box.end.y - support_y
		var bottom := box.position.y - support_y
		if top < -STEP_HEIGHT or bottom > height + JUMP_HEIGHT: continue
		var floor_row: bool = row.solid and absf(top) <= STEP_HEIGHT
		var step: bool = row.solid and jump and top > STEP_HEIGHT and top <= JUMP_HEIGHT and bottom <= STEP_HEIGHT
		if floor_row:
			var surface := _rect(box, EPS)
			fill_budget -= surface.get_area()
			if fill_budget < 0: return false
			if surface.has_area(): grid.fill_solid_region(surface, false)
		elif row.solid and not step and bottom < height - EPS:
			# Pad by the swept body; do not allow corner cutting between grid cells.
			var wall := _rect(box, radius - EPS)
			fill_budget -= wall.get_area()
			if fill_budget < 0: return false
			if wall.has_area(): obstacles.append(wall)
			if initial and (_has_xz(box, start, radius - EPS) or _has_xz(box, finish, radius - EPS)): return false
		if bottom >= height - EPS: continue
		var cells := _rect(box, radius - EPS if not floor_row else EPS)
		if not cells.has_area(): continue
		var cost: float = row.cost
		if step:
			if jumps.size() >= 256: return false
			jumps.append({"cells": cells, "y": box.end.y})
			cost = maxf(cost, 1.5)
		if not row.label.is_empty():
			if areas.size() >= 256: return false
			areas.append({"cells": cells, "label": row.label})
		if cost != 1.0:
			fill_budget -= cells.get_area()
			if fill_budget < 0: return false
		if is_inf(cost): obstacles.append(cells)
		elif cost != 1.0: weights.append({"cells": cells, "cost": cost})
	for cells in obstacles: grid.fill_solid_region(cells, true)
	for zone in weights: grid.fill_weight_scale_region(zone.cells, zone.cost)
	# A low ceiling above a raised platform leaves less than AgentHeight.
	if not jumps.is_empty():
		var pair_budget := MAX_CEILING_TESTS
		for row in rows:
			var box: AABB = row.box
			if not row.solid or box.position.y < support_y + height - EPS: continue
			var ceiling := _rect(box, radius - EPS)
			pair_budget -= jumps.size()
			if pair_budget < 0: return false
			for step in jumps:
				if box.position.y >= step.y + height - EPS: continue
				var covered: Rect2i = step.cells.intersection(ceiling)
				fill_budget -= covered.get_area()
				if fill_budget < 0: return false
				if covered.has_area(): grid.fill_solid_region(covered, true)
	return true

func _support_height(cell: Vector2i) -> float:
	var y := support_y
	for step in jumps:
		if step.cells.has_point(cell): y = maxf(y, step.y)
	return y

func _location(i: int) -> Dictionary:
	var cell := route[i]
	var horizontal := origin + Vector2(cell) * spacing
	if i == route.size() - 1: horizontal = Vector2(finish.x, finish.z)
	var y := _support_height(cell)
	heights.append(y)
	var label := ""
	for area in areas:
		if area.cells.has_point(cell): label = area.label
	return {"position": Vector3(horizontal.x, y, horizontal.y), "label": label, "cell": i}

func build(world: RefCounted, interval: float, raw: bool) -> bool:
	_allocate_grid()
	var success := _build(world, interval, raw)
	_release_grid()
	return success

func _build(world: RefCounted, interval: float, raw: bool) -> bool:
	if not refresh(world, true) or grid.is_point_solid(Vector2i.ZERO) or grid.is_point_solid(goal): return false
	route = grid.get_id_path(Vector2i.ZERO, goal)
	if route.is_empty() or route.size() > MAX_OUTPUT: return false
	var turns: Array[Dictionary] = []
	for i in route.size():
		var current := _location(i)
		var last := turns.size() - 1
		if not raw and last >= 1 and route[i] - route[i-1] == route[i-1] - route[i-2] and turns[last].label == current.label and turns[last-1].label == current.label and turns[last].position.y == current.position.y and turns[last-1].position.y == current.position.y:
			turns[last] = current
		else:
			turns.append(current)
	if route.size() == 1 and start != finish:
		turns.insert(0, {"position": Vector3(start.x, support_y, start.z), "label": turns[0].label, "cell": 0})
	for i in turns.size():
		var p: Dictionary = turns[i-1] if i > 0 else turns[i]
		var q := turns[i]
		var rise: float = q.position.y - p.position.y
		var action := 1 if rise > STEP_HEIGHT else 0
		var count := 1 if raw or is_inf(interval) or action == 1 else maxi(1, ceili(p.position.distance_to(q.position) / interval))
		if count + samples.size() > MAX_OUTPUT: return false
		for j in range(1, count+1):
			var t := float(j) / count
			var position: Vector3 = p.position.lerp(q.position, t)
			var label: String = "Jump" if action else (q.label if j == count else p.label)
			samples.append([position, action, label])
			sample_indices.append(roundi(lerpf(p.cell, q.cell, t)))
	return true

func occlusion(world: RefCounted, first: int) -> int:
	if samples.is_empty(): return -1
	_allocate_grid()
	var index := _occluded(world, first)
	_release_grid()
	return index

func _occluded(world: RefCounted, first: int) -> int:
	if not refresh(world, false): return first + 1
	var index := first
	for i in range(sample_indices[first], route.size()):
		# A newly arrived low step needs a new Jump waypoint even if this
		# agent *could* clear it after replanning.
		var blocked := grid.is_point_solid(route[i]) or _support_height(route[i]) > heights[i] + STEP_HEIGHT
		if not blocked and i > sample_indices[first]:
			var a := route[i-1]
			var b := route[i]
			if a.x != b.x and a.y != b.y:
				blocked = grid.is_point_solid(Vector2i(a.x,b.y)) or grid.is_point_solid(Vector2i(b.x,a.y))
		if blocked:
			while index < samples.size()-1 and sample_indices[index] < i: index += 1
			return index + 1
	return -1
