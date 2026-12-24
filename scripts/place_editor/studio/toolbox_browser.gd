extends "res://scripts/place_editor/studio/controller.gd"

const LocalInsert := preload("res://addons/roblox_studio/studio_local_model_insert.gd")
const Published := preload("res://addons/roblox_studio/toolbox_published_models.gd")

func _set_item_icon(item: TreeItem, type_name: String) -> void:
	var icon: Texture2D = null
	if host.explorer_tree.has_theme_icon(type_name, "EditorIcons"):
		icon = host.explorer_tree.get_theme_icon(type_name, "EditorIcons")
	elif type_name == "Workspace":
		icon = host.explorer_tree.get_theme_icon("Node3D", "EditorIcons") if host.explorer_tree.has_theme_icon("Node3D", "EditorIcons") else null
	elif type_name == "Folder" or type_name == "Model":
		icon = host.explorer_tree.get_theme_icon("Folder", "EditorIcons") if host.explorer_tree.has_theme_icon("Folder", "EditorIcons") else null
	elif type_name == "Script" or type_name == "LocalScript" or type_name == "ModuleScript":
		icon = host.explorer_tree.get_theme_icon("Script", "EditorIcons") if host.explorer_tree.has_theme_icon("Script", "EditorIcons") else null

	if icon:
		item.set_icon(0, icon)

func _published_preview() -> Published:
	if not is_instance_valid(host.toolbox_content_tabs): return null
	return host.toolbox_content_tabs.get_node_or_null("Toolbox/PublishedModels") as Published

func _open_toolbox_dialog() -> void:
	if host.toolbox_dialog != null and is_instance_valid(host.toolbox_dialog):
		host.toolbox_dialog.queue_free()
	host.toolbox_dialog = AcceptDialog.new()
	host.toolbox_dialog.title = "Toolbox"
	host.toolbox_dialog.ok_button_text = "Close"
	host.add_child(host.toolbox_dialog)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(720, 500)
	root.add_theme_constant_override("separation", 8)
	host.toolbox_dialog.add_child(root)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)

	var models_page := VBoxContainer.new()
	models_page.name = "Models"
	models_page.add_theme_constant_override("separation", 8)
	tabs.add_child(models_page)
	var search := LineEdit.new()
	search.name = "ToolboxModelSearch"
	search.clear_button_enabled = true
	search.placeholder_text = "Search Toolbox"
	search.custom_minimum_size = Vector2(0, 28)
	search.add_theme_stylebox_override("normal", host._studio_line_edit_style())
	models_page.add_child(search)
	var builtin_grid := GridContainer.new()
	builtin_grid.columns = 4
	builtin_grid.add_theme_constant_override("h_separation", 8)
	builtin_grid.add_theme_constant_override("v_separation", 8)
	models_page.add_child(builtin_grid)
	for builtin in [
		["Part", "Box"],
		["WedgePart", "Wedge"],
		["Cylinder", "Cylinder"],
		["Cone", "Cone"],
		["Sphere", "Sphere"],
		["SpawnLocation", "Spawn"],
		["Checkpoint", "Checkpoint"],
		["Teleport", "Teleport"],
		["R6 Character", "Character"],
		["Coin", "Coin"],
		["Tree", "Tree"],
		["Crate", "Crate"],
		["Chair", "Chair"],
		["Table", "Table"],
		["Lamp", "Lamp"],
		["Door", "Door"],
		["Ladder", "Ladder"],
		["Arch", "Arch"],
		["Stairs", "Stairs"],
		["Hammer", "Hammer"]
	]:
		builtin_grid.add_child(_create_toolbox_builtin_card(str(builtin[0]), str(builtin[1])))

	var model_scroll := ScrollContainer.new()
	model_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	model_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	models_page.add_child(model_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	model_scroll.add_child(list)
	var drafts_label := Label.new()
	drafts_label.text = "My Models and Marketplace"
	drafts_label.add_theme_font_size_override("font_size", 12)
	drafts_label.add_theme_color_override("font_color", Color("#333333"))
	list.add_child(drafts_label)
	search.text_changed.connect(_filter_toolbox_models.bind(builtin_grid, list))

	for tab_name in ["Decals", "Meshes", "Audio", "Video", "Plugins"]:
		var page := VBoxContainer.new()
		page.name = tab_name
		page.add_theme_constant_override("separation", 8)
		var tab_search := LineEdit.new()
		tab_search.name = "Search" + tab_name
		tab_search.clear_button_enabled = true
		tab_search.placeholder_text = "Search %s" % tab_name
		tab_search.custom_minimum_size = Vector2(0, 28)
		tab_search.add_theme_stylebox_override("normal", host._studio_line_edit_style())
		page.add_child(tab_search)
		var asset_list := ItemList.new()
		asset_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var asset_entries: Array[Dictionary] = host._get_toolbox_entries(tab_name)
		_filter_toolbox_files("", asset_list, asset_entries)
		tab_search.text_changed.connect(_filter_toolbox_files.bind(asset_list, asset_entries))
		asset_list.item_activated.connect(host._on_assets_dialog_item_activated.bind(asset_list))
		page.add_child(asset_list)
		tabs.add_child(page)

	var entries: Array[Dictionary] = []
	var seen_model_ids: Dictionary = {}
	var profile := LocalInsert.profile()
	for draft_entry in host._load_local_model_draft_entries():
		var local_identity: String = host._studio_model_identity(draft_entry)
		if not local_identity.is_empty():
			seen_model_ids[local_identity] = true
		entries.append(draft_entry)
	var local_count := entries.size()
	# Only observe the existing explicit classic-dialog request, before the
	# mixed list gains local drafts or synthetic publish_state labels.
	var preview := _published_preview()
	var ticket := preview.observe_loading() if preview != null else -1
	if CloudAPI != null and CloudAPI.is_configured():
		var dialog: AcceptDialog = host.toolbox_dialog
		var cloud_response: Dictionary = await CloudAPI.fetch_marketplace_models(96, true, false)
		if not is_instance_valid(dialog) or not is_instance_valid(host) or host.toolbox_dialog != dialog or dialog.is_queued_for_deletion():
			if is_instance_valid(preview): preview.observe_result(ticket, {})
			return
		if is_instance_valid(preview): preview.observe_result(ticket, cloud_response)
		if bool(cloud_response.get("ok", false)):
			for cloud_variant in host._extract_toolbox_response_array(cloud_response):
				if not (cloud_variant is Dictionary):
					continue
				var cloud_entry: Dictionary = (cloud_variant as Dictionary).duplicate(true)
				cloud_entry["publish_state"] = "cloud"
				var cloud_identity: String = host._studio_model_identity(cloud_entry)
				if not cloud_identity.is_empty() and seen_model_ids.has(cloud_identity):
					continue
				if not cloud_identity.is_empty():
					seen_model_ids[cloud_identity] = true
				entries.append(cloud_entry)
		elif host.toolbar_status_label:
			host.toolbar_status_label.text = "Toolbox cloud load failed: %s" % str(cloud_response.get("error", "Unknown error"))
	elif is_instance_valid(preview):
		preview.observe_result(ticket, {})
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "No model drafts or marketplace models yet."
		list.add_child(empty)
	for index in entries.size():
		var entry := entries[index]
		# Cloud rows may carry the same draft_id or arbitrary metadata.
		var card := _create_toolbox_model_row(entry, profile if index < local_count else "")
		card.set_meta("search_text", ("%s %s %s %s %s" % [entry.get("name", ""), entry.get("id", ""),
			entry.get("draft_id", ""), entry.get("owner_username", entry.get("owner_name", "")), entry.get("description", "")]).to_lower())
		list.add_child(card)
	_filter_toolbox_models(search.text, builtin_grid, list)
	host.toolbox_dialog.popup_centered(Vector2i(760, 560))

func _filter_toolbox_models(text: String, grid: GridContainer, list: VBoxContainer) -> void:
	var query := text.strip_edges().to_lower()
	for card: Button in grid.get_children():
		card.visible = query.is_empty() or query in card.tooltip_text.trim_prefix("Insert ").to_lower()
	var matching := 0
	for row: Control in list.get_children():
		if row.has_meta("search_text"):
			row.visible = query.is_empty() or query in str(row.get_meta("search_text"))
			matching += int(row.visible)
	if list.get_child_count() and list.get_child(0) is Label:
		list.get_child(0).text = "My Models and Marketplace" if query.is_empty() else "Matching saved models: %d" % matching

func _filter_toolbox_files(text: String, items: ItemList, entries: Array[Dictionary]) -> void:
	var query := text.strip_edges().to_lower()
	items.clear()
	for entry in entries:
		var label := str(entry.get("label", "Asset"))
		var hint := str(entry.get("path", entry.get("description", label)))
		if not query.is_empty() and not query in (label + " " + hint).to_lower():
			continue
		var i := items.add_item(label, host._get_toolbar_icon(str(entry.get("icon", "Assets")), Color("#34373C")))
		items.set_item_metadata(i, entry)
		items.set_item_tooltip(i, hint)
	if items.item_count == 0:
		items.add_item("No matching project assets")
		items.set_item_disabled(0, true)

func _create_toolbox_builtin_card(title: String, shape_name: String) -> Control:
	var card := Button.new()
	card.custom_minimum_size = Vector2(150, 92)
	card.tooltip_text = "Insert " + title
	host._style_white_button(card)
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 6
	vbox.offset_top = 5
	vbox.offset_right = -6
	vbox.offset_bottom = -5
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(0, 42)
	preview.texture = _get_toolbox_preview_icon(title, shape_name)
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(preview)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color("#333333"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(label)
	card.pressed.connect(func() -> void:
		_insert_toolbox_builtin(shape_name)
	)
	return card

func _insert_toolbox_builtin(shape_name: String) -> void:
	if host._is_studio_editing_locked():
		return
	if shape_name == "Character":
		host._insert_character_placeholder()
	elif shape_name in ["Coin", "Tree", "Crate", "Chair", "Table", "Lamp", "Door", "Ladder", "Arch", "Stairs", "Hammer"]:
		var model: Node3D = host._create_builtin_model(shape_name, {"bobux_ai_generated": false}, host._get_editor_drop_position(10.0))
		if model != null:
			host._set_editor_selection([model])
			host._refresh_explorer()
			host._show_properties_for_node(model)
			preload("res://addons/roblox_studio/studio_part_placement.gd").record(host, model, "Insert built-in model")
	else:
		host._place_shape_from_ribbon(shape_name)
	if host.toolbox_dialog != null and is_instance_valid(host.toolbox_dialog):
		host.toolbox_dialog.hide()

func _get_toolbox_preview_icon(title: String, shape_name: String) -> Texture2D:
	var key := "toolbox:%s:%s" % [title, shape_name]
	if host.studio_toolbar_icon_cache.has(key):
		return host.studio_toolbar_icon_cache[key]
	var image := Image.create_empty(96, 44, false, Image.FORMAT_RGBA8)
	image.fill(Color("#F6F8FA"))
	var primary := Color("#6FA8DC")
	match shape_name:
		"Character":
			primary = Color("#6FBF73")
		"Spawn", "Checkpoint", "Teleport":
			primary = Color("#8FD18F")
		"Wedge":
			primary = Color("#B38BFA")
		"Cylinder", "Cone", "Sphere":
			primary = Color("#77B7E5")
	for y in range(36, 40):
		for x in range(14, 82):
			image.set_pixel(x, y, Color(0, 0, 0, 0.08))
	match shape_name:
		"Sphere":
			host._draw_icon_circle(image, Vector2i(48, 22), 14, primary)
			host._draw_icon_circle(image, Vector2i(43, 17), 5, primary.lightened(0.45))
		"Cylinder":
			host._draw_icon_rect(image, Rect2i(34, 14, 28, 20), primary, true)
			host._draw_icon_circle(image, Vector2i(48, 14), 14, primary.lightened(0.12))
			host._draw_icon_circle(image, Vector2i(48, 34), 14, primary.darkened(0.12))
		"Cone":
			host._draw_icon_triangle(image, Vector2i(48, 7), Vector2i(31, 35), Vector2i(65, 35), primary)
			host._draw_icon_line(image, Vector2i(31, 35), Vector2i(65, 35), primary.darkened(0.25))
		"Wedge":
			host._draw_icon_triangle(image, Vector2i(30, 34), Vector2i(66, 34), Vector2i(66, 12), primary)
			host._draw_icon_line(image, Vector2i(30, 34), Vector2i(66, 12), primary.darkened(0.35))
		"Character":
			host._draw_icon_circle(image, Vector2i(48, 10), 5, Color("#F4C542"))
			host._draw_icon_rect(image, Rect2i(39, 16, 18, 14), Color("#2E77BB"), true)
			host._draw_icon_rect(image, Rect2i(31, 17, 7, 13), Color("#F4C542"), true)
			host._draw_icon_rect(image, Rect2i(58, 17, 7, 13), Color("#F4C542"), true)
			host._draw_icon_rect(image, Rect2i(40, 31, 7, 9), Color("#4BAE32"), true)
			host._draw_icon_rect(image, Rect2i(49, 31, 7, 9), Color("#4BAE32"), true)
		_:
			host._draw_icon_rect(image, Rect2i(31, 12, 34, 22), primary, true)
			host._draw_icon_line(image, Vector2i(31, 12), Vector2i(42, 5), primary.lightened(0.35))
			host._draw_icon_line(image, Vector2i(65, 12), Vector2i(76, 5), primary.lightened(0.25))
			host._draw_icon_line(image, Vector2i(42, 5), Vector2i(76, 5), primary.lightened(0.35))
	var tex := ImageTexture.create_from_image(image)
	host.studio_toolbar_icon_cache[key] = tex
	return tex

func _create_toolbox_model_row(entry: Dictionary, local_profile := "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 82)
	var preview_panel := Panel.new()
	preview_panel.custom_minimum_size = Vector2(72, 72)
	preview_panel.add_theme_stylebox_override("panel", host._studio_panel_style(Color("#F5F6F7"), Color("#D4D6D9"), 1, 2))
	row.add_child(preview_panel)
	var thumbnail: String = host._resolve_toolbox_model_thumbnail(entry)
	if not thumbnail.is_empty():
		CatalogBuilder._apply_item_thumbnail_async(host, thumbnail, preview_panel)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	row.add_child(title_box)
	var title := Label.new()
	title.text = str(entry.get("name", entry.get("draft_id", "Model Draft"))).strip_edges()
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", 13)
	title_box.add_child(title)
	var author := Label.new()
	author.text = "by %s" % str(entry.get("owner_username", entry.get("owner_name", UserSession.username))).strip_edges()
	author.clip_text = true
	author.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	author.add_theme_font_size_override("font_size", 10)
	author.add_theme_color_override("font_color", Color("#666A70"))
	title_box.add_child(author)
	var state := Label.new()
	state.text = "Published model" if str(entry.get("publish_state", "")).to_lower() == "cloud" else "Saved model draft"
	state.add_theme_font_size_override("font_size", 10)
	state.add_theme_color_override("font_color", Color("#777B80"))
	title_box.add_child(state)
	var insert_btn := Button.new()
	insert_btn.text = "Insert"
	insert_btn.custom_minimum_size = Vector2(96, 34)
	insert_btn.pressed.connect(func() -> void:
		if local_profile.is_empty():
			_insert_model_draft_into_place(entry)
		else:
			var result := LocalInsert.insert(host, local_profile, str(entry.get("draft_id", "")))
			if result.has("error"):
				insert_btn.tooltip_text = result.error
				return
		if host.toolbox_dialog != null:
			host.toolbox_dialog.hide()
	)
	row.add_child(insert_btn)
	var details_btn := Button.new()
	details_btn.text = "Details"
	details_btn.custom_minimum_size = Vector2(86, 34)
	details_btn.pressed.connect(func() -> void:
		_show_toolbox_model_details(entry)
	)
	row.add_child(details_btn)
	var get_btn := Button.new()
	var published := str(entry.get("publish_state", "")).to_lower() == "cloud"
	get_btn.visible = published
	get_btn.text = "Get"
	get_btn.custom_minimum_size = Vector2(68, 34)
	get_btn.disabled = str(entry.get("id", "")).strip_edges().is_empty()
	get_btn.pressed.connect(func() -> void:
		get_btn.disabled = true
		var result: Dictionary = await CloudAPI.get_catalog_item(str(entry.get("id", "")).strip_edges(), "model")
		get_btn.text = "Owned" if bool(result.get("ok", false)) else "Retry"
		get_btn.disabled = bool(result.get("ok", false))
	)
	row.add_child(get_btn)
	var like_btn := Button.new()
	like_btn.visible = published
	like_btn.text = "Like"
	like_btn.custom_minimum_size = Vector2(68, 34)
	like_btn.disabled = str(entry.get("id", "")).strip_edges().is_empty()
	like_btn.pressed.connect(func() -> void:
		like_btn.disabled = true
		var result: Dictionary = await CloudAPI.like_catalog_asset("model", str(entry.get("id", "")).strip_edges())
		like_btn.text = "Liked" if bool(result.get("ok", false)) else "Retry"
		like_btn.disabled = bool(result.get("ok", false))
	)
	row.add_child(like_btn)
	return row

func _show_toolbox_model_details(entry: Dictionary) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = str(entry.get("name", "Model Details")).strip_edges()
	dialog.ok_button_text = "Close"
	host.add_child(dialog)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(440, 260)
	root.add_theme_constant_override("separation", 8)
	dialog.add_child(root)
	var name_label := Label.new()
	name_label.text = str(entry.get("name", "Untitled Model")).strip_edges()
	name_label.add_theme_font_size_override("font_size", 22)
	root.add_child(name_label)
	var author := Label.new()
	author.text = "By %s" % str(entry.get("owner_name", "Unknown")).strip_edges()
	author.add_theme_color_override("font_color", Color(0.25, 0.55, 0.85))
	root.add_child(author)
	var description := Label.new()
	description.text = str(entry.get("description", "No description yet.")).strip_edges()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(description)
	var stats := Label.new()
	stats.text = "%s · %d like(s) · %d use(s)" % [
		str(entry.get("visibility", "public")).capitalize(),
		int(entry.get("likes_count", 0)),
		int(entry.get("uses_count", 0))
	]
	stats.add_theme_color_override("font_color", Color(0.58, 0.58, 0.58))
	root.add_child(stats)
	dialog.popup_centered(Vector2i(500, 320))

func _insert_model_draft_into_place(entry: Dictionary) -> void:
	if host._is_studio_editing_locked():
		return
	var source_entry: Dictionary = host._toolbox_model_data_from_entry(entry)
	var exact_source_path: String = await host._resolve_model_source_path(entry, source_entry)
	if not exact_source_path.is_empty() and host._insert_exact_model_source(entry, source_entry, exact_source_path):
		return
	var parts: Array = host._toolbox_extract_parts_from_model_data(source_entry)
	if parts.is_empty():
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "This model has no placeable parts. Re-publish it with the updated Model Editor."
		return
	var parent_node: Node3D = host.placement_parent if host.placement_parent else host
	var inserted_blocks: Array[Node3D] = []
	var source_pivot: Vector3 = host._calculate_model_parts_pivot(parts)
	var paste_offset: Vector3 = host._get_editor_drop_position(10.0) - source_pivot
	for part_variant in parts:
		if not (part_variant is Dictionary):
			continue
		var block_data: Dictionary = host._model_part_to_studio_block(part_variant as Dictionary)
		var block: MeshInstance3D = host._create_block_from_clipboard(block_data, paste_offset)
		if block == null:
			continue
		block.set_meta("toolbox_model_draft", str(entry.get("draft_id", entry.get("id", ""))))
		parent_node.add_child(block)
		inserted_blocks.append(block)
	if inserted_blocks.is_empty():
		if host.toolbar_status_label:
			host.toolbar_status_label.text = "Could not insert this model draft."
		return
	host._set_selection(inserted_blocks)
	host._commit_editor_history("Insert model draft")
	if host.toolbar_status_label:
		host.toolbar_status_label.text = "Inserted model: %s" % str(entry.get("name", entry.get("draft_id", "Model")))
