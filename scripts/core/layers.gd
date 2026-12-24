class_name Layers
extends RefCounted
## Одна таблица столкновений (план 7, п. 4). Числа слоёв и масок берут отсюда, руками их нигде не пишут.
## слой: «кто я», маска: «во что я упираюсь».
##
##               | город | летящее | люди | машины | предметы | игрок
##   машина      |  да   |   да    |  нет*|   да   |    да    |  нет*
##   игрок       |  да   |   нет   |  да  |   да   |    да    |   -
##   летящее     |  да   |   да    |  нет |   да   |    да    |  нет
##   камера      |  да   |   нет   |  нет |   нет  |    нет   |  нет
##   лучи колёс  |  да   |   нет   |  нет |   нет  |    нет   |  нет
##   взгляд      |  да   |   нет   |  нет |   нет  |    нет   |  нет
## * удар машины по человеку считает отдельная логика, физика тут не помогает.

const CITY := 1 ## земля, дороги, дома, стены
const FLYING := 2 ## сбитое и летящее
const PEOPLE := 4 ## тела жителей
const CARS := 8 ## все настоящие машины
const PROPS := 16 ## стоящие предметы и деревья
const PLAYER := 32 ## герой

# готовые маски
const CAR_MASK := CITY | CARS | PROPS | FLYING
const PLAYER_MASK := CITY | CARS | PROPS | PEOPLE
const FLYING_MASK := CITY | CARS | PROPS | FLYING
const CAMERA_MASK := CITY
const WHEEL_MASK := CITY
const SIGHT_MASK := CITY ## кого и что видно
const SOLID_MASK := CITY | CARS | PROPS ## «здесь занято?»: поиск свободного места


## Упирается ли тело с маской mask в тело слоя layer
static func hits(mask: int, layer: int) -> bool:
	return mask & layer != 0
