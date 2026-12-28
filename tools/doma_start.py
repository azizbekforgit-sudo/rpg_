#!/usr/bin/env python3
"""План 18: двери домов и школ, занос на пробел с поворотом, светофоры у бордюра. Код уже написан, ИИ не нужен.
Зовёт «дома.bat» перед агентами. Игру не запускает. Прервали: запусти ещё раз, продолжит с того же места.
  python tools/doma_start.py            только поставить, без агентов
  python tools/doma_start.py --undo     вернуть код и карту, как было до плана 18"""
import os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "docs" / "plan18"
PACK, BASE = PLAN / "pack", PLAN / "base"
SAFE = "do-domov"  # ветка: как было до плана 18
DATA = ["assets/data/road_graph.json", "assets/data/signals.json", "assets/data/foot_graph.json"]  # их меняет сборка карты
NEEDS = ["numpy", "scipy", "shapely>=2.1", "opencv-python", "pillow", "zstandard", "lz4"]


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
    """каждый шаг один раз: отметка в docs/plan18/DONE.txt"""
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
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед домами").returncode:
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


def build():
    print("Собираю карту, 10-20 минут. НЕ ИГРАЙ, пока не увидишь ГОТОВО: в это время дома стоят без дверей. Игру и Godot закрой, нужно около 5 ГБ памяти.", flush=True)
    if run("tools/port/build_streets.py"):
        stop("карта не собралась, скинь текст выше Claude. Вернуть как было: python tools/doma_start.py --undo")


def ready():
    if run("tools/godot.py", "import"):
        stop("Godot не прочитал новые файлы, скинь текст выше Claude")
    commit([*files(), *DATA, "дома.bat", "tools/doma_start.py", "docs/plan18"], "Двери домов и школ, занос на пробел, светофоры у бордюра: план 18")


def doors():
    """робот без окна заходит в дома и школы; закрытые двери уйдут агентам, а не потеряются"""
    print("Робот проверяет двери: по 12 частых домов и все школы. Минут 5-10, окно игры не открывается.", flush=True)
    r = subprocess.run([sys.executable, "tools/godot.py", "doors"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    (PLAN / "DOORS.txt").write_text(r.stdout + r.stderr, encoding="utf-8")
    print(r.stdout[-1500:])
    print("ДВЕРИ ОТКРЫВАЮТСЯ" if r.returncode == 0 else "Часть дверей закрыта, список в docs/plan18/DOORS.txt. Агенты получат его первым делом.", flush=True)


def undo():
    if git("rev-parse", "--verify", "-q", SAFE).returncode:
        stop("план 18 ещё не ставился, возвращать нечего")
    old = [n for n in [*files(), *DATA] if git("cat-file", "-e", f"{SAFE}:{n}").returncode == 0]
    r = git("checkout", SAFE, "--", *old)
    if r.returncode:
        stop("код не вернулся: " + r.stderr)
    commit(old, "Вернул код до домов")
    (PLAN / "DONE.txt").unlink(missing_ok=True)
    print("Код вернул. Теперь собираю старую карту. НЕ ИГРАЙ 15 минут.", flush=True)
    if run("tools/port/build_streets.py") or run("tools/godot.py", "import"):
        stop("карта не собралась, скинь текст выше Claude")
    commit(DATA, "Вернул карту до домов")
    print("\nВСЁ КАК БЫЛО.")


STEPS = (("1. Библиотеки Python", libs), ("2. Сохраняю твою версию", save), ("3. Ставлю готовый код", put),
         ("4. Собираю карту", build), ("5. Godot читает новые файлы", ready), ("6. Робот проверяет двери", doors))


def main():
    os.chdir(ROOT)
    if not shutil.which("git"):
        stop("не нашёл программу git")
    if "--undo" in sys.argv:
        return undo()
    for name, fn in STEPS:
        step(name, fn)
    print("\nГОТОВО. Открой ИГРАТЬ.bat")


if __name__ == "__main__":
    main()
