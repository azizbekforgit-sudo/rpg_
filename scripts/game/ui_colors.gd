class_name UiColors
extends RefCounted
## Один язык цвета для экрана, мини-карты, карты и меток в мире (план 23). Цвет дела одинаков везде:
## слово в строке цели, линия маршрута, метка на карте и столб света в мире.

const GOAL := Color("f5c518") ## куда ехать по делу: сюжет, этап миссии, работа
const FARE := Color("58d26f") ## пассажир и деньги
const CASE := Color("ff8a1f") ## человеку нужна помощь: «!»
const OWN := Color("b06cff") ## своя точка игрока
const DANGER := Color("e5533d") ## враг, погоня, провал
const POLICE := Color("6d9dff")
const SERVICE := Color("56b8e6") ## ремонт, мойка, автосалон
const SHOP := Color("63c174") ## магазины и кафе
const INK := Color("0b0d0f") ## обводка значков и стрелки, тёмные плашки
const PLATE := Color(0.031, 0.039, 0.047, 0.76) ## подложка карточек: #080A0C, 76 %
const HEALTH := Color("6fc36d")
const CAR := Color("58a8e0") ## состояние машины

# карта и мини-карта
const LAND := Color("848d88")
const LAWN := Color("78966c")
const WALK := Color("959d97")
const BUILDING := Color("aab0aa")
const ROAD := Color("30363a")
const ROAD_MAIN := Color("24292c")
const WATER := Color("4d7f9c")
