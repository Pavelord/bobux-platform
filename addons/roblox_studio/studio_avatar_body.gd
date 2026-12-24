extends HBoxContainer
## Game-wide body options. A selected NPC is never the target of this panel.
const Body = preload("res://scripts/player/avatar_body_scale.gd")
const Preview = preload("res://addons/roblox_studio/studio_r6_preview.gd")
const Geometry = preload("res://addons/roblox_runtime/bobux_r6_geometry.gd")
var mode := OptionButton.new()
var low := SpinBox.new()
var high := SpinBox.new()
var summary := Label.new()
var preview := Preview.new()
var initial := Vector2.ZERO


func build(settings: Dictionary) -> void:
	name = "Body"
	add_theme_constant_override("separation", 14)
	initial = Body.limits(settings)
	var parts := Geometry.parts()
	add_child(preview)
	if not parts.is_empty():
		preview.show_profile(parts)
	else:
		preview.hide()
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 244
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	_caption(column, "Players in this place only. Placed rigs are unchanged.")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	_caption(grid, "Scale", false)
	mode.name = "ScaleMode"
	mode.add_item("Player Choice")
	mode.add_item("Custom Scale")
	mode.select(0 if initial == Vector2.ZERO else 1)
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode.item_selected.connect(_mode_changed)
	grid.add_child(mode)
	_add_limit(grid, low, "Minimum", initial.x)
	_add_limit(grid, high, "Maximum", initial.y)
	low.value_changed.connect(_change_limit.bind(true))
	high.value_changed.connect(_change_limit.bind(false))
	summary.name = "BodyHeight"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(summary)
	_caption(column, "Set both limits to the same height to fit every player. Proportions stay the same.")
	_mode_changed(mode.selected)


func _caption(parent: Control, text: String, wrap: bool = true) -> void:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _add_limit(grid: GridContainer, spin: SpinBox, label: String, current: float) -> void:
	_caption(grid, label, false)
	spin.name = label
	spin.min_value = Body.MIN_HEIGHT
	spin.max_value = Body.MAX_HEIGHT
	spin.step = 0.01
	spin.suffix = "studs"
	spin.value = current if current > 0 else Body.rest_height()
	spin.tooltip_text = "Bobux body range: %.0f to %.0f studs" % [Body.MIN_HEIGHT, Body.MAX_HEIGHT]
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(spin)


func _mode_changed(index: int) -> void:
	low.editable = index == 1
	high.editable = index == 1
	_refresh()


func _change_limit(value: float, is_minimum: bool) -> void:
	if low.value > high.value:
		var other := high if is_minimum else low
		other.set_value_no_signal(value)
	_refresh()


func _refresh() -> void:
	var target := Body.target_height(_bounds())
	summary.text = "Classic R6: %.2f studs" % target
	preview.show_body_scale(target / Body.rest_height())


func _bounds() -> Vector2:
	return Vector2.ZERO if mode.selected == 0 else Vector2(low.value, high.value)


func write_if_changed(settings: Dictionary) -> bool:
	var bounds := _bounds()
	if bounds.is_equal_approx(initial):
		return false
	if bounds == Vector2.ZERO:
		settings.erase(Body.KEY)
	else:
		settings[Body.KEY] = {"min": low.value, "max": high.value}
	return true
