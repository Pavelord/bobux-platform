extends RefCounted
## Show actionable errors instead of dumping HTTP response bodies into the
## dialog. Keep local validation text and explicit revision conflicts intact.
static func explain(result: Dictionary, fallback: String = "Publication failed.") -> String:
	var raw := str(result.get("error", "")).strip_edges()
	var status := int(result.get("status", 0))
	if raw.is_empty() and status <= 0: return fallback
	if not raw.is_empty() and not raw.begins_with("HTTP ") and not raw.begins_with("{"):
		return raw.left(420)
	match status:
		401: return "Sign in again before publishing."
		403: return "Bobux refused this write (403). Check your account and whether cloud publishing is enabled."
		408, 504: return "The cloud did not reply in time. Check your maps before trying again."
		409: return "This place changed. Reopen the current cloud version or publish a separate copy."
		413: return "The upload is too large. Reduce the size of the map or its media."
		415: return "Unsupported media. Check the original file and re-import it."
		429: return "Storage is busy or the upload quota was reached. Wait before trying again."
		500, 502, 503: return "Cloud publishing is temporarily unavailable (%d). Try again later." % status
		507: return "Cloud storage is full. Keep a local draft and try again later."
	if status > 0: return "%s (HTTP %d)" % [fallback, status]
	return "Could not reach Bobux. Check the connection before trying again."
