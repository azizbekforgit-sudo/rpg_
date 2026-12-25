class_name NpcZones
## Перенос shared/Npc/NpcZones.luau. На входе метры, внутри studs, как в данных.

const DAY := 2400.0
const START := 9.0
const AREAS := [["gov", -3048, 1212, 260], ["post", -199, 290, 150], ["gov", 0, 2, 260], ["market", 260, -505, 260], ["market", 2464, 4723, 260],
	["market", 2439, 4523, 260], ["sport", 1370, 3753, 250], ["culture", 1969, 3508, 220], ["culture", 761, 1922, 220], ["school", 1118, 1678, 180],
	["shop", 323, 1214, 180], ["shop", -252, -1631, 180],
	# новые места: базар, вход в парк, театр, стадион, университет
	["market", 1919, -1145, 260], ["culture", -109, -407, 220], ["culture", 3993, -1496, 180], ["sport", 827, 3067, 220], ["school", 3752, 2842, 180]]
## главные дороги из shared/RoadMap (проспект)
const AVENUE := [
	[Vector2(2418.4, 4986.2), Vector2(2197.5, 4822.7), Vector2(2060.1, 4629), Vector2(1967.2, 4438.5), Vector2(1141.9, 2303), Vector2(641.6, 983.6), Vector2(128.7, -330.5)],
	[Vector2(2319.9, 4980.6), Vector2(2168.1, 4864.6), Vector2(2009.1, 4640.9), Vector2(1919.4, 4453.5), Vector2(1699.4, 3853.4), Vector2(42.4, -432.7)],
]
## веса ролей: утро 06–09, день 09–18, вечер 18–22, ночь 22–06
const BASE := {janitor = [8, 2, 1, 0], athlete = [8, 2, 4, 0], official = [8, 4, 2, 0], builder = [4, 4, 1, 0], seller = [3, 3, 1, 0],
	buyer = [3, 8, 6, 1], student = [3, 6, 6, 1], tourist = [0, 3, 2, 0], pensioner = [2, 3, 6, 0], musician = [0, 1, 4, 0],
	postman = [2, 2, 0, 0], taxi = [2, 2, 3, 5], guard = [1, 1, 1, 5], police = [1, 1, 1, 4]}
const BOOST := {
	market = {seller = 5, buyer = 3, taxi = 2}, gov = {official = 4, police = 3, guard = 3, tourist = 2, janitor = 2},
	shop = {buyer = 4, guard = 2, seller = 2}, culture = {musician = 6, tourist = 4, student = 2}, sport = {athlete = 6},
	school = {student = 5, musician = 2}, post = {postman = 8}, avenue = {police = 2, janitor = 2}, yard = {pensioner = 3, builder = 2},
	hospital = {pensioner = 3, buyer = 2}, dacha = {pensioner = 5, builder = 3, seller = 2},
}
const DENSITY := [0.6, 1.0, 0.9, 0.3]

static var _near: Array = [] ## зоны новых районов [зона, x, z, радиус] в метрах
static var _read := false


static func district_zones() -> Array:
	if not _read:
		_read = true
		var path := "res://assets/data/district_life.json"
		if FileAccess.file_exists(path):
			_near = JSON.parse_string(FileAccess.get_file_as_string(path)).get("zones", [])
	return _near


static func period(hour: float) -> int:
	if hour >= 6 and hour < 9:
		return 0
	if hour >= 9 and hour < 18:
		return 1
	if hour >= 18 and hour < 22:
		return 2
	return 3


static func hour_at(seconds: float) -> float:
	return fposmod(START + seconds / DAY * 24.0, 24.0)


static func zone_at(at: Vector3) -> String:
	var p := Vector2(at.x, at.z) / U.STUD
	for a: Array in AREAS:
		if p.distance_squared_to(Vector2(a[1], a[2])) <= a[3] * a[3]:
			return a[0]
	for a: Array in district_zones():
		if Vector2(at.x, at.z).distance_squared_to(Vector2(a[1], a[2])) <= a[3] * a[3]:
			return a[0]
	for line: Array in AVENUE:
		for i in range(1, line.size()):
			if Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i]).distance_to(p) < 140:
				return "avenue"
	return "yard"


## доля людей на улице по часам: днём все, ночью треть
static func crowd(hour: float) -> float:
	return DENSITY[period(hour)]


static func weight(role: String, zone: String, hour: float) -> float:
	if role == "medic" and zone == "hospital":
		return 4.0 # врачи у больничных корпусов
	if not BASE.has(role):
		return 0.0 # медиков, пожарных и преступников выпускают службы
	return BASE[role][period(hour)] * BOOST.get(zone, {}).get(role, 1)


## id модели из каталога; 0: некого
static func pick_model(at: Vector3, hour: float) -> int:
	PersonMesh.data(1)
	var zone := zone_at(at)
	var by_role := {} # сначала роль по весу, потом модель этой роли
	for id in range(1, PersonMesh.people.size() + 1):
		var role: String = PersonMesh.people[str(id)].role
		if not by_role.has(role):
			by_role[role] = []
		by_role[role].append(id)
	var names := by_role.keys()
	names.sort()
	var total := 0.0
	for role: String in names:
		total += weight(role, zone, hour)
	if total <= 0:
		return 0
	var x := randf() * total
	for role: String in names:
		var w := weight(role, zone, hour)
		if w <= 0:
			continue
		x -= w
		if x <= 0:
			return by_role[role].pick_random()
	return 0
