// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/painting.dart';

/// Main and second livery colour of the larger airlines, by ICAO code.
/// Plain colours only; no logos.
const _c = <String, (int, int)>{
  'AAL': (0xB61F2D, 0x0D73B8), 'AAR': (0xC8102E, 0x6D6E71), 'ACA': (0xD22630, 0x1A1A1A),
  'ROU': (0xB5121B, 0x5A2D35), 'JZA': (0xD22630, 0x1A1A1A), 'AEA': (0x1C4B9C, 0x5BB4E5),
  'AEE': (0x1E4C9A, 0x6BA9DC), 'OAL': (0x0F3D91, 0xF2B51D), 'AFL': (0x02458D, 0xE4002B),
  'AFR': (0x002157, 0xE30613), 'AIC': (0xB3132B, 0xD6A54A), 'AMX': (0x0B2343, 0xE2231A),
  'ANA': (0x13448F, 0x00A3E0), 'ANZ': (0x101820, 0x00B5AD), 'ASA': (0x01426A, 0x64CCC9),
  'AUA': (0xD81E05, 0xFFFFFF), 'AVA': (0xE4002B, 0xFFFFFF), 'AZU': (0x003DA5, 0x00A3E0),
  'BAW': (0x1D3F8F, 0xCF1020), 'CFE': (0x1D3F8F, 0xCF1020), 'BEL': (0x0A1E5E, 0xE2001A),
  'BTI': (0xB9D51E, 0xFFFFFF), 'CAL': (0x7C6FB0, 0xC8558F), 'CCA': (0xCE0E2D, 0xFFFFFF),
  'CES': (0x1A2B6B, 0xE0202B), 'CFG': (0xF6B221, 0xFFFFFF), 'CPA': (0x006564, 0xB4D6D3),
  'CSN': (0x008BCB, 0xE4002B), 'CTN': (0xD2142C, 0x14387F), 'DAL': (0x9B1631, 0x0B2A5B),
  'DHK': (0xFFCC00, 0xD40511), 'BCS': (0xFFCC00, 0xD40511), 'DLH': (0x0B1F5C, 0xF9B000),
  'CLH': (0x0B1F5C, 0xF9B000), 'GEC': (0x0B1F5C, 0xF9B000), 'DLA': (0x0B1F5C, 0xF9B000),
  'EIN': (0x00857D, 0x8DC63F), 'ELY': (0x0B3B8F, 0x7FB6E6), 'ETD': (0xBD8B13, 0x6D5A3A),
  'ETH': (0x078A3C, 0xF9D616), 'EVA': (0x007A53, 0xF58220), 'EWG': (0xA4124A, 0x00A6CE),
  'EXS': (0xE4002B, 0xC4C6C8), 'EZY': (0xFF6600, 0xFFFFFF), 'EJU': (0xFF6600, 0xFFFFFF),
  'EZS': (0xFF6600, 0xFFFFFF), 'FDX': (0x4D148C, 0xFF6600), 'FFT': (0x00754A, 0xFFFFFF),
  'FIN': (0x0B1560, 0xFFFFFF), 'FLE': (0x8DC63F, 0x231F20), 'GFA': (0xB99654, 0x7A1F2B),
  'GIA': (0x00838F, 0x0A3D62), 'GLO': (0xFF7020, 0xFFFFFF), 'GTI': (0x17365D, 0xF2A900),
  'HAL': (0x413691, 0xCE0C88), 'HVN': (0x005F83, 0xDAA00D), 'IBE': (0xD7192D, 0xFFB612),
  'IBS': (0xD7192D, 0xFFB612), 'ANE': (0xD7192D, 0xFFB612), 'ICE': (0x001B71, 0xFFB81C),
  'IGO': (0x001B94, 0x6CA5D9), 'ITY': (0x0B5FA5, 0xC9A45C), 'JAL': (0xCC0000, 0xFFFFFF),
  'JBU': (0x003876, 0x5BB5E8), 'JST': (0xFF5115, 0xC4C6C8), 'KAL': (0x5BB3DB, 0x0A2F6B),
  'KLM': (0x00A1DE, 0xFFFFFF), 'KLC': (0x00A1DE, 0xFFFFFF), 'KQA': (0xD2232A, 0x231F20),
  'LAN': (0x1B0088, 0xED1650), 'TAM': (0x1B0088, 0xED1650), 'LOT': (0x11397E, 0xFFFFFF),
  'MAS': (0x0F3B82, 0xE4002B), 'MEA': (0x00704A, 0xD71920), 'MSR': (0x0B2F5C, 0xC5A253),
  'NAX': (0xD81939, 0xFFFFFF), 'NOZ': (0xD81939, 0xFFFFFF), 'NSZ': (0xD81939, 0xFFFFFF),
  'NKS': (0xFFEC00, 0x231F20), 'OMA': (0x00788A, 0xC49A3A), 'PAL': (0x0033A0, 0xFCD116),
  'PGT': (0xF9B000, 0xE2231A), 'PIA': (0x006341, 0xC5A253), 'POE': (0x0C2340, 0xA8B5C2),
  'PTR': (0x0C2340, 0xA8B5C2), 'QFA': (0xE40000, 0xFFFFFF), 'QTR': (0x5C0632, 0xA7A9AC),
  'RAM': (0xC20831, 0x006847), 'RJA': (0x2B2B2B, 0xB08D57), 'ROT': (0x0A2A66, 0xE4002B),
  'RYR': (0x073590, 0xF1C933), 'RUK': (0x073590, 0xF1C933), 'SAA': (0x0033A0, 0xFFB81C),
  'SAS': (0x000E7E, 0xC4C6C8), 'SIA': (0x0B2D5E, 0xF0AB00), 'SVA': (0x006B3F, 0xB69A5B),
  'SWA': (0x304CB2, 0xFFBF27), 'SWR': (0xE2001A, 0xFFFFFF), 'SXS': (0xF9B000, 0x003DA5),
  'TAP': (0x00A651, 0xE4002B), 'TAR': (0xC8102E, 0xA7A9AC), 'THA': (0x4B2A85, 0xE0AA3E),
  'THY': (0xC8102E, 0xFFFFFF), 'TOM': (0x70CBF4, 0xD40E14), 'TUI': (0x70CBF4, 0xD40E14),
  'TRA': (0x00B140, 0xFFFFFF), 'TVF': (0x00B140, 0xFFFFFF), 'TSC': (0x0093D0, 0x003C71),
  'UAE': (0xD71A21, 0x00732F), 'UAL': (0x0A3D91, 0x6CACE4), 'UPS': (0x5B3A1D, 0xFFB500),
  'VIR': (0xDA0530, 0x5E2750), 'VLG': (0xFFCC00, 0x4D4D4D), 'VOE': (0x8C1D40, 0xC4C6C8),
  'WJA': (0x00868B, 0x0B3A6E), 'WZZ': (0x26247B, 0x9BA3D0), 'WMT': (0x26247B, 0x9BA3D0),
  'WUK': (0x26247B, 0x9BA3D0),
};

/// For the tests.
Iterable<String> get colouredAirlines => _c.keys;

(Color, Color)? airlineColors(String callsign) {
  final v = callsign.length < 4 ? null : _c[callsign.substring(0, 3)];
  return v == null ? null : (Color(0xFF000000 | v.$1), Color(0xFF000000 | v.$2));
}

final Map<int, Color> _seen = {};

/// The airline's colour, made light enough for a dark map or dark enough for
/// a light one, so every plane stays easy to see.
Color? planeColor(String callsign, {required bool onDark}) {
  final v = callsign.length < 4 ? null : _c[callsign.substring(0, 3)];
  if (v == null) return null;
  return _seen[v.$1 * 2 + (onDark ? 1 : 0)] ??= () {
    var h = HSLColor.fromColor(Color(0xFF000000 | v.$1));
    // Reds and maroons turn pink when they are lightened, so they are kept
    // a true red and lightened less.
    final red = h.saturation > .2 && (h.hue > 300 || h.hue < 12);
    if (red) h = h.withHue(h.hue > 300 && h.hue < 354 ? 354 : h.hue);
    if (red && onDark) h = h.withSaturation(h.saturation < .85 ? .85 : h.saturation);
    final enough = red ? .17 : .3;
    // Only the lightness changes, so a dark blue becomes a clear blue.
    for (var i = 0; i < 50; i++) {
      final l = h.toColor().computeLuminance();
      if (onDark ? l >= enough : l <= .2) break;
      h = h.withLightness((h.lightness + (onDark ? .02 : -.02)).clamp(0, 1));
    }
    final c = h.toColor();
    return c;
  }();
}
