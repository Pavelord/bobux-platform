extends ConfirmationDialog
## The local Setup route only reads model structure. Inserting a file into
## the actual place remains an explicit, separate command on Home.
const Inspect := preload("res://addons/roblox_studio/studio_avatar_inspection.gd")
var host: Node
var report := Label.new()
var picker := FileDialog.new()


func open(studio: Node, model: Node3D) -> void:
	host = studio
	name = "StudioAvatarSetup"
	title = "Avatar Creation & Setup"
	theme = studio.theme
	exclusive = true
	ok_button_text = "Import for inspection"
	get_ok_button().name = "ImportAvatarModel"
	dialog_hide_on_ok = false
	host.add_child(self, true)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	var scope := Label.new()
	scope.text = "Local structure report only. No scene changes, auto-rigging, uploads or checks for avatar readiness."
	scope.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(scope)
	report.name = "AvatarSetupReport"
	report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report.text = Inspect.selected(model) if model != null else "Select a self-contained .glb file (up to 16 MiB) to inspect its mesh and skin metadata."
	var scroll := ScrollContainer.new()
	scroll.name = "AvatarSetupReportScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 112
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	scroll.add_child(report)
	var hint := Label.new()
	hint.text = "To add a model to the scene, close this window and use Home > Import."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)

	picker.name = "AvatarModelPicker"
	picker.title = "Inspect local avatar model"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.filters = PackedStringArray(["*.glb ; Self-contained GLB ; model/gltf-binary"])
	picker.use_native_dialog = true
	picker.file_selected.connect(_inspect)
	add_child(picker)
	confirmed.connect(_choose)
	canceled.connect(queue_free)
	close_requested.connect(queue_free)
	popup_centered_clamped(Vector2i(530, 312), 0.96)


func _available() -> bool:
	return visible and not is_queued_for_deletion() and is_instance_valid(host) and host.is_inside_tree() \
		and not host.is_queued_for_deletion() and not host.is_restoring_history and not host._is_studio_editing_locked(false)


func _choose() -> void:
	if _available() and not picker.visible:
		picker.popup_centered_clamped(Vector2i(780, 500), 0.9)


func _inspect(path: String) -> void:
	if _available():
		report.text = Inspect.from_file(path)
