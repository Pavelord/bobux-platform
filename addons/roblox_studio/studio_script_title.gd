@tool
extends RefCounted
## A disabled Script has a muted Explorer row but an explicit status in
## its document. Keep the status out of the actual name and the file.
const Execution := preload("res://addons/roblox_runtime/roblox_script_execution.gd")


static func caption(item: Node, dirty: bool = false) -> String:
	if not is_instance_valid(item): return ""
	var executable: bool = item.get_meta("roblox_class", "") in ["Script", "LocalScript"]
	var prefix := "[Disabled] " if executable and not Execution.enabled(item) else ""
	return prefix + str(item.name) + (" *" if dirty else "")


static func window(tab: Control) -> String:
	var title := "Luau Editor"
	if not is_instance_valid(tab): return title
	var link := tab.get_meta("script_title_subject", null) as WeakRef
	var item := link.get_ref() as Node if is_instance_valid(link) else null
	return title + " — " + (caption(item) if is_instance_valid(item) else str(tab.name))
