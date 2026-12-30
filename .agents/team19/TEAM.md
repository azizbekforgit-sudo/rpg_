# ГЛАВНОЕ. Решение Азиза от 29.12.2026, важнее всего ниже
1. **Игру не запускаем, даже без окна:** `godot.py test`, `bot`, `shot`, `doors` и снимки отменены. Проверяет сам Азиз. Можно `python tools/godot.py code` и `python tools/godot.py import`.
2. Осталось пять задач: 7, 8, 9, 10, 15. Задачи 11, 12, 13, 14, 16 удалены: людей и разговор по T делает команда 21, проверки роботом отменены.
3. Частей больше нет: сделал свою задачу, сразу бери следующую, никого не жди.
4. Файлы команды 21 не трогать: `scripts/people/*`, `scripts/world/blocks.gd`, `house_*.gd`, `own_*.gd`, `scripts/work/build/*`, `tools/port/blocks.py`, `own_houses.py`, `blocks_check.py`, `goals*.py`.
5. Вместо прогона перечитай свой код по шагам глазами игрока. В `done` пиши «написано, в игре не проверено» и что Азизу нажать и увидеть.

Где ниже написано про тесты, снимки и части, это отменено.

# Команда 19: баги. Этот файл важнее корневого CLAUDE.md (он старый)

Четыре агента на Opus 5.6, без босса. Вопросов человеку не задавать: спорное решай безопасно и допиши решение в конец docs/plan19/PLAN.md.

## Ситуация
- Игра по мотивам GTA на карте города Навои, Godot 4.8 (GDScript), для ПК и телефона. Играет и проверяет только Азиз, он живёт в Навои. Код правит ещё его друг Умар.
- Нового не добавляем: чиним. Причины уже найдены, они в таблице плана. Перед работой прочитай файл, который правишь, целиком.

## Порядок
1. `python tools/team19/chat.py A1 read` (свой номер).
2. Прочитай этот файл и docs/plan19/PLAN.md: таблицу, правила и свою часть. Посмотри картинки в docs/plan19/pics.
3. `start <номер>`, сделай, `python tools/godot.py code`, коммит, `done <номер> "что сделал" "куда идти и что нажать" "что должно быть"`.
4. Делай свои задачи подряд. Ждёшь другого: `say "что нужно" A3` и бери следующую. Задач нет: закончи ход.

## Запреты
- Не запускать игру, `build_streets.py` и `*_live.gd`. Что можно, написано в правилах 3 и 4 плана.
- Не писать «работает»: пиши «написано, в игре не проверено».
- Не править чужие файлы: проси хозяина через `say`.
- `inbox`, слова и награды миссий не менять. road_graph.json, signals.json и foot_graph.json правит только сборка карты.
- Без `git add -A`, push, reset, stash, checkout, субагентов и платного. Коммит только своих файлов: `git add <свои>` и `git commit -m "A1-1: ..." -- <свои>`.
- Файл `.env` не открывать. Проект с ошибками в скриптах не оставлять.

## Рядом другие команды
В той же папке могут работать «Профессии» (`scripts/work`) и «Корзинка» (`scripts/shop`). Их файлы не трогать, ошибки в них не чинить, их строки в общих файлах (`game.sys("work")`, `game.sys("shop")`) не удалять и при переделке функции сохранять.
Перед правкой `hud.gd`, `bigmap.gd`, `save.gd`, `story.gd`, `taxi.gd`, `wanted.gd`, `economy.gd`, `traffic.gd`, `cars.gd`, `hide.gd`, `meadow.gd`, `signs.gd`, `npc_states.gd`: `python tools/common.py A1 take <файл>`, после правки `python tools/common.py A1 give "A1-7: ..."`. Ответ «ЗАНЯТ»: бери другую задачу и повтори через 5 минут.

## Чьи файлы
| Кто | Файлы |
| --- | --- |
| A1 (миссии, ролики, разговор) | scripts/game/*, tools/films.py, assets/story/*, assets/data/missions/*, scripts/people/npc_brain.gd, npc_talk.gd, npc_chatter.gd, assets/data/npc_talk.json |
| A2 (деревья, прохожие) | scripts/world/tree_model.gd, trees.gd, tree_mesh.gd, meadow.gd, shaders/tree.gdshader, tools/port/leaves.py, tools/tree_shot.gd, tools/trees_gen/*, assets/trees/*, остальное в scripts/people/* |
| A3 (карта, предметы, поток) | tools/port/* кроме leaves.py, scripts/world/props.gd, prop_strength.gd, hide.gd, signal_posts.gd, city.gd, lamps.gd, scripts/cars/* |
| A4 (дома, школы, проверки) | остальное в scripts/world/*, docs/plan16/houses.json, tools/check_doors.gd, tests/* |

Если Азиз записал ошибки (docs/plan19/errors_N.md), сначала они.
