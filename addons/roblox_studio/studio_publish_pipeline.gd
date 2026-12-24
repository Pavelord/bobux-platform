extends RefCounted
## Publish only after all assets are uploaded and the destination is verified.
const Feedback := preload("res://addons/roblox_studio/studio_publish_feedback.gd")
const PublishTarget := preload("res://addons/roblox_studio/studio_publish_target.gd")
const PublishAssets := preload("res://addons/roblox_studio/studio_publish_assets.gd")
const PublishGeometry := preload("res://addons/roblox_studio/studio_publish_geometry.gd")
const MapAssetPriority := preload("res://addons/roblox_runtime/map_asset_priority.gd")
const CLOUD_MAP_ASSET_FAILURES_KEY := "__bobux_publish_asset_failures"

static func upload(host: Control, folder: String, map_name: String) -> Dictionary:
	if not CloudAPI.is_configured():
		return {"ok": false, "error": "Cloud API is not configured."}
	var map_payload: Dictionary = await host._read_json_dictionary_async(folder + "/map_data.json")
	if map_payload.is_empty():
		push_warning("[Studio] Cloud upload skipped because map_data.json could not be read.")
		return {"ok": false, "error": "map_data.json could not be read."}
	var missing_visual_assets: Array[String] = host._find_unbundled_manifest_visual_assets(map_payload, folder)
	if not missing_visual_assets.is_empty():
		var missing_summary := ", ".join(missing_visual_assets.slice(0, 5))
		return {"ok": false, "error": "Could not package imported image(s): %s. Download or re-import these images, then publish again." % missing_summary, "missing_assets": missing_visual_assets}
	for name in ["icon.png", "thumbnail.png"]:
		if name == "thumbnail.png" and not FileAccess.file_exists(folder.path_join(name)): continue
		var issue := PublishAssets.validate_file(folder, name)
		if not issue.is_empty(): return {"ok": false, "error": "%s: %s. Choose the cover again." % [name, issue]}
	var meta: Dictionary = host._load_map_meta(folder)
	var profile_result: Dictionary = await CloudAPI.authenticate_or_create_profile(UserSession.username if UserSession.is_logged_in else "Unknown")
	if not bool(profile_result.get("ok", false)):
		profile_result["error"] = Feedback.explain(profile_result, "Could not verify the active account.")
		return profile_result
	var target := await PublishTarget.resolve(host, CloudAPI, folder, meta, map_name)
	if not target.get("ok", false): return target
	var resolved_cloud_map_id: String = target.id
	map_payload = await host._embed_mode_assets_for_cloud(map_payload, folder, resolved_cloud_map_id)
	var failed_assets: Array = map_payload.get(CLOUD_MAP_ASSET_FAILURES_KEY, []) if map_payload.get(CLOUD_MAP_ASSET_FAILURES_KEY, []) is Array else []
	map_payload.erase(CLOUD_MAP_ASSET_FAILURES_KEY)
	if not failed_assets.is_empty():
		var first_failure: Dictionary = failed_assets[0] if failed_assets[0] is Dictionary else {}
		return {
			"ok": false,
			"error": "Could not upload %d required map asset(s). First failure: %s (%s). The previous published version was kept." % [
				failed_assets.size(),
				str(first_failure.get("file", "unknown asset")),
				str(first_failure.get("error", "upload failed"))
			],
			"failed_assets": failed_assets
		}
	if CloudAPI.get_current_user_id() != target.owner:
		return {"ok": false, "error": "The active account changed. Publication stopped."}
	host._show_publish_progress("Publishing Map", "Preparing thumbnail...", 0.84)
	var icon_path := folder.path_join("icon.png")
	var icon_result: Dictionary = await _upload_image(resolved_cloud_map_id, "icon", icon_path)
	var icon_asset: Dictionary = icon_result.get("asset", {})
	var icon_url := str(icon_asset.get("public_url", "")).strip_edges()
	if not bool(icon_result.get("ok", false)) or icon_url.is_empty():
		return {"ok": false, "error": "Could not upload the experience icon. %s" % Feedback.explain(icon_result, "Storage did not confirm the icon.")}
	var asset_urls: Dictionary = map_payload.get("mode_asset_urls", {})
	asset_urls["icon.png"] = icon_url
	map_payload["mode_asset_urls"] = asset_urls
	if CloudAPI.get_current_user_id() != target.owner:
		return {"ok": false, "error": "The active account changed. Publication stopped."}
	var thumbnail_payload := icon_url
	if FileAccess.file_exists(folder.path_join("thumbnail.png")):
		var cover: Dictionary = await _upload_image(resolved_cloud_map_id, "thumbnail", folder.path_join("thumbnail.png"))
		var cover_asset: Dictionary = cover.asset if cover.get("asset") is Dictionary else {}
		thumbnail_payload = str(cover_asset.get("public_url", "")).strip_edges()
		if not cover.get("ok", false) or thumbnail_payload.is_empty():
			return {"ok": false, "error": "Could not upload the experience thumbnail. " + Feedback.explain(cover, "Storage did not confirm the thumbnail.")}
	asset_urls["thumbnail.png"] = thumbnail_payload
	var priority := MapAssetPriority.build(map_payload)
	if not priority.is_empty(): map_payload[MapAssetPriority.FIELD] = priority
	else: map_payload.erase(MapAssetPriority.FIELD)
	var reservation := PublishTarget.begin_upload(host, CloudAPI, folder, meta, target)
	if not reservation.get("ok", false): return reservation
	host._show_publish_progress("Publishing Map", "Sending map data to Bobux Cloud...", 0.9)
	var upload_result := await CloudAPI.upload_map_to_cloud(
		map_payload,
		map_name,
		{
			"description": str(meta.get("description", "")),
			"cloud_map_id": resolved_cloud_map_id,
			"expected_cloud_version_id": target.expected,
			"expected_cloud_owner_id": target.owner,
			"studio_upload_version": reservation.version,
			"studio_public_write": true,
			"owner_name": UserSession.username if UserSession.is_logged_in else "Unknown",
			"thumbnail": thumbnail_payload,
			"is_published": true
		}
	)
	if not bool(upload_result.get("ok", false)):
		upload_result["error"] = Feedback.explain(upload_result)
		push_warning("[Studio] Cloud upload failed: %s" % upload_result.error)
		return upload_result
	var verified := PublishTarget.confirm(host, CloudAPI, folder, meta, resolved_cloud_map_id, upload_result)
	if verified.get("ok", false):
		UserSession.unmark_deleted_game(resolved_cloud_map_id, map_name)
	return verified

static func _upload_image(cloud_map_id: String, kind: String, path: String) -> Dictionary:
	var hash := FileAccess.get_sha256(path)
	if hash.is_empty():
		return {"ok": false, "error": "Could not read the experience image."}
	return await CloudAPI.upload_map_asset_file(cloud_map_id, "artwork/%s-%s.png" % [kind, hash], path, "image/png", CloudAPI.HTTP_MEDIA_UPLOAD_TIMEOUT_SECONDS, 3)

static func package(host: Control, map_payload: Dictionary, folder: String, cloud_map_id: String) -> Dictionary:
	# The storage service permits one file in flight per account, not per
	# map. A parallel batch can reject its own requests with HTTP 429.
	var payload := map_payload.duplicate(false)
	var settings: Dictionary = payload.get("mode_settings", {}) if payload.get("mode_settings") is Dictionary else {}
	var playlist: Array = settings.get("music_playlist", []) if settings.get("music_playlist") is Array else []
	var geometry := PublishGeometry.new()
	var conversion := geometry.prepare(host, payload, folder)
	if not conversion.ok:
		payload[CLOUD_MAP_ASSET_FAILURES_KEY] = [conversion]
		return payload
	var explicit := PublishAssets.collect(payload, playlist)
	var names: Array[String] = []
	var failures: Array[Dictionary] = []
	for file_name in PublishAssets.collect(payload, playlist, folder):
		if geometry.blobs.has(file_name): continue
		var extension: String = file_name.get_extension().to_lower()
		# The local folder may retain older native meshes, source models,
		# private JSON or code. Never publish those unreferenced files.
		if extension == "json" or extension not in PublishAssets.STORAGE_TYPES:
			if not explicit.has(file_name): continue
			if extension == "json":
				failures.append({"file": file_name, "error": "Only validated mesh JSON is supported as a cloud attachment."})
				continue
		names.append(file_name)
	var urls := {}
	var uploaded := {}
	for file_name in names:
		var reason := PublishAssets.validate_file(folder, file_name)
		if not reason.is_empty():
			failures.append({"file": file_name, "error": reason})
	if not failures.is_empty():
		payload[CLOUD_MAP_ASSET_FAILURES_KEY] = failures
		return payload
	var author := str(CloudAPI.get_current_user_id())
	for index in names.size():
		var file_name: String = names[index]
		if author != CloudAPI.get_current_user_id():
			failures.append({"file": file_name, "error": "The active account changed."})
			break
		var path := folder.path_join(file_name)
		# Content-addressed paths keep the current public version intact
		# even when a later file or the map update fails. Local names are
		# preserved as keys so the client restores authored references.
		var hash := FileAccess.get_sha256(path)
		if hash.is_empty():
			failures.append({"file": file_name, "error": "file could not be read"})
			break
		var storage_key := "assets/studio-%s.%s" % [hash, file_name.get_extension().to_lower()]
		if not uploaded.has(storage_key):
			var result: Dictionary = await CloudAPI.upload_map_asset_file(cloud_map_id, storage_key, path, "", 45.0, 3)
			var asset: Dictionary = result.get("asset", {}) if result.get("asset") is Dictionary else {}
			var url := str(asset.get("public_url", "")).strip_edges()
			if not result.get("ok", false) or url.is_empty():
				failures.append({"file": file_name, "error": Feedback.explain(result, "Storage returned no URL.")})
				break
			uploaded[storage_key] = url
		urls[file_name] = uploaded[storage_key]
		host._show_publish_progress("Publishing Map", "Uploaded map assets %d/%d" % [index + 1, names.size()],
			0.30 + 0.48 * float(index + 1) / float(names.size()))
		if index % 8 == 7: await host.get_tree().process_frame
	if not failures.is_empty():
		payload[CLOUD_MAP_ASSET_FAILURES_KEY] = failures
		return payload
	if not urls.is_empty(): payload["mode_asset_urls"] = urls
	host._show_publish_progress("Publishing Map", "Uploaded %d map asset(s)." % urls.size(), 0.82)
	return payload
