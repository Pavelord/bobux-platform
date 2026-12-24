extends RefCounted
## Public procedural place contract. Shares the existing Roblox import tree;
## it is not a second scene format or an executable AI response.
const MAX_BYTES := 16 * 1024 * 1024
const MAX_INSTANCES := 10000
const AnimationClip = preload("res://addons/roblox_runtime/roblox_animation_clip.gd")
const SERVICES := ["Workspace", "Lighting", "ReplicatedStorage", "ServerStorage", "ServerScriptService", "StarterGui", "StarterPack", "StarterPlayer", "Teams"]
const CLASSES := SERVICES + ["Model", "Folder", "Part", "WedgePart", "CornerWedgePart", "SpawnLocation", "Script", "LocalScript", "ModuleScript", "RemoteEvent", "RemoteFunction", "ScreenGui", "Frame", "TextLabel", "TextButton", "TextBox", "ScrollingFrame", "UIListLayout", "UIGridLayout", "UIPadding", "UICorner", "UIStroke", "BoolValue", "IntValue", "NumberValue", "StringValue", "ObjectValue", "Vector3Value", "Color3Value", "Team", "Tool", "Configuration", "Attachment", "PointLight", "SpotLight", "SurfaceLight", "Decal", "Texture", "Animation", "KeyframeSequence", "Keyframe", "Pose", "KeyframeMarker"]
const ANIMATION_PARENTS := {"Keyframe": ["KeyframeSequence"], "Pose": ["Keyframe", "Pose"], "KeyframeMarker": ["Keyframe"]}

static func load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return failure("FILE", "$", "Cannot read JSON file")
	if file.get_length() > MAX_BYTES: return failure("LIMIT", "$", "JSON exceeds 16 MiB")
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK: return failure("JSON", "$", "Invalid JSON at line %d: %s" % [parser.get_error_line(), parser.get_error_message()])
	return validate(parser.data)

static func failure(code: String, path: String, message: String) -> Dictionary:
	return {"ok": false, "errors": [{"code": code, "path": path, "message": message}], "warnings": []}

static func validate(document: Variant) -> Dictionary:
	if not document is Dictionary: return failure("SHAPE", "$", "Expected a place object")
	for key in document:
		if key not in ["format", "schema_version", "instances", "hierarchy"]: return failure("FIELD", "$." + str(key), "Unknown document field")
	if document.get("format") != "bobux.place" or document.get("schema_version") != 1: return failure("VERSION", "$", "Expected bobux.place schema_version 1")
	var instances: Variant = document.get("instances")
	var hierarchy: Variant = document.get("hierarchy")
	if not instances is Dictionary or instances.is_empty() or instances.size() > MAX_INSTANCES: return failure("LIMIT", "$.instances", "Expected 1..10000 instances")
	if not hierarchy is Array or hierarchy.size() != instances.size(): return failure("HIERARCHY", "$.hierarchy", "Each instance needs exactly one parent edge")
	var id_pattern := RegEx.create_from_string("^[A-Za-z0-9_][A-Za-z0-9_.:-]{0,95}$")
	var parents := {}
	var service_ids := {}
	var source_bytes := 0
	var pending: Array = [[document, 0]]
	var count := 0
	while not pending.is_empty():
		var pair: Array = pending.pop_back()
		var value: Variant = pair[0]
		var depth: int = pair[1]
		count += 1
		if depth > 48 or count > 500000: return failure("LIMIT", "$", "JSON structural limit exceeded")
		if value is float and not is_finite(value): return failure("NUMBER", "$", "Numbers must be finite")
		if value is Dictionary:
			for key in value: pending.append([value[key], depth + 1])
		elif value is Array:
			for item in value: pending.append([item, depth + 1])
	for id in instances:
		var path := "$.instances." + str(id)
		if not id is String or id_pattern.search(id) == null: return failure("ID", path, "Invalid stable instance ID")
		var record: Variant = instances[id]
		if not record is Dictionary or not record.get("properties") is Dictionary: return failure("SHAPE", path, "Expected class and properties")
		for field in record:
			if field not in ["class", "properties"]: return failure("FIELD", path + "." + str(field), "Unknown instance field")
		var kind: Variant = record.get("class")
		if kind not in CLASSES: return failure("UNSUPPORTED_CLASS", path + ".class", "Class is not supported by procedural JSON v1: " + str(kind))
		if kind in SERVICES:
			if service_ids.has(kind): return failure("SERVICE", path, "Duplicate service")
			service_ids[kind] = id
		var properties: Dictionary = record.properties
		if not properties.get("Name") is String or properties.Name.is_empty() or properties.Name.length() > 256: return failure("NAME", path, "Name must have 1..256 characters")
		if kind in SERVICES and properties.Name != kind: return failure("SERVICE", path, "Service Name must match its class")
		for key in properties:
			if not key is String or key.begins_with("Bobux") or key in ["Parent", "ClassName", "File", "Path", "source_asset_path", "bobux_mesh_resource_asset"]: return failure("PROPERTY", path + ".properties." + str(key), "Property is reserved for the engine")
			if key == "Source":
				if kind not in ["Script", "LocalScript", "ModuleScript"] or not properties[key] is String: return failure("SOURCE", path, "Source is only valid on script classes")
				source_bytes += properties[key].to_utf8_buffer().size()
				if properties[key].to_utf8_buffer().size() > 128 * 1024 or source_bytes > 1024 * 1024: return failure("LIMIT", path, "Script source limit exceeded")
			elif properties[key] is String:
				var text: String = properties[key]
				if text.begins_with("res://") or text.begins_with("user://") or text.begins_with("file:") or text.begins_with("/") or (text.length() > 2 and text[1] == ":"): return failure("ASSET_PATH", path + ".properties." + key, "Host filesystem paths are not portable place assets")
			if key in ["Anchored", "CanCollide", "CanTouch", "CanQuery", "Disabled", "Enabled", "Visible", "ResetOnSpawn", "Neutral", "AutoAssignable", "RequiresHandle", "CanBeDropped"] and not properties[key] is bool: return failure("PROPERTY_TYPE", path + ".properties." + key, "Expected boolean")
			if key in ["Transparency", "Reflectance", "BackgroundTransparency", "TextTransparency"]:
				if not (properties[key] is float or properties[key] is int) or (not (kind in ["Decal","Texture"] and key=="Transparency") and (properties[key] < 0 or properties[key] > 1)): return failure("PROPERTY_TYPE", path + ".properties." + key, "Expected number in supported range")
			if kind in ["Decal","Texture"]:
				if key=="LocalTransparencyModifier": return failure("PROPERTY",path+".properties."+key,"LocalTransparencyModifier is unsaved; set it from a LocalScript")
				if key in ["Texture"] and not properties[key] is String: return failure("PROPERTY_TYPE",path+".properties."+key,"Expected a portable content URI")
				if key in ["OffsetStudsU","OffsetStudsV","StudsPerTileU","StudsPerTileV"]:
					if kind!="Texture" or typeof(properties[key]) not in [TYPE_INT,TYPE_FLOAT]: return failure("PROPERTY_TYPE",path+".properties."+key,"Texture tiling requires a number")
				if key=="Face" and (typeof(properties[key]) not in [TYPE_INT,TYPE_FLOAT] or properties[key]!=int(properties[key]) or properties[key]<0 or properties[key]>5): return failure("PROPERTY_TYPE",path+".properties.Face","Expected NormalId value 0..5")
				if key=="ZIndex" and typeof(properties[key]) not in [TYPE_INT,TYPE_FLOAT]: return failure("PROPERTY_TYPE",path+".properties."+key,"Expected a number")
			if key in ["Color", "Color3", "BackgroundColor3", "TextColor3"]:
				if not vector3_valid(properties[key]): return failure("PROPERTY_TYPE", path + ".properties." + key, "Expected RGB triple")
				for channel in properties[key]:
					if channel < 0 or channel > 1: return failure("PROPERTY_TYPE", path + ".properties." + key, "Expected RGB in 0..1")
		if kind in ["Part", "WedgePart", "CornerWedgePart", "SpawnLocation"]:
			var size_: Variant = properties.get("size")
			if not vector3_valid(size_) or size_[0] <= 0 or size_[1] <= 0 or size_[2] <= 0: return failure("SIZE", path, "Part size requires three positive finite numbers")
			if not frame_valid(properties.get("CFrame")): return failure("CFRAME", path, "Part CFrame requires a position and proper orthonormal rotation")
		if AnimationClip.PROPERTIES.has(kind):
			var animation_validation := _validate_animation_properties(kind, properties, path)
			if not animation_validation.is_empty(): return animation_validation
	for index in hierarchy.size():
		var edge: Variant = hierarchy[index]
		if not edge is Dictionary or edge.size() != 2 or not edge.get("child") is String or not edge.get("parent") is String: return failure("HIERARCHY", "$.hierarchy[%d]" % index, "Expected string child and parent IDs; -1 denotes DataModel root")
		if not instances.has(edge.child) or (edge.parent != "-1" and not instances.has(edge.parent)): return failure("DANGLING_REF", "$.hierarchy[%d]" % index, "Unknown child or parent")
		if parents.has(edge.child): return failure("HIERARCHY", "$.hierarchy[%d]" % index, "Duplicate parent edge")
		parents[edge.child] = edge.parent
	if not service_ids.has("Workspace"): return failure("SERVICE", "$", "Workspace service is required")
	var done := {"-1": 0}
	for id in instances:
		var cursor: String = id
		var branch := {}
		while cursor != "-1" and not done.has(cursor):
			if branch.has(cursor): return failure("PARENT_CYCLE", "$.instances." + cursor, "Hierarchy contains a cycle")
			branch[cursor] = true
			cursor = parents[cursor]
		var depth: int = done.get(cursor, 0)
		var visited_ids: Array = branch.keys()
		visited_ids.reverse()
		for visited in visited_ids:
			depth += 1
			if depth > 128: return failure("LIMIT", "$.instances." + str(visited), "Hierarchy depth exceeds 128")
			done[visited] = depth
		var service: bool = instances[id].class in SERVICES
		if service != (parents[id] == "-1"): return failure("SERVICE", "$.instances." + id, "Only services may be DataModel roots; services must be roots")
		var kind: String = instances[id].class
		if ANIMATION_PARENTS.has(kind) and instances[parents[id]].class not in ANIMATION_PARENTS[kind]:
			return failure("ANIMATION_PARENT", "$.instances." + id, "Invalid parent for " + kind)
		if kind == "Animation":
			var content: String = instances[id].properties.get("AnimationId", "")
			if content.begins_with(AnimationClip.PLACE_CLIP_PREFIX):
				var clip := content.trim_prefix(AnimationClip.PLACE_CLIP_PREFIX)
				if not instances.has(clip) or instances[clip].class != "KeyframeSequence":
					return failure("ANIMATION_REF", "$.instances." + id + ".properties.AnimationId", "Expected a KeyframeSequence in this place")
	return {"ok": true, "errors": [], "warnings": [], "document": document, "instance_count": instances.size(), "script_bytes": source_bytes}

static func _validate_animation_properties(kind: String, properties: Dictionary, path: String) -> Dictionary:
	for key in AnimationClip.PROPERTIES[kind]:
		if not properties.has(key):
			continue
		var value: Variant = properties[key]
		var valid := true
		match key:
			"AnimationId", "Value": valid = value is String
			"Loop": valid = value is bool
			"Time": valid = (value is int or value is float) and value >= 0
			"Weight": valid = (value is int or value is float) and value >= 0 and value <= 1
			"CFrame":
				if not frame_valid(value): return failure("CFRAME", path + ".properties.CFrame", "Pose CFrame requires a position and proper orthonormal rotation")
			_:
				valid = AnimationClip.enum_value(AnimationClip.ENUM_PROPERTIES[key], value) != null
		if not valid:
			return failure("PROPERTY_TYPE", path + ".properties." + key, "Invalid " + kind + " property")
	return {}

static func frame_valid(frame: Variant) -> bool:
	if not frame is Dictionary or not vector3_valid(frame.get("position")):
		return false
	var rotation: Variant = frame.get("rotation")
	if not rotation is Array or rotation.size() != 3:
		return false
	for row in rotation:
		if not vector3_valid(row):
			return false
	var basis_ := Basis(Vector3(rotation[0][0], rotation[1][0], rotation[2][0]), Vector3(rotation[0][1], rotation[1][1], rotation[2][1]), Vector3(rotation[0][2], rotation[1][2], rotation[2][2]))
	return is_equal_approx(basis_.determinant(), 1.0) and basis_.is_equal_approx(basis_.orthonormalized())

static func vector3_valid(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for number in value:
		if not (number is int or number is float) or not is_finite(float(number)) or absf(float(number)) > 1000000: return false
	return true
