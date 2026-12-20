# SRG Remote für Mac, Windows und iPhone

Der Rechner verwaltet einen gemeinsamen Testzustand. Zwei oder mehr Browser bedienen dieselbe Simulation über das lokale Netzwerk. Das Bild ist eine Skizze. Der Prototyp verbindet sich weder mit einer Kamera noch mit OBS und läuft mit Python 3.9 oder neuer. Nur die QR-Anzeige benötigt zusätzlich ReportLab. Keine Installation auf dem iPhone erforderlich.

## Inbetriebnahme

1. ZIP entpacken und im Ordner mit `remote.py` ein Terminal öffnen. Alle Dateien zusammen lassen.
2. Die lokale IPv4-Adresse des **Rechners** ermitteln. Auf dem Mac unter Systemeinstellungen → Netzwerk → aktiver Anschluss → Details → TCP/IP. Unter Windows zeigt `ipconfig` die IPv4-Adresse des verwendeten Adapters.
3. Im folgenden Beispiel überall `192.168.1.25` durch diese Rechneradresse ersetzen. Die Sony-Adresse ist dafür ungeeignet. Nur im eigenen, vertrauenswürdigen Testnetz starten.

macOS

```sh
python3 remote.py --ip 192.168.1.25
```

Windows

```powershell
py -3 remote.py --ip 192.168.1.25
```

4. Die angezeigte Adresse inklusive Port 8787 auf dem Rechner und in Safari auf dem iPhone öffnen. Beide Geräte müssen sich im LAN erreichen können. Jeweils den achtstelligen Testcode aus dem Terminal eingeben. Keine Kamera- oder OBS-Passwörter verwenden.
5. Für ein Symbol auf dem iPhone in Safari „Teilen“ → „Zu Home-Bildschirm hinzufügen“ → „Als Web-App öffnen“ wählen. Beim separaten Start kann der Code erneut erforderlich sein. Dieselbe Rechneradresse beibehalten, etwa durch eine DHCP-Reservierung.
6. Zum Beenden im Terminal Ctrl+C drücken. Jeder Neustart erzeugt einen neuen Testcode. Einzelne Sitzungen gelten höchstens acht Stunden.

Für einen reinen Rechnertest das Argument `--ip` weglassen. Dann ist nur die lokale Adresse 127.0.0.1 freigeschaltet. Öffnen der HTML-Datei allein startet keinen Server. Bei Verbindungsproblemen die gewählte Schnittstelle, lokale Netzberechtigung, Gastnetz-Isolation und die Firewallregel für den lokalen TCP-Port 8787 prüfen. Keine Internet-Portfreigabe einrichten.

## QR-Code für die Web-App

Für die QR-Anzeige einmal im selben Python-Umfeld ReportLab installieren. Bei verwaltetem Python im Projektordner eine virtuelle Umgebung verwenden.

macOS

```sh
python3 -m venv .venv
.venv/bin/python -m pip install "reportlab>=4,<5"
.venv/bin/python remote.py --ip 192.168.1.25
```

Windows

```powershell
py -3 -m venv .venv
.venv\Scripts\python.exe -m pip install "reportlab>=4,<5"
.venv\Scripts\python.exe remote.py --ip 192.168.1.25
```

Auch hier die Beispieladresse ersetzen. Nach der Anmeldung am Rechner den Bereich „iPhone verbinden“ öffnen, den QR-Code mit der iPhone-Kamera scannen und den achtstelligen Testcode eingeben. Der QR-Code enthält nur die lokale Adresse. Ohne ReportLab die Adresse in Safari eintippen.

## Bedienproben

- Am Rechner „Tracking“ wählen. Am iPhone „Nah“ drücken. Beide Ansichten sollen sich angleichen. Tasten 1 bis 4 wechseln ebenfalls das Profil. Im Test ändert sich die Skizze auch im Pausenmodus.
- „Nur Vorschau“ wählen, per Direktschnitt auf die ausgewählte Kamera schalten und die Person das Bild verlassen lassen. Nach drei Sekunden muss die Rückfahrt gesperrt bleiben. Erst auf „Reserve“ schneiden. Die Übersicht darf jetzt erscheinen.
- Die Person wieder eintreten lassen, die Live-Automatik im Test bestätigen und die Vorschau beobachten. Ein manueller OBS-Schnitt ändert die Automatik nicht. „Pause“ hält die Simulation an und deaktiviert die Live-Freigabe. „Stopp“ bzw. Escape beendet alle simulierten Fahrten. Mit „Tracking“ wieder starten.

- „Kamera B“ wählen, außerhalb des Programms „Ruhig“ und „Nah“ speichern, die Größe wechseln und das Preset abrufen. Kamera A behält ihre Werte. Je Kamera ist ein Preset im Arbeitsspeicher verfügbar. Referenzpositionen echter Motoren sind nicht enthalten.
- Über „Links“, „Stand“ und „Rechts“ die Laufrichtung ändern. Bei aktivem Tracking versetzt die Skizze die Zielperson so, dass vor ihr Platz bleibt. Das Bewegungsprofil verändert die Übergangszeit.
- Bei aktiver Verfolgung „Kameraregie“ und „Bildgröße“ einschalten. Die Demonstration wechselt etwa alle zwölf Sekunden die Perspektive und prüft alle acht Sekunden den Ausschnitt außerhalb des Programms. Die Skizze zeigt weiter die oben ausgewählte Kamera. Die automatische Regie betrifft im Vorschaumodus nur die Vorschau. Die Demo nimmt an, dass beide Ansichten dieselbe Person zeigen.
- Die Diagnose enthält die tatsächliche HTTP-Antwortzeit des Browsers. Ohne Video bleiben die übrigen Messwerte leer.

## Stream Deck und Companion

In Bitfocus Companion die Verbindung „Generic HTTP Requests“ hinzufügen. Für eine Taste einen POST an die angezeigte Basisadresse mit angehängtem `/companion` wählen. Ein Beispiel ist `http://192.168.1.25:8787/companion`. Den Wert von `X-Deck-Key` bei jedem Serverstart aus dem Terminal übernehmen. Für das Testnetz gelten die Hinweise unten.

Header als JSON

```json
{"Content-Type":"application/json","X-Deck-Key":"SCHLUESSEL_AUS_DEM_TERMINAL"}
```

Beispiel für den JSON-Body

```json
{"cmd":"Halbnah"}
```

Erlaubte Werte sind Kamera A, Kamera B, Tracking, Pause, Stopp, Totale, Standard, Halbnah, Nah, Ruhig, Normal, Sport, Vorschau und Status. Großschreibung beachten. Kamera A bzw. B wählt die gemeinsam bediente Kamera aus. Die Taste löst keinen Programmschnitt aus. Die Antwort enthält unter anderem `cam`, `mode`, `speed`, `preview`, `program` und `live`. Für eine Abfrage ohne Änderung `{"cmd":"Status"}` senden. Die Schnittstelle für Companion erwartet Anfragen ohne Browser-Origin und erlaubt keine Live-Freigabe.

## Reichweite und Sicherheit

Der Prototyp verwendet kurze HTTP-Abfragen im Abstand von etwa 350 ms. Bei WLAN-Ausfall kann die Anzeige veraltet sein. Das ist kein Not-Aus. Es gibt keine motorische Wirkung. Die Live-Simulation nimmt eine verfügbare unabhängige Reserve an. Die OBS-Anzeige bildet nur die Szenenentscheidung ab und simuliert keine tatsächlichen OBS-Übergänge.

HTTP überträgt den Testcode, den Companion-Schlüssel und die Sitzungskennung unverschlüsselt. Nur mit fiktiven Zuständen im isolierten Testnetz verwenden. Für HTTPS zusätzlich `--cert zertifikat.pem --key schluessel.pem` mit einem auf beiden Geräten vertrauenswürdigen, zur IP-Adresse passenden Zertifikat angeben. Die Schlüsseldatei getrennt vom Projekt aufbewahren. Vor jeder echten Geräteanbindung die im PDF beschriebenen Berechtigungen und Schutzmaßnahmen umsetzen.

## Tests

`python3 -B test_remote.py -v` auf macOS bzw. `py -3 -B test_remote.py -v` unter Windows prüft die Logik und HTTP-Verarbeitung ohne Netzwerk. Die Tests ersetzen keinen Versuch auf einem iPhone.
