# S2: перенос функций (пути от navoi-gta/src)

Статус: todo, готово, не нужно. Обновляется по мере задач 20–27.

## shared/Car/VehiclePhysics → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| share | car_physics.gd | todo |
| oppose | car_physics.gd | todo |
| VehiclePhysics.steerTarget | car_physics.gd | todo |
| VehiclePhysics.springForce | car_physics.gd | todo |
| VehiclePhysics.wheelAccel | car_physics.gd | todo |
| VehiclePhysics.loadHold | car_physics.gd | todo |
| VehiclePhysics.calmShare | car_physics.gd | todo |
| VehiclePhysics.leanArm | car_physics.gd | todo |
| VehiclePhysics.clearance | car_physics.gd | todo |
| noSkids | — (шары-опоры Roblox) | не нужно |
| findWheels | car_physics.gd | todo |
| VehiclePhysics.shape | car_physics.gd | todo |
| VehiclePhysics.new | car_physics.gd | todo |
| VehiclePhysics.calm | car_physics.gd | todo |
| cast | car_physics.gd | todo |
| VehiclePhysics.params | car_physics.gd | todo |
| VehiclePhysics.grounded | car_physics.gd | todo |
| VehiclePhysics.step | car_physics.gd | todo |
| VehiclePhysics.animate | car_physics.gd | todo |
| draw | car_physics.gd | todo |
| VehiclePhysics.lift | car_physics.gd | todo |

## shared/Car/Suspension → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| Suspension.reach | car_physics.gd | todo |
| Suspension.tyre | car_physics.gd | todo |
| Suspension.spring | car_physics.gd | todo |

## shared/Car/Handling → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| car | car_physics.gd | todo |
| soft | car_physics.gd | todo |

## shared/Car/ArcadeDrive → scripts/cars/car_physics.gd

| старая функция | новая | статус |
|---|---|---|
| approach | car_physics.gd | todo |
| ArcadeDrive.new | car_physics.gd | todo |
| params | car_physics.gd | todo |
| ArcadeDrive.onGround | car_physics.gd | todo |
| ArcadeDrive.springs | car_physics.gd | todo |
| ArcadeDrive.drive | car_physics.gd | todo |
| ArcadeDrive.animate | car_physics.gd | todo |

## car/client/CarClient.client → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| currentCar | car.gd | todo |
| pad | car.gd | todo |
| read | car.gd | todo |
| key | car.gd | todo |
| flip | car.gd | todo |
| action | car.gd | todo |
| stateOf | car.gd | todo |
| characters | car.gd | todo |

## car/client/FleetClient.client → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| current | car.gd | todo |
| stateOf | car.gd | todo |
| raysOf | car.gd | todo |
| onGround | car.gd | todo |
| driveRays | car.gd | todo |
| prompts | car.gd | todo |
| flip | car.gd | todo |
| act | car.gd | todo |
| onAction | car.gd | todo |
| seatChanged | car.gd | todo |
| bind | car.gd | todo |

## car/server/CarServer.server → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| ev | — (RemoteEvent) | не нужно |
| setDriver | car.gd | todo |
| convert | car.gd | todo |
| lights | car.gd | todo |
| phase | car.gd | todo |
| setDoor | car.gd | todo |
| outPos | car.gd | todo |
| release | car.gd | todo |
| setup | car.gd | todo |
| enter | car.gd | todo |
| allowed | car.gd | todo |
| check | car.gd | todo |

## shared/FleetInfo → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | todo |

## shared/FleetConfig → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | todo |

## shared/CarConfig → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| point | car.gd | todo |

## shared/Car/Gentra → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | car.gd | todo |

## shared/Car/DriveInput → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| DriveInput.press | car.gd | todo |
| DriveInput.throttle | car.gd | todo |
| DriveInput.steer | car.gd | todo |

## shared/Car/Walk → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| Walk.run | — (обход дерева Roblox) | не нужно |

## server/Story/CarBuild → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| one | car.gd | todo |
| CarBuild.build | car.gd | todo |

## server/Story/CarBuild_hill_suv → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | car.gd | todo |
| axle | car.gd | todo |
| helper | car.gd | todo |
| weldTo | car.gd | todo |
| label | car.gd | todo |
| addSeat | car.gd | todo |

## server/Story/CarBuild_pickup → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | car.gd | todo |
| axle | car.gd | todo |
| helper | car.gd | todo |
| weldTo | car.gd | todo |
| label | car.gd | todo |
| addSeat | car.gd | todo |

## server/Story/CarBuild_taxi → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | car.gd | todo |
| axle | car.gd | todo |
| helper | car.gd | todo |
| weldTo | car.gd | todo |
| label | car.gd | todo |
| addSeat | car.gd | todo |

## server/Story/CarBuild_tiny_car → scripts/cars/car.gd

| старая функция | новая | статус |
|---|---|---|
| hasAllParts | car.gd | todo |
| axle | car.gd | todo |
| helper | car.gd | todo |
| weldTo | car.gd | todo |
| label | car.gd | todo |
| addSeat | car.gd | todo |

## server/Services/CarSpawnService → scripts/cars/cars.gd

| старая функция | новая | статус |
|---|---|---|
| readSlots | cars.gd | todo |
| ignoreList | cars.gd | todo |
| tryRow | cars.gd | todo |
| tryRows | cars.gd | todo |
| findPlace | cars.gd | todo |
| spawnCar | cars.gd | todo |
| free | cars.gd | todo |
| occupied | cars.gd | todo |
| CarSpawnService.idleStep | cars.gd | todo |
| watch | cars.gd | todo |
| buildNew | cars.gd | todo |
| CarSpawnService.start | cars.gd | todo |

## server/Services/FleetService → scripts/cars/cars.gd

| старая функция | новая | статус |
|---|---|---|
| remote | — (RemoteEvent) | не нужно |
| humanoidOf | cars.gd | todo |
| moveDoor | cars.gd | todo |
| setMassless | — (массы частей Roblox) | не нужно |
| driverSeat | cars.gd | todo |
| park | cars.gd | todo |
| paintStop | cars.gd | todo |
| leave | cars.gd | todo |
| exitSpot | cars.gd | todo |
| enter | cars.gd | todo |
| phase | cars.gd | todo |
| exit | cars.gd | todo |
| movePods | cars.gd | todo |
| show | cars.gd | todo |
| setLights | cars.gd | todo |
| moveRoof | cars.gd | todo |
| show | cars.gd | todo |
| setupTailgate | cars.gd | todo |
| check | cars.gd | todo |
| adapt | cars.gd | todo |
| door | cars.gd | todo |
| seated | cars.gd | todo |
| left | cars.gd | todo |
| hip | cars.gd | todo |
| request | cars.gd | todo |
| getOut | cars.gd | todo |
| setup | cars.gd | todo |
| FleetService.start | cars.gd | todo |

## shared/Car/Extras → scripts/cars/car_extras.gd

| старая функция | новая | статус |
|---|---|---|
| Extras.hasSiren | car_extras.gd | todo |
| Extras.flashAt | car_extras.gd | todo |
| Extras.canSiren | car_extras.gd | todo |
| Extras.flash | car_extras.gd | todo |
| addPrompt | car_extras.gd | todo |
| setup | car_extras.gd | todo |
| Extras.start | car_extras.gd | todo |

## shared/Car/CarSounds → scripts/cars/car_extras.gd

| старая функция | новая | статус |
|---|---|---|
| loop | car_extras.gd | todo |
| set | car_extras.gd | todo |
| CarSounds.update | car_extras.gd | todo |

## server/Services/EnterMachine → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| after | enter.gd | todo |
| go | enter.gd | todo |
| EnterMachine.start | enter.gd | todo |
| EnterMachine.finished | enter.gd | todo |
| EnterMachine.step | enter.gd | todo |
| EnterMachine.path | enter.gd | todo |
| EnterMachine.route | enter.gd | todo |
| EnterMachine.abandon | enter.gd | todo |
| EnterMachine.driver | enter.gd | todo |
| EnterMachine.releases | enter.gd | todo |
| EnterMachine.canStart | enter.gd | todo |
| EnterMachine.canJackPlayer | enter.gd | todo |
| EnterMachine.canJackTraffic | enter.gd | todo |
| EnterMachine.bailDamage | enter.gd | todo |
| EnterMachine.fighting | enter.gd | todo |

## server/Services/EnterService → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| soft | enter.gd | todo |
| fighting | enter.gd | todo |
| victimOf | enter.gd | todo |
| parts | enter.gd | todo |
| chassisOf | enter.gd | todo |
| setMassless | — (массы частей Roblox) | не нужно |
| prompt | enter.gd | todo |
| isDriver | enter.gd | todo |
| EnterService.leave | enter.gd | todo |
| doorSpot | enter.gd | todo |
| walkPoints | enter.gd | todo |
| world | enter.gd | todo |
| tween | enter.gd | todo |
| facing | enter.gd | todo |
| pull | enter.gd | todo |
| settle | enter.gd | todo |
| run | enter.gd | todo |
| EnterService.enter | enter.gd | todo |
| reachable | enter.gd | todo |
| EnterService.cancel | enter.gd | todo |
| unseat | enter.gd | todo |
| EnterService.exit | enter.gd | todo |
| EnterService.bail | enter.gd | todo |
| EnterService.eject | enter.gd | todo |
| EnterService.put | enter.gd | todo |
| EnterService.ride | enter.gd | todo |
| EnterService.jackTraffic | enter.gd | todo |
| start | enter.gd | todo |
| EnterService.register | enter.gd | todo |

## client/EnterClient.client → scripts/cars/enter.gd

| старая функция | новая | статус |
|---|---|---|
| inCar | enter.gd | todo |
| isExit | enter.gd | todo |

## client/CarCamera.client → scripts/cars/game_camera.gd

| старая функция | новая | статус |
|---|---|---|
| currentCar | game_camera.gd | todo |
| showHidden | game_camera.gd | todo |
| restore | game_camera.gd | todo |
| toggle | game_camera.gd | todo |

## shared/Car/CarFeel → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| Connect | crash.gd | todo |
| CarFeel.crash | crash.gd | todo |
| CarFeel.isBreakableName | crash.gd | todo |
| CarFeel.canMark | crash.gd | todo |
| CarFeel.kick | crash.gd | todo |
| CarFeel.jolt | crash.gd | todo |
| CarFeel.before | crash.gd | todo |
| record | crash.gd | todo |
| isCar | crash.gd | todo |
| massOf | crash.gd | todo |
| bodyOf | crash.gd | todo |
| throw | crash.gd | todo |
| around | crash.gd | todo |
| remote | — (RemoteEvent) | не нужно |
| propKnock | crash.gd | todo |
| propOf | crash.gd | todo |
| partsOf | crash.gd | todo |
| ahead | crash.gd | todo |
| listen | crash.gd | todo |
| crashAhead | crash.gd | todo |
| CarFeel.predict | crash.gd | todo |
| knock | crash.gd | todo |
| mark | crash.gd | todo |
| weigh | crash.gd | todo |
| roll | crash.gd | todo |
| driverOf | crash.gd | todo |
| send | crash.gd | todo |
| fresh | crash.gd | todo |
| onReport | crash.gd | todo |
| CarFeel.start | crash.gd | todo |

## shared/Car/Impact → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| flat | crash.gd | todo |
| rightOf | crash.gd | todo |
| Impact.zone | crash.gd | todo |
| inside | crash.gd | todo |
| edge | crash.gd | todo |
| Impact.touching | crash.gd | todo |
| Impact.side | crash.gd | todo |
| Impact.near | crash.gd | todo |
| Impact.contact | crash.gd | todo |
| after | crash.gd | todo |
| exchange | crash.gd | todo |
| Impact.resolve | crash.gd | todo |
| Impact.wall | crash.gd | todo |
| Impact.depth | crash.gd | todo |

## shared/Car/Dents → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| Dents.parse | crash.gd | todo |
| Dents.rng | crash.gd | todo |
| Dents.anchor | crash.gd | todo |
| Dents.patches | crash.gd | todo |
| depthOf | crash.gd | todo |
| Dents.door | crash.gd | todo |
| Dents.lid | crash.gd | todo |
| Dents.corner | crash.gd | todo |
| Dents.glass | crash.gd | todo |
| Dents.lampOut | crash.gd | todo |
| Dents.frame | crash.gd | todo |
| Dents.press | crash.gd | todo |

## server/Services/DamageService → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| DamageService.depth | crash.gd | todo |
| DamageService.merge | crash.gd | todo |
| DamageService.apply | crash.gd | todo |
| put | crash.gd | todo |
| DamageService.front | crash.gd | todo |
| DamageService.observed | crash.gd | todo |
| DamageService.accept | crash.gd | todo |
| encode | — (пакеты не нужны) | не нужно |
| publish | crash.gd | todo |
| DamageService.hit | crash.gd | todo |
| DamageService.report | crash.gd | todo |
| DamageService.repair | crash.gd | todo |
| DamageService.hits | crash.gd | todo |
| DamageService.sample | crash.gd | todo |
| DamageService.start | crash.gd | todo |

## client/Crash/Crash.client → scripts/cars/crash.gd

| старая функция | новая | статус |
|---|---|---|
| change | crash.gd | todo |
| attribute | crash.gd | todo |
| part | crash.gd | todo |
| paintOf | crash.gd | todo |
| bend | crash.gd | todo |
| doorsAndLids | crash.gd | todo |
| cracks | crash.gd | todo |
| glass | crash.gd | todo |
| glassAndLamps | crash.gd | todo |
| crumple | crash.gd | todo |
| dentMesh | crash.gd | todo |
| burst | crash.gd | todo |
| myCar | crash.gd | todo |
| feel | crash.gd | todo |
| clear | crash.gd | todo |
| draw | crash.gd | todo |

## shared/RoadGraph → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| key | traffic.gd | todo |
| RoadGraph.load | traffic.gd | todo |
| RoadGraph.nearestLink | traffic.gd | todo |
| RoadGraph.nearest | traffic.gd | todo |
| RoadGraph.laneOffset | traffic.gd | todo |
| RoadGraph.laneCount | traffic.gd | todo |
| RoadGraph.lanePoint | traffic.gd | todo |
| RoadGraph.exits | traffic.gd | todo |
| RoadGraph.phaseAt | traffic.gd | todo |

## shared/RoadGraphTraffic → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| phaseNow | traffic.gd | todo |
| Traffic.light | traffic.gd | todo |
| Traffic.walk | traffic.gd | todo |
| Traffic.new | traffic.gd | todo |
| find | traffic.gd | todo |
| junction | traffic.gd | todo |
| key | traffic.gd | todo |
| ends | traffic.gd | todo |
| setback | traffic.gd | todo |
| span | traffic.gd | todo |
| lanePos | traffic.gd | todo |
| bezier | traffic.gd | todo |
| makeTurn | traffic.gd | todo |
| choose | traffic.gd | todo |
| extend | traffic.gd | todo |
| register | traffic.gd | todo |
| unregister | traffic.gd | todo |
| place | traffic.gd | todo |
| Traffic.add | traffic.gd | todo |
| release | traffic.gd | todo |
| Traffic.remove | traffic.gd | todo |
| leader | traffic.gd | todo |
| pointAhead | traffic.gd | todo |
| obstacleGap | traffic.gd | todo |
| compatible | traffic.gd | todo |
| mayEnter | traffic.gd | todo |
| overlaps | traffic.gd | todo |
| separated | traffic.gd | todo |
| hitAfter | traffic.gd | todo |
| Traffic.step | traffic.gd | todo |
| Traffic.route | traffic.gd | todo |
| k | traffic.gd | todo |

## shared/RoadGraphSignals → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| Signals.near | traffic.gd | todo |

## shared/RoadGraphSignalData → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | traffic.gd | todo |

## shared/RoadGraphPacket → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| Packet.encode | — (пакеты не нужны) | не нужно |
| Packet.decode | — (пакеты не нужны) | не нужно |

## shared/RoadMap → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| (только данные) | traffic.gd | todo |

## server/Services/TrafficService → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| flat | traffic.gd | todo |
| yawOf | traffic.gd | todo |
| TrafficService.near | traffic.gd | todo |
| TrafficService.nearest | traffic.gd | todo |
| TrafficService.get | traffic.gd | todo |
| TrafficService.remove | traffic.gd | todo |
| TrafficService.steal | traffic.gd | todo |
| TrafficService.rammed | traffic.gd | todo |
| TrafficService.walkAllowed | traffic.gd | todo |
| threat | traffic.gd | todo |
| template | traffic.gd | todo |
| TrafficService.promote | traffic.gd | todo |
| TrafficService.quiet | traffic.gd | todo |
| TrafficService.isQuiet | traffic.gd | todo |
| TrafficService.retarget | traffic.gd | todo |
| cellKey | traffic.gd | todo |
| indexSpots | traffic.gd | todo |
| pickLink | traffic.gd | todo |
| pickModel | traffic.gd | todo |
| TrafficService.clear | traffic.gd | todo |
| inView | traffic.gd | todo |
| seen | traffic.gd | todo |
| trySpawn | traffic.gd | todo |
| TrafficService.dispatch | traffic.gd | todo |
| removeOld | traffic.gd | todo |
| forget | traffic.gd | todo |
| TrafficService.manage | traffic.gd | todo |
| TrafficService.drive | traffic.gd | todo |
| TrafficService.prepare | traffic.gd | todo |
| cleanPromoted | traffic.gd | todo |
| makeModels | traffic.gd | todo |
| TrafficService.start | traffic.gd | todo |
| remote | — (RemoteEvent) | не нужно |

## client/Traffic.client → scripts/cars/traffic.gd

| старая функция | новая | статус |
|---|---|---|
| makeView | traffic.gd | todo |
| dropView | traffic.gd | todo |
| addSignal | traffic.gd | todo |
| makePost | traffic.gd | todo |
| part | traffic.gd | todo |
| buildOwn | traffic.gd | todo |
| light | traffic.gd | todo |
| updateSignals | traffic.gd | todo |
