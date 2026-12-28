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

## Чьи файлы
| Кто | Файлы |
| --- | --- |
| A1 (миссии, ролики, разговор) | scripts/game/*, tools/films.py, assets/story/*, assets/data/missions/*, scripts/people/npc_brain.gd, npc_talk.gd, npc_chatter.gd, assets/data/npc_talk.json |
| A2 (деревья, прохожие) | scripts/world/tree_model.gd, trees.gd, tree_mesh.gd, meadow.gd, shaders/tree.gdshader, tools/port/leaves.py, tools/tree_shot.gd, tools/trees_gen/*, assets/trees/*, остальное в scripts/people/* |
| A3 (карта, предметы, поток) | tools/port/* кроме leaves.py, scripts/world/props.gd, prop_strength.gd, hide.gd, signal_posts.gd, city.gd, lamps.gd, scripts/cars/* |
| A4 (дома, школы, проверки) | остальное в scripts/world/*, docs/plan16/houses.json, tools/check_doors.gd, tests/* |

Если Азиз записал ошибки (docs/plan19/errors_N.md), сначала они.
