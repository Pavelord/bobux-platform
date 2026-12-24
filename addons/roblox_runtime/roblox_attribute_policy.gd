extends RefCounted
## Shared name validation for runtime writes and the Studio metadata dialog.
static func name_error(value: String) -> String:
	if value.is_empty(): return "Attribute name cannot be empty"
	if value.length()>100: return "Attribute name exceeds 100 character limit"
	if value.begins_with("RBX"): return "Attempt to assign attribute %s. CoreScript permission required" % value
	for index in value.length():
		var code := value.unicode_at(index)
		if not ((code>=65 and code<=90) or (code>=97 and code<=122) or (code>=48 and code<=57) or code in [46,45,47,95]):
			return "Attribute name contains illegal character '%s'" % value[index]
	return ""

static func error_value(message: String) -> Variant:
	var error_: Variant = ClassDB.instantiate("LuaError")
	error_.set_message(message)
	return error_

static func mirror_value(node: Node, attribute: String, value: Variant) -> void:
	# Attributes live in roblox_properties.Attributes. Legacy identifier metadata
	# remains a cache for existing gameplay code, never the store for punctuation.
	var key := "attribute_"+attribute
	if key.is_valid_identifier(): node.set_meta(key,value)
