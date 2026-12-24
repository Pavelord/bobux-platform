extends CanvasLayer
## Game HUD for the embedded, offline Studio client. Never starts a session.
const ChatScene := preload("res://scenes/main/chat_box.tscn")
const Layout := preload("res://addons/roblox_studio/studio_chat_window_layout.gd")
var player: CharacterBody3D
var reset_character: Callable
var menu: PanelContainer
var window_props: Dictionary
var input_props: Dictionary
var health: ProgressBar
var chat: Variant
var inventory: Variant

func configure(character: CharacterBody3D, model: Node, inventory_controller: CanvasLayer) -> void:
	player = character
	inventory = inventory_controller
	if not is_instance_valid(model): return
	var service: Node = model.get_service("TextChatService")
	if not is_instance_valid(service): return
	for node in service.get_children():
		if node.is_queued_for_deletion(): continue
		var props: Variant = node.get_meta("roblox_properties", {})
		if not props is Dictionary: continue
		match node.get_meta("roblox_class", ""):
			"ChatWindowConfiguration": window_props = props.duplicate(true)
			"ChatInputBarConfiguration": input_props = props.duplicate(true)

func _ready() -> void:
	layer = 2
	health = ProgressBar.new()
	health.name = "Health"
	health.anchor_left = 1.0
	health.anchor_right = 1.0
	health.offset_left = -196
	health.offset_right = -16
	health.offset_top = 18
	health.offset_bottom = 36
	health.step = 0.0
	health.show_percentage = false
	health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health.add_theme_stylebox_override("background", _box(Color(0.28, 0.31, 0.33, 0.95)))
	health.add_theme_stylebox_override("fill", _box(Color(0.2, 0.82, 0.36)))
	add_child(health)

	var menu_button := Button.new()
	menu_button.name = "MenuButton"
	menu_button.tooltip_text = "Game menu"
	menu_button.icon = preload("res://assets/ui/menu_icon.png")
	menu_button.expand_icon = true
	menu_button.custom_minimum_size = Vector2(48, 48)
	menu_button.position = Vector2(16, 16)
	menu_button.focus_mode = Control.FOCUS_NONE
	add_child(menu_button)
	if is_instance_valid(inventory):
		var bag := Button.new()
		bag.name = "BackpackButton"
		bag.tooltip_text = "Inventory [`]"
		bag.icon = preload("res://assets/mobile/inventory_icon.png")
		bag.expand_icon = true
		bag.custom_minimum_size = Vector2(48, 48)
		bag.position = Vector2(128, 16)
		bag.focus_mode = Control.FOCUS_NONE
		bag.pressed.connect(func() -> void:
			menu.hide()
			if is_instance_valid(chat): chat.close_chat_panel()
			if is_instance_valid(inventory): inventory.toggle_inventory()
		)
		add_child(bag)
	menu = PanelContainer.new()
	menu.name = "GameMenu"
	menu.position = Vector2(16, 72)
	menu.custom_minimum_size.x = 184
	menu.hide()
	add_child(menu)
	var actions := VBoxContainer.new()
	menu.add_child(actions)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(menu.hide)
	actions.add_child(resume)
	var reset := Button.new()
	reset.text = "Reset Character"
	var emotes := preload("res://scripts/place_editor/studio/play_emotes.gd").new()
	if emotes.setup(player):
		actions.add_child(emotes)
	else:
		emotes.free()
	reset.pressed.connect(func() -> void:
		menu.hide()
		var active_emotes := actions.get_node_or_null("StudioPlayEmotes")
		if active_emotes != null: active_emotes.stop_emote()
		if reset_character.is_valid(): reset_character.call()
	)
	actions.add_child(reset)
	var leave := Button.new()
	leave.name = "LeaveButton"
	leave.text = "Leave"
	leave.tooltip_text = "Use Studio Stop to end the playtest"
	leave.disabled = true
	leave.focus_mode = Control.FOCUS_NONE
	actions.add_child(leave)
	menu_button.pressed.connect(func() -> void:
		if is_instance_valid(chat): chat.close_chat_panel()
		menu.visible = not menu.visible
	)

	if window_props.get("Enabled", true) != false:
		chat = ChatScene.instantiate()
		chat.set("studio_local_only", true)
		chat.set("studio_input_enabled", input_props.get("Enabled", true) != false)
		chat.set("studio_player_name", str(player.get("display_name")))
		chat.set("studio_window_props", window_props)
		chat.set("studio_input_props", input_props)
		add_child(chat)
		chat.toggle_button.pressed.connect(menu.hide)
		chat.chat_input.focus_entered.connect(menu.hide)
	get_viewport().size_changed.connect(_layout_top_hud)
	_layout_top_hud()
	_process(0.0)

func _layout_top_hud() -> void:
	var extent := get_viewport().get_visible_rect().size
	# Maintain a clear gap from the 3-button strip; at narrow widths show
	# the health bar in the second row. The chat panel starts below it.
	var narrow := extent.x < 236.0
	health.offset_left = -196.0 if narrow else maxf(-196.0, 192.0 - extent.x)
	health.offset_top = 68.0 if narrow else 18.0
	health.offset_bottom = health.offset_top + 18.0
	if not is_instance_valid(chat): return
	var panel := chat.get_node("ChatPanel") as Panel
	chat.apply_top_left_layout(72.0)
	var chat_button: Button = chat.toggle_button
	chat_button.custom_minimum_size = Vector2(48.0, 48.0)
	chat_button.size = Vector2(48.0, 48.0)
	Layout.apply(panel, window_props, extent, Vector4(8, 92 if narrow else 72, 8, 72))

func _process(_delta: float) -> void:
	if not is_instance_valid(player): return
	var max_hp := maxf(0.001, float(player.call("get_max_health")))
	health.max_value = max_hp
	health.value = clampf(float(player.call("get_health")), 0.0, max_hp)

func _box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style
