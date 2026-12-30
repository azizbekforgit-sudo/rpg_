#!/usr/bin/env python3
"""Старые запускатели, чьи команды закончили, в папку archive. Ничего не удаляет."""
import pathlib, shutil, sys

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(__file__).resolve().parents[1]
OLD = ["город.bat", "дороги.bat", "дома.bat", "логика.bat", "профессии.bat", "ремонт.bat", "старт корзинка.bat", "stop-team.bat", "doma.zip", "dorogi.zip"]
to = ROOT / "archive"
to.mkdir(exist_ok=True)
n = 0
for name in OLD + ["убрать старое.bat"]:
    if (ROOT / name).exists():
        shutil.move(str(ROOT / name), str(to / name))
        print("убрал:", name)
        n += 1
print(f"Готово, убрал {n}. Всё лежит в папке archive, её можно удалить.")
