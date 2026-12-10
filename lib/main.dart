// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'abfrage.dart';
import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';

/// Abfrage im Hintergrund (Android WorkManager, iOS BGAppRefreshTask): eigener
/// Isolate, meldet still mit der bestehenden Anmeldung an, nie auf geteilten
/// Telefonen. Meldet neue Rechnungen und (Admins) wartende Zuordnungen.
@pragma('vm:entry-point')
void hintergrund() => HintergrundAbfrage.ausfuehren(appAngaben, zevAbfrage);

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; an Stationen still per Kerberos;
/// auf geteilten Telefonen ueber Rosenweg Geraet) und der Updater
/// (aus auf Rosenweg-Stationen und mit Rosenweg Geraet). Erst danach kommt
/// [Haupt]; sie meldet die Abfrage im Hintergrund beim System an.
///
/// push: Meldungen ueber FCM, sonst eigene Verbindung (rosenweg_basis
/// docs/push.md). Jede Meldung stoesst die Abfrage sofort an; bei offener App
/// laedt die Ansicht neu ([neueDaten]).
///
/// vorfuehrung: im Play-Build „Vorführung ansehen“ mit der Attrappe (erfundene
/// Rechnungen und Verbraeuche, kein Server; PDF ebenfalls aus der Attrappe).
/// RW_ATTRAPPE=1 startet gleich die Vorfuehrung.
void main() {
  Attrappe? attrappe; // die der laufenden Vorfuehrung (PDF)
  rosenwegStarten(
    appAngaben,
    (sitzung) => Haupt(
      sitzung: sitzung,
      // Vorfuehrung: nichts beim System anmelden
      hintergrund: vorfuehrungLaeuft ? null : () => HintergrundAbfrage.anmelden(appAngaben, hintergrund),
      pdf: vorfuehrungLaeuft ? attrappe?.pdf : null,
    ),
    push: RosenwegPush(beiNachricht: (_) => neueDaten.value++),
    vorfuehrung: RosenwegVorfuehrung(
      transport: () => attrappe = Attrappe(),
      text: 'Beispiel-Rechnungen und Verbräuche erfundener Wohnungen',
    ),
  );
}
