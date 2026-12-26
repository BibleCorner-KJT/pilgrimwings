// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import 'passport.dart';

/// Family and friends who travel along, with the last day of their passports.
class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final me = personOf(''), now = DateTime.now();
        final l = [me ?? const Traveller('', 'me'), for (final p in store.people) if (p.kind != 'me') p];
        return Page2(tr('Travellers'), [
          Text(tr('Add the people you travel with. A trip can then be added for the whole family at once, and everybody has their own passport with stamps.'),
              style: txt(16, c: pal.muted)),
          const SizedBox(height: 8),
          for (final p in l)
            InkWell(
                onTap: () => go(PersonEdit(p)),
                child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                    child: Row(children: [
                      Icon(p.kind == 'child' ? Icons.child_care_rounded : Icons.person_outline_rounded, color: pal.accent, size: 28),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.name.isEmpty ? tr('Me') : p.name, style: txt(18, w: 700)),
                        Text(
                            [
                              if (p.name.isNotEmpty) kindName(p.kind),
                              p.until.isEmpty
                                  ? tr('No passport date yet')
                                  : tr('Passport until {0}', [dayText(DateTime.parse(p.until))])
                            ].join(', '),
                            style: txt(14, c: pal.muted)),
                        if (passportText(p, now) case final s when s.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(s, style: txt(15, w: 700, c: pal.accent))),
                      ])),
                      IconButton(
                          tooltip: tr('Passport and stamps'),
                          onPressed: () => go(PassportScreen(who: p.kind == 'me' ? '' : p.name)),
                          icon: Icon(Icons.import_contacts_rounded, color: pal.accent)),
                    ]))),
          const SizedBox(height: 16),
          BigButton(tr('Add somebody'), () => go(const PersonEdit(null)), icon: Icons.person_add_alt_1_rounded),
          const SizedBox(height: 14),
          Text(tr('Kept encrypted on this device and in your own backups. If you use My devices, your other devices get it too, locked on the way. Never part of a shared trip.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}

class PersonEdit extends StatefulWidget {
  final Traveller? p;
  const PersonEdit(this.p, {super.key});
  @override
  State<PersonEdit> createState() => _PersonEditState();
}

class _PersonEditState extends State<PersonEdit> {
  late final name = TextEditingController(text: widget.p?.name ?? '');
  late final number = TextEditingController(text: widget.p?.number ?? '');
  late String kind = widget.p?.kind ?? 'child', until = widget.p?.until ?? '';
  late bool hidden = widget.p?.number.isNotEmpty ?? false;
  bool get me => kind == 'me';

  @override
  void dispose() {
    name.dispose();
    number.dispose();
    super.dispose();
  }

  void _save() {
    final n = name.text.trim(), old = widget.p;
    if (n.isEmpty && !me) return say(tr('Type a name first'));
    if (!me && store.people.any((x) => x.kind != 'me' && x.name == n && x.name != old?.name)) {
      return say(tr('Somebody with that name is already here'));
    }
    store.change(() {
      final v = Traveller(n, kind, number: number.text.trim().toUpperCase(), until: until, tickets: old?.tickets ?? const []);
      final at = old == null ? -1 : store.people.indexWhere((x) => x.kind == old.kind && x.name == old.name);
      at < 0 ? (me ? store.people.insert(0, v) : store.people.add(v)) : store.people[at] = v;
      // Their flights keep belonging to them under the new name.
      if (!me && old != null && old.name.isNotEmpty && old.name != n) {
        store.trips = [for (final t in store.trips) t.who == old.name ? t.copy(who: n) : t];
        store.past = [for (final t in store.past) t.who == old.name ? t.copy(who: n) : t];
      }
    });
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) => Page2(widget.p == null ? tr('Add somebody') : me ? tr('Me') : widget.p!.name, [
        const SizedBox(height: 8),
        TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            style: txt(18),
            decoration: InputDecoration(
                labelText: tr('Name'), helperText: tr('A first name or nickname is enough'), labelStyle: txt(15, c: pal.muted))),
        if (!me) ...[
          Heading(tr('Who is it?')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in Traveller.kinds) Chip2(kindName(k), kind == k, () => setState(() => kind = k)),
          ]),
        ],
        Heading(tr('Passport')),
        InkWell(
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                  context: context,
                  helpText: tr('Last day of the passport'),
                  initialDate: DateTime.tryParse(until) ?? DateTime(now.year + 5, now.month, now.day),
                  firstDate: DateTime(now.year - 10),
                  lastDate: DateTime(now.year + 20));
              if (d != null) setState(() => until = '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}');
            },
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(children: [
                  Icon(Icons.event_rounded, color: pal.accent),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr('Valid until'), style: txt(16))),
                  Text(until.isEmpty ? tr('Choose') : dayText(DateTime.parse(until)),
                      style: txt(16, w: 700, c: until.isEmpty ? pal.muted : pal.ink)),
                ]))),
        TextField(
            controller: number,
            obscureText: hidden,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            style: figure(18),
            decoration: InputDecoration(
                labelText: tr('Passport number (optional)'),
                labelStyle: txt(15, c: pal.muted),
                suffixIcon: IconButton(
                    tooltip: hidden ? tr('Show') : tr('Hide'),
                    onPressed: () => setState(() => hidden = !hidden),
                    icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined)))),
        const SizedBox(height: 14),
        Text(
            tr('You are told a year before it ends, and again at nine and six months. Many countries want a passport to be valid for six months after you arrive, others three; some also want it to be less than ten years old. Check the rules of the country before you book.'),
            style: txt(14, c: pal.muted)),
        const SizedBox(height: 18),
        BigButton(tr('Save'), _save),
        if (widget.p != null && !me) ...[
          const SizedBox(height: 10),
          BigButton(tr('Remove from the list'), () {
            final was = [...store.people];
            store.change(() => store.people.removeWhere((x) => x.kind == widget.p!.kind && x.name == widget.p!.name));
            sayUndo(tr('Removed'), () => store.change(() => store.people = was));
            Navigator.of(context).pop();
          }, quiet: true),
        ],
      ]);
}

/// Picks who takes a flight. The whole family is one tap.
class WhoPicker extends StatelessWidget {
  final Set<String> on;
  final ValueChanged<Set<String>> set;
  const WhoPicker(this.on, this.set, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final family = {'', for (final p in store.people) if (!Traveller.notFamily.contains(p.kind)) p.name};
        final all = {'', ...store.names, ...on};
        return Wrap(spacing: 8, runSpacing: 8, children: [
          if (family.length > 2)
            Chip2(tr('Whole family'), on.containsAll(family), () => set(on.containsAll(family) ? {''} : {...on, ...family})),
          for (final n in all)
            Chip2(nameOf(n), on.contains(n), () {
              final next = {...on};
              if (!next.remove(n)) next.add(n);
              if (next.isNotEmpty) set(next);
            }),
          Chip2('+  ${tr('Add somebody')}', false, () async {
            final n = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => const PersonEdit(null)));
            if (n != null && n.isNotEmpty) set({...on, n});
          }),
        ]);
      });
}
