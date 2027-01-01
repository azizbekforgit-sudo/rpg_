#!/usr/bin/env python3
"""Уборка папки игры: показывает, что занимает место, и удаляет только после ответа «д». Запуск: уборка.bat
Никогда не трогает: assets, scripts, inbox, music, tools/port/source, .agents/streets_base, планы в docs, ролики, .git (его только сжимает)."""
import os, pathlib, re, shutil, stat, subprocess, sys

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
KEEP = ("assets", "scripts", "inbox", "music", "scenes", "shaders", "addons", "tests", ".git", "tools/port/source", ".agents/streets_base")


def size(p):
    if not p.exists():
        return 0
    if p.is_file():
        return p.stat().st_size
    n = 0
    for d, _, files in os.walk(p):
        for f in files:
            try:
                n += os.path.getsize(os.path.join(d, f))
            except OSError:
                pass
    return n


def show(n):
    return f"{n / 1e9:.2f} ГБ" if n >= 1e9 else f"{n / 1e6:.0f} МБ" if n >= 1e6 else f"{n / 1e3:.0f} КБ"


def safe(p):
    """путь внутри папки игры и не из списка неприкосновенных"""
    r = p.resolve().relative_to(ROOT.resolve()).as_posix()
    return r != "." and not any(r == k or r.startswith(k + "/") or k.startswith(r + "/") for k in KEEP)


def remove(p):
    def again(fn, path, _):
        os.chmod(path, stat.S_IWRITE)
        fn(path)
    try:
        if p.is_dir():
            shutil.rmtree(p, onerror=again)
        else:
            os.chmod(p, stat.S_IWRITE)
            p.unlink()
        return True
    except OSError as e:
        print("   не удалилось:", p, e)
        return False


def finished_launchers():
    """запускатели команд, которые уже закончили (у команды лежит файл STOP)"""
    out = []
    for bat in ROOT.glob("*.bat"):
        m = re.search(r"tools\\(team\d+)\\launch\.py", bat.read_text(encoding="utf-8", errors="replace"))
        if m and (ROOT / ".agents" / m[1] / "STOP").exists():
            out.append(bat)
    return out


def ask(title, note, items):
    items = [(p, size(p)) for p in items if p.exists()]
    items = [(p, n) for p, n in items if n > 0]
    if not items:
        return 0
    total = sum(n for _, n in items)
    print(f"\n{title}: {show(total)}\n  {note}")
    for p, n in sorted(items, key=lambda x: -x[1])[:25]:
        print(f"   {show(n):>9}  {p}")
    if len(items) > 25:
        print(f"   … и ещё {len(items) - 25}")
    if input("  Удалить навсегда (мимо корзины)? д / н: ").strip().lower() not in ("д", "да", "y", "yes", "l"):
        print("  Оставил.")
        return 0
    freed = sum(n for p, n in items if remove(p))
    print(f"  Удалено: {show(freed)}")
    return freed


def main():
    print("Папка игры:", ROOT)
    print("\nСчитаю, что сколько занимает (это может занять минуту)...")
    top = sorted(((size(p), p.name + ("\\" if p.is_dir() else "")) for p in ROOT.iterdir()), reverse=True)
    whole = sum(n for n, _ in top)
    print(f"Вся папка: {show(whole)}. Самое большое:")
    for n, name in top[:14]:
        print(f"   {show(n):>9}  {name}")

    inside = lambda *names: [p for p in (ROOT / n for n in names) if p.exists() and safe(p)]
    a = inside("archive", ".agents/team21/map_before", ".agents/team1/tmp", ".agents/godot.log", "docs/proof", "docs/fix/robot", ".godot/bot_user", ".godot/queue")
    a += [p for p in finished_launchers() if safe(p)]
    a += [p for p in ROOT.rglob("__pycache__") if ".git" not in p.parts and safe(p)]
    a += [p for pat in ("*.tmp", "*.bad") for p in ROOT.rglob(pat) if ".git" not in p.parts and p.is_file() and safe(p)]
    freed = ask("А. Точно не нужно", "Старые запускатели и архивы, запасная копия карты до плана 21, снимки и журналы проверок, временные файлы.", a)

    b = inside("tools/port/streets_lib/cache", ".godot")
    freed += ask("Б. Вернётся само", "Кэш сборки карты и кэш Godot. Игра и карта не пострадают, но первый запуск игры после этого будет дольше на несколько минут: Godot заново прочитает модели и звуки.", b)

    near = [p for p in ROOT.parent.iterdir() if p.is_dir() and re.fullmatch(r"navoi-godot-do-team\d+", p.name)]
    if near:
        freed += ask("В. Старые копии игры рядом с папкой", "Полные копии игры, которые запускатели делали перед командами 5 и 6. Нужны, только если хочешь вернуться к игре тех дней.", near)
    other = [p for p in ROOT.parent.iterdir() if p.is_dir() and p.name == "navoi-build"]
    for p in other:
        print(f"\nРядом лежит {p} ({show(size(p))}). Не трогаю: не знаю, что это. Если не нужно, удали сам.")

    if shutil.which("git") and (ROOT / ".git").exists():
        before = size(ROOT / ".git")
        print(f"\nГ. История git: {show(before)}. Сжимаю (ничего не удаляется)...")
        subprocess.run(["git", "gc", "--prune=now", "--quiet"], cwd=ROOT)
        after = size(ROOT / ".git")
        print(f"  Стало {show(after)}")
        freed += max(0, before - after)

    print(f"\nГОТОВО. Освобождено {show(freed)}. Папка игры теперь {show(size(ROOT))}.")


if __name__ == "__main__":
    main()
