# S1: старые функции и куда они переносятся

Пути от `navoi-gta/src/`. Статус: **готово** (уже есть), **перенести N** (задача N), **не нужно** (почему).

## shared/World/PropIndex
| Старая | Новая | Статус |
| --- | --- | --- |
| key, add, CELL=32 | `props.gd` индекс по клеткам 32 м | перенести 13 |
| load | `props.gd load_index` (из `assets/data/prop_index.json`) | перенести 13 |
| preload, onServer, start | не нужно: один json читается разом, сервера нет | не нужно |
| near | `props.gd near(pos, r)` | перенести 13 |

## shared/Car/PropStrength
| Старая | Новая | Статус |
| --- | --- | --- |
| KMH, THIN_TRUNK, LOOSE, LOOSE_TIME, kinds | `prop_strength.gd` константы | перенести 13 |
| hold, energy, after, touches, owner | `prop_strength.gd` static func | перенести 13 |

## shared/Car/PropKnock
| Старая | Новая | Статус |
| --- | --- | --- |
| inCar | не нужно: берём только строки города, машин там нет | не нужно |
| partsOf | `City.take(pos, reach)` + `PropStrength.owner` | перенести 13 |
| tag, mark | `props.gd` пометка предмета (hold) | перенести 13 |
| save, put, restoreLater (90 с, 120 м) | `City.give_back`, таймер в `props.gd` | перенести 13 |
| tip, wobble | `props.gd` падение и качание | перенести 13 |
| apply (fly/fall/bend/tilt, лампа гаснет) | `props.gd` RigidBody3D по виду падения | перенести 13 |
| knock, try | `props.gd hit(car, velocity, mass)` | перенести 13 |
| predict | не нужно: клиент и сервер это один процесс | не нужно |

## server/World
| Старая | Новая | Статус |
| --- | --- | --- |
| PlaceData.list (14 мест) | `assets/data/places.json` | готово (p14 переставить: 9) |
| PropData1…9 | `assets/data/prop_index.json` | готово |

## server/Services/CityClock
| Старая | Новая | Статус |
| --- | --- | --- |
| start, Enabled, Step=2 (час = `NpcZones.hour`, сутки 40 мин) | `night.gd hour`, signal `hour_changed` | перенести 12 |

## server/Services/RoomService
| Старая | Новая | Статус |
| --- | --- | --- |
| at | `rooms.gd at(pos)` | перенести 14 |
| sibling | `game.sys(name)` с проверкой на null | перенести 14 |
| services: washNotice, wash, spend, heal, busy | `rooms.gd` вызовы cars / economy / player / combat | перенести 14 |
| positions, driving | `rooms.gd` игрок, жители, машина игрока | перенести 14 |
| furnish (NEAR/FAR) | `rooms.gd _furnish` | перенести 14 |
| tick (0,25 с, сон дальше SLEEP) | `rooms.gd _tick` | перенести 14 |
| build, start | `rooms.gd _ready` (по зданию за кадр) | перенести 14 |
| вызов people.tick | S3 (`RoomPeople`), даём `place(id)` | перенести 14 |

## server/Rooms/RoomBuilder
| Старая | Новая | Статус |
| --- | --- | --- |
| MATERIAL, FOG | `room_build.gd` константы | перенести 14 |
| child, colorOf, helperAt | помощники `room_build.gd` | перенести 14 |
| parts (150 за кадр, малое не твёрдое, окраска) | `room_build.gd parts` (MultiMesh по группам) | перенести 14 |
| build (коробка, вывески) | `room_build.gd shell` | перенести 14 |
| furnish (лампы, кнопки, стулья, брызги, снег) | `room_build.gd furnish` | перенести 14, снег площади 15 |
| showCars | `room_build.gd show_cars` (`assets/cars`) | перенести 14 |

## server/Rooms/RoomServer
| Старая | Новая | Статус |
| --- | --- | --- |
| say | `rooms.gd say` (Label3D над точкой) | перенести 14 |
| give | `rooms.gd _give` предмет в руку | перенести 14 |
| setOpen | `rooms.gd _set_open` | перенести 14 |
| attach / step (двери 9 studs, мойка, светофор мойки) | `rooms.gd _step` | перенести 14 |
| use.sit, toggle, toggle_on, say, tool, take, pay, laundry | `rooms.gd _use`, `ask(pos)` | перенести 14 |
| use.gift | то же | перенести 15 |

## server/Rooms/Data
| Старая | Новая | Статус |
| --- | --- | --- |
| Cafe, CarShowroom, CarWash, FoodShop, Laundry, Mansion, NewYearSquare | `assets/data/rooms/*.json` | готово |

## server/Rooms/RoomPeople
Хозяин S3 (00_MASTER, раздел 4).

## shared/Rooms/RoomLogic
| Старая | Новая | Статус |
| --- | --- | --- |
| HALF, INNER, SLEEP, FURNISH_*, LIGHTS*, GOODS, PRODUCT*, BASKET, WASH_* | `room_logic.gd` константы | перенести 14 |
| kind, gap, shell, take, pay, reach, wash, washStep, at | `room_logic.gd` static func | перенести 14 |
| choose, PEOPLE_* | `room_logic.gd choose` (зовёт S3) | перенести 14 |

## shared/Rooms/RoomText
| Старая | Новая | Статус |
| --- | --- | --- |
| RU, TITLE, HELLO, PALETTES, LOOK | `room_text.gd` константы | перенести 14 |
| say, sign, paint | `room_text.gd` static func | перенести 14 |

## shared/Rooms/Staff
| Старая | Новая | Статус |
| --- | --- | --- |
| таблица точек работников и гостей | `room_logic.gd STAFF` (читает S3) | перенести 14 |

## client/Rooms/RoomLook
| Старая | Новая | Статус |
| --- | --- | --- |
| add, step, RenderStepped (Spin, Slide, Hinge; дальше 220 studs не крутим) | `rooms.gd _process` | перенести 14 |

## client/Quality
| Старая | Новая | Статус |
| --- | --- | --- |
| LEVELS, budget (NpcShow, TrafficShow, AnimDist) | `quality.gd` уровни 1–3 | перенести 11 |
| limit, effects, shadow | `quality.gd` эффекты и тени | перенести 11 |
| propsFolder, decor | `quality.gd` частицы и декор | перенести 11 |
| apply, set | `quality.gd set_level` | перенести 11 |
| lamps (ближние 4/8/16, ночь >18 или <6,5) | `night.gd` пул ламп | перенести 12 |
| caption, кнопка «Качество», авто по fps (<28 вниз, >50 вверх раз в 60 с) | `quality.gd` | перенести 11 |

## Не из старого кода (новые задачи)
Деревья 7, фонари 8, ёлка перед хокимиятом 9, вывески и вид 10, скорость 11, вилла и площадь 15.
