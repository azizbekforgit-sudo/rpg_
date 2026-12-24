#!/usr/bin/env python3
"""Запуск команды 3 (новый город, машины, жители). Открывает окна по одному и ЖДЁТ, пока агент сам отметится в чате.
Не отметился: закрывает его окно и открывает снова. Потом это окно показывает, кто чем занят."""
import json, os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[2]
OLD = pathlib.Path(os.environ.get("NAVOI_OLD", r"C:\Users\ASUS\Desktop\navoi-gta"))  # старая игра, только чтение
TEAM = ROOT / ".agents" / "team3"
AGENTS = [("A1", "claude-sonnet-5-6", "2m"), ("A2", "claude-sonnet-5-6", "2m"), ("A3", "claude-sonnet-5-6", "2m")]
HINT, LIMIT, TRIES = 120, 240, 3  # секунд до подсказки, до перезапуска, сколько раз пробуем


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def ps(*args):
    return subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", *args], cwd=ROOT).returncode


def prepare():
    """сохранить как было, запечь новые места в карту, добавить предметы и жителей"""
    place = OLD / "tools/push/out/game_fix.rbxl"
    if not place.exists():
        stop(f"нет карты старой игры: {place}")
    for n in ("inbox/_info_new_for_friend/placement.json", "inbox/_info_vosxod/placement.json", "inbox/_info_gpt_all/manifest.json"):
        if not (ROOT / n).exists():
            stop(f"нет файла {n}")
    mark = TEAM / "PREPARED"
    if not mark.exists():
        try:
            import numpy, scipy, PIL  # noqa: F401
        except ImportError:
            print("Ставлю scipy и pillow", flush=True)
            if subprocess.run([sys.executable, "-m", "pip", "install", "--quiet", "numpy", "scipy", "pillow"]).returncode:
                stop("не поставились scipy и pillow, скинь этот текст Claude")
        subprocess.run(["git", "add", "-A"], cwd=ROOT, capture_output=True)
        subprocess.run(["git", "commit", "-q", "-m", "до новых мест города"], cwd=ROOT, capture_output=True)
        env = {**os.environ, "PYTHONIOENCODING": "utf-8"}
        for cmd in (["tools/port/export_map.py", str(place), str(ROOT)], ["tools/port/city_new.py"], ["tools/port/new_things.py"]):
            print("Готовлю:", cmd[0], "(до 3 минут)", flush=True)
            if subprocess.run([sys.executable, *cmd], cwd=ROOT, env=env).returncode:
                stop("подготовка не прошла, скинь этот текст Claude")
        mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")
    print("Проверяю в Godot, первый раз дольше: 130 новых предметов", flush=True)
    if subprocess.run([sys.executable, "tools/godot.py", "test", "core"], cwd=ROOT).returncode:
        stop("проверка не прошла, скинь этот текст Claude")


def alive(name):
    try:
        return json.loads((TEAM / "tasks.json").read_text(encoding="utf-8"))["alive"].get(name, 0)
    except (OSError, ValueError, KeyError):
        return 0  # доску в этот миг переписывают


def command(name, model, every, plain):
    todo = (f"You are agent {name} of team 3. Your first command, right now: python tools/team3/chat.py {name} read . "
            "Then follow .agents/team3/TEAM.md and the plan in docs/plan3. Read the team chat and keep working through your tasks.")
    if plain:
        todo += " Do not stop between tasks: when you have none, run the chat command wait 90 and read again."
    else:
        todo = f"/loop {every} " + todo
    return f'cmd.exe /k title {name} & claude --model {model} --add-dir "{OLD}" --permission-mode auto -n {name} "{todo}"'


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
        stop("команда 3 уже закончила. Чтобы начать снова, удали файл .agents/team3/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team3\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    lost = [a[0] for a in AGENTS if not open_agent(*a)]
    print()
    print(f"НА МЕСТЕ {len(AGENTS) - len(lost)} ИЗ {len(AGENTS)}" + (". Нет: " + ", ".join(lost) if lost else ". Можно отойти."), flush=True)
    while not (TEAM / "STOP").exists():
        time.sleep(60)
        print("\n" + time.strftime("%H:%M"), flush=True)
        subprocess.run([sys.executable, "tools/team3/chat.py", "A1", "board"], cwd=ROOT)
    print("РАБОТА ОКОНЧЕНА. Итог: docs/plan3/REPORT.md")


if __name__ == "__main__":
    main()
