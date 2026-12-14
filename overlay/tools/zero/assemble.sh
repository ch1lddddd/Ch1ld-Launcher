#!/bin/bash
# Ch1ld experimental iOS interpreter. Build only in a fresh checkout.
set -euo pipefail
root="$PWD/depends/java-25-openjdk"
mkdir -p "$root"
curl -fsSL --retry 3 -o support.zip https://download2.gluonhq.com/mobile/mobile-support-20250106.zip
echo '5793dd8700612fe0c5a1cbbfb280464167aea5944b3c01f32b340542976e9440  support.zip' | shasum -a 256 -c -
unzip -q support.zip 'support/libffi/libs/libffi.a'
curl -fsSL --retry 3 -o java25.zip https://assets.angelauramc.dev/openjdk/ios-arm64/jre25-ios-aarch64.zip
echo '3686cc278ff2d394b13cc449907259596451829bab0187786264c598dd6bd888  java25.zip' | shasum -a 256 -c -
unzip -q java25.zip jre25-ios-arm64-20260710-release.tar.xz
tar -xf jre25-ios-arm64-20260710-release.tar.xz -C "$root"
vm="$root/lib/server/libjvm.dylib"
# OpenJDK mobile builds linkType.o separately for static and shared VMs.
# Select the shared variant so libjava and instrumentation use dlopen.
archive="$PWD/zero-static/lib/zero/libjvm.a"
# Cached images may already have the static object removed.
xcrun ar -t "$archive" > zero-objects.txt
if grep -Fxq linkType.o zero-objects.txt; then
  xcrun ar -d "$archive" linkType.o
fi
xcrun ar -t "$archive" > zero-objects.txt
if grep -Fxq linkType.o zero-objects.txt; then exit 1; fi
cat > zeroLinkType.cpp <<'CPP'
#include <jni.h>
bool is_vm_statically_linked() { return false; }
// The newer libmanagement asks to finish CDS recording. Zero runs with
// -Xshare:off and has no CDS recording, matching the JDK 25 no-CDS result.
extern "C" JNIEXPORT jboolean JNICALL JVM_AOTEndRecording(JNIEnv *) { return JNI_FALSE; }
CPP
xcrun --sdk iphoneos clang++ -dynamiclib -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" zeroLinkType.cpp -arch arm64 -miphoneos-version-min=17.0 \
  -Wl,-install_name,@rpath/libjvm.dylib -Wl,-force_load,"$PWD/zero-static/lib/zero/libjvm.a" \
  support/libffi/libs/libffi.a -lz -framework Foundation -framework Security -framework SystemConfiguration \
  -o "$vm.new"
mv "$vm.new" "$vm"
xcrun vtool -show-build "$vm" | grep 'platform IOS'
nm -gU "$vm" > symbols.txt
grep -E ' _JNI_CreateJavaVM$' symbols.txt
grep -E ' _JNI_GetCreatedJavaVMs$' symbols.txt
grep -E ' _JVM_AOTEndRecording$' symbols.txt
echo mobile-zero-25 > "$root/.ch1ld-zero"
plutil -replace CFBundleIdentifier -string org.ch1ld.launcher.zero Natives/Info.plist
plutil -replace CFBundleDisplayName -string 'Ch1ld Zero' Natives/Info.plist
# Inherit CFBundleVersion from the shared Info.plist.
for f in JavaLauncher LauncherMenuViewController LauncherNavigationController LauncherNewsViewController main; do
  { echo '#define CH1LD_ZERO 1'; cat "Natives/$f.m"; } > "Natives/$f.m.tmp"
  mv "Natives/$f.m.tmp" "Natives/$f.m"
done

# Lower trusted Java methods to C and build the same source for host and iOS.
mkdir -p aot/Frameworks
"$JAVA_HOME/bin/javac" -g:none -d aot JavaApp/src/launcher/net/kdt/pojavlaunch/ZeroPalette.java
python3 tools/zero/palette_aot.py "$JAVA_HOME/bin/javap" aot > aot/palette.generated.h
clang -dynamiclib -O3 -Iaot -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" tools/zero/palette.c -o aot/Frameworks/libCh1ldVolume.dylib
BUNDLE_PATH="$PWD/aot" "$JAVA_HOME/bin/java" -Xcheck:jni -cp aot net.kdt.pojavlaunch.ZeroPalette

clang -O3 -fno-fast-math -ffp-contract=off -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" tools/zero/check_volume.c -o check-volume
./check-volume
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=17.0 -dynamiclib -O3 -fno-fast-math -ffp-contract=off \
  -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" -Wl,-install_name,@rpath/libCh1ldVolume.dylib \
  -Iaot tools/zero/palette.c tools/zero/volume.c -o Natives/resources/Frameworks/libCh1ldVolume.dylib
