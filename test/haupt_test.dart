// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_zev/abfrage.dart';
import 'package:rosenweg_zev/app.dart';
import 'package:rosenweg_zev/attrappe.dart';
import 'package:rosenweg_zev/seiten/haupt.dart';
import 'package:rosenweg_zev/zev.dart';

Future<void> sichtbar(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  setUp(() => Benachrichtigung.attrappe = []);

  Future<(Attrappe, RosenwegSitzung)> zeigen(WidgetTester t, {Size groesse = const Size(412, 860), Attrappe? attrappe}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = attrappe ?? Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, pdf: a.pdf)));
    await t.pumpAndSettle();
    return (a, s);
  }

  testWidgets('Rechnungen: offene oben, bezahlte zum Aufklappen', (t) async {
    final (a, _) = await zeigen(t);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Rechnungen (2)'), findsOneWidget);
    expect(find.text('Offen'), findsOneWidget);
    expect(find.textContaining('01.10.2025 – 31.12.2025'), findsOneWidget);
    expect(find.textContaining('01.01.2025'), findsNothing, reason: 'bezahlte zugeklappt');
    await sichtbar(t, find.text('Bezahlt (2)'));
    await t.tap(find.text('Bezahlt (2)'));
    await t.pumpAndSettle();
    await sichtbar(t, find.textContaining('01.01.2025 – 31.03.2025'));
    // keine fremde Rechnung (Max Beispiel, Allgemeinzaehler)
    expect(find.textContaining('9.1OG.1'), findsNothing);
    expect(a.anfragen.any((r) => r.pfad == '/api/zev/meine-rechnungen'), isTrue);
  });

  testWidgets('Rechnung: Positionen, als bezahlt markieren, PDF ansehen', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(find.textContaining('01.10.2025 – 31.12.2025'));
    await t.pumpAndSettle();
    expect(find.text('Tarifpositionen'), findsOneWidget);
    expect(find.text('Solarstrom ZEV'), findsOneWidget);
    await sichtbar(t, find.text('PDF teilen'));
    await t.tap(find.text('Als bezahlt markieren'));
    await t.pumpAndSettle();
    expect(a.anfragen.where((r) => r.methode == 'POST' && r.pfad == '/api/zev/rechnung/4/bezahlt').single.koerper, {'bezahlt': true});
    expect(find.text('Wieder als offen markieren'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Rechnungen (1)'), findsOneWidget);
  });

  testWidgets('Verbrauch: je Jahr mit Solaranteil und Netzstrom zum Vergleich', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(find.text('Verbrauch'));
    await t.pumpAndSettle();
    expect(find.text('2025'), findsOneWidget);
    expect(find.textContaining('% Solar'), findsWidgets);
    expect(find.text('Netzstrom wäre 28.1 Rp./kWh'), findsOneWidget);
    expect(find.textContaining('AEW Energie AG, Kaiseraugst'), findsOneWidget);
    // die App fragt nur die eigene API, nie die ElCom direkt
    expect(a.anfragen.where((r) => r.pfad.startsWith('/api/strompreis/elcom')), isNotEmpty);
    expect(a.anfragen.every((r) => r.pfad.startsWith('/api/')), isTrue);
  });

  testWidgets('Bewohner ohne Admin-Recht: kein „Abrechnen“', (t) async {
    await zeigen(t, attrappe: Attrappe(gruppen: const ['r9-bewohner'], zugriff: 'none'));
    expect(find.textContaining('Abrechnen'), findsNothing);
    expect(find.text('Verbrauch'), findsOneWidget);
  });

  testWidgets('Ausschuss einer anderen STWEG (wohnt in Haus 9): kein „Abrechnen“ (L6)', (t) async {
    await zeigen(t, attrappe: Attrappe(gruppen: const ['r9-bewohner', 'stweg5-ausschuss']));
    expect(find.textContaining('Abrechnen'), findsNothing);
  });

  testWidgets('Abrechnen: wartende Rechnung mit PDF zuordnen, ohne Mail', (t) async {
    final (a, _) = await zeigen(t);
    expect(find.text('Abrechnen (1)'), findsOneWidget);
    await t.tap(find.text('Abrechnen (1)'));
    await t.pumpAndSettle();
    expect(find.text('Warten auf Zuordnung (1)'), findsOneWidget);
    expect(find.byType(SegmentedButton<int>), findsNothing, reason: 'nur ein ZEV: keine Auswahl');
    expect(find.text('PDF'), findsWidgets, reason: 'unzugeordnete und Allgemeinzähler-PDF');
    await t.tap(find.text('Zuordnen'));
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<int>));
    await t.pumpAndSettle();
    await t.tap(find.text('9.1OG.2 · Lea Probst').last);
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Zuordnen')));
    await t.pumpAndSettle();
    final post = a.anfragen.where((r) => r.pfad == '/api/zev/rechnung/7/zuordnen').single;
    expect(post.koerper, {'wohnung_id': 303, 'stweg': 3, 'remail': false});
    expect(find.text('Nichts zuzuordnen'), findsOneWidget);
  });

  testWidgets('Abrechnen: Aliase abgleichen heisst ehrlich Mailcow, nicht smart-me (L11)', (t) async {
    final (a, _) = await zeigen(t);
    await t.tap(find.textContaining('Abrechnen'));
    await t.pumpAndSettle();
    await sichtbar(t, find.text('Aliase abgleichen'));
    expect(find.textContaining('smart-me abgleichen'), findsNothing);
    await t.tap(find.text('Aliase abgleichen'));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('Mailcow')), findsOneWidget);
    await t.tap(find.text('Abgleichen'));
    await t.pumpAndSettle();
    expect(a.anfragen.any((r) => r.methode == 'POST' && r.pfad == '/api/zev/sync/3'), isTrue);
  });

  testWidgets('Zwei ZEVs: Auswahl der STWEG erscheint', (t) async {
    await zeigen(t, attrappe: Attrappe(gruppen: const ['technik'], zevs: const [3, 5]));
    await t.tap(find.textContaining('Abrechnen'));
    await t.pumpAndSettle();
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
    expect(find.text('STWEG 5'), findsOneWidget);
    expect(find.text('Weitere STWEG einrichten'), findsNothing, reason: 'erst ganz unten');
  });

  testWidgets('Konfiguration: Alias-Felder nur für Technik', (t) async {
    await zeigen(t);
    await t.tap(find.textContaining('Abrechnen'));
    await t.pumpAndSettle();
    await sichtbar(t, find.text('Konfiguration'));
    await t.tap(find.text('Konfiguration'));
    await t.pumpAndSettle();
    final f = find.text('Alias-Domain und -Prefix ändern nur Technik und Präsident.');
    await t.scrollUntilVisible(f, 200, scrollable: find.descendant(of: find.byType(RosenwegFormular), matching: find.byType(Scrollable)).first);
    expect(f, findsOneWidget);
    final domain = t.widget<TextFeld>(find.byWidgetPredicate((w) => w is TextFeld && w.titel == 'Alias-Domain', skipOffstage: false));
    expect(domain.aktiv, isFalse);
  });

  testWidgets('Desktop (Station): Leiste links', (t) async {
    await zeigen(t, groesse: const Size(1280, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  test('Abfrage im Hintergrund: erst still, dann neue Rechnung und wartende Zuordnung', () async {
    final a = Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    final k = HintergrundKontext(sitzung: s, speicher: AppSpeicher.imSpeicher(), imHintergrund: true);
    await zevAbfrage(k);
    expect(Benachrichtigung.attrappe, isEmpty, reason: 'erstes Mal nur merken');
    a.neueRechnungen();
    await zevAbfrage(k);
    final b = Benachrichtigung.attrappe!;
    expect(b.map((x) => x.titel), containsAll(['Neue ZEV-Rechnung', 'Rechnung wartet auf Zuordnung']));
    expect(b.firstWhere((x) => x.titel == 'Neue ZEV-Rechnung').ziel, '${zielRechnung}8');
    expect(b.firstWhere((x) => x.titel == 'Rechnung wartet auf Zuordnung').ziel, zielAbrechnen);
    // bezahlt: verschwindet; die wartende Zuordnung bleibt, bis nichts mehr wartet
    await a.senden('POST', '/api/zev/rechnung/8/bezahlt', koerper: {'bezahlt': true});
    await zevAbfrage(k);
    expect(Benachrichtigung.attrappe!.map((x) => x.titel), ['Rechnung wartet auf Zuordnung']);
    Benachrichtigung.attrappe = [];
    await zevAbfrage(k);
    expect(Benachrichtigung.attrappe, isEmpty, reason: 'nichts doppelt');
  });

  test('Bewohner bekommt nur „Neue ZEV-Rechnung“', () async {
    final a = Attrappe(gruppen: const ['r9-bewohner'], zugriff: 'none');
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    final k = HintergrundKontext(sitzung: s, speicher: AppSpeicher.imSpeicher(), imHintergrund: true);
    await zevAbfrage(k);
    a.neueRechnungen();
    await zevAbfrage(k);
    expect(Benachrichtigung.attrappe!.map((x) => x.titel), ['Neue ZEV-Rechnung']);
  });

  test('App-Link auf die Rechnungen (aus Rosenweg Energie)', () {
    expect(istRechnungsLink(Uri.parse('https://pwa.rosenweg4303.ch/zev-meine-rechnungen.html')), isTrue);
    expect(istRechnungsLink(Uri.parse('https://pwa.rosenweg4303.ch/reparatur/')), isFalse);
  });

  test('Daten: ISO-Felder, Betrag und Position', () {
    final r = Rechnung.aus({
      'id': 1, 'rechnungsdatum': '15.01.2026', 'rechnungsdatum_iso': '2026-01-15', 'zeitraum_von_iso': '2025-10-01',
      'zeitraum_bis_iso': '2025-12-31', 'betrag_chf': '123.45', 'positionen': [{'name': 'Solar', 'kwh': 10, 'preis': 0.2, 'total': 2}],
    });
    expect(r.zeitraum, '01.10.2025 – 31.12.2025');
    expect(r.betrag, 123.45);
    expect(r.positionen.single.solar, isTrue);
    expect(chfText(1234.5), 'CHF 1’234.50');
    expect(kwhText(1234.4), '1’234 kWh');
  });
}
