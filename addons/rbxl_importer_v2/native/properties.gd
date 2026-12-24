@tool
extends "res://addons/rbxl_importer_v2/native/chunk.gd"

## PROP wire columns -> converter v2 property values. This parser deliberately
## keeps serialized names: Roblox reflection types alone cannot reconstruct the
## original field when both its old and new names exist in a file.
const MAX_SAFE_INT := 9007199254740991

func _init(bytes: PackedByteArray) -> void:
	super(bytes)

static func exact_int(x: int, unsigned: bool = false) -> Variant:
	if unsigned and x < 0:
		# Godot ints are signed. Emit the decimal unsigned value without
		# introducing a float intermediate or overflowing INT64_MAX.
		var half := (x >> 1) & 0x7fffffffffffffff
		@warning_ignore("integer_division")
		var decimal := str(half / 5) + str((half % 5) * 2 + (x & 1))
		return {"__bobux_int64": decimal}
	if x < -MAX_SAFE_INT or x > MAX_SAFE_INT:
		return {"__bobux_int64": str(x)}
	return x

func read_values(kind: int, n: int, shared: Array) -> Array:
	var result := []
	match kind:
		0x03, 0x0b, 0x12, 0x13:
			return integers(n, kind == 3 or kind == 0x13, kind == 0x13)
		0x04:
			return floats(n)
		0x06, 0x07, 0x0c, 0x0d, 0x0e, 0x11, 0x18:
			return _coordinates(kind, n)
		0x10, 0x1e:
			return _frames(n, kind == 0x1e)
		0x1a:
			var start := take(n * 3)
			if start >= 0:
				result.resize(n)
				for i in n:
					var j := start + i
					result[i] = [data[j] / 255.0, data[j + n] / 255.0, data[j + 2 * n] / 255.0]
			return result
		0x1b, 0x1f, 0x21:
			return _wide_integers(kind, n)
		0x1c:
			result = integers(n)
			for i in result.size():
				var index: int = result[i]
				if index >= shared.size():
					fail("missing shared string %d" % index)
					return []
				result[i] = shared[index]
			return result
		0x22:
			return _contents(n)
		0x01, 0x02, 0x05, 0x08, 0x09, 0x0a, 0x14, 0x15, 0x16, 0x17, 0x19, 0x1d, 0x20, 0x23:
			result.resize(n)
			for i in n:
				match kind:
					0x01:
						result[i] = string_value(blob())
					0x1d:
						# Bytecode is opaque, including printable byte sequences.
						result[i] = binary(blob())
					0x02:
						result[i] = u8() != 0
					0x05:
						result[i] = f64()
					0x08:
						result[i] = {"origin": vec3(), "direction": vec3()}
					0x09, 0x0a:
						result[i] = u8()
					0x14:
						var p := take(6)
						if p >= 0:
							result[i] = [data.decode_s16(p), data.decode_s16(p + 2), data.decode_s16(p + 4)]
					0x15, 0x16:
						result[i] = _sequence(kind == 0x16)
					0x17:
						result[i] = [f32(), f32()]
					0x19:
						result[i] = _physical()
					0x20:
						result[i] = {"family": text(), "weight": u16(), "style": u8(), "cachedFaceId": text()}
					0x23:
						result[i] = _asset_map()
				if not error.is_empty():
					return []
		_:
			fail("unsupported property type 0x%02X" % kind)
	return result

func _coordinates(kind: int, n: int) -> Array:
	var a := floats(n)
	var b := integers(n, true) if kind == 6 else floats(n)
	var c := []
	var d := []
	if kind == 7:
		c = integers(n, true)
		d = integers(n, true)
	elif kind != 6 and kind != 0x0d:
		c = floats(n)
		if kind == 0x11 or kind == 0x18:
			d = floats(n)
	if not error.is_empty():
		return []
	for i in n:
		match kind:
			0x06:
				a[i] = {"scale": a[i], "offset": b[i]}
			0x07:
				a[i] = {"x": {"scale": a[i], "offset": c[i]}, "y": {"scale": b[i], "offset": d[i]}}
			0x0c, 0x0e:
				a[i] = [a[i], b[i], c[i]]
			0x0d:
				a[i] = [a[i], b[i]]
			0x11:
				a[i] = [a[i], b[i], c[i], d[i]]
			0x18:
				a[i] = {"min": [a[i], b[i]], "max": [c[i], d[i]]}
	return a

func _frames(n: int, optional: bool) -> Array:
	if optional and u8() != 0x10:
		fail("missing OptionalCFrame coordinate marker")
		return []
	var result := []
	result.resize(n)
	var basic := {}
	for i in n:
		if pos >= data.size():
			fail("missing rotation")
			return []
		var code := data[pos]
		if code != 0 and basic.has(code):
			pos += 1
			result[i] = basic[code]
		else:
			result[i] = rotation()
			if not error.is_empty():
				return []
			if code != 0:
				basic[code] = result[i]
	var x := floats(n)
	var y := floats(n)
	var z := floats(n)
	if optional and u8() != 2:
		fail("missing OptionalCFrame presence marker")
	if not error.is_empty():
		return []
	for i in n:
		var frame := {"position": [x[i], y[i], z[i]], "rotation": result[i]}
		result[i] = {"present": u8() != 0, "cframe": frame} if optional else frame
	return result

func _wide_integers(kind: int, n: int) -> Array:
	var indices := []
	var epochs := []
	if kind == 0x1f:
		indices = integers(n)
		epochs = integers(n)
	var hi := integers(n)
	var lo := integers(n)
	if not error.is_empty():
		return []
	for i in n:
		var h: int = hi[i]
		var l: int = lo[i]
		if kind == 0x1f:
			# Unsigned rotate-right-one, not ZigZag. Keep the exact hex form.
			var rh := (h >> 1) | ((l & 1) << 31)
			var rl := (l >> 1) | ((h & 1) << 31)
			hi[i] = {
				"epoch": epochs[i], "index": indices[i], "random": exact_int((rh << 32) | rl),
				"hex": "%08x%08x%08x%08x" % [rh, rl, epochs[i], indices[i]],
			}
		else:
			hi[i] = exact_int(((h << 31) | (l >> 1)) ^ -(l & 1), kind == 0x21)
	return hi

func _sequence(color: bool) -> Array:
	var points := []
	for i in count(20 if color else 12):
		if color:
			points.append({"time": f32(), "color": vec3(), "envelope": f32()})
		else:
			points.append({"time": f32(), "value": f32(), "envelope": f32()})
	return points

func _physical() -> Dictionary:
	var flags := u8()
	if (flags & 1) == 0:
		return {"custom": false}
	var result := {"custom": true}
	for key in ["density", "friction", "elasticity", "frictionWeight", "elasticityWeight"]:
		result[key] = f32()
	result["acousticAbsorption"] = f32() if flags & 2 else 1.0
	return result

func _contents(n: int) -> Array:
	var sources := integers(n, true)
	var uris := []
	for i in count(4, n):
		uris.append(text())
		if not error.is_empty():
			return []
	var objects := integers(count(4, n), true, true)
	var external := count(4, n)
	if external:
		# External object refs are a clipboard-only format, not a local ID.
		fail("external Content references cannot be resolved in a place")
	if not error.is_empty():
		return []
	var u := 0
	var o := 0
	for i in n:
		if sources[i] == 0:
			sources[i] = ""
		elif sources[i] == 1 and u < uris.size():
			sources[i] = uris[u]
			u += 1
		elif sources[i] == 2 and o < objects.size():
			sources[i] = {"source": 2, "ref": objects[o]}
			o += 1
		else:
			fail("invalid Content source or mismatched count")
			return []
	if u != uris.size() or o != objects.size():
		fail("unused Content payload")
	return sources

func _asset_map() -> Dictionary:
	var flags := u8()
	if flags & ~3:
		fail("unsupported AssetContentMap flags")
	var bundle := text() if flags & 1 else ""
	var entries := {}
	if flags & 2:
		var p := take(8)
		if p < 0:
			return {}
		var size := data.decode_s64(p)
		if size < 0 or size > 100000 or size * 8 > data.size() - pos:
			fail("invalid AssetContentMap count")
			return {}
		for i in size:
			var key := text()
			var bytes := blob()
			if not error.is_empty():
				return {}
			if not entries.has(key):
				entries[key] = binary(bytes)
	return {"flags": flags, "bundleAssetId": bundle, "entries": entries}
