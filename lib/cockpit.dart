// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

/// What the pilot holds: a small stick at the side, a wheel on a column, the
/// curved horn of the Embraers, or the little bar of a small plane.
enum Grip { stick, wheel, horn, bar,

  /// The stick between the knees of a helicopter pilot, with the lever at the side.
  knee }

/// The glass in front: three windows on each side, two large ones, or one
/// piece from door to door.
enum Panes { six, four, one,

  /// A helicopter: glass in front, in the doors, in the roof and at the feet.
  bubble }

/// How the instruments stand.
enum Board {
  /// Six square screens: A320, A330, A340.
  airbus,

  /// Eight upright screens: A380.
  eight,

  /// Very wide screens: A350.
  giant,

  /// Six square screens, the last one low: 737NG, 777, 747-400.
  boeing,

  /// Four large screens in a row, with one below them or without it.
  broad,
  four,

  /// Five or six upright screens in a row.
  five,
  row,

  /// Small screens between round dials: 757, 767, A310.
  mixed,

  /// Mostly round dials: the first 737s, MD-80, early ATR and Dash 8.
  dials,

  /// The six round dials of a small plane.
  small,

  /// The narrow board of a helicopter, so that the ground stays in sight.
  heli,
}

/// The cockpit of a kind of plane.
class Cockpit {
  final Grip grip;
  final Panes panes;
  final Board board;

  /// Levers for the engines; for propellers two more stand beside them.
  final int levers;
  final bool props;

  /// The colours of the walls and of the board.
  final int wall, panel;

  /// Numbers over the board: amber or white.
  final bool amber;

  /// Dark all around the glass; small windows above the large ones.
  final bool mask, brows;
  const Cockpit(this.grip, this.panes, this.board, this.wall, this.panel,
      {this.levers = 2, this.props = false, this.amber = false, this.mask = false, this.brows = false});
}

const _blue = 0xFF8698A6, _blueBoard = 0xFF566A7A, _brown = 0xFF93866F, _brownBoard = 0xFF75684F, _grey = 0xFF848B90, _greyBoard = 0xFF555C62, _dark = 0xFF6A7076, _darkBoard = 0xFF3A4046;

const _a320 = Cockpit(Grip.stick, Panes.six, Board.airbus, _blue, _blueBoard, amber: true);
const _a340 = Cockpit(Grip.stick, Panes.six, Board.airbus, _blue, _blueBoard, amber: true, levers: 4);
const _a350 = Cockpit(Grip.stick, Panes.six, Board.giant, _blue, 0xFF46545F, amber: true, mask: true);
const _a380 = Cockpit(Grip.stick, Panes.six, Board.eight, _blue, _blueBoard, amber: true, levers: 4);
const _a310 = Cockpit(Grip.wheel, Panes.six, Board.mixed, _blue, _blueBoard, amber: true);
const _a300 = Cockpit(Grip.wheel, Panes.six, Board.dials, _blue, _blueBoard, amber: true);
const _a220 = Cockpit(Grip.stick, Panes.four, Board.broad, _grey, _darkBoard);
const _first = Cockpit(Grip.wheel, Panes.six, Board.dials, _brown, _greyBoard, brows: true);
const _b737 = Cockpit(Grip.wheel, Panes.six, Board.boeing, _grey, _greyBoard);
const _max = Cockpit(Grip.wheel, Panes.six, Board.four, _grey, _greyBoard);
const _b757 = Cockpit(Grip.wheel, Panes.six, Board.mixed, _brown, _brownBoard);
const _b777 = Cockpit(Grip.wheel, Panes.six, Board.boeing, _brown, _brownBoard);
const _b747 = Cockpit(Grip.wheel, Panes.six, Board.boeing, _brown, _brownBoard, levers: 4);
const _b787 = Cockpit(Grip.wheel, Panes.four, Board.broad, _dark, _darkBoard);
const _ejet = Cockpit(Grip.horn, Panes.four, Board.five, _grey, _greyBoard);
const _e2 = Cockpit(Grip.horn, Panes.four, Board.four, _grey, _greyBoard);
const _e145 = Cockpit(Grip.horn, Panes.four, Board.five, _grey, _darkBoard);
const _crj = Cockpit(Grip.wheel, Panes.four, Board.row, _grey, _darkBoard);
const _b717 = Cockpit(Grip.wheel, Panes.six, Board.row, _grey, _greyBoard);
const _md80 = Cockpit(Grip.wheel, Panes.six, Board.dials, _grey, _greyBoard, brows: true);
const _fokker = Cockpit(Grip.wheel, Panes.six, Board.row, _brown, _brownBoard);
const _jet = Cockpit(Grip.wheel, Panes.six, Board.four, _grey, _darkBoard);
const _falcon = Cockpit(Grip.stick, Panes.six, Board.four, _grey, _darkBoard);
const _atr = Cockpit(Grip.wheel, Panes.six, Board.dials, _grey, _greyBoard, props: true);
const _atr6 = Cockpit(Grip.wheel, Panes.six, Board.five, _grey, _greyBoard, props: true);
const _heli = Cockpit(Grip.knee, Panes.bubble, Board.heli, 0xFF4A5157, 0xFF2E3439);
const _small = Cockpit(Grip.bar, Panes.one, Board.small, _grey, _darkBoard, levers: 1);

/// The cockpits, by the codes that the planes send.
const cockpits = <String, Cockpit>{
  'A318': _a320, 'A319': _a320, 'A320': _a320, 'A321': _a320, 'A19N': _a320, 'A20N': _a320, 'A21N': _a320, 'A332': _a320, 'A333': _a320, 'A338': _a320, 'A339': _a320, //
  'A342': _a340, 'A343': _a340, 'A345': _a340, 'A346': _a340, 'A359': _a350, 'A35K': _a350, 'A388': _a380, 'A306': _a310, 'A310': _a310, 'A30B': _a300, 'BCS1': _a220, 'BCS3': _a220,
  'B731': _first, 'B732': _first, 'B733': _first, 'B734': _first, 'B735': _first, 'B736': _b737, 'B737': _b737, 'B738': _b737, 'B739': _b737,
  'B37M': _max, 'B38M': _max, 'B39M': _max, 'B3XM': _max, 'B752': _b757, 'B753': _b757, 'B762': _b757, 'B763': _b757, 'B764': _b777,
  'B772': _b777, 'B773': _b777, 'B77L': _b777, 'B77W': _b777, 'B788': _b787, 'B789': _b787, 'B78X': _b787, 'B744': _b747, 'B748': _b747,
  'E170': _ejet, 'E75L': _ejet, 'E75S': _ejet, 'E190': _ejet, 'E195': _ejet, 'E290': _e2, 'E295': _e2, 'E135': _e145, 'E145': _e145,
  'CRJ1': _crj, 'CRJ2': _crj, 'CRJ7': _crj, 'CRJ9': _crj, 'CRJX': _crj, 'MD81': _md80, 'MD82': _md80, 'MD83': _md80, 'MD88': _md80, 'B712': _b717, 'F70': _fokker, 'F100': _fokker,
  'GLF4': _b717, 'GLF5': _b717, 'GLF6': _jet, 'GLEX': _jet, 'CL60': _crj, 'CL35': _jet, 'F2TH': _jet, 'FA7X': _falcon, 'C68A': _jet,
  'AT43': _atr, 'AT45': _atr, 'AT72': _atr, 'AT75': _atr, 'AT46': _atr6, 'AT76': _atr6, 'DH8A': _atr, 'DH8B': _atr, 'DH8C': _atr, 'DH8D': _atr6, 'C172': _small, 'C152': _small, 'C182': _small,
};

/// Nothing chosen looks like an A320, as its wing does; an unknown kind of
/// plane gets a plain cockpit.
///
/// [desc] is the short description of the type: H2T is a helicopter with two
/// turbines, L1P a land plane with one piston engine.
Cockpit cockpitOf(String? type, {String desc = '', bool heli = false}) => heli || desc.startsWith('H') || desc.startsWith('G')
    ? _heli
    : type == null || type.isEmpty
        ? _a320
        : cockpits[type] ?? (desc.endsWith('1P') || desc.endsWith('2P') || desc.endsWith('1E') ? _small : desc.endsWith('T') ? _atr6 : _jet);
