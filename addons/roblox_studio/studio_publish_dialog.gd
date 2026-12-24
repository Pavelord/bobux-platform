extends Window

signal publish_requested(details: Dictionary)

const View := preload("res://addons/roblox_studio/studio_publish_view.gd")
const DestinationPicker := preload("res://addons/roblox_studio/studio_publish_picker.gd")
const ICON_SIZE := Vector2i(512, 512)
const COVER_SIZE := Vector2i(768, 432)

var _recapture: Button
var _capture: Callable
var _load_picture: Callable
var _map_name: LineEdit
var _description: TextEdit
var _info: VBoxContainer
var _artwork: VBoxContainer
var _primary: Button
var _back: Button
var _status: Label
var _picker: FileDialog
var _picking := ""
var _automatic: Image
var _images: Dictionary = {}
var _previews: Dictionary = {}
var _destination: OptionButton
var _summary: Label
var _draft: Button
var _linked_id := ""
var _source_title := ""
var _copy_only := false
var _submitted := false
var _pending := false
var _resolve: Button
var _rename_only := false
var _artwork_visited := false
var _closing := false
var _changed_artwork := false
var _existing: Dictionary = {}
var _before_target: Dictionary = {}
var _needs_reload := false
var _picker_page: DestinationPicker
var _choose_existing: Button
var _details_tab: Button
var _review_tab: Button
var _form: VBoxContainer
var _columns: BoxContainer
var _scroll: ScrollContainer
var _footer: Dictionary
var _visibility: Label
var _review_title: Label
var _review_target: Label
var _review_description: Label
var _target_note: Label
var _creator := ""

func setup(map_name: String, description: String, creator: String, capture: Callable, load_picture: Callable, saved_artwork: Dictionary, linked_id := "", as_new := false, pending := false, load_destinations: Callable = Callable(), _meta: Dictionary = {}) -> void:
	_linked_id = linked_id
	_pending = pending and not as_new
	_source_title = map_name
	_copy_only = as_new
	_capture = capture
	_load_picture = load_picture
	_creator = creator
	_images = saved_artwork.duplicate()
	title = "Publish Experience" if as_new else "Game details"
	exclusive = true
	transient = true
	close_requested.connect(_cancel)
	window_input.connect(_window_key)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := View.panel(View.SURFACE, 16, 0)
	background.content_margin_left = 22
	background.content_margin_right = 22
	panel.add_theme_stylebox_override("panel", background)
	add_child(panel)
	_picker_page = DestinationPicker.new()
	_picker_page.setup(load_destinations)
	_picker_page.selected.connect(_target_selected)
	_picker_page.back_requested.connect(_leave_picker)
	panel.add_child(_picker_page)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 10)
	panel.add_child(_form)
	var tabs := HBoxContainer.new()
	_form.add_child(tabs)
	_details_tab = View.tab(tabs, "Game details", "DetailsTab")
	_review_tab = View.tab(tabs, "Review", "ArtworkTab")
	_details_tab.pressed.connect(_show_artwork.bind(false))
	_review_tab.pressed.connect(_show_artwork.bind(true))
	View.rule(_form)
	_scroll = ScrollContainer.new()
	_scroll.name = "PublishScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_form.add_child(_scroll)
	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 22)
	_scroll.add_child(_columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.65
	_columns.add_child(left)
	_build_details(left, map_name, description, as_new, load_destinations.is_valid())
	_build_review(left)
	_build_previews()
	_build_footer()
	_picker = FileDialog.new()
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.filters = ["*.png, *.jpg, *.jpeg, *.webp ; Image Files"]
	_picker.use_native_dialog = true
	_picker.file_selected.connect(_image_selected)
	add_child(_picker)
	_map_name.text_changed.connect(func(_value: String): _refresh_primary())
	_description.text_changed.connect(_refresh_primary)
	_map_name.text_submitted.connect(func(_value: String): _description.grab_focus())
	size_changed.connect(_resize_content)
	_resize_content()
	_refresh_primary()
	_initial_preview.call_deferred()

func _build_details(parent: Control, map_name: String, description: String, as_new: bool, can_choose: bool) -> void:
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 12)
	parent.add_child(_info)
	var target := VBoxContainer.new()
	_info.add_child(target)
	target.add_child(View.label("Destination"))
	_destination = OptionButton.new()
	_destination.name = "PublishDestination"
	if not _linked_id.is_empty() and not as_new:
		_destination.add_item("Update linked map", 1)
	_destination.add_item("Create a new map", 2)
	_destination.select(0)
	_destination.disabled = _destination.item_count == 1
	View.paint(_destination)
	_destination.item_selected.connect(_destination_changed)
	target.add_child(_destination)
	_choose_existing = View.button(target, "Choose Existing Experience…", false, "ChooseExisting")
	_choose_existing.visible = as_new and can_choose
	_choose_existing.pressed.connect(_open_picker)
	_target_note = View.note(target, "")
	_target_note.name = "SelectedDestination"
	_target_note.hide()
	_map_name = LineEdit.new()
	_map_name.name = "ExperienceName"
	_map_name.text = _copy_title() if as_new and not _linked_id.is_empty() else map_name
	_map_name.placeholder_text = "Untitled Experience"
	View.field(_info, "Name", _map_name, 50)
	_description = TextEdit.new()
	_description.name = "ExperienceDescription"
	_description.text = description
	_description.placeholder_text = "Tell players what they can do in your game."
	_description.custom_minimum_size.y = 110
	_description.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	View.field(_info, "Description", _description, 1000)
	View.note(_info, "Creator: " + _creator)

func _build_review(parent: Control) -> void:
	_artwork = VBoxContainer.new()
	_artwork.name = "PublishReview"
	_artwork.add_theme_constant_override("separation", 12)
	parent.add_child(_artwork)
	_artwork.hide()
	_review_title = View.note(_artwork, "", View.INK, 19)
	_review_title.name = "ReviewName"
	_review_target = View.note(_artwork, "", View.INK, 14)
	_review_target.name = "ReviewDestination"
	_visibility = View.note(_artwork, "", Color("#B9CCFF"), 14)
	_visibility.name = "PublicVisibility"
	View.rule(_artwork)
	View.note(_artwork, "Creator: " + _creator)
	_review_description = View.note(_artwork, "", View.INK)
	_review_description.name = "ReviewDescription"
	View.note(_artwork, "Publishing uploads this scene, its supported media, the icon and the thumbnail. Save Local Draft keeps your files on this device.")

func _build_previews() -> void:
	var media := VBoxContainer.new()
	media.name = "PublishArtwork"
	media.add_theme_constant_override("separation", 10)
	media.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.add_child(media)
	_add_preview(media, "icon", "Icon", ICON_SIZE)
	_add_preview(media, "thumbnail", "Thumbnail", COVER_SIZE)
	_recapture = View.button(media, "Capture Current View", false, "CaptureCurrentView")
	_recapture.pressed.connect(_capture_automatic)

func _build_footer() -> void:
	_summary = View.note(_form, "")
	_summary.name = "PublishSummary"
	_status = View.note(_form, "", View.ERROR)
	_status.name = "PublishError"
	_status.hide()
	_status.max_lines_visible = 3
	_resolve = View.button(_form, "Publish As…", false, "ResolveDestination")
	_resolve.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_resolve.pressed.connect(_resolve_destination)
	_resolve.hide()
	View.rule(_form)
	_footer = View.footer(_form)
	_draft = _footer.draft
	_draft.pressed.connect(func(): _submit(true))
	_back = _footer.back
	_back.pressed.connect(_show_artwork.bind(false))
	_footer.cancel.pressed.connect(_cancel)
	_primary = _footer.primary
	_primary.pressed.connect(_advance)

func _resize_content() -> void:
	if _footer.is_empty(): return
	_columns.vertical = size.x < 735
	_footer.bar.vertical = size.x < 500
	_footer.spacer.visible = not _footer.bar.vertical

func _window_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and not _picker.visible:
		if _picker_page.visible:
			_leave_picker()
		elif _artwork.visible and not _submitted:
			_show_artwork(false)
		else:
			_cancel()

func _cancel() -> void:
	if _closing: return
	_closing = true
	_picker_page.dismiss()
	queue_free()

func _open_picker() -> void:
	if _submitted or _closing or not _choose_existing.visible or _picker_page.visible: return
	_form.hide()
	_picker_page.open()

func _leave_picker() -> void:
	_picker_page.dismiss()
	_form.show()
	_choose_existing.grab_focus()

func _target_selected(row: Dictionary) -> void:
	if _submitted or _closing or not _picker_page.visible: return
	if _existing.is_empty():
		_before_target = {"name": _map_name.text, "description": _description.text}
		_destination.add_item("Overwrite existing experience", 3)
	_existing = row
	_needs_reload = false
	_destination.select(_destination.get_item_index(3))
	_destination.disabled = false
	_map_name.editable = false
	_description.editable = false
	_map_name.text = str(row.name)
	_map_name.text_changed.emit(_map_name.text)
	_description.text = str(row.get("description", ""))
	_description.text_changed.emit()
	_target_note.text = "Map ID: %s   ·   Version: %s" % [row.id, row.cloud_version_id]
	_target_note.show()
	_leave_picker()
	_show_artwork(false)

func _clear_target() -> void:
	if _existing.is_empty(): return
	_existing.clear()
	_needs_reload = false
	_destination.remove_item(_destination.get_item_index(3))
	_destination.select(_destination.get_item_index(2))
	_destination.disabled = _destination.item_count == 1
	_target_note.hide()
	_map_name.editable = true
	_description.editable = true
	_map_name.text = _before_target.name
	_map_name.text_changed.emit(_map_name.text)
	_description.text = _before_target.description
	_description.text_changed.emit()
	_before_target.clear()

func _add_preview(parent: Control, key: String, caption: String, dimensions: Vector2i) -> void:
	var card := View.card(parent, key, caption, dimensions)
	_previews[key] = [card.preview, dimensions, card.reset, card.empty, card.choose]
	card.choose.pressed.connect(func():
		if _submitted or _closing: return
		_picking = key
		_picker.title = "Choose " + caption
		_picker.popup_centered_ratio(0.8))
	card.reset.pressed.connect(func():
		if _submitted or _closing: return
		if _automatic == null: _capture_automatic()
		if _automatic == null:
			_error("No viewport preview available. Choose an image instead.")
			return
		_images.erase(key)
		_changed_artwork = true
		_error("")
		_refresh_previews())

func _image_selected(path: String) -> void:
	if _submitted or _closing or not _previews.has(_picking): return
	var image: Image = _load_picture.call(path)
	if image == null or image.is_empty():
		_error("Could not read this image. Choose a PNG, JPEG or WebP file.")
		return
	_images[_picking] = image
	_changed_artwork = true
	_error("")
	_refresh_previews()

func _initial_preview() -> void:
	if _closing or _submitted or _automatic != null or is_queued_for_deletion(): return
	if _images.size() < 2 and _capture.is_valid():
		var image: Image = _capture.call()
		if image != null and not image.is_empty(): _automatic = image
	_refresh_previews()

func _capture_automatic() -> void:
	if _submitted or _closing: return
	var image: Image = _capture.call() if _capture.is_valid() else null
	if image != null and not image.is_empty():
		_automatic = image
		_changed_artwork = true
		_error("")
	elif _images.size() < 2:
		_error("No preview available. Choose both images or capture again.")
	_refresh_previews()

func _error(message: String) -> void:
	_status.text = message
	_status.tooltip_text = message
	_status.visible = not message.is_empty()

func show_error(message: String, local_saved := false, cloud_saved := false, recovery := "", current_link := "") -> void:
	_submitted = cloud_saved
	_pending = local_saved and not cloud_saved and _existing.is_empty()
	if not _existing.is_empty():
		# The controller keeps the source active while staging an external
		# overwrite. Never convert its staged copy into a new publish on retry.
		_needs_reload = (local_saved or recovery == "reselect_destination") and not cloud_saved
	elif local_saved:
		if _new_copy():
			_copy_only = false
			_source_title = _map_name.text.strip_edges()
			_linked_id = ""
			_destination.clear()
			_destination.add_item("Create a new map", 2)
			_destination.select(0)
			_destination.disabled = true
		if not current_link.is_empty() and current_link != _linked_id:
			_linked_id = current_link
			_source_title = _map_name.text.strip_edges()
			_destination.clear()
			_destination.add_item("Update linked map", 1)
			_destination.add_item("Create a new map", 2)
			_destination.select(0)
			_destination.disabled = false
	_refresh_primary()
	if _needs_reload and local_saved:
		_summary.text = "Saved locally. Choose the destination again to check its latest version."
	if cloud_saved and not _existing.is_empty():
		_summary.text = "Cloud updated. Reopen the destination to check its saved version."
	if local_saved and _existing.is_empty():
		_summary.text = "Saved locally. No new public version was confirmed." if not cloud_saved else "Cloud updated. Local link needs attention."
	_error(message)
	_resolve.visible = _needs_reload or (local_saved and not cloud_saved)
	_rename_only = recovery == "rename"
	_resolve.text = "Edit Name" if _rename_only else "Publish As…"
	_resolve.tooltip_text = "Edit details without uploading." if _rename_only else "Prepare an independent copy. You can review it before publishing."
	if _needs_reload:
		_resolve.text = "Choose Existing Experience…"
		_resolve.tooltip_text = "Reload the latest version before reviewing the destination again."
	if cloud_saved: _back.hide()

func _resolve_destination() -> void:
	if _submitted or _closing: return
	if _needs_reload:
		_show_artwork(false)
		_open_picker()
		return
	if not _rename_only:
		_copy_only = _linked_id.is_empty()
		_destination.select(_destination.get_item_index(2))
		_map_name.text = _map_name.text.strip_edges().left(45) + " Copy"
		_map_name.text_changed.emit(_map_name.text)
	_show_artwork(false)
	_map_name.grab_focus()
	_map_name.select_all()

func _refresh_previews() -> void:
	for key in _previews:
		var entry: Array = _previews[key]
		var image := artwork_image(key)
		entry[0].texture = ImageTexture.create_from_image(image) if image != null else null
		entry[2].disabled = not _images.has(key)
		entry[3].visible = image == null
	_recapture.disabled = _images.size() == 2
	_recapture.tooltip_text = "Switch a preview to Use Automatic before recapturing." if _recapture.disabled else "Refresh automatic previews only."
	_refresh_primary()

func _show_artwork(show: bool) -> void:
	if _submitted or _closing or _picker_page.visible: return
	if show and _review_tab.disabled:
		_refresh_primary()
		return
	_info.visible = not show
	_artwork_visited = _artwork_visited or show
	_resolve.hide()
	_artwork.visible = show
	_back.visible = show
	_scroll.scroll_vertical = 0
	_error("")
	if show and _automatic == null and _images.size() < 2:
		_capture_automatic()
	_refresh_primary()

func _copy_title() -> String:
	return _source_title.left(45) + " Copy"

func _new_copy() -> bool:
	return _copy_only or not _existing.is_empty() or (not _linked_id.is_empty() and _destination.get_selected_id() == 2)

func _destination_changed(_index: int) -> void:
	if not _existing.is_empty():
		if _destination.get_selected_id() != 3: _clear_target()
	elif _new_copy() and _map_name.text == _source_title:
		_map_name.text = _copy_title()
	elif not _new_copy() and _map_name.text == _copy_title():
		_map_name.text = _source_title
	_map_name.text_changed.emit(_map_name.text)
	_error("")
	_refresh_primary()

func _refresh_primary() -> void:
	if _primary == null: return
	var updating := _destination.get_selected_id() == 1
	var title_text := _map_name.text.strip_edges()
	var valid := not title_text.is_empty() and _map_name.text.length() <= 50 and _description.text.length() <= 1000
	var retry := _pending and not _new_copy()
	var overwrite := not _existing.is_empty()
	var review := _artwork.visible
	var action := "Try Again" if retry else ("Update" if updating else "Publish")
	if overwrite: action = "Overwrite"
	_primary.text = action if review else "Next"
	_primary.disabled = _submitted or not valid or _needs_reload
	var draft_name := str(_before_target.get("name", _map_name.text))
	var draft_description := str(_before_target.get("description", _description.text))
	var draft_valid := not draft_name.strip_edges().is_empty() and draft_name.length() <= 50 and draft_description.length() <= 1000
	_draft.disabled = _submitted or not draft_valid
	if overwrite:
		_draft.tooltip_text = "Save '%s' locally without linking it to this destination." % draft_name if draft_valid else "Switch back to Create a new map and fix its name or description before saving a local draft."
	else:
		_draft.tooltip_text = "Keep a local copy. No files are uploaded."
	_details_tab.set_pressed_no_signal(not review)
	_review_tab.set_pressed_no_signal(review)
	_details_tab.disabled = _submitted
	_review_tab.disabled = _submitted or not valid or _needs_reload
	if review:
		_primary.disabled = _primary.disabled or (_automatic == null and _images.size() < 2)
	_review_title.text = title_text
	_review_description.text = _description.text.strip_edges() if not _description.text.strip_edges().is_empty() else "No description"
	_visibility.text = "Public on Bobux"
	if overwrite:
		_review_target.text = "Overwrite %s\nMap ID: %s\nVersion: %s" % [_existing.name, _existing.id, _existing.cloud_version_id]
		_summary.text = "Overwrite replaces this public map and its artwork. Your local document stays open."
		if _needs_reload:
			_summary.text = "Choose the destination again to check its latest version before overwriting."
	elif retry:
		_review_target.text = "Check previous publication"
		_summary.text = "Your previous publication was not confirmed. Try Again checks the cloud version before sending this draft."
	elif updating:
		_review_target.text = "Update %s\nMap ID: %s" % [_source_title, _linked_id]
		_summary.text = "Update replaces the linked public map (%s). A local draft leaves it unchanged." % _linked_id
	else:
		_review_target.text = "Create a new experience"
		_summary.text = "Publish creates a public map on Bobux. Save Local Draft does not upload it."
	if _submitted:
		_summary.text = "Waiting for confirmation…"

func _advance() -> void:
	if _primary.disabled or _closing or _picker_page.visible: return
	if not _artwork.visible:
		_show_artwork(true)
		return
	_submit(false)

func _submit(local_only: bool) -> void:
	if _closing or _picker_page.visible or _submitted or (_draft.disabled if local_only else _primary.disabled): return
	if not local_only and not _artwork.visible: return
	if _changed_artwork and _automatic == null and _images.size() < 2:
		_error("Choose both images or capture a preview before saving your artwork.")
		return
	_submitted = true
	_refresh_primary()
	var details := {
		"name": _map_name.text.strip_edges(), "description": _description.text.strip_edges(),
		"copy": _new_copy(), "local_only": local_only,
		"target_id": _linked_id if _destination.get_selected_id() == 1 else "",
	}
	if local_only and not _existing.is_empty():
		# Save the author's local form, not the locked metadata of another map.
		details["name"] = str(_before_target.name).strip_edges()
		details["description"] = str(_before_target.description).strip_edges()
	elif not _existing.is_empty():
		details["overwrite_existing"] = true
		details["name"] = _existing.name
		details["description"] = str(_existing.get("description", ""))
		details["target_id"] = _existing.id
		details["target_owner_id"] = _existing.owner_id
		details["target_version_id"] = _existing.cloud_version_id
	if (_artwork_visited or _changed_artwork or _new_copy()) and (_automatic != null or _images.size() == 2):
		details.merge({"icon": artwork_image("icon"), "thumbnail": artwork_image("thumbnail"),
			"custom_icon": _images.has("icon"), "custom_thumbnail": _images.has("thumbnail")})
	publish_requested.emit(details)

func artwork_image(key: String) -> Image:
	var source: Image = _images.get(key, _automatic)
	return crop_image(source, _previews[key][1])

static func crop_image(source: Image, dimensions: Vector2i) -> Image:
	if source == null or source.is_empty():
		return null
	var original := source.get_size()
	var aspect := float(dimensions.x) / dimensions.y
	var crop := Vector2i(mini(original.x, maxi(1, roundi(original.y * aspect))), mini(original.y, maxi(1, roundi(original.x / aspect))))
	var image := source.get_region(Rect2i((original - crop) / 2, crop))
	image.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_LANCZOS)
	return image
