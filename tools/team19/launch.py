#!/usr/bin/env python3
"""Запуск «баги.bat». Команда 19: 4 агента Opus 5.6, без босса. Одна часть. Открывает окна тем, у кого есть задачи, ждёт, пока все сдадут,
закрывает их, собирает карту и останавливается: Азиз играет, пишет ошибки в docs/plan19/ERRORS.md и нажимает Enter. Игру не запускает.
Прервали или кончился лимит: запусти баги.bat ещё раз, продолжит с того же места."""
import os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "plan19"
MODEL, EVERY = "claude-opus-5-6", "10m"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("scripts/work", None), ("scripts/shop", None), ("tests/test_work", None), ("tests/test_build", None), ("tests/test_police", None), ("tests/test_fire", None), ("tests/test_shop", None), ("tools/port", "A3"), ("tools/films", "A1"), ("scripts/game", "A1"), ("scripts/people/npc_brain", "A1"), ("scripts/people/npc_talk", "A1"), ("scripts/people", "A2"), ("scripts/world/tree", "A2"), ("scripts/world/meadow", "A2"), ("scripts/world/props", "A3"), ("scripts/world/prop_", "A3"), ("scripts/world/hide", "A3"), ("scripts/world/signal", "A3"), ("scripts/world/city", "A3"), ("scripts/world/lamp", "A3"), ("scripts/cars", "A3"), ("scripts/world", "A4"), ("tests/", "A4")]
NEW, TAKEN = "## Новые", "## Уже отдано агентам"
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
    stop("не читается .agents/team19/tasks.json")


def left(who=None):
    b = board()
    return [t for t in b["tasks"] if t["phase"] == b["phase"] and t["status"] != "done" and who in (None, t["who"])]


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def prepare():
    """один раз: сохранить правки Азиза, взять новое с GitHub, запомнить старую версию"""
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    print("Готовлю папку: твои правки сохраняю, новое беру с GitHub...", flush=True)
    if subprocess.run([sys.executable, "tools/update_github.py"], cwd=ROOT).returncode:
        stop("папка не обновилась, скинь текст выше Claude")
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед агентами 19").returncode:
        stop("git не сохранил твои правки, скинь этот текст Claude")
    if git("rev-parse", "--verify", "-q", "do-bagov-19").returncode and git("branch", "do-bagov-19").returncode:
        stop("не вышло запомнить старую версию (ветка do-bagov-19)")
    mine = ["баги.bat", "tools/team19/launch.py", "tools/team19/chat.py", "docs/plan19"] + [f".agents/team19/{n}" for n in ("TEAM.md", "tasks.json", "keep-awake.ps1")]
    added = git("add", "--", *mine)
    saved = git("commit", "-q", "-m", "План 19: задачи и доска", "--", *mine)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")
    print("Папка готова.", flush=True)


def command(name, plain):
    todo = (f"You are agent {name} of team 19. Your first command, right now: python tools/team19/chat.py {name} read . "
            "Then read .agents/team19/TEAM.md, the rules and your tasks in docs/plan19/PLAN.md, and do all your tasks one after another without stopping. "
            "Never run the game, not even headless: no godot.py test, shot or doors, no screenshots. python tools/godot.py code is mandatory before done.")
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
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/plan19/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоей папки: docs/plan19/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/plan19/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/plan19/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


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


def build(again):
    """карта заново, пока агенты закрыты; игра не открывается. True: ошибку отдали A3"""
    print("Собираю карту с правками, 10-20 минут. НЕ ИГРАЙ, пока не увидишь ГОТОВО. Окно не закрывай.", flush=True)
    keep(False)
    for args in (["tools/port/build_streets.py"], ["tools/godot.py", "import"], ["tools/port/blocks_check.py"]):
        r = subprocess.run([sys.executable, *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
                           env={**os.environ, "PYTHONIOENCODING": "utf-8", "PYTHONUTF8": "1"})
        (PLAN / "BUILD.txt").write_text(" ".join(args) + "\n" + "\n".join((r.stdout + r.stderr).splitlines()[-80:]), encoding="utf-8")
        print(f"  {args[0]}: {'готово' if r.returncode == 0 else 'ОШИБКА'}", flush=True)
        if r.returncode:
            keep(True)
            print("  В игре оставлена прежняя карта.", flush=True)
            if again:
                change(lambda b: chat.add(b, "A3", f"Сборка упала на {args[0]}: docs/plan19/BUILD.txt. Найди причину и исправь, если она в твоих файлах. Карту сам не собирай"))
            else:
                print("!!! КАРТА НЕ СОБРАЛАСЬ. Скинь Claude файл docs/plan19/BUILD.txt", flush=True)
            return again
    print("ГОТОВО: карта собрана.", flush=True)
    return False


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"НАПИСАНО: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/plan19/CHECK.md")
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
    if (ROOT / ".agents/team21/tasks.json").exists() and not (ROOT / ".agents/team21/STOP").exists():
        stop("сначала дай закончить «старт 21.bat»: обе команды в конце собирают карту и сломают её друг другу")
    for pid in windows(r"tools/team19/chat\.py"):  # только свои окна прошлого запуска
        subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)
    if (TEAM / "STOP").exists():
        stop("план 19 уже закончен. Чтобы начать снова, удали файл .agents/team19/STOP")
    ig = ROOT / ".gitignore"  # запас карты в git не кладём
    text = ig.read_text(encoding="utf-8")
    if ".agents/team19/map_before/" not in text:
        ig.write_text(text.rstrip("\n") + "\n.agents/team19/map_before/\n", encoding="utf-8")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team19\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    run()


def run():
    tries = {}  # часть -> сколько раз ошибки проверки уже возвращали агентам
    while True:
        b = board()
        print(f"\n{b['names'][str(b['phase'])]}", flush=True)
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
    print("\nГОТОВО. Чтобы игра попала на GitHub, запусти залить.bat")


if __name__ == "__main__":
    main()
