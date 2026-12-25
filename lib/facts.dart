// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'i18n.dart';
import 'live.dart';

/// A line for a step of the journey, with the verse behind it and a thought.
class Way {
  final String line, ref, verse, thought;
  const Way(this.line, this.ref, this.verse, this.thought);
}

/// Short facts about places, animals, aircraft and airlines, built into the
/// app in every language. Read only when they are needed.
class Facts {
  final Map _j;
  const Facts(this._j);

  static final Map<String, Facts> _all = {};

  /// What is ready now; [then] is called once the rest was read.
  static Facts? now(void Function() then) {
    final l = lang;
    if (_all[l] case final f?) return f;
    of(l).then((_) => then());
    return null;
  }

  static Future<Facts> of(String l) async => _all[l] ??= Facts(
      jsonDecode(await rootBundle.loadString('assets/facts/$l.json')) as Map);

  static (String, String) _two(String s) {
    final i = s.indexOf('|');
    return i < 0 ? ('', s) : (s.substring(0, i), s.substring(i + 1));
  }

  /// A landmark or the symbol of a country: its name, and what is special.
  (String, String) landmark(int i) => _two('${(_j['land'] as List)[i]}');
  String emblem(int i) => '${(_j['emb'] as List)[i]}';
  String picture(String icon) => '${(_j['name'] as Map)[icon] ?? ''}';
  String animal(String icon) => '${(_j['wild'] as Map)[icon] ?? ''}';

  /// The longest beginning of a type code that is known: A21N, then A21.
  String plane(String type) {
    final m = _j['type'] as Map;
    for (var n = type.length; n >= 2; n--) {
      if (m[type.substring(0, n)] case final s?) return '$s';
    }
    return '';
  }

  String airline(String callsign) =>
      callsign.length < 3 ? '' : '${(_j['line'] as Map)[callsign.substring(0, 3)] ?? ''}';

  List<Way> way(String step) => [
        for (final w in (_j['way'][step] ?? const []) as List) Way('${w[0]}', '${w[1]}', '${w[2]}', '${w[3]}')
      ];
  String wayPrayer(String step) => '${(_j['pray'] as Map)[step] ?? ''}';

  /// Longer prayers: before a journey, after it, and for somebody.
  String prayer(String which) => '${(_j['prayer'] as Map)[which] ?? ''}';

  List<(String, String)> get cool => [for (final s in _j['cool'] as List) _two('$s')];
}

/// What makes a plane special. The reason is said in words.
enum Special { emergency, giant, rare, old, state, paint, military }

/// Types that were designed long ago and are seldom seen now.
const _old = {'DC3', 'DC3T', 'DC4', 'DC6', 'DC7', 'C46', 'CONC', 'L10', 'CONI', 'AN2', 'B703', 'B721', 'B722', 'B741', 'B742', 'B74S', 'DC10', 'DC87', 'DC86', 'MD11', 'A310', 'A30B', 'B732', 'VC10', 'JU52', 'CVLT', 'L188', 'T154', 'YK40', 'B52', 'B29', 'B17', 'SPIT', 'P51', 'T6', 'PBY5', 'DHC3', 'DHC2'};
const _giant = {'A388', 'B748', 'B744', 'A124', 'C5M'};
const _rare = {'BLCF', 'A3ST', 'A337', 'SLCH', 'GLST', 'U2', 'WB57', 'E3TF', 'E3CF'};

/// Radio names that only government flights use.
final _stateCall = RegExp(r'^(AF[12]$|SAM\d|EXEC\d|VENUS\d|SPAR\d|KRF\d|TKF\d|GAF[0-9]{3}$|CTM0\d|IAM31\d\d|CFC01|CANFORCE1)');

/// Aircraft in colours of their own, by registration. Kept by hand and
/// checked in December 2026; airlines repaint them from time to time.
const paints = {
  'JA381A': 'The Flying Honu: a blue sea turtle, on the way to Hawaii',
  'JA382A': 'The Flying Honu: a green sea turtle, on the way to Hawaii',
  'JA383A': 'The Flying Honu: an orange sea turtle, on the way to Hawaii',
  'JA873A': 'Painted like the robot from a famous space film',
  'YL-CSJ': 'In the colours of the Estonian flag',
  'YL-CSK': 'In the colours of the Lithuanian flag',
  'YL-CSL': 'In the colours of the Latvian flag',
  'C-FZUH': 'In the old colours of Trans-Canada Air Lines',
  'C-GEGI': 'In the colours of the Star Alliance',
  'C-GHLM': 'In the colours of the Star Alliance',
  'C-GITU': 'In the colours of the Star Alliance',
  'N905NN': 'In the old Astrojet colours of American Airlines',
  'OE-LBO': 'In the colours of Austrian Airlines from the 1980s',
  'VH-ZND': 'Painted with Aboriginal art: Yam Dreaming',
  'VH-ZNJ': 'Painted for the 100 years of Qantas',
  'HP-1841CMP': 'In the old colours of Copa Airlines',
  'A7-BAC': 'In the first colours of Qatar Airways',
  'P2-PGA': 'Painted for the 50 years of Papua New Guinea',
};

(Special, String)? specialOf(Aircraft a) {
  if (a.emergency case final s?) return (Special.emergency, s);
  if (_stateCall.hasMatch(a.callsign)) {
    return (Special.state, tr('Its radio name is used for government flights'));
  }
  if (paints[a.reg] case final s?) return (Special.paint, tr(s));
  if (_rare.contains(a.type)) return (Special.rare, tr('Only a few of its kind exist'));
  if (_giant.contains(a.type)) return (Special.giant, tr('One of the giants of the sky'));
  if (_old.contains(a.type)) return (Special.old, tr('An old design that is seldom seen today'));
  if (a.military) return (Special.military, tr('A military aircraft'));
  return null;
}

String specialName(Special s) => tr(switch (s) {
      Special.emergency => 'Emergency signal',
      Special.giant => 'Giant',
      Special.rare => 'Rare',
      Special.old => 'Veteran',
      Special.state => 'Government',
      Special.paint => 'Special paint',
      Special.military => 'Military',
    });
