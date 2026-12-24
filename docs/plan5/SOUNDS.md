# Звуки игры

«В игре» значит: файл лежит, код его зовёт. На слух в игре не проверено.
Файлы: `assets/sounds/<имя>`, петля `.ogg`, короткий `.wav`. Запросы: `sounds.json`, обработка: `tools/plan5_sounds.py`, голоса: `tools/plan5_voices.py`.

Эффектов 232, голосов жителей 424, реплик главы 1: 12.

| Имя | Где звучит | Длина, с | Петля | Запрос | Статус |
| --- | --- | --- | --- | --- | --- |
| step_asphalt_1 | шаги игрока и жителей | 0.13 | нет | Single footstep, leather shoe on dry asphalt, close-mic, dry, short | в игре |
| hit_1 | удар | 0.17 | нет | Single punch hitting a jacket and body, dull heavy thump, close-mic, dry | в игре |
| glass_1 | удар от 6 м/с | 0.58 | нет | Car window glass shattering, sharp bright transient, pieces falling on asphalt | в игре |
| engine_sedan_idle | мотор: класс кузова и обороты | 5.7 | да | Sedan car petrol engine idling, steady constant rpm, exterior close-mic, no other sounds | в игре |
| birds | днём у деревьев | 5.7 | да | Park birds chirping in daytime, sparrows, calm, no people, no traffic | в игре |
| step_asphalt_2 | шаги игрока и жителей | 0.13 | нет | Single footstep, shoe on dry asphalt, slight grit, close-mic, dry | в игре |
| step_asphalt_3 | шаги игрока и жителей | 0.13 | нет | Single footstep, sneaker on asphalt road, soft, close-mic, dry | в игре |
| step_asphalt_4 | шаги игрока и жителей | 0.12 | нет | Single footstep, shoe heel on asphalt, firm, close-mic, dry | в игре |
| step_asphalt_5 | шаги игрока и жителей | 0.19 | нет | Single footstep, shoe on asphalt with a little sand, close-mic, dry | в игре |
| step_tile_1 | шаги игрока и жителей | 0.11 | нет | Single footstep, shoe on stone paving tile, clean tap, close-mic | в игре |
| step_tile_2 | шаги игрока и жителей | 0.13 | нет | Single footstep, shoe on ceramic tile, light tap, close-mic | в игре |
| step_tile_3 | шаги игрока и жителей | 0.08 | нет | Single footstep, shoe on granite slab, firm heel, close-mic | в игре |
| step_tile_4 | шаги игрока и жителей | 0.32 | нет | Single footstep, sneaker on paving stones, soft tap, close-mic | в игре |
| step_tile_5 | шаги игрока и жителей | 0.14 | нет | Single footstep, shoe on concrete tile, short dull tap, close-mic | в игре |
| step_grass_1 | шаги игрока и жителей | 0.26 | нет | Single footstep on short grass, soft rustle, close-mic, dry | в игре |
| step_grass_2 | шаги игрока и жителей | 0.32 | нет | Single footstep on dry grass, light crunch, close-mic, dry | в игре |
| step_grass_3 | шаги игрока и жителей | 0.32 | нет | Single footstep on lawn and soil, muffled, close-mic, dry | в игре |
| step_grass_4 | шаги игрока и жителей | 0.29 | нет | Single footstep on thick grass, gentle swish, close-mic, dry | в игре |
| step_grass_5 | шаги игрока и жителей | 0.32 | нет | Single footstep on earth with grass, soft thud, close-mic, dry | в игре |
| step_wood_1 | шаги игрока и жителей | 0.11 | нет | Single footstep, shoe on wooden floor, hollow tap, close-mic | в игре |
| step_wood_2 | шаги игрока и жителей | 0.07 | нет | Single footstep, shoe on wooden planks, warm knock, close-mic | в игре |
| step_wood_3 | шаги игрока и жителей | 0.1 | нет | Single footstep, shoe on parquet, light tap, close-mic | в игре |
| step_wood_4 | шаги игрока и жителей | 0.1 | нет | Single footstep, shoe on wooden deck, dull knock, close-mic | в игре |
| step_wood_5 | шаги игрока и жителей | 0.09 | нет | Single footstep, shoe on old wooden board, tiny creak, close-mic | в игре |
| run_asphalt_1 | бег | 0.15 | нет | Single running footstep, sneaker slapping asphalt, hard, close-mic, dry | в игре |
| run_asphalt_2 | бег | 0.17 | нет | Single running footstep, shoe pushing off asphalt, gritty, close-mic, dry | в игре |
| run_asphalt_3 | бег | 0.15 | нет | Single running footstep on asphalt, heavy landing, close-mic, dry | в игре |
| run_tile_1 | бег | 0.14 | нет | Single running footstep on stone tile, hard slap, close-mic | в игре |
| run_tile_2 | бег | 0.12 | нет | Single running footstep on paving slabs, heavy tap, close-mic | в игре |
| run_tile_3 | бег | 0.11 | нет | Single running footstep on granite, sharp heel, close-mic | в игре |
| run_grass_1 | бег | 0.26 | нет | Single running footstep on grass, heavy rustle, close-mic, dry | в игре |
| run_grass_2 | бег | 0.11 | нет | Single running footstep on dry grass and soil, thud and crunch, close-mic, dry | в игре |
| run_grass_3 | бег | 0.15 | нет | Single running footstep on lawn, fast swish and thump, close-mic, dry | в игре |
| run_wood_1 | бег | 0.13 | нет | Single running footstep on wooden floor, loud hollow knock, close-mic | в игре |
| run_wood_2 | бег | 0.15 | нет | Single running footstep on wooden planks, heavy knock, close-mic | в игре |
| run_wood_3 | бег | 0.18 | нет | Single running footstep on parquet, firm knock, close-mic | в игре |
| swing_1 | замах | 0.11 | нет | Fast punch swing whoosh, short, airy, no impact | в игре |
| swing_2 | замах | 0.07 | нет | Quick arm swing whoosh, light, short, no impact | в игре |
| swing_3 | замах | 0.23 | нет | Leg kick swing whoosh, lower, short, no impact | в игре |
| swing_4 | замах | 0.08 | нет | Sleeve and fist whoosh through air, very short, no impact | в игре |
| hit_2 | удар | 0.08 | нет | Single body punch, dull thump on jacket, close-mic, dry | в игре |
| hit_3 | удар | 0.36 | нет | Single punch to the shoulder, short meaty smack, close-mic, dry | в игре |
| hit_4 | удар | 0.2 | нет | Single slap punch, tight smack, close-mic, dry | в игре |
| hit_5 | удар | 0.11 | нет | Single punch to the stomach, low soft thump, close-mic, dry | в игре |
| block_1 | блок | 0.07 | нет | Forearm blocking a punch, short dull knock, close-mic, dry | в игре |
| block_2 | блок | 0.11 | нет | Arm block, cloth and bone tap, close-mic, dry | в игре |
| block_3 | блок | 0.13 | нет | Two forearms clashing, short hard thud, close-mic, dry | в игре |
| cloth_1 | бег, посадка, уклонение | 0.7 | нет | Jacket cloth rustle, one short move, close-mic | в игре |
| cloth_2 | бег, посадка, уклонение | 0.49 | нет | Trousers fabric rustle, one short move, close-mic | в игре |
| cloth_3 | бег, посадка, уклонение | 0.7 | нет | Coat sleeve rustle, quick, close-mic | в игре |
| cloth_4 | бег, посадка, уклонение | 0.7 | нет | Clothing swish while turning, short, close-mic | в игре |
| door_open_1 | двери машин | 0.18 | нет | Car door opening, latch click and light creak, exterior | в игре |
| door_open_2 | двери машин | 0.48 | нет | Car door handle and latch, door swings open, exterior | в игре |
| door_close_1 | двери машин | 0.18 | нет | Car door closing, solid thunk, exterior | в игре |
| door_close_2 | двери машин | 0.23 | нет | Car door slammed shut, heavy thunk, exterior | в игре |
| door_close_3 | двери машин | 0.25 | нет | Small car door closing, light tinny thunk, exterior | в игре |
| ui_click_1 | кнопки | 0.18 | нет | User interface button click, soft, clean, very short | в игре |
| ui_click_2 | кнопки | 0.11 | нет | User interface tap, light, woody, very short | в игре |
| ui_goal_1 | новая цель | 0.55 | нет | New objective notification, two soft rising bell notes, clean | в игре |
| ui_mark_1 | новая метка | 0.5 | нет | Map marker set, one bright soft ping, clean | в игре |
| land_1 | приземление | 0.23 | нет | Person landing on both feet after a jump, shoes on asphalt, thud, close-mic | в игре |
| land_2 | приземление | 0.7 | нет | Person landing after a jump, soft knees, dull double thud, close-mic | в игре |
| land_3 | приземление | 0.31 | нет | Heavy landing on feet from height, shoes and cloth, close-mic | в игре |
| jump_1 | прыжок | 0.39 | нет | Person jumping up, shoes push off, cloth rustle, no voice, close-mic | в игре |
| jump_2 | прыжок | 0.21 | нет | Jump take-off, quick shoe scuff and fabric swish, no voice, close-mic | в игре |
| hit_heavy_1 | удар, сбивший с ног; наезд | 0.2 | нет | Single very heavy punch, deep low impact, body thump, close-mic | в игре |
| hit_heavy_2 | удар, сбивший с ног; наезд | 0.3 | нет | Single powerful kick to the body, deep thud, cloth, close-mic | в игре |
| fall_1 | падение | 0.4 | нет | Human body falling on asphalt, dull thud, cloth, no voice | в игре |
| fall_2 | падение | 0.36 | нет | Person collapsing to the ground, soft double thud, no voice | в игре |
| fall_3 | падение | 0.1 | нет | Body dropping on stone pavement, heavy thud, no voice | в игре |
| crash_light_1 | удар до 4,5 м/с | 0.13 | нет | Light car bump, bumper tap, short dull plastic knock | в игре |
| crash_light_2 | удар до 4,5 м/с | 0.36 | нет | Minor car collision, small metal and plastic crunch, short | в игре |
| crash_light_3 | удар до 4,5 м/с | 0.43 | нет | Slow parking crash, dull bumper hit, short | в игре |
| crash_light_4 | удар до 4,5 м/с | 0.52 | нет | Light side scrape bump between two cars, short metal knock | в игре |
| crash_mid_1 | удар 4,5–10 м/с | 0.66 | нет | Medium car crash, metal crunch and bumper cracking, one impact | в игре |
| crash_mid_2 | удар 4,5–10 м/с | 0.74 | нет | Car hitting a wall at city speed, metal crumple, one impact | в игре |
| crash_mid_3 | удар 4,5–10 м/с | 0.23 | нет | Two cars colliding, solid metal bang and crunch, one impact | в игре |
| glass_2 | удар от 6 м/с | 0.69 | нет | Car headlight glass breaking, small sharp shatter | в игре |
| glass_3 | удар от 6 м/с | 1.03 | нет | Car windshield cracking and shattering, falling glass bits | в игре |
| prop_bench_1 | сбитый предмет | 0.33 | нет | Wooden park bench smashed by a car, planks cracking | в игре |
| prop_bench_2 | сбитый предмет | 0.89 | нет | Wooden bench breaking and tumbling on pavement | в игре |
| prop_bin_1 | сбитый предмет | 0.36 | нет | Metal trash bin knocked over, hollow clang, rolling | в игре |
| prop_bin_2 | сбитый предмет | 0.21 | нет | Metal litter bin hit hard, clang and rattle on asphalt | в игре |
| prop_bin_3 | сбитый предмет | 0.57 | нет | Street trash can tumbling, tinny bangs | в игре |
| prop_pole_1 | сбитый предмет | 1.45 | нет | Metal lamp post hit by a car, deep ringing clang | в игре |
| prop_pole_2 | сбитый предмет | 0.35 | нет | Steel pole struck hard and bending, metallic groan and clang | в игре |
| prop_tree_1 | сбитый предмет | 0.32 | нет | Small tree trunk snapping, wood crack and leaves rustle | в игре |
| prop_tree_2 | сбитый предмет | 0.15 | нет | Car hitting a tree, wood crack, branches shaking | в игре |
| horn_mini_1 | клавиша G; водитель, если стоишь перед ним 3 с | 0.34 | нет | Small city car horn, one short high beep, exterior | в игре |
| horn_sedan_1 | клавиша G; водитель, если стоишь перед ним 3 с | 0.33 | нет | Sedan car horn, one short honk, exterior | в игре |
| horn_sedan_2 | клавиша G; водитель, если стоишь перед ним 3 с | 0.52 | нет | Sedan car horn, two quick honks, exterior | в игре |
| horn_truck_1 | клавиша G; водитель, если стоишь перед ним 3 с | 0.44 | нет | Truck air horn, one short deep blast, exterior | в игре |
| start_petrol_1 | игрок сел за руль | 1.47 | нет | Petrol car engine starting, starter motor crank then engine catches | в игре |
| start_petrol_2 | игрок сел за руль | 1.41 | нет | Small car engine start, short starter whirr and catch | в игре |
| start_truck_1 | игрок сел за руль | 1.6 | нет | Diesel truck engine starting, heavy slow crank and rumble | в игре |
| start_electric_1 | игрок сел за руль | 1.54 | нет | Electric car power on, soft futuristic hum rising, gentle chime | в игре |
| brake_1 | торможение с 32 км/ч | 0.41 | нет | Car brakes squealing while stopping, short, tyres on asphalt | в игре |
| brake_2 | торможение с 32 км/ч | 0.51 | нет | Car braking hard, short tyre chirp and brake squeal | в игре |
| brake_air_1 | грузовик и пожарная встали | 0.64 | нет | Truck air brake release, pressurised hiss | в игре |
| blinker_1 | медленный поворот | 1.6 | нет | Car turn signal indicator ticking inside the cabin, steady tick tock | в игре |
| money_1 | деньги | 1.05 | нет | Paper money counted quickly, soft banknote flutter | в игре |
| money_2 | деньги | 1.48 | нет | Handful of coins and banknotes received, short bright jingle | в игре |
| star_1 | звезда розыска | 0.96 | нет | Police alert sting, one tense low synth hit with a short rise | в игре |
| dog_1 | дворы | 0.97 | нет | Medium dog barking twice, outdoor yard | в игре |
| dog_2 | дворы | 0.65 | нет | Big dog barking once, distant, outdoor | в игре |
| dog_3 | дворы | 0.95 | нет | Small dog barking three times, outdoor | в игре |
| radio_1 | полиция рядом, новая звезда | 0.79 | нет | Police radio squelch, short static burst and beep, no words | в игре |
| radio_2 | полиция рядом, новая звезда | 0.35 | нет | Walkie-talkie click and static hiss, no words | в игре |
| radio_3 | полиция рядом, новая звезда | 1.23 | нет | Radio dispatcher noise, muffled unintelligible chatter with static | в игре |
| sigh_m_1 | игрок остановился после бега; спор жителей | 1.6 | нет | Man sighing, tired exhale, close-mic | в игре |
| sigh_m_2 | игрок остановился после бега; спор жителей | 1.26 | нет | Man breathing out after running, one deep breath, close-mic | в игре |
| sigh_f_1 | игрок остановился после бега; спор жителей | 0.92 | нет | Woman sighing, tired exhale, close-mic | в игре |
| sigh_f_2 | игрок остановился после бега; спор жителей | 1.39 | нет | Woman breathing out after running, one deep breath, close-mic | в игре |
| gasp_m_1 | человека толкнули, машина рядом | 0.3 | нет | Man gasping, startled, short inhale, close-mic | в игре |
| gasp_m_2 | человека толкнули, машина рядом | 0.5 | нет | Man startled, short surprised oh, close-mic | в игре |
| gasp_f_1 | человека толкнули, машина рядом | 1.45 | нет | Woman gasping, startled, short inhale, close-mic | в игре |
| gasp_f_2 | человека толкнули, машина рядом | 0.56 | нет | Woman startled, short surprised oh, close-mic | в игре |
| laugh_m_1 | разговор жителей | 0.95 | нет | Man chuckling, short friendly laugh, close-mic | в игре |
| laugh_m_2 | разговор жителей | 1.6 | нет | Man laughing out loud, short, close-mic | в игре |
| laugh_f_1 | разговор жителей | 1.45 | нет | Woman giggling, short friendly laugh, close-mic | в игре |
| laugh_f_2 | разговор жителей | 1.6 | нет | Woman laughing out loud, short, close-mic | в игре |
| pain_m_1 | удар по человеку | 0.91 | нет | Man grunting in pain, short, hit in the body, close-mic | в игре |
| pain_m_2 | удар по человеку | 1.28 | нет | Man pain groan, short ugh, close-mic | в игре |
| pain_m_3 | удар по человеку | 0.5 | нет | Man short pained ow, close-mic | в игре |
| pain_m_4 | удар по человеку | 0.94 | нет | Young man pain grunt, breath knocked out, close-mic | в игре |
| pain_f_1 | удар по человеку | 0.36 | нет | Woman pain grunt, short, close-mic | в игре |
| pain_f_2 | удар по человеку | 0.37 | нет | Woman short pained ow, close-mic | в игре |
| pain_f_3 | удар по человеку | 1.58 | нет | Woman pain gasp, breath knocked out, close-mic | в игре |
| crash_heavy_1 | удар от 10 м/с | 1.17 | нет | Violent high speed car crash, huge metal crunch, glass and debris falling | в игре |
| crash_heavy_2 | удар от 10 м/с | 1.36 | нет | Heavy car wreck impact, deep bang, crumpling steel, parts scattering | в игре |
| crash_heavy_3 | удар от 10 м/с | 1.39 | нет | Massive head-on car collision, low boom, metal tearing, glass rain | в игре |
| scrape_1 | удар вскользь на ходу | 2.14 | нет | Car body scraping along a concrete wall, harsh metal screech | в игре |
| scrape_2 | удар вскользь на ходу | 2.32 | нет | Metal dragging on asphalt, grinding scrape with sparks | в игре |
| success_1 | задание пройдено | 0.99 | нет | Mission complete, short warm uplifting chime of bells and plucked strings | в игре |
| fail_1 | провал | 1.66 | нет | Mission failed, short low descending two-note tone, soft | в игре |
| phone_1 | экран | 1.31 | нет | Mobile phone ringtone, simple melodic marimba ring, two rings | файл готов; нет: звонков в игре нет, `sounds.screen("phone")` |
| scream_m_1 | паника | 1.68 | нет | Man screaming in panic, outdoor, one scream | в игре |
| scream_m_2 | паника | 0.95 | нет | Man shouting in fear, outdoor, one long aah | в игре |
| scream_f_1 | паника | 2.43 | нет | Woman screaming in panic, outdoor, one scream | в игре |
| scream_f_2 | паника | 2.31 | нет | Woman shrieking in fear, outdoor, one short shriek | в игре |
| gun_burgut_shot_1 | оружие | 0.13 | нет | Single 9mm pistol shot, crisp crack, outdoor, short tail | файл готов; нет: оружие в игре не подключено |
| gun_burgut_shot_2 | оружие | 0.31 | нет | Single light pistol shot, snappy, outdoor, short tail | файл готов; нет: оружие в игре не подключено |
| gun_burgut_shot_3 | оружие | 0.22 | нет | Single pistol shot, dry punchy crack, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_boron_shot_1 | оружие | 0.81 | нет | Single pump shotgun blast, deep boom, outdoor, short tail | файл готов; нет: оружие в игре не подключено |
| gun_boron_shot_2 | оружие | 0.86 | нет | Single shotgun shot, heavy wide bang, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_boron_shot_3 | оружие | 0.73 | нет | Single 12 gauge blast, low thump and crack, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_qoplon_shot_1 | оружие | 0.71 | нет | Single heavy revolver shot, loud booming crack, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_qoplon_shot_2 | оружие | 0.65 | нет | Single magnum revolver shot, thick bang, outdoor, short tail | файл готов; нет: оружие в игре не подключено |
| gun_qoplon_shot_3 | оружие | 0.68 | нет | Single large calibre revolver shot, sharp and deep, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_lochin_shot_1 | оружие | 1.08 | нет | Single sniper rifle shot, huge crack with long echo, outdoor | файл готов; нет: оружие в игре не подключено |
| gun_lochin_shot_2 | оружие | 0.34 | нет | Single bolt action rifle shot, supersonic crack, distant echo | файл готов; нет: оружие в игре не подключено |
| gun_lochin_shot_3 | оружие | 1.0 | нет | Single high power rifle shot, massive bang, rolling echo | файл готов; нет: оружие в игре не подключено |
| gun_chaqmoq_shot_1 | оружие | 1.49 | нет | Single submachine gun shot, light tight pop, outdoor, very short | файл готов; нет: оружие в игре не подключено |
| gun_chaqmoq_shot_2 | оружие | 0.5 | нет | Single small automatic gun shot, quick snappy tick, outdoor, very short | файл готов; нет: оружие в игре не подключено |
| gun_chaqmoq_shot_3 | оружие | 0.72 | нет | Single compact SMG round, dry light crack, very short | файл готов; нет: оружие в игре не подключено |
| gun_sher_shot_1 | оружие | 0.31 | нет | Single assault rifle shot, tight hard crack, outdoor, short | файл готов; нет: оружие в игре не подключено |
| gun_sher_shot_2 | оружие | 0.27 | нет | Single automatic rifle round, punchy bang, outdoor, short | файл готов; нет: оружие в игре не подключено |
| gun_sher_shot_3 | оружие | 0.38 | нет | Single rifle shot, medium calibre, sharp, outdoor, short | файл готов; нет: оружие в игре не подключено |
| gun_yulduz_shot_1 | оружие | 0.61 | нет | Star ray gun shot, bright sparkling laser zap, playful, short | файл готов; нет: оружие в игре не подключено |
| gun_yulduz_shot_2 | оружие | 0.57 | нет | Magic star blaster shot, shimmering chime zap, short | файл готов; нет: оружие в игре не подключено |
| gun_yulduz_shot_3 | оружие | 1.17 | нет | Toy laser gun shot, glittering descending zap, short | файл готов; нет: оружие в игре не подключено |
| gun_ajdar_shot_1 | оружие | 0.32 | нет | Single minigun round, heavy fast thud crack, very short | файл готов; нет: оружие в игре не подключено |
| gun_ajdar_shot_2 | оружие | 0.33 | нет | Single heavy machine gun shot, deep mechanical bang, very short | файл готов; нет: оружие в игре не подключено |
| gun_ajdar_shot_3 | оружие | 0.48 | нет | Single rotary cannon shot, thick metallic crack, very short | файл готов; нет: оружие в игре не подключено |
| gun_mushak_shot_1 | оружие | 1.43 | нет | Firework launcher shot, hollow tube thump and whistle | файл готов; нет: оружие в игре не подключено |
| gun_mushak_shot_2 | оружие | 0.09 | нет | Firework mortar launch, deep pop and fizz | файл готов; нет: оружие в игре не подключено |
| gun_mushak_shot_3 | оружие | 0.36 | нет | Confetti cannon shot, airy thump and crackle | файл готов; нет: оружие в игре не подключено |
| gun_momaqaldiroq_shot_1 | оружие | 0.59 | нет | Rocket launcher firing, loud whoosh and thump | файл готов; нет: оружие в игре не подключено |
| gun_momaqaldiroq_shot_2 | оружие | 1.3 | нет | Rocket launch, explosive ignition and roaring whoosh | файл готов; нет: оружие в игре не подключено |
| gun_momaqaldiroq_shot_3 | оружие | 1.13 | нет | Shoulder rocket fired, heavy blast of air, hissing trail | файл готов; нет: оружие в игре не подключено |
| gun_burgut_reload_1 | оружие | 0.94 | нет | Pistol reload, magazine out, magazine in, slide rack, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_boron_reload_1 | оружие | 0.18 | нет | Pump shotgun reload, shells pushed in, one pump, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_qoplon_reload_1 | оружие | 0.1 | нет | Revolver reload, cylinder opens, rounds in, cylinder snaps shut, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_lochin_reload_1 | оружие | 1.28 | нет | Bolt action rifle reload, bolt back, round in, bolt forward, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_chaqmoq_reload_1 | оружие | 0.63 | нет | Submachine gun reload, light magazine swap, bolt click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_sher_reload_1 | оружие | 0.29 | нет | Assault rifle reload, magazine swap, charging handle, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_yulduz_reload_1 | оружие | 1.43 | нет | Energy weapon recharge, rising sparkling hum and click, short | файл готов; нет: оружие в игре не подключено |
| gun_ajdar_reload_1 | оружие | 0.65 | нет | Machine gun ammo belt loaded, heavy metal cover closes, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_mushak_reload_1 | оружие | 1.6 | нет | Firework launcher reload, tube opens, shell drops in, tube snaps shut | файл готов; нет: оружие в игре не подключено |
| gun_momaqaldiroq_reload_1 | оружие | 1.03 | нет | Rocket launcher reload, heavy rocket slides into the tube, lock clunk | файл готов; нет: оружие в игре не подключено |
| gun_burgut_empty_1 | оружие | 0.4 | нет | Pistol dry fire, empty click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_boron_empty_1 | оружие | 1.03 | нет | Shotgun dry fire, empty heavy click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_qoplon_empty_1 | оружие | 0.49 | нет | Revolver dry fire, hammer click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_lochin_empty_1 | оружие | 0.09 | нет | Rifle bolt dry fire, small firing pin click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_chaqmoq_empty_1 | оружие | 0.1 | нет | Submachine gun dry fire, light tinny click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_sher_empty_1 | оружие | 1.36 | нет | Assault rifle dry fire, trigger clack, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_yulduz_empty_1 | оружие | 0.68 | нет | Energy gun empty, dull fizzled beep, short | файл готов; нет: оружие в игре не подключено |
| gun_ajdar_empty_1 | оружие | 0.92 | нет | Minigun barrels spinning without firing, short whirr and click | файл готов; нет: оружие в игре не подключено |
| gun_mushak_empty_1 | оружие | 0.12 | нет | Launcher tube empty, hollow plastic click, close-mic | файл готов; нет: оружие в игре не подключено |
| gun_momaqaldiroq_empty_1 | оружие | 1.31 | нет | Rocket launcher trigger, empty metal clunk, close-mic | файл готов; нет: оружие в игре не подключено |
| engine_mini_idle | мотор: класс кузова и обороты | 5.7 | да | Tiny city car engine idling, small three cylinder, steady constant rpm, exterior | в игре |
| engine_mini_mid | мотор: класс кузова и обороты | 5.7 | да | Tiny city car engine at medium constant rpm, buzzy three cylinder, steady, exterior | в игре |
| engine_mini_high | мотор: класс кузова и обороты | 5.7 | да | Tiny city car engine at high constant rpm, thin strained buzz, steady, exterior | в игре |
| engine_sedan_mid | мотор: класс кузова и обороты | 5.7 | да | Sedan four cylinder engine at medium constant rpm, smooth, steady, exterior | в игре |
| engine_sedan_high | мотор: класс кузова и обороты | 5.7 | да | Sedan four cylinder engine at high constant rpm, strong, steady, exterior | в игре |
| engine_sport_idle | мотор: класс кузова и обороты | 5.7 | да | Sports car V8 engine idling, deep burble, steady constant rpm, exterior | в игре |
| engine_sport_mid | мотор: класс кузова и обороты | 5.7 | да | Sports car engine at medium constant rpm, throaty growl, steady, exterior | в игре |
| engine_sport_high | мотор: класс кузова и обороты | 5.7 | да | Sports car engine at high constant rpm, aggressive howl, steady, exterior | в игре |
| engine_suv_idle | мотор: класс кузова и обороты | 5.7 | да | Off-road SUV V6 engine idling, low rumble, steady constant rpm, exterior | в игре |
| engine_suv_mid | мотор: класс кузова и обороты | 5.7 | да | Off-road SUV engine at medium constant rpm, heavy growl, steady, exterior | в игре |
| engine_suv_high | мотор: класс кузова и обороты | 5.7 | да | Off-road SUV engine at high constant rpm, loud roar, steady, exterior | в игре |
| engine_truck_idle | мотор: класс кузова и обороты | 5.7 | да | Diesel truck engine idling, slow knocking clatter, steady, exterior | в игре |
| engine_truck_mid | мотор: класс кузова и обороты | 5.7 | да | Diesel truck engine at medium constant rpm, heavy drone, steady, exterior | в игре |
| engine_truck_high | мотор: класс кузова и обороты | 5.7 | да | Diesel truck engine at high constant rpm, loud strained drone, steady, exterior | в игре |
| engine_electric_idle | мотор: класс кузова и обороты | 5.7 | да | Electric car standing, very quiet soft low hum, steady | в игре |
| engine_electric_mid | мотор: класс кузова и обороты | 5.7 | да | Electric motor at medium constant speed, smooth whine, steady | в игре |
| engine_electric_high | мотор: класс кузова и обороты | 5.7 | да | Electric motor at high constant speed, high clean whine, steady | в игре |
| skid | занос и ручник | 5.7 | да | Car tyres skidding on asphalt, continuous screech, steady, no engine | в игре |
| skid_grass | занос на траве | 5.7 | да | Car sliding on grass and dirt, continuous rough rustle, steady, no engine | в игре |
| tyre_asphalt | шины на ходу | 5.7 | да | Car tyres rolling on asphalt, steady road noise, no engine | в игре |
| tyre_grass | шины на ходу | 5.7 | да | Car tyres rolling on grass and gravel, steady crunch, no engine | в игре |
| wind_car | ветер с 65 км/ч | 5.7 | да | Strong wind rushing past a fast car, steady, no engine | в игре |
| wind | открытое место | 9.7 | да | Light wind in an open field, soft, steady, no birds | в игре |
| leaves | рядом деревья | 9.7 | да | Tree leaves rustling in a gentle breeze, steady, no birds | в игре |
| crickets | ночью | 9.7 | да | Night crickets chirping, calm summer night, steady | в игре |
| water | Фарход | 9.7 | да | Calm river water lapping at the bank, steady, no birds | в игре |
| fountain | фонтан, центр | 9.7 | да | Park fountain, splashing water jets, steady, no people | в игре |
| crowd | рядом больше 4 людей | 9.7 | да | Outdoor crowd of people murmuring, unintelligible, steady, no music | в игре |
| city_day | день | 9.7 | да | Distant city traffic hum in daytime, far road, steady, no horns | в игре |
| city_night | ночь | 9.7 | да | Quiet city at night, very distant road hum, steady, no birds | в игре |
| bazaar | базары, днём | 9.7 | да | Busy open air bazaar, unintelligible voices, crates and bags, no music | в игре |
| cafe | внутри кафе | 9.7 | да | Small cafe interior, quiet voices, cups and spoons, no music | в игре |
| shop | внутри магазина и ЦУМа | 9.7 | да | Grocery shop interior, fridge hum, soft checkout beeps, few voices, no music | в игре |
| park | парки, днём | 9.7 | да | City park in daytime, distant children playing, light breeze, no music | в игре |
| station | вокзал | 9.7 | да | Railway station hall, footsteps, echoing murmur, distant train, no announcements | в игре |
| construction | стройка, днём | 9.7 | да | Distant construction site, hammering, drill and metal clanks | в игре |
| fir | ёлка у хокимията | 9.7 | да | Winter holiday square, happy crowd murmur and small sleigh bells, no music | в игре |
| siren_police | полиция | 9.7 | да | Police car siren wailing, steady up and down, exterior | в игре |
| siren_ambulance | вдали, когда врач едет | 9.7 | да | Ambulance siren, European two-tone hi-lo, steady, exterior | в игре |
| siren_fire | пожарная | 9.7 | да | Fire truck siren, deep slow wail, steady, exterior | в игре |
| hose | миссия «пожар», струя | 9.7 | да | Fire hose spraying strong water stream, steady pressurised hiss | в игре |
| fire | ёлка у хокимията | 9.7 | да | Building fire burning, crackling flames and low roar, steady | в игре |

## Голоса жителей
`assets/sounds/npc/<голос>_<повод>_<n>.ogg`, тексты: `assets/data/npc_lines.json`. Все «в игре».

| Голос | Кто в библиотеке ElevenLabs | Кому | Реплик |
| --- | --- | --- | --- |
| m1 | Nodir | мужчины, таксисты | 56 |
| m2 | Abdulloh | мужчины, милиция | 56 |
| m3 | Yusufxon | мужчины | 48 |
| m4 | Baxodir | мужчины | 48 |
| m5 | Muslimbek | пожилые мужчины, продавцы | 56 |
| f1 | Dilzoda | женщины, продавщицы | 56 |
| f2 | Laylo | женщины, милиция | 56 |
| f3 | Zulfiya buvi, голос вашего аккаунта | пожилые женщины | 48 |

Нет голоса: таксисты-женщины молчат на своих словах, подпись есть.

## Глава 1
`assets/story/voice/chapter_one_<id>.mp3`, все «в игре» через `voice_of()`.

| id | Кто | Голос | Текст |
| --- | --- | --- | --- |
| Start_1 | aziz | Umarbek | Kimdir eski Xamsadan beshta varaqni olib ketgan. Men bittasini topdim. |
| Start_2 | player | Farrukh | Xamsa? Navoiyning beshta dostonimi? |
| Start_3 | aziz | Umarbek | Ha. Qora Sharflarga hammasi kerak. |
| Ram_1 | aziz | Umarbek | Uring ularni! Bo'yog'iga o'zim to'layman! |
| Clear_1 | aziz | Umarbek | Bunaqa haydashni qayerda o'rgangansiz? |
| Clear_2 | player | Farrukh | Navoiyda. Yozda hamma soya joy talashadi-da. |
| Chase_1 | soya | Nusrat | Taksi? Orqamdan TAKSI yuborishdimi? |
| Chase_2 | player | Farrukh | Hisoblagich ishlayapti, do'stim. |
| Half_1 | soya | Nusrat | Yigitlar! Yordam kerak! |
| Fight_1 | soya | Nusrat | Bitta o'zing to'rttamizga qarshimi? Omad, taksichi! |
| Police_1 | radio | Abadjon, обработан под рацию | Hamma ekipajlarga: sariq taksi. To'xtating uni! |
| Free_1 | player | Farrukh | Ketishdi. Endi kutubxonaga. |

## Оружие
Код: `sounds.play("gun_<имя>_shot", pos)`, вариант выбирается сам.

| Оружие | Выстрел | Перезарядка | Пустой щелчок |
| --- | --- | --- | --- |
| burgut | gun_burgut_shot_1–3 | gun_burgut_reload_1 | gun_burgut_empty_1 |
| boron | gun_boron_shot_1–3 | gun_boron_reload_1 | gun_boron_empty_1 |
| qoplon | gun_qoplon_shot_1–3 | gun_qoplon_reload_1 | gun_qoplon_empty_1 |
| lochin | gun_lochin_shot_1–3 | gun_lochin_reload_1 | gun_lochin_empty_1 |
| chaqmoq | gun_chaqmoq_shot_1–3 | gun_chaqmoq_reload_1 | gun_chaqmoq_empty_1 |
| sher | gun_sher_shot_1–3 | gun_sher_reload_1 | gun_sher_empty_1 |
| yulduz | gun_yulduz_shot_1–3 | gun_yulduz_reload_1 | gun_yulduz_empty_1 |
| ajdar | gun_ajdar_shot_1–3 | gun_ajdar_reload_1 | gun_ajdar_empty_1 |
| mushak | gun_mushak_shot_1–3 | gun_mushak_reload_1 | gun_mushak_empty_1 |
| momaqaldiroq | gun_momaqaldiroq_shot_1–3 | gun_momaqaldiroq_reload_1 | gun_momaqaldiroq_empty_1 |
