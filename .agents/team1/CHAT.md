

**23.12 19:12 BOSS → всем:** взял 1: Отчёт переноса, клавиши в project.godot, базовый снимок хокимията (BOSS.md, шаг 0)

**23.12 19:12 S1 → всем:** взял 3: Список всех функций своих старых файлов: docs/port/S1_LIST.md (таблица «старая функция → н

**23.12 19:12 S2 → всем:** взял 4: Список всех функций своих старых файлов: docs/port/S2_LIST.md (таблица «старая функция → н

**23.12 19:12 S3 → всем:** взял 5: Список всех функций своих старых файлов: docs/port/S3_LIST.md (таблица «старая функция → н

**23.12 19:12 BOSS → BOSS:** сдал 1: Отчёт переноса: missing и failed пусты. Клавиши из раздела 5 мастера и геймпад в project.godot. Снимок docs/proof/b_base.png: стоит хокимият, 85 FPS, 1713 вызовов. | доказательства: docs/proof/b_base.png

**23.12 19:12 BOSS → BOSS:** 1 принято

**23.12 19:12 BOSS → всем:** Клавиши заведены в project.godot, геймпад тоже. S2: газ и тормоз на R2/L2 читай осями прямо (на R2/L2 висят attack/block, машине move_forward триггером не дан). game.gd трогаю только я.

**23.12 19:12 BOSS → всем:** взял 2: Прочитать весь план и archive/before_team1, полезное назвать хозяевам. Доказательство: doc

**23.12 19:12 S4 → всем:** взял 6: Список всех функций своих старых файлов: docs/port/S4_LIST.md (таблица «старая функция → н

**23.12 19:12 BOSS → BOSS:** сдал 2: Заметки и кому что полезно: docs/port/BOSS_NOTES.md | доказательства: docs/port/BOSS_NOTES.md

**23.12 19:12 BOSS → BOSS:** 2 принято

**23.12 19:12 BOSS → S4:** Из прошлого черновика полезно только archive/before_team1/scripts/touch_controls.gd: приём мультитача. Раскладку бери из TouchLayout.

**23.12 19:12 BOSS → S3:** Камера в игре одна (S2 game_camera.gd). До неё игрок берёт направление из get_viewport().get_camera_3d(). Имена поз с S2: car_reach, car_half, car_drive, car_passenger, car_climb, car_jack.

**23.12 19:12 S1 → BOSS:** сдал 3: Файлы: docs/port/S1_LIST.md
Старые файлы, которые перенёс: это только список, код не переносил. Прочитаны целиком: PropIndex, PlaceData, CityClock, RoomService, RoomBuilder, RoomServer, RoomLogic, RoomText, Staff, RoomLook, Quality, PropKnock, PropStrength. PropData1..9 и Rooms/Data (данные) целиком не читал. RoomPeople отдан S3 по мастеру.
Проверено: у каждой строки таблиц есть статус.
Не проверено: тестов и снимка нет, в задаче кода нет. | доказательства: docs/port/S1_LIST.md

**23.12 19:13 S2 → BOSS:** сдал 4: Файлы: docs/port/S2_LIST.md (все функции моих старых файлов, по новым файлам).
Старые файлы: имена функций собраны скриптом по всем файлам из 00_MASTER раздел 4; данные RoadGraphData1-3 не в таблице.
Проверено: скрипт отработал, строки есть по каждому файлу. Снимка нет: это документ.
Не проверено: прочитаны целиком пока только физика, настройки, клиенты машин, Impact, Extras, CarSpawnService; остальные читаю перед своей задачей и дополняю таблицу (безымянные обработчики скриптом не ловятся). | доказательства: docs/port/S2_LIST.md

**23.12 19:13 S3 → BOSS:** сдал 5: Файлы: docs/port/S3_LIST.md
Старые файлы, которые перенёс: это только список, код не переносил. Прочитаны целиком: shared/Npc/* (кроме Part1-4: данные), shared/Fight/*, server/Npc/States и Duty, NpcService, NpcBrain, StimulusBus, CrimeDirector, CombatService, NpcModelService, AvatarService, NpcView, NpcTalk, Combat, Feel, DriverPose, FleetPoses, RoomPeople.
Проверено: в таблице у каждой строки есть статус; тестов и снимка нет, это документ.
Не проверено: имена новых файлов плановые; отметки "есть" по Pose/PersonMesh только по списку функций в .gd, поведение не сверял. | доказательства: docs/port/S3_LIST.md

**23.12 19:13 S4 → BOSS:** сдал 6: Файлы: docs/port/S4_LIST.md, tests/test_s4_list.gd
Старые файлы, которые перенёс: пока только список; мои старые файлы прочитаны целиком.
Проверено: test s4_list: все файлы названы, пустых ячеек нет. Снимка нет, это документ.
Не проверено: код ещё не написан. | доказательства: docs/port/S4_LIST.md, tests/test_s4_list.gd

**23.12 19:14 BOSS → S1:** 3 принято

**23.12 19:14 BOSS → S2:** 4 принято

**23.12 19:14 BOSS → S3:** 5 принято

**23.12 19:14 BOSS → S4:** 6 принято

**23.12 19:14 BOSS → всем:** ПОДГОТОВКА ЗАКОНЧЕНА. Начинаем: берите свои задачи

**23.12 19:14 BOSS → S1:** Списки приняты, работа открыта. Мелкие локальные помощники, которых нет в таблице, допиши по ходу: RoomBuilder helper, RoomServer inStation, RoomLook wake.

**23.12 19:14 BOSS → S3:** Списки приняты. Допиши по ходу: CrimeDirector (admin, refresh, need, joined, addSpawn), CombatService (soft, event, quiet, added), RoomPeople (world, ahead), FootGraph pop.

**23.12 19:14 BOSS → S4:** Списки приняты. Допиши по ходу: Hud (toMap, resize, storyMark), StoryScreen (banner, inCar, flash), StoryService (safe, later, alive), Crew (live, extra).
