// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// How a wing ends: that is what one recognises a plane by from the window.
enum Tip {
  none,

  /// A small plate that points up and down: older A320, A380.
  fence,

  /// The tall curved tip of the newer A320.
  shark,

  /// The smooth upright tip of the 737 and of regional jets.
  blended,

  /// One blade up and one down: 737 MAX.
  split,

  /// A shorter tip that leans outwards: A330, A340, 747-400.
  canted,

  /// Swept back and flat: 787, 777-300ER, 747-8.
  raked,

  /// The long bow of the A350 and the A330neo.
  bow,
}

/// The wing of a kind of plane, in metres: one side, seen from above.
class WingShape {
  /// From tip to tip; half the width of the cabin; the depth of the wing at
  /// the cabin, at the bend and at the tip; and where the bend is, as a part
  /// of the way outwards.
  final double span, body, root, bend, end, bendAt;

  /// How far the front edge is swept back, and how much the wing bows up in
  /// the air.
  final double sweep, flex;
  final Tip tip;

  /// Distance of the engines from the middle, and how thick they are.
  final List<double> engines;
  final double thick;

  /// A high wing with propellers.
  final bool high;
  const WingShape(this.span, this.body, this.root, this.bend, this.end, this.bendAt, this.sweep, this.flex, this.tip, this.engines, this.thick,
      {this.high = false});

  /// Along the wing: 0 at the cabin, 1 at the tip.
  double out(double s) => body + (span / 2 - body) * s;
  double front(double s) => -(out(s) - body) * math.tan(sweep * math.pi / 180);
  double depth(double s) => s < bendAt ? root + (bend - root) * s / bendAt : bend + (end - bend) * (s - bendAt) / (1 - bendAt);
  double rise(double s) => high ? 0 : (out(s) - body) * .075 + flex * s * s;
}

const _a320 = WingShape(34.1, 1.98, 6.1, 3.8, 1.6, .33, 27, .7, Tip.fence, [5.75], 2.1);
const _neo = WingShape(35.8, 1.98, 6.1, 3.8, 1.6, .33, 27, .8, Tip.shark, [5.75], 2.5);
const _b737 = WingShape(35.8, 1.88, 6.9, 4.4, 1.6, .3, 27.6, .8, Tip.blended, [4.83], 2.0);
const _max = WingShape(35.9, 1.88, 6.9, 4.4, 1.6, .3, 27.6, .8, Tip.split, [4.83], 2.3);
const _classic = WingShape(28.9, 1.88, 6.6, 4.2, 1.6, .33, 28, .4, Tip.none, [4.83], 1.9);
const _b757 = WingShape(41.1, 1.88, 8.2, 5.0, 1.7, .34, 27, .9, Tip.blended, [6.5], 2.5);
const _b767 = WingShape(47.6, 2.5, 9.3, 6.0, 2.3, .33, 34, 1.1, Tip.none, [7.9], 2.9);
const _b764 = WingShape(51.9, 2.5, 9.3, 6.0, 2.0, .32, 34, 1.2, Tip.raked, [7.9], 2.9);
const _b777 = WingShape(60.9, 3.1, 13.0, 8.3, 2.4, .3, 34, 1.6, Tip.none, [9.6], 3.8);
const _b77w = WingShape(64.8, 3.1, 13.0, 8.3, 2.2, .29, 34, 1.7, Tip.raked, [9.6], 3.9);
const _b787 = WingShape(60.1, 2.9, 11.0, 6.7, 1.8, .32, 34, 3.4, Tip.raked, [9.9], 3.5);
const _b744 = WingShape(64.4, 3.25, 14.0, 8.8, 4.0, .36, 41, 1.7, Tip.canted, [11.7, 20.8], 2.7);
const _b748 = WingShape(68.4, 3.25, 14.0, 8.8, 3.2, .35, 41, 2.0, Tip.raked, [11.9, 21.2], 3.1);
const _a330 = WingShape(60.3, 2.8, 10.6, 7.3, 2.5, .3, 32, 1.6, Tip.canted, [9.4], 3.1);
const _a339 = WingShape(64.0, 2.8, 10.6, 7.3, 2.3, .3, 32, 1.9, Tip.bow, [9.4], 3.4);
const _a340 = WingShape(60.3, 2.8, 10.6, 7.3, 2.5, .3, 32, 1.7, Tip.canted, [9.4, 19.2], 2.3);
const _a350 = WingShape(64.7, 3.0, 11.6, 7.4, 2.2, .32, 35, 2.5, Tip.bow, [10.5], 3.7);
const _a380 = WingShape(79.7, 3.57, 17.4, 10.6, 4.0, .33, 35.7, 2.2, Tip.fence, [14.9, 25.7], 3.6);
const _a310 = WingShape(43.9, 2.8, 8.4, 5.6, 2.2, .34, 30, .9, Tip.fence, [8.0], 2.7);
const _a220 = WingShape(35.1, 1.75, 6.0, 3.6, 1.4, .33, 26, .9, Tip.blended, [5.4], 2.2);
const _ejet = WingShape(28.7, 1.5, 5.4, 3.4, 1.4, .33, 26, .6, Tip.blended, [4.7], 1.7);
const _e2 = WingShape(33.7, 1.5, 5.4, 3.4, 1.2, .3, 26, .9, Tip.raked, [4.9], 2.0);
const _crj = WingShape(24.9, 1.35, 5.0, 3.0, 1.2, .3, 28, .4, Tip.blended, [], 0);
const _md80 = WingShape(32.8, 1.67, 6.4, 3.9, 1.3, .33, 26, .5, Tip.none, [], 0);
const _biz = WingShape(28.5, 1.2, 5.4, 3.4, 1.2, .35, 30, .6, Tip.blended, [], 0);
const _atr = WingShape(27.1, 1.43, 2.6, 2.6, 1.6, .4, 2, .0, Tip.none, [4.05], 1.1, high: true);
const _dash = WingShape(28.4, 1.35, 3.0, 2.9, 1.5, .4, 2, .0, Tip.none, [4.4], 1.3, high: true);
const _small = WingShape(11.0, .55, 1.6, 1.6, 1.1, .5, 0, .0, Tip.none, [], 0, high: true);

const _low = WingShape(10.8, .6, 1.6, 1.5, 1.1, .5, 0, .0, Tip.none, [], 0);
const _twin = WingShape(16.6, .7, 2.4, 2.0, 1.1, .45, 3, .0, Tip.none, [2.6], .9);

/// The planes whose wings are built, by the codes that they send.
const wingsByType = <String, WingShape>{
  'A318': _a320, 'A319': _a320, 'A320': _a320, 'A321': _a320, 'A19N': _neo, 'A20N': _neo, 'A21N': _neo, //
  'B731': _classic, 'B732': _classic, 'B733': _classic, 'B734': _classic, 'B735': _classic, 'B736': _b737, 'B737': _b737, 'B738': _b737, 'B739': _b737,
  'B37M': _max, 'B38M': _max, 'B39M': _max, 'B3XM': _max, 'B752': _b757, 'B753': _b757, 'B762': _b767, 'B763': _b767, 'B764': _b764,
  'B772': _b777, 'B773': _b777, 'B77L': _b77w, 'B77W': _b77w, 'B788': _b787, 'B789': _b787, 'B78X': _b787, 'B744': _b744, 'B748': _b748,
  'A332': _a330, 'A333': _a330, 'A338': _a339, 'A339': _a339, 'A342': _a340, 'A343': _a340, 'A345': _a340, 'A346': _a340, 'A359': _a350, 'A35K': _a350,
  'A388': _a380, 'A306': _a310, 'A30B': _a310, 'A310': _a310, 'BCS1': _a220, 'BCS3': _a220,
  'E170': _ejet, 'E75L': _ejet, 'E75S': _ejet, 'E190': _ejet, 'E195': _ejet, 'E290': _e2, 'E295': _e2,
  'CRJ1': _crj, 'CRJ2': _crj, 'CRJ7': _crj, 'CRJ9': _crj, 'CRJX': _crj, 'E135': _crj, 'E145': _crj, 'MD81': _md80, 'MD82': _md80, 'MD83': _md80, 'MD88': _md80, 'B712': _md80, 'F70': _md80, 'F100': _md80,
  'GLF4': _biz, 'GLF5': _biz, 'GLF6': _biz, 'GLEX': _biz, 'CL60': _biz, 'CL35': _biz, 'F2TH': _biz, 'FA7X': _biz, 'C68A': _biz,
  'AT43': _atr, 'AT45': _atr, 'AT46': _atr, 'AT72': _atr, 'AT75': _atr, 'AT76': _atr, 'DH8A': _dash, 'DH8B': _dash, 'DH8C': _dash, 'DH8D': _dash, 'C172': _small, 'C152': _small, 'C182': _small,
};

/// What one can choose when nobody tells the plane.
const wingChoice = [
  'EC35', 'C172', 'A320', 'A20N', 'A21N', 'BCS3', 'A333', 'A339', 'A359', 'A388', 'B738', 'B38M', 'B752', 'B763', 'B77W', 'B789', 'B744', 'E190', 'E295', 'CRJ9', 'AT76', 'DH8D',
];

/// Small planes with the wing under the cabin; most others carry it above.
const _lowTypes = {'P28A', 'P28B', 'P28R', 'P28T', 'PA24', 'PA32', 'P32R', 'PA38', 'PA46', 'P46T', 'SR20', 'SR22', 'S22T', 'DA40', 'DV20', 'DA20', 'BE33', 'BE35', 'BE36', 'M20P', 'M20T', 'TB20', 'TB10', 'DR40', 'AA5', 'RV7', 'RV8', 'RV10', 'G115', 'TBM7', 'TBM8', 'TBM9', 'PC12', 'PC21', 'PC7', 'PC9', 'COL4', 'SF50'};

/// The wing by its type or, for one that is not built, by its description.
WingShape wingOf(String? type, {String desc = ''}) =>
    wingsByType[type] ??
    (_lowTypes.contains(type)
        ? _low
        : desc.endsWith('1P') || desc.endsWith('1T') || desc.endsWith('1E')
            ? _small
            : desc.endsWith('2P') || desc.endsWith('2T') ? _twin : _neo);

/// Helicopters that stand on wheels; the others have skids.
const wheeled = {'A109', 'A119', 'A129', 'A139', 'A149', 'A169', 'A189', 'AC33', 'ALH', 'ALO3', 'AS32', 'AS3B', 'AS65', 'B222', 'B230', 'B525', 'EC25', 'EC55', 'EC75', 'EH10', 'FREL', 'H160', 'H2', 'H21', 'H46', 'H47', 'H53', 'H53S', 'H60', 'H64', 'KA25', 'KA26', 'KA27', 'KA50', 'KA52', 'KA62', 'K126', 'K226', 'KMAX', 'LCH', 'MI10', 'MI14', 'MI2', 'MI24', 'MI26', 'MI28', 'MI38', 'MI4', 'MI6', 'MI8', 'NH90', 'PUMA', 'RVAL', 'S51', 'S55P', 'S55T', 'S58P', 'S58T', 'S61', 'S61R', 'S62', 'S64', 'S65C', 'S76', 'S92', 'S97', 'SB1', 'SURN', 'TIGR', 'W3', 'WASP', 'WESX', 'WG30', 'WZ10'};

/// The turning blades of a helicopter: how far they reach, in metres, and how
/// many there are.
(double, int) rotorOf(String? type) => switch (type) {
      'R22' || 'R44' || 'R66' || 'B06' || 'B47G' || 'B505' || 'UH1' || 'B212' => (5.1, 2),
      'AS50' || 'EC30' || 'EC20' || 'GAZL' || 'G2CA' => (5.3, 3),
      'H60' || 'S76' || 'B412' || 'B429' || 'H64' => (7.4, 4),
      'A139' || 'A189' || 'EC55' || 'EC75' || 'AS32' || 'AS3B' || 'EC25' || 'NH90' || 'S92' || 'EH10' || 'MI8' => (7.8, 5),
      _ => (5.2, 4),
    };
