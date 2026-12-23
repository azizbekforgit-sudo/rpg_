# Перенос «Навои GTA» из Roblox в Godot: общий план

## 0. Что должен увидеть Азиз
Запускает игру. Меню, кнопка «Играть». Вечер, проспект Ислама Каримова, те же дома, что были в Roblox. Он стоит таксистом из кубиков, идёт, ноги шагают. Мимо едут машины с водителями, по тротуару идут 92 разных жителя и разговаривают. Нажал E: открыл дверь, сел, мотор завёлся, поехал, машина качается. Врезался: вмятина, столб упал. Подъехал к метке «1» у ЦУМа: профессор машет, видео, погоня, драка, полиция, награда 500 000 сум. **Всё, что было в Roblox, есть здесь.**

Референс вида: `docs/plan1/reference.jpg` (игра «Yettinchi yo'lovchi»). Берём оттуда: тёплый вечерний свет, чистый экран, цель сверху слева, золотая метка с метрами, золотой круг в месте цели, крупный спидометр, аккуратное меню. **Не берём** её город, людей и код: город и люди у нас свои.

## 1. Почему в прошлый раз вышло плохо
| Что увидел Азиз | Причина | Решение |
| --- | --- | --- |
| Стоит кубик, ничего не происходит | В старом промпте было «сделай этап 1 и жди». Агент сделал кусок карты и остановился | Останавливаться нельзя, конец только когда приняты все задачи (`finish` не даст раньше) |
| Карта не та | Взяли `assets/city/*.glb`. Это **облегчённая** карта: в ней нет тротуаров, разметки, фонарей, скамеек, фасадов | Настоящая карта в `tools/push/out/game_fix.rbxl`. Уже перенесена вся: 1 383 859 деталей из 1 383 859 |
| Людей нет | Их искали как готовые модели. А они лежат **числами** в `src/shared/Npc/Models` | Уже перенесены 92 из 92, `PersonMesh.build(id)` |
| Анимаций ноль | В Roblox это были не файлы, а **код**: `Pose.luau`, `Clips.luau`, `DriverPose`. FBX в `assets/fbx` игра не использовала | `Pose.gd` уже перенесён, остальное S3. FBX не трогать |
| Логики и миссий нет | Код Luau сам не запускается, его надо переписать файл за файлом | Раздел 4: у каждого старого файла есть хозяин и новое место |
| Агент писал «готово», а было пусто | Проверял только, что нет ошибок | Каждая задача сдаётся со снимком игры, на который посмотрели |

**Исключение из «всё как было»:** деревья, фонари и место ёлки. Их Азиз просил сделать лучше, а не скопировать: `S1_GREEN.md`.

## 2. Что уже готово и проверено (не переделывать)
| Файл | Что делает |
| --- | --- |
| `tools/port/port_all.py` | Уже отработал. Отчёт: `docs/port/PORT_REPORT.json` |
| `assets/map/` | Город кусками по 64 м. `extra.json`: 11 287 ламп и 470 вывесок |
| `scripts/world/city.gd` `City` | Грузит и выгружает куски вокруг `target`, столкновения рядом. Память около 215 МБ вместо 6–10 ГБ |
| `scripts/people/person_mesh.gd` `PersonMesh` | Житель из кубиков, один вызов отрисовки |
| `scripts/people/pose.gd` `Pose` | Все позы старого `Pose.luau` |
| `scripts/world/world_look.gd` | Вечерний свет |
| `scripts/core/game.gd` `Game` | Сборка систем. `scripts/core/units.gd` `U`: перевод единиц |
| `assets/cars/*.glb` | 14 машин + `gentra.fbx`, в моделях уже есть цвета |
| `assets/data/` | глава 1, дороги, тротуары, места, предметы, заведения |
| `assets/story/` | видео главы `.ogv` и голоса |

## 3. Единицы: здесь ошибаются чаще всего
- Старое в **studs**, новое в **метрах**: `м = studs × U.STUD` (1/3,571). Скорость и ускорение так же.
- Оси совпадают: X восток, Y вверх, Z юг. Лицо и перёд машины смотрят в **-Z**. Координаты только умножить.
- Гравитация `54,94 м/с²` (196,2 studs/с²). Настоящую 9,8 не ставить: сломаются прыжок и подвеска.
- `CFrame.Angles(x,y,z)` = `Basis.from_euler(Vector3(x,y,z), EULER_ORDER_XYZ)`. `LookVector` = `-basis.z`, `RightVector` = `basis.x`.
- Машина: модель в studs, масштаб узла `U.STUD × 1,08`.
- Человек: рост 6 studs = 1,68 м. Ходьба `WalkSpeed 16` = 4,48 м/с, прыжок 7,2 studs = 2,0 м.
- `Pose` принимает скорость в **studs/с**: метры раздели на `U.STUD`.
- Цилиндр Roblox лежит вдоль X. Старое `math.atan2(x, z)` проверяй на знак: поворот 0 смотрит в -Z.
- В старом коде сервер и клиент. Здесь один игрок: RemoteEvent это обычный вызов или сигнал, пакеты (`Packet`, `RoadGraphPacket`) не нужны, проверки от взлома не нужны. **Правила и числа нужны все.**
- `task.wait` → `await get_tree().create_timer(...)`, `Heartbeat` → `_physics_process`, `workspace:Raycast` → `PhysicsRayQueryParameters3D`, атрибут → переменная, Tween → `create_tween()`.

## 4. Кто что переносит (все старые файлы)
Пути от `navoi-gta/src/`. Хозяин отвечает за **каждую функцию** в своих файлах.

| Хозяин | Старые файлы | Новые файлы |
| --- | --- | --- |
| **S1** | `shared/World/PropIndex`, `server/World/*`, `server/Services/{RoomService,CityClock}`, `server/Rooms/*`, `shared/Rooms/{RoomLogic,RoomText,Staff}`, `client/Rooms/RoomLook`, `client/Quality`, `shared/Car/{PropKnock,PropStrength}` | `scripts/world/`, `shaders/`, `scripts/world/props.gd`, `rooms.gd`, `night.gd` |
| **S2** | `shared/Car/*` кроме `Prop*`, `car/client/*`, `car/server/*`, `client/{CarCamera,EnterClient,Traffic}`, `client/Crash/*`, `shared/{CarConfig,FleetConfig,FleetInfo,RoadGraph*,RoadMap}`, `server/Services/{CarSpawnService,FleetService,EnterMachine,EnterService,TrafficService,DamageService}`, `server/Story/CarBuild*` | `scripts/cars/` |
| **S3** | `shared/Npc/*`, `shared/Npc/Models/*`, `server/Npc/*`, `server/Services/{AvatarService,NpcModelService,NpcService,NpcBrain,StimulusBus,CrimeDirector,CombatService}`, `client/{NpcView,NpcTalk,DriverPose,Combat}`, `client/Fight/*`, `shared/Fight/*`, `shared/FleetPoses`, `server/Rooms/RoomPeople` | `scripts/people/` |
| **S4** | `shared/Story/*`, `server/Story/*` кроме `CarBuild*`, `server/Story/Stages/*`, `client/Story/*`, `client/{Hud,TouchControls,Bank,Shop}`, `shared/{TouchLayout,Courier,EconomyConfig,Config}`, `server/Services/{StoryService,EconomyService,BankService,ShopService,MissionService,WantedService,DispatchService,DataService,DataLogic,GameEvents}` | `scripts/game/` |
| **BOSS** | `server/Main`, `shared/Contracts` | `scripts/core/`, `scenes/`, `project.godot`, `docs/` |

`Hello.*` это пробные файлы, не нужны. Тесты: `tests/test_s<номер>_<что>.gd`.

## 5. Договоры между системами
Имена не менять. Берём так: `var cars := game.sys("cars")`, потом проверка на `null`. Позиции в метрах.
```gdscript
# city (готово)      target, jump(), ready_around, far/mid/near/solid
# props  S1   near(pos, r) -> Array[Dictionary]        # {id, kind, pos, yaw, trunk}
#             hit(car: RigidBody3D, velocity: Vector3, mass: float) -> float   # новая скорость м/с или -1: не снёс
# rooms  S1   at(pos) -> String   place(id) -> Dictionary   ask(pos) -> Dictionary  # {text, call} что можно нажать рядом
# night  S1   hour: float, signal hour_changed(h)
# player S3   CharacterBody3D. active: bool, hp: float, person: Skeleton3D
#             show_pose(name, opts), stop_pose(), teleport(pos, yaw), sit(car, seat), stand(pos), hurt(dmg, from), heal(n)
#             signal died, landed_hit(target)
# people S3   spawn(model_id, pos, opts) -> int   despawn(id)   get_npc(id)   near(pos, r)   move_to(id, points, speed)
#             face(id, pos)  play(id, anim)  say(id, reason, i)  hit(id, dmg, from)  set_state(id, state)  place(id, pos, yaw)
#             seat(car, seat, model_id) -> int   # человек внутри машины, unseat(npc_id, pos)
# combat S3   busy() -> bool    signal npc_down(id, by_player), player_down
# cars   S2   spawn(kind, pos, yaw, opts) -> Car    remove(car)   nearest(pos, r) -> Car    all: Array[Car]
#             Car: kind, driver ("" | "player" | npc id), speed (м/с), health 0..100, control(throttle, steer, handbrake), hits, repair(), door(side, open)
#             signal crashed(car, other, zone, dv)
# enter  S2   enter(car, seat), exit(), car_of_player() -> Car, locked: bool   # locked: во время видео из машины не выйти
# traffic S2  near(pos, r), promote(id) -> Car, dispatch(kind, target) -> int, get_car(id), remove(id), quiet(pos, r, sec), walk_allowed(phase) -> bool
# camera S2   mode, shake(k), look_at_point(pos, sec), take(node) / give_back()   # видео и меню забирают камеру
# economy S4  money: int, add(n, why), spend(n, why) -> bool, signal changed(n)
# wanted S4   stars: int, report(crime, pos), seen(pos), clear(), signal changed(n)
# hud    S4   goal(text), marker(pos | null), say(who, text, sec), prompt(text), title(text, sec), visible_all(on)
# story  S4   busy() -> bool     save S4  store(key, value), take(key, default)     sounds S4  play(name, pos, volume)
```
Подсказка «нажми E» одна на всех. Каждая система, где есть что нажать, имеет `ask(pos) -> Dictionary` `{dist, text, call}` или пустой словарь. `enter.gd` собирает их, берёт ближайший, показывает через `hud.prompt` и зовёт `call` по E.

Клавиши (BOSS заводит до начала): `move_forward/back/left/right`, `jump`, `sprint`, `interact` E, `passenger` F, `attack` левая, `block` правая, `dodge` Q, `talk` T, `shop` B, `bank` N, `hints` H, `handbrake` пробел, `boost` Q, `drift` Shift, `lights` L, `flip` R, `siren` K, `roof` T, `hop` J, `camera` V, `look_back` C, `pause` Esc, `skip` пробел. Геймпад по старому `docs/CONTROLS.md`.

## 6. Как доказать, что получилось как в Roblox
**Эталон из старого кода.** Старые чистые функции запускаются без Roblox:
```
node "C:\Users\ASUS\Desktop\navoi-gta\tools\team\luau.mjs" run <полный путь к .agents/team1/tmp/эталон.luau>
```
`print` там молчит, число выводится через `error(tostring(x))`. Для физики, драки, трафика, подвески, вмятин: 5–10 входов, числа из старого кода вписать в тест на GDScript (с переводом единиц). Примеры старых тестов: `navoi-gta/tools/test/unit/`.

**Полнота.** Первая задача каждого: `docs/port/S<номер>_LIST.md`, таблица «старая функция → новая функция → статус» по всем своим файлам. В конце пустых строк нет.

## 7. Порядок
| Шаг | Что | Ворота |
| --- | --- | --- |
| 0 | Списки функций, клавиши, настройки | BOSS принял задачи 1–6 и дал `open` |
| 1 | Ходить, сесть, поехать, город вокруг | Снимок: таксист идёт; он же за рулём |
| 2 | Жители, трафик, драка, аварии, экран | Снимок улицы с людьми и машинами |
| 3 | Глава 1 целиком, заведения, розыск, работы | Робот проходит все 15 этапов |
| 4 | Телефон, скорость, звук, сохранения | `--quality phone` укладывается в бюджет |
| 5 | BOSS проходит `docs/WALK.md` старой игры по шагам | По снимку на каждый шаг |

## 8. Бюджет
| | ПК | Телефон (`--quality phone`) |
| --- | --- | --- |
| Вызовы отрисовки | ≤ 2500 | ≤ 900 |
| Память игры | ≤ 700 МБ | ≤ 500 МБ |
| Жители на виду | 40 | 18 |
| Машины потока на виду | 30 | 12 |
| Шаг физики и логики | ≤ 6 мс | ≤ 6 мс на ПК |
Настоящий телефон никто из агентов не увидит: писать «на телефоне не проверено».
