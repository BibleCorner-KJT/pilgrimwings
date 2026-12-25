// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../update.dart';
import '../widgets.dart';

/// Says that a new version is ready: on Home, under More and in the Settings.
class UpdateNote extends StatelessWidget {
  const UpdateNote({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: updater,
      builder: (_, __) => updater.version == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: BigButton(
                  updater.progress == null
                      ? tr('Update to {0}', [updater.version])
                      : tr('Downloading {0}%', [(updater.progress! * 100).round()]),
                  updater.progress == null ? updater.install : null,
                  icon: Icons.system_update_rounded)));
}
