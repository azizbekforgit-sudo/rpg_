#!/usr/bin/env python3
"""Запуск команды 5: 4 агента Opus 5.6, без босса. Работа идёт частями. В каждой части открывает 4 окна, ждёт, пока все сдадут,
закрывает их и останавливается: Азиз играет, пишет ошибки в docs/plan7/ERRORS.md и нажимает Enter. Игру не запускает.
Прервали или кончился лимит: запусти start-team-5.bat ещё раз, продолжит с того же места."""
import os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "plan7"
MODEL, EVERY = "claude-opus-5-6", "10m"
COPY = ROOT.parent / "navoi-godot-do-team5"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("scripts/cars", "A1"), ("scripts/people", "A4"), ("scripts/world", "A3"), ("scripts/", "A2")]
NEW, TAKEN = "## Новые", "## Уже отдано агентам"
wins = {}  # имя -> окно


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def ps(*args):
    return subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", *args], cwd=ROOT).returncode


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
    stop("не читается .agents/team5/tasks.json")


def left(who=None):
    b = board()
    return [t for t in b["tasks"] if t["phase"] == b["phase"] and t["status"] != "done" and who in (None, t["who"])]


def prepare():
    """один раз: копия всей папки и коммит"""
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    size = sum(f.stat().st_size for d in ("assets", "inbox", "archive", ".git") for f in (ROOT / d).rglob("*") if f.is_file())
    if shutil.disk_usage(ROOT).free < size * 1.3:
        stop(f"мало места на диске для копии игры, нужно {size * 1.3 / 1e9:.1f} ГБ")
    print(f"Делаю копию игры: {COPY}", flush=True)
    if subprocess.run(["robocopy", str(ROOT), str(COPY), "/E", "/XD", str(ROOT / ".godot"), "/NFL", "/NDL", "/NJH", "/NP"]).returncode >= 8:
        stop("копия не получилась, скинь этот текст Claude")
    subprocess.run(["git", "add", "-A"], cwd=ROOT, capture_output=True)
    subprocess.run(["git", "commit", "-q", "-m", "до команды 5"], cwd=ROOT, capture_output=True)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def command(name, plain):
    todo = (f"You are agent {name} of team 5. Your first command, right now: python tools/team5/chat.py {name} read . "
            "Then read .agents/team5/TEAM.md and docs/plan7/PLAN.md in full and do all your tasks one after another without stopping. "
            "Never run the game, tests or screenshots.")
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


def owner(line):
    path = line.replace("\\", "/")
    return next((who for folder, who in FOLDERS if folder in path), None)


def syntax():
    """только ошибки в скриптах, без окна и без игры; кому чинить, видно по папке"""
    print("Ищу опечатки в скриптах (игра не открывается)...", flush=True)
    r = subprocess.run([sys.executable, "tools/godot.py", "import"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode == 0:
        return False
    (PLAN / "SYNTAX.txt").write_text(r.stdout + r.stderr, encoding="utf-8")
    who = {owner(x) for x in r.stdout.splitlines()} - {None}
    if not who:
        print(r.stdout[-1500:])
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/plan7/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоей папки: docs/plan7/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/plan7/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/plan7/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"ЧАСТЬ {b['phase']} НАПИСАНА: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/plan7/CHECK_A1.md ... CHECK_A4.md")
    print("2. Нашёл ошибки: запиши в открывшийся ERRORS.md под «Новые» и сохрани файл.")
    print("3. Закрой игру и нажми здесь Enter.")
    print("   Ошибки записаны: агенты сначала исправят их. Ошибок нет: откроется следующая часть.")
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
    if ps("tools/team1/stop.ps1", "-Keep", str(os.getpid())):
        stop("старые окна не закрылись, закрой их руками и нажми снова")
    if (TEAM / "STOP").exists():
        stop("команда 5 уже закончила. Чтобы начать снова, удали файл .agents/team5/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team5\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    run()


def run():
    while True:
        b = board()
        print(f"\nЧАСТЬ {b['phase']} ИЗ {len(b['names'])}: {b['names'][str(b['phase'])]}", flush=True)
        for _ in range(3):  # опечатки чинят не больше трёх раз подряд
            if left():
                work()
            if not syntax():
                break
        if left():
            work()
        if gate():
            continue
        if b["phase"] >= len(b["names"]):
            break
        change(lambda b: b.update(phase=b["phase"] + 1))
    (TEAM / "STOP").write_text("done", encoding="utf-8")
    print("\nВСЕ ЧАСТИ ЗАКОНЧЕНЫ.")


if __name__ == "__main__":
    main()
