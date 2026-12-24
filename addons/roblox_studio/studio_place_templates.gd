extends RefCounted
const SharedProfile := preload("res://scripts/client_release_profile.gd")
## Only captured, implemented templates enter the selectable catalogue.
const ENTRIES=[
	{"id":"modern_baseplate","name":"Baseplate","description":"Checkered baseplate and SpawnLocation","path":"res://addons/roblox_studio/templates/modern_baseplate.json"},
	{"id":"classic_baseplate","name":"Classic Baseplate","description":"Classic studded baseplate","path":"res://addons/roblox_studio/templates/classic_baseplate.json"},
]
static func find(id:String) -> Dictionary:
	for entry in ENTRIES:
		if entry.id==id: return entry
	return {}
static func load_document(id:String) -> Dictionary:
	var entry:=find(id)
	if entry.is_empty(): return {}
	var document:Variant=JSON.parse_string(FileAccess.get_file_as_string(entry.path))
	return document if document is Dictionary and document.get("instances") is Dictionary and document.get("hierarchy") is Array else {}
static func show_picker(studio:Node) -> Window:
	var dialog:=AcceptDialog.new()
	dialog.name="PlaceTemplatePicker"
	dialog.title="New from Template"
	dialog.ok_button_text="Cancel"
	dialog.min_size=Vector2i(540,250)
	studio.add_child(dialog)
	var list:=HBoxContainer.new()
	list.add_theme_constant_override("separation",16)
	dialog.add_child(list)
	for entry in ENTRIES:
		var button:=Button.new()
		button.name=entry.id
		button.text=SharedProfile.template_display_name(entry.name)+"\n\n"+SharedProfile.template_description(entry.name,entry.description)
		button.custom_minimum_size=Vector2(245,150)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(func():
			dialog.hide()
			await studio._new_place_from_template(entry.id)
			dialog.queue_free())
		list.add_child(button)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
	return dialog
