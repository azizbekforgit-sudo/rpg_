# S4: перенос старых функций (пути от navoi-gta/src)

Статус: `план` (ещё не написано), `готово`, `не нужно` (причина в той же строке).

| Старая функция | Новая функция | Статус |
| --- | --- | --- |
| Config.GameName, Version | project.godot (BOSS) | не нужно |
| EconomyConfig: числа, round, format | economy.gd: константы, round_sum, format_sum | план |
| EconomyService.valid, record, addTo, spendFrom, penalty, chapterTo | economy.gd: valid, record, add_to, spend_from, penalty, chapter_to | план |
| EconomyService.balance, add, spend, chapter, change | economy.gd: money, add, spend, chapter | план |
| EconomyService.inChapter, fine | economy.gd: fine | план |
| EconomyService.first, watch, start | economy.gd: start (смерть игрока, арест, добрый поступок) | план |
| DataLogic.money, copy, default, sanitize, migrate | save.gd: _money, default_profile, sanitize, migrate (без ×1000: старых записей нет) | план |
| DataLogic.lockFree, claim, write | замок сессии | не нужно: игрок один, файл свой |
| DataService.load, get, update, save, onReady, persist | save.gd: load_file, store, take, write_file (через .tmp) | план |
| DataService.claim, canSave, complain, key, start (автосохранение, выход) | save.gd: start (раз в 60 с и при выходе), битый файл не пишется поверх без копии | план |
| BankService.move, near, show, start | economy.gd: bank_move, ask (банкомат), панель в menu/hud | план |
| Bank.client: кнопка, панель, note, toggle | hud.gd: панель банка | план |
| ShopService.isShop, item, check, near, start | economy.gd: is_shop, shop_item, shop_check, buy | план |
| Shop.client: кнопка, список, note, toggle | hud.gd: панель магазина | план |
| GameEvents.on, fire | сигналы Godot между узлами (economy.busted, people, cars) | не нужно: сигналы |
| WantedService.newRecord, starsFor, add, decay | wanted.gd: new_record, stars_for, add_crime, decay (+ CrimeConfig) | план |
| WantedService.story, report, seen, stars, lastSeen, clear, step, publish, onChange, init, start | wanted.gd: story, report, seen, stars, last_seen, clear, _step, signal changed | план |
| DispatchService.outlaw, onArmed, task, free, assign, units, chasers | wanted.gd: наряды пеших | план |
| DispatchService.storyPolice, story, wantPolice, unload | wanted.gd: story_police, want_police, unload | план |
| DispatchService.call, crimeId, crime, witness | wanted.gd: call_service, crime, witness | план |
| DispatchService.svc (finish, arrest, car, revive, danger) | wanted.gd: finish_task, arrest, danger | план |
| DispatchService.duty (enter, step, exit), step, init, start (spawnService, bust, spawnAt, storyNear, sees) | wanted.gd: _step, spawn_cop, bust, sees | план |
| MissionService.rootOf, drop, accept, tick, start | jobs.gd: drop_job, accept, _tick, ask | план |
| Courier: flat, pickDrop, reward, timeLimit, tooFast, jumped | jobs.gd: static-функции с теми же числами | план |
| Hud.client: мини-карта (clip, drawMap, drawMarks, north) | hud.gd: _draw_map | план |
| Hud.client: спидометр, передача, фары, ручник, топливо | hud.gd: _draw_speed (топливо скрыто, ShowFuel=false) | план |
| Hud.client: подсказки клавиш (CarConfig.Hints, H, блёкнут через 12 с) | hud.gd: _draw_hints | план |
| Hud.client: звёзды, деньги, здоровье, BUSTED, «E — угнать» | hud.gd: _draw_status, busted, prompt | план |
| Hud.client: courier(), story() метки | hud.gd: метки «К», «!», «1» | план |
| StoryScreen: цель, реплики (очередь talk, hush), провал, конец, название | hud.gd: goal, say, fail, done, title | план |
| StoryScreen: полоски здоровья такси и врагов, onEvent | hud.gd: _draw_health | план |
| StoryLayout: Colors, FailText, sayTime, money, goal, say, health | hud.gd: те же таблицы и static-функции | план |
| VideoShow: preload, stop, quiet, controls, play | video.gd (story): play, stop, skip | план |
| VideoLogic: new, step, line | video.gd: static new_state, step, line_at | план |
| Media: video, cars | assets/story/ (файлы на месте) | не нужно |
| TouchControls.client: button, release, releaseAll, держать «ВЫЙТИ», RenderStepped, «СЕСТЬ» | touch.gd | план |
| TouchLayout: items, rect, place | touch.gd: ITEMS, rect | план |
| ChapterOne: данные | assets/data/chapter_one.json | готово |
| StoryService.active, close, context (goal, say, done, fail), prepare, free, clearWorld | story.gd: busy, _close, Ctx, _prepare, _free, _clear_world | план |
| StoryService.stand, unstand, abort, retire, complete | story.gd | план |
| StoryService.play, again, advance, begin, leave, init, start, ending | story.gd | план |
| Places.get, pick, along | stages/places.gd: get_place, pick, along | план |
| StoryCars: template, paint, ground, smoke, _set, _damage, _name, _crash, hook | story_cars.gd | план |
| StoryCars: new, put, ready, remember, hold, wreck, broken, move, get, seatPlayer, remove, clear, health, setHealth, repair, onHit | story_cars.gd | план |
| Pilot: _target, onRoad, _step, new, _add, hunt, flee, stop, clear | pilot.gd | план |
| DriveLogic: playerRammed, carDamage, wallDamage, mend, enemySpeed, drive, stuck, farNode, lanes, heading, route, passed, retry, endsEarly, arrived, lost, fleeExit, fleePoints | drive_logic.gd: static-функции | план |
| Crew: new, id, remove, onClear, clear, put, findSeat, sync, seat | crew.gd | план |
| CrewLogic: wear, modelId, punch | crew.gd: static wear, model_id, punch | план |
| Stages/go_to: stand, mute, run | stages/go_to.gd | план |
| Stages/video: accepts, protect, run | stages/video.gd | план |
| Stages/drive_to: prepare, run | stages/drive_to.gd | план |
| Stages/escape: place, run | stages/escape.gd | план |
| Stages/chase: place, run | stages/chase.gd | план |
| Stages/fight: every, quiet, hush, place, at, putEnemies, prepare, run | stages/fight.gd | план |
| Stages/pickup: every, sheet, spot, prepare, run | stages/pickup.gd | план |
| Stages/police: prepare, run | stages/police.gd | план |
