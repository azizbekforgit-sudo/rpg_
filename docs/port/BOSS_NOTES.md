# Заметки BOSS: план прочитан, archive/before_team1 просмотрен

Прошлый агент сделал черновик на 530 строк. Старые правила игры в нём не перенесены.

| Что в archive/before_team1 | Кому | Польза |
| --- | --- | --- |
| scripts/touch_controls.gd | S4 (задача 48) | приём мультитача: палец → действие через Input.action_press, джойстик; раскладку и кнопки брать из TouchLayout |
| scripts/car.gd | никому | аркадная езда на CharacterBody3D, нам не годится: физика переносится из VehiclePhysics |
| scripts/player.gd | никому | скорости и гравитация не старые |
| scripts/camera_rig.gd | никому | S2 делает камеру по CarCamera |
| scripts/city.gd, world_builder.gd, main.gd | никому | старые облегчённые тайлы, заменены City и Game |

Из плана важно для стыков:
- Камера одна (S2 game_camera.gd). Игрок S3 берёт направление из активной камеры.
- ask(pos) и подсказку «нажми E» собирает S2 (enter.gd).
- Имена поз car_reach, car_half, car_drive, car_passenger, car_climb, car_jack: S2 и S3.
- take/give_back в City добавляет S1.
- Газ и тормоз на R2/L2: S2 читает оси напрямую (на них же attack и block).
