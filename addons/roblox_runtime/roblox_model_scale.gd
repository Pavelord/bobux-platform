extends RefCounted

## Model.ScaleTo changes descendant geometry, not the Godot parent scale:
## otherwise parenting a new part or scaling a nested model applies it twice.
const Dimensions := preload("res://addons/roblox_runtime/roblox_part_dimensions.gd")
const Spatial := preload("res://addons/roblox_runtime/roblox_spatial_query.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const CACHE := &"_bobux_model_scale_history"
const PIVOT := &"bobux_local_model_pivot"

class History extends RefCounted:
	# IDs and value types only: never retain destroyed nodes or cloned proxies.
	var rows: Dictionary = {}
	var pivot: Vector3
	var applied_pivot: Vector3

static func factor(model: Node) -> float:
	var properties: Dictionary = model.get_meta("roblox_properties", {})
	var value: Variant = model.get_meta("ModelScale", properties.get("Scale", properties.get("ScaleFactor", 1.0)))
	if (value is float or value is int) and is_finite(value) and value > 0:
		return float(value)
	return 1.0

# Retain the exact source, not a repeatedly rounded previous result. A new
# part or a script edit rebases just the affected property at the live scale.
static func _vector(row: Dictionary, key: String, current: Vector3, previous: float, target: float, center := Vector3.ZERO) -> Vector3:
	var saved: Dictionary = row.get(key, {})
	if saved.is_empty() or saved.applied != current or saved.center != center:
		saved = {"source": current, "factor": previous, "center": center}
	var result: Vector3 = saved.source
	if target != saved.factor:
		result = center + (result - center) * (target / saved.factor)
	saved.applied = result
	row[key] = saved
	return result

static func _size(row: Dictionary, size: Vector3, basis: Basis, previous: float, target: float) -> Vector3:
	var saved: Dictionary = row.get("size_data", {})
	if saved.is_empty() or saved.applied != size or saved.applied_basis != basis:
		saved = {"source": size, "basis": basis, "factor": previous}
	var result: Vector3 = saved.source
	for i in 3:
		result[i] = clampf(result[i] * target / saved.factor, 0.001, 2048.0)
	saved.applied = result
	row.size_data = saved
	return result

static func _frame_offset(record: Dictionary, key: String, frame: Transform3D, previous: float, target: float) -> bool:
	if frame.origin == Vector3.ZERO:
		record.row.erase(key)
		return true
	frame.origin = _vector(record.row, key, frame.origin, previous, target)
	if not frame.is_finite(): return false
	record.frames[key] = frame
	return true

static func resize(model: Variant, requested: Variant, wrap: Callable, pose_for: Callable, write_pose: Callable) -> String:
	if requested == null: return "Argument 1 missing or nil"
	if requested is String and requested.strip_edges().is_valid_float():
		requested = requested.to_float()
	if (requested is bool and requested) or (requested is String and requested.to_lower() == "nan"):
		return ""
	if not (requested is float or requested is int) or not is_finite(requested) or requested <= 0:
		return "Only positive non-zero scale values are allowed."
	var target := float(requested)
	var root: Node = model.node
	var previous := factor(root)
	if previous == target: return ""
	if not is_finite(target / previous) or not (Vector3.ONE * target).is_finite() or (Vector3.ONE * target).x <= 0.0:
		return "Invalid scale factor"
	var history: History = root.get_meta(CACHE, null) as History if root.has_meta(CACHE) else null
	var next := History.new()
	var pivot: Vector3 = model._roblox_point_to_godot(model.GetPivot().Position)
	next.pivot = history.pivot if history != null and history.applied_pivot == pivot else pivot
	var plan: Array[Dictionary] = []
	var pending: Array[Node] = [root]
	# Snapshot parents and children before moving any of them. A malformed
	# descendant or non-finite target must not leave the model half scaled.
	while not pending.is_empty():
		var item: Node = pending.pop_back()
		if item.is_queued_for_deletion(): continue
		pending.append_array(item.get_children())
		if item == root: continue
		var kind := str(item.get_meta("roblox_class", ""))
		var part := item is MeshInstance3D and Spatial.is_part(item)
		if not part and kind not in ["Model", "Attachment", "Motor6D", "Motor", "Weld", "ManualWeld", "Snap"]: continue
		var proxy: Variant = wrap.call(item)
		var id := item.get_instance_id()
		var row: Dictionary = history.rows.get(id, {}).duplicate(true) if history != null else {}
		var record := {"proxy": proxy, "kind": kind, "row": row, "frames": {}, "events": []}
		if part:
			var pose: Transform3D = pose_for.call(item)
			var units: float = proxy._stud_scale()
			var size := Dimensions.read(item, units)
			if not size.is_finite() or size.x <= 0 or size.y <= 0 or size.z <= 0: return "Invalid BasePart size"
			var scaled := _size(row, size, pose.basis, previous, target)
			var point := _vector(row, "origin", pose.origin, previous, target, next.pivot)
			if point != pose.origin: record.events.append("CFrame")
			if scaled != size: record.events.append("Size")
			pose.origin = point
			pose.basis = row.size_data.basis.scaled_local(scaled / row.size_data.source)
			if not pose.is_finite() or pose.basis.determinant() == 0.0: return "Invalid BasePart transform"
			record.pose = pose
			record.dimensions = scaled
			record.units = units
			if not _frame_offset(record, "PivotOffset", proxy._stored_cframe("PivotOffset").transform, previous, target):
				return "Invalid PivotOffset"
		elif kind == "Model":
			var child_scale := factor(item)
			if not row.has("sub") or row.sub.applied != child_scale:
				row.sub = {"source": child_scale, "factor": previous}
			row.sub.applied = row.sub.source * (target / row.sub.factor)
			if not is_finite(row.sub.applied) or row.sub.applied <= 0: return "Invalid nested Model scale"
			var explicit: Variant = proxy._explicit_model_pivot()
			if explicit != null and item is Node3D:
				var child_pivot: Transform3D = proxy._roblox_transform_to_godot(explicit.transform)
				child_pivot.origin = _vector(row, "origin", child_pivot.origin, previous, target, next.pivot)
				if not child_pivot.is_finite(): return "Invalid nested WorldPivot"
				record.pivot = child_pivot
				record.events.append("WorldPivot")
		elif kind == "Attachment":
			if not _frame_offset(record, "CFrame", proxy._attachment_local_frame(), previous, target):
				return "Invalid Attachment frame"
		else:
			for key in ["C0", "C1"]:
				if not _frame_offset(record, key, proxy._stored_cframe(key).transform, previous, target):
					return "Invalid joint offset"
		next.rows[id] = row
		plan.append(record)

	model._detach_render_batches()
	root.set_meta("ModelScale", target)
	for record in plan:
		var item: Node = record.proxy.node
		if record.has("pose"):
			write_pose.call(item, record.pose)
			Dimensions.remember(item, record.dimensions, record.units)
			var actual: Transform3D = pose_for.call(item)
			record.row.origin.applied = actual.origin
			record.row.size_data.applied_basis = actual.basis
		elif record.kind == "Model":
			item.set_meta("ModelScale", record.row.sub.applied)
			if record.has("pivot"):
				var actual: Transform3D = pose_for.call(item)
				item.set_meta(PIVOT, actual.affine_inverse() * record.pivot)
				record.row.origin.applied = record.proxy._roblox_point_to_godot(record.proxy._explicit_model_pivot().Position)
		if not record.frames.is_empty():
			var props: Dictionary = item.get_meta("roblox_properties", {}).duplicate(false)
			for key in record.frames:
				props[key] = Codec.encode(record.frames[key])
				if item.has_meta(key): item.remove_meta(key)
				record.events.append(key)
			item.set_meta("roblox_properties", props)
		if record.kind == "Attachment" and item is Node3D:
			write_pose.call(item, record.proxy._attachment_world_pose())
	next.applied_pivot = model._roblox_point_to_godot(model.GetPivot().Position)
	root.set_meta(CACHE, next)
	# Defer changed signals and collision refresh until the geometry is coherent.
	for record in plan:
		for key in record.events:
			if not is_instance_valid(record.proxy.node) or record.proxy.node.is_queued_for_deletion(): break
			record.proxy._notify_property_changed(key)
	return ""
