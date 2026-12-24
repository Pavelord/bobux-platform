extends RefCounted
## Pure authoring data, shared by the picker and the model builder. No account,
## scripts or live player controller are copied into an authored character.
const Geometry = preload("res://addons/roblox_runtime/bobux_r6_geometry.gd")
const R6 := [
	["RootJoint", "HumanoidRootPart", "Torso"],
	["Neck", "Torso", "Head"],
	["Left Shoulder", "Torso", "Left Arm"],
	["Right Shoulder", "Torso", "Right Arm"],
	["Left Hip", "Torso", "Left Leg"],
	["Right Hip", "Torso", "Right Leg"],
]
# Parent-before-child order is the evaluation order for both FK preview and
# nested Pose tracks. Fourth field: pivot in normalized coordinates of Part1.
const R15 := [
	["Root", "HumanoidRootPart", "LowerTorso", 0.0],
	["Waist", "LowerTorso", "UpperTorso", -0.5],
	["Neck", "UpperTorso", "Head", -0.5],
	["RightShoulder", "UpperTorso", "RightUpperArm", 0.25],
	["RightElbow", "RightUpperArm", "RightLowerArm", 0.5],
	["RightWrist", "RightLowerArm", "RightHand", 0.5],
	["LeftShoulder", "UpperTorso", "LeftUpperArm", 0.25],
	["LeftElbow", "LeftUpperArm", "LeftLowerArm", 0.5],
	["LeftWrist", "LeftLowerArm", "LeftHand", 0.5],
	["RightHip", "LowerTorso", "RightUpperLeg", 0.5],
	["RightKnee", "RightUpperLeg", "RightLowerLeg", 0.5],
	["RightAnkle", "RightLowerLeg", "RightFoot", 0.5],
	["LeftHip", "LowerTorso", "LeftUpperLeg", 0.5],
	["LeftKnee", "LeftUpperLeg", "LeftLowerLeg", 0.5],
	["LeftAnkle", "LeftLowerLeg", "LeftFoot", 0.5],
]
const PALETTES := ["Bobux", "Block", "Mannequin"]
const PAINT := {
	"Block": [Color("#FFCF54"), Color("#2582DE"), Color("#71B75B")],
	"Mannequin": [Color("#B4BBC7"), Color("#B4BBC7"), Color("#B4BBC7")],
}


static func kind(model: Node) -> String:
	return str(model.get_meta("roblox_properties", {}).get("BobuxRig", "R6"))


static func joints(model: Node) -> Array:
	return R15 if kind(model) == "R15" else R6


static func motor_path(spec: Array) -> String:
	return str(spec[2 if spec.size() == 4 else 1]) + "/" + spec[0]


static func parts(rig_type: String, slender: bool, palette: String, colors: Dictionary = {}) -> Dictionary:
	if not rig_type in ["R6", "R15"] or not palette in PALETTES:
		return {}
	var base := Geometry.parts().duplicate(true)
	if base.size() != 6:
		return {}
	for source in base:
		var spec: Dictionary = base[source]
		if PAINT.has(palette):
			spec.color = PAINT[palette][1 if source == "Torso" else (2 if source.ends_with(" Leg") else 0)]
		if not colors.is_empty():
			# Copy only six RGB values, never an account/profile, skin or inventory.
			var tint: Variant = colors.get(source)
			if not tint is Color or not is_finite(tint.r) or not is_finite(tint.g) or not is_finite(tint.b):
				return {}
			spec.color = Color(clampf(tint.r, 0, 1), clampf(tint.g, 0, 1), clampf(tint.b, 0, 1))
		if slender and source != "Head":
			spec.size *= Vector3(0.82, 1.0, 0.88)
			spec.position.x *= 0.82
	if rig_type == "R6":
		return base
	# Segment the local player's meshes into independently jointed blocks.
	# Each chain has exactly its source limb's height and keeps the soles on
	# the same floor. Small changes of width keep the joints legible at rest.
	var result := {"Head": base.Head}
	for limb in Geometry.SEGMENTS:
		var source: Dictionary = base[limb]
		var y: float = source.position.y + source.size.y * 0.5
		for entry in Geometry.SEGMENTS[limb]:
			var piece: Dictionary = source.duplicate()
			piece.size *= Vector3(entry[2], entry[1], entry[2])
			piece.position.y = y - piece.size.y * 0.5
			y -= piece.size.y
			if entry[0].ends_with("Foot"):
				piece.position.z += piece.size.z * 0.10
				piece.size.z *= 1.20
			result[entry[0]] = piece
	return result
