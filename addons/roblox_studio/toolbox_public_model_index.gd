extends RefCounted
## Projection only, not an access-control decision. The classic mixed RPC is not
## a public feed. Never retain its rows, owner IDs, assets, paths or thumbnails.
const Store = preload("res://addons/roblox_studio/toolbox_script_store.gd")
const MAX_ROWS := 96


static func _text(value: Variant, limit: int, multiline := false) -> String:
	if not value is String or value.length() > limit or "<" in value or ">" in value:
		return ""
	if not Store._safe_text(value, multiline): return ""
	return value.strip_edges()


static func _id(value: Variant) -> String:
	var id := _text(value, 160)
	if id.is_empty() or id != value: return ""
	for c in id.to_lower():
		if c not in "abcdefghijklmnopqrstuvwxyz0123456789_-": return ""
	return id


static func _conflict(data: Dictionary) -> bool:
	if data.has("draft_id") or data.has("draft_path") or data.has("script_type"):
		return true
	for key in ["is_private", "private", "owner_only", "draft", "is_draft", "local_only", "archived", "deleted"]:
		if data.has(key) and (not data[key] is bool or data[key]): return true
	for key in ["is_public", "is_published", "published"]:
		if data.has(key) and (not data[key] is bool or not data[key]): return true
	if (data.has("visibility") and (not data.visibility is String or data.visibility != "public")) \
			or (data.has("asset_type") and (not data.asset_type is String or data.asset_type != "model")):
		return true
	for key in ["publish_state", "publication_state", "state", "status"]:
		if data.has(key) and (not data[key] is String or data[key] not in ["published", "public", "cloud"]): return true
	return false


static func _card(row: Dictionary, id: String) -> Dictionary:
	# Positive evidence must be on the server row; never infer public from a
	# locally supplied payload, omitted flag, generic "cloud" tag or owner match.
	if not row.get("visibility") is String or row.visibility != "public" or not row.get("is_public") is bool or not row.is_public:
		return {}
	if not row.get("asset_type") is String or row.asset_type != "model" or _conflict(row) or _text(row.get("owner_id"), 160).is_empty():
		return {}
	for key in ["data", "metadata", "model_data"]:
		if row.has(key) and (not row[key] is Dictionary or _conflict(row[key])): return {}
	var title := _text(row.get("name"), 80)
	var author := _text(row.get("owner_name"), 80)
	if title.is_empty() or author.is_empty(): return {}
	var card := {"id": id, "name": title, "author": author, "description": _text(row.get("description"), 1000, true)}
	var tags := PackedStringArray()
	if row.get("tags") is Array and row.tags.size() <= 20:
		for value in row.tags:
			var tag := _text(value, 40)
			if not tag.is_empty() and tag not in tags: tags.append(tag)
	card.tags = tags
	for key in ["likes_count", "uses_count"]:
		var n: Variant = row.get(key)
		if (n is int or n is float) and is_finite(n) and n >= 0 and n <= 2147483647 and n == floor(n):
			card[key] = int(n)
	return card


static func project(rows: Array) -> Dictionary:
	var cards := {}
	if rows.size() > MAX_ROWS: return cards
	var claimed := {}
	for row in rows:
		if not row is Dictionary: continue
		var id := _id(row.get("id"))
		if id.is_empty(): continue
		# Suppress both sides of any collision, including mixed-visibility IDs.
		if claimed.has(id):
			cards.erase(id)
			continue
		claimed[id] = true
		var card := _card(row, id)
		if not card.is_empty(): cards[id] = card
	return cards
