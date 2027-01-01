#!/usr/bin/env bash
# Run in a staged project. The caller keeps the signing password in its environment.
set -euo pipefail
: "${ANDROID_HOME:?}" "${BAG_KEYSTORE:?}" "${BAG_KEYPASS:?}"
abi=${1:?arm64-v8a or x86_64}
apk=$(realpath -m "${2:?output APK}")
preset=Android
case "$abi" in
    arm64-v8a) ;;
    x86_64) preset='Android CI';;
    *) exit 2;;
esac
for file in panel/master.json panel/bag.json panel/bodies/Traveler.scn panel/bodies/TravelFar.scn "panel/$abi/libpanel.so"; do
    if [[ ! -s "$file" ]]; then
        echo 'Tailored D assets are missing. Run: bash scripts/prepare-d.sh android' >&2
        exit 1
    fi
done
tools="$ANDROID_HOME/build-tools/36.1.0"
tmp=$(mktemp -d)
run() {
    if ! godot --headless "$@" >"$tmp/godot.log" 2>&1 || grep -E 'SCRIPT ERROR|^ERROR:' "$tmp/godot.log"; then
        tail -60 "$tmp/godot.log"
        return 1
    fi
}
# Do not leave intermediates by the output APK. Preserve logs on errors.
trap 'for name in raw.apk aligned.apk aligned.apk.idsig; do if [[ -f "$tmp/$name" ]]; then unlink "$tmp/$name"; fi; done' EXIT
run --import
run --script tests/write_notices.gd
run --export-debug "$preset" "$tmp/raw.apk"
"$tools/zipalign" -f -P 16 4 "$tmp/raw.apk" "$tmp/aligned.apk"
"$tools/apksigner" sign --ks "$BAG_KEYSTORE" --ks-pass env:BAG_KEYPASS --key-pass env:BAG_KEYPASS --out "$apk" "$tmp/aligned.apk"
"$tools/apksigner" verify --verbose --print-certs "$apk"
"$tools/zipalign" -c -P 16 -v 4 "$apk" >"$tmp/align.log"
tail -1 "$tmp/align.log"
"$tools/aapt" dump badging "$apk" | sed -n '/^package:/p; /^native-code:/p; /^sdkVersion:/p; /^targetSdkVersion:/p'
python3 tools/cloth/native/check-package.py "$apk" "$abi" "panel/$abi/libpanel.so" "${3:-trial}"
sha256sum "$apk"
