// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'app.dart';
import 'i18n.dart';
import 'screens/timeline.dart';
import 'store.dart';

String kindName(String k) => tr(switch (k) {
      'me' => tr('Me'), 'wife' => tr('Wife'), 'husband' => tr('Husband'), 'child' => tr('Child'), 'parent' => tr('Parent'),
      'sibling' => tr('Brother or sister'), 'grandparent' => tr('Grandparent'), 'friend' => tr('Friend'),
      'colleague' => tr('Colleague'), 'church' => tr('From church'), _ => tr('Relative'),
    });

/// '' is the person who uses the app.
String nameOf(String who) => who.isEmpty ? tr('Me') : who;

Traveller? personOf(String who) =>
    store.people.where((p) => who.isEmpty ? p.kind == 'me' : p.kind != 'me' && p.name == who).firstOrNull;

/// [d] moved by whole months, never past the end of a month.
DateTime addMonths(DateTime d, int m) {
  final last = DateTime(d.year, d.month + m + 1, 0).day;
  return DateTime(d.year, d.month + m, d.day > last ? last : d.day);
}

enum PassportState { unknown, good, renew, short, expired }

/// Many countries want a passport to be valid for another six months, others
/// three. A new one takes weeks, so the first word comes a year ahead.
PassportState passportState(String until, DateTime now) {
  final d = DateTime.tryParse(until);
  if (d == null) return PassportState.unknown;
  final today = DateTime(now.year, now.month, now.day);
  if (d.isBefore(today)) return PassportState.expired;
  if (d.isBefore(addMonths(today, 6))) return PassportState.short;
  if (d.isBefore(addMonths(today, 12))) return PassportState.renew;
  return PassportState.good;
}

/// Whether the passport lasts six months beyond a flight.
bool lastsFor(String until, String day) {
  final d = DateTime.tryParse(until), t = DateTime.tryParse(day);
  return d == null || t == null || !d.isBefore(addMonths(t, 6));
}

/// What has to be said about somebody's passport; empty when all is well.
String passportText(Traveller p, DateTime now) {
  final d = DateTime.tryParse(p.until);
  if (d == null) return '';
  final me = p.kind == 'me', day = dayText(d);
  switch (passportState(p.until, now)) {
    case PassportState.expired:
      return me ? tr('Your passport expired on {0}', [day]) : tr('The passport of {0} expired on {1}', [p.name, day]);
    case PassportState.short:
      return me
          ? tr('Your passport is valid until {0}. That is less than six months: many countries refuse it', [day])
          : tr('The passport of {0} is valid until {1}. That is less than six months: many countries refuse it', [p.name, day]);
    case PassportState.renew:
      return me
          ? tr('Your passport is valid until {0}. Renew it soon: many countries ask for six months more', [day])
          : tr('The passport of {0} is valid until {1}. Renew it soon: many countries ask for six months more', [p.name, day]);
    default:
      break;
  }
  // Valid long enough today, but maybe not for a flight that is far ahead.
  for (final t in store.trips) {
    if (t.who != (me ? '' : p.name) || !isAbroad(t) || lastsFor(p.until, t.day)) continue;
    final place = offline.airport(t.to)?.place ?? t.to;
    return me
        ? tr('For {0}, your passport may not be valid long enough', [place])
        : tr('For {0}, the passport of {1} may not be valid long enough', [place, p.name]);
  }
  return '';
}

/// Flights of [who] that are over: the history, and those that just landed.
List<Trip> flown(DateTime now, {String? who}) => [
      for (final t in store.past) if (who == null || t.who == who) t,
      for (final t in store.trips)
        if (who == null || t.who == who)
          if (landingOf(t) case final l? when l.isBefore(now))
            if (!store.past.any((x) => x.key == t.key)) t
    ];

/// One entry for each flight with everybody who takes it, the person first.
List<(Trip, List<Trip>)> together(Iterable<Trip> l) {
  final out = <(Trip, List<Trip>)>[];
  final sorted = [...l]..sort((a, b) {
      final x = '${a.day}${a.dep}${a.callsign}'.compareTo('${b.day}${b.dep}${b.callsign}');
      return x != 0 ? x : a.who.compareTo(b.who);
    });
  for (final t in sorted) {
    final have = out.where((e) => e.$1.together(t)).firstOrNull;
    have == null ? out.add((t, [t])) : have.$2.add(t);
  }
  return out;
}

/// "Me, Anna and George"; nothing when only the person flies.
String whoText(List<Trip> l) => l.length == 1 && l.first.who.isEmpty ? '' : [for (final t in l) nameOf(t.who)].join(', ');
