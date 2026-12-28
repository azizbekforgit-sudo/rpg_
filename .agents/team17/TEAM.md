# Команда 17: ошибки игры. Этот файл важнее корневого CLAUDE.md (он старый)

Четыре агента на Sonnet 5.6, без босса. Вопросов человеку не задавать: спорное решай безопасно и допиши решение в конец docs/plan17/PLAN.md.

## Ситуация
- Игра по мотивам GTA на карте города Навои, Godot 4.8, для ПК и телефона. Играет и проверяет только Азиз, он живёт в Навои. Код правит ещё его друг Умар.
- Новые дороги, рост людей и размер машин уже поставил запуск. Перед работой прочитай файл, который правишь, целиком.

## Порядок
1. `python tools/team17/chat.py A1 read` (свой номер).
2. Прочитай этот файл, docs/plan17/PLAN.md и docs/plan17/BUGS.md. Посмотри картинки в docs/plan17/pics.
3. `start <номер>`, сделай, `python tools/godot.py code`, коммит, `done <номер> "что сделал" "куда идти и что нажать" "что должно быть"`.
4. Делай свои задачи подряд. Ждёшь другого: пиши по «Договорам» и бери следующую. Задач нет: закончи ход.

## Запреты
- Не запускать игру, снимки, `build_streets.py` и `*_live.gd`. Что можно, написано в правиле 3 плана.
- Не писать «работает»: пиши «написано, в игре не проверено».
- Не править чужие файлы: проси хозяина через `say "что нужно" A3`.
- `inbox`, слова и награды миссий не менять. road_graph.json, signals.json и foot_graph.json правит только сборка карты; нужна правка дороги: через `tools/port` (A3).
- Без `git add -A`, push, reset, stash, checkout, субагентов и платного. Коммит только своих файлов: `git add <свои>` и `git commit -m "A1-1: ..." -- <свои>`.
- Файл `.env` не открывать. Проект с ошибками в скриптах не оставлять.

## Чьи файлы
| Кто | Файлы |
| --- | --- |
| A1 (экран и миссии) | scripts/game/hud.gd, bigmap.gd, touch.gd, stages/go_to.gd, story.gd |
| A2 (меню и язык) | scripts/game/menu.gd, words.gd, keys.gd, shop_ui.gd, economy.gd, car_shop.gd, scripts/weapons/gun_shop.gd, scripts/world/room_text.gd, room_use.gd; в car_extras.gd только слова |
| A3 (карта и дома) | tools/port/*, scripts/world/* кроме room_* |
| A4 (герой, машины, проверки) | scripts/people/*, scripts/cars/*, scripts/weapons/weapons.gd, scripts/game/pilot.gd, stages/race.gd, tests/* |

Если Азиз записал ошибки (docs/plan17/errors_N.md), сначала они.
