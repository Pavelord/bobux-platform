extends Node

# Engine-only HTTP broker. Never pass this Node or credentials into Luau.
var endpoint := ""
var server_id := ""
var experience_id := ""
var _credential := ""
var _lease := ""
var _expires_at := 0.0
var _leasing := false
var _next_ticket := 1
var _requests: Dictionary = {}
var _configuration_error := ""

func configure(config: Dictionary, experience: String) -> void:
	endpoint = str(config.get("url", "")).trim_suffix("/")
	server_id = str(config.get("server_id", ""))
	_credential = str(config.get("credential", ""))
	experience_id = experience
	var local_url := RegEx.new()
	local_url.compile("^http://(127\\.0\\.0\\.1|localhost):([0-9]{1,5})(/[^?#@]*)?$")
	var parsed := local_url.search(endpoint)
	var loopback := parsed != null and int(parsed.get_string(2)) > 0 and int(parsed.get_string(2)) <= 65535
	if not (endpoint.begins_with("https://") or loopback) or "@" in endpoint or "?" in endpoint or "#" in endpoint:
		_configuration_error = "INVALID_PERSISTENCE_ENDPOINT"
	elif server_id.is_empty() or _credential.to_utf8_buffer().size() < 32 or experience_id.is_empty():
		_configuration_error = "PERSISTENCE_NOT_CONFIGURED"

func begin(operation: String, payload: Dictionary) -> int:
	var ticket := _next_ticket
	_next_ticket += 1
	for old_ticket in _requests.keys():
		if int(_requests[old_ticket].deadline) < Time.get_ticks_msec(): _requests.erase(old_ticket)
	if _requests.size() >= 64:
		return -1
	_requests[ticket] = {"done": false, "deadline": Time.get_ticks_msec() + 45000}
	_run.call_deferred(ticket, operation, payload.duplicate(true))
	return ticket

func poll(ticket: int) -> Dictionary:
	if not _requests.has(ticket): return {"done": true, "error": "INVALID_OR_EXPIRED_REQUEST"}
	var response: Dictionary = _requests[ticket]
	if response.done:
		_requests.erase(ticket)
		return response
	if Time.get_ticks_msec() > int(response.deadline):
		_requests.erase(ticket)
		return {"done": true, "error": "PERSISTENCE_TIMEOUT"}
	return {"done": false}

func _run(ticket: int, operation: String, payload: Dictionary) -> void:
	if not _configuration_error.is_empty():
		_finish(ticket, {"error": _configuration_error})
		return
	if operation not in ["read", "cas"]:
		_finish(ticket, {"error": "INVALID_PERSISTENCE_OPERATION"})
		return
	var lease_error: String = await _ensure_lease()
	if not lease_error.is_empty():
		_finish(ticket, {"error": lease_error})
		return
	var response: Dictionary = await _post(operation, payload, _lease)
	if int(response.get("status", 0)) == 401:
		_lease = ""
		lease_error = await _ensure_lease()
		if lease_error.is_empty(): response = await _post(operation, payload, _lease)
		else: response = {"error": lease_error}
	_finish(ticket, response)

func _finish(ticket: int, response: Dictionary) -> void:
	if not _requests.has(ticket): return
	_requests[ticket] = {"done": true, "result": response.get("result"), "error": response.get("error", ""), "deadline": Time.get_ticks_msec() + 45000}

func _ensure_lease() -> String:
	while _leasing:
		await get_tree().process_frame
	if not _lease.is_empty() and _expires_at > Time.get_unix_time_from_system() * 1000 + 5000: return ""
	_leasing = true
	var response: Dictionary = await _post("lease", {"serverId": server_id, "experienceId": experience_id}, _credential)
	_leasing = false
	if not str(response.get("error", "")).is_empty(): return str(response.error)
	var grant: Dictionary = response.get("result", {})
	_lease = str(grant.get("lease", ""))
	_expires_at = float(grant.get("expiresAt", 0))
	return "" if not _lease.is_empty() else "INVALID_LEASE_RESPONSE"

func _post(route: String, payload: Dictionary, token: String) -> Dictionary:
	# Retry the identical CAS payload, including its idempotency request ID.
	# A lost acknowledgement must not rerun the game transform as a new write.
	var result: Dictionary = {}
	for attempt in range(3):
		result = await _post_once(route, payload, token)
		if str(result.get("error", "")) != "PERSISTENCE_NETWORK_ERROR": return result
		if attempt < 2: await get_tree().create_timer(0.1 * pow(2.0, attempt)).timeout
	return result

func _post_once(route: String, payload: Dictionary, token: String) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 10.0
	request.max_redirects = 0
	request.body_size_limit = 2 * 1024 * 1024
	add_child(request)
	var error := request.request(endpoint + "/" + route, PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + token]), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		request.queue_free()
		return {"error": "PERSISTENCE_NETWORK_ERROR"}
	var raw: Array = await request.request_completed
	request.queue_free()
	if int(raw[0]) != HTTPRequest.RESULT_SUCCESS: return {"error": "PERSISTENCE_NETWORK_ERROR"}
	var status := int(raw[1])
	var decoded: Variant = JSON.parse_string((raw[3] as PackedByteArray).get_string_from_utf8())
	if not decoded is Dictionary: return {"error": "INVALID_PERSISTENCE_RESPONSE", "status": status}
	if status < 200 or status >= 300: return {"error": str(decoded.get("error", "PERSISTENCE_HTTP_ERROR")), "status": status}
	return {"result": decoded, "status": status}
