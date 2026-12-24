extends SceneTree
## Real local Studio import of original neutral baseplate. No account simulation.
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	assert("public-client" in OS.get_user_data_dir().replace("\\", "/").to_lower())
	var cloud = root.get_node("CloudAPI")
	var session = root.get_node("UserSession")
	assert(str(cloud.project_url).begins_with("http://127.0.0.1:") and not session.is_logged_in)
	var game_state = root.get_node("GameState")
	game_state.clear_launch_mode()
	game_state.selected_map = "Untitled Place"
	game_state.selected_map_folder = ""
	var studio := (load("res://scenes/place_editor/studio.tscn") as PackedScene).instantiate()
	root.add_child(studio)
	for i in range(45):
		await process_frame
	assert(is_instance_valid(studio.get("placement_parent")))
	await studio.call("_create_native_place_template", "modern_baseplate")
	await process_frame
	await process_frame
	var parts: Array = studio.call("_get_editor_parts")
	assert(parts.size() >= 2, "Public template must create actual editor parts")
	print("[public-client-studio] PASS: real Studio neutral baseplate created ", parts.size(), " editor parts; no login")
	studio.queue_free()
	await process_frame
	quit(0)
