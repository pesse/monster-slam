# ADR 0036 — Spielstand-Code: Server-Spielstand der Browser-Fassung

Status: **Angenommen** · Datum: 2026-12-15

## Kontext

Die Browser-Fassung (Preset „Web ISTQB“) speichert in `user://`, im Browser also in der
IndexedDB. In Firmenumgebungen räumen Richtlinien den Browser-Speicher oft beim Abmelden
ab, und an einem anderen Rechner beginnt man bei null. Der Spielstand soll deshalb auf dem
eigenen Server liegen, auf demselben Webspace wie Spiel, Melde- und Statistik-Endpunkt.

Konten mit Name und Passwort brächten Passwort-Resets und personenbezogene Daten auf den
Server. Ein Firmen-Login (SSO) ist auf einfachem Webspace nicht machbar.

## Entscheidung

1. **Der Code ist das Profil.** Ein Spielstand-Code hat 10 Zeichen aus Ziffern,
   Groß- und Kleinbuchstaben (ohne 0, O, o, 1, I, l), angezeigt als `y82Kb-Q9xHm`, gut
   58 Bit. player_id und Anzeigename sind die Anzeige (`SaveCode`). Ein Großbuchstabe ist
   immer dabei, damit kein Desktop-Profil wie `hanna-petra` als Code gilt. Ein Code-Profil
   hat keinen eigenen Namen, und es gibt dort kein Sichern als Datei. „Wer spielt?“ zeigt
   Kacheln nur für Codes, die der Browser kennt, darunter „Code eingeben“ und „Neuer
   Spielstand“.
2. **Der Server vergibt Codes.** `server/spielstand/spielstand.php` kennt drei Aktionen:
   `create`, `load` und `save`. Abgelegt wird unter einem HMAC des Codes mit dem Geheimnis
   aus `ms-secret.php`, also verrät die Ablage selbst keine Codes. Wer den Code kennt, darf
   lesen und schreiben. Gegen Raten zählt der Server Anfragen mit unbekannten Codes je IP
   und Tag. Die Grenze ist großzügig, weil eine Firma oft hinter einer IP sitzt.
3. **Der Server hält Dateien, keine Spiellogik.** Eine Fassung ist `{Endung: Dateitext}`
   der Profildateien (`SaveCoordinator.PROFILE_SUFFIXES`). Geprüft werden nur Endungen und
   Größen, ob eine Datei heil ist, prüft die App mit `SaveStore.decode`. Die letzten 20
   Fassungen bleiben liegen.
4. **Gesendet wird nach jedem Commit** (`SaveCoordinator.committed`), gesammelt mit
   2 s Verzögerung und immer aus der neuesten Sicherung, nie aus den Live-Dateien (wie beim
   Statistik-Kanal). Die player_id wird vor dem Senden geleert, beim Einspielen setzt
   `SaveArchive.files_for` sie neu. `settings.cfg` bleibt im Browser.
5. **Gleichzeitig spielen ist ein Konflikt, kein Fehler.** Jede Sendung nennt den Stand,
   auf dem sie beruht (`base`). Hat der Server inzwischen einen neueren, antwortet er
   `conflict`. Dann gewinnt die Seite mit mehr Erfahrung (`total_xp`): Ein neuerer
   Serverstand wird eingespielt, sonst überschreibt die App mit `force`. Der überschriebene
   Stand bleibt als ältere Fassung auf dem Server. Dieselbe Regel gilt beim Öffnen eines
   Codes (`RemoteSave.decide`).
6. **Lokal bleibt der Zwischenspeicher.** Ohne Netz geht ein bekannter Code mit dem Stand
   des Browsers auf, gesendet wird später. `user://remote_save.cfg` merkt sich je Profil
   den zuletzt abgeglichenen Serverstand und ob seither gespeichert wurde.
7. **Nur im Browser.** `RemoteSave` ist aus, wo kein Endpunkt bekannt ist. Der Pfad
   `/spielstand/spielstand.php` wird gegen die Adresse der Spielseite aufgelöst (Projekt-
   einstellung `monster_slam/remote_save/path`). Der Endpunkt liegt also auf derselben
   Domain, und CORS entfällt. Debug-Builds nehmen `MONSTER_SLAM_SAVE_URL`.

## Änderung 2026-12-16: 10 statt 12 Zeichen

Die ersten Codes hatten 12 Zeichen ohne Kleinbuchstaben (`K7M2-Q9XH-4TRW`, 59 Bit). Mit
Groß- und Kleinschreibung reichen 10 für praktisch dieselbe Zahl an Codes. Dafür zählt beim
Abtippen die Schreibweise. Alte Codes gelten weiter, ihre player_id bleibt kleingeschrieben.

## Änderung 2026-12-16: Code-Eingabe auf dem Tablet

Das Preset schaltet Godots experimentelle Bildschirmtastatur ein
(`html/experimental_virtual_keyboard`). Das Feld meldet sich als URL-Feld, damit die Tastatur
die Groß- und Kleinschreibung nicht verändert. Auf Touch-Geräten steht es am oberen Rand,
weil die Tastatur die untere Bildhälfte verdeckt.

## Änderung 2026-12-24: eigener Name, nur im Browser

Ein Code-Profil darf einen eigenen Anzeigenamen haben (Einstellungen, Reiter „Profil“). Er
steht wie bei jedem Profil in `settings.cfg` und geht damit nicht an den Server (Punkt 4):
Der Spielstand dort bleibt ohne Namen. An einem anderen Gerät heißt das Profil wieder wie
sein Code. Ohne eigenen Namen ist der Code der Anzeigename; die Kachel zeigt zum Namen immer
auch den Code.

## Änderung 2026-12-24: Löschfrist

Ein Spielstand, den zwei Jahre lang niemand geöffnet oder gespeichert hat, wird mit allen
Fassungen gelöscht (`MS_SAVE_IDLE_DAYS`). Letzte Nutzung ist die Änderungszeit von
`head.json`, Laden setzt sie neu. Aufgeräumt wird bei der ersten Anfrage eines Tages, weil es
auf dem Webspace keinen Zeitplaner braucht; ohne Anfragen bleibt also auch ein abgelaufener
Stand liegen. Der Code gilt danach als unbekannt. Die Frist steht in der Datenschutzerklärung
(`server/startseite/datenschutz.html`), beide ändern sich zusammen.

## Folgen

- Wer den Code verliert, verliert den Zugang. Wer ihn kennt, spielt mit diesem Spielstand.
  Beides steht im Dialog, der den neuen Code zeigt.
- Der Lernstand liegt auf dem eigenen Server. Er ist nur über den Code einer Person
  zuzuordnen, und den kennt der Server nur als HMAC. Mit einer Firma, die ihre
  Mitarbeitenden Codes nutzen lässt, sind Auftragsverarbeitung und Löschfristen trotzdem zu
  klären.
- Eine neue Profildatei gehört auch in `MS_SAVE_SUFFIXES` in `spielstand.php`, sonst lehnt
  der Server Sendungen mit `bad_payload` ab.
- Haben zwei Geräte seit dem letzten Abgleich gespielt, geht der Fortschritt der Seite mit
  weniger Erfahrung im laufenden Spiel verloren. Er liegt noch als ältere Fassung auf dem
  Server, zurückholen lässt er sich aber nur von Hand.
