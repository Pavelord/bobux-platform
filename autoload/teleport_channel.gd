extends Node
# Keep optional teleport RPCs off the base room protocol used by build 62.

@rpc("authority", "reliable")
func _prepare_published_teleport(id: String, destination: Dictionary) -> void:
	get_parent()._prepare_published_teleport(id, destination)

@rpc("any_peer", "reliable")
func _published_teleport_prepared(id: String, ready: bool) -> void:
	get_parent()._published_teleport_prepared(id, ready)

@rpc("authority", "reliable")
func _commit_published_teleport(id: String, ticket: String) -> void:
	get_parent()._commit_published_teleport(id, ticket)

@rpc("authority", "reliable")
func _cancel_published_teleport(id: String) -> void:
	get_parent()._cancel_published_teleport(id)
