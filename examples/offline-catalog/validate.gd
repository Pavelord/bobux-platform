extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert("offline-catalog-fixture-" in OS.get_user_data_dir().replace("\\", "/"), "Fixture must use isolated application data")
	var packed := load("res://demo.tscn") as PackedScene
	assert(packed != null)
	var sample := packed.instantiate() as Control
	root.add_child(sample)
	root.size = Vector2i(1000, 720)
	root.content_scale_size = root.size
	await _settle()
	var grid: Control = sample.get("_grid")
	var first: Dictionary = grid.get("_active")
	assert((sample.get("_items") as Array).size() == 640)
	assert(first.size() > 0 and first.size() < 100)
	assert(first.has(0))
	assert(int((first[0] as Control).get_meta("sample_id")) == 0)
	var start_count := first.size()
	sample.call("_jump", 1.0)
	await _settle()
	var last: Dictionary = grid.get("_active")
	assert(last.size() > 0 and last.size() < 100)
	assert(last.has(639) and not last.has(0))
	assert(int((last[639] as Control).get_meta("sample_id")) == 639)
	var end_count := last.size()
	sample.call("_jump", 0.0)
	await _settle()
	var back: Dictionary = grid.get("_active")
	assert(back.has(0) and not back.has(639))
	assert(int((back[0] as Control).get_meta("sample_id")) == 0)
	print("[offline_catalog_demo] PASS: 640 logical items; ", start_count, " top cards; ", end_count, " end cards; correct recycled identity")
	sample.queue_free()
	await process_frame
	quit(0)

func _settle() -> void:
	for i in range(8):
		await create_timer(0.024).timeout
		await process_frame
