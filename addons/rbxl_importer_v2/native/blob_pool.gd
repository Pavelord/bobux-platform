@tool
extends RefCounted

## Optional wire extension for local experiments. Only direct binary markers
## made by the decoder are pooled. Neither the class defaults nor their nested
## dictionaries are modified, and the original decoded value is never mutated.
const SCHEMA := "bobux.rbxl_rows.v2"
const CODEC := "base64-pool-v1"
const MAX_LINE_BYTES := 32 * 1024 * 1024
const MIN_BLOB_BYTES := 1024
const MAX_BLOB_BYTES := 8 * 1024 * 1024
const MAX_POOL_BYTES := 64 * 1024 * 1024
const MAX_POOL_SIZE := 65536
const MAX_REFERENCES := 500000
const MAX_EXPANDED_BYTES := 2 * 1024 * 1024 * 1024

var pending := []
var error := ""
var _indices := {}
var _pooled_bytes := 0
var _links := 0
var _expanded := 0

func collect(properties: Dictionary) -> Dictionary:
	var bindings := {}
	for key in properties:
		var marker: Variant = properties[key]
		if not marker is Dictionary or marker.size() != 3 or not marker.has("__bobux_binary_base64"):
			continue
		if marker.get("encoding") != "base64" or not marker.get("byte_length") is int or not marker["__bobux_binary_base64"] is String:
			continue
		var bytes: int = marker["byte_length"]
		if bytes < MIN_BLOB_BYTES or bytes > MAX_BLOB_BYTES:
			continue
		var encoded: String = marker["__bobux_binary_base64"]
		@warning_ignore("integer_division")
		var expected := encoded.length() / 4 * 3 - int(encoded.ends_with("=")) - int(encoded.ends_with("=="))
		if encoded.length() % 4 != 0 or bytes != expected:
			error = "inconsistent binary descriptor length"
			return {}
		var index: int = _indices.get(encoded, -1)
		if index < 0:
			if _indices.size() >= MAX_POOL_SIZE or bytes > MAX_POOL_BYTES - _pooled_bytes:
				continue
			var raw := Marshalls.base64_to_raw(encoded)
			if raw.size() != bytes or Marshalls.raw_to_base64(raw) != encoded:
				error = "invalid binary descriptor"
				return {}
			index = _indices.size()
			_indices[encoded] = index
			_pooled_bytes += bytes
			pending.append(["blob", index, marker])
		if _links >= MAX_REFERENCES or bytes > MAX_EXPANDED_BYTES - _expanded:
			error = "built-in V2 shared binary expansion budget exceeded"
			return {}
		_links += 1
		_expanded += bytes
		bindings[key] = index
	return bindings
