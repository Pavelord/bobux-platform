extends RefCounted
## Experimental V2 indexed reader. Scan byte blocks (never decoded String
## offsets), remember the exact JSON span of each instance, and release the
## block before publishing the archive. Replays use the archive's file mutex.
const BLOCK_BYTES := 1024 * 1024
const MAX_LINE_BYTES := preload("res://addons/rbxl_importer_v2/studio_blob_pool.gd").MAX_LINE_BYTES

var position: int
var _length: int
var _block_bytes: int
var _block := PackedByteArray()
var _base := 0
var _lf := -1
var _cr := -1
var _nul := -1
var _line_size := 0
# Monotone byte positions fit in signed 32 bits: the input is capped at
# 384 MiB. Two packed columns cost 8 bytes per instance before capacity.
var _starts := PackedInt32Array()
var _sizes := PackedInt32Array()


func _init(file: FileAccess, block_bytes: int = BLOCK_BYTES) -> void:
	position = file.get_position()
	_length = file.get_length()
	_block_bytes = clampi(block_bytes, 1, BLOCK_BYTES)


func _fill(file: FileAccess, start: int) -> bool:
	_base = start
	file.seek(start)
	var wanted := mini(_block_bytes, _length - start)
	_block = file.get_buffer(wanted)
	if _block.size() != wanted:
		return false
	_lf = _block.find(10)
	_cr = _block.find(13)
	_nul = _block.find(0)
	return true


func next_line(file: FileAccess) -> String:
	var first := position
	var cursor := first
	while cursor < _length:
		if cursor >= _base + _block.size() and not _fill(file, cursor):
			break
		# FileAccess.get_line accepts LF, CR, CRLF and NUL. Each delimiter
		# cursor advances monotonically; never rescan a block per short line.
		var local := cursor - _base
		if _lf >= 0 and _lf < local:
			_lf = _block.find(10, local)
		if _cr >= 0 and _cr < local:
			_cr = _block.find(13, local)
		if _nul >= 0 and _nul < local:
			_nul = _block.find(0, local)
		var stop := _block.size()
		if _lf >= 0:
			stop = mini(stop, _lf)
		if _cr >= 0:
			stop = mini(stop, _cr)
		if _nul >= 0:
			stop = mini(stop, _nul)
		cursor = _base + stop
		if cursor - first > MAX_LINE_BYTES:
			break
		if stop == _block.size() and cursor < _length:
			continue
		position = cursor
		if stop < _block.size():
			position += 1
			if _block[stop] == 13 and position < _length:
				if stop + 1 < _block.size():
					if _block[stop + 1] == 10:
						position += 1
				else:
					file.seek(position)
					if file.get_8() == 10:
						position += 1
		if position - first > MAX_LINE_BYTES:
			break
		_line_size = cursor - first
		if first >= _base:
			return _block.slice(first - _base, stop).get_string_from_utf8()
		# Cross-block lines can split UTF-8 characters or span a multi-MiB
		# blob. Reread the contiguous span once instead of growing a buffer.
		return _read_span(file, first, _line_size)
	position = _length
	return ""


func remember(offset: int) -> void:
	_starts.append(offset)
	_sizes.append(_line_size)


func finish() -> void:
	_block.clear()


func read_record(file: FileAccess, offset: int) -> String:
	if offset < 0 or offset >= _length:
		return ""
	var index := _starts.bsearch(offset)
	if index >= _starts.size() or _starts[index] != offset:
		return ""
	return _read_span(file, offset, _sizes[index])


static func _read_span(file: FileAccess, offset: int, size: int) -> String:
	file.seek(offset)
	var bytes := file.get_buffer(size)
	return bytes.get_string_from_utf8() if bytes.size() == size else ""
