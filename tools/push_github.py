"""Отправка проекта на GitHub: коммит всего нового, проверка на ключи, push частями.
Обрыв не страшен: запусти ещё раз, продолжит с того же места. Силой (--force) не пушит."""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
URL = "https://github.com/azizbekforgit-sudo/rpg_"
STEP = 15  # коммитов за одну отправку
KEYS = (r"gsk_[A-Za-z0-9]{40}|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{50}"
        r"|AIza[A-Za-z0-9_-]{35}|sk_[0-9a-f]{40}|sk-ant-[A-Za-z0-9_-]{30}")


def git(*args, show=False, ok=False):
    r = subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT,
                       stdout=None if show else subprocess.PIPE, encoding="utf-8", errors="replace")
    if r.returncode and not ok:
        sys.exit("\nСТОП: не вышло git " + args[0] + ". Скопируй текст выше и пришли Claude.")
    return r.returncode if show else (r.stdout or "").strip()


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
    if os.path.exists(os.path.join(ROOT, ".git", "index.lock")):
        sys.exit("СТОП: git сейчас занят (агент работает?). Дождись конца и запусти снова.")
    remote = git("remote", "get-url", "origin", ok=True)
    if not remote:
        git("remote", "add", "origin", URL)
    elif remote.removesuffix(".git").rstrip("/") != URL:
        sys.exit("СТОП: origin указывает на другой репозиторий: " + remote)

    print("1/3 Сохраняю новое в коммит...")
    git("add", "-A")
    if git("diff", "--cached", "--name-only"):
        git("commit", "-q", "-m", "Снимок проекта перед отправкой на GitHub")

    print("2/3 Проверяю всю историю на ключи (может занять пару минут)...")
    found = git("log", "--oneline", "--name-only", "-G", KEYS, "HEAD")
    if found:
        sys.exit("СТОП: похоже на ключ в этих коммитах, ничего не отправлено:\n" + found)

    print("3/3 Отправляю на GitHub. Если откроется окно входа, войди как azizbekforgit-sudo.")
    git("fetch", "origin", show=True)
    base = git("rev-parse", "-q", "--verify", "refs/remotes/origin/main", ok=True)
    if base and git("merge-base", "--is-ancestor", base, "HEAD", show=True, ok=True):
        sys.exit("СТОП: на GitHub есть коммиты, которых нет здесь. Сначала запусти обновить.bat, потом снова залить.bat.")
    span = base + "..HEAD" if base else "HEAD"
    todo = git("rev-list", "--reverse", "--first-parent", span).split()
    if not todo:
        print("Всё уже отправлено.")
        return
    points = todo[STEP - 1::STEP]
    if not points or points[-1] != todo[-1]:
        points.append(todo[-1])
    for i, sha in enumerate(points, 1):
        print(f"\nЧасть {i} из {len(points)}")
        if git("push", "--progress", "origin", sha + ":refs/heads/main", show=True, ok=True):
            sys.exit("\nОборвалось. Запусти файл ещё раз, отправленное не пропадёт.")
    print("\nГОТОВО: " + URL)


main()
