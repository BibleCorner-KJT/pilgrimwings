// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

/// The Mediterranean of the sailing game. One unit is a hundredth of a degree
/// of latitude, a little more than a kilometre; x runs east, y south.
class Sea {
  final double x0, y1;
  final int w, h, res;
  final Uint8List _land;
  final List<List<Offset>> coasts;
  final List<Leg> legs;
  final List<(Offset, int)> deco;
  Sea(this.x0, this.y1, this.w, this.h, this.res, this._land, this.coasts, this.legs, this.deco);

  /// A city stands on the map with what it was known for in the days of Paul.
  static const cities = <String, (double, double)>{
    'Salamis': (33.9, 35.18), 'Attalia': (30.7, 36.89), 'Seleucia': (35.93, 36.12), 'Neapolis': (24.41, 40.94), 'Athens': (23.73, 37.97),
    'Ephesus': (27.34, 37.95), 'Caesarea': (34.89, 32.5), 'Troas': (26.16, 39.75), 'Miletus': (27.28, 37.53), 'Patara': (29.32, 36.27),
    'Tyre': (35.2, 33.27), 'Sidon': (35.37, 33.56), 'Myra': (29.99, 36.25), 'Fair Havens': (24.8, 34.94), 'Malta': (14.4, 35.94),
    'Syracuse': (15.28, 37.08), 'Rhegium': (15.65, 38.11), 'Puteoli': (14.12, 40.83), 'Rhodes': (28.2, 36.4), 'Alexandria': (29.9, 31.19),
    'Jerusalem': (35.23, 31.78), 'Rome': (12.49, 41.89), 'Corinth': (22.88, 37.91), 'Philippi': (24.29, 41.01), 'Antioch': (36.16, 36.2), 'Paphos': (32.42, 34.77),
  };
  late final List<(String, Offset)> sights = [
    for (final MapEntry(key: k, value: (lon, lat)) in cities.entries) (k, Offset((lon - x0) * 100 * squeeze, (y1 - lat) * 100))
  ];

  static const squeeze = 0.8039;
  static Sea? now;
  static Future<Sea>? _all;
  static Future<Sea> load() => _all ??= _load();

  static Future<Sea> _load() async {
    final a = await rootBundle.load('assets/play/sea.bin');
    final b = Uint8List.fromList(gzip.decode(a.buffer.asUint8List(a.offsetInBytes, a.lengthInBytes)));
    final n = ByteData.sublistView(b).getUint32(0, Endian.little);
    final j = jsonDecode(utf8.decode(Uint8List.sublistView(b, 4 + n))) as Map;
    final box = [for (final v in j['box'] as List) (v as num).toDouble()], g = [for (final v in j['grid'] as List) v as int];
    Offset at(num lon, num lat) => Offset((lon - box[0]) * 100 * squeeze, (box[3] - lat) * 100);
    Offset pair(dynamic p) => at((p as List)[0] as num, p[1] as num);
    return now = Sea(box[0], box[3], g[0], g[1], g[2], Uint8List.sublistView(b, 4, 4 + n), [
      for (final r in j['land'] as List)
        [for (var i = 0; i < (r as List).length; i += 2) at((r[i] as num) / 100, (r[i + 1] as num) / 100)]
    ], [
      for (final (i, l) in (j['legs'] as List).indexed)
        Leg(i, l['v'] as int, '${l['from']}', '${l['to']}', pair(l['a']), pair(l['b']), (l['len'] as num) * 100.0,
            [for (final p in l['way'] as List) pair(p)], [for (final p in l['food'] as List) pair(p)])
    ], [for (final d in j['deco'] as List) (at(d[0] as num, d[1] as num), d[2] as int)]);
  }

  Rect get box => Rect.fromLTWH(0, 0, w / res * 100 * squeeze, h / res * 100);

  bool isLand(Offset p) {
    final c = (p.dx / squeeze / 100 * res).floor(), r = (p.dy / 100 * res).floor();
    if (c < 0 || r < 0 || c >= w || r >= h) return true;
    final i = r * w + c;
    return _land[i >> 3] >> (i & 7) & 1 == 1;
  }
}

/// From one harbour to the next.
class Leg {
  final int number, voyage;
  final String from, to;
  final Offset a, b;
  final double length;
  final List<Offset> way, food;
  const Leg(this.number, this.voyage, this.from, this.to, this.a, this.b, this.length, this.way, this.food);

  /// The great storm of Acts 27.
  bool get storm => from == 'Fair Havens';
  double get speed => length / (length * .05).clamp(15.5, 41);

  /// How much of the sea is seen across the short side of the screen.
  double get view => (length * .85).clamp(190, 400);

  /// Where the wind blows to on this way, as an angle on the map: mostly from
  /// the north-west in summer; from the north-east in the storm; from the
  /// south behind Rhegium, as it is written.
  double get wind => storm ? 2.75 : from == 'Rhegium' ? -1.7 : const [.7, .9, .5, 1.1, .8][number % 5];

  /// What happened there, and where it is written.
  (String, String) get story => _stories[number];

  static const _stories = [
    ('Paul and Barnabas speak in the synagogues, and John Mark helps them.', 'Acts 13:5'),
    ('Behind you, on Cyprus, the governor Sergius Paulus believed. Near here John Mark leaves and goes home to Jerusalem.', 'Acts 13:6-13'),
    ('Home again. In Antioch they tell how God opened the door of faith to the nations.', 'Acts 14:26-28'),
    ('In a vision a man of Macedonia called for help. At Philippi, close by, Lydia believes and is baptised with her household.', 'Acts 16:9-15'),
    ('On the Areopagus Paul speaks of the unknown God. Dionysius and Damaris believe.', 'Acts 17:16-34'),
    ('Priscilla and Aquila came along, and they stay here. Paul promises to come back, if God wills.', 'Acts 18:18-21'),
    ('The long way over the open sea is done. Paul greets the church and goes on to Antioch.', 'Acts 18:22'),
    ('Paul speaks until midnight. Young Eutychus falls from a window, and is given back alive.', 'Acts 20:6-12'),
    ('Paul says goodbye to the elders of Ephesus. They kneel down and pray together, and weep.', 'Acts 20:17-38'),
    ('You came past Cos and Rhodes. Here Paul finds a ship that crosses over to Phoenicia.', 'Acts 21:1-2'),
    ('Seven days with the believers. Whole families walk with Paul to the beach, and pray with him there.', 'Acts 21:3-6'),
    ('In the house of Philip, Agabus warns Paul of chains. He is ready even to die for the Lord Jesus.', 'Acts 21:8-14'),
    ('Paul is a prisoner now. Julius the centurion is kind and lets him visit his friends.', 'Acts 27:1-3'),
    ('Julius finds a ship of Alexandria that sails to Italy. Everybody changes over.', 'Acts 27:4-6'),
    ('It is late in the year, and the sea is dangerous. Paul warns them, but they want to sail on.', 'Acts 27:7-12'),
    ('The ship breaks, but all 276 people reach the land alive, as the angel had promised. The islanders light a fire for them.', 'Acts 27:13-28:10'),
    ('After three months on Malta another ship took them along. They stay here for three days.', 'Acts 28:11-12'),
    ('They wait one day for the south wind, and it comes.', 'Acts 28:13'),
    ('The sea is behind you. Brothers welcome Paul, and others come out from Rome to meet him. He thanks God and takes courage.', 'Acts 28:13-16'),
  ];
}

class Cloud {
  final Offset home;
  final double size, phase;
  const Cloud(this.home, this.size, this.phase);
  Offset at(double t) => home + Offset(math.cos(t * .35 + phase) * size * 1.5, math.sin(t * .27 + phase) * size * 1.2);
}

enum Sail { going, arrived, broken }

/// One crossing, step by step. It knows nothing of the screen.
class Voyage {
  final Sea sea;
  final Leg leg;
  late Offset at = leg.a;
  Offset speed = Offset.zero;

  /// Where the player wants to go, or null to rest.
  double? want;
  late double heading = (leg.way[math.min(3, leg.way.length - 1)] - leg.a).direction;
  double time = 0, _safe = 0, boost = 0, shake = 0;
  int hull = 3;
  final Set<int> eaten = {};
  bool cargo = true;
  Sail state = Sail.going;
  late final List<Cloud> clouds;
  late final List<Offset> dolphins;

  Voyage(this.sea, this.leg) {
    final r = math.Random(leg.number + 11), n = leg.way.length;
    Offset near(double k, double far) {
      for (var i = 0; i < 60; i++) {
        final p = leg.way[(n * k).floor().clamp(0, n - 1)] + Offset.fromDirection(r.nextDouble() * 6.283, far * r.nextDouble());
        if (!sea.isLand(p)) return p;
      }
      return leg.way[(n * k).floor().clamp(0, n - 1)];
    }

    clouds = [
      if (leg.number > 0)
        for (var i = 0; i < math.min(leg.storm ? 5 : 3, leg.length ~/ 130); i++)
          Cloud(near(.3 + .5 * i / 3, 45), 15.0 + r.nextInt(10), r.nextDouble() * 6)
    ];
    dolphins = [for (var i = 0; i < (leg.length > 180 ? 2 : 1); i++) near(.4 + .3 * i, 26)];
  }

  /// The wind turns a little all the time.
  double get wind => leg.wind + .45 * math.sin(time * .21 + leg.number) + (leg.storm ? .5 * math.sin(time * .6) : 0);
  bool get inCloud => clouds.any((c) => (c.at(time) - at).distance < c.size);
  bool get flash => leg.storm && (time % 5) < 1.7;
  double get left => (leg.b - at).distance;

  /// From .4 against the wind to 1 with it.
  double pull(double a) => .7 + .3 * math.cos(a - wind);

  void throwCargo() => cargo = false;

  void step(double dt) {
    if (state != Sail.going) return;
    time += dt;
    _safe = math.max(0, _safe - dt);
    boost = math.max(0, boost - dt);
    shake = math.max(0, shake - dt);
    var go = Offset.zero;
    if (want case final w?) {
      // A ship turns; it does not jump.
      final d = math.atan2(math.sin(w - heading), math.cos(w - heading));
      heading += d.clamp(-3.3 * dt, 3.3 * dt);
      final v = leg.speed * pull(heading) * (boost > 0 ? 1.5 : 1) * (leg.storm ? cargo ? .82 : 1.12 : 1);
      go = Offset.fromDirection(heading, v);
    }
    if (inCloud || leg.storm && want != null) {
      go += Offset.fromDirection(wind, leg.speed * (inCloud ? .5 : .18));
    }
    speed += (go - speed) * (1 - math.exp(-4 * dt));
    final to = at + speed * dt;
    if (sea.isLand(to)) {
      // Along the shore, if there is a way along it.
      final slide = [Offset(speed.dx, 0), Offset(0, speed.dy)].where((s) => !sea.isLand(at + s * dt)).toList();
      if (_safe == 0 && speed.distance > leg.speed * .3) {
        hull--;
        _safe = 2.6;
        shake = .5;
        if (hull == 0) state = Sail.broken;
      }
      speed = slide.isEmpty ? speed * -.5 : slide.first * .7;
      final back = at + speed * dt;
      if (!sea.isLand(back)) at = back;
    } else {
      at = to;
    }
    for (final (i, f) in leg.food.indexed) {
      if ((f - at).distance < math.max(9, leg.view * .032)) eaten.add(i);
    }
    for (final d in dolphins) {
      if ((d - at).distance < 11 && boost < 2) boost = 4;
    }
    if (left < 9) state = Sail.arrived;
  }

  int get stars => 1 + (hull == 3 ? 1 : 0) + (eaten.length == 3 ? 1 : 0);
}
