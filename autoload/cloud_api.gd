extends Node
const ReleaseProfile := preload("res://scripts/client_release_profile.gd")

signal map_uploaded(result: Dictionary)
signal map_downloaded(map_id: String, result: Dictionary)
signal active_server_registered(result: Dictionary)
signal active_servers_fetched(servers: Array)
signal friend_request_sent(result: Dictionary)
signal friend_search_completed(profiles: Array)
signal friends_list_received(friends: Array)
signal friend_requests_received(requests: Array)
signal presence_updated(result: Dictionary)
signal published_maps_fetched(maps: Array)
signal request_failed(endpoint: String, error_message: String)
signal profile_authenticated(profile: Dictionary)
signal auth_session_ready(session: Dictionary)
signal auth_session_failed(error_message: String)

# PRACTICE SCREENSHOT: Cloud API configuration - base URLs, PocketBase-compatible endpoints, auth paths, timeouts and retry limits.
const ENV_BASE_URL: String = "ROBLOXCLONE_CLOUD_BASE_URL"
const ENV_API_KEY: String = "ROBLOXCLONE_CLOUD_API_KEY"
const ENV_BOBUX_SERVICE_KEY: String = "BOBUX_SERVICE_KEY"
const CLOUD_BACKEND_ID: String = "bobux-vps-pocketbase-2026-05-28"
const DEFAULT_PROJECT_URL: String = "https://bobux.cc.cd/api"
const DEFAULT_REST_BASE_URL: String = "https://bobux.cc.cd/api/rest/v1"
const DEFAULT_PUBLISHABLE_KEY: String = "bobux-public-vps"
const DEFAULT_ANON_KEY: String = "bobux-public-vps"

const DEFAULT_MAPS_ENDPOINT: String = "/maps"
const DEFAULT_SERVERS_ENDPOINT: String = "/active_servers"
const DEFAULT_PROFILES_ENDPOINT: String = "/profiles"
const DEFAULT_CATALOG_ENDPOINT: String = "/catalog_items"
const DEFAULT_MODEL_ASSETS_ENDPOINT: String = "/model_assets"
const DEFAULT_AVATAR_ITEMS_ENDPOINT: String = "/avatar_items"
const DEFAULT_AVATAR_OUTFITS_ENDPOINT: String = "/avatar_outfits"
const DEFAULT_FRIENDSHIPS_ENDPOINT: String = "/friendships"
const DEFAULT_FRIEND_REQUESTS_ENDPOINT: String = "/friend_requests"
const DEFAULT_FOLLOWS_ENDPOINT: String = "/follows"
const MAP_ASSET_BUCKET: String = "map-assets"
const MODEL_ASSET_BUCKET: String = "model-assets"
const AVATAR_ITEM_BUCKET: String = "avatar-items"
const CACHE_ROOT_PATH: String = "user://cache/maps-verified"
const MAP_TRANSFER_PATH := "user://cache/map_transfers"
const STUDIO_ROWS_MEDIA_TYPE := "application/x-ndjson"
const MAX_STUDIO_IMPORT_RESPONSE := 384 * 1024 * 1024
const ACTIVE_SERVER_TTL_SECONDS: float = 180.0
const LEGACY_AUTH_SESSION_PATH: String = "user://cache/supabase_auth_session.json"
const LEGACY_CURRENT_AUTH_SESSION_PATH: String = "user://session/supabase_auth_session.json"
const CURRENT_AUTH_SESSION_PATH: String = "user://session/bobux_auth_session.json"
const RUNTIME_AUTH_SESSION_ROOT_PATH: String = "user://session/runtime"
const USER_AUTH_SESSION_ROOT_PATH: String = "user://session/users"
const AUTH_REFRESH_MARGIN_SECONDS: int = 60
const AUTH_BOOTSTRAP_WAIT_TIMEOUT_MSEC: int = 8000
const HTTP_REQUEST_TIMEOUT_SECONDS: float = 12.0
const HTTP_UPLOAD_TIMEOUT_SECONDS: float = 90.0
const HTTP_MAP_DATA_IDLE_TIMEOUT_SECONDS := 90.0
const HTTP_MAP_DATA_CHUNK_SIZE := 1024 * 1024
const HTTP_MEDIA_UPLOAD_TIMEOUT_SECONDS: float = 8.0
const HTTP_MAP_ASSET_DOWNLOAD_TIMEOUT_SECONDS: float = 24.0
const MAP_VISUAL_ASSET_PREFETCH_CONCURRENCY: int = 4
const MAP_ASSET_DOWNLOAD_MAX_ATTEMPTS: int = 3
const MAP_VISUAL_ASSET_PREFETCH_SCHEMA: String = "5"
const MapJson = preload("res://addons/roblox_runtime/bobux_map_json.gd")
const MAP_CACHE_FORMAT := 1
const MapAssetPriority := preload("res://addons/roblox_runtime/map_asset_priority.gd")
const MapContentCache := preload("res://addons/roblox_runtime/map_content_cache.gd")
const HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS: float = 5.0
const HTTP_ACTIVE_SESSION_LOOKUP_TIMEOUT_SECONDS: float = 2.0
const HTTP_SOCIAL_TIMEOUT_SECONDS: float = 2.5
const HTTP_PRESENCE_TIMEOUT_SECONDS: float = 2.5
const HTTP_READ_RETRY_ATTEMPTS: int = 2
const STORAGE_ASSET_UPLOAD_MAX_ATTEMPTS: int = 4
const STORAGE_ASSET_RETRY_BASE_SECONDS: float = 0.75
# Old caches above this size may still contain large inline assets that current
# cache writes remove. A committed current cache can be reused at any size.
const MAX_LEGACY_CACHED_MAP_JSON_BYTES: int = 128 * 1024 * 1024
const MAX_INLINE_CLOUD_MAP_DATA_BYTES: int = 768 * 1024
const EXTERNAL_MAP_DATA_URL_KEY: String = "__bobux_external_map_data_url"
const EXTERNAL_MAP_DATA_SIZE_KEY: String = "__bobux_external_map_data_size"
const EXTERNAL_MAP_DATA_SHA256_KEY: String = "__bobux_external_map_data_sha256"
const MAX_RESTORED_INLINE_ASSET_BYTES: int = 2 * 1024 * 1024
const MAX_RESTORED_INLINE_ASSET_TOTAL_BYTES: int = 4 * 1024 * 1024
const AUTH_SIGNUP_ENDPOINT: String = "/auth/v1/signup"
const AUTH_TOKEN_ENDPOINT: String = "/auth/v1/token"
const AUTH_USER_ENDPOINT: String = "/auth/v1/user"
const USERNAME_AUTH_EMAIL_DOMAIN: String = "account.bobux.invalid"
const ANONYMOUS_PROVIDER_DISABLED_CODE: String = "anonymous_provider_disabled"
const EMAIL_CONFIRMATION_HINT: String = "Bobux account service is not accepting this sign-in request yet. Check the VPS API health and auth settings."
const PASSWORD_MIN_LENGTH: int = 15
const AVATAR_OUTFIT_TO_SESSION_KEY_MAP: Dictionary = {
	"head_color": "head",
	"torso_color": "torso",
	"left_arm_color": "left_arm",
	"right_arm_color": "right_arm",
	"left_leg_color": "left_leg",
	"right_leg_color": "right_leg"
}
const AVATAR_OUTFIT_TEXTURE_KEYS := [
	"face_texture_path",
	"chest_badge_texture_path",
	"shirt_texture_path",
	"pants_texture_path"
]
const AVATAR_OUTFIT_SAVED_TEXTURE_LIST_KEYS := [
	"saved_shirt_texture_paths",
	"saved_pants_texture_paths"
]

var base_url: String = ""
var api_key: String = ""
var maps_endpoint: String = DEFAULT_MAPS_ENDPOINT
var servers_endpoint: String = DEFAULT_SERVERS_ENDPOINT
var profiles_endpoint: String = DEFAULT_PROFILES_ENDPOINT
var catalog_endpoint: String = DEFAULT_CATALOG_ENDPOINT
var model_assets_endpoint: String = DEFAULT_MODEL_ASSETS_ENDPOINT
var avatar_items_endpoint: String = DEFAULT_AVATAR_ITEMS_ENDPOINT
var avatar_outfits_endpoint: String = DEFAULT_AVATAR_OUTFITS_ENDPOINT
var friendships_endpoint: String = DEFAULT_FRIENDSHIPS_ENDPOINT
var friend_requests_endpoint: String = DEFAULT_FRIEND_REQUESTS_ENDPOINT
var follows_endpoint: String = DEFAULT_FOLLOWS_ENDPOINT
var project_url: String = DEFAULT_PROJECT_URL
var _auth_access_token: String = ""
var _auth_refresh_token: String = ""
var _auth_user_id: String = ""
var _auth_expires_at: int = 0
var _auth_is_anonymous: bool = false
var _auth_email: String = ""
var _current_profile_username: String = ""
var _auth_bootstrap_in_progress: bool = false
var _auth_bootstrap_result: Dictionary = {}
var _last_auth_error_message: String = ""
var _active_http_requests: Array[HTTPRequest] = []
var _map_transfer_paths: Dictionary = {}
var _is_shutting_down: bool = false
var _reported_cache_refresh_reasons: Dictionary = {}
var _map_cache_writes: Dictionary = {}
var _auth_operation_epoch: int = 0
var _avatar_outfit_refresh_in_flight: bool = false
var _avatar_outfit_refresh_user_id: String = ""
var _halloween_editor_account := ""
var _halloween_editor_gift := false

func _ready() -> void:
	_is_shutting_down = false
	project_url = _get_config_value("cloud/project_url", "BOBUX_PUBLIC_PROJECT_URL", DEFAULT_PROJECT_URL)
	base_url = _get_config_value("cloud/base_url", ENV_BASE_URL, DEFAULT_REST_BASE_URL)
	api_key = _get_config_value("cloud/api_key", ENV_API_KEY, DEFAULT_PUBLISHABLE_KEY)
	if api_key.strip_edges().is_empty():
		api_key = DEFAULT_ANON_KEY
	maps_endpoint = _normalize_endpoint(_get_config_value("cloud/maps_endpoint", "", DEFAULT_MAPS_ENDPOINT))
	servers_endpoint = _normalize_endpoint(_get_config_value("cloud/servers_endpoint", "", DEFAULT_SERVERS_ENDPOINT))
	profiles_endpoint = _normalize_endpoint(_get_config_value("cloud/profiles_endpoint", "", DEFAULT_PROFILES_ENDPOINT))
	catalog_endpoint = _normalize_endpoint(_get_config_value("cloud/catalog_endpoint", "", DEFAULT_CATALOG_ENDPOINT))
	model_assets_endpoint = _normalize_endpoint(_get_config_value("cloud/model_assets_endpoint", "", DEFAULT_MODEL_ASSETS_ENDPOINT))
	avatar_items_endpoint = _normalize_endpoint(_get_config_value("cloud/avatar_items_endpoint", "", DEFAULT_AVATAR_ITEMS_ENDPOINT))
	avatar_outfits_endpoint = _normalize_endpoint(_get_config_value("cloud/avatar_outfits_endpoint", "", DEFAULT_AVATAR_OUTFITS_ENDPOINT))
	friendships_endpoint = _normalize_endpoint(_get_config_value("cloud/friendships_endpoint", "", DEFAULT_FRIENDSHIPS_ENDPOINT))
	friend_requests_endpoint = _normalize_endpoint(_get_config_value("cloud/friend_requests_endpoint", "", DEFAULT_FRIEND_REQUESTS_ENDPOINT))
	follows_endpoint = _normalize_endpoint(_get_config_value("cloud/follows_endpoint", "", DEFAULT_FOLLOWS_ENDPOINT))
	_prune_obsolete_auth_artifacts()
	_purge_legacy_session_files()
	if _should_autobootstrap_auth_session():
		if project_url == DEFAULT_PROJECT_URL:
			_auth_refresh_token = SessionVault.read_token(project_url)
		call_deferred("_bootstrap_auth_session")

func _exit_tree() -> void:
	_cleanup_active_http_requests()
	_map_content_cache_pending.clear()
	if _map_content_cache_worker != null:
		_map_content_cache_worker.wait_to_finish()
		_map_content_cache_worker = null

func _cleanup_active_http_requests() -> void:
	_is_shutting_down = true
	_auth_bootstrap_in_progress = false
	for request in _active_http_requests.duplicate():
		if request == null or not is_instance_valid(request):
			continue
		request.cancel_request()
		request.queue_free()
	_active_http_requests.clear()
	for path in _map_transfer_paths:
		DirAccess.remove_absolute(path)
	_map_transfer_paths.clear()

func _should_autobootstrap_auth_session() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return true

func _bootstrap_auth_session() -> void:
	var mobile := get_node_or_null("/root/MobileRuntime")
	if mobile != null and not mobile.is_version_approved():
		await mobile.version_approved
	if is_configured() and (has_authenticated_session() or not _auth_refresh_token.is_empty()):
		await ensure_authenticated_session()

func get_current_user_id() -> String:
	return _auth_user_id.strip_edges()

func get_current_username() -> String:
	if not _current_profile_username.strip_edges().is_empty():
		return _current_profile_username.strip_edges()
	if UserSession.is_logged_in and not UserSession.username.strip_edges().is_empty():
		return UserSession.username.strip_edges()
	return "Player"

func has_server_service_role() -> bool:
	return not _get_server_service_role_key().is_empty() and not _get_server_rest_base_url().is_empty()

const SessionVault := preload("res://autoload/windows_session_vault.gd")

func can_resume_session() -> bool:
	return has_authenticated_session() or not _auth_refresh_token.is_empty()

func has_authenticated_session() -> bool:
	return not _auth_user_id.is_empty() and not _auth_access_token.is_empty()

func logout() -> void:
	if has_authenticated_session():
		await _request_authenticated_auth_json("/auth/v1/logout", HTTPClient.METHOD_POST, {}, "logout", 4.0)
	reset_authenticated_session(true)

# This function clears the current cloud auth from memory and optionally removes its saved file.
func reset_authenticated_session(remove_saved_session: bool = false) -> void:
	_auth_operation_epoch += 1
	_clear_auth_session(remove_saved_session)
	_auth_bootstrap_in_progress = false
	_auth_bootstrap_result = {}
	_last_auth_error_message = ""

func ensure_authenticated_session() -> Dictionary:
	if not is_configured():
		var config_error: Dictionary = _make_error_result("ensure_authenticated_session", "Cloud API configuration is incomplete.")
		auth_session_failed.emit(str(config_error.get("error", "")))
		return config_error

	if _auth_bootstrap_in_progress:
		var bootstrap_deadline_msec: int = Time.get_ticks_msec() + AUTH_BOOTSTRAP_WAIT_TIMEOUT_MSEC
		while _auth_bootstrap_in_progress and Time.get_ticks_msec() < bootstrap_deadline_msec:
			await get_tree().process_frame
		if _auth_bootstrap_in_progress:
			_auth_bootstrap_in_progress = false
			if _auth_bootstrap_result.is_empty():
				_auth_bootstrap_result = _make_error_result("ensure_authenticated_session", "Cloud authentication bootstrap timed out.")
			_last_auth_error_message = str(_auth_bootstrap_result.get("error", "Cloud authentication bootstrap timed out."))
			auth_session_failed.emit(_last_auth_error_message)
		return _auth_bootstrap_result

	_auth_bootstrap_in_progress = true
	var ensure_epoch: int = _auth_operation_epoch
	var result: Dictionary = {}
	if _has_valid_access_session():
		result = {
			"ok": true,
			"endpoint": "ensure_authenticated_session",
			"status": 200,
			"data": get_current_auth_session()
		}
	elif not _auth_refresh_token.is_empty():
		result = await _refresh_authenticated_session()
		if ensure_epoch != _auth_operation_epoch:
			_auth_bootstrap_in_progress = false
			_auth_bootstrap_result = {}
			if _has_valid_access_session():
				return {
					"ok": true,
					"endpoint": "ensure_authenticated_session",
					"status": 200,
					"data": get_current_auth_session()
				}
			return _make_error_result("ensure_authenticated_session", "Cloud authentication request was superseded.")
		if not bool(result.get("ok", false)) and _is_rejected_auth_session(result):
			_clear_auth_session(true)
	if bool(result.get("ok", false)) and not await _validate_session_binding_for_current_user():
		_clear_auth_session(true)
		result = _make_error_result("ensure_authenticated_session", "Saved cloud session does not match the selected player profile.")
	if result.is_empty():
		result = _make_error_result("ensure_authenticated_session", "No authenticated cloud session is available.")

	_auth_bootstrap_result = result
	_auth_bootstrap_in_progress = false
	if bool(result.get("ok", false)):
		auth_session_ready.emit(get_current_auth_session())
	else:
		_last_auth_error_message = str(result.get("error", "Authentication failed."))
		auth_session_failed.emit(_last_auth_error_message)
	return result

# PRACTICE SCREENSHOT: Client registration flow - sends username/password to the server and stores the returned cloud session.
func sign_up_with_credentials(preferred_username: String, password: String) -> Dictionary:
	var clean_username: String = preferred_username.strip_edges()
	var clean_password: String = password.strip_edges()
	if clean_username.length() < 3:
		return _make_error_result("sign_up_with_credentials", "Username must be at least 3 characters long.")
	if clean_password.length() < PASSWORD_MIN_LENGTH:
		return _make_error_result("sign_up_with_credentials", "Password must be at least %d characters long." % PASSWORD_MIN_LENGTH)
	var response: Dictionary = await _request_auth_json(
		AUTH_SIGNUP_ENDPOINT,
		HTTPClient.METHOD_POST,
		{
			"email": _build_auth_email_from_username(clean_username),
			"password": clean_password,
			"data": {
				"username": clean_username,
				"source": "godot",
				"platform": OS.get_name()
			}
		},
		"sign_up_with_credentials"
	)
	if not bool(response.get("ok", false)):
		return _map_auth_error_result(response, clean_username, true)
	if not _auth_payload_contains_session(response.get("data", {})):
		return _make_error_result(
			"sign_up_with_credentials",
			"Bobux account service did not return a session. %s" % EMAIL_CONFIRMATION_HINT
		)
	var session_result: Dictionary = _apply_auth_response_payload(response, "sign_up_with_credentials")
	if not bool(session_result.get("ok", false)):
		return session_result
	var profile_result: Dictionary = await authenticate_or_create_profile(clean_username, false)
	if not bool(profile_result.get("ok", false)):
		return profile_result
	UserSession.begin_cloud_session(_auth_user_id, str(profile_result.get("username", clean_username)).strip_edges())
	return {
		"ok": true,
		"endpoint": "sign_up_with_credentials",
		"status": int(session_result.get("status", 200)),
		"data": get_current_auth_session()
	}

# PRACTICE SCREENSHOT: Client login flow - authenticates the player and opens the UserSession used by the game.
func sign_in_with_credentials(preferred_username: String, password: String) -> Dictionary:
	var clean_username: String = preferred_username.strip_edges()
	var clean_password: String = password.strip_edges()
	if clean_username.length() < 3:
		return _make_error_result("sign_in_with_credentials", "Username must be at least 3 characters long.")
	if clean_password.is_empty():
		return _make_error_result("sign_in_with_credentials", "Enter your password.")
	var response: Dictionary = await _perform_password_sign_in_request(clean_username, clean_password, "sign_in_with_credentials")
	if not bool(response.get("ok", false)):
		return _map_auth_error_result(response, clean_username, false)
	var session_result: Dictionary = _apply_auth_response_payload(response, "sign_in_with_credentials")
	if not bool(session_result.get("ok", false)):
		return session_result
	var profile_result: Dictionary = await authenticate_or_create_profile(clean_username, false)
	if not bool(profile_result.get("ok", false)):
		return profile_result
	UserSession.begin_cloud_session(_auth_user_id, str(profile_result.get("username", clean_username)).strip_edges())
	return {
		"ok": true,
		"endpoint": "sign_in_with_credentials",
		"status": int(session_result.get("status", 200)),
		"data": get_current_auth_session()
	}

func get_current_auth_session() -> Dictionary:
	return {
		"user_id": _auth_user_id,
		"access_token": _auth_access_token,
		"refresh_token": _auth_refresh_token,
		"expires_at": _auth_expires_at,
		"is_anonymous": _auth_is_anonymous,
		"email": _auth_email,
		"username": get_current_username()
	}

# PRACTICE SCREENSHOT: Profile synchronization - creates or updates the player profile after authentication.
func authenticate_or_create_profile(preferred_username: String = "", allow_generated_username: bool = true) -> Dictionary:
	var auth_result: Dictionary = await ensure_authenticated_session()
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var username: String = _resolve_username(preferred_username)
	var payload: Dictionary = _build_profile_payload(username)
	var response: Dictionary = await _upsert_profile_payload(payload, "authenticate_or_create_profile")
	if _is_unique_username_conflict(response):
		if not allow_generated_username:
			return _make_error_result("authenticate_or_create_profile", "That username is already claimed. Sign in to the original account or choose another username.", ERR_ALREADY_EXISTS)
		payload["username"] = _make_unique_username_variant(username, _auth_user_id)
		response = await _upsert_profile_payload(payload, "authenticate_or_create_profile_retry")
	if bool(response.get("ok", false)):
		var resolved_profile: Dictionary = _normalize_profile_record(response.get("data", {}))
		_current_profile_username = str(resolved_profile.get("username", payload.get("username", username))).strip_edges()
		if not _auth_user_id.is_empty() and not _current_profile_username.is_empty():
			UserSession.begin_cloud_session(_auth_user_id, _current_profile_username)
			UserSession.apply_cloud_profile_payload(resolved_profile.get("avatar_data", {}), resolved_profile.get("inventory_items", []))
			UserSession.apply_avatar_to_game_state()
			UserSession.save_profile()
			_schedule_current_avatar_outfit_refresh(_auth_user_id)
		response["profile_id"] = _auth_user_id
		response["user_id"] = _auth_user_id
		response["username"] = _current_profile_username
		profile_authenticated.emit({
			"id": _auth_user_id,
			"username": _current_profile_username,
			"is_anonymous": _auth_is_anonymous
		})
	return response

func _schedule_current_avatar_outfit_refresh(user_id: String) -> void:
	var clean_user_id := user_id.strip_edges()
	if clean_user_id.is_empty() or _avatar_outfit_refresh_in_flight:
		return
	_avatar_outfit_refresh_in_flight = true
	_avatar_outfit_refresh_user_id = clean_user_id
	call_deferred("_refresh_current_avatar_outfit_async", clean_user_id)

func _refresh_current_avatar_outfit_async(user_id: String) -> void:
	var clean_user_id := user_id.strip_edges()
	if clean_user_id.is_empty():
		_avatar_outfit_refresh_in_flight = false
		_avatar_outfit_refresh_user_id = ""
		return
	if is_inside_tree():
		await get_tree().process_frame
	if _is_shutting_down or clean_user_id != _auth_user_id:
		_avatar_outfit_refresh_in_flight = false
		_avatar_outfit_refresh_user_id = ""
		return
	var avatar_outfit_result: Dictionary = await load_avatar_outfit(clean_user_id)
	if bool(avatar_outfit_result.get("ok", false)) and avatar_outfit_result.get("data", {}) is Dictionary and clean_user_id == _auth_user_id:
		var resolved_avatar_outfit: Dictionary = avatar_outfit_result.get("data", {})
		if not resolved_avatar_outfit.is_empty():
			UserSession.avatar_data = _merge_avatar_outfit_into_session_avatar_data(UserSession.avatar_data, resolved_avatar_outfit)
			UserSession.apply_avatar_to_game_state()
			UserSession.save_profile()
	_avatar_outfit_refresh_in_flight = false
	_avatar_outfit_refresh_user_id = ""

# PRACTICE SCREENSHOT: Map publishing flow - uploads a user-created experience and metadata to the cloud database.
func upload_map_to_cloud(map_data: Dictionary, map_name: String, map_metadata: Dictionary = {}) -> Dictionary:
	if map_data.is_empty():
		var empty_error: Dictionary = _make_error_result("upload_map_to_cloud", "Map data is empty.")
		request_failed.emit("upload_map_to_cloud", str(empty_error.get("error", "")))
		return empty_error

	var ensured_profile: Dictionary = await authenticate_or_create_profile(str(map_metadata.get("owner_name", get_current_username())))
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var map_id: String = _resolve_cloud_map_id(map_name, map_metadata)
	var clean_map_name: String = map_name.strip_edges()
	if clean_map_name.is_empty():
		clean_map_name = "Untitled Experience"
	var expected_owner := str(map_metadata.get("expected_cloud_owner_id", "")).strip_edges()
	var expected_version := str(map_metadata.get("expected_cloud_version_id", map_metadata.get("cloud_version_id", ""))).strip_edges()
	var author := get_current_user_id()
	if author.is_empty() or (not expected_owner.is_empty() and expected_owner != author):
		return _make_error_result("upload_map_to_cloud", "The active account changed. Reopen this map before publishing.", ERR_UNAUTHORIZED, 403)
	var version_id := str(map_metadata.get("studio_upload_version", "")).strip_edges()
	if version_id.is_empty(): version_id = new_map_upload_version()
	if version_id.is_empty() or version_id == expected_version or not version_id.is_valid_identifier():
		return _make_error_result("upload_map_to_cloud", "Could not reserve a unique map version.", ERR_INVALID_DATA)
	var guarded := not expected_version.is_empty()
	var studio_public_write := bool(map_metadata.get("studio_public_write", false))
	if studio_public_write and (expected_owner.is_empty() or str(map_metadata.get("cloud_map_id", "")).strip_edges().is_empty() or not bool(map_metadata.get("is_published", false)) or map_metadata.get("visibility", "public") != "public"):
		return _make_error_result("upload_map_to_cloud", "The public map destination is incomplete.", ERR_INVALID_DATA)
	var cloud_map_data: Dictionary = map_data
	var encoded_map_data: PackedByteArray = await _encode_map_file_async(map_data)
	if encoded_map_data.is_empty():
		return _make_error_result("upload_map_to_cloud", "Map data could not be encoded as JSON.", ERR_CANT_CREATE)
	# The REST server limits PATCH bodies to 256 KiB. Reserve space for
	# the thumbnail, UTF-8 metadata and the request envelope.
	var inline_limit := 192 * 1024 if guarded else MAX_INLINE_CLOUD_MAP_DATA_BYTES
	if encoded_map_data.size() > 128 * 1024 * 1024:
		return _make_error_result("upload_map_to_cloud", "The map exceeds the 128 MiB document limit.", ERR_INVALID_DATA, 413)
	if author != get_current_user_id():
		return _make_error_result("upload_map_to_cloud", "The active account changed.", ERR_UNAUTHORIZED, 403)
	if encoded_map_data.size() > inline_limit:
		var map_data_upload: Dictionary = await _upload_map_data_payload(map_id, version_id, encoded_map_data)
		if not bool(map_data_upload.get("ok", false)):
			return map_data_upload
		var uploaded_asset: Dictionary = map_data_upload.get("asset", {}) if map_data_upload.get("asset", {}) is Dictionary else {}
		var external_url: String = str(uploaded_asset.get("public_url", "")).strip_edges()
		if external_url.is_empty():
			return _make_error_result("upload_map_to_cloud", "Map data storage upload did not return a public URL.")
		cloud_map_data = {
			EXTERNAL_MAP_DATA_URL_KEY: external_url,
			EXTERNAL_MAP_DATA_SIZE_KEY: encoded_map_data.size(),
			EXTERNAL_MAP_DATA_SHA256_KEY: _sha256_bytes(encoded_map_data),
			"__bobux_external_map_data_version": 1
		}
	encoded_map_data = PackedByteArray()
	var payload: Dictionary = {
		"id": map_id,
		"name": clean_map_name,
		"owner_id": _auth_user_id,
		"owner_name": str(ensured_profile.get("username", get_current_username())).strip_edges(),
		"data": cloud_map_data,
		"updated_at": Time.get_datetime_string_from_system(true, true),
		"cloud_version_id": version_id,
		"description": map_metadata.get("description", ""),
		"thumbnail": map_metadata.get("thumbnail", ""),
		"is_published": bool(map_metadata.get("is_published", true)),
		"visibility": str(map_metadata.get("visibility", "public")) if bool(map_metadata.get("is_published", true)) else "private"
	}

	var endpoint := "%s?on_conflict=id" % maps_endpoint
	var method := HTTPClient.METHOD_POST
	var prefer := "Prefer: resolution=merge-duplicates,return=representation"
	var create_only := not guarded
	if create_only:
		# A fresh Studio release must never merge into a competing reservation.
		endpoint = maps_endpoint
		prefer = "Prefer: return=representation"
	if guarded:
		# The server holds the map mutation lock while filtering the previous
		# version. Zero returned rows means another writer won. Never upsert.
		endpoint = "%s?id=eq.%s&owner_id=eq.%s&cloud_version_id=eq.%s" % [
			maps_endpoint, map_id.uri_encode(), author.uri_encode(), expected_version.uri_encode()]
		if studio_public_write:
			# Guard audience under the same lock as owner and revision. A map
			# made private while uploading must not be re-published by this edit.
			endpoint += "&is_published=eq.true&visibility=eq.public"
		method = HTTPClient.METHOD_PATCH
		prefer = "Prefer: return=representation"
		payload.erase("id")
		payload.erase("owner_id")

	var write_headers := PackedStringArray([prefer])
	if create_only:
		write_headers.append("If-None-Match: *")
	var response: Dictionary = {}
	for attempt in 3:
		if author != get_current_user_id():
			return _make_error_result("upload_map_to_cloud", "The active account changed.", ERR_UNAUTHORIZED, 403)
		response = await _request_json(endpoint, method, payload, "upload_map_to_cloud",
			write_headers, true, HTTP_UPLOAD_TIMEOUT_SECONDS)
		if create_only and int(response.get("status", 0)) == 412:
			# The first response may have been lost. Only the exact version
			# counts as success. Never follow a failed create with an upsert.
			var confirmed_create := await _recover_uploaded_map_after_timeout(map_id, author, version_id, "")
			if confirmed_create.get("ok", false):
				response = confirmed_create
				break
			return _make_error_result("upload_map_to_cloud", "The reserved place already exists. Reopen it or choose Publish As.", ERR_BUSY, 409)
		if response.get("ok", false):
			var rows := _extract_array_payload(response.get("data"))
			if rows.is_empty() and guarded:
				if attempt > 0:
					var verified := await _recover_uploaded_map_after_timeout(map_id, author, version_id, expected_version)
					if verified.get("ok", false):
						response = verified
						break
				return _make_error_result("upload_map_to_cloud", "A newer cloud version exists. Reopen it or use Publish As.", ERR_BUSY, 409)
			if not _upload_acknowledged(rows, map_id, author, version_id):
				return _make_error_result("upload_map_to_cloud", "The cloud did not confirm the intended owner, place and version. Check your maps before retrying.", ERR_INVALID_DATA)
			break
		if not _is_retryable_http_error(response):
			break
		if _is_recoverable_transport_error(response) or int(response.get("status", 0)) in [408, 500, 502, 503, 504]:
			var recovered := await _recover_uploaded_map_after_timeout(map_id, author, version_id, expected_version)
			if recovered.get("ok", false) or int(recovered.get("status", 0)) == 409:
				response = recovered
				break
		if attempt < 2:
			await get_tree().create_timer(0.6 + float(attempt) * 0.45).timeout
	if response.get("ok", false): map_uploaded.emit(response)
	return response

func _upload_acknowledged(rows: Array, map_id: String, author: String, version_id: String) -> bool:
	if rows.size() != 1 or not rows[0] is Dictionary: return false
	var record: Dictionary = rows[0]
	return record.get("id") == map_id and record.get("owner_id") == author and record.get("cloud_version_id") == version_id

# Map assets are immutable by content digest and map documents by revision.
# Retry only transient storage failures, not permission or validation errors.
func _send_map_storage_upload(upload_url: String, public_url: String, bytes: PackedByteArray, operation: String,
		headers: PackedStringArray, seconds: float, attempts: int, immutable: bool) -> Dictionary:
	var author := _auth_user_id
	var epoch := _auth_operation_epoch
	var limit := maxi(1, attempts)
	var result: Dictionary = {}
	for attempt in limit:
		if author != _auth_user_id or epoch != _auth_operation_epoch:
			return _make_error_result(operation, "The active account changed. Upload stopped.", ERR_UNAUTHORIZED, 403)
		result = await _request_http_bytes(upload_url, HTTPClient.METHOD_POST, bytes, operation, headers, maxf(seconds, 1.0))
		if result.get("ok", false): return result
		var interrupted := _is_recoverable_transport_error(result)
		if not interrupted and (not immutable or not _is_retryable_http_error(result) or attempt + 1 == limit):
			return result
		await get_tree().create_timer(STORAGE_ASSET_RETRY_BASE_SECONDS + float(attempt) * 0.65).timeout
		if author != _auth_user_id or epoch != _auth_operation_epoch:
			return _make_error_result(operation, "The active account changed. Upload stopped.", ERR_UNAUTHORIZED, 403)
		if interrupted:
			var verified := await _verify_uploaded_asset(public_url)
			if verified.get("ok", false): return verified
	return result

func _upload_map_data_payload(map_id: String, version_id: String, bytes: PackedByteArray) -> Dictionary:
	if map_id.strip_edges().is_empty() or bytes.is_empty():
		return _make_error_result("upload_map_data_payload", "Map id or map data is empty.")
	var author := _auth_user_id
	var auth_result: Dictionary = await _ensure_data_api_session("upload_map_data_payload")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if not author.is_empty() and author != _auth_user_id:
		return _make_error_result("upload_map_data_payload", "The active account changed.", ERR_UNAUTHORIZED, 403)
	var safe_version: String = _sanitize_storage_segment(version_id)
	if safe_version.is_empty():
		safe_version = str(Time.get_unix_time_from_system())
	var relative_name := "map_data/%s.json" % safe_version
	var object_path: String = "%s/%s/%s" % [
		_sanitize_storage_segment(_auth_user_id),
		_sanitize_storage_segment(map_id),
		relative_name
	]
	var upload_url: String = "%s/storage/v1/object/%s/%s" % [
		project_url.trim_suffix("/"),
		MAP_ASSET_BUCKET.uri_encode(),
		object_path
	]
	var public_url: String = "%s/storage/v1/object/public/%s/%s" % [
		project_url.trim_suffix("/"),
		MAP_ASSET_BUCKET.uri_encode(),
		object_path
	]
	var headers := PackedStringArray([
		"Accept: application/json",
		"Content-Type: application/json",
		"apikey: %s" % _get_storage_api_key(),
		"Authorization: Bearer %s" % _auth_access_token,
		"cache-control: no-cache",
		"x-upsert: true"
	])
	var result := await _send_map_storage_upload(upload_url, public_url, bytes, "upload_map_data_payload",
		headers, HTTP_UPLOAD_TIMEOUT_SECONDS, 3, true)
	if not bool(result.get("ok", false)):
		return result
	result["asset"] = {
		"relative_file": relative_name,
		"storage_path": object_path,
		"public_url": public_url,
		"mime_type": "application/json",
		"size": bytes.size()
	}
	return result

# PRACTICE SCREENSHOT: Map asset upload flow - stores external files such as thumbnails and map media in server storage.
func upload_map_asset_file(map_id: String, relative_file_name: String, absolute_path: String, mime_type: String = "", timeout_seconds: float = HTTP_UPLOAD_TIMEOUT_SECONDS, max_attempts: int = STORAGE_ASSET_UPLOAD_MAX_ATTEMPTS) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	var clean_relative_name: String = _sanitize_storage_relative_path(relative_file_name)
	if clean_map_id.is_empty() or clean_relative_name.is_empty():
		return _make_error_result("upload_map_asset_file", "Map id or asset path is empty.")
	if not FileAccess.file_exists(absolute_path):
		return _make_error_result("upload_map_asset_file", "Asset file does not exist: %s" % absolute_path)
	var author := _auth_user_id
	var auth_result: Dictionary = await _ensure_data_api_session("upload_map_asset_file")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if not author.is_empty() and author != _auth_user_id:
		return _make_error_result("upload_map_asset_file", "The active account changed.", ERR_UNAUTHORIZED, 403)
	var file := FileAccess.open(absolute_path, FileAccess.READ)
	if file == null:
		return _make_error_result("upload_map_asset_file", "Could not open asset file: %s" % absolute_path)
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	if bytes.is_empty():
		return _make_error_result("upload_map_asset_file", "Asset file is empty: %s" % absolute_path)
	var object_path: String = "%s/%s/%s" % [
		_sanitize_storage_segment(_auth_user_id),
		_sanitize_storage_segment(clean_map_id),
		clean_relative_name
	]
	var upload_url: String = "%s/storage/v1/object/%s/%s" % [
		project_url.trim_suffix("/"),
		MAP_ASSET_BUCKET.uri_encode(),
		object_path
	]
	var public_url: String = "%s/storage/v1/object/public/%s/%s" % [
		project_url.trim_suffix("/"),
		MAP_ASSET_BUCKET.uri_encode(),
		object_path
	]
	var expected_digest := preload("res://addons/roblox_runtime/published_asset_links.gd").media_digest(public_url)
	if not expected_digest.is_empty() and _sha256_bytes(bytes) != expected_digest:
		return _make_error_result("upload_map_asset_file", "The local file changed during publication. Save and try again.", ERR_INVALID_DATA, 409)
	var content_type: String = mime_type.strip_edges()
	if content_type.is_empty():
		content_type = _guess_mime_type(clean_relative_name)
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: %s" % content_type,
		"apikey: %s" % _get_storage_api_key(),
		"Authorization: Bearer %s" % _auth_access_token,
		"cache-control: 3600",
		"x-upsert: true"
	])
	var result := await _send_map_storage_upload(upload_url, public_url, bytes, "upload_map_asset_file",
		headers, timeout_seconds, max_attempts, not expected_digest.is_empty())
	if not bool(result.get("ok", false)):
		return result
	result["asset"] = {
		"relative_file": clean_relative_name,
		"storage_path": object_path,
		"public_url": public_url,
		"mime_type": content_type,
		"size": bytes.size()
	}
	return result

func upload_model_asset_file(model_id: String, relative_file_name: String, absolute_path: String, mime_type: String = "", timeout_seconds: float = HTTP_UPLOAD_TIMEOUT_SECONDS, max_attempts: int = STORAGE_ASSET_UPLOAD_MAX_ATTEMPTS) -> Dictionary:
	return await _upload_storage_asset_file(MODEL_ASSET_BUCKET, model_id, relative_file_name, absolute_path, mime_type, "upload_model_asset_file", timeout_seconds, max_attempts)

func upload_avatar_item_file(item_id: String, relative_file_name: String, absolute_path: String, mime_type: String = "", timeout_seconds: float = HTTP_UPLOAD_TIMEOUT_SECONDS, max_attempts: int = STORAGE_ASSET_UPLOAD_MAX_ATTEMPTS) -> Dictionary:
	return await _upload_storage_asset_file(AVATAR_ITEM_BUCKET, item_id, relative_file_name, absolute_path, mime_type, "upload_avatar_item_file", timeout_seconds, max_attempts)

func _upload_storage_asset_file(bucket: String, owner_object_id: String, relative_file_name: String, absolute_path: String, mime_type: String, request_name: String, timeout_seconds: float, max_attempts: int) -> Dictionary:
	var clean_object_id: String = owner_object_id.strip_edges()
	var clean_relative_name: String = _sanitize_storage_relative_path(relative_file_name)
	if clean_object_id.is_empty() or clean_relative_name.is_empty():
		return _make_error_result(request_name, "Object id or asset path is empty.")
	if not FileAccess.file_exists(absolute_path):
		return _make_error_result(request_name, "Asset file does not exist: %s" % absolute_path)
	var auth_result: Dictionary = await _ensure_data_api_session(request_name)
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var file := FileAccess.open(absolute_path, FileAccess.READ)
	if file == null:
		return _make_error_result(request_name, "Could not open asset file: %s" % absolute_path)
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	if bytes.is_empty():
		return _make_error_result(request_name, "Asset file is empty: %s" % absolute_path)
	var object_path: String = "%s/%s/%s" % [
		_sanitize_storage_segment(_auth_user_id),
		_sanitize_storage_segment(clean_object_id),
		clean_relative_name
	]
	var upload_url: String = "%s/storage/v1/object/%s/%s" % [
		project_url.trim_suffix("/"),
		bucket.uri_encode(),
		object_path
	]
	var public_url: String = "%s/storage/v1/object/public/%s/%s" % [
		project_url.trim_suffix("/"),
		bucket.uri_encode(),
		object_path
	]
	var content_type: String = mime_type.strip_edges()
	if content_type.is_empty():
		content_type = _guess_mime_type(clean_relative_name)
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: %s" % content_type,
		"apikey: %s" % _get_storage_api_key(),
		"Authorization: Bearer %s" % _auth_access_token,
		"cache-control: 3600",
		"x-upsert: true"
	])
	var result: Dictionary = {}
	for attempt in range(maxi(max_attempts, 1)):
		result = await _request_http_bytes(upload_url, HTTPClient.METHOD_POST, bytes, request_name, headers, maxf(timeout_seconds, 1.0))
		if bool(result.get("ok", false)):
			break
		if _is_recoverable_transport_error(result):
			await get_tree().create_timer(STORAGE_ASSET_RETRY_BASE_SECONDS + float(attempt) * 0.65).timeout
			var verify_result: Dictionary = await _verify_uploaded_asset(public_url)
			if bool(verify_result.get("ok", false)):
				result = verify_result
				break
			continue
		break
	if not bool(result.get("ok", false)):
		return result
	result["asset"] = {
		"relative_file": clean_relative_name,
		"storage_path": object_path,
		"public_url": public_url,
		"mime_type": content_type,
		"size_bytes": bytes.size()
	}
	return result

func _verify_uploaded_asset(public_url: String) -> Dictionary:
	if public_url.strip_edges().is_empty():
		return _make_error_result("verify_map_asset_file", "Asset URL is empty.")
	var headers: PackedStringArray = PackedStringArray(["Accept: */*"])
	if public_url.get_extension().to_lower() == "json" and not _safe_cloud_media_url(public_url, true).is_empty():
		_authorize_map_file(public_url, headers, false)
	var result: Dictionary = await _request_http_bytes(public_url, HTTPClient.METHOD_HEAD, PackedByteArray(), "verify_map_asset_file", headers, 12.0)
	if bool(result.get("ok", false)):
		return result
	if int(result.get("status", 0)) == 405:
		headers.append("Range: bytes=0-0")
		return await _request_http_bytes(public_url, HTTPClient.METHOD_GET, PackedByteArray(), "verify_map_asset_file", headers, 12.0)
	return result

func download_map_asset_file(asset_url: String, target_path: String) -> Dictionary:
	return await _download_file_to_path(asset_url, target_path)

func download_map_from_cloud(map_id: String, use_service_role: bool = false) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		var empty_error: Dictionary = _make_error_result("download_map_from_cloud", "Map id is empty.")
		request_failed.emit("download_map_from_cloud", str(empty_error.get("error", "")))
		return empty_error

	var endpoint: String = "%s?select=id,name,owner_id,owner_name,description,thumbnail,cloud_version_id,updated_at,data&id=eq.%s&limit=1" % [
		maps_endpoint,
		clean_map_id.uri_encode()
	]
	var response: Dictionary = {}
	if use_service_role:
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "download_map_from_cloud", PackedStringArray(), true)
	else:
		response = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "download_map_from_cloud", PackedStringArray(), true)
	if bool(response.get("ok", false)):
		response = await _hydrate_external_map_data_response(response, use_service_role)
	if bool(response.get("ok", false)):
		map_downloaded.emit(clean_map_id, response)
	return response

func _hydrate_external_map_data_response(response: Dictionary, use_service_role: bool) -> Dictionary:
	var rows: Array = _extract_array_payload(response.get("data", []))
	if rows.is_empty():
		return response
	var hydrated_rows: Array = []
	for row_variant in rows:
		if not (row_variant is Dictionary):
			hydrated_rows.append(row_variant)
			continue
		var row: Dictionary = (row_variant as Dictionary).duplicate(false)
		var descriptor: Dictionary = row.get("data", {}) if row.get("data", {}) is Dictionary else {}
		var source_url: String = str(descriptor.get(EXTERNAL_MAP_DATA_URL_KEY, "")).strip_edges()
		var external_url := _safe_cloud_media_url(source_url, true)
		if not source_url.is_empty() and external_url.is_empty():
			return _make_error_result("download_external_map_data", "Адрес файла карты не подтверждён.")
		if external_url.is_empty():
			hydrated_rows.append(row)
			continue
		var expected_size: int = int(descriptor.get(EXTERNAL_MAP_DATA_SIZE_KEY, 0))
		var expected_hash: String = str(descriptor.get(EXTERNAL_MAP_DATA_SHA256_KEY, "")).strip_edges()
		var decoded_map := await _download_external_map_json(external_url, expected_size, expected_hash, use_service_role)
		if not bool(decoded_map.get("ok", false)):
			return decoded_map
		row["data"] = decoded_map.get("data", {})
		preload("res://addons/roblox_runtime/published_asset_links.gd").restore(row.data, external_url)
		hydrated_rows.append(row)
	response["data"] = hydrated_rows
	return response

func _encode_map_file_async(data: Dictionary) -> PackedByteArray:
	if DirAccess.make_dir_recursive_absolute(MAP_TRANSFER_PATH) != OK:
		return PackedByteArray()
	var path := MAP_TRANSFER_PATH.path_join("%d-%d-%d.publish.part" % [OS.get_process_id(), get_instance_id(), Time.get_ticks_usec()])
	_map_transfer_paths[path] = true
	var encode := _encode_map_file.bind(data, path)
	var worker := Thread.new()
	var result: Variant
	if worker.start(encode) == OK:
		while worker.is_alive():
			await get_tree().process_frame
		result = worker.wait_to_finish()
	else:
		result = encode.call()
	_map_transfer_paths.erase(path)
	return result if result is PackedByteArray else PackedByteArray()

static func _encode_map_file(data: Dictionary, path: String) -> PackedByteArray:
	if not bool(MapJson.write_document(path, data).get("ok", false)):
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	return bytes

func _download_external_map_json(url: String, expected_size: int, expected_hash: String, use_service_role: bool) -> Dictionary:
	const ENDPOINT := "download_external_map_data"
	var directory_error := DirAccess.make_dir_recursive_absolute(MAP_TRANSFER_PATH)
	if directory_error != OK:
		return _make_error_result(ENDPOINT, "Could not create map download directory.", directory_error)
	var stage := MAP_TRANSFER_PATH.path_join("%d-%d-%d.json.part" % [OS.get_process_id(), get_instance_id(), Time.get_ticks_usec()])
	_map_transfer_paths[stage] = true
	var headers := PackedStringArray(["Accept: application/json", "Cache-Control: no-cache"])
	url = _authorize_map_file(url, headers, use_service_role)
	# Godot 4.7 also checks the encoded Content-Length against this limit.
	# Allow gzip overhead here and verify the exact decoded length below.
	const MAX_HTTP_BODY_LIMIT := 0x7fffffff
	var max_bytes := -1
	if expected_size > 0 and expected_size <= MAX_HTTP_BODY_LIMIT:
		max_bytes = mini(MAX_HTTP_BODY_LIMIT, expected_size + (expected_size >> 10) + 64 * 1024)
	var result := await _request_file(url, stage, ENDPOINT, headers, HTTP_MAP_DATA_IDLE_TIMEOUT_SECONDS, max_bytes, HTTP_MAP_DATA_CHUNK_SIZE, true)
	if bool(result.get("ok", false)) and int(result.get("status", 0)) == 206:
		result = _make_error_result(ENDPOINT, "The server returned only part of the map.", ERR_FILE_CORRUPT, 206)
	elif bool(result.get("ok", false)):
		var read_map := _read_verified_map_file.bind(stage, expected_size, expected_hash)
		var worker := Thread.new()
		if worker.start(read_map) == OK:
			while worker.is_alive():
				await get_tree().process_frame
			result = worker.wait_to_finish()
		else:
			result = read_map.call()
	elif int(result.get("error_code", -1)) == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED and int(result.get("status", 0)) in [0, 200]:
		result = _make_error_result(ENDPOINT, "Downloaded map data size does not match the published version.", ERR_FILE_CORRUPT)
	DirAccess.remove_absolute(stage)
	_map_transfer_paths.erase(stage)
	return result

static func _read_verified_map_file(path: String, expected_size: int, expected_hash: String) -> Dictionary:
	const ENDPOINT := "download_external_map_data"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _make_error_result(ENDPOINT, "Could not read downloaded map data.", FileAccess.get_open_error())
	var actual_size := file.get_length()
	if expected_size > 0 and actual_size != expected_size:
		return _make_error_result(ENDPOINT, "Downloaded map data size does not match the published version.", ERR_FILE_CORRUPT)
	if not expected_hash.is_empty() and FileAccess.get_sha256(path) != expected_hash:
		return _make_error_result(ENDPOINT, "Downloaded map data checksum is invalid.", ERR_FILE_CORRUPT)
	var parsed: Variant = MapJson.read_dictionary(file, true)
	file.close()
	if not parsed is Dictionary:
		return _make_error_result(ENDPOINT, "Published map data is not valid JSON.", ERR_PARSE_ERROR)
	return {"ok": true, "data": parsed}

static func _sha256_bytes(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK:
		return ""
	hashing.update(bytes)
	return hashing.finish().hex_encode()

func _is_http_timeout_error(response: Dictionary) -> bool:
	return not bool(response.get("ok", false)) \
		and int(response.get("error_code", -1)) == HTTPRequest.RESULT_TIMEOUT \
		and int(response.get("status", -1)) == 0

func _is_recoverable_transport_error(response: Dictionary) -> bool:
	if bool(response.get("ok", false)):
		return false
	var status_code: int = int(response.get("status", -1))
	if status_code != 0:
		return false
	var transport_code: int = int(response.get("error_code", -1))
	return transport_code == HTTPRequest.RESULT_TIMEOUT \
		or transport_code == HTTPRequest.RESULT_CANT_CONNECT \
		or transport_code == HTTPRequest.RESULT_CANT_RESOLVE \
		or transport_code == HTTPRequest.RESULT_CONNECTION_ERROR \
		or transport_code == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR

func _is_retryable_http_error(response: Dictionary) -> bool:
	if _is_recoverable_transport_error(response):
		return true
	var status_code: int = int(response.get("status", 0))
	return status_code == 408 or status_code == 425 or status_code == 429 or status_code == 500 or status_code == 502 or status_code == 503 or status_code == 504

func _recover_uploaded_map_after_timeout(map_id: String, author: String, version_id: String, previous: String) -> Dictionary:
	await get_tree().create_timer(0.75).timeout
	if author != get_current_user_id():
		return _make_error_result("upload_map_to_cloud", "The active account changed.", ERR_UNAUTHORIZED, 409)
	var verified := await fetch_editable_map_metadata(map_id)
	if verified.get("ok", false):
		var rows := _extract_array_payload(verified.get("data"))
		if _upload_acknowledged(rows, map_id, author, version_id):
			verified["endpoint"] = "upload_map_to_cloud"
			verified["recovered_from_timeout"] = true
			return verified
		if not rows.is_empty() and (previous.is_empty() or not _upload_acknowledged(rows, map_id, author, previous)):
			return _make_error_result("upload_map_to_cloud", "A different cloud revision exists. Reopen it or use Publish As.", ERR_BUSY, 409)
	return _make_error_result("upload_map_to_cloud", "The upload could not yet be verified.", HTTPRequest.RESULT_TIMEOUT)

func download_map_with_cache(map_id: String, cloud_version_id: String = "", fallback_name: String = "Cloud Map", use_service_role: bool = false, keep_document: bool = false) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		return _make_error_result("download_map_with_cache", "Map id is empty.")
	if clean_map_id.to_lower() == "classic":
		return {
			"ok": true,
			"folder": "res://maps/classic",
			"from_cache": true,
			"cloud_version_id": ""
		}

	var cache_path := CACHE_ROOT_PATH.path_join(_sanitize_cache_key(clean_map_id))
	while _map_cache_writes.has(cache_path):
		await get_tree().process_frame
	var cached_folder: String = get_cached_map_folder(clean_map_id, cloud_version_id)
	if not cached_folder.is_empty():
		var cached_prefetch: Dictionary = await _ensure_cached_map_visual_assets(cached_folder, cloud_version_id, null, true)
		if not bool(cached_prefetch.get("ok", false)):
			return _make_error_result("download_map_with_cache", "Required map geometry could not be downloaded.")
		return {
			"ok": true,
			"folder": cached_folder,
			"from_cache": true,
			"cloud_version_id": cloud_version_id,
			"asset_prefetch": cached_prefetch
		}

	var response: Dictionary = await download_map_from_cloud(clean_map_id, use_service_role)
	if not bool(response.get("ok", false)):
		return response

	var record: Dictionary = _normalize_cloud_map_record(response.get("data", {}))
	if record.is_empty():
		return _make_error_result("download_map_with_cache", "Cloud map response did not include a usable record.")

	var resolved_version: String = _extract_cloud_version_id(record, cloud_version_id)
	var map_data := _prepare_map_data_for_cache(record.get("map_data", record.get("data", {})))
	var folder: String = await _store_cached_map_record(clean_map_id, resolved_version, fallback_name, record, map_data)
	if folder.is_empty():
		return _make_error_result("download_map_with_cache", "Could not cache map locally.")

	var visual_prefetch: Dictionary = await _ensure_cached_map_visual_assets(folder, resolved_version, map_data, true)
	if not bool(visual_prefetch.get("ok", false)):
		return _make_error_result("download_map_with_cache", "Required map geometry could not be downloaded.")
	var result := {
		"ok": true,
		"folder": folder,
		"from_cache": false,
		"data": record,
		"cloud_version_id": resolved_version,
		"asset_prefetch": visual_prefetch
	}
	if keep_document:
		result["map_document"] = map_data
	return result

func get_cached_map_folder(map_id: String, cloud_version_id: String = "") -> String:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		return ""
	var folder: String = CACHE_ROOT_PATH.path_join(_sanitize_cache_key(clean_map_id))
	var map_path: String = folder.path_join("map_data.json")
	var meta_path: String = folder.path_join("meta.json")
	var version_path: String = folder.path_join("version.txt")
	if _map_cache_writes.has(folder) or not FileAccess.file_exists(map_path) or not FileAccess.file_exists(meta_path):
		return ""
	if _get_file_size_bytes(map_path) > MAX_LEGACY_CACHED_MAP_JSON_BYTES:
		var index := _read_committed_map_cache_index(folder)
		if index.is_empty():
			_print_cache_refresh_once(clean_map_id, "unverified_large_cache", "has an older large cache; refreshing its local package.")
			return ""
		if not cloud_version_id.strip_edges().is_empty() and str(index.get("cloud_version_id", "")) != cloud_version_id.strip_edges():
			return ""
	# Do not parse every cached map on lobby startup just to detect legacy inline
	# blobs. That check walks large map JSON files and was freezing accounts with
	# many cached experiences after login. Heavy maps are still rejected by the
	# size guard above; older inline caches are cleaned lazily when a map is
	# explicitly refreshed or re-downloaded.
	if cloud_version_id.strip_edges().is_empty():
		return folder
	if not FileAccess.file_exists(version_path):
		return ""
	var version_file: FileAccess = FileAccess.open(version_path, FileAccess.READ)
	if version_file == null:
		return ""
	var stored_version: String = version_file.get_as_text().strip_edges()
	version_file.close()
	return folder if stored_version == cloud_version_id.strip_edges() else ""

func _print_cache_refresh_once(map_id: String, reason_key: String, message: String) -> void:
	var dedupe_key := "%s|%s" % [map_id, reason_key]
	if _reported_cache_refresh_reasons.has(dedupe_key):
		return
	_reported_cache_refresh_reasons[dedupe_key] = true
	print("[CloudAPI] Cached map '%s' %s" % [map_id, message])

var _published_map_fetches: Dictionary = {}

func fetch_published_maps(limit: int = 20) -> Dictionary:
	var key := str(limit)
	if _published_map_fetches.has(key):
		var pending: Dictionary = _published_map_fetches[key]
		while not pending["done"]: await get_tree().process_frame
		return pending["response"].duplicate(true)
	var pending := {"done": false, "response": {}}
	_published_map_fetches[key] = pending
	var response: Dictionary = await _fetch_published_map_pages("", limit, "fetch_published_maps")
	if bool(response.get("ok", false)):
		var maps: Array = _dedupe_published_maps_by_id(_extract_array_payload(response.get("data", [])))
		response["data"] = maps
		published_maps_fetched.emit(maps)
	pending["response"] = response
	pending["done"] = true
	_published_map_fetches.erase(key)
	return response

func fetch_published_maps_for_owner(owner_user_id: String, limit: int = 20) -> Dictionary:
	var clean_owner_user_id: String = owner_user_id.strip_edges()
	if clean_owner_user_id.is_empty():
		return {
			"ok": true,
			"endpoint": "fetch_published_maps_for_owner",
			"status": 200,
			"data": []
		}
	var response: Dictionary = await _fetch_published_map_pages("&owner_id=eq." + clean_owner_user_id.uri_encode(), limit, "fetch_published_maps_for_owner")
	if bool(response.get("ok", false)):
		response["data"] = _dedupe_published_maps_by_id(_extract_array_payload(response.get("data", [])))
	return response

# Studio must not reuse the Discovery list: it deduplicates by title and
# omits privacy fields. No scene documents or media are fetched for this list.
func fetch_studio_publish_destinations() -> Dictionary:
	var operation := "fetch_studio_publish_destinations"
	var author := get_current_user_id()
	if author.is_empty():
		return _make_error_result(operation, "Sign in to Bobux before choosing a destination.", ERR_UNAUTHORIZED, 401)
	var auth: Dictionary = await _ensure_data_api_session(operation)
	if not auth.get("ok", false):
		return auth
	if get_current_user_id() != author:
		return _make_error_result(operation, "The active account changed. Refresh your maps.", ERR_UNAUTHORIZED, 403)
	var filter := "&owner_id=eq." + author.uri_encode() + "&visibility=eq.public"
	return await _fetch_published_map_pages(filter, -1, operation, author)

func _fetch_published_map_pages(filter: String, limit: int, operation: String, studio_owner: String = "") -> Dictionary:
	# A full Games list uses limit=-1. Keep each response small and metadata-only
	# instead of either downloading the map scenes or silently keeping page one.
	var maps: Array = []
	var seen: Dictionary = {}
	var offset := 0
	var fields := "id,name,owner_id,owner_name,description,thumbnail,cloud_version_id,updated_at,likes_count,visits_count"
	if not studio_owner.is_empty():
		fields = "id,name,owner_id,description,thumbnail,cloud_version_id,updated_at,is_published,visibility"
	while limit < 0 or maps.size() < maxi(limit, 1):
		if not studio_owner.is_empty() and get_current_user_id() != studio_owner:
			return _make_error_result(operation, "The active account changed. Refresh your maps.", ERR_UNAUTHORIZED, 403)
		var page_size := 100 if limit < 0 else mini(100, maxi(limit, 1) - maps.size())
		var query := "%s?select=%s&is_published=eq.true%s&order=updated_at.desc,id.asc&limit=%d&offset=%d" % [maps_endpoint, fields, filter, page_size, offset]
		var response: Dictionary = await _request_json_with_retries(query, HTTPClient.METHOD_GET, null, operation, PackedStringArray(), true, HTTP_REQUEST_TIMEOUT_SECONDS, HTTP_READ_RETRY_ATTEMPTS)
		if not bool(response.get("ok", false)): return response
		var page := _extract_array_payload(response.get("data", []))
		var added := 0
		for record in page:
			if not (record is Dictionary): continue
			var record_id := str(record.get("id", record.get("map_id", ""))).strip_edges()
			if record_id.is_empty() or seen.has(record_id): continue
			seen[record_id] = true
			maps.append(record)
			added += 1
		if page.size() < page_size: break
		if added == 0: return _make_error_result(operation, "Server did not advance the published map page. Try refreshing.")
		offset += page.size()
		await get_tree().process_frame
	return {"ok": true, "endpoint": operation, "status": 200, "data": maps}

# Unlike the public listing, this also verifies the author's private drafts.
# Do not request the (potentially large) map document for a version check.
func fetch_editable_map_metadata(map_id: String) -> Dictionary:
	if map_id.strip_edges().is_empty():
		return _make_error_result("fetch_editable_map_metadata", "Map id is empty.")
	var query := "%s?select=id,name,owner_id,description,thumbnail,cloud_version_id,updated_at,is_published,visibility&id=eq.%s&limit=1" % [
		maps_endpoint, map_id.strip_edges().uri_encode()]
	return await _request_json_with_retries(query, HTTPClient.METHOD_GET, null, "fetch_editable_map_metadata")

func fetch_published_map_metadata(map_id: String) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		return _make_error_result("fetch_published_map_metadata", "Map id is empty.")
	var query: String = "%s?select=id,name,owner_id,owner_name,thumbnail,cloud_version_id,updated_at,likes_count,visits_count,is_published&id=eq.%s&is_published=eq.true&limit=1" % [
		maps_endpoint,
		clean_map_id.uri_encode()
	]
	return await _request_json_with_retries(query, HTTPClient.METHOD_GET, null, "fetch_published_map_metadata", PackedStringArray(), true, HTTP_REQUEST_TIMEOUT_SECONDS, 1)

func fetch_room_account_ticket(room_id: String, challenge: String) -> Dictionary:
	if not has_authenticated_session(): return {}
	return await _request_authenticated_auth_json("/runtime/v1/room-account", HTTPClient.METHOD_POST,
		{"room_id": room_id, "challenge": challenge}, "room_account", 5.0)

func resolve_runtime_place(reference: String) -> Dictionary:
	return await _request_auth_json("/runtime/v1/places/" + reference.uri_encode(), HTTPClient.METHOD_GET, null, "runtime_place", 8.0)

func fetch_runtime_group(path: String) -> Dictionary:
	return await _request_auth_json("/runtime/v1/" + path, HTTPClient.METHOD_GET, null, "runtime_group", 8.0)

func increment_map_visits(map_id: String, current_visits: int = 0) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		return _make_error_result("increment_map_visits", "Map id is empty.")
	var rpc_response: Dictionary = await _request_json_with_retries(
		"/rpc/increment_map_visit",
		HTTPClient.METHOD_POST,
		{"target_id": clean_map_id},
		"increment_map_visits",
		PackedStringArray(),
		false
	)
	# The server owns counters. A client-side PATCH based on a stale card value
	# could overwrite newer visits and made the number appear to go backwards.
	return rpc_response

func like_map(map_id: String, current_likes: int = 0) -> Dictionary:
	var clean_map_id: String = map_id.strip_edges()
	if clean_map_id.is_empty():
		return _make_error_result("like_map", "Map id is empty.")
	var rpc_response: Dictionary = await like_catalog_asset("map", clean_map_id)
	# Likes are idempotent per authenticated user and authoritative on the API.
	# Never fall back to an unaudited absolute counter write from the client.
	return rpc_response

func resolve_cloud_map_id_for_name(map_name: String, map_metadata: Dictionary = {}) -> String:
	return _resolve_cloud_map_id(map_name, map_metadata)

func find_own_published_map_by_name(map_name: String) -> Dictionary:
	var clean_map_name: String = map_name.strip_edges()
	if clean_map_name.is_empty():
		return _make_error_result("find_own_published_map_by_name", "Map name is empty.")
	var auth_result: Dictionary = await _ensure_data_api_session("find_own_published_map_by_name")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var query: String = "%s?select=id,name,owner_id,owner_name,description,thumbnail,cloud_version_id,updated_at,likes_count,visits_count&owner_id=eq.%s&name=eq.%s&is_published=eq.true&order=updated_at.desc&limit=1" % [
		maps_endpoint,
		_auth_user_id.uri_encode(),
		clean_map_name.uri_encode()
	]
	var response: Dictionary = await _request_json_with_retries(
		query,
		HTTPClient.METHOD_GET,
		null,
		"find_own_published_map_by_name",
		PackedStringArray(),
		true,
		HTTP_REQUEST_TIMEOUT_SECONDS,
		HTTP_READ_RETRY_ATTEMPTS
	)
	if not bool(response.get("ok", false)):
		return response
	var maps: Array = _extract_array_payload(response.get("data", []))
	if maps.is_empty() or not (maps[0] is Dictionary):
		return {
			"ok": false,
			"not_found": true,
			"error": "No published map found for this account and name."
		}
	return {
		"ok": true,
		"data": maps[0]
	}

func archive_own_map(map_id: String, expected_version: String, expected_owner: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("archive_own_map")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if map_id.is_empty() or expected_owner.is_empty() or expected_owner != get_current_user_id():
		return _make_error_result("archive_own_map", "Reopen your creations before archiving.")
	var result: Dictionary = await _request_json("/rpc/archive_own_map", HTTPClient.METHOD_POST,
		{"target_map_id": map_id, "expected_cloud_version_id": expected_version}, "archive_own_map", PackedStringArray(), true)
	if not result.get("ok", false):
		return result
	var receipt: Variant = result.get("data")
	if expected_owner != get_current_user_id() or not _archive_confirmed(receipt, map_id):
		return _make_error_result("archive_own_map", "Archive not confirmed. Refresh your creations.")
	return result

func _archive_confirmed(receipt: Variant, map_id: String) -> bool:
	return receipt is Dictionary and receipt.get("map_id") == map_id and receipt.get("archived") == true and receipt.get("deleted_count") == 1

func set_own_map_visibility(map_id: String, visibility: String, version: String, owner_id: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("set_own_map_visibility")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if map_id.is_empty() or owner_id.is_empty() or get_current_user_id() != owner_id:
		return _make_error_result("set_own_map_visibility", "Reopen your creations to change visibility.")
	var result: Dictionary = await _request_json("/rpc/set_own_map_visibility", HTTPClient.METHOD_POST,
		{"target_id": map_id, "visibility": visibility, "expected_cloud_version_id": version},
		"set_own_map_visibility", PackedStringArray(), true)
	var receipt: Variant = result.get("data")
	if result.get("ok", false) and (owner_id != get_current_user_id() or not receipt is Dictionary or receipt.get("id") != map_id or receipt.get("visibility") != visibility or receipt.get("cloud_version_id") != version):
		return _make_error_result("set_own_map_visibility", "Visibility not confirmed. Refresh your creations.")
	return result

func register_active_server(server_info: Dictionary, use_service_role: bool = false) -> Dictionary:
	if server_info.is_empty():
		var empty_error: Dictionary = _make_error_result("register_active_server", "Server info is empty.")
		request_failed.emit("register_active_server", str(empty_error.get("error", "")))
		return empty_error
	if use_service_role:
		var server_payload: Dictionary = _pick_dictionary_fields(server_info, [
			"server_key",
			"room_id",
			"player_id",
			"is_host",
			"transport",
			"server_url",
			"ip",
			"port",
			"map_id",
			"map_name",
			"cloud_version_id",
			"host_user_id",
			"host_username",
			"member_user_ids",
			"players_count",
			"max_players",
			"status",
			"last_seen",
			"last_heartbeat",
			"started_at",
			"last_seen_at"
		])
		if not server_payload.has("last_seen_at"):
			server_payload["last_seen_at"] = Time.get_datetime_string_from_system(true, true)
		if not server_payload.has("last_heartbeat"):
			server_payload["last_heartbeat"] = Time.get_datetime_string_from_system(true, true)
		if not server_payload.has("status"):
			server_payload["status"] = "active"
		var server_response: Dictionary = await _request_server_json(
			"%s?on_conflict=server_key" % servers_endpoint,
			HTTPClient.METHOD_POST,
			server_payload,
			"register_active_server",
			PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"])
		)
		if bool(server_response.get("ok", false)):
			active_server_registered.emit(server_response)
		return server_response

	var ensured_profile: Dictionary = await authenticate_or_create_profile(str(server_info.get("host_username", get_current_username())))
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var payload: Dictionary = _pick_dictionary_fields(server_info, [
		"server_key",
		"room_id",
		"player_id",
		"is_host",
		"transport",
		"server_url",
		"ip",
		"port",
		"map_id",
		"map_name",
		"cloud_version_id",
		"host_user_id",
		"host_username",
		"member_user_ids",
		"players_count",
		"max_players",
		"status",
		"last_seen",
		"last_heartbeat",
		"started_at",
		"last_seen_at"
	])
	payload["host_user_id"] = _auth_user_id
	payload["host_username"] = str(ensured_profile.get("username", get_current_username())).strip_edges()
	payload["last_seen_at"] = Time.get_datetime_string_from_system(true, true)
	payload["last_heartbeat"] = Time.get_datetime_string_from_system(true, true)
	payload["status"] = str(payload.get("status", "active")).strip_edges()
	if not payload.has("players_count"):
		payload["players_count"] = int(payload.get("player_count", 0))
	if not payload.has("server_key"):
		payload["server_key"] = "%s:%d:%s" % [
			str(payload.get("ip", "")),
			int(payload.get("port", 0)),
			_auth_user_id
		]

	var response: Dictionary = await _request_json(
		"%s?on_conflict=server_key" % servers_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		"register_active_server",
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)
	if bool(response.get("ok", false)):
		active_server_registered.emit(response)
	return response

func delete_active_server(server_key: String, use_service_role: bool = false) -> Dictionary:
	var clean_key: String = server_key.strip_edges()
	if clean_key.is_empty():
		return _make_error_result("delete_active_server", "Server key is empty.")
	if use_service_role:
		return await _request_server_json(
			"%s?server_key=eq.%s" % [servers_endpoint, clean_key.uri_encode()],
			HTTPClient.METHOD_DELETE,
			null,
			"delete_active_server",
			PackedStringArray(["Prefer: return=minimal"]),
			true
		)
	var auth_result: Dictionary = await _ensure_data_api_session("delete_active_server")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json(
		"%s?server_key=eq.%s" % [servers_endpoint, clean_key.uri_encode()],
		HTTPClient.METHOD_DELETE,
		null,
		"delete_active_server",
		PackedStringArray(["Prefer: return=minimal"]),
		true
	)

func fetch_active_servers(map_filter: String = "", limit: int = 64, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS, attempts: int = HTTP_READ_RETRY_ATTEMPTS, use_service_role: bool = false) -> Dictionary:
	var endpoint: String = "%s?select=server_key,room_id,server_url,ip,port,transport,map_id,map_name,cloud_version_id,host_user_id,host_username,member_user_ids,players_count,max_players,last_seen,last_seen_at,status,is_host&status=eq.active&is_host=eq.true&order=players_count.desc.nullslast,last_seen_at.desc&limit=%d" % [servers_endpoint, maxi(limit, 1)]
	var clean_filter: String = map_filter.strip_edges()
	if not clean_filter.is_empty():
		var encoded_filter: String = clean_filter.uri_encode()
		endpoint += "&or=(map_id.eq.%s,map_name.eq.%s)" % [encoded_filter, encoded_filter]

	var response: Dictionary
	if use_service_role:
		# Dedicated server TeleportService has no player's access token. Only
		# send its service credential through the explicitly configured private API.
		if _internal_api_url().is_empty():
			return _make_error_result("fetch_active_servers", "Dedicated server internal API is not configured.")
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "fetch_active_servers", PackedStringArray(), true, timeout_seconds)
	else:
		response = await _request_json_with_retries(endpoint, HTTPClient.METHOD_GET, null, "fetch_active_servers", PackedStringArray(), true, timeout_seconds, attempts)
	if bool(response.get("ok", false)):
		var servers: Array = _filter_fresh_active_servers(_extract_array_payload(response.get("data", [])))
		response["data"] = servers
		active_servers_fetched.emit(servers)
	return response

func find_active_server_for_member_user(user_id: String, freshness_window_seconds: int = 15, use_service_role: bool = false) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return {
			"ok": true,
			"endpoint": "find_active_server_for_member_user",
			"status": 200,
			"data": {},
			"rows": []
		}
	var safe_window_seconds: int = maxi(freshness_window_seconds, 1)
	var endpoint: String = "%s?select=server_key,room_id,server_url,host_user_id,host_username,member_user_ids,last_seen,last_seen_at,status&status=eq.active&is_host=eq.true&member_user_ids=cs.%s&order=last_seen.desc.nullslast,last_seen_at.desc&limit=8" % [
		servers_endpoint,
		("{%s}" % clean_user_id).uri_encode()
	]
	var min_last_seen: int = int(Time.get_unix_time_from_system()) - safe_window_seconds
	endpoint += "&last_seen=gte.%d" % min_last_seen
	var response: Dictionary = {}
	if use_service_role:
		# This is only a best-effort duplicate-session guard. Do not let a slow
		# database lookup hold the room handshake longer than the client's auth
		# deadline; callers fail open when this lookup is unavailable.
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "find_active_server_for_member_user", PackedStringArray(), true, HTTP_ACTIVE_SESSION_LOOKUP_TIMEOUT_SECONDS)
	else:
		var auth_result: Dictionary = await _ensure_data_api_session("find_active_server_for_member_user")
		if not bool(auth_result.get("ok", false)):
			return auth_result
		response = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "find_active_server_for_member_user", PackedStringArray(), true, HTTP_ACTIVE_SESSION_LOOKUP_TIMEOUT_SECONDS)
	if not bool(response.get("ok", false)):
		return response
	var matched_rows: Array = []
	for row_variant in _extract_array_payload(response.get("data", [])):
		if not (row_variant is Dictionary):
			continue
		var row: Dictionary = row_variant
		if not _is_server_record_fresh_within_window(row, safe_window_seconds):
			continue
		matched_rows.append(row.duplicate(true))
	return {
		"ok": true,
		"endpoint": "find_active_server_for_member_user",
		"status": 200,
		"data": matched_rows[0] if not matched_rows.is_empty() else {},
		"rows": matched_rows
	}

func fetch_catalog_items() -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("fetch_catalog_items")
	if not bool(auth_result.get("ok", false)): return auth_result
	var endpoint: String = "%s?select=id,item_id,name,category,asset_type,thumbnail,color&order=category.asc,name.asc&limit=200" % catalog_endpoint
	return await _request_json(endpoint, HTTPClient.METHOD_GET, null, "fetch_catalog_items", PackedStringArray(), true)

func publish_model_asset(model_data: Dictionary, model_name: String, metadata: Dictionary = {}) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("publish_model_asset")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var payload: Dictionary = metadata.duplicate(true)
	payload["name"] = model_name.strip_edges()
	payload["data"] = _json_safe_value(model_data)
	if not payload.has("id"):
		payload["id"] = str(model_data.get("cloud_model_id", model_data.get("draft_id", ""))).strip_edges()
	return await _request_json_with_retries(
		"/rpc/publish_model_asset",
		HTTPClient.METHOD_POST,
		payload,
		"publish_model_asset",
		PackedStringArray(),
		true,
		HTTP_UPLOAD_TIMEOUT_SECONDS,
		HTTP_READ_RETRY_ATTEMPTS
	)

# PRACTICE SCREENSHOT: Avatar catalog publishing flow - sends clothes/accessories to the backend catalog.
func publish_avatar_item(item_data: Dictionary, item_name: String, metadata: Dictionary = {}) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("publish_avatar_item")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var payload: Dictionary = metadata.duplicate(true)
	payload["name"] = item_name.strip_edges()
	for key in item_data.keys():
		if not payload.has(key):
			payload[key] = _json_safe_value(item_data[key])
	if str(payload.get("id", "")).is_empty():
		payload["id"] = Crypto.new().generate_random_bytes(16).hex_encode()
		item_data["id"] = payload["id"]
		metadata["id"] = payload["id"]
	var permission: Dictionary = await _confirm_catalog_publication(payload)
	if not bool(permission.get("ok", false)): return permission
	payload["publication_fee"] = int(permission.get("fee", 0))
	return await _request_json_with_retries(
		"/rpc/publish_avatar_item",
		HTTPClient.METHOD_POST,
		payload,
		"publish_avatar_item",
		PackedStringArray(),
		true,
		HTTP_UPLOAD_TIMEOUT_SECONDS,
		HTTP_READ_RETRY_ATTEMPTS
	)

func fetch_marketplace_models(limit: int = 96, include_private: bool = true, owner_only: bool = false) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("fetch_marketplace_models")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries(
		"/rpc/fetch_marketplace_models",
		HTTPClient.METHOD_POST,
		{"limit": limit, "include_private": include_private, "owner_only": owner_only},
		"fetch_marketplace_models",
		PackedStringArray(),
		true,
		HTTP_REQUEST_TIMEOUT_SECONDS,
		HTTP_READ_RETRY_ATTEMPTS
	)

# PRACTICE SCREENSHOT: Avatar marketplace loading flow - downloads public and owner-visible catalog items.
func fetch_avatar_marketplace_items(limit: int = 96, include_private: bool = true, owner_only: bool = false) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("fetch_avatar_marketplace_items")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries(
		"/rpc/fetch_avatar_marketplace_items",
		HTTPClient.METHOD_POST,
		{"limit": limit, "include_private": include_private, "owner_only": owner_only},
		"fetch_avatar_marketplace_items",
		PackedStringArray(),
		true,
		HTTP_REQUEST_TIMEOUT_SECONDS,
		HTTP_READ_RETRY_ATTEMPTS
	)

# PRACTICE SCREENSHOT: My creations loading flow - requests maps, models and avatar items created by the signed-in user.
func fetch_owned_avatar_items() -> Dictionary:
	var auth_result := await _ensure_data_api_session("fetch_owned_avatar_items")
	if not auth_result.get("ok", false): return auth_result
	return await _request_json_with_retries("/rpc/fetch_owned_avatar_items", HTTPClient.METHOD_POST, {}, "fetch_owned_avatar_items")

func fetch_halloween_event(claim: String = "") -> Dictionary:
	# Editor testing remains local until the event API ships with the release.
	# No production inventory request is made and no reward is persisted here.
	if OS.has_feature("editor"):
		if UserSession.user_id.is_empty(): return _make_error_result("halloween_event", "Войдите в аккаунт.")
		if _halloween_editor_account != UserSession.user_id:
			_halloween_editor_account = UserSession.user_id
			_halloween_editor_gift = false
		var event_data := preload("res://scripts/ui/halloween_event_data.gd")
		if not claim.is_empty() and claim != event_data.GIFT_ID: return _make_error_result("halloween_event", "В локальном предпросмотре доступен только гроб-подарок.")
		if claim == event_data.GIFT_ID: _halloween_editor_gift = true
		var state := event_data.unavailable_state()
		state["service_available"] = true
		state["development_preview"] = true
		state["gift_owned"] = _halloween_editor_gift
		state["can_claim_gift"] = not _halloween_editor_gift
		for item in state.items: item["owned"] = _halloween_editor_gift if item.id == event_data.GIFT_ID else false
		return {"ok": true, "data": state}
	var auth_result: Dictionary = await _ensure_data_api_session("halloween_event")
	if not bool(auth_result.get("ok", false)): return auth_result
	var account := get_current_user_id()
	var result: Dictionary = await _request_json_with_retries("/rpc/halloween_event", HTTPClient.METHOD_POST, {"claim": claim}, "halloween_event", PackedStringArray(), true)
	# Only authenticated, current-account server responses earn permanent UI themes.
	# The editor preview branch above deliberately never reaches this receipt path.
	var preferences := get_node_or_null("/root/ClientPreferences")
	if account == get_current_user_id() and preferences != null and result.get("ok",false) and result.get("data") is Dictionary:
		preferences.accept_halloween_event_state(result.data,account)
	return result

func fetch_winterfest_event(login := false) -> Dictionary:
	var auth_result := await _ensure_data_api_session("winterfest_event")
	if not auth_result.get("ok", false):
		return auth_result
	return await _request_json_with_retries("/rpc/winterfest_event", HTTPClient.METHOD_POST, {"login": login}, "winterfest_event")

func fetch_my_creations() -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("fetch_my_creations")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries("/rpc/fetch_my_creations", HTTPClient.METHOD_POST, {}, "fetch_my_creations", PackedStringArray(), true)

func request_studio_ai(prompt: String, context: Dictionary = {}) -> Dictionary:
	var clean_prompt := prompt.strip_edges()
	if clean_prompt.length() < 3:
		return _make_error_result("studio_ai", "Describe what Bobux AI should create.")
	if clean_prompt.length() > 4000:
		return _make_error_result("studio_ai", "The Studio AI request is too long (maximum 4000 characters).")
	var auth_result: Dictionary = await _ensure_data_api_session("studio_ai")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var response: Dictionary = await _request_authenticated_auth_json(
		"/studio/assistant",
		HTTPClient.METHOD_POST,
		{"prompt": clean_prompt, "context": _json_safe_value(context)},
		"studio_ai",
		55.0
	)
	return _normalize_studio_ai_response(response)


func fetch_boblox_wallet() -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("boblox_wallet")
	if not bool(auth_result.get("ok", false)): return auth_result
	return await _request_authenticated_auth_json("/boblox/wallet", HTTPClient.METHOD_GET, null, "boblox_wallet", 12.0)

func place_commerce(action: String, map_id: String, price: int = 0) -> Dictionary:
	if action not in ["status", "daily", "purchase"]: return {"ok": false, "error": "Unknown action"}
	var auth: Dictionary = await _ensure_data_api_session("place_commerce")
	if not bool(auth.get("ok", false)): return auth
	var route := "/boblox/place/" + action
	var response: Dictionary
	if action == "status":
		response = await _request_authenticated_auth_json(route + "?map_id=" + map_id.uri_encode(), HTTPClient.METHOD_GET, null, "place_commerce", 15.0)
	else:
		response = await _request_authenticated_auth_json(route, HTTPClient.METHOD_POST, {"map_id":map_id, "expected_price":price}, "place_commerce", 15.0)
	if not bool(response.get("ok", false)): return response
	var payload: Variant = response.get("data", {})
	return payload if payload is Dictionary else {"ok":false,"error":"Некорректный ответ сервера."}

func fetch_legends() -> Dictionary:
	var response:Dictionary
	if has_authenticated_session():
		response=await _request_authenticated_auth_json("/legends",HTTPClient.METHOD_GET,null,"legends")
	else:
		response=await _request_auth_json("/legends",HTTPClient.METHOD_GET,null,"legends")
	return response.get("data", {}) if response.get("ok", false) else response

func update_legend(map_id: String, year: int, remove: bool = false) -> Dictionary:
	var response := await _request_authenticated_auth_json("/legends", HTTPClient.METHOD_POST, {"map_id":map_id,"year":year,"remove":remove}, "legends_update")
	return response.get("data", {}) if response.get("ok", false) else response

func claim_founder_reward() -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("founder_reward")
	if not bool(auth_result.get("ok", false)): return auth_result
	return await _request_authenticated_auth_json("/boblox/founder-reward/claim", HTTPClient.METHOD_POST, {}, "founder_reward", 12.0)

func fetch_boblox_catalog() -> Dictionary:
	return await _request_auth_json("/boblox/catalog", HTTPClient.METHOD_GET, null, "boblox_catalog", 12.0)

func create_boblox_checkout(product_id: String, request_key: String, receipt_email: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("boblox_checkout")
	if not bool(auth_result.get("ok", false)): return auth_result
	return await _request_authenticated_auth_json("/boblox/checkout", HTTPClient.METHOD_POST,
		{"product_id": product_id, "request_key": request_key, "email": receipt_email}, "boblox_checkout", 25.0)

func refresh_boblox_order(order_id: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("boblox_order")
	if not bool(auth_result.get("ok", false)): return auth_result
	return await _request_authenticated_auth_json("/boblox/orders/%s/refresh" % order_id.uri_encode(), HTTPClient.METHOD_POST, {}, "boblox_order", 25.0)

func _normalize_studio_ai_response(response: Dictionary) -> Dictionary:
	if not bool(response.get("ok", false)):
		return response
	var normalized: Dictionary = response.duplicate(true)
	var payload: Variant = response.get("data", response)
	for _depth in range(4):
		if payload is String:
			var parsed_payload: Variant = JSON.parse_string((payload as String).strip_edges())
			if parsed_payload == null:
				break
			payload = parsed_payload
		if not payload is Dictionary:
			break
		var payload_dictionary := payload as Dictionary
		if payload_dictionary.has("actions") or payload_dictionary.has("message"):
			break
		var nested_payload: Variant = null
		for key in ["data", "body", "result"]:
			if payload_dictionary.has(key):
				nested_payload = payload_dictionary.get(key)
				break
		if nested_payload == null or nested_payload == payload:
			break
		payload = nested_payload
	if not payload is Dictionary:
		return normalized
	var studio_payload := payload as Dictionary
	for key_variant in studio_payload.keys():
		normalized[key_variant] = studio_payload[key_variant]
	normalized["ok"] = bool(response.get("ok", false)) and bool(studio_payload.get("ok", true))
	return normalized

func like_catalog_asset(target_type: String, target_id: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("like_catalog_asset")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries(
		"/rpc/like_catalog_asset",
		HTTPClient.METHOD_POST,
		{"target_type": target_type, "target_id": target_id},
		"like_catalog_asset",
		PackedStringArray(),
		true
	)

func update_catalog_asset_visibility(target_type: String, target_id: String, visibility: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("update_catalog_asset_visibility")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var payload := {"target_type": target_type, "target_id": target_id, "visibility": visibility}
	if target_type == "avatar_item" and visibility == "public":
		var permission: Dictionary = await _confirm_catalog_publication({"id": target_id, "visibility": visibility})
		if not bool(permission.get("ok", false)): return permission
		payload["publication_fee"] = int(permission.get("fee", 0))
	return await _request_json_with_retries(
		"/rpc/update_catalog_asset_visibility",
		HTTPClient.METHOD_POST,
		payload,
		"update_catalog_asset_visibility",
		PackedStringArray(),
		true
	)

func delete_avatar_item(item_id: String) -> Dictionary:
	var clean_item_id := item_id.strip_edges()
	if clean_item_id.is_empty():
		return _make_error_result("delete_avatar_item", "Avatar item id is empty.")
	var auth_result: Dictionary = await _ensure_data_api_session("delete_avatar_item")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries(
		"/rpc/delete_avatar_item",
		HTTPClient.METHOD_POST,
		{"item_id": clean_item_id},
		"delete_avatar_item",
		PackedStringArray(),
		true
	)

func delete_model_asset(model_id: String) -> Dictionary:
	var clean_model_id := model_id.strip_edges()
	if clean_model_id.is_empty():
		return _make_error_result("delete_model_asset", "Model id is empty.")
	var auth_result: Dictionary = await _ensure_data_api_session("delete_model_asset")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	return await _request_json_with_retries(
		"/rpc/delete_model_asset",
		HTTPClient.METHOD_POST,
		{"model_id": clean_model_id},
		"delete_model_asset",
		PackedStringArray(),
		true
	)

func get_catalog_item(item_id: String, item_type: String = "avatar_item", expected_price: int = -1) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("get_catalog_item")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var payload := {"item_id": item_id, "item_type": item_type}
	# The server looks up the real price; this only confirms the displayed quote.
	if expected_price >= 0: payload["expected_price"] = expected_price
	return await _request_json_with_retries(
		"/rpc/get_catalog_item",
		HTTPClient.METHOD_POST,
		payload,
		"get_catalog_item",
		PackedStringArray(),
		true
	)

func update_profile_avatar(avatar_data: Dictionary, inventory: Array) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("update_profile_avatar")
	if not bool(auth_result.get("ok", false)): return auth_result
	var current_username = get_current_username()
	if current_username.strip_edges().is_empty(): return _make_error_result("update_profile_avatar", "Must be logged in to save avatar data.")
	var payload: Dictionary = {
		"id": _auth_user_id,
		"username": current_username,
		"avatar_data": _json_safe_value(avatar_data),
		"inventory_items": inventory,
		"updated_at": Time.get_datetime_string_from_system(true, true)
	}
	return await _request_json_with_retries("%s?on_conflict=id" % profiles_endpoint, HTTPClient.METHOD_POST, payload, "update_profile_avatar", PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]), true)

func update_avatar_outfit(outfit_data: Dictionary) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("update_avatar_outfit")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if _auth_user_id.strip_edges().is_empty():
		return _make_error_result("update_avatar_outfit", "Must be logged in to save avatar outfit data.")
	var payload: Dictionary = {
		"user_id": _auth_user_id,
		"head_color": str(outfit_data.get("head_color", "#F5CC33")).strip_edges(),
		"torso_color": str(outfit_data.get("torso_color", "#0D66B3")).strip_edges(),
		"left_arm_color": str(outfit_data.get("left_arm_color", "#F5CC33")).strip_edges(),
		"right_arm_color": str(outfit_data.get("right_arm_color", "#F5CC33")).strip_edges(),
		"left_leg_color": str(outfit_data.get("left_leg_color", "#A6CC33")).strip_edges(),
		"right_leg_color": str(outfit_data.get("right_leg_color", "#A6CC33")).strip_edges(),
		"equipped_items": outfit_data.get("equipped_items", []),
		"body_type": str(outfit_data.get("body_type", "R6")).strip_edges(),
		"updated_at": Time.get_datetime_string_from_system(true, true)
	}
	for texture_key in AVATAR_OUTFIT_TEXTURE_KEYS:
		var fallback_texture := ""
		if texture_key == "face_texture_path":
			fallback_texture = GameState.DEFAULT_FACE_TEXTURE_PATH
		elif texture_key == "chest_badge_texture_path":
			fallback_texture = GameState.DEFAULT_CHEST_BADGE_TEXTURE_PATH
		payload[texture_key] = str(outfit_data.get(texture_key, fallback_texture)).strip_edges()
	for list_key in AVATAR_OUTFIT_SAVED_TEXTURE_LIST_KEYS:
		var saved_paths: Array = []
		var raw_saved_paths: Variant = outfit_data.get(list_key, [])
		if raw_saved_paths is Array:
			saved_paths = (raw_saved_paths as Array).duplicate(true)
		payload[list_key] = saved_paths
	return await _request_json_with_retries(
		"%s?on_conflict=user_id" % avatar_outfits_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		"update_avatar_outfit",
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)

# FIX Issue-4: Create a new map entry in the database so locally created
# places are also visible in the cloud game list.
func create_new_world(map_name: String, description: String = "") -> Dictionary:
	var ensured_profile: Dictionary = await _ensure_light_profile_context("create_new_world")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var clean_name: String = map_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Untitled Place"
	var map_id: String = clean_name.to_lower().replace(" ", "_") + "_" + _auth_user_id.left(8) + "_" + str(int(Time.get_unix_time_from_system()))
	var payload: Dictionary = {
		"id": map_id,
		"name": clean_name,
		"owner_id": _auth_user_id,
		"owner_name": str(ensured_profile.get("username", get_current_username())).strip_edges(),
		"description": description.strip_edges(),
		"data": {},
		"is_published": false,
		"updated_at": Time.get_datetime_string_from_system(true, true)
	}
	return await _request_json(
		"%s?on_conflict=id" % maps_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		"create_new_world",
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)

func load_avatar_outfit(user_id: String, use_service_role: bool = false) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("load_avatar_outfit", "Avatar outfit user id is empty.")
	var endpoint: String = "%s?select=*&user_id=eq.%s&limit=1" % [avatar_outfits_endpoint, clean_user_id.uri_encode()]
	var response: Dictionary = {}
	if use_service_role:
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "load_avatar_outfit", PackedStringArray(), true, HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS)
	else:
		var auth_result: Dictionary = await _ensure_data_api_session("load_avatar_outfit")
		if not bool(auth_result.get("ok", false)):
			return auth_result
		response = await _request_json_with_retries(endpoint, HTTPClient.METHOD_GET, null, "load_avatar_outfit", PackedStringArray(), true, HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS, 3)
	if not bool(response.get("ok", false)):
		return response
	var rows: Array = _extract_array_payload(response.get("data", []))
	response["data"] = rows[0] if not rows.is_empty() and rows[0] is Dictionary else {}
	return response

func update_profile_about(bio: String) -> Dictionary:
	var auth_result := await _ensure_data_api_session("update_profile_about")
	if not bool(auth_result.get("ok", false)): return auth_result
	return await _request_json_with_retries("/rpc/update_profile_about", HTTPClient.METHOD_POST, {"bio": bio}, "update_profile_about", PackedStringArray(), true, HTTP_REQUEST_TIMEOUT_SECONDS, 1)

func record_profile_visit(map_id: String) -> Dictionary:
	# World/character readiness owns this call; diagnostics and unauthenticated
	# clients must not bootstrap an account or fabricate successful visits.
	if not has_authenticated_session() or map_id.strip_edges().is_empty():
		return {"ok": false, "error": "No authenticated visit context."}
	return await _request_json_with_retries("/rpc/record_profile_visit", HTTPClient.METHOD_POST, {"map_id": map_id.strip_edges()}, "record_profile_visit", PackedStringArray(), true, HTTP_REQUEST_TIMEOUT_SECONDS, 1)

func import_recent_profile_visits(map_ids: Array[String]) -> Dictionary:
	if not has_authenticated_session(): return {"ok": false}
	return await _request_json_with_retries("/rpc/import_recent_profile_visits", HTTPClient.METHOD_POST, {"map_ids": map_ids}, "import_recent_profile_visits", PackedStringArray(), true, HTTP_REQUEST_TIMEOUT_SECONDS, 1)

func load_player_profile(user_id: String, use_service_role: bool = false) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("load_player_profile", "Player user id is empty.")
	var endpoint: String = "%s?select=*&id=eq.%s&limit=1" % [profiles_endpoint, clean_user_id.uri_encode()]
	var response: Dictionary = {}
	if use_service_role:
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "load_player_profile", PackedStringArray(), true, HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS)
	else:
		var auth_result: Dictionary = await _ensure_data_api_session("load_player_profile")
		if not bool(auth_result.get("ok", false)):
			return auth_result
		response = await _request_json_with_retries(endpoint, HTTPClient.METHOD_GET, null, "load_player_profile", PackedStringArray(), true, HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS, 3)
	if not bool(response.get("ok", false)):
		return response
	var rows: Array = _extract_array_payload(response.get("data", []))
	var profile_data: Dictionary = (rows[0] as Dictionary).duplicate(true) if not rows.is_empty() and rows[0] is Dictionary else {}
	if not profile_data.is_empty():
		if not use_service_role:
			var details := await _request_json_with_retries("/rpc/profile_details", HTTPClient.METHOD_POST, {"user_id": clean_user_id}, "profile_details", PackedStringArray(), true, HTTP_AVATAR_PROFILE_TIMEOUT_SECONDS, 1)
			if bool(details.get("ok", false)) and details.get("data") is Dictionary:
				profile_data.merge(details.data, true)
		var outfit_result: Dictionary = await load_avatar_outfit(clean_user_id, use_service_role)
		if bool(outfit_result.get("ok", false)) and outfit_result.get("data", {}) is Dictionary:
			var outfit: Dictionary = (outfit_result.get("data", {}) as Dictionary).duplicate(true)
			profile_data["avatar_outfit"] = outfit
			profile_data["avatar_data"] = _merge_avatar_outfit_into_session_avatar_data(
				profile_data.get("avatar_data", {}) if profile_data.get("avatar_data", {}) is Dictionary else {},
				outfit
			)
	response["data"] = profile_data
	return response

func search_profiles(partial_username: String, limit: int = 10) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session("search_profiles")
	if not bool(auth_result.get("ok", false)):
		return auth_result
	var clean_query: String = partial_username.strip_edges()
	if clean_query.is_empty():
		var empty_result := {
			"ok": true,
			"endpoint": "search_profiles",
			"status": 200,
			"data": []
		}
		friend_search_completed.emit([])
		return empty_result

	var endpoint: String = "%s?select=id,username,status,current_game,current_server_host,current_server_ip,current_server_port,updated_at&username=ilike.*%s*&limit=%d" % [
		profiles_endpoint,
		clean_query.uri_encode(),
		maxi(limit, 1)
	]
	var response: Dictionary = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "search_profiles", PackedStringArray(), true)
	if bool(response.get("ok", false)):
		var profiles: Array = _extract_array_payload(response.get("data", []))
		friend_search_completed.emit(profiles)
	return response

func add_friend(user_id: String) -> Dictionary:
	return await send_friend_request(user_id)

func send_friend_request(user_id: String, username: String = "") -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		var empty_error: Dictionary = _make_error_result("send_friend_request", "Friend user id is empty.")
		request_failed.emit("send_friend_request", str(empty_error.get("error", "")))
		return empty_error
	if clean_user_id == _auth_user_id:
		return _make_error_result("send_friend_request", "You cannot add yourself as a friend.")

	var ensured_profile: Dictionary = await _ensure_light_profile_context("send_friend_request")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var payload: Dictionary = {"target_user": clean_user_id}
	var clean_username: String = username.strip_edges()
	if not clean_username.is_empty():
		payload["target_username"] = clean_username
	var response: Dictionary = await _request_json_with_retries(
		"/rpc/send_friend_request",
		HTTPClient.METHOD_POST,
		payload,
		"send_friend_request",
		PackedStringArray(),
		true
	)
	if bool(response.get("ok", false)):
		friend_request_sent.emit(response)
	return response

func get_incoming_friend_requests() -> Dictionary:
	var ensured_profile: Dictionary = await _ensure_light_profile_context("get_incoming_friend_requests")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var requests_response: Dictionary = await _request_json_with_retries(
		"/rpc/get_incoming_friend_requests",
		HTTPClient.METHOD_POST,
		{},
		"get_incoming_friend_requests",
		PackedStringArray(),
		true,
		HTTP_SOCIAL_TIMEOUT_SECONDS,
		1
	)
	if not bool(requests_response.get("ok", false)):
		return requests_response
	var requests: Array = _dedupe_friend_requests_by_sender(_extract_array_payload(requests_response.get("data", [])))
	requests = _dedupe_friend_requests_by_sender(requests)
	friend_requests_received.emit(requests)
	return {
		"ok": true,
		"endpoint": "get_incoming_friend_requests",
		"status": 200,
		"data": requests
	}

func accept_friend_request(from_user_id: String) -> Dictionary:
	var clean_from_user_id: String = from_user_id.strip_edges()
	if clean_from_user_id.is_empty():
		return _make_error_result("accept_friend_request", "Request sender id is empty.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("accept_friend_request")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	return await _request_json_with_retries(
		"/rpc/accept_friend_request",
		HTTPClient.METHOD_POST,
		{"from_user": clean_from_user_id},
		"accept_friend_request",
		PackedStringArray(),
		true
	)

func decline_friend_request(from_user_id: String) -> Dictionary:
	var clean_from_user_id: String = from_user_id.strip_edges()
	if clean_from_user_id.is_empty():
		return _make_error_result("decline_friend_request", "Request sender id is empty.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("decline_friend_request")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	return await _request_json_with_retries(
		"/rpc/decline_friend_request",
		HTTPClient.METHOD_POST,
		{"from_user": clean_from_user_id},
		"decline_friend_request",
		PackedStringArray(),
		true
	)

func cancel_friend_request(to_user_id: String) -> Dictionary:
	var clean_to_user_id: String = to_user_id.strip_edges()
	if clean_to_user_id.is_empty():
		return _make_error_result("cancel_friend_request", "Request target id is empty.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("cancel_friend_request")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	return await _request_json_with_retries(
		"/rpc/cancel_friend_request",
		HTTPClient.METHOD_POST,
		{"to_user": clean_to_user_id},
		"cancel_friend_request",
		PackedStringArray(),
		true
	)

func get_outgoing_friend_requests() -> Dictionary:
	var ensured_profile: Dictionary = await _ensure_light_profile_context("get_outgoing_friend_requests")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var requests_response: Dictionary = await _request_json_with_retries(
		"/rpc/get_outgoing_friend_requests",
		HTTPClient.METHOD_POST,
		{},
		"get_outgoing_friend_requests",
		PackedStringArray(),
		true,
		HTTP_SOCIAL_TIMEOUT_SECONDS,
		1
	)
	if not bool(requests_response.get("ok", false)):
		return requests_response
	var requests: Array = _dedupe_friend_requests_by_target(_extract_array_payload(requests_response.get("data", [])))
	return {
		"ok": true,
		"endpoint": "get_outgoing_friend_requests",
		"status": 200,
		"data": requests
	}

var _friends_requests: Dictionary = {}
var _friends_snapshot_owner := ""
var _friends_snapshot: Array = []
var _friends_snapshot_valid := false

func get_friends_list() -> Dictionary:
	var owner := get_current_user_id()
	if _friends_requests.has(owner):
		var pending: Dictionary = _friends_requests[owner]
		while not pending["done"]:
			await get_tree().process_frame
		if owner != get_current_user_id(): return _make_error_result("get_friends_list", "Account changed.")
		return pending["response"].duplicate(true)
	var request := {"done": false, "response": {}}
	_friends_requests[owner] = request
	var response := await _fetch_friends_list()
	if owner != get_current_user_id():
		response = _make_error_result("get_friends_list", "Account changed.")
	elif response.get("ok", false):
		_friends_snapshot = response.get("data", []).duplicate(true)
		_friends_snapshot_owner = owner
		_friends_snapshot_valid = true
	elif _is_retryable_http_error(response) and _friends_snapshot_valid and _friends_snapshot_owner == owner:
		response = {"ok": true, "status": 200, "stale": true, "data": _friends_snapshot.duplicate(true)}
	request["response"] = response
	request["done"] = true
	_friends_requests.erase(owner)
	return response

func _fetch_friends_list() -> Dictionary:
	var ensured_profile: Dictionary = await _ensure_light_profile_context("get_friends_list")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var friends_response: Dictionary = await _request_json_with_retries(
		"/rpc/get_friends_list", HTTPClient.METHOD_POST, {}, "get_friends_list",
		PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS, 3)
	if not bool(friends_response.get("ok", false)):
		return friends_response
	var profiles: Array = _dedupe_profiles_by_username(_extract_array_payload(friends_response.get("data", [])))
	friends_list_received.emit(profiles)
	return {"ok": true, "endpoint": "get_friends_list", "status": 200, "data": profiles}

func follow_user(user_id: String) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("follow_user", "Target user id is empty.")
	if clean_user_id == _auth_user_id:
		return _make_error_result("follow_user", "You cannot follow yourself.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("follow_user")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var payload: Dictionary = {
		"follower_id": _auth_user_id,
		"following_id": clean_user_id,
		"created_at": Time.get_datetime_string_from_system(true, true)
	}
	return await _request_json(
		"%s?on_conflict=follower_id,following_id" % follows_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		"follow_user",
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)

func unfollow_user(user_id: String) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("unfollow_user", "Target user id is empty.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("unfollow_user")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	return await _request_json(
		"%s?follower_id=eq.%s&following_id=eq.%s" % [follows_endpoint, _auth_user_id.uri_encode(), clean_user_id.uri_encode()],
		HTTPClient.METHOD_DELETE,
		null,
		"unfollow_user",
		PackedStringArray(["Prefer: return=minimal"]),
		true
	)

func get_following_list(user_id: String = "", offset: int = 0) -> Dictionary:
	var target_user_id: String = user_id.strip_edges()
	var ensured_profile: Dictionary = await _ensure_light_profile_context("get_following_list")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	if target_user_id.is_empty():
		target_user_id = _auth_user_id
	var endpoint: String = "%s?select=follower_id,following_id,created_at&follower_id=eq.%s&order=created_at.desc,follower_id.asc,following_id.asc&limit=51&offset=%d" % [
		follows_endpoint,
		target_user_id.uri_encode(), maxi(offset, 0)
	]
	var response: Dictionary = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "get_following_list", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	if not bool(response.get("ok", false)):
		return response
	var rows: Array = _extract_array_payload(response.get("data", []))
	var profile_ids: Array[String] = []
	for row_variant in rows.slice(0, 50):
		if not (row_variant is Dictionary):
			continue
		var following_id: String = str((row_variant as Dictionary).get("following_id", "")).strip_edges()
		if not following_id.is_empty() and not profile_ids.has(following_id):
			profile_ids.append(following_id)
	var result := await _profiles_result_from_ids(profile_ids, "get_following_profiles")
	result["next_offset"] = maxi(offset, 0) + mini(rows.size(), 50)
	result["has_more"] = rows.size() > 50
	return result

func get_followers_list(user_id: String = "", offset: int = 0) -> Dictionary:
	var target_user_id: String = user_id.strip_edges()
	var ensured_profile: Dictionary = await _ensure_light_profile_context("get_followers_list")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	if target_user_id.is_empty():
		target_user_id = _auth_user_id
	var endpoint: String = "%s?select=follower_id,following_id,created_at&following_id=eq.%s&order=created_at.desc,follower_id.asc,following_id.asc&limit=51&offset=%d" % [
		follows_endpoint,
		target_user_id.uri_encode(), maxi(offset, 0)
	]
	var response: Dictionary = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "get_followers_list", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	if not bool(response.get("ok", false)):
		return response
	var rows: Array = _extract_array_payload(response.get("data", []))
	var profile_ids: Array[String] = []
	for row_variant in rows.slice(0, 50):
		if not (row_variant is Dictionary):
			continue
		var follower_id: String = str((row_variant as Dictionary).get("follower_id", "")).strip_edges()
		if not follower_id.is_empty() and not profile_ids.has(follower_id):
			profile_ids.append(follower_id)
	var result := await _profiles_result_from_ids(profile_ids, "get_followers_profiles")
	result["next_offset"] = maxi(offset, 0) + mini(rows.size(), 50)
	result["has_more"] = rows.size() > 50
	return result

func get_follow_counts_for_user(user_id: String, use_service_role: bool = false) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("get_follow_counts_for_user", "User id is empty.")
	if not use_service_role:
		var auth_result: Dictionary = await _ensure_data_api_session("get_follow_counts_for_user")
		if not bool(auth_result.get("ok", false)):
			return auth_result
	var rpc_payload: Dictionary = {"target_user": clean_user_id}
	var rpc_response: Dictionary = {}
	if use_service_role:
		rpc_response = await _request_server_json("/rpc/get_follow_counts", HTTPClient.METHOD_POST, rpc_payload, "get_follow_counts_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	else:
		rpc_response = await _request_json("/rpc/get_follow_counts", HTTPClient.METHOD_POST, rpc_payload, "get_follow_counts_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	if bool(rpc_response.get("ok", false)):
		if rpc_response.get("data", {}) is Dictionary:
			return rpc_response
		if rpc_response.get("data", []) is Array and not _extract_array_payload(rpc_response.get("data", [])).is_empty():
			rpc_response["data"] = _extract_array_payload(rpc_response.get("data", []))[0]
			return rpc_response

	return rpc_response

func count_friends_for_user(user_id: String, use_service_role: bool = false) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("count_friends_for_user", "User id is empty.")
	if not use_service_role:
		var auth_result: Dictionary = await _ensure_data_api_session("count_friends_for_user")
		if not bool(auth_result.get("ok", false)):
			return auth_result
	var rpc_payload: Dictionary = {"target_user": clean_user_id}
	var rpc_response: Dictionary = {}
	if use_service_role:
		rpc_response = await _request_server_json("/rpc/get_friend_count", HTTPClient.METHOD_POST, rpc_payload, "count_friends_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	else:
		rpc_response = await _request_json("/rpc/get_friend_count", HTTPClient.METHOD_POST, rpc_payload, "count_friends_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	if bool(rpc_response.get("ok", false)):
		rpc_response["count"] = int(rpc_response.get("data", 0))
		return rpc_response

	# Backward-compatible fallback for older Bobux API builds. Server RPC is the
	# release-safe path because it can count any profile, not only the caller.
	var endpoint: String = "%s?select=user1,user2,status&status=eq.accepted&or=(user1.eq.%s,user2.eq.%s)" % [
		friendships_endpoint,
		clean_user_id.uri_encode(),
		clean_user_id.uri_encode()
	]
	var response: Dictionary = {}
	if use_service_role:
		response = await _request_server_json(endpoint, HTTPClient.METHOD_GET, null, "count_friends_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	else:
		response = await _request_json(endpoint, HTTPClient.METHOD_GET, null, "count_friends_for_user", PackedStringArray(), true, HTTP_SOCIAL_TIMEOUT_SECONDS)
	if bool(response.get("ok", false)):
		response["count"] = _extract_array_payload(response.get("data", [])).size()
	return response

func remove_friend(user_id: String) -> Dictionary:
	var clean_user_id: String = user_id.strip_edges()
	if clean_user_id.is_empty():
		return _make_error_result("remove_friend", "Friend user id is empty.")
	var ensured_profile: Dictionary = await _ensure_light_profile_context("remove_friend")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var delete_result: Dictionary = await _delete_friendship_rows_between_users(_auth_user_id, clean_user_id, "remove_friend")
	await _delete_friend_request_rows_between_users(_auth_user_id, clean_user_id, "remove_friend_cleanup_requests")
	if bool(delete_result.get("ok", false)):
		return delete_result
	if int(delete_result.get("status", 0)) == 404:
		return {
			"ok": true,
			"endpoint": "remove_friend",
			"status": 200,
			"data": []
		}
	return delete_result

func update_profile_presence(status: String, current_game: String = "", server_info: Dictionary = {}) -> Dictionary:
	var ensured_profile: Dictionary = await _ensure_light_profile_context("update_profile_presence")
	if not bool(ensured_profile.get("ok", false)):
		return ensured_profile
	var payload: Dictionary = {
		"id": _auth_user_id,
		"username": str(ensured_profile.get("username", get_current_username())),
		"status": status.strip_edges(),
		"current_game": current_game.strip_edges(),
		"current_server_host": str(server_info.get("host_username", "")).strip_edges(),
		"current_server_ip": str(server_info.get("server_url", server_info.get("ip", ""))).strip_edges(),
		"current_server_port": int(server_info.get("port", 0)),
		"updated_at": Time.get_datetime_string_from_system(true, true)
	}
	var response: Dictionary = await _request_json(
		"%s?on_conflict=id" % profiles_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		"update_profile_presence",
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true,
		HTTP_PRESENCE_TIMEOUT_SECONDS
	)
	if bool(response.get("ok", false)):
		presence_updated.emit(response)
	return response

func is_configured() -> bool:
	return not base_url.strip_edges().is_empty() and not project_url.strip_edges().is_empty() and not api_key.strip_edges().is_empty()

func _ensure_data_api_session(request_name: String) -> Dictionary:
	var auth_result: Dictionary = await ensure_authenticated_session()
	if bool(auth_result.get("ok", false)):
		return auth_result
	request_failed.emit(request_name, str(auth_result.get("error", "Authentication failed.")))
	return auth_result

func _ensure_light_profile_context(request_name: String) -> Dictionary:
	var auth_result: Dictionary = await _ensure_data_api_session(request_name)
	if not bool(auth_result.get("ok", false)):
		return auth_result
	if _auth_user_id.strip_edges().is_empty():
		return _make_error_result(request_name, "Must be logged in to use this feature.")
	var username := get_current_username().strip_edges()
	if username.is_empty():
		username = "Player"
	return {
		"ok": true,
		"endpoint": request_name,
		"status": 200,
		"user_id": _auth_user_id,
		"username": username
	}

func _sign_in_anonymously() -> Dictionary:
	var response: Dictionary = await _request_auth_json(
		AUTH_SIGNUP_ENDPOINT,
		HTTPClient.METHOD_POST,
		{
			"data": {
				"source": "godot",
				"platform": OS.get_name()
			}
		},
		"sign_in_anonymously"
	)
	if not bool(response.get("ok", false)):
		if _extract_auth_error_code(response.get("data", null)) == ANONYMOUS_PROVIDER_DISABLED_CODE:
			response["error"] = "Bobux account service rejected anonymous sign-in for this build."
		return response
	return _apply_auth_response_payload(response, "sign_in_anonymously")

var _refresh_in_progress := false
var _refresh_result: Dictionary = {}

func _refresh_authenticated_session() -> Dictionary:
	if _refresh_in_progress:
		while _refresh_in_progress:
			await get_tree().process_frame
		return _refresh_result.duplicate(true)
	_refresh_in_progress = true
	_refresh_result = await _perform_session_refresh()
	_refresh_in_progress = false
	return _refresh_result.duplicate(true)

func _perform_session_refresh() -> Dictionary:
	var refresh_epoch := _auth_operation_epoch
	if _auth_refresh_token.strip_edges().is_empty():
		return _make_error_result("refresh_authenticated_session", "No refresh token is stored.")
	var response: Dictionary = await _request_auth_json(
		"%s?grant_type=refresh_token" % AUTH_TOKEN_ENDPOINT,
		HTTPClient.METHOD_POST,
		{
			"refresh_token": _auth_refresh_token
		},
		"refresh_authenticated_session"
	)
	if refresh_epoch != _auth_operation_epoch:
		return _make_error_result("refresh_authenticated_session", "Authentication request superseded.")
	if not bool(response.get("ok", false)):
		return response
	return _apply_auth_response_payload(response, "refresh_authenticated_session")

func _apply_auth_response_payload(response: Dictionary, request_name: String) -> Dictionary:
	var payload: Dictionary = _normalize_auth_payload(response.get("data", {}))
	var access_token: String = str(payload.get("access_token", "")).strip_edges()
	var refresh_token: String = str(payload.get("refresh_token", _auth_refresh_token)).strip_edges()
	var user: Dictionary = payload.get("user", {}) if payload.get("user", {}) is Dictionary else {}
	var user_id: String = str(user.get("id", payload.get("user_id", ""))).strip_edges()
	var expires_at: int = int(payload.get("expires_at", 0))
	var previous_user_id := _auth_user_id
	if expires_at <= 0:
		var expires_in: int = int(payload.get("expires_in", 0))
		if expires_in > 0:
			expires_at = int(Time.get_unix_time_from_system()) + expires_in
	expires_at = preload("res://autoload/auth_token_expiry.gd").clamp_expiry(expires_at, access_token)
	if access_token.is_empty() or refresh_token.is_empty() or user_id.is_empty():
		return _make_error_result(request_name, "Bobux auth response did not contain a complete session.", ERR_PARSE_ERROR, int(response.get("status", 0)), payload)

	_auth_access_token = access_token
	_auth_refresh_token = refresh_token
	_auth_user_id = user_id
	_auth_expires_at = expires_at
	_auth_is_anonymous = bool(user.get("is_anonymous", payload.get("is_anonymous", false)))
	_auth_email = str(user.get("email", "")).strip_edges()
	if not _auth_is_anonymous and _should_autobootstrap_auth_session() and project_url == DEFAULT_PROJECT_URL:
		SessionVault.save_token(project_url, refresh_token)
	if previous_user_id != user_id:
		_current_profile_username = ""
	if user.has("user_metadata") and user["user_metadata"] is Dictionary:
		var user_metadata: Dictionary = user["user_metadata"]
		var metadata_username: String = str(user_metadata.get("username", "")).strip_edges()
		if not metadata_username.is_empty():
			_current_profile_username = metadata_username
	return {
		"ok": true,
		"endpoint": request_name,
		"status": int(response.get("status", 200)),
		"data": get_current_auth_session()
	}

func _upsert_profile_payload(payload: Dictionary, request_name: String) -> Dictionary:
	return await _request_json(
		"%s?on_conflict=id" % profiles_endpoint,
		HTTPClient.METHOD_POST,
		payload,
		request_name,
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)

func _build_profile_payload(username: String) -> Dictionary:
	return {
		"id": _auth_user_id,
		"username": username,
		"updated_at": Time.get_datetime_string_from_system(true, true)
	}

func _get_default_session_avatar_data() -> Dictionary:
	return {
		"head": Color(0.96, 0.8, 0.2),
		"torso": Color(0.05, 0.4, 0.7),
		"left_arm": Color(0.96, 0.8, 0.2),
		"right_arm": Color(0.96, 0.8, 0.2),
		"left_leg": Color(0.65, 0.8, 0.2),
		"right_leg": Color(0.65, 0.8, 0.2),
		"face_texture_path": GameState.DEFAULT_FACE_TEXTURE_PATH,
		"chest_badge_texture_path": GameState.DEFAULT_CHEST_BADGE_TEXTURE_PATH,
		"shirt_texture_path": "",
		"pants_texture_path": "",
		"saved_shirt_texture_paths": [],
		"saved_pants_texture_paths": [],
		"equipped": []
	}

func _merge_avatar_outfit_into_session_avatar_data(base_avatar_data: Dictionary, avatar_outfit: Dictionary) -> Dictionary:
	var merged_avatar_data: Dictionary = _get_default_session_avatar_data()
	var default_avatar_data: Dictionary = _get_default_session_avatar_data()
	# Step 1: Copy non-color keys from base_avatar_data (equipped list, etc.)
	if base_avatar_data is Dictionary:
		for key_variant in base_avatar_data.keys():
			var avatar_key: String = str(key_variant)
			if AVATAR_OUTFIT_TO_SESSION_KEY_MAP.values().has(avatar_key):
				var default_color: Color = default_avatar_data.get(avatar_key, Color.WHITE) if default_avatar_data.get(avatar_key, Color.WHITE) is Color else Color.WHITE
				merged_avatar_data[avatar_key] = _parse_avatar_color_value(base_avatar_data[key_variant], default_color)
			elif avatar_key == "equipped" and base_avatar_data[key_variant] is Array:
				merged_avatar_data[avatar_key] = (base_avatar_data[key_variant] as Array).duplicate()
			else:
				merged_avatar_data[avatar_key] = base_avatar_data[key_variant]
	# Step 2 (FIX Issue-3b): Avatar outfit colors from the DB now ALWAYS take
	# precedence over profile avatar_data. The avatar_outfits table is the
	# authoritative color source — profile.avatar_data is only a fallback.
	for outfit_key_variant in AVATAR_OUTFIT_TO_SESSION_KEY_MAP.keys():
		var outfit_key: String = str(outfit_key_variant)
		var avatar_key: String = str(AVATAR_OUTFIT_TO_SESSION_KEY_MAP[outfit_key])
		var default_color: Color = default_avatar_data.get(avatar_key, Color.WHITE) if default_avatar_data.get(avatar_key, Color.WHITE) is Color else Color.WHITE
		var fallback_color: Color = _parse_avatar_color_value(merged_avatar_data.get(avatar_key, default_color), default_color)
		if avatar_outfit.has(outfit_key) and not str(avatar_outfit.get(outfit_key, "")).strip_edges().is_empty():
			merged_avatar_data[avatar_key] = _parse_avatar_color_value(avatar_outfit.get(outfit_key, ""), fallback_color)
		else:
			merged_avatar_data[avatar_key] = fallback_color
	for texture_key in AVATAR_OUTFIT_TEXTURE_KEYS:
		if not avatar_outfit.has(texture_key):
			continue
		var texture_value: String = str(avatar_outfit.get(texture_key, "")).strip_edges()
		if texture_value.is_empty() and texture_key == "face_texture_path":
			texture_value = str(default_avatar_data.get(texture_key, ""))
		merged_avatar_data[texture_key] = texture_value
	for list_key in AVATAR_OUTFIT_SAVED_TEXTURE_LIST_KEYS:
		if avatar_outfit.has(list_key) and avatar_outfit.get(list_key, []) is Array:
			merged_avatar_data[list_key] = (avatar_outfit.get(list_key, []) as Array).duplicate(true)
	if avatar_outfit.get("equipped_items", []) is Array:
		var outfit_items := (avatar_outfit.get("equipped_items", []) as Array).duplicate(true)
		merged_avatar_data["equipped"] = outfit_items
		var payloads: Array = []
		for outfit_item in outfit_items:
			if outfit_item is Dictionary:
				payloads.append((outfit_item as Dictionary).duplicate(true))
		if not payloads.is_empty():
			merged_avatar_data["equipped_avatar_item_payloads"] = payloads
	if avatar_outfit.get("equipped_avatar_item_payloads", []) is Array:
		var direct_payloads := (avatar_outfit.get("equipped_avatar_item_payloads", []) as Array).duplicate(true)
		if not direct_payloads.is_empty():
			merged_avatar_data["equipped_avatar_item_payloads"] = direct_payloads
	return merged_avatar_data

func _parse_avatar_color_value(value: Variant, fallback: Color) -> Color:
	if value is Color:
		return value
	var color_dict: Dictionary = value if value is Dictionary else {}
	if color_dict.has("r") and color_dict.has("g") and color_dict.has("b"):
		return Color(
			float(color_dict.get("r", fallback.r)),
			float(color_dict.get("g", fallback.g)),
			float(color_dict.get("b", fallback.b)),
			float(color_dict.get("a", fallback.a))
		)
	var raw_value: String = str(value).strip_edges()
	if raw_value.is_empty():
		return fallback
	var hex_value: String = raw_value.trim_prefix("#")
	if hex_value.length() != 6 and hex_value.length() != 8:
		return fallback
	var matcher := RegEx.new()
	if matcher.compile("^[0-9a-fA-F]+$") != OK or matcher.search(hex_value) == null:
		return fallback
	var red: float = float(hex_value.substr(0, 2).hex_to_int()) / 255.0
	var green: float = float(hex_value.substr(2, 2).hex_to_int()) / 255.0
	var blue: float = float(hex_value.substr(4, 2).hex_to_int()) / 255.0
	var alpha: float = fallback.a
	if hex_value.length() == 8:
		alpha = float(hex_value.substr(6, 2).hex_to_int()) / 255.0
	return Color(red, green, blue, alpha)

func _normalize_profile_record(payload: Variant) -> Dictionary:
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		if payload_dict.has("id") or payload_dict.has("username"):
			return payload_dict
		if payload_dict.has("data"):
			return _normalize_profile_record(payload_dict["data"])
	if payload is Array:
		var payload_array: Array = payload
		if not payload_array.is_empty():
			return _normalize_profile_record(payload_array[0])
	return {}

func _has_valid_access_session() -> bool:
	if _auth_access_token.is_empty() or _auth_user_id.is_empty():
		return false
	if _auth_expires_at <= 0:
		return true
	return int(Time.get_unix_time_from_system()) < (_auth_expires_at - AUTH_REFRESH_MARGIN_SECONDS)

func _purge_legacy_session_files() -> void:
	# No OS credential store is available in this export. Keep credentials in memory only.
	for session_path in _get_auth_session_candidates():
		_remove_file_if_exists(session_path)

func _clear_auth_session(remove_file: bool = true) -> void:
	if remove_file and _should_autobootstrap_auth_session() and project_url == DEFAULT_PROJECT_URL:
		SessionVault.forget()
	_auth_access_token = ""
	_auth_refresh_token = ""
	_auth_user_id = ""
	_auth_expires_at = 0
	_auth_is_anonymous = false
	_auth_email = ""
	_current_profile_username = ""
	if remove_file:
		for session_path in _get_auth_session_candidates():
			if FileAccess.file_exists(session_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(session_path))

func _get_auth_session_path() -> String:
	return _get_runtime_auth_session_path()

func _get_runtime_auth_session_path() -> String:
	return RUNTIME_AUTH_SESSION_ROOT_PATH.path_join(str(OS.get_process_id())).path_join("bobux_auth_session.json")

func _get_auth_session_candidates() -> Array[String]:
	var candidates: Array[String] = []
	var runtime_path: String = _get_runtime_auth_session_path()
	if not runtime_path.is_empty():
		candidates.append(runtime_path)
	if not CURRENT_AUTH_SESSION_PATH.is_empty() and not candidates.has(CURRENT_AUTH_SESSION_PATH):
		candidates.append(CURRENT_AUTH_SESSION_PATH)
	return candidates

# This function deletes obsolete local auth artifacts so only the active cloud session remains authoritative.
func _prune_obsolete_auth_artifacts() -> void:
	_remove_file_if_exists(LEGACY_AUTH_SESSION_PATH)
	_remove_file_if_exists(LEGACY_CURRENT_AUTH_SESSION_PATH)
	for candidate_path in _get_legacy_auth_session_candidates():
		_remove_file_if_exists(candidate_path)
	_remove_directory_recursive(USER_AUTH_SESSION_ROOT_PATH)
	_prune_runtime_auth_sessions()

# This function removes stale per-process auth sessions left by crashed or force-closed clients.
func _prune_runtime_auth_sessions() -> void:
	var runtime_root := DirAccess.open(RUNTIME_AUTH_SESSION_ROOT_PATH)
	if runtime_root == null:
		return
	var current_process_id: String = str(OS.get_process_id())
	var stale_runtime_dirs: Array[String] = []
	runtime_root.list_dir_begin()
	var entry: String = runtime_root.get_next()
	while not entry.is_empty():
		if runtime_root.current_is_dir() and entry != "." and entry != ".." and entry != current_process_id:
			stale_runtime_dirs.append(RUNTIME_AUTH_SESSION_ROOT_PATH.path_join(entry))
		entry = runtime_root.get_next()
	runtime_root.list_dir_end()
	for stale_path in stale_runtime_dirs:
		_remove_directory_recursive(stale_path)

# This function removes one file path if it still exists in user storage.
func _remove_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# This function removes one user:// directory recursively without touching unrelated map caches.
func _remove_directory_recursive(path: String) -> void:
	var absolute_path: String = ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute_path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child_path: String = path.path_join(entry)
			if directory.current_is_dir():
				_remove_directory_recursive(child_path)
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child_path))
			else:
				_remove_file_if_exists(child_path)
		entry = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(absolute_path)

# This function sends one password grant request without falling back to legacy anonymous session recovery.
func _perform_password_sign_in_request(preferred_username: String, password: String, request_name: String) -> Dictionary:
	return await _request_auth_json(
		"%s?grant_type=password" % AUTH_TOKEN_ENDPOINT,
		HTTPClient.METHOD_POST,
		{
			"email": _build_auth_email_from_username(preferred_username),
			"password": password
		},
		request_name
	)

func _validate_session_binding_for_current_user() -> bool:
	if _current_profile_username.is_empty() or _auth_user_id.is_empty() or _auth_access_token.is_empty():
		return true
	var owner := _auth_user_id
	var response: Dictionary = await _request_json(
		"%s?select=id,username&id=eq.%s&limit=1" % [profiles_endpoint, _auth_user_id.uri_encode()],
		HTTPClient.METHOD_GET,
		null,
		"validate_session_binding",
		PackedStringArray(),
		true
	)
	if owner != _auth_user_id:
		return true
	if not bool(response.get("ok", false)):
		return true
	var profile_record: Dictionary = _normalize_profile_record(response.get("data", {}))
	if profile_record.is_empty():
		return true
	var bound_username: String = str(profile_record.get("username", "")).strip_edges()
	# The authenticated immutable ID determines ownership, not a mutable nickname.
	if not bound_username.is_empty(): _current_profile_username = bound_username
	return true

func _json_safe_value(value: Variant) -> Variant:
	if value is Color:
		var color_value: Color = value
		return {
			"r": color_value.r,
			"g": color_value.g,
			"b": color_value.b,
			"a": color_value.a
		}
	if value is Dictionary:
		var safe_dict: Dictionary = {}
		for key_variant in (value as Dictionary).keys():
			safe_dict[key_variant] = _json_safe_value((value as Dictionary)[key_variant])
		return safe_dict
	if value is Array:
		var safe_array: Array = []
		for item_variant in value:
			safe_array.append(_json_safe_value(item_variant))
		return safe_array
	return value

# PRACTICE SCREENSHOT: Retry wrapper - repeats transient HTTP failures and refreshes expired auth sessions.
func _request_json_with_retries(endpoint: String, method: HTTPClient.Method, body: Variant, request_name: String, extra_headers: PackedStringArray = PackedStringArray(), use_auth_session: bool = true, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS, attempts: int = HTTP_READ_RETRY_ATTEMPTS) -> Dictionary:
	var last_response: Dictionary = {}
	var safe_attempts: int = maxi(attempts, 1)
	var auth_retry_used := false
	var request_epoch := _auth_operation_epoch
	if use_auth_session and not _has_valid_access_session() and not _auth_refresh_token.strip_edges().is_empty():
		var preflight_refresh_result: Dictionary = await ensure_authenticated_session()
		if request_epoch != _auth_operation_epoch:
			return _make_error_result(request_name, "Account changed while the request was pending.")
		if not bool(preflight_refresh_result.get("ok", false)):
			return _handle_expired_auth_session(request_name, preflight_refresh_result)
	var request_owner := _auth_user_id
	for attempt_index in range(safe_attempts):
		if use_auth_session and (request_epoch != _auth_operation_epoch or request_owner != _auth_user_id):
			return _make_error_result(request_name, "Account changed while the request was pending.")
		last_response = await _request_json(endpoint, method, body, request_name, extra_headers, use_auth_session, timeout_seconds)
		# An old 401 must not refresh or clear the account that replaced it.
		if use_auth_session and (request_epoch != _auth_operation_epoch or request_owner != _auth_user_id):
			return _make_error_result(request_name, "Account changed while the request was pending.")
		if bool(last_response.get("ok", false)):
			return last_response
		if use_auth_session and not auth_retry_used and _should_refresh_auth_after_response(last_response):
			auth_retry_used = true
			var refresh_result: Dictionary = await _refresh_authenticated_session()
			if request_epoch != _auth_operation_epoch or request_owner != _auth_user_id:
				return _make_error_result(request_name, "Account changed while the request was pending.")
			if bool(refresh_result.get("ok", false)):
				last_response = await _request_json(endpoint, method, body, request_name, extra_headers, use_auth_session, timeout_seconds)
				if request_epoch != _auth_operation_epoch or request_owner != _auth_user_id:
					return _make_error_result(request_name, "Account changed while the request was pending.")
				if bool(last_response.get("ok", false)):
					return last_response
			else:
				return _handle_expired_auth_session(request_name, refresh_result)
		elif use_auth_session and (int(last_response.get("status", 0)) == 401 or (int(last_response.get("status", 0)) == 403 and _auth_refresh_token.strip_edges().is_empty())):
			return _handle_expired_auth_session(request_name, last_response)
		if not _is_retryable_http_error(last_response):
			return last_response
		if attempt_index < safe_attempts - 1 and is_inside_tree() and not _is_shutting_down:
			await get_tree().create_timer(0.35 + float(attempt_index) * 0.75).timeout
	return last_response


func _is_rejected_auth_session(response: Dictionary) -> bool:
	return int(response.get("status", 0)) in [400, 401, 403]

func _handle_expired_auth_session(request_name: String, source_response: Dictionary = {}) -> Dictionary:
	# A timeout/5xx is not a revoked credential. Keep the refresh token for retry.
	if not _is_rejected_auth_session(source_response):
		return source_response
	_clear_auth_session(true)
	_auth_bootstrap_in_progress = false
	_auth_bootstrap_result = {}
	var message := "Login session expired. Please sign in again."
	_last_auth_error_message = message
	auth_session_failed.emit(message)
	request_failed.emit(request_name, message)
	return _make_error_result(
		request_name,
		message,
		int(source_response.get("error_code", ERR_CANT_CONNECT)),
		int(source_response.get("status", 401)),
		source_response.get("data", null)
	)

func _should_refresh_auth_after_response(response: Dictionary) -> bool:
	var status_code: int = int(response.get("status", 0))
	if status_code != 401 and status_code != 403:
		return false
	return not _auth_refresh_token.strip_edges().is_empty()

# PRACTICE SCREENSHOT: Authenticated REST request builder - attaches JSON headers, API key and bearer token.
func _request_json(endpoint: String, method: HTTPClient.Method, body: Variant, request_name: String, extra_headers: PackedStringArray = PackedStringArray(), use_auth_session: bool = true, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS) -> Dictionary:
	if not is_configured():
		var config_error: Dictionary = _make_error_result(request_name, "Cloud API base URL is not configured.")
		request_failed.emit(request_name, str(config_error.get("error", "")))
		return config_error

	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: application/json"
	])
	var has_prefer_header: bool = false
	for header_variant in extra_headers:
		var header_string: String = str(header_variant)
		if header_string.to_lower().begins_with("prefer:"):
			has_prefer_header = true
			break
	if not has_prefer_header:
		headers.append("Prefer: return=representation")
	var storage_api_key: String = _get_storage_api_key()
	if not storage_api_key.is_empty():
		headers.append("apikey: %s" % storage_api_key)
	if use_auth_session:
		if _auth_access_token.is_empty():
			return _make_error_result(request_name, "Sign in to Bobux.")
		headers.append("Authorization: Bearer " + _auth_access_token)
	for header_variant in extra_headers:
		headers.append(str(header_variant))

	var normalized_endpoint: String = _normalize_endpoint(endpoint)
	var url: String = normalized_endpoint if normalized_endpoint.begins_with("http://") or normalized_endpoint.begins_with("https://") else "%s%s" % [base_url.trim_suffix("/"), normalized_endpoint]
	return await _request_http_json(url, method, body, request_name, headers, timeout_seconds)

func _request_server_json(endpoint: String, method: HTTPClient.Method, body: Variant, request_name: String, extra_headers: PackedStringArray = PackedStringArray(), allow_empty_result: bool = false, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS) -> Dictionary:
	var service_role_key: String = _get_server_service_role_key()
	var rest_base_url: String = _get_server_rest_base_url()
	if service_role_key.is_empty() or rest_base_url.is_empty():
		return _make_error_result(request_name, "Bobux server credentials are not configured for dedicated-server access.")
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: application/json",
		"apikey: %s" % service_role_key
	])
	var has_prefer_header: bool = false
	for header_variant in extra_headers:
		var header_string: String = str(header_variant)
		if header_string.to_lower().begins_with("prefer:"):
			has_prefer_header = true
			break
	if not has_prefer_header and not allow_empty_result:
		headers.append("Prefer: return=representation")
	if _should_send_server_authorization_header(service_role_key):
		headers.append("Authorization: Bearer %s" % service_role_key)
	for header_variant in extra_headers:
		headers.append(str(header_variant))
	var normalized_endpoint: String = _normalize_endpoint(endpoint)
	var url: String = normalized_endpoint if normalized_endpoint.begins_with("http://") or normalized_endpoint.begins_with("https://") else "%s%s" % [rest_base_url.trim_suffix("/"), normalized_endpoint]
	return await _request_http_json(url, method, body, request_name, headers, timeout_seconds)

# PRACTICE SCREENSHOT: Auth REST request builder - calls signup/login endpoints with the public client key.
func _request_auth_json(endpoint: String, method: HTTPClient.Method, body: Variant, request_name: String, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS) -> Dictionary:
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: application/json"
	])
	var auth_api_key: String = DEFAULT_ANON_KEY if not DEFAULT_ANON_KEY.is_empty() else api_key
	if not auth_api_key.is_empty():
		headers.append("apikey: %s" % auth_api_key)
	var normalized_endpoint: String = _normalize_endpoint(endpoint)
	var url: String = normalized_endpoint if normalized_endpoint.begins_with("http://") or normalized_endpoint.begins_with("https://") else "%s%s" % [project_url.trim_suffix("/"), normalized_endpoint]
	return await _request_http_json(url, method, body, request_name, headers, timeout_seconds)

# This function calls the Bobux Auth REST API with the current bearer session instead of the public key bearer.
func _request_authenticated_auth_json(endpoint: String, method: HTTPClient.Method, body: Variant, request_name: String, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS) -> Dictionary:
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/json",
		"Content-Type: application/json"
	])
	var auth_api_key: String = DEFAULT_ANON_KEY if not DEFAULT_ANON_KEY.is_empty() else api_key
	if not auth_api_key.is_empty():
		headers.append("apikey: %s" % auth_api_key)
	var access_token: String = _auth_access_token.strip_edges()
	if access_token.is_empty():
		return _make_error_result(request_name, "No authenticated Bobux access token is available.")
	headers.append("Authorization: Bearer %s" % access_token)
	var normalized_endpoint: String = _normalize_endpoint(endpoint)
	var url: String = normalized_endpoint if normalized_endpoint.begins_with("http://") or normalized_endpoint.begins_with("https://") else "%s%s" % [project_url.trim_suffix("/"), normalized_endpoint]
	return await _request_http_json(url, method, body, request_name, headers, timeout_seconds)

# PRACTICE SCREENSHOT: Low-level HTTP transport - creates HTTPRequest, serializes JSON, waits asynchronously and parses status codes.

# Only the fixed Toolbox endpoint on the authenticated Bobux API. Never use
# a service credential, automatic retry, visibility field, or caller-supplied URL.
func request_private_toolbox_scripts(method: HTTPClient.Method, id := "", body: Variant = null) -> Dictionary:
	var label := "private_toolbox_scripts"
	if not has_authenticated_session():
		return _make_error_result(label, "Sign in to Bobux.", ERR_UNAUTHORIZED, 401)
	var id_pattern := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
	var has_id := id_pattern.search(id) != null
	var permitted := (method == HTTPClient.METHOD_GET and body == null and (id.is_empty() or has_id)) \
		or (method == HTTPClient.METHOD_POST and body is Dictionary and id.is_empty()) \
		or (method == HTTPClient.METHOD_DELETE and body == null and has_id)
	if not permitted:
		return _make_error_result(label, "Invalid private script operation.", ERR_INVALID_PARAMETER, 400)
	var url := project_url.trim_suffix("/") + "/studio/toolbox/scripts"
	if not id.is_empty():
		url += "/" + id
	var account := get_current_user_id()
	var headers := PackedStringArray(["Accept: application/json", "Content-Type: application/json",
		"Authorization: Bearer " + _auth_access_token])
	var reply := await _request_http_json(url, method, body, label, headers, 8.0, 410 * 1024)
	if not has_authenticated_session() or get_current_user_id() != account:
		return _make_error_result(label, "Session changed.", ERR_UNAUTHORIZED, 401)
	return reply

func _is_api_destination(url: String) -> bool:
	if url.contains("\\") or url.contains("#") or url.contains("\r") or url.contains("\n"):
		return false
	var internal := _internal_api_url()
	return url.begins_with(DEFAULT_PROJECT_URL + "/") or (not internal.is_empty() and url.begins_with(internal + "/"))

func _request_http_json(url: String, method: HTTPClient.Method, body: Variant, request_name: String, headers: PackedStringArray, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS, body_limit: int = 48 * 1024 * 1024) -> Dictionary:
	if not _is_api_destination(url):
		return _make_error_result(request_name, "Untrusted Bobux endpoint.")
	if _is_shutting_down or not is_inside_tree():
		return _make_error_result(request_name, "CloudAPI is shutting down.")
	var request: HTTPRequest = HTTPRequest.new()
	request.body_size_limit = body_limit
	request.max_redirects = 0
	# Nonblocking HTTP polling keeps timeout/cancellation off Thread.join.
	# A stalled threaded socket can otherwise freeze the entire scene on timeout.
	request.use_threads = false
	request.download_chunk_size = 65536
	request.timeout = maxf(timeout_seconds, 1.0)
	add_child(request)
	_active_http_requests.append(request)

	var request_body: String = ""
	if body != null:
		request_body = JSON.stringify(_json_safe_value(body))

	var start_error: Error = request.request(url, headers, method, request_body)
	if start_error != OK:
		_active_http_requests.erase(request)
		request.queue_free()
		var send_error: Dictionary = _make_error_result(request_name, "Could not start HTTP request: %s" % error_string(start_error), start_error)
		request_failed.emit(request_name, str(send_error.get("error", "")))
		return send_error

	var result: Array = await request.request_completed
	_active_http_requests.erase(request)
	if is_instance_valid(request):
		request.queue_free()

	var transport_result: int = int(result[0])
	var response_code: int = int(result[1])
	var body_bytes: PackedByteArray = result[3]
	var body_text: String = body_bytes.get_string_from_utf8()
	var parsed_body: Variant = {}
	var trimmed_body: String = body_text.strip_edges()
	if not trimmed_body.is_empty():
		if _looks_like_json_body(trimmed_body):
			var parsed_variant: Variant = JSON.parse_string(trimmed_body)
			parsed_body = parsed_variant if parsed_variant != null else body_text
		else:
			parsed_body = body_text

	if transport_result != HTTPRequest.RESULT_SUCCESS:
		var transport_error: Dictionary = _make_error_result(
			request_name,
			"HTTP transport failed with result %d and status %d." % [transport_result, response_code],
			transport_result,
			response_code,
			parsed_body
		)
		request_failed.emit(request_name, str(transport_error.get("error", "")))
		return transport_error

	var ok: bool = response_code >= 200 and response_code < 300
	if not ok:
		var body_hint: String = _compact_error_body(parsed_body)
		var status_message: String = "HTTP request returned status %d." % response_code
		if not body_hint.is_empty():
			status_message += " %s" % body_hint
		var status_error: Dictionary = _make_error_result(
			request_name,
			status_message,
			transport_result,
			response_code,
			parsed_body
		)
		request_failed.emit(request_name, str(status_error.get("error", "")))
		return status_error

	return {
		"ok": true,
		"endpoint": request_name,
		"status": response_code,
		"data": parsed_body
	}

func _request_http_bytes(url: String, method: HTTPClient.Method, body_bytes: PackedByteArray, request_name: String, headers: PackedStringArray, timeout_seconds: float = HTTP_REQUEST_TIMEOUT_SECONDS) -> Dictionary:
	if not _is_api_destination(url):
		return _make_error_result(request_name, "Untrusted Bobux endpoint.")
	if _is_shutting_down or not is_inside_tree():
		return _make_error_result(request_name, "CloudAPI is shutting down.")
	var request: HTTPRequest = HTTPRequest.new()
	request.body_size_limit = 160 * 1024 * 1024
	request.max_redirects = 0
	# Nonblocking HTTP polling keeps timeout/cancellation off Thread.join.
	# A stalled threaded socket can otherwise freeze the entire scene on timeout.
	request.use_threads = false
	request.download_chunk_size = 65536
	request.timeout = maxf(timeout_seconds, 1.0)
	add_child(request)
	_active_http_requests.append(request)
	var start_error: Error = request.request_raw(url, headers, method, body_bytes)
	if start_error != OK:
		_active_http_requests.erase(request)
		request.queue_free()
		var send_error: Dictionary = _make_error_result(request_name, "Could not start HTTP raw request: %s" % error_string(start_error), start_error)
		request_failed.emit(request_name, str(send_error.get("error", "")))
		return send_error
	var result: Array = await request.request_completed
	_active_http_requests.erase(request)
	if is_instance_valid(request):
		request.queue_free()
	var transport_result: int = int(result[0])
	var response_code: int = int(result[1])
	var response_bytes: PackedByteArray = result[3]
	var parsed_body: Variant = {}
	var response_text: String = ""
	if not response_bytes.is_empty():
		response_text = response_bytes.get_string_from_utf8()
		var trimmed_response: String = response_text.strip_edges()
		if _looks_like_json_body(trimmed_response):
			var parsed_variant: Variant = JSON.parse_string(trimmed_response)
			parsed_body = parsed_variant if parsed_variant != null else response_text
		elif response_code >= 400 and not trimmed_response.is_empty():
			parsed_body = response_text.substr(0, 4096)
	if transport_result != HTTPRequest.RESULT_SUCCESS:
		var transport_error: Dictionary = _make_error_result(
			request_name,
			"HTTP transport failed with result %d and status %d." % [transport_result, response_code],
			transport_result,
			response_code,
			parsed_body
		)
		request_failed.emit(request_name, str(transport_error.get("error", "")))
		return transport_error
	if response_code < 200 or response_code >= 300:
		var body_hint: String = _compact_error_body(parsed_body)
		var status_message: String = "HTTP request returned status %d." % response_code
		if not body_hint.is_empty():
			status_message += " %s" % body_hint
		var status_error: Dictionary = _make_error_result(
			request_name,
			status_message,
			transport_result,
			response_code,
			parsed_body
		)
		request_failed.emit(request_name, str(status_error.get("error", "")))
		return status_error
	return {"ok": true, "endpoint": request_name, "status": response_code, "data": parsed_body, "bytes": response_bytes}

func _looks_like_json_body(text: String) -> bool:
	if text.is_empty():
		return false
	return text.begins_with("{") \
		or text.begins_with("[") \
		or text.begins_with("\"") \
		or text == "true" \
		or text == "false" \
		or text == "null"

func _compact_error_body(data: Variant) -> String:
	if data == null:
		return ""
	var text: String = ""
	if data is Dictionary or data is Array:
		text = JSON.stringify(data)
	else:
		text = str(data)
	text = text.strip_edges()
	if text.length() > 500:
		text = text.substr(0, 500) + "..."
	return text

var _asset_download_jobs: Dictionary = {}
var _map_content_cache_pending: Dictionary = {}
var _map_content_cache_worker: Thread

func _queue_public_asset_cache(digest: String, path: String, typed: bool) -> void:
	# Cold joins never await copying newly downloaded media into the shared
	# cache; this is best-effort background work with a bounded queue.
	if _is_shutting_down or _map_content_cache_pending.size() >= 64: return
	_map_content_cache_pending[digest] = {"path": path, "typed": typed}
	if _map_content_cache_worker == null: _pump_public_asset_cache.call_deferred()

func _pump_public_asset_cache() -> void:
	if _map_content_cache_worker != null: return
	while not _map_content_cache_pending.is_empty() and not _is_shutting_down:
		var digest: String = _map_content_cache_pending.keys()[0]
		var job: Dictionary = _map_content_cache_pending[digest]
		_map_content_cache_pending.erase(digest)
		_map_content_cache_worker = Thread.new()
		if _map_content_cache_worker.start(MapContentCache.remember.bind(digest, str(job.path), bool(job.typed))) != OK:
			_map_content_cache_worker = null
			continue
		while _map_content_cache_worker != null and _map_content_cache_worker.is_alive(): await get_tree().process_frame
		if _map_content_cache_worker == null: return
		_map_content_cache_worker.wait_to_finish()
		_map_content_cache_worker = null

func _download_file_to_path(url: String, target_path: String) -> Dictionary:
	# Map prefetch, live replicas and Sound can request the same asset together.
	# One owner writes the temporary file; all other callers share its result.
	var key := ProjectSettings.globalize_path(target_path).replace("\\", "/").simplify_path()
	while _asset_download_jobs.has(key):
		var existing: Dictionary = _asset_download_jobs[key]
		while not bool(existing.done):
			await get_tree().process_frame
		if str(existing.url) == url: return existing.result
	var job := {"done": false, "result": {}, "url": url}
	_asset_download_jobs[key] = job
	var result := await _download_file_to_path_owned(url, target_path)
	job.result = result
	job.done = true
	_asset_download_jobs.erase(key)
	return result

func _download_file_to_path_owned(url: String, target_path: String) -> Dictionary:
	if url.strip_edges().is_empty() or target_path.strip_edges().is_empty():
		return _make_error_result("download_map_asset_file", "Asset URL or target path is empty.")
	url = _safe_cloud_media_url(url)
	if url.is_empty() or not is_safe_cloud_asset_name(target_path.get_file()):
		return _make_error_result("download_map_asset_file", "Облачный файл этого типа или источника не поддерживается.")
	var bxms := preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_name_digest(target_path.get_file())
	if not bxms.is_empty() and (not is_cloud_cache_folder(target_path.get_base_dir()) or preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_url_digest(url) != bxms):
		return _make_error_result("download_map_asset_file", "Invalid typed mesh URL or cache path.", ERR_INVALID_DATA)
	var headers := PackedStringArray(["Accept: application/octet-stream" if not bxms.is_empty() else "Accept: */*"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target_path.get_base_dir()))
	# Only validated anonymous public-map storage objects may enter this shared
	# cache. The current map descriptor and normal URL policy are still required.
	var digest := preload("res://addons/roblox_runtime/published_asset_links.gd").media_digest(url)
	var cacheable := not digest.is_empty() and is_cloud_cache_folder(target_path.get_base_dir()) and url.begins_with(project_url.trim_suffix("/") + "/storage/v1/object/public/map-assets/")
	if cacheable and FileAccess.file_exists(MapContentCache.ROOT.path_join(digest)):
		var reuse := Thread.new()
		if reuse.start(MapContentCache.restore.bind(digest, target_path, not bxms.is_empty())) == OK:
			while reuse.is_alive(): await get_tree().process_frame
			var reused_size: int = reuse.wait_to_finish()
			if reused_size > 0:
				return {"ok": true, "path": target_path, "size": reused_size, "content_cache": true}
	var temp_path: String = "%s.download" % target_path
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
	var transfer := await _request_file(url, temp_path, "download_map_asset_file", headers, HTTP_MAP_ASSET_DOWNLOAD_TIMEOUT_SECONDS)
	if not bool(transfer.get("ok", false)):
		DirAccess.remove_absolute(temp_path)
		return transfer
	var downloaded_size: int = _get_file_size_bytes(temp_path)
	if downloaded_size <= 0:
		DirAccess.remove_absolute(temp_path)
		return _make_error_result("download_map_asset_file", "Downloaded asset was empty.")
	if not bxms.is_empty():
		var mime_count := 0
		var decoded_size_count := 0
		var decoded_size := -1
		var encoding_count := 0
		var encoding_ok := true
		for header in transfer.get("headers", []):
			var parts := str(header).split(":", true, 1)
			if parts.size() != 2: continue
			var key := parts[0].strip_edges().to_lower()
			var value := parts[1].strip_edges().to_lower()
			if key == "content-type":
				mime_count += 1 if value == "application/octet-stream" else 100
			elif key == "x-bobux-decoded-size":
				decoded_size_count += 1
				if value.is_valid_int(): decoded_size = int(value)
			elif key == "content-encoding":
				encoding_count += 1
				encoding_ok = encoding_ok and value in ["gzip", "identity"]
		if mime_count != 1 or decoded_size_count != 1 or decoded_size != downloaded_size or encoding_count > 1 or not encoding_ok or not preload("res://addons/roblox_runtime/published_asset_links.gd").valid_bxms_file(temp_path, bxms):
			DirAccess.remove_absolute(temp_path)
			return _make_error_result("download_map_asset_file", "Invalid typed mesh bytes or MIME.", ERR_INVALID_DATA)
	if bxms.is_empty() and not digest.is_empty() and FileAccess.get_sha256(temp_path) != digest:
		DirAccess.remove_absolute(temp_path)
		return _make_error_result("download_map_asset_file", "Downloaded media does not match the published map.", ERR_INVALID_DATA)
	if FileAccess.file_exists(target_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target_path))
	var rename_error: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(target_path))
	if rename_error != OK:
		return _make_error_result("download_map_asset_file", "Could not finalize downloaded asset: %s" % error_string(rename_error), rename_error)
	if cacheable and not target_path.get_file().begins_with(".media-stage-"): _queue_public_asset_cache(digest, target_path, not bxms.is_empty())
	return {"ok": true, "path": target_path, "size": downloaded_size}

func _request_file(url: String, file_path: String, endpoint: String, headers: PackedStringArray,
		timeout_seconds: float, body_limit: int = 24 * 1024 * 1024, chunk_size: int = 65536, idle_only: bool = false,
		method: HTTPClient.Method = HTTPClient.METHOD_GET, request_body: PackedByteArray = PackedByteArray()) -> Dictionary:
	if _is_shutting_down or not is_inside_tree():
		return _make_error_result(endpoint, "CloudAPI is shutting down.")
	if not _is_api_destination(url):
		return _make_error_result(endpoint, "Untrusted Bobux endpoint.")
	var request := HTTPRequest.new()
	request.max_redirects = 0
	# Nonblocking HTTP polling keeps timeout/cancellation off Thread.join.
	# A stalled threaded socket can otherwise freeze the entire scene on timeout.
	request.use_threads = false
	request.download_chunk_size = chunk_size
	request.body_size_limit = body_limit
	request.timeout = 0.0 if idle_only else timeout_seconds
	request.download_file = file_path
	add_child(request)
	_active_http_requests.append(request)
	var start_error: Error = request.request_raw(url, headers, method, request_body)
	if start_error != OK:
		_active_http_requests.erase(request)
		request.queue_free()
		var start_result := _make_error_result(endpoint, "Could not start file download: %s" % error_string(start_error), start_error)
		request_failed.emit(endpoint, str(start_result.get("error", "")))
		return start_result
	var result: Array
	if idle_only:
		result = await _wait_for_file_progress(request, timeout_seconds)
	else:
		result = await request.request_completed
	_active_http_requests.erase(request)
	if is_instance_valid(request):
		request.queue_free()
	if result.size() < 2:
		return _make_error_result(endpoint, "File download returned an incomplete response.")
	var transport_result: int = int(result[0])
	var response_code: int = int(result[1])
	if transport_result != HTTPRequest.RESULT_SUCCESS:
		var transport_error: Dictionary = _make_error_result(
			endpoint,
			"HTTP transport failed with result %d and status %d." % [transport_result, response_code],
			transport_result,
			response_code
		)
		request_failed.emit(endpoint, str(transport_error.get("error", "")))
		return transport_error
	if response_code < 200 or response_code >= 300:
		var status_error := _make_error_result(endpoint, "HTTP request returned status %d." % response_code, transport_result, response_code)
		request_failed.emit(endpoint, str(status_error.get("error", "")))
		return status_error
	return {"ok": true, "status": response_code, "headers": result[2] if result.size() > 2 else PackedStringArray()}

func _wait_for_file_progress(request: HTTPRequest, idle_seconds: float) -> Array:
	var result: Array = []
	request.request_completed.connect(func(transport: int, status: int, headers: PackedStringArray, _body: PackedByteArray):
		result.assign([transport, status, headers])
	, CONNECT_ONE_SHOT)
	var idle_msec := maxi(1, int(idle_seconds * 1000.0))
	var interval := mini(250, idle_msec)
	var deadline := Time.get_ticks_msec() + idle_msec
	var next_sample := Time.get_ticks_msec() + interval
	var received := 0
	while result.is_empty():
		await get_tree().process_frame
		if not is_instance_valid(request) or _is_shutting_down:
			return [HTTPRequest.RESULT_REQUEST_FAILED, 0]
		var now := Time.get_ticks_msec()
		if not result.is_empty() or now < next_sample:
			continue
		next_sample = now + interval
		var downloaded := request.get_downloaded_bytes()
		if downloaded > received:
			received = downloaded
			deadline = now + idle_msec
		elif now >= deadline:
			request.cancel_request()
			return [HTTPRequest.RESULT_TIMEOUT, 0]
	return result

func _sanitize_storage_relative_path(path: String) -> String:
	var file_name: String = path.strip_edges().get_file()
	file_name = file_name.replace("\\", "_").replace("/", "_").replace("..", "_")
	if file_name.is_empty():
		file_name = "asset.bin"
	return file_name

func _sanitize_storage_segment(value: String) -> String:
	var cleaned: String = value.strip_edges()
	for bad_char in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " ", "%", "#", "&", "=", "+"]:
		cleaned = cleaned.replace(bad_char, "_")
	if cleaned.is_empty():
		cleaned = "asset"
	return cleaned.uri_encode().replace("%", "_")

func _get_storage_api_key() -> String:
	var clean_key: String = api_key.strip_edges()
	if clean_key.is_empty() or clean_key.begins_with("sb_publishable_"):
		return DEFAULT_ANON_KEY
	return clean_key

func _guess_mime_type(path: String) -> String:
	match path.get_extension().to_lower():
		"ogg":
			return "audio/ogg"
		"mp3":
			return "audio/mpeg"
		"png":
			return "image/png"
		"jpg", "jpeg":
			return "image/jpeg"
		"webp":
			return "image/webp"
		_:
			return "application/octet-stream"

func _get_server_rest_base_url() -> String:
	var internal := _internal_api_url()
	if not internal.is_empty():
		return internal + "/rest/v1"
	if not base_url.strip_edges().is_empty():
		return base_url.trim_suffix("/")
	var env_base_url: String = OS.get_environment(ENV_BASE_URL).strip_edges().trim_suffix("/")
	if not env_base_url.is_empty():
		return env_base_url
	return DEFAULT_REST_BASE_URL

func _internal_api_url() -> String:
	var url := OS.get_environment("BOBUX_API_URL").strip_edges().trim_suffix("/")
	var address := RegEx.create_from_string("^http://127[.]0[.]0[.]1:[0-9]{1,5}/api$")
	return url if address.search(url) != null else ""

func request_room_join_ticket(room_id: String, map_id: String, protocol: String) -> String:
	var fixture := OS.has_feature("editor") and not project_url.is_empty() and project_url == _internal_api_url()
	if not has_authenticated_session() or (not fixture and not project_url.begins_with("https://")):
		return ""
	var result := await _request_authenticated_auth_json("/rooms/join-ticket", HTTPClient.METHOD_POST,
		{"room_id": room_id, "map_id": map_id, "protocol": protocol}, "request_room_join_ticket", 6.0)
	var data: Variant = result.get("data")
	return str(data.get("ticket", "")) if bool(result.get("ok", false)) and data is Dictionary else ""

func consume_room_join_ticket(ticket: String, room_id: String, map_id: String, protocol: String) -> Dictionary:
	var url := _internal_api_url()
	var key := _get_server_service_role_key()
	if ticket.length() != 43 or key.length() < 32 or url.is_empty():
		return {}
	var result := await _request_http_json(url + "/internal/rooms/consume", HTTPClient.METHOD_POST,
		{"ticket": ticket, "room_id": room_id, "map_id": map_id, "protocol": protocol},
		"consume_room_join_ticket", PackedStringArray(["Authorization: Bearer " + key, "Content-Type: application/json"]), 4.0)
	var identity: Variant = result.get("data")
	return identity if bool(result.get("ok", false)) and identity is Dictionary else {}

func is_safe_cloud_asset_name(file_name: String) -> bool:
	if file_name.length() > 191 or file_name.strip_edges() != file_name or file_name.is_empty() or file_name != file_name.get_file() or file_name.contains(":") or file_name.contains("\\"):
		return false
	if file_name.to_lower().ends_with(".bxms"):
		return not preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_name_digest(file_name).is_empty()
	return file_name.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp", "tga", "json", "ogg", "mp3", "wav", "glb"]

func is_cloud_cache_folder(folder: String) -> bool:
	if folder.is_empty(): return false
	var absolute := ProjectSettings.globalize_path(folder).replace("\\", "/").simplify_path()
	var root_path := ProjectSettings.globalize_path(CACHE_ROOT_PATH).replace("\\", "/")
	return absolute == root_path or absolute.begins_with(root_path + "/")

func request_media(request: HTTPRequest, source: String, headers: PackedStringArray = PackedStringArray(), method: HTTPClient.Method = HTTPClient.METHOD_GET) -> Error:
	var url := _safe_cloud_media_url(source)
	if url.is_empty() or method != HTTPClient.METHOD_GET:
		return ERR_INVALID_PARAMETER
	request.max_redirects = 0
	request.body_size_limit = clampi(request.body_size_limit if request.body_size_limit > 0 else 24 * 1024 * 1024, 1, 24 * 1024 * 1024)
	return request.request(url, headers, method)

func _safe_cloud_media_url(value: String, map_document: bool = false) -> String:
	var url := ReleaseProfile.rebase_legacy(value.strip_edges())
	var api := project_url.trim_suffix("/")
	if api != DEFAULT_PROJECT_URL or not _is_api_destination(url) or url.contains("\\") or url.contains("#"):
		return ""
	if map_document and url.begins_with(api + "/maps/recovered/"):
		return url
	var prefix := api + "/storage/v1/object/public/"
	if url.begins_with(prefix + "map-assets/"):
		return url
	if not map_document:
		for bucket in ["model-assets", "avatar-items", "avatar-faces", "avatar-assets", "site-assets"]:
			if url.begins_with(prefix + bucket + "/"):
				return url
	return ""

func _authorize_map_file(url: String, headers: PackedStringArray, use_service_role: bool) -> String:
	var api := project_url.trim_suffix("/")
	url = _safe_cloud_media_url(url, true)
	if url.is_empty():
		return ""
	if url.begins_with(api + "/maps/recovered/") or url.get_extension().to_lower() == "json":
		if use_service_role and not _internal_api_url().is_empty():
			headers.append("Authorization: Bearer " + _get_server_service_role_key())
			return _internal_api_url() + url.trim_prefix(api)
		if not _auth_access_token.is_empty():
			headers.append("Authorization: Bearer " + _auth_access_token)
	return url

func _get_server_service_role_key() -> String:
	# The shared client never reads a service key in interactive/ordinary mode.
	# Only the private dedicated server runtime with a validated loopback API may.
	var state:=get_node_or_null("/root/GameState")
	if state==null or not state.is_dedicated_server_runtime() or DisplayServer.get_name()!="headless" or _internal_api_url().is_empty(): return ""
	return OS.get_environment(ENV_BOBUX_SERVICE_KEY).strip_edges()

func _should_send_server_authorization_header(service_role_key: String) -> bool:
	var clean_key: String = service_role_key.strip_edges()
	return not clean_key.is_empty() and not clean_key.begins_with("sb_")

func _store_cached_map_record(map_id: String, cloud_version_id: String, fallback_name: String, record: Dictionary, map_data: Dictionary) -> String:
	if map_data.is_empty():
		return ""

	var folder: String = CACHE_ROOT_PATH.path_join(_sanitize_cache_key(map_id))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))

	var meta: Dictionary = {
		"name": str(record.get("name", fallback_name)).strip_edges(),
		"creator": str(record.get("owner_name", record.get("creator", "Cloud"))).strip_edges(),
		"description": str(record.get("description", "")).strip_edges(),
		"thumbnail": str(record.get("thumbnail", "")).strip_edges(),
		"cloud_map_id": map_id,
		"cloud_version_id": cloud_version_id
	}
	if str(meta.get("name", "")).is_empty():
		meta["name"] = fallback_name

	if not await _commit_map_cache(folder, map_data, meta):
		return ""
	_restore_cached_inline_map_assets(folder, map_data, record)

	return folder


func _commit_map_cache(folder: String, map_data: Dictionary, meta: Dictionary) -> bool:
	while _map_cache_writes.has(folder):
		await get_tree().process_frame
	_map_cache_writes[folder] = true
	var committed := await _write_map_cache_files(folder, map_data, meta)
	_map_cache_writes.erase(folder)
	return committed


func _write_map_cache_files(folder: String, map_data: Dictionary, meta: Dictionary) -> bool:
	var meta_path := folder.path_join("meta.json")
	# Readers require metadata, so an interrupted update can't advertise an
	# old version while the new payload is being written.
	if FileAccess.file_exists(meta_path) and DirAccess.remove_absolute(meta_path) != OK:
		return false
	var path := folder.path_join("map_data.json")
	var task := _write_map_cache_document_worker.bind(path, map_data)
	var worker := Thread.new()
	var written: Dictionary
	if worker.start(task) == OK:
		while worker.is_alive():
			await get_tree().process_frame
		written = worker.wait_to_finish()
	else:
		written = task.call()
	if not bool(written.get("ok", false)):
		return false
	var version_file := FileAccess.open(folder.path_join("version.txt"), FileAccess.WRITE)
	if version_file == null:
		return false
	var version_saved := version_file.store_string(str(meta.get("cloud_version_id", "")))
	version_file.close()
	if not version_saved:
		return false

	var index := meta.duplicate(false)
	index["cache_format"] = MAP_CACHE_FORMAT
	index["map_bytes"] = written.get("bytes", 0)
	index["map_modified"] = FileAccess.get_modified_time(path)
	var asset_urls: Variant = map_data.get("mode_asset_urls")
	var manifest: Variant = map_data.get("roblox_manifest")
	index["mode_asset_urls"] = asset_urls if asset_urls is Dictionary else {}
	index["has_roblox_manifest"] = manifest is Dictionary and not manifest.is_empty()
	index[MapAssetPriority.FIELD] = written.get(MapAssetPriority.FIELD, {})
	return bool(MapJson.write_document(meta_path, index).get("ok", false))


static func _write_map_cache_document_worker(path: String, map_data: Dictionary) -> Dictionary:
	var written := MapJson.write_document(path, map_data)
	if written.get("ok", false):
		# Derive local priorities rather than trusting an arbitrary published hint.
		written[MapAssetPriority.FIELD] = MapAssetPriority.build(map_data)
	return written


func _read_committed_map_cache_index(folder: String) -> Dictionary:
	var index := _read_json_dictionary_file_worker(folder.path_join("meta.json"))
	if int(index.get("cache_format", 0)) != MAP_CACHE_FORMAT or not index.get("mode_asset_urls") is Dictionary:
		return {}
	var path := folder.path_join("map_data.json")
	var bytes := _get_file_size_bytes(path)
	if bytes == 0 or bytes != int(index.get("map_bytes", -1)) or FileAccess.get_modified_time(path) != int(index.get("map_modified", -1)):
		return {}
	return index


func _ensure_cached_map_visual_assets(folder: String, cloud_version_id: String, supplied_map_data: Variant = null, essentials_only: bool = false) -> Dictionary:
	var clean_folder := folder.strip_edges()
	if clean_folder.is_empty():
		return {"ok": false, "error": "Cached map folder is empty."}
	var version_token := cloud_version_id.strip_edges()
	if version_token.is_empty():
		version_token = "unversioned"
	version_token = "%s:script-audio-1:%s" % [MAP_VISUAL_ASSET_PREFETCH_SCHEMA, version_token]
	var marker_path := clean_folder.path_join("visual_assets.ready")
	if FileAccess.file_exists(marker_path):
		var marker := FileAccess.get_file_as_string(marker_path).strip_edges()
		if marker == version_token:
			var committed := _read_committed_map_cache_index(clean_folder)
			var typed_present := false
			for name in committed.get("mode_asset_urls", {}):
				if str(name).to_lower().ends_with(".bxms"): typed_present = true
			if not committed.is_empty() and not typed_present:
				return {"ok": true, "from_cache": true, "downloaded": 0, "failed": 0}
	var map_data: Dictionary = supplied_map_data if supplied_map_data is Dictionary else {}
	if map_data.is_empty():
		var index := _read_committed_map_cache_index(clean_folder)
		# Preserve the legacy descriptor recovery path when imported content
		# was cached without its asset URLs.
		if not index.is_empty() and (not index.mode_asset_urls.is_empty() or not bool(index.get("has_roblox_manifest", false))):
			map_data = {"mode_asset_urls": index.get("mode_asset_urls", {}), MapAssetPriority.FIELD: index.get(MapAssetPriority.FIELD, {})}
		else:
			map_data = await _read_json_dictionary_file_async(clean_folder.path_join("map_data.json"))
	if map_data.is_empty():
		return {"ok": false, "error": "Cached map data could not be read for asset prefetch."}
	var original_urls: Variant = map_data.get("mode_asset_urls")
	var manifest: Variant = map_data.get("roblox_manifest")
	if (not original_urls is Dictionary or original_urls.is_empty()) and manifest is Dictionary and not manifest.is_empty():
		# Upgrade caches written by the old Lobby publisher, without downloading
		# the 13 MB geometry payload again.
		var metadata := await _read_json_dictionary_file_async(clean_folder.path_join("meta.json"))
		var id := str(metadata.get("cloud_map_id", ""))
		if not id.is_empty():
			var descriptor_result := await _request_json("%s?select=data&id=eq.%s&limit=1" % [maps_endpoint, id.uri_encode()], HTTPClient.METHOD_GET, null, "map_media_descriptor", PackedStringArray(), true)
			var rows := _extract_array_payload(descriptor_result.get("data", []))
			if not rows.is_empty() and preload("res://addons/roblox_runtime/published_asset_links.gd").restore(map_data, str(rows[0].get("data", {}).get(EXTERNAL_MAP_DATA_URL_KEY, ""))):
				await _commit_map_cache(clean_folder, map_data, metadata)
	var raw_urls: Variant = map_data.get("mode_asset_urls", {})
	var asset_urls: Dictionary = raw_urls if raw_urls is Dictionary else {}
	var entries: Array[Dictionary] = []
	var images: Array[Dictionary] = []
	var review: Array[Dictionary] = []
	var committed := _read_committed_map_cache_index(clean_folder)
	var priorities: Dictionary = committed.get(MapAssetPriority.FIELD, {}) if committed.get(MapAssetPriority.FIELD) is Dictionary else {}
	for file_variant in asset_urls.keys():
		var file_name := _sanitize_storage_relative_path(str(file_variant))
		var asset_url := str(asset_urls.get(file_variant, "")).strip_edges()
		if file_name.is_empty() or asset_url.is_empty():
			continue
		if not _is_map_visual_asset_name(file_name) and not _is_audio_asset_name(file_name):
			continue
		var typed := preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_name_digest(file_name)
		if not typed.is_empty() and (str(file_variant) != file_name or preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_url_digest(_safe_cloud_media_url(asset_url)) != typed):
			return {"ok": false, "error": "Invalid typed mesh descriptor."}
		var target_path := clean_folder.path_join(file_name)
		var entry := {"file": file_name, "url": asset_url, "target": target_path}
		if FileAccess.file_exists(target_path) and _get_file_size_bytes(target_path) > 0:
			var digest := preload("res://addons/roblox_runtime/published_asset_links.gd").media_digest(asset_url)
			if not digest.is_empty():
				entry["digest"] = digest
				review.append(entry)
			continue
		if _is_audio_asset_name(file_name) or (essentials_only and file_name.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp", "tga"]):
			entry["priority"] = MapAssetPriority.rank(priorities, str(file_variant))
			images.append(entry)
			MapMediaStream.expect_file(target_path)
		else:
			entries.append(entry)
	if not review.is_empty():
		# Do not show a previous release's image, sound or GLB as if it
		# belonged to this map. Verify in a worker; await changed assets.
		var inspect := preload("res://addons/roblox_runtime/published_asset_links.gd").changed_media.bind(review)
		var worker := Thread.new()
		if worker.start(inspect) == OK:
			while worker.is_alive(): await get_tree().process_frame
			entries.append_array(worker.wait_to_finish())
		else:
			entries.append_array(inspect.call())
	if not entries.is_empty():
		_required_map_prefetches += 1
	if not images.is_empty():
		_stream_cached_map_images(images)
	if entries.is_empty():
		if images.is_empty(): _write_text_file(marker_path, version_token)
		return {"ok": true, "from_cache": true, "downloaded": 0, "failed": 0, "streaming": images.size()}
	# Keep the bounded pool occupied: one slow resource must not hold up all
	# other slots until an entire batch finishes (large maps have hundreds).
	var state := {"pending": 0, "downloaded": 0, "failed": 0}
	for entry in entries:
		while int(state.pending) >= MAP_VISUAL_ASSET_PREFETCH_CONCURRENCY:
			await get_tree().process_frame
		state.pending += 1
		call_deferred("_download_cached_map_visual_asset_async", entry, state)
	while int(state.pending) > 0:
		await get_tree().process_frame
	_required_map_prefetches = maxi(0, _required_map_prefetches - 1)
	_pump_streamed_map_images.call_deferred()
	var downloaded := int(state.downloaded)
	var failed := int(state.failed)
	if failed == 0 and images.is_empty():
		_write_text_file(marker_path, version_token)
	return {
		"ok": failed == 0,
		"from_cache": false,
		"downloaded": downloaded,
		"failed": failed,
		"total": entries.size()
	}


# Start optional media without keeping the join screen open. Meshes and their
# dependencies remain in the awaited set because they may define collision.
var _streaming_map_images: Dictionary = {}
var _streaming_map_image_queue: Array[Dictionary] = [{}, {}, {}]
var _required_map_prefetches := 0
var _streaming_map_active: Dictionary = {}
var _streaming_map_generation := 0

func _stream_cached_map_images(entries: Array[Dictionary]) -> void:
	# Reserve synchronously before yielding. Multiple map joins share a single
	# bounded optional pool, and the most recently requested URL wins per path.
	for entry in entries:
		var path := ProjectSettings.globalize_path(str(entry.target)).replace("\\", "/").simplify_path()
		var previous: Dictionary = _streaming_map_images.get(path, {})
		var priority := MapAssetPriority.rank({"priority": entry.get("priority", 0)}, "priority")
		if not previous.is_empty():
			var old_priority := int(previous.get("priority", 0))
			if str(previous.get("url", "")) == str(entry.url):
				if priority < old_priority and _streaming_map_image_queue[old_priority].has(path):
					_streaming_map_image_queue[old_priority].erase(path)
					previous["priority"] = priority
					_streaming_map_image_queue[priority][path] = previous
				continue
			_streaming_map_image_queue[old_priority].erase(path)
		_streaming_map_generation += 1
		var job := {"entry": entry, "url": str(entry.url), "generation": _streaming_map_generation, "priority": priority}
		_streaming_map_images[path] = job
		_streaming_map_image_queue[priority][path] = job
		MapMediaStream.expect_file(str(entry.target))
	_pump_streamed_map_images.call_deferred()

func _pump_streamed_map_images() -> void:
	while _required_map_prefetches == 0 and _streaming_map_active.size() < MAP_VISUAL_ASSET_PREFETCH_CONCURRENCY:
		# Optional transfers do not consume bandwidth/slots while required
		# geometry is still transferring. Three FIFO priority tiers avoid a
		# quadratic scan across all far-away media on big maps.
		var selected := ""
		var rank := 0
		for priority in _streaming_map_image_queue.size():
			for path in _streaming_map_image_queue[priority]:
				if not _streaming_map_active.has(path):
					selected = str(path)
					rank = priority
					break
			if not selected.is_empty(): break
		if selected.is_empty(): return
		var job: Dictionary = _streaming_map_image_queue[rank][selected]
		_streaming_map_image_queue[rank].erase(selected)
		_streaming_map_active[selected] = job
		_download_streamed_map_image(selected, job)

func _download_streamed_map_image(path: String, job: Dictionary) -> void:
	var entry: Dictionary = job.entry
	var final_target := str(entry.target)
	# A map revision can change while its asynchronous image/sound is in
	# flight. Stage per generation so obsolete bytes never appear under the
	# active map's final path, even before the next transfer finishes.
	var staged := final_target.get_base_dir().path_join(".media-stage-%d-%d.%s" % [OS.get_process_id(), int(job.generation), final_target.get_extension()])
	var staged_entry := entry.duplicate(false)
	staged_entry["target"] = staged
	var state := {"pending": 1, "downloaded": 0, "failed": 0}
	await _download_cached_map_visual_asset_async(staged_entry, state)
	_streaming_map_active.erase(path)
	var latest: Dictionary = _streaming_map_images.get(path, {})
	if int(latest.get("generation", -1)) == int(job.generation):
		_streaming_map_images.erase(path)
		var ready := int(state.downloaded) == 1 and FileAccess.file_exists(staged)
		if ready and FileAccess.file_exists(final_target): ready = DirAccess.remove_absolute(final_target) == OK
		if ready: ready = DirAccess.rename_absolute(staged, final_target) == OK
		if ready:
			var url := _safe_cloud_media_url(str(entry.url))
			var digest := preload("res://addons/roblox_runtime/published_asset_links.gd").media_digest(url)
			if not digest.is_empty() and is_cloud_cache_folder(final_target.get_base_dir()) and url.begins_with(project_url.trim_suffix("/") + "/storage/v1/object/public/map-assets/"):
				_queue_public_asset_cache(digest, final_target, false)
			MapMediaStream.file_available(final_target)
		else:
			MapMediaStream.file_failed(final_target)
	if FileAccess.file_exists(staged): DirAccess.remove_absolute(staged)
	_pump_streamed_map_images.call_deferred()


func _download_cached_map_visual_asset_async(entry: Dictionary, state: Dictionary) -> void:
	var result: Dictionary = {}
	for attempt_index in range(MAP_ASSET_DOWNLOAD_MAX_ATTEMPTS):
		result = await _download_file_to_path(
			str(entry.get("url", "")),
			str(entry.get("target", ""))
		)
		if bool(result.get("ok", false)) or not _is_retryable_http_error(result):
			break
		if attempt_index + 1 < MAP_ASSET_DOWNLOAD_MAX_ATTEMPTS:
			var retry_delay := 0.6 * pow(2.0, float(attempt_index))
			await get_tree().create_timer(retry_delay).timeout
	if bool(result.get("ok", false)):
		state["downloaded"] = int(state.get("downloaded", 0)) + 1
	else:
		state["failed"] = int(state.get("failed", 0)) + 1
	state["pending"] = maxi(0, int(state.get("pending", 1)) - 1)


func _read_json_dictionary_file_async(path: String) -> Dictionary:
	var worker := Thread.new()
	var start_error := worker.start(_read_json_dictionary_file_worker.bind(path))
	if start_error != OK:
		return _read_json_dictionary_file_worker(path)
	while worker.is_alive():
		await get_tree().process_frame
	var result: Variant = worker.wait_to_finish()
	return result if result is Dictionary else {}


static func _read_json_dictionary_file_worker(path: String) -> Dictionary:
	var parsed: Variant = MapJson.read_document(path)
	return parsed if parsed is Dictionary else {}


func _is_map_visual_asset_name(file_name: String) -> bool:
	if not is_safe_cloud_asset_name(file_name): return false
	var lower := file_name.to_lower()
	var is_mesh_json := lower.ends_with(".mesh.json") \
		or lower.get_extension() == "json"
	return is_mesh_json or not preload("res://addons/roblox_runtime/published_asset_links.gd").bxms_name_digest(file_name).is_empty() or lower.get_extension() in [
		"png", "jpg", "jpeg", "webp", "bmp", "tga",
		"res", "tres", "mesh", "obj", "glb", "gltf", "fbx", "bin"
	]


func _write_text_file(path: String, value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(value)
		file.close()

func _restore_cached_inline_map_assets(folder: String, map_data: Dictionary, record: Dictionary) -> void:
	var asset_blobs: Dictionary = map_data.get("mode_asset_blobs", {}) if map_data.get("mode_asset_blobs", {}) is Dictionary else {}
	var restored_total_bytes: int = 0
	for file_name_variant in asset_blobs.keys():
		var file_name: String = str(file_name_variant).strip_edges()
		var encoded_blob: String = str(asset_blobs.get(file_name_variant, "")).strip_edges()
		if not is_safe_cloud_asset_name(file_name) or encoded_blob.is_empty():
			continue
		if _is_audio_asset_name(file_name) or file_name.to_lower().ends_with(".bxms"):
			continue
		var estimated_bytes: int = int(float(encoded_blob.length()) * 0.75)
		if estimated_bytes > MAX_RESTORED_INLINE_ASSET_BYTES or restored_total_bytes + estimated_bytes > MAX_RESTORED_INLINE_ASSET_TOTAL_BYTES:
			continue
		var file_bytes: PackedByteArray = Marshalls.base64_to_raw(encoded_blob)
		if file_bytes.is_empty():
			continue
		restored_total_bytes += file_bytes.size()
		var target_file := FileAccess.open(folder.path_join(file_name), FileAccess.WRITE)
		if target_file == null:
			continue
		target_file.store_buffer(file_bytes)
		target_file.close()
	var thumbnail_data: String = str(record.get("thumbnail", "")).strip_edges()
	var image_bytes: PackedByteArray = _decode_inline_image_bytes(thumbnail_data)
	if not image_bytes.is_empty():
		var asset_urls: Dictionary = map_data.get("mode_asset_urls", {}) if map_data.get("mode_asset_urls", {}) is Dictionary else {}
		var image_name := "thumbnail.png" if asset_urls.has("icon.png") else "icon.png"
		var icon_file := FileAccess.open(folder.path_join(image_name), FileAccess.WRITE)
		if icon_file:
			icon_file.store_buffer(image_bytes)
			icon_file.close()

func _prepare_map_data_for_cache(map_data_variant: Variant) -> Dictionary:
	if not (map_data_variant is Dictionary):
		return {}
	# Only root-level asset fields are rewritten below. A deep copy of a large
	# RBXL manifest doubled memory and was a major source of publish/join stalls.
	var map_data: Dictionary = (map_data_variant as Dictionary).duplicate(false)
	var asset_blobs: Dictionary = map_data.get("mode_asset_blobs", {}) if map_data.get("mode_asset_blobs", {}) is Dictionary else {}
	if asset_blobs.is_empty():
		return map_data
	var kept_blobs: Dictionary = {}
	var skipped_count: int = 0
	var kept_total_bytes: int = 0
	for file_name_variant in asset_blobs.keys():
		var file_name: String = str(file_name_variant).strip_edges()
		var encoded_blob: String = str(asset_blobs.get(file_name_variant, "")).strip_edges()
		if file_name.is_empty() or encoded_blob.is_empty():
			continue
		var estimated_bytes: int = int(float(encoded_blob.length()) * 0.75)
		if _is_audio_asset_name(file_name) \
			or estimated_bytes > MAX_RESTORED_INLINE_ASSET_BYTES \
			or kept_total_bytes + estimated_bytes > MAX_RESTORED_INLINE_ASSET_TOTAL_BYTES:
			skipped_count += 1
			continue
		kept_blobs[file_name] = encoded_blob
		kept_total_bytes += estimated_bytes
	if kept_blobs.is_empty():
		map_data.erase("mode_asset_blobs")
	else:
		map_data["mode_asset_blobs"] = kept_blobs
	if skipped_count > 0:
		map_data["mode_asset_warning"] = "Skipped %d heavy inline asset(s) while caching this map. Gameplay can start without blocking on media." % skipped_count
	return map_data

func _is_audio_asset_name(file_name: String) -> bool:
	var extension: String = file_name.get_extension().to_lower()
	return extension == "mp3" or extension == "ogg" or extension == "wav"

func _get_file_size_bytes(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var length: int = file.get_length()
	file.close()
	return length

func _cached_map_contains_inline_asset_blobs(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var needle := "\"mode_asset_blobs\""
	var overlap := ""
	while file.get_position() < file.get_length():
		var remaining: int = file.get_length() - file.get_position()
		var chunk_size: int = mini(remaining, 64 * 1024)
		var text := overlap + file.get_buffer(chunk_size).get_string_from_utf8()
		if text.find(needle) >= 0:
			file.close()
			return true
		overlap = text.right(mini(text.length(), needle.length()))
	file.close()
	return false

func _normalize_cloud_map_record(payload: Variant) -> Dictionary:
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		# Unwrap nested "data" wrapper first (PostgREST-compatible response envelope)
		if payload_dict.has("data") and not (payload_dict.has("map_data") or payload_dict.has("name") or payload_dict.has("cloud_version_id") or payload_dict.has("id")):
			return _normalize_cloud_map_record(payload_dict["data"])
		if payload_dict.has("map_data") or payload_dict.has("data") or payload_dict.has("name") or payload_dict.has("cloud_version_id") or payload_dict.has("id"):
			return payload_dict
	if payload is Array:
		var payload_array: Array = payload
		if not payload_array.is_empty():
			return _normalize_cloud_map_record(payload_array[0])
	return {}

func _extract_cloud_version_id(payload: Variant, fallback: String = "") -> String:
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		for key in ["cloud_version_id", "version_id", "updated_at"]:
			var value: String = str(payload_dict.get(key, "")).strip_edges()
			if not value.is_empty():
				return value
		if payload_dict.has("data"):
			return _extract_cloud_version_id(payload_dict["data"], fallback)
	if payload is Array:
		var payload_array: Array = payload
		if not payload_array.is_empty():
			return _extract_cloud_version_id(payload_array[0], fallback)
	return fallback.strip_edges()

func _normalize_auth_payload(payload: Variant) -> Dictionary:
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		if payload_dict.has("session") and payload_dict["session"] is Dictionary:
			var session_payload: Dictionary = payload_dict["session"]
			if not session_payload.has("user") and payload_dict.has("user"):
				session_payload["user"] = payload_dict["user"]
			return session_payload
		return payload_dict
	return {}

func _extract_auth_error_code(payload: Variant) -> String:
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		for key in ["error_code", "code"]:
			var value: String = str(payload_dict.get(key, "")).strip_edges()
			if not value.is_empty():
				return value
	return ""

func new_map_upload_version() -> String:
	# Two saves can share a millisecond, including from separate Studio windows.
	var random := Crypto.new().generate_random_bytes(16)
	return "v_" + random.hex_encode() if random.size() == 16 else ""

func _resolve_cloud_map_id(map_name: String, map_metadata: Dictionary) -> String:
	for key in ["cloud_map_id", "map_id", "id"]:
		var existing_id: String = str(map_metadata.get(key, "")).strip_edges()
		if not existing_id.is_empty():
			return existing_id
	var clean_name: String = _sanitize_cache_key(map_name.to_lower())
	var generated := "%s_%s" % [_get_generated_id_prefix(), clean_name]
	# New experiences need an ID accepted by the persistence service, even
	# when the display name contains spaces or non-ASCII characters.
	var identifier := RegEx.create_from_string("^[A-Za-z0-9_:-]{1,160}$")
	return generated if identifier.search(generated) != null else "place_" + generated.sha256_text()

func _get_generated_id_prefix() -> String:
	if not _auth_user_id.is_empty():
		return _auth_user_id
	var fallback_username: String = _sanitize_cache_key(get_current_username().to_lower())
	return fallback_username if not fallback_username.is_empty() else "player"

func _pick_dictionary_fields(source: Dictionary, allowed_keys: Array[String]) -> Dictionary:
	var filtered: Dictionary = {}
	for allowed_key in allowed_keys:
		if source.has(allowed_key):
			filtered[allowed_key] = source[allowed_key]
	return filtered

func _quote_postgrest_value(value: String) -> String:
	var escaped: String = value.replace("\\", "\\\\").replace("\"", "\\\"")
	return "\"%s\"" % escaped

func _filter_fresh_active_servers(servers: Array) -> Array:
	var filtered: Array = []
	for server_variant in servers:
		if not (server_variant is Dictionary):
			continue
		var server: Dictionary = server_variant
		if _is_server_record_fresh(server):
			filtered.append(server)
	return filtered

func _is_server_record_fresh_within_window(server_info: Dictionary, freshness_window_seconds: int) -> bool:
	var safe_window_seconds: int = maxi(freshness_window_seconds, 1)
	var last_seen_epoch: int = int(server_info.get("last_seen", 0))
	if last_seen_epoch > 0:
		return (int(Time.get_unix_time_from_system()) - last_seen_epoch) <= safe_window_seconds
	var last_seen_at: String = str(server_info.get("last_seen_at", "")).strip_edges()
	if last_seen_at.is_empty():
		return true
	var last_seen_unix: int = Time.get_unix_time_from_datetime_string(last_seen_at)
	if last_seen_unix <= 0:
		return true
	return (Time.get_unix_time_from_system() - float(last_seen_unix)) <= safe_window_seconds

func _dedupe_published_maps_by_id(maps: Array) -> Array:
	var deduped: Array = []
	var seen: Dictionary = {}
	for map_variant in maps:
		if not (map_variant is Dictionary):
			continue
		var map_record: Dictionary = map_variant
		var dedupe_key: String = str(map_record.get("id", "")).strip_edges()
		if dedupe_key.is_empty():
			continue
		if seen.has(dedupe_key):
			var existing_index: int = int(seen[dedupe_key])
			var existing_record: Dictionary = deduped[existing_index]
			# A page boundary can repeat one ID. Titles are not unique.
			existing_record["likes_count"] = maxi(int(existing_record.get("likes_count", 0)), int(map_record.get("likes_count", 0)))
			existing_record["visits_count"] = maxi(int(existing_record.get("visits_count", 0)), int(map_record.get("visits_count", 0)))
			deduped[existing_index] = existing_record
			continue
		seen[dedupe_key] = deduped.size()
		deduped.append(map_record.duplicate(true))
	return deduped

func _is_server_record_fresh(server_info: Dictionary) -> bool:
	var last_seen: String = str(server_info.get("last_seen_at", "")).strip_edges()
	if last_seen.is_empty():
		return true
	var last_seen_unix: int = Time.get_unix_time_from_datetime_string(last_seen)
	if last_seen_unix <= 0:
		return true
	return (Time.get_unix_time_from_system() - float(last_seen_unix)) <= ACTIVE_SERVER_TTL_SECONDS

func _sanitize_cache_key(value: String) -> String:
	var safe_value: String = value.strip_edges()
	for bad_char in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		safe_value = safe_value.replace(bad_char, "_")
	return safe_value if not safe_value.is_empty() else "cloud_map"

func _decode_inline_image_bytes(value: String) -> PackedByteArray:
	var encoded_value: String = value.strip_edges()
	if encoded_value.begins_with("data:image/"):
		var comma_index: int = encoded_value.find(",")
		if comma_index >= 0:
			encoded_value = encoded_value.substr(comma_index + 1)
	elif encoded_value.begins_with("base64:"):
		encoded_value = encoded_value.substr(7)
	else:
		return PackedByteArray()
	return Marshalls.base64_to_raw(encoded_value)

func _get_legacy_auth_session_candidates() -> Array[String]:
	var candidates: Array[String] = []
	if FileAccess.file_exists(LEGACY_AUTH_SESSION_PATH):
		candidates.append(LEGACY_AUTH_SESSION_PATH)
	if FileAccess.file_exists(LEGACY_CURRENT_AUTH_SESSION_PATH) and not candidates.has(LEGACY_CURRENT_AUTH_SESSION_PATH):
		candidates.append(LEGACY_CURRENT_AUTH_SESSION_PATH)
	var old_runtime_root := DirAccess.open(RUNTIME_AUTH_SESSION_ROOT_PATH)
	if old_runtime_root != null:
		old_runtime_root.list_dir_begin()
		var runtime_entry: String = old_runtime_root.get_next()
		while not runtime_entry.is_empty():
			if old_runtime_root.current_is_dir() and runtime_entry != "." and runtime_entry != "..":
				var old_runtime_path: String = RUNTIME_AUTH_SESSION_ROOT_PATH.path_join(runtime_entry).path_join("supabase_auth_session.json")
				if FileAccess.file_exists(old_runtime_path) and not candidates.has(old_runtime_path):
					candidates.append(old_runtime_path)
			runtime_entry = old_runtime_root.get_next()
		old_runtime_root.list_dir_end()
	var legacy_profiles_dir := DirAccess.open("user://profiles")
	if legacy_profiles_dir != null:
		legacy_profiles_dir.list_dir_begin()
		var entry: String = legacy_profiles_dir.get_next()
		while not entry.is_empty():
			if legacy_profiles_dir.current_is_dir() and entry != "." and entry != "..":
				var candidate_path: String = "user://profiles/%s/supabase_auth_session.json" % entry
				if FileAccess.file_exists(candidate_path) and not candidates.has(candidate_path):
					candidates.append(candidate_path)
			entry = legacy_profiles_dir.get_next()
		legacy_profiles_dir.list_dir_end()
	return candidates

func _resolve_username(preferred_username: String) -> String:
	var clean_username: String = preferred_username.strip_edges()
	if clean_username.is_empty():
		clean_username = get_current_username()
	return clean_username

func _make_unique_username_variant(base_username: String, user_id: String) -> String:
	var clean_base: String = base_username.strip_edges()
	if clean_base.is_empty():
		clean_base = "Player"
	var suffix_source: String = user_id.replace("-", "")
	var suffix: String = suffix_source.substr(0, mini(6, suffix_source.length())).to_upper()
	return "%s-%s" % [clean_base, suffix]

func _is_unique_username_conflict(response: Dictionary) -> bool:
	if bool(response.get("ok", false)):
		return false
	var error_blob: String = str(response.get("error", ""))
	var payload: Variant = response.get("data", null)
	if payload != null:
		error_blob += " " + JSON.stringify(payload)
	var lowered: String = error_blob.to_lower()
	return lowered.find("profiles_username_key") >= 0 or (lowered.find("username") >= 0 and lowered.find("duplicate") >= 0)

func _auth_payload_contains_session(payload: Variant) -> bool:
	var normalized_payload: Dictionary = _normalize_auth_payload(payload)
	return not str(normalized_payload.get("access_token", "")).strip_edges().is_empty() and not str(normalized_payload.get("refresh_token", "")).strip_edges().is_empty()

func _map_auth_error_result(response: Dictionary, requested_username: String, during_signup: bool) -> Dictionary:
	var payload_blob: String = JSON.stringify(response.get("data", {})).to_lower()
	var error_blob: String = str(response.get("error", "")).to_lower() + " " + payload_blob
	if during_signup and (
		error_blob.find("already registered") >= 0
		or error_blob.find("user_already_exists") >= 0
		or error_blob.find("username_taken") >= 0
		or error_blob.find("username is already taken") >= 0
	):
		response["error"] = "That username is already taken."
	elif not during_signup and (
		error_blob.find("invalid login credentials") >= 0
		or error_blob.find("invalid_grant") >= 0
		or error_blob.find("failed to authenticate") >= 0
		or error_blob.find("missing bearer token") >= 0
	):
		response["error"] = "Invalid username or password."
	elif error_blob.find("password") >= 0 and (
		error_blob.find("at least 6") >= 0
		or error_blob.find("6 characters") >= 0
		or error_blob.find("too short") >= 0
		or error_blob.find("weak_password") >= 0
	):
		response["error"] = "Password must be at least %d characters long." % PASSWORD_MIN_LENGTH
	elif error_blob.find("email_address_invalid") >= 0:
		response["error"] = "Bobux account service rejected the hidden auth email format for this build."
	elif error_blob.find("email not confirmed") >= 0:
		response["error"] = "Email confirmation is still enabled in the account service. %s" % EMAIL_CONFIRMATION_HINT
	elif error_blob.find("signup is disabled") >= 0:
		response["error"] = "Bobux email/password sign-ups are disabled for this project."
	if during_signup and str(response.get("error", "")).strip_edges().is_empty():
		response["error"] = "Could not create the account for %s." % requested_username
	return response

# This function detects when sign-up really hit an already-existing auth user so the client can recover by signing in immediately.
func _looks_like_existing_auth_account(response: Dictionary) -> bool:
	var payload_blob: String = JSON.stringify(response.get("data", {})).to_lower()
	var error_blob: String = str(response.get("error", "")).to_lower() + " " + payload_blob
	return error_blob.find("already registered") >= 0 or error_blob.find("user_already_exists") >= 0

func _build_auth_email_from_username(preferred_username: String) -> String:
	var canonical_username: String = preferred_username.strip_edges().to_lower()
	var email_slug := ""
	for index in range(canonical_username.length()):
		var char_value: String = canonical_username.substr(index, 1)
		var is_letter: bool = (char_value >= "a" and char_value <= "z")
		var is_digit: bool = (char_value >= "0" and char_value <= "9")
		if is_letter or is_digit:
			email_slug += char_value
		else:
			email_slug += "-"
	while email_slug.find("--") >= 0:
		email_slug = email_slug.replace("--", "-")
	email_slug = email_slug.trim_prefix("-").trim_suffix("-")
	if email_slug.is_empty():
		email_slug = "player"
	var suffix: String = canonical_username.sha256_text().substr(0, 8)
	return "%s-%s@%s" % [email_slug, suffix, USERNAME_AUTH_EMAIL_DOMAIN]

func _profiles_result_from_ids(profile_ids: Array[String], request_name: String) -> Dictionary:
	var profiles_by_id: Dictionary = await _fetch_profiles_by_ids(profile_ids, request_name)
	if not profile_ids.is_empty() and profiles_by_id.is_empty():
		return _make_error_result(request_name, "Could not load linked profiles.")
	var profiles: Array = []
	for profile_id in profile_ids:
		if profiles_by_id.has(profile_id):
			profiles.append(profiles_by_id[profile_id])
	return {
		"ok": true,
		"endpoint": request_name,
		"status": 200,
		"data": _dedupe_profiles_by_username(profiles)
	}

func _fetch_profiles_by_ids(profile_ids: Array[String], request_name: String) -> Dictionary:
	var profiles_by_id: Dictionary = {}
	if profile_ids.is_empty():
		return profiles_by_id
	var encoded_ids: Array[String] = []
	for profile_id in profile_ids:
		if profile_id.strip_edges().is_empty():
			continue
		encoded_ids.append(_quote_postgrest_value(profile_id))
	if encoded_ids.is_empty():
		return profiles_by_id
	var profiles_endpoint_query: String = "%s?select=id,username,status,current_game,current_server_host,current_server_ip,current_server_port,updated_at,avatar_data&id=in.(%s)" % [
		profiles_endpoint,
		",".join(encoded_ids)
	]
	var profiles_response: Dictionary = await _request_json(profiles_endpoint_query, HTTPClient.METHOD_GET, null, request_name, PackedStringArray(), true)
	if not bool(profiles_response.get("ok", false)):
		return profiles_by_id
	for profile_variant in _extract_array_payload(profiles_response.get("data", [])):
		if not (profile_variant is Dictionary):
			continue
		var profile: Dictionary = profile_variant
		var profile_id: String = str(profile.get("id", "")).strip_edges()
		if not profile_id.is_empty():
			profiles_by_id[profile_id] = profile
	return profiles_by_id

# This function fetches accepted friendship rows between the current user and one other user.
func _fetch_friendship_rows_with_user(other_user_id: String, request_name: String) -> Array:
	if _auth_user_id.is_empty() or other_user_id.strip_edges().is_empty():
		return []
	var endpoint: String = "%s?select=user1,user2,status,created_at&status=eq.accepted&or=(and(user1.eq.%s,user2.eq.%s),and(user1.eq.%s,user2.eq.%s))" % [
		friendships_endpoint,
		_auth_user_id.uri_encode(),
		other_user_id.uri_encode(),
		other_user_id.uri_encode(),
		_auth_user_id.uri_encode()
	]
	var response: Dictionary = await _request_json(endpoint, HTTPClient.METHOD_GET, null, request_name, PackedStringArray(), true)
	if not bool(response.get("ok", false)):
		return []
	return _extract_array_payload(response.get("data", []))

# This function fetches pending friend request rows between two concrete users.
func _fetch_friend_request_rows_between_users(from_user_id: String, to_user_id: String, request_name: String) -> Array:
	var clean_from_user_id: String = from_user_id.strip_edges()
	var clean_to_user_id: String = to_user_id.strip_edges()
	if clean_from_user_id.is_empty() or clean_to_user_id.is_empty():
		return []
	var endpoint: String = "%s?select=from_user,to_user,status,created_at&from_user=eq.%s&to_user=eq.%s&status=eq.pending" % [
		friend_requests_endpoint,
		clean_from_user_id.uri_encode(),
		clean_to_user_id.uri_encode()
	]
	var response: Dictionary = await _request_json(endpoint, HTTPClient.METHOD_GET, null, request_name, PackedStringArray(), true)
	if not bool(response.get("ok", false)):
		return []
	return _extract_array_payload(response.get("data", []))

# This function deletes accepted friendship rows in either direction for one user pair.
func _delete_friendship_rows_between_users(user_a: String, user_b: String, request_name: String) -> Dictionary:
	var clean_user_a: String = user_a.strip_edges()
	var clean_user_b: String = user_b.strip_edges()
	if clean_user_a.is_empty() or clean_user_b.is_empty():
		return _make_error_result(request_name, "Friendship user ids are empty.")
	return await _request_json(
		"%s?or=(and(user1.eq.%s,user2.eq.%s),and(user1.eq.%s,user2.eq.%s))" % [
			friendships_endpoint,
			clean_user_a.uri_encode(),
			clean_user_b.uri_encode(),
			clean_user_b.uri_encode(),
			clean_user_a.uri_encode()
		],
		HTTPClient.METHOD_DELETE,
		null,
		request_name,
		PackedStringArray(["Prefer: return=representation"]),
		true
	)

# This function deletes pending friend request rows in either direction for one user pair.
func _delete_friend_request_rows_between_users(user_a: String, user_b: String, request_name: String) -> Dictionary:
	var clean_user_a: String = user_a.strip_edges()
	var clean_user_b: String = user_b.strip_edges()
	if clean_user_a.is_empty() or clean_user_b.is_empty():
		return _make_error_result(request_name, "Friend request user ids are empty.")
	return await _request_json(
		"%s?or=(and(from_user.eq.%s,to_user.eq.%s),and(from_user.eq.%s,to_user.eq.%s))" % [
			friend_requests_endpoint,
			clean_user_a.uri_encode(),
			clean_user_b.uri_encode(),
			clean_user_b.uri_encode(),
			clean_user_a.uri_encode()
		],
		HTTPClient.METHOD_DELETE,
		null,
		request_name,
		PackedStringArray(["Prefer: return=representation"]),
		true
	)

# This function removes redundant accepted friendship rows left behind by older buggy builds.
func _cleanup_duplicate_friendships(other_user_id: String) -> void:
	var rows: Array = await _fetch_friendship_rows_with_user(other_user_id, "cleanup_duplicate_friendships_fetch")
	await _cleanup_duplicate_friendship_rows(rows)

# This function deletes extra rows when multiple accepted friendships resolve to the same canonical pair.
func _cleanup_duplicate_friendship_rows(friendship_rows: Array) -> void:
	var seen_pairs: Dictionary = {}
	for row_variant in friendship_rows:
		if not (row_variant is Dictionary):
			continue
		var row: Dictionary = row_variant
		var user1: String = str(row.get("user1", "")).strip_edges()
		var user2: String = str(row.get("user2", "")).strip_edges()
		if user1.is_empty() or user2.is_empty():
			continue
		var pair: Dictionary = _build_friendship_pair(user1, user2)
		var pair_key: String = "%s|%s" % [str(pair.get("user1", "")), str(pair.get("user2", ""))]
		var is_non_canonical_row: bool = user1 != str(pair.get("user1", "")) or user2 != str(pair.get("user2", ""))
		if seen_pairs.has(pair_key) or is_non_canonical_row:
			await _delete_friendship_rows_between_users(user1, user2, "cleanup_duplicate_friendship_rows")
			await _upsert_friendship_pair(str(pair.get("user1", "")), str(pair.get("user2", "")), "cleanup_duplicate_friendship_rows_restore")
			break
		seen_pairs[pair_key] = true

# This function keeps only one visible friend per username so stale duplicate cloud identities do not render twice.
func _dedupe_profiles_by_username(profiles: Array) -> Array:
	var deduped: Array = []
	var seen: Dictionary = {}
	for profile_variant in profiles:
		if not (profile_variant is Dictionary):
			continue
		var profile: Dictionary = profile_variant
		var dedupe_key: String = _profile_dedupe_key(profile)
		if dedupe_key.is_empty():
			continue
		if seen.has(dedupe_key):
			continue
		seen[dedupe_key] = true
		deduped.append(profile)
	return deduped

# This function collapses duplicate incoming requests that belong to the same visible sender name.
func _dedupe_friend_requests_by_sender(requests: Array) -> Array:
	var deduped: Array = []
	var seen: Dictionary = {}
	for request_variant in requests:
		if not (request_variant is Dictionary):
			continue
		var request_row: Dictionary = request_variant
		var sender_profile: Dictionary = request_row.get("sender_profile", {}) if request_row.get("sender_profile", {}) is Dictionary else {}
		var dedupe_key: String = _profile_dedupe_key(sender_profile)
		if dedupe_key.is_empty():
			dedupe_key = str(request_row.get("from_user", "")).strip_edges().to_lower()
		if dedupe_key.is_empty() or seen.has(dedupe_key):
			continue
		seen[dedupe_key] = true
		deduped.append(request_row)
	return deduped

# This function collapses duplicate outgoing requests that target the same visible username.
func _dedupe_friend_requests_by_target(requests: Array) -> Array:
	var deduped: Array = []
	var seen: Dictionary = {}
	for request_variant in requests:
		if not (request_variant is Dictionary):
			continue
		var request_row: Dictionary = request_variant
		var target_profile: Dictionary = request_row.get("target_profile", {}) if request_row.get("target_profile", {}) is Dictionary else {}
		var dedupe_key: String = _profile_dedupe_key(target_profile)
		if dedupe_key.is_empty():
			dedupe_key = str(request_row.get("to_user", "")).strip_edges().to_lower()
		if dedupe_key.is_empty() or seen.has(dedupe_key):
			continue
		seen[dedupe_key] = true
		deduped.append(request_row)
	return deduped

# This function derives one stable dedupe key for profile lists and social cards.
func _profile_dedupe_key(profile: Dictionary) -> String:
	var username: String = str(profile.get("username", "")).strip_edges().to_lower()
	if not username.is_empty():
		return username
	return str(profile.get("id", "")).strip_edges().to_lower()

func _build_friendship_pair(user_a: String, user_b: String) -> Dictionary:
	var clean_user_a: String = user_a.strip_edges()
	var clean_user_b: String = user_b.strip_edges()
	if clean_user_a <= clean_user_b:
		return {"user1": clean_user_a, "user2": clean_user_b}
	return {"user1": clean_user_b, "user2": clean_user_a}

# This function writes one canonical accepted friendship row after duplicate cleanup or acceptance.
func _upsert_friendship_pair(user_a: String, user_b: String, request_name: String) -> Dictionary:
	var pair: Dictionary = _build_friendship_pair(user_a, user_b)
	return await _request_json(
		"%s?on_conflict=user1,user2" % friendships_endpoint,
		HTTPClient.METHOD_POST,
		{
			"user1": str(pair.get("user1", "")).strip_edges(),
			"user2": str(pair.get("user2", "")).strip_edges(),
			"status": "accepted",
			"created_at": Time.get_datetime_string_from_system(true, true)
		},
		request_name,
		PackedStringArray(["Prefer: resolution=merge-duplicates,return=representation"]),
		true
	)

func _get_config_value(setting_suffix: String, env_name: String, fallback: String) -> String:
	var env_value: String = OS.get_environment(env_name).strip_edges() if not env_name.is_empty() else ""
	if not env_value.is_empty():
		return env_value
	var project_setting: String = "application/config/%s" % setting_suffix
	if ProjectSettings.has_setting(project_setting):
		return str(ProjectSettings.get_setting(project_setting, fallback)).strip_edges()
	return fallback

func _normalize_endpoint(endpoint: String) -> String:
	var clean_endpoint: String = endpoint.strip_edges()
	if clean_endpoint.is_empty():
		return "/"
	if clean_endpoint.begins_with("http://") or clean_endpoint.begins_with("https://"):
		return clean_endpoint
	if clean_endpoint.begins_with("/"):
		return clean_endpoint
	return "/" + clean_endpoint

static func _make_error_result(endpoint: String, error_message: String, error_code: int = ERR_CANT_CONNECT, status_code: int = 0, data: Variant = null) -> Dictionary:
	return {
		"ok": false,
		"endpoint": endpoint,
		"status": status_code,
		"error_code": error_code,
		"error": error_message,
		"data": data
	}

func _extract_array_payload(payload: Variant) -> Array:
	if payload is Array:
		return payload
	if payload is Dictionary:
		var payload_dict: Dictionary = payload
		if payload_dict.has("data") and payload_dict["data"] is Array:
			return payload_dict["data"]
		return [payload_dict]
	return []

func get_direct_messages(peer: String, before := 0, after := 0) -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("direct_messages")
	if not auth.get("ok", false): return auth
	return await _request_authenticated_auth_json("/social/messages/%s?before=%d&after=%d" % [peer.uri_encode(), before, after], HTTPClient.METHOD_GET, null, "direct_messages")

func send_direct_message(peer: String, text: String, request_id: String) -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("send_direct_message")
	if not auth.get("ok", false): return auth
	return await _request_authenticated_auth_json("/social/messages/" + peer.uri_encode(), HTTPClient.METHOD_POST, {"text": text, "request_id": request_id}, "send_direct_message")

func get_direct_message_summaries() -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("direct_message_summaries")
	if not auth.get("ok", false): return auth
	return await _request_authenticated_auth_json("/social/messages", HTTPClient.METHOD_GET, null, "direct_message_summaries")

func mark_direct_messages_read(peer: String, through_seq: int) -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("mark_direct_messages_read")
	if not auth.get("ok", false): return auth
	return await _request_authenticated_auth_json("/social/messages/%s/read" % peer.uri_encode(), HTTPClient.METHOD_POST, {"through_seq": through_seq}, "mark_direct_messages_read")

func vote_for_map(map_id: String, value: int) -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("vote_for_map")
	if not auth.get("ok", false): return auth
	return await _request_authenticated_auth_json("/social/maps/" + map_id.uri_encode() + "/vote", HTTPClient.METHOD_POST, {"vote": value}, "vote_for_map")

func convert_roblox_place(path: String, index_rows: bool = false) -> Dictionary:
	var auth: Dictionary = await _ensure_data_api_session("import_place")
	if not bool(auth.get("ok", false)): return auth
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"ok": false, "error": "Не удалось открыть выбранный файл. Скопируйте его в Downloads и выберите снова."}
	if file.get_length() > 32 * 1024 * 1024:
		file.close()
		return {"ok": false, "error": "Мобильный импорт поддерживает файлы до 32 МБ."}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var headers := PackedStringArray(["Content-Type: application/octet-stream", "Authorization: Bearer " + _auth_access_token])
	var url := project_url.trim_suffix("/") + "/studio/import-place"
	if index_rows:
		return await _download_studio_place_rows(url, bytes, headers)
	return await _request_http_bytes(url, HTTPClient.METHOD_POST, bytes, "import_place", headers, 60.0)


func _download_studio_place_rows(url: String, bytes: PackedByteArray, headers: PackedStringArray) -> Dictionary:
	var directory_error := DirAccess.make_dir_recursive_absolute(MAP_TRANSFER_PATH)
	if directory_error != OK:
		return _make_error_result("import_place", "Не удалось создать папку для загрузки карты.", directory_error)
	var stage := MAP_TRANSFER_PATH.path_join("%d-%d-%d.studio.part" % [OS.get_process_id(), get_instance_id(), Time.get_ticks_usec()])
	_map_transfer_paths[stage] = true
	headers.append("Accept: %s, application/json" % STUDIO_ROWS_MEDIA_TYPE)
	var source_sha256 := _sha256_bytes(bytes)
	var result := await _request_file(url, stage, "import_place", headers, 60.0, MAX_STUDIO_IMPORT_RESPONSE,
		HTTP_MAP_DATA_CHUNK_SIZE, true, HTTPClient.METHOD_POST, bytes)
	var downloaded_size := _get_file_size_bytes(stage)
	if bool(result.get("ok", false)) and int(result.get("status", 0)) == 200:
		for header: String in result.get("headers", PackedStringArray()):
			var media_type := header.get_slice(":", 1).get_slice(";", 0).strip_edges().to_lower()
			if header.get_slice(":", 0).to_lower() == "content-type" and media_type == STUDIO_ROWS_MEDIA_TYPE:
				_map_transfer_paths.erase(stage)
				# Studio keeps this file open until the indexed import ends.
				return {"ok": true, "studio_rows_path": stage, "source_sha256": source_sha256}
		# Servers from before the indexed transport still return an envelope.
		var payload := await _read_json_dictionary_file_async(stage)
		if not payload.is_empty():
			result = {"ok": true, "data": payload}
		else:
			result = _make_error_result("import_place", "Сервер вернул некорректную структуру карты.", ERR_PARSE_ERROR)
	elif bool(result.get("ok", false)):
		result = _make_error_result("import_place", "Сервер передал только часть карты.", ERR_FILE_CORRUPT, int(result.status))
	elif downloaded_size > 0 and downloaded_size <= 65536:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(stage)) == OK and json.data is Dictionary and json.data.has("error"):
			result["error"] = str(json.data.error)
	if FileAccess.file_exists(stage):
		DirAccess.remove_absolute(stage)
	_map_transfer_paths.erase(stage)
	return result


func _confirm_catalog_publication(payload: Dictionary) -> Dictionary:
	if str(payload.get("visibility", "public")) == "private": return {"ok": true, "fee": 0}
	var response: Dictionary = await _request_authenticated_auth_json("/creator/quote", HTTPClient.METHOD_POST,
		{"item_id": str(payload.get("id", "")), "category": str(payload.get("category", payload.get("item_kind", "model"))), "visibility": "public", "price_robux": payload.get("price_robux", null)}, "publication_quote")
	if not bool(response.get("ok", false)): return response
	var quote: Dictionary = response.get("data", {})
	if not bool(quote.get("allowed", false)):
		return {"ok": false, "error": str(quote.get("error", "Публикация недоступна."))}
	var fee := int(quote.get("fee", 0))
	if fee <= 0: return {"ok": true, "fee": 0}
	var dialog := ConfirmationDialog.new()
	dialog.title = "Публикация в каталоге"
	dialog.dialog_text = "Бесплатные публикации этого типа на месяц закончились.\nДополнительная публикация: %d Boblox.\nОсталось до общего месячного предела: %d.\nРедактирование этой вещи бесплатно." % [fee, int(quote.get("remaining", 0))]
	dialog.ok_button_text = "Опубликовать · %d Boblox" % fee
	dialog.cancel_button_text = "Отмена"
	var accepted := [false]
	dialog.confirmed.connect(func(): accepted[0] = true)
	add_child(dialog)
	dialog.popup_centered(Vector2i(480, 190))
	while is_instance_valid(dialog) and dialog.visible:
		await get_tree().process_frame
	dialog.queue_free()
	return {"ok": accepted[0], "fee": fee, "error": "Публикация отменена." if not accepted[0] else ""}
