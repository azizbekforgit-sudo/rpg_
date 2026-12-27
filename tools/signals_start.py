#!/usr/bin/env python3
"""«исправка светофора.bat»: один агент по docs/plan13/PLAN.md. Готовит папку и данные, открывает агента в этом же окне, потом ищет опечатки.
Игру не запускает. Прервали или кончился лимит: запусти ещё раз, агент продолжит с первой пустой галочки в docs/plan13/TASKS.md."""
import os, pathlib, shutil, subprocess, sys, time
for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
PLAN = ROOT / "docs" / "plan13"
MODEL = "claude-sonnet-5-6"
MINE = ["исправка светофора.bat", "tools/signals_start.py", "tools/signals_real.py", "tools/signals_model.py", "docs/plan13", "assets/data/signals.json", "assets/data/signals_hide.json", "assets/data/ride_dialogs.json",
        "assets/props/new/svetofor_mashina.glb", "assets/props/new/svetofor_piyoda.glb"]
ASK = ("Read docs/plan13/PLAN.md completely, then do every unchecked task in docs/plan13/TASKS.md in order, without stopping and without asking questions. "
       "You are the only agent. Never run the game, tests or screenshots: only python tools/godot.py import and python tools/godot.py code. Answer in Russian.")
FIX = "python tools/godot.py code reports errors. Fix only these errors, commit only your files as docs/plan13/PLAN.md says, and finish. Never run the game."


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
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip() and git("commit", "-q", "-a", "-m", "Правки перед исправкой светофоров").returncode:
        stop("git не сохранил правки, скинь этот текст Claude")
    git("branch", "do-svetoforov")  # сюда можно вернуться
    print("Ставлю светофоры на настоящие места...", flush=True)
    if run("tools/signals_real.py") or run("tools/signals_real.py", "--hide"):
        stop("светофоры не посчитались, скинь текст выше Claude")
    added = git("add", "--", *MINE)
    saved = git("commit", "-q", "-m", "Светофоры и такси: места, секунды, диалоги и план", "--", *MINE)
    if added.returncode or saved.returncode:
        stop("git не сохранил план: " + added.stderr + saved.stdout + saved.stderr)
    mark.write_text(time.strftime("%d.%m.%Y %H:%M"), encoding="utf-8")


def agent(text):
    subprocess.run([shutil.which("claude"), "--model", MODEL, "--permission-mode", "auto", "-n", "SVETOFOR", text], cwd=ROOT)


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
    print(f"\nОсталось задач: {left}. Запусти этот файл ещё раз, агент продолжит." if left else "\nВСЁ НАПИСАНО. Открой ИГРАТЬ.bat, что смотреть: docs/plan13/CHECK.md. Понравилось: залить.bat")


if __name__ == "__main__":
    main()
