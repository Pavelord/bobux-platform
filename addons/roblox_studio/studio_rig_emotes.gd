extends HBoxContainer
## Local Bobux gesture cards. The line icons and procedural angles below are
## independent drawings and motions. No AnimationId, import, or event handler.
const Basic := preload("res://addons/roblox_studio/studio_rig_motion_check.gd")
const LABELS := ["Shrug", "Hello", "Point"]
const PERIODS := [2.4, 3.2, 2.6]
const BLUE := Color("#1663CD")


func build(page: VBoxContainer, movement: Control, group: ButtonGroup, pick: Callable) -> void:
	name = "AnimationKinds"
	var sections := ButtonGroup.new()
	var standard := _section("Movement", sections)
	var gestures := _section("Emotes", sections)
	var tray := VBoxContainer.new()
	tray.name = "LocalGestures"
	page.add_child(tray)
	var row := HBoxContainer.new()
	tray.add_child(row)
	for i in LABELS.size():
		var button := Button.new()
		button.name = "Emote" + LABELS[i]
		button.accessibility_name = LABELS[i]
		button.tooltip_text = "Preview " + LABELS[i] + " on this mannequin."
		button.custom_minimum_size = Vector2(76, 70)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = group
		var selected := StyleBoxFlat.new()
		selected.bg_color = BLUE
		selected.set_corner_radius_all(5)
		button.add_theme_stylebox_override("pressed", selected)
		button.add_theme_stylebox_override("hover_pressed", selected)
		button.draw.connect(_card.bind(button, i))
		button.pressed.connect(pick.bind(i))
		row.add_child(button)
	var note := Label.new()
	note.text = "Local gestures repeat in this preview only."
	note.add_theme_font_size_override("font_size", 12)
	note.clip_text = true
	tray.add_child(note)
	gestures.toggled.connect(func(enabled: bool):
		movement.visible = not enabled
		tray.visible = enabled)
	tray.hide()
	standard.button_pressed = true


func _section(label: String, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.name = label
	button.text = label
	button.toggle_mode = true
	button.button_group = group
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(button)
	return button


func _card(button: Button, action: int) -> void:
	var ink := Color.WHITE if button.button_pressed else button.get_theme_color("font_color")
	var spot := Vector2(button.size.x * .5, 8)
	button.draw_circle(spot + Vector2(0, 7), 5, ink)
	button.draw_line(spot + Vector2(0, 16), spot + Vector2(0, 35), ink, 6, true)
	button.draw_line(spot + Vector2(-8, 18), spot + Vector2(8, 18), ink, 4, true)
	var right := [Vector2(-13, 25), Vector2(-21, 15)]
	var left := [Vector2(13, 25), Vector2(21, 15)]
	if action > 0: left = [Vector2(11, 24), Vector2(11, 33)]
	if action == 1: right = [Vector2(-16, 13), Vector2(-19, 2)]
	if action == 2: right = [Vector2(-15, 18), Vector2(-25, 18)]
	for side in 2:
		var ends := right if side == 0 else left
		var start := Vector2(-8 if side == 0 else 8, 18)
		button.draw_polyline(PackedVector2Array([spot + start, spot + ends[0], spot + ends[1]]), ink, 3, true)
		button.draw_circle(spot + ends[1], 2.5, ink)
	button.draw_string(button.get_theme_default_font(), Vector2(0, button.size.y - 8), LABELS[action],
			HORIZONTAL_ALIGNMENT_CENTER, button.size.x, 13, ink)


static func sample(segmented: bool, action: int, fraction: float) -> Dictionary:
	if action < 0 or action >= LABELS.size() or not is_finite(fraction): return {}
	var t := fposmod(fraction, 1.0)
	var lift := smoothstep(.02, .23, t) * (1.0 - smoothstep(.70, .95, t))
	var wave := sin(TAU * 3.0 * clampf((t - .2) / .53, 0.0, 1.0)) * lift
	var nod := sin(TAU * t) * lift
	var pose := {}
	# No hip translation: the feet stay planted when the head, shoulders
	# and elbows move. R6 reaches farther at the shoulder in lieu of wrists.
	match action:
		0:
			pose.Head = Basic._turn(-10.0 * lift, 9.0 * nod, 11.0 * lift)
			if segmented: pose.UpperTorso = Basic._turn(5.0 * lift)
		1:
			pose.Head = Basic._turn(5.0 * nod, 8.0 * lift, -7.0 * lift)
			if segmented: pose.UpperTorso = Basic._turn(0.0, 7.0 * lift, -5.0 * lift)
		2:
			pose.Head = Basic._turn(-4.0 * lift, 13.0 * lift)
			if segmented: pose.UpperTorso = Basic._turn(-4.0 * lift, -9.0 * lift)
	for side: String in ["Right", "Left"]:
		var raised := side == "Right"
		var axis := -1.0 if raised else 1.0
		var shoulder := side + ("UpperArm" if segmented else " Arm")
		var flex := 0.0
		var roll := 0.0
		var elbow := 0.0
		var wrist := 0.0
		match action:
			0:
				flex = 35.0 if segmented else 89.0
				roll = axis * 34.0
				elbow = 88.0
				wrist = axis * 36.0
			1:
				flex = 21.0 if raised else -5.0
				roll = -130.0 if raised else 5.0
				elbow = 26.0 if raised else 6.0
				wrist = 8.0 if raised else 0.0
			2:
				flex = (96.0 if segmented else 92.0) if raised else -10.0
				roll = -8.0 if raised else 5.0
				elbow = 2.0 if raised else 9.0
		var arc := wave if raised and action == 1 else 0.0
		pose[shoulder] = Basic._turn(flex * lift, 0.0, roll * lift + (15.0 if segmented else 23.0) * arc)
		if segmented:
			pose[side + "LowerArm"] = Basic._turn(elbow * lift, 0.0, 12.0 * arc)
			pose[side + "Hand"] = Basic._turn(-.2 * elbow * lift, 0.0, wrist * lift + 18.0 * arc)
	return pose