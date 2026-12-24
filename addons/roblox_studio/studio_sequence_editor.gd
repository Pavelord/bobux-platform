extends VBoxContainer
## Inline Attributes editor. Grid controls are an isolated draft; only Apply
## can write through the metadata owner, and it rechecks the live target.
const Codec := preload("res://addons/roblox_runtime/roblox_attribute_codec.gd")
const Numbers := preload("res://addons/roblox_runtime/roblox_sequence_types.gd")
const MAX_POINTS := 20

var _saved: Dictionary
var _style: RefCounted
var _write: Callable
var _color := false
var _summary: Button
var _draft: VBoxContainer
var _grid: GridContainer
var _error: Label
var _add: Button
var _apply: Button
var _rows: Array = []
var _cells: Array = []
var _swatches: Array[ColorPickerButton] = []
var _syncing := false


static func record_for(value: Variant) -> Dictionary:
	if value is RefCounted and value.get_script() == Codec.Value:
		value = value._bobux_attribute_payload()
	if value is Dictionary and value.get(Codec.MARKER) in ["NumberSequence", "ColorSequence"] and Codec.valid_record(value):
		return value
	return {}


static func _reason(record: Dictionary) -> String:
	# The file codec permits up to 1024 points for compatibility. New Studio
	# values must also fit the Luau constructors; never truncate old values.
	if record.value.size() > MAX_POINTS: return "More than 20 keypoints. Original sequence preserved."
	if not Codec.valid_record(record):
		return "Use finite values, increasing or equal times from 0 to 1, and non-negative envelopes."
	if record[Codec.MARKER] == "ColorSequence":
		for row in record.value:
			for i in range(1, 4):
				if row[i] < 0 or row[i] > 1: return "Color channels must be between 0 and 1."
	return ""


static func _display(value: float) -> String:
	var short := String.num(value, 7).trim_suffix(".0")
	return short if Numbers.f32(short) == value else String.num_scientific(value)


func configure(key: String, record: Dictionary, style: RefCounted, write: Callable) -> void:
	_saved = record.duplicate(true)
	_color = record[Codec.MARKER] == "ColorSequence"
	_style = style
	_write = write
	set_meta("property_label", key)
	add_theme_constant_override("separation", 2)
	var header := HBoxContainer.new()
	add_child(header)
	var caption := _label(key)
	caption.clip_text = true
	caption.custom_minimum_size = Vector2(80, 22)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.tooltip_text = key
	header.add_child(caption)
	_summary = _button("AttributeValue", "", _toggle)
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.clip_text = true
	header.add_child(_summary)
	var reason := _reason(_saved)
	if not reason.is_empty():
		_summary.text = "Read-only"
		_summary.tooltip_text = reason
		_summary.disabled = true
		return
	_draft = VBoxContainer.new()
	_draft.name = "SequenceDraft"
	add_child(_draft)
	var toolbar := HBoxContainer.new()
	_draft.add_child(toolbar)
	_add = _button("AddKey", "+ Key", _insert)
	_add.tooltip_text = "Insert a keypoint in the widest interval"
	toolbar.add_child(_add)
	_apply = _button("ApplySequence", "Apply", _commit)
	toolbar.add_child(_apply)
	toolbar.add_child(_button("CancelSequence", "Cancel", _close))
	_grid = GridContainer.new()
	_grid.name = "Keypoints"
	_grid.columns = 6 if _color else 4
	_grid.add_theme_constant_override("h_separation", 3)
	_grid.add_theme_constant_override("v_separation", 2)
	_draft.add_child(_grid)
	_error = _label("")
	_error.name = "SequenceError"
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.add_theme_color_override("font_color", Color("#B53A32"))
	_draft.add_child(_error)
	_close()


func _button(id: String, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 22
	_style._style_property_control(button)
	button.pressed.connect(action)
	return button


func _label(text_: String) -> Label:
	var label_ := Label.new()
	label_.text = text_
	label_.add_theme_font_size_override("font_size", 11)
	label_.add_theme_color_override("font_color", Color("#34373B"))
	return label_


func _toggle() -> void:
	if _draft.visible:
		_draft.hide()
		_summary.text = "▸ %d keys ⋯" % _rows.size()
		_summary.tooltip_text = "Resume draft. Apply to save, or Cancel to discard."
		return
	if _cells.is_empty(): _build_rows(_saved.value)
	_draft.show()
	_summary.text = "▾ %d keys" % _rows.size()
	_summary.tooltip_text = "Collapse without discarding edits"


func _clear_rows() -> void:
	for cell in _grid.get_children():
		_grid.remove_child(cell)
		cell.queue_free()
	_cells.clear()
	_swatches.clear()
	_rows.clear()


func _close() -> void:
	_draft.hide()
	_clear_rows()
	_summary.text = "▸ %d keys ⋯" % _saved.value.size()
	_summary.tooltip_text = "Edit " + str(_saved[Codec.MARKER])


func _build_rows(points: Array) -> void:
	_clear_rows()
	_rows = points.duplicate(true)
	var labels := ["Time","R","G","B"] if _color else ["Time","Value","Envelope"]
	for title_ in labels:
		_grid.add_child(_label(title_))
	if _color: _grid.add_child(_label("RGB"))
	_grid.add_child(_label(""))
	for i in _rows.size():
		var endpoint := i == 0 or i == _rows.size() - 1
		var fields := []
		for j in labels.size():
			var input_ := LineEdit.new()
			input_.name = str(labels[j]) + str(i)
			input_.text = _display(_rows[i][j])
			input_.editable = j != 0 or not endpoint
			input_.tooltip_text = "Key %d: %s" % [i + 1, labels[j]]
			if _color and j > 0: input_.tooltip_text += " (0–1)"
			input_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			input_.custom_minimum_size.y = 22
			input_.add_theme_constant_override("minimum_character_width", 3)
			_style._style_property_control(input_)
			input_.text_changed.connect(_refresh)
			_grid.add_child(input_)
			fields.append(input_)
		_cells.append(fields)
		if _color:
			var swatch := ColorPickerButton.new()
			swatch.name = "Color" + str(i)
			swatch.tooltip_text = "Choose color for key %d" % (i + 1)
			swatch.edit_alpha = false
			swatch.custom_minimum_size = Vector2(24,22)
			swatch.color_changed.connect(_pick.bind(i))
			_grid.add_child(swatch)
			_swatches.append(swatch)
		var remove := _button("Remove" + str(i), "×", _remove.bind(i))
		remove.tooltip_text = "Fixed endpoint" if endpoint else "Delete key %d" % (i + 1)
		remove.disabled = endpoint
		_grid.add_child(remove)
	_summary.text = "▾ %d keys" % _rows.size()
	_refresh()


func _pick(color: Color, index: int) -> void:
	if _syncing or index >= _cells.size(): return
	for j in 3: _cells[index][j + 1].text = _display(color[j])
	_refresh()


func _read(skip := -1) -> Dictionary:
	var points := []
	for i in _cells.size():
		if i == skip: continue
		var point := []
		for j in _cells[i].size():
			var token: String = _cells[i][j].text.strip_edges()
			if not token.is_valid_float():
				return {"error":"Key %d: enter a number in every field." % (i + 1)}
			# Preserve unedited components, including legacy precision.
			var original: float = _rows[i][j]
			point.append(original if token == _display(original) else token.to_float())
		points.append(point)
	var record := Codec.record(_saved[Codec.MARKER], points)
	var reason := _reason(record)
	if not reason.is_empty(): return {"error":reason}
	# Validate before and after rounding only changed components. Rounding
	# must not disguise a reversed time or a tiny negative envelope.
	var at := 0
	for i in _rows.size():
		if i == skip: continue
		for j in _rows[i].size():
			if points[at][j] != _rows[i][j]: points[at][j] = Numbers.f32(points[at][j])
		at += 1
	reason = _reason(record)
	return record if reason.is_empty() else {"error":reason}


func _refresh(_text := "") -> void:
	if _syncing: return
	var next := _read()
	_error.text = next.get("error", "")
	_error.visible = not _error.text.is_empty()
	_apply.disabled = _error.visible
	_add.disabled = _error.visible or _rows.size() >= MAX_POINTS
	if _color and not _error.visible:
		_syncing = true
		for i in _swatches.size():
			var point: Array = next.value[i]
			_swatches[i].color = Color(point[1],point[2],point[3])
		_syncing = false


func _insert() -> void:
	if _rows.size() >= MAX_POINTS: return
	var next := _read()
	if next.has("error"): return
	var points: Array = next.value
	var index := 1
	for i in range(2, points.size()):
		if points[i][0] - points[i-1][0] > points[index][0] - points[index-1][0]: index = i
	var midpoint := []
	for j in points[index].size():
		midpoint.append(Numbers.f32((points[index-1][j] + points[index][j]) * 0.5))
	points.insert(index, midpoint)
	_build_rows(points)
	_cells[index][0].grab_focus()


func _remove(index: int) -> void:
	if index <= 0 or index >= _rows.size()-1: return
	var next := _read(index)
	if not next.has("error"): _build_rows(next.value)


func _commit() -> void:
	if not is_inside_tree() or not _draft.is_visible_in_tree() or is_queued_for_deletion(): return
	var next := _read()
	if next.has("error"):
		_refresh()
		return
	if not _write.call(_saved, next):
		_error.text = "The target or attribute changed. Cancel and reopen Properties."
		_error.show()
		return
	_saved = next
	_close()
