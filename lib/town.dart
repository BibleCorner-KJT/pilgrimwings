// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A name on the street map: a point, or the line of a street.
class TownLabel {
  final String kind;
  final int rank;
  final Map<String, String> names;
  final Float32List at;
  final bool line;
  const TownLabel(this.kind, this.rank, this.names, this.at, this.line);
}

/// One piece of the street map as shapes and names, in a square of 4096.
class TownPiece {
  final Map<String, List<Float32List>> areas = {}, lines = {};
  final List<TownLabel> labels = [];
}

/// The languages of the names that are kept.
const _spoken = {
  'name', 'name:latin', 'name:nonlatin', 'name_int', 'name:en', 'name:fr', 'name:es', 'name:it', 'name:de', 'name:ar', 'name:el' //
};

const _area = {
  'residential': 'town', 'suburb': 'town', 'neighbourhood': 'town', 'industrial': 'work', 'commercial': 'work', 'retail': 'work',
  'railway': 'work', 'military': 'work', 'quarry': 'work', 'cemetery': 'grass', 'pitch': 'sport', 'playground': 'sport', 'track': 'sport',
  'stadium': 'sport', 'school': 'learn', 'university': 'learn', 'college': 'learn', 'kindergarten': 'learn', 'library': 'learn', 'hospital': 'heal',
  'grass': 'grass', 'village_green': 'grass', 'wood': 'wood', 'sand': 'sand', 'rock': 'rock', 'farmland': 'farm', 'wetland': 'grass', 'ice': 'ice' //
};

/// Reads a piece in the open "vector tile" form (Mapbox Vector Tile 2.1, with
/// the layers of OpenMapTiles).
TownPiece readTown(Uint8List b) {
  if (b.length > 2 && b[0] == 0x1f && b[1] == 0x8b) b = Uint8List.fromList(gzip.decode(b));
  final out = TownPiece(), r = _Bytes(b, 0, b.length);
  while (r.more) {
    final t = r.number();
    if (t == 0x1a) {
      _layer(r.part(), out);
    } else {
      r.skip(t & 7);
    }
  }
  return out;
}

void _layer(_Bytes r, TownPiece out) {
  var name = '', extent = 4096;
  final features = <_Bytes>[], keys = <String>[], values = <Object?>[];
  while (r.more) {
    final t = r.number();
    switch (t) {
      case 0x0a: name = r.text();
      case 0x12: features.add(r.part());
      case 0x1a: keys.add(r.text());
      case 0x22: values.add(_value(r.part()));
      case 0x28: extent = r.number();
      default: r.skip(t & 7);
    }
  }
  const used = {
    'water', 'waterway', 'landcover', 'landuse', 'park', 'aeroway', 'building', 'transportation', //
    'transportation_name', 'place', 'poi', 'water_name', 'aerodrome_label'
  };
  if (!used.contains(name)) return;
  for (final f in features) {
    var type = 0;
    _Bytes? tags, shape;
    while (f.more) {
      final t = f.number();
      switch (t) {
        case 0x12: tags = f.part();
        case 0x18: type = f.number();
        case 0x22: shape = f.part();
        default: f.skip(t & 7);
      }
    }
    if (shape == null) continue;
    final p = <String, Object?>{};
    while (tags != null && tags.more) {
      final k = tags.number(), v = tags.number();
      if (k < keys.length && v < values.length) p[keys[k]] = values[v];
    }
    final kind = '${p['class'] ?? ''}';
    void area(String k) => (out.areas[k] ??= []).addAll(_shape(shape!, extent));
    void line(String k) => (out.lines[k] ??= []).addAll(_shape(shape!, extent));
    switch (name) {
      case 'water' when type == 3: area(kind == 'swimming_pool' ? 'pool' : 'water');
      case 'waterway' when type == 2: line(kind == 'river' || kind == 'canal' ? 'river' : 'stream');
      case 'landcover' || 'landuse' when type == 3:
        if (_area[kind] case final k?) area(k);
      case 'park' when type == 3 && kind != 'historic': area('nature');
      case 'aeroway': type == 3 ? area('air') : type == 2 ? line(kind == 'runway' ? 'runway' : 'taxiway') : null;
      case 'building' when type == 3: area('house');
      case 'transportation' when type == 3: area('square');
      case 'transportation' when type == 2: line(kind.replaceAll('_construction', ''));
      case 'transportation_name' || 'place' || 'poi' || 'water_name' || 'aerodrome_label' || 'park':
        final names = {for (final MapEntry(key: k, value: v) in p.entries) if (_spoken.contains(k) && v is String && v.isNotEmpty) k: v};
        if (names.isEmpty || type == 3 || name == 'transportation_name' && type == 1) continue;
        final k = switch (name) { 'transportation_name' => 'road $kind', 'place' => 'place $kind', 'water_name' => 'water', 'aerodrome_label' => 'poi airport', 'park' => 'poi park', _ => 'poi $kind' };
        final rank = p['rank'] is num ? (p['rank'] as num).toInt() : 50;
        // The many shops would only hide the streets.
        if (name == 'poi' && (!_seen.contains(kind) || rank > 40)) continue;
        for (final s in _shape(shape, extent)) {
          out.labels.add(TownLabel(k, rank, names, s, type == 2));
        }
    }
  }
}

const _seen = {'hospital', 'railway', 'school', 'college', 'place_of_worship', 'park', 'stadium', 'museum', 'lodging', 'town_hall', 'castle', 'library', 'attraction', 'zoo', 'shop', 'grocery'};

Object? _value(_Bytes r) {
  Object? v;
  while (r.more) {
    final t = r.number();
    switch (t) {
      case 0x0a: v = r.text();
      case 0x15: v = r.float();
      case 0x19: v = r.double_();
      case 0x20 || 0x28: v = r.number();
      case 0x30: v = _zig(r.number());
      case 0x38: v = r.number() != 0;
      default: r.skip(t & 7);
    }
  }
  return v;
}

int _zig(int n) => (n >> 1) ^ -(n & 1);

/// The rings or lines of a shape, each as x, y, x, y…
List<Float32List> _shape(_Bytes r, int extent) {
  final all = <Float32List>[], k = 4096 / extent;
  var l = <double>[];
  var x = 0, y = 0;
  while (r.more) {
    final c = r.number(), n = c >> 3;
    if (c & 7 == 7) continue;
    if (c & 7 != 1 && c & 7 != 2) break;
    for (var i = 0; i < n && r.more; i++) {
      x += _zig(r.number());
      y += _zig(r.number());
      if (c & 7 == 1 && l.isNotEmpty) {
        all.add(Float32List.fromList(l));
        l = [];
      }
      l
        ..add(x * k)
        ..add(y * k);
    }
  }
  if (l.isNotEmpty) all.add(Float32List.fromList(l));
  return all;
}

/// Reads numbers and texts one after the other, never beyond the end.
class _Bytes {
  final Uint8List b;
  int at;
  final int end;
  _Bytes(this.b, this.at, this.end);
  bool get more => at < end;

  int number() {
    var v = 0, s = 0;
    while (at < end) {
      final x = b[at++];
      v |= (x & 0x7f) << s;
      if (x < 0x80) return v;
      s += 7;
      if (s > 63) break;
    }
    throw const FormatException('street map');
  }

  _Bytes part() {
    final n = number();
    if (n < 0 || at + n > end) throw const FormatException('street map');
    final p = _Bytes(b, at, at + n);
    at += n;
    return p;
  }

  String text() {
    final p = part();
    return utf8.decode(Uint8List.sublistView(b, p.at, p.end), allowMalformed: true);
  }

  double float() => _take(4).getFloat32(0, Endian.little);
  double double_() => _take(8).getFloat64(0, Endian.little);
  ByteData _take(int n) {
    if (at + n > end) throw const FormatException('street map');
    at += n;
    return ByteData.sublistView(b, at - n, at);
  }

  void skip(int wire) {
    switch (wire) {
      case 0: number();
      case 1: _take(8);
      case 2: part();
      case 5: _take(4);
      default: throw const FormatException('street map');
    }
  }
}

final _foreign = RegExp(r'[\u0370-\u1CFF\u1F00-\u1FFF\u2E80-\uD7FF\uFB1D-\uFDFF\uFE70-\uFEFF]');
final _own = {'ar': RegExp(r'[\u0600-\u06FF]'), 'el': RegExp(r'[\u0370-\u03FF]')};

/// Whether somebody who reads only Latin letters can read this.
bool inLatin(String s) => !_foreign.hasMatch(s);

/// The name in the wanted language; else in letters that the person can read;
/// else as it is written there.
String nameIn(Map<String, String> n, String want) {
  final local = n['name'] ?? n['name:nonlatin'] ?? n['name:latin'] ?? n['name_int'] ?? '';
  if (want == 'local') return local;
  if (n['name:$want'] case final s?) return s;
  if (_own[want] case final r? when r.hasMatch(local)) return local;
  if (inLatin(local)) return local;
  for (final k in const ['name:en', 'name:latin', 'name_int', 'name:fr', 'name:de', 'name:es', 'name:it']) {
    if (n[k] case final s? when inLatin(s)) return s;
  }
  return toLatin(local);
}

const _letters = {
  'ου': 'ou', 'αυ': 'av', 'ευ': 'ev', 'γγ': 'ng', 'α': 'a', 'β': 'v', 'γ': 'g', 'δ': 'd', 'ε': 'e', 'ζ': 'z', 'η': 'i', 'θ': 'th',
  'ι': 'i', 'κ': 'k', 'λ': 'l', 'μ': 'm', 'ν': 'n', 'ξ': 'x', 'ο': 'o', 'π': 'p', 'ρ': 'r', 'σ': 's', 'ς': 's', 'τ': 't', 'υ': 'y',
  'φ': 'f', 'χ': 'ch', 'ψ': 'ps', 'ω': 'o', 'ά': 'a', 'έ': 'e', 'ή': 'i', 'ί': 'i', 'ό': 'o', 'ύ': 'y', 'ώ': 'o', 'ϊ': 'i', 'ϋ': 'y',
  'ΐ': 'i', 'ΰ': 'y', 'ού': 'ou', 'αύ': 'av', 'εύ': 'ev', 'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'yo', 'ж': 'zh',
  'з': 'z', 'и': 'i', 'й': 'y', 'к': 'k', 'л': 'l', 'м': 'm', 'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u',
  'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'shch', 'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
  'і': 'i', 'ї': 'yi', 'є': 'ye', 'ґ': 'g', 'ђ': 'dj', 'ј': 'j', 'љ': 'lj', 'њ': 'nj', 'ћ': 'c', 'џ': 'dz', 'ѓ': 'g', 'ќ': 'k', 'ѕ': 'dz', 'ў': 'u' //
};

/// Greek and Cyrillic letters in Latin ones. Other scripts, such as Arabic,
/// leave out vowels: guessing them would only mislead, so they stay.
String toLatin(String s) {
  final b = StringBuffer();
  for (var i = 0; i < s.length;) {
    var n = 2, t = i + 2 <= s.length ? _letters[s.substring(i, i + 2).toLowerCase()] : null;
    if (t == null) {
      n = 1;
      t = _letters[s[i].toLowerCase()];
    }
    if (t == null) {
      b.write(s[i]);
    } else if (t.isNotEmpty) {
      final big = s[i] != s[i].toLowerCase();
      final next = i + n < s.length ? s[i + n] : '';
      final loud = big && next.isNotEmpty && next != next.toLowerCase();
      b.write(loud ? t.toUpperCase() : big ? t[0].toUpperCase() + t.substring(1) : t);
    }
    i += n;
  }
  return b.toString();
}
