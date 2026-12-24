extends RefCounted
## A local avatar fit references a model ID AND an authored revision.
## Filenames, display names and timestamps alone are not proof of identity.
const Drafts := preload("res://scripts/creation_hub/creator_drafts.gd")
const Canonical := preload("res://scripts/creation_hub/canonical_model.gd")
const VERSION := "bobux.fit.source.v1"
const CHANGED := "The source model changed. Reload and refit to create a new draft. The earlier fit is unchanged."
const DAMAGED := "The saved mesh is missing, changed or damaged. Restore it or save a new model, then reload and refit."
const UNAVAILABLE := "This model is unavailable. Choose a saved model on this device."
const UNPINNED := "Older draft: its original model version is unknown. Check the current fit, then save a new copy."

var _saved_id := ""
var _pinned := false
var _expected: Variant
var _reload := false
var current: Dictionary
var problem := ""
var note := ""
var copy_required := false

func setup(item: Dictionary) -> void:
	if str(item.get("draft_id", "")).is_empty(): return
	_saved_id = str(item.get("model_draft_id", ""))
	_pinned = item.has("model_revision")
	_expected = item.get("model_revision")

func reset_selection() -> void:
	current = {}
	problem = ""
	note = ""

func reject(reason: String) -> Dictionary:
	problem = reason
	if not _saved_id.is_empty(): copy_required = true
	return {"error": reason}

func request_reload() -> void:
	_reload = true

func prepare(record: Dictionary) -> Dictionary:
	reset_selection()
	var reload_requested := _reload
	_reload = false
	var result := _capture(record, true)
	if not result.get("ok", false): return reject(result.error)
	var pin: Dictionary = result.revision
	if not _saved_id.is_empty():
		if _saved_id != pin.id:
			copy_required = true
		elif not _pinned:
			# No history is reconstructed for old, unversioned drafts.
			copy_required = true
			note = UNPINNED
		elif not _expected is Dictionary or _expected != pin:
			if not reload_requested: return reject(CHANGED)
			copy_required = true
	if note.is_empty() and copy_required:
		note = "Inspect the new fit. Saving creates a copy and keeps the original."
	current = pin
	result["refit"] = reload_requested
	return result

func confirm(id: String, check_disk: bool) -> Dictionary:
	if not problem.is_empty(): return {"error": problem}
	if current.is_empty() or current.id != id: return {"error": UNAVAILABLE}
	if check_disk:
		var result := _capture(Drafts.read("models", id), false)
		if not result.get("ok", false): return reject(result.error)
		if current != result.revision: return reject(CHANGED)
	return {"ok": true, "revision": current}

func saved() -> void:
	_saved_id = current.id
	_pinned = true
	_expected = current
	copy_required = false
	note = ""

static func _capture(record: Dictionary, preview: bool) -> Dictionary:
	var id := str(record.get("draft_id", ""))
	var parts: Variant = record.get("parts")
	if not Drafts.valid_id(id) or not parts is Array or parts.is_empty(): return {"error": UNAVAILABLE}
	var imported := bool(record.get("source_model_loaded", false))
	for part in parts:
		if not part is Dictionary or part.is_empty(): return {"error": UNAVAILABLE}
		if str(part.get("kind", "")).begins_with("Imported"): imported = true
	# Include authored placement, materials, transforms and the representation
	# used for primitive sizes. Exclude timestamps, thumbnails and display title.
	var geometry := [record.get("schema", ""), parts, imported, record.get("source_model_transform", {}), record.get("canonical_transform_baked", false)]
	var pin := {"schema":VERSION, "id":id, "parts_sha256":JSON.stringify(geometry, "", true, true).sha256_text()}
	var result := {"ok":true, "revision":pin}
	var path := str(record.get("canonical_source_model_path", ""))
	if path.is_empty() and imported:
		# Older exports may only have a source path. It must still point to
		# a flat GLB in this device's model store, never an arbitrary file.
		path = str(record.get("source_model_path", ""))
	if path.is_empty():
		if imported: return {"error": DAMAGED}
		return result
	var file := Canonical.read(path, preview)
	if not file.get("ok",false): return {"error":DAMAGED}
	pin["mesh_sha256"] = file.digest
	if preview: result["bytes"] = file.bytes
	return result
