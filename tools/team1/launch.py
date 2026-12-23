#!/usr/bin/env python3
"""Запуск команды 1 (Godot). Открывает окна по одному и ЖДЁТ, пока агент сам отметится в чате.
Не отметился: закрывает его окно и открывает снова. Потом это окно показывает, кто чем занят."""
import json, os, pathlib, shutil, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[2]
OLD = pathlib.Path(os.environ.get("NAVOI_OLD", r"C:\Users\ASUS\Desktop\navoi-gta"))  # старая игра, только чтение
TEAM = ROOT / ".agents" / "team1"
AGENTS = [("BOSS", "claude-sonnet-5-6", "2m"), ("S1", "claude-sonnet-5-6", "3m"), ("S2", "claude-sonnet-5-6", "3m"),
          ("S3", "claude-sonnet-5-6", "3m"), ("S4", "claude-sonnet-5-6", "3m")]
HINT, LIMIT, TRIES = 120, 240, 3  # секунд до подсказки, до перезапуска, сколько раз пробуем


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def ps(*args):
    return subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", *args], cwd=ROOT).returncode


def clear_old():
    """скрипты и сцены прошлого агента: в archive/before_team1, чтобы не было двух городов и двух машин. Ничего не удаляем"""
    kit = set((ROOT / "docs/port/KIT.txt").read_text(encoding="utf-8").split())
    to = ROOT / "archive/before_team1"
    for folder in ("scripts", "scenes", "tests", "shaders"):
        for f in sorted((ROOT / folder).rglob("*")) if (ROOT / folder).exists() else []:
            r = f.relative_to(ROOT).as_posix()
            if f.is_file() and r not in kit and r.removesuffix(".uid") not in kit:
                (to / r).parent.mkdir(parents=True, exist_ok=True)
                shutil.move(str(f), str(to / r))
                print("В архив:", r)
    (ROOT / "archive").mkdir(exist_ok=True)
    (ROOT / "archive/.gdignore").touch()


SETTINGS = [("application", "run/main_scene", '"res://scenes/navoi.tscn"'), ("physics", "3d/physics_engine", '"Jolt Physics"'),
            ("physics", "3d/default_gravity", "54.94"), ("physics", "common/physics_interpolation", "true"),
            ("rendering", "renderer/rendering_method", '"mobile"'), ("rendering", "anti_aliasing/quality/msaa_3d", "1"),
            ("display", "window/handheld/orientation", "4")]


def settings():
    """настройки проекта. Автозагрузки, которые ссылались на убранные скрипты, снимаются"""
    f = ROOT / "project.godot"
    lines = f.read_text(encoding="utf-8").splitlines()
    out, section = [], ""
    keys = {(a, b) for a, b, _ in SETTINGS}
    for line in lines:
        if line.startswith("["):
            section = line.strip("[] ")
        key = line.split("=", 1)[0]
        if (section, key) in keys or (section == "autoload" and "res://scripts/" in line):
            continue
        out.append(line)
    for a, b, v in SETTINGS:
        if f"[{a}]" not in out:
            out += ["", f"[{a}]", ""]
        out.insert(out.index(f"[{a}]") + 1, f"{b}={v}")
    f.write_text("\n".join(out) + "\n", encoding="utf-8")


def prepare():
    """перенос файлов старой игры до агентов: быстрее и без ошибок. Потом сохраняем как было"""
    if not (OLD / "src").exists():
        stop(f"нет старой игры: {OLD}. Впиши верный путь в начало tools/team1/launch.py")
    if not (ROOT / "project.godot").exists():
        stop("распакуй архив прямо в папку проекта, где лежит project.godot")
    sys.path.insert(0, str(ROOT / "tools"))
    import godot
    if not godot.find():
        p = input("Не нашёл Godot. Перетащи сюда файл Godot_v4.8-stable_win64.exe и нажми Enter: ").strip().strip('"')
        (ROOT / ".agents/godot_path.txt").write_text(p, encoding="utf-8")
    print("Godot:", godot.exe())
    if not (ROOT / ".git").exists():
        subprocess.run(["git", "init", "-q"], cwd=ROOT)
    if not (ROOT / "docs/port/PORT_REPORT.json").exists():
        ig = ROOT / ".gitignore"  # карта и видео в git не нужны: их всегда можно выгрузить заново
        have = ig.read_text(encoding="utf-8") if ig.exists() else ""
        add = [x for x in (".godot/", "assets/map/", "assets/story/*.ogv", "__pycache__/") if x not in have]
        if add:
            ig.write_text(have.rstrip() + "\n" + "\n".join(add) + "\n", encoding="utf-8")
        subprocess.run(["git", "add", "-A"], cwd=ROOT, capture_output=True)
        subprocess.run(["git", "commit", "-q", "-m", "до команды 1: что было"], cwd=ROOT, capture_output=True)
        clear_old()
        settings()
        if subprocess.run([sys.executable, "tools/port/port_all.py", str(OLD)], cwd=ROOT).returncode:
            stop("перенос файлов не прошёл, скинь этот текст Claude")
    print("Проверяю карту и людей в Godot, первый раз несколько минут", flush=True)
    if subprocess.run([sys.executable, "tools/godot.py", "test", "core"], cwd=ROOT).returncode:
        stop("проверка не прошла, скинь этот текст Claude")


def alive(name):
    try:
        return json.loads((TEAM / "tasks.json").read_text(encoding="utf-8"))["alive"].get(name, 0)
    except (OSError, ValueError, KeyError):
        return 0  # доску в этот миг переписывают


def command(name, model, every, plain):
    todo = (f"You are agent {name} of team 1. Your first command, right now: python tools/team1/chat.py {name} read . "
            "Then follow .agents/team1/TEAM.md and the plan in docs/plan1. Read the team chat and keep working through your tasks.")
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
        stop("команда 1 уже закончила. Чтобы начать снова, удали файл .agents/team1/STOP")
    prepare()
    subprocess.Popen(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", r".agents\team1\keep-awake.ps1"],
                     cwd=ROOT, creationflags=getattr(subprocess, "CREATE_NEW_CONSOLE", 0))
    lost = [a[0] for a in AGENTS if not open_agent(*a)]
    print()
    print(f"НА МЕСТЕ {len(AGENTS) - len(lost)} ИЗ {len(AGENTS)}" + (". Нет: " + ", ".join(lost) if lost else ". Можно отойти."), flush=True)
    while not (TEAM / "STOP").exists():
        time.sleep(60)
        print("\n" + time.strftime("%H:%M"), flush=True)
        subprocess.run([sys.executable, "tools/team1/chat.py", "BOSS", "board"], cwd=ROOT)
    print("РАБОТА ОКОНЧЕНА. Итог: docs/PORT_STATUS.md")


if __name__ == "__main__":
    main()
