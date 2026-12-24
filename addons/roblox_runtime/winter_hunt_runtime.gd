extends "res://maps/winterfest/village.gd"

const Lost := preload("res://maps/lost_star/layout.gd")
const Details := preload("res://addons/roblox_runtime/authored_part_details.gd")
const KEY := "winter_hunt"
const DISTRICT_NAMES := ["Площадь", "Вокзал", "Дом подарков", "Фабрика", "Снежная гора", "Ледяная пещера", "Снежная арена", "Замёрзшее озеро"]
const DISTRICTS := [Lost.PLAZA, Lost.STATION, Lost.LODGE, Lost.FACTORY, Lost.MOUNTAIN, Lost.CAVE, Lost.ARENA, Lost.LAKE]

var map_root: Node3D
var script_ref := ""
var sources: Dictionary = {}
var sled_path: Array = []
var preview := false
var studio_playtest := false
var _objects: Dictionary = {}
var _origins: Dictionary = {}
var _time := 0.0
var _decoration_elapsed := 0.0
var _mobile_budget := false
var _original_scale := 1.0
var _target_scale := 1.0
var _frame_time := 0.0
var _frames := 0
var _marker: Node3D
var _marker_text: Label3D
var _snow: GPUParticles3D
var _bite := false
var _line: Node3D
var _ripple: Node3D
var _icicles: Array[int] = []
var _warnings: Dictionary = {}
var _lanterns: Array[Node3D] = []

static func supports(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.get("version") == 2: return data.get("script_ref") == "winter_story"
	return data.get("version") == 1 and data.get("sources") is Dictionary

func configure(specification: Dictionary) -> void:
	script_ref = str(specification.get("script_ref",""))
	sources = specification.get("sources",{})
	var saved: Variant = specification.get("sled_path", [])
	if saved is Array and saved.size() == Lost.SLED_GATE.size() + 1:
		for row: Variant in saved:
			if not row is Array or row.size() != 3 or not row.all(func(axis): return (axis is int or axis is float) and is_finite(float(axis))):
				break
			var point := Vector3(row[0], row[1], row[2])
			if not sled_path.is_empty() and point.distance_squared_to(sled_path.back()) < 0.01:
				break
			sled_path.append(point)
		if sled_path.size() == saved.size(): return
	# The earlier archives have their own slope coordinates.
	sled_path = Lost.SLED_PATH.slice(0, 6) + [Vector3(122, 6, -83), Vector3(116, 2.3, -70), Vector3(112, 0.12, -61)]

func _ready() -> void:
	set_meta("lost_star", true)
	visual = visual and DisplayServer.get_name() != "headless"
	_mobile_budget = visual and OS.has_feature("mobile") and not studio_playtest
	if _mobile_budget:
		var viewport := get_viewport()
		_original_scale = viewport.scaling_3d_scale
		_target_scale = clampf(720.0 / maxf(viewport.get_visible_rect().size.y,viewport.get_window().size.y),0.58,1.0)
		viewport.scaling_3d_scale = minf(_original_scale,_target_scale)
		for light: OmniLight3D in map_root.find_children("*","OmniLight3D",true,false):
			light.distance_fade_enabled = true
			light.distance_fade_begin = 15.0
			light.distance_fade_length = 11.0
			light.shadow_enabled = false
		for label: Label3D in map_root.find_children("*","Label3D",true,false):
			label.visibility_range_end = 53.0
	_surfaces = Node3D.new()
	add_child(_surfaces)
	for part in map_root.find_children("*", "MeshInstance3D", true, false):
		var role := str(part.get_meta("bobux_map_role", ""))
		if _mobile_budget and role.is_empty() and part.has_meta(Details.KEY):
			var title := str(part.get_meta("block_name",part.name))
			if title.begins_with("Ели"): part.visibility_range_end = 98
			elif title.begins_with("Фонари"): part.visibility_range_end = 68
			elif title.begins_with("Вывески"): part.visibility_range_end = 62
		if role.is_empty() or _objects.has(role):
			continue
		_objects[role] = part
		_origins[role] = to_local(part.global_position)
		if role.begins_with("icicle:"):
			_icicles.append(int(role.get_slice(":", 1)))
		if role.begins_with("target:"):
			targets[int(role.get_slice(":", 1))] = part
		if role.begins_with("gift:"):
			gift_nodes[role.trim_prefix("gift:")] = part
	if visual:
		_install_warnings()
		_sky_lanterns()
		_snow = SnowEffect.mount(self, point("spawn", Lost.SPAWN) + Vector3.UP * 23, 280 if _mobile_budget else 1650, Vector3(52, 13, 45), false)
		_marker = _anchor(self, Vector3.ZERO)
		_marker_text = _plaque(_marker, Vector3.UP * 5.2, "◆", GOLD, 0.016, true) as Label3D
		_marker.hide()

func point(role: String, fallback: Vector3) -> Vector3:
	var part: Node3D = _objects.get(role)
	return to_local(part.global_position) if is_instance_valid(part) else fallback

func gift_point(id: String, fallback: Vector3) -> Vector3:
	return point("gift:" + id, fallback)

func packing_station(index: int) -> Vector3:
	return point("sort:%d" % index, Lost.SORT_PADS[index])

func delivery_point(index: int) -> Vector3:
	var part: Node3D = _objects.get("cabin_%d" % index)
	var offset := Vector3(0, 0, float(Lost.CABINS[index][6]) * 0.5 + 2.1)
	return to_local(part.to_global(offset)) if is_instance_valid(part) else Lost.door(index)

func _physics_process(delta: float) -> void:
	_time += delta
	var clock := gameplay_seconds()
	var carousel: Node3D = _objects.get("carousel")
	if visual and is_instance_valid(carousel): carousel.rotate_y(0.23 * delta)
	for index in Lost.MOVING:
		var key := "platform:%d" % index
		if _origins.has(key):
			_move(key, Vector3(_origins[key]) + Lost.pad_position(index, clock) - Vector3(Lost.OBBY[index]))
	for index in Lost.FADING:
		var part: Node3D = _objects.get("platform:%d" % index)
		if not is_instance_valid(part):
			continue
		var solid := Lost.pad_active(index, clock)
		if part.visible == solid:
			continue
		part.visible = solid
		for body in part.get_node(Details.BRANCH).get_children():
			if body is PhysicsBody3D:
				body.collision_layer = 1 if solid else 0
	for index: int in targets:
		var key := "target:%d" % index
		_move(key, Vector3(_origins[key]) + Lost.target_position(index, clock) - Lost.target_position(index, 0.0))
	for index in _icicles:
		var key := "icicle:%d" % index
		if _origins.has(key):
			_move(key, Vector3(_origins[key]) + Vector3.UP * (icefall_height(index) - 7.7))

func _exit_tree() -> void:
	if _mobile_budget and is_instance_valid(get_viewport()):
		get_viewport().scaling_3d_scale = _original_scale

func _process(_delta: float) -> void:
	if _mobile_budget and _time > 2.0 and _delta < 0.25:
		_frame_time += _delta
		_frames += 1
		if _frame_time > 3.0:
			var rate := _frames / _frame_time
			var view := get_viewport()
			if rate < 40.0: view.scaling_3d_scale = maxf(minf(_original_scale,0.52), view.scaling_3d_scale - 0.08)
			elif rate > 57.0: view.scaling_3d_scale = minf(minf(_original_scale,_target_scale), view.scaling_3d_scale + 0.04)
			_frames = 0
			_frame_time = 0.0
	_decoration_elapsed += _delta
	if visual and (not _mobile_budget or _decoration_elapsed >= 0.05):
		_decoration_elapsed = 0.0
		for i in _lanterns.size():
			var lamp := _lanterns[i]
			lamp.position.y = 35.0 + (i * 13 % 25) + sin(_time * 0.36 + i) * 1.35
			lamp.rotation.z = sin(_time * 0.48 + i) * 0.07
	if visual:
		var clock := gameplay_seconds()
		for i: int in _warnings:
			var pad: Node3D = _objects["platform:%d" % i]
			var alert: Node3D = _warnings[i]
			alert.position = to_local(pad.global_position) + Vector3.UP * 0.08
			var danger := not Lost.pad_active(i, clock + 0.83) or icefall_soon(i, clock)
			alert.visible = pad.visible and danger
			alert.scale = Vector3.ONE * (0.9 + 0.1 * sin(clock * 21))
	if _origins.has("rail"):
		_move("rail", Vector3(_origins.rail) + Vector3.RIGHT * (Lost.service_train_x(_time) - Lost.service_train_x(0.0)))
	for index in 5:
		var key := "belt:%d" % index
		if _origins.has(key):
			_move(key, Vector3(_origins[key]) + Vector3.BACK * (fposmod(_time * 2.35 + index * 3.8, 20.0) - index * 3.8))
	if _origins.has("gondola"):
		var progress := 0.5 - 0.5 * cos(_time * 0.34)
		_move("gondola", Vector3(_origins.gondola) + (Vector3(Lost.SLED_PATH[0]) - Lost.LIFT) * progress)
	if is_instance_valid(_ripple) and _ripple.visible:
		_ripple.scale = Vector3.ONE * (0.32 + fposmod(_time * (3.4 if _bite else 1.25), 1.19))
	var bobber: Node3D = _objects.get("bobber")
	if is_instance_valid(bobber) and bobber.visible:
		_move("bobber", Vector3(_origins.bobber) + Vector3.UP * ((-0.16 if _bite else 0.25) + 0.085 * sin(_time * (19.0 if _bite else 7.0))))

func _move(role: String, position_: Vector3) -> void:
	var part: Node3D = _objects.get(role)
	if is_instance_valid(part):
		part.global_position = to_global(position_)

func gameplay_seconds() -> float:
	return _time if preview else fmod(Time.get_unix_time_from_system(), 3600.0)

func icefall_height(index: int, ahead := 0.0) -> float:
	var phase := fposmod(gameplay_seconds() + ahead + index * 0.55 + 1.72, 5.6)
	if phase >= 4.55 and phase < 5.10:
		return lerpf(0.6, 7.7, smoothstep(4.55, 5.10, phase))
	if phase > 3.6 and phase < 4.55:
		return lerpf(7.7, 0.6, smoothstep(3.6, 4.24, phase))
	return 7.7

func has_icicle(index: int) -> bool:
	return index in _icicles and index + 1 not in Lost.CHECKS

func icefall_soon(index: int, clock: float) -> bool:
	var phase := fposmod(clock + index * 0.55 + 1.72, 5.6)
	return has_icicle(index) and phase > 2.55 and phase < 4.84

func _install_warnings() -> void:
	for i in Lost.OBBY.size():
		if (i not in Lost.FADING and not has_icicle(i)) or not _objects.has("platform:%d" % i): continue
		var alert := _anchor(self, Vector3.ZERO)
		_warnings[i] = alert
		for side in [-1, 1]:
			for axis in 2:
				var p := Vector3(side * 1.22, 0, 0) if axis == 0 else Vector3(0, 0, side * 1.22)
				_box(alert, p, Vector3(0.115, 0.055, 2.52), Color("ff423d"), false, axis * PI / 2, true, true, false)

func _sky_lanterns() -> void:
	# Stay above roofs and clear of the peak, the tree and the observatory.
	for i in 36:
		var angle := TAU * i / 36
		var p := Vector3(cos(angle), 0, sin(angle)) * (48.0 + 13.0 * (i % 3))
		var lamp := _anchor(self, p, angle)
		var paper := Color("ffad54") if i % 3 else Color("ff7661")
		_box(lamp, Vector3.ZERO, Vector3(0.88, 1.32, 0.88), paper, false, 0, true, true, false)
		for y in [-0.69, 0.69]:
			_box(lamp, Vector3.UP * y, Vector3(0.94, 0.08, 0.94), WOOD, false, 0, false, true, false)
		_box(lamp, Vector3.DOWN * 0.99, Vector3(0.09, 0.54, 0.09), GOLD, false, 0, true, true, false)
		_lanterns.append(lamp)

func pad_below(at: Vector3) -> int:
	for index in Lost.OBBY.size():
		var key := "platform:%d" % index
		if not _objects.has(key) or not Lost.pad_active(index, gameplay_seconds()):
			continue
		var delta := at - point(key, Lost.OBBY[index])
		var size := Lost.pad_size(index)
		if absf(delta.x) <= size.x * 0.5 + 0.32 and absf(delta.z) <= size.z * 0.5 + 0.32 and delta.y >= -0.06 and delta.y < 0.58:
			return index + 1
	return 0

func mark_point(at: Vector3, enabled: bool, title := "") -> void:
	if is_instance_valid(_marker):
		_marker.position = at
		_marker_text.text = "◆" if title.is_empty() else "◆\n" + title
		_marker_text.pixel_size = 0.016 if title.is_empty() else 0.011
		_marker.visible = enabled

func update_view(at: Vector3) -> void:
	if is_instance_valid(_snow) and Vector2(_snow.position.x - at.x, _snow.position.z - at.z).length() > 9.0:
		_snow.position = at + Vector3.UP * 23

func rail_focus() -> Vector3:
	return point("rail", Vector3(8, 0, 140)) + Vector3(-11.2, 3.2, 0)

func show_fishing(phase: String) -> void:
	var bobber: Node3D = _objects.get("bobber")
	if is_instance_valid(bobber):
		bobber.visible = phase in ["wait", "bite"]
		_bite = phase == "bite"
		if not is_instance_valid(_line) and bobber.visible:
			var hole := point("bobber", Lost.FISH_SPOT)
			hole.y = Lost.FISH_SPOT.y
			_line = _anchor(self, hole)
			_beam(_line, Vector3.UP * 0.31, Vector3.UP * 2.05, 0.024, Color("d2f6ff"), false, false, false)
			_ripple = _anchor(self, hole + Vector3.UP * 0.162)
			for i in 24:
				var a := TAU * i / 24
				var b := TAU * (i+1) / 24
				_beam(_ripple, Vector3(cos(a),0,sin(a)),Vector3(cos(b),0,sin(b)),0.032,Color("79f6dc"),false,true,false)
		if is_instance_valid(_line):
			_line.visible = bobber.visible or phase == "reel"
			_ripple.visible = _line.visible

func show_factory_open() -> void:
	var gate: Node3D = _objects.get("gate")
	if is_instance_valid(gate) and not gate.has_meta("opened"):
		gate.set_meta("opened", true)
		gate.create_tween().set_trans(Tween.TRANS_SINE).tween_property(gate, "global_position", gate.global_position + Vector3.UP * 9, 0.8)

func show_starlight() -> void:
	var star: Node3D = _objects.get("star")
	if not is_instance_valid(star) or star.visible:
		return
	star.show()
	var socket: Node3D = _objects.get("star_socket")
	if is_instance_valid(socket):
		socket.hide()
	var sequence := create_tween()
	for key: String in _objects:
		if key.begins_with("star_light:"):
			sequence.tween_callback(_objects[key].show)
			sequence.tween_interval(0.105)
