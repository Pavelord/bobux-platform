extends Node3D

const Layout := preload("res://maps/winterfest/layout.gd")
const Materials := preload("res://addons/rbxl_importer/material_cache.gd")
const SnowEffect := preload("res://maps/winterfest/snow_effect.gd")
const Audio := preload("res://maps/winterfest/audio.gd")
const TEXTURE_TILES := {
	"Snow": 8.5, "Wood": 5.2, "WoodPlanks": 6.2, "Cobblestone": 5.8,
	"Rock": 12.2, "Slate": 7.2, "Brick": 5.4, "Ice": 10.5, "Fabric": 3.8,
	"LeafyGrass": 4.7, "Metal": 2.6, "RoofShingles": 5.6, "Wrapping": 0.91, "Ribbon": 0.72,
}
const SNOW := Color("c7dcec")
const DRIFT := Color("aebee0")
const WOOD := Color("593e46")
const TRIM := Color("f0cba0")
const METAL := Color("283449")
const STONE := Color("637893")
const GOLD := Color("ffd380")
const LIGHTS := [Color("ffd08e"), Color("fa7789"), Color("7fe4cf"), Color("94c4ff")]

var visual := true
var gift_nodes: Dictionary = {}
var door_lights: Array[Node3D] = []
var targets: Dictionary = {}
var display_stands: Array[Node3D] = []
var route_marker: Node3D
var _moving: Dictionary = {}
var _batches: Dictionary = {}
var _materials: Dictionary = {}
var _material_library := Materials.new()
var _meshes: Dictionary = {}
var _surfaces: Node3D
var _rng := RandomNumberGenerator.new()
var _firelight: OmniLight3D
var _flames: Array[Node3D] = []
var _fire_time := 0.0
var _highlighted_door := -1
var _preview_course := false
var _course_seconds := 0.0

func _ready() -> void:
	visual = visual and DisplayServer.get_name() != "headless"
	_preview_course = Layout.preview()
	_rng.seed = 20261218
	_surfaces = Node3D.new()
	_surfaces.name = "VillageSurfaces"
	add_child(_surfaces)
	_land()
	_plaza()
	for index in Layout.HOUSES.size():
		_house(index)
	_lake()
	for site: Vector3 in Layout.street_lamps():
		_lantern(self, site)
	_forest()
	_obby()
	_snowball_field()
	_showcase()
	for id: String in Layout.GIFTS:
		_gift(id)
	if visual:
		_flush_batches()
		_weather()
		route_marker = _anchor(self, Vector3.ZERO)
		route_marker.hide()
		_plaque(route_marker, Vector3.UP * 1.15, "ДОСТАВИТЬ СЮДА", GOLD, 0.019, true)
		snowflakes(route_marker, Vector3.ZERO, 18, 0.9, true)

func install_evening(environment: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var winter := Environment.new()
	var sky := Sky.new()
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://maps/winterfest/evening.gdshader")
	sky.sky_material = shader
	winter.background_mode = Environment.BG_SKY
	winter.sky = sky
	winter.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	winter.ambient_light_color = Color("b8c8e8")
	winter.ambient_light_energy = 0.61
	winter.fog_enabled = true
	winter.fog_light_color = Color("8b99b7")
	winter.fog_density = 0.0046
	winter.fog_sky_affect = 0.08
	winter.glow_enabled = true
	winter.glow_intensity = 0.32
	winter.glow_hdr_threshold = 1.04
	environment.environment = winter
	sun.light_color = Color("bdd0fb")
	sun.light_energy = 0.29
	sun.rotation_degrees = Vector3(-36, -25, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 132.0
	sun.shadow_opacity = 0.66
	sun.shadow_bias = 0.029
	sun.shadow_normal_bias = 0.71
	sun.shadow_blur = 2.1
	get_viewport().msaa_3d = Viewport.MSAA_2X if OS.has_feature("mobile") else Viewport.MSAA_4X

func _physics_process(delta: float) -> void:
	_course_seconds += delta
	var seconds := _course_seconds if _preview_course else fmod(Time.get_unix_time_from_system(), 3600.0)
	for index: int in _moving:
		_moving[index].position = Layout.obstacle(index, seconds) - Vector3.UP * 0.36

func _process(delta: float) -> void:
	if not is_instance_valid(_firelight):
		return
	_fire_time += delta
	_firelight.light_energy = 2.65 + 0.37 * sin(_fire_time * 7.2) + 0.24 * sin(_fire_time * 13.4 + 1.7)
	for index in _flames.size():
		var phase := _fire_time * (5.2 + index * 0.61) + index
		_flames[index].scale = Vector3(1.0 + sin(phase + 0.9) * 0.1, 1.0 + sin(phase) * 0.21, 1.0)
		_flames[index].rotation.z = 0.12 * sin(phase * 0.71)

func obstacle_top(index: int) -> Vector3:
	return _moving[index].position + Vector3.UP * 0.36 if _moving.has(index) else Layout.OBSTACLES[index]

func pad_below(point: Vector3) -> int:
	for index in Layout.OBSTACLES.size():
		var top := obstacle_top(index)
		var size := Layout.pad_size(index)
		var offset := point - top
		if offset.y >= -0.09 and offset.y <= 0.49 and absf(offset.x) <= size.x * 0.5 + 0.14 and absf(offset.z) <= size.z * 0.5 + 0.14:
			return index + 1
	return 0

func _land() -> void:
	_disc(self, Vector3(0, -8.5, 0), 355, 10, Color("8aa0bc"))
	# The lake is a depression between four pieces of the village floor.
	_snow_floor(Vector3(27.5, -1, 0), Vector3(115, 2, 132))
	_snow_floor(Vector3(-74, -1, 0), Vector3(20, 2, 132))
	_snow_floor(Vector3(-47, -1, -32.5), Vector3(34, 2, 67))
	_snow_floor(Vector3(-47, -1, 52.5), Vector3(34, 2, 27))
	# This low shelf supports the whole lake, including the underside of the bridge.
	_box(self, Vector3(-47, Layout.ICE_TOP - 0.7, 20), Vector3(34, 1.4, 38), Color("87b3d0"), true, 0, false, true, true, "Ice")
	# Snow settles over the borders of the ice instead of a rectangular shoreline.
	for index in 33:
		var angle := TAU * index / 33.0
		var spot := Vector3(-46.5 + cos(angle) * 17, -1.17, 20 + sin(angle) * 18.5)
		if spot.x > -35 and spot.z > 10 and spot.z < 27:
			continue
		if spot.x < -59 and absf(spot.z - 17) < 4.5:
			continue
		_rock(self, spot, Vector3(_rng.randf_range(3, 6), 1.9, _rng.randf_range(3, 5)), DRIFT, true)
	for index in 32:
		var angle := TAU * index / 32.0
		var center := Vector3(cos(angle) * 77.0, -0.5, sin(angle) * 60.0)
		if center.x > 34.0 and center.x < 65.0 and center.z > 32.0:
			center.z = maxf(52.0, center.z)
		var scale := Vector3(_rng.randf_range(8, 17), _rng.randf_range(5, 10), _rng.randf_range(8, 15))
		_snowy_crag(center, scale + Vector3.UP * 0.3, STONE.darkened(0.13))
		if index % 2 == 0:
			_rock(self, center * Vector3(1.31, 1.0, 1.36) - Vector3.UP * 3, scale * Vector3(2.9, 2.7, 2.7), Color("728aa5"))
	if visual:
		_distant_ridge(219.0, 32.0, 1.6, Color("868eae"), Color("6a7397"))
		_distant_ridge(162.0, 26.0, 0.34, Color("7b91ae"), Color("546d8b"))
	for i in [-1, 1]:
		_box(self, Vector3(i * 81, 2, 0), Vector3(2, 10, 128), DRIFT, true, 0, false, false)
		_box(self, Vector3(0, 2, i * 63), Vector3(162, 10, 2), DRIFT, true, 0, false, false)
	# Packed-snow paths follow the doors and the three activity stands.
	for end: Vector3 in [Layout.door(0), Layout.door(1), Layout.door(2), Layout.door(3), Layout.door(4), Vector3(38, 0, 24), Vector3(-30, 0, 17), Vector3(0, 0, 39)]:
		_path(Vector3(0, 0, 3), end, 5.65)
	_path(Vector3(-19, 0, -8), Layout.door(5), 4.9)
	_obby_lane()

func _distant_ridge(radius: float, height: float, phase: float, foot_color: Color, crest_color: Color) -> void:
	const SEGMENTS := 96
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var finish := StandardMaterial3D.new()
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.vertex_color_use_as_albedo = true
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(finish)
	for index in range(SEGMENTS + 1):
		var angle := TAU * index / SEGMENTS
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var variation := sin(5.0 * angle + phase) * 8.0 + sin(11.0 * angle + phase * 2.0) * 4.0 + cos(17.0 * angle - phase) * 2.0
		var distance := radius + 10.0 * sin(angle * 4.0 + phase) + 5.0 * cos(angle * 9.0)
		surface.set_color(foot_color)
		surface.add_vertex(direction * (distance - 38.0) - Vector3.UP * 9.0)
		surface.set_color(crest_color.lightened(0.06 + 0.05 * sin(angle * 7.0 + phase)))
		surface.add_vertex(direction * distance + Vector3.UP * (height + variation))
	var ridge := MeshInstance3D.new()
	ridge.mesh = surface.commit()
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ridge)

func _snow_floor(center: Vector3, size: Vector3) -> void:
	_box(self, center, size, SNOW, true, 0, false, false, true, "Snow")
	if not visual:
		return
	var cells := Vector2i(ceili(size.x / 21.0), ceili(size.z / 21.0))
	var tile := Vector3(size.x / cells.x, size.y, size.z / cells.y)
	var base := center - size * Vector3(0.5, 0, 0.5)
	for x in cells.x:
		for z in cells.y:
			var point := base + Vector3((x + 0.5) * tile.x, 0, (z + 0.5) * tile.z)
			_box(self, point, tile, SNOW, false, 0, false, true, true, "Snow")

func _path(start: Vector3, finish: Vector3, width: float) -> void:
	if not visual:
		return
	var steps := ceili(start.distance_to(finish) / 2.5)
	var forward := Vector3(finish.x - start.x, 0, finish.z - start.z).normalized()
	var across := forward.cross(Vector3.UP)
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	strip.set_material(_material(Color("b9cfe3"), false, "Snow"))
	for index in range(steps + 1):
		var t := float(index) / steps
		var point := start.lerp(finish, t) + across * sin(PI * t) * width * 0.28
		var half := width * (0.48 + 0.075 * sin(t * TAU * 1.8))
		point.y = 0.018
		for side in [1.0, -1.0]:
			strip.set_normal(Vector3.UP)
			strip.add_vertex(point + across * (half * side))
	var path := MeshInstance3D.new()
	path.mesh = strip.commit()
	path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(path)

func _obby_lane() -> void:
	if not visual:
		return
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	strip.set_material(_material(Color("a9c4d9"), false, "Snow"))
	var route := Layout.OBBY_APPROACH
	for i in route.size():
		var point: Vector3 = route[i] + Vector3.UP * 0.019
		var heading: Vector3 = route[mini(i + 1, route.size() - 1)] - route[maxi(0, i - 1)]
		var edge := heading.normalized().cross(Vector3.UP) * Layout.OBBY_APPROACH_WIDTH * 0.5
		for side in [1.0, -1.0]:
			strip.set_normal(Vector3.UP)
			strip.add_vertex(point + edge * side)
	var lane := MeshInstance3D.new()
	lane.mesh = strip.commit()
	lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lane)

func _plaza() -> void:
	var center := Layout.PLAZA_CENTER
	# The paving and the trail share the continuous snow-floor collider.
	_disc(self, center - Vector3.UP * 0.13, Layout.PLAZA_RADIUS, 0.34, Color("b2c9dc"), false, false, 0, true, "Cobblestone")
	for index in 76:
		var angle := TAU * index / 76.0
		var point := center + Vector3(cos(angle) * 14.85, 0.105, sin(angle) * 14.85)
		if Layout.obby_approach_distance(point) <= Layout.OBBY_APPROACH_WIDTH * 0.5 + 0.55:
			continue
		_box(self, point, Vector3(0.6, 0.19, 1.16), [DRIFT, STONE, SNOW][index % 3], false, -angle)
	_disc(self, center + Vector3.UP * 0.26, Layout.TREE_PLINTH_RADIUS + 0.16, 0.52, STONE, true)
	_disc(self, center + Vector3.UP * (Layout.TREE_PLINTH_TOP - 0.09), Layout.TREE_PLINTH_RADIUS, 0.18, SNOW, true)
	var fir := _anchor(self, center + Vector3.UP * Layout.TREE_PLINTH_TOP)
	_disc(fir, Vector3(0, 2.7, 0), 0.93, 5.4, WOOD, true)
	_box(fir, Vector3(0, 5.3, 0), Vector3(3.1, 8.8, 3.1), WOOD, true, 0, false, false)
	for tier in 9:
		var radius := lerpf(5.9, 1.25, tier / 8.0)
		var height := lerpf(6.5, 3.25, tier / 8.0)
		var y := 5.2 + tier * 1.245
		var color := Color("1f6c63").lerp(Color("409486"), tier / 10.0)
		_snowy_tier(fir, Vector3.UP * y, radius, height, color)
		var count := maxi(10, 24 - tier * 2)
		var previous := Vector3.ZERO
		for i in range(count + 1):
			var angle := TAU * i / count + tier * 0.41
			var drop := 0.46 + 0.14 * sin(3 * angle)
			var r := radius * (1.0 - drop / height) + 0.08
			var light_point := Vector3(cos(angle) * r, y + drop, sin(angle) * r)
			if i > 0:
				_beam(fir, previous + Vector3.UP * 0.09, light_point + Vector3.UP * 0.09, 0.055, METAL)
			previous = light_point
			if i == count:
				break
			_ball(fir, light_point, Vector3.ONE * (0.26 if i % 2 == 0 else 0.43), LIGHTS[(i + tier) % LIGHTS.size()], true)
			if i % 4 == 0:
				_ball(fir, light_point - Vector3.UP * 0.38, Vector3.ONE * 0.48, [Color("bc464b"), Color("e1a542"), Color("649ad0")][tier % 3])
	_star(fir, Vector3(0, 19.17, 0), 2.45)
	_lamp_light(fir, Vector3(0, 14, 0), GOLD, 2.0, 18.0)
	_lamp_light(fir, Vector3(0, 2.5, 0), Color("ffba79"), 2.4, 11.0)
	# Parcels sit to the sides of the prize stands and leave the front clear.
	for side: float in [-1.0, 1.0]:
		_parcel(fir, Vector3(side * 2.68, 0.003, -1.16), 1.27, Color("a94859"), GOLD)
		_parcel(fir, Vector3(side * 1.40, 0.003, -2.57), 0.96, Color("3c817c"), TRIM)
		_parcel(fir, Vector3(side * 3.92, 0.003, -1.88), 0.78, Color("575c97"), GOLD)
		_parcel(fir, Vector3(side * 2.86, 0.003, 0.67), 0.84, Color("975163"), GOLD)
	_arch(Vector3(0, 0, 30))
	for z in [-8.35, 19.8]:
		for x in [-10.8, 10.8]:
			_box(self, Vector3(x, 4.29, z), Vector3(0.25, 8.6, 0.25), WOOD, true)
			_ball(self, Vector3(x, 8.59, z), Vector3.ONE * 0.39, GOLD, true)
		_garland(self, Vector3(-10.8, 8.59, z), Vector3(10.8, 8.59, z), 0.82, 28)
	_stand("delivery", "CHRISTMAS DELIVERY", "5 домов · 90 секунд", LIGHTS[0])
	_snowman(Vector3(-16.7, 0, 7.2), 0.86)
	_snowman(Vector3(14.0, 0, -3.55), 0.58)

func _house(index: int) -> void:
	var house: Dictionary = Layout.HOUSES[index]
	var building := _anchor(self, house.pos, house.yaw)
	var w: float = house.width
	var d: float = house.depth
	var h: float = house.height
	var wall := Color(house.wall)
	var roof := Color(house.roof)
	var front := d / 2.0
	var door: float = house.door
	var door_height := minf(h - 0.72, 6.95)
	var side_width := (w - door) / 2.0
	_box(building, Vector3(0, 0.12, 0), Vector3(w + 0.2, 0.45, d + 0.22), Color("958a94"), true, 0, false, true, true, "Cobblestone")
	_box(building, Vector3(0, Layout.FLOOR_TOP - 0.11, 0), Vector3(w - 0.22, 0.22, d - 0.45), Color("ad826c"), true, 0, false, true, true, "WoodPlanks")
	_box(building, Vector3(0, 0.102, front + 1.48), Vector3(door + 1.24, 0.21, 2.23), STONE, true)
	_box(building, Vector3(0, Layout.FLOOR_TOP / 2, front + 0.42), Vector3(door + 0.45, Layout.FLOOR_TOP, 1.38), Color("ad826c"), true, 0, false, true, true, "WoodPlanks")
	var siding := "Brick" if index == 2 else "WoodPlanks"
	_box(building, Vector3(0, h / 2, -front), Vector3(w, h, 0.58), wall, true, 0, false, true, true, siding)
	for s in [-1.0, 1.0]:
		_box(building, Vector3(s * w / 2, h / 2, 0), Vector3(0.55, h, d), wall.lightened(0.06), true, 0, false, true, true, siding)
		_box(building, Vector3(s * (door + side_width) / 2, h / 2, front), Vector3(side_width, h, 0.52), wall.lightened(0.09), true, 0, false, true, true, siding)
		_box(building, Vector3(s * (door / 2 + 0.13), door_height / 2 + 0.1, front + 0.24), Vector3(0.24, door_height - 0.23, 0.42), TRIM)
		for z: float in [-front, front]:
			_box(building, Vector3(s * w / 2, h / 2, z), Vector3(0.47, h + 0.2, 0.69), WOOD)
		_box(building, Vector3(s * (w / 2 + 0.285), 1.12, 0), Vector3(0.16, 0.44, d + 0.16), WOOD)
		_box(building, Vector3(s * (w + door) * 0.25, 1.12, front + 0.27), Vector3(side_width, 0.44, 0.16), WOOD)
		_window(building, Vector3(s * (w + door) / 4, 4.13, front + 0.32), Color("ffd28c"), 0)
		if index != 2 or s < 0:
			_window(building, Vector3(s * (w / 2 + 0.35), 4.25, -1.0), Color("ffca82"), s * PI / 2.0)
	_box(building, Vector3(0, (h + door_height) / 2, front), Vector3(door, h - door_height, 0.52), wall, true, 0, false, true, true, siding)
	_box(building, Vector3(0, door_height + 0.06, front + 0.2), Vector3(door + 0.42, 0.22, 0.54), TRIM)
	var pitch: float = house.pitch
	var slope := (w / 2.0 + 0.9) / cos(pitch)
	var rise := sin(pitch) * slope
	for s in [-1.0, 1.0]:
		var panel := _anchor(building, Vector3(s * (w / 2.0 + 0.9) / 2, h + rise / 2 - 0.13, 0))
		panel.rotation.z = -s * pitch
		_box(panel, Vector3.ZERO, Vector3(slope + 0.18, 0.43, d + 1.65), roof.lightened(0.16), true, 0, false, true, true, "RoofShingles")
		_box(panel, Vector3(-s * 0.19, 0.29, -0.08), Vector3(slope - 0.65, 0.42, d + 1.25), SNOW, true)
		_box(panel, Vector3(s * (slope / 2 + 0.05), 0.01, 0), Vector3(0.25, 0.49, d + 1.83), WOOD)
	_gable(building, w, h, rise, d / 2 - 0.04, wall)
	_gable(building, w, h, rise, -d / 2 + 0.04, wall.darkened(0.12))
	_box(building, Vector3(0, h + rise + 0.17, 0), Vector3(0.64, 0.32, d + 1.56), SNOW)
	if index != 1:
		_box(building, Vector3(-w * 0.28, h + rise * 0.7, -d * 0.29), Vector3(1.55, 3.6, 1.55), Color("9f7173"), true, 0, false, true, true, "Brick")
		_box(building, Vector3(-w * 0.28, h + rise * 0.7 + 1.85, -d * 0.29), Vector3(1.93, 0.39, 1.91), SNOW)
	var gable := Vector3(0, h + rise * 0.34, front + 0.36)
	if index == 3:
		_clock_face(building, gable)
	else:
		_wreath(building, gable, 0.88)
	_garland(building, Vector3(-w * 0.48, h + 0.11, front + 0.63), Vector3(w * 0.48, h + 0.11, front + 0.63), 0.31, 16)
	_placard(building, Vector3(0, door_height + 0.43, front + 0.45), str(house.name), 4.9, 0.62)
	_lamp_light(building, Vector3(0, 3.6, front + 1.55), Color("ffb878"), 2.45, 12.0)
	_lamp_light(building, Vector3(0, 5.15, 0), Color("ffcd9c"), 2.15, 10.0)
	var highlighted := _lamp_light(building, Vector3(0, 3.5, front + 2.8), Color("ffd484"), 4.0, 14.0)
	if highlighted != null:
		highlighted.hide()
		building.set_meta("delivery_light", highlighted)
	door_lights.append(building)
	if index == 1:
		_hearth(building, w, d, h + rise)
	else:
		_parcel(building, Vector3(w * 0.28, Layout.FLOOR_TOP + 0.004, -front + 1.55), 0.87, Color("6e4651"), TRIM)
		_box(building, Vector3(0, 0.52, -0.16), Vector3(w * 0.40, 0.065, d * 0.49), wall.darkened(0.1), false, 0, false, true, true, "Fabric")
	if Layout.ROOF_SIDES.has(index):
		var direction: float = Layout.ROOF_SIDES[index]
		var landing := Layout.roof_landing(index)
		for step in 7:
			var top := lerpf(0.36, h - 0.52, step / 6.0)
			var center := Vector3(direction * (w / 2 + 2.84), top - 0.18, lerpf(front + 3.2, landing.z, step / 6.0))
			_box(building, center - Vector3.UP * top * 0.5, Vector3(3.48, top, 2.52), STONE, true)
			_box(building, center, Vector3(3.67, 0.36, 2.72), SNOW, true)
		_box(building, landing - Vector3.UP * 0.38, Vector3(3.58, 0.61, 3.46), WOOD, true)
		_box(building, landing - Vector3.UP * 0.09, Vector3(3.67, 0.18, 3.53), SNOW, true)
		for z in [-1.28, 1.28]:
			_beam(building, landing + Vector3(-direction * 1.28, -1.68, z), landing + Vector3(direction * 1.41, -0.41, z), 0.34, WOOD)

func _gable(parent: Node3D, width: float, height: float, rise: float, z: float, color: Color) -> void:
	var size := Vector3(width, rise, 0.57)
	var pose := Transform3D(Basis.IDENTITY, Vector3(0, height + rise / 2, z))
	_draw(parent, "gable", pose.scaled_local(size), color, false, true, "WoodPlanks")
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-0.5, -0.5, -0.5) * size, Vector3(0.5, -0.5, -0.5) * size, Vector3(0, 0.5, -0.5) * size,
		Vector3(-0.5, -0.5, 0.5) * size, Vector3(0.5, -0.5, 0.5) * size, Vector3(0, 0.5, 0.5) * size,
	])
	_collider(parent, pose, shape, Vector3.ONE, "WoodPlanks")

func _clock_face(parent: Node3D, point: Vector3) -> void:
	_disc(parent, point, 1.24, 0.22, WOOD, false, true)
	_disc(parent, point + Vector3.BACK * 0.13, 1.05, 0.09, TRIM, false, true)
	var face := point + Vector3.BACK * 0.20
	for index in 12:
		var angle := TAU * index / 12.0
		_ball(parent, face + Vector3(sin(angle), cos(angle), 0) * 0.86, Vector3.ONE * 0.13, WOOD)
	_beam(parent, face, face + Vector3(-0.2, 0.63, 0), 0.075, METAL)
	_beam(parent, face, face + Vector3(0.54, 0.23, 0), 0.10, METAL)

func _hearth(room: Node3D, w: float, d: float, roof_peak: float) -> void:
	var fire := _anchor(room, Vector3(0, 0, -d * 0.5 + 1.25))
	fire.name = "Fireplace"
	var hearth_top := Layout.FLOOR_TOP + 0.44
	var lintel_base := hearth_top + 2.18
	var mantel_base := lintel_base + 0.50
	var mantel_top := mantel_base + 0.30
	var chimney_shoulder := 6.46
	var chimney_top := roof_peak + 1.55
	var brick := Color("9b675c")
	_box(fire, Vector3(0, hearth_top - 0.22, 0.17), Vector3(5.18, 0.44, 2.52), Color("807377"), true, 0, false, true, true, "Cobblestone")
	_box(fire, Vector3(0, (hearth_top + lintel_base) * 0.5, -0.90), Vector3(3.12, lintel_base - hearth_top, 0.31), Color("3b3035"), true, 0, false, true, true, "Brick")
	for side: float in [-1.0, 1.0]:
		var x := side * 1.80
		_box(fire, Vector3(x, (hearth_top + lintel_base) * 0.5, -0.09), Vector3(0.98, lintel_base - hearth_top, 1.63), brick, true, 0, false, true, true, "Brick")
		_box(fire, Vector3(x, hearth_top + 0.12, -0.06), Vector3(1.14, 0.24, 1.72), brick.darkened(0.14), false, 0, false, true, true, "Brick")
	_box(fire, Vector3(0, lintel_base + 0.25, -0.075), Vector3(4.60, 0.50, 1.71), brick.lightened(0.10), true, 0, false, true, true, "Brick")
	_box(fire, Vector3(0, mantel_base + 0.15, 0.095), Vector3(4.98, mantel_top - mantel_base, 1.96), WOOD, true)
	_box(fire, Vector3(0, (mantel_top + chimney_shoulder) * 0.5, -0.36), Vector3(2.77, chimney_shoulder - mantel_top, 1.59), brick.lightened(0.09), true, 0, false, true, true, "Brick")
	_box(fire, Vector3(0, (chimney_shoulder + chimney_top) * 0.5, -0.36), Vector3(1.55, chimney_top - chimney_shoulder, 1.55), brick, true, 0, false, true, true, "Brick")
	_box(fire, Vector3(0, chimney_top + 0.12, -0.36), Vector3(1.86, 0.24, 1.86), STONE)
	_box(fire, Vector3(0, chimney_top + 0.29, -0.36), Vector3(1.90, 0.13, 1.92), SNOW)
	_wreath(fire, Vector3(0, 5.1, 0.49), 0.72)
	_fireplace(fire, hearth_top, mantel_base)

	for x in [-1.0, 1.0]:
		for post in [-3.9, 3.4]:
			_box(room, Vector3(x * (w / 2 - 0.44), 4.02, post), Vector3(0.4, 7.11, 0.42), WOOD)
	_lamp_light(room, Vector3(-4.5, 3.1, -3.6), Color("ffc386"), 0.92, 7.4)
	_box(room, Vector3(0, 0.532, 1.15), Vector3(6.4, 0.07, 5.6), Color("9c3f52"), false, 0, false, true, true, "Fabric")
	for s in [-1.0, 1.0]:
		_box(room, Vector3(0, 0.571, 1.15 + s * 2.51), Vector3(5.95, 0.013, 0.27), Color("ce9767"), false, 0, false, true, true, "Fabric")
		_box(room, Vector3(s * 2.88, 0.571, 1.15), Vector3(0.19, 0.013, 4.77), Color("ce9767"), false, 0, false, true, true, "Fabric")
	for s in [-1.0, 1.0]:
		_box(room, Vector3(s * (w / 2 - 1.63), 0.79, 0.32), Vector3(2.35, 0.53, 4.42), WOOD, true)
		_box(room, Vector3(s * (w / 2 - 1.66), 1.19, 0.32), Vector3(2.23, 0.30, 4.13), Color("608a89"), true, 0, false, true, true, "Fabric")
		_box(room, Vector3(s * (w / 2 - 0.68), 1.76, 0.32), Vector3(0.42, 1.32, 4.4), Color("648d90"), true, 0, false, true, true, "Fabric")
		for z_arm in [-1.76, 2.4]:
			_box(room, Vector3(s * (w / 2 - 1.63), 1.46, z_arm), Vector3(2.18, 0.58, 0.29), Color("588080"), false, 0, false, true, true, "Fabric")
		_box(room, Vector3(s * (w / 2 - 1.53), 1.48, 1.36), Vector3(0.94, 0.26, 1.11), Color("a95262"), false, 0.17, false, true, true, "Fabric")
	_parcel(room, Vector3(-4.55, Layout.FLOOR_TOP + 0.004, -5.16), 0.94, Color("a74555"), GOLD)
	_tiny_pine(room, Vector3(6.0, Layout.FLOOR_TOP, 3.9), 0.62)
	for x in [-4.9, 4.9]:
		_box(room, Vector3(x, 7.93, 0), Vector3(0.29, 0.48, d - 0.5), TRIM.darkened(0.24), false, 0, false, true, true, "Wood")
	_garland(room, Vector3(-4.9, 7.72, -0.9), Vector3(4.9, 7.72, -0.9), 0.42, 17)

func _fireplace(fireplace: Node3D, hearth_top: float, mantel_base: float) -> void:
	if not visual:
		return
	for i in 3:
		var x := (i - 1) * 1.08
		_box(fireplace, Vector3(x, mantel_base + 0.12, 1.095), Vector3(0.13, 0.23, 0.13), METAL)
		var stocking := _anchor(fireplace, Vector3(x, mantel_base - 0.25, 1.165))
		stocking.rotation.z = 0.07 * (i - 1)
		var cloth: Color = [Color("bf5065"), Color("558576"), Color("c85b51")][i]
		_box(stocking, Vector3.ZERO, Vector3(0.31, 0.62, 0.13), cloth, false, 0, false, true, true, "Fabric")
		_box(stocking, Vector3(0.11, -0.27, 0), Vector3(0.53, 0.22, 0.13), cloth, false, 0, false, true, true, "Fabric")
		_box(stocking, Vector3(0, 0.31, 0), Vector3(0.36, 0.18, 0.15), TRIM, false, 0, false, true, true, "Fabric")
	for z in [-0.38, 0.59]:
		_box(fireplace, Vector3(0, hearth_top + 0.07, z), Vector3(2.28, 0.14, 0.13), METAL)
	for i in 3:
		_box(fireplace, Vector3((i - 1) * 0.28, hearth_top + 0.18, -0.08 + i * 0.23), Vector3(1.83, 0.18, 0.24), WOOD.darkened(0.15), false, (i - 1) * 0.22, false, true, true, "Wood")
	for i in 4:
		var flame := _anchor(fireplace, Vector3(-0.84 + i * 0.55, hearth_top + 0.14, 0.12 + (i % 2) * 0.20), (i - 1.5) * 0.46)
		var height: float = [1.05, 1.52, 1.61, 1.14][i]
		var material := ShaderMaterial.new()
		material.shader = preload("res://maps/winterfest/flame.gdshader")
		material.set_shader_parameter("phase", i * 1.69)
		var quad := QuadMesh.new()
		quad.size = Vector2(0.94, height)
		var fire := MeshInstance3D.new()
		fire.mesh = quad
		fire.material_override = material
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.position.y = height * 0.5
		flame.add_child(fire)
		_flames.append(flame)
	_firelight = _lamp_light(fireplace, Vector3(0, hearth_top + 0.72, 1.21), Color("ffad69"), 2.65, 11.8)
	_firelight.shadow_enabled = true
	_firelight.shadow_blur = 1.7
	_firelight.shadow_bias = 0.08
	Audio.place(fireplace, &"HearthCrackle", "hearth.ogg", Vector3(0, hearth_top + 0.40, 0.64), -7.5, 4.4, 18.0)
	_embers(fireplace, Vector3(0, hearth_top + 0.26, 0.32))

func _embers(room: Node3D, at: Vector3) -> void:
	var sparks := GPUParticles3D.new()
	sparks.amount = 23
	sparks.lifetime = 1.5
	sparks.preprocess = 1.4
	sparks.position = at
	sparks.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 5, 4))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(0.91, 0.05, 0.29)
	motion.direction = Vector3.UP
	motion.spread = 17
	motion.gravity = Vector3(0, -0.17, 0)
	motion.initial_velocity_min = 0.58
	motion.initial_velocity_max = 1.83
	motion.scale_min = 0.34
	motion.scale_max = 1.12
	var ember := SphereMesh.new()
	ember.radius = 0.036
	ember.height = 0.072
	ember.radial_segments = 6
	ember.rings = 3
	ember.material = _material(Color("ffa956"), true, "")
	sparks.process_material = motion
	sparks.draw_pass_1 = ember
	room.add_child(sparks)

func _lake() -> void:
	_rock(self, Layout.gift_ground("lake") + Vector3(-2.18, 0.2, 0), Vector3(1.35, 0.74, 2.25), DRIFT, true)
	for i in 48:
		var p := Vector3(_rng.randf_range(-60, -34), Layout.ICE_TOP + 0.008, _rng.randf_range(4, 36))
		_box(self, p, Vector3(_rng.randf_range(0.07, 0.22), 0.009, _rng.randf_range(0.9, 4.3)), [Color("a8d1e8"), Color("76abd2"), Color("90c1dd")][i % 3], false, _rng.randf_range(-PI, PI))
	for i in 40:
		var start := _bridge_edge(i / 40.0)
		var finish := _bridge_edge((i + 1) / 40.0)
		var plank := _anchor(self, (start + finish) / 2)
		var span := finish - start
		plank.rotation.z = atan2(span.y, span.x)
		_box(plank, Vector3.DOWN * 0.23, Vector3(span.length() + 0.022, 0.46, 7.4), [Color("9a796b"), Color("a9836f"), Color("af8b73")][i % 3], true, 0, false, true, true, "Wood")
		if i % 4 == 0:
			for side: float in [-1.0, 1.0]:
				var foot := start + Vector3.BACK * 3.43 * side
				_box(self, foot + Vector3.UP * 0.88, Vector3(0.27, 1.9, 0.26), WOOD, true)
				if i == 20:
					_lantern_head(self, foot + Vector3.UP * 1.83, 0.75)
				else:
					_box(self, foot + Vector3.UP * 1.87, Vector3(0.35, 0.14, 0.34), SNOW)
	for i in 10:
		var start := _bridge_edge(i / 10.0)
		var finish := _bridge_edge((i + 1) / 10.0)
		for side: float in [-1.0, 1.0]:
			var offset := Vector3.BACK * 3.43 * side
			_beam(self, start + offset + Vector3.UP * 1.58, finish + offset + Vector3.UP * 1.58, 0.24, WOOD, true)
			_beam(self, start + offset + Vector3.UP * 0.73, finish + offset + Vector3.UP * 0.73, 0.18, WOOD)
			_beam(self, start + offset - Vector3.UP * 0.39, finish + offset - Vector3.UP * 0.39, 0.33, WOOD, true)
	for t: float in [0.04, 0.24, 0.75, 0.94]:
		var top := _bridge_edge(t)
		var height := top.y - Layout.ICE_TOP - 0.35
		for z in [13.88, 20.12]:
			_box(self, Vector3(top.x, Layout.ICE_TOP + height * 0.5, z), Vector3(0.42, height, 0.45), WOOD, true)
	for z in [10.0, 24.55]:
		var shore := _anchor(self, Vector3(-33.45, Layout.ICE_TOP * 0.5, z))
		shore.rotation.z = atan2(-Layout.ICE_TOP, 7.4)
		_box(shore, Vector3.DOWN * 0.16, Vector3(7.66, 0.32, 5.9), DRIFT, true)
	_trail_sign(Vector3(-26.35, 0, 12.4), "ЛЕДЯНОЕ ОЗЕРО", 4.2)
	if visual:
		Audio.place(self, &"LakeBreeze", "winter_wind.ogg", Vector3(-48, 2.2, 21), -15.0, 10.0, 40.0)

func _bridge_edge(fraction: float) -> Vector3:
	return Vector3(lerpf(-64.6, -29.45, fraction), 0.26 + 4.54 * sin(PI * fraction), 17)

func _forest() -> void:
	var groves := [
		Vector4(-12, -42, 17, 21), Vector4(-50, -31, 13, 18),
		Vector4(-55, 45, 20, 20), Vector4(8, 49, 20, 23),
		Vector4(46, 1, 23, 10), Vector4(63, 44, 15, 13), Vector4(26, -44, 14, 13),
	]
	var lantern_sites := Layout.street_lamps()
	for grove: Vector4 in groves:
		for i in range(int(grove.w)):
			var angle := TAU * i / grove.w
			var radius := grove.z * sqrt(_rng.randf_range(0.12, 1.0))
			var point := Vector3(grove.x + cos(angle) * radius, 0, grove.y + sin(angle) * radius * 0.75)
			if point.distance_to(Layout.gift_base("pines")) < 2.8 or point.distance_to(Layout.gift_base("cove")) < 3.1:
				continue
			if point.x > 35 and point.x < 61 and point.z > 20 and point.z < 42:
				continue
			if point.x > -65 and point.x < -29 and point.z > 0 and point.z < 40:
				continue
			var tree_size := _rng.randf_range(0.8, 1.7)
			var crown := 1.74 * tree_size
			if Layout.obby_approach_distance(point) < Layout.OBBY_APPROACH_WIDTH * 0.5 + crown + 0.8:
				continue
			if lantern_sites.any(func(site: Vector3):
				return Vector2(point.x - site.x, point.z - site.z).length() < crown + 0.95
			):
				continue
			var near_course := false
			for index in Layout.OBSTACLES.size():
				var pad: Vector3 = Layout.OBSTACLES[index]
				var pad_size := Layout.pad_size(index)
				var shift: Vector2 = Layout.MOVING.get(index, Vector2.ZERO)
				var offset := Vector2(point.x - pad.x, point.z - pad.z)
				if pad.y < 11 and absf(offset.x) < pad_size.x * 0.5 + absf(shift.x) + crown + 0.5 and absf(offset.y) < pad_size.z * 0.5 + absf(shift.y) + crown + 0.5:
					near_course = true
					break
			if near_course:
				continue
			var near_house := false
			for index in Layout.HOUSES.size():
				var house: Dictionary = Layout.HOUSES[index]
				var local := (point - Vector3(house.pos)).rotated(Vector3.UP, -float(house.yaw))
				var stairs := 4.7 if Layout.ROOF_SIDES.has(index) and signf(local.x) == Layout.ROOF_SIDES[index] else 1.05
				if absf(local.x) < house.width * 0.5 + stairs + crown and local.z > -house.depth * 0.5 - 1.05 - crown and local.z < house.depth * 0.5 + 2.85 + crown:
					near_house = true
					break
			if near_house:
				continue
			_tiny_pine(self, point, tree_size)
	for i in 16:
		var point := Vector3(_rng.randf_range(-14, 16), 0.02, _rng.randf_range(36, 55))
		if point.distance_to(Layout.gift_base("cove")) < 3.8:
			continue
		_rock(self, point, Vector3(1.6, 0.7, 1.3) * _rng.randf_range(0.7, 2.0), DRIFT, true)
	_tiny_pine(self, Layout.CACHE_PINE, 1.4)
	for side: float in [-1.0, 1.0]:
		_rock(self, Layout.gift_ground("cove") + Vector3(side * 2.14, 0.24, 0.55), Vector3(2.22, 1.37, 2.93), DRIFT, true)
	_snowman(Vector3(4, 0, 42), 0.7)

func _obby() -> void:
	_stand("obby", "FROST OBBY", "14 платформ · контрольные точки", LIGHTS[3], Layout.OBBY_SIGN_YAW)
	_box(self, Layout.OBBY_START + Vector3.UP * 0.01, Vector3(6.9, 0.03, 4.1), Color("abc5de"), false, 0, false, true, true, "Snow")
	# The ridge sits behind the swept platforms. Only the fixed landings have supports.
	for crag in [
		[Vector3(37, 4.3, -55.2), Vector3(17, 14.5, 15)],
		[Vector3(49.5, 8.4, -57.2), Vector3(18.2, 25.3, 17.9)],
		[Vector3(61.2, 9.4, -58), Vector3(17.9, 29.7, 18.5)],
		[Vector3(72.2, 6.5, -53), Vector3(16.4, 24.0, 16.4)],
		[Vector3(77.8, 5.7, -40), Vector3(14.4, 20.5, 13.6)],
		[Vector3(77.6, 3.4, -26.5), Vector3(11.1, 13.8, 11.8)],
	]:
		var center: Vector3 = crag[0]
		var size: Vector3 = crag[1]
		_snowy_crag(center, size, Color("627287"))
		_rock(self, center + Vector3(-2.7, -size.y * 0.28, 2.1), size * Vector3(0.61, 0.45, 0.68), Color("5d718a"), true)
	for i in Layout.OBSTACLES.size():
		var p: Vector3 = Layout.OBSTACLES[i]
		var check := i + 1 in Layout.CHECKPOINTS
		var final := i == Layout.OBSTACLES.size() - 1
		var size := Layout.pad_size(i)
		var parent: Node3D = self
		var center := p - Vector3.UP * 0.36
		if Layout.MOVING.has(i):
			var moving := AnimatableBody3D.new()
			moving.sync_to_physics = false
			moving.position = center
			moving.collision_layer = 1
			moving.set_meta("surface_type", "Ice")
			add_child(moving)
			_moving[i] = moving
			_add_shape(moving, BoxShape3D.new(), size)
			parent = moving
			center = Vector3.ZERO
		var ice := Color("78badb") if i % 2 == 0 else Color("91cce2")
		_box(parent, center, size, ice, parent == self, 0, false, true, true, "Ice")
		_box(parent, center + Vector3.UP * 0.25, Vector3(size.x * 0.89, 0.227, size.z * 0.9), SNOW if check else Color("c3e9f3"), false, 0, false, true, true, "Snow" if check else "Ice")
		_box(parent, center - Vector3.UP * 0.57, Vector3(size.x * 0.76, 0.46, size.z * 0.74), Color("5895be"), false, 0, false, true, true, "Ice")
		if check:
			var flag := p + Vector3(size.x * 0.40, 0, -size.z * 0.39)
			_box(self, flag + Vector3.UP * 1.33, Vector3(0.14, 2.66, 0.14), WOOD)
			_box(self, flag + Vector3(-0.46, 2.28, 0), Vector3(0.88, 0.59, 0.12), GOLD if final else Color("67c4bb"), false, 0, false, true, true, "Fabric")
		if check and i > 0:
			var crest := p.y - 0.78
			_snowy_crag(Vector3(p.x, crest * 0.5 - 0.19, p.z), Vector3(size.x * 0.91, crest + 0.38, size.z * 0.85), Color("586f8a"))
		if final:
			_lantern(self, p + Vector3(-2.96, 0, -2.18), false)
			_trail_sign(p + Vector3(0, 0, -2.45), "ВЕРШИНА", 2.9, false)

func _snowball_field() -> void:
	_stand("snowball", "SNOWBALL CHALLENGE", "10 мишеней · 60 секунд", LIGHTS[2])
	_box(self, Vector3(48, -0.02, 28.8), Vector3(18.0, 0.08, 6.8), Color("aec4d9"), false, 0, false, true, true, "Snow")
	_box(self, Vector3(48, 0.09, 28), Vector3(16.0, 0.11, 0.17), LIGHTS[2], false, 0, true)
	for i in 9:
		var x := 38.0 + i * 2.55
		_box(self, Vector3(x, 3.27, 40), Vector3(2.6, 6.55, 0.88), WOOD.lightened(0.23), true, 0, false, true, true, "WoodPlanks")
		_box(self, Vector3(x, 6.58, 40), Vector3(2.62, 0.29, 1.09), SNOW)
	_garland(self, Vector3(38, 6.7, 39.46), Vector3(58, 6.7, 39.46), 0.62, 19)
	for index in range(1, 11):
		var target := _anchor(self, Layout.target(index))
		target.name = "Target%d" % index
		var shape := CylinderShape3D.new()
		shape.radius = 1.08
		shape.height = 0.48
		var body := StaticBody3D.new()
		body.rotation_degrees.x = 90
		body.collision_layer = Layout.TARGET_LAYER
		body.collision_mask = 0
		body.set_meta("winterfest_target", index)
		target.add_child(body)
		_add_shape(body, shape)
		targets[index] = target
		if visual:
			_disc(target, Vector3.ZERO, 1.11, 0.29, WOOD, false, true, 0, false)
			_disc(target, Vector3(0, 0, -0.163), 0.95, 0.08, Color("d46a68"), false, true, 0, false)
			_disc(target, Vector3(0, 0, -0.217), 0.69, 0.035, TRIM, false, true, 0, false)
			_disc(target, Vector3(0, 0, -0.244), 0.39, 0.035, Color("d05363"), false, true, 0, false)
			_disc(target, Vector3(0, 0, -0.27), 0.14, 0.035, GOLD, false, true, 0, false)
			_beam(target, Vector3(0, 0, 0.14), Vector3(0, 0, 40.0 - target.position.z), 0.29, WOOD)

func _stand(id: String, title: String, instructions: String, color: Color, yaw := 0.0) -> void:
	var stand := _anchor(self, Layout.STANDS[id], yaw)
	var width := 5.6
	for s in [-1, 1]:
		_box(stand, Vector3(s * 2.25, 2.15, 0.61), Vector3(0.29, 4.3, 0.3), WOOD, true)
	_box(stand, Vector3(0, 3.1, 0.61), Vector3(width, 1.68, 0.24), Color("452f43"), true, 0, false, true, true, "Wood")
	_box(stand, Vector3(0, 3.1, 0.751), Vector3(width - 0.32, 1.36, 0.078), Color("253b51"), false, 0, false, true, true, "Wood")
	_box(stand, Vector3(0, 4.03, 0.61), Vector3(width + 0.35, 0.31, 1.24), SNOW)
	_box(stand, Vector3(0, 3.82, 0.806), Vector3(width - 0.32, 0.08, 0.052), color)
	_plaque(stand, Vector3(0, 3.37, 0.808), title, color, 0.0105)
	_plaque(stand, Vector3(0, 2.8, 0.808), instructions, Color("ecf8ff"), minf(0.0092, 5.15 / (24.0 * instructions.length())))
	_disc(stand, Vector3(0, 0.025, 2.12), 1.15, 0.09, color.darkened(0.31))

func highlight_door(index: int) -> void:
	if not is_instance_valid(route_marker) or index == _highlighted_door:
		return
	_highlighted_door = index
	route_marker.visible = index >= 0
	if index >= 0:
		route_marker.position = Layout.door(index) + Vector3.UP * 3.85
		route_marker.reset_physics_interpolation()
	for i in door_lights.size():
		if door_lights[i].has_meta("delivery_light"):
			(door_lights[i].get_meta("delivery_light") as OmniLight3D).visible = i == index

func _arch(point: Vector3) -> void:
	var arch := _anchor(self, point)
	for s in [-1, 1]:
		_box(arch, Vector3(s * 5.25, 3.2, 0), Vector3(0.67, 6.4, 0.72), WOOD, true)
		_box(arch, Vector3(s * 5.25, 0.55, 0), Vector3(1.3, 1.1, 1.25), STONE, true)
	_box(arch, Vector3(0, 6.05, 0), Vector3(12, 1.63, 0.76), METAL, true)
	_box(arch, Vector3(0, 6.92, 0), Vector3(12.3, 0.42, 1.12), SNOW)
	_plaque(arch, Vector3(0, 6.1, 0.4), "W I N T E R F E S T   •   2 0 2 6", Color("ffdb9c"), 0.022)
	if visual:
		_plaque(arch, Vector3(0, 6.1, -0.4), "W I N T E R F E S T   •   2 0 2 6", Color("ffdb9c"), 0.022).rotation.y = PI
	_garland(arch, Vector3(-5.9, 5.71, 0.44), Vector3(5.9, 5.71, 0.44), 0.49, 19)

func _tiny_pine(parent: Node3D, at: Vector3, size: float, solid := true) -> void:
	var pine := _anchor(parent, at, _rng.randf_range(-PI, PI))
	_disc(pine, Vector3.UP * size * 0.97, size * 0.23, size * 1.94, WOOD, solid)
	var evergreen := Color("285c60").lerp(Color("367c70"), _rng.randf())
	for layer in 4:
		var radius := (1.74 - 0.34 * layer) * size
		_snowy_tier(pine, Vector3.UP * (0.77 + 0.95 * layer) * size, radius, 2.46 * size, evergreen.lightened(layer * 0.04))

func _snowy_tier(parent: Node3D, base: Vector3, radius: float, height: float, green: Color) -> void:
	const BAND := 0.27
	var foliage := Transform3D(Basis.from_scale(Vector3(radius * 2, height * BAND, radius * 2)), base + Vector3.UP * height * BAND * 0.5)
	_draw(parent, "bough", foliage, green, false, true, "LeafyGrass")
	_cone(parent, base + Vector3.UP * height * (1.0 + BAND) * 0.5, radius * (1.0 - BAND), height * (1.0 - BAND), SNOW, 0.0)

func _snowman(at: Vector3, factor: float) -> void:
	var snowman := _anchor(self, at, 0.18)
	snowman.scale = Vector3.ONE * factor
	_ball(snowman, Vector3(0, 0.9, 0), Vector3.ONE * 2.15, SNOW)
	_ball(snowman, Vector3(0, 2.18, 0), Vector3.ONE * 1.61, SNOW)
	_ball(snowman, Vector3(0, 3.29, 0), Vector3.ONE * 1.32, SNOW)
	_disc(snowman, Vector3(0, 2.62, 0), 0.77, 0.27, Color("b84962"), false, false, 0, true, "Fabric")
	_box(snowman, Vector3(0.4, 2.31, 0.7), Vector3(0.31, 0.7, 0.14), Color("c75669"), false, 0.12, false, true, true, "Fabric")
	_disc(snowman, Vector3(0, 3.89, 0.02), 0.79, 0.14, METAL)
	_disc(snowman, Vector3(0, 4.2, 0.02), 0.51, 0.61, METAL)
	_disc(snowman, Vector3(0, 4.0, 0.02), 0.52, 0.14, Color("c75669"))
	for s in [-1, 1]:
		_ball(snowman, Vector3(0.21 * s, 3.41, 0.6), Vector3.ONE * 0.13, METAL)
		_beam(snowman, Vector3(0.54 * s, 2.14, 0), Vector3(1.36 * s, 2.81, 0.22), 0.12, WOOD)
	for i in 3:
		_ball(snowman, Vector3(0, 1.65 + 0.3 * i, 0.76), Vector3.ONE * 0.13, METAL)
	var nose := _anchor(snowman, Vector3(0, 3.26, 0.78))
	nose.rotation.x = PI / 2
	_cone(nose, Vector3.ZERO, 0.135, 0.47, Color("ed9a49"), 0)
	_box(snowman, Vector3(0, 0.9, 0), Vector3(1.58, 1.8, 1.58), SNOW, true, 0, false, false)

func _window(parent: Node3D, at: Vector3, color: Color, yaw: float) -> void:
	var window := _anchor(parent, at, yaw)
	_box(window, Vector3.ZERO, Vector3(2.88, 2.66, 0.16), Color("473037"), false, 0, false, true, true, "Wood")
	for x in [-0.636, 0.636]:
		for y in [-0.57, 0.57]:
			var glass := color.lightened(0.065) if y > 0 else color.darkened(0.13)
			_box(window, Vector3(x, y, 0.091), Vector3(1.14, 1.055, 0.04), glass, false, 0, true)
	_box(window, Vector3(0, -1.265, 0.145), Vector3(3.04, 0.18, 0.41), TRIM)
	_box(window, Vector3(0, 1.39, 0.124), Vector3(2.96, 0.20, 0.47), SNOW)

func _lantern(parent: Node3D, at: Vector3, collision := true) -> void:
	var post := _anchor(parent, at)
	_box(post, Vector3(0, 0.24, 0), Vector3(0.8, 0.48, 0.8), STONE, collision)
	_box(post, Vector3(0, 1.72, 0), Vector3(0.21, 2.48, 0.21), METAL, collision)
	_box(post, Vector3(0, 2.90, 0), Vector3(0.35, 0.12, 0.35), METAL)
	_lantern_head(post, Vector3.UP * 2.96)

func _lantern_head(parent: Node3D, at: Vector3, size := 1.0) -> void:
	if not visual:
		return
	var head := _anchor(parent, at)
	head.scale = Vector3.ONE * size
	for y in [0.065, 0.72]:
		_box(head, Vector3(0, y, 0), Vector3(0.70, 0.13, 0.70), METAL)
	_box(head, Vector3(0, 0.39, 0), Vector3(0.49, 0.55, 0.49), GOLD, false, 0, true)
	for x in [-0.28, 0.28]:
		for z in [-0.28, 0.28]:
			_box(head, Vector3(x, 0.39, z), Vector3(0.058, 0.59, 0.058), METAL)
	_cone(head, Vector3(0, 0.94, 0), 0.55, 0.31, METAL, PI / 4.0)
	_cone(head, Vector3(0, 1.01, 0), 0.42, 0.25, SNOW, PI / 4.0)
	_lamp_light(head, Vector3(0, 0.39, 0), Color("ffd39b"), 1.65 * size, 8.8)

func _trail_sign(at: Vector3, title: String, width: float, solid := true) -> void:
	var signpost := _anchor(self, at)
	for side in [-1.0, 1.0]:
		_box(signpost, Vector3(side * width * 0.34, 0.83, -0.105), Vector3(0.20, 1.66, 0.22), WOOD, solid)
	_placard(signpost, Vector3(0, 1.46, 0.055), title, width, 0.62)

func _star(parent: Node3D, at: Vector3, width: float) -> void:
	if not visual:
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for side in [-1, 1]:
		for i in 10:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			var first_radius := width * (0.53 if i % 2 == 0 else 0.23)
			var second_radius := width * (0.23 if i % 2 == 0 else 0.53)
			surface.set_color(Color("fff2c0") if i % 2 == 0 else Color("ebad52"))
			surface.add_vertex(Vector3(0, 0, side * 0.43))
			surface.add_vertex(Vector3(sin(a), cos(a), 0) * first_radius)
			surface.add_vertex(Vector3(sin(b), cos(b), 0) * second_radius)
	surface.generate_normals()
	var mesh := surface.commit()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.32
	material.emission_enabled = true
	material.emission = Color("ffd388")
	material.emission_energy_multiplier = 0.58
	for orientation in [0.0, PI / 2.0]:
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = material
		star.position = at
		star.rotation.y = orientation
		parent.add_child(star)

func _wreath(parent: Node3D, at: Vector3, radius: float) -> void:
	for i in 12:
		var angle := TAU * i / 12.0
		var center := at + Vector3(cos(angle), sin(angle), 0) * radius
		_ball(parent, center, Vector3.ONE * radius * 0.58, Color("316a57").lightened(0.05 * (i % 3)))
		if i % 2 == 0:
			_ball(parent, center + Vector3(0.05, 0, 0.18), Vector3.ONE * 0.2, Color("cf6471"))
	_box(parent, at + Vector3(0, -radius, 0.23), Vector3(radius, radius * 0.31, 0.15), Color("bd455d"))

func _garland(parent: Node3D, start: Vector3, finish: Vector3, sag: float, bulbs: int) -> void:
	var previous := start
	for i in range(0, bulbs + 1):
		var fraction := float(i) / bulbs
		var at := start.lerp(finish, fraction) - Vector3.UP * sag * sin(PI * fraction)
		if i > 0:
			_beam(parent, previous, at, 0.045, METAL)
		_ball(parent, at - Vector3.UP * 0.07, Vector3(0.14, 0.24, 0.14), LIGHTS[i % LIGHTS.size()], true)
		previous = at

func _gift(id: String) -> void:
	var site := _anchor(self, Layout.gift_ground(id), Layout.gift_yaw(id))
	var wood := Layout.HOUSE_GIFTS.has(id) or id == "bridge"
	var finish := "Wood" if wood else ("Ice" if id == "lake" else "Cobblestone")
	var color := Color("8f7166") if wood else Color("8dacc4")
	_box(site, Vector3.UP * (Layout.GIFT_SEAT_HEIGHT / 2.0), Vector3(1.55, Layout.GIFT_SEAT_HEIGHT, 1.55), color, true, 0, false, true, true, finish)
	if not visual:
		return
	var gift := _anchor(self, Layout.gift_base(id) + Vector3.UP * 0.004, Layout.gift_yaw(id))
	gift.name = id
	gift_nodes[id] = gift
	var wrap: Color = [Color("c74758"), Color("40968c"), Color("7275b5")][gift_nodes.size() % 3]
	_parcel(gift, Vector3.ZERO, Layout.GIFT_SIZE, wrap, Color("ffe4a4"), 0, false)
	snowflakes(gift, Vector3.UP * 1.29, 10, 0.31, true)

func _parcel(parent: Node3D, at: Vector3, size: float, color: Color, ribbon: Color, yaw := 0.0, batch := true) -> void:
	var parcel := _anchor(parent, at, yaw)
	_box(parcel, Vector3.UP * size * 0.43, Vector3(1.0, 0.86, 1.0) * size, color, false, 0, false, true, batch, "Wrapping")
	_box(parcel, Vector3.UP * size * 0.905, Vector3(1.073, 0.19, 1.073) * size, color.lightened(0.14), false, 0, false, true, batch, "Wrapping")
	for axis in [Vector3.RIGHT, Vector3.BACK]:
		var along_x: bool = axis == Vector3.RIGHT
		var band := Vector3(0.026, 0.83, 0.145) if along_x else Vector3(0.145, 0.83, 0.026)
		for side in [-1.0, 1.0]:
			_box(parcel, (axis * 0.506 * side + Vector3.UP * 0.415) * size, band * size, ribbon, false, 0, false, true, batch, "Ribbon")
			_box(parcel, (axis * 0.542 * side + Vector3.UP * 0.91) * size, Vector3(band.x, 0.196, band.z) * size, ribbon, false, 0, false, true, batch, "Ribbon")
	_box(parcel, Vector3.UP * size * 1.003, Vector3(1.09, 0.022, 0.145) * size, ribbon, false, 0, false, true, batch, "Ribbon")
	_box(parcel, Vector3.UP * size * 1.007, Vector3(0.145, 0.022, 1.09) * size, ribbon, false, 0, false, true, batch, "Ribbon")
	for side in [-1.0, 1.0]:
		var loop := _anchor(parcel, Vector3(side * 0.175, 1.09, 0) * size, side * -0.29)
		loop.rotation.z = side * 0.34
		_box(loop, Vector3.ZERO, Vector3(0.27, 0.11, 0.20) * size, ribbon.lightened(0.13), false, 0, false, true, batch, "Ribbon")
	# The ribbon knot must travel with moving parcels and disappear on collection.
	_draw(parcel, "ball", Transform3D(Basis.from_scale(Vector3(0.21, 0.13, 0.18) * size), Vector3.UP * size * 1.07), ribbon.lightened(0.07), true, batch)

func _weather() -> void:
	SnowEffect.mount(self, Vector3(0, 20, 0), 670, Vector3(66, 16, 53), false)

func snowflakes(parent: Node3D, at: Vector3, amount: int, spread: float, up := false) -> GPUParticles3D:
	if not visual:
		return null
	return SnowEffect.mount(parent, at, amount, Vector3(spread, 0.16, spread), up)

func _showcase() -> void:
	var items := [
		["snowman", "Snowman", "8 / 15 подарков", -PI / 2, 1.64, 0.87],
		["christmas", "Christmas Gift", "15 / 15 подарков", 0.12, 0.49, 0.76],
		["2027", "2027", Layout.GIFT_WINDOW, -PI / 2, 0.49, 1.48],
	]
	for i in items.size():
		var stand := _anchor(self, Layout.PLAZA_CENTER + Vector3(Layout.REWARD_OFFSETS[i]))
		_disc(stand, Vector3.UP * 0.23, 1.42, 0.46, Color("778ba2"), true, false, 0, true, "Cobblestone")
		_disc(stand, Vector3.UP * 0.46, 1.29, 0.14, SNOW, true)
		if not visual:
			continue
		display_stands.append(stand)
		var row: Array = items[i]
		var scene: PackedScene = load(Layout.ASSETS + "/" + row[0] + ".glb")
		var model := scene.instantiate() as Node3D
		model.position.y = row[4]
		model.rotation.y = row[3]
		model.scale = Vector3.ONE * float(row[5])
		stand.add_child(model)
		_lamp_light(stand, Vector3(0, 2.4, 2.2), Color("ffca8e"), 1.75, 6.9)
		_box(stand, Vector3(0, 0.53, 1.37), Vector3(2.93, 0.94, 0.16), METAL)
		_plaque(stand, Vector3(0, 0.76, 1.463), row[1], GOLD, 0.0083)
		_plaque(stand, Vector3(0, 0.36, 1.463), row[2], SNOW, 0.0064)
		if i == 0:
			snowflakes(model, Vector3(0, -0.15, 0), 34, 0.8, true)

func _placard(parent: Node3D, at: Vector3, title: String, width: float, height: float) -> void:
	_box(parent, at, Vector3(width, height, 0.15), Color("573944"), false, 0, false, true, true, "Wood")
	_box(parent, at + Vector3(0, height * 0.52, 0), Vector3(width + 0.13, 0.11, 0.21), SNOW)
	for x in [-1.0, 1.0]:
		_ball(parent, at + Vector3(x * (width * 0.5 - 0.16), 0.0, 0.093), Vector3.ONE * 0.094, GOLD)
	_fitted_plaque(parent, at + Vector3(0, 0, 0.09), title, Color("ffe2a4"), Vector2(width - 0.45, height * 0.76))

func _fitted_plaque(parent: Node3D, at: Vector3, title: String, color: Color, bounds: Vector2) -> void:
	var label := _plaque(parent, at, title, color, 0.01)
	if label == null: return
	label.outline_size = 3
	var font := ThemeDB.fallback_font
	var size := font.get_multiline_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, -1.0, label.font_size)
	size += Vector2.ONE * (label.outline_size * 2.0 + 3.0)
	label.pixel_size = minf(bounds.x / maxf(size.x, 1.0), bounds.y / maxf(size.y, 1.0))
	label.set_meta("board_size", bounds)

func _plaque(parent: Node3D, at: Vector3, title: String, color: Color, pixels: float, billboard := false) -> Node3D:
	if not visual:
		return null
	var text := Label3D.new()
	text.position = at
	text.text = title
	text.font_size = 45
	text.pixel_size = pixels
	text.modulate = color
	text.outline_modulate = METAL
	text.outline_size = 5
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	parent.add_child(text)
	return text

func _lamp_light(parent: Node3D, at: Vector3, color: Color, power: float, reach: float) -> OmniLight3D:
	if not visual:
		return null
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = power
	light.omni_range = reach
	light.omni_attenuation = 1.23
	light.distance_fade_enabled = true
	light.distance_fade_begin = 56
	light.distance_fade_length = 24
	parent.add_child(light)
	return light

func _anchor(parent: Node3D, position_in_parent: Vector3, yaw := 0.0) -> Node3D:
	var anchor := Node3D.new()
	anchor.position = position_in_parent
	anchor.rotation.y = yaw
	parent.add_child(anchor)
	return anchor

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, solid := false, yaw := 0.0, glow := false, draw := true, batch := true, finish := "") -> void:
	var pose := Transform3D(Basis(Vector3.UP, yaw), at)
	if visual and draw:
		_draw(parent, "box", pose.scaled_local(size), color, glow, batch, finish)
	if solid:
		var material := finish if not finish.is_empty() else ("Snow" if color == SNOW or color == DRIFT else "")
		_collider(parent, pose, BoxShape3D.new(), size, material)

func _disc(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, solid := false, upright := false, yaw := 0.0, batch := true, finish := "") -> void:
	var orientation := Basis(Vector3.UP, yaw)
	if upright:
		orientation = Basis(Vector3.RIGHT, PI / 2) * orientation
	_draw(parent, "disc", Transform3D(orientation, at).scaled_local(Vector3(radius * 2, height, radius * 2)), color, false, batch, finish)
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_collider(parent, Transform3D(orientation, at), shape, Vector3.ONE, finish)

func _cone(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, yaw: float, finish := "") -> void:
	_draw(parent, "cone", Transform3D(Basis(Vector3.UP, yaw), at).scaled_local(Vector3(radius * 2, height, radius * 2)), color, false, true, finish)

func _ball(parent: Node3D, at: Vector3, size: Vector3, color: Color, glow := false) -> void:
	_draw(parent, "ball", Transform3D(Basis.from_scale(size), at), color, glow)

func _rock(parent: Node3D, at: Vector3, size: Vector3, color: Color, solid := false) -> void:
	var pose := Transform3D(Basis(Vector3.UP, _rng.randf_range(-PI, PI)), at)
	_draw(parent, "rock", pose.scaled_local(size), color, false, true, "Snow" if color == DRIFT else "Rock")
	if solid:
		# Convex hull of the same low-poly rock, including its sloped top.
		var shape := ConvexPolygonShape3D.new()
		var vertices: PackedVector3Array = _mesh("rock").surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var points := PackedVector3Array()
		for vertex in vertices:
			points.append(vertex * size)
		shape.points = points
		_collider(parent, pose, shape, Vector3.ONE, "Snow" if color == DRIFT else "Rock")

func _snowy_crag(at: Vector3, size: Vector3, stone: Color, parent: Node3D = null) -> void:
	# Both materials share the same boundary, including the uneven snowline.
	const SIDES := 8
	var root := parent if parent != null else self
	var points := PackedVector3Array()
	var yaw := _rng.randf_range(-PI, PI)
	var ridge := Vector3(_rng.randf_range(-0.13, 0.13), 0.47, _rng.randf_range(-0.14, 0.14))
	for ring in 4:
		var height: float = [-0.50, -0.17, 0.23, 0.43][ring]
		var radius: float = [0.47, 0.49, 0.33, 0.18][ring]
		for side in SIDES:
			var angle := TAU * side / SIDES + yaw
			var offset := Vector3(cos(angle), 0, sin(angle)) * radius * _rng.randf_range(0.83, 1.0)
			offset += Vector3(ridge.x, 0, ridge.z) * ring / 3.0
			offset.y = height + (0.0 if ring == 0 else _rng.randf_range(-0.086, 0.048))
			points.append(offset * size)
	points.append(ridge * size)
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	_collider(root, Transform3D(Basis.IDENTITY, at), hull, Vector3.ONE, "Rock")
	if not visual:
		return
	var mesh := ArrayMesh.new()
	for snow in [false, true]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
		surface.set_material(_material(DRIFT if snow else stone, false, "Snow" if snow else "Rock"))
		for ring: int in (range(2, 3) if snow else range(0, 2)):
			for side in SIDES:
				var a := ring * SIDES + side
				var b := ring * SIDES + (side + 1) % SIDES
				for index in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					surface.add_vertex(points[index])
		if snow:
			for side in SIDES:
				for index in [3 * SIDES + side, 3 * SIDES + (side + 1) % SIDES, 4 * SIDES]:
					surface.add_vertex(points[index])
		surface.generate_normals()
		surface.commit(mesh)
	var crag := MeshInstance3D.new()
	crag.mesh = mesh
	crag.position = at
	root.add_child(crag)

func _beam(parent: Node3D, start: Vector3, finish: Vector3, thickness: float, color: Color, solid := false, glow := false, batch := true) -> void:
	var delta := finish - start
	var direction := delta.normalized()
	var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.998 else Vector3.FORWARD
	var pose := Transform3D(Basis.looking_at(direction, up), (start + finish) / 2)
	var size := Vector3(thickness, thickness, delta.length() + thickness * 0.23)
	_draw(parent, "box", pose.scaled_local(size), color, glow, batch)
	if solid:
		_collider(parent, pose, BoxShape3D.new(), size)

func _collider(parent: Node3D, pose: Transform3D, shape: Shape3D, size := Vector3.ONE, surface := "") -> void:
	var body := StaticBody3D.new()
	body.transform = pose
	if not surface.is_empty():
		body.set_meta("surface_type", surface)
	parent.add_child(body)
	_add_shape(body, shape, size)

func _add_shape(body: PhysicsBody3D, shape: Shape3D, size := Vector3.ONE) -> void:
	if shape is BoxShape3D:
		shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)

func _mesh(kind: String) -> PrimitiveMesh:
	if not _meshes.has(kind):
		var mesh: PrimitiveMesh
		match kind:
			"disc", "cone", "rock", "bough":
				var cylinder := CylinderMesh.new()
				cylinder.height = 1
				cylinder.top_radius = {"cone": 0.0, "rock": 0.27, "bough": 0.365}.get(kind, 0.5)
				cylinder.bottom_radius = 0.5
				cylinder.radial_segments = 48 if kind == "disc" else (7 if kind == "rock" else 12)
				cylinder.rings = 1
				mesh = cylinder
			"ball":
				var sphere := SphereMesh.new()
				sphere.radius = 0.5
				sphere.height = 1.0
				sphere.radial_segments = 20
				sphere.rings = 9
				mesh = sphere
			"gable":
				var prism := PrismMesh.new()
				prism.size = Vector3.ONE
				mesh = prism
			_:
				mesh = BoxMesh.new()
		_meshes[kind] = mesh
	return _meshes[kind]

func _material(color: Color, glow: bool, finish: String) -> StandardMaterial3D:
	var key := color.to_html() + str(glow) + finish
	if not _materials.has(key):
		var material: StandardMaterial3D
		if finish.is_empty():
			material = StandardMaterial3D.new()
			material.albedo_color = color
			material.roughness = 0.87
		else:
			var source := "Fabric" if finish in ["Wrapping", "Ribbon"] else finish
			material = _material_library.get_named_material(color, source)
			material.uv1_world_triplanar = true
			material.uv1_scale = Vector3.ONE / float(TEXTURE_TILES.get(finish, 6.0))
			material.normal_scale = 0.28 if finish in ["Snow", "Ice", "Wrapping", "Ribbon", "LeafyGrass"] else 0.46
			if finish == "Ice":
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				material.albedo_color.a = 1.0
				material.roughness = 0.68
				material.metallic_specular = 0.48
			elif finish == "Snow":
				material.metallic_specular = 0.21
			elif finish == "Metal":
				material.metallic *= 0.64
				material.roughness = 0.76
			elif finish == "Ribbon":
				material.roughness = 0.67
			elif finish == "Wrapping":
				material.normal_enabled = false
				material.roughness = 0.94
		material.emission_enabled = glow or (finish in ["Wrapping", "Ribbon"] and color != Color.WHITE)
		material.emission = color
		material.emission_energy_multiplier = 0.82 if glow else (0.32 if finish == "Ribbon" else 0.14)
		_materials[key] = material
	return _materials[key]

func _batch_parent(_parent: Node3D) -> Node3D:
	return _surfaces

func _draw(parent: Node3D, kind: String, pose: Transform3D, color: Color, glow := false, batch := true, finish := "") -> void:
	if not visual:
		return
	if finish.is_empty() and not glow:
		if color == SNOW or color == DRIFT:
			finish = "Snow"
		elif color == WOOD or color == TRIM:
			finish = "Wood"
		elif color == STONE:
			finish = "Cobblestone"
		elif color == METAL:
			finish = "Metal"
	var casts_shadow := not glow and pose.basis.get_scale().length_squared() > 1.2
	if not batch or parent is AnimatableBody3D:
		var instance := MeshInstance3D.new()
		instance.mesh = _mesh(kind)
		instance.material_override = _material(color, glow, finish)
		instance.transform = pose
		if not casts_shadow:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
		return
	var root := _batch_parent(parent)
	var placement := root.global_transform.affine_inverse() * parent.global_transform * pose
	var cell := Vector2i(floori(placement.origin.x / 20.0), floori(placement.origin.z / 20.0))
	# Painted props in the same area share a surface and carry their tint per instance.
	var id := "%s/%s%s%s%s%s%s" % [root.get_instance_id(), kind, color.to_html() if glow else "", glow, finish, cell, casts_shadow]
	if not _batches.has(id):
		var material := _material(color if glow else Color.WHITE, glow, finish)
		if not glow:
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = true
		_batches[id] = {
			"kind": kind, "material": material, "transforms": [], "tints": [],
			"glow": glow, "shadows": casts_shadow, "parent": root,
		}
	_batches[id].transforms.append(placement)
	_batches[id].tints.append(color)

func _flush_batches() -> void:
	for batch: Dictionary in _batches.values():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _mesh(batch.kind)
		multimesh.use_colors = not batch.glow
		multimesh.instance_count = batch.transforms.size()
		for i in multimesh.instance_count:
			multimesh.set_instance_transform(i, batch.transforms[i])
			if multimesh.use_colors:
				multimesh.set_instance_color(i, batch.tints[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = batch.material
		if not batch.shadows:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.parent.add_child(instance)
	_batches.clear()
