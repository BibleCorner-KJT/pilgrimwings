// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

/// Seat plans, drawn from a few words each. From front to back:
///   J, P or Y  rows  letters   a class, with a space for each aisle
///              x14 or x~14     an exit beside this row; ~ is roughly there
///              !1:A K          a row that has only these seats
///              n30             seats in the class, where a few are missing
///   D, T2, G                   doors, toilets and a kitchen at one place
///   W 9-16                     rows beside the wing
class SeatPlan {
  /// The airline's three letters, or empty for the usual plan of a type.
  final String airline;
  final List<String> types;
  final String name, spec;
  const SeatPlan(this.airline, this.types, this.name, this.spec);

  bool get own => airline.isNotEmpty;
  bool get roughExits => own && spec.contains('x~');

  /// Seats are missing in rows that nobody lists.
  bool get gaps => sections.any((s) => s.seats != s.drawn);
  String get id => '$airline ${types.first}';

  List<PlanPart> get parts => [
        for (final p in spec.split(';'))
          if (!p.trim().startsWith('W')) PlanPart.read(p.trim())
      ];
  Iterable<PlanPart> get sections => parts.where((p) => p.isSeats);

  (int, int) get wing {
    final m = RegExp(r'W (\d+)-(\d+)').firstMatch(spec)!;
    return (int.parse(m[1]!), int.parse(m[2]!));
  }

  /// The part and the row of a seat such as 14A, if the plan has it.
  (PlanPart, int, String)? find(String seat) {
    final m = RegExp(r'^0*(\d{1,2})([A-Z])$').firstMatch(seat.toUpperCase().trim());
    if (m == null) return null;
    final row = int.parse(m[1]!);
    for (final p in sections) {
      if (row >= p.from && row <= p.to && p.has(row, m[2]!)) return (p, row, m[2]!);
    }
    return null;
  }
}

enum SeatKind { window, middle, aisle }

class PlanPart {
  /// J business, P premium economy, Y economy; empty for doors and toilets.
  final String cls, letters;
  final int from, to, toilets, count;
  final bool door, galley;
  final Set<int> exits;
  final Map<int, String> only;
  const PlanPart(this.cls, this.letters, this.from, this.to,
      {this.toilets = 0, this.count = 0, this.door = false, this.galley = false, this.exits = const {}, this.only = const {}});

  bool get isSeats => cls.isNotEmpty;

  static PlanPart read(String s) {
    final m = RegExp(r'^([JPY]) (\d+)-(\d+) ([A-Z ]+?)(?= x| !| n|$)').firstMatch(s);
    if (m == null) {
      final w = s.split(' ');
      final t = w.where((e) => e.startsWith('T'));
      return PlanPart('', '', 0, 0,
          toilets: t.isEmpty ? 0 : int.parse(t.first.substring(1)), door: w.contains('D'), galley: w.contains('G'));
    }
    return PlanPart(m[1]!, m[4]!, int.parse(m[2]!), int.parse(m[3]!),
        count: int.parse(RegExp(r' n(\d+)').firstMatch(s)?[1] ?? '0'),
        exits: {
          for (final e in RegExp(r' x~?([\d,]+)').allMatches(s))
            for (final r in e[1]!.split(',')) int.parse(r)
        },
        only: {
          for (final e in RegExp(r'!(\d+)(?:-(\d+))?:([A-Z ]+?)(?= x| !| n|$)').allMatches(s))
            for (var r = int.parse(e[1]!); r <= int.parse(e[2] ?? e[1]!); r++) r: e[3]!
        });
  }

  bool has(int row, String letter) => letter != ' ' && (only[row] ?? letters).contains(letter);
  int get drawn {
    var n = 0;
    for (var r = from; r <= to; r++) {
      n += (only[r] ?? letters).replaceAll(' ', '').length;
    }
    return n;
  }

  int get seats => count > 0 ? count : drawn;

  SeatKind? kind(String letter) {
    final blocks = letters.split(' ');
    for (final (i, b) in blocks.indexed) {
      final at = b.indexOf(letter);
      if (at < 0 || letter.length != 1) continue;
      if (i == 0 && at == 0 || i == blocks.length - 1 && at == b.length - 1) return SeatKind.window;
      // Next to an aisle: the end of a block that is not at the wall.
      if (at == 0 && i > 0 || at == b.length - 1 && i < blocks.length - 1) return SeatKind.aisle;
      return SeatKind.middle;
    }
    return null;
  }

  bool leftSide(String letter) => letters.indexOf(letter) < letters.length / 2;
}

const seatPlans = [
  // Classes, rows and letters checked against published plans, December 2026.
  SeatPlan('MEA', ['A320'], 'Airbus A320',
      'D T1 G; J 1-6 AC DF; Y 7-23 ABC DEF x10; D T2 G; W 8-14'),
  SeatPlan('MEA', ['A21N'], 'Airbus A321neo',
      'D T1 G; J 1-7 AB DE; Y 8-29 ABC DEF x14; T1; D T2 G; W 12-19'),
  SeatPlan('MEA', ['A332'], 'Airbus A330-200',
      'D T1 G; J 1-8 AC DG HK !1:A K; D T2 G; Y 9-19 AB DEFG JK; T2; Y 20-33 AB DEFG JK x20; T2; D G; W 11-21'),
  SeatPlan('ACA', ['BCS3'], 'Airbus A220-300',
      'D T1 G; J 1-3 AC DF; Y 12-36 AC DEF x18; D T2 G; W 16-23'),
  SeatPlan('ACA', ['A320'], 'Airbus A320',
      'D T1 G; J 1-3 AC DF; Y 12-37 ABC DEF x~20,21; D T2 G; W 18-25'),
  SeatPlan('ACA', ['A321'], 'Airbus A321',
      'D T1 G; J 1-4 AC DF; Y 12-42 ABC DEF x~18,31 n180; D T2 G; W 20-28'),
  SeatPlan('ACA', ['A21N'], 'Airbus A321XLR',
      'D T1 G; J 1-7 A F; Y 12-39 ABC DEF x~20; D T2 G; W 17-25'),
  SeatPlan('ACA', ['B38M'], 'Boeing 737 MAX 8',
      'D T1 G; J 1-4 AC DF; Y 12-37 ABC DEF x~20,21 n153; T2; D G; W 18-25'),
  SeatPlan('ACA', ['A333'], 'Airbus A330-300',
      'D T1 G; J 1-8 A DG K; D G; P 12-15 AC DEG HK !12:DEG; T2; Y 18-32 AC DEFG HK !32:AC HK; T2; '
          'Y 33-48 AC DEFG HK x33 !46-48:AC DEG HK; T2; D G; W 18-29'),
  SeatPlan('ACA', ['B789'], 'Boeing 787-9',
      'D T1 G; J 1-8 A DG K !1:A K; D T2 G; P 12-14 AC DEG HK; Y 18-30 ABC DEG HJK; T2; '
          'Y 31-46 ABC DEG HJK x31 !31:ABC HJK n130; T2; D G; W 18-30'),
  SeatPlan('ACA', ['B77W'], 'Boeing 777-300ER',
      'D T1 G; J 1-8 A DG K !7:A K !8:DG; D T2 G; J 9-11 A DG K; P 12-14 AC DEFG HK; Y 18-23 ABC DEFG HJK; T2; '
          'Y 30-45 ABC DEFG HJK x31 !30:DEFG !44-45:HJK; T3; '
          'Y 50-64 ABC DEFG HJK x51 !50:DEFG !61-64:AC DEFG HK; T2; D G; W 23-40'),
  // How each type is usually built. Airlines differ.
  SeatPlan('', ['A318', 'A319', 'A19N'], 'Airbus A319',
      'D T1 G; J 1-3 AC DF; Y 4-24 ABC DEF x10; D T2 G; W 8-14'),
  SeatPlan('', ['A320', 'A20N'], 'Airbus A320',
      'D T1 G; J 1-4 AC DF; Y 5-28 ABC DEF x11,12; D T2 G; W 9-16'),
  SeatPlan('', ['A321', 'A21N'], 'Airbus A321',
      'D T1 G; J 1-5 AC DF; Y 6-36 ABC DEF x13,25; T1; D T2 G; W 14-22'),
  SeatPlan('', ['B737', 'B73', 'B37M', 'B38M', 'B39M', 'B3XM'], 'Boeing 737',
      'D T1 G; J 1-4 AC DF; Y 5-31 ABC DEF x15,16; T2; D G; W 12-20'),
  SeatPlan('', ['B752', 'B75'], 'Boeing 757',
      'D T1 G; J 1-5 AC DF; D T1; Y 6-36 ABC DEF x18,19; T2; D G; W 14-23'),
  SeatPlan('', ['BCS3', 'BCS'], 'Airbus A220',
      'D T1 G; J 1-3 AC DF; Y 4-28 AC DEF x12; D T2 G; W 9-16'),
  SeatPlan('', ['E170', 'E17', 'E75'], 'Embraer E170, E175',
      'D T1 G; J 1-3 A DF; Y 4-20 AC DF; T1; D G; W 8-14'),
  SeatPlan('', ['E190', 'E19', 'E29'], 'Embraer E190, E195',
      'D T1 G; J 1-3 A DF; Y 4-28 AC DF x13; T1; D G; W 10-17'),
  SeatPlan('', ['CRJ9', 'CRJ'], 'Bombardier CRJ',
      'D G; J 1-3 A DF; Y 4-21 AC DF x13; T1; W 12-18'),
  SeatPlan('', ['AT76', 'AT4', 'AT7'], 'ATR 42, 72', 'D; Y 1-18 AC DF; D T1 G; W 6-11'),
  SeatPlan('', ['DH8D', 'DH8'], 'Dash 8', 'D T1; Y 1-19 AC DF; D G; W 7-12'),
  SeatPlan('', ['A332', 'A33', 'A34'], 'Airbus A330, A340',
      'D T1 G; J 1-8 A DG K; D T2 G; Y 11-24 AC DEFG HK; T2; Y 25-42 AC DEFG HK x25; T2; D G; W 14-26'),
  SeatPlan('', ['A359', 'A35'], 'Airbus A350',
      'D T1 G; J 1-9 A DG K; D T2 G; P 11-13 AC DEFG HK; Y 16-30 ABC DEF GHK; D T2; Y 31-46 ABC DEF GHK x31; T3; D G; W 16-29'),
  SeatPlan('', ['A388', 'A38'], 'Airbus A380, main deck',
      'D G; Y 41-52 ABC DEFG HJK; D T4; Y 53-67 ABC DEFG HJK x53; D T4; Y 68-81 ABC DEFG HJK x68; D T4; Y 82-88 ABC DEFG HJK x82; D G; W 53-67'),
  SeatPlan('', ['B763', 'B76'], 'Boeing 767',
      'D T1 G; J 1-6 A DF J; D T2; Y 10-22 AB DEF HJ; T2; Y 23-39 AB DEF HJ x23; T2; D G; W 14-24'),
  SeatPlan('', ['B77W', 'B77'], 'Boeing 777',
      'D T1 G; J 1-10 A DG K; D T2 G; P 20-22 AC DEFG HK; Y 25-38 ABC DEFG HJK; D T4; Y 39-54 ABC DEFG HJK x39; T3; D G; W 24-38'),
  SeatPlan('', ['B789', 'B78'], 'Boeing 787',
      'D T1 G; J 1-8 A DG K; D T2 G; P 10-12 AC DEF HK; Y 15-28 ABC DEF GHK; D T3; Y 29-43 ABC DEF GHK x29; T3; D G; W 15-27'),
  SeatPlan('', ['B744', 'B74'], 'Boeing 747, main deck',
      'J 1-5 A K; D T2 G; J 6-10 AC DG HK; D T2; Y 20-34 ABC DEFG HJK x20; D T4; Y 35-48 ABC DEFG HJK x35; D T4; Y 49-62 ABC DEFG HJK x49; D G; W 20-36'),
];

/// The plan for an aircraft type code such as A21N, of this airline if it is
/// known, otherwise the usual one.
SeatPlan? planFor(String type, [String callsign = '']) {
  if (type.length < 3) return null;
  final line = callsign.length > 3 ? callsign.substring(0, 3) : callsign;
  for (final p in seatPlans) {
    if (p.own && p.airline == line && p.types.contains(type)) return p;
  }
  for (final p in seatPlans) {
    if (!p.own && p.types.any(type.startsWith)) return p;
  }
  return null;
}
