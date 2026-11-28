// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'zev.dart';

/// Laedt ein PDF (mit dem Token der Anmeldung; in der Attrappe erfunden).
typedef PdfLaden = Future<DateiDaten> Function(Rechnung r);

/// Gemeinsamer Stand der App: Uebersicht (welche STWEGs, welche Rechte),
/// eigene Rechnungen, Verbrauch und der Netzstrompreis zum Vergleich.
class ZevDaten extends ChangeNotifier {
  ZevDaten(this.sitzung, {PdfLaden? pdf}) : _pdf = pdf; // ignore: prefer_initializing_formals

  final RosenwegSitzung sitzung;
  late final api = ZevApi(sitzung.api);
  final PdfLaden? _pdf;

  Uebersicht? uebersicht;
  List<Rechnung>? rechnungen;
  List<Jahr>? jahre;

  /// Netzstrom je Jahr (ElCom) – nur Vergleich.
  final netzpreise = <int, Netzpreis?>{};
  Object? fehler;
  bool laedt = false;

  /// Gewaehlte STWEG im Bereich „Abrechnen“ (Auswahl erst ab zwei ZEVs).
  int? _stweg;

  bool get admin => (uebersicht?.admin.isNotEmpty ?? false) || (uebersicht?.ohneStweg != null);

  List<Rechnung> get offen => [for (final r in rechnungen ?? const <Rechnung>[]) if (!r.bezahlt) r];
  List<Rechnung> get bezahlt => [for (final r in rechnungen ?? const <Rechnung>[]) if (r.bezahlt) r];

  /// STWEG im Bereich „Abrechnen“: die gewaehlte, sonst die erste mit Recht.
  Zev? get zev {
    final liste = uebersicht?.admin ?? const <Zev>[];
    if (liste.isEmpty) return null;
    return liste.where((z) => z.stweg == _stweg).firstOrNull ?? liste.first;
  }

  void stwegWaehlen(int nr) {
    _stweg = nr;
    notifyListeners();
  }

  Future<void> laden() async {
    laedt = true;
    fehler = null;
    notifyListeners();
    try {
      uebersicht = await api.uebersicht();
      rechnungen = await api.meineRechnungen();
      jahre = await api.statistik();
      await _netzpreiseLaden();
    } catch (e) {
      fehler = e;
      Protokoll.schreiben('ZEV laden', e);
    } finally {
      laedt = false;
      notifyListeners();
    }
  }

  /// Netzstrom fuer die Jahre mit Rechnungen (und das laufende), einmal je
  /// Sitzung. Fehlt er, fehlt nur der Vergleich.
  Future<void> _netzpreiseLaden() async {
    final heute = DateTime.now().year;
    final gesucht = {heute, for (final j in jahre ?? const <Jahr>[]) j.jahr}.where((j) => j >= 2009 && j <= heute + 1);
    for (final j in gesucht) {
      if (netzpreise.containsKey(j)) continue;
      try {
        netzpreise[j] = await api.netzpreis(j);
      } catch (e) {
        Protokoll.schreiben('Netzstrompreis $j', e);
      }
    }
  }

  /// Netzstrom des Jahres (null: keine ElCom-Daten).
  Netzpreis? netzpreis(int jahr) => netzpreise[jahr];

  Future<void> bezahltSetzen(Rechnung r, bool b) async {
    await api.bezahlt(r.id, b);
    await laden();
  }

  Future<DateiDaten> pdf(Rechnung r) {
    final eigen = _pdf;
    if (eigen != null) return eigen(r);
    return sitzung.dateien.herunterladen(ZevApi.pdfPfad(r.id), name: 'zev-rechnung-${r.nummer ?? r.id}.pdf');
  }

  Rechnung? rechnung(int id) => rechnungen?.where((r) => r.id == id).firstOrNull;
}
