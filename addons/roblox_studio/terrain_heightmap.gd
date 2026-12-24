@tool
extends RefCounted

# Creator Hub, /docs/parts/terrain#heightmaps-and-colormaps. These keys are
# import values, not the colors used to render the existing Bobux materials.
const KEYS := preload("res://addons/roblox_runtime/terrain_materials.gd").IMPORT
const MAX_SIDE := 4096
const MAX_BYTES := 32 * 1024 * 1024


static func read_file(path: String) -> Dictionary:
	var kind := path.get_extension().to_lower()
	if kind not in ["jpg", "jpeg", "png"]:
		return {"error": "Choose a PNG or JPEG image."}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Cannot read the selected file."}
	var length := file.get_length()
	if length < 24 or length > MAX_BYTES:
		return {"error": "Invalid image or larger than 32 MiB."}
	var data := file.get_buffer(length)
	file.close()
	if data.size() != length:
		return {"error": "Could not read the entire file."}
	# Reject oversized source images before allocating a decoded pixel buffer.
	var dimensions := _png_dimensions(data) if kind == "png" else _jpeg_dimensions(data)
	if dimensions.x <= 0 or dimensions.y <= 0:
		return {"error": "Invalid image header."}
	if dimensions.x > MAX_SIDE or dimensions.y > MAX_SIDE:
		return {"error": "Maximum image size: 4096 × 4096."}
	var img := Image.new()
	var result := img.load_png_from_buffer(data) if kind == "png" else img.load_jpg_from_buffer(data)
	if result != OK or img.is_empty() or img.get_size() != dimensions:
		return {"error": "The selected image could not be decoded."}
	return {"image": img}


static func _png_dimensions(data: PackedByteArray) -> Vector2i:
	if data.slice(0, 16).hex_encode() != "89504e470d0a1a0a0000000d49484452":
		return Vector2i.ZERO
	if _be16(data, 16) != 0 or _be16(data, 20) != 0:
		return Vector2i(MAX_SIDE + 1, MAX_SIDE + 1)
	return Vector2i(_be16(data, 18), _be16(data, 22))


static func _be16(data: PackedByteArray, pos: int) -> int:
	return (data[pos] << 8) | data[pos + 1]


static func _jpeg_dimensions(data: PackedByteArray) -> Vector2i:
	if _be16(data, 0) != 0xffd8:
		return Vector2i.ZERO
	var i := 2
	while i + 4 < data.size() and data[i] == 0xff:
		while i < data.size() and data[i] == 0xff:
			i += 1
		if i + 2 >= data.size():
			break
		var marker := data[i]
		var length := _be16(data, i + 1)
		if length < 2 or i + 1 + length > data.size() or marker in [0xda, 0xd9]:
			break
		if marker in [0xc0, 0xc1, 0xc2]:
			if length < 8:
				break
			return Vector2i(_be16(data, i + 6), _be16(data, i + 4))
		i += 1 + length
	return Vector2i.ZERO


static func _sample(image: Image, x: int, z: int, extent: Vector3i) -> Color:
	# Pixel centers; never blur a hard edge into a different material.
	var u := floori((float(x) + 0.5) * image.get_width() / extent.x)
	var v := floori((float(z) + 0.5) * image.get_height() / extent.z)
	return image.get_pixel(u, v)


static func _nearest_material(color: Color, materials: Array, fallback: int) -> int:
	if color.a == 0.0:
		return fallback
	var best := INF
	var index := fallback
	var rgb := Vector3(color.r, color.g, color.b)
	for i in range(materials.size()):
		var key := str(materials[i].name)
		if not KEYS.has(key):
			continue
		var ref: Color = KEYS[key]
		var d := rgb.distance_squared_to(Vector3(ref.r, ref.g, ref.b))
		if d < best:
			index = i
			best = d
	return index


# The selected box is the *entire* destination. Bottom row is -Y, source
# image's top left is min X, min Z. Store all layers, not a hollow shell.
static func rasterize(heights: Image, colors: Image, extent: Vector3i, materials: Array, fallback: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(extent.x * extent.y * extent.z)
	out.fill(-1)
	var i := 0
	for x in range(extent.x):
		for z in range(extent.z):
			var pixel := _sample(heights, x, z, extent)
			var luminance := 0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b
			var height := clampi(roundi(luminance * pixel.a * extent.y), 0, extent.y)
			var item := fallback
			if colors != null and height > 0:
				item = _nearest_material(_sample(colors, x, z, extent), materials, fallback)
			for y in range(height):
				out[i + y] = item
			i += extent.y
	return out
