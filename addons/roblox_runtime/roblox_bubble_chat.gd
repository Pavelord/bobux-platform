extends RefCounted

const META := &"_bobux_bubble_chat_settings"
const DEFAULTS := {
	"MaxDistance": 100.0, "MinimizeDistance": 40.0, "BubbleDuration": 15.0,
	"BackgroundColor3": Color(0.98, 0.98, 0.98), "BackgroundTransparency": 0.1,
	"TextColor3": Color(0.2235, 0.2314, 0.2392), "TextSize": 16.0, "Font": 18,
}


static func configure(workspace: Node, settings: Variant) -> Variant:
	if not settings is Dictionary or not is_instance_valid(workspace):
		return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("SetBubbleChatSettings expects a settings table in an active place")
	var result := DEFAULTS.duplicate()
	for key in DEFAULTS:
		if not settings.has(key): continue
		var value: Variant = settings[key]
		if DEFAULTS[key] is Color:
			if not value is Color: return _setting_error(key)
		elif key == "Font":
			value = preload("res://addons/roblox_runtime/roblox_animation_clip.gd").enum_value("Font", value)
			if value == null: return _setting_error(key)
		elif not (value is int or value is float) or not is_finite(float(value)) or value < 0:
			return _setting_error(key)
		result[key] = value
	result.BackgroundTransparency = clampf(float(result.BackgroundTransparency), 0.0, 1.0)
	result.TextSize = clampf(float(result.TextSize), 1.0, 100.0)
	result.BubbleDuration = maxf(float(result.BubbleDuration), 0.05)
	workspace.set_meta(META, result)
	return null


static func for_character(character: Node) -> Dictionary:
	var workspace_id := int(character.get_meta("bobux_workspace_instance_id", 0))
	var workspace: Variant = instance_from_id(workspace_id) if workspace_id != 0 else null
	return workspace.get_meta(META, {}) if is_instance_valid(workspace) else {}


static func _setting_error(key: String) -> Variant:
	return preload("res://addons/roblox_runtime/roblox_attribute_policy.gd").error_value("Invalid bubble chat setting " + key)
