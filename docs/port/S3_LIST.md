# S3 «Люди»: что куда переносится

Пути старого от `navoi-gta/src/`. Новые файлы в `scripts/people/`. Статус: **есть** (уже перенесено), **план** (номер задачи), **не нужно** (сеть или Roblox: причина).

## Данные
| Старое | Новое | Статус |
| --- | --- | --- |
| shared/Npc/Models/Part1–4 (92 модели) | assets + `PersonMesh.data/build` | есть |
| server/Npc/Data/FootGraphData1–12 | `assets/data/foot_graph.json` (связи с номером с 1) | есть |
| server/Npc/Data/PoiData1 | `assets/data/npc_poi.json` | есть |
| shared/Npc/Models/Rig: seg, joint, segments, joints | `PersonMesh.RIG/ORDER/_at` | есть |
| shared/Npc/NpcCatalog: list, get | `npc_catalog.gd` (или `PersonMesh.people`) | план 33 |
| shared/Npc/NpcTypes: PRIORITY, STATES, MAX_HP, MAX_MEMORY, типы | `npc_brain.gd` | план 34 |

## Жители: чистые правила
| Старая функция | Новая | Статус |
| --- | --- | --- |
| FootGraph: key, load, count, node, nearest, neighbors, linkBetween, isCrossing, crossPhase, dist, path, fleeStep, dataFolder | `foot_graph.gd` (dataFolder → чтение json) | план 33 |
| Poi: load, get, used, find, reserve, release, releaseAll, dataFolder | `poi.gd` | план 33 |
| NpcZones: AREAS, BASE, BOOST, DENSITY, period, clock, hour, nearAvenue, zoneAt, density, weight, pickModel | `npc_zones.gd` | план 33 |
| NpcDecide: KINDS, falloff, context, decide, out | `npc_decide.gd` | план 34 |
| NpcRoles: JOBS, ROLES, memoryTime, hour, inHours, grow, steps, choose, done, recall | `npc_roles.gd` | план 34 |
| NpcStats: stat, list, offsets | `npc_stats.gd` | план 34 |
| NpcLines: common, byRole, has, get | `npc_lines.gd` | план 34 |
| CrimeConfig: POINTS, STARS, DECAY_PER_STAR, RESPONSE, crimeOf | `crime_config.gd` (числа нужны S4) | план 34 |
| Lite: volume, select, must | — | не нужно: в Godot житель один вызов отрисовки, дальность решает видимость |
| Models/Packet: clamp, pack, unpack | — | не нужно: сети нет |
| Models/Pose: cycleLength, legs, arms, act, compute, ANIMS, ONCE | `Pose.cycle_length/_legs/_arms/_act/compute` (ANIMS → имена) | есть |

## Жители: сервис и показ
| Старая функция | Новая | Статус |
| --- | --- | --- |
| NpcService: init, setBrain, count, get, list, all, near, spawn, despawn, isStory, place, setState, moveTo, stop, moving, face, play, lookAt, say, damage, hit | `people.gd` | план 33 |
| NpcService: carPath, traffic (сбить, carRush, bump), snapshot, advance, avoid, walk, sees, nearest, street, target, pickModel, spawnAround, cull, step, now, random, flat, yawTo | `people.gd` | план 33 |
| NpcService: start, remote, viewers | `people.gd` `_physics_process` (зритель = игрок и камера) | план 33 |
| NpcService: packet | — | не нужно: сети нет |
| NpcModelService: part, mesh, build, start | `PersonMesh.build` | есть |
| NpcView: poolKey, wantLite, take, create, release, jointsOf, swap, sample, animate, clearBubble, bubble, say-обработчик | `people.gd` + `npc_view.gd` (пул, реплика Label3D; lite/snaps не нужны) | план 33 |
| NpcView: WEAR, dress | `npc_view.gd` | план 36 |
| NpcView: fight, обработчик Fx (swing, show, block, dodge, react) | `npc_view.gd` + `clip_player.gd` | план 32 |
| NpcView: посадка в машину (NpcExtra) | `people.seat/unseat` | план 35 |
| NpcView: камера серверу; StoryTalk «Пройти ещё раз» | камера читается напрямую; текст подсказки у S4 | не нужно / S4 |
| NpcTalk: onTalk, find, подсказка | `people.ask(pos)` + клавиша `talk` | план 34 |

## Мозг
| Старая функция | Новая | Статус |
| --- | --- | --- |
| NpcBrain: call, rec, change (force), finish, mayChange, stat, speed, remember, friends, crimeKey, claimReport, react | `npc_brain.gd` | план 34 |
| NpcBrain: recall, talkTo, socialize, step, direct, hold, release, attack, route, setObjective, revive, talk, forget, interval, sweep, update, debugText, busy, init | `npc_brain.gd` (debugText, busy только для тестов) | план 34 |
| NpcBrain ctx: now, random, stat, held, punch, directed, route, canSee, walkSpeed, runSpeed, face, takeSlot, freeSlot, report, endReport, endTalk, fighting, lying | `npc_brain.gd` | план 34 |
| NpcBrain liveWorld: all, everyone, get, move, stop, moving, root, actorPos, actorDown, aimsAt, damage, enterService, carOf, eject, playerDist, unseen, despawn, say, play; start | `npc_world.gd` | план 34 |
| StimulusBus: init, setDeps, on, onRaw, now, random, same, inSector, los, sense, merged, emit, step, start | `stimulus_bus.gd` | план 34 |
| StimulusBus: fromClient | — | не нужно: гудок S2 зовёт emit("horn") |
| States: Walk, Job (steps), Talk, Watch, Argue, Report, Duty, Cower, Fight (combat), Flee, HandsUp, Dodge, Stagger, Down: enter/step/exit | `scripts/people/states/*.gd` | план 34 |
| Duty/Police: enter, go, flat, step, exit | `states/police.gd` (svc даёт S4) | план 34 |
| Duty/Medic: enter, step, exit | `states/medic.gd` | план 34 |
| CrimeDirector: between, allowed, victimFor, release, begin, escape, stepJob, onStimulus, step, active, init, start (getCar, spawnCriminal, reward) | `crime_director.gd` | план 34 |
| CrimeDirector: debugTools (/npc, подписи) | — | не нужно: отладка Studio |

## Драка
| Старая функция | Новая | Статус |
| --- | --- | --- |
| FightModel: strike, new, stamina, spend, ready, pick, swing, block, blocking, dodge, npcDamage, side, contact, regen, heal, hitsToDown, все константы | `fight_model.gd` | план 32 |
| Curve: smooth, EASE (7), values, track, time, sample | `curve_lib.gd` | план 31 |
| Clips: Stance, BASE, attack/key, Jab, Cross, Hook, Heavy, Kick, Counter | `clips.gd` | план 31 |
| Clips: seq, with, GUARD, Block, Block_Hit, Block_Break, dodge (L/R/Back), step (F/B/L/R), hit (HeadL/R, Belly, Back) | `clips.gd` | план 31 |
| Clips: lying, BUCKLE, SEAT, Fall_Back, Fall_Spin, KNEEL, Fall_Knees, getup (Slow/Fast), Taunt_Come, Taunt_Neck, Scared_Hands, Win_Breath | `clips.gd` | план 31 |
| Clips: bottom, расчёт высоты таза, reach | `clips.gd` | план 31 |
| Kin: mul, euler, slerp, rotate, add, sub, solve, point, mass | `kin.gd` | план 31 |
| Mixer: smooth, new, play, stop, active | `mixer.gd` | план 31 |
| ClipPlayer: slow, scan, actor, clear, move, play, stop, busy, step | `clip_player.gd` (move не нужен: одна модель) | план 31 |
| ReactClip: name | `react_clip.gd` | план 31 |
| CombatService: reset, rec, flat, pick, emit, defend, begin, strikeName, land, connects, contact, request, npcStrike, npcSwing, npcReady, npcShow, npcGuard, tick, heal, busy | `combat.gd` | план 32 |
| CombatService liveWorld: now, body, near, players, blocked, push, hurt, setHealth, emit; start | `combat.gd` | план 32 |
| Combat.client: parts, onFoot, send, press, release, block, dodge, ввод (мышь, клавиши, геймпад) | `combat.gd` ввод по `attack/block/dodge` | план 32 |
| Combat.client: slide, stateOf, playerOf, base, обработчик Fx, PreSimulation | `combat.gd` | план 32 |
| Combat.client: overUi, enemyNear, тап, кнопки телефона | экранные кнопки у S4 (TouchControls), enemyNear → `combat.busy` | план 32 / S4 |
| Feel: now, modelOf, bar, showHp, dust, lastDown, обработчик Fx, камера (тряска, FOV, смещение) | `feel.gd` (камера через `camera.shake`) | план 32 |

## Игрок, машины, заведения
| Старая функция | Новая | Статус |
| --- | --- | --- |
| AvatarService: heightOf, fit, start | — | не нужно: игрок это модель 21 ростом 6 studs |
| DriverPose: REACH, HALF, PASSENGER, CLIMB, JACK, enteringPose, поворот рук за рулём (steer×14), steerAngle | `player.show_pose` (car_reach, car_half, car_drive, car_passenger, car_climb, car_jack) | план 30, 35 |
| DriverPose: clipFor, playClip | — | не нужно: клипы Roblox CarAnims, в коде позы |
| DriverPose: jointsOf, blend | `player.gd` | план 30 |
| FleetPoses: pose, 6 машин | `car_poses.gd` | план 35 |
| RoomPeople: calm, new, spawn, populate, clear, live, greet, tick | `room_people.gd` (данные Staff, RoomLogic у S1) | план 35 |

## Дополнено по замечанию BOSS
| Старая функция | Новая | Статус |
| --- | --- | --- |
| CrimeDirector: admin, refresh | — | не нужно: отладка Studio |
| CrimeDirector: need, joined, addSpawn | `crime_director.gd` (системы через `game.sys`, точки появления из мира) | план 34 |
| CombatService: soft, event, quiet, added | `combat.gd` (`game.sys`, сигналы; quiet: у игрока своё лечение) | план 30, 32 |
| RoomPeople: world, ahead | `room_people.gd` | план 35 |
| FootGraph.path: push, pop | `foot_graph.gd` (куча A*) | план 33 |
