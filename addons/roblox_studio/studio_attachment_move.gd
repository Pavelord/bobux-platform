extends RefCounted
## One Move gesture for an editor-created point on a Part. Preview only the
## node's local translation. Publish the typed CFrame once, on release.
const Fields := preload("res://addons/roblox_studio/studio_attachment_properties.gd")
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Frames := preload("res://scripts/player/humanoid/character_frame.gd")

var _edit: Dictionary
var _selection: WeakRef
var _head: Dictionary
var _manifest: Dictionary
var _row := -1
var _frame: Transform3D
var _last: Transform3D
var _delta := Vector3.ZERO


static func eligible(host: Node, node: Node) -> bool:
	if not node is Node3D or node.get_meta("roblox_class", "") != "Attachment" or node.get_class() != "Node3D": return false
	if host.has_meta("_rbxl_staging_document") or not is_instance_valid(host.placement_parent): return false
	if host.current_editor_tool != "move" or host.current_transform_mode != "move" or host.current_shape != "Select": return false
	if host.is_restoring_history or host._is_studio_editing_locked(false) or host.explorer_selection_pending or host.undo_history.is_empty(): return false
	if node.top_level or node.is_queued_for_deletion() or not node.is_visible_in_tree() or node.has_meta("CFrame"): return false
	var part := node.get_parent() as MeshInstance3D
	if part == null or part.mesh == null or part.is_queued_for_deletion() or not host.placement_parent.is_ancestor_of(part): return false
	if part.get_meta("roblox_class", "") != "Part" or not part.is_in_group("studio_parts"): return false
	if not Fields._unlocked(node) or not Fields._unlocked(part): return false
	if not Frames.frame_error(part.global_transform).is_empty() or part.global_basis.determinant() <= 0.0: return false
	if not Frames.frame_error(node.global_transform).is_empty(): return false
	var raw: Variant = node.get_meta("roblox_properties", {}).get("CFrame")
	if not raw is Dictionary or raw.get(Codec.MARKER) != "CFrame": return false
	var frame: Variant = Codec.decode(raw)
	return frame is Transform3D and Frames.frame_error(frame).is_empty() and frame.basis.determinant() > 0.0 \
		and frame.basis.is_equal_approx(frame.basis.orthonormalized())


func capture(host: Node, node: Node3D) -> bool:
	if not eligible(host, node) or host.editor_selection.get_nodes() != [node]: return false
	# StudioSelection.replace creates a fresh WeakRef even on reselect.
	if host.editor_selection._nodes.size() != 1: return false
	_selection = host.editor_selection._nodes[0]
	var part := node.get_parent() as MeshInstance3D
	var reader: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	var unit: float = reader._stud_scale()
	if not is_finite(unit) or unit <= 0.0 or unit != host._get_workspace_stud_scale(): return false
	if not node.global_transform.is_equal_approx(reader._attachment_world_pose()): return false
	var prior := Fields._capture(node)
	if prior.is_empty(): return false
	_edit = {"target": weakref(node), "holder": weakref(part), "ref": str(node.get_meta("roblox_ref", "")),
		"parent_ref": str(part.get_meta("roblox_ref", "")), "base": part.global_transform,
		"unit": unit, "attachment_before": prior}
	if _edit.ref.is_empty() or _edit.parent_ref.is_empty(): return false
	_manifest = host.current_roblox_place_manifest
	var rows: Variant = _manifest.get("instances")
	if not rows is Array or rows.is_read_only() or not Fields._mutable(_manifest): return false
	_row = Fields._cache_index(rows, _edit)
	if _row < 0 or rows[_row].properties.get("CFrame") != prior.prop: return false
	_head = host.undo_history.back()
	_frame = reader._attachment_local_frame()
	_last = node.transform
	return true


func _current(host: Node, node: Node3D, part: MeshInstance3D) -> bool:
	if not is_instance_valid(node) or not is_instance_valid(part) or node.get_parent() != part: return false
	if node.transform != _last or part.global_transform != _edit.base or not eligible(host, node): return false
	if host.editor_selection._nodes.size() != 1 or not is_same(host.editor_selection._nodes[0], _selection): return false
	if host.editor_selection.get_nodes() != [node] or not is_same(host.undo_history.back(), _head): return false
	if node.get_meta("roblox_ref", "") != _edit.ref or part.get_meta("roblox_ref", "") != _edit.parent_ref: return false
	if not is_same(host.current_roblox_place_manifest, _manifest) or not _manifest.get("instances") is Array: return false
	var rows: Array = _manifest.instances
	if _row >= rows.size() or not rows[_row] is Dictionary or not rows[_row].get("properties") is Dictionary: return false
	if rows[_row].get("ref") != _edit.ref or rows[_row].get("parent_ref") != _edit.parent_ref: return false
	return rows[_row].properties.get("CFrame") == _edit.attachment_before.prop \
		and node.get_meta("roblox_properties", {}).get("CFrame") == _edit.attachment_before.prop \
		and host.get_node("/root/LuaScriptEngine").BobuxInstance.stud_scale_for(node) == _edit.unit


func preview(host: Node, delta: Vector3) -> bool:
	var node := _edit.target.get_ref() as Node3D
	var part := _edit.holder.get_ref() as MeshInstance3D
	if not delta.is_finite() or not _current(host, node, part): return false
	var pose: Transform3D = _edit.attachment_before.pose
	pose.origin += part.global_basis.inverse() * delta
	if not pose.origin.is_finite(): return false
	_delta = delta
	_last = pose
	node.transform = pose
	return true


# A changed physical pose is already protected in finish(). If only the
# recorded frame changed, use it solely when node, authoring cache and scale
# still agree. Otherwise just remove this gesture's own local displacement.
func _without_preview(host: Node, node: Node3D, part: MeshInstance3D) -> Transform3D:
	var before: Transform3D = _edit.attachment_before.pose
	var props: Variant = node.get_meta("roblox_properties", {})
	if not props is Dictionary or props.get("CFrame") == _edit.attachment_before.prop: return before
	if not eligible(host, node) or part.global_transform != _edit.base: return before
	if node.get_meta("roblox_ref", "") != _edit.ref or part.get_meta("roblox_ref", "") != _edit.parent_ref: return before
	var rows: Variant = host.current_roblox_place_manifest.get("instances")
	if not rows is Array: return before
	var index := Fields._cache_index(rows, _edit)
	if index < 0 or rows[index].properties.get("CFrame") != props.CFrame: return before
	var api: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	if api._stud_scale() != _edit.unit: return before
	var saved: Transform3D = part.global_transform.affine_inverse() * api._attachment_world_pose()
	return saved if Frames.frame_error(saved).is_empty() else before


func finish(host: Node, commit: bool) -> void:
	var node := _edit.target.get_ref() as Node3D
	var part := _edit.holder.get_ref() as MeshInstance3D
	# Don't restore over a reparent or someone else's transform.
	if not is_instance_valid(node) or not is_instance_valid(part) or node.get_parent() != part or node.transform != _last: return
	if node.is_queued_for_deletion() or part.is_queued_for_deletion(): return
	var accept := commit and not _delta.is_zero_approx() and _current(host, node, part)
	if node.transform != _edit.attachment_before.pose: node.transform = _without_preview(host, node, part)
	if not accept: return
	var reader: Variant = host.get_node("/root/LuaScriptEngine").BobuxInstance.new(node)
	# Geometry uses the full inverse above. Roblox offsets use only the Part's
	# rotation, then the existing Z mirror and workspace units, not Part.Size.
	var frame := _frame
	frame.origin += reader._godot_velocity_to_roblox(part.global_basis.orthonormalized().transposed() * _delta)
	var magnitude := frame.origin.abs()
	if not frame.origin.is_finite() or magnitude[magnitude.max_axis_index()] > 10000.0 or frame.origin == _frame.origin: return
	Fields.commit_frame(host, _edit, "Position", frame, part, reader)
