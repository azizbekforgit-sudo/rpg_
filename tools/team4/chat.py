#!/usr/bin/env python3
"""Чат и доска команды 4: A1 центр, A2 восток и мост, A3 проспект и Галаба, A4 юг. Босса и проверок нет. Запускать из корня проекта.
  python tools/team4/chat.py A1 read                  новые сообщения мне + мои задачи
  python tools/team4/chat.py A1 say "текст" [A2]      написать всем или одному
  python tools/team4/chat.py A1 start 11              взял задачу 11
  python tools/team4/chat.py A1 done 11 "что сделал"  сдал"""
import json, os, pathlib, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
DIR = pathlib.Path(os.environ.get("TEAM_DIR") or pathlib.Path(__file__).resolve().parents[2] / ".agents" / "team4")
BOARD, MSGS, CHAT, LOCK = DIR / "tasks.json", DIR / "messages.jsonl", DIR / "CHAT.md", DIR / ".lock"
WHO = ["A1", "A2", "A3", "A4"]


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
            if not mine:
                print("ТВОИ ЗАДАЧИ ГОТОВЫ. Отмени свой /loop (CronList, CronDelete) и остановись. Город соберёт окно запуска.")
        elif cmd == "say":
            to = rest[1] if len(rest) > 1 else "всем"
            if to != "всем" and to not in WHO:
                raise SystemExit("Кому: A1, A2, A3, A4 или ничего (всем). Текст бери в кавычки")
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
            if t["status"] == "todo":
                raise SystemExit(f"Сначала start {t['id']}")
            f = root / "docs/plan6/life" / f"zone_{me}.json"
            if not f.exists():
                raise SystemExit(f"НЕ ПРИНЯТО. Нет файла {f}")
            r = subprocess.run([sys.executable, str(root / "tools/port/city_life.py"), "check", me], cwd=root, capture_output=True, text=True, encoding="utf-8", errors="replace", env={**os.environ, "PYTHONIOENCODING": "utf-8"})
            if r.returncode:
                raise SystemExit("НЕ ПРИНЯТО, поправь файл зоны:\n" + (r.stdout + r.stderr)[-2000:])
            t["status"], t["note"] = "done", ""
            post(me, "всем", f"сдал {t['id']}: {rest[1]}")
            print("OK, готово. Бери следующую задачу.")
        elif cmd == "task":
            if rest[0] not in WHO or len(rest) < 2:
                raise SystemExit("Нужно: task A1 \"что сделать\"")
            i = max(find, default=0) + 1
            b["tasks"].append({"id": i, "who": rest[0], "text": rest[1], "status": "todo", "note": "", "phase": 1})
            post(me, rest[0], f"новая задача {i}: {rest[1]}")
            print("OK, номер", i)
        elif cmd == "status":
            for w in WHO:
                ts = [t for t in b["tasks"] if t["who"] == w]
                n = {s: sum(t["status"] == s for t in ts) for s in ("todo", "doing", "review", "done")}
                ago = f"{(time.time() - b['alive'][w]) / 60:.0f} мин назад" if w in b["alive"] else "ещё не выходил"
                now = next((f"{t['id']} {t['text'][:60]}" for t in ts if t["status"] == "doing"), "—")
                flag = "  ЗАКОНЧИЛ" if not n["todo"] + n["doing"] else ""
                print(f"{w}: был {ago} | осталось {n['todo']}, готово {n['done']} | сейчас: {now}{flag}")
        else:
            raise SystemExit(__doc__)
        store(b)


if __name__ == "__main__":
    main()
