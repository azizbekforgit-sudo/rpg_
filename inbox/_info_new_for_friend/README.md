# Модели для игры «Навои», 24.12.2026, вторая посылка

Здесь только новое. ЦУМ, дворец Фархад со статуей, спорт-сарай и 10 видов оружия вы уже получили раньше, их тут нет.

Папка `inbox/` повторяет ваш `inbox/`: копируйте папки как есть. Точка установки и поворот каждой модели записаны в её `PASSPORT.md`. Части одного места ставятся в одну точку с одним поворотом.

**Где что стоит в городе: `PLACEMENT.md`** (координаты, повороты и порядок работы), числа для программы в `placement.json`.

## Места (inbox/buildings/)
| Место | Папки |
| --- | --- |
| Вход в парк Алишера Навои | `bog_favvorasi`, `bog_kirish_maydoni`, `bog_xiyoboni` |
| Весь парк у озера | все `park_*` (22 папки), первым ставить `park_kol` |
| Мечеть | `masjid`, `masjid_gumbazi`, `masjid_hovlisi` |
| Церковь | `sergiy_ibodatxonasi`, `sergiy_hovlisi`, `sergiy_darvozasi` |
| Вокзал | `navoiy_vokzali`, `navoiy_vokzali_ichi`, `navoiy_vokzali_maydoni` |
| Стадион | `sogdiyona_stadioni`, `sogdiyona_darvozasi` |
| Горный университет | `kon_universiteti`, `kon_universiteti_korpuslari` |
| Центральный базар целиком | `markaziy_bozor` и `markaziy_bozor_*` (7 папок) |
| Детский театр | `bolalar_teatri` |
| Гостиница «Навои» | `navoiy_mehmonxonasi`, `navoiy_mehmonxonasi_maydoni` |
| Гостиница у озера | `kol_mehmonxonasi` |
| Управление комбината | `kombinat_idorasi` |

Вход в парк и весь парк это два разных набора. Как их состыковать, написано в паспортах `bog_favvorasi` и `park_kol`.

## Машины (inbox/cars/)
15 обычных городских машин, ни одну из 15 машин игры они не заменяют: `eski_sedan`, `oila_sedani`, `yumaloq_sedan`, `xetchbek`, `quticha`, `krossover`, `oila_jipi`, `sport_sedan`, `elektro`, `kupe_krossover`, `universal`, `kichik_xetchbek`, `miniven`, `furgoncha`, `biznes_sedan`.

## Предметы (inbox/props/)
33 предмета в 35 папках. Таблица в `OBJECTS.md`; столкновения, вес и оси в `objects.json`.

## Важно
- Начните с одной небольшой вещи, например `bolalar_teatri`. Если в формате что-то не так, напишите нам, прежде чем ставить остальное.
- Парк и базар большие: загружайте их части по расстоянию, особенно на телефоне, и соединяйте детали одного цвета в один меш.
- Проверено у нас в Godot 4.8 своим загрузчиком. В вашей игре и на телефоне не проверяли.
