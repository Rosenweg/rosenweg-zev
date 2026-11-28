<p align="center"><img src="assets/logo/rosenweg-zev-512.png" width="96" alt="Logo"></p>
<h1 align="center">Rosenweg ZEV</h1>
<p align="center">Stromrechnungen aus dem ZEV deines Hauses: ansehen, als bezahlt markieren, Verbrauch und Solaranteil; für Ausschuss und Verwaltung das Zuordnen.</p>
<p align="center"><a href="docs/anleitung.md">Anleitung</a> · <a href="https://www.rosenweg4303.ch/apps">Herunterladen</a></p>

Angelegt mit `werkzeug/neue-app.sh` aus der App-Vorlage von
[rosenweg-basis](https://github.com/Rosenweg/rosenweg-basis). Anmeldung, API,
Gerüst, Updater, PDF-Ansicht, Benachrichtigungen und Logo kommen aus der Basis;
hier steht nur, was diese App eigen macht.

Die Rechnungen stellt smart-me aus (Messdienst Axova). Das Portal legt sie aus
dem Archiv-Postfach ab und ordnet sie über Mail-Aliase den Wohnungen zu; die App
zeigt sie, lässt zuordnen und umhängen und meldet nichts selbst an smart-me.

| Bereich | Wer | API |
|---|---|---|
| Rechnungen, PDF, „bezahlt“ | alle mit Wohnung in einer STWEG mit ZEV | `GET /api/zev/meine-rechnungen`, `/rechnung/:id/pdf`, `POST …/bezahlt` |
| Verbrauch je Jahr | dito | `GET /api/zev/meine-statistik`, `GET /api/strompreis/elcom` (nur Vergleich) |
| Abrechnen | Ausschuss/Verwaltung dieser STWEG (Recht `wohnungsverwaltung`), Technik, Präsident | `GET /api/zev/uebersicht`, `/unzugeordnet`, `/rechnungen/:stweg`, `/wohnungen/:stweg`, `/wechsel/:stweg`, `/config/:stweg`, `POST /sync/:stweg`, `POST /rechnung/:id/zuordnen` |
| Benachrichtigungen | alle; „wartet auf Zuordnung“ nur Admins | `GET /api/zev/neuigkeiten` (HintergrundAbfrage der Basis) |

Welche STWEGs einen ZEV haben, meldet der Server (`/api/zev/uebersicht`); die
Auswahl erscheint erst ab zwei. Haus 9 steht nirgends fest.

## Läuft auf

| Plattform | Datei | Grenzen |
|---|---|---|
| Linux (Debian 13, Stationen und eigene Rechner) | `rosenweg-zev_<version>_amd64.deb` | Stationen bekommen das Paket vom PXE-Server (os-stationen), dort ist der Updater aus |
| Android 8 und neuer | `rosenweg-zev-<version>.apk` (Rosenweg-Schlüssel) | auf geteilten Telefonen meldet Rosenweg Gerät an und ab |
| Windows 10/11 | `Rosenweg-ZEV-<version>-Setup.exe` | unsigniert, solange kein Code-Signing-Zertifikat da ist (SmartScreen fragt einmal) |
| macOS 11 und neuer | `Rosenweg-ZEV-<version>.dmg` | ohne Apple Developer ID ad hoc signiert (Gatekeeper fragt beim ersten Start) |
| iOS/iPadOS | – | baut in CI ohne Signatur, verteilt wird erst mit dem Apple Developer Program |

Herunterladen: [www.rosenweg4303.ch/apps](https://www.rosenweg4303.ch/apps).

## Bedienung

Siehe [docs/anleitung.md](docs/anleitung.md).

## Entwickeln

```sh
# rosenweg-basis daneben auschecken, dann lokal gegen sie bauen:
printf 'dependency_overrides:\n  rosenweg_basis:\n    path: ../rosenweg-basis\n' > pubspec_overrides.yaml
flutter pub get
flutter run -d macos                       # oder linux, windows, ein Handy
flutter run -d macos --dart-define=RW_ATTRAPPE=1   # ohne Server, mit Vorführdaten (lib/attrappe.dart)
flutter analyze && flutter test
RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart   # Bildschirmfotos
```

Vor dem Commit `pubspec_overrides.yaml` entfernen und `flutter pub get` laufen lassen –
`pubspec.lock` darf nicht auf `../rosenweg-basis` zeigen (die CI bricht sonst ab).

| Ordner | Inhalt |
|---|---|
| `lib/app.dart` | `RosenwegApp`: Kennung `ch.rosenweg4303.zev`, Name, Logo, Gruppenfarben |
| `lib/zev.dart` | Daten und API-Aufrufe |
| `lib/daten.dart` | gemeinsamer Stand (Übersicht, Rechnungen, Verbrauch, Netzpreis) |
| `lib/abfrage.dart` | Abfrage im Hintergrund, Benachrichtigungen |
| `lib/seiten/` | Rechnungen, Rechnung, Verbrauch, Abrechnen, Konfiguration |
| `lib/attrappe.dart` | Vorführdaten statt der API (Tests, Bildschirmfotos) |
| `assets/logo/` | Logo aus dem Baukasten der Basis: `sh assets/logo/erzeugen.sh ../rosenweg-basis` |
| `linux/paket/` | Debian-Paket (`bauen.sh`, im Bau-Container `im-container.sh`), `paket.conf` = Vorlage für os-stationen |
| `macos/installer/` | DMG (`bauen.sh`) |
| `windows/installer/` | Inno-Setup-Installer |
| `.github/workflows/` | `app.yml` (Bau, Release) und `apps.yml` (an /apps) – die Arbeit macht rosenweg-basis |

## Veröffentlichen

1. Version in `pubspec.yaml` erhöhen (`version: x.y.z+n`, Baunummer immer mit).
2. Pull Request, CI grün (Linux und Android), Merge auf main.
3. Die CI baut alle fünf Plattformen, legt das Release `vx.y.z` an und schickt
   APK, `.deb`, DMG und Installer an `/apps`. Ohne neue Version passiert nach dem
   Merge nur die CI.
4. Stationen: `linux/paket/paket.conf` in os-stationen (`pakete/rosenweg-zev/`)
   mit Version und Prüfsumme nachführen.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Logo-Zeichen: siehe rosenweg-basis
`werkzeug/logo/zeichen/LIZENZEN.md`.
