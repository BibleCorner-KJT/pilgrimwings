#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
# Lets Flutter create its standard Android and Linux project files, then puts our own on top.
set -e
cd "$(dirname "$0")/.."
# The Mac app can only be built on a Mac, and a Mac builds nothing else here.
if [ "$(uname)" = Darwin ]; then exec tool/prepare_mac.sh; fi
case "$(uname)" in MINGW*|MSYS*) exec tool/prepare_windows.sh;; esac
flutter create . --org today.knowingjesus --project-name safe_travels --platforms android,linux --no-pub
rm -f test/widget_test.dart
rm -rf android/app/src/main/res android/app/src/main/kotlin
cp -r platform/android/. android/
sed -i 's/set(APPLICATION_ID "[^"]*")/set(APPLICATION_ID "today.knowingjesus.SafeTravels")/' linux/CMakeLists.txt
grep -rl '"safe_travels"' linux/runner | xargs -r sed -i 's/title(\(.*\), "safe_travels")/title(\1, "KJT PilgrimWings")/'
flutter pub get
# Tesseract reads printed words in photos of tickets, on the phone itself.
cat >> android/app/build.gradle.kts <<'G'

repositories {
    maven {
        url = uri("https://jitpack.io")
        content { includeGroupByRegex("cz\\.adaptech.*") }
    }
}
dependencies { implementation("cz.adaptech.tesseract4android:tesseract4android:4.9.0") }
G
# The compiled parts are packed, which makes the download about a third smaller.
# A release leaves out the kind that only computers and emulators need.
cat >> android/app/build.gradle.kts <<'G'

android {
    packaging {
        jniLibs {
            useLegacyPackaging = true
            if (System.getenv("PHONES_ONLY") != null) excludes += setOf("lib/x86_64/**", "lib/x86/**")
        }
    }
}
G
