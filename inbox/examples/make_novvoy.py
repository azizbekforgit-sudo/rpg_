"""Пример фигурки: пекарь с лепёшкой. Запусти: python make_novvoy.py  → novvoy.json"""
import json
T, L, H = 1, 2, 3                          # грудь, таз, голова
LUA, LLA, LH, RUA, RLA, RH = 4, 5, 6, 7, 8, 9
LUL, LLL, LF, RUL, RLL, RF = 10, 11, 12, 13, 14, 15
B, C, S = 1, 2, 3                          # блок, цилиндр (лежит вдоль X), шар
skin, white, apron, trousers = [217, 163, 117], [242, 243, 244], [196, 92, 44], [70, 66, 60]
bread, crust, black, shoe = [232, 178, 92], [178, 118, 52], [20, 20, 22], [104, 68, 42]
d = []
def add(part, shape, size, pos, color, rot=None, glow=0):
    d.append([part, shape, *size, *pos, color] + ([*rot, glow] if rot or glow else []))
# обувь, кисти рук цвета кожи при длинном рукаве
for f in (LF, RF): add(f, B, (1.04, .34, 1.12), (0, -.01, -.05), shoe)
for h in (LH, RH): add(h, B, (1.01, .36, 1.01), (0, -.005, 0), skin)
# фартук: через грудь и таз, чуть впереди тела (тело кончается на z = -0.5)
add(T, B, (1.5, 1.2, .1), (0, -.2, -.55), apron)
add(L, B, (1.7, .41, .1), (0, 0, -.55), apron)
for x in (-.55, .55): add(T, B, (.18, .5, .08), (x, .6, -.54), apron)
# дўппи: чёрная тюбетейка с белым узором
add(H, C, (.36, 1.22, 1.22), (0, .62, 0), black, (0, 0, 90))
for a, (x, z) in enumerate(((0, -.6), (.6, 0), (0, .6), (-.6, 0))): add(H, B, (.3 if a % 2 == 0 else .05, .16, .05 if a % 2 == 0 else .3), (x, .62, z), white)
# усы и брови
add(H, S, (.62, .15, .14), (0, -.1, -.6), [60, 50, 44])
for x in (-.21, .21): add(H, B, (.28, .06, .06), (x, .32, -.585), [60, 50, 44], (0, 0, 8 if x < 0 else -8))
# лепёшка в правой руке
add(RH, C, (.22, 1.5, 1.5), (0, -.35, -.75), bread, (0, 0, 90))
add(RH, C, (.24, .8, .8), (0, -.34, -.75), crust, (0, 0, 90))
# лицо одинаковое у всех, не менять
for x in (-.2, .2): add(H, S, (.13, .24, .06), (x, .12, -.585), black)
for x, y in ((-.208, -.2), (-.154, -.253), (-.082, -.288), (0, -.3), (.082, -.288), (.154, -.253), (.208, -.2)): add(H, B, (.1, .05, .05), (x, y, -.592), black)
person = {"name": "Ulug'bek Nonvoyev", "key": "Novvoy Ulugbek", "role": "seller", "stat": "shopper", "height": 6.1,
          "skin": skin, "torso": white, "larm": white, "rarm": white, "lleg": trousers, "rleg": trousers, "details": d}
json.dump(person, open(__file__.replace("make_novvoy.py", "novvoy.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("деталей", len(d))
