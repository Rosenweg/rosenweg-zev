// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../zev.dart';
import 'rechnung.dart';

/// Die eigenen ZEV-Rechnungen: offene oben, bezahlte zum Aufklappen. Wer
/// was sieht, entscheidet der Server (eigene Rechnungen, nach Auszug weiter;
/// keine des Vormieters).
class RechnungenSeite extends StatefulWidget {
  const RechnungenSeite({super.key, required this.daten});
  final ZevDaten daten;

  @override
  State<RechnungenSeite> createState() => _RechnungenSeiteState();
}

class _RechnungenSeiteState extends State<RechnungenSeite> {
  bool _bezahlteOffen = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.daten,
        builder: (context, _) {
          final d = widget.daten;
          if (d.rechnungen == null) {
            if (d.fehler != null) return FehlerAnzeige(text: fehlerText(d.fehler!), nochmals: d.laden);
            return const LadeAnzeige(text: 'Rechnungen werden geladen …');
          }
          final offen = d.offen;
          final bezahlt = d.bezahlt;
          return RefreshIndicator(
            onRefresh: d.laden,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (d.fehler != null) ...[Hinweis(fehlerText(d.fehler!), art: HinweisArt.fehler), const SizedBox(height: 12)],
                if (offen.isEmpty && bezahlt.isEmpty)
                  Hinweis(
                    d.uebersicht?.bewohner == true
                        ? 'Noch keine ZEV-Rechnung. Neue Rechnungen kommen per Mail von smart-me und erscheinen hier, sobald das Portal sie abgelegt hat.'
                        : 'Hier stehen die Stromrechnungen aus dem ZEV deiner Wohnung. Zu deinem Konto gehört keine Wohnung in einem Haus mit ZEV.',
                  )
                else ...[
                  Abschnitt(
                    titel: offen.isEmpty ? 'Alles bezahlt' : 'Offen',
                    symbol: offen.isEmpty ? Icons.check_circle_outline : Icons.pending_actions,
                    erklaerung: offen.isEmpty
                        ? 'Keine offene Rechnung.'
                        : '„Bezahlt“ ist nur deine Markierung hier; bezahlen tust du wie bisher mit dem Einzahlungsschein im PDF.',
                    kind: Column(children: [for (final r in offen) RechnungKarte(daten: d, rechnung: r)]),
                  ),
                  if (bezahlt.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Column(children: [
                        ListTile(
                          leading: const Icon(Icons.task_alt),
                          title: Text('Bezahlt (${bezahlt.length})'),
                          trailing: Icon(_bezahlteOffen ? Icons.expand_less : Icons.expand_more),
                          onTap: () => setState(() => _bezahlteOffen = !_bezahlteOffen),
                        ),
                        if (_bezahlteOffen)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Column(children: [for (final r in bezahlt) RechnungKarte(daten: d, rechnung: r)]),
                          ),
                      ]),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      );
}

/// Eine Rechnung in der Liste: Objekt, Zeitraum, Betrag; antippen = Einzelheiten.
class RechnungKarte extends StatelessWidget {
  const RechnungKarte({super.key, required this.daten, required this.rechnung});
  final ZevDaten daten;
  final Rechnung rechnung;

  @override
  Widget build(BuildContext context) {
    final r = rechnung;
    final f = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(r.bezahlt ? Icons.task_alt : Icons.receipt_long, color: r.bezahlt ? RosenwegFarben.gut : f.primary),
        title: Text(r.titel),
        subtitle: Text([
          r.zeitraum,
          if (r.nummer != null) 'Nr. ${r.nummer}',
          if (r.bezahlt && r.bezahltAm != null) 'bezahlt am ${datumText(r.bezahltAm!)}',
        ].join(' · ')),
        trailing: Text(chfText(r.betrag), style: Theme.of(context).textTheme.titleMedium),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RechnungSeite(daten: daten, id: r.id))),
      ),
    );
  }
}
