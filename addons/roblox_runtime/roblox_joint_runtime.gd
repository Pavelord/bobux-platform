extends Node

const RIGID_CLASSES := ["Weld", "ManualWeld", "WeldConstraint", "Motor6D", "Motor", "Snap"]
const Exceptions = preload("res://addons/roblox_runtime/roblox_collision_exceptions.gd")

# Preserve Instance hierarchy; the Godot joint only connects the corresponding
# physics bodies. Removal of the Roblox joint removes this adapter as well.
var joint: Generic6DOFJoint3D
var _exception := ""
var pending := false
var _animated_body: WeakRef
var _animated_part: WeakRef
var _animation_active := false
var _preview_root: WeakRef
var _preview_rest := Transform3D.IDENTITY
var _preview_root_rest := Transform3D.IDENTITY
var _preview_last := Transform3D.IDENTITY
var _preview_owns := false

static func refresh_authored_joint(source: Node, property := "") -> void:
	if not source.is_inside_tree() or bool(source.get_meta("bobux_seat_weld", false)): return
	if str(source.get_meta("roblox_class", "")) not in RIGID_CLASSES: return
	var assembly: Variant = instance_from_id(int(source.get_meta("_bobux_authored_joint_assembly", 0)))
	if is_instance_valid(assembly):
		if property not in ["Part0", "Part1", "C0", "C1", "Transform", "Enabled", "Parent"]: return
		assembly.release_authored_joint(source.get_instance_id())
	var adapter := source.get_node_or_null("RobloxJointRuntime")
	if adapter == null:
		adapter = load("res://addons/roblox_runtime/roblox_joint_runtime.gd").new()
		adapter.name = "RobloxJointRuntime"
		adapter.set_meta("bobux_runtime_generated", true)
		source.add_child(adapter)
	else:
		adapter.request_refresh()

func request_refresh() -> void:
	if pending: return
	pending = true
	call_deferred("_refresh")

func _ready() -> void:
	request_refresh()

func _refresh() -> void:
	pending = false
	if _animation_active:
		return
	_clear_joint()
	var source := get_parent()
	if source == null or not source.is_inside_tree(): return
	var engine := get_tree().root.get_node_or_null("LuaScriptEngine")
	if engine == null: return
	var wrapper = engine.BobuxInstance.new(source)
	var first = wrapper._get(&"Part0")
	var second = wrapper._get(&"Part1")
	if first == null or second == null: return
	var a: Node = first.node
	var b: Node = second.node
	if not a is MeshInstance3D or not b is MeshInstance3D or a == b: return
	if not wrapper._is_node_under_workspace(a) or not wrapper._is_node_under_workspace(b): return
	if not bool(source.get_meta("Enabled", source.get_meta("roblox_properties", {}).get("Enabled", true))): return
	# Two independently anchored endpoints are already fixed in the world.
	# They do not need more bodies or solver constraints until unanchored.
	var surfaces := preload("res://addons/roblox_runtime/roblox_surface_joints.gd")
	surfaces.register_joint(a, source)
	surfaces.register_joint(b, source)
	if _anchored(a) and _anchored(b): return
	var physics := preload("res://addons/roblox_runtime/roblox_part_physics.gd")
	var class_ := str(source.get_meta("roblox_class", ""))
	var existing_a := physics.body_for(a)
	var existing_b := physics.body_for(b)
	if class_ != "WeldConstraint" and (existing_a == null or existing_a != existing_b):
		var c0 = wrapper._get(&"C0")
		var c1 = wrapper._get(&"C1")
		var transform_ = wrapper._get(&"Transform")
		var desired: Transform3D = first._get(&"CFrame").transform * c0.transform * transform_.transform * c1.transform.affine_inverse()
		if desired.is_finite() and not desired.is_equal_approx(second._get(&"CFrame").transform):
			second._set(&"CFrame", engine.BobuxCFrame.new(desired))
	if class_ != "Motor" and _join_compound(source, a, b, engine): return
	var body_a := physics.body_for(a, true)
	var body_b := physics.body_for(b, true)
	if body_a == null or body_b == null or body_a == body_b: return
	joint = Generic6DOFJoint3D.new()
	joint.exclude_nodes_from_collision = false
	joint.set_meta("bobux_runtime_generated", true)
	add_child(joint)
	joint.global_transform = Transform3D(body_a.global_basis.orthonormalized(), body_b.global_position)
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.node_a = joint.get_path_to(body_a)
	joint.node_b = joint.get_path_to(body_b)
	_exception = Exceptions.acquire(body_a, body_b, get_instance_id())


func _clear_joint() -> void:
	Exceptions.release(_exception, get_instance_id())
	_exception = ""
	if is_instance_valid(joint):
		remove_child(joint)
		joint.queue_free()
	joint = null

func _join_compound(source: Node, a: MeshInstance3D, b: MeshInstance3D, engine: Node) -> bool:
	var graph := preload("res://addons/roblox_runtime/roblox_joint_graph.gd")
	var workspace := graph.container(a)
	if workspace == null or workspace != graph.container(b) or workspace.get_meta("roblox_class", "") != "Workspace": return false
	if str(workspace.get_meta("bobux_network_role", "")) == "client": return false
	if a.mesh == null or b.mesh == null: return false
	if absf(a.global_basis.determinant()) < 0.000000000001 or absf(b.global_basis.determinant()) < 0.000000000001: return false
	if engine._workspace_for_script_context(source) != workspace: return false
	var first := instance_from_id(int(a.get_meta("_bobux_surface_assembly", 0))) as Node
	var second := instance_from_id(int(b.get_meta("_bobux_surface_assembly", 0))) as Node
	if first != null and second != null and first != second: return false
	var assembly := first if first != null else second
	if assembly == null:
		assembly = workspace.get_node_or_null("RobloxRuntimeAssemblies")
		if assembly == null:
			assembly = load("res://addons/roblox_runtime/roblox_surface_assembly.gd").new()
			assembly.name = "RobloxRuntimeAssemblies"
			assembly.set_meta("bobux_runtime_generated", true)
			workspace.add_child(assembly)
	assembly.join_runtime_parts(source, a, b)
	return true

static func _anchored(part: Node) -> bool:
	return bool(part.get_meta("anchored", part.get_meta("roblox_properties", {}).get("Anchored", false)))

static func refresh_for_part(part: Node) -> void:
	for joint_id in part.get_meta("_bobux_joint_ids", []):
		var source := instance_from_id(joint_id) as Node
		if is_instance_valid(source): refresh_authored_joint(source)

## Opt-in only for authored anchored R15 NPCs inside local Studio Play.
func apply_animation(motor: Variant, first: Variant, second: Variant, pose: Transform3D, preview_root: Node3D = null) -> bool:
	if not second.node is MeshInstance3D:
		return false
	var assembly := instance_from_id(int(motor.node.get_meta("_bobux_authored_joint_assembly", 0))) as Node
	if assembly != null:
		# The next physics step splits this edge before the Animator drives it.
		assembly.release_authored_joint(motor.node.get_instance_id())
		return false
	var part: MeshInstance3D = second.node
	var physics := preload("res://addons/roblox_runtime/roblox_part_physics.gd")
	var body := physics.body_for(part, true)
	if body == null or body == physics.body_for(first.node):
		return false
	if _animated_body != null and _animated_body.get_ref() != body:
		release_animation()
	_animation_active = true
	_clear_joint()
	_animated_body = weakref(body)
	_animated_part = weakref(part)
	body.freeze = true
	motor.node.set_meta("_bobux_animated_motor_transform", pose)
	var desired: Transform3D = first._get(&"CFrame").transform * motor._get(&"C0").transform * pose * motor._get(&"C1").transform.affine_inverse()
	var world: Transform3D = second._roblox_transform_to_godot(desired)
	var moving_assembly := instance_from_id(int(part.get_meta("_bobux_surface_assembly", 0)))
	if is_instance_valid(moving_assembly) and moving_assembly.move_group_from_part(part, world):
		return true
	var previous := part.global_transform
	var eligible := is_instance_valid(preview_root) and preview_root != part 		and bool(part.get_meta("anchored", part.get_meta("Anchored", false)))
	if eligible and _preview_root == null:
		_preview_root = weakref(preview_root)
		_preview_root_rest = preview_root.global_transform
		_preview_rest = previous
		_preview_last = previous
		_preview_owns = true
	if _preview_owns and (not eligible or _preview_root.get_ref() != preview_root 		or not _preview_root_rest.is_equal_approx(preview_root.global_transform) 		or not _preview_last.is_equal_approx(previous)):
		# Someone moved/replaced the visual or its root; do not rewind it.
		_preview_owns = false
	if _preview_root != null and not _preview_owns:
		# Keep this adapter in the blend's owned set until final release;
		# do not reacquire a baseline on the following tick.
		motor.node.remove_meta("_bobux_animated_motor_transform")
		body.freeze = bool(part.get_meta("anchored", part.get_meta("Anchored", false)))
		return true
	part.global_transform = Transform3D(world.basis.scaled_local(part.global_basis.get_scale()), world.origin)
	if _preview_owns: _preview_last = part.global_transform
	body.global_transform = world
	return true

func release_animation(refresh := true) -> void:
	if not _animation_active:
		return
	_animation_active = false
	var body: Variant = _animated_body.get_ref() if _animated_body != null else null
	var part: Variant = _animated_part.get_ref() if _animated_part != null else null
	if is_instance_valid(body) and is_instance_valid(part):
		var anchored := bool(part.get_meta("anchored", part.get_meta("Anchored", false)))
		var root_part := _preview_root.get_ref() as Node3D if _preview_root != null else null
		if anchored and _preview_owns and is_instance_valid(root_part) 			and _preview_root_rest.is_equal_approx(root_part.global_transform) 			and _preview_last.is_equal_approx(part.global_transform) 			and int(part.get_meta("_bobux_surface_assembly", 0)) == 0:
			part.global_transform = _preview_rest
			body.global_transform = Transform3D(_preview_rest.basis.orthonormalized(), _preview_rest.origin)
		body.freeze = anchored
	_preview_root = null
	_preview_owns = false
	_animated_body = null
	_animated_part = null
	if get_parent() != null:
		get_parent().remove_meta("_bobux_animated_motor_transform")
		if refresh and is_inside_tree():
			_refresh()

func _exit_tree() -> void:
	Exceptions.release(_exception, get_instance_id())
	_exception = ""
	release_animation(false)
