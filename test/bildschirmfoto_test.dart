// SPDX-License-Identifier: GPL-3.0-or-later
//
// Bildschirmfotos mit den Vorfuehrdaten (Attrappe), nur auf Wunsch:
//   RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart
// Laedt Roboto und die Material-Symbole aus dem Flutter-SDK, sonst zeigen
// Widget-Tests nur Kaesten. Muster: rosenweg-profil.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_zev/app.dart';
import 'package:rosenweg_zev/attrappe.dart';
import 'package:rosenweg_zev/seiten/haupt.dart';

final ziel = Platform.environment['RW_FOTO'];

Future<void> schriften() async {
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final ordner = ['$sdk/artifacts/material_fonts', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts']
      .map(Directory.new)
      .firstWhere((d) => d.existsSync(), orElse: () => Directory('/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts'));
  Future<void> laden(String familie, List<String> dateien) async {
    final l = FontLoader(familie);
    for (final d in dateien) {
      l.addFont(Future.value(ByteData.sublistView(File('${ordner.path}/$d').readAsBytesSync())));
    }
    await l.load();
  }

  await laden('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  await laden('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

Future<void> foto(WidgetTester t, String datei) async {
  final rb = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  final bild = await t.runAsync(() => rb.toImage(pixelRatio: 2));
  final png = await t.runAsync(() => bild!.toByteData(format: ui.ImageByteFormat.png));
  File('$ziel/$datei').writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    Protokoll.nurKonsole = true;
    if (ziel != null) await schriften();
  });

  Future<void> zeigen(WidgetTester t, Size groesse, {Phase? phase, Attrappe? attrappe}) async {
    t.view.physicalSize = groesse * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox()); // frischer Baum (keine offene Seite vom letzten Foto)
    final a = attrappe ?? Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    s.farbe; // Gruppenfarbe vor der Anmeldung anlegen (wie rosenwegStarten), dann folgt sie der Person
    await s.starten();
    if (phase != null) s.phase = phase;
    await t.pumpWidget(RepaintBoundary(child: RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, pdf: a.pdf))));
    await t.runAsync(() => precacheImage(appAngaben.logo!, t.element(find.byType(MaterialApp))));
    for (final l in ['rosenweg-zev-klein', 'rosenweg-zev-verwaltung-klein', 'rosenweg-zev-technik-klein', 'rosenweg-zev-verwaltung-512']) {
      await t.runAsync(() => precacheImage(AssetImage('assets/logo/$l.png'), t.element(find.byType(MaterialApp))));
    }
    await t.pumpAndSettle();
  }

  Future<void> bereich(WidgetTester t, String titel) async {
    await t.tap(find.textContaining(titel).last);
    await t.pumpAndSettle();
  }

  testWidgets('Fotos', (t) async {
    // Bewohnerin (rot): Rechnungen, eine Rechnung, Verbrauch
    final bewohnerin = Attrappe(gruppen: const ['r9-bewohner'], zugriff: 'none');
    await zeigen(t, const Size(412, 860), attrappe: bewohnerin);
    await foto(t, 'rosenweg-zev-handy.png');
    await t.tap(find.textContaining('01.10.2025 – 31.12.2025'));
    await t.pumpAndSettle();
    await foto(t, 'rosenweg-zev-rechnung.png');
    await zeigen(t, const Size(412, 860), attrappe: Attrappe(gruppen: const ['r9-bewohner'], zugriff: 'none'));
    await bereich(t, 'Verbrauch');
    await foto(t, 'rosenweg-zev-verbrauch.png');
    // Ausschuss (blau): Abrechnen
    await zeigen(t, const Size(412, 860));
    await bereich(t, 'Abrechnen');
    await foto(t, 'rosenweg-zev-abrechnen.png');
    // Station, Technik (gruen), zwei ZEVs
    await zeigen(t, const Size(1200, 800), attrappe: Attrappe(gruppen: const ['technik'], zevs: const [3, 5]));
    await bereich(t, 'Abrechnen');
    await foto(t, 'rosenweg-zev-station.png');
    await zeigen(t, const Size(412, 860), phase: Phase.abgemeldet, attrappe: Attrappe(gruppen: const ['r9-bewohner'], zugriff: 'none'));
    await foto(t, 'rosenweg-zev-anmelden.png');
  }, skip: ziel == null);
}
