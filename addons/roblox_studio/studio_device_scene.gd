@tool
extends RefCounted
## Editor-only projection of authored ScreenGuis. Use the normal UDim/layout
## engine, but never call image loaders, attach scripts, or create PlayerGui.
const Gui := preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const SUPPORTED := [
	"ScreenGui","Frame","CanvasGroup","ScrollingFrame","TextLabel","TextButton",
	"TextBox","ImageLabel","ImageButton","UIScale","UIAspectRatioConstraint",
	"UISizeConstraint","UITextSizeConstraint","UICorner","UIStroke","UIGradient",
	"UIPadding","UIListLayout","UIGridLayout"
]
const LIMIT := 768
const OPTIONS := {
	"editor_preview":true, "suppress_fullscreen_blockers":false,
	"gui_offset_scale":1.0, "editor_preview_max_alpha":1.0, "ignore_mouse":true,
}


static func _snapshot(starter: Node) -> Dictionary:
	var queue := []
	var rows := []
	var sources := {}
	var missing := 0
	var screens := 0
	var seen := 0
	var truncated := false
	queue.append([starter,""])
	var cursor := 0
	while cursor < queue.size() and not truncated:
		var parent: Node = queue[cursor][0]
		var owner_key: String = queue[cursor][1]
		cursor += 1
		for child in parent.get_children():
			seen += 1
			if rows.size() >= LIMIT or seen > LIMIT*3:
				truncated = true
				break
			if child.is_queued_for_deletion(): continue
			var kind := str(child.get_meta("roblox_class",""))
			if parent == starter and kind != "ScreenGui": continue
			if kind == "ScreenGui" and parent != starter: continue
			if kind not in SUPPORTED:
				if child is Control or kind.begins_with("UI"): missing += 1
				continue
			var props: Variant = child.get_meta("roblox_properties",{})
			if not props is Dictionary:
				missing += 1
				continue
			if kind == "ScreenGui":
				if not is_same(props.get("Enabled",true),true): continue
				screens += 1
			var key := "phone_" + str(rows.size())
			# An image must already exist in the ordinary HUD preview. Build
			# a Frame without loading a path or requesting media from the map.
			var projected := "Frame" if kind in ["ImageLabel","ImageButton"] else kind
			rows.append({"class":projected, "name":str(child.name), "ref":key,
				"parent_ref":owner_key, "properties":props, "service_name":"StarterGui"})
			sources[key] = child
			queue.append([child,key])
	return {"gui":rows, "sources":sources, "screens":screens, "missing":missing, "truncated":truncated}


static func _ready_images(host: Node) -> Dictionary:
	var result := {}
	var hud: Node = host.viewport_container_node.get_node_or_null("RobloxStudioGuiPreview")
	if not is_instance_valid(hud) or hud.is_queued_for_deletion(): return result
	for found in hud.find_children("RobloxImage","TextureRect",true,false):
		var image := found as TextureRect
		if image == null or image.texture == null or image.is_queued_for_deletion(): continue
		var token := str(image.get_parent().get_meta("roblox_ref",""))
		if not token.is_empty(): result[token] = null if result.has(token) else image
	return result


static func _image(view: Control, source: Node, ready: Dictionary) -> bool:
	var image := ready.get(str(source.get_meta("roblox_ref",""))) as TextureRect
	if not is_instance_valid(image): return false
	var preview := TextureRect.new()
	preview.texture = image.texture
	preview.stretch_mode = image.stretch_mode
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.self_modulate = image.self_modulate
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.move_child(preview,0)
	return true


static func render(host: Node, starter: Node, screen: Control) -> String:
	var snap := _snapshot(starter)
	if snap.screens == 0: return "Add an enabled ScreenGui under StarterGui to preview your HUD."
	var ready := {}
	var viewed := 0
	Gui._build_gui_tree(screen,{"gui":snap.gui},OPTIONS)
	for item in screen.find_children("*","Control",true,false):
		var view := item as Control
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.focus_mode = Control.FOCUS_NONE
		var id := str(view.get_meta("roblox_ref",""))
		if id.is_empty(): continue
		view.remove_meta("roblox_ref")
		view.remove_meta("roblox_class")
		view.tooltip_text = ""
		var source := snap.sources.get(id) as Node
		if not is_instance_valid(source): continue
		viewed += 1
		view.set_meta("phone_source_id",source.get_instance_id())
		if source.get_meta("roblox_class","") in ["ImageLabel","ImageButton"]:
			if ready.is_empty(): ready = {"initialized":true,"images":_ready_images(host)}
			if not _image(view,source,ready.images): snap.missing += 1
	if snap.truncated: return "Partial preview: large HUD"
	if snap.missing > 0: return "Partial preview: %d unsupported or unloaded" % int(snap.missing)
	if viewed == int(snap.screens): return "Your ScreenGui has no visible controls yet."
	return ""
