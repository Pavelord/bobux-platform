extends Node
## Renders the asset itself, not its old screenshot or clothing atlas.
const PLAYER_PATH := "res://scenes/player/player.tscn"
const CACHE := "user://catalog_previews/v7/"
var _queue: Array[Dictionary] = []
var _running := false
var _viewport: SubViewport
var _world: Node3D
var _helper: Node3D
var _camera: Camera3D
var failures: Array[Dictionary] = []
var _tree_generation := 0
var _environment: WorldEnvironment
var _preview_targets: Dictionary = {}
var _next_serial := 1
var _target_hooks: Dictionary = {}
var _last_preview_request_msec := 0
var _memory_cache: Dictionary = {}
var _memory_lru: Array[String] = []

func _enter_tree() -> void:
	_tree_generation += 1
	if not _queue.is_empty() and not _running:
		_running = true
		call_deferred("_drain")

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
	var preferences := get_node_or_null("/root/ClientPreferences")
	if preferences != null: preferences.changed.connect(_on_preferences_changed)

func _ensure_render_scene() -> void:
	if is_instance_valid(_viewport): return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(192, 192) if OS.has_feature("mobile") else Vector2i(384, 384)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	_world = Node3D.new()
	_world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_world)
	var environment := WorldEnvironment.new()
	_environment = environment
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color.WHITE
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.75
	_world.add_child(environment)
	for rotation in [Vector3(-35, -35, 0), Vector3(-15, 145, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = rotation
		light.light_energy = 0.75 if rotation.y < 0 else 0.3
		_world.add_child(light)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.01
	_camera.far = 100000
	_world.add_child(_camera)
	_camera.current = true
	_helper = _mannequin()
	_world.add_child(_helper)
	_helper.hide()

func _exit_tree() -> void:
	_tree_generation += 1
	_queue.clear()
	_preview_targets.clear()
	_target_hooks.clear()
	_memory_cache.clear()
	_memory_lru.clear()
	_running = false

func request_preview(item: Dictionary, target: TextureRect) -> void:
	if not is_instance_valid(target): return
	_last_preview_request_msec = Time.get_ticks_msec()
	cancel_preview(target)
	target.texture = null
	target.tooltip_text = ""
	var data: Dictionary = item.data if item.get("data") is Dictionary else {}
	var kind := str(item.get("winterfest_kind", data.get("winterfest_reward", "")))
	var file := str({"snowman":"snowman", "christmas":"christmas", "head":"2027"}.get(kind, ""))
	if not file.is_empty():
		var icon := "res://assets/events/winterfest/reward-%s.png" % file
		var model := "res://assets/events/winterfest/%s.glb" % file
		if item.get("thumbnail") == icon and item.get("source_url") == model:
			target.texture = load(icon) as Texture2D
			if target.texture != null: return
	var id := target.get_instance_id()
	var entry := {"item":item,"target":weakref(target),"queued":false,"cancelled":false,"rendered_theme":"","complete":false,"serial":_next_serial}
	_next_serial += 1
	_preview_targets[id] = entry
	# A pooled TextureRect connects its visibility/lifetime hooks once, not
	# on every item rebound while scrolling.
	if not _target_hooks.has(id):
		var hooks := {"visible_cb":_queue_preview_id.bind(id),"entered_cb":_defer_queue.bind(id),"exiting_cb":_forget_target.bind(id),"target":weakref(target)}
		_target_hooks[id] = hooks
		target.visibility_changed.connect(hooks.visible_cb)
		target.tree_entered.connect(hooks.entered_cb)
		target.tree_exiting.connect(hooks.exiting_cb)
	_queue_preview(entry)

func _queue_preview_id(id: int) -> void:
	if _preview_targets.has(id): _queue_preview(_preview_targets[id])

func _defer_queue(id: int) -> void:
	_queue_preview_id.call_deferred(id)

func _forget_target(id: int) -> void:
	if _preview_targets.has(id): _cancel_entry(id,_preview_targets[id])
	if not _target_hooks.has(id): return
	var hooks: Dictionary = _target_hooks[id]
	var target: Variant = hooks.target.get_ref()
	if is_instance_valid(target):
		if target.visibility_changed.is_connected(hooks.visible_cb): target.visibility_changed.disconnect(hooks.visible_cb)
		if target.tree_entered.is_connected(hooks.entered_cb): target.tree_entered.disconnect(hooks.entered_cb)
		if target.tree_exiting.is_connected(hooks.exiting_cb): target.tree_exiting.disconnect(hooks.exiting_cb)
	_target_hooks.erase(id)

func cancel_preview(target: TextureRect) -> void:
	if not is_instance_valid(target): return
	var id := target.get_instance_id()
	if _preview_targets.has(id): _cancel_entry(id,_preview_targets[id])

func _cancel_entry(id: int, entry: Dictionary) -> void:
	if bool(entry.get("cancelled",false)): return
	entry["cancelled"] = true
	entry["queued"] = false
	for index in range(_queue.size()-1,-1,-1):
		if int(_queue[index].serial) == int(entry.serial): _queue.remove_at(index)
	if _preview_targets.has(id) and int(_preview_targets[id].serial) == int(entry.serial):
		_preview_targets.erase(id)

func _theme_name() -> String:
	var preferences := get_node_or_null("/root/ClientPreferences")
	return str(preferences.values.get("app_theme", "classic")) if preferences != null else "classic"

func _on_preferences_changed(key: String, _value: Variant) -> void:
	if key != "app_theme": return
	for id in _preview_targets.keys():
		var entry: Dictionary = _preview_targets[id]
		if not is_instance_valid(entry.target.get_ref()): _cancel_entry(id,entry)
		else: _queue_preview(entry)

func _queue_preview(entry: Dictionary) -> void:
	if bool(entry.get("cancelled",false)): return
	var target: Variant = entry.target.get_ref()
	if not is_instance_valid(target) or not target.is_visible_in_tree() or bool(entry.queued): return
	if bool(entry.complete) and str(entry.rendered_theme) == _theme_name(): return
	entry.queued = true
	_queue.append(entry)
	if not _running:
		_running = true
		call_deferred("_drain")

func _preview_priority(target: Control) -> float:
	var parent := target.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	if parent is ScrollContainer:
		var viewport: Rect2 = parent.get_global_rect()
		return absf(target.get_global_rect().get_center().y - viewport.get_center().y)
	return 0.0

func _next_preview() -> Dictionary:
	var best_index := -1
	var best_distance := INF
	for index in range(_queue.size()-1,-1,-1):
		var candidate: Dictionary = _queue[index]
		var target: Variant = candidate.target.get_ref()
		if bool(candidate.get("cancelled",false)) or not is_instance_valid(target) or not target.is_visible_in_tree():
			candidate.queued = false
			_queue.remove_at(index)
			# Indices greater than this one shift left after removal.
			if best_index > index: best_index -= 1
			continue
		var distance := _preview_priority(target)
		if distance <= best_distance:
			best_index = index
			best_distance = distance
	if best_index == -1: return {}
	var result: Dictionary = _queue[best_index]
	_queue.remove_at(best_index)
	return result

func _drain() -> void:
	if not is_inside_tree():
		_running = false
		return
	var generation := _tree_generation
	while not _queue.is_empty():
		# Disk PNG decode, texture upload, and geometry preview generation must
		# never run as an unbounded synchronous loop on a scroll input frame.
		await get_tree().process_frame
		if generation != _tree_generation or not is_inside_tree(): return
		if not is_node_ready():
			await ready
			if generation != _tree_generation or not is_inside_tree(): return
		var job := _next_preview()
		if job.is_empty(): continue
		var rendered_theme := _theme_name()
		if str(job.get("cache_theme","")) != rendered_theme:
			job["cache_theme"] = rendered_theme
			job["cache_key"] = cache_key(job.item,rendered_theme)
		var key := str(job.cache_key)
		var path := CACHE + key + ".png"
		# Cold 3D renders can instantiate a mannequin/model and download its
		# assets. While the viewport is moving, serve existing cached thumbnails
		# first; postpone expensive new renders until the scroll settles.
		if not _memory_cache.has(path):
			var settle_ms := 55 if FileAccess.file_exists(path) else 120
			if Time.get_ticks_msec() - _last_preview_request_msec < settle_ms:
				_queue.append(job)
				continue
		var texture := await render_item(job.item,false,key)
		if generation != _tree_generation or not is_inside_tree(): return
		job.queued = false
		if bool(job.get("cancelled",false)): continue
		var target: Variant = job.target.get_ref()
		job.rendered_theme = rendered_theme
		job.complete = true
		if is_instance_valid(target):
			target.texture = texture
			target.tooltip_text = "Исходная модель или текстура недоступна" if texture == null else ""
			var old_note: Node = target.get_node_or_null("Unavailable")
			if old_note != null and texture != null:
				target.remove_child(old_note)
				old_note.queue_free()
			elif texture == null and old_note == null:
				var note := Label.new()
				note.name = "Unavailable"
				note.text = "Превью недоступно"
				note.add_theme_color_override("font_color", Color("#777777"))
				note.add_theme_font_size_override("font_size", 13)
				note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				note.mouse_filter = Control.MOUSE_FILTER_IGNORE
				target.add_child(note)
			if rendered_theme != _theme_name(): _queue_preview(job)
	_running = false

func _memory_preview(path: String) -> Texture2D:
	if not _memory_cache.has(path): return null
	_memory_lru.erase(path)
	_memory_lru.append(path)
	return _memory_cache[path] as Texture2D

func _remember_preview(path: String, texture: Texture2D) -> Texture2D:
	if texture == null: return null
	_memory_cache[path] = texture
	_memory_lru.erase(path)
	_memory_lru.append(path)
	var limit := 32 if OS.has_feature("mobile") else 64
	while _memory_lru.size() > limit:
		var oldest: String = _memory_lru.pop_front()
		_memory_cache.erase(oldest)
	return texture


static func cache_key(item: Dictionary, theme_name: String = "classic") -> String:
	var data: Variant = item.get("data", {})
	if data is String: data = JSON.parse_string(data)
	if not data is Dictionary: data = {}
	var kind := str(item.get("item_kind", item.get("category", data.get("item_kind", "model")))).to_lower()
	if kind == "shirts": kind = "shirt"
	var identity := {"kind": kind, "data": data.duplicate(true), "theme": theme_name}
	for key in ["source_url", "source_path", "template_url", "texture_path", "atlas_path", "parts"]:
		if item.has(key): identity[key] = item[key]
	if kind == "boblox_promo": identity["art_version"] = 2
	_remove_previews(identity)
	return JSON.stringify(identity).sha256_text()

static func _remove_previews(value: Variant) -> void:
	if value is Dictionary:
		for key in value.keys():
			if "thumbnail" in str(key) or key in ["owned", "likes_count", "_pb_id", "uses_count"]:
				value.erase(key)
			else: _remove_previews(value[key])
	elif value is Array:
		for child in value: _remove_previews(child)

func render_item(item: Dictionary, force := false, known_key: String = "") -> Texture2D:
	var generation := _tree_generation
	var theme_name := _theme_name()
	var path := CACHE + (cache_key(item,theme_name) if known_key.is_empty() else known_key) + ".png"
	if not force:
		var memory_texture := _memory_preview(path)
		if memory_texture != null: return memory_texture
		if FileAccess.file_exists(path):
			var cached_image := Image.load_from_file(path)
			if cached_image != null and not cached_image.is_empty():
				return _remember_preview(path,ImageTexture.create_from_image(cached_image))
	if DisplayServer.get_name() == "headless": return null
	if not is_inside_tree(): return _fail(item, "Preview renderer is outside the scene tree")
	if not is_node_ready():
		await ready
	if generation == _tree_generation and is_inside_tree(): _ensure_render_scene()
	if generation != _tree_generation or not is_inside_tree() or not is_instance_valid(_helper):
		return _fail(item, "Preview renderer is no longer available")
	_environment.environment.background_color = Color("24212b") if theme_name == "halloween" else Color.WHITE
	var data: Dictionary = _helper.call("_avatar_attachment_item_data", item)
	var kind := str(item.get("item_kind", item.get("category", data.get("item_kind", "")))).to_lower()
	_viewport.transparent_bg = kind == "boblox_promo"
	var subject: Node3D
	if kind == "boblox_promo":
		subject = _mannequin()
		subject.set("torso_color", Color("#00ae3c"))
		subject.set("head_color", Color("#ffd43a"))
		subject.set("left_arm_color", Color("#ffd43a"))
		subject.set("right_arm_color", Color("#ffd43a"))
		subject.set("left_leg_color", Color("#0b743b"))
		subject.set("right_leg_color", Color("#0b743b"))
		subject.set("chest_badge_texture_path", "res://assets/currency/boblox.png")
	elif kind in ["face", "chest_badge"]:
		var source := str(item.get("texture_path", data.get("texture_path", "")))
		var local_path := await _texture_source(source)
		if generation != _tree_generation or not is_inside_tree(): return null
		if local_path.is_empty(): return _fail(item, "Texture unavailable")
		if kind == "face":
			subject = Node3D.new()
			var head := MeshInstance3D.new()
			head.mesh = BoxMesh.new()
			head.mesh.size = Vector3.ONE
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("d5d5d5")
			head.material_override = material
			subject.add_child(head)
			var face := MeshInstance3D.new()
			face.mesh = QuadMesh.new()
			face.mesh.size = Vector2(0.86, 0.86)
			face.position.z = 0.502
			var face_material := StandardMaterial3D.new()
			face_material.albedo_texture = load(local_path) as Texture2D if local_path.begins_with("res://") and ResourceLoader.exists(local_path) else ImageTexture.create_from_image(Image.load_from_file(local_path))
			face_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			face.material_override = face_material
			subject.add_child(face)
		else:
			subject = _mannequin()
			subject.set("chest_badge_texture_path", local_path)
	elif kind in ["shirt", "shirts", "pants", "tshirt", "t-shirt"]:
		var source := ""
		for candidate in [item, data]:
			for key in ["template_url", "atlas_path", "texture_path", "source_url"]:
				if source.is_empty(): source = str(candidate.get(key, ""))
		var local_path := await _texture_source(source)
		if generation != _tree_generation or not is_inside_tree(): return null
		if local_path.is_empty():
			return _fail(item, "Clothing template unavailable")
		subject = _mannequin()
		subject.set("pants_texture_path" if kind == "pants" else "shirt_texture_path", local_path)
	else:
		var source: String = _helper.call("_avatar_attachment_source_path", item, data)
		if not source.is_empty() and source.get_slice("?", 0).get_extension().to_lower() in ["glb", "gltf", "fbx", "obj", "tscn", "res", "tres"]:
			var loaded: Variant = await _helper.call("_instantiate_avatar_attachment_source", source)
			if generation != _tree_generation or not is_inside_tree(): return null
			if loaded is Node3D: subject = loaded
			elif loaded is Node: loaded.queue_free()
			var parts: Array = _helper.call("_avatar_attachment_extract_parts", data)
			if subject != null: _helper.call("_apply_avatar_attachment_source_fallback_colors", subject, parts)
		if subject == null:
			var parts: Array = _helper.call("_avatar_attachment_extract_parts", data)
			if parts.is_empty(): return _fail(item, "No model geometry")
			subject = Node3D.new()
			for part in parts:
				if part is Dictionary:
					if str(part.get("kind", "")) in ["ImportedMeshPart", "ImportedPlaceholder"]:
						subject.free()
						return _fail(item, "Original mesh file unavailable; bounds are not geometry")
					subject.add_child(_helper.call("_create_avatar_attachment_part", part))
	if generation != _tree_generation or not is_inside_tree() or not is_instance_valid(_world): return null
	if kind in ["accessory", "accessories"]:
		var transform_data: Dictionary = _helper.call("_avatar_attachment_resolve_transform", item, data)
		var orientation: Vector3 = _helper.call("_avatar_attachment_vector3", transform_data.get("rotation_degrees", []), Vector3.ZERO)
		if not orientation.is_zero_approx():
			var oriented := Node3D.new()
			oriented.rotation_degrees = orientation
			oriented.add_child(subject)
			subject = oriented
	_world.add_child(subject)
	# Player previews opt in to interpolation in _ready; static snapshots must
	# override that, including children loaded from animated model scenes.
	_disable_snapshot_interpolation(subject)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await get_tree().process_frame
	if generation != _tree_generation or not is_inside_tree(): return null
	await get_tree().process_frame
	if generation != _tree_generation or not is_inside_tree(): return null
	await RenderingServer.frame_post_draw
	if generation != _tree_generation or not is_inside_tree(): return null
	var bounds: Array[AABB] = []
	_collect_bounds(subject, bounds)
	if bounds.is_empty():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_world.remove_child(subject)
		subject.queue_free()
		return _fail(item, "No visible mesh")
	var box := bounds[0]
	for part_box in bounds: box = box.merge(part_box)
	var center := box.get_center()
	var direction := Vector3(0.85, 0.48, 1.6).normalized()
	var distance := maxf(box.size.length() * 3, 5)
	_camera.position = center + direction * distance
	_camera.look_at(center, Vector3.UP)
	_camera.far = maxf(distance * 3, 100)
	var projected := AABB()
	for corner in range(8):
		var point := _camera.global_transform.affine_inverse() * box.get_endpoint(corner)
		if corner == 0: projected = AABB(point, Vector3.ZERO)
		else: projected = projected.expand(point)
	_camera.size = maxf(maxf(projected.size.x, projected.size.y) * 1.18, 0.05)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	if generation != _tree_generation or not is_inside_tree(): return null
	await RenderingServer.frame_post_draw
	if generation != _tree_generation or not is_inside_tree(): return null
	var image := _viewport.get_texture().get_image()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_world.remove_child(subject)
	subject.queue_free()
	if image == null or image.is_empty(): return _fail(item, "Renderer produced no image")
	image.save_png(path)
	return _remember_preview(path,ImageTexture.create_from_image(image))

func _disable_snapshot_interpolation(node: Node) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if node is AnimationPlayer: node.stop(true)
	if node is AnimationTree: node.active = false
	for child in node.get_children():
		_disable_snapshot_interpolation(child)

func _mannequin() -> Node3D:
	var actor := (load(PLAYER_PATH) as PackedScene).instantiate() as Node3D
	actor.set("is_ui_preview", true)
	actor.set("use_local_avatar_fallback", false)
	actor.set("render_avatar_visual_decals", true)
	actor.set("render_avatar_clothing_decals", true)
	actor.set("chest_badge_texture_path", "")
	actor.set("face_texture_path", GameState.DEFAULT_FACE_TEXTURE_PATH)
	actor.set("equipped_avatar_items", [])
	for key in ["head_color", "torso_color", "left_arm_color", "right_arm_color", "left_leg_color", "right_leg_color"]:
		actor.set(key, Color("#c6c6c6"))
	return actor

func _texture_source(source: String) -> String:
	if source.is_empty(): return ""
	if source.begins_with("res://") and ResourceLoader.exists(source): return source
	if FileAccess.file_exists(source): return source
	var path := CACHE + source.sha256_text() + "_template.png"
	if FileAccess.file_exists(path): return path
	if not source.begins_with("http://") and not source.begins_with("https://"):
		if source.begins_with("data:image/"):
			var image := Image.new()
			var bytes := Marshalls.base64_to_raw(source.get_slice(",", 1))
			if image.load_png_from_buffer(bytes) == OK or image.load_jpg_from_buffer(bytes) == OK:
				if image.save_png(path) == OK: return path
		return ""
	var request := HTTPRequest.new()
	request.use_threads = true
	request.timeout = 12
	request.body_size_limit = 16 * 1024 * 1024
	add_child(request)
	if CloudAPI.request_media(request, source) != OK:
		request.queue_free()
		return ""
	var response: Array = await request.request_completed
	request.queue_free()
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != 200: return ""
	var image := Image.new()
	if image.load_png_from_buffer(response[3]) == OK or image.load_jpg_from_buffer(response[3]) == OK or image.load_webp_from_buffer(response[3]) == OK:
		if image.save_png(path) == OK: return path
	return ""

static func _collect_bounds(node: Node, bounds: Array[AABB]) -> void:
	if node is MeshInstance3D and node.mesh != null and node.is_visible_in_tree():
		var local_bounds: AABB = node.get_aabb()
		if node.mesh is ArrayMesh and node.get_skin_reference() != null:
			# Imported bind poses may be translated far from the visible skeleton.
			# Frame the posed vertices, not the unskinned source mesh's box.
			var posed: ArrayMesh = node.bake_mesh_from_current_skeleton_pose()
			if posed != null: local_bounds = posed.get_aabb()
		bounds.append(node.global_transform * local_bounds)
	for child in node.get_children(): _collect_bounds(child, bounds)

func _fail(item: Dictionary, reason: String) -> Texture2D:
	failures.append({"id": item.get("id", ""), "name": item.get("name", ""), "reason": reason})
	return null
