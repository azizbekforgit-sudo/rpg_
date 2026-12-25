"""Этапы главы 1 по плану 4: правит assets/data/chapter_one.json. Реплики, ролик и награду не трогает.
python tools/plan4_chapter.py (можно запускать сколько угодно раз)
launch после ролика = последний кадр сцены из inbox/story/chapter_one/scenes/*.lua: x, z в studs от нуля сцены, скорость по двум последним ключам.
Ось улицы немного гуляет, поэтому x поправлен на её сдвиг: start +2,35, crash +0,3"""
import json
F = 'assets/data/chapter_one.json'
d = json.load(open(F, encoding='utf-8'))
st = {s['id']: s for s in d['stages']}
M = 3.571  # studs в метре
d['mark'] = '1'
st['meet'].update(place='taxi', goal='Сядь в жёлтое такси', next='ride'); st['meet'].pop('who', None)
st['ride'] = dict(id='ride', type='drive_to', place='start', car='taxi', goal='Подъедь к профессору и остановись', goal_uz="Professor yoniga borib to'xtang", waits_x=14, waits_z=0, arrive_kmh=25,
    launch=dict(place='taxi', x=0, z=0, kmh=0), waits='aziz', stop_within=round(12 * M), fail=['car_destroyed', 'knocked_out'], next='film_intro')
drive = st['drive']; drive.pop('ends_when', None)
drive.update(launch=dict(place='start', x=7.85, z=-228.3, kmh=69), passenger='aziz', min_studs=round(170 * M),
    tail=dict(car='black_1', who='scarf_1', behind=129, kmh=65, speed=110)) # чёрная едет следом, как в последнем кадре
drive.pop('remember_place', None)
a = st['ambush']
a.pop('goal_uz', None)
a.update(launch=dict(place='ambush', x=5.8, z=0, kmh=110), passenger='aziz',
    enemies=[dict(car='black_1', behind=290, health=200, speed=128), dict(car='black_2', behind=335, health=200, speed=132)],
    lost_when=dict(studs=round(70 * M), seconds=4, from_second=35, ease_second=42, end_second=58),
    goal='Держись! Тарань чёрные машины', goal_late='Разбей их или оторвись на 70 м')
st['drop'].update(passenger='aziz', stop_within=round(12 * M), arrive_kmh=25)
c = st['chase']
c.update(launch=dict(place='drop', x=6.5, z=0, kmh=0), time=330)
c['target'].update(ahead=240, kmh=100, health=420, speed=106) # в ролике 406 studs, но дальше 240 красная ждёт игрока
c['at_half']['enemies'] = [dict(car='black_1', behind=110, health=120, speed=120)]
c['fail'] = ['car_destroyed', 'knocked_out', 'time', 'target_lost']
p = st['police']
for k in ('star_off_every', 'cars'): p.pop(k, None)
p.update(launch=dict(place='crash', x=5.8, z=-106.5, kmh=62), behind=[27, 32, 60], first_star_off=21, hidden_for=8, press=15, rest=6,
    reinforce_until=30, most=4, health=140, yards=['yard_1', 'yard_2', 'yard_3'], talk=[[14, 'Page_3']],
    goal='Уходи от полиции! Дворы отмечены на карте', goal_seen='Скройся с глаз: спрячься во дворе', goal_hidden='Не показывайся, звёзды гаснут')
st['library'].update(waits='karim', waits_x=17.2, waits_z=0, arrive_kmh=25)
# кого нет в ролике и после него, убираем под роликом
st['film_snatch']['gone'] = ['black_1', 'black_2']; st['film_crash']['gone'] = ['aziz']; st['fight'].pop('attack_together', None); st['film_page']['gone'] = ['red']
# подсказка в начале этапа: что делать и как. {gas} и другие метки игра заменит на клавиши или кнопки телефона
HOW = {
    'ride': ("{gas} газ, {turn} руль, {brake} тормоз. Едь по линии на карте, стрелка сверху покажет поворот", "{gas} gaz, {turn} rul, {brake} tormoz. Xaritadagi chiziq bo'ylab yuring, tepadagi strelka burilishni ko'rsatadi"),
    'drive': ("Едь по стрелке и слушай разговор", "Strelka bo'ylab yuring va suhbatni tinglang"),
    'ambush': ("Бей чёрные машины бортом или носом. Полоска «Твоя машина»: твоё здоровье. Не можешь разбить: уезжай, {gas} держи до конца", "Qora mashinalarni uring. «Mashinangiz» chizig'i: sizning sog'lig'ingiz. Yenga olmasangiz: {gas} bosib qoching"),
    'drop': ("Чёрные отстали. Едь по стрелке и остановись в кружке", "Qoralar ortda qoldi. Strelka bo'ylab yurib, doirada to'xtang"),
    'chase': ("Догони красную машину и тарань её. Полоска слева: её здоровье", "Qizil mashinaga yetib oling va uring. Chapdagi chiziq: uning sog'lig'i"),
    'fight': ("{hit} удар, {block} держи: блок. Дерись с одним, от двоих отходи", "{hit} zarba, {block} bosib turing: himoya. Bittasi bilan urishing, ikkitasidan chekining"),
    'page': ("Подойди к золотому листу на земле", "Yerdagi oltin varaqqa yaqinlashing"),
    'police': ("Не останавливайся. Оторвись и спрячься во дворе: метка «Д» на карте. Без полиции рядом звёзды гаснут", "To'xtamang. Qochib, hovliga yashirining: xaritada «Д» belgisi. Politsiya ko'rmasa, yulduzlar o'chadi"),
    'library': ("Едь по стрелке и остановись у Карима-бобо", "Strelka bo'ylab yurib, Karim bobo yonida to'xtang"),
}
for k, (ru, uz) in HOW.items(): st[k].update(how=ru, how_uz=uz)
a.update(goal_uz="Chidang! Qora mashinalarni uring", goal_late_uz="Ularni uring yoki 70 m uzoqlashing")
p.update(goal_seen_uz="Ko'zdan yo'qoling: hovliga yashirining", goal_hidden_uz="Ko'rinmang, yulduzlar o'chyapti")
order = ['meet', 'ride', 'film_intro', 'drive', 'film_ambush', 'ambush', 'drop', 'film_snatch', 'chase', 'film_crash', 'fight', 'page', 'film_page', 'police', 'library', 'film_ending']
d['stages'] = [st[i] for i in order]
json.dump(d, open(F, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
print([s['id'] for s in d['stages']])
