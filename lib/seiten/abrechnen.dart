// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../zev.dart';
import 'konfiguration.dart';

/// Bereich „Abrechnen“ (blau: Ausschuss und Verwaltung der STWEG; gruen:
/// Technik und Praesident). Die Abrechnung selbst macht smart-me/Axova; hier
/// wird zugeordnet, umgehaengt und die Weiterleitung gepflegt:
///
///  1. Rechnungen, die auf Zuordnung warten (mit PDF, Entscheid Stefan 28.11.2026)
///  2. zugeordnete Rechnungen umhaengen (protokolliert)
///  3. Wohnungen und ihre Mail-Aliase, „Aliase abgleichen“ (Mailcow)
///  4. Wechselmeldungen an Axova
///  5. Konfiguration
///
/// Die STWEG-Auswahl erscheint erst ab zwei STWEGs mit ZEV.
class AbrechnenSeite extends StatefulWidget {
  const AbrechnenSeite({super.key, required this.daten});
  final ZevDaten daten;

  @override
  State<AbrechnenSeite> createState() => _AbrechnenSeiteState();
}

class _AbrechnenSeiteState extends State<AbrechnenSeite> {
  ZevDaten get d => widget.daten;
  int? _geladenFuer;
  bool _laedt = false;
  Object? _fehler;
  List<AliasWohnung> _wohnungen = const [];
  List<Rechnung> _unzugeordnet = const [];
  List<Rechnung> _zugeordnet = const [];
  List<Wechsel> _wechsel = const [];
  bool _alleZugeordneten = false;

  @override
  void initState() {
    super.initState();
    d.addListener(_pruefen);
    _pruefen();
  }

  @override
  void dispose() {
    d.removeListener(_pruefen);
    super.dispose();
  }

  void _pruefen() {
    final z = d.zev;
    if (z != null && z.stweg != _geladenFuer && !_laedt) _laden();
  }

  Future<void> _laden() async {
    final z = d.zev;
    if (z == null) return;
    setState(() {
      _laedt = true;
      _fehler = null;
    });
    try {
      final w = await d.api.wohnungen(z.stweg);
      final u = await d.api.unzugeordnet();
      final zu = await d.api.zugeordnet(z.stweg);
      final we = await d.api.wechsel(z.stweg);
      if (!mounted) return;
      setState(() {
        _wohnungen = w;
        // Unzugeordnete dieser STWEG; ohne STWEG nur fuer Technik/Praesident (liefert der Server nur ihnen)
        _unzugeordnet = [for (final r in u) if (r.stweg == z.stweg || r.stweg == null) r];
        _zugeordnet = zu;
        _wechsel = we;
        _geladenFuer = z.stweg;
      });
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    } finally {
      if (mounted) setState(() => _laedt = false);
    }
  }

  Future<void> _allesNeu() async {
    await d.laden();
    await _laden();
  }

  Future<void> _zuordnen(Rechnung r, {required bool umhaengen}) async {
    final z = d.zev;
    if (z == null) return;
    final wahl = await showDialog<_Zuordnung>(
      context: context,
      builder: (_) => _ZuordnenDialog(rechnung: r, wohnungen: _wohnungen, umhaengen: umhaengen, stweg: z),
    );
    if (wahl == null || !mounted) return;
    try {
      final mailFehler = await d.api.zuordnen(r.id, wohnungId: wahl.wohnungId, stweg: z.stweg, nochmalsMailen: wahl.mailen);
      if (!mounted) return;
      zeigeMeldung(
        context,
        mailFehler != null
            ? 'Zugeordnet. Die Mail ging aber nicht: $mailFehler'
            : (umhaengen ? 'Umgehängt.' : 'Zugeordnet.') + (wahl.mailen ? ' Die Rechnung ist unterwegs.' : ''),
        fehler: mailFehler != null,
      );
      await _allesNeu();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _abgleichen() async {
    final z = d.zev;
    if (z == null) return;
    if (!await frage(
      context,
      'Aliase abgleichen?',
      'Legt für jede Wohnung den Mail-Alias in Mailcow an bzw. leitet ihn auf den heutigen Bewohner um – wie der tägliche Lauf. '
          'smart-me selbst wird dabei nicht verändert.',
      ja: 'Abgleichen',
    )) {
      return;
    }
    try {
      final a = await d.api.aliaseAbgleichen(z.stweg);
      if (!mounted) return;
      if (!a.ok) {
        zeigeMeldung(context, a.grund ?? 'Abgleich nicht möglich.', fehler: true);
      } else {
        zeigeMeldung(context, '${a.abgeglichen} von ${a.total} Aliasen abgeglichen.${a.probleme.isEmpty ? '' : ' ${a.probleme.length} mit Problem.'}',
            fehler: a.probleme.isNotEmpty);
      }
      await _laden();
    } catch (e) {
      if (mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _konfiguration(int stweg, {bool neu = false}) async {
    final gespeichert = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => KonfigurationSeite(daten: d, stweg: stweg, neu: neu),
    ));
    if (gespeichert == true) await _allesNeu();
  }

  Future<void> _einrichten() async {
    final liste = d.uebersicht?.einrichtbar ?? const <int>[];
    final nr = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('ZEV für eine weitere STWEG einrichten'),
        children: [
          for (final n in liste) SimpleDialogOption(onPressed: () => Navigator.pop(c, n), child: Text(n == 8 ? 'MEG' : 'STWEG $n')),
        ],
      ),
    );
    if (nr != null && mounted) await _konfiguration(nr, neu: true);
  }

  Future<void> _pdf(Rechnung r) => pdfOeffnen(context, titel: r.titel, laden: () => d.pdf(r));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final u = d.uebersicht;
          final z = d.zev;
          if (u == null) return const LadeAnzeige();
          if (z == null) {
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Hinweis('Für dich gibt es keine STWEG mit ZEV zum Abrechnen.'),
              if (u.einrichtbar.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(onPressed: _einrichten, icon: const Icon(Icons.add), label: const Text('ZEV für eine STWEG einrichten')),
              ],
            ]);
          }
          final admin = u.admin;
          return RefreshIndicator(
            onRefresh: _allesNeu,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (admin.length >= 2) ...[
                SegmentedButton<int>(
                  segments: [for (final a in admin) ButtonSegment(value: a.stweg, label: Text(a.stweg == 8 ? 'MEG' : 'STWEG ${a.stweg}'))],
                  selected: {z.stweg},
                  onSelectionChanged: (s) => d.stwegWaehlen(s.first),
                ),
                const SizedBox(height: 12),
              ],
              _Status(zev: z, uebersicht: u),
              const SizedBox(height: 12),
              if (_fehler != null) ...[FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden), const SizedBox(height: 12)],
              if (_laedt && _geladenFuer != z.stweg)
                const LadeAnzeige()
              else ...[
                _unzugeordnetAbschnitt(z),
                const SizedBox(height: 12),
                _zugeordnetAbschnitt(z),
                const SizedBox(height: 12),
                _wohnungenAbschnitt(z),
                const SizedBox(height: 12),
                _wechselAbschnitt(),
                const SizedBox(height: 12),
              ],
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => _konfiguration(z.stweg),
                  icon: const Icon(Icons.settings_outlined),
                  label: Text(z.rechte.schreiben ? 'Konfiguration' : 'Konfiguration ansehen'),
                ),
                if (u.einrichtbar.isNotEmpty)
                  OutlinedButton.icon(onPressed: _einrichten, icon: const Icon(Icons.add), label: const Text('Weitere STWEG einrichten')),
              ]),
            ]),
          );
        },
      );

  Widget _unzugeordnetAbschnitt(Zev z) => Abschnitt(
        titel: _unzugeordnet.isEmpty ? 'Nichts zuzuordnen' : 'Warten auf Zuordnung (${_unzugeordnet.length})',
        symbol: _unzugeordnet.isEmpty ? Icons.check_circle_outline : Icons.warning_amber,
        erklaerung: _unzugeordnet.isEmpty
            ? 'Jede Rechnung ist einer Wohnung oder dem Allgemeinzähler zugeordnet.'
            : 'Der Empfänger-Alias passte zu keiner Wohnung. Bis zur Zuordnung sieht niemand die Rechnung online.',
        kind: Column(children: [
          for (final r in _unzugeordnet)
            _AdminZeile(
              rechnung: r,
              untertitel: [
                r.zeitraum,
                if (r.alias != null) 'an ${r.alias}',
                if (r.stweg == null) 'ohne STWEG',
                if (!r.lesbar) 'PDF nicht lesbar',
              ].join(' · '),
              pdf: r.hatPdf ? () => _pdf(r) : null,
              aktion: z.rechte.schreiben ? ('Zuordnen', () => _zuordnen(r, umhaengen: false)) : null,
            ),
        ]),
      );

  Widget _zugeordnetAbschnitt(Zev z) {
    final liste = _alleZugeordneten ? _zugeordnet : _zugeordnet.take(5).toList();
    return Abschnitt(
      titel: 'Zugeordnete Rechnungen',
      symbol: Icons.receipt_long_outlined,
      erklaerung: 'Falsch zugeordnet? Umhängen geht hier; jede Änderung steht im Protokoll. Beim neuen Empfänger ist die Rechnung wieder offen. '
          'PDFs von Wohnungsrechnungen bleiben privat.',
      kind: Column(children: [
        if (_zugeordnet.isEmpty) const Text('Noch keine.'),
        for (final r in liste)
          _AdminZeile(
            rechnung: r,
            titel: r.allgemein ? 'Allgemeinzähler' : (r.wohnung ?? 'Wohnung ${r.wohnungId ?? '?'}'),
            untertitel: [
              r.zeitraum,
              if (r.bewohner != null) r.bewohner!,
              if (r.bezahlt) 'bezahlt',
              if (r.mailStatus == 'failed') 'Mail ging nicht',
              if (r.letzteAenderung != null) r.letzteAenderung!,
            ].join(' · '),
            // nur Allgemeinzaehler-Rechnungen (Entscheid Stefan 28.11.2026)
            pdf: r.allgemein && r.hatPdf ? () => _pdf(r) : null,
            aktion: z.rechte.schreiben ? ('Umhängen', () => _zuordnen(r, umhaengen: true)) : null,
          ),
        if (_zugeordnet.length > 5)
          TextButton(
            onPressed: () => setState(() => _alleZugeordneten = !_alleZugeordneten),
            child: Text(_alleZugeordneten ? 'Weniger zeigen' : 'Alle ${_zugeordnet.length} zeigen'),
          ),
      ]),
    );
  }

  Widget _wohnungenAbschnitt(Zev z) => Abschnitt(
        titel: 'Wohnungen und Aliase',
        symbol: Icons.alternate_email,
        erklaerung: 'smart-me schickt jede Rechnung an den Alias der Wohnung. Mailcow leitet sie an den heutigen Bewohner, '
            'ins Archiv und an die Verwaltung weiter. Nach einem Wechsel bleibt der alte Alias 6 Monate aktiv.',
        aktion: z.rechte.schreiben
            ? TextButton.icon(onPressed: _abgleichen, icon: const Icon(Icons.sync), label: const Text('Aliase abgleichen'))
            : null,
        kind: Column(children: [
          for (final w in _wohnungen)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(w.allgemein ? Icons.apartment : Icons.door_front_door_outlined),
              title: Text(w.bezeichnung),
              subtitle: Text([
                w.alias ?? 'kein Alias (Name fehlt)',
                if (w.bewohner != null) '→ ${w.bewohner}${w.rolle != null && !w.allgemein ? ' (${_rolle(w.rolle!)})' : ''}',
                if (w.allgemein && w.weiterleitung.isNotEmpty) '→ ${w.weiterleitung.first}',
              ].join('\n')),
              trailing: w.bereit
                  ? const Icon(Icons.check, color: RosenwegFarben.gut, semanticLabel: 'bereit')
                  : Tooltip(message: 'Kein gültiger Empfänger', child: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      );

  Widget _wechselAbschnitt() => Abschnitt(
        titel: 'Wechsel an Axova gemeldet',
        symbol: Icons.swap_horiz,
        erklaerung: 'Zieht jemand ein, meldet das Portal die neue Adresse an Axova (über die Freigabe der Verwaltungs-Mails). '
            'Axova stellt smart-me um.',
        kind: Column(children: [
          if (_wechsel.isEmpty) const Text('Noch keine Meldung.'),
          for (final w in _wechsel.take(10))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text([w.wohnung ?? 'Wohnung', ?w.name].join(' · ')),
              subtitle: Text([
                if (w.ab != null) 'ab ${tagText(w.ab)}',
                ?w.alias,
                w.statusText,
              ].join(' · ')),
            ),
        ]),
      );

  static String _rolle(String r) => switch (r) {
        'mieter' => 'Mieter',
        'bewohner' => 'Bewohner',
        'eigentuemer' => 'Eigentümer',
        _ => r,
      };
}

/// Kopf: STWEG, Archiv-Poller, offene Zuordnungen.
class _Status extends StatelessWidget {
  const _Status({required this.zev, required this.uebersicht});
  final Zev zev;
  final Uebersicht uebersicht;

  @override
  Widget build(BuildContext context) {
    final u = uebersicht;
    final zuletzt = u.pollerZuletzt;
    final alt = zuletzt == null || DateTime.now().difference(zuletzt) > const Duration(hours: 6);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(zev.name, style: Theme.of(context).textTheme.titleLarge),
      if (!zev.aktiv) const Padding(padding: EdgeInsets.only(top: 8), child: Hinweis('Der ZEV dieser STWEG ist ausgeschaltet (Konfiguration).', art: HinweisArt.warnung)),
      const SizedBox(height: 8),
      Hinweis(
        u.pollerFehler ??
            (zuletzt == null
                ? 'Das Archiv-Postfach wurde noch nie abgerufen.'
                : 'Archiv-Postfach zuletzt abgerufen: ${datumText(zuletzt)} ${zeitText(TimeOfDay.fromDateTime(zuletzt))}'),
        art: u.pollerFehler != null ? HinweisArt.fehler : (alt ? HinweisArt.warnung : HinweisArt.gut),
      ),
      if ((u.ohneStweg ?? 0) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Hinweis('${u.ohneStweg} Rechnung(en) ohne STWEG (nur Technik und Präsident sehen sie). Sie stehen unten bei den wartenden.',
              art: HinweisArt.warnung),
        ),
    ]);
  }
}

/// Zeile einer Rechnung im Bereich „Abrechnen“: Titel, Angaben, Betrag,
/// Knopf fuer PDF und Zuordnen/Umhaengen.
class _AdminZeile extends StatelessWidget {
  const _AdminZeile({required this.rechnung, this.titel, required this.untertitel, this.pdf, this.aktion});
  final Rechnung rechnung;
  final String? titel;
  final String untertitel;
  final VoidCallback? pdf;
  final (String, VoidCallback)? aktion;

  @override
  Widget build(BuildContext context) {
    final r = rechnung;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(titel ?? r.titel, style: Theme.of(context).textTheme.titleSmall)),
            Text(chfText(r.betrag)),
          ]),
          const SizedBox(height: 2),
          Text(untertitel, style: Theme.of(context).textTheme.bodySmall),
          if (pdf != null || aktion != null)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(spacing: 4, children: [
                if (pdf != null) TextButton.icon(onPressed: pdf, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('PDF')),
                if (aktion case final a?) FilledButton.tonal(onPressed: a.$2, child: Text(a.$1)),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Zuordnung {
  _Zuordnung(this.wohnungId, this.mailen);

  /// null = Allgemeinzaehler.
  final int? wohnungId;
  final bool mailen;
}

/// Wohnung oder Allgemeinzaehler waehlen, auf Wunsch nochmals mailen.
class _ZuordnenDialog extends StatefulWidget {
  const _ZuordnenDialog({required this.rechnung, required this.wohnungen, required this.umhaengen, required this.stweg});
  final Rechnung rechnung;
  final List<AliasWohnung> wohnungen;
  final bool umhaengen;
  final Zev stweg;

  @override
  State<_ZuordnenDialog> createState() => _ZuordnenDialogState();
}

class _ZuordnenDialogState extends State<_ZuordnenDialog> {
  static const _allgemein = -1;
  int? _wahl;
  bool _mailen = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.rechnung;
    final optionen = <int, String>{
      for (final w in widget.wohnungen)
        if (w.wohnungId != null) w.wohnungId!: [w.bezeichnung, if (w.bewohner != null) w.bewohner!].join(' · '),
      _allgemein: 'Allgemeinzähler',
    };
    final ziel = _wahl == _allgemein ? 'die Allgemeinzähler-Adresse' : 'den heutigen Bewohner';
    return AlertDialog(
      title: Text(widget.umhaengen ? 'Rechnung umhängen' : 'Rechnung zuordnen'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r.titel}\n${r.zeitraum} · ${chfText(r.betrag)}'),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _wahl,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'Zu (${widget.stweg.stweg == 8 ? 'MEG' : 'STWEG ${widget.stweg.stweg}'})'),
            items: [for (final e in optionen.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _wahl = v),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _mailen,
            onChanged: (v) => setState(() => _mailen = v ?? false),
            title: const Text('Rechnung nochmals per Mail schicken'),
            subtitle: Text('An $ziel, mit PDF.'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
        FilledButton(
          onPressed: _wahl == null ? null : () => Navigator.pop(context, _Zuordnung(_wahl == _allgemein ? null : _wahl, _mailen)),
          child: Text(widget.umhaengen ? 'Umhängen' : 'Zuordnen'),
        ),
      ],
    );
  }
}
