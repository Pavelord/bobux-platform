extends RefCounted

const Classic := preload("res://maps/winterfest/layout.gd")
const ID := "winterfest_lost_star_2026"
const TITLE := "Bobux Winterfest 2026 — The Lost Star"
const COVER := "res://assets/events/winterfest/the-lost-star.jpg"
const SPAWN := Vector3(0, 0.09, 77.0)
const EXTENT := Vector2(264, 214)
const PLAZA := Vector3.ZERO
const STATION := Vector3(0, 0, 116)
const PASSENGER_TRACK_Z := 140.0
const SERVICE_TRACK_Z := 163.5
const SERVICE_TRACK_ENDS := Vector2(-165.0, 170.0)
const TRAIN_EXTREMA := Vector2(-113.0, 153.0)
const WAGON_SPACING := 17.4
const WAGON_COUNT := 3
const TRAIN_HALF := Vector3(8.5, 7.0, 3.2)
const LODGE := Vector3(112, 0, 61)
const FACTORY := Vector3(94, 0, -44)
const MOUNTAIN := Vector3(125, 0, -133)
const CAVE := Vector3(-93, 0, -100)
const ARENA := Vector3(-109, 0, -13)
const LAKE := Vector3(-147, 0, 62)
const STAR_BOTTOM := Vector3(0, 0, 17)
const STAR_TOP := Vector3(0, 33, 0)
# The outer tips and ornaments reach 10.65 studs. Keep the whole landing outside.
const TREE_ROUTE := [
	Vector3(5.79, 1.30, 11.97), Vector3(8.98, 2.82, 9.81), Vector3(11.41, 4.34, 6.84),
	Vector3(12.89, 5.86, 3.29), Vector3(13.29, 7.38, -0.53), Vector3(12.58, 8.90, -4.31),
	Vector3(10.82, 8.90, -7.73)
]
const BOB := Vector3(10, 0, 18)
const BOB_APPROACH := BOB + Vector3.BACK * 1.4
const LIFT := Vector3(133, 0, -84)
const RIDGE_LEDGE := Vector3(110.6, 25.16, -151.8)
const BELL_ORDER := [2, 1, 3]
const CLOCK_ORDER := [1, 3, 2]
const FACTORY_SWITCH := Vector3(100, 0, -49)
const SORT_PADS := [Vector3(88, 0, -39), Vector3(94, 0, -39), Vector3(100, 0, -39), Vector3(94, 0, -34)]
const SORT_NAMES := ["Коробка", "Лента", "Маршрут", "Отправка"]
const CLOCK_PADS := [Vector3(12.6, 0, 115), Vector3(9, 0, 115), Vector3(5.4, 0, 115)]
const MODES := {
	"sort": {"title": "Gift Rush", "point": Vector3(94, 0, -31), "seconds": 90, "goal": 8, "track": "lost_star_gift_rush.ogg", "rules": "Сверь заказ с тем, что выбрано. Меняй детали на трёх пультах, затем отправь посылку с зелёной площадки."},
	"sled": {"title": "Frozen Rush", "point": Vector3(123, 26, -159), "seconds": 120, "goal": 8, "track": "lost_star_frozen_rush.ogg", "rules": "Пройдите все ворота. A и D рулят, W ускоряет, S тормозит. На трамплинах держите курс."},
	"aim": {"title": "Snowball Showdown", "point": Vector3(-109, 0, -2), "seconds": 120, "goal": 10, "track": "snowball", "rules": "Попадите в 10 движущихся мишеней. Цельтесь мышью и бросайте левой кнопкой."},
	"climb": {"title": "Frost Obby", "point": Vector3(-93, 0, -83), "seconds": 180, "goal": 18, "track": "obby", "rules": "Перепрыгните 18 льдин. Бирюзовые движутся, сиреневые тают. Красный сигнал предупреждает об опасности. Флаги отмечают точки возврата."},
	"fish": {"title": "Ice Fishing", "point": Vector3(-134, 0, 51), "seconds": 90, "goal": 5, "track": "lost_star_ice_fishing.ogg", "rules": "Забрось удочку, подсеки при поклёвке и тяни, когда рыба в зелёной зоне. Поймай 5 рыб."},
	"post": {"title": "Santa’s Delivery", "point": Vector3(4, 0, 107), "seconds": 120, "goal": 5, "track": "delivery", "rules": "Доставьте 5 посылок по очереди. Золотой маяк показывает нужную дверь."},
}
const CABINS := [
	[Vector3(-33, 0, 82), -0.9, "Мастерская фонарей", "7b4861", "36395d", 19.0, 16.0, 11.0],
	[Vector3(28, 0, 58), -0.45, "Пекарня", "a06648", "664151", 18.0, 15.0, 10.0],
	[Vector3(56, 0, -0.5), -1.57, "Дом курьеров", "426775", "203d58", 20.0, 15.0, 12.0],
	[Vector3(37, 0, -51), 0.3, "Часовая мастерская", "625d87", "383250", 17.0, 14.0, 13.0],
	[Vector3(-26, 0, -54), 0.54, "Лесная почта", "47736c", "294c63", 19.0, 15.0, 10.0],
	[Vector3(-90, 0, 85), -0.12, "Стоянка рыбаков", "496660", "3f4a6a", 17.0, 14.0, 9.0],
	[Vector3(162, 0, 66), -1.45, "Имбирный домик", "a25d51", "794157", 18.0, 15.0, 10.0],
]
const SHOPS := [
	[Vector3(48, 0, 101), 2.81, "Книжная лавка", "465977", "554060", 13.8, 12.5, 10.2],
	[Vector3(-32, 0, 52), 1.63, "Мастерская игрушек", "84545c", "493b61", 13.8, 12.5, 10.7],
	[Vector3(83, 0, 101), 3.06, "Горячий шоколад", "a37550", "653b4c", 12.6, 11.7, 9.5],
	[Vector3(-121, 0, 21.5), 1.32, "Прокат коньков", "386d73", "3f4d78", 14.4, 11.8, 9.6],
	[Vector3(133, 0, 7), -0.45, "Дом стеклодува", "556ba1", "3e4f73", 15.5, 12.3, 11.3],
	[Vector3(9, 0, -56), 0.13, "Кондитерская", "a06543", "60394a", 15, 12.4, 10.1],
	[Vector3(-55, 0, -74), 0.84, "Дом лесника", "547260", "3a4d65", 15.8, 13.1, 10.2],
	[Vector3(-131, 0, 113), 1.6, "У причала", "52747b", "414761", 14.2, 12.3, 9.3],
]
const ROAD := [
	[Vector3(0, 0, 104), Vector3(0, 0, 26), 14.0],
	[Vector3(21, 0, 16), Vector3(56, 0, 36), 9.5],
	[Vector3(56, 0, 36), Vector3(54, 0, 69), 9.5],
	[Vector3(54, 0, 69), Vector3(56, 0, 85), 9.5],
	[Vector3(112, 0, 84), Vector3(112, 0, 72), 9.5],
	[Vector3(26, 0, -5), Vector3(55, 0, -21), 9.0],
	[Vector3(55, 0, -21), Vector3(79, 0, -22), 9.0],
	[Vector3(79, 0, -22), Vector3(94, 0, -24), 9.0],
	[Vector3(94, 0, -24), Vector3(94, 0, -27), 9.0],
	[Vector3(110, 0, -22), Vector3(132, 0, -42), 8.8],
	[Vector3(132, 0, -42), Vector3(137.5, 0, -60), 7.6],
	[Vector3(137.5, 0, -60), Vector3(133.7, 0, -83), 7.6],
	[Vector3(-21, 0, -17), Vector3(-49, 0, -31), 9.4],
	[Vector3(-49, 0, -31), Vector3(-72, 0, -52), 9.4],
	[Vector3(-72, 0, -52), Vector3(-82, 0, -73), 9.4],
	[Vector3(-82, 0, -73), Vector3(-93, 0, -79), 11.0],
	[Vector3(-93, 0, -79), Vector3(-93, 0, -87), 11.0],
	[Vector3(-27, 0, 2), Vector3(-52, 0, 7), 8.6],
	[Vector3(-52, 0, 7), Vector3(-109, 0, 9), 9.8],
	[Vector3(-21, 0, 18), Vector3(-46, 0, 23), 9.6],
	[Vector3(-46, 0, 23), Vector3(-63, 0, 45), 9.6],
	[Vector3(-63, 0, 45), Vector3(-67, 0, 63), 8.6],
	[Vector3(-63, 0, 45), Vector3(-110, 0, 42), 8.6],
	[Vector3(-6, 0, 101), Vector3(-37, 0, 105), 7.5],
	[Vector3(-37, 0, 105), Vector3(-66, 0, 104), 7.5],
	[Vector3(-66, 0, 104), Vector3(-70, 0, 83), 7.5],
	[Vector3(-70, 0, 83), Vector3(-67, 0, 63), 7.5],
	[Vector3(-67, 0, 63), Vector3(-111, 0, 63), 8.6],
	[Vector3(-110, 0, 42), Vector3(-122, 0, 46), 7.6],
	[Vector3(-66, 0, 104), Vector3(-105, 0, 109), 8.0],
	[Vector3(-105, 0, 109), Vector3(-118, 0, 113), 7.5],
	[Vector3(5, 0, 89), Vector3(49, 0, 85), 8.2],
	[Vector3(49, 0, 85), Vector3(112, 0, 84), 10.2],
	[Vector3(112, 0, 84), Vector3(143, 0, 79), 9.4],
	[Vector3(143, 0, 79), Vector3(146, 0, 65), 8.6],
	[Vector3(56, 0, 36), Vector3(70, 0, 53), 9.0],
	[Vector3(70, 0, 53), Vector3(97, 0, 53), 8.6],
	[Vector3(97, 0, 53), Vector3(97, 0, 19), 8.6],
	[Vector3(97, 0, 19), Vector3(94, 0, -24), 9.5],
	[Vector3(97, 0, 19), Vector3(127, 0, 19), 8.4],
	[Vector3(0, 0, -26), Vector3(-6, 0, -40), 10.2],
	[Vector3(-6, 0, -40), Vector3(-9, 0, -71), 9.6],
	[Vector3(-9, 0, -71), Vector3(-30, 0, -87), 9.6],
]
const SLED_PATH := [
	Vector3(123, 26, -157), Vector3(121, 23, -144), Vector3(112, 19, -132),
	Vector3(104, 16, -118), Vector3(105, 12, -105), Vector3(117, 9, -94),
	Vector3(122, 6, -83), Vector3(124, 2.3, -69), Vector3(127, 0.14, -57),
]
const SLED_GATE := [-2.4, 2.7, 0.0, -2.2, 2.3, 0.0, -2.7, 1.6]
const SLED_FINISH := Vector3(127.8, 0.09, -48.8)
const OBBY := [
	Vector3(-93, 1.15, -89), Vector3(-97.9, 2.3, -94.1), Vector3(-103.4, 3.2, -98.4),
	Vector3(-109.7, 4.35, -101.5), Vector3(-114.0, 5.4, -107), Vector3(-109.5, 6.8, -112.6),
	Vector3(-103.8, 7.7, -116.7), Vector3(-97.05, 8.2, -116.1), Vector3(-91.15, 9.5, -120.5),
	Vector3(-87.9, 10.85, -125.25), Vector3(-92.4, 11.55, -130.65), Vector3(-99.5, 12.7, -131.9),
	Vector3(-106.2, 13.6, -133.6), Vector3(-111.1, 15.0, -138.6), Vector3(-105.6, 16.15, -144.3),
	Vector3(-98.75, 17.0, -143.8), Vector3(-92.6, 18.3, -147.2), Vector3(-85.9, 19.3, -145.8),
]
const CHECKS := [1, 5, 9, 13, 16, 18]
const MOVING := {2: Vector2(1.45, 1.2), 6: Vector2(1.6, 0.0), 10: Vector2(0, 1.8), 14: Vector2(1.0, 1.36)}
const FADING := [3, 7, 11, 16]
const ICICLES := [1, 9, 13]
const FISH_SPOT := Vector3(-137, 0, 52)
const FIRING := Vector3(-109, 0, -8)
const LOFT := Vector3(103, 6.5, -52)
const STORE_ROOM := Vector3(106, 0, -61)
const SECRET_GAP := Vector3(-114.8, 0, -124)
const DAILY_POSITIONS := [
	Vector3(-8.3, 0, 7.2), Vector3(-8.3, 0, 4.8), Vector3(-8.3, 0, 2.4), Vector3(-8.3, 0, 0), Vector3(-8.3, 0, -2.4), Vector3(-8.3, 0, -4.8), Vector3(-8.3, 0, -7.2),
	Vector3(8.3, 0, -7.2), Vector3(8.3, 0, -4.8), Vector3(8.3, 0, -2.4), Vector3(8.3, 0, 0), Vector3(8.3, 0, 2.4), Vector3(8.3, 0, 4.8), Vector3(8.3, 0, 7.2),
]
const DAILY_CURRENCY := {2: 100, 6: 150, 10: 200}
const GIFTS := {
	"station_clock": ["Медный час", "За пультами вокзальных часов", Vector3(13, 0, 120)],
	"market_roof": ["Балкон ярмарки", "Поднимись по настилу с золотыми перилами рядом с лавками", Vector3(-18.5, 5.4, 27.5)],
	"under_bridge": ["Под настилом", "Встань на лёд под мостом", Vector3(-131, 0, 63)],
	"lodge_fire": ["У камина", "За стопкой поленьев в домике", Vector3(116.4, 0, 53.6)],
	"frozen_falls": ["Тихий водопад", "Пройди сбоку за занавес изо льда", Vector3(-109.3, 0, -138)],
	"fir_branches": ["Огни на ветвях", "Поднимись по голубым ступеням вокруг ёлки", TREE_ROUTE[6]],
	"factory_balcony": ["Синий балкон", "Поднимись над конвейером", LOFT],
	"snowman": ["Следы Bob", "У Bob есть тайник за спиной", Vector3(11.5, 0, 15.0)],
	"rail_car": ["Вагон № 2026", "Задняя дверь пассажирского вагона открыта", Vector3(-18, 1.53, 140)],
	"lift_stairs": ["Ступенька", "У основания настила подъёмника со стороны тропы", Vector3(133.0, 0, -93.0)],
	"ridge_lamp": ["Одинокий фонарь", "Пройди по настилу влево от старта саней", RIDGE_LEDGE],
	"big_pine": ["Под хвоей", "Обойди большую ель на тропе к пещере", Vector3(-55, 0, -51)],
	"igloo": ["Маленькое иглу", "Вход на островке рядом с прорубью", Vector3(-162, 0, 51)],
	"market_stall": ["Праздничный огонёк", "За красным прилавком фонарей", Vector3(-17, 0, 4.2)],
	"lift_tunnel": ["Сервисный тоннель", "Сбоку от основания зимней станции", Vector3(146, 0, -112)],
	"lookout": ["Над городом", "В конце верхней галереи горы", Vector3(137, 26, -164)],
	"warehouse": ["Запасная лента", "За стопкой ящиков на фабрике", Vector3(79.4, 0, -52.8)],
	"ice_statue": ["Стеклянное сердце", "У ледяной скульптуры у арены", Vector3(-91, 0, -15)],
	"island": ["Тихий остров", "За фонарём между двумя льдинами", Vector3(-167, 0, 79)],
	"forest": ["Конец тропы", "Лесная тропа идёт мимо синего домика", Vector3(-67, 0, -64)],
}
const SECRETS := {
	"bells": ["Три колокола", "На ярмарке отбей порядок, указанный на табличке", Vector3(18, 0, 2)],
	"switch": ["За конвейером", "Нажми установленный около ленты рычаг", STORE_ROOM],
	"crystal": ["Песня кристалла", "Коснись фиолетового кристалла в боковом проходе", SECRET_GAP],
	"clock": ["Полночь", "Прочти порядок цифр на вывеске вокзала", Vector3(8, 0, 116)],
}

static func is_winterfest(map_id: String) -> bool:
	return map_id == ID

static func service_train_x(seconds: float) -> float:
	var progress := 0.5 - 0.5 * cos(seconds * TAU / 102.0 + 1.2)
	return lerpf(TRAIN_EXTREMA.x, TRAIN_EXTREMA.y, progress)

static func in_rail_yard(point: Vector3, radius: float) -> bool:
	var in_service := point.x > SERVICE_TRACK_ENDS.x - radius - 2.0 and point.x < SERVICE_TRACK_ENDS.y + radius + 2.0
	in_service = in_service and absf(point.z - SERVICE_TRACK_Z) < 9.3 + radius
	var in_platform := point.x > -60.0 - radius and point.x < 72.0 + radius and absf(point.z - PASSENGER_TRACK_Z) < 10.0 + radius
	return in_service or in_platform

static func door(index: int) -> Vector3:
	var cabin: Array = CABINS[index]
	return cabin[0] + Vector3(0, 0, float(cabin[6]) * 0.5 + 2.1).rotated(Vector3.UP, cabin[1])

static func sled_side(index: int, path: Array = SLED_PATH) -> Vector3:
	var before: Vector3 = path[maxi(index - 1, 0)]
	var after: Vector3 = path[mini(index + 1, path.size() - 1)]
	return (after - before).cross(Vector3.UP).normalized()

static func sled_point(section: int, fraction: float, offset: float, path: Array = SLED_PATH) -> Vector3:
	var start: Vector3 = path[section]
	var end: Vector3 = path[section + 1]
	return start.lerp(end, fraction) + sled_side(section, path).lerp(sled_side(section + 1, path), fraction) * offset

static func daily_point(day: int) -> Vector3:
	return LODGE + Vector3(DAILY_POSITIONS[day - 1])

static func pad_size(index: int) -> Vector3:
	if index + 1 in CHECKS: return Vector3(5.45, 0.70, 5.0)
	return Vector3(3.0 if index % 3 == 1 else 3.65, 0.66, 3.25)

static func pad_position(index: int, seconds: float) -> Vector3:
	var top: Vector3 = OBBY[index]
	if MOVING.has(index):
		var wave: Vector2 = MOVING[index] * sin(seconds * 1.55 + index * 0.41)
		top += Vector3(wave.x, 0, wave.y)
	return top

static func pad_active(index: int, seconds: float) -> bool:
	return index not in FADING or fposmod(seconds + index * 0.23, 3.65) < 2.65

static func target_position(index: int, seconds: float) -> Vector3:
	return Vector3(-121.8 + index * 2.32 + sin(seconds * 1.5 + index) * 0.53,
		(2.7 if index % 2 == 0 else 5.5) + sin(seconds * 2.0 + index * 0.48) * 0.34, -27.0 - (index % 2) * 3.4)

static func daily_unlock_day(unix: float, preview: bool) -> int:
	if preview: return 14
	var opens := Classic._event_time("START", Classic.START_AT)
	return clampi(floori((unix - opens) / 86400) + 1, 0, 14)
