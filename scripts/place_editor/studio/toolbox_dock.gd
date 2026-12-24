extends "res://scripts/place_editor/studio/controller.gd"

const LocalInsert := preload("res://addons/roblox_studio/studio_local_model_insert.gd")
const Profile := preload("res://addons/roblox_studio/toolbox_script_store.gd")

func _build_toolbox_dock() -> PanelContainer:
	var dock := PanelContainer.new()
	dock.name = "ToolboxPanel"
	dock.custom_minimum_size = Vector2(270, 0)
	dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F7F7F7"), Color("#C8C8C8"), 1))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	dock.add_child(column)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 25
	header.add_theme_constant_override("separation", 0)
	column.add_child(header)
	var switcher := Button.new()
	switcher.name = "SwitchToolboxAssistant"
	switcher.flat = true
	switcher.text = "AI"
	switcher.tooltip_text = "Открыть помощника"
	switcher.custom_minimum_size = Vector2(52, 24)
	switcher.add_theme_color_override("font_color", Color("#1964BF"))
	switcher.add_theme_font_size_override("font_size", 11)
	header.add_child(switcher)
	var title_label := Label.new()
	title_label.text = "Toolbox"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 12)
	title_label.add_theme_color_override("font_color", Color("#333333"))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	host._add_dock_float_button(header, "toolbox")
	var close_button: Button = host._create_studio_icon_button("Close", "Close Toolbox", Vector2(26, 24))
	close_button.pressed.connect(host._set_tool_window_visible.bind("toolbox", false))
	header.add_child(close_button)
	host.toolbox_content_tabs = TabContainer.new()
	host.toolbox_content_tabs.name = "ToolboxAITabs"
	host.toolbox_content_tabs.tabs_visible = false
	host.toolbox_content_tabs.theme = preload("res://addons/roblox_studio/toolbox_library_panel.gd").library_theme()
	host.toolbox_content_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(host.toolbox_content_tabs)
	var browser := preload("res://addons/roblox_studio/toolbox_library_panel.gd").new()
	browser.name = "Toolbox"
	browser.host = host
	browser.asset_requested.connect(_insert_library_asset.bind(browser))
	browser.prefab_requested.connect(_open_studio_prefab_options)
	browser.legacy_requested.connect(host._open_toolbox_dialog)
	host.toolbox_content_tabs.add_child(browser)
	var ai_page: Control = host._build_studio_ai_dock_chat()
	ai_page.name = "AI"
	host.toolbox_content_tabs.add_child(ai_page)
	switcher.pressed.connect(func():
		if host.toolbox_content_tabs.current_tab == 0:
			host._show_studio_ai_window()
		else:
			host._set_tool_window_visible("toolbox", true))
	host.toolbox_content_tabs.tab_changed.connect(func(index: int):
		title_label.text = "Toolbox" if index == 0 else "Assistant"
		switcher.text = "AI" if index == 0 else "Назад"
		switcher.tooltip_text = "Открыть помощника" if index == 0 else "Вернуться к Toolbox")
	_open_requested_script.call_deferred(browser)
	return dock

func _open_requested_script(browser: Control) -> void:
	if not is_instance_valid(host) or not is_instance_valid(browser) or not host.is_inside_tree() or not browser.is_inside_tree():
		return
	var tree: SceneTree = host.get_tree()
	var model := tree.has_meta(&"bobux_toolbox_model_open")
	var script := tree.has_meta(&"bobux_toolbox_script_open")
	if not model and not script:
		return
	if model and script:
		tree.remove_meta(&"bobux_toolbox_model_open")
		tree.remove_meta(&"bobux_toolbox_script_open")
		return
	var key := &"bobux_toolbox_model_open" if model else &"bobux_toolbox_script_open"
	var id := str(tree.get_meta(key))
	tree.remove_meta(key)
	if model:
		if not preload("res://scripts/creation_hub/creator_drafts.gd").valid_id(id):
			return
		host._set_tool_window_visible("toolbox", true)
		browser.open_model("" if id == "library" else id)
		return
	if id != "library" and not preload("res://addons/roblox_studio/toolbox_script_store.gd").valid_id(id):
		return
	host._set_tool_window_visible("toolbox", true)
	browser.open_script("" if id == "library" else id)

func _open_studio_prefab_options(prefab_id: String) -> void:
	if host._is_studio_editing_locked(): return
	var library = preload("res://addons/roblox_studio/studio_prefab_library.gd")
	var dialog := ConfirmationDialog.new()
	dialog.title = "Настроить заготовку · " + prefab_id
	dialog.ok_button_text = "Добавить в карту"
	var column := VBoxContainer.new()
	dialog.add_child(column)
	var controls := {}
	for key in library.parameters(prefab_id):
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = str(key)
		label.custom_minimum_size.x = 180
		row.add_child(label)
		var value: Variant = library.parameters(prefab_id)[key]
		if value is bool:
			var field := CheckBox.new()
			field.button_pressed = value
			controls[key] = field
			row.add_child(field)
		elif value is String:
			var field := LineEdit.new()
			field.text = value
			field.custom_minimum_size.x = 240
			controls[key] = field
			row.add_child(field)
		else:
			var field := SpinBox.new()
			field.min_value = -10000
			field.max_value = 100000
			field.step = 0.05 if float(value) < 1 else 1.0
			field.value = value
			controls[key] = field
			row.add_child(field)
		column.add_child(row)
	dialog.confirmed.connect(func():
		var options := {}
		for key in controls:
			if controls[key] is CheckBox: options[key] = controls[key].button_pressed
			elif controls[key] is LineEdit: options[key] = controls[key].text
			else: options[key] = controls[key].value
		dialog.queue_free()
		_apply_studio_prefab(prefab_id, options)
	)
	dialog.canceled.connect(dialog.queue_free)
	host.add_child(dialog)
	dialog.popup_centered(Vector2i(440, 160))

func _apply_studio_prefab(prefab_id: String, options: Dictionary) -> void:
	var plan := preload("res://addons/roblox_studio/studio_prefab_library.gd").plan(prefab_id, options)
	if not plan.ok: host.toolbar_status_label.text = plan.error; return
	for action in plan.actions:
		if action.get("type") in ["spawn_asset", "attach_sound"]:
			if not await ToolboxAssetService.ensure_asset(str(action.asset_id)):
				host.toolbar_status_label.text = ToolboxAssetService.last_error
				return
	var count: int = host._apply_studio_ai_actions(plan.actions)
	host.toolbar_status_label.text = "%s · %d изменений" % [prefab_id, count] if host.studio_ai_last_errors.is_empty() else "\r\n".join(host.studio_ai_last_errors)

func _insert_library_asset(asset_id: String, browser: Node) -> void:
	if host._is_studio_editing_locked(): return
	var library = preload("res://addons/roblox_studio/toolbox_asset_library.gd")
	var kind: String = library.type_for_id(asset_id)
	if kind not in ["model", "sound"]: return
	var profile := Profile.session_key()
	var page: int = browser._page_generation
	if host.toolbar_status_label: host.toolbar_status_label.text = "Загрузка ассета с сервера…"
	var available: bool = await ToolboxAssetService.ensure_asset(asset_id)
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	if profile.is_empty() or profile != Profile.session_key() or not is_instance_valid(browser) \
			or not browser.is_inside_tree() or browser.host != host or host.is_restoring_history:
		return
	if not available:
		if host.toolbar_status_label: host.toolbar_status_label.text = ToolboxAssetService.last_error
		return
	if host._is_studio_editing_locked(): return
	var entry: Dictionary = library.get_asset(asset_id)
	if entry.is_empty() or entry.type != kind: return
	var selected: Node = host._get_selected_editor_node()
	var action := {"type": "spawn_asset" if entry.type == "model" else "attach_sound", "asset_id": asset_id}
	if entry.type == "sound" and selected != null:
		action["parent"] = host._studio_ai_node_reference(selected)
	# At the Undo limit a successful commit replaces the tail without growing
	# the stack. Compare snapshot identity, not only its length.
	var previous: Variant = null if host.undo_history.is_empty() else host.undo_history.back()
	var count: int = host._apply_studio_ai_actions([action])
	if count == 1 and host.studio_ai_last_errors.is_empty() and not host.undo_history.is_empty() \
			and not is_same(previous, host.undo_history.back()):
		browser.record_inserted_asset(asset_id, profile, page)

func _style_toolbox_category_button(button: Button) -> void:
	var normal: StyleBoxFlat = host._studio_panel_style(Color("#E9EAEC"), Color("#D2D4D7"), 1, 4)
	var hover: StyleBoxFlat = host._studio_panel_style(Color("#E4F1FC"), Color("#7DB5E5"), 1, 4)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_color_override("font_color", Color("#26282C"))
	button.add_theme_color_override("font_hover_color", Color("#1169B1"))

func _filter_toolbox_items(search: LineEdit) -> void:
	var items := host.toolbox_items_list
	if items == null:
		return
	var query := search.text.strip_edges().to_lower()
	for index in range(items.item_count):
		items.set_item_disabled(index, not query.is_empty() and items.get_item_text(index).to_lower().find(query) < 0)

func _on_toolbox_category_pressed(category: String) -> void:
	_populate_toolbox_dock(category)

func _on_toolbox_item_activated(index: int) -> void:
	var items := host.toolbox_items_list
	if items == null or index < 0 or index >= items.item_count:
		return
	var entry_variant: Variant = items.get_item_metadata(index)
	if entry_variant is Dictionary:
		_activate_toolbox_entry(entry_variant as Dictionary)

func _populate_toolbox_dock(category: String) -> void:
	if host.toolbox_items_list == null:
		return
	host.toolbox_active_category = category
	host.toolbox_asset_entries = _get_toolbox_entries(category)
	host.toolbox_items_list.clear()
	for entry in host.toolbox_asset_entries:
		_add_toolbox_dock_entry(entry)
	if host.toolbox_items_list.item_count == 0:
		host.toolbox_items_list.add_item("No assets found")
		host.toolbox_items_list.set_item_disabled(0, true)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Toolbox: %s (%d item(s))" % [category, host.toolbox_asset_entries.size()]
	if category in ["3D Assets", "Models"]:
		_append_cloud_toolbox_models.call_deferred(category)

func _add_toolbox_dock_entry(entry: Dictionary) -> void:
	if host.toolbox_items_list == null:
		return
	var label := str(entry.get("label", "Asset"))
	var icon_name := str(entry.get("icon", "Assets"))
	var icon: Texture2D = host._get_toolbar_icon(icon_name, Color("#34373C"))
	var thumbnail := _load_toolbox_thumbnail_texture(_resolve_toolbox_model_thumbnail(entry))
	if thumbnail != null:
		icon = thumbnail
	host.toolbox_items_list.add_item(label, icon)
	var index := host.toolbox_items_list.item_count - 1
	host.toolbox_items_list.set_item_metadata(index, entry)
	host.toolbox_items_list.set_item_tooltip(index, str(entry.get("path", entry.get("description", label))))

func _append_cloud_toolbox_models(category: String) -> void:
	if category not in ["3D Assets", "Models"] or host.toolbox_items_list == null:
		return
	if not host.toolbox_cloud_models_loaded and not host.toolbox_cloud_models_loading and CloudAPI != null and CloudAPI.is_configured():
		host.toolbox_cloud_models_loading = true
		var response: Dictionary = await CloudAPI.fetch_marketplace_models(96, true, false)
		host.toolbox_cloud_models_loading = false
		if bool(response.get("ok", false)):
			host.toolbox_cloud_model_cache.clear()
			for raw_entry in host._extract_toolbox_response_array(response):
				if raw_entry is Dictionary:
					var cloud_entry := (raw_entry as Dictionary).duplicate(true)
					cloud_entry["publish_state"] = "cloud"
					host.toolbox_cloud_model_cache.append(cloud_entry)
			host.toolbox_cloud_models_loaded = true
		elif host.toolbar_status_label:
			host.toolbar_status_label.text = "Toolbox cloud load failed: %s" % str(response.get("error", "Unknown error"))
	if host.toolbox_active_category != category or host.toolbox_items_list == null:
		return
	var seen: Dictionary = {}
	for existing in host.toolbox_asset_entries:
		var identity := _studio_model_identity(existing)
		if not identity.is_empty():
			seen[identity] = true
	for cloud_entry in host.toolbox_cloud_model_cache:
		var identity := _studio_model_identity(cloud_entry)
		if not identity.is_empty() and seen.has(identity):
			continue
		if not identity.is_empty():
			seen[identity] = true
		var entry := {
			"label": str(cloud_entry.get("name", "Marketplace model")),
			"action": "model_draft",
			"payload": cloud_entry,
			"icon": "Assets",
			"description": "Insert published model"
		}
		host.toolbox_asset_entries.append(entry)
		_add_toolbox_dock_entry(entry)
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Toolbox: %s (%d item(s))" % [category, host.toolbox_asset_entries.size()]

func _get_toolbox_entries(category: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	match category:
		"3D Assets", "Models":
			for spec in [
				["Part", "insert_shape", "Box", "Part"],
				["Sphere", "insert_shape", "Sphere", "Part"],
				["Cylinder", "insert_shape", "Cylinder", "Part"],
				["Cone", "insert_shape", "Cone", "Part"],
				["WedgePart", "insert_class", "WedgePart", "Part"],
				["CornerWedgePart", "insert_class", "CornerWedgePart", "Part"],
				["TrussPart", "insert_class", "TrussPart", "Part"],
				["SpawnLocation", "insert_class", "SpawnLocation", "Part"],
				["R6 Character", "insert_class", "Character", "Character"],
				["Tool with Handle", "insert_class", "Tool", "Toolbox"],
			]:
				entries.append(_toolbox_entry(str(spec[0]), str(spec[1]), str(spec[2]), str(spec[3])))
			for asset_name in ["Coin", "Tree", "Crate", "Chair", "Table", "Lamp", "Door", "Ladder", "Arch", "Stairs", "Hammer"]:
				entries.append({
					"label": asset_name,
					"action": "builtin_model",
					"value": asset_name,
					"icon": "Assets",
					"description": "Insert the built-in %s model" % asset_name,
				})
			if category in ["3D Assets", "Models"]:
				var profile := LocalInsert.profile()
				for draft in host._load_local_model_draft_entries(64):
					entries.append({
						"label": str(draft.get("name", draft.get("title", "Model draft"))),
						"action": "model_draft", "payload": draft, "icon": "Assets",
						"local_model_profile": profile, "description": "Insert saved model draft",
					})
		"Meshes":
			for path in _scan_studio_asset_files(["res://assets", "res://models", "user://rbxl_assets"], [".glb", ".gltf", ".fbx", ".obj", ".mesh.json"], 192):
				entries.append(_toolbox_file_entry(path, "mesh_file", "Part"))
		"Visual Effects":
			for spec in [["PointLight", "PointLight"], ["SpotLight", "SpotLight"], ["ParticleEmitter", "ParticleEmitter"], ["Fire", "Fire"], ["Smoke", "Smoke"], ["Sparkles", "Sparkles"]]:
				entries.append(_toolbox_entry(str(spec[0]), "insert_class", str(spec[1]), "Color"))
		"2D Assets", "Decals":
			for spec in [["Frame", "Frame"], ["TextLabel", "TextLabel"], ["TextButton", "TextButton"], ["TextBox", "TextBox"], ["ImageLabel", "ImageLabel"], ["ImageButton", "ImageButton"], ["ScrollingFrame", "ScrollingFrame"]]:
				entries.append(_toolbox_entry(str(spec[0]), "insert_class", str(spec[1]), "GUI"))
			for path in _scan_studio_asset_files(["res://images", "res://assets"], [".png", ".jpg", ".jpeg", ".webp", ".svg"], 192):
				entries.append(_toolbox_file_entry(path, "image_file", "Assets"))
		"Gameplay":
			for spec in [
				["Tool", "Tool"], ["SpawnLocation", "SpawnLocation"], ["TrussPart", "TrussPart"],
				["Script", "Script"], ["LocalScript", "LocalScript"], ["ModuleScript", "ModuleScript"],
				["RemoteEvent", "RemoteEvent"], ["BindableEvent", "BindableEvent"],
			]:
				entries.append(_toolbox_entry(str(spec[0]), "insert_class", str(spec[1]), "Script" if "Script" in str(spec[1]) else "Part"))
		"Audio":
			entries.append(_toolbox_entry("Sound", "insert_class", "Sound", "Assets"))
			for path in _scan_studio_asset_files(["res://audio", "res://music", "res://assets"], [".ogg", ".wav", ".mp3"], 128):
				entries.append(_toolbox_file_entry(path, "audio_file", "Assets"))
		"Video":
			for path in _scan_studio_asset_files(["res://video", "res://assets"], [".ogv"], 96):
				entries.append(_toolbox_file_entry(path, "video_file", "Assets"))
		"Plugins":
			for folder_name in DirAccess.get_directories_at("res://addons"):
				var plugin_path := "res://addons/%s/plugin.cfg" % folder_name
				if FileAccess.file_exists(plugin_path):
					entries.append({"label": str(folder_name), "action": "plugin", "path": plugin_path, "icon": "Toolbox"})
	return entries

func _toolbox_model_payload(entry: Dictionary) -> Dictionary:
	var payload: Variant = entry.get("payload", entry)
	return host._toolbox_dictionary_from_jsonish_variant(payload)

func _studio_model_identity(entry: Dictionary) -> String:
	var payload := _toolbox_model_payload(entry)
	for candidate in host._model_metadata_candidates(payload, entry):
		var cloud_id := str(candidate.get("cloud_model_id", "")).strip_edges()
		if not cloud_id.is_empty():
			return "cloud:%s" % cloud_id
	for candidate in host._model_metadata_candidates(payload, entry):
		if str(candidate.get("publish_state", "")).strip_edges().to_lower() == "cloud":
			var cloud_id := str(candidate.get("id", "")).strip_edges()
			if not cloud_id.is_empty():
				return "cloud:%s" % cloud_id
	for candidate in host._model_metadata_candidates(payload, entry):
		var draft_id := str(candidate.get("draft_id", candidate.get("id", ""))).strip_edges()
		if not draft_id.is_empty():
			return "draft:%s" % draft_id
	return ""

func _resolve_toolbox_model_thumbnail(entry: Dictionary) -> String:
	var payload := _toolbox_model_payload(entry)
	for candidate in host._model_metadata_candidates(payload, entry):
		for key in ["thumbnail", "thumbnail_url", "preview_thumbnail_path", "preview_thumbnail", "thumbnail_path", "preview_path", "icon_path"]:
			var value := str(candidate.get(key, "")).strip_edges()
			if not value.is_empty() and value != "<null>":
				return value
	return ""

func _load_toolbox_thumbnail_texture(source: String) -> Texture2D:
	var clean := source.strip_edges()
	if clean.is_empty() or clean.begins_with("http://") or clean.begins_with("https://"):
		return null
	var image := Image.new()
	var loaded := false
	if clean.begins_with("data:image/") or clean.begins_with("base64:"):
		var encoded := clean
		if encoded.begins_with("data:image/"):
			var comma_index := encoded.find(",")
			if comma_index >= 0:
				encoded = encoded.substr(comma_index + 1)
		else:
			encoded = encoded.substr(7)
		var bytes := Marshalls.base64_to_raw(encoded)
		if not bytes.is_empty():
			loaded = image.load_png_from_buffer(bytes) == OK \
				or image.load_jpg_from_buffer(bytes) == OK \
				or image.load_webp_from_buffer(bytes) == OK
	elif FileAccess.file_exists(clean):
		loaded = image.load(clean) == OK
	if not loaded or image.is_empty():
		return null
	var longest_side := maxi(image.get_width(), image.get_height())
	if longest_side > 128:
		var ratio := 128.0 / float(longest_side)
		image.resize(
			maxi(1, roundi(float(image.get_width()) * ratio)),
			maxi(1, roundi(float(image.get_height()) * ratio)),
			Image.INTERPOLATE_LANCZOS
		)
	return ImageTexture.create_from_image(image)

func _toolbox_entry(label: String, action: String, value: String, icon_name: String) -> Dictionary:
	return {"label": label, "action": action, "value": value, "icon": icon_name}

func _toolbox_file_entry(path: String, action: String, icon_name: String) -> Dictionary:
	return {"label": path.get_file(), "action": action, "path": path, "icon": icon_name}

func _scan_studio_asset_files(roots: Array[String], suffixes: Array[String], limit: int) -> Array[String]:
	var result: Array[String] = []
	var pending: Array[String] = roots.duplicate()
	var visited_folders := 0
	var visited_files := 0
	const MAX_INDEX_FOLDERS := 160
	const MAX_INDEX_FILES := 6000
	while not pending.is_empty() and result.size() < limit and visited_folders < MAX_INDEX_FOLDERS and visited_files < MAX_INDEX_FILES:
		var folder: String = pending.pop_front()
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		visited_folders += 1
		dir.list_dir_begin()
		while result.size() < limit and visited_files < MAX_INDEX_FILES:
			var file_name := dir.get_next()
			if file_name.is_empty():
				break
			if file_name.begins_with("."):
				continue
			var path: String = folder.path_join(file_name)
			if dir.current_is_dir():
				pending.append(path)
				continue
			visited_files += 1
			var lower_name := file_name.to_lower()
			for suffix in suffixes:
				if lower_name.ends_with(suffix):
					result.append(path)
					break
		dir.list_dir_end()
	result.sort()
	return result

func _activate_toolbox_entry(entry: Dictionary) -> void:
	if host._is_studio_editing_locked():
		return
	var action := str(entry.get("action", ""))
	match action:
		"insert_shape":
			host._place_shape_from_ribbon(str(entry.get("value", "Box")))
		"builtin_model":
			var model: Node3D = host._create_builtin_model(
				str(entry.get("value", entry.get("label", ""))),
				{"bobux_ai_generated": false},
				host._get_editor_drop_position(10.0)
			)
			if model != null:
				host._set_editor_selection([model])
				host._refresh_explorer()
				host._show_properties_for_node(model)
				host._commit_editor_history("Insert built-in model")
		"insert_class":
			host._insert_roblox_instance(host._get_selected_editor_node(), str(entry.get("value", "Part")))
		"model_draft":
			var payload: Variant = entry.get("payload", {})
			# Provenance belongs to this UI command, never the asset payload.
			if entry.has("local_model_profile"):
				if payload is Dictionary:
					LocalInsert.insert(host, str(entry.local_model_profile), str(payload.get("draft_id", "")))
			elif payload is Dictionary:
				host._insert_model_draft_into_place(payload as Dictionary)
		"mesh_file":
			host._insert_local_mesh_asset(str(entry.get("path", "")))
		"image_file":
			host._insert_local_image_asset(str(entry.get("path", "")))
		"audio_file":
			host._insert_local_audio_asset(str(entry.get("path", "")))
		"video_file":
			host._insert_local_video_asset(str(entry.get("path", "")))
		"plugin":
			host._open_plugin_manager_dialog()

func _build_toolbox_tab() -> void:
	var toolbox := VBoxContainer.new()
	toolbox.name = "Toolbox"
	toolbox.add_theme_constant_override("separation", 8)
	host.left_panel.add_child(toolbox)

	var search_edit := LineEdit.new()
	search_edit.placeholder_text = "Search catalog..."
	search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbox.add_child(search_edit)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	toolbox.add_child(scroll)

	var items_vbox := VBoxContainer.new()
	scroll.add_child(items_vbox)

	# Load some drafts / catalog items
	var label := Label.new()
	label.text = "Double click / Drag model\r\nto insert into Workspace."
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	items_vbox.add_child(label)
