extends RefCounted
## Mirrors image properties added or changed by running Roblox scripts.
## Uses the importer's stable image loader and renderer without changing it.
const Gui = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")

static func sync_image(control: Control, props: Dictionary, target: Node = null) -> void:
	Gui.sync_image(control, props, target if target != null else control)
