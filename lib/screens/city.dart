import 'package:flutter/material.dart';

import '../app.dart';
import '../cities.dart';
import '../i18n.dart';
import '../offline.dart';
import '../widgets.dart';

/// The two cities of a flight side by side, with their codes; null if there is
/// no photograph of either.
class CityBand extends StatelessWidget {
  final Airport a, b;
  final String dep, arr;
  final Widget plane;
  final double height;
  const CityBand(this.a, this.b, this.dep, this.arr, this.plane, {super.key, this.height = 218});

  static bool has(Airport a, Airport b) => Cities.photo(a) != null || Cities.photo(b) != null;

  static const _soft = [Shadow(color: Color(0xB3000000), blurRadius: 10)];

  Widget _port(Airport x, String time, bool right) => Expanded(
      child: Column(crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(x.code, style: figure(40, h: 1.05, c: Colors.white).copyWith(shadows: _soft)),
        Text(x.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 600, c: Colors.white).copyWith(shadows: _soft)),
        if (time.isNotEmpty) Text(time, style: figure(20, c: Colors.white).copyWith(shadows: _soft)),
      ]));

  @override
  Widget build(BuildContext context) {
    final p = Cities.photo(a), q = a.iata == b.iata ? null : Cities.photo(b);
    Widget pic(String f) => Image.asset(f, fit: BoxFit.cover, width: double.infinity, height: double.infinity, excludeFromSemantics: true, gaplessPlayback: true);
    return SizedBox(
        height: height,
        // A flight is written from left to right in every language.
        child: Directionality(
            textDirection: TextDirection.ltr,
            child: LayoutBuilder(builder: (context, z) {
              final w = z.maxWidth;
              return Stack(fit: StackFit.expand, children: [
                if (p == null || q == null) ...[
                  // Only one of the two is known: it fades out towards the other.
                  const ColoredBox(color: Color(0xFF274551)),
                  Positioned(
                      left: p == null ? null : 0,
                      right: p == null ? 0 : null,
                      top: 0,
                      bottom: 0,
                      width: w * .74,
                      child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (r) => LinearGradient(
                              begin: p == null ? Alignment.centerRight : Alignment.centerLeft,
                              end: p == null ? Alignment.centerLeft : Alignment.centerRight,
                              colors: const [Color(0xFF000000), Color(0x00000000)], stops: const [.5, 1]).createShader(r),
                          child: pic((p ?? q)!))),
                ] else ...[
                  Positioned(left: 0, top: 0, bottom: 0, width: w * .56, child: pic(p)),
                  // The second city comes out of the first, without a line.
                  Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: w * .56,
                      child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (r) => const LinearGradient(colors: [Color(0x00000000), Color(0xFF000000)], stops: [0, .22]).createShader(r),
                          child: pic(q))),
                ],
                const DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x14000000), Color(0x33000000), Color(0xC7000000)],
                            stops: [0, .38, 1]))),
                Positioned(
                    left: 20,
                    right: 20,
                    bottom: 14,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _port(a, dep, false),
                      Padding(padding: const EdgeInsets.only(top: 6), child: plane),
                      _port(b, arr, true),
                    ])),
              ]);
            })));
  }
}

/// Who took the photographs, and under which licence.
class CityCredits extends StatelessWidget {
  const CityCredits({super.key});
  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final l = [
      for (final MapEntry(key: k, value: v) in Cities.all.entries)
        if (seen.add(v.$1)) (offline.airport(k)?.place ?? k, v)
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    return Page2('City photographs', [
      Text(tr('From Wikimedia Commons, under free licences. Each was cut to size and made smaller. Tap one to see the original.'), style: txt(15, c: pal.muted)),
      const SizedBox(height: 10),
      for (final (place, (f, by, lic, page)) in l)
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(
                borderRadius: BorderRadius.circular(10), child: Image.asset('assets/city/$f.webp', width: 72, height: 48, fit: BoxFit.cover, cacheWidth: 216)),
            title: Text(place, style: txt(16, w: 700)),
            subtitle: Text('$by, $lic', style: txt(13, c: pal.muted)),
            onTap: () => leaveApp(context, 'https://commons.wikimedia.org/wiki/$page', 'commons.wikimedia.org')),
    ]);
  }
}
