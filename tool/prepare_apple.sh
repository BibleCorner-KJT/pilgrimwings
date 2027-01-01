#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Lets Flutter create its standard iPhone and Mac projects, then puts our own files on top. Needs a Mac with Xcode.
set -e
cd "$(dirname "$0")/.."
flutter create . --org today.knowingjesus --project-name safe_travels --platforms ios,macos --no-pub
rm -f test/widget_test.dart
for P in ios macos; do
  cp platform/apple/*.swift platform/$P/*.swift platform/ios/PrivacyInfo.xcprivacy $P/Runner/
done
sed -i '' -e 's/PRODUCT_BUNDLE_IDENTIFIER = today.knowingjesus.safeTravels/PRODUCT_BUNDLE_IDENTIFIER = today.knowingjesus.pilgrimwings/' ios/Runner.xcodeproj/project.pbxproj macos/Runner.xcodeproj/project.pbxproj macos/Runner/Configs/AppInfo.xcconfig
# One icon in the largest size; Xcode makes the others from it.
I=ios/Runner/Assets.xcassets/AppIcon.appiconset
rm -f "$I"/*.png; cp platform/ios/icon.png "$I/icon.png"
printf '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$I/Contents.json"
for S in 16 32 64 128 256 512 1024; do sips -z $S $S platform/macos/icon.png --out macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$S.png > /dev/null; done
# The first moment is as blue as the app, not white.
sed -i '' -e 's/<color key="backgroundColor" [^>]*>/<color key="backgroundColor" red="0.035" green="0.11" blue="0.259" alpha="1" colorSpace="custom" customColorSpace="sRGB"\/>/' ios/Runner/Base.lproj/LaunchScreen.storyboard
# On a Mac the app carries its own name.
sed -i '' -e 's/^PRODUCT_NAME = .*/PRODUCT_NAME = PilgrimWings/' -e 's/^PRODUCT_COPYRIGHT = .*/PRODUCT_COPYRIGHT = Copyright © 2026 The KJT team, Knowing Jesus Today. GPL-2.0-or-later./' macos/Runner/Configs/AppInfo.xcconfig
sed -i '' -e 's/safe_travels\.app/PilgrimWings.app/g' -e 's#MacOS/safe_travels#MacOS/PilgrimWings#g' macos/Runner.xcodeproj/project.pbxproj macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme
sed -i '' -e 's/APP_NAME/PilgrimWings/g' macos/Runner/Base.lproj/MainMenu.xib
# Nobody may look into the finished app with a debugger.
echo 'CODE_SIGN_INJECT_BASE_ENTITLEMENTS = NO' >> macos/Runner/Configs/Release.xcconfig
python3 tool/apple_project.py
flutter pub get
