// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show rootBundle;

/// The languages of the app, each under its own name.
const languages = {
  'en': 'English', 'es': 'Español', 'fr': 'Français', 'it': 'Italiano', 'de': 'Deutsch', 'ar': 'العربية', 'el': 'Ελληνικά',
};

final Map<String, Map<String, String>> _tables = {};
Map<String, String> _now = const {};
String lang = 'en';

Future<void> loadLanguages() async {
  await Future.wait([for (final l in languages.keys) if (l != 'en') _loadLanguage(l)]);
}

Future<void> _loadLanguage(String l) async {
    final j = jsonDecode(await rootBundle.loadString('assets/lang/$l.json')) as Map;
    _tables[l] = {for (final e in j.entries) '${e.key}': '${e.value}'};
}

/// 'auto' takes the language of the device, or English when the app does not
/// know it.
void useLanguage(String want) {
  final l = want == 'auto' ? PlatformDispatcher.instance.locale.languageCode : want;
  lang = languages.containsKey(l) ? l : 'en';
  _now = _tables[lang] ?? const {};
}

/// The words in the chosen language. {0}, {1} stand for what is filled in.
/// Anything without a translation is shown as it is.
String tr(String s, [List<Object?> a = const []]) {
  final t = _now[s] ?? s;
  return a.isEmpty
      ? t
      : t.replaceAllMapped(RegExp(r'\{(\d)\}'), (m) => '${a[int.parse(m[1]!)]}');
}

/// What Android says by itself while the app is closed.
const androidWords = [
  'Stop',
  'The way you fly',
  'Your way is kept on this phone, also with the screen off. It ends after the landing.',
  '10 more minutes',
  'Wake me before landing',
  'Flights you follow',
  'Last seen low, close to {0}. The signal is often lost near the ground.',
  'No signal from {0} for now',
  'Not at {0}: about {1} km from there.',
  'On the way to {0}',
  'Open PilgrimWings to follow it.',
  'The plane that probably flies it, {0}, is still on its way to {1}. Be there on time anyway: the airline can use another plane.',
  'The plane that probably flies {0} has landed',
  'This is normal over sea and remote land. It does not mean that anything is wrong.',
  'Watching for you',
  'Watching in the background',
  'Your flight is today',
  'Your next flight',
  'Your plane is at {0}',
  '{0} has landed',
  '{0} has probably landed',
  '{0} has taken off',
  '{0} is at {1}. This is a likely match, not a certain one.',
  '{0} lands in about 30 min',
  '{0} may leave about {1} late',
  '{0}: seen on the ground',
];
