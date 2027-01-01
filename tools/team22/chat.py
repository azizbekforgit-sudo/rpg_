#!/usr/bin/env python3
"""Доска «Команда 22»: восемь агентов без босса. Запускать из корня проекта.
  python tools/team22/chat.py F1 read                  сообщения мне и мои задачи этой части
  python tools/team22/chat.py F1 start 11              взял задачу
  python tools/team22/chat.py F1 done 11 "что сделал" "куда идти и что нажать" "что должно быть"   сдал (сам допишет docs/plan22/CHECK.md)
  python tools/team22/chat.py F1 say "текст" F3        просьба хозяину файла (без имени: всем)
  python tools/team22/chat.py F1 board                 кто чем занят
Длинный текст: запиши в файл и передай @путь."""
import json, os, pathlib, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(os.environ.get("TEAM_ROOT") or pathlib.Path(__file__).resolve().parents[2])
DIR = ROOT / ".agents" / "team22"
BOARD, MSGS, CHAT, LOCK = DIR / "tasks.json", DIR / "messages.jsonl", DIR / "CHAT.md", DIR / ".lock"
WHO = ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8"]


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
        raise SystemExit("Доска занята, повтори команду")

    def __exit__(self, *_):
        for _ in range(40):
            try:
                return LOCK.unlink()
            except FileNotFoundError:
                return
            except OSError:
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


def add(b, who, text):
    """новая задача в текущую часть"""
    i = max((t["id"] for t in b["tasks"]), default=0) + 1
    i = max(i, 100)
    b["tasks"].append({"id": i, "who": who, "phase": b["phase"], "text": text, "status": "todo"})
    return i


def check(me, number, done, go, expect):
    with open(ROOT / "docs" / "plan22" / "CHECK.md", "a", encoding="utf-8") as f:
        f.write(f"\n## {number} ({me}, {time.strftime('%d.%m %H:%M')}) в игре не проверено\n- Сделал: {done}\n- Куда идти и что нажать: {go}\n- Что должно быть: {expect}\n")


def board(b):
    print(f"Часть {b['phase']}: {b['names'][str(b['phase'])]}")
    for w in WHO:
        ts = [t for t in b["tasks"] if t["who"] == w and t["phase"] == b["phase"]]
        ready = sum(t["status"] == "done" for t in ts)
        now = next((f"{t['id']} {t['text'][:70]}" for t in ts if t["status"] == "doing"), "всё сдал" if ready == len(ts) else "—")
        ago = f"{(time.time() - b['alive'][w]) / 60:.0f} мин назад" if w in b["alive"] else "ещё не выходил"
        print(f"  {w}: готово {ready} из {len(ts)} | был на доске {ago} | сейчас: {now}")


def main():
    a = sys.argv[1:]
    if len(a) < 2 or a[0] not in WHO:
        raise SystemExit(__doc__)
    me, cmd, rest = a[0], a[1], a[2:]
    rest = [pathlib.Path(x[1:]).read_text(encoding="utf-8").strip() if x.startswith("@") else x for x in rest]
    if cmd == "board":
        return board(load())
    with Lock():
        b = load()
        b["alive"][me] = time.time()
        mine = [t for t in b["tasks"] if t["who"] == me and t["phase"] == b["phase"]]

        def get():
            t = next((t for t in mine if rest and str(t["id"]) == rest[0]), None)
            if t is None:
                raise SystemExit("Это не твоя задача или она из другой части")
            return t

        if cmd == "read":
            all_ = messages()
            new = [m for m in all_[b["seen"].get(me, 0):] if m["from"] != me and m["to"] in ("всем", me)]
            b["seen"][me] = len(all_)
            for m in new:
                print(f"[{time.strftime('%H:%M', time.localtime(m['t']))}] {m['from']} → {m['to']}: {m['text']}")
            print(f"— новых сообщений: {len(new)}. Часть {b['phase']}: {b['names'][str(b['phase'])]}")
            todo = [t for t in mine if t["status"] != "done"]
            for t in sorted(todo, key=lambda t: (t["status"] != "doing", mine.index(t))):
                print(f"  {t['id']} [{t['status']}] {t['text']}")
            if not todo:
                print("ЗАДАЧ НЕТ. Если выше есть просьба к тебе, сделай её. Потом закончи ход. Ничего не проверяй и новую работу не придумывай.")
        elif cmd == "start":
            t = get()
            t["status"] = "doing"
            print("OK")
        elif cmd == "done":
            t = get()
            if len(rest) < 4:
                raise SystemExit('Нужно: done <номер> "что сделал" "куда идти и что нажать" "что должно быть"')
            check(me, t["id"], *rest[1:4])
            t["status"] = "done"
            post(me, "доска", f"сдал {t['id']}: {rest[1]}")
            print("OK. Бери следующую: read")
        elif cmd == "say":
            to = rest[1] if len(rest) > 1 else "всем"
            if not rest or to != "всем" and to not in WHO:
                raise SystemExit("Кому: F1…F8 или ничего (всем). Текст бери в кавычки")
            post(me, to, rest[0])
            print("OK")
        else:
            raise SystemExit(__doc__)
        store(b)


if __name__ == "__main__":
    main()
