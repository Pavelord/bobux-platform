extends RefCounted
## Script assets are data. Never load a file as an object, execute Luau,
## call the AI action path (defaults enabled), or run a module for preview.
const Store = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const Model = preload("res://addons/roblox_studio/roblox_data_model.gd")
const Placement = preload("res://addons/roblox_studio/studio_part_placement.gd")


static func selection(host: Node) -> Dictionary:
	if not is_instance_valid(host) or host._is_studio_editing_locked(false):
		return {}
	var selected: Array = host.editor_selection.get_nodes()
	if selected.size() != 1:
		return {}
	var node := selected[0] as Node
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
		return {}
	var kind := str(node.get_meta("roblox_class", ""))
	if kind not in Store.TYPES:
		return {}
	var source := str(node.get_meta("code", node.get_meta("lua_source", "")))
	var tab := host.open_scripts.get(node.get_instance_id()) as Control
	if is_instance_valid(tab) and not tab.is_queued_for_deletion():
		var editor: CodeEdit = host._find_code_edit(tab)
		if is_instance_valid(editor):
			source = editor.text
	return {"title": str(node.get_meta("Name", node.name)), "script_type": kind, "source": source}


static func target(kind: String) -> String:
	match kind:
		"Script": return "ServerScriptService"
		"LocalScript": return "StarterPlayer > StarterPlayerScripts"
	return ""


static func insert_disabled(host: Node, document: Dictionary, reviewed_sha: String) -> Node:
	if not is_instance_valid(host) or not host.is_inside_tree() or host._is_studio_editing_locked(false) \
			or host.is_restoring_history or host.studio_playtest_active or not is_instance_valid(host.data_model):
		return null
	var kind := str(document.get("script_type", ""))
	var title := str(document.get("title", ""))
	var source := str(document.get("source", ""))
	if target(kind).is_empty() or not Store.validate(title, kind, source).is_empty() \
			or source.sha256_text() != reviewed_sha or document.get("sha256") != reviewed_sha:
		return null
	var parent: Node = host.data_model.ensure_service("StarterPlayer" if kind == "LocalScript" else "ServerScriptService")
	if kind == "LocalScript" and parent != null:
		parent = parent.get_node_or_null("StarterPlayerScripts")
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return null
	var label := title.validate_node_name().strip_edges()
	if label.is_empty():
		label = kind
	var node := Model.create_instance(kind, label)
	node.set_meta("code", source)
	node.set_meta("lua_source", source)
	node.set_meta("enabled", false)
	node.set_meta("disabled", true)
	# Disabled before parenting, so even observers never see an enabled node.
	# ModuleScript is intentionally excluded: require() ignores Disabled.
	parent.add_child(node, true)
	node.set_meta("Name", str(node.name))
	host.data_model._ensure_node_ref(node)
	host._set_editor_selection([node])
	host._refresh_explorer()
	host._show_properties_for_node(node)
	Placement.record(host, node, "Insert disabled " + kind)
	if is_instance_valid(host.toolbar_status_label):
		host.toolbar_status_label.text = "%s · отключён. Включение: Properties > Enabled." % node.name
	return node
