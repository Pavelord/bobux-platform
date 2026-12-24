extends RefCounted
## Independent SVG artwork for the native-style Explorer class vocabulary.
## Multicolor glyphs must never be multiplied by a per-class monochrome tint.
static var _cache: Dictionary = {}
static func texture(class_name_: String) -> Texture2D:
	if _cache.has(class_name_): return _cache[class_name_]
	var shape := ""
	match class_name_:
		"Workspace": shape = '<circle cx="8" cy="8" r="6.2" fill="#40a3d1" stroke="#2778a3"/><path d="M3 3.7 6 2.5 7 5 5.5 7 2 7 2.2 5M9 3 13.2 5 14 8.5 11 9 10 13 8 13.5 7.5 9 5.5 8 8 5.5Z" fill="#42954a"/><path d="M3 11.5c4 2.3 8 .5 10-3" fill="none" stroke="#c0e8f6"/>'
		"Terrain": shape = '<path d="M1.5 12V8L5 4l3 3 3-5 3.5 4v6Z" fill="#267553"/><path d="m3 9 2-3 3 3 3-5 2 3v4H3Z" fill="#fff"/>'
		"Camera", "ViewportCamera": shape = '<path d="M2 4.5h3l1-2h4l1 2h3v9H2Z" fill="#fff" stroke="#707477"/><circle cx="8" cy="8.5" r="3" fill="none" stroke="#707477"/><path d="M12 6h1" stroke="#707477"/>'
		"Model", "Actor", "WorldModel": shape = '<path d="M5.5 1h5v5h-5Z" fill="#eea72d"/><path d="M1 8h5v5H1Z" fill="#565bc2"/><path d="M9 8h5v5H9Z" fill="#d65a95"/>'
		"Folder", "Configuration", "StarterGui", "StarterPack", "StarterPlayer", "StarterPlayerScripts", "StarterCharacterScripts", "Backpack", "ReplicatedStorage":
			shape = '<path d="M1.5 3h5l1 1.5h7V13h-13Z" fill="#e4bd56" stroke="#b09a50" stroke-width=".7"/><path d="M2 5h12" stroke="#f3d782"/>'
			if class_name_ in ["StarterGui","ReplicatedStorage"]: shape += '<path d="M7 7h7v6H7Z" fill="#fff" stroke="#585c5e" stroke-width=".8"/>'
			elif class_name_ == "StarterPack": shape += '<path d="m9 7 4 2-2 1-1 4-2-2 1-2Z" fill="#303538"/>'
			elif class_name_ == "StarterPlayer": shape += '<circle cx="11.5" cy="9" r="1.5" fill="#33383a"/><path d="M9.5 14v-2.5a2 2 0 0 1 4 0V14Z" fill="#33383a"/>'
			elif class_name_ in ["StarterPlayerScripts", "StarterCharacterScripts"]:
				shape += '<path d="M8 6h6v8H8Z" fill="#64aabf" stroke="#397488" stroke-width=".5"/><path d="M9.5 8h3M9.5 10h3M9.5 12h2" stroke="#fff" stroke-width=".7"/>'
		"Script", "LocalScript", "ModuleScript":
			var color_ := "#717d84" if class_name_ == "Script" else ("#439ec5" if class_name_ == "LocalScript" else "#a142dc")
			shape = '<path d="M3 1.5h8l2 2v11H3Z" fill="%s"/><path d="M5 5h6M5 8h6M5 11h4" stroke="#fff" stroke-width=".8"/>' % color_
		"Lighting", "PointLight", "SpotLight", "SurfaceLight": shape = '<path d="M5 9a4.4 4.4 0 1 1 6 0l-1 2H6Z" fill="#deaa32" stroke="#b57d1d" stroke-width=".6"/><path d="M6 12h4M6.7 14h2.6M8 10V6" stroke="#8c651d" stroke-width="1.2"/>'
		"Atmosphere": shape = '<path d="M4 10a2.8 2.8 0 0 1-.2-5.6A4.3 4.3 0 0 1 12 5a2.5 2.5 0 0 1 .1 5Z" fill="#9adcf0" stroke="#29789b"/><path d="M1.5 11.6h8c1.8 0 1.8-2.5.2-2.5M4 14h8.5c2.1 0 2.1-2.8.4-2.8" fill="none" stroke="#278cac" stroke-width="1.3" stroke-linecap="round"/>'
		"Sky": shape = '<circle cx="8" cy="8" r="6.6" fill="#66b9ef" stroke="#336890"/><circle cx="10.6" cy="5.6" r="2" fill="#ffe38b"/><path d="m2 10.4 4.4-5.3 3.3 4 1.8-1.6 2.4 3.1a6.6 6.6 0 0 1-11.9-.2Z" fill="#366e93"/><path d="m3.9 9 2.5-3 2.1 2.6-2-.7-1 .9Z" fill="#fff"/>'
		"BloomEffect": shape = '<g fill="none" stroke="#778699" stroke-width="1.55"><circle cx="8" cy="8" r="6.3"/><circle cx="8" cy="8" r="3.7"/></g><circle cx="8" cy="8" r="1.55" fill="#8997a7"/>'
		"BlurEffect": shape = '<circle cx="8" cy="8" r="3.6" fill="#7770c4"/><g fill="#9e9adb"><circle cx="8" cy="2" r="1.3"/><circle cx="13.2" cy="5" r="1.7"/><circle cx="13.2" cy="11" r="1.3"/><circle cx="8" cy="14" r="1.6"/><circle cx="2.8" cy="11" r="1.3"/><circle cx="2.8" cy="5" r="1.7"/></g>'
		"ColorCorrectionEffect": shape = '<circle cx="8" cy="5.3" r="4" fill="#eb6962" stroke="#b53f38"/><circle cx="5" cy="10.4" r="4" fill="#4fc390" stroke="#247754"/><circle cx="11" cy="10.4" r="4" fill="#5698eb" stroke="#3063a2"/><circle cx="8" cy="8.6" r="1.6" fill="#fff"/>'
		"DepthOfFieldEffect": shape = '<circle cx="10.5" cy="5.5" r="3" fill="#8bd4de"/><circle cx="6.7" cy="9" r="3.7" fill="#ffc360" stroke="#a76420"/><path d="M2.4 6V2.4H6M10 2.4h3.6V6M13.6 10v3.6H10M6 13.6H2.4V10" fill="none" stroke="#248d95" stroke-width="1.5"/>'
		"SunRaysEffect": shape = '<circle cx="8" cy="8" r="3.5" fill="#ffdc68" stroke="#c1781e"/><path d="M8 1v1.9M8 13.1V15M1 8h1.9M13.1 8H15M3.1 3.1l1.3 1.3M11.6 11.6l1.3 1.3M3.1 12.9l1.3-1.3M11.6 4.4l1.3-1.3" stroke="#d98b27" stroke-width="1.7" stroke-linecap="round"/>'
		"ColorGradingEffect": shape = '<path d="M8 1.3 14.7 8 8 14.7 1.3 8Z" fill="none" stroke="#67768a" stroke-width="1.6" stroke-linejoin="round"/><path d="m8 4.9 3.1 3.1L8 11.1 4.9 8Z" fill="none" stroke="#8394a8" stroke-width="1.1"/>'
		"SpawnLocation": shape = '<path d="M8 1v2M8 13v2M1 8h2M13 8h2M3 3l1.5 1.5M11.5 11.5 13 13M3 13l1.5-1.5M11.5 4.5 13 3" stroke="#707577" stroke-width="1.5"/><circle cx="8" cy="8" r="4.3" fill="#fff" stroke="#707577" stroke-width="1.5"/>'
		"Part", "WedgePart", "CornerWedgePart", "TrussPart", "UnionOperation": shape = '<path d="m8 1.5 5.5 3.2v6.5L8 14.5l-5.5-3.3V4.7Z" fill="#fff" stroke="#92989b" stroke-width=".8"/><path d="M2.5 4.7 8 8l5.5-3.3M8 8v6.5" fill="none" stroke="#92989b" stroke-width=".8"/>'
		"MeshPart": shape = '<circle cx="8" cy="8" r="6" fill="#85898b"/><ellipse cx="8" cy="8" rx="2.5" ry="6" fill="none" stroke="#fff" stroke-width=".7"/><path d="M2 8h12M3 4.5h10M3 11.5h10" stroke="#fff" stroke-width=".7"/>'
		"Players", "Player", "Humanoid", "Character": shape = '<circle cx="5" cy="4" r="2" fill="#dd9f26"/><circle cx="11" cy="4" r="2" fill="#308865"/><path d="M2 13V9a3 3 0 0 1 6 0v4Z" fill="#308865"/><path d="M9 13V9a2.5 2.5 0 0 1 5 0v4Z" fill="#dd9f26"/>'
		"Teams": shape = '<path d="M1.5 3h5l1.5 2H14v8H1.5Z" fill="#a6bbd1" stroke="#536a80" stroke-width=".8"/><circle cx="9.5" cy="8" r="1.2" fill="#274660"/><circle cx="12.1" cy="8.5" r=".9" fill="#274660"/><path d="M7.2 12v-1h4.6v1m0-1h1.5v1" stroke="#274660" stroke-width="1.4" stroke-linecap="round"/>'
		"Team": shape = '<circle cx="5.3" cy="5.3" r="2" fill="#fff" stroke="#4a5968" stroke-width=".65"/><circle cx="11" cy="6" r="1.6" fill="#fff" stroke="#4a5968" stroke-width=".65"/><path d="M2 13v-2.2a3.3 3.3 0 0 1 6.6 0V13Zm7.4 0v-2.5c1.4-2 4.2-1 4.2 1V13Z" fill="#fff" stroke="#4a5968" stroke-width=".65"/>'
		"ServerStorage", "ServerScriptService":
			shape = '<path d="M1.5 8.5a3 3 0 0 1 3-3 4 4 0 0 1 7.5 1 3 3 0 0 1 .5 6H4a3 3 0 0 1-2.5-4Z" fill="#197653"/>'
			if class_name_ == "ServerScriptService": shape += '<path d="M8 8h6v6H8Z" fill="#263d33"/><path d="M9 9.5h4M9 11h4M9 12.5h3" stroke="#fff" stroke-width=".6"/>'
		"ReplicatedFirst": shape = '<path d="M5 1.5h6v4H5ZM2 11h4v3H2ZM10 11h4v3h-4Z" fill="#fff" stroke="#555" stroke-width=".8"/><path d="M8 5.5v3M4 11V8.5h8V11" fill="none" stroke="#555" stroke-width=".8"/>'
		"MaterialService": shape = '<circle cx="6.5" cy="6.5" r="5" fill="#dfa626"/><path d="M8 8h6v6H8Z" fill="#333"/><path d="M9.5 9.5h3v3h-3Z" fill="#fff"/>'
		"SoundService", "Sound": shape = '<path d="M2 6h3l4-3v10l-4-3H2Z" fill="#4a52bc"/><path d="M11 5q4 3 0 6" fill="none" stroke="#4a52bc" stroke-width="1.4"/>'
		"TextChatService": shape = '<path d="M1 2h10v8H6l-3 3v-3H1Z" fill="#42484a"/><path d="M8 7h6v6h-2l-2 2v-2H8Z" fill="#fff" stroke="#42484a"/><circle cx="11" cy="9.5" r=".7" fill="#42484a"/>'
		"TextChannel", "Chat": shape = '<path fill="#317ABE" d="M1 2h14v10H7l-4 3v-3H1z"/><path d="M4 5h8M4 8h6" stroke="white" stroke-width="1.25"/>'
		"TextChatCommand": shape = '<rect x="1" y="2" width="14" height="12" rx="2" fill="#46647E"/><path d="m4 5 3 3-3 3m4 0h4" fill="none" stroke="#fff" stroke-width="1.4"/>'
		"ChatWindowConfiguration": shape = '<rect x="1.5" y="2.5" width="13" height="11" rx="1" fill="#F4F7FA" stroke="#596C80"/><path d="M2 5h12M4 8h7M4 10h5" stroke="#596C80"/>'
		"ChannelTabsConfiguration": shape = '<path fill="#F0F6FF" d="M1.5 4.5h5v2h8v7h-13z" stroke="#566B82"/><path d="M2 4h4M8 4h5" stroke="#2680CD" stroke-width="2"/>'
		"ChatInputBarConfiguration": shape = '<rect x="1.5" y="4.5" width="13" height="7" rx="1" fill="#F4F7FA" stroke="#596C80"/><path d="M9 2h3M10.5 2v12M9 14h3" stroke="#1574C0" stroke-width="1.4"/>'
		"BubbleChatConfiguration": shape = '<path d="M8 2a7 5.2 0 1 1-1 10.3L3 15l.4-3.8A7 5.2 0 0 1 8 2Z" fill="#F4F7FA" stroke="#536B87"/><path d="M4 7.5h1.5M7 7.5h1.5M10 7.5h1.5" stroke="#3074B4" stroke-width="1.5"/>'
		"SoundGroup": shape = '<path d="M2 6h3l4-3v10l-4-3H2Z" fill="#7356b6"/><path d="M11 4q5 4 0 8m0-6q2 2 0 4" fill="none" stroke="#7356b6" stroke-width="1.2"/>'
		"Tool": shape = '<path d="M3 3a4 4 0 0 0 4 6l5 5 2-2-5-5a4 4 0 0 0-4-5l2 3-2 2Z" fill="#bf802c" stroke="#78501a"/>'
		"SurfaceGui", "BillboardGui", "ScreenGui", "ViewportFrame", "GuiObject", "Frame", "ScrollingFrame", "CanvasGroup":
			shape = '<rect x="1.5" y="2" width="13" height="12" rx="2" fill="#e6edf9" stroke="#4d6bad"/><path d="M2 5h12" stroke="#4d6bad"/><path d="M5 8h6v3H5Z" fill="#7294dd"/>'
		"TextLabel", "TextButton", "TextBox":
			shape = '<rect x="1.5" y="2" width="13" height="12" rx="2" fill="#edf0fb" stroke="#6255ab"/><path d="M4.5 6h7M8 6v5" stroke="#6255ab" stroke-width="1.5"/>'
		"ImageLabel", "ImageButton", "Decal", "Texture", "SurfaceAppearance", "MaterialVariant":
			shape = '<rect x="1.5" y="2" width="13" height="12" rx="1.5" fill="#e8f5f8" stroke="#3f7895"/><path d="m2.5 12 4-4 2 2 2-3 3 5Z" fill="#49a47c"/><circle cx="6" cy="5.5" r="1.3" fill="#c6923a"/>'
		"Attachment", "Bone", "Motor6D", "Weld", "WeldConstraint":
			shape = '<path d="M4 11 12 5" stroke="#167c93" stroke-width="2"/><circle cx="4" cy="11" r="2.5" fill="#a7e1ef" stroke="#167c93"/><circle cx="12" cy="5" r="2.5" fill="#a7e1ef" stroke="#167c93"/>'
		"Animation", "KeyframeSequence", "Keyframe", "KeyframeMarker", "Pose", "Animator", "AnimationController":
			shape = '<rect x="1.5" y="3" width="13" height="10" rx="2" fill="#e7ddf3" stroke="#74519e"/><path d="m6 5.5 4.5 2.5L6 10.5Z" fill="#74519e"/>'
		"BoolValue", "IntValue", "NumberValue", "StringValue", "ObjectValue", "Vector3Value", "CFrameValue", "Color3Value", "BrickColorValue":
			shape = '<path d="m8 1.5 6.5 6.5L8 14.5 1.5 8Z" fill="#e1f1ea" stroke="#3d8070"/><path d="M5.5 8h5m-2.5-2.5v5" stroke="#3d8070" stroke-width="1.4"/>'

		"DataModel": shape = '<path d="M2 2h12v12H2Z" fill="#d7e4f4" stroke="#416d9d"/><path d="M2 6h12" stroke="#416d9d"/><circle cx="4" cy="4" r=".7" fill="#416d9d"/>'
		"RemoteEvent", "BindableEvent", "UnreliableRemoteEvent", "RemoteFunction", "BindableFunction":
			var hue := "#8c5bc4" if class_name_.begins_with("Bindable") else "#be6a32"
			shape = '<path d="M8 1.5 3 9h4l-.5 5.5L13 7H9Z" fill="%s"/>' % hue
			if class_name_.ends_with("Function"): shape += '<circle cx="12.5" cy="12.5" r="2" fill="#88a8cf"/>'
		"ParticleEmitter", "Fire", "Smoke", "Sparkles", "Beam", "Trail":
			shape = '<path d="M2 13 13 3M4 13l9-5" stroke="#9860bd" stroke-width="1.3"/><circle cx="3.5" cy="6" r="1.5" fill="#9860bd"/><circle cx="12" cy="12" r="1.7" fill="#9860bd"/><circle cx="8" cy="2.5" r="1.2" fill="#9860bd"/>'
		"HingeConstraint", "BallSocketConstraint", "SpringConstraint", "RopeConstraint", "RodConstraint", "PrismaticConstraint", "CylindricalConstraint", "UniversalConstraint", "RigidConstraint", "AlignPosition", "AlignOrientation", "NoCollisionConstraint":
			shape = '<path d="M3 12 6 6l2 3 2-5 3 1" fill="none" stroke="#497a90" stroke-width="1.7" stroke-linejoin="round"/><circle cx="3" cy="12" r="2" fill="#96c5d8" stroke="#497a90"/><circle cx="13" cy="5" r="2" fill="#96c5d8" stroke="#497a90"/>'
		"Seat", "VehicleSeat", "Accessory", "Hat", "HumanoidDescription", "BodyColors", "Shirt", "Pants", "ShirtGraphic":
			shape = '<path d="M5 2.5 2 5l2 3 1-1v6.5h6V7l1 1 2-3-3-2.5c-2 2-4 2-6 0Z" fill="#a96cbd" stroke="#6c4787"/>'
			if class_name_.ends_with("Seat"): shape = '<path d="M3 2h4v7h6v2H5v3H3Z" fill="#5e7eaa" stroke="#415879" stroke-width=".7"/>'
		"SelectionBox", "SelectionSphere", "Highlight":
			shape = '<path d="M5 2H2v3m9-3h3v3m0 6v3h-3m-6 0H2v-3" fill="none" stroke="#2984ac" stroke-width="1.5"/><circle cx="8" cy="8" r="2.3" fill="#64b4d0"/>'
		"SpecialMesh", "BlockMesh", "CylinderMesh", "NegateOperation", "IntersectOperation":
			shape = '<path d="m8 1.5 6 3.4v6.2l-6 3.4-6-3.4V4.9Z" fill="#dcf1f5" stroke="#557e92"/><path d="m2 5 6 3 6-3M8 8v6" fill="none" stroke="#557e92"/>'
		"PlayerGui", "UIListLayout", "UIGridLayout", "UIAspectRatioConstraint", "UIStroke", "UIPadding", "UICorner", "UIScale", "UIGradient", "UISizeConstraint", "UITextSizeConstraint", "UIPageLayout", "UITableLayout", "UIDragDetector":
			shape = '<rect x="1.5" y="2" width="13" height="12" rx="1.5" fill="#ede4fa" stroke="#7152a3"/><path d="M4 5h3v3H4Zm5 0h3v3H9ZM4 10h8" fill="none" stroke="#7152a3"/>'
		"PlayerScripts":
			shape = '<path d="M2 3h5l1 1.5h6V13H2Z" fill="#b7d6e7" stroke="#50798e"/><path d="M6 7h6M6 9h6M6 11h4" stroke="#50798e"/>'

		"ClickDetector", "ProximityPrompt":
			shape = '<path d="M2 2h12v9H8l-3 3v-3H2Z" fill="#daeceb" stroke="#397a74"/><path d="m6 5 4 2-2 .5-1 2Z" fill="#397a74"/>'
		"BodyAngularVelocity", "BodyForce", "BodyThrust", "BodyVelocity", "LinearVelocity", "AngularVelocity", "VectorForce", "Torque":
			shape = '<path d="M2 8h10m-4-4 5 4-5 4" fill="none" stroke="#336f97" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><circle cx="3" cy="8" r="2" fill="#6bb7da"/>'
	if shape.is_empty(): return null
	var image_ := Image.new()
	if image_.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16">'+shape+'</svg>',2.0) != OK: return null
	var result := ImageTexture.create_from_image(image_)
	_cache[class_name_] = result
	return result
