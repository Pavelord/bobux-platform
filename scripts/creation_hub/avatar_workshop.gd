extends Node
## A local Bobux fitting. Nothing in this controller updates the wardrobe
## or talks to the catalog. The optional existing Publish panel is separate.
const Style = preload("res://scripts/creation_hub/workshop_sources.gd")
const Drafts = preload("res://scripts/creation_hub/creator_drafts.gd")
const Template = preload("res://scripts/avatar/avatar_template_processor.gd")
const FitTools := preload("res://scripts/creation_hub/accessory_fit_tools.gd")
var fit_tools := FitTools.new()
var source := preload("res://scripts/creation_hub/accessory_source.gd").new()
var _reload: Button
var _save: Button

var host: Control
var kind := "model"
var state: Dictionary
var preview: Node3D
var player: Node
var slot: OptionButton
var model: OptionButton
var item_name: LineEdit
var message: Label
var _ready_to_use: Callable
var _accept_template: Callable
var _form: VBoxContainer
var _summary: VBoxContainer
var _review: Button
var _status: Label
var _body: Label
var _dimensions: Label
var _wire: MeshInstance3D
var _show_bounds: CheckButton
var _waiting := false
var _saving := false

func setup(lobby: Control, category: String, data: Dictionary, active: Callable, mannequin: Node, attachment: Node3D) -> void:
	name = "AvatarFitting"
	host = lobby
	kind = category
	state = data
	_ready_to_use = active
	player = mannequin
	preview = attachment
	if kind != "model": return
	_wire = FitTools.wire(preview.get_parent(), "AvatarItemBounds", Color("#74e7ff"))

func preview_tools(parent: Control, orbit: Node3D, camera: Dictionary, update: Callable, handles: CheckButton) -> void:
	var nav := HFlowContainer.new()
	nav.add_theme_constant_override("h_separation", 6)
	parent.add_child(nav)
	for preset in [["Front", 0.0], ["Side", PI * 0.5], ["Back", PI]]:
		Style.action(nav, "View" + str(preset[0]), str(preset[0]), func():
			fit_tools.end_handle()
			orbit.rotation.y = float(preset[1])
			camera.pitch = 0.02
			camera.dragging = false
			camera.axis = ""
			update.call())
	Style.action(nav, "ResetView", "Reset", func():
		fit_tools.end_handle()
		orbit.rotation = Vector3.ZERO
		camera.erase("focus")
		camera.pitch = 0.02
		camera.distance = 13.5
		camera.dragging = false
		camera.axis = ""
		update.call())
	var options := HFlowContainer.new()
	parent.add_child(options)
	options.add_child(handles)
	handles.text = "Handles"
	handles.visible = false
	handles.add_theme_color_override("font_color", Style.INK)
	if kind != "model": return
	_show_bounds = CheckButton.new()
	_show_bounds.name = "ShowAvatarBounds"
	_show_bounds.text = "Bounds"
	_show_bounds.add_theme_color_override("font_color", Style.INK)
	_show_bounds.toggled.connect(func(_value: bool): _update_bounds())
	_show_bounds.disabled = true
	options.add_child(_show_bounds)
	_dimensions = Style.label(parent, "Select a model to check its bounds.", 13, Style.MUTED)
	_dimensions.name = "AccessoryDimensions"

func add_review(form: VBoxContainer, actions: Control, name_field: LineEdit, model_field: OptionButton, slot_field: OptionButton, status: Label, template_callback: Callable) -> void:
	_form = form
	item_name = name_field
	model = model_field
	slot = slot_field
	message = status
	_accept_template = template_callback
	_summary = VBoxContainer.new()
	_summary.name = "AvatarReview"
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.add_theme_constant_override("separation", 14)
	_summary.hide()
	form.get_parent().add_child(_summary)
	Style.label(_summary, "03    /    REVIEW", 12, Color("#93b4ff"))
	_status = Style.label(_summary, "", 20)
	_status.name = "AvatarReviewResult"
	_body = Style.label(_summary, "", 15)
	_body.name = "AvatarReviewDetails"
	Style.label(_summary, "Local checks only. Inspect seams and clipping from all sides. Marketplace eligibility is not checked here.", 14, Style.MUTED)
	_review = Style.action(actions, "ReviewAvatar", "Review", toggle_review, true)
	_review.disabled = true
	item_name.text_changed.connect(func(_v: String): sync_state())
	sync_state()

func local_source_guard(draft: Dictionary, actions: Control, save: Button) -> void:
	source.setup(draft)
	_save = save
	_reload = Style.action(actions, "ReloadAvatarSource", "Reload and refit", _reload_model, true)
	_reload.hide()

func _reload_model() -> void:
	if not _ready_to_use.call() or _saving or model.selected <= 0 or source.problem.is_empty(): return
	if _summary.visible: toggle_review()
	source.request_reload()
	model.item_selected.emit(model.selected)

func _source_controls() -> void:
	if not is_instance_valid(_reload): return
	_reload.visible = not source.problem.is_empty() and model.selected > 0
	_save.text = "Save as new draft" if source.copy_required else "Save draft"

func source_saved() -> void:
	source.saved()
	_source_controls()

func choose_template() -> void:
	if kind == "model" or not _ready_to_use.call(): return
	var filters := PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Image files;image/png,image/jpeg,image/webp"])
	if host._show_system_open_file_dialog("Choose %s template" % kind, filters, import_template): return
	var dialog := FileDialog.new()
	dialog.name = "ChooseClothingTemplate"
	host._configure_user_file_dialog(dialog, filters)
	_form.add_child(dialog)
	dialog.file_selected.connect(func(path: String):
		import_template(path)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_clamped(Vector2i(760, 520), .88)

func import_template(path: String) -> void:
	if kind == "model" or not _ready_to_use.call() or not _accept_template.is_valid(): return
	var result: Dictionary = host._import_template_to_user_storage_path(path, kind)
	if not _ready_to_use.call(): return
	host._apply_avatar_template_import_result(kind, player, _accept_template, result)

func sync_state(refresh_source := false) -> void:
	if not is_instance_valid(_review) or not _ready_to_use.call(): return
	_source_controls()
	if _summary.visible:
		# Pointer moves must not hash an entire model. Recheck on entering
		# Review, on explicit Save and after a delayed thumbnail capture.
		_show_report(validate(refresh_source))
		return
	var has_source: bool = model.selected > 0 and preview.get_child_count() > 0 and source.problem.is_empty() if kind == "model" else not state.clothing.is_empty()
	_review.disabled = not has_source or item_name.text.strip_edges().is_empty()

func toggle_review() -> void:
	if not _ready_to_use.call(): return
	_summary.visible = not _summary.visible
	_form.visible = not _summary.visible
	_review.text = "‹  Edit fit" if _summary.visible else "Review"
	(_form.get_parent() as ScrollContainer).scroll_vertical = 0
	sync_state(_summary.visible)

func _show_report(report: Dictionary) -> void:
	var ok := bool(report.get("ok", false))
	_status.text = "Ready to save" if ok else "Needs attention"
	_status.add_theme_color_override("font_color", Color("#93e8c1") if ok else Color("#ffcf82"))
	_body.text = report.details if ok else report.error

func _measure() -> Dictionary:
	if not is_instance_valid(preview) or not preview.transform.is_finite() or not preview.scale.is_finite():
		return {"error":"Check the position, rotation and scale."}
	if preview.scale.x <= 0 or preview.scale.y <= 0 or preview.scale.z <= 0: return {"error":"Scale must be positive."}
	var meshes: Array[MeshInstance3D] = []
	for child in preview.get_children():
		if child.name != &"AttachmentGizmos": host._collect_avatar_item_preview_meshes(child, meshes)
	if meshes.is_empty(): return {"error":"Select a model with visible geometry."}
	var bounds := AABB()
	var valid := false
	for mesh in meshes:
		if mesh.mesh == null or not mesh.global_transform.is_finite(): return {"error":"Invalid model geometry."}
		var relative: Transform3D = preview.get_parent().global_transform.affine_inverse() * mesh.global_transform
		var b := FitTools.rounded_bounds(mesh.mesh, relative)
		if b == AABB(): b = host._avatar_item_preview_mesh_aabb_in_space(preview.get_parent(), mesh)
		if not b.is_finite() or b.size.length_squared() <= .00000001: return {"error":"Invalid model size."}
		bounds = bounds.merge(b) if valid else b
		valid = true
	return {"ok":true, "box":bounds, "size":"%.2f × %.2f × %.2f" % [bounds.size.x, bounds.size.y, bounds.size.z]}

func validate(check_disk := true) -> Dictionary:
	if not _ready_to_use.call() or not is_instance_valid(player): return {"error":"The preview is no longer available."}
	var title := item_name.text.strip_edges()
	if title.is_empty(): return {"error":"Enter an item name."}
	if kind != "model":
		var file := str(state.clothing.get("path", "")).get_file()
		var record := Drafts.clothing_record(kind, file)
		if record.is_empty() or record.path != player.get(kind + "_texture_path"):
			return {"error":"Choose a local %s template first." % kind}
		var digest := str(state.get("template_sha256", ""))
		var atlas := Template.read_stored_png(record.path, Template.OUTPUT_SIZE, digest)
		if atlas == null or digest.is_empty():
			return {"error":"The saved template changed or is damaged. Choose the image again."}
		if atlas.get_used_rect().size == Vector2i.ZERO:
			return {"error":"This template is fully transparent."}
		return {"ok":true, "template_sha256":digest, "details":"%s\n\nClassic %s\n%d × %d PNG · Bobux R6 atlas\n\nLocal template attached to the preview." % [title, kind, Template.OUTPUT_SIZE, Template.OUTPUT_SIZE]}
	if model.selected <= 0: return {"error":"Choose a local model."}
	var choice: Dictionary = model.get_item_metadata(model.selected)
	var verified := source.confirm(str(choice.get("draft_id", "")), check_disk)
	if not verified.get("ok", false):
		_source_controls()
		return verified
	var geometry := _measure()
	if not geometry.get("ok", false): return geometry
	var details := "%s\n\nRigid accessory   ·   %s\nSource: %s\n\nBounds (X / Y / Z)\n%s\n\nLocal model and transform checked." % [title, slot.get_item_text(slot.selected), str(choice.get("name", "Model")), geometry["size"]]
	if not source.note.is_empty(): details += "\n\n" + source.note
	return {"ok":true, "model_revision":verified.revision, "details":details}

func sync_geometry() -> void:
	if kind != "model" or _waiting: return
	_waiting = true
	_update_bounds.call_deferred()

func _update_bounds() -> void:
	_waiting = false
	if not _ready_to_use.is_valid() or not _ready_to_use.call() or not is_instance_valid(_wire) or not is_instance_valid(_show_bounds): return
	var result := _measure()
	var ok := bool(result.get("ok", false))
	_show_bounds.disabled = not ok
	_dimensions.text = "X / Y / Z    " + str(result["size"]) if ok else "Select a model to check its bounds."
	_wire.visible = ok and _show_bounds.button_pressed and not _saving
	if _wire.visible: FitTools.outline(_wire, result.box)
	fit_tools.refresh(result)
	sync_state()

func capturing(value: bool) -> void:
	_saving = value
	if is_instance_valid(_wire):
		if value:
			_wire.hide()
			fit_tools.hide_guide()
		else: sync_geometry()

static func style_form(control: Node) -> void:
	if control is Label:
		control.add_theme_color_override("font_color", Style.INK)
		control.add_theme_font_size_override("font_size", 14)
	elif control is CheckButton:
		control.add_theme_color_override("font_color", Style.INK)
		control.add_theme_font_size_override("font_size", 14)
	elif control is Button:
		Style.style_button(control, control.name in [&"ReviewAvatar", &"ChooseShirt", &"ChoosePants"])
	elif control is LineEdit:
		control.add_theme_color_override("font_color", Style.INK)
		control.add_theme_color_override("font_placeholder_color", Style.MUTED)
		control.add_theme_stylebox_override("normal", Style.panel(Color("#111216"), Style.EDGE, 7, 8))
	for child in control.get_children():
		if child is Control: style_form(child)
