@tool
extends "res://addons/roblox_runtime/bobux_record_file.gd"
## Private storage for authored properties of inactive imported parts.
## Scene identity and render state stay on the Node. Saved maps contain the
## original properties and do not depend on this file.

const STORE_KEY := "bobux_deferred_property_store"
const OFFSET_KEY := "bobux_deferred_property_offset"
const ASSET_KEYS := preload("res://addons/roblox_runtime/roblox_manifest_assets.gd").CONTENT_KEYS
const PREVIEW_KEYS := [
	"Name", "Archivable", "Anchored", "CanCollide", "CanTouch", "CanQuery",
	"Transparency", "Color", "Color3", "Color3uint8", "BrickColor", "Material",
	"Attributes", "Tags", "BobuxPosition", "BobuxRotation", "BobuxSize",
	"BobuxTemplateOnly", "BobuxDeferredGeometry", "BobuxStudScale", "PrimaryPart",
	"Part0", "Part1", "Attachment0", "Attachment1", "Adornee",
	"Shape", "shape",
	"Reflectance", "CastShadow", "Massless", "CollisionGroup", "CollisionGroupId", "MaterialVariant",
	"CustomPhysicalProperties", "Friction", "Elasticity", "Velocity", "RotVelocity",
	"TopSurface", "BottomSurface", "LeftSurface", "RightSurface", "FrontSurface", "BackSurface",
	"Locked", "LocalTransparencyModifier",
	"Enabled", "Neutral", "TeamColor", "AllowTeamChangeOnTouch",
]
const WORKSPACE_KEYS := ["CFrame", "Size", "size", "Position", "Orientation", "Rotation"]

static func preview(properties: Dictionary, in_workspace: bool = false) -> Dictionary:
	var result := {}
	for key in PREVIEW_KEYS:
		if properties.has(key):
			result[key] = properties[key]
	for key in ASSET_KEYS:
		if properties.has(key):
			result[key] = properties[key]
	if in_workspace:
		for key in WORKSPACE_KEYS:
			if properties.has(key):
				result[key] = properties[key]
	return result

static func bind_record(node: Node, entry: Dictionary) -> void:
	if entry.get(STORE_KEY) is Resource:
		node.set_meta(STORE_KEY, entry[STORE_KEY])
		node.set_meta(OFFSET_KEY, entry[OFFSET_KEY])
	elif node.has_meta(STORE_KEY):
		node.remove_meta(STORE_KEY)
		node.remove_meta(OFFSET_KEY)


static func read_on_node(node: Node) -> Dictionary:
	var properties: Dictionary = node.get_meta("roblox_properties", {})
	if not node.has_meta(STORE_KEY):
		return properties
	var store: Variant = node.get_meta(STORE_KEY)
	var full: Variant = store.read_record(int(node.get_meta(OFFSET_KEY, -1))) if is_instance_valid(store) else null
	if not full is Dictionary:
		push_error("[Studio] Could not restore imported properties for %s." % node.name)
		return properties
	full.merge(properties, true)
	return full


static func load_on_node(node: Node) -> Dictionary:
	var preview_properties: Dictionary = node.get_meta("roblox_properties", {})
	var properties := read_on_node(node)
	if node.has_meta(STORE_KEY) and not is_same(properties, preview_properties):
		node.set_meta("roblox_properties", properties)
		node.remove_meta(STORE_KEY)
		node.remove_meta(OFFSET_KEY)
	return properties


static func expand_for_save(entry: Dictionary) -> Dictionary:
	var store: Variant = entry.get(STORE_KEY)
	if not is_instance_valid(store):
		return {}
	var properties: Variant = store.read_record(int(entry.get(OFFSET_KEY, -1)))
	if not properties is Dictionary:
		return {}
	var field := "roblox_properties" if entry.has("roblox_properties") else "properties"
	properties.merge(entry.get(field, {}), true)
	var expanded := entry.duplicate(false)
	expanded.erase(STORE_KEY)
	expanded.erase(OFFSET_KEY)
	expanded[field] = properties
	return expanded
