@tool
class_name RbxlConverterBridgeV2
extends RefCounted

## V2 binary and XML files have an offline, in-process path that requires no
## interpreter. Desktop auto mode retains the existing Python conversion for
## optional asset prefetch and compatibility with legacy files.

const _CONVERTER_PATH := "res://addons/rbxl_importer_v2/rbxl_converter_v2.py"
const _RUNTIME_CONVERTER_PATH := "user://rbxl_runtime_v2/rbxl_converter_v2.py"
const _MIN_CONVERTER_BYTES := 32 * 1024
const _Cache := preload("res://addons/rbxl_importer_v2/studio_cache.gd")
const _Binary := preload("res://addons/rbxl_importer_v2/native/binary.gd")
const _Xml := preload("res://addons/rbxl_importer_v2/native/xml.gd")
const _BUILTIN_REVISION := "v2-binary-3-xml-2"
const _INLINE_ROWS_TOO_LARGE := 73 # rbxl_converter_v2.py: _InlineRowsTooLarge only

static var _materialize_mutex := Mutex.new()

const _PythonCandidates := [
	"python",
	"python3",
	"py",
]

## Populated with the stderr / OS error message of the last failed call.
var last_error: String = ""
var last_backend := ""
var last_inline_limit := false
## Set only by Studio's local indexed pipeline. Empty preserves ordinary CLI
## rows/JSON; both normal and shared local modes use bounded atomic output.
var local_row_mode := ""
## A size-only retry already tried to fetch assets. Never retry network work.
var skip_asset_fetch := false
var _prepared_converter_path: String = ""


static func _prefetch_enabled() -> bool:
	return false

static func _binary_backend() -> String:
	return "builtin"

static func can_convert_locally(source_path: String) -> bool:
	var mode := _binary_backend()
	return mode == "builtin" or (mode == "auto" and (_Binary.supports(source_path) or _Xml.supports(source_path)))


## Compiled GDScript resources cannot reliably be hashed via their .gd path in
## a PCK. Bump _BUILTIN_REVISION when the in-process wire contract changes.
static func cache_fingerprint(_source_path: String) -> String:
	var py_hash := FileAccess.get_sha256(_CONVERTER_PATH) if FileAccess.file_exists(_CONVERTER_PATH) else ""
	var tokens := PackedStringArray([_BUILTIN_REVISION, py_hash, _binary_backend(), str(_prefetch_enabled()),
			str(OS.has_feature("mobile")), str(ProjectSettings.get_setting("bobux/rbxl/python_path", ""))])
	# In an editable checkout, catch parser changes even before a release bump.
	if OS.has_feature("editor"):
		for unit in ["attributes", "binary", "chunk", "properties", "writer", "xml", "xml_values"]:
			var path := "res://addons/rbxl_importer_v2/native/%s.gd" % unit
			if FileAccess.file_exists(path):
				tokens.append(FileAccess.get_sha256(path))
	return "|".join(tokens).sha256_text()


## Convert `source_path` (.rbxl or .rbxlx) into an intermediate JSON at
## `output_path`. Returns OK on success, an Error constant otherwise, and fills
## `last_error` with details on failure.
func convert_file(source_path: String, output_path: String, studio_rows: bool = false, progress_path: String = "") -> Error:
	last_error = ""
	last_backend = ""
	last_inline_limit = false
	var mode := _binary_backend()
	var target_path := _globalize_if_needed(output_path)
	if mode == "builtin" or OS.has_feature("mobile"):
		return _convert_builtin(source_path, target_path, studio_rows, progress_path)
	var input_path := _globalize_if_needed(source_path)
	var allow_builtin := mode == "auto" and can_convert_locally(source_path)
	if not FileAccess.file_exists(input_path):
		if allow_builtin:
			return _convert_builtin(source_path, target_path, studio_rows, progress_path)
		last_error = "input not found: %s" % input_path
		return ERR_FILE_NOT_FOUND

	var prepare_error := prepare_converter()
	if prepare_error != OK:
		if allow_builtin:
			return _convert_builtin(source_path, target_path, studio_rows, progress_path)
		return prepare_error
	var py_script := _prepared_converter_path
	var py_exec := _find_python()
	if py_exec.is_empty():
		if allow_builtin:
			return _convert_builtin(source_path, target_path, studio_rows, progress_path)
		last_error = "no Python interpreter found on PATH (tried: %s). Install Python 3. The optional zstandard package is only needed for zstd-compressed RBXL chunks." % ", ".join(_PythonCandidates)
		return ERR_CANT_OPEN

	last_backend = "python_v2"
	var args := PackedStringArray([py_script, input_path, target_path])
	if not skip_asset_fetch and _prefetch_enabled():
		var asset_cache_dir := _Cache.assets()
		if not asset_cache_dir.is_empty():
			args.append_array(["--asset-cache-dir", asset_cache_dir, "--fetch-gui-assets"])
	if studio_rows:
		match local_row_mode:
			"compact": args.append("--studio-rows-blobs")
			"plain": args.append("--studio-rows-bounded")
			_: args.append("--studio-rows")
	if not progress_path.is_empty():
		args.append_array(["--progress-file", progress_path])
	var output: Array = []
	var exit_code: int = OS.execute(py_exec, args, output, true)
	if exit_code != 0:
		last_error = "\n".join(output).strip_edges()
		if studio_rows and local_row_mode == "plain" and exit_code == _INLINE_ROWS_TOO_LARGE:
			last_inline_limit = true
			return ERR_FILE_CANT_WRITE
		if allow_builtin and (exit_code == -1 or "ZSTD chunk found but zstandard not installed" in last_error):
			return _convert_builtin(source_path, target_path, studio_rows, progress_path)
		if last_error.is_empty():
			last_error = "python exited with code %d" % exit_code
		return ERR_PARSE_ERROR

	if not FileAccess.file_exists(target_path):
		last_error = "converter reported success but produced no output at %s" % target_path
		return ERR_BUG
	return OK


func _convert_builtin(source: String, target: String, rows: bool, progress: String) -> Error:
	var compact := rows and local_row_mode == "compact"
	if _Xml.recognizes(source):
		last_backend = "builtin_xml_v2"
		var xml := _Xml.new()
		var result_xml := xml.convert_file(source, target, rows, progress, _prefetch_enabled(), compact)
		last_inline_limit = local_row_mode == "plain" and xml.inline_limit_exceeded
		last_error = xml.last_error
		return result_xml
	last_backend = "builtin_binary_v2"
	var parser := _Binary.new()
	var result := parser.convert_file(source, target, rows, progress, _prefetch_enabled(), compact)
	last_inline_limit = local_row_mode == "plain" and parser.inline_limit_exceeded
	last_error = parser.last_error
	return result


## Makes the Python converter available as a physical file. In exported builds
## res:// lives inside the PCK, so Python cannot execute it directly. A sidecar
## copy is preferred when present; otherwise the packaged resource is extracted
## into user:// and refreshed whenever its contents change.
func prepare_converter() -> Error:
	last_error = ""
	_prepared_converter_path = ""

	var sidecar_path := ProjectSettings.globalize_path(_CONVERTER_PATH)
	if FileAccess.file_exists(sidecar_path):
		var sidecar := FileAccess.open(sidecar_path, FileAccess.READ)
		if sidecar != null and sidecar.get_length() >= _MIN_CONVERTER_BYTES:
			sidecar.close()
			_prepared_converter_path = sidecar_path
			return OK

	_materialize_mutex.lock()
	var materialized_path := _materialize_packaged_converter()
	_materialize_mutex.unlock()
	if materialized_path.is_empty():
		return ERR_FILE_NOT_FOUND
	_prepared_converter_path = materialized_path
	return OK


func get_prepared_converter_path() -> String:
	return _prepared_converter_path


func _materialize_packaged_converter() -> String:
	var source := FileAccess.open(_CONVERTER_PATH, FileAccess.READ)
	if source == null:
		last_error = (
			"RBXL converter resource is missing from this build: %s. "
			+ "Reinstall or update Bobux."
		) % _CONVERTER_PATH
		return ""
	var converter_bytes := source.get_buffer(source.get_length())
	source.close()
	if converter_bytes.size() < _MIN_CONVERTER_BYTES:
		last_error = "RBXL converter resource is incomplete (%d bytes)." % converter_bytes.size()
		return ""

	var runtime_dir := ProjectSettings.globalize_path(_RUNTIME_CONVERTER_PATH.get_base_dir())
	var mkdir_error := DirAccess.make_dir_recursive_absolute(runtime_dir)
	if mkdir_error != OK:
		last_error = "cannot create RBXL runtime directory: %s" % runtime_dir
		return ""
	var target_path := ProjectSettings.globalize_path(_RUNTIME_CONVERTER_PATH)
	if FileAccess.file_exists(target_path):
		var existing_bytes := FileAccess.get_file_as_bytes(target_path)
		if existing_bytes == converter_bytes:
			return target_path

	var temporary_path := "%s.tmp.%d.%d" % [
		target_path,
		OS.get_process_id(),
		Time.get_ticks_usec(),
	]
	var target := FileAccess.open(temporary_path, FileAccess.WRITE)
	if target == null:
		last_error = "cannot extract RBXL converter to %s" % temporary_path
		return ""
	target.store_buffer(converter_bytes)
	target.flush()
	target.close()
	if FileAccess.file_exists(target_path):
		DirAccess.remove_absolute(target_path)
	var rename_error := DirAccess.rename_absolute(temporary_path, target_path)
	if rename_error != OK:
		DirAccess.remove_absolute(temporary_path)
		last_error = "cannot activate extracted RBXL converter (error %d)" % rename_error
		return ""
	return target_path


func _globalize_if_needed(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _find_python() -> String:
	# 1. Honor an explicit override via project settings (optional convenience).
	var override: String = ProjectSettings.get_setting("bobux/rbxl/python_path", "")
	if not override.is_empty() and _python_works(override):
		return override

	# 2. Try common names on PATH.
	for candidate in _PythonCandidates:
		if _python_works(candidate):
			return candidate
	return ""


func _python_works(name: String) -> bool:
	# `OS.execute` returns -1 if the binary cannot be launched at all.
	var out: Array = []
	var code: int = OS.execute(name, ["--version"], out, true)
	return code == 0
