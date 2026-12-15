#!/bin/sh
# 출시용 묶음: love/ 에서 개발 파일(test/, gen/)을 빼고 game.love를 만든 뒤
#  - macOS: ~/Applications/love.app 을 Overbuild.app 으로 복사해 game.love를 넣는다 (서명·공증은 하지 않음)
#  - Windows: LOVE_WIN_DIR(공식 love-11.5-win64 압축을 푼 폴더)이 있으면 love.exe + game.love = Overbuild.exe, DLL을 함께 둔다
# 두 묶음 모두 라이선스 파일(LÖVE license.txt, 갈무리 OFL.txt, PIXELFX_LICENSE.txt, CREDITS.txt)을 넣는다.
# 쓰는 법: sh scripts/build_release.sh [출력 폴더]   (기본 ~/broken-build-media/release)
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
VERSION=$(sed -n "s/^return '\(.*\)'/\1/p" "$ROOT/love/version.lua")
OUT=${1:-$HOME/broken-build-media/release}/overbuild-$VERSION
LOVE_APP=${LOVE_APP:-$HOME/Applications/love.app}
rm -rf "$OUT"; mkdir -p "$OUT"

# game.love: zip은 기본으로 심볼릭 링크(love/sprites → public/sprites)를 따라가 실제 파일을 넣는다
STAGE=$(mktemp -d)
(cd "$ROOT/love" && zip -qr -9 "$STAGE/game.love" . -x 'test/*' 'gen/*' '.DS_Store' '*/.DS_Store')
echo "game.love $(du -h "$STAGE/game.love" | cut -f1)"

licenses() { # $1 = 넣을 폴더, $2 = LÖVE license.txt
  cp "$2" "$1/license.txt"
  cp "$ROOT/love/fonts/OFL.txt" "$1/OFL.txt"
  cp "$ROOT/love/assets/fx/PIXELFX_LICENSE.txt" "$1/PIXELFX_LICENSE.txt"
  cp "$ROOT/love/assets/CREDITS.md" "$1/CREDITS.txt"
}

# macOS
if [ -d "$LOVE_APP" ]; then
  APP="$OUT/mac/Overbuild.app"
  mkdir -p "$OUT/mac"
  cp -R "$LOVE_APP" "$APP"
  cp "$STAGE/game.love" "$APP/Contents/Resources/game.love"
  P="$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "${BUNDLE_ID:-com.overbuild.game}" "$P"
  plutil -replace CFBundleName -string Overbuild "$P"
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$P"
  plutil -remove UTExportedTypeDeclarations "$P" 2>/dev/null || true # .love 파일 연결을 빼야 게임으로만 열린다
  plutil -remove CFBundleDocumentTypes "$P" 2>/dev/null || true
  licenses "$OUT/mac" "$LOVE_APP/Contents/Resources/license.txt"
  echo "mac: $APP"
fi

# Windows
if [ -n "${LOVE_WIN_DIR:-}" ] && [ -f "$LOVE_WIN_DIR/love.exe" ]; then
  W="$OUT/win"
  mkdir -p "$W"
  cat "$LOVE_WIN_DIR/love.exe" "$STAGE/game.love" > "$W/Overbuild.exe"
  cp "$LOVE_WIN_DIR"/*.dll "$W/"
  licenses "$W" "$LOVE_WIN_DIR/license.txt"
  echo "win: $W/Overbuild.exe"
else
  echo "win: LOVE_WIN_DIR(공식 love-11.5-win64 폴더)이 없어 건너뜀"
fi
rm -rf "$STAGE"
