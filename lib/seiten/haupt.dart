// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../abfrage.dart';
import '../daten.dart';
import 'abrechnen.dart';
import 'rechnung.dart';
import 'rechnungen.dart';
import 'verbrauch.dart';

/// Die App nach der Anmeldung. Bereiche – auf dem Handy unten, am Computer
/// links:
///
///  * Rechnungen: die eigenen ZEV-Rechnungen (offen oben, bezahlte zum
///    Aufklappen), Tarifpositionen, PDF ansehen und teilen, „bezahlt“
///  * Verbrauch: je Jahr kWh, Solaranteil, Kosten; Netzstrom der ElCom nur
///    zum Vergleich
///  * Abrechnen (nur Ausschuss und Verwaltung einer STWEG mit ZEV, Technik,
///    Praesident): unzugeordnete Rechnungen zuordnen, zugeordnete umhaengen,
///    Wohnungen und Aliase, Wechselmeldungen, Konfiguration
///
/// Ohne Push: beim Oeffnen, bei der Rueckkehr und alle 15 Minuten laedt die
/// App neu; Android/iOS fragen zusaetzlich im Hintergrund nach neuen
/// Rechnungen (nie auf geteilten Telefonen).
/// Link auf die eigenen Rechnungen (Web-Seite; mit der App: App-Link).
bool istRechnungsLink(Uri uri) => uri.host == 'pwa.rosenweg4303.ch' && uri.path == '/zev-meine-rechnungen.html';

class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.hintergrund, this.pdf});
  final RosenwegSitzung sitzung;

  /// Abfrage im Hintergrund beim System anmelden (main.dart); null = nicht.
  final Future<void> Function()? hintergrund;

  /// PDF laden (Attrappe, Tests); null = ueber die API.
  final PdfLaden? pdf;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> {
  late final daten = ZevDaten(widget.sitzung, pdf: widget.pdf);
  StreamSubscription<String>? _abo;
  StreamSubscription<Uri>? _verweise;

  /// Bereich von aussen (Benachrichtigung): neuer Schluessel baut das Geruest
  /// mit diesem Anfangsziel neu auf.
  int _bereich = 0;
  int _sprung = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _benachrichtigungen());
    _verweise = AppVerweise.strom.listen(_verweis);
  }

  /// App-Link https://pwa.rosenweg4303.ch/zev-meine-rechnungen.html (z. B. aus
  /// Rosenweg Energie): Bereich „Rechnungen“.
  void _verweis(Uri uri) {
    if (!mounted || !istRechnungsLink(uri)) return;
    _zeigeBereich(0);
  }

  Future<void> _benachrichtigungen() async {
    try {
      await Benachrichtigung.einrichten(widget.sitzung.app);
      _abo = Benachrichtigung.angetippt.listen(_ziel);
      final z = await Benachrichtigung.startZiel();
      if (z != null) await _ziel(z);
      if (widget.sitzung.geteiltesTelefon) return;
      await widget.hintergrund?.call();
      await Benachrichtigung.erlaubnisFragen();
    } catch (e) {
      Protokoll.schreiben('Benachrichtigungen', e);
    }
  }

  void _zeigeBereich(int i) => setState(() {
        _bereich = i;
        _sprung++;
      });

  /// Ziel einer Benachrichtigung: `rechnung/<id>` oder `abrechnen`.
  Future<void> _ziel(String ziel) async {
    if (!mounted) return;
    if (ziel == zielAbrechnen) {
      if (daten.uebersicht == null) await daten.laden();
      if (mounted && daten.admin) _zeigeBereich(2);
      return;
    }
    if (!ziel.startsWith(zielRechnung)) return;
    final id = int.tryParse(ziel.substring(zielRechnung.length));
    if (id == null) return;
    if (daten.rechnung(id) == null) await daten.laden();
    if (daten.rechnung(id) == null || !mounted) return;
    _zeigeBereich(0);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RechnungSeite(daten: daten, id: id)));
  }

  bool _ersteMal = true;

  Future<void> _nachfragen() async {
    await daten.laden();
    // Verwaltung ohne eigene Wohnung: gleich im Bereich „Abrechnen“ beginnen
    if (_ersteMal && daten.uebersicht != null) {
      _ersteMal = false;
      if (mounted && daten.admin && daten.uebersicht!.bewohner == false && (daten.rechnungen?.isEmpty ?? true)) _zeigeBereich(2);
    }
    // Am Computer fragt kein System im Hintergrund: solange die App laeuft
    if (!HintergrundAbfrage.vomSystem && !widget.sitzung.geteiltesTelefon) {
      await HintergrundAbfrage.einmal(widget.sitzung.app, zevAbfrage, sitzung: widget.sitzung);
    }
  }

  @override
  void dispose() {
    _abo?.cancel();
    _verweise?.cancel();
    daten.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitzung;
    return BeimOeffnen(
      pruefen: _nachfragen,
      alle: const Duration(minutes: 15),
      child: ListenableBuilder(
        listenable: daten,
        builder: (context, _) {
          final offen = daten.offen.length;
          final u = daten.uebersicht;
          final zuordnen = (u?.admin.fold<int>(0, (a, z) => a + z.unzugeordnet) ?? 0) + (u?.ohneStweg ?? 0);
          return RosenwegGeruest(
            key: ValueKey(_sprung),
            anfangsZiel: _bereich,
            titel: Text(s.app.name),
            logo: Padding(
              padding: const EdgeInsets.all(10),
              // rot alle, blau Ausschuss/Verwaltung, gruen Technik/Praesident
              child: FarbLogo(sitzung: s, klein: true),
            ),
            aktionen: [
              IconButton(tooltip: 'Neu laden', icon: const Icon(Icons.refresh), onPressed: daten.laden),
              _Menue(sitzung: s),
            ],
            ziele: [
              GeruestZiel(
                titel: offen > 0 ? 'Rechnungen ($offen)' : 'Rechnungen',
                symbol: Icons.receipt_long_outlined,
                gewaehltSymbol: Icons.receipt_long,
                seite: (_) => RechnungenSeite(daten: daten),
              ),
              GeruestZiel(
                titel: 'Verbrauch',
                symbol: Icons.solar_power_outlined,
                gewaehltSymbol: Icons.solar_power,
                seite: (_) => VerbrauchSeite(daten: daten),
              ),
              if (daten.admin)
                GeruestZiel(
                  titel: zuordnen > 0 ? 'Abrechnen ($zuordnen)' : 'Abrechnen',
                  symbol: Icons.fact_check_outlined,
                  gewaehltSymbol: Icons.fact_check,
                  seite: (_) => AbrechnenSeite(daten: daten),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Menue oben rechts: Anmeldung, Ueber, Abmelden (nicht auf geteilten
/// Telefonen – dort meldet Rosenweg Geraet ab). Abmelden meldet auch die
/// Abfrage im Hintergrund ab.
class _Menue extends StatelessWidget {
  const _Menue({required this.sitzung});
  final RosenwegSitzung sitzung;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Mehr',
        onSelected: (w) async {
          switch (w) {
            case 'anmeldung':
              await zeigeAnmeldung(context, sitzung);
            case 'ueber':
              await zeigeUeber(context, sitzung.app);
            case 'abmelden':
              if (await frage(context, 'Abmelden?', 'Danach musst du dich neu anmelden. Benachrichtigungen kommen erst wieder nach der Anmeldung.',
                  ja: 'Abmelden')) {
                await HintergrundAbfrage.abmelden(sitzung.app);
                await sitzung.abmelden();
              }
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 'anmeldung', child: Text('Anmeldung: ${sitzung.name ?? 'angemeldet'}')),
          PopupMenuItem(value: 'ueber', child: Text('Über ${sitzung.app.name}')),
          if (!sitzung.geteiltesTelefon) const PopupMenuItem(value: 'abmelden', child: Text('Abmelden')),
        ],
      );
}
