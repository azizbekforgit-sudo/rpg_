#!/usr/bin/env python3
"""Чат и доска команды 2: два агента, A1 (место) и A2 (здания). Каждый проверяет работу другого. Запускать из корня проекта.
  python tools/team2/chat.py A1 read                  новые сообщения мне + мои задачи (отмечает, что я не сплю)
  python tools/team2/chat.py A1 say "текст" [A2]      написать всем или одному
  python tools/team2/chat.py A1 start 12              взял задачу 12
  python tools/team2/chat.py A1 done 12 "отчёт" docs/proof/s1_12.png [ещё файлы]   сдал: без доказательства не примет
  python tools/team2/chat.py A1 wait 90               подождать новое сообщение (секунды)
  accept 12   return 12 "что не так"        проверка ЧУЖОЙ задачи
  task A2 "что сделать"   status          новая задача, доска
  finish "итог"                           только A1, когда принято всё
Длинный текст: запиши в файл и передай @путь."""
import json, os, pathlib, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
DIR = pathlib.Path(os.environ.get("TEAM_DIR") or pathlib.Path(__file__).resolve().parents[2] / ".agents" / "team2")
BOARD, MSGS, CHAT, LOCK = DIR / "tasks.json", DIR / "messages.jsonl", DIR / "CHAT.md", DIR / ".lock"
WHO = ["A1", "A2"]


class Lock:
    def __enter__(self):
        for _ in range(400):
            try:
                os.close(os.open(LOCK, os.O_CREAT | os.O_EXCL))
                return
            except (FileExistsError, PermissionError):
                try:
                    if time.time() - LOCK.stat().st_mtime > 20:
                        LOCK.unlink()  # хозяин замка упал
                except OSError:
                    pass
                time.sleep(0.05)
        raise SystemExit("Чат занят, повтори команду")

    def __exit__(self, *_):
        for _ in range(40):
            try:
                return LOCK.unlink()
            except FileNotFoundError:
                return
            except OSError:  # Windows: замок в этот миг пробует открыть другой агент
                time.sleep(0.05)


def load():
    return json.loads(BOARD.read_text(encoding="utf-8"))


def store(b):
    tmp = BOARD.with_suffix(".tmp")
    tmp.write_text(json.dumps(b, ensure_ascii=False, indent=1), encoding="utf-8")
    for _ in range(50):
        try:
            return os.replace(tmp, BOARD)
        except PermissionError:  # Windows: файл кто-то читает
            time.sleep(0.05)
    raise SystemExit("Не могу записать доску, повтори команду")


def messages():
    if not MSGS.exists():
        return []
    return [json.loads(x) for x in MSGS.read_text(encoding="utf-8").splitlines() if x.strip()]


def post(me, to, text):
    with open(MSGS, "a", encoding="utf-8") as f:
        f.write(json.dumps({"t": time.time(), "from": me, "to": to, "text": text}, ensure_ascii=False) + "\n")
    with open(CHAT, "a", encoding="utf-8") as f:
        f.write(f"\n**{time.strftime('%d.%m %H:%M')} {me} → {to}:** {text}\n")


def unread(b, me):
    all_ = messages()
    return [m for m in all_[b["seen"].get(me, 0):] if m["from"] != me and (m["to"] in ("всем", me))], len(all_)


def main():
    a = sys.argv[1:]
    if len(a) < 2 or a[0] not in WHO:
        raise SystemExit(__doc__)
    me, cmd, rest = a[0], a[1], a[2:]
    rest = [pathlib.Path(x[1:]).read_text(encoding="utf-8").strip() if x.startswith("@") else x for x in rest]
    if cmd == "finish" and me != "A1":
        raise SystemExit("Заканчивает только A1")
    if cmd == "wait":
        end = time.time() + min(int(rest[0]) if rest else 60, 100)
        while time.time() < end and not unread(load(), me)[0] and not (DIR / "STOP").exists():
            time.sleep(3)
        cmd = "read"
    with Lock():
        b = load()
        if cmd == "board":
            cmd = "status"  # смотрит окно запуска, а не агент
        else:
            b["alive"][me] = time.time()
        find = {t["id"]: t for t in b["tasks"]}

        def get(i):
            if not i.isdigit() or int(i) not in find:
                raise SystemExit(f"Нет задачи {i}")
            return find[int(i)]

        if cmd == "read":
            new, b["seen"][me] = unread(b, me)
            if (DIR / "STOP").exists():
                print("РАБОТА ОКОНЧЕНА. Отмени свой /loop (CronList, CronDelete) и остановись.")
            for m in new:
                print(f"[{time.strftime('%H:%M', time.localtime(m['t']))}] {m['from']} → {m['to']}: {m['text']}")
            print(f"— новых сообщений: {len(new)}")
            mine = [t for t in b["tasks"] if t["who"] == me and t["status"] in ("doing", "todo")]
            for t in sorted(mine, key=lambda t: (t["status"] != "doing", t["id"])):
                print(f"  {t['id']} [{t['status']}] {t['text']}" + (f"  ← ВЕРНУЛИ: {t['note']}" if t.get("note") else ""))
            wait = [t for t in b["tasks"] if t["status"] == "review" and t["who"] != me]
            print("Ждут твоей проверки:", ", ".join(str(t["id"]) for t in wait) or "нет")
            if not mine and not wait:
                print("ЗАДАЧ НЕТ. Всё принято и ты A1: finish. Иначе wait 90 и снова read.")
        elif cmd == "say":
            to = rest[1] if len(rest) > 1 else "всем"
            if to != "всем" and to not in WHO:
                raise SystemExit("Кому: A1, A2 или ничего (всем). Текст бери в кавычки")
            post(me, to, rest[0])
            print("OK")
        elif cmd == "start":
            t = get(rest[0])
            if t["who"] != me:
                raise SystemExit(f"Задача {t['id']} не твоя, а {t['who']}")
            t["status"], t["since"] = "doing", time.time()
            post(me, "всем", f"взял {t['id']}: {t['text'][:90]}")
            print("OK")
        elif cmd == "done":
            t = get(rest[0])
            if t["who"] != me or len(rest) < 2:
                raise SystemExit("Нужно: done <свой номер> \"отчёт: файлы, как проверил, что не проверено\"")
            root = DIR.parents[1]
            proof = [x for x in rest[2:] if (root / x).is_file()]
            fresh = [x for x in proof if (root / x).stat().st_mtime >= t.get("since", 0)]
            if not fresh or len(proof) != len(rest[2:]):
                raise SystemExit("НЕ ПРИНЯТО. Нужно доказательство, сделанное после start: снимок docs/proof/*.png или файл теста. Пути от корня проекта, файлы должны существовать")
            t["status"], t["note"], t["proof"] = "review", "", proof
            post(me, WHO[1 - WHO.index(me)], f"сдал {t['id']}: {rest[1]} | доказательства: {', '.join(proof)}")
            print("OK. Не жди проверки, бери следующую задачу.")
        elif cmd == "task":
            if rest[0] not in WHO or len(rest) < 2:
                raise SystemExit("Нужно: task A1 \"что сделать\"")
            i = max(find, default=0) + 1
            b["tasks"].append({"id": i, "who": rest[0], "text": rest[1], "status": "todo", "note": "", "phase": 1})
            post(me, rest[0], f"новая задача {i}: {rest[1]}")
            print("OK, номер", i)
        elif cmd in ("accept", "return"):
            t = get(rest[0])
            if t["status"] != "review":
                raise SystemExit(f"Задача {t['id']} не сдана, её статус: {t['status']}")
            if t["who"] == me:
                raise SystemExit("Свою задачу принимает другой агент")
            t["status"] = "done" if cmd == "accept" else "todo"
            t["note"] = "" if cmd == "accept" else rest[1]
            post(me, t["who"], f"{t['id']} принято" if cmd == "accept" else f"{t['id']} вернул: {rest[1]}")
            print("OK")
        elif cmd == "status":
            for w in WHO:
                ts = [t for t in b["tasks"] if t["who"] == w]
                n = {s: sum(t["status"] == s for t in ts) for s in ("todo", "doing", "review", "done")}
                ago = f"{(time.time() - b['alive'][w]) / 60:.0f} мин назад" if w in b["alive"] else "ещё не выходил"
                now = next((f"{t['id']} {t['text'][:60]}" for t in ts if t["status"] == "doing"), "—")
                flag = "  !!! БЕЗ РАБОТЫ" if not n["todo"] + n["doing"] else ""
                print(f"{w}: был {ago} | осталось {n['todo']}, на проверке {n['review']}, готово {n['done']} | сейчас: {now}{flag}")
        elif cmd == "finish":
            left = [f"{t['id']} ({t['who']}, {t['status']})" for t in b["tasks"] if t["status"] != "done"]
            if left:
                raise SystemExit("ЗАКАНЧИВАТЬ РАНО, не приняты: " + ", ".join(left))
            post(me, "всем", "ИТОГ: " + (rest[0] if rest else ""))
            (DIR / "STOP").write_text("done", encoding="utf-8")
            print("OK")
        else:
            raise SystemExit(__doc__)
        store(b)


if __name__ == "__main__":
    main()
