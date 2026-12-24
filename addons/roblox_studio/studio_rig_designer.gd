extends VBoxContainer
## Local flat clothing for the selected rig. Draw a private 1280px atlas
## in memory, then let the same panel splitter, image cache and undo path
## handle it as an ordinary template. No files or profile changes on preview.
signal redesigned
const Cloth := preload("res://addons/roblox_studio/studio_rig_clothing.gd")
const Template := preload("res://scripts/avatar/avatar_template_processor.gd")
const STYLES := {"shirt": ["Varsity", "Pocket tee"], "pants": ["Track pants", "Shorts"]}
const PALETTES := {
	"shirt": [Color("#1b426b"), Color("#ffca61")],
	"pants": [Color("#283242"), Color("#76e6bb")],
}
const TAG := "local_design"
var rows := {}
var _pending := false
var _sample := {}


func build(wardrobe: HBoxContainer) -> void:
	name = "ClassicDesigner"
	for slot: String in STYLES:
		# As with Remove, this private non-file option clears any previous
		# draft snapshot in the slot. It is never interpreted as a path.
		var picker: OptionButton = wardrobe._pickers[slot]
		picker.add_item("Design " + slot + "…")
		picker.set_item_metadata(picker.item_count - 1, TAG)
		picker.set_item_tooltip(picker.item_count - 1, "Make a classic " + slot + " from two colors. Local to this character.")
		var line := HBoxContainer.new()
		add_child(line)
		var style := OptionButton.new()
		style.name = slot.capitalize() + "Cut"
		style.accessibility_name = slot.capitalize() + " style"
		style.custom_minimum_size = Vector2(112, 28)
		style.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		style.fit_to_longest_item = false
		style.clip_text = true
		for label in STYLES[slot]: style.add_item(label)
		line.add_child(style)
		style.item_selected.connect(_changed)
		rows[slot] = {"line": line, "picker": picker, "style": style,
			"base": _swatch(line, slot, "Base", PALETTES[slot][0]),
			"trim": _swatch(line, slot, "Trim", PALETTES[slot][1])}
		line.hide()
	hide()


func _swatch(line: HBoxContainer, slot: String, label: String, initial: Color) -> ColorPickerButton:
	var caption := Label.new()
	caption.text = label
	caption.add_theme_font_size_override("font_size", 12)
	line.add_child(caption)
	var picker := ColorPickerButton.new()
	picker.name = slot.capitalize() + label
	picker.color = initial
	picker.edit_alpha = false
	picker.tooltip_text = slot.capitalize() + " " + label.to_lower() + " color"
	picker.accessibility_name = picker.tooltip_text
	picker.custom_minimum_size = Vector2(44, 28)
	picker.color_changed.connect(_changed)
	line.add_child(picker)
	return picker


func _changed(_value: Variant) -> void:
	# Merge picker drag notifications within a frame. Never commit an
	# earlier sample if Apply arrives before this deferred refresh.
	if _pending: return
	_pending = true
	_flush.call_deferred()


func _flush() -> void:
	if not _pending or not is_inside_tree() or is_queued_for_deletion(): return
	_pending = false
	redesigned.emit()


func active(slot: String) -> bool:
	var picker: OptionButton = rows[slot].picker
	if picker.selected < 0: return false
	var tag: Variant = picker.get_item_metadata(picker.selected)
	return tag is String and tag == TAG


func _description() -> Dictionary:
	var state := {}
	for slot: String in rows:
		if not active(slot): continue
		var row: Dictionary = rows[slot]
		var base: Color = row.base.color
		var trim: Color = row.trim.color
		state[slot] = [row.style.selected, base, trim]
	return state


func current() -> bool:
	return not _pending and _sample == _description()


# Resolve selections against fresh controls; never copy GUI nodes, images,
# callbacks or profile fields from the moving preview into the editor.
func copy_choices(source: VBoxContainer) -> bool:
	if not is_instance_valid(source) or source == self or source.get_script() != get_script() or not source.current(): return false
	var old: Dictionary = source._sample
	for slot: String in rows:
		if active(slot) != old.has(slot): return false
		if not old.has(slot): continue
		var values: Array = old[slot]
		if values.size() != 3 or values[0] not in [0, 1] or not values[1] is Color or not values[2] is Color \
				or not _valid(values[1]) or not _valid(values[2]): return false
	for slot: String in rows:
		if not old.has(slot): continue
		rows[slot].style.select(old[slot][0])
		rows[slot].base.color = old[slot][1]
		rows[slot].trim.color = old[slot][2]
	return _description() == old


func preview(garments: Dictionary) -> Dictionary:
	_pending = false
	_sample = _description()
	visible = not _sample.is_empty()
	var local := garments.duplicate(false)
	for slot: String in rows:
		rows[slot].line.visible = _sample.has(slot)
		if not _sample.has(slot): continue
		var values: Array = _sample[slot]
		if values[0] not in [0, 1] or not _valid(values[1]) or not _valid(values[2]): continue
		local[slot] = {"image": _atlas(slot, values[0], values[1], values[2])}
	return local


static func _valid(ink: Color) -> bool:
	return is_finite(ink.r) and is_finite(ink.g) and is_finite(ink.b) and ink.a == 1.0 \
			and minf(ink.r, minf(ink.g, ink.b)) >= 0 and maxf(ink.r, maxf(ink.g, ink.b)) <= 1


static func _mark(page: Image, tile: Rect2i, ink: Color, x: float, y: float, width: float, height: float) -> void:
	var size_ := Vector2(tile.size)
	var start := Vector2i((size_ * Vector2(x, y)).round())
	var end := Vector2i((size_ * Vector2(x + width, y + height)).round())
	page.fill_rect(Rect2i(tile.position + start, end - start), ink)


static func _jacket(page: Image, tile: Rect2i, face: int, main: Color, edge: Color, short: bool) -> void:
	page.fill_rect(tile, main)
	if face == 1 or face == 4: return
	if not short:
		_mark(page, tile, edge, 0, .88, 1, .035)
		_mark(page, tile, edge, 0, .94, 1, .06)
	if face != 5: return
	_mark(page, tile, edge, .32, 0, .36, .055)
	_mark(page, tile, edge, .38, .055, .24, .035)
	if short:
		_mark(page, tile, edge, .63, .31, .22, .19)
		_mark(page, tile, main, .65, .34, .18, .025)
		_mark(page, tile, edge, .67, .5, .14, .025)
	else:
		_mark(page, tile, edge, .471, .09, .058, .79)
		for i in 5: _mark(page, tile, main, .489, .16 + i * .15, .022, .022)
		for x in [.16, .79]: _mark(page, tile, edge, x, .58, .05, .19)


static func _limb(page: Image, tile: Rect2i, base: Color, trim: Color, short: bool, arm: bool, face: int, outer: bool) -> void:
	var ground := trim if arm and not short else base
	var accent := base if arm and not short else trim
	if face == 1 or face == 4:
		if face == 1 or not short: page.fill_rect(tile, ground)
		return
	if short:
		# Stop within the upper segment, not one pixel onto the next joint.
		var end := .38 if arm else .42
		_mark(page, tile, ground, 0, 0, 1, end)
		_mark(page, tile, accent, 0, end - .075, 1, .075)
		return
	page.fill_rect(tile, ground)
	if outer and not arm:
		_mark(page, tile, accent, .28, 0, .17, .79)
		_mark(page, tile, accent, .55, 0, .17, .79)
	_mark(page, tile, accent, 0, .78, 1, .04)
	_mark(page, tile, accent, 0, .87, 1, .07)


static func _atlas(slot: String, cut: int, base: Color, trim: Color) -> Image:
	var side: int = Template.OUTPUT_SIZE
	var page := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	page.fill(Color.TRANSPARENT)
	var bleed := Vector2i.ONE * Cloth.Player.AVATAR_TEMPLATE_REGION_BLEED_PX
	var size_ := Vector2(side, side)
	var arms := slot == "shirt"
	var limbs := ["Torso", "Left Arm", "Right Arm"] if arms else ["Torso", "Left Leg", "Right Leg"]
	for limb: String in limbs:
		for face in 6:
			var region: Rect2 = Cloth.CHARTS[limb][face]
			var tile := Rect2i(Vector2i((size_ * region.position).round()) - bleed,
				Vector2i((size_ * region.size).round()) + bleed * 2)
			if limb != "Torso":
				var outer := face == (0 if limb.begins_with("Left") else 3)
				_limb(page, tile, base, trim, cut == 1, arms, face, outer)
			elif arms:
				_jacket(page, tile, face, base, trim, cut == 1)
			elif face == 4: page.fill_rect(tile, base)
			elif face != 1:
				# Fallback for pants alone: waistband only, not a second shirt.
				_mark(page, tile, trim, 0, .88, 1, .05)
				_mark(page, tile, base, 0, .93, 1, .07)
	return page