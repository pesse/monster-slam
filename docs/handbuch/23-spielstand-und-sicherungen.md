# 20. Spielstand und Sicherungen

Ein Spielstand ist viel Arbeit: jedes gemeisterte Wort und jeder Begriff, jedes Level,
jedes Stück Gold. Das Spiel passt deshalb dreifach darauf auf.

## Wann gespeichert wird

Gespeichert wird **nach jeder Welle**, nicht mittendrin. Ebenso nach einer geöffneten
Schatzkiste, nach einem Bosskampf und wenn du im Menü etwas änderst, etwa eine Fähigkeit
lernst. Wird eine Welle abgebrochen, das Fenster geschlossen oder stürzt der Rechner ab,
zählt die angefangene Welle nicht. Alles davor bleibt.

## Der Spielstand auf dem Server

Im Browser speichert das Spiel zusätzlich auf unserem Server, unter deinem
**Spielstand-Code** ([Kapitel 1](01-start-screen.md)). Mit dem Code spielst du an jedem
Rechner und in jedem Browser weiter. Ohne Netz spielst du mit dem Stand des Browsers
weiter, gesendet wird, sobald wieder Netz da ist.

Spiel nicht an zwei Geräten gleichzeitig: Beim nächsten Abgleich gewinnt der Stand mit mehr
Erfahrung, was auf dem anderen Gerät dazukam, ist dann weg. Wer deinen Code kennt, kann mit
deinem Spielstand spielen.

Öffnest du deinen Spielstand zwei Jahre lang nicht, löscht ihn der Server. Der Code gilt dann
nicht mehr.

## Sicherungen

Nach jedem Speichern legt das Spiel eine **Sicherung** des ganzen Profils an. Es hebt die
drei neuesten auf, dazu je eine für jeden der letzten sieben Tage und je eine für jede
der letzten acht Wochen.

Jede Datei des Spielstands trägt eine **Prüfsumme**. Daran erkennt das Spiel beim Start,
ob eine Datei beschädigt ist, etwa nach einem Stromausfall. Dann holt es den Spielstand
aus der neuesten heilen Sicherung zurück und sagt Bescheid. Was nach dieser Sicherung
gespielt wurde, fehlt dann. Die beschädigten Dateien werden nicht gelöscht, sondern im
Ordner `quarantine` aufgehoben.

Gibt es keine Sicherung, speichert das Spiel für dieses Profil erst einmal nicht. So
überschreibt es nichts, was sich vielleicht noch retten lässt. Es fragt, ob es mit leerem
Stand für die beschädigten Teile weitergehen soll. „Noch nicht“ lässt alles, wie es ist.

Würde beim Speichern ein Wert sinken, der nur wachsen kann (Erfahrung, verdientes Gold,
gelernte Wörter, Boss-Siege), speichert das Spiel nicht und meldet sich. Das passiert beim
normalen Spielen nie; es ist eine Sperre gegen Fehler.

<!-- ohne istqb -->
## Sichern und Laden als Datei

Die Sicherungen liegen auf demselben Rechner wie der Spielstand. Für einen neuen Rechner
oder zur Vorsicht gibt es in den Einstellungen im Reiter „Profil“ den Abschnitt
„Spielstand“:

- **„Sichern…“** legt den Spielstand dieses Profils als Datei ab, zum Beispiel auf einem
  USB-Stick.
- **„Laden…“** spielt so eine Datei in das Profil ein, das gerade spielt. Vorher zeigt das
  Spiel, was in der Datei steht (Name, Level, Gold, Datum), und fragt nach. Der bisherige
  Stand bleibt in den Sicherungen. Ersetzt wird nur, was in der Datei steckt: eine Datei
  nur mit der Erfahrung lässt die gelernten Wörter, das Gold und alles andere, wie es ist.

Wo die Sicherungen liegen, steht in [Kapitel 21](19-daten.md).
<!-- /ohne istqb -->

## Ohne Netz spielen

Im Browser geht der Spielstand nach jeder Welle an den Server. Ist kein Netz da, spielst
du einfach weiter: der Stand bleibt im Browser und geht hinaus, sobald der Server wieder
antwortet.

In einem Netz, das erst eine Anmeldeseite zeigt oder wenig Datenvolumen hat, etwa im
WLAN von Zug oder S-Bahn, schaltest du auf **„Offline spielen“**: auf der Seite „Dein
Spielstand“ oder in den Einstellungen im Reiter „Profil“ unter **„Verbindung“**. Dann versucht das Spiel gar nicht erst zu
senden. Darunter steht **„Spielstand: nicht gesendet“**, solange der Server noch nicht
alles hat. Schaltest du den Offline-Modus wieder aus, geht der Stand sofort hinaus.

Einen neuen Spielstand anlegen oder einen Code öffnen, der in diesem Browser noch nie
gespielt hat, geht nur mit dem Server. Spielst du ohne Netz auf einem zweiten Rechner
weiter, gewinnt beim nächsten Abgleich der Stand mit mehr Erfahrung.

---

← [19. Hinweise am Mauszeiger](17-hinweise.md) · [Inhalt](README.md) · [21. Wo die Daten liegen](19-daten.md) →
