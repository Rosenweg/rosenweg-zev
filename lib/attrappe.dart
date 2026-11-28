// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'zev.dart';

/// Antwortet wie die Haupt-API (ZEV, ElCom-Vergleich), mit erfundenen Daten –
/// keine echten Personen, Wohnungen oder Rechnungen. Fuer Tests,
/// Bildschirmfotos und Entwicklung ohne Server (--dart-define=RW_ATTRAPPE=1).
///
/// Vorgabe: Erika Muster wohnt in STWEG 3 (Haus 9) und ist dort im Ausschuss
/// (darf abrechnen). [gruppen] und [zevs] aendern das fuer Tests.
class Attrappe implements Transport {
  Attrappe({
    this.gruppen = const ['r9-eigentuemer', 'stweg3-ausschuss'],
    this.zevs = const [3],
    this.zugriff = 'write',
  }) {
    _anlegen();
  }

  final List<String> gruppen;

  /// STWEGs mit aktivem ZEV.
  final List<int> zevs;

  /// Seitenrecht `wohnungsverwaltung` (none/read/write).
  final String zugriff;

  final anfragen = <({String methode, String pfad, Object? koerper})>[];
  final erzwungen = <String, ApiAntwort>{};

  bool get _tp => gruppen.any((g) => g == 'technik' || g == 'präsident');
  bool _admin(int stweg) =>
      _tp || (zugriff != 'none' && (gruppen.contains('stweg$stweg-ausschuss') || gruppen.contains('stweg$stweg-verwaltung')));
  bool _schreiben(int stweg) => _admin(stweg) && (_tp || zugriff == 'write');

  final _rechnungen = <Map<String, dynamic>>[];
  final _konfig = <int, Map<String, dynamic>>{};
  final _wohnungen = <int, List<Map<String, dynamic>>>{};

  Map<String, dynamic> _r(int id, int stweg, String zuordnung, {int? wohnung, String? bezeichnung, String? bewohner, String? email,
          required String von, required String bis, required double solar, required double netz, bool bezahlt = false, String? alias}) {
    final sTot = (solar * 0.2045 * 100).round() / 100;
    final nTot = (netz * 0.2871 * 100).round() / 100;
    final grund = 18.0;
    return {
      'id': id, 'stweg': stweg, 'wohnung_id': wohnung, 'bezeichnung': bezeichnung, 'bewohner_name': bewohner, 'bewohner_email': email,
      'zuordnung': zuordnung, 'alias_address': alias,
      'betreff': 'Ihre Stromabrechnung', 'absender': 'rechnung@smart-me.example', 'objekt': 'Musterweg 9, Wohnung ${bezeichnung ?? '?'}',
      'empfangen_am': '${_iso(bis)}T08:15:00Z', 'pdf_filename': 'Rechnung_$id.pdf', 'pdf_size': 48213, 'has_pdf': true,
      'rechnungsnummer': 'ZEV-2026-${1000 + id}', 'rechnungsdatum': bis, 'zeitraum_von': von, 'zeitraum_bis': bis,
      'rechnungsdatum_iso': _iso(bis), 'zeitraum_von_iso': _iso(von), 'zeitraum_bis_iso': _iso(bis),
      'betrag_chf': ((sTot + nTot + grund) * 100).round() / 100,
      'positionen': [
        {'name': 'Solarstrom ZEV', 'kwh': solar, 'preis': 0.2045, 'total': sTot},
        {'name': 'Netzstrom', 'kwh': netz, 'preis': 0.2871, 'total': nTot},
        {'name': 'Messung und Verwaltung', 'kwh': null, 'preis': null, 'total': grund},
      ],
      'bezahlt': bezahlt, 'bezahlt_am': bezahlt ? '${_iso(bis)}T18:00:00Z' : null, 'remail_status': null, 'parse_ok': true,
    };
  }

  static String _iso(String ddmmyyyy) {
    final t = ddmmyyyy.split('.');
    return '${t[2]}-${t[1]}-${t[0]}';
  }

  void _anlegen() {
    for (final n in zevs) {
      _konfig[n] = {
        'stweg': n, 'aktiv': true, 'alias_domain': 'rosenweg9.example', 'alias_prefix': 'zev', 'archiv_mailbox': 'smartme@rosenweg9.example',
        'invoice_email': 'rechnungen@verwaltung.example', 'axova_email': 'messdienst@axova.example', 'allgemein_email': 'ausschuss@rosenweg9.example',
        'notizen': 'Ablesung jeweils Ende Quartal.', 'eigentuemer_sieht_mieter': false,
      };
      _wohnungen[n] = [
        for (final (i, b, name, rolle) in [
          (n * 100 + 1, '9.EG.1', 'Erika Muster', 'eigentuemer'),
          (n * 100 + 2, '9.1OG.1', 'Max Beispiel', 'mieter'),
          (n * 100 + 3, '9.1OG.2', 'Lea Probst', 'bewohner'),
          (n * 100 + 4, '9.2OG.1', null, null),
        ])
          {
            'wohnung_id': i, 'bezeichnung': b, 'typ': 'wohnung', 'eigentuemer_name': name ?? 'Hans Vorlage',
            'alias_address': name == null ? null : 'zev.${name.toLowerCase().replaceAll(' ', '.')}@rosenweg9.example',
            'bewohner_name': name, 'bewohner_email': name == null ? null : '${name.toLowerCase().replaceAll(' ', '.')}@example.org',
            'bewohner_rolle': rolle, 'goto': name == null ? <String>[] : ['${name.toLowerCase().replaceAll(' ', '.')}@example.org', 'smartme@rosenweg9.example'],
            'sync_ready': name != null,
          },
        {
          'wohnung_id': null, 'bezeichnung': 'Allgemeinzähler', 'typ': 'allgemein', 'alias_address': 'zev.allgemein@rosenweg9.example',
          'bewohner_name': null, 'bewohner_email': null, 'bewohner_rolle': 'allgemein',
          'goto': ['ausschuss@rosenweg9.example', 'smartme@rosenweg9.example'], 'sync_ready': true,
        },
      ];
    }
    final s = zevs.first;
    final eigene = s * 100 + 1;
    _rechnungen.addAll([
      _r(1, s, 'wohnung', wohnung: eigene, bezeichnung: '9.EG.1', bewohner: 'Erika Muster', email: 'erika.muster@example.org',
          von: '01.01.2025', bis: '31.03.2025', solar: 412, netz: 298, bezahlt: true),
      _r(2, s, 'wohnung', wohnung: eigene, bezeichnung: '9.EG.1', bewohner: 'Erika Muster', email: 'erika.muster@example.org',
          von: '01.04.2025', bis: '30.06.2025', solar: 588, netz: 121, bezahlt: true),
      _r(3, s, 'wohnung', wohnung: eigene, bezeichnung: '9.EG.1', bewohner: 'Erika Muster', email: 'erika.muster@example.org',
          von: '01.07.2025', bis: '30.09.2025', solar: 604, netz: 96),
      _r(4, s, 'wohnung', wohnung: eigene, bezeichnung: '9.EG.1', bewohner: 'Erika Muster', email: 'erika.muster@example.org',
          von: '01.10.2025', bis: '31.12.2025', solar: 233, netz: 517),
      _r(5, s, 'wohnung', wohnung: s * 100 + 2, bezeichnung: '9.1OG.1', bewohner: 'Max Beispiel', email: 'max.beispiel@example.org',
          von: '01.10.2025', bis: '31.12.2025', solar: 190, netz: 402),
      _r(6, s, 'allgemein', von: '01.10.2025', bis: '31.12.2025', solar: 310, netz: 280, bezeichnung: 'Allgemein'),
      _r(7, s, 'unzugeordnet', von: '01.10.2025', bis: '31.12.2025', solar: 205, netz: 377, bezeichnung: '9.1OG.2',
          alias: 'zev.l.probst@rosenweg9.example'),
    ]);
  }

  /// Fuer Tests: eine neue eigene Rechnung und eine neue unzugeordnete kommen an.
  void neueRechnungen() {
    final s = zevs.first;
    _rechnungen.add(_r(8, s, 'wohnung', wohnung: s * 100 + 1, bezeichnung: '9.EG.1', bewohner: 'Erika Muster', email: 'erika.muster@example.org',
        von: '01.01.2026', bis: '31.03.2026', solar: 350, netz: 330));
    _rechnungen.add(_r(9, s, 'unzugeordnet', von: '01.01.2026', bis: '31.03.2026', solar: 100, netz: 100, bezeichnung: '?'));
  }

  bool _meine(Map<String, dynamic> r) => r['bewohner_email'] == 'erika.muster@example.org';

  List<Map<String, dynamic>> _statistik() {
    final jahre = <int, Map<String, double>>{};
    for (final r in _rechnungen.where(_meine)) {
      final j = int.parse('${r['zeitraum_von_iso']}'.substring(0, 4));
      final m = jahre.putIfAbsent(j, () => {'n': 0, 'kwh': 0, 's': 0, 'chf': 0, 'sc': 0, 'nc': 0});
      m['n'] = m['n']! + 1;
      m['chf'] = m['chf']! + (r['betrag_chf'] as num);
      for (final p in r['positionen'] as List) {
        if (p['kwh'] == null) continue;
        m['kwh'] = m['kwh']! + p['kwh'];
        if ('${p['name']}'.toLowerCase().contains('solar')) {
          m['s'] = m['s']! + p['kwh'];
          m['sc'] = m['sc']! + p['total'];
        } else {
          m['nc'] = m['nc']! + p['total'];
        }
      }
    }
    return [
      for (final e in (jahre.entries.toList()..sort((a, b) => b.key.compareTo(a.key))))
        {
          'jahr': e.key, 'anzahl': e.value['n']!.round(), 'kwh': e.value['kwh'], 'solar_kwh': e.value['s'],
          'netz_kwh': e.value['kwh']! - e.value['s']!, 'solar_anteil': (e.value['s']! / e.value['kwh']! * 100).round(),
          'chf': (e.value['chf']! * 100).round() / 100,
          'rp_kwh_solar': e.value['s']! > 0 ? (e.value['sc']! / e.value['s']! * 10000).round() / 100 : null,
          'rp_kwh_netz': (e.value['nc']! / (e.value['kwh']! - e.value['s']!) * 10000).round() / 100,
        },
    ];
  }

  ApiAntwort _fehler(int status, String text) => (status: status, json: {'error': text});

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final z = erzwungen.remove('$methode $pfad');
    if (z != null) return z;
    final uri = Uri.parse(pfad);
    final p = uri.path;
    final b = koerper is Map ? koerper : const {};
    if (methode == 'GET' && p == '/api/auth/me') {
      return (status: 200, json: {
        'user': {
          'id': 7, 'username': 'erika.muster', 'name': 'Erika Muster', 'email': 'erika.muster@example.org', 'role': 'user',
          'groups': gruppen, 'permissions': {if (zugriff != 'none') 'wohnungsverwaltung': zugriff},
        },
      });
    }
    if (methode == 'GET' && p == '/api/zev/uebersicht') {
      final offen = <int, int>{};
      for (final r in _rechnungen) {
        if (r['zuordnung'] == 'unzugeordnet') offen[r['stweg'] as int] = (offen[r['stweg']] ?? 0) + 1;
      }
      final admin = zevs.any(_admin);
      return (status: 200, json: {
        'zevs': [
          for (final n in zevs)
            {
              'stweg': n, 'aktiv': _konfig[n]?['aktiv'] != false, 'haeuser': n == 3 ? [9] : [n],
              'rechte': {'lesen': _admin(n), 'schreiben': _schreiben(n), 'alias': _tp},
              if (_admin(n)) 'unzugeordnet': offen[n] ?? 0,
            },
        ],
        'bewohner': true, 'admin': admin, 'unzugeordnet_ohne_stweg': _tp ? 0 : null,
        'poller': admin ? {'letzter_abruf': DateTime.now().subtract(const Duration(minutes: 4)).toUtc().toIso8601String(), 'fehler': null} : null,
        'einrichtbar': _tp ? [for (final n in [1, 2, 4, 5, 6, 7, 8]) if (!zevs.contains(n)) n] : <int>[],
      });
    }
    if (methode == 'GET' && p == '/api/zev/meine-rechnungen') {
      return (status: 200, json: {
        'rechnungen': [
          for (final r in _rechnungen.reversed)
            if (_meine(r)) {...r}..remove('bewohner_email'),
        ],
      });
    }
    if (methode == 'GET' && p == '/api/zev/meine-statistik') return (status: 200, json: {'jahre': _statistik()});
    if (methode == 'GET' && p == '/api/zev/neuigkeiten') {
      return (status: 200, json: {
        'rechnungen': [
          for (final r in _rechnungen.reversed)
            if (_meine(r))
              {'id': r['id'], 'objekt': r['objekt'], 'betrag_chf': r['betrag_chf'], 'zeitraum_von_iso': r['zeitraum_von_iso'],
               'zeitraum_bis_iso': r['zeitraum_bis_iso'], 'bezahlt': r['bezahlt']},
        ],
        'unzugeordnet': [
          for (final r in _rechnungen)
            if (r['zuordnung'] == 'unzugeordnet' && _admin(r['stweg'] as int)) {'id': r['id'], 'stweg': r['stweg']},
        ],
      });
    }
    if (methode == 'GET' && p == '/api/strompreis/elcom') {
      final jahr = int.tryParse(uri.queryParameters['jahr'] ?? '') ?? DateTime.now().year;
      final preise = {2024: 29.471, 2025: 28.105, 2026: 27.892, 2027: 29.855};
      final t = preise[jahr];
      if (t == null) return _fehler(404, 'Keine ElCom-Daten');
      return (status: 200, json: {
        'quelle': 'elcom', 'gemeinde': 'Kaiseraugst', 'bfs': 4252, 'jahr': jahr, 'kategorie': 'H4', 'netzbetreiber': 'AEW Energie AG',
        'rp_kwh': {'total': t, 'energie': 11.4, 'netz': 12.23, 'abgaben': 0.762, 'kev': 2.3, 'messung': 1.2}, 'chf_kwh': t / 100,
        'stand': DateTime.now().toUtc().toIso8601String(),
      });
    }
    var m = RegExp(r'^/api/zev/rechnung/(\d+)/bezahlt$').firstMatch(p);
    if (methode == 'POST' && m != null) {
      final r = _rechnungen.where((r) => r['id'] == int.parse(m![1]!) && _meine(r)).firstOrNull;
      if (r == null) return _fehler(403, 'Kein Zugriff');
      r['bezahlt'] = b['bezahlt'] == true;
      r['bezahlt_am'] = r['bezahlt'] == true ? DateTime.now().toUtc().toIso8601String() : null;
      return (status: 200, json: {'ok': true, 'bezahlt': r['bezahlt']});
    }
    if (methode == 'GET' && p == '/api/zev/unzugeordnet') {
      if (!zevs.any(_admin)) return _fehler(403, 'Keine Berechtigung');
      return (status: 200, json: {
        'rechnungen': [for (final r in _rechnungen) if (r['zuordnung'] == 'unzugeordnet' && _admin(r['stweg'] as int)) {...r}..remove('positionen')],
      });
    }
    m = RegExp(r'^/api/zev/(config|wohnungen|rechnungen|wechsel|sync)/(\d+)$').firstMatch(p);
    if (m != null) {
      final n = int.parse(m[2]!);
      if (!_admin(n)) return _fehler(403, 'Nur Ausschuss und Verwaltung dieser STWEG');
      switch ('$methode ${m[1]}') {
        case 'GET config':
          return (status: 200, json: {'config': _konfig[n] ?? {'stweg': n, 'aktiv': false, 'alias_domain': 'rosenweg9.example', 'alias_prefix': 'zev'}});
        case 'PUT config':
          if (!_schreiben(n)) return _fehler(403, 'Schreiben nur für den Ausschuss dieser STWEG');
          final alt = _konfig[n] ?? const {};
          if (!_tp && (b['alias_domain'] != alt['alias_domain'] || b['alias_prefix'] != alt['alias_prefix'])) {
            return _fehler(403, 'Alias-Domain und Alias-Prefix ändern nur Technik oder Präsident.');
          }
          _konfig[n] = {...alt, ...b.cast<String, dynamic>(), 'stweg': n};
          return (status: 200, json: {'ok': true, 'config': _konfig[n]});
        case 'GET wohnungen':
          return (status: 200, json: {'config': _konfig[n], 'wohnungen': _wohnungen[n] ?? [], 'rechte': {'lesen': true, 'schreiben': _schreiben(n), 'alias': _tp}});
        case 'POST sync':
          if (!_schreiben(n)) return _fehler(403, 'Schreiben nur für den Ausschuss dieser STWEG');
          final w = _wohnungen[n] ?? [];
          return (status: 200, json: {
            'ok': true, 'synced': w.where((x) => x['sync_ready'] == true).length, 'total': w.length,
            'results': [for (final x in w) {...x, 'synced': x['sync_ready'] == true, if (x['sync_ready'] != true) 'reason': 'kein Bewohnername'}],
          });
        case 'GET rechnungen':
          return (status: 200, json: {
            'rechnungen': [
              for (final r in _rechnungen.reversed)
                if (r['stweg'] == n && r['zuordnung'] != 'unzugeordnet')
                  {...r, 'letzte_aenderung': r['id'] == 5 ? {'aktion': 'umgehaengt', 'zeit': '2026-01-12T10:00:00Z', 'name': 'Hans Vorlage'} : null}
                    ..remove('positionen')
                    ..remove('bewohner_email'),
            ],
          });
        case 'GET wechsel':
          return (status: 200, json: {
            'wechsel': [
              {'bezeichnung': '9.1OG.1', 'name': 'Max Beispiel', 'rolle': 'mieter', 'gueltig_ab': '2025-09-01',
               'alias_address': 'zev.max.beispiel@rosenweg9.example', 'processed_at': '2025-09-01T03:10:00Z', 'outbox_status': 'gesendet'},
            ],
          });
      }
    }
    m = RegExp(r'^/api/zev/rechnung/(\d+)/zuordnen$').firstMatch(p);
    if (methode == 'POST' && m != null) {
      final r = _rechnungen.where((r) => r['id'] == int.parse(m![1]!)).firstOrNull;
      if (r == null) return _fehler(404, 'Rechnung nicht gefunden');
      if (!_schreiben(r['stweg'] as int)) return _fehler(403, 'Diese Rechnung gehört zu keiner deiner STWEGs. Bitte Technik fragen.');
      final allg = b['wohnung_id'] == 'allgemein';
      final w = allg ? null : (_wohnungen[r['stweg']] ?? []).where((x) => x['wohnung_id'] == b['wohnung_id']).firstOrNull;
      r
        ..['zuordnung'] = allg ? 'allgemein' : 'wohnung'
        ..['wohnung_id'] = w?['wohnung_id']
        ..['bezeichnung'] = w?['bezeichnung']
        ..['bewohner_name'] = w?['bewohner_name']
        ..['bewohner_email'] = w?['bewohner_email'];
      return (status: 200, json: {'ok': true, if (b['remail'] == true) 'remail': true});
    }
    return _fehler(404, 'Nicht gefunden: $methode $pfad');
  }

  /// Ein erfundenes PDF (eine Seite „Musterrechnung“) fuer [r].
  Future<DateiDaten> pdf(Rechnung r) async => DateiDaten(name: 'zev-rechnung-${r.id}.pdf', bytes: musterPdf('Musterrechnung ZEV #${r.id}'), typ: 'application/pdf');
}

/// Kleinstes gueltiges PDF mit einer Zeile Text.
Uint8List musterPdf(String text) {
  final t = text.replaceAll(RegExp(r'[()\\]'), '');
  final inhalt = 'BT /F1 24 Tf 72 720 Td ($t) Tj ET';
  final objekte = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length ${inhalt.length} >>\nstream\n$inhalt\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final s = StringBuffer('%PDF-1.4\n');
  final stellen = <int>[];
  for (var i = 0; i < objekte.length; i++) {
    stellen.add(s.length);
    s.write('${i + 1} 0 obj\n${objekte[i]}\nendobj\n');
  }
  final xref = s.length;
  s.write('xref\n0 ${objekte.length + 1}\n0000000000 65535 f \n');
  for (final o in stellen) {
    s.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  s.write('trailer\n<< /Size ${objekte.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return Uint8List.fromList(latin1.encode(s.toString()));
}
