extends "res://scripts/place_editor/studio/controller.gd"
## Opt-in human file exchange for one local scratch place; never a service,
## watcher, process launcher, shared editor or MCP endpoint.
const Contract := preload("res://addons/roblox_studio/studio_ai_overlay_contract.gd")
const Exchange := preload("res://addons/roblox_studio/studio_ai_overlay_files.gd")
const Core := preload("res://addons/roblox_studio/studio_ai_workbench_core.gd")
const LIFE_MS := 15 * 60 * 1000

# Explicit scoped palette: a dark native Window can inherit dark Labels
# from the desktop theme. Never leave the review/blocked notice unreadable.
const WINDOW_BG := Color("#151d29")
const TITLE_TEXT := Color("#eff4fc")
const HELPER_TEXT := Color("#a9b8cc")
const STATUS_TEXT := Color("#dbe9fb")
const WARNING_TEXT := Color("#ffd18a")

var panel: Window
var status: Label
var path_entry: LineEdit
var rows: ItemList
var preview: SubViewport
var sample_world: Node3D
var choose_button: Button
var selected_button: Button
var all_button: Button
var preview_button: Button
var apply_button: Button
var discard_button: Button
var draft_button: Button
var chooser: FileDialog
var parent_folder := ""
var exchange_folder := ""
var session := ""
var base_sha := ""
var base_signature := ""
var document_token := ""
var until := 0
var staged := {}
var staged_bytes := PackedByteArray()
var applying := false
var session_spent := false

func open() -> void:
	if is_instance_valid(panel):
		panel.grab_focus()
		_flags()
		return
	panel = Window.new()
	panel.name = "StudioAIWorkbenchLocal"
	panel.title = "AI Workbench · локально"
	panel.size = Vector2i(920, 630)
	panel.min_size = Vector2i(680, 515)
	panel.transient = true
	panel.theme = _panel_theme()
	host.add_child(panel)
	panel.close_requested.connect(_close)
	panel.focus_entered.connect(_flags)

	var backdrop := ColorRect.new()
	backdrop.name = "AIWorkbenchBackdrop"
	backdrop.color = WINDOW_BG
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(backdrop)
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	frame.add_child(stack)
	var title := Label.new()
	title.name = "AIWorkbenchTitle"
	title.text = "AI Workbench · локальный обмен"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", TITLE_TEXT)
	stack.add_child(title)
	var help := Label.new()
	help.name = "AIWorkbenchHelp"
	help.text = "Только несохранённая карта. Экспортируется лишь геометрия без имён, скриптов и аккаунта. Выбери личную несинхронизируемую папку. Карта изменится только после твоего подтверждения."
	help.add_theme_color_override("font_color", HELPER_TEXT)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(help)

	var first := HBoxContainer.new()
	stack.add_child(first)
	choose_button = _button(first, "1 · Папка обмена…", _choose_folder, "AIWorkbenchChooseFolder")
	selected_button = _button(first, "2 · Выгрузить выделение", _export.bind("selection"), "AIWorkbenchExportSelection")
	all_button = _button(first, "2 · Выгрузить Workspace", _export.bind("workspace"), "AIWorkbenchExportWorkspace")
	path_entry = LineEdit.new()
	path_entry.name = "AIWorkbenchExchangePath"
	path_entry.placeholder_text = "Путь к файлу снимка появится здесь"
	path_entry.editable = false
	stack.add_child(path_entry)

	var second := HBoxContainer.new()
	stack.add_child(second)
	preview_button = _button(second, "3 · Выбрать предложение…", _choose_proposal, "AIWorkbenchChooseProposal")
	discard_button = _button(second, "Отклонить просмотр", _discard, "AIWorkbenchDiscard")
	status = Label.new()
	status.name = "AIWorkbenchStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 53
	status.add_theme_color_override("font_color", STATUS_TEXT)
	stack.add_child(status)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(split)
	var canvas := SubViewportContainer.new()
	canvas.stretch = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.custom_minimum_size = Vector2(306, 172)
	split.add_child(canvas)
	preview = SubViewport.new()
	preview.name = "AIWorkbenchPreview"
	preview.own_world_3d = true
	preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	preview.size = Vector2i(390, 300)
	canvas.add_child(preview)
	rows = ItemList.new()
	rows.name = "AIWorkbenchRows"
	rows.custom_minimum_size = Vector2(306, 150)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(rows)

	var actions := HBoxContainer.new()
	stack.add_child(actions)
	apply_button = _button(actions, "4 · Добавить просмотренное", _apply, "AIWorkbenchApply")
	apply_button.add_theme_stylebox_override("normal", _box(Color("#28568f"), Color("#537fb1"), 9, 5))
	apply_button.add_theme_stylebox_override("hover", _box(Color("#2e609e"), Color("#93bdfa"), 9, 5))
	apply_button.add_theme_stylebox_override("pressed", _box(Color("#224875"), Color("#94b9eb"), 9, 5))
	draft_button = _button(actions, "Сохранить отдельно (.bobuxplace)", _draft, "AIWorkbenchDraft")
	panel.popup_centered()
	_notice("Выбери папку на этом компьютере вне игры и её профиля. Затем явно выгрузи геометрию.")
	_flags()

func _box(fill: Color, line: Color, x_pad: int, y_pad: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = x_pad
	box.content_margin_right = x_pad
	box.content_margin_top = y_pad
	box.content_margin_bottom = y_pad
	return box

func _panel_theme() -> Theme:
	var style := Theme.new()
	style.default_font_size = 14
	var pale := Color("#eff4fc")
	var dim := Color("#93a4ba")
	style.set_stylebox("normal", "Button", _box(Color("#283647"), Color("#425570"), 9, 5))
	style.set_stylebox("hover", "Button", _box(Color("#34495f"), Color("#7392b1"), 9, 5))
	style.set_stylebox("pressed", "Button", _box(Color("#203247"), Color("#809dbc"), 9, 5))
	style.set_stylebox("disabled", "Button", _box(Color("#1c2633"), Color("#344257"), 9, 5))
	var focus := _box(Color("#00000000"), Color("#a4cfff"), 0, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	style.set_stylebox("focus", "Button", focus)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		style.set_color(key, "Button", pale)
	style.set_color("font_disabled_color", "Button", dim)
	style.set_stylebox("read_only", "LineEdit", _box(Color("#1a2635"), Color("#43536b"), 8, 5))
	style.set_color("font_uneditable_color", "LineEdit", Color("#dbe9fb"))
	style.set_color("font_placeholder_color", "LineEdit", dim)
	style.set_stylebox("panel", "ItemList", _box(Color("#192432"), Color("#36475e"), 6, 5))
	style.set_color("font_color", "ItemList", Color("#dbe9fb"))
	style.set_color("guide_color", "ItemList", Color("#33455b"))
	style.set_constant("v_separation", "ItemList", 5)
	return style

func _button(parent: Control, text: String, action: Callable, name_: String) -> Button:
	var result := Button.new()
	result.name = name_
	result.text = text
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func _notice(message: String, warning := false) -> void:
	if not is_instance_valid(status): return
	status.text = message
	status.add_theme_color_override("font_color", WARNING_TEXT if warning else STATUS_TEXT)

func _close() -> void:
	_forget_review()
	_forget_session()
	parent_folder = ""
	if is_instance_valid(panel):
		panel.hide()
		panel.queue_free()
	panel = null
	chooser = null

func _forget_session() -> void:
	session = ""
	base_sha = ""
	base_signature = ""
	document_token = ""
	until = 0
	session_spent = false
	exchange_folder = ""
	if is_instance_valid(path_entry): path_entry.text = ""

func _forget_review() -> void:
	staged = {}
	staged_bytes = PackedByteArray()
	if is_instance_valid(rows): rows.clear()
	if is_instance_valid(sample_world):
		# It lives in its own viewport/world and never enters the document.
		if is_instance_valid(preview) and sample_world.get_parent() == preview: preview.remove_child(sample_world)
		sample_world.queue_free()
	sample_world = null

func _fresh_session() -> bool:
	return (not session.is_empty() and not session_spent and Time.get_ticks_msec() < until
		and document_token == host._place_lifecycle.recovery_token)

func _flags() -> void:
	if not is_instance_valid(apply_button) or not is_instance_valid(panel): return
	var gate := Core.blocked(host)
	var allowed := gate.is_empty() and not applying
	var ready := allowed and _fresh_session()
	var pending := ready and not staged.is_empty()
	var fits := pending and Core.matches(host, base_signature)
	choose_button.disabled = not allowed
	selected_button.disabled = not allowed or parent_folder.is_empty()
	all_button.disabled = not allowed or parent_folder.is_empty()
	preview_button.disabled = not ready
	apply_button.disabled = not fits
	discard_button.disabled = staged.is_empty() or applying
	draft_button.disabled = not pending
	if not gate.is_empty():
		_notice(gate, true)
	elif pending and not fits:
		_notice("Место изменилось после снимка. Добавление сюда заблокировано. Выгрузи новый снимок или сохрани геометрию отдельным черновиком.", true)
	elif not staged.is_empty() and not ready:
		_notice("Снимок больше не активен. Выгрузи новый снимок; старое предложение не применяется.", true)

func _picker(title: String, mode: FileDialog.FileMode) -> FileDialog:
	if not is_instance_valid(panel) or is_instance_valid(chooser): return null
	chooser = FileDialog.new()
	chooser.title = title
	chooser.file_mode = mode
	chooser.access = FileDialog.ACCESS_FILESYSTEM
	chooser.use_native_dialog = true
	var current := chooser
	current.canceled.connect(func() -> void: _finish_picker(current))
	current.close_requested.connect(func() -> void: _finish_picker(current))
	panel.add_child(chooser)
	return chooser

func _finish_picker(window: FileDialog) -> void:
	if chooser == window: chooser = null
	if is_instance_valid(window): window.queue_free()

func _choose_folder() -> void:
	if not Core.blocked(host).is_empty():
		_flags()
		return
	var window := _picker("Локальная папка для снимка и предложения", FileDialog.FILE_MODE_OPEN_DIR)
	if window == null: return
	if not parent_folder.is_empty(): window.current_dir = parent_folder
	window.dir_selected.connect(func(path: String) -> void:
		_finish_picker(window)
		set_exchange_parent(path)
	)
	window.popup_centered(Vector2i(790, 530))

func set_exchange_parent(path: String) -> bool:
	if not is_instance_valid(panel) or not Core.blocked(host).is_empty(): return false
	var accepted := Exchange.choose_parent(path)
	if accepted.is_empty():
		_notice("Выбери обычную локальную папку вне папок игры и профиля. Ссылки и сетевые пути не поддерживаются.")
		return false
	_forget_review()
	_forget_session()
	parent_folder = accepted
	if is_instance_valid(path_entry): path_entry.text = parent_folder
	_notice("Папка выбрана. Теперь явно выгрузи безопасные примитивы.")
	_flags()
	return true

func _export(scope: String) -> void:
	if not is_instance_valid(panel) or parent_folder.is_empty() or scope not in ["selection", "workspace"]: return
	var observed := Core.observe(host, scope)
	if not bool(observed.get("ok", false)):
		_notice(str(observed.get("why", "Не удалось зафиксировать ревизию места.")))
		return
	_forget_review()
	_forget_session()
	var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
	var snapshot := {
		"format": Contract.SNAPSHOT_FORMAT, "version": Contract.VERSION,
		"session": nonce, "scope": scope, "units": "bobux-map-units", "parts": observed.parts
	}
	var bytes := (JSON.stringify(snapshot, "", true, true) + "\n").to_utf8_buffer()
	var written := Exchange.write_snapshot(parent_folder, nonce, bytes)
	if not bool(written.ok):
		_notice("Не удалось создать новый локальный снимок. Проверь доступ к папке.")
		_flags()
		return
	session = nonce
	base_sha = written.sha256
	base_signature = observed.signature
	document_token = host._place_lifecycle.recovery_token
	exchange_folder = written.folder
	until = Time.get_ticks_msec() + LIFE_MS
	path_entry.text = written.snapshot
	_notice("Снимок готов: %d примитивов, пропущено %d. Передай файл своему агенту. Нужный ответ: %s" \
		% [observed.parts.size(), observed.omitted, Exchange.proposal_leaf(session)])
	_flags()

func _choose_proposal() -> void:
	if not _fresh_session() or not Core.blocked(host).is_empty():
		_flags()
		return
	var window := _picker("Выбери точный файл предложения текущего снимка", FileDialog.FILE_MODE_OPEN_FILE)
	if window == null: return
	window.current_dir = exchange_folder
	window.current_file = Exchange.proposal_leaf(session)
	window.filters = PackedStringArray(["*.bobux.json ; AI Workbench overlay"])
	window.file_selected.connect(func(path: String) -> void:
		_finish_picker(window)
		preview_picked(path)
	)
	window.popup_centered(Vector2i(790, 530))

func preview_picked(path: String) -> bool:
	if not is_instance_valid(panel) or not _fresh_session() or not Core.blocked(host).is_empty(): return false
	_forget_review()
	var raw := Exchange.read_picked_proposal(exchange_folder, session, path)
	var review := Contract.decode_proposal(raw, session, base_sha)
	if not bool(review.ok):
		_notice(str(review.why))
		_flags()
		return false
	staged = review
	staged_bytes = raw.duplicate()
	for item in review.parts:
		var point := Contract.vector(item.position)
		var size := Contract.vector(item.size)
		rows.add_item("%s · %s · %s" % [item.id, item.name, item.shape])
		rows.add_item("    %s @ %s  ·  %s  ·  %.1f°" % [item.color, str(point), str(size), float(item.yaw)])
	_render_preview(review.parts)
	_notice("Проверено: +%d примитивов. Ничего не изменено. Сверь положение, размеры и оттенки перед добавлением." % review.parts.size())
	_flags()
	return true

func _apply() -> void:
	if applying or staged.is_empty() or not _fresh_session() or not Core.blocked(host).is_empty():
		_flags()
		return
	if not Core.matches(host, base_signature):
		_flags()
		return
	# Recheck the frozen bytes the user reviewed. A later file replacement
	# cannot change the batch approved here.
	var rechecked := Contract.decode_proposal(staged_bytes, session, base_sha)
	if not bool(rechecked.ok) or rechecked.get("sha256", "") != staged.get("sha256", ""):
		_forget_review()
		_notice("Предпросмотр больше не совпадает. Выбери предложение снова.")
		_flags()
		return
	applying = true
	var result := Core.add_reviewed(host, base_signature, rechecked.parts)
	applying = false
	if not bool(result.ok):
		_notice(str(result.why))
		_flags()
		return
	session_spent = true
	_forget_review()
	_notice("Добавлено %d примитивов одним действием. Ctrl+Z отменит весь пакет. Карта ещё не сохранена." % result.count)
	_flags()

func _discard() -> void:
	if applying or staged.is_empty(): return
	_forget_review()
	_notice("Предпросмотр отброшен. Карта не изменилась.")
	_flags()

func _draft() -> void:
	if applying or staged.is_empty() or not _fresh_session() or not Core.blocked(host).is_empty(): return
	var rechecked := Contract.decode_proposal(staged_bytes, session, base_sha)
	if not bool(rechecked.ok) or rechecked.get("sha256", "") != staged.get("sha256", ""): return
	var output := Exchange.export_draft(exchange_folder, session, rechecked.parts)
	if output.is_empty():
		_notice("Не удалось создать отдельный черновик.")
		return
	# Do not switch away from or save the current place.
	path_entry.text = output
	if Core.matches(host, base_signature):
		_notice("Отдельный черновик готов. Текущее место не менялось.")
	else:
		_notice("Основа изменилась; сюда ничего не добавлено. Готов отдельный черновик .bobuxplace. Его можно открыть позже через File → Open Bobux Place.")

func _render_preview(parts: Array[Dictionary]) -> void:
	sample_world = Node3D.new()
	preview.add_child(sample_world)
	var bounds := AABB()
	var seeded := false
	for item in parts:
		var mesh := MeshInstance3D.new()
		mesh.mesh = host._parts_controller._create_mesh_for_shape(item.shape)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.from_string(item.color, Color.WHITE)
		mat.roughness = 0.78
		mesh.material_override = mat
		var p := Contract.vector(item.position)
		var size := Contract.vector(item.size)
		var basis := Basis.from_euler(Vector3(0.0, deg_to_rad(item.yaw), 0.0))
		mesh.transform = Transform3D(basis.scaled_local(size), p)
		sample_world.add_child(mesh)
		# Camera fit only. No preview instance belongs to Workspace, has
		# collisions or is eligible for save, Explorer or simulation.
		var radius := Vector3.ONE * size.length() * 0.5
		var ext := AABB(p - radius, radius * 2.0)
		bounds = bounds.merge(ext) if seeded else ext
		seeded = true
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#233044")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cad7e8")
	env.ambient_light_energy = 0.75
	environment.environment = env
	sample_world.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52, -35, 0)
	light.light_energy = 0.8
	sample_world.add_child(light)
	var camera := Camera3D.new()
	var center := bounds.get_center()
	var span := maxf(3.0, bounds.size.length())
	sample_world.add_child(camera)
	camera.position = center + Vector3(0.8, 0.8, 1.0).normalized() * span * 1.6
	camera.far = maxf(500.0, span * 5.0)
	camera.look_at(center, Vector3.UP)
	camera.current = true
