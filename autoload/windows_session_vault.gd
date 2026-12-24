extends RefCounted
const ReleaseProfile := preload("res://scripts/client_release_profile.gd")

# Windows DPAPI binds the refresh credential to this OS account. The process
# receives only a fixed program as arguments. Data travels through its pipes.
const FILE := "user://session/refresh.dpapi"
const COMMAND := """
$ErrorActionPreference='Stop'
try {
    Add-Type -AssemblyName System.Security
    $mode=[Console]::ReadLine()
    $data=[Convert]::FromBase64String([Console]::ReadLine())
    $salt=[Text.Encoding]::UTF8.GetBytes('Bobux.Refresh.v1')
    $scope=[Security.Cryptography.DataProtectionScope]::CurrentUser
    if ($mode -eq 'protect') {
        $result=[Security.Cryptography.ProtectedData]::Protect($data,$salt,$scope)
    } else {
        $result=[Security.Cryptography.ProtectedData]::Unprotect($data,$salt,$scope)
    }
    [Console]::WriteLine([Convert]::ToBase64String($result))
} catch { [Console]::WriteLine('') }
"""

static func _transform(mode: String, data: PackedByteArray) -> PackedByteArray:
	if OS.get_name() != "Windows" or data.is_empty() or data.size() > 8192:
		return PackedByteArray()
	var executable := OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	var process := OS.execute_with_pipe(executable, ["-NoLogo", "-NonInteractive", "-NoProfile", "-Command", COMMAND])
	if process.is_empty(): return PackedByteArray()
	var pipe: FileAccess = process.stdio
	pipe.store_line(mode)
	pipe.store_line(Marshalls.raw_to_base64(data))
	pipe.flush()
	var reply := pipe.get_line().strip_edges()
	pipe.close()
	return Marshalls.base64_to_raw(reply) if not reply.is_empty() else PackedByteArray()

static func _android_call(operation: String, args: Array) -> Variant:
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		return null
	var activity: Variant = Engine.get_singleton("AndroidRuntime").call("getActivity")
	var storage: Variant = Engine.get_singleton("JavaClassWrapper").call("wrap", "com.bobux.session.SessionVault")
	if activity == null or storage == null:
		return null
	return storage.callv(operation, [activity] + args)

static func read_token(origin: String) -> String:
	if OS.get_name() == "Android":
		var value: Variant = _android_call("read", [origin])
		return value if value is String else ""
	if OS.get_name() != "Windows" or not FileAccess.file_exists(FILE): return ""
	var file := FileAccess.open(FILE, FileAccess.READ)
	if not file or file.get_length() > 8192: return ""
	var payload := _transform("unprotect", file.get_buffer(file.get_length())).get_string_from_utf8()
	if origin == ReleaseProfile.API_ORIGIN + "/api":
		for old_origin in ReleaseProfile.legacy_api_origins():
			if payload.begins_with(old_origin + "\n"): return payload.trim_prefix(old_origin + "\n")
	if not payload.begins_with(origin + "\n"): return ""
	return payload.trim_prefix(origin + "\n")

static func save_token(origin: String, token: String) -> void:
	if OS.get_name() == "Android":
		if _android_call("save", [origin, token]) != true:
			push_warning("Secure session storage unavailable")
		return
	if OS.get_name() != "Windows" or token.is_empty(): return
	var sealed := _transform("protect", (origin + "\n" + token).to_utf8_buffer())
	if sealed.is_empty():
		forget()
		return
	var path := ProjectSettings.globalize_path(FILE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + "." + str(OS.get_process_id()) + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file: return
	var written := file.store_buffer(sealed)
	file.close()
	if not written or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)

static func forget() -> void:
	if OS.get_name() == "Android":
		_android_call("forget", [])
		return
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
