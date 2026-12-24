class_name CatalogBuilder
extends RefCounted

const CATALOG_CARD_WIDTH := 162
const CATALOG_CARD_HEIGHT := 230
const CATALOG_THUMBNAIL_SIZE := 152
const THUMBNAIL_RENDERER := preload("res://scripts/lobby/catalog_thumbnail_renderer.gd")
const VIRTUAL_GRID := preload("res://scripts/lobby/catalog_virtual_grid.gd")
const EVENT_DATA := preload("res://scripts/ui/halloween_event_data.gd")

static func build(lobby: Control) -> void:
	var tabs = lobby.get_node_or_null("%MainTabs")
	if not tabs: return
	
	var catalog_view = tabs.get_node_or_null("CatalogView")
	if not catalog_view:
		catalog_view = ScrollContainer.new()
		catalog_view.name = "CatalogView"
		tabs.add_child(catalog_view)
	var page_style := StyleBoxFlat.new()
	page_style.bg_color = Color.WHITE
	catalog_view.add_theme_stylebox_override("panel", page_style)
	catalog_view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	catalog_view.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	catalog_view.scroll_deadzone = 8
	catalog_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		
	# Clear existing
	for child in catalog_view.get_children():
		catalog_view.remove_child(child)
		child.queue_free()
		
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_view.add_child(margin)
	
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 20)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(root)
	# Header Row (Title + Search)
	var header_hbox := BoxContainer.new()
	root.add_child(header_hbox)
	
	var title_lbl := Label.new()
	title_lbl.text = "Catalog"
	title_lbl.add_theme_color_override("font_color", Color("#333333"))
	title_lbl.add_theme_font_size_override("font_size", 28)
	header_hbox.add_child(title_lbl)
	
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(spacer)
	
	var search_box := LineEdit.new()
	search_box.name = "CatalogSearch"
	search_box.custom_minimum_size.x = 250
	search_box.placeholder_text = ""
	var _s_style = StyleBoxFlat.new()
	_s_style.border_width_left = 1; _s_style.border_width_top = 1
	_s_style.border_width_right = 1; _s_style.border_width_bottom = 1
	_s_style.border_color = Color("#DDDDDD")
	_s_style.bg_color = Color.WHITE
	search_box.add_theme_stylebox_override("normal", _s_style)
	header_hbox.add_child(search_box)
	
	var cat_opt := OptionButton.new()
	for option_name in ["All", "Shirts", "Pants", "Accessories", "Models"]:
		cat_opt.add_item(option_name)
	cat_opt.select(0)
	header_hbox.add_child(cat_opt)
	
	var btn_search := Button.new()
	btn_search.text = "Search"
	header_hbox.add_child(btn_search)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.tooltip_text = "Reload current item prices and ownership from the server."
	refresh_btn.pressed.connect(func(): build(lobby))
	header_hbox.add_child(refresh_btn)
	
	# Main Content Area
	var content_hbox := BoxContainer.new()
	content_hbox.add_theme_constant_override("separation", 20)
	root.add_child(content_hbox)
	
	# Left Sidebar
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size.x = 145
	content_hbox.add_child(left_col)
	
	var nav_title_bg := ColorRect.new()
	nav_title_bg.color = Color("#666666")
	nav_title_bg.custom_minimum_size.y = 30
	left_col.add_child(nav_title_bg)
	
	var nav_title := Label.new()
	nav_title.text = " Browse by\n Category"
	nav_title.add_theme_color_override("font_color", Color.WHITE)
	nav_title.add_theme_font_size_override("font_size", 12)
	nav_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	nav_title_bg.add_child(nav_title)
	
	var sub_panel := PanelContainer.new()
	var sp_style := StyleBoxFlat.new()
	sp_style.bg_color = Color("#F8F8F8")
	sp_style.border_color = Color("#DDDDDD")
	sp_style.border_width_left = 1; sp_style.border_width_top = 0
	sp_style.border_width_right = 1; sp_style.border_width_bottom = 1
	sub_panel.add_theme_stylebox_override("panel", sp_style)
	left_col.add_child(sub_panel)
	
	var sub_vbox := VBoxContainer.new()
	sub_panel.add_child(sub_vbox)
	
	var section_buttons: Dictionary = {}
	for cat in ["All", "Shirts", "Pants", "Accessories", "Models"]:
		var btn := Button.new()
		btn.text = cat
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var b_st := StyleBoxEmpty.new()
		b_st.content_margin_left = 8; b_st.content_margin_top = 6; b_st.content_margin_bottom = 6
		btn.add_theme_stylebox_override("normal", b_st)
		btn.add_theme_stylebox_override("hover", b_st)
		btn.add_theme_color_override("font_color", Color("#0074BD"))
		sub_vbox.add_child(btn)
		section_buttons[cat] = btn
		
		if cat != "Items":
			var sep = ColorRect.new()
			sep.custom_minimum_size.y = 1
			sep.color = Color("#DDDDDD")
			sub_vbox.add_child(sep)
			
	var legend_lbl = Label.new()
	legend_lbl.text = "▼ Legend"
	legend_lbl.add_theme_color_override("font_color", Color("#333333"))
	legend_lbl.add_theme_font_size_override("font_size", 12)
	left_col.add_child(legend_lbl)
	legend_lbl.text = "Player-created avatar items"
	legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend_lbl.add_theme_color_override("font_color", Color("#666666"))
	
	# Right Content (Featured Items on Bobux)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 20)
	content_hbox.add_child(right_col)
	
	var top_hdr := BoxContainer.new()
	right_col.add_child(top_hdr)
	
	var rh_title = Label.new()
	rh_title.text = "Items on BOBUX"
	rh_title.add_theme_color_override("font_color", Color("#333333"))
	rh_title.add_theme_font_size_override("font_size", 22)
	top_hdr.add_child(rh_title)
	
	var sp_2 = Control.new()
	sp_2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hdr.add_child(sp_2)
	
	var hint := Label.new()
	hint.text = "Get items to add them to your wardrobe."
	hint.add_theme_color_override("font_color", Color("#777777"))
	hint.add_theme_font_size_override("font_size", 12)
	top_hdr.add_child(hint)
	var buy_boblox := Button.new()
	buy_boblox.text = "Buy Boblox"
	buy_boblox.add_theme_color_override("font_color", Color.WHITE)
	var buy_style := StyleBoxFlat.new()
	buy_style.bg_color = Color("#008a27")
	buy_style.content_margin_left = 12
	buy_style.content_margin_right = 12
	buy_style.content_margin_top = 8
	buy_style.content_margin_bottom = 8
	buy_boblox.add_theme_stylebox_override("normal", buy_style)
	buy_boblox.pressed.connect(func(): lobby.call("_open_boblox_shop", 1))
	top_hdr.add_child(buy_boblox)
	
	var content_area := VBoxContainer.new()
	content_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_child(content_area)
	
	var resize := func():
		if not is_instance_valid(margin): return
		var narrow: bool = catalog_view.size.x < 760
		header_hbox.vertical = narrow
		content_hbox.vertical = narrow
		left_col.visible = not narrow
		hint.visible = catalog_view.size.x > 1100
		top_hdr.vertical = narrow
		var inset := maxi(16, int((catalog_view.size.x - 1100) / 2))
		margin.add_theme_constant_override("margin_left", inset)
		margin.add_theme_constant_override("margin_right", inset)
	catalog_view.resized.connect(resize)
	margin.tree_exiting.connect(func():
		if catalog_view.resized.is_connected(resize): catalog_view.resized.disconnect(resize)
	)
	resize.call()
	_load_catalog(lobby, content_area, cat_opt, search_box, btn_search, section_buttons)

static func winter_item(item: Dictionary) -> bool:
	var data: Dictionary = item.data if item.get("data") is Dictionary else {}
	return str(item.get("winterfest_kind",data.get("winterfest_reward",""))) in ["snowman","christmas","head"]

static func limited_badge(halloween: bool = false, compact: bool = false, winter := false) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "HalloweenBadge" if halloween else "LimitedBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("57301a") if halloween else Color("399341")
	style.border_color = Color("ffab4c") if halloween else Color("b2dc8c")
	if winter:
		badge.name = "WinterfestBadge"
		style.bg_color = Color("134a70")
		style.border_color = Color("85e7ff")
		style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.content_margin_left = 6 if compact else 8
	style.content_margin_right = 6 if compact else 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	badge.add_theme_stylebox_override("panel", style)
	var text := Label.new()
	text.text = "Winterfest 2026" if winter else ("Halloween 2026" if halloween else "LIMITED")
	text.add_theme_font_size_override("font_size", 10 if compact else 12)
	text.add_theme_color_override("font_color", Color.WHITE)
	badge.add_child(text)
	badge.set_meta("seasonal_preserve_color", true)
	badge.set_meta("seasonal_ignore", true)
	text.set_meta("seasonal_preserve_color", true)
	return badge

static func _load_catalog(lobby: Node, container: Node, cat_opt: OptionButton, search_box: LineEdit, btn_search: Button, section_buttons: Dictionary) -> void:
	# Show loading
	var loading_lbl := Label.new()
	loading_lbl.text = "Loading Catalog..."
	loading_lbl.add_theme_color_override("font_color", Color("#888888"))
	loading_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	container.add_child(loading_lbl)
	
	var cloud_api = lobby.get_node_or_null("/root/CloudAPI")
	if cloud_api == null or not cloud_api.is_configured():
		loading_lbl.text = "Cloud not connected."
		return
		
	var result: Dictionary
	var avatar_items_result: Dictionary = {"ok": false, "data": []}
	var models_result: Dictionary = {"ok": false, "data": []}
	if lobby.has_meta("catalog_preview_items"):
		result = {"ok": true, "data": lobby.get_meta("catalog_preview_items")}
	else:
		result = await cloud_api.fetch_catalog_items()
		if cloud_api.has_method("fetch_avatar_marketplace_items"):
			avatar_items_result = await cloud_api.fetch_avatar_marketplace_items(200, true, false)
		models_result = await cloud_api.fetch_marketplace_models(200, true, false)
	if not is_instance_valid(container): return
	
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
		
	if not result.get("ok", false) and not avatar_items_result.get("ok", false) and not models_result.get("ok", false):
		var err_lbl := Label.new()
		err_lbl.text = "Failed to load catalog: " + str(result.get("error", "Unknown error"))
		container.add_child(err_lbl)
		return
		
	var items: Array = []
	var winter_ids: Dictionary = {}
	var winterfest := preload("res://maps/winterfest/layout.gd")
	if winterfest.active() and not winterfest.preview() and cloud_api.has_authenticated_session():
		var winter_result: Dictionary = await cloud_api.fetch_winterfest_event()
		if not is_instance_valid(container): return
		var winter_data: Dictionary = winter_result.get("data", {}) if winter_result.get("data", {}) is Dictionary else {}
		for reward: Dictionary in winter_data.get("items", []):
			var catalog_id := str(reward.get("id", ""))
			reward["item_id"] = catalog_id
			reward["asset_type"] = "avatar_item"
			winter_ids[catalog_id] = true
			if reward.get("winterfest_kind") == "head" and not reward.get("owned",false): continue
			items.append(reward)
	for model in _extract_array_payload(models_result):
		if model is Dictionary:
			var model_item: Dictionary = model.duplicate(true)
			model_item["asset_type"] = "model"
			items.append(model_item)
	for legacy_variant in result.get("data", []):
		if not (legacy_variant is Dictionary):
			continue
		var legacy_item: Dictionary = legacy_variant
		var legacy_id := str(legacy_item.get("item_id", legacy_item.get("id", ""))).strip_edges()
		var legacy_type := str(legacy_item.get("asset_type", "")).strip_edges()
		if legacy_id in ["classic_head", "blue_torso", "green_legs"] or legacy_type == "part" or winter_ids.has(legacy_id):
			continue
		items.append(legacy_item)
	if bool(avatar_items_result.get("ok", false)):
		for avatar_item_variant in _extract_array_payload(avatar_items_result):
			if not (avatar_item_variant is Dictionary):
				continue
			var avatar_item: Dictionary = avatar_item_variant
			if str(avatar_item.get("id", "")).begins_with("event_halloween_2026_") or winter_ids.has(str(avatar_item.get("id", ""))): continue
			var normalized := avatar_item.duplicate(true)
			normalized["item_id"] = str(avatar_item.get("id", ""))
			normalized["asset_type"] = "avatar_item"
			items.append(normalized)
	var known_avatar_item_ids: Dictionary = {}
	for item_variant in items:
		if item_variant is Dictionary:
			var known_id := str((item_variant as Dictionary).get("item_id", (item_variant as Dictionary).get("id", ""))).strip_edges()
			if not known_id.is_empty():
				known_avatar_item_ids[known_id] = true
	for local_avatar_item in _extract_session_avatar_item_payloads():
		var local_id := str(local_avatar_item.get("id", local_avatar_item.get("item_id", ""))).strip_edges()
		if local_id.begins_with("event_halloween_2026_"): continue
		if local_id.is_empty() or bool(known_avatar_item_ids.get(local_id, false)):
			continue
		local_avatar_item["id"] = local_id
		local_avatar_item["item_id"] = local_id
		local_avatar_item["asset_type"] = str(local_avatar_item.get("asset_type", "avatar_item"))
		local_avatar_item["owned"] = true
		items.append(local_avatar_item)
		known_avatar_item_ids[local_id] = true
	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No catalog items found in the database."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		container.add_child(empty_lbl)
		return
		
	# Preserve the server's section order while removing duplicate IDs from
	# legacy and marketplace results. Prefer the authoritative priced row.
	var unique_items: Array = []
	var seen_ids: Dictionary = {}
	for value in items:
		if not value is Dictionary: continue
		var key := _catalog_item_key(value)
		if key.ends_with(":") or not seen_ids.has(key):
			if not key.ends_with(":"): seen_ids[key] = unique_items.size()
			unique_items.append(value)
		elif value.has("price_robux"):
			unique_items[int(seen_ids[key])] = value
	items = unique_items
	var scroll_node: Node = container
	while scroll_node != null and not scroll_node is ScrollContainer:
		scroll_node = scroll_node.get_parent()
	var scroll := scroll_node as ScrollContainer
	if scroll == null: return
	var card_states: Dictionary = lobby.get_meta("catalog_card_states", {}) if lobby.get_meta("catalog_card_states_owner", "") == UserSession.user_id else {}
	lobby.set_meta("catalog_card_states", card_states)
	lobby.set_meta("catalog_card_states_owner", UserSession.user_id)
	for key in card_states.keys():
		var action_state: Dictionary = card_states[key]
		if not bool(action_state.get("buy_pending",false)):
			action_state.erase("buy_code")
			action_state.erase("buy_error")
			if not seen_ids.has(key) and not bool(action_state.get("like_pending",false)): card_states.erase(key)
	var state := {"section": "All"}
	var render_catalog := func() -> void:
		if container == null or not is_instance_valid(container):
			return
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
		var query := search_box.text.strip_edges().to_lower() if search_box != null else ""
		var selected_section := str(state.get("section", "All"))
		var grouped := {
			"Shirts": [],
			"Pants": [],
			"Accessories": [],
			"Models": []
		}
		for item_variant in items:
			if not (item_variant is Dictionary):
				continue
			var item: Dictionary = item_variant as Dictionary
			var section := _catalog_section_for_item(item)
			if selected_section != "All" and section != selected_section:
				continue
			if not query.is_empty():
				var searchable := "%s %s %s" % [
					str(item.get("name", item.get("title", ""))).to_lower(),
					str(item.get("owner_name", "")).to_lower(),
					str(item.get("item_kind", item.get("category", ""))).to_lower()
				]
				if searchable.find(query) < 0:
					continue
			(grouped[section] as Array).append(item)
		var rendered_any := false
		for section_name in ["Shirts", "Pants", "Accessories", "Models"]:
			var section_items: Array = grouped[section_name]
			if section_items.is_empty():
				continue
			rendered_any = true
			var section_title := Label.new()
			section_title.text = section_name
			section_title.add_theme_color_override("font_color", Color("#333333"))
			section_title.add_theme_font_size_override("font_size", 22)
			container.add_child(section_title)
			var grid := VIRTUAL_GRID.new()
			grid.name = "CatalogGrid" + section_name
			grid.configure(section_items, scroll,
				func(): return _create_catalog_card(lobby, cloud_api),
				func(card: Control, item: Dictionary):
					var key := _catalog_item_key(item)
					if not card_states.has(key): card_states[key] = {}
					_bind_catalog_card(card, lobby, cloud_api, item, card_states[key]),
				func(card: Control): _unbind_catalog_card(card, lobby))
			container.add_child(grid)
		scroll.set_deferred("scroll_vertical", 0)
		if not rendered_any:
			var empty_filtered := Label.new()
			empty_filtered.text = "No items found for this section."
			empty_filtered.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_filtered.add_theme_color_override("font_color", Color("#777777"))
			container.add_child(empty_filtered)
	var set_section := func(section_name: String) -> void:
		state["section"] = section_name
		if cat_opt != null:
			for i in range(cat_opt.get_item_count()):
				if cat_opt.get_item_text(i) == section_name:
					cat_opt.select(i)
					break
		render_catalog.call()
	if cat_opt != null:
		cat_opt.item_selected.connect(func(index: int) -> void:
			state["section"] = cat_opt.get_item_text(index)
			render_catalog.call()
		)
	if btn_search != null:
		btn_search.pressed.connect(render_catalog)
	if search_box != null:
		search_box.text_submitted.connect(func(_text: String) -> void:
			render_catalog.call()
		)
	for section_key in section_buttons.keys():
		var section_button := section_buttons[section_key] as Button
		if section_button != null:
			section_button.pressed.connect(set_section.bind(str(section_key)))
	render_catalog.call()

static func _add_catalog_card(lobby: Node, grid: Node, cloud_api: Node, item: Dictionary, ui_state: Variant = null) -> void:
	var state: Dictionary = ui_state if ui_state is Dictionary else {}
	var card := _create_catalog_card(lobby, cloud_api)
	grid.add_child(card)
	_bind_catalog_card(card, lobby, cloud_api, item, state)

static func _create_catalog_card(lobby: Node, cloud_api: Node) -> VBoxContainer:
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(CATALOG_CARD_WIDTH, CATALOG_CARD_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var img_box := Panel.new()
	img_box.name = "PreviewPanel"
	var ib_st := StyleBoxFlat.new()
	ib_st.bg_color = Color.WHITE
	ib_st.set_border_width_all(1)
	ib_st.border_color = Color("#DDDDDD")
	img_box.add_theme_stylebox_override("panel", ib_st)
	img_box.custom_minimum_size = Vector2(CATALOG_THUMBNAIL_SIZE, CATALOG_THUMBNAIL_SIZE)
	card.add_child(img_box)
	var preview := TextureRect.new()
	preview.name = "PreviewImage"
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.offset_left = 1
	preview.offset_top = 1
	preview.offset_right = -1
	preview.offset_bottom = -1
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img_box.add_child(preview)
	var lbl_name := Label.new()
	lbl_name.name = "ItemName"
	lbl_name.add_theme_color_override("font_color", Color("#0074BD"))
	lbl_name.add_theme_font_size_override("font_size", 12)
	lbl_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_name.clip_text = true
	lbl_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_name.custom_minimum_size = Vector2(CATALOG_CARD_WIDTH - 4, 32)
	card.add_child(lbl_name)
	var creator_label := Label.new()
	creator_label.name = "Creator"
	creator_label.add_theme_color_override("font_color", Color("#777777"))
	creator_label.add_theme_font_size_override("font_size", 11)
	creator_label.clip_text = true
	creator_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	creator_label.custom_minimum_size = Vector2(CATALOG_CARD_WIDTH - 4, 20)
	card.add_child(creator_label)
	var lbl_price := Label.new()
	lbl_price.name = "Price"
	lbl_price.add_theme_font_size_override("font_size", 11)
	card.add_child(lbl_price)
	var actions := BoxContainer.new()
	actions.name = "Actions"
	actions.add_theme_constant_override("separation", 6)
	card.add_child(actions)
	var get_btn := Button.new()
	get_btn.name = "Acquire"
	get_btn.custom_minimum_size = Vector2(68, 30)
	get_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	get_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var get_style := StyleBoxFlat.new()
	get_style.bg_color = Color("#169B32")
	get_style.set_corner_radius_all(4)
	get_btn.add_theme_stylebox_override("normal", get_style)
	get_btn.add_theme_stylebox_override("hover", get_style)
	get_btn.add_theme_color_override("font_color", Color.WHITE)
	get_btn.pressed.connect(func(): _catalog_buy(card, lobby, cloud_api))
	actions.add_child(get_btn)
	var like_btn := Button.new()
	like_btn.name = "Like"
	like_btn.custom_minimum_size = Vector2(68, 30)
	like_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	like_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var like_style := StyleBoxFlat.new()
	like_style.bg_color = Color("#666666")
	like_style.set_corner_radius_all(4)
	like_btn.add_theme_stylebox_override("normal", like_style)
	like_btn.add_theme_stylebox_override("hover", like_style)
	like_btn.add_theme_color_override("font_color", Color.WHITE)
	like_btn.pressed.connect(func(): _catalog_like(card, cloud_api))
	actions.add_child(like_btn)
	var event_note := Label.new()
	event_note.name = "EventNote"
	event_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_note.custom_minimum_size.x = CATALOG_CARD_WIDTH
	event_note.hide()
	card.add_child(event_note)
	return card

static func _catalog_item_key(item: Dictionary) -> String:
	return "%s:%s" % [str(item.get("asset_type","avatar_item")), str(item.get("item_id",item.get("id",""))).strip_edges()]

static func _unbind_catalog_card(card: Control, lobby: Node) -> void:
	if card.has_meta("catalog_ui_state"):
		var old_state: Dictionary = card.get_meta("catalog_ui_state")
		var old_ref: WeakRef = old_state.get("card_ref")
		if old_ref != null and old_ref.get_ref() == card: old_state.erase("card_ref")
		card.remove_meta("catalog_ui_state")
	if card.has_meta("catalog_item"): card.remove_meta("catalog_item")
	var preview := card.get_node("PreviewPanel/PreviewImage") as TextureRect
	var renderer := lobby.get_node_or_null("CatalogThumbnailRenderer") if is_instance_valid(lobby) else null
	if renderer != null and renderer.has_method("cancel_preview"):
		renderer.call("cancel_preview", preview)
	preview.texture = null
	preview.tooltip_text = ""
	var unavailable := preview.get_node_or_null("Unavailable")
	if unavailable != null:
		preview.remove_child(unavailable)
		unavailable.queue_free()

static func _bind_catalog_card(card: Control, lobby: Node, cloud_api: Node, item: Dictionary, ui_state: Dictionary) -> void:
	_unbind_catalog_card(card, lobby)
	card.set_meta("catalog_item",item)
	card.set_meta("catalog_ui_state",ui_state)
	ui_state["card_ref"] = weakref(card)
	(card.get_node("ItemName") as Label).text = str(item.get("name", "Unknown Item"))
	(card.get_node("Creator") as Label).text = "by %s" % _resolve_catalog_creator_name(item)
	var item_price := int(item.get("price_robux",0))
	var lbl_price := card.get_node("Price") as Label
	lbl_price.text = str(item_price) + " Boblox" if item_price > 0 else "Free"
	lbl_price.add_theme_color_override("font_color", Color("#555555") if item_price == 0 else Color("#118811"))
	var preview_box := card.get_node("PreviewPanel") as Panel
	for badge_name in ["HalloweenBadge","WinterfestBadge","LimitedBadge"]:
		var old := preview_box.get_node_or_null(badge_name)
		if old != null:
			preview_box.remove_child(old)
			old.queue_free()
	var item_data: Dictionary = item.get("data", {}) if item.get("data", {}) is Dictionary else {}
	var winter := winter_item(item)
	if winter or bool(item_data.get("limited", false)) or str(item.get("id","")).begins_with("event_halloween_2026_"):
		var halloween := str(item.get("id","")) in [EVENT_DATA.GIFT_ID, EVENT_DATA.PUMPKIN_ID]
		var badge := limited_badge(halloween,false,winter)
		preview_box.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		badge.offset_left = 7
		badge.offset_right = 139 if halloween or winter else 79
		badge.offset_top = -30
		badge.offset_bottom = -7
	var renderer := lobby.get_node_or_null("CatalogThumbnailRenderer")
	if renderer == null:
		renderer = THUMBNAIL_RENDERER.new()
		renderer.name = "CatalogThumbnailRenderer"
		lobby.add_child(renderer)
	renderer.call("request_preview",item,preview_box.get_node("PreviewImage"))
	_catalog_update_actions(card,cloud_api)

static func _catalog_update_actions(card: Control, cloud_api: Node) -> void:
	if not is_instance_valid(card) or not card.has_meta("catalog_item"): return
	var item: Dictionary = card.get_meta("catalog_item")
	var ui_state: Dictionary = card.get_meta("catalog_ui_state")
	var item_id := str(item.get("item_id",item.get("id",""))).strip_edges()
	var owned := _is_catalog_item_owned(item,cloud_api)
	var winter_kind := str(item.get("winterfest_kind",""))
	var event_item := bool(item.get("event_item",false))
	var actions := card.get_node("Actions") as BoxContainer
	var get_btn := actions.get_node("Acquire") as Button
	var like_btn := actions.get_node("Like") as Button
	var event_note := card.get_node("EventNote") as Label
	get_btn.custom_minimum_size = Vector2(140,44) if event_item else Vector2(68,30)
	actions.vertical = not winter_kind.is_empty()
	get_btn.text = "Owned" if owned else ("Buy" if int(item.get("price_robux",0)) > 0 else "Get")
	get_btn.disabled = owned
	get_btn.tooltip_text = ""
	if not winter_kind.is_empty():
		var access_text := {"head":"1–7 января","snowman":"8 отметок","christmas":"15 отметок"}
		var claimable := winter_kind != "head" and bool(item.get("winterfest_available",false))
		get_btn.text = "Получено" if owned else ("Забрать бесплатно" if claimable else str(access_text.get(winter_kind,"Недоступно")))
		get_btn.disabled = owned or not claimable
		get_btn.tooltip_text = "За вход в Бобукс с 1 по 7 января" if winter_kind == "head" else "Winterfest · тайники, загадки и испытания"
	if event_item:
		get_btn.text = "Получено" if owned else ("Забрать подарок" if bool(item.get("event_can_claim",false)) else ("31 октября" if item_id.ends_with("_pumpkin") else "Завершено"))
		get_btn.disabled = owned or not bool(item.get("event_can_claim",false))
		get_btn.tooltip_text = str(item.get("description",""))
	if bool(ui_state.get("buy_pending", false)):
		get_btn.text = "Getting..."
		get_btn.disabled = true
	elif not get_btn.disabled:
		var code := str(ui_state.get("buy_code",""))
		if not code.is_empty():
			get_btn.tooltip_text = str(ui_state.get("buy_error",""))
			match code:
				"catalog_insufficient_balance": get_btn.text = "Need B$"
				"catalog_price_changed":
					get_btn.text = "Refresh catalog"
					get_btn.disabled = true
				"catalog_purchase_pending": get_btn.text = "Check purchase"
				_: get_btn.text = "Retry"
	event_note.visible = event_item
	event_note.text = "Маленький аксессуар на голову" if item_id.ends_with("_gift") else "Светится · награда за подарок"
	like_btn.visible = not event_item
	like_btn.text = "Liked" if bool(ui_state.get("liked",false)) else ("Retry" if bool(ui_state.get("like_failed",false)) else "Like")
	like_btn.disabled = bool(ui_state.get("liked",false)) or bool(ui_state.get("like_pending",false))

static func _catalog_refresh_bound_card(ui_state: Dictionary, cloud_api: Node) -> void:
	var ref: WeakRef = ui_state.get("card_ref")
	if ref != null:
		var current: Variant = ref.get_ref()
		if is_instance_valid(current): _catalog_update_actions(current, cloud_api)

static func _catalog_buy(card: Control, lobby: Node, cloud_api: Node) -> void:
	if not card.has_meta("catalog_item") or not cloud_api.has_method("get_catalog_item"): return
	var item: Dictionary = card.get_meta("catalog_item")
	var ui_state: Dictionary = card.get_meta("catalog_ui_state")
	if bool(ui_state.get("buy_pending",false)): return
	var item_id := str(item.get("item_id",item.get("id",""))).strip_edges()
	var item_type := str(item.get("asset_type","avatar_item")).strip_edges()
	ui_state["buy_pending"] = true
	ui_state.erase("buy_code")
	_catalog_refresh_bound_card(ui_state,cloud_api)
	var purchase_user := UserSession.user_id
	var result: Dictionary = await cloud_api.get_catalog_item(item_id,item_type,int(item.get("price_robux",0)))
	ui_state["buy_pending"] = false
	if UserSession.user_id != purchase_user: return
	if is_instance_valid(lobby) and lobby.has_method("refresh_catalog_wallet"): lobby.call("refresh_catalog_wallet")
	if bool(result.get("ok",false)):
		item["owned"] = true
		if UserSession.inventory_items is Array and not UserSession.inventory_items.has(item_id):
			UserSession.inventory_items.append(item_id)
		if item_type != "model":
			var payloads: Array = UserSession.avatar_data.get("owned_avatar_item_payloads",[]).duplicate(true)
			var acquired := item.duplicate(true)
			acquired["id"] = item_id
			acquired["owned"] = true
			payloads = payloads.filter(func(value): return not value is Dictionary or str(value.get("id","")) != item_id)
			payloads.push_front(acquired)
			UserSession.avatar_data["owned_avatar_item_payloads"] = payloads
		var avatar_ui_variant: Variant = lobby.get("avatar_ui") if is_instance_valid(lobby) else null
		if avatar_ui_variant != null and avatar_ui_variant.has_method("reload_cloud_inventory"):
			avatar_ui_variant.call_deferred("reload_cloud_inventory")
	else:
		var response_data: Dictionary = result.get("data",{}) if result.get("data") is Dictionary else {}
		ui_state["buy_code"] = str(response_data.get("code","retry"))
		ui_state["buy_error"] = str(result.get("error","Could not acquire item."))
	_catalog_refresh_bound_card(ui_state,cloud_api)

static func _catalog_like(card: Control, cloud_api: Node) -> void:
	if not card.has_meta("catalog_item") or not cloud_api.has_method("like_catalog_asset"): return
	var item: Dictionary = card.get_meta("catalog_item")
	var ui_state: Dictionary = card.get_meta("catalog_ui_state")
	if bool(ui_state.get("liked",false)) or bool(ui_state.get("like_pending",false)): return
	ui_state["like_pending"] = true
	_catalog_refresh_bound_card(ui_state,cloud_api)
	var account := UserSession.user_id
	var item_id := str(item.get("item_id",item.get("id",""))).strip_edges()
	var result: Dictionary = await cloud_api.like_catalog_asset(str(item.get("asset_type","avatar_item")),item_id)
	ui_state["like_pending"] = false
	if UserSession.user_id != account: return
	ui_state["liked"] = bool(result.get("ok",false))
	ui_state["like_failed"] = not bool(result.get("ok",false))
	_catalog_refresh_bound_card(ui_state,cloud_api)



static func _catalog_section_for_item(item: Dictionary) -> String:
	if str(item.get("asset_type", "")) == "model": return "Models"
	var data: Dictionary = item.get("data", {}) if item.get("data", {}) is Dictionary else {}
	var kind := str(item.get("item_kind", item.get("category", item.get("type", "")))).strip_edges().to_lower()
	if kind.is_empty() or kind in ["avatar_item", "avatar items", "avatar_items", "item"]:
		kind = str(data.get("item_kind", data.get("category", data.get("kind", "")))).strip_edges().to_lower()
	if kind in ["shirt", "shirts", "tshirt", "t-shirt", "tee", "clothes", "clothing"]:
		return "Shirts"
	if kind in ["pants", "pant", "trousers", "legs"]:
		return "Pants"
	return "Accessories"


static func _is_catalog_item_owned(item: Dictionary, cloud_api: Node) -> bool:
	var item_id := str(item.get("item_id", item.get("id", ""))).strip_edges()
	if item_id.is_empty():
		return false
	if bool(item.get("owned", false)):
		return true
	if UserSession.inventory_items is Array and item_id in UserSession.inventory_items:
		return true
	var current_user_id := ""
	if UserSession.user_id.strip_edges() != "":
		current_user_id = UserSession.user_id.strip_edges()
	elif cloud_api != null and cloud_api.has_method("get_current_user_id"):
		current_user_id = str(cloud_api.get_current_user_id()).strip_edges()
	return not current_user_id.is_empty() and str(item.get("owner_id", "")).strip_edges() == current_user_id

static func _resolve_catalog_thumbnail(item: Dictionary) -> String:
	for key in ["thumbnail", "thumbnail_url", "thumbnail_path", "texture_path", "template_url", "atlas_path", "source_url", "image_path", "icon_path"]:
		var candidate := str(item.get(key, "")).strip_edges()
		if not candidate.is_empty():
			return candidate
	var data: Dictionary = item.get("data", {}) if item.get("data", {}) is Dictionary else {}
	for key in ["thumbnail", "thumbnail_url", "thumbnail_path", "texture_path", "template_url", "atlas_path", "source_url", "image_path", "icon_path"]:
		var candidate := str(data.get(key, "")).strip_edges()
		if not candidate.is_empty():
			return candidate
	return ""

static func _resolve_catalog_creator_name(item: Dictionary) -> String:
	for key in ["owner_name", "creator", "creator_name", "username", "author", "publisher_name"]:
		var candidate := str(item.get(key, "")).strip_edges()
		if not candidate.is_empty():
			return candidate
	var data: Dictionary = item.get("data", {}) if item.get("data", {}) is Dictionary else {}
	for key in ["owner_name", "creator", "creator_name", "username", "author", "publisher_name"]:
		var candidate := str(data.get(key, "")).strip_edges()
		if not candidate.is_empty():
			return candidate
	return "Unknown"

static func _extract_array_payload(response: Dictionary) -> Array:
	var data: Variant = response.get("data", [])
	if data is Array:
		return data
	if data is Dictionary:
		for key in ["items", "avatar_items", "data"]:
			var nested: Variant = (data as Dictionary).get(key, [])
			if nested is Array:
				return nested
	return []

static func _extract_session_avatar_item_payloads() -> Array:
	if typeof(UserSession) == TYPE_NIL or not (UserSession.avatar_data is Dictionary):
		return []
	var result: Array = []
	var seen: Dictionary = {}
	for list_key in ["owned_avatar_item_payloads", "equipped_avatar_item_payloads"]:
		var raw_list: Variant = UserSession.avatar_data.get(list_key, [])
		if not (raw_list is Array):
			continue
		for raw_payload in (raw_list as Array):
			if not (raw_payload is Dictionary):
				continue
			var payload := (raw_payload as Dictionary).duplicate(true)
			var payload_id := str(payload.get("id", payload.get("item_id", ""))).strip_edges()
			if payload_id.is_empty() or bool(seen.get(payload_id, false)):
				continue
			result.append(payload)
			seen[payload_id] = true
	return result

static func _apply_item_thumbnail_async(lobby: Node, thumbnail: String, target: Panel) -> void:
	var clean := thumbnail.strip_edges()
	if clean.is_empty() or target == null:
		return
	var texture_rect := TextureRect.new()
	texture_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	target.add_child(texture_rect)

	# Exported builds use imported textures. Only these three built-in
	# thumbnails may be resolved as Godot resources from the reward payload.
	match clean:
		"res://assets/events/winterfest/reward-snowman.png":
			texture_rect.texture = preload("res://assets/events/winterfest/reward-snowman.png")
		"res://assets/events/winterfest/reward-christmas.png":
			texture_rect.texture = preload("res://assets/events/winterfest/reward-christmas.png")
		"res://assets/events/winterfest/reward-2027.png":
			texture_rect.texture = preload("res://assets/events/winterfest/reward-2027.png")
	if texture_rect.texture != null:
		texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return

	var image := Image.new()
	var loaded := false
	if clean.begins_with("data:image/") or clean.begins_with("base64:"):
		var bytes := _decode_inline_image_bytes(clean)
		if not bytes.is_empty():
			loaded = image.load_png_from_buffer(bytes) == OK or image.load_jpg_from_buffer(bytes) == OK or image.load_webp_from_buffer(bytes) == OK
	elif FileAccess.file_exists(clean):
		loaded = image.load(clean) == OK
	elif clean.begins_with("http://") or clean.begins_with("https://"):
		if lobby == null:
			texture_rect.queue_free()
			return
		var request := HTTPRequest.new()
		request.use_threads = true
		request.timeout = 8.0
		request.body_size_limit = 4 * 1024 * 1024
		lobby.add_child(request)
		var start_error := CloudAPI.request_media(request, clean, PackedStringArray(["Accept: image/png,image/jpeg,image/webp,*/*"]), HTTPClient.METHOD_GET)
		if start_error != OK:
			request.queue_free()
			texture_rect.queue_free()
			return
		var result: Array = await request.request_completed
		request.queue_free()
		if result.size() >= 4 and int(result[0]) == HTTPRequest.RESULT_SUCCESS and int(result[1]) >= 200 and int(result[1]) < 300 and result[3] is PackedByteArray:
			var body: PackedByteArray = result[3]
			loaded = image.load_png_from_buffer(body) == OK or image.load_jpg_from_buffer(body) == OK or image.load_webp_from_buffer(body) == OK
	if not loaded:
		texture_rect.queue_free()
		return
	image = _prepare_catalog_thumbnail_image(image, CATALOG_THUMBNAIL_SIZE * 4)
	texture_rect.texture = ImageTexture.create_from_image(image)

static func _prepare_catalog_thumbnail_image(source: Image, final_size: int) -> Image:
	if source == null or source.is_empty():
		return source
	var image := source.duplicate()
	image.convert(Image.FORMAT_RGBA8)
	var longest_side: int = maxi(image.get_width(), image.get_height())
	if longest_side > 1024:
		var ratio: float = 1024.0 / float(longest_side)
		image.resize(maxi(1, roundi(float(image.get_width()) * ratio)), maxi(1, roundi(float(image.get_height()) * ratio)), Image.INTERPOLATE_LANCZOS)
	image = _crop_thumbnail_to_subject(image)
	image.resize(final_size, final_size, Image.INTERPOLATE_LANCZOS)
	return image

static func _crop_thumbnail_to_subject(image: Image) -> Image:
	if image == null or image.is_empty():
		return image
	var width := image.get_width()
	var height := image.get_height()
	if width <= 8 or height <= 8:
		return image
	var bg := image.get_pixel(0, 0)
	var min_x := width
	var min_y := height
	var max_x := -1
	var max_y := -1
	for y in range(height):
		for x in range(width):
			var c := image.get_pixel(x, y)
			if c.a <= 0.04:
				continue
			var delta: float = absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b)
			if delta < 0.12 and c.a >= 0.98:
				continue
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
	if max_x < min_x or max_y < min_y:
		return image
	var subject_width := max_x - min_x + 1
	var subject_height := max_y - min_y + 1
	if subject_width <= 4 or subject_height <= 4:
		return image
	var padding := maxi(8, roundi(float(maxi(subject_width, subject_height)) * 0.12))
	var crop_x := maxi(0, min_x - padding)
	var crop_y := maxi(0, min_y - padding)
	var crop_w := mini(width - crop_x, subject_width + padding * 2)
	var crop_h := mini(height - crop_y, subject_height + padding * 2)
	var square := maxi(crop_w, crop_h)
	var extra_x := int(maxi(0, square - crop_w) / 2)
	var extra_y := int(maxi(0, square - crop_h) / 2)
	crop_x = clampi(crop_x - extra_x, 0, maxi(0, width - square))
	crop_y = clampi(crop_y - extra_y, 0, maxi(0, height - square))
	square = mini(square, mini(width - crop_x, height - crop_y))
	if square <= 0:
		return image
	if square >= mini(width, height) - 2:
		return image
	return image.get_region(Rect2i(crop_x, crop_y, square, square))

static func _decode_inline_image_bytes(value: String) -> PackedByteArray:
	var encoded_value := value.strip_edges()
	if encoded_value.begins_with("data:image/"):
		var comma_index := encoded_value.find(",")
		if comma_index >= 0:
			encoded_value = encoded_value.substr(comma_index + 1)
	elif encoded_value.begins_with("base64:"):
		encoded_value = encoded_value.substr(7)
	return Marshalls.base64_to_raw(encoded_value)
