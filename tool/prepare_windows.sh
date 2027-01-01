#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Lets Flutter create its standard Windows project, then puts our own files on top. Runs in Git Bash on Windows.
set -e
cd "$(dirname "$0")/.."
flutter create . --org today.knowingjesus --project-name safe_travels --platforms windows --no-pub
rm -f test/widget_test.dart
cp platform/windows/*.cpp platform/windows/*.h windows/runner/
cp platform/windows/icon.ico windows/runner/resources/app_icon.ico
python tool/windows_project.py
flutter pub get
