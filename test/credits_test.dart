// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/screens/credits.dart';

void main() {
  test('the licence texts and the list are the same in the app and the README', () {
    final readme = File('README.md').readAsStringSync();
    expect(readme, contains('$licenceText\n\n$othersText\n'));
    for (final (title, works) in others) {
      expect(readme, contains('**$title**'));
      for (final (work, licence) in works) {
        expect(readme, contains('- $work — $licence\n'));
      }
    }
    for (final l in ['es', 'fr', 'it', 'de', 'ar', 'el']) {
      final words = jsonDecode(File('assets/lang/$l.json').readAsStringSync()) as Map;
      for (final s in [licenceText, othersText]) {
        expect(words[s], isNotNull, reason: '$l: $s');
        expect(readme, contains('${words[s]}'));
      }
    }
  });
}
