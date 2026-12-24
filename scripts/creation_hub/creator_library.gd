extends VBoxContainer
## A local-first creator library. Explicitly requested account data lives in
## a separate index and is discarded as soon as the profile/page changes.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const Scripts := preload("res://addons/roblox_studio/toolbox_script_store.gd")
const UI := preload("res://scripts/creation_hub/develop_ui.gd")
const SECTIONS := ["Experiences", "Models", "Avatar Items", "Scripts", "Animation Drafts"]
const ICONS := ["mountain", "box", "person-standing", "file-code-2", "person-standing"]
const DraftIndex := preload("res://addons/roblox_studio/studio_animation_draft_index.gd")
const PAGE := 20
const MUTED := Color("#aeb6c5")
var _host: Node
var _account: String
var _generation: int
var _section := 0
var _offset := 0
var _buttons: Array[Button] = []
var _entries: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _cloud := {}
var _grid := GridContainer.new()
var _search := LineEdit.new()
var _sort := OptionButton.new()
var _location := OptionButton.new()
var _available_width := 280.0
var _refresh: Button
var _count: Label
var _message: Label
var _paging := HBoxContainer.new()
var _prev: Button
var _next: Button
var _empty: Label

func setup(lobby: Node, category: String) -> void:
	name = "CreatorLibrary"
	_host = lobby
	_generation = int(_host._creator_page_generation)
	_account = _identity()
	add_theme_constant_override("separation", 14)
	var title := _text("My Creations", 27)
	title.name = "LibraryTitle"
	add_child(title)
	var tabs := _flow()
	for i in SECTIONS.size():
		var tab := _button(tabs, SECTIONS[i], _choose.bind(i))
		tab.name = "Category%d" % i
		_buttons.append(tab)
	add_child(HSeparator.new())
	var controls := _flow()
	_search.name = "CreationSearch"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(215, 40)
	_search.add_theme_stylebox_override("normal", UI.surface(UI.SIDE, 12, 0, 8, UI.LINE))
	_search.add_theme_stylebox_override("focus", UI.surface(UI.SIDE, 12, 0, 8, UI.LINK))
	_search.text_changed.connect(func(_value: String): _filter())
	_search.text_submitted.connect(func(_value: String):
		if not _filtered.is_empty() and not _filtered[0].cloud: _open(_filtered[0].entry))
	controls.add_child(_search)
	_option(controls, _sort, "CreationSort", ["Recently updated", "Name A to Z", "Name Z to A"])
	_option(controls, _location, "CreationLocation", ["All sources", "On device", "Cloud"])
	var status := _flow()
	_refresh = _button(status, "Refresh cloud", _refresh_cloud)
	_refresh.name = "RefreshCloud"
	_refresh.disabled = not (UserSession.is_logged_in and CloudAPI != null and CloudAPI.is_configured())
	_location.set_item_disabled(2, _refresh.disabled)
	_message = _text("Sign in to load cloud creations." if _refresh.disabled else "Cloud entries load on request.", 14, MUTED)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(_message)
	_count = _text("", 14)
	_count.name = "CreationCount"
	add_child(_count)
	_grid.name = "CreationGrid"
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	add_child(_grid)
	_empty = _text("", 16, MUTED)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(_empty)
	add_child(_paging)
	_prev = _button(_paging, "Previous", _step.bind(-PAGE))
	_next = _button(_paging, "Next", _step.bind(PAGE))
	# Resizing the scroll viewport breaks the GridContainer minimum-size
	# dependency when a desktop layout rotates into portrait.
	resized.connect(_layout)
	_choose(maxi(SECTIONS.find(category), 0))

func layout(width: float) -> void:
	_available_width = width
	_layout()

func _layout() -> void:
	_grid.columns = clampi(floori((_available_width + 14.0) / 305.0), 1, 5)

func _identity() -> String:
	return "%s/%s" % [UserSession.user_id, UserSession.username]

func _valid() -> bool:
	return is_inside_tree() and is_instance_valid(_host) and _generation == _host._creator_page_generation and _account == _identity()

func _choose(i: int) -> void:
	if not _valid(): return
	_section = i
	for index in _buttons.size():
		UI.style_button(_buttons[index], "active" if index == i else "quiet", 11)
	_search.text = ""
	_search.placeholder_text = "Find " + str(SECTIONS[i]).to_lower()
	_location.select(0)
	_location.visible = i < 3
	_refresh.visible = i < 3 and not _location.is_item_disabled(2)
	_message.visible = i < 3
	_message.text = "Sign in to load cloud creations." if _refresh.disabled else "Cloud entries load on request."
	_collect()

func _collect() -> void:
	_entries.clear()
	var local: Array
	match _section:
		0: local = _host._studio_recent_projects()
		1: local = Drafts.list_local("models", true, true)
		2: local = Drafts.list_local("avatar_items", true, true)
		3: local = Scripts.list_local()
		4:
			local = []
			for project in _host._studio_recent_projects(false, true):
				for draft in project.get("animation_drafts", []):
					if not DraftIndex.valid_row(draft): continue
					local.append({"name": draft.name, "category": draft.category, "rig": draft.rig,
						"folder": project.folder, "place": project.name, "modified": project.modified})
					if local.size() >= 1000: break
				if local.size() >= 1000: break
	for data in local: _add(data, false)
	for data in _cloud.get(_section, []): _add(data, true)
	_filter()

func _add(entry: Dictionary, cloud: bool) -> void:
	var title := str(entry.get("name", entry.get("title", "Untitled"))).strip_edges()
	var updated: Variant = entry.get("updated_at", entry.get("_modified", entry.get("modified", 0)))
	var modified := 0
	if str(updated).is_valid_int() or updated is float: modified = int(updated)
	elif str(updated).length() >= 19 and str(updated).substr(10, 1) == "T":
		modified = Time.get_unix_time_from_datetime_string(str(updated).left(19))
	if modified > 99999999999: modified /= 1000
	_entries.append({"entry": entry, "title": title, "cloud": cloud, "modified": modified})

func _filter() -> void:
	_offset = 0
	_filtered.clear()
	var query := _search.text.strip_edges().to_lower()
	for row in _entries:
		if _location.selected == 1 and row.cloud or _location.selected == 2 and not row.cloud: continue
		var text := "%s %s %s %s" % [row.title, row.entry.get("script_type", ""), row.entry.get("attachment_slot", ""), row.entry.get("item_kind", "")]
		if _section == 4: text += " %s %s %s" % [row.entry.category, row.entry.rig, row.entry.place]
		if query.is_empty() or query in text.to_lower(): _filtered.append(row)
	_filtered.sort_custom(func(a: Dictionary, b: Dictionary):
		if _sort.selected == 0 and a.modified != b.modified: return a.modified > b.modified
		var order := str(a.title).naturalnocasecmp_to(str(b.title))
		return order > 0 if _sort.selected == 2 else order < 0)
	_render()

func _step(count: int) -> void:
	_offset += count
	_render()

func _render() -> void:
	for node in _grid.get_children():
		_grid.remove_child(node)
		node.queue_free()
	var end := mini(_filtered.size(), _offset + PAGE)
	_count.text = "%s   ·   %d" % [SECTIONS[_section], _filtered.size()]
	_empty.visible = _filtered.is_empty()
	_empty.text = "No matches. Try another name or source." if not _search.text.is_empty() else "No %s here yet." % str(SECTIONS[_section]).to_lower()
	if _location.selected == 2 and not _cloud.has(_section): _empty.text = "Use Refresh cloud to check your account."
	_paging.visible = _filtered.size() > PAGE
	_prev.disabled = _offset == 0
	_next.disabled = end == _filtered.size()
	if _paging.visible: _count.text += "   /   %d–%d" % [_offset + 1, end]
	for i in range(_offset, end):
		var row := _filtered[i]
		var card: Control
		if row.cloud:
			match _section:
				0: card = _host._create_cloud_place_catalog_card(row.entry)
				1: card = _host._create_model_draft_row(row.entry)
				2: card = _host._create_avatar_item_catalog_card(row.entry)
		else:
			card = _card(row)
		if card != null: _grid.add_child(card)
	_layout()

func _open(entry: Dictionary) -> void:
	if not _valid(): return
	match _section:
		0: _host._open_develop_studio(str(entry.folder))
		1, 2:
			var data := Drafts.read("models" if _section == 1 else "avatar_items", str(entry.draft_id))
			if data.is_empty():
				_message.text = "That draft is no longer available."
				_collect()
			elif _section == 1:
				var problem: String = _host._open_model_editor_page("", data)
				if not problem.is_empty() and _valid():
					_message.text = problem
					_host._studio_overlay.scroll_top()
			else: _host._show_avatar_item_creator_page(data)
		3: _host._open_develop_studio("", str(entry.id))
		4: _host._open_develop_studio(str(entry.folder), "", "res://scenes/place_editor/studio.tscn", "",
			{"name": entry.name, "category": entry.category, "rig": entry.rig})

func _draft_preview(data: Dictionary) -> TextureRect:
	var image := TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size.y = 142
	if _section == 2 and data.get("item_kind") in ["shirt", "pants"]:
		const Template := preload("res://scripts/avatar/avatar_template_processor.gd")
		var record := Drafts.clothing_record(str(data.item_kind), str(data.get("template_file", "")))
		if not record.is_empty():
			var raw: Image
			if record.preview_path != record.path:
				raw = Template.read_stored_png(record.preview_path, Template.PREVIEW_SIZE)
			if raw == null:
				raw = Template.read_stored_png(record.path, Template.OUTPUT_SIZE, str(data.get("template_sha256", "")))
				image.tooltip_text = "Preview missing or damaged. Showing the saved template."
			if raw != null: image.texture = ImageTexture.create_from_image(raw)
		if image.texture == null:
			image.tooltip_text = "Template missing or damaged. Open this draft to choose an image again."
	if image.texture == null and _section in [1, 2] and str(data.get("preview_thumbnail", "")).begins_with("data:image/png;base64,"):
		# Older local records may only have an inline thumbnail. Never fetch
		# an external URL or decode an unbounded image in the gallery.
		const Decoder := preload("res://scripts/avatar/avatar_template_processor.gd")
		var encoded := str(data.preview_thumbnail).get_slice(",", 1)
		if encoded.length() < 12 * 1024 * 1024:
			var png := Decoder._decode_source_image_bytes(Marshalls.base64_to_raw(encoded), "")
			if png != null: image.texture = ImageTexture.create_from_image(png)
	if image.texture == null:
		image.texture = UI.icon(ICONS[_section])
		image.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return image

func _card(row: Dictionary) -> Control:
	var data: Dictionary = row.entry
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.custom_minimum_size.x = 234
	panel.add_theme_stylebox_override("panel", _host._make_creator_panel_style(Color("#20232b"), Color("#343944"), 8))
	var margin := MarginContainer.new()
	for edge in ["top", "bottom", "left", "right"]: margin.add_theme_constant_override("margin_" + edge, 12)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	margin.add_child(stack)
	var cover := PanelContainer.new()
	cover.add_theme_stylebox_override("panel", _host._make_creator_panel_style(Color("#293347"), Color("#293347"), 5))
	stack.add_child(cover)
	if _section == 0:
		UI.picture(cover, str(data.get("preview", "")), 142, str(data.get("template_source", ""))).name = "ExperiencePreview"
	else:
		cover.add_child(_draft_preview(data))
	var title := _text(row.title, 17)
	title.tooltip_text = row.title
	stack.add_child(title)
	var detail := "Local experience"
	match _section:
		1: detail = "Draft  /  %d parts" % data.part_count
		2: detail = "Draft  /  " + (str(data.get("attachment_slot", "Accessory")) if data.item_kind == "model" else str(data.item_kind).capitalize())
		3: detail = "%s  /  Local revision %d" % [data.script_type, int(data.revision)]
		4: detail = "%s  /  %s  /  %s" % [data.category, data.rig, data.place]
	if row.modified > 0: detail += "   ·   " + Time.get_date_string_from_unix_time(int(row.modified))
	stack.add_child(_text(detail, 13, MUTED))
	var controls := HFlowContainer.new()
	stack.add_child(controls)
	var button := _button(controls, ["Edit in Studio", "Edit draft", "Edit draft", "Open in Toolbox", "Preview in Studio"][_section], _open.bind(data), true)
	button.name = "OpenLocal"
	if _section == 0:
		var move := _button(controls, "Archive", func():
			if not _valid(): return
			if not Drafts.archive_project(str(data.folder), true):
				_message.text = "Cannot update the archive. Your experience was not changed."
				return
			_message.text = "Moved to Archive on this device. Restore it from the Archive page."
			_offset = 0
			_collect())
		move.name = "ToggleArchive"
		move.tooltip_text = "Change local visibility only. No deletion or cloud changes."
	if _section == 1:
		_button(controls, "Open in Toolbox", func():
			if _valid(): _host._open_develop_studio("", "", "res://scenes/place_editor/studio.tscn", data.draft_id)).name = "OpenModelToolbox"
		_button(controls, "Fit to avatar", func():
			if _valid(): _host._show_avatar_item_creator_page({"model_draft_id": data.draft_id})).name = "FitToAvatar"
	return panel

func _refresh_cloud() -> void:
	if not _valid() or _refresh.disabled: return
	_refresh.disabled = true
	_message.text = "Loading account creations…"
	var result: Dictionary = await CloudAPI.fetch_my_creations()
	if not _valid(): return
	var owner: Dictionary = await CloudAPI.fetch_avatar_marketplace_items(240, true, true)
	if not _valid(): return
	_refresh.disabled = false
	var ok := bool(result.get("ok", false)) and result.get("data") is Dictionary
	var owner_ok := bool(owner.get("ok", false))
	if not ok and not owner_ok:
		_message.text = "Cloud unavailable. Your local drafts are still here."
		return
	var payload: Dictionary = result.data if ok else {}
	var remote := {}
	for i in 3:
		if i != 2 and not ok: continue
		var rows: Variant = payload.get(["maps", "models", "avatar_items"][i], [])
		var items: Array = rows.duplicate() if rows is Array else []
		if i == 2 and owner_ok: items.append_array(_host._extract_response_array(owner))
		var seen := {}
		remote[i] = []
		for value in items:
			if not value is Dictionary: continue
			var entry: Dictionary = value.duplicate()
			var id := str(entry.get("id", entry.get("item_id", entry.get("map_id", "")))).strip_edges()
			if id.is_empty() or seen.has(id): continue
			if i == 0 and _host._should_hide_discover_entry(_host._make_game_entry_from_cloud_map(entry)): continue
			if i == 1: entry["publish_state"] = "cloud"
			seen[id] = true
			remote[i].append(entry)
	_cloud.merge(remote, true)
	_message.text = "Cloud refreshed." if ok and owner_ok else "Some cloud entries could not load."
	_collect()

func _flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	add_child(flow)
	return flow

func _text(value: String, points: int, tint := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = value
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	return label

func _button(container: Control, title: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	button.set_meta("classic_flat", true)
	button.add_theme_font_size_override("font_size", 14)
	UI.style_button(button, "primary" if primary else "neutral", 11)
	button.pressed.connect(action)
	container.add_child(button)
	return button

func _option(container: Control, option: OptionButton, code: String, choices: Array) -> void:
	option.name = code
	for title in choices: option.add_item(title)
	UI.style_button(option, "neutral")
	option.custom_minimum_size = Vector2(146, 40)
	option.add_theme_font_size_override("font_size", 14)
	option.item_selected.connect(func(_i: int): _filter())
	container.add_child(option)
