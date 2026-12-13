// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../zev.dart';

/// Konfiguration des ZEV einer STWEG: wenige Felder, selten geaendert.
/// Speichern: Ausschuss und Verwaltung dieser STWEG, Technik, Praesident.
/// Alias-Domain und -Prefix bestimmen, welche Mailcow-Aliase der Abgleich
/// anfasst: nur Technik und Praesident (sonst nur zum Ansehen).
class KonfigurationSeite extends StatefulWidget {
  const KonfigurationSeite({super.key, required this.daten, required this.stweg, this.neu = false});
  final ZevDaten daten;
  final int stweg;

  /// STWEG ohne ZEV-Konfiguration (Technik/Praesident richten ein).
  final bool neu;

  @override
  State<KonfigurationSeite> createState() => _KonfigurationSeiteState();
}

class _KonfigurationSeiteState extends State<KonfigurationSeite> {
  ZevKonfig? _k;
  Object? _fehler;

  ZevRechte get _rechte {
    final u = widget.daten.uebersicht;
    final z = u?.zevs.where((z) => z.stweg == widget.stweg).firstOrNull;
    if (z != null) return z.rechte;
    // neue STWEG: nur Technik/Praesident sehen „einrichtbar“
    return widget.neu ? const ZevRechte(lesen: true, schreiben: true, alias: true) : const ZevRechte();
  }

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final k = await widget.daten.api.konfig(widget.stweg);
      if (mounted) setState(() => _k = k);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _speichern() async {
    _k = await widget.daten.api.konfigSpeichern(_k!);
  }

  /// Einschalten erst nach Rueckfrage (Aliase entstehen, Bewohner werden gemerkt).
  Future<void> _aktivAendern(bool v) async {
    final k = _k!;
    final war = widget.daten.uebersicht?.zevs.where((z) => z.stweg == k.stweg).firstOrNull?.aktiv ?? false;
    if (v && !war) {
      final ok = await frage(
        context,
        'ZEV einschalten?',
        'Nach dem Speichern legt das Portal die Aliase in Mailcow an und merkt sich die heutigen Bewohner, '
            'damit für sie keine Wechselmeldungen an Axova entstehen.',
        ja: 'Einschalten',
      );
      if (!ok) return;
    }
    if (mounted) setState(() => k.aktiv = v);
  }

  @override
  Widget build(BuildContext context) {
    final r = _rechte;
    final titel = '${widget.stweg == 8 ? 'MEG' : 'STWEG ${widget.stweg}'}: ZEV-Konfiguration';
    final k = _k;
    Widget inhalt;
    if (_fehler != null) {
      inhalt = FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    } else if (k == null) {
      inhalt = const LadeAnzeige();
    } else if (!r.schreiben) {
      inhalt = _Ansicht(k: k);
    } else {
      inhalt = RosenwegFormular(
        speichern: _speichern,
        gespeichert: () => Navigator.of(context).pop(true),
        felder: [
          SchalterFeld(
            titel: 'ZEV aktiv',
            erklaerung: 'Rechnungen werden abgelegt und zugeordnet, Aliase täglich abgeglichen, Wechsel an Axova gemeldet.',
            wert: k.aktiv,
            geaendert: _aktivAendern,
          ),
          TextFeld(
            titel: 'Archiv-Postfach',
            anfangswert: k.archiv,
            tastatur: TextInputType.emailAddress,
            pruefen: Pruefen.email,
            hinweis: 'Hierhin geht jede Rechnung als Kopie; das Portal liest sie dort.',
            geaendert: (v) => k.archiv = v,
          ),
          TextFeld(
            titel: 'Rechnungsadresse Verwaltung',
            anfangswert: k.rechnungsadresse,
            tastatur: TextInputType.emailAddress,
            pruefen: Pruefen.email,
            hinweis: 'Bekommt jede Rechnung als Kopie.',
            geaendert: (v) => k.rechnungsadresse = v,
          ),
          TextFeld(
            titel: 'Allgemeinzähler-Empfänger',
            anfangswert: k.allgemein,
            tastatur: TextInputType.emailAddress,
            pruefen: Pruefen.email,
            hinweis: 'Wer die Rechnung des Allgemeinzählers bekommt, z. B. der Ausschuss.',
            geaendert: (v) => k.allgemein = v,
          ),
          TextFeld(
            titel: 'Axova-Mailadresse',
            anfangswert: k.axova,
            tastatur: TextInputType.emailAddress,
            pruefen: Pruefen.email,
            hinweis: 'Empfängt die Wechselmeldungen (gehen über die Freigabe der Verwaltungs-Mails).',
            geaendert: (v) => k.axova = v,
          ),
          SchalterFeld(
            titel: 'Eigentümer sieht auch vermietete Wohnungen',
            erklaerung: 'Aus: jede Partei sieht nur ihre eigenen Rechnungen (datensparsam).',
            wert: k.eigentuemerSiehtMieter,
            geaendert: (v) => setState(() => k.eigentuemerSiehtMieter = v),
          ),
          TextFeld(titel: 'Notizen', anfangswert: k.notizen, zeilen: 3, geaendert: (v) => k.notizen = v),
          const Divider(),
          if (!r.alias) const Hinweis('Alias-Domain und -Prefix ändern nur Technik und Präsident.'),
          TextFeld(
            titel: 'Alias-Domain',
            anfangswert: k.aliasDomain,
            aktiv: r.alias,
            hinweis: 'Beispiel: rosenweg9.ch',
            geaendert: (v) => k.aliasDomain = v.trim().toLowerCase(),
          ),
          TextFeld(
            titel: 'Alias-Prefix',
            anfangswert: k.aliasPrefix,
            aktiv: r.alias,
            hinweis: 'Aliase heissen <prefix>.<bewohner>@<domain>, z. B. zev.erika.muster@rosenweg9.ch',
            geaendert: (v) => k.aliasPrefix = v.trim().toLowerCase(),
          ),
        ],
      );
    }
    return Scaffold(appBar: AppBar(title: Text(titel)), body: RosenwegInhalt(child: inhalt));
  }
}

/// Nur ansehen (ohne Schreibrecht).
class _Ansicht extends StatelessWidget {
  const _Ansicht({required this.k});
  final ZevKonfig k;

  @override
  Widget build(BuildContext context) {
    Widget z(String a, String? b) => ListTile(title: Text(a), subtitle: Text(b ?? '–'));
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Hinweis('Nur ansehen. Ändern dürfen Ausschuss und Verwaltung dieser STWEG mit Schreibrecht, Technik und Präsident.'),
      z('ZEV aktiv', k.aktiv ? 'ja' : 'nein'),
      z('Archiv-Postfach', k.archiv),
      z('Rechnungsadresse Verwaltung', k.rechnungsadresse),
      z('Allgemeinzähler-Empfänger', k.allgemein),
      z('Axova-Mailadresse', k.axova),
      z('Eigentümer sieht auch vermietete Wohnungen', k.eigentuemerSiehtMieter ? 'ja' : 'nein'),
      z('Alias', '${k.aliasPrefix}.<bewohner>@${k.aliasDomain}'),
      if (k.notizen != null) z('Notizen', k.notizen),
    ]);
  }
}
