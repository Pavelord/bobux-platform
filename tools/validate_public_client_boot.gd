extends SceneTree
## Tests real login scene only. Never log in, use credentials, or open the lobby.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert("public-client" in OS.get_user_data_dir().replace("\\", "/").to_lower(), "Use an isolated public-client APPDATA folder")
	var cloud = root.get_node("CloudAPI")
	var session = root.get_node("UserSession")
	assert(str(cloud.project_url).begins_with("http://127.0.0.1:"), "Use explicit loopback URL for verification")
	assert(not cloud.has_authenticated_session() and not session.is_logged_in)
	assert(cloud.call("_get_server_service_role_key") == "")
	var login := (load("res://scenes/login/login.tscn") as PackedScene).instantiate()
	root.add_child(login)
	for i in range(180):
		await process_frame
		if login.get("login_button") is Button: break
	assert(login.get("login_button") is Button, "Real login scene failed to build")
	assert(login.get("username_input") is LineEdit and login.get("password_input") is LineEdit)
	assert(not cloud.has_authenticated_session() and not session.is_logged_in)
	var skins = root.get_node("CharacterSkins")
	assert((skins.available_skins() as Array).size() == 1)
	var bridge = load("res://addons/rbxl_importer_v2/rbxl_converter_bridge_v2.gd")
	assert(bridge._binary_backend() == "builtin" and not bridge._prefetch_enabled())
	print("[public-client] PASS: actual login scene, no auth session or service role, default-only cosmetics, native-only importer")
	login.queue_free()
	await process_frame
	quit(0)
