#!/usr/bin/env python3
"""«светофор арка.bat»: один агент по docs/plan14/PLAN.md. Готовит папку и данные, открывает агента в этом же окне, потом ищет опечатки.
Игру не запускает. Прервали или кончился лимит: запусти ещё раз, агент продолжит с первой пустой галочки в docs/plan14/TASKS.md."""
import os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "docs" / "plan14"
MODEL = "claude-sonnet-5-6"
MINE = ["светофор арка.bat", "tools/arka_start.py", "tools/signals_real.py", "tools/signals_arka.py", "docs/plan14", "docs/plan13/SIGNALS.md", "assets/data/signals.json",
        "assets/props/new/svetofor_arka_1.glb", "assets/props/new/svetofor_arka_2.glb", "assets/props/new/svetofor_arka_3.glb"]
ASK = ("Read docs/plan14/PLAN.md completely, then do every unchecked task in docs/plan14/TASKS.md in order, without stopping and without asking questions. "
       "You are the only agent. Never run the game, tests or screenshots: only python tools/godot.py import and python tools/godot.py code. Answer in Russian.")
FIX = "python tools/godot.py code reports errors. Fix only these errors, commit only your files as docs/plan14/PLAN.md says, and finish. Never run the game."


def stop(msg):
    print("[СТОП]", msg)
    raise SystemExit(1)


def run(*args):
    return subprocess.run([sys.executable, *args], cwd=ROOT).returncode


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def prepare():
    """один раз: сохранить правки, взять новое с GitHub, посчитать данные светофоров"""
    mark = PLAN / "PREPARED"
    if mark.exists():
        return
    print("Готовлю папку: правки сохраняю, новое беру с GitHub...", flush=True)
    if run("tools/update_github.py"):
        stop("папка не обновилась, скинь текст выше Claude")
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед светофором-аркой").returncode:
        stop("git не сохранил правки, скинь этот текст Claude")
    git("branch", "do-arki")  # сюда можно вернуться
    print("Считаю места арок...", flush=True)
    if run("tools/signals_real.py"):
        stop("светофоры не посчитались, скинь текст выше Claude")
    added = git("add", "--", *MINE)
    saved = git("commit", "-q", "-m", "Светофор-арка: модели, места и план", "--", *MINE)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def agent(text):
    subprocess.run([shutil.which("claude"), "--model", MODEL, "--permission-mode", "auto", "-n", "ARKA", text], cwd=ROOT)


def main():
    os.chdir(ROOT)
    for tool in ("claude", "git"):
        if not shutil.which(tool):
            stop(f"не нашёл программу {tool}")
    prepare()
    if "- [ ]" in (PLAN / "TASKS.md").read_text(encoding="utf-8"):
        print("\nОткрываю агента. Когда он напишет, что всё готово, набери /exit и нажми Enter.\n", flush=True)
        agent(ASK)
    for _ in range(2):
        print("Ищу опечатки в скриптах (игра не открывается)...", flush=True)
        if run("tools/godot.py", "code") == 0:
            break
        agent(FIX)
    else:
        if run("tools/godot.py", "code"):
            stop("в скриптах остались ошибки, скинь текст выше Claude")
    left = (PLAN / "TASKS.md").read_text(encoding="utf-8").count("- [ ]")
    print(f"\nОсталось задач: {left}. Запусти этот файл ещё раз, агент продолжит." if left else "\nВСЁ НАПИСАНО. Открой ИГРАТЬ.bat, подъедь к И. Каримов – Амир Темур. Понравилось: залить.bat")


if __name__ == "__main__":
    main()
