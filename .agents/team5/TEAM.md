# Команда 5: механика и логика
Имя A1, A2, A3 или A4? Этот файл важнее `CLAUDE.md` и старых планов. План со всеми числами: `docs/plan7/PLAN.md`. Босса нет, никто никого не проверяет. Азиза рядом нет, вопросов не задавать.

## Порядок
1. `python tools/team5/chat.py A1 read` → первая задача → `start` → написать код → дописать `docs/plan7/CHECK_A1.md` → коммит → `done` → `read` → следующая. Без остановок до конца своей части.
2. `read` перед каждой задачей: там просьбы от других.
3. Нужна правка в чужом файле: `say "файл, функция, что нужно" A3` и работай дальше по договору ниже. Просьбу к себе сделай до следующей задачи.
4. Задач нет: сделай просьбы к себе и закончи ход. Новую работу не придумывай.

## Игру не запускать
- Запрещено: игра, `test`, `shot`, робот, снимки, замеры, повторение ошибки в игре. Смотрит Азиз сам.
- Можно только `python tools/godot.py import`, один раз на задачу: он без окна и показывает опечатки. Ошибка в чужом файле: не твоя, иди дальше, хозяин как раз пишет.
- Вместо запуска один раз перечитай свой код: функции существуют, `null` проверен, единицы верные (studs или метры), все, кто звал старую функцию, найдены через grep.
- Тест можешь написать, но не запускай.
- Не пиши «работает». Пиши «код написан, в игре не проверено».

## Чьи файлы (остальные только читать)
| | Часть 1 | Часть 2 | Часть 3 | Часть 4 |
| --- | --- | --- | --- | --- |
| **A1** | `cars/car.gd`, `car_physics.gd`, `car_extras.gd`, `cars.gd`, `crash.gd`, `crash_rules.gd`; `game/pilot.gd`, `story_cars.gd`; `stages/chase.gd`, `escape.gd`, `race.gd` | те же и `world/props.gd`, `prop_strength.gd`, `objects.gd`, `trees.gd` | как в части 1 | как в части 1 и автосалон: `world/rooms.gd`, `room_logic.gd`, `room_use.gd` |
| **A2** | `core/state.gd`, `core/game.gd`; `game/menu.gd`, `shop_ui.gd`, `wanted.gd`; `stages/video.gd`, `choice.gd`, `scene.gd`; `cars/enter.gd`, `game_camera.gd`; `people/player.gd` | `cars/enter.gd`, `game_camera.gd`; `people/player.gd`, `combat.gd`, `combat_rules.gd`, `fight_model.gd`, `feel.gd`; `game/hud.gd`, `touch.gd`; `[input]` в `project.godot` | `game/story.gd`, `save.gd`, `hud.gd`, `guide.gd`, `words.gd`, `clock.gd`; `core/*` | `game/taxi.gd` (новый), `economy.gd`, `jobs.gd`, `save.gd`, `hud.gd`, `story.gd`; `core/*` |
| **A3** | `core/registry.gd`; `cars/traffic.gd`, `traffic_core.gd`, `road_graph.gd`; `game/drive_logic.gd`, `guide.gd`, `hud.gd`; `tools/port/*` | `cars/traffic*.gd`, `core/registry.gd`; `world/*` кроме файлов A1; `game/menu.gd`; `[rendering]` в `project.godot` | `stages/go_to.gd`, `drive_to.gd`, `video.gd`, `scene.gd`; `game/places.gd`; `assets/data/*`; `tools/plan4_*` | `stages/*` кроме `race.gd`; `assets/data/*`; `tools/plan4_*`; `game/bigmap.gd` (новый) |
| **A4** | `core/layers.gd`, `core/check.gd` (новые); `people/*` кроме `player.gd`; `world/*`; `stages/fight.gd`, `pickup.gd`, `police.gd`, `firefight.gd`; `game/crew*.gd` | `people/*` кроме файлов A2; `game/wanted.gd` | `people/*`; `game/crew*.gd`, `wanted.gd`, `sounds.gd`; `stages/police.gd`, `fight.gd`, `pickup.gd`; `assets/story/voice` | `people/*`; `game/crew*.gd`, `passengers.gd` (новый), `wanted.gd` |

Пути от `scripts/`. Файла нет ни у кого: хозяин тот, кому он нужен первым, предупреди остальных через `say`. Свои тесты лежат в `tests/`.

## Договоры между частями
Названия и типы не менять: другие уже пишут код под них. Нужна новая функция: добавь и сообщи.

**Состояние, A2.** `game.sys("state")`
- `hold(why: String, mode := "SHOW")`, `release(why: String)`: режимы `SHOW CHOICE MENU SHOP ARREST DEAD`; без причин режим `PLAY`.
- `mode() -> String`, `playing() -> bool`, сигнал `changed(mode)`.
- Только этот файл меняет `player.active`, `enter.locked`, `get_tree().paused`, `Input.mouse_mode`.

**Машина, A1.** `Car`
- `hit(change: Vector3, at: Vector3)`: изменение скорости в м/с и точка в мире. `place(xform: Transform3D)`, `launch(kmh: float)`, `halt()`, `assist(push: Vector3, yaw_rate: float)`.
- `health: float` 0–100, `toughness: float` (1.0 обычная), `hurt(amount: float)`, `repair()`.
- Сигналы `crashed(car, other, zone, dv)` как сейчас и `health_changed(car, health)`.

**Список машин, A3.** `game.sys("registry")`
- `all() -> Array`, `near(pos: Vector3, r: float) -> Array`. Запись: `{id, real: bool, car: Car, pos, vel, look, half: Vector3, driver: String, kind: String}`. Метры и м/с.
- `real = false`: копия потока. `make_real(id) -> Car`.

**Слои, A4.** `Layers`, числа битов
- `CITY = 1`, `FLYING = 2`, `PEOPLE = 4`, `CARS = 8`, `PROPS = 16`, `PLAYER = 32`.
- Камера и лучи колёс видят только `CITY`. Машина: `CITY | CARS | PROPS | FLYING`. Игрок: `CITY | CARS | PROPS | PEOPLE`.
- Раньше город и машины были на одном слое 1. Каждый ищет в своих файлах `collision_mask`, `collision_layer`, `create(` и переводит на `Layers`. `core/layers.gd` A4 создаёт самым первым действием, `core/state.gd` создаёт A2, `core/registry.gd` создаёт A3: сначала файл с функциями, потом начинка.
- Новые системы `state`, `registry`, `check` в `core/game.gd` вписывает A2 сразу же.

**Такси, часть 4.** A2 ведёт заказ и деньги, A4 человека. `game.sys("passengers")`: `call_at(pos, kind) -> int`, `board(id, car)`, `leave(id, pos)`, `say(id, reason)`, сигналы `seated(id)`, `left(id)`, `ran_away(id)`. A1: `Car.set_upgrade(name: String, level: int)`, имена `engine brakes tyres`.

## CHECK: по нему Азиз играет
```
## 11
Причина: ...
Сделал: ... Удалил: ...
Проверить: куда пойти, что нажать
Должно быть: ...
Числа для настройки: файл, константа
Не уверен: ...
```
Простыми словами, до 8 строк. Рядом допиши `docs/map/A1.md`: какие файлы, чем владеют, кого зовут.

## Коммит
`git add <свои файлы>` и `git commit -m "A1-11: хозяин машины" -- <свои файлы>`. Git занят: подожди и повтори. Без `git add -A`, `push`, `reset`, `stash`, `checkout`.

## Нельзя
Новая графика, районы, модели, оружие. Второй файл для того, что уже есть. Менять слова и награды в `story.lua`. Субагенты. Платное. Оставлять файл сломанным: правь за один раз.
Исправление не получается со второй попытки: верни как было новым коммитом, запиши причину в CHECK и бери следующую задачу.
