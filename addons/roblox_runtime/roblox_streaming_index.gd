extends RefCounted

const Queries = preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const CELL_SIZE := 64.0
const MAX_PART_CELLS := 256

var global_refs := {}
var _workspace_refs := {}
var _unit_by_ref := {}
var _members := {}
var _persistent := {}
var _cells := {}
var _oversize := {}
var _bounds := {}
var _assemblies_by_unit := {}
var _units_by_assembly := {}


static func settings(properties: Dictionary, stud_scale: float) -> Dictionary:
	if not properties.get("StreamingEnabled") is bool or not properties.StreamingEnabled or not is_finite(stud_scale) or stud_scale <= 0.0:
		return {}
	var minimum := clampf(_finite_number(properties.get("StreamingMinRadius"), 64.0), 1.0, 8192.0)
	var target := clampf(_finite_number(properties.get("StreamingTargetRadius"), 1024.0), minimum, 8192.0)
	return {
		"minimum": minimum * stud_scale,
		"target": target * stud_scale,
		"opportunistic": _enum_matches(properties.get("StreamOutBehavior", 0), "Opportunistic", 2),
	}


static func manifest_settings(manifest: Dictionary, stud_scale: float) -> Dictionary:
	for service in manifest.get("services", []) if manifest.get("services", []) is Array else []:
		if service is Dictionary and service.get("class") == "Workspace" and service.get("properties") is Dictionary:
			return settings(service.properties, stud_scale)
	return {}


static func _finite_number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback


static func _enum_matches(value: Variant, name_: String, number: int) -> bool:
	if value is int or value is float: return float(value) == float(number)
	if value is String or value is StringName:
		var label := str(value)
		return label.get_slice(".", label.count(".")) == name_
	return false


func record(ref: String, parent_ref: String, node: Node) -> void:
	if ref == "$Workspace":
		_workspace_refs[ref] = true
		global_refs[ref] = true
		return
	if not _workspace_refs.has(parent_ref):
		global_refs[ref] = true
		return
	_workspace_refs[ref] = true
	var unit: String = _unit_by_ref.get(parent_ref, "")
	var is_part := node is MeshInstance3D and Queries.is_part(node)
	var properties: Dictionary = node.get_meta("roblox_properties", {})
	var mode: Variant = node.get_meta("ModelStreamingMode", properties.get("ModelStreamingMode", 0))
	var persistent := _enum_matches(mode, "Persistent", 2)
	var grouped_model := str(node.get_meta("roblox_class", "")) == "Model" and (
		persistent or _enum_matches(mode, "Atomic", 1) or _enum_matches(mode, "PersistentPerPlayer", 3)
	)
	if unit.is_empty() and (is_part or grouped_model):
		unit = ref
	if unit.is_empty():
		global_refs[ref] = true
		return
	_unit_by_ref[ref] = unit
	if not _members.has(unit):
		_members[unit] = []
	_members[unit].append(ref)
	if grouped_model and persistent:
		_persistent[unit] = true
	if not is_part:
		return
	_record_part(ref, unit, node)


func _record_part(ref: String, unit: String, part: Node3D) -> void:
	var box := part.global_transform * Queries.bounds(part)
	if not box.is_finite():
		return
	_bounds[ref] = box
	var low := _cell_for(box.position)
	var high := _cell_for(box.end)
	var span := high - low + Vector2i.ONE
	if float(span.x) * span.y > MAX_PART_CELLS:
		_oversize[ref] = true
	else:
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not _cells.has(cell):
					_cells[cell] = []
				_cells[cell].append(ref)
	# Only a shared native assembly links separate stream units. A standalone
	# body belongs to this part and creates no spatial dependency.
	if not part.has_meta("_bobux_surface_assembly"):
		return
	var assembly := int(part.get_meta("_bobux_physics_body_instance_id", 0))
	if assembly > 0:
		if not _assemblies_by_unit.has(unit):
			_assemblies_by_unit[unit] = {}
		if not _units_by_assembly.has(assembly):
			_units_by_assembly[assembly] = {}
		_assemblies_by_unit[unit][assembly] = true
		_units_by_assembly[assembly][unit] = true


func select(center: Vector3, radius: float) -> Dictionary:
	var candidates := _oversize.duplicate()
	var offset := Vector3(radius, 0, radius)
	var low := _cell_for(center - offset)
	var high := _cell_for(center + offset)
	var span := high - low + Vector2i.ONE
	if float(span.x) * span.y > _cells.size():
		for cell: Vector2i in _cells:
			if cell.x >= low.x and cell.x <= high.x and cell.y >= low.y and cell.y <= high.y:
				for ref in _cells[cell]: candidates[ref] = true
	else:
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				for ref in _cells.get(Vector2i(x, z), []): candidates[ref] = true
	var units := _persistent.duplicate()
	var radius_squared := radius * radius
	for ref in candidates:
		var box: AABB = _bounds[ref]
		if center.distance_squared_to(center.clamp(box.position, box.end)) <= radius_squared:
			units[_unit_by_ref[ref]] = true
	var pending := units.keys()
	var checked_assemblies := {}
	while not pending.is_empty():
		var unit: String = pending.pop_back()
		for assembly in _assemblies_by_unit.get(unit, {}):
			if checked_assemblies.has(assembly): continue
			checked_assemblies[assembly] = true
			for linked in _units_by_assembly[assembly]:
				if not units.has(linked):
					units[linked] = true
					pending.append(linked)
	var refs := global_refs.duplicate()
	for unit in units:
		for ref in _members[unit]: refs[ref] = true
	return refs


static func _cell_for(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.z / CELL_SIZE))
