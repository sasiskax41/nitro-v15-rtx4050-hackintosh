#!/bin/sh
# Сборка на маке, нужны Command Line Tools.
cd "$(dirname "$0")" && mkdir -p ScreenSwitcher.app/Contents/MacOS && cp Info.plist ScreenSwitcher.app/Contents/ \
  && clang -fobjc-arc -Os -mmacosx-version-min=13.0 main.m -o ScreenSwitcher.app/Contents/MacOS/ScreenSwitcher -framework AppKit -framework CoreGraphics \
  && codesign --force -s - ScreenSwitcher.app
