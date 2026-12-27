#!/usr/bin/env python3
"""«улицы.bat»: план 15, улицы, тротуары, деревья и дома. Сначала сам, без ИИ, ставит готовый код и собирает карту (10-20 минут),
потом открывает одного агента на оставшиеся задачи docs/plan15/TASKS.md. Игру не запускает.
Прервали или кончился лимит: запусти ещё раз, продолжит с того же места.
  python tools/ulitsy_start.py --undo     вернуть карту и код, как было до улиц"""
import os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "docs" / "plan15"
PACK, BASE = PLAN / "pack", PLAN / "base"
MODEL = "claude-sonnet-5-6"
SAFE = "do-ulits"  # ветка: как было до улиц
DATA = ["assets/data/signals.json", "assets/data/foot_graph.json"]
IGNORE = ["assets/streets/", "tools/port/streets_lib/cache/", ".agents/streets_base/"]
NEEDS = ["numpy", "scipy", "shapely>=2.1", "opencv-python", "pillow", "zstandard", "lz4"]
ASK = ("Read docs/plan15/PLAN.md completely, then do every unchecked task in docs/plan15/TASKS.md in order, without stopping and without asking questions. "
       "You are the only agent. Never run the game, tests or screenshots. Never touch the friend's houses. Answer in Russian.")
FIX = "python tools/godot.py code reports errors. Fix only these errors, commit only your files as docs/plan15/PLAN.md says, and finish. Never run the game."


def stop(msg):
    print("\n[СТОП]", msg)
    raise SystemExit(1)


def run(*args):
    return subprocess.run([sys.executable, *args], cwd=ROOT).returncode


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def files():
    return [p.relative_to(PACK).as_posix() for p in sorted(PACK.rglob("*")) if p.is_file() and "__pycache__" not in p.parts]


def commit(paths, text):
    paths = [p for p in paths if (ROOT / p).exists()]
    a = git("add", "--", *paths)
    if a.returncode:
        stop("git не добавил файлы, скинь этот текст Claude:\n" + a.stderr)
    if git("diff", "--cached", "--quiet", "--", *paths).returncode:
        c = git("commit", "-q", "-m", text, "--", *paths)
        if c.returncode:
            stop("git не сохранил файлы, скинь этот текст Claude:\n" + c.stdout + c.stderr)


def step(name, fn):
    """каждый шаг один раз: отметка в docs/plan15/DONE.txt"""
    mark = PLAN / "DONE.txt"
    done = mark.read_text(encoding="utf-8").splitlines() if mark.exists() else []
    if name in done:
        return
    print(f"\n== {name}", flush=True)
    fn()
    mark.write_text("\n".join([*done, name]) + "\n", encoding="utf-8")


def libs():
    if run("-m", "pip", "install", "-q", *NEEDS) and run("-m", "pip", "install", "--user", "-q", *NEEDS):
        stop("не поставились библиотеки Python, скинь текст выше Claude")


def save():
    if run("tools/update_github.py"):
        stop("папка не обновилась, скинь текст выше Claude")
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед улицами").returncode:
        stop("git не сохранил правки, скинь этот текст Claude")
    if git("rev-parse", "--verify", "-q", SAFE).returncode and git("branch", SAFE).returncode:
        stop("не вышло запомнить старую версию (ветка " + SAFE + ")")


def put():
    """новые файлы копирую; три старых: если их правили после плана, соединяю обе правки"""
    lf = lambda p: p.read_bytes().replace(b"\r\n", b"\n")
    for n in files():
        new, old, now = PACK / n, BASE / n, ROOT / n
        now.parent.mkdir(parents=True, exist_ok=True)
        if not (old.exists() and now.exists()) or lf(now) in (lf(old), lf(new)):
            shutil.copyfile(new, now)
            continue
        tmp = [PLAN / f"merge_{k}.tmp" for k in ("now", "old", "new")]
        for t, src in zip(tmp, (now, old, new)):
            t.write_bytes(lf(src))
        r = subprocess.run(["git", "merge-file", "-p", *map(str, tmp)], cwd=ROOT, capture_output=True)
        for t in tmp:
            t.unlink()
        if r.returncode:
            stop(f"{n} правили после плана, сам соединить не смог. Файл не тронут. Скинь этот текст Claude")
        now.write_bytes(r.stdout)
        print("  соединил с твоими правками:", n)
    ig = ROOT / ".gitignore"
    text = ig.read_text(encoding="utf-8")
    add = [x for x in IGNORE if x not in text.splitlines()]
    if add:
        ig.write_text(text.rstrip("\n") + "\n" + "\n".join(add) + "\n", encoding="utf-8", newline="\n")


def build():
    print("Собираю улицы. Нужно около 5 ГБ свободной памяти: игру и Godot лучше закрыть.", flush=True)
    if run("tools/port/build_streets.py"):
        stop("улицы не собрались, скинь текст выше Claude. Вернуть как было: python tools/ulitsy_start.py --undo")


def ready():
    if run("tools/godot.py", "import"):
        stop("Godot не прочитал новые файлы, скинь текст выше Claude")
    commit([*files(), *DATA, ".gitignore", "улицы.bat", "tools/ulitsy_start.py", "docs/plan15"], "Улицы, тротуары, деревья и дома: план 15")


def agent(text):
    subprocess.run([shutil.which("claude"), "--model", MODEL, "--permission-mode", "auto", "-n", "ULITSY", text], cwd=ROOT)


def undo():
    if git("rev-parse", "--verify", "-q", SAFE).returncode:
        stop("улицы ещё не ставились, возвращать нечего")
    if run("tools/port/build_streets.py", "--undo"):
        stop("карта не вернулась, скинь текст выше Claude")
    back = ["scripts/world/city.gd", "scripts/world/trees.gd", "scripts/world/meadow.gd", *DATA]
    r = git("checkout", SAFE, "--", *back)
    if r.returncode:
        stop("код не вернулся: " + r.stderr)
    commit(back, "Вернул карту до улиц")
    (PLAN / "DONE.txt").unlink(missing_ok=True)
    print("\nВСЁ КАК БЫЛО. Чтобы поставить улицы снова: улицы.bat")


def main():
    os.chdir(ROOT)
    for tool in ("claude", "git"):
        if not shutil.which(tool):
            stop(f"не нашёл программу {tool}")
    if "--undo" in sys.argv:
        return undo()
    step("1. Библиотеки Python", libs)
    step("2. Сохраняю твою версию", save)
    step("3. Ставлю готовый код", put)
    step("4. Собираю карту", build)
    step("5. Godot читает новые файлы", ready)
    tasks = PLAN / "TASKS.md"
    if "- [ ]" in tasks.read_text(encoding="utf-8"):
        print("\nУЛИЦЫ УЖЕ СТОЯТ. Открываю агента на остальные задачи. Когда он напишет, что всё готово, набери /exit и нажми Enter.\n", flush=True)
        agent(ASK)
    for _ in range(3):
        print("Ищу опечатки в скриптах (игра не открывается)...", flush=True)
        if run("tools/godot.py", "code") == 0:
            break
        agent(FIX)
    else:
        stop("в скриптах остались ошибки, скинь текст выше Claude")
    left = tasks.read_text(encoding="utf-8").count("- [ ]")
    print(f"\nОсталось задач: {left}. Запусти этот файл ещё раз, агент продолжит." if left else "\nВСЁ НАПИСАНО. Открой ИГРАТЬ.bat, что смотреть: docs/plan15/CHECK.md. Понравилось: залить.bat")


if __name__ == "__main__":
    main()
