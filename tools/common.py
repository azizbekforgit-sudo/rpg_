#!/usr/bin/env python3
"""Несколько команд агентов в одной папке: очередь на общие файлы и коммиты без столкновений. Имя: W1, A3, K2...
  python tools/common.py W1 take scripts/game/hud.gd     занять файл перед правкой. Код 1: занят, делай другое и повтори через 5 минут
  python tools/common.py W1 give "W1-2: значки работ"    сохранить коммитом и отпустить все файлы, которые занял
  python tools/common.py W1 save "W1-1: двигатель" <файлы>   коммит своих файлов (ждёт, если git занят другой командой)
  python tools/common.py W1 code                         проверка скриптов: ошибки только в твоих файлах. Код 0: у тебя чисто
  python tools/common.py W1 list                         кто что занял
Занял: перечитай файл, вставь свои строки, give. Держать не дольше 10 минут; через 20 минут замок снимается сам."""
import json, os, pathlib, re, subprocess, sys, time

for s in (sys.stdout, sys.stderr):
    s.reconfigure(encoding="utf-8", errors="replace")
ROOT = pathlib.Path(os.environ.get("TEAM_ROOT") or pathlib.Path(__file__).resolve().parents[1])
DIR = ROOT / ".agents" / "common"
OLD, FRESH, WAIT = 1200, 180, 90  # с: замок брошен; файл правят прямо сейчас; сколько ждать в take
OWN = {"F1": r"^scripts/(cars/(enter|game_camera)\.gd|game/(keys|menu|touch|jobs)\.gd|core/game\.gd)",
       "F2": r"^scripts/(life/|people/ride_talk\.gd|game/stages/choice\.gd)",
       "F3": r"^scripts/(game/(hud|bigmap|guide)\.gd|game/stages/go_to\.gd|cars/road_graph\.gd)",
       "F4": r"^scripts/(game/(story|story_cars|mission_props)\.gd|game/stages/(?!go_to|choice)|world/film_street\.gd)",
       "F5": r"^scripts/(game/(wanted|crew|crew_logic)\.gd|people/(player|combat|combat_rules|fight_model|feel|npc_duty|npc_decide|crime_director|stimulus_bus)\.gd|weapons/|cars/crash)",
       "F6": r"^scripts/people/(people|npc_states|npc_life|npc_items|npc_view|npc_talk|npc_chatter|npc_roles|npc_zones|pose|foot_graph|poi|riders|room_people)\.gd",
       "F7": r"^scripts/(game/(taxi|passengers|clients|street_fare|phone[a-z_]*|garage|car_shop|shop_ui)\.gd|work/)",
       "F8": r"^scripts/(world/(?!film_street)|game/(words|sounds)\.gd|shop/)",
       "U1": r"^scripts/game/hud\.gd",
       "U2": r"^scripts/game/(minimap|map_shapes)\.gd",
       "U3": r"^scripts/game/(bigmap|map_icons)\.gd",
       "U4": r"^scripts/game/(world_marks|touch|words)\.gd",
       "M1": r"^scripts/cars/(traffic|traffic_core|driver_mood)\.gd",
       "M2": r"^scripts/people/(people|foot_graph)\.gd",
       "M3": r"^scripts/people/(combat|combat_rules|fight_model|player|clips|clip_player|react_clip|npc_states|npc_brain|npc_view)\.gd",
       "M4": r"^scripts/world/hide\.gd",
       "P1": r"^scripts/people/(people|npc_life|npc_zones|npc_brain|npc_states|riders)\.gd",
       "P2": r"^scripts/cars/(car_physics|car|crash|crash_rules|enter)\.gd",
       "P3": r"^scripts/(game/wanted|people/npc_duty)\.gd",
       "P4": r"^scripts/cars/(traffic|traffic_core|driver_mood)\.gd",
       "P5": r"^scripts/cars/return_car\.gd",
       "K1": r"^scripts/(people/(npc_decide|npc_stats|npc_roles|npc_brain|npc_states|combat|combat_rules|fight_model)\.gd|game/stages/fight\.gd)",
       "K2": r"^scripts/(cars/enter|people/(car_poses|clips|player))\.gd",
       "H": r"^scripts/cars/helis?\.gd",
       "W": r"^(scripts/work/|tests/test_(work|build|police|fire))",
       "R": r"^(scripts/work/|scripts/world/school|tools/play_bot|tools/check_doors|tests/test_(work|build|police|fire|school))",
       "D": r"^(scripts/world/(blocks|house_|own_)|scripts/people/|scripts/work/build/|tests/test_(own|goal|life|ramp|porter))"}


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=false", *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")


def calm(*args):
    """git, который ждёт чужой index.lock"""
    for _ in range(60):
        r = git(*args)
        if r.returncode == 0 or not re.search(r"index\.lock|cannot lock ref|unable to create", r.stderr, re.I):
            return r
        time.sleep(1)
    return r


def clean(path):
    p = pathlib.PurePosixPath(path.replace("\\", "/").removeprefix("res://"))
    if p.is_absolute() or ".." in p.parts or not (ROOT / p).is_file():
        raise SystemExit(f"Нет такого файла в проекте: {path}")
    return str(p)


def lock_of(path):
    return DIR / (path.replace("/", "__") + ".lock")


def holder(lock):
    try:
        who, path = lock.read_text(encoding="utf-8").split("\n")[:2]
        return who, path, time.time() - lock.stat().st_mtime
    except (OSError, ValueError):
        return None


def busy(path):
    """файл изменён, не сохранён в git и его трогали только что: в нём сейчас кто-то работает"""
    return bool(git("status", "--porcelain", "--", path).stdout.strip()) and time.time() - (ROOT / path).stat().st_mtime < FRESH


def take(who, path):
    lock, end, why = lock_of(path), time.time() + WAIT, ""
    while True:
        h = holder(lock)
        if h and h[0] != who and h[2] > OLD:
            lock.unlink(missing_ok=True)
            h = None
        if h and h[0] == who:
            os.utime(lock)
            print(f"{path} уже твой")
            return
        if h:
            why = f"занял {h[0]}, {h[2] / 60:.0f} мин назад"
        elif busy(path):
            why = "его прямо сейчас правит другая команда"
        else:
            try:
                fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(fd, f"{who}\n{path}\n".encode())
                os.close(fd)
                print(f"{path} твой. Перечитай его, вставь свои строки и сразу: give")
                return
            except (FileExistsError, PermissionError):
                pass
        if time.time() > end:
            print(f"ЗАНЯТ {path}: {why}. Делай другую задачу и повтори через 5 минут")
            raise SystemExit(1)
        time.sleep(3)


def commit(msg, files):
    if calm("add", "--", *files).returncode:
        raise SystemExit("git add не прошёл: проверь имена файлов")
    r = calm("commit", "-q", "-m", msg, "--", *files)
    text = r.stdout + r.stderr
    if r.returncode and not re.search(r"nothing to commit|no changes added|nothing added", text):
        raise SystemExit("git не сохранил: " + text[-600:])
    print("сохранено:", ", ".join(files))


def give(who, msg):
    mine = [(l, h[1]) for l in DIR.glob("*.lock") if (h := holder(l)) and h[0] == who]
    if not mine:
        print("У тебя нет занятых файлов")
        return
    commit(msg, [p for _, p in mine])
    f = DIR / f"{who}.json"  # чьи крючки: чтобы code видел ошибки и там
    old = json.loads(f.read_text(encoding="utf-8")) if f.exists() else []
    f.write_text(json.dumps(sorted(set(old) | {p for _, p in mine})), encoding="utf-8")
    for l, _ in mine:
        l.unlink(missing_ok=True)


def code(who):
    r = subprocess.run([sys.executable, "tools/godot.py", "code"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    f = DIR / f"{who}.json"
    hooks = set(json.loads(f.read_text(encoding="utf-8"))) if f.exists() else set()
    hooks |= {h[1] for l in DIR.glob("*.lock") if (h := holder(l)) and h[0] == who}
    own = OWN.get(who, OWN.get(who[0], r"$^"))  # команда 22: у каждого агента свои файлы
    mine, other = [], []
    for line in r.stdout.splitlines():
        m = re.match(r"([^:\s]+\.gd):", line)
        if m:
            (mine if re.search(own, m[1]) or m[1] in hooks else other).append(line)
    print("\n".join(mine))
    if other:
        print(f"Ещё {len(other)} в файлах других команд, не чини их:", ", ".join(sorted({l.split(':')[0] for l in other})))
    if r.returncode and not mine and not other:
        print(r.stdout[-1500:])
        raise SystemExit(1)
    print(f"ТВОИХ ОШИБОК: {len(mine)}" if mine else "OK, в твоих файлах чисто")
    raise SystemExit(1 if mine else 0)


def main():
    a = sys.argv[1:]
    if len(a) < 2 or not re.fullmatch(r"[A-Z]\d", a[0]):
        raise SystemExit(__doc__)
    who, do, rest = a[0], a[1], a[2:]
    DIR.mkdir(parents=True, exist_ok=True)
    if do == "take" and len(rest) == 1:
        take(who, clean(rest[0]))
    elif do == "give" and len(rest) == 1:
        give(who, rest[0])
    elif do == "save" and len(rest) > 1:
        commit(rest[0], rest[1:])
    elif do == "code":
        code(who)
    elif do == "list":
        for l in DIR.glob("*.lock"):
            if h := holder(l):
                print(f"{h[1]}: {h[0]}, {h[2] / 60:.0f} мин")
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
