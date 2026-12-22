#!/bin/sh
# Сборка в Linux или macOS, нужен пакет mono-mcs.
cd "$(dirname "$0")" && mcs -codepage:utf8 -target:winexe -platform:anycpu -optimize -win32manifest:app.manifest \
  -out:ScreenSwitcher.exe -r:System.Windows.Forms -r:System.Drawing -r:System.Core Program.cs Display.cs
