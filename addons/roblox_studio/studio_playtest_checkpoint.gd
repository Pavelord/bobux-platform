extends RefCounted
## A native scene record that does not create another live tree during Play.
## Imported nodes have no scene owner. Give them a temporary owner only for
## PackedScene.pack, then keep the runtime-only groups and mutable metadata.

const RecordFile = preload("res://addons/roblox_runtime/bobux_record_file.gd")
const InlineStaticShape = preload("res://addons/roblox_runtime/roblox_inline_static_shape.gd")

const MAX_KEY_CLASSES := 256
const MAX_KEY_LENGTH := 128

var _scene := PackedScene.new()
var _archive: RecordFile
var _offset := -1
var _retained_indices := PackedInt32Array()
var _retained_values: Array = []
var _clear_all_owners := false
var _ownerless: Array[NodePath] = []
var _groups: Dictionary[NodePath, Array] = {}
var _metadata: Dictionary[NodePath, Dictionary] = {}
var _runtime_metadata: Dictionary[NodePath, Array] = {}
var _generated_colliders: Dictionary[NodePath, Array] = {}


func capture(source: Node, is_runtime_metadata: Callable, archive: RecordFile = null, key_classes: Dictionary = {}) -> bool:
	var pending: Array[Node] = [source]
	var temporary_owners: Array[Node] = []
	var node_count := 0
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		# Authored/imported nodes are built directly. Existing scene instances
		# and owners outside this branch keep their exact native clone path.
		if not node.scene_file_path.is_empty() or node.is_queued_for_deletion():
			return false
		if node != source and _save_generated_collider(source, node):
			continue
		if node != source:
			if node.owner == null:
				temporary_owners.append(node)
			elif node.owner != source and not source.is_ancestor_of(node.owner):
				return false
		node_count += 1
		var children := node.get_children()
		if node.get_child_count(true) != children.size():
			return false
		pending.append_array(children)
		var groups := node.get_groups()
		var copied_metadata := {}
		var removed_metadata := []
		for key in node.get_meta_list():
			# The runtime filter is a pure predicate on the key, never the node
			# or its value. Cache only the classification for this capture.
			var runtime: Variant = key_classes.get(key)
			if runtime == null:
				runtime = is_runtime_metadata.call(str(key))
				if key_classes.size() < MAX_KEY_CLASSES and key.length() <= MAX_KEY_LENGTH:
					key_classes[key] = runtime
			if runtime:
				removed_metadata.append(key)
				continue
			var value: Variant = node.get_meta(key)
			if value is Dictionary and not value.is_read_only():
				copied_metadata[key] = value.duplicate(true)
			elif value is Array and not value.is_read_only():
				copied_metadata[key] = value.duplicate(true)
		if not groups.is_empty() or not copied_metadata.is_empty() or not removed_metadata.is_empty():
			var path := source.get_path_to(node)
			if not groups.is_empty():
				_groups[path] = groups
			if not copied_metadata.is_empty():
				_metadata[path] = copied_metadata
			if not removed_metadata.is_empty():
				_runtime_metadata[path] = removed_metadata

	_clear_all_owners = temporary_owners.size() == node_count - 1
	for node in temporary_owners:
		if not _clear_all_owners:
			_ownerless.append(source.get_path_to(node))
		node.owner = source
	var error := _scene.pack(source)
	for node in temporary_owners:
		node.owner = null
	if error != OK or _scene.get_state().get_node_count() != node_count:
		return false
	if archive != null and node_count >= 256:
		_store_scene(archive)
	return true


func _store_scene(archive: RecordFile) -> void:
	var bundle: Dictionary = _scene.get("_bundled")
	var variants: Array = bundle.get("variants", [])
	var indices := PackedInt32Array()
	var values: Array = []
	for index in variants.size():
		# Resources, native links and authored containers must retain their
		# live identity and typing. The file holds only value types.
		if typeof(variants[index]) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_DICTIONARY, TYPE_ARRAY]:
			indices.append(index)
			values.append(variants[index])
			variants[index] = null
	var offset := archive.append({
		"scene": bundle,
		"groups": _groups,
		"ownerless": _ownerless,
		"runtime_metadata": _runtime_metadata,
	})
	if offset < 0:
		return
	_retained_indices = indices
	_retained_values = values
	_archive = archive
	_offset = offset
	_scene = null
	_groups = {}
	_ownerless = []
	_runtime_metadata = {}


func _read_scene() -> PackedScene:
	if _archive == null:
		return _scene
	var record: Variant = _archive.read_record(_offset)
	if not record is Dictionary or not record.get("scene") is Dictionary:
		push_error("Could not read the Studio Play checkpoint.")
		return null
	var bundle: Dictionary = record.scene
	var variants: Array = bundle.get("variants", [])
	for index in _retained_indices.size():
		variants[_retained_indices[index]] = _retained_values[index]
	_groups.assign(record.groups)
	_ownerless.assign(record.ownerless)
	_runtime_metadata.assign(record.runtime_metadata)
	var scene := PackedScene.new()
	scene.set("_bundled", bundle)
	return scene


func _save_generated_collider(source: Node, node: Node) -> bool:
	if (
		not node is StaticBody3D or node.name != &"CollisionBody" or node.owner != null
		or not bool(node.get_meta("bobux_studio_combined_collider", false))
		or node.get_script() != null or node.get_meta_list().size() != 1 or not node.get_groups().is_empty()
		or node.get_child_count(true) > 1
	):
		return false
	var body := node as StaticBody3D
	var collision := body.get_node_or_null(^"CollisionShape3D") as CollisionShape3D if body.get_child_count(true) > 0 else null
	var inline := collision == null
	var shape_state: Array
	if inline:
		shape_state = InlineStaticShape.snapshot(body)
		if shape_state.is_empty():
			return false
	else:
		if (
			collision.owner != null or collision.shape == null
			or collision.get_script() != null or collision.get_child_count(true) != 0
			or not collision.get_meta_list().is_empty() or not collision.get_groups().is_empty()
		):
			return false
		shape_state = [collision.shape, collision.transform, collision.disabled]
	# The Studio-generated helper has no authored children. Keep the shared
	# shape and local settings without serializing two extra Nodes per Part.
	_generated_colliders[source.get_path_to(body.get_parent())] = [
		body.get_index(), body.transform, body.collision_layer, body.collision_mask, body.input_ray_pickable,
		shape_state[0], shape_state[1], shape_state[2], inline,
	]
	return true


func instantiate() -> Node:
	var scene := _read_scene()
	if scene == null:
		return null
	var branch := scene.instantiate()
	if branch == null:
		return null
	if _clear_all_owners:
		var pending := branch.get_children()
		while not pending.is_empty():
			var node: Node = pending.pop_back()
			node.owner = null
			pending.append_array(node.get_children())
	else:
		for path in _ownerless:
			var node := branch.get_node_or_null(path)
			if node != null:
				node.owner = null
	for path in _groups:
		var node := branch.get_node_or_null(path)
		if node != null:
			for group in _groups[path]:
				if not node.is_in_group(group):
					node.add_to_group(group)
	for path in _metadata:
		var node := branch.get_node_or_null(path)
		if node != null:
			for key in _metadata[path]:
				node.set_meta(key, _metadata[path][key])
	for path in _runtime_metadata:
		var node := branch.get_node_or_null(path)
		if node != null:
			for key in _runtime_metadata[path]:
				node.remove_meta(key)
	for path in _generated_colliders:
		var parent := branch.get_node_or_null(path)
		if parent == null:
			continue
		var record: Array = _generated_colliders[path]
		var body := StaticBody3D.new()
		body.name = "CollisionBody"
		body.set_meta("bobux_studio_combined_collider", true)
		body.transform = record[1]
		body.collision_layer = record[2]
		body.collision_mask = record[3]
		body.input_ray_pickable = record[4]
		if bool(record[8]):
			InlineStaticShape.install(body, record[5], record[6], record[7])
		else:
			var collision := CollisionShape3D.new()
			collision.name = "CollisionShape3D"
			collision.shape = record[5]
			collision.transform = record[6]
			collision.disabled = record[7]
			body.add_child(collision)
		parent.add_child(body)
		parent.move_child(body, mini(int(record[0]), parent.get_child_count() - 1))
	return branch
