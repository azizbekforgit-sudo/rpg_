-- ЭКОНОМИКА NAVOI GTA: только данные, без кода. Все суммы в сумах, в тысячах, как в Узбекистане.
-- Деньги, покупки и сохранение делает ваш EconomyService. Как это должно работать, написано в PASSPORT.md.
return {
	id = "economy",
	round_to = 1000, -- каждую посчитанную сумму (такси, чаевые, повтор, тюнинг, больница) округлять до тысячи
	start = 100000, -- деньги нового игрока

	-- Главы. reward: за первую победу. Повтор: reward * replay
	replay = 0.3,
	chapters = {
		{ id = "chapter_one", reward = 500000 },
		{ id = "chapter_two", reward = 800000 },
		{ id = "chapter_three", reward = 1000000 },
		{ id = "chapter_four", reward = 1300000 },
		{ id = "chapter_five", reward = 1600000 },
		{ id = "chapter_six", reward = 3000000 },
	},

	-- Городские миссии. after: после какой главы доступны. Любые missions_needed из четырёх открывают следующую главу
	missions_needed = 3,
	missions = {
		{ id = "birthday", after = 1, reward = 250000, ru = "Забытый день рождения", uz = "Unutilgan tug'ilgan kun" },
		{ id = "osh", after = 1, reward = 250000, ru = "Не пролей плов", uz = "Osh to'kilmasin" },
		{ id = "fire", after = 1, reward = 250000, ru = "Пожар!", uz = "Yong'in!" },
		{ id = "race", after = 1, reward = 250000, ru = "Такси против гонщиков", uz = "Taksi poygaga qarshi" },
		{ id = "black_house", after = 2, reward = 350000, ru = "Чёрный дом", uz = "Qora uy" },
		{ id = "marksman", after = 2, reward = 350000, prize_weapon = "mushak", ru = "Меткий стрелок", uz = "Mergan" },
		{ id = "old_photos", after = 2, reward = 350000, ru = "Старые фотографии", uz = "Eski suratlar" },
		{ id = "grandma_van", after = 2, reward = 350000, ru = "Бабушкин фургон", uz = "Buvimning furgoni" },
		{ id = "last_car", after = 3, reward = 450000, prize_car = "HillSUV", ru = "Последняя машина", uz = "Oxirgi mashina" },
		{ id = "wedding", after = 3, reward = 450000, ru = "Свадебный кортеж", uz = "To'y karvoni" },
		{ id = "kurash", after = 3, reward = 450000, ru = "Кураш", uz = "Kurash" },
		{ id = "desert_jump", after = 3, reward = 450000, ru = "Прыжок в пустыне", uz = "Cho'l sakrashi" },
		{ id = "night_guard", after = 4, reward = 550000, ru = "Ночной сторож", uz = "Tungi qorovul" },
		{ id = "karim_watch", after = 4, reward = 550000, ru = "Часы Карима", uz = "Karimning soati" },
		{ id = "drone", after = 4, reward = 550000, ru = "Летающий глаз", uz = "Ucharko'z" },
		{ id = "waiter", after = 4, reward = 550000, ru = "Новый официант", uz = "Yangi ofitsiant" },
		{ id = "no_lights", after = 5, reward = 650000, ru = "Без фар", uz = "Chiroqsiz" },
		{ id = "radio_tower", after = 5, reward = 650000, ru = "Радиовышка", uz = "Radio minora" },
		{ id = "shadow_debt", after = 5, reward = 650000, ru = "Долг Тени", uz = "Soyaning qarzi" },
		{ id = "last_dinner", after = 5, reward = 650000, needs_missions = 2, ru = "Последний ужин", uz = "Oxirgi kechki osh" },
	},

	-- Обычная работа, её можно повторять сколько угодно. Она всегда платит меньше, чем новые миссии
	jobs = {
		target_per_minute = 25000, -- столько в среднем должна давать любая работа, и доставка тоже
		after_story = 2, -- после главы 6 вся работа платит вдвое больше: город благодарен герою
		taxi = { base = 15000, per_stud = 4, max = 50000, tip_max = 0.5 }, -- поездка 3000 студов: 27 000 и до 13 500 чаевых. max без чаевых
		hideout = { per_enemy = 8000, cleared = 60000, again_after = 600 }, -- логово банды, again_after в секундах
	},

	-- Автосалон. after: с какой главы продаётся. id: имя машины. job_bonus: во сколько раз больше платит работа
	cars = {
		{ id = "Sedan", price = 800000, after = 1 },
		{ id = "CityCar", price = 900000, after = 1 },
		{ id = "FamilyVan", price = 900000, after = 1, job_bonus = { taxi = 1.25 } },
		{ id = "Pickup", price = 1200000, after = 1, job_bonus = { delivery = 1.25 } },
		{ id = "CargoTruck", price = 1200000, after = 2, job_bonus = { delivery = 1.5 } },
		{ id = "HillSUV", price = 1800000, after = 2 },
		{ id = "BeachCruiser", price = 2400000, after = 2 },
		{ id = "MonsterTruck", price = 3500000, after = 3 },
		{ id = "SportsCoupe", price = 5000000, after = 3 },
		{ id = "Supercar", price = 9000000, after = 4 },
	},
	prize_car_owned = 0.5, -- призовая машина уже куплена: вместо неё эта часть цены деньгами
	story_cars = {
		{ id = "Taxi", from = 0, lost_after = 3, back_after = 6 }, -- сгорает в главе 3, возвращается в конце
		{ id = "TinyCar", from = 3 }, -- подарок после главы 3, не продаётся
	},

	-- Тюнинг. cost: часть цены машины за 1, 2, 3 ступень. bonus: прибавка за каждую ступень
	tuning = {
		min_price = 60000,
		price_of_story_cars = 900000, -- у такси и TinyCar нет цены, считать от этой
		engine = { cost = { 0.10, 0.15, 0.25 }, bonus = { MaxSpeed = 0.07, Acceleration = 0.10 } },
		brakes = { cost = { 0.05, 0.08, 0.12 }, bonus = { Braking = 0.15 } },
		max_speed = 200, -- быстрее не делать никакую машину: карта не успеет загрузиться
		paint = 200000, -- дороже мойки (150 000)
	},

	-- Еда и защита. Ваши цены нужно умножить на 1000: чай 10 000, кофе 15 000, торт 30 000, товар 20 000, мойка 150 000
	goods = {
		{ id = "somsa", price = 15000, health = 40, ru = "Самса", uz = "Somsa" },
		{ id = "osh", price = 35000, health = 100, ru = "Плов", uz = "Osh" },
		{ id = "vest", price = 120000, extra_health = 50, ru = "Защитный жилет", uz = "Himoya nimchasi" }, -- до первого падения
	},

	house = { price = 4000000, after = 1 }, -- отдых бесплатно, свои машины у дома, после падения просыпаешься здесь без платы

	-- Потери. part: часть денег, max: не больше, keep: эти деньги не трогать никогда
	-- За одно падение или арест берётся только одна плата. Во время главы или миссии платы нет
	hospital = { part = 0.10, max = 200000, keep = 100000 },
	arrest = { per_star = 50000, max = 250000, keep = 100000 },

	-- Оружие. ОТЛОЖЕНО: в игре пока нет оружия, поэтому таблицу не подключать
	-- Перед каждым обязательным боем сюжета патроны полные и бесплатные
	weapons_ready = false,
	weapons = { -- ammo: цена полного запаса патронов
		{ id = "burgut", price = 0, ammo = 20000, after = 2, gift = true },
		{ id = "boron", price = 0, ammo = 40000, after = 2, gift = true },
		{ id = "qoplon", price = 300000, ammo = 30000, after = 2 },
		{ id = "lochin", price = 1500000, ammo = 70000, after = 2 },
		{ id = "chaqmoq", price = 500000, ammo = 40000, after = 3 },
		{ id = "sher", price = 1000000, ammo = 60000, after = 4 },
		{ id = "yulduz", price = 2500000, ammo = 90000, after = 4 },
		{ id = "momaqaldiroq", price = 3500000, ammo = 150000, after = 5 },
		{ id = "ajdar", price = 5000000, ammo = 160000, after = 5 },
		{ id = "mushak", price = 1200000, ammo = 80000, after = 6 }, -- раньше только приз миссии marksman
	},
}
