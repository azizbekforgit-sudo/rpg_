"""Обновление папки с GitHub: берёт только новое, свои правки сохраняет.
Если обе стороны правили одно место, всё возвращает как было и говорит, где спор."""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NEW = "refs/remotes/origin/main"


def git(*args):
    r = subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
    return r.returncode, (r.stdout or "").strip()


def need(*args):
    code, out = git(*args)
    if code:
        sys.exit(out + "\n\nСТОП: не вышло git " + args[0] + ". Скопируй текст выше и пришли Claude.")
    return out


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
    for name in ("index.lock", "MERGE_HEAD", "rebase-merge", "rebase-apply"):
        if os.path.exists(os.path.join(ROOT, ".git", name)):
            sys.exit("СТОП: git занят или прошлое слияние не закончено (" + name + "). Напиши Claude.")

    print("1/3 Смотрю, что нового на GitHub...")
    need("fetch", "origin", "+refs/heads/main:" + NEW)
    news = need("log", "--no-merges", "--format=  %an: %s", "HEAD.." + NEW)
    if need("rev-list", "--count", "HEAD.." + NEW) == "0":
        print("Нового нет, папка уже свежая.")
        return
    print(news)

    if need("status", "--porcelain", "--untracked-files=no"):
        print("\n2/3 Сохраняю твои правки в коммит (на GitHub пока не отправляю)...")
        need("commit", "-q", "-a", "-m", "Мои правки перед обновлением с GitHub")
    else:
        print("\n2/3 Своих несохранённых правок нет.")

    print("3/3 Соединяю...")
    code, out = git("merge", "--no-edit", NEW)
    if code:
        both = git("diff", "--name-only", "--diff-filter=U")[1]
        if os.path.exists(os.path.join(ROOT, ".git", "MERGE_HEAD")):
            need("merge", "--abort")
        sys.exit("\nСТОП: сам соединить не смог. Папка осталась как была, ничего не потеряно.\n"
                 + ("Одно и то же место правили двое:\n" + both if both else out)
                 + "\nПришли этот текст Claude.")
    print("\nГОТОВО: папка обновлена.")


main()
