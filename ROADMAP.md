# Ausbau und Abnahme

Die erste Zielplattform ist macOS. Der Regler in Sources/Tracking.c ist portabel. Für Windows sind ein eigener Videohost und ein Detektor mit identischen normalisierten Bildkoordinaten vorgesehen.

## Bild und Kamera

- Raum und Achsen in einer geführten Probe bei drei Brennweiten kalibrieren. Motorreaktion, Kamerabewegung und Bewegungsrichtung der Person getrennt auswerten.
- RTCP-Zeitstempel nur mit synchronen Uhren für die Latenzschätzung nutzen. Gegen einen optischen Zeitcode prüfen. Median und 95. Perzentil für UDP und TCP vergleichen.
- Die erste bestätigte Person bei zehn Kreuzungen halten. Nach dem Einregeln soll ihre Höhe in neun von zehn Sekunden zwischen 62 und 72 Prozent liegen. Totzone, Blickraum und Vorhersage nach der Probe anpassen.
- Nach Stromausfall oder Neustart Verbindungen aufbauen, Motorfreigabe und Live-Schnitte zunächst sperren.

## Regie

- Die vorhandene OBS-Anbindung mit realen Studio-Szenen prüfen. Manuelle Schnitte, Übergänge, Gruppen und verschachtelte Szenen einbeziehen.
- Die Rückfahrt nach drei Sekunden Zielverlust mit einem Testsignal abnehmen. Bisher kann pro Kamera eine OBS-Quelle überwacht werden. Bei mehreren Eingängen derselben Kamera die Freigabe auf alle Eingänge erweitern und bei unklarem Status sperren.
- Den automatischen Wechsel der Einstellungsgröße mit Mindesthaltezeiten und einer manuellen Übersteuerung ergänzen.
- Zwei Kameras auf dieselbe Person abstimmen. Ohne sichere Zuordnung keine automatische Übernahme. Bildgröße auf der Kamera außerhalb des Programms vorbereiten. Eine unabhängige Reserve vorsehen.
- Mobile Web-App mit QR-Kopplung, Live-Vorschau, Zielrahmen, Presets und bestätigten Direktschnitten. Companion und Stream Deck über die gemeinsame Steuerung anbinden. Authentisierte TLS-Verbindungen für die reale Regie verwenden.
