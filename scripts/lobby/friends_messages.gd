extends PanelContainer
## Friends-only DM UI, independently implemented using the 2016 visual reference.
signal unread_total_changed(total: int)

const UI := preload("res://scripts/lobby/boblox_shop.gd")
const BLUE := Color("#02a2ff")
const BLUE_DARK := Color("#0074bd")
const SURFACE := Color("#e4e4e4")
const INK := Color("#505050")
const MUTED := Color("#747474")
const UNREAD := Color("#d94040")
const NARROW_WIDTH := 650.0

var _friends: VBoxContainer
var _friends_scroll: ScrollContainer
var _feed: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _subtitle: Label
var _status: Label
var _unread_label: Label
var _input: LineEdit
var _send: Button
var _older: Button
var _jump: Button
var _back: Button
var _row: HBoxContainer
var _contacts: PanelContainer
var _conversation_panel: PanelContainer
var _search: LineEdit
var _empty: Label

var _peer := ""
var _owner := ""
var _generation := 0
var _loading := false
var _sending := false
var _friends_loading := false
var _summary_loading := false
var _read_pending := false
var _receipt_capable := false
var _first := 0
var _last := 0
var _latest_incoming := 0
var _my_read_through := 0
var _peer_read_through := 0
var _incoming_unread := 0
var _mobile_conversation := false
var _friends_cache: Array[Dictionary] = []
var _summaries: Dictionary = {}
var _drafts: Dictionary = {}
var _requests: Dictionary = {}
var _failed_peers: Dictionary = {}
var _receipt_labels: Dictionary = {}
var _bubble_entries: Array[Dictionary] = []
var _render_key := ""

func _ready() -> void:
	_owner = UserSession.user_id
	add_theme_stylebox_override("panel", _style(Color.WHITE, 0, 0))
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	add_child(page)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _style(Color.WHITE, 12, 0))
	page.add_child(header)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	header.add_child(heading)
	var title := UI._label("Messages", 24, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_unread_label = UI._label("", 12, UNREAD)
	_unread_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_unread_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_unread_label.custom_minimum_size.x = 76
	_unread_label.hide()
	heading.add_child(_unread_label)
	var refresh := _button("Обновить", false)
	refresh.pressed.connect(refresh_friends)
	heading.add_child(refresh)
	var rule := ColorRect.new()
	rule.color = BLUE_DARK
	rule.custom_minimum_size.y = 2
	page.add_child(rule)

	_row = HBoxContainer.new()
	_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_row.add_theme_constant_override("separation", 0)
	page.add_child(_row)
	_contacts = PanelContainer.new()
	_contacts.add_theme_stylebox_override("panel", _style(Color.WHITE, 9, 0))
	_row.add_child(_contacts)
	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation", 8)
	_contacts.add_child(sidebar)
	sidebar.add_child(UI._label("Диалоги", 18, INK))
	_search = LineEdit.new()
	_search.placeholder_text = "Поиск друзей"
	_search.custom_minimum_size.y = 40
	_search.text_changed.connect(_filter_contacts)
	sidebar.add_child(_search)
	_friends_scroll = ScrollContainer.new()
	_friends_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_friends_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(_friends_scroll)
	_friends = VBoxContainer.new()
	_friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends.add_theme_constant_override("separation", 3)
	_friends_scroll.add_child(_friends)

	_conversation_panel = PanelContainer.new()
	_conversation_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_conversation_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_conversation_panel.add_theme_stylebox_override("panel", _style(SURFACE, 0, 0))
	_row.add_child(_conversation_panel)
	var conversation := VBoxContainer.new()
	conversation.add_theme_constant_override("separation", 0)
	_conversation_panel.add_child(conversation)

	var conversation_header := PanelContainer.new()
	conversation_header.add_theme_stylebox_override("panel", _style(Color.WHITE, 10, 0))
	conversation.add_child(conversation_header)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	conversation_header.add_child(title_row)
	_back = _button("‹", false)
	_back.tooltip_text = "К диалогам"
	_back.custom_minimum_size.x = 42
	_back.pressed.connect(_back_to_contacts)
	title_row.add_child(_back)
	var title_column := VBoxContainer.new()
	title_column.add_theme_constant_override("separation", 2)
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_column)
	_title = UI._label("Личные сообщения", 20, INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_column.add_child(_title)
	_subtitle = UI._label("Переписка с друзьями", 12, MUTED)
	title_column.add_child(_subtitle)
	_older = _button("Ранее", false)
	_older.tooltip_text = "Загрузить предыдущие сообщения"
	_older.hide()
	_older.pressed.connect(func(): _refresh_history(true))
	title_row.add_child(_older)

	_empty = UI._label("Выберите друга, чтобы начать диалог.", 18, MUTED, true)
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	conversation.add_child(_empty)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	_scroll.hide()
	conversation.add_child(_scroll)
	var feed_margin := MarginContainer.new()
	feed_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right", "top", "bottom"]:
		feed_margin.add_theme_constant_override("margin_" + edge, 12 if edge in ["left", "right"] else 10)
	_scroll.add_child(feed_margin)
	_feed = VBoxContainer.new()
	_feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed.add_theme_constant_override("separation", 12)
	feed_margin.add_child(_feed)
	_scroll.get_v_scroll_bar().value_changed.connect(_on_feed_scrolled)
	_scroll.resized.connect(_resize_bubbles)

	_jump = _button("Новые сообщения ↓", true)
	_jump.hide()
	_jump.pressed.connect(_jump_to_latest)
	conversation.add_child(_jump)
	var composer := PanelContainer.new()
	composer.add_theme_stylebox_override("panel", _style(Color.WHITE, 8, 0))
	conversation.add_child(composer)
	var compose_column := VBoxContainer.new()
	compose_column.add_theme_constant_override("separation", 4)
	composer.add_child(compose_column)
	_status = UI._label("Личные сообщения доступны между друзьями.", 12, MUTED)
	compose_column.add_child(_status)
	var compose := HBoxContainer.new()
	compose.add_theme_constant_override("separation", 8)
	compose_column.add_child(compose)
	_input = LineEdit.new()
	_input.name = "MessageInput"
	_input.placeholder_text = "Написать сообщение"
	_input.max_length = 2000
	_input.custom_minimum_size.y = 48
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.editable = false
	_input.text_submitted.connect(func(_text: String): _send_message())
	_input.text_changed.connect(_on_draft_changed)
	compose.add_child(_input)
	_send = _button("Отправить", true)
	_send.name = "SendMessage"
	_send.disabled = true
	_send.pressed.connect(_send_message)
	compose.add_child(_send)
	for field in [_input, _search]:
		field.add_theme_stylebox_override("normal", _style(Color.WHITE, 10))
		field.add_theme_stylebox_override("focus", _style(Color("#f5fbff"), 10, 3, BLUE_DARK))
		field.add_theme_stylebox_override("read_only", _style(Color("#f5f5f5"), 10))
		field.add_theme_color_override("font_color", INK)
		field.add_theme_color_override("font_placeholder_color", MUTED)
		field.add_theme_font_size_override("font_size", 16)
	resized.connect(_resize_layout)
	_resize_layout()
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_refresh_summaries()
			if _conversation_visible(): _refresh_history()
	)
	var timer := Timer.new()
	timer.wait_time = 5
	timer.timeout.connect(func():
		if not is_visible_in_tree(): return
		_refresh_summaries()
		if _conversation_visible(): _refresh_history()
	)
	add_child(timer)
	timer.start()

static func _style(bg: Color, padding := 8, radius := 3, edge := Color("#d5d5d5")) -> StyleBoxFlat:
	var style := UI._style(bg, padding)
	style.border_color = edge
	style.set_corner_radius_all(radius)
	return style

static func _button(text: String, primary: bool) -> Button:
	var button := UI._button(text, primary)
	button.custom_minimum_size.y = 42
	button.add_theme_stylebox_override("normal", _style(BLUE_DARK if primary else Color.WHITE, 8))
	button.add_theme_stylebox_override("hover", _style(BLUE if primary else Color("#f2f2f2"), 8))
	button.add_theme_stylebox_override("pressed", _style(Color("#005f99") if primary else Color("#e6f4fb"), 8))
	button.add_theme_stylebox_override("disabled", _style(Color("#d9d9d9"), 8))
	return button

func _resize_layout() -> void:
	var narrow := size.x < NARROW_WIDTH
	_contacts.custom_minimum_size = Vector2(0, 0) if narrow else Vector2(258, 0)
	_contacts.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_contacts.visible = not narrow or not _mobile_conversation
	_conversation_panel.visible = not narrow or _mobile_conversation
	_back.visible = narrow
	_send.custom_minimum_size.x = 94 if narrow else 114
	_resize_bubbles.call_deferred()

func _conversation_visible() -> bool:
	return is_visible_in_tree() and _conversation_panel.is_visible_in_tree() and not _peer.is_empty()

func _ensure_account() -> void:
	var current := UserSession.user_id
	if current == _owner: return
	_owner = current
	_generation += 1
	_peer = ""
	_first = 0
	_last = 0
	_latest_incoming = 0
	_my_read_through = 0
	_peer_read_through = 0
	_incoming_unread = 0
	_receipt_capable = false
	_loading = false
	_friends_cache.clear()
	_summaries.clear()
	_drafts.clear()
	_requests.clear()
	_failed_peers.clear()
	_render_key = ""
	_input.clear()
	_input.editable = false
	_send.disabled = true
	_title.text = "Личные сообщения"
	_subtitle.text = "Переписка с друзьями"
	_mobile_conversation = false
	_scroll.hide()
	_empty.show()
	_clear_feed()
	_render_contacts()
	_update_total()
	_resize_layout()

func refresh_friends() -> void:
	_ensure_account()
	if _friends_loading: return
	var owner := _owner
	_friends_loading = true
	var result: Dictionary = await CloudAPI.get_friends_list()
	if not is_inside_tree(): return
	_friends_loading = false
	if owner != UserSession.user_id or owner != _owner: return
	if not result.get("ok", false):
		_set_status("Не удалось обновить друзей. Проверьте подключение.", true)
		return
	_friends_cache.clear()
	for value in result.get("data", []):
		if value is Dictionary and not _friend_id(value).is_empty():
			_friends_cache.append(value)
	_render_contacts()
	await _refresh_summaries()

func _refresh_summaries() -> void:
	if _summary_loading: return
	_ensure_account()
	var owner := _owner
	if owner.is_empty(): return
	_summary_loading = true
	var result: Dictionary = await CloudAPI.get_direct_message_summaries()
	if not is_inside_tree(): return
	_summary_loading = false
	if owner != UserSession.user_id or owner != _owner: return
	if not result.get("ok", false): return
	var data := UI._payload(result)
	var fresh: Dictionary = {}
	for value in data.get("conversations", []):
		if not value is Dictionary: continue
		var peer := str(value.get("peer", ""))
		if peer.is_empty(): continue
		if peer == _peer and int(value.get("my_read_through", 0)) < _my_read_through:
			# A summary already in flight before the receipt must not re-introduce its old unread badge.
			if _summaries.has(peer): fresh[peer] = _summaries[peer]
			continue
		fresh[peer] = value
	_summaries = fresh
	if _summaries.has(_peer):
		var state: Dictionary = _summaries[_peer]
		_peer_read_through = maxi(_peer_read_through, int(state.get("peer_read_through", 0)))
		_update_receipts()
	_render_contacts()
	_update_total()

static func _friend_id(friend: Dictionary) -> String:
	return str(friend.get("id", friend.get("user_id", "")))

func _last_for(peer: String) -> Dictionary:
	var summary: Dictionary = _summaries.get(peer, {})
	var latest: Variant = summary.get("last_message", {})
	return latest if latest is Dictionary else {}

func _render_contacts() -> void:
	var key := JSON.stringify([_friends_cache, _summaries])
	if key == _render_key: return
	_render_key = key
	var previous_scroll := _friends_scroll.scroll_vertical
	for child in _friends.get_children():
		_friends.remove_child(child)
		child.queue_free()
	var sorted := _friends_cache.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary):
		var lhs := int(_last_for(_friend_id(a)).get("seq", 0))
		var rhs := int(_last_for(_friend_id(b)).get("seq", 0))
		if lhs != rhs: return lhs > rhs
		return str(a.get("username", "")).to_lower() < str(b.get("username", "")).to_lower()
	)
	for friend in sorted:
		var peer := _friend_id(friend)
		var username := str(friend.get("username", "Friend"))
		var summary: Dictionary = _summaries.get(peer, {})
		var unread := int(summary.get("unread_count", 0))
		var latest := _last_for(peer)
		var button := _button("", false)
		button.set_meta("username", username)
		button.set_meta("peer", peer)
		button.toggle_mode = true
		button.set_pressed_no_signal(peer == _peer)
		button.custom_minimum_size.y = 72
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal", _style(Color("#f0f8ff") if unread > 0 else Color.WHITE, 0, 2))
		button.add_theme_stylebox_override("pressed", _style(Color("#dcebfa"), 0, 2, BLUE_DARK))
		button.tooltip_text = username
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 9)
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.offset_top = 8
		row.offset_right = -8
		row.offset_bottom = -8
		row.add_child(_avatar(username, 44))
		var contents := VBoxContainer.new()
		contents.alignment = BoxContainer.ALIGNMENT_CENTER
		contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		contents.add_theme_constant_override("separation", 3)
		row.add_child(contents)
		var name_row := HBoxContainer.new()
		contents.add_child(name_row)
		var label := UI._label(username, 15, BLUE_DARK if unread > 0 else INK)
		_single_line(label)
		name_row.add_child(label)
		if not latest.is_empty():
			var when := UI._label(_short_time(int(latest.get("created_ms", 0))), 11, MUTED)
			when.size_flags_horizontal = Control.SIZE_SHRINK_END
			when.autowrap_mode = TextServer.AUTOWRAP_OFF
			name_row.add_child(when)
		var preview_row := HBoxContainer.new()
		contents.add_child(preview_row)
		var preview := str(latest.get("body", "Начать переписку")).replace("\n", " ")
		if str(latest.get("sender", "")) == _owner: preview = "Вы: " + preview
		var preview_label := UI._label(preview, 13, INK if unread > 0 else MUTED)
		_single_line(preview_label)
		preview_row.add_child(preview_label)
		if unread > 0:
			var badge := UI._label("99+" if unread > 99 else str(unread), 11, Color.WHITE, true)
			badge.size_flags_horizontal = Control.SIZE_SHRINK_END
			badge.autowrap_mode = TextServer.AUTOWRAP_OFF
			badge.custom_minimum_size.x = 24
			badge.add_theme_stylebox_override("normal", _style(UNREAD, 4, 8, UNREAD))
			preview_row.add_child(badge)
		_ignore_mouse(row)
		button.pressed.connect(func(): _select_peer(peer, username))
		_friends.add_child(button)
	if _friends_cache.is_empty():
		_friends.add_child(UI._label("Добавьте друга во вкладке Friends.", 15, MUTED, true))
	_filter_contacts(_search.text)
	_restore_contact_scroll.call_deferred(previous_scroll)

func _restore_contact_scroll(value: int) -> void:
	if is_instance_valid(_friends_scroll): _friends_scroll.scroll_vertical = value

static func _single_line(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

static func _ignore_mouse(node: Node) -> void:
	if node is Control: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): _ignore_mouse(child)

static func _avatar(username: String, diameter: int) -> PanelContainer:
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(diameter, diameter)
	avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar.add_theme_stylebox_override("panel", _style(Color("#eaf2f7"), 0, int(diameter / 2.0), Color("#c0c0c0")))
	var initial := username.strip_edges().substr(0, 1).to_upper()
	avatar.add_child(UI._label("?" if initial.is_empty() else initial, 19, BLUE_DARK, true))
	return avatar

func _filter_contacts(query: String) -> void:
	for child in _friends.get_children():
		if child.has_meta("username"):
			child.visible = query.strip_edges().is_empty() or query.to_lower() in str(child.get_meta("username", "")).to_lower()

func _update_total() -> void:
	var total := 0
	for value in _summaries.values():
		total += maxi(0, int(value.get("unread_count", 0)))
	_unread_label.text = "%d новых" % total
	_unread_label.visible = total > 0
	unread_total_changed.emit(total)

func _back_to_contacts() -> void:
	_mobile_conversation = false
	_input.release_focus()
	_resize_layout()
	_refresh_summaries()

func _select_peer(peer: String, username: String) -> void:
	_ensure_account()
	if peer == _peer:
		_mobile_conversation = true
		_resize_layout()
		_refresh_history()
		return
	if not _peer.is_empty(): _drafts[_peer] = _input.text
	_generation += 1
	_peer = peer
	_first = 0
	_last = 0
	_latest_incoming = 0
	_my_read_through = 0
	_peer_read_through = 0
	_incoming_unread = 0
	_receipt_capable = false
	_loading = false
	_mobile_conversation = true
	_title.text = username
	_subtitle.text = "Личная переписка"
	_empty.hide()
	_scroll.show()
	_older.hide()
	_jump.hide()
	_clear_feed()
	for button in _friends.get_children():
		if button is Button:
			button.set_pressed_no_signal(str(button.get_meta("peer", "")) == peer)
	_input.text = str(_drafts.get(peer, ""))
	_input.editable = true
	_set_status("Не отправлено. Текст сохранён — повторите попытку." if _failed_peers.has(peer) else "Загрузка переписки…", _failed_peers.has(peer))
	_update_send_enabled()
	_resize_layout()
	_refresh_history()

func _clear_feed() -> void:
	for child in _feed.get_children():
		_feed.remove_child(child)
		child.queue_free()
	_receipt_labels.clear()
	_bubble_entries.clear()

func _at_bottom() -> bool:
	var bar := _scroll.get_v_scroll_bar()
	return bar.value + bar.page >= bar.max_value - 24.0

func _refresh_history(older := false) -> void:
	if _loading or _peer.is_empty() or (older and _first <= 0): return
	_loading = true
	var generation := _generation
	var owner := _owner
	var peer := _peer
	var bar := _scroll.get_v_scroll_bar()
	var was_at_bottom := _at_bottom()
	var previous_max := bar.max_value
	var previous_scroll := _scroll.scroll_vertical
	var initial := _last == 0
	var result: Dictionary = await CloudAPI.get_direct_messages(peer, _first if older else 0, 0 if older else _last)
	if not is_inside_tree() or generation != _generation or owner != UserSession.user_id: return
	if not result.get("ok", false):
		_loading = false
		_set_status("Переписка недоступна. Проверьте подключение или дружбу.", true)
		return
	var data := UI._payload(result)
	_apply_read_state(data)
	if initial or older: _older.visible = bool(data.get("has_more", false))
	var insert_at := 0
	var appended := false
	for value in data.get("messages", []):
		if not value is Dictionary: continue
		var seq := int(value.get("seq", 0))
		if seq <= 0 or _feed.has_node("Message%d" % seq): continue
		var message := _create_message(value)
		_feed.add_child(message)
		if older:
			_feed.move_child(message, insert_at)
			insert_at += 1
		else:
			appended = true
		_first = mini(_first, seq) if _first > 0 else seq
		_last = maxi(_last, seq)
		if str(value.get("recipient", "")) == _owner:
			_latest_incoming = maxi(_latest_incoming, seq)
	_resize_bubbles()
	_update_receipts()
	_subtitle.text = "Личная переписка"
	if _incoming_unread > 0 and not was_at_bottom: _subtitle.text = "%d непрочитанных" % _incoming_unread
	if _failed_peers.has(peer):
		_set_status("Не отправлено. Текст сохранён — повторите попытку.", true)
	elif not _sending:
		_set_status("Начните разговор." if _last == 0 else "Личные сообщения")
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or generation != _generation or owner != UserSession.user_id: return
	if older:
		# Preserve the old visual anchor when prepending earlier messages.
		_scroll.scroll_vertical = previous_scroll + maxi(0, int(bar.max_value - previous_max))
	elif initial or was_at_bottom:
		_scroll.scroll_vertical = int(bar.max_value)
	elif appended and _incoming_unread > 0:
		_jump.show()
	_loading = false
	if not older and not initial and bool(data.get("has_more", false)) and appended:
		_refresh_history.call_deferred()
	else:
		_maybe_ack_read.call_deferred()

func _create_message(message: Dictionary) -> Control:
	var seq := int(message.get("seq", 0))
	var mine := str(message.get("sender", "")) == _owner
	var body := str(message.get("body", ""))
	var outer := VBoxContainer.new()
	outer.name = "Message%d" % seq
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 3)
	var when := UI._label(_full_time(int(message.get("created_ms", 0))), 11, MUTED, true)
	outer.add_child(when)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	outer.add_child(row)
	if mine:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	else:
		row.add_child(_avatar(_title.text, 38))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	row.add_child(column)
	var fill := Color("#a8e1ff") if mine else Color.WHITE
	var bubble_line := HBoxContainer.new()
	bubble_line.add_theme_constant_override("separation", 0)
	column.add_child(bubble_line)
	if not mine: bubble_line.add_child(_bubble_tail(false, fill))
	var bubble := PanelContainer.new()
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bubble.add_theme_stylebox_override("panel", _style(fill, 10, 8, fill))
	bubble_line.add_child(bubble)
	if mine: bubble_line.add_child(_bubble_tail(true, fill))
	var content := UI._label(body, 16, INK)
	content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	bubble.add_child(content)
	if mine:
		var receipt := UI._label("Отправлено", 11, MUTED)
		receipt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		column.add_child(receipt)
		_receipt_labels[seq] = receipt
	else:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	_bubble_entries.append({"column": column, "label": content, "body": body})
	return outer

static func _bubble_tail(mine: bool, fill: Color) -> Control:
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(8, 22)
	tail.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.draw.connect(func():
		var points := PackedVector2Array([Vector2(0, 7), Vector2(8, 8), Vector2(0, 19)]) if mine else PackedVector2Array([Vector2(8, 7), Vector2(0, 8), Vector2(8, 19)])
		tail.draw_colored_polygon(points, fill)
	)
	return tail

func _resize_bubbles() -> void:
	if not is_instance_valid(_scroll): return
	var available := maxf(100.0, _scroll.size.x - 36.0)
	var max_width := maxf(96.0, minf(520.0, available * 0.75))
	for entry in _bubble_entries:
		var column := entry.get("column") as VBoxContainer
		var label := entry.get("label") as Label
		if not is_instance_valid(column) or not is_instance_valid(label): continue
		var font := label.get_theme_font("font")
		var needed := font.get_string_size(str(entry.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32.0
		column.custom_minimum_size.x = clampf(needed, minf(104.0, max_width), max_width)

func _apply_read_state(data: Dictionary) -> void:
	if not data.has("my_read_through") or not data.has("peer_read_through"): return
	_receipt_capable = true
	var cursor := int(data.get("my_read_through", 0))
	if cursor >= _my_read_through:
		_my_read_through = cursor
		_incoming_unread = maxi(0, int(data.get("unread_count", 0)))
	_peer_read_through = maxi(_peer_read_through, int(data.get("peer_read_through", 0)))
	_update_receipts()

func _update_receipts() -> void:
	for seq in _receipt_labels:
		var label := _receipt_labels[seq] as Label
		if not is_instance_valid(label): continue
		var read := _receipt_capable and int(seq) <= _peer_read_through
		label.text = "✓ Прочитано" if read else "Отправлено"
		label.add_theme_color_override("font_color", BLUE_DARK if read else MUTED)

func _on_feed_scrolled(_value: float) -> void:
	if not _loading and _at_bottom():
		_jump.hide()
		_maybe_ack_read.call_deferred()

func _jump_to_latest() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
	_jump.hide()
	_maybe_ack_read.call_deferred()

func _maybe_ack_read() -> void:
	if _read_pending or _loading or not _receipt_capable or not _conversation_visible() or not _at_bottom(): return
	if DisplayServer.get_name() != "headless" and not get_window().has_focus(): return
	if _latest_incoming <= _my_read_through: return
	var generation := _generation
	var owner := _owner
	var peer := _peer
	var cursor := _latest_incoming
	_read_pending = true
	var result: Dictionary = await CloudAPI.mark_direct_messages_read(peer, cursor)
	if not is_inside_tree(): return
	_read_pending = false
	if generation != _generation or owner != UserSession.user_id:
		_maybe_ack_read.call_deferred()
		return
	if not result.get("ok", false): return
	var data := UI._payload(result)
	_apply_read_state(data)
	var summary: Dictionary = _summaries.get(peer, {})
	if not summary.is_empty():
		summary["my_read_through"] = _my_read_through
		summary["unread_count"] = _incoming_unread
		_summaries[peer] = summary
		_render_contacts()
		_update_total()
	if _incoming_unread == 0:
		_subtitle.text = "Личная переписка"
	_refresh_summaries()

func _on_draft_changed(value: String) -> void:
	if not _peer.is_empty():
		_drafts[_peer] = value
		if _failed_peers.has(_peer) and str(_requests.get(_peer, {}).get("text", "")) != value.strip_edges():
			_failed_peers.erase(_peer)
			_set_status("Личные сообщения")
	_update_send_enabled()

func _update_send_enabled() -> void:
	_send.disabled = _sending or _peer.is_empty() or _input.text.strip_edges().is_empty()

func _set_status(message: String, error := false) -> void:
	_status.text = message
	_status.add_theme_color_override("font_color", UNREAD if error else MUTED)

func _send_message() -> void:
	if _sending or _peer.is_empty() or _input.text.strip_edges().is_empty(): return
	var body := _input.text.strip_edges()
	var peer := _peer
	var owner := _owner
	var generation := _generation
	_drafts[peer] = _input.text
	var pending: Dictionary = _requests.get(peer, {})
	if str(pending.get("text", "")) != body or str(pending.get("id", "")).is_empty():
		pending = {"id": Crypto.new().generate_random_bytes(16).hex_encode(), "text": body}
		_requests[peer] = pending
	_sending = true
	_update_send_enabled()
	_set_status("Отправка…")
	var result: Dictionary = await CloudAPI.send_direct_message(peer, body, str(pending["id"]))
	if not is_inside_tree(): return
	_sending = false
	if owner != UserSession.user_id: return
	if result.get("ok", false):
		_requests.erase(peer)
		_failed_peers.erase(peer)
		if str(_drafts.get(peer, "")).strip_edges() == body: _drafts.erase(peer)
		if generation == _generation and _peer == peer:
			if _input.text.strip_edges() == body: _input.clear()
			_set_status("Сообщение отправлено.")
			_refresh_history()
		_refresh_summaries()
	else:
		_failed_peers[peer] = true
		if generation == _generation:
			_set_status("Не отправлено. Текст сохранён — повторите попытку.", true)
	_update_send_enabled()

static func _full_time(ms: int) -> String:
	if ms <= 0: return ""
	var local_seconds := float(ms) / 1000.0 + float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	return Time.get_datetime_string_from_unix_time(local_seconds).replace("T", " ").substr(0, 16)

static func _short_time(ms: int) -> String:
	if ms <= 0: return ""
	var local_seconds := float(ms) / 1000.0 + float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	var stamp := Time.get_datetime_string_from_unix_time(local_seconds)
	var today := Time.get_datetime_string_from_system().substr(0, 10)
	return stamp.substr(11, 5) if stamp.substr(0, 10) == today else stamp.substr(8, 2) + "." + stamp.substr(5, 2)

