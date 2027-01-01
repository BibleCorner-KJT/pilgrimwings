// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

/// Android or an iPhone: a phone with satellites, a camera and its own locks.
final bool isPhone = Platform.isAndroid || Platform.isIOS;

/// An iPhone, an iPad or a Mac: they read printed words by themselves.
final bool isApple = Platform.isIOS || Platform.isMacOS;
