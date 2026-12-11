// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Angaben der App fuer rosenweg_basis.
///
/// kennung = applicationId (Android) = Bundle-ID (iOS/macOS) = GTK-ID (Linux)
/// = Schema des Ruecksprungs (ch.rosenweg4303.zev:/anmeldung, in Authentik
/// bei rosenweg-apps eintragen) = Paket im App-Katalog (/apps, Updater).
const appAngaben = RosenwegApp(
  kennung: 'ch.rosenweg4303.zev',
  name: 'Rosenweg ZEV',
  ordner: 'rosenweg-zev',
  beschreibung: 'Stromrechnungen aus dem ZEV deines Hauses: ansehen, als bezahlt markieren, Verbrauch und Solaranteil; für Ausschuss und Verwaltung das Zuordnen.',
  quelle: 'https://github.com/Rosenweg/rosenweg-zev',
  logo: AssetImage('assets/logo/rosenweg-zev-512.png'),
  // Farbe des Anmeldeschirms wie der Logo-Grund (assets/logo/erzeugen.sh GRUPPE);
  // neue-app.sh setzt sie aus werkzeug/logo/flutter-apps.txt
  gruppe: RosenwegGruppe.bewohner,
  // Farbe nach der freigeschalteten Funktion (rosenweg_basis docs/gruppenfarbe.md):
  // rot Bewohner (eigene Rechnungen), blau Ausschuss/Verwaltung (Abrechnen),
  // blau auch Technik/Praesident (dazu Alias-Einstellungen, alle STWEGs)
  farbGruppen: {RosenwegGruppe.verwaltung},
);

/// Zaehlt Meldungen (FCM oder eigene Verbindung), solange die App offen ist:
/// die Ansicht laedt dann neu (main.dart `RosenwegPush(beiNachricht: ...)`).
/// Die Vorfuehrung (`--dart-define=RW_ATTRAPPE=1` oder „Vorführung ansehen“
/// im Play-Build) steht in main.dart (`RosenwegVorfuehrung`).
final neueDaten = ValueNotifier<int>(0);

/// Laeuft gerade die Vorfuehrung (Play-Build „Vorführung ansehen“ oder
/// RW_ATTRAPPE=1)? Dann nichts Echtes: nichts beim System an- oder abmelden,
/// keine Erinnerungen planen, Einstellungen nur im Speicher.
bool get vorfuehrungLaeuft => rosenwegAttrappeSchalter || RosenwegVorfuehrung.laeuft.value;
