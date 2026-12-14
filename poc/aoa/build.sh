set -eu
export JAVA_HOME="$PWD/../jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PWD/android-15:$PATH"
jarpath=android-6.0/android.jar
aapt2 compile --dir res -o resources.zip
aapt2 link -I "$jarpath" -o unsigned.apk --manifest AndroidManifest.xml resources.zip
javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$jarpath" -d classes Main.java
d8 --min-api 23 --lib "$jarpath" --output dex classes/local/notep/aoacheck/*.class
(cd dex && zip -q ../unsigned.apk classes.dex)
zipalign -f 4 unsigned.apk aligned.apk
if ! test -f test.p12; then keytool -genkeypair -storetype PKCS12 -keystore test.p12 -storepass labtest -alias note -dname 'CN=NoteP Local USB Check' -keyalg RSA -validity 365; fi
apksigner sign --ks test.p12 --ks-pass pass:labtest --out NoteP-USB.apk aligned.apk
apksigner verify --verbose NoteP-USB.apk
