// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Daten und Aufrufe der Haupt-API fuer den ZEV (Zusammenschluss zum
/// Eigenverbrauch). Die Rechnungen stellt smart-me aus (betreut von Axova);
/// das Portal legt sie aus dem Archiv-Postfach ab, ordnet sie ueber die
/// Mail-Aliase den Wohnungen zu und meldet Bewohnerwechsel an Axova. Die App
/// erstellt keine Abrechnung (Entscheid Stefan 28.11.2026).

DateTime? _iso(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
double? _zahl(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int? _ganz(Object? v) => v is int ? v : (v is num ? v.toInt() : (v is String ? int.tryParse(v) : null));
String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

/// 12.5 → "12.50", Schweizer Schreibweise mit Apostroph ab 1000.
String chfText(double? chf) {
  if (chf == null) return '–';
  final s = chf.abs().toStringAsFixed(2);
  final teile = s.split('.');
  final ganz = teile[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '’');
  return '${chf < 0 ? '−' : ''}CHF $ganz.${teile[1]}';
}

/// 1234.5 → "1’235 kWh".
String kwhText(double? kwh) {
  if (kwh == null) return '–';
  final s = kwh.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '’');
  return '$s kWh';
}

/// 27.892 → "27.9 Rp./kWh".
String rpText(double? rp) => rp == null ? '–' : '${rp.toStringAsFixed(1)} Rp./kWh';

String tagText(DateTime? d) => d == null ? '–' : datumText(d);

/// Eine Tarifposition, so wie sie aus dem PDF gelesen wurde.
class Position {
  Position({required this.name, this.kwh, this.preis, this.total});
  final String name;
  final double? kwh;

  /// CHF je kWh.
  final double? preis;
  final double? total;

  bool get solar => name.toLowerCase().contains('solar');

  factory Position.aus(Map<String, dynamic> j) =>
      Position(name: _text(j['name']) ?? 'Position', kwh: _zahl(j['kwh']), preis: _zahl(j['preis']), total: _zahl(j['total']));
}

/// Eine ZEV-Rechnung (eigene Liste oder Admin-Listen).
class Rechnung {
  Rechnung({
    required this.id,
    this.stweg,
    this.objekt,
    this.betreff,
    this.absender,
    this.nummer,
    this.datum,
    this.von,
    this.bis,
    this.empfangen,
    this.betrag,
    this.positionen = const [],
    this.bezahlt = false,
    this.bezahltAm,
    this.hatPdf = false,
    this.pdfGroesse,
    this.zuordnung,
    this.wohnungId,
    this.wohnung,
    this.bewohner,
    this.alias,
    this.mailStatus,
    this.letzteAenderung,
    this.lesbar = true,
  });

  final int id;
  final int? stweg;
  final String? objekt;
  final String? betreff;
  final String? absender;
  final String? nummer;
  final DateTime? datum;
  final DateTime? von;
  final DateTime? bis;
  final DateTime? empfangen;
  final double? betrag;
  final List<Position> positionen;
  final bool bezahlt;
  final DateTime? bezahltAm;
  final bool hatPdf;
  final int? pdfGroesse;

  /// `wohnung`, `allgemein` oder `unzugeordnet` (Admin-Listen).
  final String? zuordnung;
  final int? wohnungId;
  final String? wohnung;
  final String? bewohner;
  final String? alias;

  /// Stand der erneuten Mail (`sent`, `failed`, …), nur Admin-Listen.
  final String? mailStatus;

  /// Letzte Zuordnungs-Aenderung aus dem Protokoll (Admin): "umgehaengt · Name".
  final String? letzteAenderung;

  /// Konnte der Server Betrag und Zeitraum aus dem PDF lesen?
  final bool lesbar;

  String get titel => objekt ?? betreff ?? 'ZEV-Rechnung ${nummer ?? '#$id'}';

  String get zeitraum => von == null && bis == null ? 'Zeitraum unbekannt' : '${tagText(von)} – ${tagText(bis)}';

  bool get allgemein => zuordnung == 'allgemein';

  double? get kwh {
    final mit = positionen.where((p) => p.kwh != null);
    return mit.isEmpty ? null : mit.fold<double>(0, (a, p) => a + p.kwh!);
  }

  factory Rechnung.aus(Map<String, dynamic> j) {
    final pos = j['positionen'];
    final la = j['letzte_aenderung'];
    return Rechnung(
      id: _ganz(j['id']) ?? 0,
      stweg: _ganz(j['stweg']),
      objekt: _text(j['objekt']),
      betreff: _text(j['betreff']),
      absender: _text(j['absender']),
      nummer: _text(j['rechnungsnummer']),
      // ISO-Felder der API (L2); die alten Textfelder bleiben fuer das Web
      datum: _iso(j['rechnungsdatum_iso']),
      von: _iso(j['zeitraum_von_iso']),
      bis: _iso(j['zeitraum_bis_iso']),
      empfangen: _iso(j['empfangen_am'])?.toLocal(),
      betrag: _zahl(j['betrag_chf']),
      positionen: [
        if (pos is List)
          for (final p in pos)
            if (p is Map<String, dynamic>) Position.aus(p),
      ],
      bezahlt: j['bezahlt'] == true,
      bezahltAm: _iso(j['bezahlt_am'])?.toLocal(),
      hatPdf: j['has_pdf'] == true,
      pdfGroesse: _ganz(j['pdf_size']),
      zuordnung: _text(j['zuordnung']),
      wohnungId: _ganz(j['wohnung_id']),
      wohnung: _text(j['bezeichnung']),
      bewohner: _text(j['bewohner_name']),
      alias: _text(j['alias_address']),
      mailStatus: _text(j['remail_status']),
      letzteAenderung: la is Map
          ? [
              if (la['aktion'] != null) '${la['aktion']}'.replaceAll('umgehaengt', 'umgehängt'),
              if (_iso(la['zeit']) case final z?) datumText(z.toLocal()),
              ?_text(la['name']),
            ].join(' · ')
          : null,
      lesbar: j['parse_ok'] != false,
    );
  }
}

/// Verbrauch eines Jahres aus den eigenen Rechnungen (Server, L3).
class Jahr {
  Jahr({required this.jahr, this.anzahl = 0, this.kwh = 0, this.solarKwh = 0, this.netzKwh = 0, this.anteil = 0, this.chf = 0, this.rpSolar, this.rpNetz});
  final int jahr;
  final int anzahl;
  final double kwh;
  final double solarKwh;
  final double netzKwh;

  /// Solaranteil in Prozent.
  final int anteil;
  final double chf;
  final double? rpSolar;
  final double? rpNetz;

  factory Jahr.aus(Map<String, dynamic> j) => Jahr(
        jahr: _ganz(j['jahr']) ?? 0,
        anzahl: _ganz(j['anzahl']) ?? 0,
        kwh: _zahl(j['kwh']) ?? 0,
        solarKwh: _zahl(j['solar_kwh']) ?? 0,
        netzKwh: _zahl(j['netz_kwh']) ?? 0,
        anteil: _ganz(j['solar_anteil']) ?? 0,
        chf: _zahl(j['chf']) ?? 0,
        rpSolar: _zahl(j['rp_kwh_solar']),
        rpNetz: _zahl(j['rp_kwh_netz']),
      );
}

/// Strompreis des Netzbetreibers (ElCom, Standardprodukt) – nur zum Vergleich,
/// nie in Tarife (Entscheid Stefan 28.11.2026). Die App fragt nie selbst bei
/// der ElCom an, sondern die API (GET /api/strompreis/elcom).
class Netzpreis {
  Netzpreis({required this.jahr, required this.rp, this.gemeinde, this.netzbetreiber, this.kategorie, this.veraltet = false});
  final int jahr;
  final double rp;
  final String? gemeinde;
  final String? netzbetreiber;
  final String? kategorie;
  final bool veraltet;

  factory Netzpreis.aus(Map<String, dynamic> j) => Netzpreis(
        jahr: _ganz(j['jahr']) ?? 0,
        rp: _zahl((j['rp_kwh'] as Map?)?['total']) ?? 0,
        gemeinde: _text(j['gemeinde']),
        netzbetreiber: _text(j['netzbetreiber']),
        kategorie: _text(j['kategorie']),
        veraltet: j['veraltet'] == true,
      );
}

/// Rechte in einer STWEG mit ZEV (L1).
class ZevRechte {
  const ZevRechte({this.lesen = false, this.schreiben = false, this.alias = false});
  final bool lesen;
  final bool schreiben;

  /// Alias-Domain und -Prefix (nur Technik/Praesident).
  final bool alias;

  factory ZevRechte.aus(Object? j) =>
      j is Map ? ZevRechte(lesen: j['lesen'] == true, schreiben: j['schreiben'] == true, alias: j['alias'] == true) : const ZevRechte();
}

/// Eine STWEG mit ZEV.
class Zev {
  Zev({required this.stweg, this.aktiv = true, this.haeuser = const [], this.rechte = const ZevRechte(), this.unzugeordnet = 0});
  final int stweg;
  final bool aktiv;
  final List<int> haeuser;
  final ZevRechte rechte;
  final int unzugeordnet;

  String get name {
    final h = haeuser.isEmpty ? '' : ' · Haus ${haeuser.join(', ')}';
    return '${stweg == 8 ? 'MEG' : 'STWEG $stweg'}$h';
  }

  factory Zev.aus(Map<String, dynamic> j) => Zev(
        stweg: _ganz(j['stweg']) ?? 0,
        aktiv: j['aktiv'] != false,
        haeuser: [for (final h in (j['haeuser'] as List? ?? const [])) ?_ganz(h)],
        rechte: ZevRechte.aus(j['rechte']),
        unzugeordnet: _ganz(j['unzugeordnet']) ?? 0,
      );
}

/// GET /api/zev/uebersicht.
class Uebersicht {
  Uebersicht({this.zevs = const [], this.bewohner = false, this.ohneStweg, this.pollerZuletzt, this.pollerFehler, this.einrichtbar = const []});
  final List<Zev> zevs;

  /// Gehoert die Person zu einer Wohnung in einer ZEV-STWEG?
  final bool bewohner;

  /// Unzugeordnete Rechnungen ohne STWEG (nur Technik/Praesident).
  final int? ohneStweg;
  final DateTime? pollerZuletzt;
  final String? pollerFehler;

  /// STWEGs ohne ZEV-Konfiguration (nur Technik/Praesident).
  final List<int> einrichtbar;

  List<Zev> get admin => [for (final z in zevs) if (z.rechte.lesen) z];

  factory Uebersicht.aus(Map<String, dynamic> j) {
    final p = j['poller'];
    return Uebersicht(
      zevs: [for (final z in (j['zevs'] as List? ?? const [])) if (z is Map<String, dynamic>) Zev.aus(z)],
      bewohner: j['bewohner'] == true,
      ohneStweg: _ganz(j['unzugeordnet_ohne_stweg']),
      pollerZuletzt: p is Map ? _iso(p['letzter_abruf'])?.toLocal() : null,
      pollerFehler: p is Map ? _text(p['fehler']) : null,
      einrichtbar: [for (final x in (j['einrichtbar'] as List? ?? const [])) ?_ganz(x)],
    );
  }
}

/// Eine Wohnung mit Alias (GET /api/zev/wohnungen/:stweg).
class AliasWohnung {
  AliasWohnung({this.wohnungId, required this.bezeichnung, this.eigentuemer, this.alias, this.bewohner, this.bewohnerMail, this.rolle, this.weiterleitung = const [], this.bereit = false});
  final int? wohnungId;
  final String bezeichnung;
  final String? eigentuemer;
  final String? alias;
  final String? bewohner;
  final String? bewohnerMail;
  final String? rolle;
  final List<String> weiterleitung;
  final bool bereit;

  bool get allgemein => wohnungId == null;

  factory AliasWohnung.aus(Map<String, dynamic> j) => AliasWohnung(
        wohnungId: _ganz(j['wohnung_id']),
        bezeichnung: _text(j['bezeichnung']) ?? 'Wohnung',
        eigentuemer: _text(j['eigentuemer_name']),
        alias: _text(j['alias_address']),
        bewohner: _text(j['bewohner_name']),
        bewohnerMail: _text(j['bewohner_email']),
        rolle: _text(j['bewohner_rolle']),
        weiterleitung: [for (final g in (j['goto'] as List? ?? const [])) '$g'],
        bereit: j['sync_ready'] == true,
      );
}

/// Konfiguration einer ZEV-STWEG (GET/PUT /api/zev/config/:stweg).
class ZevKonfig {
  ZevKonfig({
    required this.stweg,
    this.aktiv = false,
    this.aliasDomain = 'rosenweg9.ch',
    this.aliasPrefix = 'zev',
    this.archiv,
    this.rechnungsadresse,
    this.allgemein,
    this.axova,
    this.notizen,
    this.eigentuemerSiehtMieter = false,
  });
  final int stweg;
  bool aktiv;
  String aliasDomain;
  String aliasPrefix;
  String? archiv;
  String? rechnungsadresse;
  String? allgemein;
  String? axova;
  String? notizen;
  bool eigentuemerSiehtMieter;

  factory ZevKonfig.aus(int stweg, Map<String, dynamic> j) => ZevKonfig(
        stweg: stweg,
        aktiv: j['aktiv'] == true,
        aliasDomain: _text(j['alias_domain']) ?? 'rosenweg9.ch',
        aliasPrefix: _text(j['alias_prefix']) ?? 'zev',
        archiv: _text(j['archiv_mailbox']),
        rechnungsadresse: _text(j['invoice_email']),
        allgemein: _text(j['allgemein_email']),
        axova: _text(j['axova_email']),
        notizen: _text(j['notizen']),
        eigentuemerSiehtMieter: j['eigentuemer_sieht_mieter'] == true,
      );

  Map<String, Object?> get json => {
        'aktiv': aktiv,
        'alias_domain': aliasDomain,
        'alias_prefix': aliasPrefix,
        'archiv_mailbox': archiv ?? '',
        'invoice_email': rechnungsadresse ?? '',
        'allgemein_email': allgemein ?? '',
        'axova_email': axova ?? '',
        'notizen': notizen ?? '',
        'eigentuemer_sieht_mieter': eigentuemerSiehtMieter,
      };
}

/// Meldung eines Bewohnerwechsels an den Messdienst (GET /api/zev/wechsel/:stweg).
class Wechsel {
  Wechsel({this.wohnung, this.name, this.rolle, this.ab, this.alias, this.gemeldet, this.status});
  final String? wohnung;
  final String? name;
  final String? rolle;
  final DateTime? ab;
  final String? alias;
  final DateTime? gemeldet;

  /// Status in der Freigabe-Outbox: pending, freigegeben, gesendet, abgelehnt, fehler.
  final String? status;

  String get statusText => switch (status) {
        'pending' => 'wartet auf Freigabe',
        'freigegeben' => 'freigegeben',
        'gesendet' => 'an Axova gesendet',
        'abgelehnt' => 'abgelehnt',
        'fehler' => 'Fehler beim Senden',
        _ => 'unbekannt',
      };

  factory Wechsel.aus(Map<String, dynamic> j) => Wechsel(
        wohnung: _text(j['bezeichnung']),
        name: _text(j['name']),
        rolle: _text(j['rolle']),
        ab: _iso(j['gueltig_ab']),
        alias: _text(j['alias_address']),
        gemeldet: _iso(j['processed_at'])?.toLocal(),
        status: _text(j['outbox_status']),
      );
}

/// Ergebnis des Alias-Abgleichs mit Mailcow.
class Abgleich {
  Abgleich({this.ok = false, this.abgeglichen = 0, this.total = 0, this.grund, this.probleme = const []});
  final bool ok;
  final int abgeglichen;
  final int total;
  final String? grund;
  final List<String> probleme;

  factory Abgleich.aus(Map<String, dynamic> j) => Abgleich(
        ok: j['ok'] == true,
        abgeglichen: _ganz(j['synced']) ?? 0,
        total: _ganz(j['total']) ?? 0,
        grund: _text(j['reason']),
        probleme: [
          for (final r in (j['results'] as List? ?? const []))
            if (r is Map && r['synced'] != true) '${r['bezeichnung'] ?? '?'}: ${r['reason'] ?? 'nicht abgeglichen'}',
        ],
      );
}

/// Neuigkeiten fuer die Abfrage im Hintergrund (GET /api/zev/neuigkeiten).
class Neues {
  Neues({this.rechnungen = const [], this.unzugeordnet = const []});
  final List<Rechnung> rechnungen;
  final List<({int id, int? stweg})> unzugeordnet;

  factory Neues.aus(Map<String, dynamic> j) => Neues(
        rechnungen: [for (final r in (j['rechnungen'] as List? ?? const [])) if (r is Map<String, dynamic>) Rechnung.aus(r)],
        unzugeordnet: [
          for (final r in (j['unzugeordnet'] as List? ?? const []))
            if (r is Map && _ganz(r['id']) != null) (id: _ganz(r['id'])!, stweg: _ganz(r['stweg'])),
        ],
      );
}

/// Aufrufe der Haupt-API.
class ZevApi {
  ZevApi(this.api);
  final RosenwegApi api;

  Future<Uebersicht> uebersicht() async => Uebersicht.aus(await api.objekt('/api/zev/uebersicht'));

  Future<List<Rechnung>> meineRechnungen() async {
    final j = await api.objekt('/api/zev/meine-rechnungen');
    return [for (final r in (j['rechnungen'] as List? ?? const [])) if (r is Map<String, dynamic>) Rechnung.aus(r)];
  }

  Future<List<Jahr>> statistik() async {
    final j = await api.objekt('/api/zev/meine-statistik');
    return [for (final r in (j['jahre'] as List? ?? const [])) if (r is Map<String, dynamic>) Jahr.aus(r)];
  }

  /// Netzstrom Kaiseraugst (AEW, H4) fuer [jahr]; null ohne Daten.
  Future<Netzpreis?> netzpreis(int jahr) async {
    try {
      return Netzpreis.aus(await api.objekt('/api/strompreis/elcom?gemeinde=4252&jahr=$jahr&kategorie=H4'));
    } on ApiFehler catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Neues> neuigkeiten() async => Neues.aus(await api.objekt('/api/zev/neuigkeiten'));

  Future<void> bezahlt(int id, bool bezahlt) => api.post('/api/zev/rechnung/$id/bezahlt', {'bezahlt': bezahlt});

  // ── Abrechnen (Ausschuss, Verwaltung, Technik) ──

  Future<ZevKonfig> konfig(int stweg) async {
    final j = await api.objekt('/api/zev/config/$stweg');
    return ZevKonfig.aus(stweg, (j['config'] as Map?)?.cast<String, dynamic>() ?? const {});
  }

  Future<ZevKonfig> konfigSpeichern(ZevKonfig k) async {
    final j = await api.put('/api/zev/config/${k.stweg}', k.json);
    final c = j is Map ? j['config'] : null;
    return c is Map<String, dynamic> ? ZevKonfig.aus(k.stweg, c) : k;
  }

  Future<List<AliasWohnung>> wohnungen(int stweg) async {
    final j = await api.objekt('/api/zev/wohnungen/$stweg');
    return [for (final w in (j['wohnungen'] as List? ?? const [])) if (w is Map<String, dynamic>) AliasWohnung.aus(w)];
  }

  /// Aliase der STWEG in Mailcow anlegen bzw. auf den aktuellen Bewohner
  /// umbiegen (L11: kein Abgleich mit smart-me, dafuer gibt es keine Schnittstelle).
  Future<Abgleich> aliaseAbgleichen(int stweg) async {
    final j = await api.post('/api/zev/sync/$stweg');
    return j is Map<String, dynamic> ? Abgleich.aus(j) : Abgleich();
  }

  Future<List<Rechnung>> unzugeordnet() async {
    final j = await api.objekt('/api/zev/unzugeordnet');
    return [for (final r in (j['rechnungen'] as List? ?? const [])) if (r is Map<String, dynamic>) Rechnung.aus(r)];
  }

  Future<List<Rechnung>> zugeordnet(int stweg) async {
    final j = await api.objekt('/api/zev/rechnungen/$stweg');
    return [for (final r in (j['rechnungen'] as List? ?? const [])) if (r is Map<String, dynamic>) Rechnung.aus(r)];
  }

  Future<List<Wechsel>> wechsel(int stweg) async {
    final j = await api.objekt('/api/zev/wechsel/$stweg');
    return [for (final w in (j['wechsel'] as List? ?? const [])) if (w is Map<String, dynamic>) Wechsel.aus(w)];
  }

  /// Rechnung einer Wohnung oder (wohnungId null) dem Allgemeinzaehler der
  /// [stweg] zuordnen bzw. umhaengen. [nochmalsMailen]: Rechnung samt PDF an
  /// den neuen Empfaenger schicken. Liefert den Fehler der Mail, falls sie nicht ging.
  Future<String?> zuordnen(int id, {int? wohnungId, required int stweg, bool nochmalsMailen = false}) async {
    final j = await api.post('/api/zev/rechnung/$id/zuordnen', {
      'wohnung_id': wohnungId ?? 'allgemein',
      'stweg': stweg,
      'remail': nochmalsMailen,
    });
    if (j is Map && nochmalsMailen && j['remail'] == false) return _text(j['remail_error']) ?? 'Die Mail ging nicht.';
    return null;
  }

  static String pdfPfad(int id) => '/api/zev/rechnung/$id/pdf';
}
