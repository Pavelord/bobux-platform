extends Control
## ScrollContainer section with fixed logical row positions and a small pool.
## During a fast fling, lightweight skeletons keep positions/names visible;
## real buttons and thumbnails mount cooperatively within a frame budget.
const CARD_W := 162
const NORMAL_H := 268
const EVENT_H := 338
const H_GAP := 12
const V_GAP := 18
const OVERSCAN := 230.0
const IDLE_POOL_LIMIT := 6
const MAX_BIND_FAST := 2
const MAX_BIND_IDLE := 5

var _items: Array = []
var _create_card: Callable
var _bind_card: Callable
var _unbind_card: Callable
var _scroll: ScrollContainer
var _columns := 1
var _row_starts: PackedInt32Array = []
var _row_heights: PackedInt32Array = []
var _total_height := 0
var _active: Dictionary = {}
var _pool: Array[Control] = []
var _placeholders: Array[int] = []
var _scheduled := false
var _continue_scheduled := false
var _last_scroll_msec := -1000
var _last_fling_msec := -1000
var _last_scroll_value := 0.0
var _last_processed_frame := -1

func configure(items: Array, scroll: ScrollContainer, create_card: Callable, bind_card: Callable, unbind_card: Callable) -> void:
	_items = items
	_scroll = scroll
	_create_card = create_card
	_bind_card = bind_card
	_unbind_card = unbind_card
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.x = CARD_W
	_relayout()

func _ready() -> void:
	resized.connect(_on_size_changed)
	visibility_changed.connect(_schedule_update)
	if is_instance_valid(_scroll):
		_scroll.get_v_scroll_bar().value_changed.connect(_on_scroll_changed)
		_scroll.resized.connect(_schedule_update)
	_schedule_update()

func _on_size_changed() -> void:
	var cols := maxi(1, floori((size.x + H_GAP) / float(CARD_W + H_GAP)))
	if cols != _columns:
		_columns = cols
		_relayout()
	_schedule_update()

func _on_scroll_changed(value: float) -> void:
	var delta := absf(value-_last_scroll_value)
	if delta > 8.0:
		_last_scroll_msec = Time.get_ticks_msec()
		if is_instance_valid(_scroll) and delta > maxf(120.0,_scroll.size.y*0.30):
			_last_fling_msec = _last_scroll_msec
			_scroll.set_meta("catalog_fling_msec",_last_fling_msec)
	_last_scroll_value = value
	_schedule_update()

func _relayout() -> void:
	_row_starts.clear()
	_row_heights.clear()
	_total_height = 0
	for start in range(0, _items.size(), _columns):
		var row_h := NORMAL_H
		for i in range(start, mini(start+_columns,_items.size())):
			var item: Dictionary = _items[i]
			if bool(item.get("event_item",false)) or not str(item.get("winterfest_kind","")).is_empty():
				row_h = EVENT_H
				break
		_row_starts.append(_total_height)
		_row_heights.append(row_h)
		_total_height += row_h + V_GAP
	custom_minimum_size.y = maxi(0, _total_height - V_GAP)

func _schedule_update() -> void:
	if _scheduled or not is_inside_tree(): return
	_scheduled = true
	call_deferred("_update_visible")

func _continue_next_frame() -> void:
	if _continue_scheduled or not is_inside_tree(): return
	_continue_scheduled = true
	await get_tree().process_frame
	_continue_scheduled = false
	_schedule_update()

func _cell_position(index: int) -> Vector2:
	var row: int = index / _columns
	return Vector2((index % _columns)*(CARD_W+H_GAP),_row_starts[row])

func _card_height(index: int) -> int:
	return _row_heights[index / _columns]

func _draw() -> void:
	# Fast scroll placeholders have no Control subtrees, texture loads, or
	# network work. Both title and slot stay at their true logical position.
	if _placeholders.is_empty() or not is_instance_valid(_scroll): return
	var font := get_theme_default_font()
	var top := _scroll.get_global_rect().position.y - get_global_rect().position.y
	var bottom := top + _scroll.size.y
	for index in _placeholders:
		var pos := _cell_position(index)
		if pos.y > bottom or pos.y + _card_height(index) < top: continue
		draw_rect(Rect2(pos,Vector2(CARD_W,152)),Color("#eeeeee"))
		draw_rect(Rect2(pos,Vector2(CARD_W,152)),Color("#dddddd"),false,1.0)
		var item: Dictionary = _items[index]
		draw_string(font,pos+Vector2(2,169),str(item.get("name","Unknown Item")),HORIZONTAL_ALIGNMENT_LEFT,CARD_W-4,12,Color("#0074bd"))
		draw_rect(Rect2(pos+Vector2(2,185),Vector2(96,9)),Color("#e5e5e5"))
		draw_rect(Rect2(pos+Vector2(2,210),Vector2(68,23)),Color("#e5e5e5"))

func _update_visible() -> void:
	_scheduled = false
	if not is_inside_tree() or not is_instance_valid(_scroll) or not _create_card.is_valid(): return
	var process_frame := Engine.get_process_frames()
	if _last_processed_frame == process_frame:
		_continue_next_frame()
		return
	_last_processed_frame = process_frame
	var wanted: Dictionary = {}
	var view_center := 0.0
	if is_visible_in_tree() and size.x >= CARD_W:
		var rect := get_global_rect()
		var viewport := _scroll.get_global_rect()
		var top := viewport.position.y - rect.position.y - OVERSCAN
		var bottom := viewport.end.y - rect.position.y + OVERSCAN
		view_center = (top+bottom)*0.5
		if (bottom < 0.0 or top > _total_height) and _active.is_empty() and _placeholders.is_empty() and _pool.size() <= IDLE_POOL_LIMIT: return
		for row in range(_row_starts.size()):
			var y := _row_starts[row]
			if y > bottom: break
			if y + _row_heights[row] < top: continue
			for i in range(row*_columns, mini((row+1)*_columns,_items.size())):
				wanted[i] = true

	for old_index in _active.keys():
		if wanted.has(old_index): continue
		var card: Control = _active[old_index]
		_active.erase(old_index)
		_unbind_card.call(card)
		card.hide()
		_pool.append(card)

	var missing: Array[int] = []
	for index in wanted:
		if _active.has(index):
			var existing: Control = _active[index]
			var pos := _cell_position(index)
			var desired_size := Vector2(CARD_W,_card_height(index))
			if existing.position != pos: existing.position = pos
			if existing.size != desired_size: existing.size = desired_size
		else:
			missing.append(index)
	missing.sort_custom(func(a:int,b:int):
		var da := absf(_cell_position(a).y + _card_height(a)*0.5 - view_center)
		var db := absf(_cell_position(b).y + _card_height(b)*0.5 - view_center)
		return a < b if is_equal_approx(da,db) else da < db)
	# Shared per-scroll frame quota, including section boundaries, prevents an
	# input frame from mounting 20/40 controls after a large scrollbar jump.
	var frame := Engine.get_process_frames()
	if int(_scroll.get_meta("catalog_bind_frame",-1)) != frame:
		_scroll.set_meta("catalog_bind_frame",frame)
		_scroll.set_meta("catalog_bind_used",0)
	var now := Time.get_ticks_msec()
	# A full-row fling is just navigation. Text skeletons track it without
	# repeatedly creating controls that would disappear in the next frame.
	var limit := 0 if now - _last_fling_msec < 42 else (MAX_BIND_FAST if now-_last_scroll_msec < 90 else MAX_BIND_IDLE)
	var used := int(_scroll.get_meta("catalog_bind_used",0))
	var budget := maxi(0,limit-used)
	var mounted := 0
	var begin := Time.get_ticks_usec()
	for index in missing:
		if mounted >= budget or (mounted > 0 and Time.get_ticks_usec()-begin > 1700): break
		var card: Control
		if not _pool.is_empty(): card = _pool.pop_back()
		else:
			card = _create_card.call() as Control
			if card == null: continue
			card.hide()
			add_child(card)
		_active[index] = card
		card.position = _cell_position(index)
		card.size = Vector2(CARD_W,_card_height(index))
		_bind_card.call(card,_items[index])
		card.show()
		mounted += 1
	_scroll.set_meta("catalog_bind_used",used+mounted)
	var next_placeholders: Array[int] = []
	for index in missing:
		if not _active.has(index): next_placeholders.append(index)
	if _placeholders != next_placeholders:
		_placeholders = next_placeholders
		queue_redraw()
	if not _placeholders.is_empty(): _continue_next_frame()

	if _active.is_empty() and wanted.is_empty():
		while _pool.size() > IDLE_POOL_LIMIT:
			var card: Control = _pool.pop_back()
			remove_child(card)
			card.queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_scroll):
		var bar := _scroll.get_v_scroll_bar()
		if bar.value_changed.is_connected(_on_scroll_changed): bar.value_changed.disconnect(_on_scroll_changed)
		if _scroll.resized.is_connected(_schedule_update): _scroll.resized.disconnect(_schedule_update)
