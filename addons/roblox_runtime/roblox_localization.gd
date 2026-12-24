extends RefCounted

## Offline localization. No platform/cloud reads, IP lookups or downloads.
## Translators resolve current table contents and hierarchy at call time:
## keeping an existing translator during runtime edits is supported.
const Entries := preload("res://addons/roblox_runtime/roblox_localization_data.gd")
const Format := preload("res://addons/roblox_runtime/roblox_localization_format.gd")
const InstanceTree := preload("res://addons/roblox_runtime/roblox_instance_tree.gd")
const Catalog := preload("res://addons/roblox_runtime/roblox_class_catalog.gd")
const Policy := preload("res://addons/roblox_runtime/roblox_attribute_policy.gd")
const ORIGIN := &"_bobux_translator_source"
const ROOT_TABLE := &"_bobux_localization_root"
const PRIVATE := [Entries.CACHE, ORIGIN, ROOT_TABLE]
const SERVICE := ["GetTranslatorForLocaleAsync", "GetTranslatorForPlayer", "GetTranslatorForPlayerAsync", "GetTableEntries"]
const TABLE := ["GetContents", "SetContents", "GetEntries", "SetEntries", "GetString", "GetTranslator"]
const MAX_TABLES := 512

static func method(kind: String, key: String) -> bool:
	match kind:
		"LocalizationTable": return key in TABLE or key in Entries.MUTATORS
		"Translator": return key in ["Translate", "FormatByKey"]
		"LocalizationService": return key in SERVICE
	return false

static func read_only(kind: String, key: String) -> bool:
	return (key == "LocaleId" and kind in ["Player","Translator"]) or (key in ["SystemLocaleId", "RobloxLocaleId"] and kind == "LocalizationService")

static func read_locale(node: Node, key: String) -> String:
	if key == "SourceLocaleId": return Entries.source_locale(node)
	var local := Entries.locale(TranslationServer.get_locale())
	return Entries.locale_for(node, key, local if local != "" else "en-us")

static func write_source(node: Node, value: Variant) -> bool:
	var id := Entries.locale(value)
	if id == "": return false
	var props: Dictionary = node.get_meta("roblox_properties", {}).duplicate(false)
	props.SourceLocaleId = id
	node.set_meta("roblox_properties", props)
	node.set_meta("SourceLocaleId", id)
	return true

static func _kind(node: Node) -> String:
	return str(node.get_meta("roblox_class", "")) if is_instance_valid(node) else ""

static func is_gui(kind: String) -> bool:
	return Catalog.derives_from(kind, "GuiBase2d")

static func gui_root(node: Node) -> Variant:
	if not node.has_meta(ROOT_TABLE): return null
	var root: Variant = node.get_meta(ROOT_TABLE)
	return root if is_instance_valid(root) and is_instance_valid(root.node) and not root.node.is_queued_for_deletion() else null

static func _ancestors(start: Node, tables: Array) -> void:
	var cursor := start
	while _kind(cursor) == "LocalizationTable" and tables.size() < MAX_TABLES:
		tables.append(cursor)
		cursor = cursor.get_parent()

static func _tables(source: Node, context: Node = null) -> Array:
	var result := []
	if _kind(source) == "LocalizationTable":
		_ancestors(source, result)
		return result
	var gui := context
	while gui != null:
		var root: Variant = gui_root(gui)
		if root != null:
			_ancestors(root.node, result)
			break
		gui = gui.get_parent()
	# Visit only direct table chains under LocalizationService. Iterative
	# post-order gives children precedence over parents even in deep trees.
	var stack := [source]
	var ancestors := []
	while not stack.is_empty() and result.size() < MAX_TABLES:
		var current: Node = stack.pop_back()
		if current == null:
			var table: Node = ancestors.pop_back()
			if table != source and not result.has(table): result.append(table)
			continue
		if ancestors.size() >= MAX_TABLES: continue
		ancestors.append(current)
		stack.append(null)
		var count := current.get_child_count()
		for i in range(count - 1, -1, -1):
			var child := current.get_child(i)
			if _kind(child) == "LocalizationTable" and not child.is_queued_for_deletion(): stack.append(child)
	return result

static func _value(row: Dictionary, locale: String) -> Variant:
	if row.Values.has(locale): return row.Values[locale]
	var lang := locale.get_slice("-", 0)
	if row.Values.has(lang): return row.Values[lang]
	for tag in row.Values:
		if tag.get_slice("-", 0) == lang: return row.Values[tag]
	return null

static func _translate(text: String, tables: Array, locale: String, context: String) -> String:
	for table in tables:
		var options: Array = Entries.snapshot(table).sources.get(text, [])
		var best: String = text
		var highest := -1
		for row in options:
			var value: Variant = _value(row, locale)
			if value == null: continue
			var weight := 0
			var target: String = row.Context
			var n := mini(context.length(), target.length())
			while weight < n and target[-1-weight] == context[-1-weight]:
				weight += 1
			if weight > highest or (weight == 0 and highest == 0 and target.is_empty()):
				best = value
				highest = weight
		if highest >= 0: return best
	return text

static func _format_by_key(tables: Array, locale: String, key: String, args: Variant) -> Variant:
	for table in tables:
		var row: Dictionary = Entries.snapshot(table).keys_by_name.get(key, {})
		if row.is_empty(): continue
		var template: Variant = _value(row, locale)
		if template == null and locale.get_slice("-", 0) == Entries.source_locale(table).get_slice("-", 0) and row.Source != "":
			template = row.Source
		if template == null: continue
		return Format.apply(template, args, locale, func(text: String) -> String:
			return _translate(text, tables, locale, ""))
	return Policy.error_value("Key %s not found for locale %s" % [key.left(100), locale])

static func _translator(owner: Variant, id: Variant, wrap: Callable) -> Variant:
	var locale := Entries.locale(id)
	if locale.is_empty(): return Policy.error_value("Invalid translator locale")
	var holder := Node.new()
	holder.name = "Translator"
	holder.set_meta("roblox_class", "Translator")
	holder.set_meta("LocaleId", locale)
	holder.set_meta("Archivable", false)
	holder.set_meta("_bobux_orphan_tree", true)
	# Keep detached source alive, not the entire scene or any VM.
	holder.set_meta(ORIGIN, owner)
	return wrap.call(holder)

static func _service(receiver: Variant, key: String, argument: Variant, instance: Node, wrap: Callable) -> Variant:
	var service: Node = receiver.node
	if key == "GetTranslatorForLocaleAsync": return _translator(receiver, argument, wrap)
	if key == "GetTableEntries":
		if argument != null and instance == null: return Policy.error_value("Expected Instance or nil")
		var result := []
		var budget := Entries.LIMIT * 4
		for table in _tables(service, instance):
			var data := Entries.snapshot(table)
			budget -= data.raw.length()
			if budget < 0: return Policy.error_value("Localization snapshot too large")
			result.append(data.rows.duplicate(true))
		return result
	if _kind(instance) != "Player" or _kind(instance.get_parent()) != "Players" or instance.get_parent().get_parent() != service.get_parent():
		return Policy.error_value("Expected a Player in this game")
	return _translator(receiver, read_locale(instance, "LocaleId"), wrap)

static func _table(receiver: Variant, key: String, args: Array, wrap: Callable) -> Variant:
	var table: Node = receiver.node
	match key:
		"GetTranslator": return _translator(receiver, args[0], wrap)
		"GetEntries": return Entries.snapshot(table).rows.duplicate(true)
		"GetContents": return Entries.snapshot(table).raw
		"SetEntries", "SetContents": return Entries.replace(table, args[0], key == "SetContents")
		"GetString":
			var id := Entries.locale(args[0])
			if id == "" or not args[1] is String: return Policy.error_value("Expected locale and key")
			var row: Dictionary = Entries.snapshot(table).keys_by_name.get(args[1], {})
			if row.is_empty(): return Policy.error_value("LocalizationTable does not contain key " + args[1].left(100))
			var value: Variant = row.Values.get(id)
			if value == null: return Policy.error_value("LocalizationTable entry does not contain locale " + id)
			return value
	return Entries.edit(table, key, args)

static func invoke(receiver: Variant, key: String, args: Array, instance: Node, wrap: Callable) -> Variant:
	var node: Node = receiver.node
	match _kind(node):
		"LocalizationService": return _service(receiver, key, args[0], instance, wrap)
		"LocalizationTable": return _table(receiver, key, args, wrap)
		"Translator":
			var origin: Variant = node.get_meta(ORIGIN) if node.has_meta(ORIGIN) else null
			if not is_instance_valid(origin) or not is_instance_valid(origin.node) or origin.node.is_queued_for_deletion():
				return Policy.error_value("Localization source no longer exists")
			var locale := read_locale(node, "LocaleId")
			var tables := _tables(origin.node)
			if key == "Translate":
				if instance == null or not args[1] is String: return Policy.error_value("Expected context Instance and text")
				return _translate(args[1], tables, locale, InstanceTree.full_name(instance))
			if not args[0] is String: return Policy.error_value("Expected localization key")
			return _format_by_key(tables, locale, args[0], args[1])
	return Policy.error_value("Invalid localization receiver")
