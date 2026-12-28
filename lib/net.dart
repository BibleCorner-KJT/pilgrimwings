// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

/// Every question that the app sends out goes through here first: private mode
/// stops it, and the Privacy page can show who was asked and how often. The
/// list lives in memory only and holds no more than the name of the service.
class Net {
  /// Private mode: nothing leaves the device.
  static bool off = false;

  /// For each service: how many questions since the app opened, and the last.
  static final Map<String, (int, DateTime)> asked = {};

  static void ask(Uri u) {
    if (off) throw const PrivateMode();
    asked[u.host] = ((asked[u.host]?.$1 ?? 0) + 1, DateTime.now());
  }
}

class PrivateMode implements IOException {
  const PrivateMode();
  @override
  String toString() => 'Private mode';
}
