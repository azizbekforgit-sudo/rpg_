# План 3: новый город
## Уже сделано окном запуска (Claude, проверено на копии карты 24.12)
- **71 папка зданий запечена прямо в карту** (`tools/port/city_new.py`, зовёт `export_map.py`): 70 тысяч деталей в тех же кусках `.nvm`, что и весь город. Поэтому они сами грузятся рядом, с тенями и столкновениями. Как заведения (`Rooms`) их не ставить.
- Места взяты из `inbox/_info_*/placement.json` по широте и долготе. На карту легло точно: `top_park.jpg`, `top_bozor.jpg`, `top_vosxod.jpg` (слева было, справа стало). Как выглядит: `target.jpg` (чёрные деревья там только из-за чужой видеокарты). Детский театр сдвинут на 8 м от дороги.
- Под новыми местами убраны 132 старых дома, малые дороги, деревья, фонари. Проспекты не тронуты. Почищены дороги трафика, дорожки, точки жителей и предметы.
- Двери мечети, вокзала и павильона парка просто открыты. Скамейки работают кнопкой «Сесть» (`places.json`, записи `new_*`).
- 40 жителей добавлены в `people.json`, номера 93–132.
- 134 модели предметов лежат в `assets/props/new/`. Загрузчик `scripts/world/objects.gd` готов. Предметы ещё **не расставлены**: файл `assets/data/objects.json` пустой.

Строка предмета: `{"n": "samovar", "at": "Мечеть", "p": [x, y, z], "yaw": градусы}`. Метры по осям места, перёд предмета −Z.
`at`: имя из `assets/data/new_places.json` («Мечеть», «Вокзал», «Центральный базар», «Район «Восход»»…), id из `places.json` (`tsum`, `farhod`, `p01`…) или `""` для метров карты.
**В `objects.json` пишут двое.** Поэтому каждый держит свою таблицу в своём скрипте; скрипт читает файл, убирает только свои строки (поле `"by": "A1"` или `"A3"`) и дописывает новые.

Снимок: `python tools/godot.py shot имя --at x,y,z --look x,y,z`.

## A1
**1. Облёт.** Один скрипт, один запуск, 14 кадров лентой: `docs/proof/a1_1.png`. Точки (метры карты, at → look):
парк −420,55,150 → −440,0,0 · колесо −640,1,20 → −690,14,−50 · вход 8,1,−150 → −31,5,−114 · мечеть 1215,1,1560 → 1170,12,1605 · церковь 352,1,1640 → 398,11,1628 · вокзал 1915,1,3280 → 1929,9,3328 · стадион 330,45,880 → 231,0,858 · университет 1010,1,890 → 1050,10,796 · базар 470,60,−230 → 560,0,−330 · театр 1100,1,−475 → 1115,8,−427 · гостиница −5,1,145 → 16,12,190 · у озера −375,1,−365 → −330,10,−403 · комбинат −905,1,295 → −927,8,236 · Восход 560,60,1300 → 600,0,1390.
Чинить только грубое, в `city_new.py` (`SHIFT`, `SKIP`), и один раз пересобрать карту: `export_map.py <game_fix.rbxl> .`, потом `city_new.py`.

**2. Уличные предметы.** `tools/port/place_street.py`, около 200 строк с повторами. Описания: `inbox/_info_new_for_friend/OBJECTS.md`, `inbox/_info_gpt_all/manifest.json`.
| Где | Что |
| --- | --- |
| Базар | non_rastasi + tandir, meva_rastasi, qovunlar, ziravorlar, aravacha, mangal, osh_qozoni, muzlatgich, xarid_savati, karton_quti, zambil_arava, gosht_qiymalagich |
| Парк | skameyka, park_chirogi, axlat_qutisi, gulzor, belanchak, stol_tennisi, turniklar, basketbol_stendi, soyabon_stul, varrak, velosiped |
| Дворы «Восхода» | tapchan, kir_ipi, antenna, gaz_qutisi, suv_jomragi, tovuq_uyasi, tok_sori, otin_garami, darvoza, velosiped, bolalar_aravachasi |
| Остановки у вокзала, ЦУМа, базара, университета | avtobus_bekati, bekat_belgisi, gazeta_javoni, reklama_doskasi, posilka_shkafi |
| Площади (мечеть, театр, гостиница, вокзал) | gulzor, skameyka, axlat_qutisi, chamadon, safar_sumkasi, oyoq_kiyim_tozalash, ochiq_cholgu_gilofi |
| Новый год у хокимията и в парке | qor_odam, kichik_archa, sovga_garami, sovga_qutisi, qand_tayoq, qogoz_fonar, bayram_chiroqlari, shar_arkasi, chana |
| Стройка и ремонт (одно место на пустой земле) | konus, yol_tosigi, gisht_taxlami, sement_qopi, generator, kabel_galtak, ish_chirogi, narvon, boyoq_bankalari |
Не ставить на проезжую часть. Высоту пола бери лучом вниз один раз скриптом. `svetofor`, `yol_belgisi`, `panjara`, `ariq` пропустить: своё уже есть. Два снимка.

**30. Конец** (когда готовы A2 и A3). `python tools/godot.py test` один раз. Упало из-за нового: починить. Одна прогулка: старт, новая машина, базар. `docs/plan3/REPORT.md`: РАБОТАЕТ, НЕ РАБОТАЕТ, НЕ ПРОВЕРЕНО. Коммит, `finish "итог"`.

## A2
**10. Машины.** `inbox/cars/*/`: GLB в studs, как у старых. Скрипт `tools/port/new_cars.py` за один проход: копия GLB туда же, где лежат старые, и запись в `car_parts.json` (колёса и руль из узлов `*Tyre_*`, `*Steering`; места из строки «Места» паспорта; коробка кузова из `*Body*`; масштаб 1,08; формат смотри в `export_cars.py`). Потом строки в `Car.KINDS`, `MASS`, `INFO` и `CarPhysics`: масса и характер из паспорта, остальное скопировать у похожей (седаны = `sedan`, кроссоверы = `hill_suv`, фургоны = `van`, малышки = `tiny_car`, спорт = `coupe`).
Проверка одним скриптом: все 15 созданы, стоят на колёсах, 4 секунды газа, поехали прямо, дверь открылась. Один снимок строем, один за рулём.
**11. Трафик.** Веса в `traffic.gd`: новые машины вместе примерно половина потока. Ряд у старта из 30 машин не нужен: оставь старый ряд, а новые поставь по 1–2 у вокзала, базара, гостиниц, университета, стадиона. Прогон 2 минуты: машины едут, ошибок в консоли нет.

## A3
**20. Жители.** Один снимок: 40 новых строем, 4 ряда. Потом места: в `npc_poi.json` около 60 новых точек по образцу старых (`bench`, `door`, `photo`, `music`, `post` и другие виды, что уже есть): базар 15, парк 15, вокзал 6, мечеть 4, церковь 3, стадион 4, университет 5, «Восход» 8. Дорожки `foot_graph.json` в парке и дворах старые и подходят; у базара и вокзала провести по 2–3 связи от ближайшего тротуара (номера узлов с 1, новые узлы только в конец).
Кто где: продавцы, повара и мясник на базар; музыканты и танцовщица в парк и к чайхане; фотограф и невеста с женихом к мечети и театру; Дед Мороз и Снегурочка (`qorbobo`, `qorqiz`) к ёлке у хокимията. Если движок не умеет закреплять модель за точкой, не строй новую систему: оставь случайный выбор по роли.
**21. Предметы для комнат.** `tools/port/place_rooms.py`, около 80 строк:
| Где | Что |
| --- | --- |
| Кафе | samovar, choynak_piyola, osh_lagani, somsa_lagani, non_savat, meva_kosasi, navvot_idishi, devor_soati, xona_guli |
| Магазин продуктов | oshxona_tarozisi, xarid_savati, karton_quti, tuzlama_tokchasi |
| Прачечная, мойка, автосалон | ventilyator, kiyim_shkafi, shina_taxlami, domkrat, asbob_qutisi, ustaxona_stoli, kanistra, ot_ochirgich, ofis_kreslosi, kompyuter, printer |
| Вилла | divan, yumshoq_kreslo, televizor_tumba, pol_lampasi, bir_kishilik_karavot, oyna_stendi, gilam_rulon, sandiq, xontaxta, korpacha_rulon, gaz_plita, rakovina_tumba, elektr_choynak, mikroto_lqinli_pech, dutor, rubob |
| «Фарход», вокзал, ЦУМ | globus, kitoblar_garami, hujjat_javoni, xamsa_kitobi, sinf_doskasi, maktab_partasi, doira, karnay, sopol_koza, sopol_lagan, chamadon, posilka_shkafi, toqimachilik_dastgohi, tikuv_mashinasi |
Смотри, где уже стоит мебель (`assets/data/rooms/*.json`), чтобы не поставить внутрь неё и не закрыть проход. По одному снимку на два помещения, не больше 4 всего.
