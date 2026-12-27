// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../zev.dart';

/// Eine eigene Rechnung: Angaben, Tarifpositionen, PDF ansehen und teilen
/// (z. B. an die Banking-App, die den QR-Einzahlungsschein liest), „bezahlt“.
/// Ein eigener „Bezahlen“-Knopf kommt spaeter (Entscheid Stefan 28.11.2026).
class RechnungSeite extends StatelessWidget {
  const RechnungSeite({super.key, required this.daten, required this.id});
  final ZevDaten daten;
  final int id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: daten,
        builder: (context, _) {
          final r = daten.rechnung(id);
          if (r == null) {
            return Scaffold(appBar: AppBar(), body: const FehlerAnzeige(text: 'Diese Rechnung gibt es nicht mehr oder sie gehört nicht mehr zu Ihnen.'));
          }
          return Scaffold(
            appBar: AppBar(title: Text(r.titel)),
            body: RosenwegInhalt(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                _Kopf(rechnung: r),
                const SizedBox(height: 12),
                if (r.positionen.isNotEmpty) ...[
                  Abschnitt(
                    titel: 'Tarifpositionen',
                    symbol: Icons.bolt,
                    erklaerung: 'So wie sie auf der Rechnung von smart-me stehen.',
                    kind: PositionenTabelle(positionen: r.positionen),
                  ),
                  const SizedBox(height: 12),
                ] else if (!r.lesbar)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Hinweis('Die Positionen liessen sich aus dem PDF nicht lesen. Massgebend ist das PDF.', art: HinweisArt.warnung),
                  ),
                _Knoepfe(daten: daten, rechnung: r),
              ]),
            ),
          );
        },
      );
}

class _Kopf extends StatelessWidget {
  const _Kopf({required this.rechnung});
  final Rechnung rechnung;

  @override
  Widget build(BuildContext context) {
    final r = rechnung;
    final t = Theme.of(context).textTheme;
    Widget zeile(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(a, style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
            Expanded(child: Text(b)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(chfText(r.betrag), style: t.headlineMedium)),
            Chip(
              avatar: Icon(r.bezahlt ? Icons.task_alt : Icons.pending_actions, size: 18),
              label: Text(r.bezahlt ? 'bezahlt' : 'offen'),
            ),
          ]),
          const SizedBox(height: 8),
          zeile('Zeitraum', r.zeitraum),
          if (r.datum != null) zeile('Rechnungsdatum', tagText(r.datum)),
          if (r.nummer != null) zeile('Nummer', r.nummer!),
          if (r.kwh != null) zeile('Verbrauch', kwhText(r.kwh)),
          if (r.absender != null) zeile('Absender', r.absender!),
          if (r.empfangen != null) zeile('Eingegangen', tagText(r.empfangen)),
          if (r.bezahlt && r.bezahltAm != null) zeile('Bezahlt markiert', tagText(r.bezahltAm)),
        ]),
      ),
    );
  }
}

/// Tabelle der Tarifpositionen (Name, kWh, Rp./kWh, CHF).
class PositionenTabelle extends StatelessWidget {
  const PositionenTabelle({super.key, required this.positionen});
  final List<Position> positionen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final klein = t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Column(children: [
      for (final p in positionen)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(p.solar ? Icons.wb_sunny_outlined : (p.kwh == null ? Icons.receipt_outlined : Icons.electrical_services),
                size: 18, color: p.solar ? RosenwegFarben.warnung : null),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name),
                Text(
                  [
                    if (p.kwh != null) kwhText(p.kwh),
                    if (p.preis != null) rpText(p.preis! * 100),
                  ].join(' · '),
                  style: klein,
                ),
              ]),
            ),
            Text(chfText(p.total)),
          ]),
        ),
    ]);
  }
}

class _Knoepfe extends StatelessWidget {
  const _Knoepfe({required this.daten, required this.rechnung});
  final ZevDaten daten;
  final Rechnung rechnung;

  Future<void> _teilen(BuildContext context) async {
    try {
      final d = await daten.pdf(rechnung);
      if (context.mounted) await dateiTeilen(context, d, text: 'ZEV-Rechnung ${rechnung.zeitraum}');
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  Future<void> _bezahlt(BuildContext context) async {
    final b = !rechnung.bezahlt;
    try {
      await daten.bezahltSetzen(rechnung, b);
      if (context.mounted) zeigeMeldung(context, b ? 'Als bezahlt markiert.' : 'Wieder als offen markiert.');
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, fehlerText(e), fehler: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = rechnung;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (r.hatPdf) ...[
        FilledButton.icon(
          onPressed: () => pdfOeffnen(context, titel: r.titel, laden: () => daten.pdf(r)),
          icon: const Icon(Icons.picture_as_pdf),
          label: const Text('PDF ansehen'),
        ),
        OutlinedButton.icon(
          onPressed: () => _teilen(context),
          icon: const Icon(Icons.share),
          label: const Text('PDF teilen'),
        ),
      ],
      r.bezahlt
          ? OutlinedButton.icon(onPressed: () => _bezahlt(context), icon: const Icon(Icons.undo), label: const Text('Wieder als offen markieren'))
          : FilledButton.tonalIcon(onPressed: () => _bezahlt(context), icon: const Icon(Icons.task_alt), label: const Text('Als bezahlt markieren')),
      if (!r.hatPdf)
        const Hinweis('Zu dieser Rechnung gibt es kein PDF im Portal. Die Rechnung kam per Mail.'),
    ]);
  }
}
