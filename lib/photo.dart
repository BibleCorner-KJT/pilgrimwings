// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'net.dart';
import 'app.dart';
import 'i18n.dart';
import 'live.dart';
import 'version.dart';
import 'widgets.dart';

const _agent = {'User-Agent': appAgent};

/// A photo of this very aircraft from Planespotters.net, fetched only when
/// asked for. Their rules: credit the photographer, link to the photo's page,
/// and never keep the picture. The link stands under it; a tap on the picture
/// itself stays in the app.
class AircraftPhoto extends StatefulWidget {
  final Aircraft a;
  const AircraftPhoto(this.a, {super.key});
  @override
  State<AircraftPhoto> createState() => _AircraftPhotoState();
}

class _AircraftPhotoState extends State<AircraftPhoto> {
  ImageProvider? _image;
  String _by = '', _link = '';
  String? _note;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (store.photos) _load();
  }

  @override
  void dispose() {
    _image?.evict();
    super.dispose();
  }

  Future<void> _load() async {
    if (live.paused) return;
    setState(() => _busy = true);
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = _agent['User-Agent'];
    try {
      final at = Uri.https('api.planespotters.net', '/pub/photos/hex/${widget.a.hex.toUpperCase()}');
      Net.ask(at);
      final req = await http.getUrl(at);
      final res = await req.close().timeout(const Duration(seconds: 12));
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      final l = j['photos'] is List ? j['photos'] as List : const [];
      if (!mounted) return;
      if (l.isEmpty) {
        setState(() => _note = tr('No photo of this aircraft yet.'));
      } else {
        final p = l.first as Map;
        final src = (p['thumbnail_large'] ?? p['thumbnail']) as Map;
        setState(() {
          _by = '${p['photographer']}';
          _link = '${p['link']}';
          _image = NetworkImage('${src['src']}', headers: _agent);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _note = tr('The photo could not be loaded.'));
    } finally {
      http.close(force: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  void _site() => leaveApp(context, _link, 'Planespotters.net');

  /// The photo alone, as large as the screen, to zoom into. It is the same
  /// picture from memory: nothing is fetched or kept.
  void _large() => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
              child: Column(children: [
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SquareButton(Icons.close_rounded, tr('Close'), () => Navigator.of(c).pop()))),
            Expanded(
                child: InteractiveViewer(
                    maxScale: 6,
                    child: SizedBox.expand(
                        child: Image(image: _image!, fit: BoxFit.contain, filterQuality: FilterQuality.high)))),
            Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text('Photo © $_by, Planespotters.net', style: txt(15, w: 600, c: Colors.white)),
                  TextButton(
                      onPressed: () => leaveApp(c, _link, 'Planespotters.net'),
                      child: Text(tr('More about this photo on their website'),
                          textAlign: TextAlign.center, style: txt(15, w: 700, c: const Color(0xFF7CC7FF)))),
                ])),
          ])))));

  @override
  Widget build(BuildContext context) {
    final img = _image;
    if (img == null) {
      return _note != null
          ? Text(_note!, style: txt(15, c: pal.muted))
          : BigButton(_busy ? tr('Loading the photo') : tr('Show a photo of this aircraft'),
              _busy ? null : _load,
              quiet: true, icon: Icons.photo_camera_outlined);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
          button: true,
          label: tr('Photo by {0}, tap to see it larger', [_by]),
          child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _large,
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image(
                      image: img,
                      height: 230,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(tr('The photo could not be loaded.'), style: txt(15, c: pal.muted))))))),
      InkWell(
          onTap: _site,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text('Photo © $_by, Planespotters.net', style: txt(14, w: 600, c: pal.accent)))),
    ]);
  }
}
