#!/usr/bin/env bash
# Run from a trusted checkout on Linux. The output stays outside res://.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
root=$(realpath -m "${2:?usage: build-panel.sh linux|arm64-v8a|x86_64 external-output-dir}")
case "$root/" in "$(realpath "$src/../../..")/"*) echo 'Use an external work directory' >&2;exit 2;; esac
case "$1" in linux|arm64-v8a|x86_64) ;; *) exit 2;; esac
mkdir -p "$root"
cd "$root"
jolt=e77f175595e64cb44218cc9d9d56fc365ad0e36a
cpp=7d69bf214ce5f4bd2a75ce9047f606bdd536e679
fetch() {
    local archive="$2.tgz"
    if [[ ! -f $archive ]];then
        curl -fsSL --proto '=https' --proto-redir '=https' "https://codeload.github.com/$1/tar.gz/$2" -o "$archive.part"
        mv "$archive.part" "$archive"
    fi
    echo "$3  $archive" | sha256sum -c -
}
fetch jrouwe/JoltPhysics "$jolt" 1f32328fb763135de10a244568d6ccb2ed9b1e6593fafe6dc6db5b2719d330bd
fetch godotengine/godot-cpp "$cpp" a342b531be78c49af85cbec33103c908821fb12bfff940e80bb4ea1cd57579a0
dir="$root/$1"
mkdir -p "$dir"
cd "$dir"
if [[ ! -f source-$jolt-$cpp ]];then
    mkdir cpp obj
    tar -xf "../$cpp.tgz" -C cpp --strip-components=1
    tar -xf "../$jolt.tgz" --strip-components=1 "JoltPhysics-$jolt/Jolt" "JoltPhysics-$jolt/LICENSE"
    touch "source-$jolt-$cpp"
fi
jobs=${JOBS:-3}
echo '{"enabled_classes":["RefCounted","OS"]}' >profile.json
echo '{global: sleeve_init; local: *;};' >public.map
platform=linux
arch=x86_64
extra=()
link=()
cxx=g++
ar=ar
target=()
if [[ $1 != linux ]];then
    platform=android
    case $1 in
        arm64-v8a) arch=arm64;triple=aarch64-linux-android;;
        x86_64) triple=x86_64-linux-android;;
    esac
    ndk=27.3.13750724
    where="${ANDROID_HOME:?set ANDROID_HOME}/ndk/$ndk"
    grep -q "^Pkg.Revision = $ndk$" "$where/source.properties"
    target=(ndk_version="$ndk" android_api_level=24)
    bin="$where/toolchains/llvm/prebuilt/linux-x86_64/bin"
    cxx="$bin/clang++"
    ar="$bin/llvm-ar"
    extra=(--target="${triple}24" -DANDROID_ENABLED -DUNIX_ENABLED)
    link=(-static-libstdc++ -Wl,-z,max-page-size=16384 -llog -landroid -ldl)
fi
python3 -m SCons --version | grep '4.9.1'
(cd cpp && python3 -m SCons api_version=4.8 platform="$platform" target=template_debug arch="$arch" "${target[@]}" build_profile="$dir/profile.json" -j"$jobs")
# All Jolt TUs and the binding use the same precision, vector ABI and flags.
common=("${extra[@]}" -I. -DJPH_OBJECT_STREAM -DNDEBUG -fvisibility=hidden -fPIC -std=c++17 -O2 -ffp-contract=off -pthread)
{ "$cxx" --version; printf '%s\n' "${common[@]}"; } >compiler.now
if ! cmp -s compiler.now compiler.lock; then
    find Jolt -name '*.cpp' -print0 | xargs -0 -P"$jobs" -n1 bash -ec '
        input=${!#}
        "${@:1:$#-1}" -c "$input" -o "obj/${input//\//_}.o"
    ' _ "$cxx" "${common[@]}"
    "$ar" rcs libJolt.a obj/*.o
    cp compiler.now compiler.lock
fi
"$cxx" "${common[@]}" -Icpp/include -Icpp/gen/include -Icpp/gdextension -DDEBUG_ENABLED -DDEBUG_METHODS_ENABLED \
    -shared "$src/sleeve.cpp" "cpp/bin/libgodot-cpp.$platform.template_debug.$arch.a" libJolt.a \
    -Wl,--exclude-libs,ALL,--version-script=public.map,-z,relro,-z,now,--no-undefined,-soname,libpanel.so \
    "${link[@]}" -o next.so
mv next.so libpanel.so
cat LICENSE cpp/LICENSE.md >THIRD_PARTY.txt
sha256sum libpanel.so
readelf -h libpanel.so | grep Machine
readelf -lW libpanel.so | grep LOAD
readelf -d libpanel.so | grep NEEDED
test "$(nm -D --defined-only libpanel.so | awk '{print $3}')" = sleeve_init
