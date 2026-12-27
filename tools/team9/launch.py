#!/usr/bin/env python3
"""Запуск команды 9: 4 агента Sonnet 5.6, без босса. Работа идёт частями. В каждой части открывает 4 окна, ждёт, пока все сдадут,
закрывает их и останавливается: Азиз играет, пишет ошибки в docs/plan11/ERRORS.md и нажимает Enter. Игру не запускает.
Прервали или кончился лимит: запусти start-team-9.bat ещё раз, продолжит с того же места."""
import os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "plan11"
MODEL, EVERY = "claude-sonnet-5-6", "10m"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("scripts/game/sounds.gd", "A4"), ("scripts/people", "A2"), ("scripts/weapons", "A2"), ("scripts/world", "A4"), ("scripts/core", "A4"), ("scripts/cars", "A1"), ("scripts/", "A3")]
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
    stop("не читается .agents/team9/tasks.json")


def left(who=None):
    b = board()
    return [t for t in b["tasks"] if t["phase"] == b["phase"] and t["status"] != "done" and who in (None, t["who"])]


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def films():
    """ролики миссий: film.mp4 из inbox/story/<миссия>/ -> assets/story/*.ogv, их сама покажет сценка"""
    found = [p for p in (ROOT / "inbox" / "story").glob("*/film*.mp4")]
    if not found:
        print("Роликов для миссий 2-5 нет (inbox/story/<миссия>/film.mp4): перед ними останется сценка из игры.", flush=True)
        return
    try:
        import imageio_ffmpeg  # noqa: F401
    except ImportError:
        subprocess.run([sys.executable, "-m", "pip", "install", "-q", "imageio-ffmpeg"], cwd=ROOT)
    print("Готовлю ролики миссий, это несколько минут...", flush=True)
    if subprocess.run([sys.executable, "tools/films.py"], cwd=ROOT).returncode:
        print("Ролики не сделались, скинь текст выше Claude. Агенты работают дальше.", flush=True)


def signals():
    """светофоры, переходы и знаки города: OpenStreetMap + карта игры. Игра не открывается"""
    print("Ищу светофоры и переходы Навои, до двух минут...", flush=True)
    if subprocess.run([sys.executable, "tools/signals.py"], cwd=ROOT).returncode:
        print("Разметка не обновилась, агенты возьмут готовую. Скинь текст выше Claude.", flush=True)


def music():
    """папка для своих песен: в GitHub и в сборку не попадает"""
    for n in ("estrada", "yangi", "rock"):
        (ROOT / "music" / n).mkdir(parents=True, exist_ok=True)
    (ROOT / "music" / ".gdignore").touch()
    f = ROOT / ".gitignore"
    text = f.read_text(encoding="utf-8")
    if "music/*/*" not in text:
        f.write_text(text.rstrip("\n") + "\n/music/*/*\n", encoding="utf-8")


def prepare():
    """один раз: сохранить правки Азиза, взять новое с GitHub, проверить дороги, сделать ролики"""
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    print("Готовлю папку: твои правки сохраняю, новое беру с GitHub...", flush=True)
    if subprocess.run([sys.executable, "tools/update_github.py"], cwd=ROOT).returncode:
        stop("папка не обновилась, скинь текст выше Claude")
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед командой 9").returncode:
        stop("git не сохранил твои правки, скинь этот текст Claude")
    git("branch", "do-team9")  # сюда можно вернуться
    signals()
    music()
    films()
    mine = ["start-team-9.bat", "tools/team9", "tools/signals.py", "docs/plan11", "assets/data/signals.json", ".gitignore", "music/README.txt", "music/.gdignore", *(f".agents/team9/{n}" for n in ("TEAM.md", "tasks.json", "keep-awake.ps1"))]
    mine += [str(p.relative_to(ROOT)) for p in (ROOT / "assets" / "story").glob("*.ogv")]
    git("add", "--", *mine)
    git("commit", "-q", "-m", "Команда 9: план и доска", "--", *mine)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")
    print("Папка готова.", flush=True)


def command(name, plain):
    todo = (f"You are agent {name} of team 9. Your first command, right now: python tools/team9/chat.py {name} read . "
            "Then read .agents/team9/TEAM.md, the general rules and the current part of docs/plan11/PLAN.md, and do all your tasks of this part one after another without stopping. "
            "Never run the game, tests or screenshots. Only python tools/godot.py import and python tools/godot.py code; code is mandatory before done.")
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
    r = subprocess.run([sys.executable, "tools/godot.py", "code"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode == 0:
        return False
    (PLAN / "SYNTAX.txt").write_text(r.stdout + r.stderr, encoding="utf-8")
    who = {owner(x) for x in r.stdout.splitlines()} - {None}
    if not who:
        print(r.stdout[-1500:])
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/plan11/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоей папки: docs/plan11/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/plan11/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/plan11/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"ЧАСТЬ {b['phase']} НАПИСАНА: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/plan11/CHECK.md")
    print("2. Нашёл ошибки: запиши в открывшийся ERRORS.md под «Новые» и сохрани файл.")
    print("3. Закрой игру и нажми здесь Enter.")
    print("   Ошибки записаны: агенты сначала исправят их. Ошибок нет: откроется следующая часть.")
    if b["phase"] == 1:
        print("   Дальше радио: свои песни можно положить в папку music (внутри README.txt).")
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
        stop("команда 9 уже закончила. Чтобы начать снова, удали файл .agents/team9/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team9\keep-awake.ps1"],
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
