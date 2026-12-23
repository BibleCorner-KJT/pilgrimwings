import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show rootBundle;

/// The languages of the app, each under its own name.
const languages = {
  'en': 'English', 'es': 'Español', 'fr': 'Français', 'it': 'Italiano', 'de': 'Deutsch', 'ar': 'العربية',
};

final Map<String, Map<String, String>> _tables = {};
Map<String, String> _now = const {};
String lang = 'en';

Future<void> loadLanguages() async {
  for (final l in languages.keys) {
    if (l == 'en') continue;
    final j = jsonDecode(await rootBundle.loadString('assets/lang/$l.json')) as Map;
    _tables[l] = {for (final e in j.entries) '${e.key}': '${e.value}'};
  }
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
