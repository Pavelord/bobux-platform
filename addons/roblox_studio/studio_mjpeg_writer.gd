extends RefCounted
## Small, seekable, single-stream Motion JPEG AVI (RIFF AVI 1.0).
## Only the 16-byte-per-frame index stays in memory. Publish the .avi after
## writing its final header and index, so a failed take never looks complete.
const HEADER_SIZE := 224
const MAX_SIZE := Vector2i(960, 540)
const MAX_BYTES := 128 * 1024 * 1024
const FPS := 12
const MAX_SECONDS := 120

var path := ""
var frames := 0
var dimensions := Vector2i.ZERO
var _file: FileAccess
var _index := StreamPeerBuffer.new()
var _payload := 0
var _first_us := 0
var _last_us := 0
var _largest := 0

func open(destination: String) -> Error:
	if _file != null or not path.is_empty(): return ERR_ALREADY_IN_USE
	if FileAccess.file_exists(destination) or FileAccess.file_exists(destination + ".part"):
		return ERR_ALREADY_EXISTS
	_file = FileAccess.open(destination + ".part", FileAccess.WRITE)
	if _file == null: return FileAccess.get_open_error()
	path = destination
	var reserved := PackedByteArray()
	reserved.resize(HEADER_SIZE)
	if not _file.store_buffer(reserved):
		discard()
		return ERR_FILE_CANT_WRITE
	return OK

static func _fit(source: Vector2i, limit: Vector2i) -> Vector2i:
	var ratio := minf(1.0, minf(float(limit.x) / source.x, float(limit.y) / source.y))
	return Vector2i(maxi(2, roundi(source.x * ratio * 0.5) * 2), maxi(2, roundi(source.y * ratio * 0.5) * 2))

func append(frame: Image, timestamp_us: int) -> Error:
	if _file == null or frame == null or frame.is_empty(): return ERR_INVALID_DATA
	if dimensions == Vector2i.ZERO: dimensions = _fit(frame.get_size(), MAX_SIZE)
	var size := _fit(frame.get_size(), dimensions)
	if frame.get_size() != size: frame.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	# Docks can change the viewport aspect mid-take. Never stretch a frame.
	if size != dimensions:
		var padded := Image.create_empty(dimensions.x, dimensions.y, false, frame.get_format())
		padded.fill(Color.BLACK)
		padded.blit_rect(frame, Rect2i(Vector2i.ZERO, size), (dimensions - size) / 2)
		frame = padded
	var jpeg := frame.save_jpg_to_buffer(0.82)
	if jpeg.is_empty(): return ERR_CANT_CREATE
	var length := jpeg.size()
	var padded_length := length + (length & 1)
	if HEADER_SIZE + _payload + 8 + padded_length + 8 + (frames + 1) * 16 > MAX_BYTES:
		return ERR_FILE_EOF
	if not _file.store_buffer("00dc".to_ascii_buffer()) or not _file.store_32(length) or not _file.store_buffer(jpeg):
		return ERR_FILE_CANT_WRITE
	if (length & 1) and not _file.store_8(0): return ERR_FILE_CANT_WRITE
	_index.put_data("00dc".to_ascii_buffer())
	_index.put_u32(0x10) # AVIIF_KEYFRAME
	_index.put_u32(4 + _payload) # Offset relative to the 'movi' FOURCC.
	_index.put_u32(length)
	_payload += 8 + padded_length
	_largest = maxi(length, _largest)
	if frames == 0: _first_us = timestamp_us
	_last_us = timestamp_us
	frames += 1
	return OK

static func _words(buffer: StreamPeerBuffer, values: Array) -> void:
	for value in values: buffer.put_u32(value)

func _header() -> PackedByteArray:
	var data := StreamPeerBuffer.new()
	# Follow elapsed time on slower machines rather than speeding up playback.
	var period := maxi(1, roundi(float(_last_us - _first_us) / (frames - 1)))
	var width := dimensions.x
	var height := dimensions.y
	data.put_data("RIFF".to_ascii_buffer())
	data.put_u32(HEADER_SIZE + _payload + _index.get_size())
	data.put_data("AVI LIST".to_ascii_buffer())
	data.put_u32(192)
	data.put_data("hdrlavih".to_ascii_buffer())
	_words(data, [56, period, ceili(_largest * 1000000.0 / period), 0, 0x10, frames, 0, 1, _largest, width, height, 0, 0, 0, 0])
	data.put_data("LIST".to_ascii_buffer())
	data.put_u32(116)
	data.put_data("strlstrh".to_ascii_buffer())
	data.put_u32(56)
	data.put_data("vidsMJPG".to_ascii_buffer())
	_words(data, [0, 0, 0, period, 1000000, 0, frames, _largest, 0xffffffff, 0, 0])
	data.put_u16(width)
	data.put_u16(height)
	data.put_data("strf".to_ascii_buffer())
	_words(data, [40, 40, width, height])
	data.put_u16(1)
	data.put_u16(24)
	data.put_data("MJPG".to_ascii_buffer())
	_words(data, [width * height * 3, 0, 0, 0, 0])
	data.put_data("LIST".to_ascii_buffer())
	data.put_u32(4 + _payload)
	data.put_data("movi".to_ascii_buffer())
	return data.data_array

func finish() -> Error:
	if _file == null: return ERR_UNCONFIGURED
	if frames < 2:
		discard()
		return ERR_SKIP
	var header := _header()
	var valid := header.size() == HEADER_SIZE and _file.store_buffer("idx1".to_ascii_buffer()) and _file.store_32(_index.get_size()) and _file.store_buffer(_index.data_array)
	if valid:
		_file.seek(0)
		valid = _file.store_buffer(header)
		_file.flush()
		valid = valid and _file.get_error() == OK and _file.get_length() == HEADER_SIZE + _payload + 8 + _index.get_size()
	if not valid:
		discard()
		return ERR_FILE_CANT_WRITE
	_file.close()
	_file = null
	var error := ERR_ALREADY_EXISTS
	if not FileAccess.file_exists(path):
		error = DirAccess.rename_absolute(path + ".part", path)
	if error != OK: DirAccess.remove_absolute(path + ".part")
	return error

func discard() -> void:
	if _file == null: return
	_file.close()
	_file = null
	DirAccess.remove_absolute(path + ".part")
