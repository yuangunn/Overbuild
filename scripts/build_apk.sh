#!/bin/sh
# 안드로이드 APK: 공식 love-11.5-android-embed-norecording.apk(love2d/love-android 11.5a 릴리스)를 풀어
# assets/game.love 를 넣고 패키지·이름·방향·아이콘을 바꾼 뒤 다시 묶고 서명한다.
# 준비: apktool(brew), JDK 21(/opt/homebrew/opt/openjdk@21), Android SDK build-tools,
#       $W/dl/love-11.5-android-embed-norecording.apk  (W 기본 ~/overbuild-android)
# 키스토어: $W/overbuild-release.keystore 가 없으면 만들고, 비밀번호는 $W/keystore.txt(600)에만 둔다.
# 쓰는 법: sh scripts/build_apk.sh  → $W/out/overbuild-<버전>.apk
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
W=${OVERBUILD_ANDROID:-$HOME/overbuild-android}
PKG=com.yuangunn.overbuild
VERSION=$(sed -n "s/^return '\(.*\)'/\1/p" "$ROOT/love/version.lua")
CODE=$(echo "$VERSION" | awk -F. '{ print $1 * 10000 + $2 * 100 + $3 }') # 0.4.0 → 400
BASE=$W/dl/love-11.5-android-embed-norecording.apk
KS=$W/overbuild-release.keystore
PASS=$W/keystore.txt
export JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk@21}
export PATH="$JAVA_HOME/bin:$PATH"
BT=$(ls -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}"/build-tools/* | sort -V | tail -1)
OUT=$W/out/overbuild-$VERSION.apk
mkdir -p "$W/out"

if [ ! -f "$KS" ]; then
  umask 077
  openssl rand -base64 24 | tr -d '\n' > "$PASS"
  keytool -genkeypair -keystore "$KS" -storetype PKCS12 -alias overbuild -keyalg RSA -keysize 4096 -validity 10000 \
    -storepass:file "$PASS" -keypass:file "$PASS" -dname 'CN=Overbuild' >/dev/null
  echo "키스토어 새로 만듦: $KS (잃어버리면 같은 앱으로 업데이트할 수 없다)"
fi

S=$(mktemp -d)
trap 'rm -rf "$S"' EXIT
apktool d -q -o "$S/apk" "$BASE"
M=$S/apk/AndroidManifest.xml
# apktool 3에는 renameManifestPackage가 없어 package 속성을 직접 바꾼다 (액티비티 이름은 org.love2d.android.* 전체 이름이라 그대로 맞는다).
# 다른 LÖVE 앱과 같이 깔리도록 provider authority·서명 권한 이름도 바꾸고, 쓰지 않는 마이크·블루투스 권한은 뺀다.
sed -i '' \
  -e "s/package=\"org.love2d.android\"/package=\"$PKG\"/" \
  -e "s/org\.love2d\.android\.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION/$PKG.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION/g" \
  -e "s/org\.love2d\.android\.androidx-startup/$PKG.androidx-startup/" \
  -e 's/android:label="LÖVE for Android"/android:label="오버빌드"/g' \
  -e 's/android:screenOrientation="landscape"/android:screenOrientation="sensorLandscape"/' \
  -e '/android.permission.RECORD_AUDIO/d' -e '/android.permission.BLUETOOTH"/d' \
  "$M"
Y=$S/apk/apktool.yml
sed -i '' -e "s/versionCode: .*/versionCode: $CODE/" -e "s/versionName: .*/versionName: $VERSION/" \
  -e 's/^doNotCompress:$/doNotCompress:\
- assets\/game.love/' "$Y" # game.love는 이미 zip이라 다시 압축하지 않는다

# game.love: build_release.sh와 같은 규칙 (test/·gen/ 빼고, love/sprites 심볼릭 링크는 따라간다)
(cd "$ROOT/love" && zip -qr -9 "$S/apk/assets/game.love" . -x 'test/*' 'gen/*' '.DS_Store' '*/.DS_Store')

# 아이콘: love/assets/icons/app.png(128px)를 밀도별 크기로
for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  sips -z "${d#*:}" "${d#*:}" "$ROOT/love/assets/icons/app.png" --out "$S/apk/res/drawable-${d%%:*}/love.png" >/dev/null
done

apktool b -q -o "$S/unsigned.apk" "$S/apk"
"$BT/zipalign" -f -p 4 "$S/unsigned.apk" "$S/aligned.apk"
"$BT/apksigner" sign --ks "$KS" --ks-pass "file:$PASS" --ks-key-alias overbuild --out "$OUT" "$S/aligned.apk"
"$BT/apksigner" verify "$OUT" >/dev/null # 실패하면 set -e로 멈춘다 (META-INF 경고는 숨김)
echo "$OUT ($(du -h "$OUT" | cut -f1), $PKG $VERSION/$CODE)"
