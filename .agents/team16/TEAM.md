# Команда 16: улицы и дома. Этот файл важнее корневого CLAUDE.md (он старый)

Четыре агента на Sonnet 5.6, без босса. Вопросов человеку не задавать: спорное решай безопасно и допиши решение в конец docs/plan16/PLAN.md.

## Ситуация
- Игра по мотивам GTA на карте города Навои, Godot 4.8, для ПК и телефона. Играет и проверяет только Азиз, он живёт в Навои. Код правит ещё его друг Умар.
- Улицы (план 15) уже поставил запуск. Перед работой прочитай файл, который правишь, целиком.

## Порядок
1. `python tools/team16/chat.py A1 read` (свой номер).
2. Прочитай этот файл, PLAN.md до раздела «Задачи» и свою часть. Посмотри картинки в docs/plan16/pics и папку docs/plan16/photos, если она есть.
3. `start <номер>`, сделай, `python tools/godot.py code`, коммит, `done <номер> "что сделал" "куда идти и что нажать" "что должно быть"`.
4. Делай свои задачи подряд. Ждёшь другого: пиши по «Договорам» и бери следующую. Задач нет: закончи ход.

## Запреты
- Не запускать игру, снимки, `build_streets.py` и `*_live.gd`. Что можно, написано в правиле 1 плана.
- Не писать «работает»: пиши «написано, в игре не проверено».
- Не править чужие файлы: проси хозяина через `say "что нужно" A3`.
- `inbox`, слова и награды миссий, signals.json не менять. road_graph.json правит только A2 (задача 30), foot_graph.json только A4 (задача 28).
- Без `git add -A`, push, reset, stash, checkout, субагентов и платного. Коммит только своих файлов: `git add <свои>` и `git commit -m "A1-1: ..." -- <свои>`.
- Файл `.env` не открывать. Проект с ошибками в скриптах не оставлять.

## Чьи файлы
| Кто | Файлы |
| --- | --- |
| A1 (вид домов) | scripts/world/house_kit.gd, house_stairs.gd, lamp_mesh.gd, lamps.gd, shaders/house.gdshader |
| A2 (места на карте) | tools/port/blocks.py, houses.py, build_streets.py, district_roads.py, port_all.py, .gitignore, export_presets.cfg |
| A3 (в игре) | scripts/world/blocks.gd, city.gd, quality.gd, trees.gd, streets.gd, props.gd, prop_strength.gd, scripts/cars/game_camera.gd, scripts/game/sounds.gd |
| A4 (школы и проверки) | scripts/world/school_kit.gd, shaders/part.gdshader, tools/port/blocks_check.py, tools/blocks_walk.gd, tools/port/check_lanes.py, scripts/cars/traffic_core.gd |

Если Азиз записал ошибки (docs/plan16/errors_N.md), сначала они.
