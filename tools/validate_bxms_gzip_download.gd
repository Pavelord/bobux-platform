extends SceneTree
const Links = preload("res://addons/roblox_runtime/published_asset_links.gd")
func _initialize() -> void: run.call_deferred()
func request_to_file(url: String, path: String, cap: int) -> Dictionary:
	var req := HTTPRequest.new()
	req.use_threads = false
	req.accept_gzip = true
	req.download_chunk_size = 4096
	req.body_size_limit = cap
	req.timeout = 10
	req.download_file = path
	root.add_child(req)
	var err := req.request(url, PackedStringArray(["Accept: application/octet-stream", "Accept-Encoding: gzip"]))
	if err != OK:
		req.free()
		return {"transport": -1, "http": 0}
	var r: Array = await req.request_completed
	req.queue_free()
	return {"transport": int(r[0]), "http": int(r[1])}
func file_size(path: String) -> int:
	var handle := FileAccess.open(path, FileAccess.READ)
	return handle.get_length() if handle != null else 0
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		quit(2)
		return
	var base := "http://127.0.0.1:" + args[0]
	var folder := args[1]
	var expected := args[2]
	var good := await request_to_file(base + "/ok", folder.path_join("good.download"), 8192)
	if good.transport == HTTPRequest.RESULT_TIMEOUT:
		print("[gzip-diagnostic] retry initial localhost timeout")
		good = await request_to_file(base + "/ok", folder.path_join("good.download"), 8192)
	var capped := await request_to_file(base + "/large", folder.path_join("cap.download"), 8192)
	var truncated := await request_to_file(base + "/truncated", folder.path_join("truncated.download"), 8192)
	var wrong := await request_to_file(base + "/wrong", folder.path_join("wrong.download"), 8192)
	print("[gzip-diagnostic] good=",good," bytes=",file_size(folder.path_join("good.download"))," sha_match=",FileAccess.get_sha256(folder.path_join("good.download")) == expected," expected_length=",expected.length())
	var good_valid: bool = good.transport == HTTPRequest.RESULT_SUCCESS and good.http == 200 and Links.valid_bxms_file(folder.path_join("good.download"), expected)
	var cap_valid: bool = capped.transport == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED and file_size(folder.path_join("cap.download")) <= 8192
	var trunc_rejected: bool = truncated.transport != HTTPRequest.RESULT_SUCCESS or not Links.valid_bxms_file(folder.path_join("truncated.download"), expected)
	var wrong_rejected: bool = wrong.transport == HTTPRequest.RESULT_SUCCESS and not Links.valid_bxms_file(folder.path_join("wrong.download"), expected)
	var passed: bool = good_valid and cap_valid and trunc_rejected and wrong_rejected
	print("[bxms-gzip] valid=",good_valid," cap=",cap_valid," cap_result=",capped," truncated=",trunc_rejected," result=",truncated," wrong=",wrong_rejected," PASS=",passed)
	quit(0 if passed else 1)