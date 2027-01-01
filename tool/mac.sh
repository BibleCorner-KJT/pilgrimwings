#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Builds the finished Mac app and packs it as pilgrimwings-mac-<version>.dmg. Run tool/prepare.sh first.
set -eo pipefail
cd "$(dirname "$0")/.."
flutter build macos --release
A=build/macos/Build/Products/Release/PilgrimWings.app
V=$(sed -n 's/^version: \(.*\)+.*/\1/p' pubspec.yaml)
codesign --verify --deep --strict $A
M=$(codesign -d --entitlements - $A 2>&1)
case "$M" in *app-sandbox*) ;; *) echo "error: the app is not shut in"; exit 1;; esac
case "$M" in *get-task-allow*) echo "error: a debugger could look inside"; exit 1;; esac
case "$(lipo -archs $A/Contents/MacOS/PilgrimWings)" in *x86_64*arm64*|*arm64*x86_64*) ;; *) echo "error: not for every Mac"; exit 1;; esac
rm -rf dmg; mkdir dmg; ditto $A dmg/PilgrimWings.app; ln -s /Applications dmg/Applications
if [ -f LICENSE ]; then cp LICENSE dmg/; fi
F="pilgrimwings-mac-$V.dmg"
for n in 1 2 3; do hdiutil create -quiet -volname "KJT PilgrimWings" -srcfolder dmg -ov -format ULMO "$F" && break; sleep 5; done
test "$(stat -f %z "$F")" -lt 95000000 || { echo "error: the file is too large for the download page"; exit 1; }
