extends ConfirmationDialog
## World-space studs, not node.position or a relative scene-space offset.
## Commit only at Apply. Do not copy rounded display values to untouched axes.
const Pivot := preload("res://addons/roblox_studio/studio_model_pivot.gd")
var host: Node
var request: Dictionary
var fields: Array[LineEdit] = []
var tokens: Array[String] = []
var note := Label.new()
var stale := false


func open(studio: Node, context: Dictionary) -> void:
	host = studio
	request = context
	name = "StudioPivotPosition"
	title = "Set Pivot Position"
	theme = studio.theme
	exclusive = true
	dialog_hide_on_ok = false
	ok_button_text = "Apply"
	host.add_child(self)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var caption := Label.new()
	caption.text = "World position (studs)"
	column.add_child(caption)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for i in 3:
		var axis := Label.new()
		axis.text = ["X", "Y", "Z"][i]
		row.add_child(axis)
		var field := LineEdit.new()
		field.name = axis.text
		field.tooltip_text = axis.text + " (studs)"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.text = String.num(request.frame.origin[i], 6)
		tokens.append(field.text)
		fields.append(field)
		row.add_child(field)
		field.text_changed.connect(_refresh)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(note)
	confirmed.connect(_apply_position)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	_refresh()
	popup_centered_clamped(Vector2i(440, 184), .96)
	fields[0].grab_focus()
	fields[0].select_all()


func _point() -> Vector3:
	var value: Vector3 = request.frame.origin
	for i in 3:
		var token := fields[i].text.strip_edges()
		if token == tokens[i]: continue
		if token.length() > 64 or not token.is_valid_float(): return Vector3.INF
		var number := token.to_float()
		if not is_finite(number) or absf(number) > 1e7: return Vector3.INF
		value[i] = number
	return value


func _refresh(_text: String = "") -> void:
	if stale: return
	var point := _point()
	get_ok_button().disabled = not point.is_finite() or point == request.frame.origin
	note.text = "The model stays in place. Rotate will turn it around this point." if point.is_finite() else "Enter three finite numbers between -10000000 and 10000000."


func _apply_position() -> void:
	if stale or not visible or is_queued_for_deletion() or not is_instance_valid(host) \
			or host != get_parent() or host.is_queued_for_deletion(): return
	var point := _point()
	if not point.is_finite() or point == request.frame.origin:
		_refresh()
		return
	if Pivot.set_position(host, request, point):
		hide()
		queue_free()
	else:
		stale = true
		get_ok_button().disabled = true
		for field in fields: field.editable = false
		note.text = "This model or position is no longer valid. Nothing applied. Reopen Set Pivot Position."
