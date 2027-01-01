#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Builds the finished Windows app and its installer pilgrimwings-windows-<version>.exe. Run tool/prepare.sh first.
set -eo pipefail
cd "$(dirname "$0")/.."
flutter build windows --release
R=build/windows/x64/runner/Release; test -f $R/PilgrimWings.exe
# Microsoft's own small libraries go along, so nothing else has to be installed.
D=$(ls -d "/c/Program Files/Microsoft Visual Studio/"*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT "/c/Program Files (x86)/Microsoft Visual Studio/"*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT 2>/dev/null | tail -1 || true)
test -d "$D" || { echo "error: Microsoft's libraries were not found"; exit 1; }
for f in msvcp140.dll vcruntime140.dll vcruntime140_1.dll; do cp "$D/$f" $R/; done
V=$(sed -n 's/^version: \(.*\)+.*/\1/p' pubspec.yaml)
I="/c/Program Files (x86)/Inno Setup 6/ISCC.exe"; test -f "$I" || choco install innosetup -y --no-progress > /dev/null
MSYS_NO_PATHCONV=1 "$I" /Q "/DV=$V" platform/windows/setup.iss
test "$(stat -c %s "pilgrimwings-windows-$V.exe")" -lt 95000000 || { echo "error: the file is too large for the download page"; exit 1; }
