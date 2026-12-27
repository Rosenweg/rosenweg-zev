// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'zev.dart';

/// Ziele beim Antippen einer Benachrichtigung.
const zielRechnung = 'rechnung/';
const zielAbrechnen = 'abrechnen';

/// Abfrage im Hintergrund (Entscheid Stefan 28.11.2026, Basis-Bausteine
/// [HintergrundAbfrage] und [Benachrichtigung], ohne Push-Dienst):
///
///  * alle: „Neue ZEV-Rechnung“ fuer jede neu sichtbare eigene Rechnung
///  * Ausschuss, Verwaltung, Technik zusaetzlich „Rechnung wartet auf
///    Zuordnung“ fuer jede neue unzugeordnete Rechnung ihrer STWEG
///
/// Beim ersten Mal still (nur merken). Android etwa alle 15 Minuten, iOS wann
/// das System will, am Computer alle 15 Minuten, solange die App laeuft; nie
/// auf geteilten Telefonen (Basis). Keine Mail.
///
/// Was nicht mehr gilt, verschwindet still aus den Benachrichtigungen
/// ([AktiveMeldungen]; Entscheid Stefan 27.12.2026). Bezahlt, umgehaengt
/// oder alles zugeordnet = weg.
Future<void> zevAbfrage(HintergrundKontext k) async {
  final neues = await ZevApi(k.sitzung.api).neuigkeiten();
  final neuEigene = await Neuigkeiten(k.speicher, 'rechnungen').vergleichen({
    for (final r in neues.rechnungen) '${r.id}': 'da',
  });
  final rechnungen = k.meldungen('rechnungen');
  await rechnungen.abgleichen([for (final r in neues.rechnungen) if (!r.bezahlt) 'rechnung-${r.id}']);
  for (final r in neues.rechnungen) {
    if (!neuEigene.contains('${r.id}') || r.bezahlt) continue;
    await rechnungen.zeigen(
      schluessel: 'rechnung-${r.id}',
      titel: 'Neue ZEV-Rechnung',
      text: [
        r.titel,
        if (r.betrag != null) chfText(r.betrag),
        if (r.von != null || r.bis != null) r.zeitraum,
      ].join(' · '),
      ziel: '$zielRechnung${r.id}',
      kanal: 'rechnungen',
    );
  }
  final neuOffen = await Neuigkeiten(k.speicher, 'unzugeordnet').vergleichen({
    for (final u in neues.unzugeordnet) '${u.id}': 'offen',
  });
  final zuordnen = k.meldungen('unzugeordnet');
  if (neues.unzugeordnet.isEmpty) await zuordnen.abgleichen(const []);
  final wartend = [for (final u in neues.unzugeordnet) if (neuOffen.contains('${u.id}')) u];
  if (wartend.isEmpty) return;
  await zuordnen.zeigen(
    schluessel: 'unzugeordnet',
    titel: wartend.length == 1 ? 'Rechnung wartet auf Zuordnung' : '${wartend.length} Rechnungen warten auf Zuordnung',
    text: [
      'ZEV',
      if (wartend.map((u) => u.stweg).toSet() case final s when s.length == 1 && s.first != null) 'STWEG ${s.first}',
      'bitte in „Abrechnen“ zuordnen',
    ].join(' · '),
    ziel: zielAbrechnen,
    kanal: 'zuordnung',
  );
}
