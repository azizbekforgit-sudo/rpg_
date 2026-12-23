# S3 «Люди»: что куда переносится

Пути старого от `navoi-gta/src/`. Новые файлы в `scripts/people/`. Статус: **есть** (уже перенесено), **план** (номер задачи), **не нужно** (сеть или Roblox: причина).

## Данные
| Старое | Новое | Статус |
| --- | --- | --- |
| shared/Npc/Models/Part1–4 (92 модели) | assets + `PersonMesh.data/build` | есть |
| server/Npc/Data/FootGraphData1–12 | `assets/data/foot_graph.json` (связи с номером с 1) | есть |
| server/Npc/Data/PoiData1 | `assets/data/npc_poi.json` | есть |
| shared/Npc/Models/Rig: seg, joint, segments, joints | `PersonMesh.RIG/ORDER/_at` | есть |
| shared/Npc/NpcCatalog: list, get | `PersonMesh.people` | есть |
| shared/Npc/NpcTypes: PRIORITY, STATES, MAX_HP, MAX_MEMORY, типы | `npc_brain.gd` | есть |

## Жители: чистые правила
| Старая функция | Новая | Статус |
| --- | --- | --- |
| FootGraph: key, load, count, node, nearest, neighbors, linkBetween, isCrossing, crossPhase, dist, path, fleeStep, dataFolder | `foot_graph.gd` (dataFolder → чтение json) | есть |
| Poi: load, get, used, find, reserve, release, releaseAll, dataFolder | `poi.gd` | есть |
| NpcZones: AREAS, BASE, BOOST, DENSITY, period, clock, hour, nearAvenue, zoneAt, density, weight, pickModel | `npc_zones.gd` | есть |
| NpcDecide: KINDS, falloff, context, decide, out | `npc_decide.gd` | есть |
| NpcRoles: JOBS, ROLES, memoryTime, hour, inHours, grow, steps, choose, done, recall | `npc_roles.gd` | есть |
| NpcStats: stat, list, offsets | `npc_stats.gd` | есть |
| NpcLines: common, byRole, has, get | `npc_lines.gd` | есть |
| CrimeConfig: POINTS, STARS, DECAY_PER_STAR, RESPONSE, crimeOf | `wanted.gd` (S4) | есть |
| Lite: volume, select, must | — | не нужно: в Godot житель один вызов отрисовки, дальность решает видимость |
| Models/Packet: clamp, pack, unpack | — | не нужно: сети нет |
| Models/Pose: cycleLength, legs, arms, act, compute, ANIMS, ONCE | `Pose.cycle_length/_legs/_arms/_act/compute` (ANIMS → имена) | есть |

## Жители: сервис и показ
| Старая функция | Новая | Статус |
| --- | --- | --- |
| NpcService: init, setBrain, count, get, list, all, near, spawn, despawn, isStory, place, setState, moveTo, stop, moving, face, play, lookAt, say, damage, hit | `people.gd` | есть |
| NpcService: carPath, traffic (сбить, carRush, bump), snapshot, advance, avoid, walk, sees, nearest, street, target, pickModel, spawnAround, cull, step, now, random, flat, yawTo | `people.gd` | есть |
| NpcService: start, remote, viewers | `people.gd` `_physics_process` (зритель = игрок и камера) | есть |
| NpcService: packet | — | не нужно: сети нет |
| NpcModelService: part, mesh, build, start | `PersonMesh.build` | есть |
| NpcView: poolKey, wantLite, take, create, release, jointsOf, swap, sample, animate, clearBubble, bubble, say-обработчик | `people.gd` + `npc_view.gd` (пул, реплика Label3D; lite/snaps не нужны) | есть |
| NpcView: WEAR, dress | `npc_view.gd` | есть |
| NpcView: fight, обработчик Fx (swing, show, block, dodge, react) | `npc_view.gd` + `clip_player.gd` | есть |
| NpcView: посадка в машину (NpcExtra) | `people.seat/unseat` | есть |
| NpcView: камера серверу; StoryTalk «Пройти ещё раз» | камера читается напрямую; текст подсказки у S4 | не нужно / S4 |
| NpcTalk: onTalk, find, подсказка | `npc_brain.talk_to` + клавиша `talk` | есть |

## Мозг
| Старая функция | Новая | Статус |
| --- | --- | --- |
| NpcBrain: call, rec, change (force), finish, mayChange, stat, speed, remember, friends, crimeKey, claimReport, react | `npc_brain.gd` | есть |
| NpcBrain: recall, talkTo, socialize, step, direct, hold, release, attack, route, setObjective, revive, talk, forget, interval, sweep, update, debugText, busy, init | `npc_brain.gd` (debugText, busy только для тестов) | есть |
| NpcBrain ctx: now, random, stat, held, punch, directed, route, canSee, walkSpeed, runSpeed, face, takeSlot, freeSlot, report, endReport, endTalk, fighting, lying | `npc_brain.gd` | есть |
| NpcBrain liveWorld: all, everyone, get, move, stop, moving, root, actorPos, actorDown, aimsAt, damage, enterService, carOf, eject, playerDist, unseen, despawn, say, play; start | `npc_brain.gd` | есть |
| StimulusBus: init, setDeps, on, onRaw, now, random, same, inSector, los, sense, merged, emit, step, start | `stimulus_bus.gd` | есть |
| StimulusBus: fromClient | — | не нужно: гудок S2 зовёт emit("horn") |
| States: Walk, Job (steps), Talk, Watch, Argue, Report, Duty, Cower, Fight (combat), Flee, HandsUp, Dodge, Stagger, Down: enter/step/exit | `npc_states.gd` | есть |
| Duty/Police: enter, go, flat, step, exit | `npc_duty.gd` | есть |
| Duty/Medic: enter, step, exit | `npc_duty.gd` | есть |
| CrimeDirector: between, allowed, victimFor, release, begin, escape, stepJob, onStimulus, step, active, init, start (getCar, spawnCriminal, reward) | `crime_director.gd` | есть |
| CrimeDirector: debugTools (/npc, подписи) | — | не нужно: отладка Studio |

## Драка
| Старая функция | Новая | Статус |
| --- | --- | --- |
| FightModel: strike, new, stamina, spend, ready, pick, swing, block, blocking, dodge, npcDamage, side, contact, regen, heal, hitsToDown, все константы | `fight_model.gd` | есть |
| Curve: smooth, EASE (7), values, track, time, sample | `curve_lib.gd` | есть |
| Clips: Stance, BASE, attack/key, Jab, Cross, Hook, Heavy, Kick, Counter | `clips.gd` | есть |
| Clips: seq, with, GUARD, Block, Block_Hit, Block_Break, dodge (L/R/Back), step (F/B/L/R), hit (HeadL/R, Belly, Back) | `clips.gd` | есть |
| Clips: lying, BUCKLE, SEAT, Fall_Back, Fall_Spin, KNEEL, Fall_Knees, getup (Slow/Fast), Taunt_Come, Taunt_Neck, Scared_Hands, Win_Breath | `clips.gd` | есть |
| Clips: bottom, расчёт высоты таза, reach | `clips.gd` | есть |
| Kin: mul, euler, slerp, rotate, add, sub, solve, point, mass | `kin.gd` | есть |
| Mixer: smooth, new, play, stop, active | `mixer.gd` | есть |
| ClipPlayer: slow, scan, actor, clear, move, play, stop, busy, step | `clip_player.gd` (move не нужен: одна модель) | есть |
| ReactClip: name | `react_clip.gd` | есть |
| CombatService: reset, rec, flat, pick, emit, defend, begin, strikeName, land, connects, contact, request, npcStrike, npcSwing, npcReady, npcShow, npcGuard, tick, heal, busy | `combat.gd` | есть |
| CombatService liveWorld: now, body, near, players, blocked, push, hurt, setHealth, emit; start | `combat.gd` | есть |
| Combat.client: parts, onFoot, send, press, release, block, dodge, ввод (мышь, клавиши, геймпад) | `combat.gd` ввод по `attack/block/dodge` | есть |
| Combat.client: slide, stateOf, playerOf, base, обработчик Fx, PreSimulation | `combat.gd` | есть |
| Combat.client: overUi, enemyNear, тап, кнопки телефона | экранные кнопки у S4 (TouchControls), enemyNear → `combat.busy` | есть / S4 |
| Feel: now, modelOf, bar, showHp, dust, lastDown, обработчик Fx, камера (тряска, FOV, смещение) | `feel.gd` (камера через `camera.shake`) | есть |

## Игрок, машины, заведения
| Старая функция | Новая | Статус |
| --- | --- | --- |
| AvatarService: heightOf, fit, start | — | не нужно: игрок это модель 21 ростом 6 studs |
| DriverPose: REACH, HALF, PASSENGER, CLIMB, JACK, enteringPose, поворот рук за рулём (steer×14), steerAngle | `player.show_pose` (car_reach, car_half, car_drive, car_passenger, car_climb, car_jack) | есть, 35 |
| DriverPose: clipFor, playClip | — | не нужно: клипы Roblox CarAnims, в коде позы |
| DriverPose: jointsOf, blend | `player.gd` | есть |
| FleetPoses: pose, 6 машин | `car_poses.gd` | есть |
| RoomPeople: calm, new, spawn, populate, clear, live, greet, tick | `room_people.gd` (данные Staff, RoomLogic у S1) | есть |

## Дополнено по замечанию BOSS
| Старая функция | Новая | Статус |
| --- | --- | --- |
| CrimeDirector: admin, refresh | — | не нужно: отладка Studio |
| CrimeDirector: need, joined, addSpawn | `crime_director.gd` (системы через `game.sys`, точки появления из мира) | есть |
| CombatService: soft, event, quiet, added | `combat.gd` (`game.sys`, сигналы; quiet: у игрока своё лечение) | есть, 32 |
| RoomPeople: world, ahead | `room_people.gd` | есть |
| FootGraph.path: push, pop | `foot_graph.gd` (куча A*) | есть |

## Не перенесено
- CrimeDirector: угонщик машин (карманник есть) и отладочная команда /npc.
