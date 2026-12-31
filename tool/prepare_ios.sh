#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Lets Flutter create its standard iPhone project, then puts our own files on top. Needs a Mac with Xcode.
set -e
cd "$(dirname "$0")/.."
flutter create . --org today.knowingjesus --project-name safe_travels --platforms ios --no-pub
rm -f test/widget_test.dart
cp platform/ios/*.swift platform/ios/PrivacyInfo.xcprivacy ios/Runner/
sed -i '' -e 's/PRODUCT_BUNDLE_IDENTIFIER = today.knowingjesus.safeTravels/PRODUCT_BUNDLE_IDENTIFIER = today.knowingjesus.pilgrimwings/' ios/Runner.xcodeproj/project.pbxproj
# One icon in the largest size; Xcode makes the others from it.
I=ios/Runner/Assets.xcassets/AppIcon.appiconset
rm -f "$I"/*.png; cp platform/ios/icon.png "$I/icon.png"
printf '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$I/Contents.json"
# The first moment is as blue as the app, not white.
sed -i '' -e 's/<color key="backgroundColor" [^>]*>/<color key="backgroundColor" red="0.035" green="0.11" blue="0.259" alpha="1" colorSpace="custom" customColorSpace="sRGB"\/>/' ios/Runner/Base.lproj/LaunchScreen.storyboard
python3 tool/ios_project.py
flutter pub get
