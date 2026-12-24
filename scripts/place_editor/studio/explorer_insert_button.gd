extends Button
## One actual, keyboard-independent hit target for the hovered Explorer row.
## The native TreeItem slot is reserved for clipped / deeply nested labels.
var host: Control
var tree: Tree
var _scroll := Vector2.ZERO
var _selected := false

func install(studio: Control) -> void:
	host = studio
	tree = host.explorer_tree
	name = "ExplorerInsertButton"
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Insert Object (Ctrl+I)"
	flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	size = Vector2(18, 18)
	hide()
	set_process(false)
	tree.add_child(self)
	tree.resized.connect(_update_rect)
	mouse_exited.connect(_leave)
	pressed.connect(_insert)

func _draw() -> void:
	var center := size * 0.5
	var ink := Color("#2276CA") if _selected and not is_hovered() else Color.WHITE
	var fill := Color("#176BC4") if is_hovered() else (Color.WHITE if _selected else Color("#646973"))
	draw_circle(center, 6.7, fill, true, -1.0, true)
	draw_line(center - Vector2(3.9, 0), center + Vector2(3.9, 0), ink, 1.5, true)
	draw_line(center - Vector2(0, 3.9), center + Vector2(0, 3.9), ink, 1.5, true)

func _insert() -> void:
	var item: TreeItem = host.explorer_hover_item
	if is_instance_valid(item) and item.get_tree() == tree:
		host._on_explorer_tree_button_clicked(item, 0, 1, MOUSE_BUTTON_LEFT)

func _leave() -> void:
	if not Rect2(Vector2.ZERO, tree.size).has_point(tree.get_local_mouse_position()):
		track(null)

func track(item: TreeItem) -> void:
	var old: TreeItem = host.explorer_hover_item
	if old == item and is_instance_valid(item): return
	if is_instance_valid(old) and old.get_button_count(0) > 0:
		old.set_button_color(0, 0, Color.TRANSPARENT)
		old.set_button_disabled(0, 0, true)
	host.explorer_hover_item = item
	hide()
	set_process(is_instance_valid(item))
	if is_instance_valid(item): _update_rect()

func _process(_delta: float) -> void:
	var current: TreeItem = host.explorer_hover_item
	if not is_instance_valid(current) or current.get_tree() != tree or not tree.is_visible_in_tree():
		track(null)
	elif tree.get_scroll() != _scroll:
		track(tree.get_item_at_position(tree.get_local_mouse_position()))
		if _scroll != tree.get_scroll(): _update_rect()
	elif current.is_selected(0) != _selected:
		_update_rect()

func _update_rect() -> void:
	hide()
	var item: TreeItem = host.explorer_hover_item
	_scroll = tree.get_scroll()
	if not is_instance_valid(item) or item.get_tree() != tree or item.get_button_count(0) == 0: return
	_selected = item.is_selected(0)
	if host._is_studio_editing_locked(false): return
	var rect := tree.get_item_area_rect(item, 0)
	if rect.size.y <= 0: return
	var depth := 0
	var parent := item.get_parent()
	while parent != null:
		depth += 1
		parent = parent.get_parent()
	var text_width := tree.get_theme_font("font").get_string_size(item.get_text(0), HORIZONTAL_ALIGNMENT_LEFT, -1, tree.get_theme_font_size("font_size")).x
	var indent := depth * tree.get_theme_constant("item_margin")
	var gap := tree.get_theme_constant("h_separation")
	var icon_width := 16 + gap if item.get_icon(0) != null else 0
	var x := rect.position.x + indent + icon_width + text_width + gap + 3.0
	position = Vector2(roundf(x), rect.position.y + floorf((rect.size.y - size.y) * 0.5))
	# Keep the circle adjacent to the text unless this would cover a scrollbar.
	var clipped := x < 0 or x + size.x > minf(tree.size.x - 15.0, rect.end.x - 3.0)
	item.set_button_disabled(0, 0, not clipped)
	item.set_button_color(0, 0, (Color.WHITE if _selected else Color("#236ABE")) if clipped else Color.TRANSPARENT)
	visible = not clipped and position.y >= 0 and position.y + size.y <= tree.size.y
	queue_redraw()
