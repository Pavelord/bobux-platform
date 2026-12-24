extends RefCounted

const ID := "winterfest_2026"
const TITLE := "Bobux Winterfest 2026"
const CONNECTION_TEXT := "Подключение к Бобукс…"
const ASSETS := "res://assets/events/winterfest"
const APP_ICON := ASSETS + "/app-icon.png"
const PLAZA_CENTER := Vector3(0, 0, 2)
const PLAZA_RADIUS := 15.65
const TREE_PLINTH_TOP := 0.65
const TREE_PLINTH_RADIUS := 6.84
const REWARD_OFFSETS := [
	Vector3(-3.4, TREE_PLINTH_TOP, 4.05),
	Vector3(0, TREE_PLINTH_TOP, 4.48),
	Vector3(3.4, TREE_PLINTH_TOP, 4.05),
]
const CACHE_PINE := Vector3(-14.6, 0, -42.9)
const SPAWN := Vector3(0, 2.2, 23)
const FIRING_LINE := Vector3(48, 0.4, 27.1)
const START_AT := "2026-12-17T22:00:00"
const END_AT := "2027-01-10T22:00:00"
const GIFT_WINDOW := "1–7 января 2027"
const ICE_TOP := -1.72
const FLOOR_TOP := 0.49
const GIFT_SIZE := 1.16
const GIFT_SEAT_HEIGHT := 0.16
const TARGET_LAYER := 1 << 24
const OBBY_START := Vector3(27.43, 0, -4.65)
const OBBY_APPROACH_WIDTH := 7.0
const OBBY_SIGN_YAW := 1.27
const OBBY_APPROACH := [
	Vector3(12.2, 0, 8.55), Vector3(16.9, 0, 6.1),
	Vector3(21.5, 0, 2.68), Vector3(25.4, 0, -1.4), OBBY_START,
]
const OBSTACLES := [
	Vector3(27.43, 0.8, -9), Vector3(32.5, 2, -12), Vector3(37, 3.1, -16),
	Vector3(37.35, 4.6, -21), Vector3(43.52, 6, -22), Vector3(48.45, 7.3, -19),
	Vector3(53, 8.5, -18), Vector3(58, 9.5, -19), Vector3(63.5, 11, -22),
	Vector3(64.5, 12.3, -28), Vector3(61.5, 13.5, -33), Vector3(58.5, 15, -37.5),
	Vector3(53.5, 16.3, -40), Vector3(47.05, 17.5, -42),
]
const MOVING := {3: Vector2(1.15, 0), 6: Vector2(0, 1.3), 9: Vector2(1.25, 0)}
const CHECKPOINTS := [1, 5, 8, 12, 14]
const STANDS := {
	"obby": Vector3(22.9, 0, -6.5),
	"delivery": Vector3(14.6, 0, 13.8),
	"snowball": Vector3(38, 0, 23),
}
const HOUSES := [
	{"name": "Пряничный дом", "pos": Vector3(-19, 0, -14), "yaw": 0.15, "width": 16.4, "depth": 13.8, "height": 8.2, "door": 5.5, "pitch": 0.47, "wall": "985041", "roof": "633a4e"},
	{"name": "Дом у камина", "pos": Vector3(1, 0, -21.3), "yaw": 0.03, "width": 17.2, "depth": 14.2, "height": 8.6, "door": 5.8, "pitch": 0.55, "wall": "98624a", "roof": "50465d"},
	{"name": "Почтовый дом", "pos": Vector3(22, 0, -23.5), "yaw": -0.25, "width": 15.0, "depth": 12.0, "height": 9.0, "door": 5.5, "pitch": 0.55, "wall": "4a696d", "roof": "444462"},
	{"name": "Дом часовщика", "pos": Vector3(-19.5, 0, 19.8), "yaw": 2.02, "width": 14.5, "depth": 14.0, "height": 8.8, "door": 5.4, "pitch": 0.57, "wall": "596586", "roof": "353f5c"},
	{"name": "Мятный дом", "pos": Vector3(18.8, 0, 26.8), "yaw": -2.2, "width": 15.0, "depth": 13.5, "height": 7.9, "door": 5.4, "pitch": 0.43, "wall": "386d68", "roof": "343e55"},
	{"name": "Тихая сторожка", "pos": Vector3(-33.4, 0, -35), "yaw": 0.52, "width": 13.4, "depth": 12.6, "height": 7.7, "door": 5.2, "pitch": 0.51, "wall": "754c49", "roof": "433c55"},
]

# Positions mark the surface under each cache. House entries use building coordinates.
# Keep these IDs stable when moving a gift or changing its model.
const GIFTS := {
	"tree": PLAZA_CENTER + Vector3(-4.64, TREE_PLINTH_TOP, 1.65),
	"ginger_roof": Vector3.ZERO,
	"hearth": Vector3(4.55, FLOOR_TOP, -5.16),
	"post": Vector3(-3.65, FLOOR_TOP, -4.2),
	"clock": Vector3(-3.63, FLOOR_TOP, -5.15),
	"mint_roof": Vector3.ZERO,
	"watch": Vector3(-3.60, FLOOR_TOP, -4.51),
	"bridge": Vector3(-47.025, ICE_TOP, 17),
	"lake": Vector3(-54.65, ICE_TOP, 31.35),
	"pines": CACHE_PINE + Vector3.FORWARD * 3.26,
	"cove": Vector3(7.5, 0, 49.0),
	"summit": OBSTACLES[13] + Vector3.BACK * 0.89,
}
const HOUSE_GIFTS := {"ginger_roof": 0, "hearth": 1, "post": 2, "clock": 3, "mint_roof": 4, "watch": 5}
const ROOF_SIDES := {0: -1.0, 4: 1.0}

static func preview() -> bool:
	return false

static func active(now: float = Time.get_unix_time_from_system()) -> bool:
	return now >= _event_time("START", START_AT) and now < _event_time("END", END_AT)

static func _event_time(_key: String, fallback: String) -> float:
	return Time.get_unix_time_from_datetime_string(fallback)

static func door(index: int) -> Vector3:
	var house: Dictionary = HOUSES[index]
	return house_point(index, Vector3(0, 0.7, float(house.depth) * 0.5 + 1.9))

static func house_point(index: int, offset: Vector3) -> Vector3:
	var house: Dictionary = HOUSES[index]
	return house.pos + offset.rotated(Vector3.UP, house.yaw)

static func street_lamps() -> Array[Vector3]:
	var sites: Array[Vector3] = [
		house_point(3, Vector3(4.85, 0, 9.12)), Vector3(13.65, 0, -6.85),
		house_point(0, Vector3(5.9, 0, 9.3)), house_point(4, Vector3(4.75, 0, 9.45)),
		Vector3(-13, 0, 27), Vector3(-26, 0, 9), house_point(0, Vector3(-5.5, 0, -9.2)),
		Vector3(34.05, 0, -3.25), Vector3(5.7, 0, 34), Vector3(-28.4, 0, 21.65),
		Vector3(-66.2, 0, 14.2), Vector3(38, 0, 31.3), Vector3(58, 0, 30.2),
	]
	return sites

static func obby_approach_distance(point: Vector3) -> float:
	var flat := Vector2(point.x, point.z)
	var distance := INF
	for index in range(1, OBBY_APPROACH.size()):
		var a: Vector3 = OBBY_APPROACH[index - 1]
		var b: Vector3 = OBBY_APPROACH[index]
		var nearest := Geometry2D.get_closest_point_to_segment(flat, Vector2(a.x, a.z), Vector2(b.x, b.z))
		distance = minf(distance, flat.distance_to(nearest))
	return distance

static func roof_landing(index: int) -> Vector3:
	var house: Dictionary = HOUSES[index]
	return Vector3(ROOF_SIDES[index] * (house.width * 0.5 + 1.05), house.height + 1.42, house.depth * 0.5 - 10.75)

static func gift_ground(id: String) -> Vector3:
	var spot: Vector3 = GIFTS[id]
	if HOUSE_GIFTS.has(id):
		var index: int = HOUSE_GIFTS[id]
		if ROOF_SIDES.has(index):
			spot += roof_landing(index)
		return house_point(index, spot)
	return spot

static func gift_base(id: String) -> Vector3:
	return gift_ground(id) + Vector3.UP * GIFT_SEAT_HEIGHT

static func gift_center(id: String) -> Vector3:
	return gift_base(id) + Vector3.UP * (GIFT_SIZE * 0.55)

static func gift_yaw(id: String) -> float:
	return float(HOUSES[HOUSE_GIFTS[id]].yaw) if HOUSE_GIFTS.has(id) else 0.0

static func obstacle(index: int, seconds: float) -> Vector3:
	var base: Vector3 = OBSTACLES[index]
	var axis: Vector2 = MOVING.get(index, Vector2.ZERO)
	var shift := sin(seconds * 1.8 + float(index) * 0.73)
	return base + Vector3(axis.x, 0, axis.y) * shift

static func pad_size(index: int) -> Vector3:
	if index == 0:
		return Vector3(5.6, 0.72, 4.45)
	if index == OBSTACLES.size() - 1:
		return Vector3(8.2, 0.72, 6.2)
	return Vector3(5.3, 0.72, 4.45) if index + 1 in CHECKPOINTS else Vector3(4.25, 0.72, 3.8)

static func target(index: int) -> Vector3:
	var column := (index - 1) % 5
	var row := floori((index - 1) / 5.0)
	return Vector3(42 + column * 3.05, 2.2 + row * 2.6 + (column % 2) * 0.52, 35.5 + 0.48 * abs(column - 2) + row * 1.6)
