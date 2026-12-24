import json, math
P = json.load(open('assets/data/places.json', encoding='utf-8')); S = 1 / 3.571
for pid, at, look in (('p13', (-22, 1, 12), (-38, 0, 30)),):
    p = next(q for q in P if q['id'] == pid); a = math.radians(p['yaw'])
    def w(v): return f"{(p['x'] + v[0]*math.cos(a) + v[2]*math.sin(a))*S:.2f},{(p['y']+v[1])*S:.2f},{(p['z'] - v[0]*math.sin(a) + v[2]*math.cos(a))*S:.2f}"
    print(pid, w(at), w(look))
