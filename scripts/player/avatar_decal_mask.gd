extends RefCounted
## Pixel operations on the transient image used for a face or badge. The caller
## converts to RGBA8 and bounds the largest dimension before entering here.
const VISIBLE_ALPHA := 13 # > 0.05 * 255
const LIGHT := 225 # > 0.88 * 255

static func remove_edge_background(image: Image) -> void:
	var width := image.get_width()
	var height := image.get_height()
	if width < 1 or height < 1:
		return
	var pixels := image.get_data()
	var stride := width + 2
	# A dark one-cell border makes the span scan safe even for a 1-pixel image.
	var eligible := PackedByteArray()
	eligible.resize(stride * (height + 2))
	var queue := PackedInt32Array()
	for y in height:
		var row := (y + 1) * stride + 1
		var offset := 4 * y * width
		for x in width:
			if pixels[offset + 3] < VISIBLE_ALPHA or (
				pixels[offset] >= LIGHT and pixels[offset + 1] >= LIGHT and pixels[offset + 2] >= LIGHT
			):
				eligible[row + x] = 1
			offset += 4
		if eligible[row]: queue.append(row)
		if eligible[row + width - 1]: queue.append(row + width - 1)
	for x in range(1, width + 1):
		if eligible[stride + x]: queue.append(stride + x)
		if eligible[stride * height + x]: queue.append(stride * height + x)
	if queue.is_empty():
		return

	# Keep 4-connectivity, including low-alpha bridges. Queue one seed per
	# contiguous neighboring run instead of calling four functions per pixel.
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		if eligible[cell] == 0:
			continue
		while eligible[cell - 1]:
			cell -= 1
		var row_index := floori(float(cell) / stride) - 1
		var alpha := (row_index * width + (cell % stride) - 1) * 4 + 3
		var previous_up := false
		var previous_down := false
		while eligible[cell]:
			eligible[cell] = 0
			pixels[alpha] = 0
			var up := eligible[cell - stride] != 0
			var down := eligible[cell + stride] != 0
			if up and not previous_up: queue.append(cell - stride)
			if down and not previous_down: queue.append(cell + stride)
			previous_up = up
			previous_down = down
			cell += 1
			alpha += 4
	image.set_data(width, height, image.has_mipmaps(), Image.FORMAT_RGBA8, pixels)

static func crop_visible(image: Image) -> Image:
	var width := image.get_width()
	var height := image.get_height()
	var pixels := image.get_data()
	var min_x := width
	var min_y := height
	var max_x := -1
	var max_y := -1
	for y in height:
		var start := 4 * y * width + 3
		var left := 0
		while left < width and pixels[start + 4 * left] < VISIBLE_ALPHA:
			left += 1
		if left == width:
			continue
		var right := width - 1
		while right > left and pixels[start + 4 * right] < VISIBLE_ALPHA:
			right -= 1
		min_x = mini(min_x, left)
		max_x = maxi(max_x, right)
		min_y = mini(min_y, y)
		max_y = y
	if max_x < min_x or max_y < min_y:
		return image
	var padding: int = 6
	var visible_width: int = max_x - min_x + 1
	var visible_height: int = max_y - min_y + 1
	var square_size: int = maxi(visible_width, visible_height) + padding * 2
	square_size = mini(square_size, mini(width, height))
	if square_size <= 0:
		return image
	var center_x: float = float(min_x + max_x) * 0.5
	var center_y: float = float(min_y + max_y) * 0.5
	var crop_x: int = clampi(roundi(center_x - float(square_size) * 0.5), 0, maxi(0, width - square_size))
	var crop_y: int = clampi(roundi(center_y - float(square_size) * 0.5), 0, maxi(0, height - square_size))
	return image.get_region(Rect2i(crop_x, crop_y, square_size, square_size))
