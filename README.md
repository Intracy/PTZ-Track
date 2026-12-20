# PTZ Track für macOS

Lokales Personentracking für die Sony SRG-X400. Die Mac-App verwendet FFmpeg für RTSP (TCP/UDP), Apple Vision für die Erkennung und Sony CGI für begrenzte Schwenk-, Neige- und Zoomschritte. Kein Cloud-Dienst, keine Videoaufzeichnung.

## Start

Erforderlich sind macOS mit Xcode Command Line Tools, Homebrew, FFmpeg und pkg-config. Getestet auf Apple Silicon mit macOS 15. Die App wird lokal gegen die installierten FFmpeg-Bibliotheken gebaut.

```sh
brew install ffmpeg pkgconf
git clone https://github.com/Intracy/PTZ-Track.git
cd PTZ-Track
bash build.sh run
```

Alternativ nach dem Klonen im Finder „Start.command“ doppelklicken. Der Starter verwendet die vorhandene `PTZ-Track.app`, solange sich die Quellen nicht ändern. Nach einem größeren FFmpeg-Update mit `bash build.sh run` neu bauen. Bei der ersten Netzwerkverbindung kann macOS nach dem Zugriff auf das lokale Netzwerk fragen. Bei fehlendem Zugriff versucht die Anwendung den Verbindungsaufbau erneut.

1. RTSP-Adresse ohne Zugangsdaten eintragen, z. B. `rtsp://192.168.1.25:554/media/video1`. Je nach Kamera auch `/video1`. Für PTZ eine IPv4-Adresse verwenden.
2. TCP oder UDP wählen und **Verbinden** drücken. Wenn der Stream Anmeldedaten verlangt, diese zuvor in die separaten Felder eingeben. Andernfalls die Felder erst für Sony CGI ausfüllen. Die Kamera selbst bleibt beim Verbinden stehen.
3. Orange markiert den Kandidaten, Grün eine bestätigte Person. Bei Gleichstand entscheidet die Nähe zur Mitte. Nach drei Sekunden ohne Zuordnung beginnt eine neue Suche. Die Verfolgung ist geometrisch, ohne Gesichtserkennung. Bei Kreuzungen, Verdeckungen und harten Bildschnitten sind Zielwechsel möglich.
4. Über 1–4 zwischen Weit, Zwei-Drittel, Halb und Nah wechseln. Die ersten beiden messen die Körperhöhe (45 % bzw. 66,7 %), die anderen die Oberkörperhöhe (70 % bzw. 86 %). Bei fehlendem Ganzkörpertreffer verwendet die App im Standardmodus den Oberkörper und sperrt dann den Zoom. „Ruhig“, „Normal“ und „Sport“ ändern Totzone und Reaktion.
5. Für echte Bewegung nur in einer betreuten Probe mit freiem Schwenkbereich die Kamera-Anmeldung eingeben. **Position abfragen** prüft Sony CGI per HTTP Digest (Port 80). **Ein Testschritt** sendet eine begrenzte Korrektur bei erkanntem Ziel. **PTZ freigeben** aktiviert dauerhafte Nachführung. Esc oder Stopp sperrt weitere Fahrbefehle. Ein bereits gesendeter CGI-Schritt läuft bis zur Zielposition. Der Positionsabruf zeigt die rohen Sony-Werte.
6. Nur vertrauenswürdige lokale Netze verwenden. Die Kamera-Protokolle sind hier unverschlüsselt. Zugangsdaten bleiben im laufenden Prozess. Die letzte RTSP-Adresse ohne Benutzerinfo und Query wird lokal in den Mac-Einstellungen gespeichert. Deshalb nie geheime Tokens in den Pfad schreiben. Nach der Probe die App beenden. Keine echten Adressen, Passwörter oder Aufnahmen einchecken.

## OBS Studio

In OBS Studio den lokalen WebSocket-Server (Version 5, Port 4455) und den Studio-Modus aktivieren. Dann in „OBS-Regie“ das WebSocket-Passwort, die exakten Namen der Ziel- und Reserveszene sowie bei Bedarf den Namen der Sony-Quelle eintragen. Werte werden beim Verbinden übernommen. Für Änderungen trennen und erneut verbinden.

- Vorschau ist der Standard. Bei ruhigem Ausschnitt nach 0,8 Sekunden die Zielszene vorschlagen, bei drei Sekunden Zielverlust die Reserve. „Ziel zeigen“ und „Reserve zeigen“ folgen dem freigegebenen Modus. Programmschnitte sind ausdrücklich über die Checkbox zu aktivieren. Ein externer Szenenwechsel setzt die Freigabe nicht zurück.
- **Preset leer lassen**, wenn es mehrere verschiedene OBS-Eingänge derselben Kamera gibt oder wenn die Sony außerhalb von OBS live eingesetzt wird. Im Zweifel keine Rückfahrt. Für den optionalen Abruf genau eine eindeutige OBS-Quelle in allen Szenen wiederverwenden. Vorher mit einem Testsignal überprüfen.
- Die Rückfahrt benötigt aktives Sony CGI Tracking, ein bereits eingerichtetes Kamera-Preset, eine OBS-Verbindung und wiederholte aktuelle Meldungen außerhalb des Programms. Die App legt keine Presets an. Nach Abruf ist die Nachführung gesperrt. Ein gestarteter Preset-Abruf wird von der Sony zu Ende gefahren. Während der Rückfahrt nicht auf die Kamera schneiden. Die App hat keine Kontrolle über andere Regieplätze.
- Nach Verbindungsverlust oder Esc bleibt die Live-Automatik aus. Für OBS erneut manuell verbinden. Die OBS-Logik ist mit Testnachrichten geprüft. Vor Produktion den tatsächlichen Szenenaufbau testen.

### Grenzen und Betriebsarten

- Sony CGI ist die bevorzugte Steuerung. Der Test mit der SRG-X400 bestätigte RTSP (H.265 1080p50), Personenerkennung und einen einzelnen Neigeschritt mit Positionsrückmeldung. Dauerbetrieb, Schwenk und optischer Zoom benötigen einen Probelauf am konkreten Aufbau. Die Nachführung ist nicht für unbeaufsichtigten Betrieb freigegeben.
- VISCA over IP (UDP 52381) ist experimentell. Vor einer Fahrt muss die Kamera auf eine Positionsabfrage antworten. Beim bisherigen Test blieb die Antwort aus. Bei UDP-Ausfall kann ein Stopp verloren gehen. Eine unabhängige Möglichkeit zum Anhalten bereithalten.
- Bildalter bezieht sich auf den lokalen Weg ab Dekodierung. Die gesamte Verzögerung von der Kamera zum Motor ist nicht automatisch gemessen. Die Vorhersage verwendet zunächst 80 ms. Bei ausbleibender Analyse (250 ms) wird die Steuerung gesperrt. Es gibt keine automatische Suchfahrt bei unbekanntem Programmstatus.
- Die ältere [Regiesimulation](Simulator/START.md) ist eine getrennte Testumgebung für zwei virtuelle Kameras, Companion und Mobilbedienung. Sie kann keine echten Fahrten oder OBS-Schnitte auslösen.
- Weitere Ausbaustufen sind in [ROADMAP.md](ROADMAP.md) beschrieben.

## Entwicklung

```sh
bash test.sh
bash build.sh probe
.build/probe /Pfad/zum/Testclip.mp4
```

Die Tests prüfen den Regler mit künstlichen Bewegungen und dekodieren erzeugte H.264- und H.265-Clips. Die Probe wertet bis zu 60 Frames mit Vision aus und schickt keine Fahrbefehle. Die Simulation benötigt Python 3, für ihren QR-Test optional ReportLab.

[Sony SRG-X400 Support](https://www.sony.com/electronics/support/ptz-and-remote-cameras-ptz-cameras/srg-x400) · [Sony CGI Command List](https://pro.sony/support/res/manuals/E776/ba2eb983d7ce445ab18afc783c068418/E7761001M.pdf)
