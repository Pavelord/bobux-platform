extends SceneTree
## Synthetic header-only transport checks. Runtime geometry validation is
## exercised separately by validate_bxms_v2.gd; no map/network/audio access.
const LINKS := preload("res://addons/roblox_runtime/published_asset_links.gd")

func _initialize() -> void:
	var cases := [
		[1, 132, 1, true], [1, 131, 1, false],
		[2, 148, 1, true], [2, 147, 1, false],
		[0, 148, 1, false], [4, 300, 2, false],
		[3, 300, 2, true], [3, 299, 2, false], [3, 300, 1, false],
		[2, 148, 0, false], [2, 148, 65, false]
	]
	var passed := 0
	for i in cases.size():
		var item: Array = cases[i]
		var bytes := PackedByteArray()
		bytes.resize(item[1])
		bytes[0] = 66
		bytes[1] = 88
		bytes[2] = 77
		bytes[3] = 83
		bytes.encode_u32(4, item[0])
		bytes.encode_u32(8, item[2])
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(bytes)
		var digest := hash.finish().hex_encode()
		var target := "user://bxms-version-fixture-%s-%s.bxms" % [Time.get_ticks_usec(), i]
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			push_error("Fixture write failed")
			quit(1)
			return
		file.store_buffer(bytes)
		file.close()
		var actual := LINKS.valid_bxms_file(target, digest)
		var wrong := LINKS.valid_bxms_file(target, "0".repeat(64))
		DirAccess.remove_absolute(target)
		if actual == bool(item[3]) and not wrong:
			passed += 1
		else:
			push_error("BXMS transport version fixture case %s failed" % item)
	print("[BXMS transport versions] %d/%d" % [passed, cases.size()])
	quit(0 if passed == cases.size() else 1)

