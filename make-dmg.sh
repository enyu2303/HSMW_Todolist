#!/bin/bash
# Mac 설치 파일(.dmg) 만들기 → 배포/XKD_Todolist_V1-mac.dmg (버전은 V=V2 bash make-dmg.sh)
set -e
cd "$(dirname "$0")"
bash build.sh
OUT="배포"; mkdir -p "$OUT"
ST="${TMPDIR:-/tmp}/todo-dmg"; rm -rf "$ST"; mkdir -p "$ST"
cp -R "할일목록.app" "$ST/"
ln -s /Applications "$ST/Applications"
V="${V:-V1}"
rm -f "$OUT/XKD_Todolist_${V}-mac.dmg"
hdiutil create -volname "할일목록" -srcfolder "$ST" -ov -format UDZO "$OUT/XKD_Todolist_${V}-mac.dmg" >/dev/null
echo "완료: $(pwd)/$OUT/XKD_Todolist_${V}-mac.dmg"
