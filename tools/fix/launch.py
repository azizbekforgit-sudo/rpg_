#!/usr/bin/env python3
"""Запуск «ремонт.bat»: 4 агента Opus 5.6 (R1-R4), без босса, одна часть. Открывает 4 окна, ждёт, пока все сдадут, закрывает их,
потом Азиз играет, пишет ошибки в docs/fix/ERRORS.md и нажимает Enter. Чужие окна не закрывает.
Прервали или кончился лимит: запусти ещё раз, продолжит с того же места."""
import json, os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import chat  # noqa: E402
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import common  # noqa: E402

ROOT, TEAM, PLAN = chat.ROOT, chat.DIR, chat.ROOT / "docs" / "fix"
MODEL, EVERY = "claude-opus-5-6", "10m"
HINT, LIMIT, TRIES, QUIET = 120, 300, 3, 45  # с до подсказки, с до перезапуска, попыток; мин молчания до предупреждения
FOLDERS = [("scripts/work/fire", "R2"), ("tests/test_fire", "R2"), ("scripts/world/school", "R3"), ("tests/test_school", "R3"), ("tools/check_doors", "R3"), ("scripts/work/build", "R4"), ("scripts/work/police", "R4"), ("tests/test_build", "R4"), ("tests/test_police", "R4"), ("scripts/work", "R1"), ("tools/play_bot", "R1"), ("tests/test_work", "R1"), ("scripts/cars/enter", "R1"), ("scripts/game/guide", "R1")]
NEW, TAKEN = "## Новые", "## Уже отдано агентам"
MINE = ["ремонт.bat", "tools/common.py", "tools/fix", "docs/fix", ".agents/fix/TEAM.md", ".agents/fix/tasks.json", ".agents/fix/keep-awake.ps1"]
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
    stop("не читается .agents/fix/tasks.json")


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
    for name in ("docs/fix/PLAN.md", "docs/work/PLAN.md", "tools/common.py", ".agents/fix/TEAM.md"):
        if not (ROOT / name).exists():
            stop(f"нет файла {name}, скинь этот текст Claude")
    added = git("add", "--", *MINE)
    saved = git("commit", "-q", "-m", "Ремонт профессий: план", "--", *MINE)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def command(name, plain):
    todo = (f"You are agent {name} of the repair team. Your first command, right now: python tools/fix/chat.py {name} read . "
            "Then read .agents/fix/TEAM.md, docs/fix/PLAN.md and docs/work/PLAN.md in full and do all your tasks one after another without stopping. "
            f"Never run the game; screenshots only where the plan allows. Another team may be working in the same folder: use tools/common.py for shared files, commits and the code check. python tools/common.py {name} code is mandatory before done.")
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
        print("Godot не смог прочитать проект, но файл не назвал. Полный текст: docs/fix/SYNTAX.txt")
        return False
    change(lambda b: [chat.add(b, w, "Ошибки в скриптах твоих файлов: docs/fix/SYNTAX.txt. Исправь только их") for w in sorted(who)])
    print("Нашлись ошибки, отдал:", ", ".join(sorted(who)))
    return True


def errors():
    """новые ошибки Азиза из файла -> задачи всем четверым"""
    f = PLAN / "ERRORS.md"
    text = f.read_text(encoding="utf-8-sig")
    if NEW not in text or TAKEN not in text:
        stop(f"в docs/fix/ERRORS.md пропали строки «{NEW}» и «{TAKEN}», верни их")
    head, rest = text.split(NEW, 1)
    fresh, old = rest.split(TAKEN, 1)
    if not fresh.strip():
        return False
    stamp = time.strftime("%d.%m %H:%M")
    n = 1 + len(list(PLAN.glob("errors_*.md")))
    name = f"errors_{n}.md"
    (PLAN / name).write_text(f"# Ошибки Азиза, {stamp}\n\n{fresh.strip()}\n", encoding="utf-8")
    f.write_text(f"{head}{NEW}\n\n\n{TAKEN}\n\n### {stamp}\n{fresh.strip()}\n{old}", encoding="utf-8")
    change(lambda b: [chat.add(b, w, f"Ошибки Азиза: docs/fix/{name}. Возьми те, чья причина в твоих файлах, найди причину и исправь. Чужие пропусти. Нет твоих: сразу сдай") for w in chat.WHO])
    return True


def gate():
    """Азиз играет; Enter: дальше или чинить ошибки. True: чиним, часть та же"""
    b = board()
    print("\n" + "=" * 60)
    print(f"РЕМОНТ НАПИСАН: {b['names'][str(b['phase'])]}")
    print("1. Открой ИГРАТЬ.bat и поиграй 10 минут. Что смотреть: docs/fix/CHECK.md")
    print("2. Нашёл ошибки: запиши в открывшийся ERRORS.md под «Новые» и сохрани файл.")
    print("3. Закрой игру и нажми здесь Enter.")
    print("   Ошибки записаны: агенты сначала исправят их. Ошибок нет: ремонт закончен.")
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
        stop("ремонт уже закончен. Чтобы начать снова, удали файл .agents/fix/STOP")
    for pid in windows(r"-n R[1-4]\s.*\.agents/fix"):  # свои окна прошлого запуска
        subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)
    others = windows(r"-n [A-Z][1-9]\s.*\.agents/(?!fix)")
    if others:
        print("Рядом работает ещё одна команда. Её окна не трогаю, общие файлы агенты берут по очереди.", flush=True)
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\fix\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    while True:
        for _ in range(3):  # опечатки чинят не больше трёх раз подряд
            if left():
                work()
            if not syntax():
                break
        if left():
            work()
        if not gate():
            break
    (TEAM / "STOP").write_text("done", encoding="utf-8")
    print("\nРЕМОНТ ГОТОВ. Чтобы игра попала на GitHub, запусти залить.bat")


if __name__ == "__main__":
    main()
