extends RefCounted
## Editor-authored Models only. An optional private field, NOT Roblox XML,
## NOT an absolute WorldPivot or a public attribute. Coordinates are local
## to the Godot node; hydration can run before parenting. Never parse objects.
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const FIELD := "BobuxLocalModelPivotV1"
const AUTHORED := &"bobux_studio_pivot_v1"
const LOCAL := &"bobux_local_model_pivot" # Existing ModelScaling.PIVOT.


static func valid(frame: Variant) -> bool:
	if not frame is Transform3D or not frame.is_finite(): return false
	for v: Vector3 in [frame.origin, frame.basis.x, frame.basis.y, frame.basis.z]:
		if v.abs()[v.abs().max_axis_index()] > 1e7: return false
	var det: float = frame.basis.determinant()
	return is_finite(det) and det > 1e-18


static func store(model: Node3D, properties: Dictionary) -> void:
	# Do not convert implicit models, live script-only pivots or unknown data.
	if properties.has(FIELD) or not model.has_meta(LOCAL): return
	var owner: Variant = model.get_meta(AUTHORED, false)
	if not owner is bool or not owner: return
	var frame: Variant = model.get_meta(LOCAL)
	if valid(frame): properties[FIELD] = Codec.encode(frame)


static func hydrate(model: Node3D, properties: Dictionary) -> void:
	# The installer owns a mutable copy of properties. Only consume a complete
	# typed record. Malformed or future fields survive the next save verbatim.
	if properties.is_read_only(): return
	var previous: Variant = model.get_meta(AUTHORED, false)
	if previous is bool and previous:
		model.remove_meta(AUTHORED)
		if model.has_meta(LOCAL): model.remove_meta(LOCAL)
	var raw: Variant = properties.get(FIELD)
	if not raw is Dictionary or not raw.get(Codec.MARKER) is String \
			or raw[Codec.MARKER] != "CFrame" or not Codec.valid_record(raw): return
	var frame: Variant = Codec.decode(raw)
	if not valid(frame): return
	properties.erase(FIELD)
	model.set_meta(LOCAL, frame)
	model.set_meta(AUTHORED, true)
