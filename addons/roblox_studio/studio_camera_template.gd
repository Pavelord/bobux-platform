extends RefCounted
## Called only while constructing a new built-in place. The importer supplies
## the exact direct Camera ref and CFrame, but the data-model setup can leave
## its dormant node at identity. Do not migrate saved places on File > Open.
static func initialize(workspace: Node, ref: String, frame: Dictionary, editor: Camera3D) -> void:
	if ref.is_empty() or not is_instance_valid(workspace) or not is_instance_valid(editor): return
	if workspace.get_meta("roblox_class", "") != "Workspace" or not workspace.is_inside_tree(): return
	var pose := editor.global_transform
	if not pose.is_finite() or not is_equal_approx(pose.basis.determinant(), 1.0): return
	var target: Camera3D
	for child in workspace.get_children():
		if child.get_meta("roblox_ref","") != ref: continue
		if target != null or not child is Camera3D or child.get_meta("roblox_class","") != "Camera": return
		target = child as Camera3D
	if target == null or target == editor or target.is_queued_for_deletion() or target.is_current(): return
	var props: Variant = target.get_meta("roblox_properties", {})
	var runtime: Variant = target.get_meta("runtime_object_data", {})
	if not props is Dictionary or props.get("CFrame") != frame or props.has("BobuxPosition") or props.has("BobuxRotation"): return
	if not runtime is Dictionary or runtime.get("roblox_ref","") != ref: return
	# Copy the double-reflected pose now. Only the actual editor viewport
	# then gets a further local Z inversion for its -Z viewing direction.
	target.global_transform = pose
