extends "res://scripts/place_editor/studio/controller.gd"

var _shift_click: Array[TreeItem] = []

func _setup_roblox_data_model() -> void:
	# Build the live Roblox DataModel (game) as a SEPARATE node tree and
	# register the studio's block container as the Workspace alias. The
	# container is NOT reparented — it stays under World3D so the camera,
	# physics_object_picking, LuaScriptEngine path resolution and save/load all
	# keep working. The Explorer simply recurses into the alias to show parts.
	host.roblox_explorer = State.RobloxExplorerClass.new()
	# Same authored color reader and fallback as Properties > Appearance > Color.
	host.roblox_explorer.search_query.read_part_color = Callable(host, "_get_bobux_block_color").bind(Color(0.639, 0.635, 0.647))
	host.roblox_explorer.set_filter_text(host.explorer_filter_text)
	host.roblox_properties = State.RobloxPropertiesClass.new()
	if host.data_model != null and is_instance_valid(host.data_model):
		host.roblox_data_model_ready = true
		return
	host.data_model = State.RobloxDataModelClass.new()
	host.data_model.name = "RobloxDataModel"
	host.data_model.set_meta("roblox_stud_scale", host._get_workspace_stud_scale())
	# Attach the DataModel as a sibling of placement_parent (under World3D, but
	# NOT reparenting placement_parent itself).
	var world_host: Node = null
	if host.placement_parent:
		world_host = host.placement_parent.get_parent()
	if world_host == null:
		world_host = host # last-resort fallback
	world_host.add_child(host.data_model, true)
	# Register the block container as Workspace WITHOUT moving it.
	if host.placement_parent:
		host.placement_parent.set_meta("roblox_stud_scale", host._get_workspace_stud_scale())
		host.placement_parent.set_meta("_bobux_studio_workspace", true)
		# The scene's physical Blocks path is an engine container, not an
		# authored Roblox Name. Imported/explicit names remain authoritative.
		if not host.placement_parent.has_meta("Name") and not host.placement_parent.has_meta("block_name"):
			host.placement_parent.set_meta("block_name", "Workspace")
		host.data_model.register_workspace_alias(host.placement_parent)
	host.roblox_data_model_ready = true
	# The explorer was already created by _build_main_white_layout; populate it.
	if host.explorer_tree:
		_refresh_explorer()

func _build_explorer_panel() -> void:
	_refresh_explorer()

func _on_explorer_search_changed(text: String) -> void:
	host.explorer_filter_text = text.strip_edges()
	if host.roblox_explorer != null:
		host.roblox_explorer.set_filter_text(host.explorer_filter_text)
	_refresh_explorer()

func _refresh_explorer() -> void:
	if host.explorer_tree == null:
		return
	if host.roblox_data_model_ready and host.data_model != null and is_instance_valid(host.data_model):
		_refresh_explorer_from_data_model()
	else:
		_refresh_explorer_legacy()
	_sync_explorer_selection()

func _remove_explorer_rows(nodes: Array, parents: Array) -> void:
	if host.explorer_tree != null and host.roblox_data_model_ready and host.roblox_explorer != null:
		host.explorer_hover_item = null
		if host.roblox_explorer.remove_node_rows(nodes, parents):
			_sync_explorer_selection()
			return
	_refresh_explorer()

## Roblox-style Explorer: build the tree from the live DataModel node hierarchy.
## The recursive builder preserves collapsed/expanded state across rebuilds and
## tags every TreeItem with the underlying node's instance_id so selection,
## context menus and the Properties panel all route back to the real node.

func _refresh_explorer_from_data_model() -> void:
	host.explorer_hover_item = null
	if not host.studio_playtest_active:
		preload("res://addons/roblox_studio/studio_text_chat.gd").ensure_configurations(host.data_model)
	host.roblox_explorer.show_runtime = host.studio_playtest_active
	host.roblox_explorer.show_insert_buttons = true
	if host.roblox_explorer.insert_button_icon == null:
		var insert_image: Image = host._get_toolbar_icon("Add", Color.WHITE).get_image()
		insert_image.resize(14,14,Image.INTERPOLATE_LANCZOS)
		host.roblox_explorer.insert_button_icon = ImageTexture.create_from_image(insert_image)
	var was_syncing := host.syncing_explorer_selection
	host.syncing_explorer_selection = true
	host.roblox_explorer.rebuild(host.explorer_tree, host.data_model)
	host.syncing_explorer_selection = was_syncing
	# Rebuild the compatibility lookup: service name -> TreeItem. Several
	# legacy helpers (`_manifest_entry_service_name`, manifest population) key
	# off `root_services`, so we re-populate it after the rebuild.
	host.root_services = {}
	var hidden_root: TreeItem = host.explorer_tree.get_root()
	if hidden_root == null:
		return
	var service_item: TreeItem = hidden_root.get_first_child()
	while service_item != null:
		var svc_node_id = service_item.get_meta(State.RobloxExplorerClass.META_NODE_ID_KEY, -1)
		if svc_node_id != null and int(svc_node_id) > 0:
			var svc_node := instance_from_id(int(svc_node_id))
			if svc_node != null and bool(svc_node.get_meta("is_roblox_service", false)):
				var service_key := str(svc_node.get_meta("roblox_class", svc_node.name))
				host.root_services[service_key] = service_item
		service_item = service_item.get_next()
	# Imported manifest entries are installed as live DataModel nodes. Overlaying
	# virtual rows here would duplicate scripts, GUI and tools and make Explorer
	# actions target objects that do not exist.

## Fallback path used before the DataModel is wired up (e.g. if `_ready` order
## changes). Lists the core services and the
## studio_parts blocks under Workspace.

func _refresh_explorer_legacy() -> void:
	host.explorer_tree.clear()
	host.explorer_tree.hide_root = true
	var root := host.explorer_tree.create_item()

	host.root_services = {}
	var services := [
		"Workspace", "Players", "Lighting", "MaterialService", "ReplicatedFirst",
		"ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui",
		"StarterPack", "StarterPlayer", "SoundService", "TextChatService"
	]

	for s in services:
		var item := host.explorer_tree.create_item(root)
		item.set_text(0, s)
		item.set_metadata(0, s)
		host.root_services[s] = item
		host._set_item_icon(item, s)

	var ws_root = host.root_services["Workspace"]
	var parent = host.placement_parent if host.placement_parent else host
	for child in parent.get_children():
		if child.is_in_group("studio_parts") and not child.is_queued_for_deletion():
			var block_name: String = child.get_meta("block_name", child.name)
			var block_class := str(child.get_meta("shape_type", "Part"))
			if not _explorer_text_matches_filter(block_name, block_class):
				continue
			var item := host.explorer_tree.create_item(ws_root)
			item.set_text(0, block_name)
			item.set_metadata(0, child.get_instance_id())
			host._set_item_icon(item, block_class)

			for subchild in child.get_children():
				if subchild.is_in_group("bobux_scripts"):
					var script_item := host.explorer_tree.create_item(item)
					script_item.set_text(0, subchild.name)
					script_item.set_metadata(0, subchild.get_instance_id())
					host._set_item_icon(script_item, subchild.get_meta("script_type", "Script"))

	_populate_roblox_manifest_explorer()

func _explorer_text_matches_filter(display: String, roblox_class_name: String) -> bool:
	if host.explorer_filter_text.strip_edges().is_empty():
		return true
	var needle := host.explorer_filter_text.strip_edges().to_lower()
	return ("%s %s" % [display, roblox_class_name]).to_lower().find(needle) >= 0

func _populate_roblox_manifest_explorer() -> void:
	if host.current_roblox_place_manifest.is_empty() or host.explorer_tree == null:
		return
	var entries_by_ref: Dictionary = {}
	_add_manifest_entries_to_explorer_map(entries_by_ref, host.current_roblox_place_manifest.get("gui", []), "")
	_add_manifest_entries_to_explorer_map(entries_by_ref, host.current_roblox_place_manifest.get("tools", []), "StarterPack")
	_add_manifest_entries_to_explorer_map(entries_by_ref, host.current_roblox_place_manifest.get("scripts", []), "")
	_add_manifest_entries_to_explorer_map(entries_by_ref, host.current_roblox_place_manifest.get("storage_libraries", []), "")
	var children_by_parent: Dictionary = {}
	for ref_variant in entries_by_ref.keys():
		var ref := _normalize_roblox_manifest_ref(ref_variant)
		var entry: Dictionary = entries_by_ref[ref]
		var parent_ref := _normalize_roblox_manifest_ref(entry.get("parent_ref", ""))
		if parent_ref.is_empty() and entry.has("service_ref"):
			parent_ref = _normalize_roblox_manifest_ref(entry.get("service_ref", ""))
		if not children_by_parent.has(parent_ref):
			children_by_parent[parent_ref] = []
		(children_by_parent[parent_ref] as Array).append(ref)
	var service_entries: Dictionary = {}
	var services: Array = host.current_roblox_place_manifest.get("services", []) if host.current_roblox_place_manifest.get("services", []) is Array else []
	for service_variant in services:
		if service_variant is Dictionary:
			var service: Dictionary = service_variant
			var service_ref := _normalize_roblox_manifest_ref(service.get("ref", ""))
			var service_name := str(service.get("name", service.get("class", ""))).strip_edges()
			if not service_ref.is_empty() and not service_name.is_empty():
				service_entries[service_ref] = service_name
	for service_ref_variant in service_entries.keys():
		var service_ref := str(service_ref_variant)
		var service_name := str(service_entries[service_ref])
		var service_root: TreeItem = host.root_services.get(service_name) as TreeItem
		if service_root == null:
			continue
		_create_manifest_explorer_children(service_root, service_ref, entries_by_ref, children_by_parent, service_name, 0)
	for ref_variant in entries_by_ref.keys():
		var ref := _normalize_roblox_manifest_ref(ref_variant)
		var entry: Dictionary = entries_by_ref[ref]
		if bool(entry.get("_explorer_created", false)):
			continue
		var service_name := _manifest_entry_service_name(entry)
		var service_root: TreeItem = host.root_services.get(service_name) as TreeItem
		if service_root == null:
			service_root = host.root_services.get("ReplicatedStorage") as TreeItem
		if service_root != null:
			_create_manifest_explorer_item(service_root, ref, entry)

func _add_manifest_entries_to_explorer_map(entries_by_ref: Dictionary, raw_entries: Variant, fallback_service: String) -> void:
	if not (raw_entries is Array):
		return
	for entry_variant in raw_entries:
		if not (entry_variant is Dictionary):
			continue
		var entry: Dictionary = (entry_variant as Dictionary).duplicate(true)
		var ref := _normalize_roblox_manifest_ref(entry.get("ref", ""))
		if ref.is_empty():
			continue
		entry["ref"] = ref
		entry["parent_ref"] = _normalize_roblox_manifest_ref(entry.get("parent_ref", ""))
		entry["root_ref"] = _normalize_roblox_manifest_ref(entry.get("root_ref", ""))
		if not fallback_service.is_empty() and str(entry.get("root_name", "")).strip_edges().is_empty():
			entry["root_name"] = fallback_service
		if entries_by_ref.has(ref):
			var existing: Dictionary = entries_by_ref[ref]
			for key in entry.keys():
				if not existing.has(key):
					existing[key] = entry[key]
			entries_by_ref[ref] = existing
		else:
			entries_by_ref[ref] = entry

func _create_manifest_explorer_children(parent_item: TreeItem, parent_ref: String, entries_by_ref: Dictionary,
		children_by_parent: Dictionary, service_name: String, depth: int) -> void:
	if depth > 32:
		return
	var children: Array = children_by_parent.get(parent_ref, [])
	children.sort_custom(func(a, b): return str(entries_by_ref.get(a, {}).get("name", "")).naturalnocasecmp_to(str(entries_by_ref.get(b, {}).get("name", ""))) < 0)
	for child_ref_variant in children:
		var child_ref := str(child_ref_variant)
		if not entries_by_ref.has(child_ref):
			continue
		var entry: Dictionary = entries_by_ref[child_ref]
		if not _manifest_entry_belongs_to_service(entry, service_name):
			continue
		var child_item := _create_manifest_explorer_item(parent_item, child_ref, entry)
		_create_manifest_explorer_children(child_item, child_ref, entries_by_ref, children_by_parent, service_name, depth + 1)

func _create_manifest_explorer_item(parent_item: TreeItem, ref: String, entry: Dictionary) -> TreeItem:
	var item := host.explorer_tree.create_item(parent_item)
	var roblox_class := str(entry.get("class", "Instance"))
	var display_name := str(entry.get("name", roblox_class)).strip_edges()
	if display_name.is_empty():
		display_name = roblox_class
	item.set_text(0, "%s  [%s]" % [display_name, roblox_class])
	item.set_metadata(0, "roblox_manifest:%s" % ref)
	host._set_item_icon(item, roblox_class)
	entry["_explorer_created"] = true
	return item

func _manifest_entry_belongs_to_service(entry: Dictionary, service_name: String) -> bool:
	return _manifest_entry_service_name(entry) == service_name

func _manifest_entry_service_name(entry: Dictionary) -> String:
	for key in ["service_name", "root_name", "root_class", "parent_class"]:
		var value := str(entry.get(key, "")).strip_edges()
		if host.root_services.has(value):
			return value
	var roblox_class := str(entry.get("class", ""))
	if roblox_class in ["ScreenGui", "SurfaceGui", "BillboardGui", "Frame", "TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "ScrollingFrame"]:
		return "StarterGui"
	if roblox_class == "Tool":
		return "StarterPack"
	if roblox_class in ["Script", "ModuleScript"]:
		return "ServerScriptService"
	if roblox_class == "LocalScript":
		return "StarterGui"
	return "ReplicatedStorage"

func _normalize_roblox_manifest_ref(raw: Variant) -> String:
	var text := str(raw).strip_edges()
	if text.is_empty() or text == "<null>":
		return ""
	if text.ends_with(".0") and text.is_valid_float():
		text = str(int(round(text.to_float())))
	return text

func _highlight_in_explorer(_block: Node3D) -> void:
	_sync_explorer_selection()

func _sync_explorer_selection() -> void:
	if host.explorer_tree == null or host.syncing_explorer_selection:
		return

	var selected_ids: Dictionary = {}
	for block in host._get_valid_selected_blocks():
		selected_ids[block.get_instance_id()] = true

	# When the live DataModel is active, route through the helper so selection
	# highlight works for any node (Parts, Scripts, Models, …), not only
	# Workspace blocks. Otherwise fall back to the legacy Workspace-only walk.
	if host.roblox_data_model_ready and host.roblox_explorer != null:
		var selected_nodes: Array = host.editor_selection.get_nodes()
		# Transitional adapters for insertion paths that still set legacy fields.
		for selected_part in host._get_valid_selected_blocks():
			if not selected_nodes.has(selected_part): selected_nodes.append(selected_part)
		if is_instance_valid(host.explorer_selected_node) and not selected_nodes.has(host.explorer_selected_node): selected_nodes.append(host.explorer_selected_node)

		host.syncing_explorer_selection = true
		host.roblox_explorer.sync_selection(host.explorer_tree, selected_nodes)
		host.syncing_explorer_selection = false
		return

	var ws_root: TreeItem = host.root_services.get("Workspace") as TreeItem
	if ws_root:
		var child_item: TreeItem = ws_root.get_first_child()
		while child_item:
			var instance_id_variant = child_item.get_metadata(0)
			var instance_id: int = int(instance_id_variant) if instance_id_variant != null else -1
			var block_node := instance_from_id(instance_id)
			var block_name: String = child_item.get_text(0).trim_prefix("[Selected] ")
			if block_node and block_node is Node3D:
				block_name = str(block_node.get_meta("block_name", block_node.name))
			if selected_ids.has(instance_id):
				child_item.set_text(0, "[Selected] " + block_name)
			else:
				child_item.set_text(0, block_name)
			child_item = child_item.get_next()

# Godot already resolves the actual rows, handles folds and selects a sorted
# visible range in SELECT_MULTI. Only narrow a plain Shift-click
# that started with a single selected row. Save both ends until commit; a
# Shift-click on the fold arrow alone does not select the target.
func track_shift_click(event: InputEventMouseButton) -> void:
	if not event.pressed and host.explorer_selection_pending: return
	_shift_click.clear()
	if not event.pressed or not event.shift_pressed or event.ctrl_pressed or event.meta_pressed \
			or event.alt_pressed or event.double_click or host.explorer_selection_pending \
			or not host.roblox_data_model_ready: return
	var tree := host.explorer_tree
	var first := tree.get_next_selected(null)
	var last := tree.get_item_at_position(event.position)
	if first == null or last == null or first == last or tree.get_selected() != first \
			or tree.get_next_selected(first) != null: return
	_shift_click = [first, last]

static func _row_depth(row: TreeItem) -> int:
	var depth := 0
	while row != null:
		depth += 1
		row = row.get_parent()
	return depth

func _take_shift_ends() -> Array[TreeItem]:
	var ends := _shift_click
	if ends.is_empty(): return ends
	_shift_click = []
	for row in ends:
		if not is_instance_valid(row) or not row.is_selected(0) or not row.is_selectable(0): return []
		var id: Variant = row.get_metadata(0)
		if not id is int or not is_instance_id_valid(id): return []
	return ends

func _on_explorer_item_selected() -> void:
	if host.syncing_explorer_selection or host.explorer_selection_pending: return
	# SELECT_MULTI emits per-item changes. Read the complete set after the
	# input finishes; never rebuild/deselect the Tree in its signal callback.
	host.explorer_selection_pending = true
	host._refresh_part_flags()
	_flush_explorer_selection.call_deferred()

func _flush_explorer_selection() -> void:
	# A command can consume the pending click before this deferred call.
	if host.explorer_selection_pending: _apply_explorer_selection()

func _apply_explorer_selection() -> void:
	host.explorer_selection_pending = false
	var ends := _take_shift_ends()
	if host.syncing_explorer_selection or host.explorer_tree == null: return
	var depth := -1
	var matches: Dictionary = {}
	if not ends.is_empty():
		if host.explorer_filter_text.is_empty():
			var first_depth := _row_depth(ends[0])
			if first_depth == _row_depth(ends[1]): depth = first_depth
		elif host.roblox_explorer != null and host.roblox_explorer._displaying_search_results:
			# The same ID set used to build matched_ids. An ancestor may be
			# visible only for context. Narrow only between TWO direct hits.
			var direct: Dictionary = host.roblox_explorer._direct_matches
			if direct.has(ends[0].get_metadata(0)) and direct.has(ends[1].get_metadata(0)):
				matches = direct
	var nodes: Array[Node] = []
	var item: TreeItem = host.explorer_tree.get_next_selected(null)
	while item != null:
		var metadata: Variant = item.get_metadata(0)
		if metadata is int and (depth < 0 or _row_depth(item) == depth) \
				and (matches.is_empty() or matches.has(metadata)):
			var node := instance_from_id(metadata)
			if is_instance_valid(node): nodes.append(node)
		item = host.explorer_tree.get_next_selected(item)
	host._set_editor_selection(nodes)
