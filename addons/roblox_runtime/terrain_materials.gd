@tool
extends RefCounted

## Append-only Bobux storage IDs. Water stays slot 5 for contact/meshing.
## Display tints are authored for this renderer, not colormap lookup keys.
const LIST := [
	{"name":"Grass", "color":Color("#5A9B45")},
	{"name":"Ground", "color":Color("#76563B")},
	{"name":"Rock", "color":Color("#74777C")},
	{"name":"Sand", "color":Color("#D9C58B")},
	{"name":"Snow", "color":Color("#E8EEF2")},
	{"name":"Water", "color":Color(0.18, 0.55, 0.88, 0.72)},
	{"name":"Mud", "color":Color("#574334")},
	{"name":"Concrete", "color":Color("#A6A6A6")},
	{"name":"Asphalt", "color":Color("#575C61")},
	{"name":"Basalt", "color":Color("#383946")},
	{"name":"Brick", "color":Color("#AE5F4B")},
	{"name":"Cobblestone", "color":Color("#89867D")},
	{"name":"CrackedLava", "color":Color("#513E40")},
	{"name":"Glacier", "color":Color("#789FD5")},
	{"name":"Ice", "color":Color("#ACDDEA")},
	{"name":"LeafyGrass", "color":Color("#497A3A")},
	{"name":"Limestone", "color":Color("#CBB098")},
	{"name":"Pavement", "color":Color("#85897E")},
	{"name":"Salt", "color":Color("#D4CFC4")},
	{"name":"Sandstone", "color":Color("#BD8768")},
	{"name":"Slate", "color":Color("#607875")},
	{"name":"WoodPlanks", "color":Color("#AD8158")},
]

# Terrain colormap data format:
# https://create.roblox.com/docs/parts/terrain#heightmaps-and-colormaps
const IMPORT := {
	"Grass": Color("#6A7F3F"),
	"Ground": Color("#665C3B"),
	"Rock": Color("#666C6F"),
	"Sand": Color("#8F7E5F"),
	"Snow": Color("#C3C7DA"),
	"Water": Color("#0C545C"),
	"Mud": Color("#3A2E24"),
	"Concrete": Color("#7F663F"),
	"Asphalt": Color("#737B6B"),
	"Basalt": Color("#1E1E25"),
	"Brick": Color("#8A563E"),
	"Cobblestone": Color("#847B5A"),
	"CrackedLava": Color("#E89C4A"),
	"Glacier": Color("#65B0EA"),
	"Ice": Color("#81C2E0"),
	"LeafyGrass": Color("#73844A"),
	"Limestone": Color("#CEAD94"),
	"Pavement": Color("#94948C"),
	"Salt": Color("#C6BDB5"),
	"Sandstone": Color("#895A47"),
	"Slate": Color("#3F7F6B"),
	"WoodPlanks": Color("#8B6D4F"),
}

# Packed finish weights: brick, plank, hot fissure, glossy ice. Blend with
# vertex tints so geometry and physical contact stay continuous between them.
const FINISH := [
	Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
	Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
	Vector4.ZERO, Vector4.ZERO, Vector4(1,0,0,0), Vector4(0.45,0,0,0),
	Vector4(0,0,1,0), Vector4(0,0,0,0.65), Vector4(0,0,0,1), Vector4.ZERO,
	Vector4.ZERO, Vector4(0.2,0,0,0), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4(0,1,0,0)
]


static func water_values(props: Dictionary) -> Dictionary:
	var hue := Color("#208b98")
	var rgb: Variant = props.get("WaterColor")
	if rgb is Color:
		hue = rgb.clamp()
	elif rgb is Array and rgb.size() >= 3:
		if (rgb[0] is float or rgb[0] is int) and (rgb[1] is float or rgb[1] is int) and (rgb[2] is float or rgb[2] is int):
			var tint := Vector3(float(rgb[0]), float(rgb[1]), float(rgb[2]))
			if tint.is_finite():
				var factor := 255.0 if maxf(tint.x, maxf(tint.y, tint.z)) > 1.0 else 1.0
				hue = Color(tint.x / factor, tint.y / factor, tint.z / factor).clamp()
	return {
		"WaterColor": hue,
		"WaterReflectance": _numeric(props, "WaterReflectance", 0.4, 1),
		"WaterTransparency": _numeric(props, "WaterTransparency", 0.38, 1),
		"WaterWaveSize": _numeric(props, "WaterWaveSize", 0.15, 1),
		"WaterWaveSpeed": _numeric(props, "WaterWaveSpeed", 10, 100),
	}


static func _numeric(props: Dictionary, key: String, fallback: float, maximum: float) -> float:
	var value: Variant = props.get(key, fallback)
	return clampf(float(value), 0.0, maximum) if (value is float or value is int) and is_finite(float(value)) else fallback
