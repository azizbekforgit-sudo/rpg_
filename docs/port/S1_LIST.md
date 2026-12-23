# S1: старые функции и куда они переносятся

Пути от `navoi-gta/src/`. Статус: **готово**, **не нужно** или **не перенесено** (почему).

## shared/World/PropIndex
| Старая | Новая | Статус |
| --- | --- | --- |
| key, add, CELL=32 | `props.gd _add`, CELL=32 studs | готово |
| load | `props.gd load_index` | готово |
| preload, onServer, start | не нужно: один json читается разом, сервера нет | не нужно |
| near | `props.gd near(pos, r)` | готово |

## shared/Car/PropStrength
| Старая | Новая | Статус |
| --- | --- | --- |
| KMH, THIN_TRUNK, LOOSE, LOOSE_TIME, kinds | `prop_strength.gd` константы | готово |
| hold, energy, after, touches, owner | `prop_strength.gd` static func | готово |

## shared/Car/PropKnock
| Старая | Новая | Статус |
| --- | --- | --- |
| inCar | не нужно: берём только строки города, машин там нет | не нужно |
| partsOf | `City.take` + `PropStrength.owner`; деревья и фонари `piece/set_hidden` | готово |
| tag, mark | не нужно: предмет убирает `hit` сам за 0,25 с до касания | не нужно |
| save, put, restoreLater (90 с, 120 м) | `City.give_back`, `props.gd _put_back` | готово |
| tip, wobble | `props.gd _process, _wobble` | готово |
| apply (fly/fall/bend/tilt, лампа гаснет) | `props.gd knock, _throw` | готово |
| knock, try | `props.gd hit` | готово |
| predict | не нужно: клиент и сервер это один процесс | не нужно |

## server/World
| Старая | Новая | Статус |
| --- | --- | --- |
| PlaceData.list (14 мест) | `assets/data/places.json`, p14 переставлена | готово |
| PropData1…9 | `assets/data/prop_index.json` | готово |

## server/Services/CityClock
| Старая | Новая | Статус |
| --- | --- | --- |
| start, Enabled, Step=2 (час = `NpcZones.hour`, сутки 40 мин) | `night.gd` (час = часы жителей) | готово |

## server/Services/RoomService
| Старая | Новая | Статус |
| --- | --- | --- |
| at | `rooms.gd at(pos)` | готово |
| sibling | `game.sys(name)` с проверкой | готово |
| services: washNotice, wash, spend, heal, busy | `room_use.gd _spend, _heal, _wash, _fighting` | готово |
| positions, driving | `room_use.gd _doors, _car` | готово |
| furnish (NEAR/FAR) | `rooms.gd _furnish` | готово |
| tick (0,25 с, сон дальше SLEEP) | `room_use.gd _process` | готово |
| build, start | `rooms.gd start` | готово |
| вызов people.tick | S3 сам читает `rooms.live` | готово |

## server/Rooms/RoomBuilder
| Старая | Новая | Статус |
| --- | --- | --- |
| MATERIAL, FOG | `room_build.gd MATERIAL`, `room_use.gd FOG` | готово |
| child, colorOf, helperAt | не нужно: помощники Instance, в Godot узлы создаются прямо | не нужно |
| parts (150 за кадр, малое не твёрдое, окраска) | `room_build.gd half` (половина здания за кадр) | готово |
| build (коробка, вывески) | `room_build.gd half(shell), _sign` | готово |
| furnish (лампы, кнопки, стулья, брызги, снег) | `rooms.gd _furnish`, `room_use.gd prompts, spray` | готово |
| showCars | `rooms.gd _show_cars` | готово |

## server/Rooms/RoomServer
| Старая | Новая | Статус |
| --- | --- | --- |
| say | `room_use.gd say` | готово |
| give | `room_use.gd _give` | готово |
| setOpen | `room_use.gd set_open` | готово |
| attach / step (двери 9 studs, мойка, светофор мойки) | `room_use.gd _doors, _stations, _light` | готово |
| use.sit, toggle, toggle_on, say, tool, take, pay, laundry | `room_use.gd ask, use` | готово |
| use.gift | `room_use.gd use` | готово |

## server/Rooms/Data
| Старая | Новая | Статус |
| --- | --- | --- |
| Cafe, CarShowroom, CarWash, FoodShop, Laundry, Mansion, NewYearSquare | `assets/data/rooms/*.json` | готово |

## server/Rooms/RoomPeople
Хозяин S3 (00_MASTER, раздел 4).

## shared/Rooms/RoomLogic
| Старая | Новая | Статус |
| --- | --- | --- |
| HALF, INNER, SLEEP, FURNISH_*, LIGHTS*, GOODS, PRODUCT*, BASKET, WASH_* | `room_logic.gd` константы | готово |
| kind, gap, shell, take, pay, reach, wash, washStep, at | `room_logic.gd` static func | готово |
| choose, PEOPLE_* | `room_logic.gd choose` | готово |

## shared/Rooms/RoomText
| Старая | Новая | Статус |
| --- | --- | --- |
| RU, TITLE, HELLO, PALETTES, LOOK | `room_text.gd` константы | готово |
| say, sign, paint | `room_text.gd say, sign_text, paint` | готово |

## shared/Rooms/Staff
| Старая | Новая | Статус |
| --- | --- | --- |
| таблица точек работников и гостей | S3: `scripts/people/room_people.gd STAFF` | готово |

## client/Rooms/RoomLook
| Старая | Новая | Статус |
| --- | --- | --- |
| add, step, RenderStepped (Spin, Slide, Hinge; дальше 220 studs не крутим) | `room_use.gd _move` | готово |

## client/Quality
| Старая | Новая | Статус |
| --- | --- | --- |
| LEVELS, budget (NpcShow, TrafficShow, AnimDist) | `quality.gd LEVELS, value` | готово |
| limit, effects, shadow | `quality.gd apply`: тени и свечение (Bloom); лучей солнца в Godot нет | готово |
| propsFolder, decor | `quality.gd decor_on`: частицы заведений; листвы и деталей Flag*/Fallen* в старой карте нет | готово |
| apply, set | `quality.gd apply, choose` | готово |
| lamps (ближние 4/8/16, ночь >18 или <6,5) | `night.gd _place` | готово |
| caption, кнопка «Качество», авто по fps (<28 вниз, >50 вверх раз в 60 с) | `quality.gd` (кнопка видна на паузе) | готово |

## Не из старого кода (новые задачи)
Деревья 7, фонари 8, ёлка перед хокимиятом 9, вывески и вид 10, скорость 11, вилла и площадь 15.
