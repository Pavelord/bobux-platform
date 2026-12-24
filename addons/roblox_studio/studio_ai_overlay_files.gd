extends RefCounted
## Fixed filenames beneath a deliberately chosen local folder. Nothing in a
## proposal can select files, folders, URLs, resources or an executable.
const Contract := preload("res://addons/roblox_studio/studio_ai_overlay_contract.gd")

static func _plain_local(raw: String) -> String:
	var path := raw.replace("\\", "/").trim_suffix("/")
	var windows := OS.get_name() == "Windows"
	var prefix := "/"
	if windows:
		if path.length() < 4 or path.substr(1, 2) != ":/" or not "abcdefghijklmnopqrstuvwxyz".contains(path[0].to_lower()):
			return ""
		prefix = path.substr(0, 3)
	elif not path.begins_with("/") or path.begins_with("//"):
		return ""
	var relative := path.substr(prefix.length())
	if relative.is_empty(): return ""
	var project := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	var active_profile := ProjectSettings.globalize_path("user://").replace("\\", "/").trim_suffix("/")
	var comparable := path.to_lower() if windows else path
	if windows:
		project = project.to_lower()
		active_profile = active_profile.to_lower()
		# Don't accept a UNC path or a redirected/mapped drive. Desktop
		# alpha uses the same local drive as the ordinary app profile.
		if comparable.left(2) != active_profile.left(2): return ""
	if comparable == project or comparable.begins_with(project + "/") \
			or comparable == active_profile or comparable.begins_with(active_profile + "/"):
		return ""
	# Traverse each absolute ancestor without following a detected link.
	var dir := DirAccess.open(prefix)
	if dir == null: return ""
	for segment in relative.split("/", true):
		if segment.is_empty() or segment in [".", ".."] or not segment.is_valid_filename() or segment.ends_with(".") \
				or segment.ends_with(" ") or dir.is_link(segment) or not dir.dir_exists(segment) or dir.change_dir(segment) != OK:
			return ""
	var actual := dir.get_current_dir().replace("\\", "/").trim_suffix("/")
	var equal := actual.nocasecmp_to(path) == 0 if windows else actual == path
	if not equal:
		return ""
	return actual

static func choose_parent(raw: String) -> String:
	if OS.get_name() not in ["Windows", "Linux", "macOS"]: return ""
	return _plain_local(raw)

static func _snapshot_leaf(session: String) -> String:
	return "snapshot-" + session + ".bobux.json"

static func proposal_leaf(session: String) -> String:
	return "proposal-" + session + ".bobux.json"

static func _free_leaf(dir: DirAccess, leaf: String) -> bool:
	return not dir.file_exists(leaf) and not dir.dir_exists(leaf) and not dir.is_link(leaf)

static func write_snapshot(parent: String, session: String, content: PackedByteArray) -> Dictionary:
	if not Contract.hexadecimal(session, 32) or content.is_empty() or content.size() > Contract.MAX_BYTES:
		return {"ok": false}
	var location := choose_parent(parent)
	var dir := DirAccess.open(location) if not location.is_empty() else null
	if dir == null: return {"ok": false}
	var branch := "bobux-ai-" + session
	# Fresh single-purpose exchange directory prevents selecting an existing
	# file with this name, and avoids rewriting snapshots in place.
	if not _free_leaf(dir, branch) or dir.make_dir(branch) != OK:
		return {"ok": false}
	var work := location.path_join(branch)
	var checked := choose_parent(work)
	if checked.is_empty(): return {"ok": false}
	var fresh := DirAccess.open(checked)
	var leaf := _snapshot_leaf(session)
	if fresh == null or not _free_leaf(fresh, leaf): return {"ok": false}
	var target := checked.path_join(leaf)
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null: return {"ok": false}
	var stored := file.store_buffer(content)
	file.flush()
	var verified := stored and file.get_error() == OK and file.get_length() == content.size()
	file.close()
	if not verified: return {"ok": false}
	return {"ok": true, "folder": checked, "snapshot": target, "sha256": Contract.content_sha(content)}

static func read_picked_proposal(folder: String, session: String, picked: String) -> PackedByteArray:
	if not Contract.hexadecimal(session, 32): return PackedByteArray()
	var checked := choose_parent(folder)
	if checked.is_empty() or checked.get_file() != "bobux-ai-" + session: return PackedByteArray()
	var leaf := proposal_leaf(session)
	var path := checked.path_join(leaf)
	# The owner chooses this exact local file with the normal file picker.
	# The file format contains no URLs or parameters for any subsequent read.
	if picked.replace("\\", "/") != path: return PackedByteArray()
	var dir := DirAccess.open(checked)
	if dir == null or dir.is_link(leaf) or not dir.file_exists(leaf) or dir.dir_exists(leaf):
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return PackedByteArray()
	var size := file.get_length()
	if size < 1 or size > Contract.MAX_BYTES or dir.is_link(leaf) or choose_parent(checked) != checked:
		file.close()
		return PackedByteArray()
	var result := file.get_buffer(size)
	var stable := file.get_length() == size and not dir.is_link(leaf)
	file.close()
	return result if stable and result.size() == size else PackedByteArray()

static func export_draft(folder: String, session: String, parts: Array[Dictionary]) -> String:
	var checked := choose_parent(folder)
	if checked.is_empty() or not Contract.hexadecimal(session, 32) or checked.get_file() != "bobux-ai-" + session \
			or parts.is_empty() or parts.size() > Contract.MAX_ADDED:
		return ""
	var stem := "AI-draft-" + Crypto.new().generate_random_bytes(16).hex_encode()
	var leaf := stem + ".bobuxplace"
	var dir := DirAccess.open(checked)
	if dir == null or not _free_leaf(dir, leaf): return ""
	var output := checked.path_join(leaf)
	var archive := ZIPPacker.new()
	if archive.open(output) != OK: return ""
	var files := {
		"map_data.json": Contract.native_draft(parts),
		"meta.json": {
			"name": "AI geometry draft",
			"description": "Local geometry only. Independent copy from AI Workbench.",
			"is_published": false, "publish_pending": false, "draft_unsaved": false,
		}
	}
	var status := OK
	for name in ["map_data.json", "meta.json"]:
		status = archive.start_file(name)
		if status != OK: break
		status = archive.write_file((JSON.stringify(files[name], "", true, true) + "\n").to_utf8_buffer())
		var result := archive.close_file()
		if status == OK: status = result
		if status != OK: break
	var closed := archive.close()
	return output if status == OK and closed == OK else ""
