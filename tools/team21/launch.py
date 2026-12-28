#!/usr/bin/env python3
"""Запуск «старт 21.bat»: 4 агента Opus 5.6 (D1-D4), без босса, одна часть. Открывает 4 окна, ждёт, пока все сдадут, закрывает их,
сам собирает карту (игру не открывает), потом Азиз играет, пишет ошибки в docs/plan21/ERRORS.md и нажимает Enter. Чужие окна не закрывает.
Прервали или кончился лимит: запусти ещё раз, продолжит с того же места."""
import json, os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import common  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "plan21"
MODEL, EVERY = "claude-opus-5-6", "10m"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("scripts/world/blocks", "D2"), ("scripts/world/house_", "D2"), ("scripts/world/own_", "D2"), ("scripts/people", "D3"), ("scripts/work/build", "D4")]
NEW, TAKEN = "## Новые", "## Уже отдано агентам"
MINE = ["старт 21.bat", "tools/common.py", "tools/team21", "docs/plan21", "docs/STANDARD.md", "docs/AUDIT.md", ".agents/team21/TEAM.md", ".agents/team21/tasks.json", ".agents/team21/keep-awake.ps1"]
wins = {}  # имя -> окно


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def windows(pattern):
    """номера открытых окон, в команде которых есть pattern"""
    q = ("Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(cmd|claude|node)\\.exe$' -and $_.CommandLine -match '" + pattern + "' } | ForEach-Object { $_.ProcessId }")
    r = subprocess.run(["powershell", "-NoProfile", "-Command", q], capture_output=True, text=True)
    if r.returncode:
        stop("не получилось посмотреть открытые окна: " + r.stderr[-300:])
    return [int(x) for x in r.stdout.split() if x.isdigit()]


def change(fn):
    with chat.Lock():
        b = chat.load()
        out = fn(b)
        chat.store(b)
    return out


def board():
    for _ in range(20):
        try:
            return chat.load()
        except (OSError, ValueError):
            time.sleep(0.2)
    stop("не читается .agents/team21/tasks.json")


def left(who=None):
    b = board()
    return [t for t in b["tasks"] if t["phase"] == b["phase"] and t["status"] != "done" and who in (None, t["who"])]


def git(*args):
    return common.calm(*args)  # ждёт, если git занят другой командой


def prepare():
    """один раз: сохранить план отдельным коммитом"""
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    for name in ("docs/plan21/PLAN.md", "docs/plan16/houses.json", "tools/common.py", ".agents/team21/TEAM.md"):
        if not (ROOT / name).exists():
            stop(f"нет файла {name}, скинь этот текст Claude")
    ig = ROOT / ".gitignore"  # запас карты большой: в git ему не место
    text = ig.read_text(encoding="utf-8") if ig.exists() else ""
    if ".agents/team21/map_before/" not in text:
        ig.write_text(text.rstrip("\n") + "\n.agents/team21/map_before/\n", encoding="utf-8")
    mine = [m for m in MINE + [".gitignore"] if (ROOT / m).exists()]
    added = git("add", "--", *mine)
    saved = git("commit", "-q", "-m", "План 21: свои дома, люди с целью, трап", "--", *mine)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def command(name, plain):
    todo = (f"You are agent {name} of team 21. Your first command, right now: python tools/team21/chat.py {name} read . "
            "Then read .agents/team21/TEAM.md and docs/plan21/PLAN.md in full and do all your tasks one after another without stopping and without waiting for the others. "
            f"Never run the game, not even headless: no godot.py test, bot, shot or doors. Do not build the whole map. Another team may work in the same folder: use tools/common.py for shared files, commits and the code check. python tools/common.py {name} code is mandatory before done.")
    if not plain:
        todo = f"/loop {EVERY} " + todo
    return f'cmd.exe /k title {name} & claude --model {MODEL} --permission-mode auto -n {name} "{todo}"'


def close(name):
    win = wins.pop(name, None)
    if win and win.poll() is None:
        subprocess.run(["taskkill", "/PID", str(win.pid), "/T", "/F"], capture_output=True)


def open_agent(name):
    for n in range(1, TRIES + 1):
        since = time.time()
        print(f"{name}: открываю окно" + (f", попытка {n}" if n > 1 else ""), flush=True)
        wins[name] = subprocess.Popen(command(name, n > 1), cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
        told = False
        while time.time() - since < LIMIT:
            if board()["alive"].get(name, 0) > since:
                print(f"{name}: на месте", flush=True)
                return True
            if wins[name].poll() is not None:
                break  # окно закрыли
            if not told and time.time() - since > HINT:
                told = True
                print(f"{name}: пока молчит. Посмотри его окно: если там вопрос, ответь Yes", flush=True)
            time.sleep(2)
        close(name)
        time.sleep(3)
    print(f"{name}: НЕ ЗАПУСТИЛСЯ. Сделай скриншот его окна", flush=True)
    return False


def work():
    """окна тем, у кого есть задачи; ждём, пока все сдадут"""
    lost = [w for w in chat.WHO if left(w) and not open_agent(w)]
    print("\nВСЕ НА МЕСТЕ, можно отойти.\n" if not lost else "\nНет: " + ", ".join(lost) + ". Закрой это окно и запусти ещё раз.\n", flush=True)
    n = 0
    while left():
        time.sleep(20)
        n += 1
        if n % 9 == 0:
            b = board()
            print("\n" + time.strftime("%H:%M"), flush=True)
            chat.board(b)
            for w in chat.WHO:
                if left(w) and time.time() - b["alive"].get(w, 0) > QUIET * 60:
                    print(f"  !!! {w} молчит дольше {QUIET} минут. Посмотри его окно: вопрос или кончился лимит", flush=True)
    time.sleep(60)  # последний коммит и ответ
    for w in list(wins):
        close(w)


def keep(back):
    """карта, которая сейчас в игре, в запас; back: вернуть её"""
    safe = TEAM / "map_before"
    for n in ("map", "districts", "streets", "blocks"):
        a, b = ROOT / "assets" / n, safe / n
        if back:
            a, b = b, a
        if a.exists():
            shutil.rmtree(b, ignore_errors=True)
            shutil.copytree(a, b)
    if back:
        (ROOT / "assets" / "BUILDING").unlink(missing_ok=True)


def build():
    """карта заново: дома Умара, окна, подъезды, цели людей. Игра не открывается. True: сборка упала, задача отдана агенту"""
    print("\nСобираю карту с новыми домами: 10-20 минут, игра не открывается. Окно не закрывай.", flush=True)
    log = PLAN / "BUILD.txt"
    keep(False)
    out = []
    for step in ("tools/port/build_streets.py", "tools/port/blocks_check.py", "tools/port/goals.py", "tools/port/goals_check.py"):
        if not (ROOT / step).exists():
            out.append(f"нет файла {step}, пропущен")
            print(f"  {step}: такого файла нет, пропустил", flush=True)
            continue
        r = subprocess.run([sys.executable, step], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
                           env={**os.environ, "PYTHONIOENCODING": "utf-8", "PYTHONUTF8": "1"})
        tail = "\n".join((r.stdout + r.stderr).splitlines()[-40:])
        out.append(f"=== {step}, код {r.returncode}\n{tail}")
        print(f"  {step}: {'готово' if r.returncode == 0 else 'ОШИБКА'}", flush=True)
        if r.returncode:
            log.write_text("\n\n".join(out), encoding="utf-8")
            who = "D3" if "goals" in step else "D1"
            change(lambda b: chat.add(b, who, f"Сборка карты упала на {step}: docs/plan21/BUILD.txt. Найди причину и исправь. Карту сам не собирай, её соберёт запуск"))
            keep(True)  # в игре остаётся прежняя карта
            print(f"  В игре оставлена прежняя карта. Ошибку отдал {who}.", flush=True)
            return True
    log.write_text("\n\n".join(out), encoding="utf-8")
    return False


def owner(line):
    path = line.replace("\\", "/")
    return next((who for folder, who in FOLDERS if folder in path), None)


def syntax():
    """только ошибки в скриптах, без окна и без игры; кому чинить, видно по папке"""
    print("Ищу опечатки в скриптах (игра не открывается)...", flush=True)
    r = subprocess.run([sys.executable, "tools/godot.py", "code"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode == 0:
        return False
    (PLAN / "SYNTAX.txt").write_text(r.stdout + r.stderr, encoding="utf-8")
    who = {owner(x) for x in r.stdout.splitlines()} - {None}
    if not who:
        print(r.stdout[-1500:])
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/plan21/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоих файлов: docs/plan21/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/plan21/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/plan21/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"НАПИСАНО И КАРТА СОБРАНА: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/plan21/CHECK.md")
    print("2. Нашёл ошибки: запиши в открывшийся ERRORS.md под «Новые» и сохрани файл.")
    print("3. Закрой игру и нажми здесь Enter.")
    print("   Ошибки записаны: агенты сначала исправят их. Ошибок нет: всё закончено.")
    print("=" * 60, flush=True)
    if hasattr(os, "startfile"):
        os.startfile(PLAN / "ERRORS.md")
    input("Enter, когда поиграл: ")
    return errors()


def main():
    os.chdir(ROOT)
    for tool in ("claude", "node", "git"):
        if not shutil.which(tool):
            stop(f"не нашёл программу {tool}")
    if (TEAM / "STOP").exists():
        stop("команда 21 уже закончила. Чтобы начать снова, удали файл .agents/team21/STOP")
    for pid in windows(r"-n D[1-4]\s.*\.agents/team21"):  # свои окна прошлого запуска
        subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)
    others = windows(r"-n [A-Z][1-9]\s.*\.agents/(?!team21)")
    if others:
        print("Рядом работает ещё одна команда. Её окна не трогаю, общие файлы агенты берут по очереди.", flush=True)
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team21\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    while True:
        for _ in range(3):  # опечатки чинят не больше трёх раз подряд
            if left():
                work()
            if not syntax():
                break
        if left():
            work()
        failed = False
        for _ in range(3):  # сборку чинят не больше трёх раз подряд
            failed = build()
            if not failed:
                break
            work()
        if failed:
            print("\n!!! КАРТА НЕ СОБРАЛАСЬ. В игре прежние дома. Скинь Claude файл docs/plan21/BUILD.txt", flush=True)
        if not gate():
            break
    (TEAM / "STOP").write_text("done", encoding="utf-8")
    print("\nКОМАНДА 21 ГОТОВА. Чтобы игра попала на GitHub, запусти залить.bat")


if __name__ == "__main__":
    main()
