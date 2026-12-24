#!/usr/bin/env python3
"""Запуск команды 4 (новые районы, 4 агента, без босса). Открывает окна по одному и ЖДЁТ, пока агент сам отметится в чате.
Не отметился: закрывает его окно и открывает снова. Потом это окно показывает, кто чем занят, а когда все сдали, само собирает город. Игру не запускает."""
import json, os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[2]
TEAM = ROOT / ".agents" / "team4"
AGENTS = [("A1", "claude-sonnet-5-6", "2m"), ("A2", "claude-sonnet-5-6", "2m"), ("A3", "claude-sonnet-5-6", "2m"), ("A4", "claude-sonnet-5-6", "2m")]
HINT, LIMIT, TRIES = 120, 240, 3  # секунд до подсказки, до перезапуска, сколько раз пробуем


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def ps(*args):
    return subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", *args], cwd=ROOT).returncode


def build():
    return subprocess.run([sys.executable, "tools/port/build_city.py"], cwd=ROOT, env={**os.environ, "PYTHONIOENCODING": "utf-8"}).returncode


def commit(text):
    subprocess.run(["git", "add", "-A"], cwd=ROOT, capture_output=True)
    subprocess.run(["git", "commit", "-q", "-m", text], cwd=ROOT, capture_output=True)


def prepare():
    """сохранить как было и поставить все новые районы на карту"""
    mark = TEAM / "PREPARED"
    if mark.exists():
        return
    try:
        import numpy, scipy, PIL, lz4, zstandard  # noqa: F401
    except ImportError:
        print("Ставлю библиотеки", flush=True)
        if subprocess.run([sys.executable, "-m", "pip", "install", "--quiet", "numpy", "scipy", "pillow", "lz4", "zstandard"]).returncode:
            stop("не поставились библиотеки, скинь этот текст Claude")
    commit("до новых районов")
    print("Ставлю новые районы на карту, 2-6 минут. Игру пока не открывай.", flush=True)
    if build():
        stop("новые районы не встали, скинь этот текст Claude")
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def left():
    try:
        return [t for t in json.loads((TEAM / "tasks.json").read_text(encoding="utf-8"))["tasks"] if t["status"] != "done"]
    except (OSError, ValueError, KeyError):
        return [None]  # доску в этот миг переписывают


def alive(name):
    try:
        return json.loads((TEAM / "tasks.json").read_text(encoding="utf-8"))["alive"].get(name, 0)
    except (OSError, ValueError, KeyError):
        return 0  # доску в этот миг переписывают


def command(name, model, every, plain):
    todo = (f"You are agent {name} of team 4. Your first command, right now: python tools/team4/chat.py {name} read . "
            "Then follow .agents/team4/TEAM.md and the plan in docs/plan6. Read the team chat and work through your tasks. Never run the game or tests.")
    if plain:
        todo += " Do not stop between tasks. When you have none left, stop."
    else:
        todo = f"/loop {every} " + todo
    return f'cmd.exe /k title {name} & claude --model {model} --permission-mode auto -n {name} "{todo}"'


def open_agent(name, model, every):
    for n in range(1, TRIES + 1):
        since = time.time()
        print(f"{name}: открываю окно" + (f", попытка {n}" if n > 1 else ""), flush=True)
        win = subprocess.Popen(command(name, model, every, n > 1), cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
        told = False
        while time.time() - since < LIMIT:
            if alive(name) > since:
                print(f"{name}: на месте, {time.time() - since:.0f} с", flush=True)
                return True
            if win.poll() is not None:
                break  # окно закрыли
            if not told and time.time() - since > HINT:
                told = True
                print(f"{name}: пока молчит. Посмотри его окно: если там вопрос, ответь Yes", flush=True)
            time.sleep(2)
        subprocess.run(["taskkill", "/PID", str(win.pid), "/T", "/F"], capture_output=True)
        time.sleep(5)
    print(f"{name}: НЕ ЗАПУСТИЛСЯ. Сделай скриншот его окна", flush=True)
    return False


def main():
    os.chdir(ROOT)
    for tool in ("claude", "node", "git"):
        if not shutil.which(tool):
            stop(f"не нашёл программу {tool}")
    if ps("tools/team1/stop.ps1", "-Keep", str(os.getpid())):
        stop("старые окна не закрылись, закрой их руками и нажми снова")
    if (TEAM / "STOP").exists():
        stop("команда 4 уже закончила. Чтобы начать снова, удали файл .agents/team4/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team4\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    todo = {t["who"] for t in left() if t}
    lost = [a[0] for a in AGENTS if a[0] in todo and not open_agent(*a)]
    print()
    print(f"НА МЕСТЕ {len(AGENTS) - len(lost)} ИЗ {len(AGENTS)}" + (". Нет: " + ", ".join(lost) if lost else ". Можно отойти."), flush=True)
    n = 0
    while left():
        time.sleep(20)
        n += 1
        if n % 6 == 0:
            print("\n" + time.strftime("%H:%M"), flush=True)
            subprocess.run([sys.executable, "tools/team4/chat.py", "A1", "board"], cwd=ROOT)
    print("\nВсе сдали. Собираю город, 2-6 минут. Игру закрой.", flush=True)
    if build():
        stop("город не собрался, скинь этот текст Claude. Потом нажми start-team-4.bat ещё раз")
    commit("новые районы: дороги, жители, предметы")
    (TEAM / "STOP").write_text("done", encoding="utf-8")
    print("\nГОТОВО. Открывай ИГРАТЬ.bat и смотри сам. Окна агентов можно закрыть: stop-team.bat")


if __name__ == "__main__":
    main()
