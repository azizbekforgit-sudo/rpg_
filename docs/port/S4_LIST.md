# S4: перенос старых функций (пути от navoi-gta/src)

Статус: `план` (ещё не написано), `готово`, `не нужно` (причина в той же строке).

| Старая функция | Новая функция | Статус |
| --- | --- | --- |
| Config.GameName, Version | project.godot (BOSS) | не нужно |
| EconomyConfig: числа, round, format | economy.gd: константы, round_sum, format_sum | готово |
| EconomyService.valid, record, addTo, spendFrom, penalty, chapterTo | economy.gd: valid, record, add_to, spend_from, penalty, chapter_to | готово |
| EconomyService.balance, add, spend, chapter, change | economy.gd: money, add, spend, chapter | готово |
| EconomyService.inChapter, fine | economy.gd: _fine | готово |
| EconomyService.first, watch, start | economy.gd: start (смерть), busted, good_citizen | готово |
| DataLogic.money, copy, default, sanitize, migrate | save.gd: default_profile, sanitize (без migrate: старых записей нет) | готово |
| DataLogic.lockFree, claim, write | замок сессии | не нужно: игрок один, файл свой |
| DataService.load, get, update, save, onReady, persist | save.gd: read_file, load_from, store, take, write_file (через .tmp) | готово |
| DataService.claim, canSave, complain, key, start (автосохранение, выход) | save.gd: _process (раз в 60 с), выход из игры; битый файл копируется в .bad | готово |
| BankService.move, near, show, start | economy.gd: bank_move; shop_ui.gd (кнопка у банкомата, панель) | готово |
| Bank.client: кнопка, панель, note, toggle | shop_ui.gd: кнопка «БАНК (N)», панель, заметка | готово |
| ShopService.isShop, item, check, near, start | economy.gd: is_shop, shop_item, shop_check, buy | готово |
| Shop.client: кнопка, список, note, toggle | shop_ui.gd: кнопка «МАГАЗИН (B)», список, заметка | готово |
| GameEvents.on, fire | сигналы Godot между узлами (economy.busted, people, cars) | не нужно: сигналы |
| WantedService.newRecord, starsFor, add, decay | wanted.gd: new_record, stars_for, add_record, decay, crime_of | готово |
| WantedService.story, report, seen, stars, lastSeen, clear, step, publish, onChange, init, start | wanted.gd: story, report, seen, stars, last_seen, clear, _step, signal changed | готово |
| DispatchService.outlaw, onArmed, task, free, assign, units, chasers | wanted.gd: _assign, _chasers, _units | готово |
| DispatchService.storyPolice, story, wantPolice, unload | wanted.gd: _story_police, _want_police, _unload | готово |
| DispatchService.call, crimeId, crime, witness | wanted.gd: call_service, crime, witness | готово |
| DispatchService.svc (finish, arrest, car, revive, danger) | wanted.gd: finish, arrest, car, danger, danger_at | готово |
| DispatchService.duty (enter, step, exit), step, init, start (spawnService, bust, spawnAt, storyNear, sees) | wanted.gd: _step, _spawn_service, _dispatch_car, _sees; ходьбу наряда ведёт мозг S3 | готово |
| MissionService.rootOf, drop, accept, tick, start | jobs.gd: drop, accept, step, ask | готово |
| Courier: flat, pickDrop, reward, timeLimit, tooFast, jumped | jobs.gd: static-функции с теми же числами | готово |
| Hud.client: мини-карта (clip, drawMap, drawMarks, north) | hud.gd: _draw_map | готово |
| Hud.client: спидометр, передача, фары, ручник, топливо | hud.gd: _draw_speed (топливо скрыто, ShowFuel=false) | готово |
| Hud.client: подсказки клавиш (CarConfig.Hints, H, блёкнут через 12 с) | hud.gd: _draw_hints | готово |
| Hud.client: звёзды, деньги, здоровье, BUSTED, «E — угнать» | hud.gd: _draw_status, busted, prompt | готово |
| Hud.client: courier(), story() метки | hud.gd: метки «К», «!», «1» | готово |
| StoryScreen: цель, реплики (очередь talk, hush), провал, конец, название | hud.gd: goal, say, fail, done, title | готово |
| StoryScreen: полоски здоровья такси и врагов, onEvent | hud.gd: _draw_health | готово |
| StoryLayout: Colors, FailText, sayTime, money, goal, say, health | hud.gd: цвета, тексты провала, static say_time, money_text, clip | готово |
| VideoShow: preload, stop, quiet, controls, play | stages/video.gd: run, step, cleanup, _skip (preload не нужен: файл местный) | готово |
| VideoLogic: new, step, line | stages/video.gd: static new_state, advance, line_at | готово |
| Media: video, cars | assets/story/ (файлы на месте) | не нужно |
| TouchControls.client: button, release, releaseAll, держать «ВЫЙТИ», RenderStepped, «СЕСТЬ» | touch.gd: _input, _release, release_all, _current | готово |
| TouchLayout: items, rect, place | touch.gd: ITEMS, rect, dp_scale | готово |
| ChapterOne: данные | assets/data/chapter_one.json | готово |
| StoryService.active, close, context (goal, say, done, fail), prepare, free, clearWorld | story.gd: busy, _close, Ctx, _prepare_next, _free, _clear_world | готово |
| StoryService.stand, unstand, abort, retire, complete | story.gd: _stand_up, _unstand, abort, _retire, _complete | готово |
| StoryService.play, again, advance, begin, leave, init, start, ending | story.gd: _play, _advance, begin, start, init (leave не нужен: один игрок) | готово |
| Places.get, pick, along | places.gd: get_place, pick, along | готово |
| StoryCars: template, paint, ground, smoke, _set, _damage, _name, _crash, hook | story_cars.gd: put (шаблоны и краска в cars.spawn), _smoke, _apply, _damage, _name_of, _crash, step | готово |
| StoryCars: new, put, ready, remember, hold, wreck, broken, move, get, seatPlayer, remove, clear, health, setHealth, repair, onHit | story_cars.gd: put, ready_taxi, remember, hold, wreck, broken, move, get_car, remove, clear, health, set_health, repair, on_hit | готово |
| Pilot: _target, onRoad, _step, new, _add, hunt, flee, stop, clear | pilot.gd: _target, on_road, step, _add, hunt, flee, stop, clear | готово |
| DriveLogic: playerRammed, carDamage, wallDamage, mend, enemySpeed, drive, stuck, farNode, lanes, heading, route, passed, retry, endsEarly, arrived, lost, fleeExit, fleePoints | drive_logic.gd: static-функции (retry это опрос в story_cars.step, fleePoints это lanes) | готово |
| Crew: new, id, remove, onClear, clear, put, findSeat, sync, seat | crew.gd: npc_id, remove, on_clear, clear, put, seat, _sync | готово |
| CrewLogic: wear, modelId, punch | crew_logic.gd: wear, model_id, punch | готово |
| Stages/go_to: stand, mute, run | stages/go_to.gd (mute это мета story_locked) | готово |
| Stages/video: accepts, protect, run | stages/video.gd: run, _quiet | готово |
| Stages/drive_to: prepare, run | stages/drive_to.gd | готово |
| Stages/escape: place, run | stages/escape.gd | готово |
| Stages/chase: place, run | stages/chase.gd | готово |
| Stages/fight: every, quiet, hush, place, at, putEnemies, prepare, run | stages/fight.gd | готово |
| Stages/pickup: every, sheet, spot, prepare, run | stages/pickup.gd | готово |
| Stages/police: prepare, run | stages/police.gd | готово |
| Hud.client: toMap, storyMark | hud.gd: _paint_map, _map_marks | готово |
| Hud.client: resize (масштаб 0,6–1,5 от 1920×1080) | на телефоне touch.dp_scale; на ПК размеры постоянные | не нужно: масштаб окна в project.godot |
| StoryScreen: banner, inCar, flash | hud.gd: _paint_center, _car, таймеры надписей | готово |
| StoryService.safe, later, alive | story.gd: _after, Ctx.alive (safe не нужен: в GDScript нет pcall) | готово |
| Crew.live, extra | crew.gd зовёт game.sys напрямую; наряд в Npc.wear | не нужно: один процесс, без клиента |
