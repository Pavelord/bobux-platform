extends RefCounted
## A title is never permission to overwrite another map. Keep both identity
## and the in-flight revision durable until the server confirms the write.
const Feedback := preload("res://addons/roblox_studio/studio_publish_feedback.gd")
const MapJson := preload("res://addons/roblox_runtime/bobux_map_json.gd")

# Match the staged writer. A missing primary may be the short interval
# between backup and promotion. Invalid metadata must never become a new ID.
static func read_local_meta(folder: String) -> Dictionary:
	if folder.is_empty():
		return {"ok": false, "meta": {}}
	var path := folder.path_join("meta.json")
	var file := MapJson.open_for_read(path)
	if file == null:
		var missing := not FileAccess.file_exists(path) and not FileAccess.file_exists(path + MapJson.PREVIOUS_SUFFIX)
		return {"ok": missing, "meta": {}}
	var json := JSON.new()
	var status := json.parse(file.get_as_text())
	var parsed: Variant = json.data
	var healthy := status == OK and file.get_error() in [OK, ERR_FILE_EOF] and parsed is Dictionary
	file.close()
	return {"ok": healthy, "meta": parsed if healthy else {}}

static func linked_id(meta: Dictionary) -> String:
	return _text(meta.get("cloud_map_id"))

static func _text(value: Variant) -> String:
	return value.strip_edges() if value is String else ""

static func write_meta(folder: String, meta: Dictionary) -> bool:
	return bool(MapJson.write_document(folder.path_join("meta.json"), meta).get("ok", false))

static func record(payload: Variant) -> Dictionary:
	if payload is Array:
		return record(payload[0]) if payload.size() == 1 else {}
	if not payload is Dictionary: return {}
	if payload.has("id") or payload.has("map_id"): return payload
	return record(payload.get("data"))

static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}

# Picker rows are a capability to request verification, never permission to
# publish. Keep identical display titles distinct and identify each by its ID.
static func _is_public(row: Dictionary) -> bool:
	# A legacy response may lack a visibility field, but never accept an
	# explicit private/unlisted value or an unpublished place as a target.
	var published: Variant = row.get("is_published")
	return published is bool and published and _text(row.get("visibility", "public")) == "public"

static func _picker_record(row: Dictionary) -> Dictionary:
	return {"id": _text(row.get("id")), "name": _text(row.get("name")),
		"owner_id": _text(row.get("owner_id")), "cloud_version_id": _text(row.get("cloud_version_id")),
		"updated_at": _text(row.get("updated_at")), "thumbnail": _text(row.get("thumbnail")),
		"description": row.description if row.get("description") is String else "",
		"is_published": true, "visibility": "public"}

static func list_owned(cloud: Node) -> Dictionary:
	var owner := _text(cloud.get_current_user_id())
	if owner.is_empty():
		return _error("Sign in to Bobux to choose an existing map.")
	var response: Dictionary = await cloud.fetch_studio_publish_destinations()
	if owner != _text(cloud.get_current_user_id()):
		return _error("The active account changed. Refresh your maps.")
	if not response.get("ok", false):
		return _error("Could not load your published maps. " + Feedback.explain(response, "Try again."))
	if not response.get("data") is Array:
		return _error("Could not verify the map list. Refresh your maps.")
	var options: Array[Dictionary] = []
	var seen := {}
	for row in response.data:
		if not row is Dictionary or _text(row.get("owner_id")) != owner or not _is_public(row):
			continue
		var place_id := _text(row.get("id"))
		var title := _text(row.get("name"))
		var version := _text(row.get("cloud_version_id"))
		if place_id.is_empty() or title.is_empty() or version.is_empty() or seen.has(place_id):
			continue
		seen[place_id] = true
		options.append(_picker_record(row))
	return {"ok": true, "data": options, "owner": owner}

# Used only for an explicitly selected destination in a *separate* draft.
# It is safe to retry that same fork, but never to silently move the base
# version forward. The caller owns persistence and the original source folder.
static func link_copy(cloud: Node, meta: Dictionary, selected: Dictionary) -> Dictionary:
	var owner := _text(cloud.get_current_user_id())
	var place_id := _text(selected.get("id"))
	var title := _text(selected.get("name"))
	var version := _text(selected.get("cloud_version_id"))
	var selected_description: Variant = selected.get("description")
	if owner.is_empty() or owner != _text(selected.get("owner_id")):
		return _error("The active account changed. Refresh your maps before replacing one.")
	if place_id.is_empty() or title.is_empty() or version.is_empty():
		return _error("The destination is incomplete. Select an existing map again.")
	var snapshot := meta.duplicate(false)
	var linked := linked_id(snapshot)
	if not linked.is_empty():
		if linked != place_id or _text(snapshot.get("cloud_owner_id")) != owner or _text(snapshot.get("cloud_version_id")) != version:
			return _error("This draft already points to a different map or version. Choose a new copy.")
	else:
		for key in ["cloud_owner_id", "cloud_version_id", "pending_cloud_map_id", "pending_cloud_owner_id", "pending_cloud_version_id"]:
			if not _text(snapshot.get(key)).is_empty():
				return _error("This draft has a pending destination. Choose a new copy.")
	if _text(snapshot.get("pending_cloud_map_id")) not in ["", place_id] or _text(snapshot.get("pending_cloud_owner_id")) not in ["", owner]:
		return _error("This draft already has a different pending destination.")
	var query: Dictionary = await cloud.fetch_editable_map_metadata(place_id)
	if owner != _text(cloud.get_current_user_id()):
		return _error("The active account changed. Refresh your maps before replacing one.")
	if not query.get("ok", false):
		return _error("Could not verify the selected destination. " + Feedback.explain(query, "Try again."))
	var remote := record(query.get("data"))
	if _text(remote.get("id")) != place_id or _text(remote.get("owner_id")) != owner:
		return _error("The selected map no longer exists or is not yours. Refresh your maps.")
	if not _is_public(remote):
		return _error("This destination is not public. Save a local draft or choose another public map.")
	var verified := _picker_record(remote)
	if verified.name != title or verified.cloud_version_id != version or (selected_description != null and verified.description != selected_description):
		return _error("The selected map changed. Refresh your maps and review it again.")
	if not _same_destination(meta, snapshot):
		return _error("The local destination changed. Close Publish and choose the map again.")
	snapshot["cloud_map_id"] = place_id
	snapshot["cloud_owner_id"] = owner
	snapshot["cloud_version_id"] = version
	snapshot["publish_pending"] = true
	return {"ok": true, "meta": snapshot, "target": verified}

static func _check_name(cloud: Node, title: String, intended: String) -> Dictionary:
	var lookup: Dictionary = await cloud.find_own_published_map_by_name(title)
	if lookup.get("ok", false):
		var found := record(lookup.get("data"))
		if intended.is_empty() or _text(found.get("id")) != intended:
			return {"ok": false, "recovery": "rename", "error": "You already have a map with this name. Rename this copy, or open the linked map to update it."}
		return {"ok": true, "matched": true}
	if not lookup.get("not_found", false):
		return _error("Could not check the map name. " + Feedback.explain(lookup, "Try again."))
	return {"ok": true}

static func resolve(host: Node, cloud: Node, folder: String, meta: Dictionary, title: String) -> Dictionary:
	if not read_local_meta(folder).ok:
		return _error("Cannot read the saved publication identity. Recover meta.json before publishing.")
	var snapshot := meta.duplicate(false)
	var linked := linked_id(meta)
	var pending := _text(meta.get("pending_cloud_map_id"))
	var user := _text(cloud.get_current_user_id())
	if user.is_empty(): return _error("Sign in to Bobux to publish. Your local draft is safe.")
	for key in ["cloud_owner_id", "pending_cloud_owner_id"]:
		var owner := _text(meta.get(key))
		if not owner.is_empty() and owner != user:
			return _error("This place is linked to another account. Use Publish As to create your own copy.")
	if not pending.is_empty() and not linked.is_empty() and pending != linked:
		return _error("The pending destination does not match this place. Reopen it before publishing.")
	var intended := pending if linked.is_empty() else linked
	var remote_title := ""
	var expected := ""
	if not intended.is_empty():
		# Read identity first. The public listing alone cannot distinguish
		# hidden drafts or two older places with identical display names.
		var query: Dictionary = await cloud.fetch_editable_map_metadata(intended)
		if not query.get("ok", false):
			return _error("Could not verify the current cloud version. " + Feedback.explain(query, "Try again."))
		var remote := record(query.get("data"))
		var absent: bool = query.get("data") is Array and query.data.is_empty()
		if absent and linked.is_empty():
			pass # Reserved locally, no published record yet.
		elif _text(remote.get("id")) != intended:
			return _error("The linked place could not be verified. Reopen it or choose Publish As.")
		elif _text(remote.get("owner_id")) != user:
			return _error("You do not own this place. Choose Publish As to create your own copy.")
		elif not _is_public(remote):
			return _error("The linked place is not public. Save a local draft or use Publish As to create a separate public map.")
		else:
			remote_title = _text(remote.get("name"))
			expected = _text(remote.get("cloud_version_id"))
			var prior := _text(meta.get("cloud_version_id")) if not linked.is_empty() else ""
			var in_flight := _text(meta.get("pending_cloud_version_id"))
			if expected.is_empty() or (prior.is_empty() and in_flight.is_empty()):
				return _error("The local and cloud versions cannot be compared. Reopen the latest version or use Publish As.")
			if expected != prior and expected != in_flight:
				return _error("A newer cloud version exists. Your draft is safe. Reopen the latest version or use Publish As.")
			if expected == in_flight:
				# A previous request was accepted before Studio lost its reply.
				# Promote the exact revision as our base, never re-create by name.
				meta["cloud_map_id"] = intended
				meta["cloud_owner_id"] = user
				meta["cloud_version_id"] = expected
				meta["is_published"] = bool(remote.get("is_published", false))
				meta.erase("pending_cloud_map_id")
				meta.erase("pending_cloud_version_id")
	# A name lookup would always return the first sibling, even if a different
	# same-title row was explicitly selected. Only new titles need a check.
	if expected.is_empty() or remote_title != title.strip_edges():
		if user != _text(cloud.get_current_user_id()):
			return _error("The active account changed. Reopen the map before publishing.")
		var lookup := await _check_name(cloud, title, intended)
		if not lookup.get("ok", false): return lookup
		if expected.is_empty() and lookup.get("matched", false):
			return _error("The reserved place appeared during verification. Reopen it before publishing.")
	if user != _text(cloud.get_current_user_id()):
		return _error("The active account changed. Reopen the map before publishing.")
	if intended.is_empty():
		var nonce := Crypto.new().generate_random_bytes(16)
		if nonce.size() != 16: return _error("Could not reserve a place ID.")
		intended = _text(cloud.resolve_cloud_map_id_for_name(title, {"cloud_map_id": "place_" + nonce.hex_encode()}))
		if intended.is_empty(): return _error("Could not reserve an identifier for the new map.")
		meta["pending_cloud_map_id"] = intended
	# Title/ownership checks yield to the event loop. Do not write a
	# reservation over a destination changed by another editor meanwhile.
	if not _same_destination(host._load_map_meta(folder), snapshot):
		return _error("The local destination changed. Close Publish and choose the map again.")
	meta["pending_cloud_owner_id"] = user
	if not write_meta(folder, meta):
		return _error("Could not save the pending map ID locally. No upload started.")
	return {"ok": true, "id": intended, "owner": user, "expected": expected}

static func begin_upload(host: Node, cloud: Node, folder: String, meta: Dictionary, target: Dictionary) -> Dictionary:
	if _text(cloud.get_current_user_id()) != target.owner:
		return _error("The active account changed. Your draft was not published.")
	# Do not overwrite another Studio window's newer local link.
	var saved: Dictionary = host._load_map_meta(folder)
	if not _same_destination(saved, meta):
		return _error("The local destination changed. Close Publish and choose the map again.")
	var version := _text(cloud.new_map_upload_version())
	if version.is_empty() or version == target.expected:
		return _error("Could not reserve a new cloud version.")
	meta["pending_cloud_version_id"] = version
	if not write_meta(folder, meta):
		return _error("Could not save the pending revision. Publication stopped.")
	return {"ok": true, "version": version}

static func _same_destination(saved: Dictionary, meta: Dictionary) -> bool:
	for key in ["cloud_map_id", "cloud_owner_id", "cloud_version_id", "pending_cloud_map_id",
			"pending_cloud_owner_id", "pending_cloud_version_id", "name", "description"]:
		if saved.get(key) != meta.get(key): return false
	return true

static func confirm(host: Node, cloud: Node, folder: String, meta: Dictionary, proposed: String, response: Dictionary) -> Dictionary:
	var result := record(response.get("data"))
	var confirmed := _text(result.get("id"))
	var author := _text(meta.get("pending_cloud_owner_id"))
	var version := _text(result.get("cloud_version_id"))
	if confirmed.is_empty() or confirmed != proposed or author.is_empty() or _text(result.get("owner_id")) != author:
		return _error("The cloud response did not confirm the intended map and owner. Check your maps before retrying.")
	if not _is_public(result):
		return _error("A public release was not confirmed. Check the visibility in your maps.")
	if version.is_empty() or version != _text(meta.get("pending_cloud_version_id")):
		return _error("The upload did not confirm the requested version. Your local draft is safe.")
	var saved: Dictionary = host._load_map_meta(folder)
	if _text(cloud.get_current_user_id()) != author or not _same_destination(saved, meta):
		return {"ok": false, "cloud_saved": true, "error": "Published, but the account or local draft changed. Reopen the cloud map to refresh its link."}
	saved["cloud_map_id"] = confirmed
	saved["cloud_owner_id"] = author
	saved["cloud_version_id"] = version
	saved["is_published"] = true
	saved["draft_unsaved"] = false
	saved["publish_pending"] = false
	for key in ["pending_cloud_map_id", "pending_cloud_owner_id", "pending_cloud_version_id"]: saved.erase(key)
	if not write_meta(folder, saved):
		return {"ok": false, "cloud_saved": true, "error": "Published, but the local link could not be saved. Reopen your cloud map before making further changes."}
	return response
