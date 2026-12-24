class_name AvatarTemplateProcessor
extends RefCounted

const OUTPUT_SIZE: int = 1280
const PREVIEW_SIZE: int = 768
const MAX_SOURCE_IMAGE_BYTES: int = 64 * 1024 * 1024
const PixelHeaders := preload("res://addons/roblox_studio/terrain_heightmap.gd")
const StudioImage := preload("res://addons/roblox_studio/studio_image_file.gd")
const Decoder := preload("res://scripts/ui/image_byte_decoder.gd")

const REGION_TORSO_FRONT: Rect2 = Rect2(0.395, 0.151, 0.219, 0.219)
const REGION_RIGHT_LIMB_FRONT: Rect2 = Rect2(0.373, 0.628, 0.109, 0.219)
const REGION_LEFT_LIMB_FRONT: Rect2 = Rect2(0.528, 0.628, 0.109, 0.219)


static func import_template_to_user_storage(source_path: String, template_kind: String, owner_hint: String = "") -> Dictionary:
	var clean_kind := _normalize_kind(template_kind)
	if clean_kind.is_empty():
		return {"ok": false, "error": "Template kind must be shirt or pants."}
	var source_image := _load_source_image(source_path)
	if source_image == null or source_image.is_empty():
		return {"ok": false, "error": "Select a valid still PNG, JPEG or WebP up to 64 MiB and 4096 x 4096."}
	var atlas := _normalize_to_reference_square(source_image)
	var dir := DirAccess.open("user://")
	if dir == null or dir.is_link("avatar_templates") or (not dir.dir_exists("avatar_templates") and dir.make_dir("avatar_templates") != OK) or dir.change_dir("avatar_templates") != OK:
		return {"ok": false, "error": "Cannot open the local clothing folder."}
	var owner_prefix := _sanitize_file_segment(owner_hint).left(80)
	if owner_prefix.is_empty() or not owner_prefix.is_valid_filename():
		owner_prefix = "local"
	# Elapsed milliseconds repeat on every launch. Keep flat numeric names
	# (including older ones) but never reuse an existing atlas OR preview.
	var entropy := Crypto.new().generate_random_bytes(8)
	if entropy.size() != 8:
		return {"ok": false, "error": "Cannot reserve a local clothing file."}
	var stem := _unused_name(dir, clean_kind, owner_prefix, entropy.decode_u64(0) & 0x3fffffffffffffff)
	if stem.is_empty():
		return {"ok": false, "error": "Cannot reserve a local clothing file."}
	var atlas_path := "user://avatar_templates/" + stem + ".png"
	var preview_path := "user://avatar_templates/" + stem + "_preview.png"
	var save_error: Error = atlas.save_png(atlas_path)
	if save_error != OK:
		return {"ok": false, "error": "Could not save normalized template."}
	var preview := make_template_preview_image(atlas, clean_kind)
	var preview_error: Error = preview.save_png(preview_path)
	if preview_error != OK:
		preview_path = atlas_path
	return {
		"ok": true,
		"kind": clean_kind,
		"path": atlas_path,
		"atlas_path": atlas_path,
		"preview_path": preview_path,
		"source_path": source_path,
		"template_version": "bobux_r6_square_v1"
	}


static func make_template_preview_image(atlas: Image, template_kind: String) -> Image:
	var preview := Image.create(PREVIEW_SIZE, PREVIEW_SIZE, false, Image.FORMAT_RGBA8)
	preview.fill(Color(0.94, 0.96, 0.98, 1.0))
	var torso := _extract_region(atlas, REGION_TORSO_FRONT)
	var right_limb := _extract_region(atlas, REGION_RIGHT_LIMB_FRONT)
	var left_limb := _extract_region(atlas, REGION_LEFT_LIMB_FRONT)
	var head_color := Color(0.96, 0.8, 0.2, 1.0)
	var torso_placeholder := Color(0.12, 0.38, 0.72, 1.0)
	var leg_placeholder := Color(0.42, 0.58, 0.18, 1.0)
	_draw_block(preview, _scaled_rect(216, 18, 80, 80), head_color)
	if _normalize_kind(template_kind) == "pants":
		_draw_block(preview, _scaled_rect(156, 112, 200, 180), torso_placeholder)
		_blit_scaled(preview, right_limb, _scaled_rect(166, 306, 88, 194))
		_blit_scaled(preview, left_limb, _scaled_rect(258, 306, 88, 194))
	else:
		_blit_scaled(preview, torso, _scaled_rect(154, 112, 204, 214))
		_blit_scaled(preview, right_limb, _scaled_rect(52, 124, 88, 230))
		_blit_scaled(preview, left_limb, _scaled_rect(372, 124, 88, 230))
		_draw_block(preview, _scaled_rect(176, 340, 78, 150), leg_placeholder)
		_draw_block(preview, _scaled_rect(258, 340, 78, 150), leg_placeholder)
	return preview


static func _scaled_rect(x: int, y: int, width: int, height: int) -> Rect2i:
	var scale := float(PREVIEW_SIZE) / 512.0
	return Rect2i(
		roundi(float(x) * scale),
		roundi(float(y) * scale),
		maxi(1, roundi(float(width) * scale)),
		maxi(1, roundi(float(height) * scale))
	)


static func _normalize_kind(template_kind: String) -> String:
	var clean := template_kind.strip_edges().to_lower()
	if clean in ["shirt", "shirts", "tshirt", "t-shirt", "tee"]:
		return "shirt"
	if clean in ["pants", "pant", "trousers", "legs"]:
		return "pants"
	return ""


# Only pass local paths resolved by CreatorDrafts.clothing_record. Do not
# reopen source_path from a JSON document. The optional digest binds newer
# drafts to the exact atlas while old filesystem-only records still work.
static func read_stored_png(path: String, side: int, expected_sha := "") -> Image:
	if side not in [OUTPUT_SIZE, PREVIEW_SIZE] or path != "user://avatar_templates/".path_join(path.get_file()):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return null
	var length := file.get_length()
	if length < 45 or length > 8 * 1024 * 1024:
		file.close()
		return null
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length or PixelHeaders._png_dimensions(bytes) != Vector2i(side, side):
		return null
	if not expected_sha.is_empty():
		var hash := HashingContext.new()
		if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK or hash.finish().hex_encode() != expected_sha:
			return null
	return _decode_source_image_bytes(bytes, path)


static func _unused_name(dir: DirAccess, kind: String, owner: String, stamp: int) -> String:
	for n in 8:
		var candidate := "%s_%s_%d" % [kind, owner, stamp + n]
		var free_pair := true
		for suffix in [".png", "_preview.png"]:
			var file := candidate + str(suffix)
			if dir.file_exists(file) or dir.is_link(file) or dir.dir_exists(file):
				free_pair = false
				break
		if free_pair: return candidate
	return ""


static func _load_source_image(source_path: String) -> Image:
	var path := source_path.strip_edges()
	if path.is_empty(): return null
	if path.begins_with("res://"):
		if path.get_extension().to_lower() not in StudioImage.EXTENSIONS: return null
		return StudioImage.read(path).get("image")
	# Preserve Android content URIs / extensionless file picker results.
	# Never retry a rejected input using Image.load(path): that bypassed
	# the byte limit and could decode a different file on the second read.
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return null
	var count := file.get_length()
	if count < 24 or count > MAX_SOURCE_IMAGE_BYTES:
		file.close()
		return null
	var bytes := file.get_buffer(count)
	file.close()
	if bytes.size() != count: return null
	return _decode_source_image_bytes(bytes, path)


static func _decode_source_image_bytes(bytes: PackedByteArray, _path: String) -> Image:
	if bytes.size() < 24 or bytes.size() > MAX_SOURCE_IMAGE_BYTES: return null
	var size := Vector2i.ZERO
	var format := Decoder.detect_format(bytes)
	match format:
		"png": size = PixelHeaders._png_dimensions(bytes)
		"jpeg": size = PixelHeaders._jpeg_dimensions(bytes)
		"webp": size = StudioImage._webp_dimensions(bytes)
	if size.x <= 0 or size.y <= 0 or size.x > StudioImage.MAX_SIDE or size.y > StudioImage.MAX_SIDE:
		return null
	var image := Image.new()
	var result := ERR_FILE_UNRECOGNIZED
	match format:
		"png": result = image.load_png_from_buffer(bytes)
		"jpeg": result = image.load_jpg_from_buffer(bytes)
		"webp": result = image.load_webp_from_buffer(bytes)
	return image if result == OK and not image.is_empty() and image.get_size() == size else null


static func _normalize_to_reference_square(source_image: Image) -> Image:
	var normalized := source_image.duplicate()
	normalized.convert(Image.FORMAT_RGBA8)
	if normalized.get_width() != OUTPUT_SIZE or normalized.get_height() != OUTPUT_SIZE:
		normalized.resize(OUTPUT_SIZE, OUTPUT_SIZE, Image.INTERPOLATE_LANCZOS)
	return normalized


static func _extract_region(image: Image, normalized_region: Rect2) -> Image:
	if image == null or image.is_empty():
		return Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var width := image.get_width()
	var height := image.get_height()
	var x := clampi(roundi(normalized_region.position.x * float(width)), 0, width - 1)
	var y := clampi(roundi(normalized_region.position.y * float(height)), 0, height - 1)
	var region_width := clampi(roundi(normalized_region.size.x * float(width)), 1, width - x)
	var region_height := clampi(roundi(normalized_region.size.y * float(height)), 1, height - y)
	return image.get_region(Rect2i(x, y, region_width, region_height))


static func _blit_scaled(target: Image, source: Image, target_rect: Rect2i) -> void:
	if target == null or source == null or source.is_empty():
		return
	var scaled := source.duplicate()
	scaled.convert(Image.FORMAT_RGBA8)
	scaled.resize(maxi(1, target_rect.size.x), maxi(1, target_rect.size.y), Image.INTERPOLATE_LANCZOS)
	target.blit_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), target_rect.position)


static func _draw_block(image: Image, rect: Rect2i, color: Color) -> void:
	for x in range(rect.position.x, rect.position.x + rect.size.x):
		for y in range(rect.position.y, rect.position.y + rect.size.y):
			if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
				image.set_pixel(x, y, color)


static func _sanitize_file_segment(value: String) -> String:
	var clean := value.strip_edges().get_file()
	for bad_char in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " ", "%", "#", "&", "=", "+"]:
		clean = clean.replace(bad_char, "_")
	return clean
