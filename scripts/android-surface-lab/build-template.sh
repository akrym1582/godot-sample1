#!/usr/bin/env bash
set -euo pipefail
study=$(realpath "$(dirname "$0")")
mode=${1:?trace or recover}
dir="$RUNNER_TEMP/egl-$mode"
mkdir -p "$dir"
cd "$dir"
unzip -p "$RUNNER_TEMP/templates.tpz" templates/android_source.zip > android_source.zip
unzip -q android_source.zip -d template
aar="$dir/template/libs/debug/godot-lib.template_debug.aar"
unzip -p "$aar" classes.jar > classes.jar
curl -fsSL https://raw.githubusercontent.com/godotengine/godot/4.8-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/gl/GLSurfaceView.java > GLSurfaceView.java
echo '15d56bda1cf68e72bb3b48f8e2b0cd6a57dfab9832a674a6f2b4ce82b2f44dbb  GLSurfaceView.java' | sha256sum -c
python3 "$study/template.py" GLSurfaceView.java "$mode"
export JAVA_HOME="$JAVA_HOME_17_X64"
"$JAVA_HOME/bin/javac" --release 17 -classpath "$ANDROID_HOME/platforms/android-36/android.jar:classes.jar" -d classes GLSurfaceView.java
"$JAVA_HOME/bin/jar" uf classes.jar -C classes .
"$JAVA_HOME/bin/jar" uf "$aar" classes.jar
cd template
bash gradlew --no-daemon --max-workers=2 :assembleStandardDebug
cp build/outputs/apk/standard/debug/android_debug.apk "$dir/template-debug.apk"
sha256sum "$dir/template-debug.apk"
