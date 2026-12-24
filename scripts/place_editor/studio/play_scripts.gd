extends "res://scripts/place_editor/studio/controller.gd"

func _run_studio_playtest_server_scripts(playtest_generation: int) -> Dictionary:
	if host.data_model == null or LuaScriptEngine == null or not LuaScriptEngine.has_method("start_script"):
		return {"started": 0, "failed": 0, "skipped_context": 0, "skipped_disabled": 0}
	var runnable: Array = []
	var seen_script_nodes: Dictionary = {}
	for node_variant in host.data_model.find_all_of_class("Script"):
		if node_variant is Node:
			var node_id := (node_variant as Node).get_instance_id()
			if seen_script_nodes.has(node_id):
				continue
			seen_script_nodes[node_id] = true
			runnable.append(node_variant)
	return await _start_studio_playtest_script_nodes(runnable, playtest_generation, "server")

func _run_studio_playtest_local_scripts(playtest_generation: int) -> Dictionary:
	if LuaScriptEngine == null or not LuaScriptEngine.has_method("get_local_inventory_state"):
		return {"started": 0, "failed": 0, "skipped_context": 0, "skipped_disabled": 0}
	var state_variant: Variant = LuaScriptEngine.call("get_local_inventory_state", host.placement_parent, host.studio_playtest_player)
	if not (state_variant is Dictionary):
		return {"started": 0, "failed": 0, "skipped_context": 0, "skipped_disabled": 0}
	var first_scripts: Array = []
	var first: Node = host.data_model.ensure_service("ReplicatedFirst") if host.data_model != null else null
	_collect_playtest_scripts_recursive(first, "LocalScript", first_scripts, {})
	_collect_playtest_scripts_recursive(first, "Script", first_scripts, {})
	var first_report := await _start_studio_playtest_script_nodes(first_scripts, playtest_generation, "client")
	if not first_report.get("startup_ids", {}).is_empty():
		await host._await_playtest_script_startup(playtest_generation, "ReplicatedFirst", first_report.startup_ids)
	if not host.studio_playtest_active or playtest_generation != host.studio_playtest_generation:
		return first_report
	LuaScriptEngine.finish_initial_client_load(host.placement_parent)
	var runnable: Array = LuaScriptEngine.collect_live_player_scripts(host.placement_parent, host.studio_playtest_player)
	if host.data_model != null:
		for candidate in host.data_model.find_all_of_class("Script"):
			if LuaScriptEngine.authored_script_realm(candidate) == "client" and not State.RobloxInstanceTree.is_ancestor(first, candidate):
				runnable.append(candidate)
	var report := await _start_studio_playtest_script_nodes(runnable, playtest_generation, "client")
	for key in ["started", "failed", "skipped_context", "skipped_disabled", "candidates"]:
		report[key] += first_report[key]
	return report

func _collect_playtest_scripts_recursive(root: Node, script_class: String, out: Array, seen: Dictionary) -> void:
	if root == null:
		return
	for child in root.get_children():
		var child_class := str(child.get_meta("roblox_class", child.get_meta("script_type", "")))
		if child_class == script_class and not seen.has(child.get_instance_id()):
			seen[child.get_instance_id()] = true
			out.append(child)
		_collect_playtest_scripts_recursive(child, script_class, out, seen)

func _start_studio_playtest_script_nodes(runnable: Array, playtest_generation: int, realm: String) -> Dictionary:
	if LuaScriptEngine == null or not LuaScriptEngine.has_method("start_script"):
		return {"started": 0, "failed": 0, "skipped_context": 0, "skipped_disabled": 0}
	var started := 0
	var failed := 0
	var skipped_context := 0
	var skipped_disabled := 0
	var processed := 0
	var startup_ids := {}
	for script_variant in runnable:
		if not host.studio_playtest_active or playtest_generation != host.studio_playtest_generation:
			break
		var script_node := script_variant as Node
		if script_node == null or bool(script_node.get_meta("disabled", false)):
			skipped_disabled += 1
			continue
		var execution_realm:=LuaScriptEngine.authored_script_realm(script_node)
		if execution_realm != realm:
			skipped_context += 1
			continue
		if script_node.has_meta("bobux_script_runtime_id"):
			# Binding the local character can queue its scripts before this pass.
			startup_ids[int(script_node.get_meta("bobux_script_runtime_id"))] = true
			continue
		var source := str(script_node.get_meta("code", script_node.get_meta("lua_source", ""))).strip_edges()
		if source.is_empty():
			skipped_disabled += 1
			continue
		var result: Dictionary = LuaScriptEngine.start_script(source, script_node, {
			"realm": execution_realm,
			"is_server": execution_realm == "server",
			"source_name": str(script_node.get_path()),
			"retain": true,
			"defer_initial_resume": true,
			"defer_compilation": true,
		})
		if bool(result.get("ok", false)):
			started += 1
			if result.get("queued", false):
				startup_ids[int(result.runtime_id)] = true
		else:
			failed += 1
		processed += 1
		if processed % State.PLAYTEST_SCRIPT_START_BATCH == 0:
			if host.toolbar_status_label:
				host.toolbar_status_label.text = "Starting scripts %d/%d..." % [processed, runnable.size()]
			await host.get_tree().process_frame
	return {
		"started": started,
		"failed": failed,
		"skipped_context": skipped_context,
		"skipped_disabled": skipped_disabled,
		"candidates": runnable.size(),
		"startup_ids": startup_ids,
	}

func _is_script_runnable_in_playtest(script_node: Node, _script_class: String) -> bool:
	return LuaScriptEngine!=null and not LuaScriptEngine.authored_script_realm(script_node).is_empty()

func _roblox_service_ancestor_name(node: Node) -> String:
	var cursor := node
	while cursor != null:
		var roblox_class := str(cursor.get_meta("roblox_class", ""))
		if roblox_class in [
			"Workspace", "Players", "Lighting", "ReplicatedFirst", "ReplicatedStorage",
			"ServerScriptService", "ServerStorage", "StarterGui", "StarterPack",
			"StarterPlayer", "SoundService", "TextChatService"
		]:
			return roblox_class
		cursor = cursor.get_parent()
	return ""
