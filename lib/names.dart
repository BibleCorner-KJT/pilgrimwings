// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'app.dart';
import 'offline.dart';

/// The people named on a ticket. Read on this device like the rest of it, and
/// forgotten again unless the person adds somebody.

const _titles = r'MR|MRS|MS|MISS|MSTR|MASTER|DR|MME|MLLE|HERR|FRAU|SRA|SIG|SIGRA';
const _stop = {
  'adult', 'adults', 'child', 'children', 'infant', 'ticket', 'tickets', 'seat', 'seats', 'flight', 'flights', 'passenger', 'passengers',
  'traveler', 'traveller', 'travelers', 'travellers', 'economy', 'business', 'booking', 'reference', 'confirmation', 'email', 'phone', 'contact',
  'frequent', 'number', 'name', 'names', 'type', 'fare', 'class', 'total', 'price', 'summary', 'details', 'information', 'payment', 'airline', 'airlines',
  'departure', 'arrival', 'departs', 'arrives', 'terminal', 'gate', 'boarding', 'pass', 'baggage', 'date', 'from', 'to', 'eticket', 'e-ticket', 'status',
  'confirmed', 'coach', 'premium', 'first', 'the', 'and', 'your', 'you', 'trip', 'itinerary', 'reservation', 'receipt', 'issued', 'meal', 'special', 'none',
  'adulto', 'adulte', 'erwachsener', 'billet', 'boleto', 'biglietto', 'asiento', 'siege', 'sitz', 'posto', 'vol', 'vuelo', 'volo', 'flug', 'taxes', 'fees',
  'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday', 'support', 'account', 'card', 'visa', 'loyalty', 'member', 'program',
  // Headings.
  'seating', 'preference', 'preferences', 'important', 'billing', 'insurance', 'invoice', 'original', 'medical', 'request', 'requests', 'assistance',
  'policy', 'policies', 'condition', 'conditions', 'option', 'options', 'change', 'changes', 'cancellation', 'protection', 'coverage', 'any', 'layover',
  'transaction', 'record', 'locator', 'checked', 'hand', 'luggage', 'carry-on', 'cabin', 'assignment', 'assignments', 'electronic', 'travel', 'document',
  'documents', 'terms', 'notes', 'remarks', 'help', 'customer', 'manage', 'online', 'check-in', 'selected', 'selection', 'required', 'due', 'paid', 'cost',
  // Agencies and their addresses.
  'postale', 'postal', 'postfach', 'apartado', 'voyages', 'voyage', 'viajes', 'viaggi', 'reisen', 'reisebüro', 'tours', 'agency', 'agence',
  'agent', 'rue', 'avenue', 'boulevard', 'street', 'strasse', 'straße', 'ltd', 'gmbh', 'inc', 'llc', 'telephone', 'issuing', 'rights', 'service',
};

/// "KHOURY" and "ANNA MARIA" become "Khoury" and "Anna Maria".
String _nice(String s) => s.trim().split(RegExp(r'\s+')).map((w) {
      if (w.length < 2 || w != w.toUpperCase() && w != w.toLowerCase()) return w;
      return w.toLowerCase().replaceAllMapped(RegExp(r"(^|[-'’])(\p{L})", unicode: true), (m) => '${m[1]}${m[2]!.toUpperCase()}');
    }).join(' ');

/// "KHOURY/ANNA MRS", as airlines write it, turned into "Anna Khoury".
String? airlineName(String s) {
  final p = s.trim().split('/');
  if (p.length < 2 || p[0].trim().length < 2) return null;
  var first = p[1].trim().toUpperCase().replaceFirst(RegExp('\\s+($_titles)\$'), '');
  // Some print the title without a space: ANNAMRS. A name such as Amr stays.
  first = first.replaceFirstMapped(RegExp(r'^([A-Z ]{3,})(MRS|MR|MISS|MSTR)$'), (m) => m[1]!).trim();
  if (first.isEmpty || !RegExp(r"^[\p{L}' ’-]+$", unicode: true).hasMatch('${p[0]}$first')) return null;
  return '${_nice(first)} ${_nice(p[0])}';
}

bool _isName(String s) {
  final w = s.split(' ');
  if (w.length < 2 || w.length > 5 || s.length > 48) return false;
  if (!w.every((x) => RegExp(r"^\p{Lu}[\p{L}'’.-]*$", unicode: true).hasMatch(x))) return false;
  if (w.any((x) => _stop.contains(x.toLowerCase().replaceAll('.', '')))) return false;
  if (w.last.replaceAll('.', '').length < 2) return false;
  final whole = plain(s);
  // Cities, airports and airlines are written with capitals too.
  if (offline.airlines.values.any((a) => plain(a.name).startsWith(whole))) return false;
  return !offline.airports.any((a) => plain(a.city) == whole || plain(a.name).startsWith(whole));
}

/// The words before the first one that cannot belong to a name.
String _untilStop(String s) {
  final out = <String>[];
  for (final w in s.trim().split(RegExp(r'[ \t]+'))) {
    if (_stop.contains(w.toLowerCase().replaceAll(RegExp('[.,:]'), '')) || RegExp(r'[\d#(:|]').hasMatch(w)) break;
    out.add(w.replaceAll(RegExp(r'[,;]+$'), ''));
    if (RegExp('[,;]\$').hasMatch(w)) break;
  }
  return out.join(' ');
}

final _label = RegExp(
    r"^\W*(?:(?:lead |main |name of )?(?:passengers?|travell?ers?|guests?)(?: names?| details| information| list)?(?:\(s\))?|names?|who.s (?:travell?ing|flying)|"
    r'pasajeros?|viajeros?|passagers?|voyageurs?(?:\(s\))?|guests?|passeggeri?o?|viaggiator[ei]|reisende[r]?|passagiere?|nombre|nom|nome)(?: ?\d+)?(?: ?\([^)]*\))?[ :.\-]*(.*)$',
    caseSensitive: false);

/// Everybody named in the barcodes and the words, each once.
List<String> readNames(List<String> codes, String words) {
  final out = <String>[];
  void add(String? n) {
    // Half a word at the edge of a photo: "Zurich Internati".
    if (n == null || RegExp(r'internat|airpor', caseSensitive: false).hasMatch(n)) return;
    n = n.replaceFirst(RegExp('^(?:$_titles|M)\\.? (?=\\S+ \\S)', caseSensitive: false), '');
    // "KHOURY Anna": the family name comes first in capitals.
    final f = RegExp(r"^(\p{Lu}[\p{Lu}'’ -]+) (\p{Lu}\p{Ll}.*)$", unicode: true).firstMatch(n);
    if (f != null) n = '${f[2]} ${f[1]}';
    final s = _nice(n.replaceAll(RegExp(r'\s+'), ' ').trim()), k = plain(s).split(' ').toSet();
    if (s.isEmpty) return;
    for (final (i, o) in out.indexed) {
      final x = plain(o).split(' ').toSet();
      // "Anna Khoury" and "Anna Maria Khoury" are one person.
      if (x.containsAll(k)) return;
      if (k.containsAll(x)) {
        out[i] = s;
        return;
      }
      // A barcode cuts long names short.
      if (plain(s).split(' ').first == plain(o).split(' ').first && (plain(o).startsWith(plain(s)) || plain(s).startsWith(plain(o)))) return;
    }
    if (out.length < 12) out.add(s);
  }

  final t = words
      .replaceAll(RegExp(r'[\u00a0\u202f\t]'), ' ')
      // "1.1KHOURY/ANNA MRS"
      .replaceAllMapped(RegExp(r'(?<=(?:^|\s)\d{1,2}\.\d?)(?=[A-Z]{2})'), (_) => ' ')
      // "KHOURY / ANNA / MRS"
      .replaceAllMapped(RegExp("([A-Z]) / ([A-Z][A-Z'’ -]{0,28}?) ?/ ?($_titles)(?![A-Za-z])"), (m) => '${m[1]}/${m[2]} ${m[3]}');
  // "KHOURY, ANNAMS", as agencies print it.
  for (final m in RegExp(r"(?<![A-Za-z,] ?)\b([A-Z][A-Z'’-]+), ?([A-Z][A-Z'’]+?) ?(MR|MRS|MS|MISS|MSTR)(?![A-Za-z])").allMatches(t)) {
    add(airlineName('${m[1]}/${m[2]} ${m[3]}'));
  }
  // A table with one row for each passenger: "ANNA KHOURY ADT 14B". It tells
  // who flies; other names on the paper are of those who sold or paid.
  if (RegExp(r'PAX TYPE|PASSENGER', caseSensitive: false).hasMatch(t)) {
    for (final m in RegExp(r"^\W{0,3}([A-Z][A-Z'’-]+(?: [A-Z][A-Z'’-]+){1,4}) (?:ADT|CHD|CNN|INF)\b", multiLine: true).allMatches(t)) {
      final n = _untilStop(m[1]!);
      if (_isName(n)) add(n);
    }
    if (out.isNotEmpty) return out;
  }
  for (final m in RegExp("(?<![A-Za-z0-9/])([A-Z][A-Z'’ -]{1,28})/ ?([A-Z][A-Z'’-]*(?: [A-Z][A-Z'’-]*){0,3})(?![A-Za-z0-9/])").allMatches(t)) {
    final before = t.substring((m.start - 60).clamp(0, t.length), m.start).toLowerCase();
    final sure = RegExp('(?:\\s|[A-Z]{3})(?:$_titles)\$').hasMatch(m[2]!) ||
        RegExp(r'passenger|travel|name|pasajero|passager|voyageur|passegger|reisend|nom').hasMatch(before);
    if (sure && !_stop.contains(m[1]!.trim().toLowerCase())) add(airlineName('${m[1]!.trim().split(RegExp(r'  +')).last}/${m[2]}'));
  }
  for (final m in RegExp(r"(?<![\p{L}])(?:Mr|Mrs|Ms|Miss|Mstr|Master|Dr|Mme|Mlle|Herr|Frau|Sra?|Sig(?:\.ra)?|MR|MRS|MS|MISS|MSTR)(?:\.? |\.)((?:\p{Lu}[\p{L}'’.-]*[ ]?){2,5})", unicode: true).allMatches(t)) {
    final n = _untilStop(m[1]!);
    if (_isName(n)) add(n);
  }
  final lines = [for (final l in t.split(RegExp(r'[\r\n]+'))) l.trim()];
  // When the airline wrote the names in its own way, nothing is guessed.
  final certain = out.isNotEmpty;
  var left = 0, small = false;
  for (final l in lines) {
    if (l.isEmpty) continue;
    final m = _label.firstMatch(l);
    if (m != null) {
      // "Passenger itinerary receipt" is a heading, not a list of people.
      left = certain || RegExp(r'^(itinerary|receipt|service|rights|notice|ticket)', caseSensitive: false).hasMatch(m[1]!) || RegExp(r'^\p{Ll}', unicode: true).hasMatch(m[1]!) ? 0 : 9;
      small = false;
      for (final part in m[1]!.split(RegExp(r',| and | & | und | et | y | e '))) {
        final n = _untilStop(part.trim());
        if (_isName(n)) add(n);
      }
      continue;
    }
    if (left-- <= 0) continue;
    // A list of people ends where sentences begin, or, when their names have
    // small letters, at the next heading in capitals.
    final w = l.split(' ');
    if (w.length > 9 || small && w.length > 1 && l == l.toUpperCase() && l != l.toLowerCase()) {
      left = 0;
      continue;
    }
    // "Station Road 150" is an address.
    if (RegExp(r'\p{L} \d{1,5}( |$)', unicode: true).hasMatch(l)) continue;
    // "KHOURY, ANNA"
    if (RegExp(r"^[A-Z][A-Z'’ -]+, [A-Z][A-Z'’ -]+$").hasMatch(l)) {
      final n = l.split(',').reversed.map((x) => x.trim()).join(' ');
      if (_isName(n)) add(n);
      continue;
    }
    final n = _untilStop(l.replaceFirst(RegExp(r'^\d+[.)] ?'), '').replaceFirst(RegExp('^(?:$_titles)\\.? ', caseSensitive: false), ''));
    if (_isName(n)) {
      add(n);
      small = small || n != n.toUpperCase();
    }
  }
  for (final c in codes) {
    if (RegExp(r'^[MS][1-4]').hasMatch(c) && c.length > 22) add(airlineName(c.substring(2, 22)));
  }
  return out;
}

/// The name by which somebody is kept: the first one, or all of it when that
/// is already taken.
String shortName(String full, Iterable<String> taken) {
  final f = full.split(' ').first;
  return f.length < 2 || taken.any((t) => plain(t) == plain(f)) ? full : f;
}

/// How well a name in the app fits one on a ticket: 3 for the same person,
/// 2 for initials such as MJ for Marcus John, 1 for the same beginning.
int fits(String full, String name, [List<String> tickets = const []]) {
  final f = plain(full), n = plain(name).replaceAll('.', '');
  if (n.isEmpty && tickets.isEmpty) return 0;
  if (tickets.any((t) => plain(t) == f)) return 3;
  if (n.isEmpty) return 0;
  final w = f.split(' '), x = n.split(' ');
  if (n == f || n == w.first || x.length > 1 && x.every(w.contains)) return 3;
  final first = [for (final p in w) p[0]].join(), short = n.replaceAll(' ', '');
  if (short.length > 1 && (short == first || short == first.split('').reversed.join() || short == '${first[0]}${first[first.length - 1]}')) return 2;
  return short.length > 2 && w.any((p) => p.startsWith(short) || short.startsWith(p) && p.length > 2) ? 1 : 0;
}
