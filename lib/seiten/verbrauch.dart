// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../zev.dart';

/// Verbrauch je Jahr aus den eigenen Rechnungen (Regel auf dem Server:
/// Solar = Tarifposition mit „solar“ im Namen). Dazu der Netzstrom der ElCom
/// (AEW, Kaiseraugst, Haushalt H4) nur zum Vergleich: „Netzstrom wäre …“.
/// Live-Werte und Verlauf der Zaehler zeigt Rosenweg Energie.
class VerbrauchSeite extends StatelessWidget {
  const VerbrauchSeite({super.key, required this.daten});
  final ZevDaten daten;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: daten,
        builder: (context, _) {
          final jahre = daten.jahre;
          if (jahre == null) {
            if (daten.fehler != null) return FehlerAnzeige(text: fehlerText(daten.fehler!), nochmals: daten.laden);
            return const LadeAnzeige(text: 'Verbrauch wird geladen …');
          }
          return RefreshIndicator(
            onRefresh: daten.laden,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (jahre.isEmpty)
                const Hinweis('Noch keine Rechnung mit Verbrauch. Der Verbrauch kommt aus den Tarifpositionen deiner ZEV-Rechnungen.')
              else
                for (final j in jahre) ...[_JahrKarte(jahr: j, netz: daten.netzpreis(j.jahr)), const SizedBox(height: 12)],
              Text(
                'Aus deinen Abrechnungen, auch bereits bezahlten. Live-Werte und den Verlauf deiner Zähler zeigt Rosenweg Energie.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ]),
          );
        },
      );
}

class _JahrKarte extends StatelessWidget {
  const _JahrKarte({required this.jahr, this.netz});
  final Jahr jahr;
  final Netzpreis? netz;

  @override
  Widget build(BuildContext context) {
    final j = jahr;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final anteil = j.kwh > 0 ? j.solarKwh / j.kwh : 0.0;
    return Abschnitt(
      titel: '${j.jahr}',
      symbol: Icons.calendar_today_outlined,
      erklaerung: j.anzahl == 1 ? '1 Rechnung' : '${j.anzahl} Rechnungen',
      aktion: Text(chfText(j.chf), style: t.titleMedium),
      kind: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(kwhText(j.kwh), style: t.headlineSmall)),
          Text('${j.anteil} % Solar', style: t.titleMedium?.copyWith(color: RosenwegFarben.gut, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 8),
        Semantics(
          label: '${j.anteil} Prozent Solarstrom',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(children: [
                if (anteil > 0) Expanded(flex: (anteil * 1000).round(), child: Container(color: RosenwegFarben.gut)),
                if (anteil < 1) Expanded(flex: ((1 - anteil) * 1000).round(), child: Container(color: f.surfaceContainerHighest)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 4, children: [
          _Legende(farbe: RosenwegFarben.gut, text: 'Solar ${kwhText(j.solarKwh)}${j.rpSolar != null ? ' · ${rpText(j.rpSolar)}' : ''}'),
          _Legende(farbe: f.surfaceContainerHighest, text: 'Netz ${kwhText(j.netzKwh)}${j.rpNetz != null ? ' · ${rpText(j.rpNetz)}' : ''}'),
        ]),
        if (netz case final n?) ...[
          const SizedBox(height: 12),
          _Vergleich(jahr: j, netz: n),
        ],
      ]),
    );
  }
}

/// „Netzstrom wäre X Rp./kWh“ – Standardprodukt des Netzbetreibers laut
/// ElCom. Nur Anzeige; massgebend ist die Rechnung von smart-me.
class _Vergleich extends StatelessWidget {
  const _Vergleich({required this.jahr, required this.netz});
  final Jahr jahr;
  final Netzpreis netz;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: f.surfaceContainerLow, borderRadius: BorderRadius.circular(8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.compare_arrows, color: f.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Netzstrom wäre ${rpText(netz.rp)}', style: t.titleSmall),
            Text(
              [
                '${netz.netzbetreiber ?? 'Netzbetreiber'}, ${netz.gemeinde ?? 'Kaiseraugst'}, Standardtarif ${netz.jahr} (ElCom, Haushalt ${netz.kategorie ?? 'H4'})',
                if (jahr.rpSolar != null) 'Dein Solarstrom im ZEV: ${rpText(jahr.rpSolar)}',
                if (netz.veraltet) 'ElCom gerade nicht erreichbar, letzter bekannter Stand',
              ].join('. '),
              style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Legende extends StatelessWidget {
  const _Legende({required this.farbe, required this.text});
  final Color farbe;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: farbe, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
      ]);
}
