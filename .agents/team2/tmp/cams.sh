# пять камер из плана: имя at look. usage: sh cams.sh префикс [доп. ключи]
p=$1; shift
for a in "farhod 466,0.3,1016 551,7,983" "monument 489,1.3,1023 511,4.5,1018" "sport 450,0.3,1026 384,6,1051" "letters 462,1.3,1075 425,3,1040" "tsum 165,0.7,330 90,7,340"; do
  set -- $a "$@"; n=$1; at=$2; look=$3; shift 3
  echo "== $n"; python tools/godot.py shot ${p}_$n --at $at --look $look "$@" | grep -E "FPS|ERROR"
done
