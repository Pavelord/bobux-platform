extends RefCounted
## Editor insertion defaults are deliberately separate from Luau Instance.new().
const Runtime = preload("res://addons/rbxl_importer/roblox_gui_runtime.gd")
const ROOTS := ["ScreenGui", "SurfaceGui", "BillboardGui"]
# Desktop Studio's Edit defaults, not an instruction to rotate the user's
# device. Imported service properties always win over authoring defaults.
const STARTER_DEFAULTS := {"ShowDevelopmentGui": true, "ScreenOrientation": 2, "ResetPlayerGuiOnSpawn": true}

static func starter_properties(starter: Node) -> Dictionary:
	var props: Dictionary = starter.get_meta("roblox_properties", {}).duplicate(false)
	props.merge(STARTER_DEFAULTS, false)
	return props

static func bind_starter(studio: Node) -> void:
	if not is_instance_valid(studio.data_model):
		return
	var starter: Node = studio.data_model.get_service("StarterGui")
	if not is_instance_valid(starter):
		return
	var props := starter_properties(starter)
	starter.set_meta("roblox_properties", props)
	studio.studio_gui_preview_enabled = bool(props.ShowDevelopmentGui)

static func record(offset: Vector2, factor := Vector2.ZERO) -> Dictionary:
	return {"x": {"scale": factor.x, "offset": offset.x}, "y": {"scale": factor.y, "offset": offset.y}}

static func dimension(ctrl: Control, key: String) -> Dictionary:
	var props: Dictionary = ctrl.get_meta("roblox_properties", {})
	var fallback := ctrl.position if key == "Position" else ctrl.size
	return Runtime._udim2_from_variant(props.get(key, {}), record(fallback))

static func offset(value: Dictionary) -> Vector2:
	return Vector2(value.x.offset, value.y.offset)

static func shift(value: Dictionary, delta: Vector2) -> Dictionary:
	return record(offset(value) + delta, Vector2(value.x.scale, value.y.scale))

static func initialize(instance: Node, kind: String) -> void:
	if not instance is Control:
		return
	var ctrl := instance as Control
	var props: Dictionary = ctrl.get_meta("roblox_properties", {}).duplicate(false)
	if kind in ROOTS:
		props.merge({"Enabled": true, "DisplayOrder": 0, "ResetOnSpawn": true, "IgnoreGuiInset": false}, true)
		if kind == "ScreenGui":
			props.merge({"ZIndexBehavior": 1, "ScreenInsets": 2, "SafeAreaCompatibility": 1, "ClipToDeviceSafeArea": true}, true)
	else:
		var text_control := kind in ["TextLabel", "TextButton", "TextBox"]
		var extent := Vector2(200, 50) if text_control else Vector2(100, 100)
		if kind == "CanvasGroup":
			ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
		ctrl.position = Vector2.ZERO
		ctrl.size = extent
		props.erase("Enabled")
		props.merge({
			"Position": record(Vector2.ZERO), "Size": record(extent),
			"BackgroundColor3": [1.0, 1.0, 1.0], "BackgroundTransparency": 0.0,
			"BorderColor3": [0.0, 0.0, 0.0], "BorderSizePixel": 0,
			"Visible": true, "ZIndex": 1, "AnchorPoint": [0.0, 0.0],
			"Active": kind in ["TextButton", "ImageButton", "ScrollingFrame"]
		}, true)
		if text_control:
			var text: String = {"TextLabel": "Label", "TextButton": "Button", "TextBox": "TextBox"}[kind]
			ctrl.set("text", text)
			props.merge({"Text": text, "TextSize": 14, "TextColor3": [0.0, 0.0, 0.0], "Font": 3,
				"TextXAlignment": 2, "TextYAlignment": 1,
				"FontFace": preload("res://addons/roblox_runtime/roblox_font_face.gd").record_from_properties({"Font": 3})}, true)
	ctrl.set_meta("roblox_properties", props)
