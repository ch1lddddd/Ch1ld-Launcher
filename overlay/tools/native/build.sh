#!/bin/bash
set -euo pipefail
mkdir -p native-build
native-image --version
xcrun --sdk iphoneos --show-sdk-version
python3 tools/native/fetch.py
cd native-build
cp=$(printf "%s:" *.jar)
mkdir -p tmp
native-image -H:TempDirectory=$PWD/tmp --no-fallback -J-Xmx12g -Ob --parallelism=2 \
  -H:+UnlockExperimentalVMOptions '-Dsvm.platform=org.graalvm.nativeimage.Platform$IOS_AARCH64' \
  -Dsvm.targetName=iOS -Dsvm.targetArch=aarch64 -H:PageSize=16384 \
  -H:+ExitAfterRelocatableImageWrite -H:+ReportExceptionStackTraces \
  --initialize-at-run-time=io.netty \
  -cp "${cp%:}" net.minecraft.client.main.Main ch1ld-native
find . -name '*.o' -exec file {} \;

obj=$(find . -name '*.o' -print -quit)
test -s "$obj"
xcrun vtool -show-build "$obj" || true
nm -u "$obj" > imports.txt
wc -l imports.txt
grep -E 'JNI_|_JVM_|_Java_|_graal_|_jvm' imports.txt | head -25 || true

base=https://raw.githubusercontent.com/oracle/graal/vm-25.0.2/substratevm/src/com.oracle.svm.native
mkdir -p support
cc=(xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=18.5 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" -Isupport)
for f in libchelper/include/{aarch64cpufeatures,svm_locale}.h libchelper/src/locale_str.h libchelper/src/{cpuid,cSunMiscSignal,codeSynchronization,locale,timeZone,varargs_helper,macrosAsFunctions,exitWithMessage}.c darwin/src/foundation.c jvm.posix/src/JvmFuncs.c; do
  curl --retry 3 -fsSL "$base.$f" -o "support/${f##*/}"
done
cp ../tools/native/ios_support.c support/
for src in support/*.c;do
  "${cc[@]}" -x objective-c -O2 -c "$src" -o "$src.o" || echo "Unsupported source $src"
done
"${cc[@]}" -dynamiclib -Wl,-dead_strip "$obj" support/*.o -L../zero-static/lib -ljava -lnet -lnio -lextnet -lmanagement_ext -lmanagement -lzip -ljimage -lz -liconv -framework Foundation -framework CoreFoundation -framework Security -o Native.dylib
xcrun vtool -show-build Native.dylib
