#!/usr/bin/env bash
set -euo pipefail
: "${RUNNER_TEMP:?}"
native=$(realpath "${1:?native build directory}")
root=$PWD
work=$(mktemp -d "$RUNNER_TEMP/tuck.XXXXXXXX")
stage=$work/project
mkdir "$stage"
git ls-files -z -- . ':!art' | tar --null -T - -cf - | tar -xf - -C "$stage"
# Both variants use exactly the same corrected hands, without merging #72.
bank=d3f765a20d05a9f10bfb9b23df1741e1a1edb86f7b9d20c8cc034ca4af9cac64
git fetch --no-tags --depth=1 origin 3fb80c3acc737800b7d13635eeee096e900ef2b1
for file in ExternalMotions.res catalog.json; do
    git show "FETCH_HEAD:motion_lab/$file" > "$stage/motion_lab/$file"
done
echo "$bank  $stage/motion_lab/ExternalMotions.res" | sha256sum -c
python3 tools/cloth/native/stage-bag.py "$stage" "$native" "$root/art/game-master"
python3 -m venv "$work/venv"
"$work/venv/bin/pip" install 'numpy==2.3.5' 'scipy==1.17.0'
OPENBLAS_NUM_THREADS=1 "$work/venv/bin/python" tools/cloth/tuck_study.py \
    art/game-master/tailored-d.json "$work/fold.json" 30 --guard --pair
echo "a108089f15777c43e21b3bf2168b96c1f20f5bdbcf104c48f1d2654f36a4dcac  $work/fold.json" | sha256sum -c
cd "$stage"
# Use the same exported replay launcher and verification signing for both.
{ printf "class_name PanelReplay\n"; cat tests/tuck_android.gd; } > panel/replay.gd
cat >panel/empty.tscn <<'SCENE'
[gd_scene format=3]

[node name="ReplayHost" type="Node"]
SCENE
sed -i '/^run\/main_scene=/c\run/main_scene="res://panel/empty.tscn"\nrun/main_loop_type="PanelReplay"' project.godot
sed -i '/^\[preset\.2\]$/,$d' export_presets.cfg
sed -i 's/,tests\/\*,/,/;s/org.islandlife.motiontrial.ci"/org.islandlife.panelverify.x86"/' export_presets.cfg
cp export_presets.cfg "$work/presets"
export BAG_KEYSTORE="$work/key.p12"
export BAG_KEYPASS
BAG_KEYPASS=$(openssl rand -hex 20)
keytool -genkeypair -alias trial -keyalg RSA -keysize 2048 -validity 3 -dname CN=Verification -keystore "$BAG_KEYSTORE" -storepass:env BAG_KEYPASS
trap 'unlink "$BAG_KEYSTORE"' EXIT
for variant in stock fold; do
    flags=
    if [[ $variant == fold ]]; then
        cp "$work/fold.json" panel/bag.json
        python3 - <<'PY'
import hashlib, json
from pathlib import Path
p = Path("panel/master.json")
record = json.loads(p.read_text())
record["outputs"]["tailored-d.json"] = hashlib.sha256(Path("panel/bag.json").read_bytes()).hexdigest()
record["research_variant"] = "paired-fold-from-Tailored-D"
p.write_text(json.dumps(record) + "\n")
PY
        flags=" --fitted-upper-sleeve"
    fi
    sed "s/package\/signed=false/package\/signed=false\ncommand_line\/extra_args=\"--fixed-fps 60 --$flags\"/" "$work/presets" > export_presets.cfg
    echo "TUCK_PACKAGE $variant"
    bash tools/cloth/native/export-bag.sh arm64-v8a "$work/$variant-arm64-v8a.apk" trial-replay
    bash tools/cloth/native/export-bag.sh x86_64 "$work/$variant-x86_64.apk" trial-replay
    python3 - "$variant" "$work/$variant-arm64-v8a.apk" "$work/$variant-x86_64.apk" "$bank" <<'PYZIP'
import hashlib
import sys
from zipfile import ZipFile

variant, arm, x86, expected_bank = sys.argv[1:]
for path in (arm, x86):
    with ZipFile(path) as apk:
        bank = apk.read("assets/motion_lab/ExternalMotions.res")
        assert hashlib.sha256(bank).hexdigest() == expected_bank, path
        flags = apk.read("assets/_cl_")
        assert (b"--fitted-upper-sleeve" in flags) == (variant == "fold"), path
        print("TUCK_BANK", variant, path, expected_bank)
PYZIP
done
cd "$root"
PANEL_VARIANT=tuck bash tools/cloth/native/avd-panel.sh "$work/stock-x86_64.apk" "$work/fold-x86_64.apk"
