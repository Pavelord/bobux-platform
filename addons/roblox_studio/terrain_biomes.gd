@tool
extends RefCounted
## Seeded Bobux climate generator. Output is just Region.snapshot's X,Z,Y
## cell array: no objects, scripts, imported maps or outside cells are edited.
## Noise is sampled in world coordinates, never normalized to selection width,
## so equal-height selections at the same Y can be tiled without a seam.
const Region := preload("res://addons/roblox_studio/terrain_region.gd")
const Palette := preload("res://addons/roblox_runtime/terrain_materials.gd")
const BIOMES := ["Arctic", "Dunes", "Canyons", "Lavascape", "Water", "Mountains", "Hills", "Plains", "Marsh"]
const DEFAULT := ["Mountains", "Hills", "Plains"]
const SEA := 0.44
# Append-only material IDs in terrain_materials.gd, not Enum.Material values.
const GRASS := 0
const GROUND := 1
const ROCK := 2
const SAND := 3
const SNOW := 4
const WATER := 5
const MUD := 6
const BASALT := 9
const LAVA := 12
const GLACIER := 13
const ICE := 14
const LEAF := 15
const SANDSTONE := 19
const SLATE := 20


static func _noise(seed_value: int, frequency: float, layers: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_value & 0x7fffffff
	noise.frequency = frequency
	noise.fractal_octaves = layers
	return noise


# A climate returns a normalized land height. Material strata remain discrete:
# surface nets blend the actual adjoining colors along the boundary.
static func _height(biome: String, point: Vector2, low: float, rough: float, spine: float) -> float:
	var ridge := 1.0 - minf(1.0,absf(spine)*1.6)
	match biome:
		"Arctic":
			return 0.53 + low * 0.38 + rough * 0.15 + ridge * 0.09
		"Dunes":
			var drift := 0.5 + 0.5 * sin(point.x * 0.53 + point.y * 0.21 + low*3.0)
			return 0.31 + drift*drift*0.20 + low*0.13 + rough*0.055
		"Canyons":
			var shelf := smoothstep(0.06,0.28,absf(spine + low*0.12))
			var rock := 0.21 + shelf * (0.47 + low * 0.21) + 0.04*rough
			return lerpf(rock, floorf(rock*9.0)/9.0, 0.55)
		"Lavascape":
			return 0.32 + smoothstep(0.075,0.38,absf(spine))*0.27 + 0.14*low + 0.14*rough
		"Water":
			return 0.21 + 0.17*low + 0.06*rough
		"Mountains":
			return 0.46 + low*0.41 + 0.32*ridge*ridge + rough*0.15
		"Hills":
			return 0.54 + low*0.38 + 0.07*rough
		"Plains":
			return 0.48 + 0.11*low + 0.026*rough
		"Marsh":
			return SEA + 0.19*low + 0.075*rough
	return SEA


# x: surface; y: shallow bed; z: parent rock. Preserve both a sediment layer
# on exposed beaches and a continuous base beneath carved cave systems.
static func _profile(biome: String, h: float, wet: bool, fine: float, spine: float) -> Vector3i:
	if wet and h < SEA + 0.048:
		if biome == "Marsh": return Vector3i(MUD,GROUND,ROCK)
		if biome == "Arctic": return Vector3i(ICE,GLACIER,ROCK)
		return Vector3i(SAND,SAND,SANDSTONE)
	match biome:
		"Arctic": return Vector3i(SNOW if h > 0.48 else ICE, GLACIER, SLATE)
		"Dunes": return Vector3i(SAND, SAND, SANDSTONE)
		"Canyons": return Vector3i(SAND if h <= 0.27 else SANDSTONE, SANDSTONE, ROCK)
		"Lavascape": return Vector3i(LAVA if absf(spine) < 0.11 else BASALT, BASALT, ROCK)
		"Water": return Vector3i(SAND, SAND, SANDSTONE)
		"Mountains": return Vector3i(SNOW if h > 0.76 else (ROCK if h > 0.53 else GRASS), ROCK, SLATE)
		"Marsh": return Vector3i(LEAF if h > SEA else MUD, MUD, GROUND)
	return Vector3i(LEAF if fine > 0.32 else GRASS, GROUND, ROCK)


static func generate(origin: Vector3i, extent: Vector3i, options: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for axis in 3:
		if extent[axis] < 1 or extent[axis] > Region.LIMIT[axis] or absi(origin[axis]) > Region.CENTER_LIMIT + Region.LIMIT[axis]:
			return out
	var requested: Array = options.get("biomes", [])
	var names: Array[String] = []
	var climates: Array[FastNoiseLite] = []
	var seed_value := clampi(int(options.get("seed",1)),0,2147483647)
	var spread := float(options.get("biome_size",100.0))
	var blending := float(options.get("blending",0.25))
	var step := float(options.get("cell_studs",4.0))
	if not is_finite(spread) or not is_finite(blending) or not is_finite(step) or step <= 0.0:
		return out
	var freq := 1.0 / clampf(spread / step, 3.0, 2048.0)
	blending = clampf(blending,0.0,1.0)
	for i in BIOMES.size():
		if requested.has(BIOMES[i]):
			names.append(BIOMES[i])
			climates.append(_noise(seed_value + 307*i, freq, 2))
	if names.is_empty():
		return out
	var wet := names.has("Water") or names.has("Marsh")
	var sea := clampi(roundi(SEA*extent.y),1,extent.y) if wet else 0
	var hollow := bool(options.get("caves",false))
	var macro := _noise(seed_value+401, 0.055, 3)
	var detail := _noise(seed_value+809, 0.17, 2)
	var ridges := _noise(seed_value+1613, 0.047, 2)
	var tunnel := _noise(seed_value+3229, 0.103, 2)
	var cavern := _noise(seed_value+6457, 0.064, 2)
	var samples := PackedFloat32Array()
	samples.resize(names.size())
	out.resize(extent.x * extent.z * extent.y)
	out.fill(-1)
	for x in extent.x:
		for z in extent.z:
			var point := Vector2(float(x+origin.x)+0.5,float(z+origin.z)+0.5)
			var low := macro.get_noise_2dv(point)
			var fine := detail.get_noise_2dv(point)
			var spine := ridges.get_noise_2dv(point + Vector2(low,fine)*2.0)
			var best := 0
			for i in names.size():
				samples[i] = climates[i].get_noise_2dv(point)
				if samples[i] > samples[best]: best = i
			var weight := 0.0
			var height := 0.0
			for i in names.size():
				var amount := 1.0
				if i != best:
					var distance := samples[best] - samples[i]
					if distance >= blending: continue
					amount = 1.0 - smoothstep(0,blending,distance)
				height += amount * _height(names[i],point,low,fine,spine)
				weight += amount
			height = clampf(height / weight,0.06,0.98)
			var depth := clampi(roundi(extent.y * height),1,extent.y)
			var layers := _profile(names[best],height,wet,fine,spine)
			var base := (x*extent.z + z)*extent.y
			for y in depth:
				if hollow and y > 0 and y < depth - 1:
					var world_y := float(y + origin.y) * 1.38
					if absf(tunnel.get_noise_3d(point.x, world_y, point.y)) < 0.12 \
							and absf(cavern.get_noise_3d(point.x, world_y, point.y)) < 0.22:
						continue
				out[base+y] = layers[mini(2,depth-1-y)]
			for y in range(depth,sea):
				out[base+y] = WATER
	return out


static func thumbnail(data: PackedInt32Array, size: Vector3i) -> Image:
	var image := Image.create_empty(size.x,size.z,false,Image.FORMAT_RGBA8)
	for z in size.z:
		var previous := 0
		for x in size.x:
			var at := (x*size.z + z)*size.y
			for y in range(size.y-1,-1,-1):
				var id := data[at+y]
				if id < 0: continue
				var light := 0.76 + 0.31 * float(y+1)/size.y
				if x > 0: light += clampf(float(y-previous)*0.1,-0.21,0.21)
				var base: Color = Palette.LIST[id].color
				if id == LAVA: base = Color("#EF6732")
				var ink := (base * light).clamp()
				ink.a = 1.0
				image.set_pixel(x,z,ink)
				previous = y
				break
	return image
