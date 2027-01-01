extends Node
## Люди в такси игрока: ждут у дороги, машут, садятся, говорят, выходят или убегают без оплаты.
## Заказ, деньги и виды заказов ведёт taxi.gd, здесь только человек. Сажает people.ride, ходит и пугается как обычный житель.
## Номер поездки = номер человека (у туристов: первого из двух). Метры и м/с.

signal seated(id: int) ## все сели, можно ехать
signal left(id: int) ## вышел у цели
signal ran_away(id: int) ## вместо left: выскочил и убежал, не заплатил
signal lost(id: int) ## до цели не доедет: сбили, испугался и убежал, машина исчезла
signal upset(id: int) ## пьяного укачало: ехали резко

const G := preload("res://scripts/cars/road_graph.gd")
const Words := preload("res://scripts/game/words.gd")
const S := U.STUD

# ===== что можно крутить =====
const CURB := 1.5 ## м от края дороги: здесь ждёт (ближе только перед стеной)
const STOP_IN := 1.3 ## м от края дороги внутрь: метка такси, середина кузова
const SEE := 60.0 ## м: увидел такси и машет
const CALL := 25.0 ## м: кричит «Сюда!»
const WAVE_EVERY := 4.5 ## с
const BOARD_FAR := 20.0 ## м: к машине дальше этого сам не пойдёт
const STOPPED := 1.0 ## м/с: медленнее машина считается стоящей
const PACE := 2.2 ## м/с: идёт к машине
const BOARD_MOST := 9.0 ## с: не дошёл до двери, садится сразу (taxi.gd ждёт 12)
const PATIENT := 2 ## столько раз стерпит, что толкнули или напугали до посадки
const SHAKEN_FOR := 3.0 ## с: приходит в себя; столько же ждём запоздалый испуг от того же случая
const SCARED := ["Fall", "Flee", "Cower", "HandsUp", "Fight", "Report"]
const HURT := ["Fall", "Fight"] ## задели его самого; остальной испуг (чужая авария, гудок) проходит молча
const OUT_GAP := 0.1 ## с между двумя выходящими: оба выходят, пока водитель не тронулся
const GET_IN := 0.6 ## с у открытой двери, прежде чем сесть
const CHAT := [16.0, 30.0] ## с между фразами в пути
const SAY_GAP := 4.0 ## с: чаще не говорит
const HONEST := 3 ## первые поездки за игру никто не убегает
const RUN_CHANCE := {simple = 0.06, hurry = 0.0, drunk = 0.2, tourists = 0.0, follow = 0.1}
const SHAKE := 8.0 ## м/с²: резче этого пьяного мутит. Полный тормоз S 6,4, пробел 8,4, спокойный поворот до 8,4
const SICK := 5.0 ## м/с: столько резкости терпит, потом upset
const SICK_REST := 15.0 ## с до следующего раза
const LEAD_FAR := 150.0 ## м: дальше за машиной не видно
const LEAD_WARN := 100.0
const LEAD_LOST := 15.0 ## с дальше LEAD_FAR: упустили
const LEAD_ROAD := [700.0, 1200.0] ## м по прямой: куда едет чужая машина
const LEAD_TRY := 20.0 ## с: столько ищем ей место на дороге
# ==============================

## кто заказывает; пусто: любой прохожий этого места. Туристы: пары
const MODELS := {hurry = [86, 17, 23, 55, 62, 113], drunk = [42, 46, 67, 72, 77, 121], tourists = [[33, 34], [104, 82], [61, 52]], follow = [18, 45, 62, 109, 113]}
const NOT_RIDERS := ["police", "guard", "medic", "fireman", "taxi", "criminal", "story"]
const ALWAYS := ["person", "police", "smoke", "bumped", "hello", "cancel", "thanks", "bad", "run", "sick", "missed", "noticed", "arrived", "here_stop"] ## говорит, даже если только что говорил
## повод -> [по-русски, по-узбекски]. Список для чтения: docs/plan7/TEXTS.md
const LINES := {
	simple = {
		here = [["Сюда, сюда!", "Такси! Я здесь!", "Это я вас жду!"], ["Bu yoqqa, bu yoqqa!", "Taksi! Men shu yerdaman!", "Men chaqirgan edim!"]],
		hello = [["Здравствуйте! Поехали.", "Добрый день, адрес у вас есть?", "Ну, с богом, поехали."], ["Assalomu alaykum! Ketdik.", "Yaxshimisiz, manzil sizda bormi?", "Qani, xudo xohlasa ketdik."]],
		chat = [["Хорошо едете, спокойно.", "Давно таксуете?", "Навои с каждым годом всё зеленее.", "Музыку можно потише? А, её и нет.", "На базаре дыни уже сладкие.", "Обычно я на автобусе, а сегодня захотелось с комфортом."],
			["Yaxshi haydaysiz, shoshmasdan.", "Anchadan beri taksidamisiz?", "Navoiy yildan-yilga yashil bo'lyapti.", "Musiqani pasaytirsangiz? E, o'zi yo'q ekan.", "Bozorda qovunlar shirin bo'libdi.", "Odatda avtobusda yuraman, bugun bir maza qilay dedim."]],
		hit = [["Осторожнее!", "Ой! Я же не дрова!", "Вы на дорогу смотрите?", "Пристегнусь-ка я."], ["Ehtiyot bo'ling!", "Voy! Men o'tin emasman-ku!", "Yo'lga qarayapsizmi?", "Kamarni taqib olay."]],
		person = [["Вы человека сбили! Остановите, я выйду!", "Стойте, там человек! Выпустите меня!"], ["Odamni urib yubordingiz! To'xtating, tushaman!", "To'xtang, u yerda odam bor! Meni tushiring!"]],
		police = [["Что вы натворили? Остановите, я выйду!", "За вами милиция! Выпустите меня!"], ["Nima qilib qo'ydingiz? To'xtating, tushaman!", "Orqangizda militsiya! Meni tushiring!"]],
		smoke = [["Мы горим! Остановите!", "Из машины дым! Выпустите меня!"], ["Yonyapmiz! To'xtating!", "Mashinadan tutun chiqyapti! Meni tushiring!"]],
		fast = [["Куда так гоните?", "Потише, я ещё пожить хочу!", "Мы взлетаем?"], ["Qayoqqa shoshyapsiz?", "Sekinroq, hali yashagim bor!", "Uchib ketyapmizmi?"]],
		late = [["Опоздали. Меня уже ждут.", "Долго едем.", "Пешком было бы быстрее."], ["Kechikdik. Meni kutib qolishdi.", "Uzoq ketyapmiz.", "Piyoda tezroq bo'lardi."]],
		bumped = [["Осторожнее! Я же тут стою!"], ["Ehtiyot bo'ling! Men shu yerdaman!"]],
		cancel = [["А ехать кто будет?", "Ладно, поймаю другого.", "Вот тебе и такси."], ["Kim olib boradi endi?", "Mayli, boshqasini topaman.", "Taksi deganlari shu ekan-da."]],
		near = [["Почти приехали."], ["Yetib keldik hisob."]],
		here_stop = [["Вот здесь, остановите.", "Мне у того дома."], ["Shu yerda to'xtating.", "Menga anavi uyning oldida."]],
		thanks = [["Спасибо, отлично доехали!", "Вот это водитель! Держите.", "Лёгкой вам дороги!"], ["Rahmat, zo'r keldik!", "Mana bu haydovchi! Oling.", "Yo'lingiz oq bo'lsin!"]],
		bad = [["Больше с вами не поеду.", "Доехали, и на том спасибо.", "Жаловаться буду!"], ["Boshqa siz bilan yurmayman.", "Yetib keldik, shunisiga ham shukr.", "Shikoyat qilaman!"]],
		run = [["Кошелёк дома забыл! Пока!", "Потом отдам!", "Лови ветер, шеф!"], ["Hamyonim uyda qolibdi! Xayr!", "Keyin beraman!", "Shamolni quvib yet, usta!"]],
	},
	hurry = {
		here = [["Быстрее, быстрее!", "Ну где вы ездите!"], ["Tezroq, tezroq!", "Qayerda yuribsiz axir!"]],
		hello = [["Гоните! У меня встреча!", "Опаздываю, выручайте!"], ["Bosing! Uchrashuvim bor!", "Kechikyapman, qutqaring!"]],
		chat = [["Начальник меня съест.", "А короче дороги нет?", "Ещё успеваем, да?", "Побежать бы, да туфли жалко."], ["Boshlig'im meni yeydi.", "Qisqaroq yo'l yo'qmi?", "Hali ulguramiz-a?", "O'zim yugurardim-u, tuflimga achinaman."]],
		fast = [["Вот так, вот так!", "Ещё быстрее можно?"], ["Mana shunday, mana shunday!", "Yana tezroq bo'ladimi?"]],
		late = [["Всё, опоздали...", "Встреча уже началась!"], ["Bo'ldi, kechikdim...", "Uchrashuv boshlanib ketdi!"]],
		thanks = [["Успели! Вы волшебник!", "Минута в минуту, спасибо!"], ["Ulgurdim! Siz sehrgarsiz!", "Daqiqama-daqiqa, rahmat!"]],
		bad = [["Опоздали. Спасибо вам большое.", "Встреча без меня прошла."], ["Kechikdim. Katta rahmat sizga.", "Uchrashuv mensiz o'tdi."]],
	},
	drunk = {
		here = [["О! Такси! Или два такси?", "Братишка, сюда!"], ["O! Taksi! Yoki ikkita taksimi?", "Ukajon, bu yoqqa!"]],
		hello = [["Домой! Только не тряси.", "Свадьба была, вай! Поехали."], ["Uyga! Faqat silkitma.", "To'y bo'ldi, vay! Ketdik."]],
		chat = [["Дома почему-то едут, а мы стоим.", "Ты хороший человек. Я сразу понял.", "Хочешь, спою?", "А я танцевал лучше жениха!", "Плов был... ух, какой плов."],
			["Uylar yuryapti-yu, biz turibmiz.", "Sen yaxshi odamsan. Darrov bildim.", "Xohlasang, qo'shiq aytaman?", "Men kuyovdan yaxshi raqsga tushdim!", "Osh bo'ldi... uh, qanday osh."]],
		hit = [["Ой, качает!", "Это корабль или такси?"], ["Voy, chayqalyapti!", "Bu kemami yo taksimi?"]],
		sick = [["Не тряси, мне плохо!", "Ой, потише... мутит.", "Останови землю, я сойду."], ["Silkitma, mazam yo'q!", "Voy, sekinroq... ko'nglim aynidi.", "Yerni to'xtat, tushaman."]],
		thanks = [["Брат! Дай обниму! Ладно, просто держи.", "Довёз как на облаке!"], ["Uka! Kel, quchoqlay! Mayli, ol.", "Bulutda kelganday bo'ldim!"]],
		bad = [["Меня всего растрясло.", "На верблюде мягче."], ["Ichim ag'dar-to'ntar bo'ldi.", "Tuyada yumshoqroq."]],
		run = [["Деньги? Какие деньги? Я полетел!", "Я птица!"], ["Pul? Qanaqa pul? Men uchdim!", "Men qushman!"]],
	},
	tourists = {
		here = [["Алло! Такси! Мы тут!", "Извините, вы свободны?"], ["Allo! Taksi! Biz shu yerdamiz!", "Kechirasiz, bo'shmisiz?"]],
		hello = [["Нам туда, где красиво!", "Покажите нам город!"], ["Bizga chiroyli joy kerak!", "Bizga shaharni ko'rsating!"]],
		chat = [["Смотри, какой дом! Снимай!", "А что это за улица?", "Какое тут синее небо!", "Мы ещё плов не пробовали.", "Батарея садится, а я всё снимаю."],
			["Qara, qanday uy! Suratga ol!", "Bu qaysi ko'cha?", "Osmon qanday ko'k ekan!", "Biz hali osh yeb ko'rmadik.", "Batareya tugayapti, men esa suratga olyapman."]],
		hit = [["Это такая традиция?", "Ой, фото смазалось!"], ["Bu shunaqa odatmi?", "Voy, surat xira chiqdi!"]],
		near = [["Вот это место, как на картинке!"], ["Mana o'sha joy, rasmdagidek!"]],
		here_stop = [["Остановите, хотим фото!"], ["To'xtating, suratga tushamiz!"]],
		thanks = [["Очень красиво, спасибо!", "Всем друзьям расскажем!"], ["Juda chiroyli, rahmat!", "Hamma do'stlarga aytamiz!"]],
		bad = [["Красиво, но страшно.", "Обратно пойдём пешком."], ["Chiroyli, lekin qo'rqinchli.", "Orqaga piyoda ketamiz."]],
	},
	follow = {
		here = [["Скорее, она сейчас уедет!", "Сюда, быстро!"], ["Tezroq, hozir ketib qoladi!", "Bu yoqqa, tez!"]],
		hello = [["За той машиной! Не спрашивайте.", "Видите машину впереди? За ней."], ["Anavi mashina ortidan! So'ramang.", "Oldindagi mashinani ko'ryapsizmi? O'shaning ortidan."]],
		chat = [["Держитесь подальше, но не теряйте.", "Интересно, куда это он...", "Делайте вид, что просто едем.", "Такое только в кино бывает."],
			["Uzoqroq turing, lekin yo'qotmang.", "Qiziq, qayoqqa ketyapti...", "Shunchaki ketayotgandek bo'ling.", "Bunaqasini faqat kinoda ko'rganman."]],
		far = [["Уходит! Прибавьте!", "Я его почти не вижу!"], ["Ketib qolyapti! Tezroq!", "Uni deyarli ko'rmayapman!"]],
		missed = [["Упустили... Остановите здесь.", "Всё, ушёл."], ["Qochirib yubordik... Shu yerda to'xtating.", "Bo'ldi, ketdi."]],
		noticed = [["Зачем вы его задели? Он нас увидел!", "Всё, слежка окончена."], ["Nega unga tegdingiz? Bizni ko'rib qoldi!", "Bo'ldi, kuzatuv tugadi."]],
		arrived = [["Приехал! Так вот где он бывает. Остановите.", "Стоит! Высадите меня здесь."], ["Keldi! Mana qayerga qatnar ekan. To'xtating.", "To'xtadi! Meni shu yerda tushiring."]],
		thanks = [["Вы бы в сыщики пошли!", "Никому ни слова. Спасибо!"], ["Izquvar bo'lsangiz bo'lardi!", "Hech kimga bir so'z ham aytmang. Rahmat!"]],
		bad = [["Сыщик из вас так себе.", "Лучше бы я пешком."], ["Izquvarligingiz unchalik emas ekan.", "Piyoda yurganim yaxshi edi."]],
	},
}


class Ride extends RefCounted:
	var id := 0
	var kind := "simple"
	var members: Array = [] ## [{id, seat, door: Vector3}]
	var state := "wait" ## wait, board, sit, out
	var spot := Vector3.ZERO ## где ждёт
	var stop := Vector3.ZERO ## где встать такси: на дороге напротив
	var road := Vector3.ZERO ## куда смотрит
	var car: Car = null
	var side := 1.0 ## с какой стороны машины дверь: 1 справа
	var walking := false
	var time := 0.0 ## с: осталось дойти до двери или до следующего выходящего
	var wave := 0.0
	var called := false
	var chat := 8.0
	var said_at := -INF
	var last := {} ## повод -> номер прошлой фразы
	var goal := Vector3.ZERO
	var runs := false
	var bothered := 0 ## сколько раз задели или напугали, пока ждал и садился
	var shaken_until := -INF
	var friend := false ## знакомый клиент: зовёт по имени и без оплаты не убегает
	var name := "" ## имя из заказа: под ним говорит от посадки до высадки
	# пьяный
	var vel := Vector3.ZERO
	var sick := 0.0
	var sick_rest := 4.0
	# «за той машиной»
	var lead := -1
	var lead_at: Variant = null ## где она сейчас; null: ещё нет или уже не нужна
	var verdict := "" ## "done": доехали, "fail": упустили или задели
	var lead_time := 0.0
	var warn_at := 0.0


var game: Game
var _rides := {} ## id -> Ride
var _served := 0
var _clock := 0.0
var _acc := 0.0


func start() -> void:
	var people := game.sys("people")
	if people:
		people.despawned.connect(_on_gone)
		people.stimulus.connect(_on_stimulus)


# ---------- что зовёт taxi.gd ----------

## человек встаёт у края дороги рядом с pos; 0: не вышло
func call_at(pos: Vector3, kind := "simple", model := 0) -> int:
	var people := game.sys("people")
	var brain := game.sys("brain")
	if people == null or brain == null:
		return 0
	var place_ := roadside(pos)
	var space: PhysicsDirectSpaceState3D = people.get_world_3d().direct_space_state
	var up := Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(place_.kerb + up, place_.pos + place_.out * 0.4 + up, Layers.CITY)
	var wall := space.intersect_ray(q)
	if not wall.is_empty(): # за краем дороги стена: встаёт перед ней
		place_.pos = place_.kerb + place_.out * maxf(0.0, _flat(wall.position, place_.kerb) - 0.4)
	var models := [model] if model > 0 else _models(kind, place_.pos)
	var r := Ride.new()
	r.kind = kind if LINES.has(kind) else "simple"
	r.spot = place_.pos
	r.stop = place_.stop
	r.road = place_.road
	for i in models.size():
		var id: int = people.spawn(models[i], r.spot + place_.along * 0.9 * i, {keep = true})
		if id == 0:
			continue
		people.face(id, r.road)
		brain.direct(id, true) # сам не гуляет, но от машин отскакивает и драки боится
		r.members.append({id = id, seat = -1, door = Vector3.ZERO})
	if r.members.is_empty():
		return 0
	r.id = r.members[0].id
	_rides[r.id] = r
	return r.id


## имя из заказа (зовёт taxi.gd): один пассажир, одно имя
func name_ride(id: int, text: String) -> void:
	if _rides.has(id):
		_rides[id].name = text


func spot(id: int) -> Vector3:
	return _rides[id].spot if _rides.has(id) else Vector3.INF


func stop_at(id: int) -> Vector3:
	return _rides[id].stop if _rides.has(id) else Vector3.INF


## это знакомый клиент (зовёт taxi.gd сразу после call_at)
func befriend(id: int) -> void:
	if _rides.has(id):
		_rides[id].friend = true


## пассажир приходит в себя после толчка или испуга: taxi.gd не торопит с посадкой
func shaken(id: int) -> bool:
	var r: Ride = _rides.get(id)
	return r != null and _clock < r.shaken_until


## машина подъехала. false: такого пассажира нет или в машине негде сесть
func board(id: int, car: Car) -> bool:
	var r: Ride = _rides.get(id)
	if r == null or car == null or r.state not in ["wait", "board"]:
		return false
	if r.state == "board" and r.car == car:
		return true
	if _free_seats(car, 1.0).is_empty():
		return false
	r.car = car
	r.walking = false
	r.state = "board"
	return true


## выходит, как только машина встанет, и идёт к pos (honest: не убежит). Ещё не сел или отменили на ходу: просто отпустить
func leave(id: int, pos: Vector3, honest := false) -> void:
	var r: Ride = _rides.get(id)
	if r == null:
		return
	var moving := is_instance_valid(r.car) and r.car.linear_velocity.length() > STOPPED * 2.0
	if r.state in ["wait", "board"] or not is_instance_valid(r.car) or (moving and (r.last.has("cancel") or r.state == "out")): # это отмена
		_let_go(r)
		return
	if r.state == "out":
		return
	_drop_lead(r)
	r.state = "out"
	r.goal = pos
	r.time = 0.0
	_served += 1
	r.runs = not honest and not r.friend and _served > HONEST and not r.last.has("cancel") and randf() < RUN_CHANCE[r.kind]


## отмена из любого состояния, без сигналов
func cancel(id: int) -> void:
	var r: Ride = _rides.get(id)
	if r:
		_let_go(r)


func say(id: int, reason: String) -> void:
	if reason == "chat":
		var talk := game.sys("ride_talk")
		if talk and talk.has_method("talking") and talk.talking():
			return
	var r: Ride = _rides.get(id)
	var hud := game.sys("hud")
	var people := game.sys("people")
	if r == null or hud == null or people == null:
		return
	if reason == "hello" and r.last.has("hello"):
		return
	if reason == "hello":
		var talk := game.sys("ride_talk")
		if talk and talk.has_method("greets") and talk.greets(id): # иначе приветствий два подряд
			r.last[reason] = 0
			return
	if reason == "cancel" and r.verdict == "fail": # уже сказал, что упустили
		r.last[reason] = 0
		return
	if reason not in ALWAYS and _clock - r.said_at < SAY_GAP:
		return
	var list: Array = LINES[r.kind].get(reason, LINES.simple.get(reason, []))
	var n: Variant = people.get_npc(id)
	if list.is_empty() or n == null:
		return
	var texts: Array = list[1 if Words.uz else 0]
	if reason == "here" and r.friend:
		texts = ["Aziz, shu yerdaman!" if Words.uz else "Азиз, я здесь!"]
	var i := randi() % texts.size()
	if i == r.last.get(reason, -1): # не повторять прошлую
		i = (i + 1) % texts.size()
	r.last[reason] = i
	r.said_at = _clock
	hud.say(r.name if r.name != "" else str(PersonMesh.data(n.model).name).get_slice(" ", 0), texts[i])


## где машина, за которой едем; null: заказ не такой, она ещё не появилась или уже не нужна
func target(id: int) -> Variant:
	return _rides[id].lead_at if _rides.has(id) else null


## «за той машиной»: "" едем, "done" доехали, "fail" упустили или задели
func verdict(id: int) -> String:
	return _rides[id].verdict if _rides.has(id) else ""


## цель туристов: край дороги у места для фото, near..far метров от from по прямой; INF: такого нет
func place(from: Vector3, near: float, far: float) -> Vector3:
	return _place("photo", from, near, far)


# ---------- место у дороги ----------

## {pos: где стоять, road: середина дороги, along: вдоль неё, stop: где встать машине, kerb: край дороги, out: от дороги}
static func roadside(at: Vector3) -> Dictionary:
	var found: Dictionary = G.nearest_link(at / S)
	if found.is_empty():
		return {pos = at, road = at + Vector3.FORWARD, along = Vector3.RIGHT, stop = at, kerb = at, out = Vector3.ZERO}
	var l: Dictionary = G.links[found.link]
	var a: Vector3 = G.nodes[l.a].pos
	var b: Vector3 = G.nodes[l.b].pos
	var u: Vector3 = (b - a) / l.len
	var right := Vector3(-u.z, 0, u.x)
	var margin := minf(0.5, 12.0 / S / l.len) # не на самом перекрёстке
	var axis := a.lerp(b, clampf(found.t, margin, 1.0 - margin))
	var side := -1.0 if (at / S - axis).dot(right) < 0.0 else 1.0
	var edge: float = (l.fwd + l.back) * l.w / 2.0
	if l.fwd > 0 and l.back > 0: # справа полосы по ходу, слева встречные
		edge = l.median / 2.0 + (l.fwd if side > 0.0 else l.back) * l.w
	var kerb := (axis + right * side * edge) * S
	var p := kerb + right * side * CURB
	var stop := (axis + right * side * maxf(0.0, edge - STOP_IN / S)) * S
	FootGraph.ensure()
	var node := FootGraph.nearest(p)
	if node:
		p.y = FootGraph.pos[node].y
	kerb.y = p.y
	return {pos = p, road = Vector3(axis.x * S, p.y, axis.z * S), along = u, stop = stop, kerb = kerb, out = right * side}


func _place(kind: String, from: Vector3, near: float, far: float) -> Vector3:
	Poi.ensure()
	var fit := []
	for p: Dictionary in Poi.points:
		if p.kind != kind:
			continue
		var d := _flat(p.pos, from)
		if d >= near and d <= far:
			var found: Dictionary = G.nearest_link(p.pos / S)
			if not found.is_empty() and found.dist * S < 60.0:
				fit.append(p.pos)
	return Vector3.INF if fit.is_empty() else roadside(fit.pick_random()).pos


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _models(kind: String, at: Vector3) -> Array:
	var people := game.sys("people")
	var known: Array = MODELS.get(kind, [])
	if not known.is_empty():
		var pick: Variant = known.pick_random()
		return pick if pick is Array else [pick]
	var id := 0
	for i in 12:
		id = NpcZones.pick_model(at, people.hour())
		if id and PersonMesh.data(id).role not in NOT_RIDERS and not people.near(at, 60.0).any(func(n: Variant) -> bool: return n.model == id):
			return [id]
	return [42] # ночью бывают только охрана и таксисты: обычный горожанин


# ---------- ход ----------

func _physics_process(dt: float) -> void:
	if not game.is_ready:
		return
	_clock += dt
	_acc += dt
	if _acc < 0.1 or _rides.is_empty():
		return
	var passed := minf(_acc, 0.25)
	_acc = 0.0
	for r: Ride in _rides.values():
		if not is_instance_valid(r.car):
			r.car = null
		match r.state:
			"wait": _wait(r, passed)
			"board": _board(r, passed)
			"sit": _sit(r, passed)
			"out": _out(r, passed)


## житель готов слушаться: болтовню и ворчание прерываем, прыжок и падение ждём
func _calm(n: Variant) -> bool:
	n.needs.social = 0.0 # с прохожими не заговаривает
	if n.state in ["Talk", "Job", "Argue", "Watch"]:
		game.sys("brain").force(n.id, "Walk")
	return n.state == "Walk"


## лежит без сознания или исчез: поездки нет. Сбили с ног или полез драться: встаёт, ворчит и всё равно едет,
## но не больше PATIENT раз. Просто испугался рядом: молча возвращается. true: сейчас ему не до поездки
func _broken(r: Ride) -> bool:
	var people := game.sys("people")
	var busy := false
	for m: Dictionary in r.members:
		var n: Variant = people.get_npc(m.id)
		if n == null or (n.seat < 0 and n.state == "Down"):
			_lose(r)
			return true
		if n.seat >= 0:
			continue
		if n.state in SCARED:
			if n.state in HURT and _clock >= r.shaken_until and not _bother(r, 1):
				return true
			r.shaken_until = maxf(r.shaken_until, _clock + 0.5)
			if n.state != "Fall": # упал: сначала встанет сам
				people.stop(m.id)
				game.sys("brain").force(m.id, "Walk")
		busy = busy or n.state in ["Fall", "Stagger", "Dodge"]
	busy = busy or _clock < r.shaken_until
	if busy and r.walking: # шёл к двери: потом пойдёт заново
		r.walking = false
		for m: Dictionary in r.members:
			if people.get_npc(m.id).seat < 0:
				people.stop(m.id)
	return busy


## ещё один раз задели; false: терпение кончилось, пассажир ушёл
func _bother(r: Ride, stars: int) -> bool:
	r.bothered += 1
	if r.bothered > PATIENT:
		_lose(r)
		return false
	r.shaken_until = _clock + SHAKEN_FOR
	say(r.id, "bumped")
	var talk := game.sys("ride_talk")
	if talk and talk.has_method("bothered"):
		talk.bothered(stars)
	return true


## удар самого игрока до посадки
func _on_stimulus(kind: String, _pos: Vector3, data: Dictionary) -> void:
	if kind != "hit" or data.get("source", {}).get("kind") != "player":
		return
	var id: int = data.get("victim", {}).get("id", 0)
	for r: Ride in _rides.values():
		if r.state in ["wait", "board"] and r.members.any(func(m: Dictionary) -> bool: return m.id == id):
			_bother(r, 2)
			return


func _wait(r: Ride, dt: float) -> void:
	if _broken(r):
		return
	var people := game.sys("people")
	var enter := game.sys("enter")
	var car: Car = enter.car_of_player() if enter else null
	var away := _flat(car.global_position, r.spot) if car else INF
	r.wave -= dt
	var wave := away < SEE and r.wave <= 0.0
	if wave:
		r.wave = WAVE_EVERY
	if away < CALL and not r.called:
		r.called = true
		say(r.id, "here")
	for i in r.members.size():
		var id: int = r.members[i].id
		var n: Variant = people.get_npc(id)
		if not _calm(n) or people.moving(id):
			continue
		if _flat(n.pos, r.spot) > 2.5: # отскочил от машины: возвращается
			people.move_to(id, [r.spot], PACE)
			continue
		people.face(id, car.global_position if away < SEE else r.road)
		if away >= SEE:
			if n.anim != "phone" and i == 0: # пока ждёт, смотрит в телефон
				people.play(id, "phone")
		elif n.anim == "phone" or wave:
			people.play(id, "wave")


## свободные места, сначала задние с нужной стороны
func _free_seats(car: Car, side: float) -> Array:
	var people := game.sys("people")
	var out := range(car.seats.size()).filter(func(i: int) -> bool: return not car.seats[i].driver and not people.seat_taken(car, i))
	out.sort_custom(func(a: int, b: int) -> bool:
		var p: Vector3 = car.seats[a].pos
		var q: Vector3 = car.seats[b].pos
		return p.z * 10.0 + p.x * side > q.z * 10.0 + q.x * side)
	return out


## точка у двери места seat; стена с той стороны: просто рядом с кузовом
func _door_spot(car: Car, seat: int, side: float) -> Vector3:
	var enter := game.sys("enter")
	var at: Variant = enter.door_spot(car, seat, side) if enter else null
	if at != null:
		return at
	return car.to_global(Vector3(side * (car.half.x + 0.4), -car.height, car.seats[seat].pos.z))


func _board(r: Ride, dt: float) -> void:
	if _broken(r):
		return
	if r.car == null:
		r.state = "wait"
		return
	var people := game.sys("people")
	var leader: Variant = people.get_npc(r.id)
	if r.car.linear_velocity.length() > STOPPED or (not r.walking and _flat(r.car.global_position, leader.pos) > BOARD_FAR):
		if r.walking: # тронулась из-под носа
			r.walking = false
			for m: Dictionary in r.members:
				m.erase("opened")
				if people.get_npc(m.id).seat < 0:
					people.stop(m.id)
		r.wave -= dt
		if r.wave <= 0.0 and leader.seat < 0 and _calm(leader):
			r.wave = WAVE_EVERY
			people.face(r.id, r.car.global_position)
			people.play(r.id, "wave")
		return
	if not r.walking and not _go(r):
		return
	r.time -= dt
	var sat := 0
	for m: Dictionary in r.members:
		var n: Variant = people.get_npc(m.id)
		if n.seat >= 0:
			sat += 1
			continue
		if m.has("opened"): # дверь открыта: наклонился и садится
			if _clock - float(m.opened) >= GET_IN:
				people.ride(m.id, r.car, m.seat)
				sat += 1
		elif _flat(n.pos, m.door) < 0.8 or r.time <= 0.0:
			_open(r.car, m.seat, r.side)
			m.opened = _clock
			people.stop(m.id)
			people.face(m.id, r.car.global_position)
			people.play(m.id, "sit")
		elif _calm(n) and not people.moving(m.id): # отвлёкся или застрял: идёт прямо
			people.move_to(m.id, [m.door], _pace(r))
	if sat == r.members.size():
		r.state = "sit"
		r.vel = r.car.linear_velocity
		say(r.id, "hello")
		seated.emit(r.id)


func _pace(r: Ride) -> float:
	return {hurry = 4.0, follow = 3.4, drunk = 1.3}.get(r.kind, PACE)


## выбрать места и пойти к двери с ближней стороны
func _go(r: Ride) -> bool:
	var people := game.sys("people")
	var car := r.car
	r.side = -1.0 if car.to_local(people.get_npc(r.id).pos).x < 0.0 else 1.0
	var waiting := r.members.filter(func(m: Dictionary) -> bool: return people.get_npc(m.id).seat < 0)
	var seats := _free_seats(car, r.side)
	if seats.is_empty() and waiting.size() == r.members.size(): # пока шёл, места заняли
		r.state = "wait"
		return false
	r.time = 0.0
	for i in waiting.size():
		var m: Dictionary = waiting[i]
		if i >= seats.size(): # второму туристу места нет: остаётся гулять
			r.members.erase(m)
			_free(m.id)
			continue
		m.seat = seats[i]
		m.door = _door_spot(car, m.seat, r.side)
		var n: Variant = people.get_npc(m.id)
		if not _calm(n):
			continue
		var from := car.to_local(n.pos)
		var door := car.to_local(m.door)
		# в обход капота или багажника, как игрок
		var points: Array = game.sys("enter").path(Vector2(from.x, from.z) / S, Vector2(door.x, door.z) / S, car.half.x / S, car.half.z / S)
		var way := points.map(func(p: Vector2) -> Vector3:
			var w := car.to_global(Vector3(p.x * S, 0, p.y * S))
			return Vector3(w.x, m.door.y, w.z))
		if r.kind == "drunk": # петляет
			way.push_front(n.pos.lerp(way[0], 0.5) + (way[0] - n.pos).cross(Vector3.UP).normalized() * 0.7)
		var length := 0.0
		var at: Vector3 = n.pos
		for p: Vector3 in way:
			length += _flat(at, p)
			at = p
		r.time = maxf(r.time, length / _pace(r) + 2.0)
		people.move_to(m.id, way, _pace(r))
	r.time = clampf(r.time, 2.0, BOARD_MOST)
	r.walking = true
	return true


## дверь открылась и сама закрылась; у кого задних дверей нет, те без этого
func _open(car: Car, seat: int, side: float) -> void:
	var front: bool = car.seats[seat].pos.z < car.seats[car.driver_seat()].pos.z + 0.4
	var tag := ("" if front else "2") + ("L" if side < 0.0 else "R")
	if not car.doors.has(tag):
		return
	car.door(tag, true)
	var who := car.get_instance_id()
	get_tree().create_timer(0.7, false).timeout.connect(func() -> void:
		var same := instance_from_id(who) as Car
		if same:
			same.door(tag, false))


func _sit(r: Ride, dt: float) -> void:
	if r.car == null or _broken(r): # людей без машины уберёт people и пришлёт despawned
		return
	var speed := r.car.linear_velocity.length()
	if speed > 3.0:
		r.chat -= dt
		if r.chat <= 0.0:
			r.chat = randf_range(CHAT[0], CHAT[1])
			say(r.id, "chat")
	if r.kind == "drunk":
		_shake(r, dt)
	elif r.kind == "follow" and r.verdict == "":
		_follow(r, dt)


## резкий тормоз, разгон и поворот копятся, спокойная езда отпускает
func _shake(r: Ride, dt: float) -> void:
	var push := minf(12.0, ((r.car.linear_velocity - r.vel) * Vector3(1, 0, 1)).length() / dt)
	r.vel = r.car.linear_velocity
	r.sick_rest -= dt
	r.sick = maxf(0.0, r.sick + ((push - SHAKE) if push > SHAKE else -1.0) * dt)
	if r.sick >= SICK and r.sick_rest <= 0.0:
		r.sick = 0.0
		r.sick_rest = SICK_REST
		say(r.id, "sick")
		upset.emit(r.id)


func _out(r: Ride, dt: float) -> void:
	if r.car == null: # людей уберёт people и пришлёт despawned
		return
	r.time -= dt
	if r.time > 0.0 or r.car.linear_velocity.length() > STOPPED * 2.0:
		return
	var people := game.sys("people")
	for m: Dictionary in r.members:
		var n: Variant = people.get_npc(m.id)
		if n == null or n.seat < 0: # уже вышел
			continue
		r.time = OUT_GAP
		_step_out(r, m)
		return
	# вышли все
	_rides.erase(r.id)
	if r.runs:
		ran_away.emit(r.id)
	else:
		left.emit(r.id)


## выйти к тротуару и пойти по делам; кто не платит, бежит
func _step_out(r: Ride, m: Dictionary) -> void:
	var people := game.sys("people")
	var brain := game.sys("brain")
	var side := _out_side(r.car)
	_open(r.car, m.seat, side)
	people.unseat(m.id, _door_spot(r.car, m.seat, side))
	brain.direct(m.id, false)
	if r.runs:
		say(r.id, "run")
		brain.force(m.id, "Flee", {pos = r.car.global_position})
		return
	var steps := []
	if r.kind == "tourists":
		var photo: Array = Poi.find("photo", r.goal, 80.0)
		if not photo.is_empty():
			steps = [{op = "goto", pos = photo[0].pos}, {op = "face", yaw = photo[0].yaw}, {op = "play", anim = "photo", time = 5}, {op = "wait", time = 6}]
	if steps.is_empty():
		var node := FootGraph.nearest(r.goal)
		steps = [{op = "goto", pos = FootGraph.pos[node] if node else r.goal}]
	people.get_npc(m.id).objective = {kind = "ride", steps = steps}


## с какой стороны тротуар ближе
func _out_side(car: Car) -> float:
	var curb: Vector3 = roadside(car.global_position).pos
	return -1.0 if car.to_local(curb).x < 0.0 else 1.0


# ---------- «за той машиной» ----------

func _follow(r: Ride, dt: float) -> void:
	var traffic := game.sys("traffic")
	var registry := game.sys("registry")
	if traffic == null or registry == null:
		_end_follow(r, true, "arrived")
		return
	r.lead_time += dt
	if r.lead < 0: # раз в секунду ищем ей место впереди
		if r.lead_time >= LEAD_TRY:
			_end_follow(r, true, "arrived")
		elif int(r.lead_time) != int(r.lead_time - dt):
			var goal := _place("door", r.car.global_position, LEAD_ROAD[0], LEAD_ROAD[1])
			if goal == Vector3.INF:
				goal = _place("home", r.car.global_position, LEAD_ROAD[0], LEAD_ROAD[1])
			if goal != Vector3.INF:
				r.lead = traffic.lead(r.car.global_position, -r.car.global_basis.z, goal)
			if r.lead >= 0:
				r.lead_time = 0.0
		return
	var e: Dictionary = registry.get_one(r.lead)
	if e.is_empty(): # поток убрал её сам (затор вне кадра)
		var close: bool = r.lead_at != null and _flat(r.lead_at, r.car.global_position) <= LEAD_FAR
		_end_follow(r, close, "arrived" if close else "missed")
		return
	r.lead_at = e.pos
	if e.real: # задели: из копии стала настоящей и встала
		_end_follow(r, false, "noticed")
		return
	var far := _flat(e.pos, r.car.global_position)
	if far <= LEAD_FAR:
		r.lead_time = 0.0
		if traffic.get_car(r.lead).get("arrived", false):
			_end_follow(r, true, "arrived")
		elif far > LEAD_WARN and _clock >= r.warn_at:
			r.warn_at = _clock + 15.0
			say(r.id, "far")
	elif r.lead_time >= LEAD_LOST:
		_end_follow(r, false, "missed")


func _end_follow(r: Ride, ok: bool, reason: String) -> void:
	r.verdict = "done" if ok else "fail"
	_drop_lead(r)
	say(r.id, reason)


func _drop_lead(r: Ride) -> void:
	r.lead_at = null
	if r.lead >= 0:
		var traffic := game.sys("traffic")
		if traffic:
			traffic.dismiss(r.lead)
		r.lead = -1


# ---------- конец ----------

## дальше обычный прохожий
func _free(id: int) -> void:
	var n: Variant = game.sys("people").get_npc(id)
	if n:
		n.keep = false
		game.sys("brain").direct(id, false)


func _let_go(r: Ride) -> void:
	_rides.erase(r.id) # раньше всех: despawned ниже нас уже не касается
	_drop_lead(r)
	var people := game.sys("people")
	for m: Dictionary in r.members:
		var n: Variant = people.get_npc(m.id)
		if n == null:
			continue
		if n.seat >= 0:
			if not is_instance_valid(r.car) or r.car.linear_velocity.length() > STOPPED * 2.0: # на ходу не высадить
				people.despawn(m.id)
				continue
			people.unseat(m.id, _door_spot(r.car, m.seat, _out_side(r.car)))
		_free(m.id)


func _lose(r: Ride) -> void:
	_let_go(r)
	lost.emit(r.id)


func _on_gone(id: int) -> void:
	for r: Ride in _rides.values():
		if r.members.any(func(m: Dictionary) -> bool: return m.id == id):
			_lose(r)
			return
