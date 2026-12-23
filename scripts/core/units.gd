class_name U
## Перевод единиц. В новой игре всё в метрах и секундах, старые числа в studs.
const STUD := 1.0 / 3.571            ## метров в одном studs
const GRAVITY := 196.2 * STUD        ## 54.9 м/с²: так было в Roblox, иначе прыжок и подвеска станут другими


## точка из старых данных (studs) → метры
static func p(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z) * STUD
