extends RefCounted
## Private Bobux account storage. No catalog publication or automatic insert.
const MAX_SOURCE := 65536
const TYPES := ["Script", "LocalScript", "ModuleScript"]
var _owner: WeakRef
var _id_pattern := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")

func _init(host: Node) -> void:
	_owner = weakref(host)

func list_scripts() -> Dictionary:
	return await _send(HTTPClient.METHOD_GET)

func fetch_script(id: String) -> Dictionary:
	return await _send(HTTPClient.METHOD_GET, id)

func upload_script(payload: Dictionary) -> Dictionary:
	var title: Variant = payload.get("title")
	var kind: Variant = payload.get("script_type")
	var source: Variant = payload.get("source")
	if not title is String or title.strip_edges().is_empty() or title.strip_edges().length() > 80:
		return _error(400)
	if not kind is String or kind not in TYPES or not source is String or source.strip_edges().is_empty():
		return _error(400)
	if source.to_utf8_buffer().size() > MAX_SOURCE:
		return _error(413)
	return await _send(HTTPClient.METHOD_POST, "", {"title": title, "script_type": kind, "source": source})

func remove_script(id: String) -> Dictionary:
	return await _send(HTTPClient.METHOD_DELETE, id)

func _send(method: HTTPClient.Method, id := "", payload: Variant = null) -> Dictionary:
	var node := _owner.get_ref() as Node
	if node == null or not node.is_inside_tree():
		return _error(0)
	if (not id.is_empty() and _id_pattern.search(id) == null) or (method == HTTPClient.METHOD_DELETE and id.is_empty()):
		return _error(404)
	var cloud := node.get_tree().root.get_node_or_null("CloudAPI")
	if cloud == null or not cloud.has_method("request_private_toolbox_scripts"):
		return _error(503)
	var reply: Dictionary = await cloud.call("request_private_toolbox_scripts", method, id, payload)
	var status := int(reply.get("status", 0))
	if not bool(reply.get("ok", false)):
		return _error(status)
	if method == HTTPClient.METHOD_DELETE and status == 204:
		return {"ok": true, "status": status}
	var data: Variant = reply.get("data")
	if not data is Dictionary:
		return _error(502)
	if method == HTTPClient.METHOD_GET and id.is_empty():
		var scripts: Variant = data.get("scripts")
		if not scripts is Array or scripts.size() > 64:
			return _error(502)
		var safe_rows: Array[Dictionary] = []
		for row in scripts:
			if not _valid_row(row) or row.has("source"):
				return _error(502)
			safe_rows.append(row)
		return {"ok": true, "status": status, "scripts": safe_rows}
	var script: Variant = data.get("script")
	if not _valid_row(script):
		return _error(502)
	if method == HTTPClient.METHOD_GET:
		var source: Variant = script.get("source")
		if script.id != id or not source is String or source.to_utf8_buffer().size() != int(script.size_bytes) or source.sha256_text() != script.sha256:
			return _error(502)
	elif script.has("source"):
		return _error(502)
	return {"ok": true, "status": status, "script": script}

func _valid_row(row: Variant) -> bool:
	if not row is Dictionary:
		return false
	var id: Variant = row.get("id")
	var name_: Variant = row.get("title")
	var kind: Variant = row.get("script_type")
	var size: Variant = row.get("size_bytes")
	var digest: Variant = row.get("sha256")
	return id is String and _id_pattern.search(id) != null \
		and name_ is String and not name_.is_empty() and name_.length() <= 80 \
		and kind is String and kind in TYPES and (size is int or size is float) \
		and is_finite(float(size)) and size >= 1 and size <= MAX_SOURCE and size == int(size) \
		and digest is String and digest.length() == 64 and RegEx.create_from_string("^[0-9a-f]{64}$").search(digest) != null \
		and row.get("created_at") is String

func _error(status: int) -> Dictionary:
	var warning: String
	match status:
		400: warning = tr("Check the script title, type and text.")
		401, 403: warning = tr("Sign in to Bobux to use private cloud scripts.")
		404: warning = tr("Private cloud scripts are unavailable or the script was not found.")
		409: warning = tr("Private script storage is full.")
		413: warning = tr("A private script can use up to 64 KiB.")
		429: warning = tr("Too many requests. Try again in a minute.")
		503: warning = tr("Private script storage is unavailable or read-only.")
		_: warning = tr("Could not reach private script storage.")
	return {"ok": false, "status": status, "error": warning}
