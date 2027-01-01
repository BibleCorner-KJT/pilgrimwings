// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../update.dart';
import '../widgets.dart';

/// Says that a new version is ready: on Home, under More and in the Settings.
class UpdateNote extends StatelessWidget {
  const UpdateNote({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: updater,
      builder: (context, __) => updater.version == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: BigButton(
                  Platform.isMacOS
                      ? tr('Version {0} is ready', [updater.version])
                      : updater.progress == null
                      ? tr('Update to {0}', [updater.version])
                      : tr('Downloading {0}%', [(updater.progress! * 100).round()]),
                  Platform.isMacOS
                      ? () {
                          say(tr('Open the new file and drag PilgrimWings to Applications, over the old one. Your trips stay.'));
                          leaveApp(context, Updater.macFile, 'github.com');
                        }
                      : updater.progress == null ? updater.install : null,
                  icon: Icons.system_update_rounded)));
}
