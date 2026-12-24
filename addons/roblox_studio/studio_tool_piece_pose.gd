@tool
extends RefCounted
## Authored Tool piece transforms are local, never Workspace collision edits.
const History = preload("res://addons/roblox_studio/studio_gui_history.gd")
const Geometry = preload("res://addons/roblox_studio/studio_part_geometry.gd")
const MIRROR := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
const CLASSES := ["Part", "MeshPart", "WedgePart", "CornerWedgePart"]

static func eligible(host: Node, piece: Node) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(piece) or not piece is MeshInstance3D:
		return false
	if not is_instance_valid(host.data_model) or not host.is_ancestor_of(piece) or piece.is_queued_for_deletion() or (piece as Node3D).top_level:
		return false
	if piece.get_meta("roblox_class", "") not in CLASSES: return false
	var tool := piece.get_parent()
	return is_instance_valid(tool) and tool.get_meta("roblox_class", "") == "Tool" and tool.get_parent() == host.data_model.get_service("StarterPack")

static func _valid_pose(frame: Transform3D) -> bool:
	if not frame.is_finite(): return false
	var a := frame.basis.x.normalized()
	var b := frame.basis.y.normalized()
	var c := frame.basis.z.normalized()
	return (absf(a.dot(b)) < 0.0001 and absf(a.dot(c)) < 0.0001 and absf(b.dot(c)) < 0.0001
		and a.cross(b).dot(c) > 0.999)

static func build(panel: RefCounted, section: VBoxContainer, piece: MeshInstance3D) -> void:
	var host: Node = panel._studio
	if not _valid_pose(piece.transform):
		panel._string_row(section, "Local Transform", "Unsupported scaled or sheared frame", Callable())
		return
	var scale: float = host._get_workspace_stud_scale()
	if not is_finite(scale) or scale <= 0.0: return
	var rotation := (MIRROR * piece.basis.orthonormalized() * MIRROR).get_euler(EULER_ORDER_YXZ) * (180.0 / PI)
	panel._vec3_row(section, "Local Position", (MIRROR * piece.position) / scale, 0.1, -100000, 100000, _commit.bind(host, piece, false))
	panel._vec3_row(section, "Local Orientation", rotation, 1.0, -360, 360, _commit.bind(host, piece, true))

static func _commit(value: Vector3, host: Node, piece: MeshInstance3D, rotation: bool) -> void:
	if not eligible(host, piece) or host.studio_playtest_active or host.is_restoring_history or host._is_studio_property_editing_locked():
		return
	if host.editor_selection.get_nodes() != [piece] or not value.is_finite(): return
	var before := piece.transform
	if not _valid_pose(before): return
	var scale: float = host._get_workspace_stud_scale()
	if not is_finite(scale) or scale <= 0.0: return
	var after := before
	if rotation:
		if absf(value[value.abs().max_axis_index()]) > 360.0: return
		after.basis = Geometry.rotation(value).scaled_local(before.basis.get_scale())
	else:
		if absf(value[value.abs().max_axis_index()]) > 100000.0: return
		after.origin = MIRROR * value * scale
	if not _valid_pose(after) or before.is_equal_approx(after): return
	var tool := piece.get_parent()
	var change := {"tool_piece_pose_before": before, "after": after, "target": weakref(piece),
		"tool": weakref(tool), "model": weakref(host.data_model),
		"ref": host.data_model._ensure_node_ref(piece)}
	piece.transform = after
	History.append(host, {"label": "Edit Tool Piece Local Orientation" if rotation else "Edit Tool Piece Local Position", "property_edit": [change]})

static func apply(host: Node, change: Dictionary, direction: String) -> bool:
	if direction not in ["before", "after"] or host.studio_playtest_active or host._is_studio_editing_locked(false): return false
	if not change.get("target") is WeakRef or not change.get("tool") is WeakRef or not change.get("model") is WeakRef: return false
	if change.model.get_ref() != host.data_model: return false
	var piece := change.target.get_ref() as MeshInstance3D
	if not eligible(host, piece) or piece.get_parent() != change.tool.get_ref() or piece.get_meta("roblox_ref", "") != change.get("ref", ""): return false
	var before: Variant = change.get("tool_piece_pose_before")
	var after: Variant = change.get("after")
	if not before is Transform3D or not after is Transform3D or not _valid_pose(before) or not _valid_pose(after): return false
	if not piece.transform.is_equal_approx(after if direction == "before" else before): return false
	piece.transform = before if direction == "before" else after
	if host.editor_selection.get_nodes() == [piece]:
		host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
