#!/usr/bin/env bash
set -euo pipefail
native=$(realpath "${1:?native build directory}")
master=$(realpath "${2:-art/game-master}")
stage=$(mktemp -d "$RUNNER_TEMP/bag.XXXXXXXX")
git ls-files -z -- . ':!art' | tar --null -T - -cf - | tar -xf - -C "$stage"
bash tools/cloth/native/check-master-export.sh "$master"
python3 tools/cloth/native/stage-bag.py "$stage" "$native" "$master"
cd "$stage"
# Other presets remain available in the checkout. Only the standard two
# participate in the disposable D replay project below.
sed -i '/^\[preset\.2\]$/,$d' export_presets.cfg
godot --headless --fixed-fps 60 --script tests/tailored_bag_ui.gd
export BAG_KEYSTORE="$stage.p12"
export BAG_KEYPASS
BAG_KEYPASS=$(openssl rand -hex 20)
keytool -genkeypair -alias trial -keyalg RSA -keysize 2048 -validity 3 -dname CN=Verification -keystore "$BAG_KEYSTORE" -storepass:env BAG_KEYPASS
trap 'unlink "$BAG_KEYSTORE"' EXIT
bash tools/cloth/native/export-bag.sh arm64-v8a "$stage-ui-arm64-v8a.apk"
bash tools/cloth/native/export-bag.sh x86_64 "$stage-ui-x86_64.apk"

cat >panel/replay.gd <<'EOF'
class_name PanelReplay
extends "res://tests/cloth_transfer.gd"

func _initialize() -> void:
	print("PANEL_BOOT ", OS.get_name())
	super._initialize()
EOF
cat >panel/empty.tscn <<'EOF'
[gd_scene format=3]

[node name="ReplayHost" type="Node"]
EOF
sed -i '/^run\/main_scene=/c\run/main_scene="res://panel/empty.tscn"\nrun/main_loop_type="PanelReplay"' project.godot
sed -i 's/,tests\/\*,/,/;s/package\/signed=false/package\/signed=false\ncommand_line\/extra_args="--fixed-fps 60 -- near user:\/\/panel 60 --both-lods"/;s/org.islandlife.motiontrial.ci"/org.islandlife.panelverify.x86"/' export_presets.cfg
bash tools/cloth/native/export-bag.sh x86_64 "$stage-x86_64.apk" trial-replay

# Reuse the same signing and stage for the Motion Lab replay.
cat >panel/replay.gd <<'EOF_KAY'
class_name PanelReplay
extends "res://tests/kaykit_jump.gd"
EOF_KAY
sed -i 's@command_line/extra_args=.*@command_line/extra_args="--fixed-fps 60"@' export_presets.cfg
bash tools/cloth/native/export-bag.sh x86_64 "$stage-kaykit-x86_64.apk" trial-replay
