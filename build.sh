#!/bin/bash
# 할일목록.app 빌드 (같은 폴더에 만들어짐)
set -e
cd "$(dirname "$0")"
APP="할일목록.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
# 애플 칩(arm64) + 인텔(x86_64) 둘 다 되게 따로 빌드해서 합침
T="${TMPDIR:-/tmp}/todo-build"; mkdir -p "$T"
for arch in arm64 x86_64; do
  rm -f "$T/todo-$arch"; swiftc -O -target $arch-apple-macos13.0 -module-cache-path "$T/mc-$arch" main.swift -o "$T/todo-$arch" 2>&1 | grep -E "error" || true
  [ -x "$T/todo-$arch" ] || { echo "빌드 실패 ($arch)"; exit 1; }
done
lipo -create "$T/todo-arm64" "$T/todo-x86_64" -output "$APP/Contents/MacOS/할일목록"
mkdir -p "$APP/Contents/Resources/Fonts" && cp fonts/*.ttf fonts/*.txt "$APP/Contents/Resources/Fonts/"
# 앱 아이콘: 이 폴더에 icon.png(정사각형, 1024px 권장)가 있으면 AppIcon.icns로 만들어 넣음. 없으면 기본 아이콘
ICONKEY=""
if [ -f icon.png ]; then
  IS="$T/AppIcon.iconset"; rm -rf "$IS"; mkdir -p "$IS"
  for s in 16 32 128 256 512; do
    sips -z $s $s icon.png --out "$IS/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) icon.png --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$IS" -o "$APP/Contents/Resources/AppIcon.icns"
  ICONKEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
fi
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>할일목록</string>
  <key>CFBundleDisplayName</key><string>할일목록</string>
  <key>CFBundleIdentifier</key><string>local.edit.todolist</string>
  <key>CFBundleExecutable</key><string>할일목록</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  $ICONKEY
</dict>
</plist>
PLIST
codesign --force -s - "$APP" >/dev/null 2>&1 || true
echo "완료: $(pwd)/$APP"
