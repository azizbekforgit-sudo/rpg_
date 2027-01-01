extends RefCounted
## Слова экрана работы: по-русски в коде, по-узбекски здесь. Чего тут нет, ищем в общем словаре words.gd.

const Words := preload("res://scripts/game/words.gd")
const UZ := {
	"Устроиться": "Ishga kirish", "Поговорить с начальником": "Boshliq bilan gaplashish", "Сначала закончи смену": "Avval smenani tugating",
	"Начать смену": "Smenani boshlash", "Закончить смену": "Smenani tugatish", "Дай работу": "Ish bering", "Уйти": "Ketish",
	"Отказаться от задачи": "Vazifadan voz kechish", "Отказаться": "Bekor qilish", "%s держать: отказаться": "%s bosib turing: bekor qilish",
	"до следующего %d": "keyingisigacha %d", "%d из %d": "%d / %d",
	"Жди вызова по рации": "Ratsiyadan chaqiruv kuting", "На смене: работу даёт начальник": "Smenadasiz: ishni boshliq beradi",
	"Садись в служебную машину": "Xizmat mashinasiga o'tiring", "Цель отмечена на карте": "Manzil xaritada belgilangan",
	"Это не служебная машина": "Bu xizmat mashinasi emas", "Уйти со смены": "Smenadan ketish", "%s держать: уйти со смены": "%s bosib turing: smenadan ketish",
	"Сначала разберись с полицией": "Avval politsiya bilan hal qiling", "Сначала закончи другое дело": "Avval boshqa ishni tugating",
	"%d из %d · %s": "%d / %d · %s", "Сначала уйди от милиции": "Avval militsiyadan qoching",
	"Ударил мирного: плата меньше. Ещё %d, и снимут со смены": "Begunoh odamni urdingiz: haq kamayadi. Yana %d ta bo'lsa, smenadan olishadi",
	"Снят со смены": "Smenadan chetlatildingiz", "Ты бил мирных людей. Вернись через 2 минуты": "Begunoh odamlarni urdingiz. 2 daqiqadan keyin qayting",
	"Рано. Приходи через %s": "Hali erta. %s dan keyin keling",
	"Сзади мало места, проедь вперёд": "Orqada joy kam, oldinga yuring",
	"Время вышло, заплатили за сделанное": "Vaqt tugadi, qilingan ish uchun to'landi",
}


static func t(text: String) -> String:
	return UZ[text] if Words.uz and UZ.has(text) else Words.t(text)


static func f(text: String, args: Array) -> String:
	return t(text) % args
