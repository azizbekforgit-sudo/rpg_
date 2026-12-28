#!/usr/bin/env python3
"""Запуск «дома.bat»: готовый код плана 18 (ставится сам), потом задачи агентов. Команда 18: 4 агента Sonnet 5.6, без босса. Работа идёт частями. В каждой части открывает 4 окна, ждёт, пока все сдадут,
закрывает их и останавливается: Азиз играет, пишет ошибки в docs/plan18/ERRORS.md и нажимает Enter. Игру не запускает.
Прервали или кончился лимит: запусти дома.bat ещё раз, продолжит с того же места."""
import os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "plan18"
MODEL, EVERY = "claude-sonnet-5-6", "10m"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("school", "A2"), ("tools/port", "A3"), ("tools/check_doors", "A3"), ("scripts/world/signal", "A4"), ("scripts/world/props", "A4"), ("scripts/world", "A1"), ("scripts/", "A4"), ("tests/", "A4")]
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
    stop("не читается .agents/team18/tasks.json")


def left(who=None):
    b = board()
    return [t for t in b["tasks"] if t["phase"] == b["phase"] and t["status"] != "done" and who in (None, t["who"])]


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def streets():
    """готовый код плана 18 и сборка карты: сами, без агентов. Каждый шаг один раз, отметки в docs/plan18/DONE.txt"""
    sys.path.insert(0, str(ROOT / "tools"))
    import doma_start as d
    for name, fn in d.STEPS:
        d.step(name, fn)
    print("\nГОТОВО: код и карта стоят, можно играть, пока агенты пишут. Когда они сдадут, карта соберётся ещё раз: тогда игра сама скажет подождать.", flush=True)


def prepare():
    """один раз: сохранить правки Азиза, взять новое с GitHub, запомнить старую версию"""
    streets()
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    print("Готовлю папку: твои правки сохраняю, новое беру с GitHub...", flush=True)
    if subprocess.run([sys.executable, "tools/update_github.py"], cwd=ROOT).returncode:
        stop("папка не обновилась, скинь текст выше Claude")
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед агентами 18").returncode:
        stop("git не сохранил твои правки, скинь этот текст Claude")
    if git("rev-parse", "--verify", "-q", "do-domov-agenty").returncode and git("branch", "do-domov-agenty").returncode:
        stop("не вышло запомнить старую версию (ветка do-domov-agenty)")
    mine = ["дома.bat", "tools/doma_start.py", "tools/team18/launch.py", "tools/team18/chat.py", "docs/plan18"] + [f".agents/team18/{n}" for n in ("TEAM.md", "tasks.json", "keep-awake.ps1")]
    added = git("add", "--", *mine)
    saved = git("commit", "-q", "-m", "План 18: задачи и доска", "--", *mine)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")
    print("Папка готова.", flush=True)


def command(name, plain):
    todo = (f"You are agent {name} of team 18. Your first command, right now: python tools/team18/chat.py {name} read . "
            "Then read .agents/team18/TEAM.md, the general rules and the current part of docs/plan18/PLAN.md, and do all your tasks of this part one after another without stopping. "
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
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/plan18/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоей папки: docs/plan18/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/plan18/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/plan18/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


def build(again):
    """карта собирается заново уже с новыми домами, пока агенты закрыты. True: проверка нашла ошибки, их отдали агентам"""
    if not (ROOT / "tools/port/blocks.py").exists():
        return
    print("Собираю карту с правками, 10-20 минут. НЕ ИГРАЙ, пока не увидишь ГОТОВО. Игру и Godot закрой, нужно около 5 ГБ памяти.", flush=True)
    for args in (["tools/port/build_streets.py"], ["tools/godot.py", "import"]):
        if subprocess.run([sys.executable, *args], cwd=ROOT).returncode:
            stop("карта не собралась, скинь текст выше Claude. Вернуть карту: python tools/port/build_streets.py --undo")
    if not (ROOT / "tools/port/blocks_check.py").exists():
        return
    print("Проверяю дома по числам...", flush=True)
    r = subprocess.run([sys.executable, "tools/port/blocks_check.py"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    (PLAN / "BLOCKS.txt").write_text(r.stdout + r.stderr, encoding="utf-8")
    bad = {}
    if r.returncode:
        print(r.stdout[-1200:])
        bad["A3"] = "Проверка домов нашла ошибки: docs/plan18/BLOCKS.txt. Исправь те, чья причина в твоих файлах, чужие пропусти"
    print("Робот проверяет двери, 5-10 минут...", flush=True)
    d = subprocess.run([sys.executable, "tools/godot.py", "doors"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    (PLAN / "DOORS.txt").write_text(d.stdout + d.stderr, encoding="utf-8")
    if d.returncode:
        print(d.stdout[-1200:])
        for w in ("A1", "A2", "A3"):
            bad[w] = (bad.get(w, "") + " Робот не вошёл в двери: docs/plan18/DOORS.txt. Дома P5, G7, N: A1. Школы S: A2. Мешает вещь на карте: A3. Чужие пропусти").strip()
    if not bad:
        print("ГОТОВО: дома стоят правильно, двери открываются.")
        return False
    if again:
        change(lambda b: [chat.add(b, w, text) for w, text in bad.items()])
    return again


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"ЧАСТЬ {b['phase']} НАПИСАНА: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/plan18/CHECK.md")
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
        stop("план 18 уже закончен. Чтобы начать снова, удали файл .agents/team18/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team18\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    run()


def run():
    tries = {}  # часть -> сколько раз ошибки проверки уже возвращали агентам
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
        n = b["phase"]
        if build(tries.get(n, 0) < 2):
            tries[n] = tries.get(n, 0) + 1
            print("Отдал агентам, они чинят.", flush=True)
            continue
        if gate():
            continue
        if b["phase"] >= len(b["names"]):
            break
        change(lambda b: b.update(phase=b["phase"] + 1))
    (TEAM / "STOP").write_text("done", encoding="utf-8")
    print("\nВСЕ ЧАСТИ ЗАКОНЧЕНЫ. Чтобы игра попала на GitHub, запусти залить.bat")


if __name__ == "__main__":
    main()
