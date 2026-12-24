extends RefCounted
## Completion only. Build from the same visible nodes as the first tag
## filter, not every descendant in the DataModel or only the direct hits.
const Query := preload("res://addons/roblox_studio/studio_explorer_query.gd")
const MAX_TAGS := 512
const MAX_LENGTH := 100
const MAX_CHOICES := 3

var collecting := false
var typing := false
var _labels := {}
var _source_id := 0
var _runtime := false
var _services := {}


func begin_pass(text: String, source: Node, runtime: bool, services: Dictionary) -> void:
	# A plain rebuild (Refresh, metadata edit, service toggles) must discard
	# cached suggestions even if the text is unchanged. Never cache Nodes.
	var active := accepts(text)
	var reuse := typing and _source_id == source.get_instance_id() and runtime == _runtime and services == _services
	typing = false
	collecting = active and not reuse
	if collecting or not active:
		_labels.clear()
		_source_id = source.get_instance_id() if active else 0
	if collecting:
		_runtime = runtime
		_services = services.duplicate()


func visit(node: Node) -> void:
	var tags: Variant = Query.tags_for(node)
	if not (tags is Array or tags is PackedStringArray): return
	for raw in tags:
		if not raw is String or not _safe_literal(raw): continue
		var label := str(raw).strip_edges()
		if label.is_empty() or label.begins_with("__bobux_blob__:"): continue
		var key := label.to_lower()
		if not _labels.has(key): _labels[key] = label
		if _labels.size() >= MAX_TAGS:
			collecting = false
			return


func accepts(text: String) -> bool:
	# Never replace a compound query or a completed quoted value.
	if text.length() > MAX_LENGTH + 5 or text.left(4).to_lower() != "tag:": return false
	var value := text.substr(4)
	if value.begins_with('"'): return _safe_literal(value.substr(1))
	if value.to_lower() in ["and", "or"]: return false
	for i in value.length():
		if ' ():!=<>'.contains(value[i]): return false
	return _safe_literal(value)


func choices(text: String) -> Array[String]:
	var result: Array[String] = []
	if not accepts(text): return result
	var value := text.substr(4)
	var prefix := value.trim_prefix('"').to_lower()
	var keys := _labels.keys()
	keys.sort()
	for key in keys:
		if key == prefix and not value.begins_with('"'): continue
		if str(key).begins_with(prefix):
			result.append(_labels[key])
			if result.size() == MAX_CHOICES: break
	return result


func _safe_literal(value: String) -> bool:
	if value.length() > MAX_LENGTH: return false
	for i in value.length():
		var code := value.unicode_at(i)
		# Explorer strings have no escape syntax. Omit control characters,
		# double quotes, backslashes, line separators and bidi overrides.
		if code < 32 or code in [34, 92] or (code >= 127 and code <= 159): return false
		if (code >= 0x2028 and code <= 0x202F) or (code >= 0x2066 and code <= 0x2069): return false
	return true
