import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app.dart';
import 'live.dart';
import 'widgets.dart';

const _agent = {'User-Agent': 'SafeTravels/0.1 (+https://knowingjesus.today)'};

/// A photo of this very aircraft from Planespotters.net, fetched only when
/// asked for. Their rules: credit the photographer, link to the photo's page,
/// and never keep the picture.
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
      final req = await http.getUrl(Uri.https(
          'api.planespotters.net', '/pub/photos/hex/${widget.a.hex.toUpperCase()}'));
      final res = await req.close().timeout(const Duration(seconds: 12));
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      final l = j['photos'] is List ? j['photos'] as List : const [];
      if (!mounted) return;
      if (l.isEmpty) {
        setState(() => _note = 'No photo of this aircraft yet.');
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
      if (mounted) setState(() => _note = 'The photo could not be loaded.');
    } finally {
      http.close(force: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open() {
    final u = Uri.tryParse(_link);
    if (u != null && u.isScheme('https')) {
      launchUrl(u, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    if (img == null) {
      return _note != null
          ? Text(_note!, style: txt(15, c: pal.muted))
          : BigButton(_busy ? 'Loading the photo' : 'Show a photo of this aircraft',
              _busy ? null : _load,
              quiet: true, icon: Icons.photo_camera_outlined);
    }
    return Semantics(
        link: true,
        label: 'Photo by $_by, opens Planespotters.net',
        child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _open,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image(
                      image: img,
                      height: 230,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('The photo could not be loaded.',
                              style: txt(15, c: pal.muted))))),
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Photo © $_by, Planespotters.net',
                      style: txt(14, w: 600, c: pal.accent))),
            ])));
  }
}
