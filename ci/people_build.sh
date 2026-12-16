#!/bin/bash
# Build the game's people from Microsoft Rocketbox (MIT): <rocketbox checkout> <out dir>
set -e
RB=$1; OUT=$2
mkdir -p $OUT
HERE=$(cd $(dirname $0) && pwd)
# East Asian faces first, as on Taiwan's streets, then a few others
PEOPLE="f:Adults/Female_Adult_03 f:Adults/Female_Adult_11 f:Professions/Business_Female_03 f:Professions/Sports_Female_02 f:Professions/Medical_Female_01 f:Adults/Female_Adult_05 f:Adults/Female_Adult_14
m:Adults/Male_Adult_09 m:Adults/Male_Adult_10 m:Professions/Business_Male_02 m:Professions/Business_Male_01 m:Adults/Male_Adult_07 m:Adults/Male_Adult_02 m:Adults/Male_Adult_05"
A=$RB/Assets/Animations
for p in $PEOPLE; do
  g=${p%%:*}; rel=${p#*:}; n=$(basename $rel)
  d=$RB/Assets/Avatars/$rel
  clips="walk=$A/all_animations_max_motextr_xy/${g}_walk_neutral_01.max.fbx
walk_fast=$A/all_animations_max_motextr_xy/${g}_walk_fast_01.max.fbx
run=$A/all_animations_max_motextr_xy/${g}_run_neutral_01.max.fbx
idle=$A/all_animations_max_motextr_static/${g}_idle_neutral_01.max.fbx
look=$A/all_animations_max_motextr_static/${g}_idle_look_around_01.max.fbx
sit=$A/all_animations_max_motextr_static/${g}_sit_chair_idle_neutral_01.max.fbx
phone=$A/all_animations_max_motextr_static/${g}_cell_phone_textmessage.max.fbx
umbrella=$A/all_animations_max_motextr_static/${g}_umbrella_idle_01.max.fbx
crouch=$A/all_animations_max_motextr_static/${g}_crouch_idle.max.fbx"
  echo "== $n"
  ${PY:-python3} $HERE/rb_convert.py $d/Export/$n.fbx $d/Textures $OUT/$n.glb $OUT/$n.json $clips 2>&1 | grep -E "^done|no action|Error|Traceback|rror:" || true
  test -f $OUT/$n.glb
  python3 - "$OUT/$n.json" "$g" <<'PY'
import json,sys
m=json.load(open(sys.argv[1])); m["sex"]=sys.argv[2]; json.dump(m,open(sys.argv[1],"w"))
PY
done
python3 - $OUT <<'PY'
import json,os,sys,glob
out=sys.argv[1]; idx={}
for f in sorted(glob.glob(out+"/*.json")):
    if f.endswith("index.json"): continue
    idx[os.path.basename(f)[:-5]]=json.load(open(f)); os.remove(f)
json.dump(idx,open(out+"/index.json","w"),indent=1)
print(len(idx),"people")
PY
