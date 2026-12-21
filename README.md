# PTZ Track für macOS

Lokales Personentracking für bis zu drei Sony SRG-X400 gleichzeitig. Die Mac-App verwendet FFmpeg für RTSP (TCP/UDP), Apple Vision für die Erkennung und Sony CGI für kontinuierliches Schwenken, Neigen und Zoomen. Kein Cloud-Dienst, keine Videoaufzeichnung.

## Start

Erforderlich sind macOS mit Xcode Command Line Tools, Homebrew, FFmpeg und pkg-config. Getestet auf Apple Silicon mit macOS 15. Die App wird lokal gegen die installierten FFmpeg-Bibliotheken gebaut.

```sh
brew install ffmpeg pkgconf
git clone https://github.com/Intracy/PTZ-Track.git
cd PTZ-Track
bash build.sh run
```

Alternativ nach dem Klonen im Finder „Start.command“ doppelklicken. Der Starter verwendet die vorhandene `PTZ-Track.app`, solange sich die Quellen nicht ändern. Nach einem größeren FFmpeg-Update mit `bash build.sh run` neu bauen. Bei der ersten Netzwerkverbindung kann macOS nach dem Zugriff auf das lokale Netzwerk fragen. Bei fehlendem Zugriff versucht die Anwendung den Verbindungsaufbau erneut.

**„PTZ automatisch“ ist beim Start eingeschaltet.** Sobald das Livebild eine Person bestätigt und die Kamera-Anmeldung vorliegt, kann die Sony direkt schwenken, neigen und zoomen. Für reine Bildanalyse das Häkchen vor dem Verbinden entfernen. Die OBS-Live-Freigabe bleibt davon unabhängig.

1. RTSP-Adresse ohne Zugangsdaten eintragen, z. B. `rtsp://192.168.1.25:554/media/video1`. Je nach Kamera auch `/video1`. Für PTZ eine IPv4-Adresse verwenden.
2. TCP oder UDP wählen und **Verbinden** drücken. Sony CGI benötigt Benutzer und Passwort der Kamera. Bei ungeschütztem RTSP kannst du diese auch nach dem Verbinden eingeben. Die Eingabe mit Return abschließen. Während du die Anmeldedaten bearbeitest, wartet die Automatik.
3. Orange markiert den Kandidaten. Grün bedeutet mindestens drei eindeutige Treffer über mindestens 250 ms, mit höchstens 150 ms Abstand. Die automatische Freigabe greift beim nächsten Steuertakt (50 ms). Im gewünschten Ausschnitt bleibt die Kamera ruhig. Bei Verdeckung oder uneindeutiger Zuordnung pausieren die Korrekturen bis zur erneuten Bestätigung. Nach drei Sekunden ohne Zuordnung beginnt eine neue Suche. Die Verfolgung ist geometrisch, ohne Gesichtserkennung. Bei Kreuzungen, Verdeckungen und harten Bildschnitten sind Zielwechsel möglich.
4. Über 1–4 zwischen Weit, Zwei-Drittel, Halb und Nah wechseln. Die ersten beiden messen die Körperhöhe (45 % bzw. 66,7 %), die anderen die Oberkörperhöhe (70 % bzw. 86 %). Bei fehlendem Ganzkörpertreffer verwendet die App im Standardmodus den Oberkörper und sperrt dann den Zoom. „Ruhig“, „Normal“ und „Sport“ ändern Totzone und Reaktion.
5. **Esc** oder **Alle stoppen** schaltet die PTZ-Automatik für alle Kameras aus. **Kamera stoppen** und **PTZ anhalten** wirken auf die ausgewählte Kamera. Zum Fortsetzen „PTZ automatisch“ wieder anhaken oder bei grünem Rahmen manuell freigeben. Die App sendet getrennte Stoppbefehle für den Kamerakopf und den Zoom. Ein manuell ausgelöster Testschritt fährt bis zur Zielposition. Nach einem reinen Bildausfall startet die eingeschaltete Automatik mit einer frischen Zielbestätigung erneut. Bei einem Steuerfehler, Protokollwechsel, **Position**, **Testschritt** oder **Zoom testen** bleibt die Automatik aus. Für diese Tests vorher den Haken entfernen. Videodateien lösen keine Fahrten aus.
6. Nur vertrauenswürdige lokale Netze verwenden. Die Kamera-Protokolle sind hier unverschlüsselt. Zugangsdaten bleiben im laufenden Prozess. Die letzte RTSP-Adresse ohne Benutzerinfo und Query wird lokal in den Mac-Einstellungen gespeichert. Deshalb nie geheime Tokens in den Pfad schreiben. Nach der Probe die App beenden. Keine echten Adressen, Passwörter oder Aufnahmen einchecken.

## Kamerasuche und Multiview

1. **Einstellungen** (⌘,) öffnet die Sony-Suche. Sie übernimmt das Suchverfahren des [Sony PTZ IP Setup Tool](https://github.com/Intracy/Sony-PTZ-IP-Setup-Tool) direkt in die Mac-App. Die App sendet auf aktiven IPv4-Netzen die Anfrage `ENQ:network` per UDP-Broadcast an Port 52380. Sie ändert keine Netzwerkeinstellungen. Broadcasts bleiben meist im lokalen Teilnetz. Bei fehlender Antwort die RTSP-Adresse von Hand eingeben.
2. In der Zeile einer Kamera **CAM 1**, **CAM 2** oder **CAM 3** auswählen. Die App übernimmt die Adresse für `/media/video1`. Ein bereits verbundener Platz muss vor dem Wechsel getrennt werden. Für jede Kamera nur einen Platz verwenden. Die App prüft auf doppelte Hostnamen bzw. identische IP-Adressen.
3. **Fertig** wählen. Für reine Bildanalyse zuerst **Esc** drücken. Auf jedem Platz bei Bedarf den Stream-Pfad anpassen, die Zugangsdaten eintragen und **Verbinden** wählen. Bei RTSP 401 oder 403 endet der Verbindungsversuch. Anmeldung oder Rechte prüfen und erneut verbinden. Die App merkt sich die Adressen je Platz. Passwörter werden beim Trennen gelöscht.
4. Eine kleine Vorschau anklicken oder **⌘1**, **⌘2**, **⌘3** drücken. Das große Bild und die Bedienelemente wechseln gemeinsam. Die Tasten **1–4** ändern die Einstellungsgröße der großen Ansicht. Das Umschalten lässt alle laufenden Verbindungen, Tracker und Motorfreigaben unverändert.

Jeder Platz hat eine eigene Personenauswahl, Bildgestaltung, Geschwindigkeit, Zoomgrenze und PTZ-Steuerung. Die Kameras können unterschiedliche Personen erfassen. Es gibt keinen Abgleich der Identität zwischen Perspektiven. Das Kürzel **PTZ aktiv** zeigt die Motorfreigabe auch im kleinen Bild an. **Esc** lässt die Bildanalyse weiterlaufen und schaltet zusätzlich die OBS-Live-Freigabe aus.

Die OBS-Regie lässt sich jeweils mit einer Kamera verbinden. Ein Klick auf eine andere Vorschau löst keinen Szenenwechsel aus. Für den Wechsel der Regiekamera zuerst die bisherige OBS-Verbindung trennen.

## Position und Blickraum

Unter der Vorschau wählst du **Mitte** oder **Drittel**. Die Auswahl bleibt auf dem Mac gespeichert. Sie ist unabhängig von der Einstellungsgröße. „⅔“ bestimmt die gewünschte Körperhöhe. „Drittel“ bestimmt die horizontale Position.

- **Mitte** hält den Bezugspunkt bei 50 % der Bildbreite.
- **Drittel** gibt der Bewegung Vorrang. Bei Bewegung nach rechts liegt das Ziel auf dem linken Drittel (33 %), bei Bewegung nach links auf dem rechten Drittel (67 %). Im Stand schätzt Vision die Kopfwendung aus den Positionen von Augen und Nase. Die Augenrichtung allein wird nicht ausgewertet. Bei unklarer Richtung kehrt die Zielposition weich zur Mitte zurück. Bei breiten Nahaufnahmen begrenzt die App den Versatz, damit die Person im Bild bleibt.
- **Weit und ⅔** orientieren sich an der Person. **Halb und Nah** beziehen die Position des zugeordneten Gesichts ein und nutzen den Oberkörper bei fehlenden Gesichtsmerkmalen. In Nah kann ein einzelnes großes Gesicht auch ohne Körpererkennung Schwenk und Neigung führen. Dann bleibt der Zoom gesperrt. Die App speichert keine Gesichtsmerkmale.
- Der grüne Punkt zeigt den Bezugspunkt, die gestrichelte Linie die horizontale Zielposition. Kleine Abweichungen bleiben innerhalb der Totzone. Die App schätzt die Hintergrundbewegung außerhalb der erkannten Personen, damit ein eigener Schwenk möglichst keinen Seitenwechsel auslöst.

Für eine reine Vorschau **Esc** drücken. Die angezeigten Sollwerte stehen auch dann zur Verfügung. Erst bei freigegebenem PTZ mit Kamera-Anmeldung setzt die App die Korrekturen über Sony CGI in echte Schwenk-, Neige- und Zoombewegungen um.

## Fenster auf dem Mac

Rot oder ⌘W schließt das Hauptfenster und beendet die Kamera- und OBS-Verbindung. Gelb oder ⌘M minimiert das Fenster. Die Nachführung läuft dabei weiter. Grün oder Ctrl-⌘-F wechselt in den Vollbildmodus und zurück. Die Vorschau passt sich der Fenstergröße an. Über das Menü „Fenster“ lässt sich ein minimiertes Fenster zurückholen.

## Schwenken und Neigen

Bei der automatischen Nachführung fährt der Kopf mit Sony CGI kontinuierlich. Die App sendet bei gleichbleibender Richtung und Geschwindigkeit keine neuen Bewegungsbefehle. Sie filtert kleine Schwankungen der Zielposition und bremst bei Annäherung an die Ziellinie. Für den Start ist eine größere Abweichung nötig als für das Weiterfahren. Bei einer Umkehr geht die Bewegung über Stopp. Sony CGI nutzt für Diagonalen eine gemeinsame Geschwindigkeitsstufe.

- **Ruhig** filtert am stärksten und beschleunigt langsam. Für Interviews und enge Ausschnitte hier beginnen.
- **Normal** reagiert schneller auf Bewegung. **Sport** erlaubt größere Geschwindigkeiten bei deutlichem Versatz.
- **Halb** und **Nah** begrenzen die Geschwindigkeit zusätzlich. Der manuelle **Testschritt** bleibt eine einzelne relative Fahrt und ist kein Beispiel für die kontinuierliche Regelung.
- Bei unklarer Zuordnung oder Zielverlust verwirft die App die Fahrvorgabe sofort. Je ein eigener Timer für Kopf und Zoom fordert spätestens nach 250 ms ohne frisches Bild einen Stopp an. Laufende Netzwerkaufrufe und die Mechanik können das Anhalten verzögern.
- **Bei Verbindungsabbruch oder Absturz kann die Kamera bis zur Bewegungsgrenze weiterfahren.** Vor dem Einsatz eine unabhängige Stoppmöglichkeit bereithalten. Bei unbestätigtem Stopp dort anhalten. Die kontinuierlichen Schwenk- und Neigebefehle wurden im Simulator geprüft. Vor einem Liveeinsatz die Bewegungen am realen Aufbau erproben.

## Zoomtempo

Unter dem Bildausschnitt wählst du die maximale Zoomgeschwindigkeit. „Zoom · wie Bewegung“ koppelt sie an Ruhig (2), Normal (4) oder Sport (6). Stufe 1 bis 7 setzt eine eigene Obergrenze, ohne Schwenken und Neigen zu verändern. Die Wahl bleibt auf dem Mac gespeichert. Für ruhige Nahaufnahmen mit Stufe 2 beginnen.

Die Fahrt beginnt auf Stufe 1 und beschleunigt abhängig vom Abstand zur Zielgröße. Vor Erreichen des Ausschnitts bremst sie ab. Das Bild muss für den Start stärker vom Ziel abweichen als für das Ende der Fahrt. Das verhindert unnötige Korrekturen bei kleinen Schwankungen der erkannten Körpergröße. Bei „Nah“ gilt die Oberkörperhöhe, die App erkennt keine Identitäten.

- **Zoom testen · 1,2 s** startet mit Sony CGI eine kurze Telefahrt ohne Personenbezug. Die Rampe erreicht in dieser Zeit höchstens Stufe 4. Die Kamera verbleibt im neuen Bildausschnitt. **Position** fragt die Achswerte ab.
- Die App sendet einen kontinuierlichen Zoomauftrag nur bei einer Änderung der Geschwindigkeit oder Richtung. Ein eigener Timer sendet bei abgelaufener Bildfreigabe, Testende oder beim normalen Beenden einen Stopp. Auch während eines Schwenks kann die Optik weiterfahren.
- **Bei einem Netzwerkausfall oder Absturz kann die Kamera bis zur Zoomgrenze weiterfahren.** Bei „Zoom-Stopp unbestätigt!“ die Kamera über einen unabhängigen Controller stoppen. Im Livebetrieb vorher die Steuerung proben.

## Langsamer Rückzoom bei Zielverlust

Bei **Weit, ⅔, Halb und Nah** gilt pro Kamera dieselbe Regel. Nach einem bestätigten Ziel und bei aktiver PTZ-Steuerung stoppt die aktuelle Fahrt, sobald die Zuordnung unsicher wird. Bleibt die Bestätigung drei Sekunden lang aus, zoomt die Kamera auf Stufe 1 kontinuierlich heraus. Schwenken und Neigen bleiben während der Suche stehen. Das gilt **auch auf Sendung und ohne OBS**.

- Ein einzelner Treffer unterbricht die Fahrt noch nicht. Sobald das Tracking wieder bestätigt ist, endet der Rückzoom. Die App stellt die zuvor gewählte Einstellungsgröße wieder her. Nach längerer Verdeckung kann auch eine andere Person erfasst werden.
- Ohne Ziel fährt der Zoom bis zum optischen Weitwinkelanschlag. Die App liest die Zoomposition aus und stoppt bei Null. Im Weitwinkel bleibt die Erkennung aktiv. Meldet die Kamera den Anschlag nicht, begrenzt die App den Fahrbefehl auf 60 Sekunden.
- Bei fehlendem oder zu altem Livebild, deaktivierter Motorsteuerung, Testfahrten und Videodateien startet kein Rückzoom. **Kamera stoppen** oder **Esc** bricht die Fahrt ab. Die Anzeigen **Rückzoom** und **Weitwinkel** zeigen den Zustand im Multiview.

## OBS Studio

In OBS Studio den lokalen WebSocket-Server (Version 5, Port 4455) und den Studio-Modus aktivieren. Dann in „OBS-Regie“ das WebSocket-Passwort und die exakten Namen der Ziel- und Reserveszene eintragen. Werte werden beim Verbinden übernommen. Für Änderungen trennen und erneut verbinden.

- Vorschau ist der Standard. Bei ruhigem Ausschnitt nach 0,8 Sekunden die Zielszene vorschlagen, bei drei Sekunden Zielverlust die Reserve. „Ziel zeigen“ und „Reserve zeigen“ folgen dem freigegebenen Modus. Programmschnitte sind ausdrücklich über die Checkbox zu aktivieren. Ein externer Szenenwechsel setzt die Freigabe nicht zurück.
- Bei Zielverlust bleibt der Szenenwechsel unabhängig vom Rückzoom. Der langsame Rückzoom ersetzt den bisherigen automatischen Preset-Abruf. Auch bei einer Live-Schaltung behält die Kamera ihre Schwenk- und Neigeposition bis zur erneuten Zielbestätigung.
- Nach Verbindungsverlust oder Esc bleibt die Live-Automatik aus. Für OBS erneut manuell verbinden. Die OBS-Logik ist mit Testnachrichten geprüft. Vor Produktion den tatsächlichen Szenenaufbau testen.

### Grenzen und Betriebsarten

- Sony CGI ist die bevorzugte Steuerung. Der Test mit der SRG-X400 bestätigte RTSP (H.265 1080p50), Personenerkennung sowie einzelne Schwenk- und Neigeschritte und eine kurze kontinuierliche Zoomfahrt mit Positionsrückmeldung. Das Einregeln auf eine laufende Person über längere Zeit am konkreten Aufbau prüfen. Die Nachführung ist nicht für unbeaufsichtigten Betrieb freigegeben.
- VISCA over IP (UDP 52381) ist experimentell. Vor einer Fahrt muss die Kamera auf eine Positionsabfrage antworten. Beim bisherigen Test blieb die Antwort aus. Bei UDP-Ausfall kann ein Stopp verloren gehen. Eine unabhängige Möglichkeit zum Anhalten bereithalten.
- Bildalter bezieht sich auf den lokalen Weg ab Dekodierung. Die gesamte Verzögerung von der Kamera zum Motor ist nicht automatisch gemessen. Die Vorhersage verwendet zunächst 80 ms. Bei ausbleibender Analyse (250 ms) wird die Steuerung gesperrt. Der Rückzoom ist unabhängig vom Programmstatus.
- Die ältere [Regiesimulation](Simulator/START.md) ist eine getrennte Testumgebung für zwei virtuelle Kameras, Companion und Mobilbedienung. Sie kann keine echten Fahrten oder OBS-Schnitte auslösen.
- Weitere Ausbaustufen sind in [ROADMAP.md](ROADMAP.md) beschrieben.

## Entwicklung

```sh
bash test.sh
bash build.sh probe
.build/probe /Pfad/zum/Testclip.mp4
```

Die Tests prüfen die Sony-Antworten, drei parallele Videopfade, unabhängige simulierte Zielpositionen, das Umschalten sowie den Einzel- und Gesamtstopp. Sie prüfen die automatische Motorfreigabe mit einem simulierten CGI-Endpunkt und den Regler mit künstlichen Bewegungen und dekodieren erzeugte H.264- und H.265-Clips. Die Probe wertet bis zu 60 Frames mit Vision aus und schickt keine Fahrbefehle. Die Simulation benötigt Python 3, für ihren QR-Test optional ReportLab.

[Sony SRG-X400 Support](https://www.sony.com/electronics/support/ptz-and-remote-cameras-ptz-cameras/srg-x400) · [Sony CGI Command List](https://pro.sony/support/res/manuals/E776/ba2eb983d7ce445ab18afc783c068418/E7761001M.pdf)
