"""Этапы главы 1 по плану 4: правит assets/data/chapter_one.json. Реплики, ролик и награду не трогает.
python tools/plan4_chapter.py (можно запускать сколько угодно раз)"""
import json
F = 'assets/data/chapter_one.json'
d = json.load(open(F, encoding='utf-8'))
st = {s['id']: s for s in d['stages']}
M = 3.571  # studs в метре
d['mark'] = '1'
st['meet'].update(place='taxi', goal='Сядь в жёлтое такси', next='ride'); st['meet'].pop('who', None)
st['ride'] = dict(id='ride', type='drive_to', place='start', car='taxi', goal='Подъедь к профессору и остановись', goal_uz="Professor yoniga borib to'xtang",
    launch=dict(place='taxi', x=0, z=0, kmh=0), waits='aziz', stop_within=round(12 * M), fail=['car_destroyed', 'knocked_out'], next='film_intro')
drive = st['drive']; drive.pop('ends_when', None)
drive.update(launch=dict(place='start', x=6.2, z=-10, kmh=40), passenger='aziz', min_studs=round(350 * M))
drive.pop('remember_place', None)
a = st['ambush']
a.pop('goal_uz', None)
a.update(launch=dict(place='ambush', x=6.2, z=0, kmh=60), passenger='aziz',
    enemies=[dict(car='black_1', behind=90, health=200, speed=128), dict(car='black_2', behind=125, health=200, speed=132)],
    lost_when=dict(studs=round(120 * M), seconds=8, from_second=45, ease_second=80),
    goal='Держись! Тарань чёрные машины', goal_late='Разбей их или оторвись на 120 м')
st['drop'].update(passenger='aziz', stop_within=round(12 * M))
c = st['chase']
c.update(launch=dict(place='drop', x=6.2, z=0, kmh=45), time=330)
c['target'].update(ahead=round(25 * M), health=420, speed=106)
c['at_half']['enemies'] = [dict(car='black_1', behind=110, health=120, speed=120)]
c['fail'] = ['car_destroyed', 'knocked_out', 'time', 'target_lost']
p = st['police']
for k in ('star_off_every', 'cars'): p.pop(k, None)
p.update(launch=dict(place='crash', x=6.2, z=-20, kmh=30), behind=[40, 50, 60], first_star_off=100, hidden_for=10, press=20, rest=5,
    reinforce_until=110, most=4, health=140, yards=['yard_1', 'yard_2', 'yard_3'], talk=[[38, 'Police_1'], [76, 'Page_3']],
    goal='Уходи от полиции! Дворы отмечены на карте', goal_seen='Скройся с глаз: спрячься во дворе', goal_hidden='Не показывайся, звёзды гаснут')
st['library'].update(waits='karim', waits_x=17)
order = ['meet', 'ride', 'film_intro', 'drive', 'film_ambush', 'ambush', 'drop', 'film_snatch', 'chase', 'film_crash', 'fight', 'page', 'film_page', 'police', 'library', 'film_ending']
d['stages'] = [st[i] for i in order]
json.dump(d, open(F, 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
print([s['id'] for s in d['stages']])
