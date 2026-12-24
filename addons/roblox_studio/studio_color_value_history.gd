extends RefCounted
## Explicit Color3 callbacks for non-Part properties retain instance identity.
static func edit(host: Node, target: Node, before: Color, after: Color, setter: Callable) -> void:
	if before==after or not is_instance_valid(target): return
	var restoring: bool=host.is_restoring_history
	host.is_restoring_history=true
	setter.call(after)
	host.is_restoring_history=restoring
	if host.studio_playtest_active:return
	host._commit_editor_history("Change Color3")
	host.undo_history[-1]["color_value_edit"]={"target":weakref(target),"before":before,"after":after,"setter":setter}
static func apply(host: Node, change: Dictionary, state: String) -> bool:
	var target: Node=change.target.get_ref()
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not host.is_ancestor_of(target): return false
	var restoring: bool=host.is_restoring_history
	host.is_restoring_history=true
	change.setter.call(change[state])
	host.is_restoring_history=restoring
	host._on_properties_filter_changed(host.properties_filter_edit.text)
	return true
