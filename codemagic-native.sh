#!/bin/bash
set -euo pipefail
export EDITION=Zero CMAKE_POLICY_VERSION_MINIMUM=3.5
export GITHUB_SHA="$(git rev-parse HEAD)"
export RUNNER_TEMP="$(mktemp -d)"
export HOMEBREW_NO_AUTO_UPDATE=1
test "$(uname -m)" = arm64
root=$PWD
basepath=$PATH
jdk() {
  local slot="$1" digest="$2" url="$3" dir="$RUNNER_TEMP/$1"
  mkdir -p "$dir"
  curl -fsSL --retry 4 "$url" -o "$dir/jdk.tar.gz"
  echo "$digest  $dir/jdk.tar.gz" | shasum -a 256 -c -
  tar xzf "$dir/jdk.tar.gz" -C "$dir"
  find "$dir" -name javac -type f | grep '/bin/javac$' > "$dir/list"
  sed -n '1s@/bin/javac$@@p' "$dir/list" > "$dir/home"
}
usejdk() {
  JAVA_HOME=$(cat "$RUNNER_TEMP/$1/home")
  test -x "$JAVA_HOME/bin/java"
  export JAVA_HOME PATH="$JAVA_HOME/bin:$basepath"
  java -version
}
jdk 25 50201fb8e8e653e7a253d955877a6b6ad634b42e60c84f45df7e1bb51361635f https://github.com/graalvm/graalvm-ce-builds/releases/download/jdk-25.0.2/graalvm-community-jdk-25.0.2_macos-aarch64_bin.tar.gz
jdk 24 db2ba6f72c19ad8b742303a504f58474bceeb94174a185de5f095c1d45577f1c https://github.com/adoptium/temurin24-binaries/releases/download/jdk-24.0.2%2B12/OpenJDK24U-jdk_aarch64_mac_hotspot_24.0.2_12.tar.gz
jdk 8 792935f732653f5c4fd4cdc68e3ade65cb1fa1fda6b6769fc5dd8098b330b298 https://cdn.azul.com/zulu/bin/zulu8.98.0.201-ca-jdk8.0.514-macosx_aarch64.tar.gz
bash prepare.sh
cd client
usejdk 24
(
set -euo pipefail
brew install autoconf make
git init mobile
cd mobile
git fetch --depth 1 https://github.com/openjdk/mobile.git 0d063685bd431ad5cd5c8eca9f8675fe4f68b48c
git checkout --detach FETCH_HEAD
python3 ../tools/zero/specialize.py src/hotspot/share/interpreter/zero/bytecodeInterpreter.cpp
curl --fail --location --retry 3 -o support.zip https://download2.gluonhq.com/mobile/mobile-support-20250106.zip
echo '5793dd8700612fe0c5a1cbbfb280464167aea5944b3c01f32b340542976e9440  support.zip' | shasum -a 256 -c -
unzip -q support.zip
bash configure --with-conf-name=ios-zero --disable-warnings-as-errors --openjdk-target=aarch64-macos-ios --with-jvm-variants=zero --with-boot-jdk="$JAVA_HOME" --with-sysroot="$(xcrun --sdk iphoneos --show-sdk-path)" --with-libffi-include="$PWD/support/libffi/include" --with-libffi-lib="$PWD/support/libffi/libs" --with-cups-include="$PWD/support/cups-2.3.6"

)
(
set -euo pipefail
cd mobile
gmake CONF=ios-zero static-libs-image
archive=build/ios-zero/images/static-libs/lib/zero/libjvm.a
test -s "$archive"
lipo "$archive" -verify_arch arm64
mkdir -p ../zero-static
cp -R build/ios-zero/images/static-libs/lib ../zero-static/

)

usejdk 25
bash tools/native/build.sh
(cd Natives/external/MobileGlues
git config submodule.src/main/cpp/3rdparty/perfetto.url https://github.com/google/perfetto.git
git submodule update --init --recursive --depth 1

)
(
mkdir -p depends/hud/classes
javac -d depends/hud/classes tools/hud/HotbarAgent.java
echo 'Premain-Class: ch1ld.HotbarAgent' > depends/hud/manifest
jar cfm depends/hud/ch1ld-hud.jar depends/hud/manifest -C depends/hud/classes .
java -javaagent:depends/hud/ch1ld-hud.jar -version

)

usejdk 8
bash tools/shader26.sh
(
set -euo pipefail
brew install make ldid wget
cp depends/shader26/libshaderc.dylib Natives/resources/Frameworks/
xcodebuild -version
pin=6482473aec1b0d7c36c34616eb7eba6241e2f3c6
upstream="$(mktemp -d)"
if [ "$EDITION" = Zero ]; then
  if [ "Native" = Native ]; then
    lib=Natives/resources/Frameworks/libCh1ldNative.dylib
    cp native-build/Native.dylib "$lib"
    lipo "$lib" -verify_arch arm64
    xcrun vtool -show-build "$lib" | grep -E 'platform IOS$'
    install_name_tool -id @rpath/libCh1ldNative.dylib "$lib"
  fi
  bash tools/zero/assemble.sh
  export CH1LD_ZERO=1
else
  mkdir -p "$upstream/scripts"
  for file in build_jre25.sh patch_jre25_runtime.py; do
    curl -fsSL --retry 3 "https://raw.githubusercontent.com/catsruledogs/Amethyst-iOS-25/$pin/scripts/$file" -o "$upstream/scripts/$file"
  done
  DEST_DIR="$PWD/depends/java-25-openjdk" bash "$upstream/scripts/build_jre25.sh"
fi
mkdir -p depends/minb-jna
curl -fsSL --retry 3 'https://raw.githubusercontent.com/herbrine8403/Amethyst-iOS-MyRemastered/d90c9c75d08f20c4048ad3a322333a9b5edeff9a/scripts/build_jnidispatch_ios.sh' -o "$upstream/build_jnidispatch_ios.sh"
# JNA 5.19.1 moved its native ABI properties into common.xml.
sed -i '' 's|jna/build.xml|jna/common.xml|g' "$upstream/build_jnidispatch_ios.sh"
JNA_TAG=5.19.1 bash "$upstream/build_jnidispatch_ios.sh" "$PWD/depends/minb-jna/libjnidispatch.dylib"
otool -L depends/minb-jna/libjnidispatch.dylib | grep -F 'current version 7.0.4'
gmake package MINB_JIT27=1 JAVA25_ONLY=1 BOOTJDK="$JAVA_HOME/bin" PLATFORM=2

)

usejdk 25
(
set -euo pipefail
export POJAV_HOME="$(mktemp -d)"
java -cp artifacts/Payload/AngelAuraAmethyst.app/libs/launcher.jar net.kdt.pojavlaunch.RuntimeProbe
test "$(cat "$POJAV_HOME/minb-launch-stage.txt")" = java-ready
java -cp artifacts/Payload/AngelAuraAmethyst.app/libs/launcher.jar tools/zero/CheckOptions.java
java -Xint -Dch1ld.zero=true -cp artifacts/Payload/AngelAuraAmethyst.app/libs/launcher.jar net.kdt.pojavlaunch.RuntimeProbe
grep -F "interpreter checks passed" "$POJAV_HOME/ch1ld-performance.txt"

)
(
set -euo pipefail
app=artifacts/Payload/AngelAuraAmethyst.app
test -s "$app/AngelAuraAmethyst"
test -s "$app/java_runtimes/java-25-openjdk/lib/server/libjvm.dylib"
test -s "$app/MinbDusk.png"
test -s "$app/MinbMark.png"
test -s "$app/libs/ch1ld-hud.jar"
test "$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")" = 1.1
javap -classpath "$app/libs/launcher.jar" -constants com.mojang.blaze3d.platform.MacosUtil | grep -F 'public static final boolean IS_MACOS = false;'
unzip -Z1 "$app/libs/launcher.jar" | grep -Fx 'com/mojang/blaze3d/platform/MacosUtil.class'
unzip -Z1 "$app/libs/launcher.jar" | grep -Fx 'net/kdt/pojavlaunch/ClientState$2.class'
test -s "$app/Frameworks/libSDL3.dylib"
for lib in libjnidispatch libSDL3 liblwjgl liblwjgl_stb liblwjgl_opengl; do
  lipo "$app/Frameworks/$lib.dylib" -verify_arch arm64
done
if [ "$EDITION" = Zero ]; then
  vm="$app/java_runtimes/java-25-openjdk/lib/server/libjvm.dylib"
  test -s "$app/Frameworks/libCh1ldVolume.dylib"
  unzip -Z1 "$app/libs/launcher.jar" | grep -Fx 'net/kdt/pojavlaunch/ZeroVolume.class'
  strings "$vm" > vm.txt
  grep -F 'OpenJDK 64-Bit Zero VM' vm.txt
  test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = org.ch1ld.launcher.zero
  test "$(plutil -extract CFBundleDisplayName raw "$app/Info.plist")" = "Ch1ld Zero"
else
  grep -Fxq 'amethyst-mirror-mapping-v1' "$app/java_runtimes/java-25-openjdk/.amethyst-mirror-mapping"
  test "$(plutil -extract CFBundleDisplayName raw "$app/Info.plist")" = "Ch1ld Launcher"
fi
grep -E '^JAVA_VERSION="25\.' "$app/java_runtimes/java-25-openjdk/release"
test -z "$(find "$app" -type l -print -quit)"
cp artifacts/org.angelauramc.amethyst-*-ios.ipa Ch1ld-Launcher-1.1-Zero.ipa
unzip -tq Ch1ld-Launcher-1.1-Zero.ipa
shasum -a 256 Ch1ld-Launcher-1.1-Zero.ipa > SHA256SUMS
git submodule status --recursive > submodules.txt
echo "$GITHUB_SHA" > revision.txt

)
(
set -euo pipefail
if [ "Native" = Native ]; then
  test -s artifacts/Payload/AngelAuraAmethyst.app/Frameworks/libCh1ldNative.dylib
fi
python3 -m venv "$RUNNER_TEMP/seal"
"$RUNNER_TEMP/seal/bin/pip" install --only-binary=:all: cryptography==51.0.1
"$RUNNER_TEMP/seal/bin/python" ../package_crypto.py seal ../recipient.pub "Ch1ld-Launcher-1.1-$EDITION.ipa" build.sealed

)

cp build.sealed "$root/Ch1ld-Native-staging.sealed"
