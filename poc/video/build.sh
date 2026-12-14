#!/bin/bash
set -eu
cd "$(dirname "$0")"
src=$PWD
out=${OUT:-/private/tmp/eink-m1}
mkdir -p "$out"
cd "$out"
usb=$(brew --prefix libusb)
clang -Wall -O2 -I"$usb/include/libusb-1.0" -L"$usb/lib" "$src/host.m" "$src/desktop.m" -framework AppKit -framework ScreenCaptureKit -lusb-1.0 \
  -framework Foundation -framework CoreGraphics -framework CoreText -framework VideoToolbox \
  -framework CoreMedia -framework CoreVideo -o video
export JAVA_HOME=${JAVA_HOME:-"$PWD/jdk/Contents/Home"}
export PATH="$JAVA_HOME/bin:${BUILD_TOOLS:-$PWD/android-15}:$PATH"
jar=${ANDROID_JAR:-$PWD/android-6.0/android.jar}
work=$(mktemp -d "$PWD/build.XXXXXX")
cd "$work"
mkdir classes dex
aapt2 compile --dir "$src/res" -o resources.zip
aapt2 link -I "$jar" -o unsigned.apk --manifest "$src/AndroidManifest.xml" resources.zip
javac -encoding UTF-8 --release 8 -classpath "$jar" -d classes "$src/Main.java" "$src/Refresh.java"
d8 --min-api 23 --lib "$jar" --output dex classes/local/notep/video/*.class
zip -qj unsigned.apk dex/classes.dex
zipalign -f 4 unsigned.apk aligned.apk
if [ ! -f ../video.p12 ]; then
  keytool -genkeypair -storetype PKCS12 -keystore ../video.p12 -storepass android -alias video \
    -dname 'CN=NoteP Video Debug' -keyalg RSA -validity 365
fi
apksigner sign --ks ../video.p12 --ks-pass pass:android --out ../video.apk aligned.apk
apksigner verify --verbose ../video.apk
