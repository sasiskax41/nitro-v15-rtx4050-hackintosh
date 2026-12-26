#!/bin/bash
# Ставит PrimeBridge 0.7.1 с пропорциями экрана в EFI и программу ScreenAspect в «Программы».
# Запуск в macOS:  bash install.sh        Только проверка:  bash install.sh --dry-run
set -euo pipefail
die() { echo "ОШИБКА: $*" >&2; exit 1; }

KIT=$(cd "$(dirname "$0")" && pwd)
SRC="$HOME/PrimeBridge-aspect"
URL=https://github.com/myvoow/PrimeBridge.git
APP=/Applications/ScreenAspect.app
AGENT="$HOME/Library/LaunchAgents/local.screenaspect.plist"

[ "$(uname)" = Darwin ] || die "это нужно запускать в macOS"
[ "$(id -u)" != 0 ] || die "запускайте без sudo, пароль спросится сам"
xcode-select -p >/dev/null 2>&1 || die "нет инструментов Apple. Выполните: xcode-select --install"

echo "== 1/4 Программа"
BUILD=$(mktemp -d)
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$BUILD/ScreenAspect.app/Contents/MacOS"
cp "$KIT/app/Info.plist" "$BUILD/ScreenAspect.app/Contents/"
clang -fobjc-arc -Os -mmacosx-version-min=13.0 "$KIT/app/main.m" -o "$BUILD/ScreenAspect.app/Contents/MacOS/ScreenAspect" \
  -framework AppKit -framework IOKit
codesign --force -s - "$BUILD/ScreenAspect.app"

echo "== 2/4 PrimeBridge 0.7.1"
if [ -e "$SRC" ]; then
  [ "$(git -C "$SRC" config --get remote.origin.url 2>/dev/null)" = "$URL" ] || die "папка $SRC занята чем-то другим, переименуйте её"
  git -C "$SRC" checkout -q -f v0.7.1
  rm -f "$SRC/PrimeBridge-source/src/PanelScaler.hpp"
else
  git clone -q --branch v0.7.1 "$URL" "$SRC"
fi
git -C "$SRC" apply "$KIT/primebridge-0.7.1-aspect.patch"

echo "== 3/4 Проверка ноутбука"
"$SRC/install.sh" --dry-run
if [ "${1:-}" = --dry-run ]; then echo "Проверка прошла, ничего не изменено."; exit 0; fi

echo
echo "Сейчас изменится EFI: добавится PrimeBridge.kext, поправится config.plist (копия сохранится в /Library/PrimeBridge)."
echo "Если macOS не загрузится, прежний EFI нужно будет вернуть из копии: с флешки или из Windows."
read -r -p "Копия EFI есть? Напишите да: " ok
case "$ok" in да|Да|ДА|yes|y) ;; *) die "остановлено, EFI не менялся" ;; esac

echo "== 4/4 Установка"
"$SRC/install.sh"
rm -rf "$APP"
cp -R "$BUILD/ScreenAspect.app" "$APP"
mkdir -p "$(dirname "$AGENT")"
cat > "$AGENT" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>local.screenaspect</string>
<key>ProgramArguments</key><array><string>$APP/Contents/MacOS/ScreenAspect</string><string>--apply</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
P
echo
echo "Готово. Перезагрузитесь и откройте ScreenAspect в «Программах»."
