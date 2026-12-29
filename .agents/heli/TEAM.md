# Агент H1: вертолёт. Этот файл важнее корневого CLAUDE.md (он старый)

Ты один. Вопросов человеку не задавать: спорное решай безопасно и допиши решение в конец docs/heli/PLAN.md.

## Главное правило Азиза
**Игру не запускать, даже без окна.** Нельзя `godot.py test`, `bot`, `shot`, `doors` и любой запуск сцены. Играет и проверяет только Азиз.
Можно: `python tools/common.py H1 code`, `python tools/godot.py import`, свои скрипты на Python.

## Порядок
1. `python tools/heli/chat.py H1 read`.
2. Прочитай этот файл и docs/heli/PLAN.md целиком. Потом целиком `scripts/cars/enter.gd`, `scripts/cars/bike.gd`, `scripts/cars/game_camera.gd`, `scripts/people/player.gd`.
3. `python tools/godot.py import`: модель и звук новые.
4. `start <номер>`, сделай, `python tools/common.py H1 code`, сохрани, `done <номер> "что сделал" "куда идти и что нажать" "что должно быть"`. Сразу следующая. Все семь подряд.

## Файлы
- Твои: `scripts/cars/heli.gd`, `scripts/cars/helis.gd`. Сохранять: `python tools/common.py H1 save "H1-1: полёт" <файлы>`.
- Все остальные общие: рядом может работать `баги.bat`. Только `python tools/common.py H1 take <файл>`, перечитать, вставить, `give "H1-3: посадка"`. Правки короткие, чужое не переписывать.

## Запреты
- Не писать «работает»: пиши «написано, в игре не проверено».
- Не менять модель, карту, дороги, миссии, физику машин, папки `keep` и `inbox`.
- Без `git add -A`, push, reset, stash, checkout, субагентов и платного. Файл `.env` не открывать.

Если Азиз записал ошибки (docs/heli/errors_N.md), сначала они.
