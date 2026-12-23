# S2: перенос функций (пути от navoi-gta/src)

Статус: todo, готово, не нужно. Обновляется по мере задач 20–27.

## shared/Car/VehiclePhysics → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| share | car_physics.gd | готово |
| oppose | car_physics.gd | готово |
| VehiclePhysics.steerTarget | car_physics.gd | готово |
| VehiclePhysics.springForce | car_physics.gd | готово |
| VehiclePhysics.wheelAccel | car_physics.gd | готово |
| VehiclePhysics.loadHold | car_physics.gd | готово |
| VehiclePhysics.calmShare | car_physics.gd | готово |
| VehiclePhysics.leanArm | car_physics.gd | готово |
| VehiclePhysics.clearance | car_physics.gd | готово |
| noSkids | — (шары-опоры Roblox) | не нужно |
| findWheels | car_physics.gd | готово |
| VehiclePhysics.shape | car_physics.gd | готово |
| VehiclePhysics.new | car_physics.gd | готово |
| VehiclePhysics.calm | car_physics.gd | готово |
| cast | car_physics.gd | готово |
| VehiclePhysics.params | car_physics.gd | готово |
| VehiclePhysics.grounded | car_physics.gd | готово |
| VehiclePhysics.step | car_physics.gd | готово |
| VehiclePhysics.animate | car_physics.gd | готово |
| draw | car_physics.gd | готово |
| VehiclePhysics.lift | car_physics.gd | готово |

## shared/Car/Suspension → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| Suspension.reach | car_physics.gd | готово |
| Suspension.tyre | car_physics.gd | готово |
| Suspension.spring | car_physics.gd | готово |

## shared/Car/Handling → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| car | car_physics.gd | готово |
| soft | car_physics.gd | готово |

## shared/Car/ArcadeDrive → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| approach | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| ArcadeDrive.new | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| params | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| ArcadeDrive.onGround | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| ArcadeDrive.springs | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| ArcadeDrive.drive | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |
| ArcadeDrive.animate | — | не нужно: в старой игре UseRaycast=true, эта езда не работала |

## car/client/CarClient.client → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| currentCar | enter.gd | готово |
| pad | enter.gd | готово |
| read | enter.gd | готово |
| key | enter.gd | готово |
| flip | enter.gd | готово |
| action | enter.gd | готово |
| stateOf | enter.gd | готово |
| characters | enter.gd | готово |

## car/client/FleetClient.client → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| current | enter.gd | готово |
| stateOf | enter.gd | готово |
| raysOf | enter.gd | готово |
| onGround | enter.gd | готово |
| driveRays | enter.gd | готово |
| prompts | enter.gd | готово |
| flip | enter.gd | готово |
| act | enter.gd | готово |
| onAction | enter.gd | готово |
| seatChanged | enter.gd | готово |
| bind | enter.gd | готово |

## car/server/CarServer.server → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| ev | — (RemoteEvent) | не нужно |
| setDriver | enter.gd / car.gd | готово |
| convert | enter.gd / car.gd | готово |
| lights | enter.gd / car.gd | готово |
| phase | enter.gd / car.gd | готово |
| setDoor | enter.gd / car.gd | готово |
| outPos | enter.gd / car.gd | готово |
| release | enter.gd / car.gd | готово |
| setup | enter.gd / car.gd | готово |
| enter | enter.gd / car.gd | готово |
| allowed | enter.gd / car.gd | готово |
| check | enter.gd / car.gd | готово |

## shared/FleetInfo → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | готово |

## shared/FleetConfig → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | готово |

## shared/CarConfig → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| point | car.gd | готово |

## shared/Car/Gentra → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | готово |

## shared/Car/DriveInput → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| DriveInput.press | enter.gd | готово |
| DriveInput.throttle | enter.gd | готово |
| DriveInput.steer | enter.gd | готово |

## shared/Car/Walk → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| Walk.run | — (обход дерева Roblox) | не нужно |

## server/Story/CarBuild → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| one | tools/port/export_cars.py, car.gd | готово |
| CarBuild.build | tools/port/export_cars.py, car.gd | готово |

## server/Story/CarBuild_hill_suv → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | tools/port/export_cars.py, car.gd | готово |
| axle | tools/port/export_cars.py, car.gd | готово |
| helper | tools/port/export_cars.py, car.gd | готово |
| weldTo | tools/port/export_cars.py, car.gd | не нужно: сварка Roblox |
| label | tools/port/export_cars.py, car.gd | готово |
| addSeat | tools/port/export_cars.py, car.gd | готово |

## server/Story/CarBuild_pickup → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | tools/port/export_cars.py, car.gd | готово |
| axle | tools/port/export_cars.py, car.gd | готово |
| helper | tools/port/export_cars.py, car.gd | готово |
| weldTo | tools/port/export_cars.py, car.gd | не нужно: сварка Roblox |
| label | tools/port/export_cars.py, car.gd | готово |
| addSeat | tools/port/export_cars.py, car.gd | готово |

## server/Story/CarBuild_taxi → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | tools/port/export_cars.py, car.gd | готово |
| axle | tools/port/export_cars.py, car.gd | готово |
| helper | tools/port/export_cars.py, car.gd | готово |
| weldTo | tools/port/export_cars.py, car.gd | не нужно: сварка Roblox |
| label | tools/port/export_cars.py, car.gd | готово |
| addSeat | tools/port/export_cars.py, car.gd | готово |

## server/Story/CarBuild_tiny_car → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | tools/port/export_cars.py, car.gd | готово |
| axle | tools/port/export_cars.py, car.gd | готово |
| helper | tools/port/export_cars.py, car.gd | готово |
| weldTo | tools/port/export_cars.py, car.gd | не нужно: сварка Roblox |
| label | tools/port/export_cars.py, car.gd | готово |
| addSeat | tools/port/export_cars.py, car.gd | готово |

## server/Services/CarSpawnService → scripts/cars/cars.gd

| старая функция | новая | статус |
|---|---|---|
| readSlots | cars.gd | готово |
| ignoreList | cars.gd | готово |
| tryRow | cars.gd | готово |
| tryRows | cars.gd | готово |
| findPlace | cars.gd | готово |
| spawnCar | cars.gd | готово |
| free | cars.gd | готово |
| occupied | cars.gd | готово |
| CarSpawnService.idleStep | cars.gd | готово |
| watch | cars.gd | готово |
| buildNew | cars.gd | готово |
| CarSpawnService.start | cars.gd | готово |

## server/Services/FleetService → scripts/cars/cars.gd

| старая функция | новая | статус |
|---|---|---|
| remote | — (RemoteEvent) | не нужно |
| humanoidOf | cars.gd | готово |
| moveDoor | cars.gd | готово |
| setMassless | — (массы частей Roblox) | не нужно |
| driverSeat | cars.gd | готово |
| park | cars.gd | готово |
| paintStop | cars.gd | готово |
| leave | cars.gd | готово |
| exitSpot | cars.gd | готово |
| enter | cars.gd | готово |
| phase | cars.gd | готово |
| exit | cars.gd | готово |
| movePods | cars.gd | готово |
| show | cars.gd | готово |
| setLights | cars.gd | готово |
| moveRoof | cars.gd | готово |
| show | cars.gd | готово |
| setupTailgate | cars.gd | готово |
| check | cars.gd | готово |
| adapt | cars.gd | готово |
| door | cars.gd | готово |
| seated | cars.gd | готово |
| left | cars.gd | готово |
| hip | cars.gd | готово |
| request | cars.gd | готово |
| getOut | cars.gd | готово |
| setup | cars.gd | готово |
| FleetService.start | cars.gd | готово |

## shared/Car/Extras → scripts/cars/car_extras.gd

| старая функция | новая | статус |
|---|---|---|
| Extras.hasSiren | car_extras.gd | готово |
| Extras.flashAt | car_extras.gd | готово |
| Extras.canSiren | car_extras.gd | готово |
| Extras.flash | car_extras.gd | готово |
| addPrompt | car_extras.gd | готово |
| setup | car_extras.gd | готово |
| Extras.start | car_extras.gd | готово |

## shared/Car/CarSounds → scripts/cars/car_extras.gd

| старая функция | новая | статус |
|---|---|---|
| loop | car_extras.gd | готово |
| set | car_extras.gd | готово |
| CarSounds.update | car_extras.gd | готово |

## server/Services/EnterMachine → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| after | enter.gd | готово |
| go | enter.gd | готово |
| EnterMachine.start | enter.gd | готово |
| EnterMachine.finished | enter.gd | готово |
| EnterMachine.step | enter.gd | готово |
| EnterMachine.path | enter.gd | готово |
| EnterMachine.route | enter.gd | готово |
| EnterMachine.abandon | enter.gd | готово |
| EnterMachine.driver | enter.gd | готово |
| EnterMachine.releases | enter.gd | готово |
| EnterMachine.canStart | enter.gd | готово |
| EnterMachine.canJackPlayer | enter.gd | не нужно: других игроков нет |
| EnterMachine.canJackTraffic | enter.gd | готово |
| EnterMachine.bailDamage | enter.gd | готово |
| EnterMachine.fighting | enter.gd | готово |

## server/Services/EnterService → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| soft | enter.gd | не нужно: ленивый require |
| fighting | enter.gd | готово |
| victimOf | enter.gd | готово |
| parts | enter.gd | готово |
| chassisOf | enter.gd | готово |
| setMassless | — (массы частей Roblox) | не нужно |
| prompt | enter.gd | готово |
| isDriver | enter.gd | готово |
| EnterService.leave | enter.gd | готово |
| doorSpot | enter.gd | готово |
| walkPoints | enter.gd | готово |
| world | enter.gd | готово |
| tween | enter.gd | готово |
| facing | enter.gd | готово |
| pull | enter.gd | готово |
| settle | enter.gd | готово |
| run | enter.gd | готово |
| EnterService.enter | enter.gd | готово |
| reachable | enter.gd | готово |
| EnterService.cancel | enter.gd | готово |
| unseat | enter.gd | готово |
| EnterService.exit | enter.gd | готово |
| EnterService.bail | enter.gd | готово |
| EnterService.eject | enter.gd | готово |
| EnterService.put | enter.gd | готово |
| EnterService.ride | enter.gd | готово |
| EnterService.jackTraffic | enter.gd | готово |
| start | enter.gd | готово |
| EnterService.register | enter.gd | готово |

## client/EnterClient.client → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| inCar | enter.gd | готово |
| isExit | enter.gd | готово |

## client/CarCamera.client → scripts/cars/game_camera.gd

| старая функция | новая | статус |
|---|---|---|
| currentCar | game_camera.gd | готово |
| showHidden | game_camera.gd | готово |
| restore | game_camera.gd | готово |
| toggle | game_camera.gd | готово |

## shared/Car/CarFeel → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| Connect | crash.gd | не нужно: сеть |
| CarFeel.crash | crash.gd | готово |
| CarFeel.isBreakableName | crash.gd | не нужно: предметы сбивает props.gd (S1) |
| CarFeel.canMark | crash.gd | не нужно: предметы сбивает props.gd (S1) |
| CarFeel.kick | crash.gd | готово |
| CarFeel.jolt | crash.gd | готово |
| CarFeel.before | crash.gd | готово |
| record | crash.gd | готово |
| isCar | crash.gd | готово |
| massOf | crash.gd | готово |
| bodyOf | crash.gd | готово |
| throw | crash.gd | готово |
| around | crash.gd | готово |
| remote | — (RemoteEvent) | не нужно |
| propKnock | crash.gd | готово |
| propOf | crash.gd | готово |
| partsOf | crash.gd | готово |
| ahead | crash.gd | готово |
| listen | crash.gd | готово |
| crashAhead | crash.gd | готово |
| CarFeel.predict | crash.gd | готово |
| knock | crash.gd | готово |
| mark | crash.gd | не нужно: метки частей Roblox |
| weigh | crash.gd | готово |
| roll | crash.gd | готово |
| driverOf | crash.gd | готово |
| send | crash.gd | не нужно: сеть |
| fresh | crash.gd | не нужно: сеть |
| onReport | crash.gd | не нужно: проверка отчёта клиента по сети |
| CarFeel.start | crash.gd | готово |

## shared/Car/Impact → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| flat | crash_rules.gd | готово |
| rightOf | crash_rules.gd | готово |
| Impact.zone | crash_rules.gd | готово |
| inside | crash_rules.gd | готово |
| edge | crash_rules.gd | готово |
| Impact.touching | crash_rules.gd | готово |
| Impact.side | crash_rules.gd | готово |
| Impact.near | crash_rules.gd | не нужно: предсказание на кадр вперёд в crash.gd |
| Impact.contact | crash_rules.gd | готово |
| after | crash_rules.gd | готово |
| exchange | crash_rules.gd | готово |
| Impact.resolve | crash_rules.gd | готово |
| Impact.wall | crash_rules.gd | готово |
| Impact.depth | crash_rules.gd | готово |

## shared/Car/Dents → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| Dents.parse | crash_rules.gd | не нужно: строка атрибута для сети |
| Dents.rng | crash_rules.gd | готово |
| Dents.anchor | crash_rules.gd | готово |
| Dents.patches | crash_rules.gd | готово |
| depthOf | crash_rules.gd | готово |
| Dents.door | crash_rules.gd | готово |
| Dents.lid | crash_rules.gd | готово |
| Dents.corner | crash_rules.gd | готово |
| Dents.glass | crash_rules.gd | готово |
| Dents.lampOut | crash_rules.gd | готово |
| Dents.frame | crash_rules.gd | готово |
| Dents.press | crash_rules.gd | готово |

## server/Services/DamageService → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| DamageService.depth | crash.gd | готово |
| DamageService.merge | crash.gd | готово |
| DamageService.apply | crash.gd | готово |
| put | crash.gd | готово |
| DamageService.front | crash.gd | готово |
| DamageService.observed | crash.gd | не нужно: сеть |
| DamageService.accept | crash.gd | не нужно: сеть |
| encode | — (пакеты не нужны) | не нужно |
| publish | crash.gd | не нужно: сеть |
| DamageService.hit | crash.gd | готово |
| DamageService.report | crash.gd | не нужно: сеть |
| DamageService.repair | crash.gd | готово |
| DamageService.hits | crash.gd | готово |
| DamageService.sample | crash.gd | готово |
| DamageService.start | crash.gd | готово |

## client/Crash/Crash.client → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| change | crash.gd | не нужно: слежение за атрибутом |
| attribute | crash.gd | не нужно: слежение за атрибутом |
| part | crash.gd | готово |
| paintOf | crash.gd | готово |
| bend | crash.gd | готово |
| doorsAndLids | crash.gd | готово |
| cracks | crash.gd | готово |
| glass | crash.gd | готово |
| glassAndLamps | crash.gd | готово |
| crumple | crash.gd | готово |
| dentMesh | crash.gd | готово |
| burst | crash.gd | готово |
| myCar | crash.gd | готово |
| feel | crash.gd | готово |
| clear | crash.gd | готово |
| draw | crash.gd | готово |

## shared/RoadGraph → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| key | road_graph.gd | готово |
| RoadGraph.load | road_graph.gd | готово |
| RoadGraph.nearestLink | road_graph.gd | готово |
| RoadGraph.nearest | road_graph.gd | готово |
| RoadGraph.laneOffset | road_graph.gd | готово |
| RoadGraph.laneCount | road_graph.gd | готово |
| RoadGraph.lanePoint | road_graph.gd | готово |
| RoadGraph.exits | road_graph.gd | готово |
| RoadGraph.phaseAt | road_graph.gd | готово |

## shared/RoadGraphTraffic → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| phaseNow | traffic_core.gd | готово |
| Traffic.light | traffic_core.gd | готово |
| Traffic.walk | traffic_core.gd | готово |
| Traffic.new | traffic_core.gd | готово |
| find | traffic_core.gd | готово |
| junction | traffic_core.gd | готово |
| key | traffic_core.gd | готово |
| ends | traffic_core.gd | готово |
| setback | traffic_core.gd | готово |
| span | traffic_core.gd | готово |
| lanePos | traffic_core.gd | готово |
| bezier | traffic_core.gd | готово |
| makeTurn | traffic_core.gd | готово |
| choose | traffic_core.gd | готово |
| extend | traffic_core.gd | готово |
| register | traffic_core.gd | готово |
| unregister | traffic_core.gd | готово |
| place | traffic_core.gd | готово |
| Traffic.add | traffic_core.gd | готово |
| release | traffic_core.gd | готово |
| Traffic.remove | traffic_core.gd | готово |
| leader | traffic_core.gd | готово |
| pointAhead | traffic_core.gd | готово |
| obstacleGap | traffic_core.gd | готово |
| compatible | traffic_core.gd | готово |
| mayEnter | traffic_core.gd | готово |
| overlaps | traffic_core.gd | готово |
| separated | traffic_core.gd | готово |
| hitAfter | traffic_core.gd | готово |
| Traffic.step | traffic_core.gd | готово |
| Traffic.route | traffic_core.gd | готово |
| k | traffic_core.gd | готово |

## shared/RoadGraphSignals → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| Signals.near | traffic.gd | готово |

## shared/RoadGraphSignalData → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | traffic.gd | готово |

## shared/RoadGraphPacket → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| Packet.encode | — (пакеты не нужны) | не нужно |
| Packet.decode | — (пакеты не нужны) | не нужно |

## shared/RoadMap → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | traffic.gd | готово |

## server/Services/TrafficService → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| flat | traffic.gd | готово |
| yawOf | traffic.gd | готово |
| TrafficService.near | traffic.gd | готово |
| TrafficService.nearest | traffic.gd | готово |
| TrafficService.get | traffic.gd | готово |
| TrafficService.remove | traffic.gd | готово |
| TrafficService.steal | traffic.gd | готово |
| TrafficService.rammed | traffic.gd | готово |
| TrafficService.walkAllowed | traffic.gd | готово |
| threat | traffic.gd | готово |
| template | traffic.gd | готово |
| TrafficService.promote | traffic.gd | готово |
| TrafficService.quiet | traffic.gd | готово |
| TrafficService.isQuiet | traffic.gd | готово |
| TrafficService.retarget | traffic.gd | готово |
| cellKey | traffic.gd | готово |
| indexSpots | traffic.gd | готово |
| pickLink | traffic.gd | готово |
| pickModel | traffic.gd | готово |
| TrafficService.clear | traffic.gd | готово |
| inView | traffic.gd | готово |
| seen | traffic.gd | готово |
| trySpawn | traffic.gd | готово |
| TrafficService.dispatch | traffic.gd | готово |
| removeOld | traffic.gd | готово |
| forget | traffic.gd | готово |
| TrafficService.manage | traffic.gd | готово |
| TrafficService.drive | traffic.gd | готово |
| TrafficService.prepare | traffic.gd | готово |
| cleanPromoted | traffic.gd | готово |
| makeModels | traffic.gd | готово |
| TrafficService.start | traffic.gd | готово |
| remote | — (RemoteEvent) | не нужно |

## client/Traffic.client → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| makeView | traffic.gd | готово |
| dropView | traffic.gd | готово |
| addSignal | traffic.gd | готово |
| makePost | traffic.gd | готово |
| part | traffic.gd | готово |
| buildOwn | traffic.gd | готово |
| light | traffic.gd | готово |
| updateSignals | traffic.gd | готово |

## Чего нет по сравнению со старой игрой

- мягкий грунт (SOFT): у столкновений города нет материала;
- замирание кадра 0,05 с при сильном ударе;
- клаксон и поворот передних колёс у копий потока.

Статус «готово» проставлен по разделам и задачам 20–26, не построчной сверкой каждой функции.
