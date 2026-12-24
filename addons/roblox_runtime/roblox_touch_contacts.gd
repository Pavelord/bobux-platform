extends RefCounted
## Physics-backed contact sources. Weak identities never keep dead parts alive.
const KEY="_bobux_touch_contacts"
const SHAPE_CONTACTS := &"_bobux_body_shape_contacts"
const DYNAMIC_PART_LAYER := 1 << 8

static func part_for_collider(collider: Variant, shape: int = -1) -> Node:
	if not is_instance_valid(collider) or not collider is Node: return null
	if shape >= 0:
		var part_id := int(collider.get_meta("_bobux_shape_parts", {}).get(shape, 0))
		var part := instance_from_id(part_id) as Node if part_id != 0 else null
		if is_instance_valid(part): return part
	if collider is CharacterBody3D:
		var root := (collider as Node).get_node_or_null("HumanoidRootPart")
		return root if root != null else collider
	var visual_id := int(collider.get_meta("bobux_visual_instance_id", 0))
	var visual := instance_from_id(visual_id) as Node if visual_id != 0 else null
	if is_instance_valid(visual): return visual
	var cursor := collider as Node
	while cursor != null:
		if cursor.is_in_group("studio_parts") or str(cursor.get_meta("roblox_class", "")) in ["Part", "MeshPart", "WedgePart", "CornerWedgePart", "TrussPart", "SpawnLocation", "Seat", "VehicleSeat"]:
			return cursor
		cursor = cursor.get_parent()
	return null

static func update_dynamic_layer(body: RigidBody3D) -> void:
	var solid_layers := body.collision_layer & ~DYNAMIC_PART_LAYER
	body.collision_layer = solid_layers | DYNAMIC_PART_LAYER if solid_layers != 0 and not body.freeze else solid_layers

static func monitor_shapes(body: CollisionObject3D, accepts: Callable = Callable()) -> void:
	body.connect(&"body_shape_entered", _shape_entered.bind(body, accepts))
	body.connect(&"body_shape_exited", _shape_exited.bind(body))
	body.tree_exiting.connect(_clear_shape_contacts.bind(body))

static func _shape_entered(rid: RID, other: Node, other_shape: int, own_shape: int, body: CollisionObject3D, accepts: Callable) -> void:
	var own_part := part_for_collider(body, own_shape)
	var other_part := part_for_collider(other, other_shape)
	if own_part == null or other_part == null: return
	if accepts.is_valid() and not accepts.call(own_part, other_part): return
	var source := _shape_source(body, rid, other_shape, own_shape)
	var active: Dictionary = body.get_meta(SHAPE_CONTACTS, {})
	if active.has(source): return
	var pair := [own_part.get_instance_id(), other_part.get_instance_id()]
	active[source] = pair
	body.set_meta(SHAPE_CONTACTS, active)
	_dispatch_shape_contact.call_deferred(pair, source, true)

static func _shape_exited(rid: RID, _other: Node, other_shape: int, own_shape: int, body: CollisionObject3D) -> void:
	var source := _shape_source(body, rid, other_shape, own_shape)
	var active: Dictionary = body.get_meta(SHAPE_CONTACTS, {})
	if not active.has(source): return
	var pair: Array = active[source]
	active.erase(source)
	_dispatch_shape_contact.call_deferred(pair, source, false)

static func _clear_shape_contacts(body: CollisionObject3D) -> void:
	var active: Dictionary = body.get_meta(SHAPE_CONTACTS, {})
	for source in active:
		_dispatch_shape_contact.call_deferred(active[source], source, false)
	body.remove_meta(SHAPE_CONTACTS)

static func _shape_source(body: CollisionObject3D, other: RID, other_shape: int, own_shape: int) -> String:
	return "shape:%d:%d:%d:%d" % [body.get_instance_id(), other.get_id(), other_shape, own_shape]

static func _dispatch_shape_contact(pair: Array, source: String, entered: bool) -> void:
	var first := instance_from_id(pair[0]) as Node
	var second := instance_from_id(pair[1]) as Node
	if not is_instance_valid(first) or not is_instance_valid(second): return
	var tree := Engine.get_main_loop() as SceneTree
	var engine := tree.root.get_node_or_null("LuaScriptEngine") if tree != null else null
	if engine == null: return
	if entered: begin(engine, first, second, source)
	else: end(engine, first, second, source)

static func eligible(engine: Node,a: Node,b: Node) -> bool:
	return is_instance_valid(a) and is_instance_valid(b) and a!=b and a.is_inside_tree() and b.is_inside_tree() and not a.is_queued_for_deletion() and not b.is_queued_for_deletion() and not bool(a.get_meta("_bobux_destroyed",false)) and not bool(b.get_meta("_bobux_destroyed",false)) and bool(engine.BobuxInstance.wrap(a).GetProperty("CanTouch")) and bool(engine.BobuxInstance.wrap(b).GetProperty("CanTouch"))
static func contacts(part: Node) -> Dictionary:
	var result: Dictionary=part.get_meta(KEY,{})
	for id in result.keys():
		var other: Node=result[id].target.get_ref()
		if not is_instance_valid(other) or other.is_queued_for_deletion() or not other.is_inside_tree() or bool(other.get_meta("_bobux_destroyed",false)): result.erase(id)
	return result
static func add(part: Node,other: Node,source: String) -> bool:
	var entries:=contacts(part)
	var id:=other.get_instance_id()
	var first:=not entries.has(id)
	if first: entries[id]={"target":weakref(other),"sources":{}}
	entries[id].sources[source]=true
	part.set_meta(KEY,entries)
	return first
static func remove(part: Node,other: Node,source: String) -> bool:
	var entries: Dictionary=part.get_meta(KEY,{})
	var id:=other.get_instance_id()
	if not entries.has(id): return false
	entries[id].sources.erase(source)
	if not entries[id].sources.is_empty(): return false
	entries.erase(id)
	part.set_meta(KEY,entries)
	return true
static func begin(engine: Node,a: Node,b: Node,source: String) -> bool:
	if not eligible(engine,a,b): return false
	var first_a:=add(a,b,source)
	var first_b:=add(b,a,source)
	if first_a: engine.fire_roblox_instance_event(a,"Touched",[b])
	if first_b and eligible(engine,a,b): engine.fire_roblox_instance_event(b,"Touched",[a])
	return true
static func end(engine: Node,a: Node,b: Node,source: String) -> void:
	if not is_instance_valid(a) or not is_instance_valid(b): return
	var last_a:=remove(a,b,source)
	var last_b:=remove(b,a,source)
	if not eligible(engine,a,b): return
	if last_a: engine.fire_roblox_instance_event(a,"TouchEnded",[b])
	if last_b and eligible(engine,a,b): engine.fire_roblox_instance_event(b,"TouchEnded",[a])
