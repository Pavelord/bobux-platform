extends PanelContainer
## Read-only review of the live scene; never bakes or exports before Save.
const Style = preload("res://scripts/creation_hub/workshop_sources.gd")
const Drafts = preload("res://scripts/creation_hub/creator_drafts.gd")
var _source: Label
var _dimensions: Label
var _status: Label
var _studio: Button
var _avatar: Button
var _save: Button
var _copy: Button
var _geometry_ok := false

func setup(editor: Control) -> void:
	name = "ModelReview"
	hide()
	add_theme_stylebox_override("panel", Style.panel(Style.BASE, Style.EDGE, 0, 15))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation", 13)
	form.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(form)
	Style.label(form, "03    /    REVIEW", 12, Color("#93b4ff"))
	Style.label(form, "Model summary", 21)
	_source = Style.label(form, "", 14, Style.MUTED)
	_dimensions = Style.label(form, "", 15)
	_dimensions.name = "ModelDimensions"
	form.add_child(HSeparator.new())
	_status = Style.label(form, "", 14)
	_status.name = "ModelReviewState"
	_save = Style.action(form, "CommitModelDraft", "Save on this device", editor._emit_save_draft, true)
	_copy = Style.action(form, "CommitModelCopy", "Save a separate copy", editor._save_copy)
	Style.label(form, "NEXT STEPS", 12, Style.MUTED)
	_studio = Style.action(form, "ReviewOpenStudio", "Open in Studio", _open.bind(editor, false))
	_avatar = Style.action(form, "ReviewFitAvatar", "Fit to avatar", _open.bind(editor, true))
	Style.label(form, "This saves a Bobux model locally. Publishing is a separate action.", 13, Style.MUTED)

func inspect_document(editor: Control) -> void:
	var meshes: Array[MeshInstance3D] = []
	var root: Node3D = editor._parts_root
	editor._collect_mesh_instances(root, meshes)
	var box := AABB()
	var valid := 0
	var invalid := false
	for mesh in meshes:
		if mesh.mesh == null or not mesh.global_transform.is_finite():
			invalid = true
			continue
		var b: AABB = editor._mesh_bounds_in_node_space(root, mesh)
		if not b.is_finite() or b.size.length_squared() <= 0.00000001:
			invalid = true
			continue
		box = b if valid == 0 else box.merge(b)
		valid += 1
	_geometry_ok = not invalid and valid > 0
	var source := "Studio selection" if editor._from_selection else ("Imported 3D file" if editor._source_model_loaded else "Basic shapes")
	_source.text = "%s\n%d parts   ·   %d meshes" % [source, root.get_child_count(), meshes.size()]
	_dimensions.text = "Bounds   ×   X / Y / Z\n%.2f  ×  %.2f  ×  %.2f" % [box.size.x, box.size.y, box.size.z] if _geometry_ok else "No valid geometry"
	refresh_status(editor)

func refresh_status(editor: Control) -> void:
	if not visible: return
	var has_name := not str(editor._draft_name.text).strip_edges().is_empty()
	var ready := has_name and _geometry_ok
	var saved: bool = ready and not str(editor._draft_id).is_empty() and editor._saved_state == editor._edit_fingerprint()
	_studio.disabled = not saved
	_avatar.disabled = not saved
	_save.disabled = not ready
	_copy.disabled = not ready
	_status.add_theme_color_override("font_color", Color("#93e8c1") if saved else Color("#ffcf82"))
	if not _geometry_ok: _status.text = "Return to Edit and add valid geometry."
	elif not has_name: _status.text = "Enter a model name."
	elif saved: _status.text = "Saved on this device. Ready to use."
	else: _status.text = "Save your edits to continue."

func _open(editor: Control, fit: bool) -> void:
	refresh_status(editor)
	if _studio.disabled: return
	var id := str(editor._draft_id)
	if Drafts.read("models", id).is_empty():
		_status.text = "Draft unavailable. Save a separate copy."
		_studio.disabled = true
		_avatar.disabled = true
		return
	editor.use_saved_model.emit(id, fit)
